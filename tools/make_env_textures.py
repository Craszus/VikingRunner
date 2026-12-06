"""Turns the pictures painted locally with ComfyUI/Qwen (art/generated/env,
made with tools/comfy/qwen_edit.py from the reference images) into the
textures the environments use:

  textures/env/backdrop_fjord.png   the painted horizon, 360 degrees round
  textures/env/ground_<name>.png    ground surfaces that repeat, 4 m a tile;
                                    alpha is a height used to blend them
  textures/env/mist.png             soft noise that repeats (fog, ripples)

Run:  python tools/make_env_textures.py   (needs Pillow and numpy)
"""
import os

import numpy as np
from PIL import Image, ImageFilter

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
SRC = os.path.join(ROOT, "art", "generated", "env")
OUT = os.path.join(ROOT, "textures", "env")


def smooth(t):
    t = np.clip(t, 0, 1)
    return t * t * (3 - 2 * t)


def tileable(a, band=0.22):
    """Cross-fades each edge into the middle of the picture, so it repeats."""
    for axis in (0, 1):
        n = a.shape[axis]
        x = np.arange(n) / n
        m = smooth(np.minimum(x, 1 - x) / band)
        shape = [1, 1, 1]
        shape[axis] = n
        m = m.reshape(shape)
        a = a * m + np.roll(a, n // 2, axis=axis) * (1 - m)
    return a


def noise(size, cells, rng):
    """Smooth noise that repeats."""
    out = np.zeros((size, size))
    amp = 1.0
    for c in cells:
        g = rng.random((c, c))
        img = Image.fromarray((g * 255).astype(np.uint8))
        # Wrap before scaling up so the edges match.
        big = np.asarray(Image.fromarray(np.tile(np.asarray(img), (3, 3))).resize((size * 3, size * 3), Image.BICUBIC))
        out += amp * big[size:size * 2, size:size * 2] / 255.0
        amp *= 0.5
    return (out - out.min()) / (out.max() - out.min())


def ground(name, crop=1.0, gain=1.0, tint=(1, 1, 1), sat=1.0, puddles=0.0):
    im = Image.open(os.path.join(SRC, "tex_%s.png" % name)).convert("RGB")
    w = im.size[0]
    c = int(w * crop)
    o = (w - c) // 2
    im = im.crop((o, o, o + c, o + c)).resize((512, 512), Image.LANCZOS)
    a = tileable(np.asarray(im, float) / 255.0)
    grey = a.mean(axis=2, keepdims=True)
    a = np.clip((grey + (a - grey) * sat) * gain * np.array(tint), 0, 1)
    if puddles:
        # Shallow puddles lying in the hollows: dark water with pale sky in it.
        rng = np.random.default_rng(8)
        n = noise(512, (3, 5, 9), rng)
        cut = np.quantile(n, 1.0 - puddles)
        wet = smooth((n - cut) / 0.03)[:, :, None]
        rim = smooth((n - cut + 0.05) / 0.05)[:, :, None] * (1 - wet)
        glint = smooth((noise(512, (2, 4), rng) - 0.45) / 0.3)[:, :, None]
        water = np.array((0.30, 0.38, 0.43)) * (1 - glint) + np.array((0.62, 0.70, 0.76)) * glint
        a = a * (1 - 0.35 * rim)
        a = a * (1 - wet) + water * wet
    # Height for blending: the light parts stand proud, softened.
    lum = Image.fromarray((a.mean(axis=2) * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(5))
    h = np.asarray(lum, float) / 255.0
    h = (h - h.min()) / max(h.max() - h.min(), 1e-6)
    h = 0.6 * h + 0.4 * noise(512, (5, 11, 23), np.random.default_rng(len(name)))
    rgba = np.dstack([a, np.clip(h, 0, 1)])
    Image.fromarray((rgba * 255).astype(np.uint8), "RGBA").save(os.path.join(OUT, "ground_%s.png" % name))


def backdrop():
    """Three paintings side by side, 120 degrees each, cross-faded where they
    meet. The middle of the first is straight ahead at the start of a run; the
    warm glow is kept there only."""
    parts = []
    for i, n in enumerate((23, 21, 24)):
        a = np.asarray(Image.open(os.path.join(SRC, "pano_%d.png" % n)).convert("RGB"), float) / 255.0
        if i > 0:
            # Cooler away from the sun: warm tones go towards the grey of the sky.
            warm = np.clip((a[:, :, 0] - a[:, :, 2]) * 6.0, 0, 1)[:, :, None]
            cool = a.mean(axis=2, keepdims=True) * np.array((0.93, 1.0, 1.06))
            a = a * (1 - warm * 0.8) + cool * warm * 0.8
        parts.append(a)
    h, w, _ = parts[0].shape
    lap = 260
    step = w - lap
    total = step * 3
    out = np.zeros((h, total, 3))
    weight = np.zeros((1, total, 1))
    ramp = np.ones(w)
    ramp[:lap] = smooth(np.arange(lap) / lap)
    ramp[-lap:] = smooth(1 - np.arange(lap) / lap)
    for i, a in enumerate(parts):
        for x0 in (i * step - lap // 2,):
            idx = (np.arange(w) + x0) % total
            out[:, idx] += a * ramp[None, :, None]
            weight[:, idx] += ramp[None, :, None]
    out /= np.maximum(weight, 1e-6)
    # Muted and a little veiled, like the far shore on a cold misty morning.
    grey = out.mean(axis=2, keepdims=True)
    out = grey + (out - grey) * 0.8
    out = out * 0.9 + np.array((0.80, 0.86, 0.90)) * 0.1
    im = Image.fromarray((np.clip(out, 0, 1) * 255).astype(np.uint8)).resize((4096, 512), Image.LANCZOS)
    im.save(os.path.join(OUT, "backdrop_fjord.png"))


def mist():
    rng = np.random.default_rng(3)
    n = noise(256, (3, 6, 12, 24), rng)
    m = noise(256, (4, 9, 19), rng)
    Image.fromarray((np.dstack([n, m, n * m * 2]).clip(0, 1) * 255).astype(np.uint8), "RGB").save(
        os.path.join(OUT, "mist.png"))


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    ground("gravel", crop=0.62, gain=1.25, sat=0.9)
    ground("earth", crop=0.4, gain=1.1)
    ground("mud", crop=0.8, gain=0.9, sat=0.85, puddles=0.045)
    ground("flag", crop=0.75)
    ground("grass", crop=0.6, sat=0.62, gain=0.78, tint=(0.95, 1.0, 0.98))
    ground("floor", crop=0.6, tint=(0.82, 0.92, 0.9), sat=0.75)
    ground("rock", crop=1.0, sat=0.8, tint=(0.95, 0.97, 1.0))
    backdrop()
    mist()
    print("wrote", OUT)
