"""Makes the game's placeholder sounds and music into audio/*.wav.

Everything is synthesised here (no samples), so it can be tuned and
remade:  python tools/make_audio.py
Effects are short; the two songs loop seamlessly.
"""
import os
import wave

import numpy as np

RATE = 32000
OUT = os.path.join(os.path.dirname(__file__), "..", "audio")
rng = np.random.default_rng(7)


def t_of(seconds):
    return np.arange(int(seconds * RATE)) / RATE


def env(n, attack=0.005, release=0.05):
    """Linear attack and release, in seconds, over n samples."""
    e = np.ones(n)
    a = min(n, int(attack * RATE))
    r = min(n, int(release * RATE))
    if a:
        e[:a] = np.linspace(0, 1, a)
    if r:
        e[-r:] *= np.linspace(1, 0, r)
    return e


def decay(n, time):
    return np.exp(-np.arange(n) / (time * RATE))


def lowpass(x, cutoff):
    """One-pole lowpass; cutoff may be an array (Hz per sample)."""
    cutoff = np.broadcast_to(np.asarray(cutoff, dtype=float), x.shape)
    a = 1.0 - np.exp(-2.0 * np.pi * cutoff / RATE)
    y = np.empty_like(x)
    acc = 0.0
    for i in range(len(x)):
        acc += a[i] * (x[i] - acc)
        y[i] = acc
    return y


def sweep(f0, f1, seconds):
    f = np.linspace(f0, f1, int(seconds * RATE))
    return np.cumsum(f) / RATE * 2 * np.pi


def saw(phase):
    return 2.0 * ((phase / (2 * np.pi)) % 1.0) - 1.0


def square(phase, duty=0.5):
    return np.where((phase / (2 * np.pi)) % 1.0 < duty, 1.0, -1.0)


def noise(n):
    return rng.uniform(-1, 1, n)


def save(name, x, peak=0.85):
    x = np.asarray(x, dtype=float)
    m = np.max(np.abs(x))
    if m > 0:
        x = x / m * peak
    data = (np.clip(x, -1, 1) * 32767).astype("<i2")
    os.makedirs(OUT, exist_ok=True)
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(data.tobytes())
    print(name, f"{len(x) / RATE:.2f} s")


def note_hz(n):
    """MIDI note number to Hz."""
    return 440.0 * 2 ** ((n - 69) / 12)


# ---------------------------------------------------------------- effects

def effects():
    # Jump: a quick rising chirp.
    ph = sweep(260, 760, 0.16)
    x = (np.sin(ph) + 0.3 * square(ph, 0.3)) * env(len(ph), 0.003, 0.08)
    save("jump", x, 0.6)

    # Slide: a falling whoosh of air.
    n = int(0.32 * RATE)
    x = lowpass(noise(n), np.linspace(3500, 400, n)) * env(n, 0.02, 0.15)
    save("slide", x, 0.55)

    # Coin: two bright notes, the second higher.
    parts = []
    for hz, length in [(988, 0.06), (1319, 0.16)]:
        t = t_of(length)
        tone = np.sin(2 * np.pi * hz * t) + 0.25 * square(2 * np.pi * hz * t, 0.25)
        parts.append(tone * decay(len(t), length * 0.6) * env(len(t), 0.002, 0.02))
    save("coin", np.concatenate(parts), 0.45)

    # Treasure: a rising run and a sparkle.
    parts = []
    for n_ in [84, 88, 91, 96]:
        t = t_of(0.08)
        hz = note_hz(n_)
        parts.append((np.sin(2 * np.pi * hz * t) + 0.3 * np.sin(4 * np.pi * hz * t)) * env(len(t), 0.002, 0.03))
    t = t_of(0.5)
    sparkle = sum(np.sin(2 * np.pi * note_hz(96 + k) * t) for k in (0, 7, 12)) * decay(len(t), 0.18)
    save("treasure", np.concatenate(parts + [sparkle]), 0.55)

    # Hit: a low thud with a crunch on top.
    ph = sweep(140, 45, 0.28)
    n = len(ph)
    x = np.sin(ph) * decay(n, 0.09) + 0.5 * lowpass(noise(n), 2000) * decay(n, 0.03)
    save("hit", x * env(n, 0.001, 0.05), 0.85)

    # Troll: a deep growl that wobbles.
    t = t_of(1.0)
    hz = 62 + 6 * np.sin(2 * np.pi * 5.5 * t)
    ph = np.cumsum(hz) / RATE * 2 * np.pi
    growl = saw(ph) + 0.6 * saw(ph * 1.5) + 0.4 * noise(len(t))
    growl = lowpass(growl, 500 + 300 * np.sin(2 * np.pi * 3 * t) ** 2)
    growl *= (0.6 + 0.4 * np.sin(2 * np.pi * 9 * t) ** 2) * env(len(t), 0.06, 0.4)
    save("troll", growl, 0.8)

    # Crash: a heavy thump and rubble.
    n = int(0.9 * RATE)
    ph = sweep(110, 35, 0.9)
    x = np.sin(ph) * decay(n, 0.15) + lowpass(noise(n), np.linspace(4000, 300, n)) * decay(n, 0.25)
    save("crash", x * env(n, 0.001, 0.2), 0.9)

    # Gate: a rising, shimmering whoosh.
    t = t_of(0.9)
    ph = sweep(300, 1500, 0.9)
    shimmer = (np.sin(ph) + 0.5 * np.sin(ph * 1.5) + 0.3 * np.sin(ph * 2.01)) * (0.6 + 0.4 * np.sin(2 * np.pi * 18 * t))
    air = lowpass(noise(len(t)), np.linspace(800, 6000, len(t))) * 0.5
    save("gate", (shimmer + air) * env(len(t), 0.1, 0.35), 0.6)

    # Countdown beeps.
    for name, hz, length in [("count", 660, 0.13), ("go", 990, 0.32)]:
        t = t_of(length)
        tone = square(2 * np.pi * hz * t, 0.5) * 0.4 + np.sin(2 * np.pi * hz * t)
        save(name, tone * env(len(t), 0.003, 0.05), 0.5)

    # Click for buttons.
    t = t_of(0.035)
    save("click", np.sin(2 * np.pi * 1500 * t) * decay(len(t), 0.008), 0.4)


# ------------------------------------------------------------------ music

def place(track, start, sound):
    """Mixes sound into track at sample `start`, wrapping round the end so the loop is seamless."""
    n = len(track)
    end = start + len(sound)
    if end <= n:
        track[start:end] += sound
    else:
        first = n - start
        track[start:] += sound[:first]
        track[:end - n] += sound[first:]


def fiddle(hz, seconds, vibrato=5.5):
    """A bowed, slightly rough string (like a tagelharpa)."""
    t = t_of(seconds)
    f = hz * (1 + 0.006 * np.sin(2 * np.pi * vibrato * t) * np.clip(t * 4, 0, 1))
    ph = np.cumsum(f) / RATE * 2 * np.pi
    x = saw(ph) * 0.6 + saw(ph * 2.0) * 0.15 + noise(len(t)) * 0.03
    x = lowpass(x, 2600)
    return x * env(len(t), 0.04, min(0.12, seconds * 0.4))


def flute(hz, seconds):
    t = t_of(seconds)
    f = hz * (1 + 0.004 * np.sin(2 * np.pi * 5 * t) * np.clip(t * 3, 0, 1))
    ph = np.cumsum(f) / RATE * 2 * np.pi
    x = np.sin(ph) + 0.18 * np.sin(2 * ph) + 0.06 * np.sin(3 * ph)
    x += lowpass(noise(len(t)), 3000) * 0.05
    return x * env(len(t), 0.05, min(0.15, seconds * 0.4))


def pluck(hz, seconds):
    """A lute-like plucked string (Karplus-Strong)."""
    n = int(seconds * RATE)
    period = max(2, int(RATE / hz))
    buf = noise(period)
    out = np.empty(n)
    for i in range(n):
        out[i] = buf[i % period]
        buf[i % period] = 0.5 * (buf[i % period] + buf[(i + 1) % period]) * 0.996
    return out * env(n, 0.001, 0.05)


def drum(seconds=0.35, low=58):
    t = t_of(seconds)
    ph = np.cumsum(np.linspace(low * 2.2, low, len(t))) / RATE * 2 * np.pi
    skin = np.sin(ph) * decay(len(t), 0.12)
    slap = lowpass(noise(len(t)), 1800) * decay(len(t), 0.02) * 0.6
    return skin + slap


def tap(seconds=0.12):
    t = t_of(seconds)
    return lowpass(noise(len(t)), 5000) * decay(len(t), 0.025) * 0.5


def drone(hz, length):
    t = np.arange(length) / RATE
    # Whole cycles of every partial over the loop, so it joins up without a click.
    cycles = np.round(hz * length / RATE)
    f = cycles * RATE / length
    x = sum(saw(2 * np.pi * f * k * t + k) / k for k in (1, 2, 3))
    x = lowpass(x, 700)
    wobble = 0.85 + 0.15 * np.sin(2 * np.pi * t * (4 * RATE / length))
    return x * wobble


def song_run():
    """D dorian, 126 bpm, 16 bars: drone, frame drum, bowed melody."""
    bpm = 126
    beat = 60 / bpm
    bars = 16
    n = int(round(bars * 4 * beat * RATE))
    track = np.zeros(n)
    track += drone(note_hz(38), n) * 0.18 + drone(note_hz(45), n) * 0.1  # D2 and A2
    # Drums: boom on 1 and 3, a lighter hit on the and of 4, taps on the eighths.
    for bar in range(bars):
        for b, loud in [(0, 1.0), (2, 0.8), (3.5, 0.55)]:
            place(track, int((bar * 4 + b) * beat * RATE), drum() * 0.55 * loud)
        for e in range(8):
            if e % 2:
                place(track, int((bar * 4 + e * 0.5) * beat * RATE), tap() * 0.35)
    # Melody: (MIDI note or None for rest, beats). Two four-bar phrases, A A' B B'.
    a = [(62, 1), (65, 0.5), (67, 0.5), (69, 1), (67, 0.5), (65, 0.5),
         (64, 1), (62, 0.5), (64, 0.5), (65, 2),
         (67, 1), (69, 0.5), (72, 0.5), (69, 1), (67, 1),
         (65, 1.5), (64, 0.5), (62, 2)]
    a2 = a[:-2] + [(64, 0.5), (60, 0.5), (62, 2)]
    b = [(69, 1.5), (72, 0.5), (74, 1), (72, 1),
         (69, 1), (67, 1), (65, 2),
         (67, 1.5), (69, 0.5), (67, 1), (65, 1),
         (64, 1), (65, 1), (67, 2)]
    b2 = b[:-3] + [(64, 1), (62, 1), (62, 2)]
    at = 0.0
    for note, beats in a + a2 + b + b2:
        if note is not None:
            place(track, int(at * beat * RATE), fiddle(note_hz(note), beats * beat * 0.95) * 0.32)
        at += beats
    # Bass pulse on the root, following the phrase roots.
    roots = [38, 38, 41, 38, 43, 41, 36, 38] * 2
    for bar in range(bars):
        for q in range(4):
            place(track, int((bar * 4 + q) * beat * RATE), pluck(note_hz(roots[bar]), beat * 0.9) * 0.3)
    return track


def song_village():
    """D major/mixolydian, 104 bpm, 16 bars: lute, flute, hand drum."""
    bpm = 104
    beat = 60 / bpm
    bars = 16
    n = int(round(bars * 4 * beat * RATE))
    track = np.zeros(n)
    track += drone(note_hz(50), n) * 0.06
    chords = [[50, 54, 57], [48, 55, 60], [55, 59, 62], [50, 57, 62]] * 4  # D, C, G, D
    for bar in range(bars):
        notes = chords[bar]
        # Lute: a rolling pattern on the chord, on the eighths.
        for e in range(8):
            hz = note_hz(notes[[0, 1, 2, 1, 0, 2, 1, 2][e]])
            place(track, int((bar * 4 + e * 0.5) * beat * RATE), pluck(hz, beat * 1.2) * 0.22)
        place(track, int(bar * 4 * beat * RATE), drum(0.3, 90) * 0.35)
        place(track, int((bar * 4 + 2) * beat * RATE), drum(0.3, 110) * 0.25)
        for q in (1, 3):
            place(track, int((bar * 4 + q) * beat * RATE), tap(0.1) * 0.3)
    tune = [(74, 1), (76, 0.5), (78, 0.5), (79, 1), (78, 1),
            (76, 1), (72, 1), (74, 2),
            (71, 1), (74, 0.5), (76, 0.5), (79, 1), (76, 1),
            (74, 3), (None, 1)]
    tune2 = [(78, 1), (79, 0.5), (81, 0.5), (83, 1), (81, 1),
             (79, 1), (76, 1), (72, 2),
             (74, 1), (76, 1), (78, 1), (76, 1),
             (74, 3), (None, 1)]
    at = 0.0
    for note, beats in tune + tune2 + tune + tune2:
        if note is not None:
            place(track, int(at * beat * RATE), flute(note_hz(note), beats * beat * 0.9) * 0.3)
        at += beats
    return track


if __name__ == "__main__":
    effects()
    save("music_run", song_run(), 0.7)
    save("music_village", song_village(), 0.7)
