"""Sound effects with Stable Audio Open 1.0 through the local ComfyUI API.

Usage:
    python make_sfx.py                    # generate missing takes, process, score, pick
    python make_sfx.py --only coin,jump   # some sounds only
    python make_sfx.py --process-only     # redo trimming/scoring from cached raw takes
    python make_sfx.py --install          # copy the picked takes to audio/<name>.wav
    python make_sfx.py --page out.html    # self-contained listening page (base64 MP3)

Every sound has fixed seeds and a batch of takes per seed, so a run is
repeatable. Raw model output is kept in art/generated/sfx/raw/, processed
takes in art/generated/sfx/takes/ and the scores and picks in
art/generated/sfx/picks.json.

Processing per take: ffmpeg decodes to mono 44.1 kHz with a high-pass for
rumble/DC; the start is cut a few ms before the first onset (so there is no
silence or pre-noise before the sound), the end where the envelope falls
under a threshold or at the sound's max length, with a short fade-in and a
fade-out; then the peak is normalised to -1 dBFS and the sound's gain from
the table is applied (that bakes in the mix between effects).

Scoring: a take loses points for a noise bed (the level of the quietest
part of the sound and of the raw tail after it), for a slow attack on
percussive sounds, for extra loud onsets on single-hit sounds, for clipping
and for a length far from the target. PICK overrides the automatic choice
after listening/looking at spectrograms.

Needs ComfyUI on 127.0.0.1:8188 with stable-audio-open-1.0.safetensors and
t5_base.safetensors, ffmpeg on PATH and numpy.
"""
import argparse
import base64
import html
import json
import os
import subprocess
import time
import urllib.parse
import urllib.request
import uuid
import wave

import numpy as np

HOST = "http://127.0.0.1:8188"
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
OUT = os.path.join(ROOT, "art", "generated", "sfx")
RAW = os.path.join(OUT, "raw")
TAKES = os.path.join(OUT, "takes")
PICKS = os.path.join(OUT, "picks.json")
AUDIO = os.path.join(ROOT, "audio")
SR = 44100
CKPT = "stable-audio-open-1.0.safetensors"
T5 = "t5_base.safetensors"
BATCH = 4  # takes per seed

STYLE = "stylized fantasy adventure video game sound effect, clean, punchy, close, dry, high quality"
NEG = ("music, melody, background ambience, room tone, hiss, static noise, hum noise floor, "
       "low quality, distorted, muffled, lo-fi, long reverb, echo, multiple sounds, crowd")
NEG_NO_VOICE = NEG + ", speech, talking, voice, vocals, singing"

# name: (kind, latent s, target s, max s, gain dB, prompt, negative, seeds, label, description)
#   kind "hit" = percussive, one main onset expected; "multi" = may have several onsets;
#   "swell" = slow attack is fine.
SOUNDS = {
    # ------------------------------------------------ runner (replacements)
    "jump": ("hit", 3.0, 0.35, 0.5, -3.0,
             "quick cloth whoosh, leather tunic swish, fast short air swoosh upward, " + STYLE,
             NEG_NO_VOICE, [101, 102], "Hopp", "Rask whoosh av tøy og lær."),
    "slide": ("multi", 3.0, 0.5, 0.7, -1.0,
              "sliding on gravel, short continuous gravel scrape skid with a wooden plank scrape, " + STYLE,
              NEG_NO_VOICE, [201, 202, 203, 204], "Skli", "Kort skrap over grus og treplanker."),
    "coin": ("hit", 3.0, 0.4, 0.45, -6.0,
             "bright magical chime pickup, single crystal bell ding with a short sparkle, "
             "rune coin collect, pleasant, " + STYLE,
             NEG_NO_VOICE, [301, 302, 303], "Mynt / rune", "Lys, magisk klokke med et lite glitter."),
    "treasure": ("hit", 4.0, 1.0, 1.3, -3.0,
                 "big magical treasure chime, rising sparkling bells and glittering shimmer, "
                 "reward collect, triumphant, " + STYLE,
                 NEG_NO_VOICE, [401, 402], "Skatt", "Større klokkespill med glitter for skatter."),
    "hit": ("hit", 3.0, 0.4, 0.6, -1.0,
            "heavy body thud impact with a wood crack, punchy cartoon hit, " + STYLE,
            NEG_NO_VOICE, [501, 502], "Treff", "Dunk med et knekk av tre."),
    "crash": ("multi", 4.0, 1.0, 1.4, -3.0,
              "one big heavy wooden crash impact, wooden crate smashing apart, splintering planks and "
              "debris tumbling down after, " + STYLE,
              NEG_NO_VOICE, [601, 602, 603, 604], "Krasj", "Tung trekrasj med kasserester."),
    "troll": ("swell", 4.0, 1.1, 1.5, -2.0,
              "deep monster growl roar, big troll creature roar, low guttural beast, " + STYLE,
              NEG, [701, 702], "Troll", "Dyp knurring og brøl fra trollet."),
    "gate": ("swell", 4.0, 1.0, 1.4, -4.0,
             "magical stone portal whoosh with a shimmering mystical hum, energy swoosh, " + STYLE,
             NEG_NO_VOICE, [801, 802], "Portal", "Steinportal: whoosh med magisk summing."),
    "count": ("hit", 3.0, 0.3, 0.45, -6.0,
              "single wooden drum knock, one hit on a frame drum, dry, " + STYLE,
              NEG_NO_VOICE, [901, 902], "Nedtelling", "Ett slag på en tretromme."),
    "go": ("multi", 4.0, 0.9, 1.2, -2.0,
           "viking war horn short blast with a big drum hit, heroic start signal, " + STYLE,
           NEG_NO_VOICE, [1001, 1002, 1003], "Kjør!", "Trommeslag og vikinghorn til start."),
    "click": ("hit", 3.0, 0.08, 0.15, -8.0,
              "single soft wooden button tap, small wood block click, user interface, " + STYLE,
              NEG_NO_VOICE, [1101, 1102], "Klikk", "Lite treklikk for knapper."),
    # ------------------------------------------------ 2D sections (new)
    "axe_swing": ("hit", 3.0, 0.3, 0.45, -5.0,
                  "fast axe swing whoosh, heavy weapon swipe through air, " + STYLE,
                  NEG_NO_VOICE, [1201, 1202], "Økseslag", "Øksa suser gjennom lufta."),
    "axe_hit": ("hit", 3.0, 0.35, 0.5, 0.0,
                "axe chop hitting a creature, meaty blade impact with a wooden thunk, " + STYLE,
                NEG_NO_VOICE, [1301, 1302], "Økse treffer", "Øksa treffer en fiende."),
    "shield_block": ("hit", 3.0, 0.45, 0.65, -3.0,
                     "shield block, metal rim and wooden shield clang, sword hits shield, " + STYLE,
                     NEG_NO_VOICE, [1401, 1402], "Skjoldblokk", "Klang av metall og tre."),
    "wolf": ("swell", 3.0, 0.7, 1.0, -6.0,
             "wolf snarl and lunge, short aggressive wolf growl bark, " + STYLE,
             NEG, [1501, 1502], "Ulv", "Ulven knurrer og kaster seg fram."),
    "draug": ("swell", 4.0, 1.0, 1.3, -5.5,
              "undead zombie groan, raspy hollow moan, ghoulish creature, " + STYLE,
              NEG, [1601, 1602], "Draug", "Hes, hul stønn fra en draug."),
    "spell_cast": ("swell", 3.0, 0.7, 0.9, -5.0,
                   "magical energy charging up, rising sparkling shimmer whoosh, short spell cast, " + STYLE,
                   NEG_NO_VOICE, [1701, 1702, 1703], "Trolldom", "Volva lader opp en trolldom."),
    "spell_bolt": ("hit", 3.0, 0.5, 0.7, -5.0,
                   "magic bolt shot, arcane energy projectile zap whoosh, " + STYLE,
                   NEG_NO_VOICE, [1801, 1802], "Magisk prosjektil", "Et magisk skudd suser av gårde."),
    "vette": ("multi", 3.0, 0.6, 0.85, -5.0,
              "tiny mischievous creature giggle and chitter, small goblin sprite laugh, cute, " + STYLE,
              NEG, [1901, 1902], "Vette", "Liten vette fniser og kvitrer."),
    "hurt": ("hit", 3.0, 0.4, 0.55, -4.0,
             "player hurt impact, soft punch thump with a short pained grunt, " + STYLE,
             NEG, [2001, 2002], "Skadet", "Spilleren tar skade."),
    "step_wood": ("hit", 3.0, 0.12, 0.2, -15.0,
                  "single footstep on a wooden plank, one boot step, " + STYLE,
                  NEG_NO_VOICE, [2101, 2102], "Steg på tre", "Ett fottrinn på treplanker."),
    "step_grass": ("hit", 3.0, 0.15, 0.22, -6.0,
                   "single footstep on grass, one soft boot step on dry grass and dirt, " + STYLE,
                   NEG_NO_VOICE, [2201, 2202], "Steg på gress", "Ett fottrinn i gresset."),
    "lever": ("multi", 3.0, 0.5, 0.7, -1.0,
              "pulling a wooden lever, mechanical wooden clunk and latch click, " + STYLE,
              NEG_NO_VOICE, [2301, 2302], "Spak", "En spak dras: treklunk og klikk."),
    "crate_push": ("multi", 3.0, 0.5, 0.7, -6.0,
                   "pushing a heavy wooden crate, short wooden scrape on floor, " + STYLE,
                   NEG_NO_VOICE, [2401, 2402], "Skyv kasse", "En tung kasse skrapes bortover."),
    "heart": ("hit", 3.0, 0.6, 0.8, -1.0,
              "warm healing pickup chime, soft magical harp shimmer, life restored, " + STYLE,
              NEG_NO_VOICE, [2501, 2502], "Hjerte", "Varm, helende klokke for liv."),
}

# Manual picks after looking at spectrograms/measurements: name -> take id.
# (Where a sound is missing here the best-scoring take is used.)
PICK = {
    "coin": "coin_301_0",          # clean harmonic ding; the top score had clicky transients
    "slide": "slide_201_1",        # dense continuous gravel scrape, not a whoosh or steps
    "crash": "crash_602_3",        # impact and then a tail of debris, not a ringing tone
    "spell_bolt": "spell_bolt_1802_2",  # falling "pew" sweep that reads as a projectile
    "lever": "lever_2301_3",       # a clear clunk and latch click
}

# Layers: name -> (other sound, gain dB). The other sound's pick is mixed in
# at the start, e.g. a drum knock under the horn for "go".
LAYER = {"go": ("count", -2.0)}

# Fade-out length (s) per kind; the tail is kept short for mobile.
FADE_OUT = {"hit": 0.04, "multi": 0.08, "swell": 0.12}


# ---------------------------------------------------------------- ComfyUI

def post(path, data):
    req = urllib.request.Request(HOST + path, data=data, headers={"Content-Type": "application/json"})
    return json.loads(urllib.request.urlopen(req).read())


def build(name, seconds, total, prompt, negative, seed):
    return {
        "1": {"class_type": "CheckpointLoaderSimple", "inputs": {"ckpt_name": CKPT}},
        "2": {"class_type": "CLIPLoader", "inputs": {"clip_name": T5, "type": "stable_audio"}},
        "3": {"class_type": "CLIPTextEncode", "inputs": {"clip": ["2", 0], "text": prompt}},
        "4": {"class_type": "CLIPTextEncode", "inputs": {"clip": ["2", 0], "text": negative}},
        "5": {"class_type": "ConditioningStableAudio", "inputs": {
            "positive": ["3", 0], "negative": ["4", 0], "seconds_start": 0.0, "seconds_total": float(total)}},
        "6": {"class_type": "EmptyLatentAudio", "inputs": {"seconds": float(seconds), "batch_size": BATCH}},
        "7": {"class_type": "KSampler", "inputs": {
            "model": ["1", 0], "positive": ["5", 0], "negative": ["5", 1], "latent_image": ["6", 0],
            "seed": seed, "steps": 60, "cfg": 6.0, "sampler_name": "dpmpp_3m_sde_gpu",
            "scheduler": "exponential", "denoise": 1.0}},
        "8": {"class_type": "VAEDecodeAudio", "inputs": {"samples": ["7", 0], "vae": ["1", 2]}},
        "9": {"class_type": "SaveAudio", "inputs": {"audio": ["8", 0], "filename_prefix": f"audio/vr_sfx_{name}_{seed}"}},
    }


def wait(prompt_id):
    while True:
        history = json.loads(urllib.request.urlopen(f"{HOST}/history/{prompt_id}").read())
        if prompt_id in history:
            entry = history[prompt_id]
            status = entry.get("status", {})
            if status.get("status_str") == "error":
                raise RuntimeError(json.dumps(status.get("messages"))[-2000:])
            if status.get("completed"):
                return entry
        time.sleep(1)


def raw_path(name, seed, i):
    return os.path.join(RAW, f"{name}_{seed}_{i}.flac")


def generate(name):
    kind, latent, target, max_s, gain, prompt, negative, seeds, *_ = SOUNDS[name]
    for seed in seeds:
        if all(os.path.exists(raw_path(name, seed, i)) for i in range(BATCH)):
            continue
        started = time.time()
        # seconds_total tells the model how long the sound is; the rest of the
        # latent should come out silent, which gives clean natural tails.
        total = round(max(0.6, target * 1.4), 2)
        api = build(name, latent, total, prompt, negative, seed)
        pid = post("/prompt", json.dumps({"prompt": api, "client_id": uuid.uuid4().hex}).encode())["prompt_id"]
        files = wait(pid)["outputs"].get("9", {}).get("audio", [])
        if len(files) < BATCH:
            raise RuntimeError(f"{name}/{seed}: got {len(files)} files")
        for i, f in enumerate(files[:BATCH]):
            q = urllib.parse.urlencode({"filename": f["filename"], "subfolder": f.get("subfolder", ""),
                                        "type": f.get("type", "output")})
            with open(raw_path(name, seed, i), "wb") as fh:
                fh.write(urllib.request.urlopen(f"{HOST}/view?{q}").read())
        print(f"  {name} seed {seed}: {BATCH} takes ({time.time() - started:.0f} s)")


# ---------------------------------------------------------------- processing

def decode(path, highpass=40):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-af", f"highpass=f={highpass}",
                          "-f", "f32le", "-ac", "1", "-ar", str(SR), "-"], capture_output=True, check=True).stdout
    return np.frombuffer(raw, dtype=np.float32).astype(np.float64)


def envelope(x, win=0.005):
    """RMS envelope in dB, one value per `win` seconds."""
    n = int(win * SR)
    frames = len(x) // n
    r = np.sqrt(np.mean(x[:frames * n].reshape(frames, n) ** 2, axis=1) + 1e-12)
    return 20 * np.log10(r)


def db(v):
    return 20 * np.log10(max(v, 1e-9))


def process(name, path):
    """Returns (processed signal, metrics)."""
    kind, latent, target, max_s, gain, *_ = SOUNDS[name]
    x = decode(path, 30 if name in ("troll", "crash", "draug") else 45)
    hop = 0.005
    e = envelope(x, hop)
    top = e.max()
    # Start: first frame within 30 dB of the loudest, backed off 5 ms.
    first = int(np.argmax(e > top - 30))
    start = max(0, int((first - 1) * hop * SR))
    # End: last frame within 38 dB of the top, capped at max length.
    above = np.where(e > top - 38)[0]
    last = int(above[-1]) + 1 if len(above) else len(e)
    end = min(int(last * hop * SR), start + int(max_s * SR), len(x))
    # No near-silent stretch at the end (a take that stopped early).
    while end - start > int(0.05 * SR) and np.max(np.abs(x[end - int(0.01 * SR):end])) < 10 ** (top / 20) * 0.003:
        end -= int(0.01 * SR)
    y = x[start:end].copy()
    # Raw tail level after our cut (noise bed in the generation) and pre-roll level.
    tail = x[end:end + int(0.5 * SR)]
    tail_db = db(np.sqrt(np.mean(tail ** 2))) - db(np.max(np.abs(x))) if len(tail) > SR // 20 else -90.0
    pre = x[:start]
    pre_db = db(np.sqrt(np.mean(pre ** 2))) - db(np.max(np.abs(x))) if len(pre) > SR // 50 else -90.0
    # Fades.
    fi = int(0.002 * SR)
    y[:fi] *= np.linspace(0, 1, fi) ** 2
    fo = min(int(FADE_OUT[kind] * SR), len(y) // 3)
    if end == start + int(max_s * SR):
        fo = len(y) // 4  # still ringing at the max length: a longer fade

    y[-fo:] *= np.linspace(1, 0, fo) ** 2
    # Normalise.
    peak = np.max(np.abs(y))
    clip = float(np.mean(np.abs(x) > 0.995))
    y = y / max(peak, 1e-9) * 10 ** ((-1.0 + gain) / 20)
    # Metrics on the trimmed sound.
    ey = envelope(np.concatenate([np.zeros(int(0.03 * SR)), y]), hop)[6:]
    ey = ey - ey.max()
    floor = float(np.percentile(ey, 10))
    attack = float(np.argmax(ey > -3) * hop)
    # Onsets: rises of 12 dB within 20 ms that reach within 10 dB of the top.
    onsets = 0
    last_on = -1
    ep = np.concatenate([np.full(4, -120.0), ey])
    for i in range(4, len(ep)):
        if ep[i] > -10 and ep[i] - ep[i - 4] > 12 and i - last_on > 16:
            onsets += 1
            last_on = i
    # Spectral centroid (brightness) and HF noise share above 12 kHz.
    spec = np.abs(np.fft.rfft(y * np.hanning(len(y))))
    freqs = np.fft.rfftfreq(len(y), 1 / SR)
    centroid = float(np.sum(spec * freqs) / max(np.sum(spec), 1e-9))
    hf = float(np.sum(spec[freqs > 12000] ** 2) / max(np.sum(spec ** 2), 1e-12))
    length = len(y) / SR
    m = {"length": round(length, 3), "floor_db": round(floor, 1), "tail_db": round(float(tail_db), 1),
         "pre_db": round(float(pre_db), 1), "attack": round(attack, 3), "onsets": onsets,
         "centroid": round(centroid), "hf": round(hf, 4), "clip": round(clip, 5),
         "cut_at_max": end == start + int(max_s * SR)}
    return y, m


def score(name, m):
    kind, latent, target, max_s, *_ = SOUNDS[name]
    s = 100.0
    # Noise bed: quiet part of the sound and the raw tail should be well down.
    s -= max(0.0, m["floor_db"] + 40) * 1.0 if kind == "hit" else max(0.0, m["floor_db"] + 30) * 0.6
    s -= max(0.0, m["tail_db"] + 45) * 1.2
    s -= max(0.0, m["pre_db"] + 45) * 0.6
    # Length near target (a take cut at the max length did not finish in time).
    s -= abs(np.log2(max(m["length"], 0.02) / target)) * 25
    if m["cut_at_max"] and kind != "swell":
        s -= 10
    # Attack: percussive sounds should peak quickly.
    if kind == "hit":
        s -= max(0.0, m["attack"] - 0.03) * 300
        s -= max(0, m["onsets"] - 1) * 12
    elif kind == "multi":
        s -= max(0.0, m["attack"] - 0.15) * 80
        s -= max(0, m["onsets"] - 4) * 5
    s -= m["hf"] * 60  # hissy top end
    s -= m["clip"] * 2000
    return round(float(s), 1)


def save_wav(path, y):
    data = (np.clip(y, -1, 1) * 32767).astype("<i2")
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())


def process_all(names):
    os.makedirs(TAKES, exist_ok=True)
    picks = json.load(open(PICKS, encoding="utf-8")) if os.path.exists(PICKS) else {}
    for name in names:
        seeds = SOUNDS[name][7]
        rows = []
        for seed in seeds:
            for i in range(BATCH):
                path = raw_path(name, seed, i)
                if not os.path.exists(path):
                    continue
                take = f"{name}_{seed}_{i}"
                y, m = process(name, path)
                save_wav(os.path.join(TAKES, take + ".wav"), y)
                rows.append({"take": take, "score": score(name, m), **m})
        rows.sort(key=lambda r: -r["score"])
        chosen = PICK.get(name, rows[0]["take"] if rows else None)
        picks[name] = {"chosen": chosen, "takes": rows}
        print(f"{name}: chose {chosen}")
        for r in rows[:4]:
            print("   ", {k: r[k] for k in ("take", "score", "length", "floor_db", "tail_db", "attack", "onsets", "centroid")})
    with open(PICKS, "w", encoding="utf-8") as fh:
        json.dump(picks, fh, indent=1)


def load_wav(path):
    with wave.open(path) as w:
        return np.frombuffer(w.readframes(w.getnframes()), "<i2").astype(np.float64) / 32768


def install(names):
    picks = json.load(open(PICKS, encoding="utf-8"))
    for name in names:
        y = load_wav(os.path.join(TAKES, picks[name]["chosen"] + ".wav"))
        if name in LAYER:
            other, gain = LAYER[name]
            peak = np.max(np.abs(y))
            z = load_wav(os.path.join(TAKES, picks[other]["chosen"] + ".wav")) * 10 ** (gain / 20)
            n = max(len(y), len(z))
            y = np.pad(y, (0, n - len(y))) + np.pad(z, (0, n - len(z)))
            y *= peak / np.max(np.abs(y))
        save_wav(os.path.join(AUDIO, name + ".wav"), y)
        print("installed", name, "<-", picks[name]["chosen"], f"({len(y) / SR:.2f} s)")


def page(path, names):
    picks = json.load(open(PICKS, encoding="utf-8"))
    rows = []
    total = 0
    for name in names:
        wav = os.path.join(AUDIO, name + ".wav")
        mp3 = subprocess.run(["ffmpeg", "-v", "error", "-i", wav, "-c:a", "libmp3lame", "-b:a", "128k",
                              "-f", "mp3", "-"], capture_output=True, check=True).stdout
        total += os.path.getsize(wav)
        label, desc = SOUNDS[name][8], SOUNDS[name][9]
        new = name not in ("jump", "slide", "coin", "treasure", "hit", "crash", "troll", "gate", "count", "go", "click")
        length = next(r["length"] for r in picks[name]["takes"] if r["take"] == picks[name]["chosen"])
        rows.append(f"""<div class="s"><button onclick="p('{name}')">&#9654;</button>
<div><b>{html.escape(label)}</b>{' <span class="n">ny</span>' if new else ''}<br>
<small>{html.escape(desc)} &middot; {name}.wav &middot; {length:.2f} s</small></div>
<audio id="{name}" preload="auto" src="data:audio/mpeg;base64,{base64.b64encode(mp3).decode()}"></audio></div>""")
    doc = f"""<!DOCTYPE html><html lang="no"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Viking Runner – lydeffekter</title>
<style>body{{font-family:system-ui,sans-serif;background:#1d1a16;color:#f1e6d0;margin:0;padding:16px;max-width:640px}}
h1{{font-size:1.4em;margin:.2em 0}}p{{color:#c9b998}}
.s{{display:flex;gap:12px;align-items:center;background:#2c2620;border-radius:12px;padding:10px 12px;margin:8px 0}}
button{{flex:none;width:52px;height:52px;border-radius:50%;border:0;background:#c98a2b;color:#1d1a16;font-size:22px}}
button:active{{background:#f0b453}}small{{color:#bfae8c}}.n{{background:#4f7a3a;color:#fff;border-radius:6px;padding:0 6px;font-size:.75em}}
</style></head><body><h1>Viking Runner – lydeffekter</h1>
<p>Nye effekter laget med Stable Audio Open. Trykk for å spille. Trykk raskt flere ganger for å høre hvordan de tåler gjentakelse.</p>
{''.join(rows)}
<p><small>Totalt {total / 1024:.0f} KB som WAV i spillet.</small></p>
<script>function p(n){{const a=document.getElementById(n);const b=a.cloneNode();b.play();}}</script>
</body></html>"""
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as fh:
        fh.write(doc)
    print("page", path, f"{os.path.getsize(path) / 1024:.0f} KB")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--only", default="")
    ap.add_argument("--process-only", action="store_true")
    ap.add_argument("--install", action="store_true")
    ap.add_argument("--page", default="")
    a = ap.parse_args()
    names = [n for n in SOUNDS if not a.only or n in a.only.split(",")]
    if a.install:
        install(names)
        return
    if a.page:
        page(a.page, names)
        return
    if not a.process_only:
        os.makedirs(RAW, exist_ok=True)
        for name in names:
            generate(name)
    process_all(names)


if __name__ == "__main__":
    main()
