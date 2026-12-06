"""Game music with ACE-Step 1.5 through the local ComfyUI API.

Usage:
    python make_music.py                  # generate + loop every candidate
    python make_music.py --only run_a     # one candidate (name or prefix)
    python make_music.py --loop-only      # redo looping from the cached raw FLACs

Writes art/generated/music/<name>.ogg (looped, about -16 LUFS, Vorbis q5,
44.1 kHz stereo) and keeps the raw model output in art/generated/music/raw/.
Every candidate has a fixed seed, so a run is repeatable.

Needs ComfyUI on 127.0.0.1:8188 with ace_step_1.5_turbo_aio.safetensors,
ffmpeg on PATH (decode, loudness measure, Vorbis encode) and numpy.

Looping: a simple dynamic-programming beat tracker (Ellis 2007) on a
spectral-flux onset envelope gives the beat grid; downbeats are the beat
phase with the most low-frequency onset energy. The loop runs from one
downbeat near the start (after the intro) to a later downbeat before the
outro, picked so the music right after the two points sounds most alike.
The audio just past the loop end is crossfaded into the loop head, so the
wrap from the last sample back to the first is continuous.
"""
import argparse
import json
import os
import re
import subprocess
import time
import urllib.parse
import urllib.request
import uuid

import numpy as np

HOST = "http://127.0.0.1:8188"
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
OUT = os.path.join(ROOT, "art", "generated", "music")
RAW = os.path.join(OUT, "raw")
SR = 44100
TARGET_LUFS = -16.0
CKPT = "ace_step_1.5_turbo_aio.safetensors"

NO_VOX = "instrumental, no vocals, no singing"

# name, bpm, key, seconds generated, loop length range (s), seed, tags, description
CANDIDATES = [
    # Runner: driving Nordic folk-orchestral.
    ("run_a", 126, "D minor", 125, (85, 118), 1102,
     "epic nordic folk orchestral, viking adventure, driving frame drums, low strings ostinato, "
     "hurdy-gurdy, nyckelharpa melody, tagelharpa drone, french horns on the hook, energetic, "
     "adventurous, cinematic game soundtrack, " + NO_VOX,
     "Driving D-minor folk-orchestral: string ostinato, frame drums, nyckelharpa lead, horns on the hook."),
    ("run_b", 122, "E minor", 125, (85, 118), 2207,
     "nordic folk, viking battle march, heavy frame drums and taiko, tagelharpa drone, hurdy-gurdy riff, "
     "low cello staccato, bold brass horns melody, uplifting, adventurous, running game music, " + NO_VOX,
     "Marching E-minor take: heavier drums, hurdy-gurdy riff over cello staccato, bold horn melody."),
    ("run_c", 130, "A minor", 120, (85, 115), 3313,
     "fast nordic folk rock instrumental, frame drums, nyckelharpa and fiddle lead, hurdy-gurdy, "
     "tagelharpa drone, pizzicato low strings, horn section hook, energetic, bright, not harsh, "
     "video game soundtrack, " + NO_VOX,
     "Fastest (130 BPM), brighter folk-rock feel: fiddle/nyckelharpa lead, pizzicato strings, horn hook."),
    # 2D platformer sections: lighter, playful folk.
    ("village_a", 104, "G major", 120, (82, 105), 4409,
     "playful nordic folk, cozy viking village, lute and lyre plucking, wooden flute melody, "
     "soft hand drums, fiddle, warm, cheerful, light, whimsical game music, " + NO_VOX,
     "Cozy G-major village tune: plucked lute/lyre, wooden flute melody, soft hand drums."),
    ("village_b", 112, "D major", 120, (82, 105), 5501,
     "light scandinavian folk dance, bouncy fiddle melody, lyre arpeggios, tin whistle, "
     "frame drum and shaker, warm, happy, playful platformer game music, " + NO_VOX,
     "Bouncier D-major folk dance: fiddle lead, lyre arpeggios, tin whistle, shaker."),
    ("village_c", 96, "F major", 120, (82, 105), 6607,
     "gentle nordic folk, medieval lute, harp, recorder flute, soft bodhran, warm fiddle, "
     "sunny meadow, playful and relaxed, adventure game soundtrack, " + NO_VOX,
     "Gentler, slower F-major: lute and harp, recorder, soft bodhran, warm fiddle."),
    # Second round for the 2D sections, in clearly different directions.
    ("village_d", 115, "D minor", 120, (82, 105), 4421,
     "upbeat nordic folk adventure, lively fiddle and nyckelharpa melody, frame drum groove, "
     "light and playful, adventurous, bright, energetic but light, platformer game music, " + NO_VOX,
     "Adventurous and upbeat like run_c but lighter: fiddle and nyckelharpa over frame drum."),
    ("village_e", 100, "C minor", 120, (82, 105), 4433,
     "dark mysterious nordic ambient folk, cave and barrow exploration, low drone, tagelharpa, "
     "sparse plucked lyre, deep drum hits, eerie but moving, steady pulse, dungeon game music, " + NO_VOX,
     "Mysterious barrow/cave exploration: low drone, tagelharpa, sparse plucks, deep drum hits."),
    ("village_h", 120, "E minor", 120, (82, 105), 4469,
     "epic but light nordic orchestral, string ostinato, soft wordless choir pad, gentle taiko drums "
     "in the background, hopeful, flowing, adventure game soundtrack, " + NO_VOX,
     "Epic but light: string ostinato with a wordless choir pad and quiet taiko drums."),
    # Optional calm menu theme.
    ("menu_a", 80, "D minor", 85, (55, 80), 7704,
     "calm nordic ambient folk, lyre, soft wordless choir pad, fjord atmosphere, misty morning, "
     "gentle tagelharpa drone, peaceful, majestic, main menu game music, " + NO_VOX,
     "Calm D-minor menu: lyre over a soft choir-like pad and a low drone, misty fjord mood."),
    ("menu_b", 72, "A minor", 85, (55, 80), 8809,
     "peaceful scandinavian folk, solo lyre and harp, airy pad, distant horn, ocean fjord, "
     "slow, warm, reflective, title screen music, " + NO_VOX,
     "Slower A-minor menu: solo lyre and harp, airy pad, a distant horn."),
    ("menu_c", 84, "E minor", 85, (55, 80), 9907,
     "ethereal nordic folk, kantele and lyre, soft strings pad, ambient choir texture, "
     "cold fjord, northern lights, calm, wonder, game menu theme, " + NO_VOX,
     "Ethereal E-minor menu: kantele/lyre, string pad, a northern-lights wonder feel."),
]


# ---------------------------------------------------------------- ComfyUI

def post(path, data):
    req = urllib.request.Request(HOST + path, data=data, headers={"Content-Type": "application/json"})
    return json.loads(urllib.request.urlopen(req).read())


def build(name, bpm, key, seconds, seed, tags):
    return {
        "1": {"class_type": "CheckpointLoaderSimple", "inputs": {"ckpt_name": CKPT}},
        "2": {"class_type": "ModelSamplingAuraFlow", "inputs": {"model": ["1", 0], "shift": 3.0}},
        "3": {"class_type": "TextEncodeAceStepAudio1.5", "inputs": {
            "clip": ["1", 1], "tags": tags, "lyrics": "[Instrumental]", "seed": seed, "bpm": bpm,
            "duration": float(seconds), "timesignature": "4", "language": "en", "keyscale": key,
            "generate_audio_codes": True, "cfg_scale": 2.0, "temperature": 0.85, "top_p": 0.9,
            "top_k": 0, "min_p": 0.0}},
        "4": {"class_type": "ConditioningZeroOut", "inputs": {"conditioning": ["3", 0]}},
        "5": {"class_type": "EmptyAceStep1.5LatentAudio", "inputs": {"seconds": float(seconds), "batch_size": 1}},
        "6": {"class_type": "KSampler", "inputs": {
            "model": ["2", 0], "positive": ["3", 0], "negative": ["4", 0], "latent_image": ["5", 0],
            "seed": seed, "steps": 8, "cfg": 1.0, "sampler_name": "euler", "scheduler": "simple",
            "denoise": 1.0}},
        "7": {"class_type": "VAEDecodeAudio", "inputs": {"samples": ["6", 0], "vae": ["1", 2]}},
        "8": {"class_type": "SaveAudio", "inputs": {"audio": ["7", 0], "filename_prefix": "audio/vr_" + name}},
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
        time.sleep(3)


def generate(name, bpm, key, seconds, seed, tags, path):
    api = build(name, bpm, key, seconds, seed, tags)
    started = time.time()
    prompt_id = post("/prompt", json.dumps({"prompt": api, "client_id": uuid.uuid4().hex}).encode())["prompt_id"]
    entry = wait(prompt_id)
    for f in entry["outputs"].get("8", {}).get("audio", []):
        q = urllib.parse.urlencode({"filename": f["filename"], "subfolder": f.get("subfolder", ""),
                                    "type": f.get("type", "output")})
        data = urllib.request.urlopen(f"{HOST}/view?{q}").read()
        with open(path, "wb") as fh:
            fh.write(data)
        print("  generated %s (%.0f s)" % (os.path.basename(path), time.time() - started))
        return
    raise RuntimeError("no audio in outputs: " + json.dumps(entry["outputs"])[:1500])


# ---------------------------------------------------------------- audio io

def decode(path):
    """Any file -> float32 (n, 2) at SR via ffmpeg."""
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-f", "f32le", "-ac", "2", "-ar", str(SR), "-"],
                         capture_output=True, check=True).stdout
    return np.frombuffer(raw, dtype=np.float32).reshape(-1, 2).copy()


def integrated_lufs(x):
    """EBU R128 integrated loudness, measured by ffmpeg's ebur128 filter."""
    p = subprocess.run(["ffmpeg", "-hide_banner", "-nostats", "-f", "f32le", "-ar", str(SR), "-ac", "2",
                        "-i", "-", "-af", "ebur128", "-f", "null", "-"],
                       input=x.astype(np.float32).tobytes(), capture_output=True)
    found = re.findall(r"I:\s+(-?[\d.]+) LUFS", p.stderr.decode(errors="replace"))
    return float(found[-1])


def encode_ogg(x, path):
    subprocess.run(["ffmpeg", "-y", "-v", "error", "-f", "f32le", "-ar", str(SR), "-ac", "2", "-i", "-",
                    "-c:a", "libvorbis", "-q:a", "5", path],
                   input=x.astype(np.float32).tobytes(), check=True)


# ---------------------------------------------------------------- analysis

HOP = 512
NFFT = 2048


def spectrogram(mono):
    win = np.hanning(NFFT).astype(np.float32)
    n = 1 + (len(mono) - NFFT) // HOP
    idx = np.arange(NFFT)[None, :] + HOP * np.arange(n)[:, None]
    return np.abs(np.fft.rfft(mono[idx] * win, axis=1)).astype(np.float32)  # (frames, bins)


def onset_envelope(spec):
    logs = np.log1p(100.0 * spec)
    flux = np.maximum(0.0, np.diff(logs, axis=0))
    full = np.concatenate([[0.0], flux.sum(axis=1)])
    low_bins = int(200 * NFFT / SR)
    low = np.concatenate([[0.0], flux[:, :low_bins].sum(axis=1)])
    # Remove a slow local mean so loud sections don't dominate.
    k = 64
    kernel = np.ones(k) / k
    full = np.maximum(0.0, full - np.convolve(full, kernel, mode="same"))
    return full / (full.std() + 1e-9), low


def tempo_period(env, bpm):
    """Beat period in frames: autocorrelation peak near the requested tempo."""
    fps = SR / HOP
    e = env - env.mean()
    ac = np.correlate(e, e, mode="full")[len(e) - 1:]
    best, best_p = -1e9, None
    for b in np.arange(bpm * 0.85, bpm * 1.15, 0.1):
        p = 60.0 * fps / b
        i = int(p)
        frac = p - i
        v = ac[i] * (1 - frac) + ac[i + 1] * frac
        v2 = ac[int(2 * p)]  # reward the second beat lag too
        score = v + 0.5 * v2
        if score > best:
            best, best_p = score, p
    return best_p


def track_beats(env, period, tightness=100.0):
    """Ellis dynamic-programming beat tracker. Returns beat frame indices."""
    n = len(env)
    score = env.astype(np.float64).copy()
    back = -np.ones(n, dtype=np.int64)
    lo, hi = int(round(period / 2)), int(round(period * 2))
    lags = np.arange(lo, hi + 1)
    penalty = -tightness * np.log(lags / period) ** 2
    for t in range(hi, n):
        cand = score[t - lags] + penalty
        j = np.argmax(cand)
        score[t] = env[t] + cand[j]
        back[t] = t - lags[j]
    # Start backtracking from the best score in the last beat period.
    t = n - hi + int(np.argmax(score[n - hi:]))
    beats = []
    while t >= 0:
        beats.append(t)
        t = back[t]
    return np.array(beats[::-1])


def usable_range(mono):
    """(start, end) in samples excluding silence/fades at the edges."""
    w = SR // 2
    n = len(mono) // w
    rms = np.sqrt((mono[: n * w].reshape(n, w) ** 2).mean(axis=1) + 1e-12)
    ref = np.median(rms)
    loud = np.where(rms > 0.5 * ref)[0]
    return int(loud[0] * w), int((loud[-1] + 1) * w)


def find_loop(x, bpm, loop_range):
    mono = x.mean(axis=1)
    spec = spectrogram(mono)
    env, low = onset_envelope(spec)
    period = tempo_period(env, bpm)
    beats = track_beats(env, period)
    # Downbeat phase: the beat-in-bar position with the most low onset energy.
    phase = int(np.argmax([low[beats[i::4]].sum() for i in range(4)]))
    downs = beats[phase::4]

    feat = np.log1p(100.0 * spec[:, : int(5000 * NFFT / SR)])  # timbre + harmony up to 5 kHz
    feat = feat / (np.linalg.norm(feat, axis=1, keepdims=True) + 1e-9)
    rms = np.sqrt((spec ** 2).mean(axis=1))
    bar = int(round(4 * period))
    look = 2 * bar  # compare two bars after each point

    u0, u1 = usable_range(mono)
    f0, f1 = u0 // HOP, u1 // HOP
    xfade = bar // 4  # one beat
    lo_len, hi_len = (s * SR / HOP for s in loop_range)
    starts = [d for d in downs if f0 + bar <= d <= f0 + 0.3 * (f1 - f0)]
    ends = [d for d in downs if d + max(look, xfade) + 4 < f1]
    best, choice = -1e9, None
    for s in starts:
        for e in ends:
            length = e - s
            if not lo_len <= length <= hi_len:
                continue
            sim = float((feat[s:s + look] * feat[e:e + look]).sum(axis=1).mean())
            ra, rb = rms[s:s + look].mean(), rms[e:e + look].mean()
            level = -abs(np.log((ra + 1e-9) / (rb + 1e-9)))
            score = sim + 0.15 * level + 0.02 * (length / hi_len)  # slight preference for longer loops
            if score > best:
                best, choice = score, (s, e, sim)
    if choice is None:
        raise RuntimeError("no loop candidate found")
    s, e, sim = choice
    n_beats = int(((beats >= s) & (beats < e)).sum())
    return s * HOP, e * HOP, xfade * HOP, 60.0 * SR / HOP / period, sim, n_beats


def make_loop(x, s, e, xfade):
    """Loop x[s:e]; blend the audio after e into the head (equal power)."""
    loop = x[s:e].copy()
    t = np.linspace(0.0, np.pi / 2, xfade, dtype=np.float32)[:, None]
    loop[:xfade] = x[s:s + xfade] * np.sin(t) + x[e:e + xfade] * np.cos(t)
    return loop


def normalise(x):
    gain_db = TARGET_LUFS - integrated_lufs(x)
    y = x * (10 ** (gain_db / 20))
    peak = np.abs(y).max()
    if peak > 0.97:  # soft knee on the rare peaks rather than lowering the whole track
        thr = 0.8
        a = np.abs(y)
        over = a > thr
        knee = 0.97 - thr
        y[over] = np.sign(y[over]) * (thr + knee * np.tanh((a[over] - thr) / knee))
    return y, gain_db


def dropout_db(x):
    """Quietest 2 s window relative to the median window, in dB (ACE-Step sometimes leaves gaps)."""
    mono = x.mean(axis=1)
    w = 2 * SR
    n = len(mono) // w
    r = 20 * np.log10(np.sqrt((mono[: n * w].reshape(n, w) ** 2).mean(axis=1)) + 1e-9)
    return round(float(r.min() - np.median(r)), 1)


def process(cand, loop_only):
    name, bpm, key, seconds, loop_range, seed, tags, _ = cand
    raw = os.path.join(RAW, name + ".flac")
    if not loop_only or not os.path.exists(raw):
        generate(name, bpm, key, seconds, seed, tags, raw)
    x = decode(raw)
    s, e, xfade, tempo, sim, n_beats = find_loop(x, bpm, loop_range)
    loop = make_loop(x, s, e, xfade)
    loop, gain = normalise(loop)
    out = os.path.join(OUT, name + ".ogg")
    encode_ogg(loop, out)
    info = {"name": name, "bpm_prompt": bpm, "bpm_detected": round(tempo, 1), "key": key, "seed": seed,
            "loop_start_s": round(s / SR, 3), "loop_end_s": round(e / SR, 3),
            "length_s": round(len(loop) / SR, 2), "bars": n_beats / 4,
            "seam_similarity": round(sim, 3), "gain_db": round(gain, 2),
            "lufs": round(integrated_lufs(loop), 2), "kb": os.path.getsize(out) // 1024,
            "quietest_2s_db": dropout_db(loop)}
    print("  " + json.dumps(info))
    if info["quietest_2s_db"] < -18 or gain > 15:
        print("  WARNING: near-silent gap or very quiet output; try another seed")
    return info


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--only", default="", help="candidate name or prefix (run, village, menu, run_a, ...)")
    p.add_argument("--loop-only", action="store_true", help="reuse raw FLACs, only redo the looping")
    a = p.parse_args()
    os.makedirs(RAW, exist_ok=True)
    infos = []
    for cand in CANDIDATES:
        if a.only and not cand[0].startswith(a.only):
            continue
        print(cand[0])
        infos.append(process(cand, a.loop_only))
    meta = os.path.join(OUT, "candidates.json")
    old = json.load(open(meta)) if os.path.exists(meta) else {}
    for info, cand in zip(infos, [c for c in CANDIDATES if not a.only or c[0].startswith(a.only)]):
        info["description"] = cand[7]
        old[info["name"]] = info
    json.dump(old, open(meta, "w"), indent=1)


if __name__ == "__main__":
    main()
