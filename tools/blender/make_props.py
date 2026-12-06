"""Builds the runner's obstacles and the painted atlas they all share.

Run:  blender -b --python tools/blender/make_props.py
Writes models/props/*.glb and textures/props_atlas.png.
(Add `-- road` to rewrite textures/road_planks.png as well.)

The look (docs/references/props_sheet.jpg): chunky hand-hewn timber, dark and
weathered with worn light edges, dark iron bands with rivets, a little moss,
a deep red rune banner.

Every prop has ONE surface, drawn in Godot (Props.model in
scripts/track/props.gd) with one shared material: textures/props_atlas.png
times twice the vertex colour (0.5 = as painted). The vertex colour carries
painted light: tops lighter, undersides and what stands on the deck darker.

Every prop keeps the size of its hit volume (scripts/track/obstacle_types.gd).
Blender is Z up; the glTF export turns it into Godot's Y up, and Blender -Y
becomes Godot +Z, the side that faces the player. Faces the player never sees
(backs, undersides) are left out.
"""
import math
import os
import random
import sys

import bmesh
import bpy
import numpy as np

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "models", "props")
TEX = os.path.join(ROOT, "textures")

ATLAS = 1024
# Pixel rectangles (x0, y0, x1, y1), y down from the top of the image.
REG = {
    "board0": (0, 0, 1024, 64),       # boards: grain along x, repeat in x
    "board1": (0, 64, 1024, 128),
    "board2": (0, 128, 1024, 192),    # grey, weathered
    "board3": (0, 192, 1024, 256),    # moss on its upper edge
    "panel": (0, 256, 1024, 384),     # three planks, repeats in x
    "crate_x": (0, 384, 256, 640),
    "crate_d": (256, 384, 512, 640),
    "barrel": (512, 384, 1024, 640),
    "banner": (0, 640, 384, 896),
    "wheel": (384, 640, 576, 832),
    "log_end": (576, 640, 704, 768),
    "barrel_top": (704, 640, 832, 768),
    "sack": (832, 640, 1024, 768),
    "iron": (576, 768, 960, 832),
    "spike": (960, 768, 1024, 832),
    "log": (384, 832, 896, 1024),
    "rope": (896, 832, 1024, 1024),
    "hay": (0, 896, 384, 1024),
}

rnd = random.Random(23)


# --- Painting --------------------------------------------------------------

def A(*c):
    return np.array(c, np.float32)


WOOD = (A(0.13, 0.075, 0.05), A(0.40, 0.25, 0.145), A(0.70, 0.49, 0.29))
WOOD_WARM = (A(0.15, 0.08, 0.05), A(0.47, 0.28, 0.15), A(0.78, 0.54, 0.30))
WOOD_GREY = (A(0.13, 0.10, 0.09), A(0.40, 0.32, 0.26), A(0.68, 0.58, 0.47))
WOOD_PALE = (A(0.20, 0.12, 0.08), A(0.56, 0.40, 0.25), A(0.84, 0.67, 0.45))
BARK = (A(0.07, 0.045, 0.035), A(0.23, 0.15, 0.10), A(0.40, 0.28, 0.19))
IRON = (A(0.055, 0.05, 0.055), A(0.21, 0.205, 0.215), A(0.56, 0.55, 0.55))
RED = (A(0.20, 0.02, 0.03), A(0.55, 0.07, 0.06), A(0.80, 0.20, 0.12))
GOLD = (A(0.50, 0.28, 0.06), A(0.90, 0.64, 0.20), A(1.0, 0.90, 0.55))
HAY = (A(0.42, 0.27, 0.08), A(0.80, 0.60, 0.20), A(0.98, 0.86, 0.46))
ROPE = (A(0.28, 0.19, 0.10), A(0.64, 0.50, 0.30), A(0.88, 0.76, 0.54))
SACK = (A(0.25, 0.19, 0.12), A(0.56, 0.46, 0.31), A(0.80, 0.70, 0.52))
MOSS = (A(0.13, 0.21, 0.07), A(0.32, 0.44, 0.15), A(0.56, 0.64, 0.26))
LINE = A(0.075, 0.04, 0.03)


def smooth(t):
    return t * t * (3.0 - 2.0 * t)


def vnoise(rng, w, h, cx, cy, wrap_x=True, wrap_y=False):
    """Value noise, (h, w), with cx by cy cells."""
    cx, cy = max(1, int(cx)), max(1, int(cy))
    g = rng.random((cy + 1, cx + 1)).astype(np.float32)
    if wrap_x:
        g[:, -1] = g[:, 0]
    if wrap_y:
        g[-1, :] = g[0, :]
    xs = np.arange(w) * cx / w
    ys = np.arange(h) * cy / h
    x0 = np.floor(xs).astype(int)
    y0 = np.floor(ys).astype(int)
    fx = smooth(xs - x0)[None, :]
    fy = smooth(ys - y0)[:, None]
    x1 = np.minimum(x0 + 1, cx)
    y1 = np.minimum(y0 + 1, cy)
    a, b = g[y0][:, x0], g[y0][:, x1]
    c, d = g[y1][:, x0], g[y1][:, x1]
    return (a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy


def ramp(t, pal):
    lo = np.clip(t * 2, 0, 1)[..., None]
    hi = np.clip(t * 2 - 1, 0, 1)[..., None]
    rgb = pal[0] * (1 - lo) + pal[1] * lo
    return rgb * (1 - hi) + pal[2] * hi


def brush(t, steps=5.0, flat=0.6):
    """A few flat tones with soft edges between them, like brush strokes."""
    f = t * steps
    frac = f - np.floor(f)
    soft = smooth(np.clip((frac - 0.3) / 0.4, 0, 1))
    return flat * (np.floor(f) + soft) / steps + (1 - flat) * t


def wood_tone(rng, w, h, knots=1.0, cracks=1.0):
    """Painted wood as a tone 0..1, (h, w), the grain along x (repeats in x)."""
    t = (0.30 * vnoise(rng, w, h, w / 256, h / 40) + 0.34 * vnoise(rng, w, h, w / 128, h / 9)
         + 0.22 * vnoise(rng, w, h, w / 64, h / 3.8) + 0.14 * vnoise(rng, w, h, w / 18, h / 2))
    t = (t - t.min()) / (t.max() - t.min() + 1e-6)
    t = brush(t)
    yy, xx = np.mgrid[0:h, 0:w]
    for _ in range(int(round(knots * w * h / 26000.0))):
        cx, cy = rng.integers(0, w), rng.integers(h // 5, max(h // 5 + 1, h - h // 5))
        rx, ry = rng.uniform(10, 18), rng.uniform(4, 7)
        dx = np.minimum(np.abs(xx - cx), w - np.abs(xx - cx)) / rx
        d = np.sqrt(dx * dx + ((yy - cy) / ry) ** 2)
        t = t - 0.5 * np.exp(-(d * 1.4) ** 2) + 0.14 * np.exp(-((d - 1.5) * 2.2) ** 2)
    for _ in range(int(round(cracks * w * h / 4200.0))):
        x0, y = rng.integers(0, w), rng.uniform(3, h - 3)
        length = int(rng.uniform(40, 220))
        thick = rng.uniform(0.8, 1.9)
        deep = rng.uniform(0.3, 0.6)
        for i in range(length):
            y += rng.uniform(-0.2, 0.2)
            fade = math.sin(math.pi * i / length)
            x = (x0 + i) % w
            for dy in (-1, 0, 1):
                yi = int(y) + dy
                if 0 <= yi < h:
                    t[yi, x] -= deep * max(0.0, 1.0 - abs(yi - y) / thick) * fade
    for _ in range(int(w * h / 5000.0)):
        x0, y = rng.integers(0, w), rng.integers(2, h - 2)
        length = int(rng.uniform(20, 110))
        for i in range(length):
            t[y, (x0 + i) % w] += 0.12 * math.sin(math.pi * i / length)
    return np.clip(t, 0, 1)


def hue_patches(rng, rgb, amount=0.12, cx=6, cy=2):
    h, w = rgb.shape[:2]
    hue = (vnoise(rng, w, h, cx, cy) - 0.5)[:, :, None] * amount
    return rgb * (1 + hue * A(1.0, 0.1, -1.0))


def edges(t, rng, light=0.30, dark=0.28):
    """A board's worn upper edge (light, chipped) and its lower edge in shade."""
    h, w = t.shape
    rows = np.arange(h, dtype=np.float32)[:, None]
    ew = 2.5 + 5.0 * vnoise(rng, w, 1, w / 20, 1)
    t = t + light * np.clip(1 - (rows - 1.5) / ew, 0, 1)
    bw = 4.0 + 6.0 * vnoise(rng, w, 1, w / 28, 1)
    return t - dark * np.clip(1 - (h - 2.5 - rows) / bw, 0, 1)


def outline_rows(rgb, n=2):
    rgb[:n] = LINE
    rgb[-n:] = LINE
    rgb[n] = rgb[n] * 0.6 + LINE * 0.4
    rgb[-n - 1] = rgb[-n - 1] * 0.6 + LINE * 0.4
    return rgb


def moss_on(rng, rgb, mask):
    """Paints moss where mask (0..1) says."""
    h, w = rgb.shape[:2]
    tone = 0.25 + 0.6 * vnoise(rng, w, h, w / 10, h / 8) * (0.6 + 0.4 * vnoise(rng, w, h, w / 3, h / 3))
    moss = ramp(brush(np.clip(tone, 0, 1), 4.0), MOSS)
    # A dark rim under the moss sets it off from the wood.
    rim = np.clip(mask * 4.0, 0, 1) - np.clip(mask * 4.0 - 1.0, 0, 1)
    rgb = rgb * (1 - 0.45 * rim[..., None])
    k = np.clip(mask * 4.0 - 1.0, 0, 1)[..., None]
    return rgb * (1 - k) + moss * k


def paint_board(rng, w, h, pal, moss=False, tone=0.0):
    t = edges(wood_tone(rng, w, h) * 0.86 + 0.05 + tone, rng)
    rgb = hue_patches(rng, ramp(np.clip(t, 0, 1), pal))
    if moss:
        rows = np.arange(h, dtype=np.float32)[:, None]
        reach = 4.0 + 26.0 * vnoise(rng, w, 1, w / 60, 1) ** 2
        n = vnoise(rng, w, h, w / 40, 2) * 0.6 + vnoise(rng, w, h, w / 9, h / 6) * 0.4
        mask = np.clip((n - 0.38) * 3.0, 0, 1) * np.clip(1.2 - rows / reach, 0, 1)
        rgb = moss_on(rng, rgb, mask)
    return outline_rows(rgb)


def paint_panel(rng, w, h):
    rows = [44, 40, 44]
    out = np.zeros((h, w, 3), np.float32)
    y = 0
    for i, r in enumerate(rows):
        out[y:y + r] = paint_board(rng, w, r, (WOOD, WOOD_WARM, WOOD)[i], tone=(-0.04, 0.03, -0.01)[i])
        for nx in range(40 + 70 * i, w, 256):
            nail(out[y:y + r], nx, r // 2 + (5 if i % 2 else -5), 3.2)
        y += r
    return out


def nail(rgb, cx, cy, r):
    """An iron nail head: dark, a light glint up left, a shadow down right."""
    h, w = rgb.shape[:2]
    y0, y1 = max(0, int(cy - r - 4)), min(h, int(cy + r + 5))
    x0, x1 = max(0, int(cx - r - 4)), min(w, int(cx + r + 5))
    if y0 >= y1 or x0 >= x1:
        return
    yy, xx = np.mgrid[y0:y1, x0:x1].astype(np.float32)
    sub = rgb[y0:y1, x0:x1]
    sh = np.clip(r + 1.5 - np.hypot(xx - cx - 1.5, yy - cy - 2.0), 0, 1)[..., None]
    sub[:] = sub * (1 - 0.55 * sh)
    d = np.hypot(xx - cx, yy - cy)
    m = np.clip(r - d + 0.5, 0, 1)[..., None]
    glint = np.clip(1 - np.hypot(xx - cx + r * 0.35, yy - cy + r * 0.35) / (r * 0.75), 0, 1)
    col = ramp(0.25 + 0.7 * glint, IRON)
    edge = np.clip(d - r + 1.6, 0, 1)[..., None]
    col = col * (1 - edge) + IRON[0] * edge
    sub[:] = sub * (1 - m) + col * m


def paint_crate(rng, size, pal, cross, moss):
    planks = 5
    tv = wood_tone(rng, size, size).T * 0.8 + 0.02
    xs = np.arange(size)
    idx = np.minimum(xs * planks // size, planks - 1)
    off = rng.uniform(-0.09, 0.09, planks)
    t = tv + off[idx][None, :]
    px = (xs % (size / planks)).astype(np.float32)
    pw = size / planks
    seam = np.minimum(px, pw - px)
    t = t + 0.16 * np.clip(1 - np.abs(px - 3.0) / 2.0, 0, 1)[None, :]
    rgb = hue_patches(rng, ramp(np.clip(t, 0, 1), pal), 0.1, 3, 3)
    k = np.clip(1.6 - seam, 0, 1)[None, :, None]
    rgb = rgb * (1 - k) + LINE * k
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32)
    tile = edges(wood_tone(rng, 512, 34) * 0.82 + 0.1, rng, 0.34, 0.3)
    half = 16.0

    def brace(ax, ay, bx, by):
        nonlocal rgb
        dx, dy = bx - ax, by - ay
        ln = math.hypot(dx, dy)
        dx, dy = dx / ln, dy / ln
        nx, ny = -dy, dx
        if ny > 0:  # the normal points up the picture: the light edge
            nx, ny = -nx, -ny
        along = (xx - ax) * dx + (yy - ay) * dy
        perp = (xx - ax) * nx + (yy - ay) * ny
        # Its shadow on the planks, down and to the right.
        sp = (xx - 5 - ax) * nx + (yy - 8 - ay) * ny
        sh = np.clip(half + 2 - np.abs(sp), 0, 1) * 0.5
        rgb = rgb * (1 - sh[..., None])
        row = np.clip(half - perp, 0, 2 * half - 1).astype(int)
        col = ramp(np.clip(tile[np.clip(row + 1, 0, 33), (along.astype(int)) % 512], 0, 1), WOOD_WARM)
        e = np.clip(np.abs(perp) - half + 2.5, 0, 1)[..., None]
        col = col * (1 - e) + LINE * e
        m = np.clip(half - np.abs(perp) + 0.5, 0, 1)[..., None]
        rgb = rgb * (1 - m) + col * m

    s = size - 1.0
    if cross:
        brace(0, 0, s, s)
    brace(0, s, s, 0)
    for f in (0.2, 0.8):
        nail(rgb, s * f - 4, s * (1 - f) - 2, 3.4)
        nail(rgb, s * f + 5, s * (1 - f) + 3, 3.4)
    if cross:
        nail(rgb, s * 0.2, s * 0.2, 3.4)
        nail(rgb, s * 0.8, s * 0.8, 3.4)
    if moss:
        n = vnoise(rng, size, size, 5, 5) * 0.6 + vnoise(rng, size, size, 18, 18) * 0.4
        low = np.clip((yy - size * 0.62) / (size * 0.3), 0, 1) * np.clip(1.3 - xx / (size * 0.55), 0, 1)
        rgb = moss_on(rng, rgb, np.clip((n - 0.42) * 3.0, 0, 1) * low)
    # The frame of the crate stands in front of the rim: its shadow.
    bd = np.minimum(np.minimum(xx, yy), np.minimum(s - xx, s - yy))
    rgb = rgb * (0.45 + 0.55 * smooth(np.clip((bd - 16) / 26, 0, 1)))[..., None]
    return rgb


def paint_barrel(rng, w, h):
    staves = 16
    tv = wood_tone(rng, h, w, knots=0.6).T * 0.8 + 0.04
    xs = np.arange(w)
    sw = w / staves
    idx = np.minimum((xs // sw).astype(int), staves - 1)
    off = rng.uniform(-0.1, 0.1, staves)
    t = tv + off[idx][None, :]
    rows = np.arange(h, dtype=np.float32)[:, None] / (h - 1)
    # The belly catches the light; the foot is damp and dark.
    t = t + 0.10 * np.exp(-((rows - 0.42) / 0.2) ** 2) - 0.16 * np.clip((rows - 0.72) / 0.28, 0, 1)
    px = (xs % sw).astype(np.float32)
    t = t + 0.18 * np.clip(1 - np.abs(px - 3.0) / 2.0, 0, 1)[None, :]
    # Worn rims top and bottom.
    t = t + 0.22 * np.clip(1 - rows * h / 9.0, 0, 1) + 0.1 * np.clip(1 - (1 - rows) * h / 7.0, 0, 1)
    rgb = hue_patches(rng, ramp(np.clip(t, 0, 1), WOOD_WARM), 0.1, 4, 3)
    seam = np.minimum(px, sw - px)
    k = np.clip(1.7 - seam, 0, 1)[None, :, None]
    rgb = rgb * (1 - k) + LINE * k
    # Shade under and beside the iron bands (the bands are geometry).
    for mid in BARREL_BANDS:
        d = (rows - mid) * h
        sh = 0.6 * np.clip(1 - np.abs(d) / 20.0, 0, 1) + 0.4 * np.clip(1 - np.abs(d - 16) / 10.0, 0, 1)
        rgb = rgb * (1 - np.clip(sh, 0, 0.8))[..., None]
    n = vnoise(rng, w, h, 7, 4) * 0.6 + vnoise(rng, w, h, 30, 14) * 0.4
    rgb = moss_on(rng, rgb, np.clip((n - 0.45) * 3.0, 0, 1) * np.clip((rows - 0.84) / 0.12, 0, 1))
    rgb[:2] = LINE
    rgb[-2:] = LINE
    return rgb


def polar(size):
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32)
    c = (size - 1) / 2.0
    x, y = (xx - c) / (c - 2.0), (yy - c) / (c - 2.0)
    return x, y, np.hypot(x, y), np.arctan2(y, x)


def paint_wheel(rng, size):
    x, y, r, a = polar(size)
    tv = wood_tone(rng, size, size, knots=0.5).T * 0.8 + 0.03
    planks = 4
    xs = np.arange(size)
    pw = size / planks
    idx = np.minimum((xs // pw).astype(int), planks - 1)
    t = tv + rng.uniform(-0.08, 0.08, planks)[idx][None, :]
    px = (xs % pw).astype(np.float32)
    t = t + 0.16 * np.clip(1 - np.abs(px - 3.0) / 2.0, 0, 1)[None, :]
    rgb = ramp(np.clip(t, 0, 1), WOOD)
    k = np.clip(1.7 - np.minimum(px, pw - px), 0, 1)[None, :, None]
    rgb = rgb * (1 - k) + LINE * k
    # Shade beside the tyre and the hub.
    rgb = rgb * (1 - 0.5 * np.clip((r - 0.66) / 0.16, 0, 1))[..., None]
    rgb = rgb * (1 - 0.5 * np.clip((0.36 - r) / 0.14, 0, 1))[..., None]
    px1 = 1.0 / (size / 2.0)

    def iron(mask, tone):
        nonlocal rgb
        col = ramp(np.clip(tone, 0, 1), IRON)
        m = np.clip(mask, 0, 1)[..., None]
        rgb = rgb * (1 - m) + col * m

    noise = vnoise(rng, size, size, 9, 9) * 0.16
    # Tyre: light on its upper left, a bright inner lip.
    tone = 0.32 + noise - 0.14 * (x + y) * 0.7 + 0.3 * np.clip(1 - np.abs(r - 0.845) / 0.02, 0, 1)
    iron((r - 0.82) / px1 + 0.5, tone)
    line = np.clip(1 - np.abs(r - 0.82) / (1.5 * px1), 0, 1)[..., None]
    rgb = rgb * (1 - line) + LINE * line
    for i in range(8):
        ang = math.tau * (i + 0.5) / 8
        c = (size - 1) / 2.0
        nail(rgb, c + math.cos(ang) * 0.91 * (c - 2), c + math.sin(ang) * 0.91 * (c - 2), 3.0)
    # Hub: a boss with a pin.
    tone = 0.42 + noise - 0.9 * (x + y) + 0.25 * np.clip(1 - np.abs(r - 0.2) / 0.025, 0, 1)
    iron((0.225 - r) / px1 + 0.5, tone)
    line = np.clip(1 - np.abs(r - 0.225) / (1.6 * px1), 0, 1)[..., None]
    rgb = rgb * (1 - line) + LINE * line
    iron((0.075 - r) / px1 + 0.5, 0.7 - 2.5 * (x + y))
    out = np.clip((r - 1.0) / px1 + 0.5, 0, 1)[..., None]
    return rgb * (1 - out) + IRON[0] * out


def paint_barrel_top(rng, size):
    x, y, r, a = polar(size)
    t = wood_tone(rng, size, size, knots=0.5) * 0.75 + 0.02
    planks = 4
    ys = np.arange(size)
    ph = size / planks
    py = (ys % ph).astype(np.float32)
    idx = np.minimum((ys // ph).astype(int), planks - 1)
    t = t + rng.uniform(-0.08, 0.08, planks)[idx][:, None] + 0.15 * np.clip(1 - np.abs(py - 3.0) / 2.0, 0, 1)[:, None]
    rgb = ramp(np.clip(t, 0, 1), WOOD)
    k = np.clip(1.6 - np.minimum(py, ph - py), 0, 1)[:, None, None]
    rgb = rgb * (1 - k) + LINE * k
    # The head sits deep: the rim throws a shadow on it from the upper left.
    shade = np.clip((r - 0.55) / 0.33, 0, 1) * (0.5 - 0.3 * (x + y))
    rgb = rgb * (1 - np.clip(shade, 0, 0.75))[..., None]
    # Stave ends around it, worn pale.
    ring = wood_tone(rng, size, size, knots=0.0) * 0.5 + 0.42 - 0.12 * (x + y)
    seams = np.abs(((a / math.tau * 16.0) % 1.0) - 0.5)
    col = ramp(np.clip(ring, 0, 1), WOOD_WARM)
    s = np.clip((seams - 0.44) / 0.04, 0, 1)[..., None]
    col = col * (1 - s) + LINE * s
    px1 = 1.0 / (size / 2.0)
    m = np.clip((r - 0.86) / px1 + 0.5, 0, 1)[..., None]
    rgb = rgb * (1 - m) + col * m
    line = np.clip(1 - np.abs(r - 0.86) / (1.6 * px1), 0, 1)[..., None]
    rgb = rgb * (1 - line) + LINE * line
    out = np.clip((r - 1.0) / px1 + 0.5, 0, 1)[..., None]
    return rgb * (1 - out) + LINE * out


def paint_log_end(rng, size):
    x, y, r, a = polar(size)
    warp = r * (1.0 + 0.08 * np.sin(a * 3.0 + 1.0) + 0.05 * np.sin(a * 5.0))
    t = 0.62 + 0.13 * np.sin(warp * 42.0) + 0.2 * (vnoise(rng, size, size, 6, 6) - 0.5) - 0.3 * np.clip(1 - r / 0.22, 0, 1)
    t = t - 0.12 * (x + y) * 0.7
    for _ in range(6):
        ang = rng.uniform(0, math.tau)
        d = np.abs(np.angle(np.exp(1j * (a - ang)))) * r
        t = t - 0.55 * np.clip(1 - d / (0.012 + 0.03 * r), 0, 1) * np.clip(r / 0.25, 0, 1) * (r < rng.uniform(0.6, 0.95))
    rgb = ramp(np.clip(brush(np.clip(t, 0, 1), 6.0, 0.4), 0, 1), WOOD_PALE)
    px1 = 1.0 / (size / 2.0)
    bark = ramp(0.25 + 0.5 * vnoise(rng, size, size, 20, 20), BARK)
    m = np.clip((r - 0.88) / px1 + 0.5, 0, 1)[..., None]
    rgb = rgb * (1 - m) + bark * m
    line = np.clip(1 - np.abs(r - 0.88) / (1.6 * px1), 0, 1)[..., None]
    rgb = rgb * (1 - line) + LINE * line
    out = np.clip((r - 1.0) / px1 + 0.5, 0, 1)[..., None]
    return rgb * (1 - out) + LINE * out


def paint_log(rng, w, h):
    """Around the log along x (wraps), along it down y. Peeled, cracked, with
    patches of bark left on."""
    t = wood_tone(rng, h, w, knots=1.4, cracks=1.6).T * 0.8 + 0.08
    fade = np.clip(1 - np.minimum(np.arange(w), w - 1 - np.arange(w)) / 40.0, 0, 1)[None, :]
    t = t * (1 - fade) + np.roll(t, w // 2, axis=1) * fade
    rows = np.arange(h, dtype=np.float32)[:, None] / (h - 1)
    rgb = hue_patches(rng, ramp(np.clip(t, 0, 1), WOOD_PALE), 0.1, 4, 2)
    n = vnoise(rng, w, h, 5, 3) * 0.65 + vnoise(rng, w, h, 24, 6) * 0.35
    bt = 0.2 + 0.7 * vnoise(rng, w, h, 60, 5) * (0.5 + 0.5 * vnoise(rng, w, h, 14, 3))
    bark = ramp(brush(np.clip(bt, 0, 1), 4.0), BARK)
    k = np.clip((n - 0.56) * 30.0, 0, 1)[..., None]
    rim = np.clip(1 - np.abs(n - 0.56) * 45.0, 0, 1)[..., None]
    rgb = rgb * (1 - k) + bark * k
    rgb = rgb * (1 - 0.7 * rim) + LINE * 0.7 * rim
    for mid in LOG_BANDS:
        d = (rows - mid) * h
        rgb = rgb * (1 - 0.6 * np.clip(1 - np.abs(d) / 16.0, 0, 1))[..., None]
    rgb = rgb * (1 - 0.5 * np.clip(1 - np.minimum(rows, 1 - rows) * h / 10.0, 0, 1))[..., None]
    return rgb


def paint_iron(rng, w, h, rivets=8):
    t = 0.34 + 0.3 * (vnoise(rng, w, h, w / 26, 3) - 0.5) + 0.16 * (vnoise(rng, w, h, w / 6, h / 3) - 0.5)
    rows = np.arange(h, dtype=np.float32)[:, None]
    t = t + 0.38 * np.clip(1 - np.abs(rows - 5.0) / 3.5, 0, 1) - 0.2 * np.clip((rows - h + 14) / 12.0, 0, 1)
    for _ in range(40):
        x0, y = rng.integers(0, w), rng.integers(8, h - 6)
        length = int(rng.uniform(8, 50))
        for i in range(length):
            t[y, (x0 + i) % w] += 0.18 * math.sin(math.pi * i / length)
    rgb = ramp(np.clip(brush(np.clip(t, 0, 1), 5.0, 0.5), 0, 1), IRON)
    rust = np.clip((vnoise(rng, w, h, w / 40, 2) - 0.6) * 4.0, 0, 1)[..., None]
    rgb = rgb * (1 - 0.6 * rust) + A(0.33, 0.16, 0.08) * 0.6 * rust
    rgb = outline_rows(rgb, 3)
    for i in range(rivets):
        nail(rgb, (i + 0.5) * w / rivets, h * 0.52, 5.0)
    return rgb


def paint_spike(size):
    """Base along the bottom, tip at the top: lit on the left."""
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32) / (size - 1)
    t = 0.3 + 0.55 * (1 - yy) + 0.25 * np.clip(1 - np.abs(xx - 0.38) / 0.12, 0, 1) - 0.25 * (xx > 0.5)
    return ramp(np.clip(brush(np.clip(t, 0, 1), 4.0, 0.5), 0, 1), IRON)


def paint_rope(rng, w, h):
    """The rope runs down y; round the rope along x. Both repeat."""
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    ph = (xx / w * 2.0 + yy / h * 6.0)
    s = 0.5 + 0.5 * np.sin(ph * math.tau)
    t = 0.3 + 0.5 * s + 0.2 * (vnoise(rng, w, h, 40, 60, True, True) - 0.5)
    rgb = ramp(np.clip(t, 0, 1), ROPE)
    k = np.clip((0.16 - s) * 8.0, 0, 1)[..., None]
    return rgb * (1 - k) + LINE * k


def paint_hay(rng, w, h):
    t = 0.45 + 0.5 * (vnoise(rng, w, h, w / 26, h / 5, False) - 0.5) + 0.3 * (vnoise(rng, w, h, 4, 3, False) - 0.5)
    for _ in range(1500):
        x, y = rng.uniform(0, w), rng.uniform(0, h)
        ang = rng.normal(0, 0.28)
        length = rng.uniform(14, 46)
        v = rng.choice((-0.3, 0.22, 0.32))
        dx, dy = math.cos(ang), math.sin(ang)
        for i in range(int(length)):
            xi, yi = int(x + dx * i), int(y + dy * i)
            if 0 <= xi < w and 0 <= yi < h:
                t[yi, xi] += v * math.sin(math.pi * i / length)
    return hue_patches(rng, ramp(np.clip(t, 0, 1), HAY), 0.1, 4, 2)


def paint_sack(rng, w, h):
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    t = 0.5 + 0.5 * (vnoise(rng, w, h, 5, 4) - 0.5) + 0.05 * np.sin(xx * 1.7) * np.sin(yy * 1.7)
    t = t + 0.18 * np.sin(xx / w * math.tau * 3.0 + 3.0 * vnoise(rng, w, h, 3, 3))
    t = t - 0.25 * np.clip((yy / h - 0.75) / 0.25, 0, 1) - 0.3 * np.clip(1 - np.abs(yy / h - 0.14) / 0.04, 0, 1)
    rgb = ramp(np.clip(brush(np.clip(t, 0, 1), 5.0, 0.5), 0, 1), SACK)
    # A patch with stitches.
    x0, y0, x1, y1 = int(w * 0.55), int(h * 0.4), int(w * 0.8), int(h * 0.68)
    rgb[y0:y1, x0:x1] = rgb[y0:y1, x0:x1] * A(1.12, 0.92, 0.8)
    for x in range(x0, x1, 7):
        rgb[y0 - 1:y0 + 2, x:x + 4] = LINE
        rgb[y1 - 1:y1 + 2, x:x + 4] = LINE
    for y in range(y0, y1, 7):
        rgb[y:y + 4, x0 - 1:x0 + 2] = LINE
        rgb[y:y + 4, x1 - 1:x1 + 2] = LINE
    return rgb


RUNES = {
    "othala": [((0.5, 0.0), (0.12, 0.36)), ((0.5, 0.0), (0.88, 0.36)), ((0.12, 0.36), (0.88, 1.0)),
               ((0.88, 0.36), (0.12, 1.0))],
    "raido": [((0.22, 0.0), (0.22, 1.0)), ((0.22, 0.0), (0.8, 0.26)), ((0.8, 0.26), (0.22, 0.52)),
              ((0.22, 0.52), (0.82, 1.0))],
    "tiwaz": [((0.5, 0.0), (0.5, 1.0)), ((0.5, 0.0), (0.1, 0.38)), ((0.5, 0.0), (0.9, 0.38))],
}


def seg_dist(xx, yy, a, b):
    ax, ay = a
    bx, by = b
    dx, dy = bx - ax, by - ay
    u = np.clip(((xx - ax) * dx + (yy - ay) * dy) / (dx * dx + dy * dy), 0, 1)
    return np.hypot(xx - ax - u * dx, yy - ay - u * dy)


def paint_banner(rng, w, h):
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    fold = np.sin(xx / w * math.tau * 4.0 + 2.5 * vnoise(rng, w, h, 3, 2, False) + yy / h * 1.5)
    t = 0.50 + 0.2 * fold + 0.3 * (vnoise(rng, w, h, 7, 5, False) - 0.5) + 0.1 * (vnoise(rng, w, h, 60, 50, False) - 0.5)
    t = t - 0.3 * np.clip(1 - yy / 26.0, 0, 1) - 0.3 * np.clip((yy - h * 0.8) / (h * 0.2), 0, 1)
    rgb = ramp(np.clip(brush(np.clip(t, 0, 1), 5.0, 0.55), 0, 1), RED)
    # Stains and wear.
    wear = np.clip((vnoise(rng, w, h, 9, 7, False) - 0.68) * 5.0, 0, 1)[..., None]
    rgb = rgb * (1 - 0.5 * wear) + A(0.16, 0.05, 0.05) * 0.5 * wear

    def gold(mask, shadow=None):
        nonlocal rgb
        if shadow is not None:
            rgb = rgb * (1 - 0.6 * np.clip(shadow, 0, 1)[..., None])
        g = 0.55 + 0.3 * (vnoise(rng, w, h, 30, 20, False) - 0.5) - 0.25 * (yy / h - 0.5) + 0.15 * fold
        col = ramp(np.clip(brush(np.clip(g, 0, 1), 4.0, 0.5), 0, 1), GOLD)
        m = np.clip(mask, 0, 1)[..., None]
        rgb = rgb * (1 - m) + col * m

    # Trim: a band inside the sides and the top, and a row of dots under it.
    inner = np.minimum(np.minimum(xx, w - 1 - xx), yy)
    gold(3.5 - np.abs(inner - 15.0) + 0.5)
    dots = np.hypot((xx % 24.0) - 12.0, yy - 34.0)
    gold((4.5 - dots + 0.5) * (xx > 24) * (xx < w - 24))

    def rune(name, cx, cy, rw, rh, thick):
        d = np.full((h, w), 1e9, np.float32)
        ds = np.full((h, w), 1e9, np.float32)
        for a, b in RUNES[name]:
            pa = (cx + (a[0] - 0.5) * rw, cy + (a[1] - 0.5) * rh)
            pb = (cx + (b[0] - 0.5) * rw, cy + (b[1] - 0.5) * rh)
            d = np.minimum(d, seg_dist(xx, yy, pa, pb))
            ds = np.minimum(ds, seg_dist(xx - 4, yy - 5, pa, pb))
        nonlocal rgb
        gold(thick - d + 0.5, thick + 2.0 - ds)
        e = np.clip(1 - np.abs(d - thick) / 1.6, 0, 1)[..., None] * 0.75
        rgb = rgb * (1 - e) + A(0.25, 0.10, 0.03) * e

    rune("othala", w * 0.5, h * 0.47, 100, 128, 9.0)
    rune("raido", w * 0.2, h * 0.44, 50, 84, 6.0)
    rune("tiwaz", w * 0.8, h * 0.44, 50, 84, 6.0)
    return rgb


BARREL_BANDS = (0.222, 0.778)  # down the barrel's side, 0 top .. 1 bottom
LOG_BANDS = (0.15, 0.85)


def atlas():
    rng = np.random.default_rng(31)
    img = np.zeros((ATLAS, ATLAS, 3), np.float32)

    def put(name, rgb):
        x0, y0, x1, y1 = REG[name]
        assert rgb.shape[:2] == (y1 - y0, x1 - x0), (name, rgb.shape)
        img[y0:y1, x0:x1] = rgb

    put("board0", paint_board(rng, 1024, 64, WOOD))
    put("board1", paint_board(rng, 1024, 64, WOOD_WARM, tone=0.03))
    put("board2", paint_board(rng, 1024, 64, WOOD_GREY))
    put("board3", paint_board(rng, 1024, 64, WOOD, moss=True))
    put("panel", paint_panel(rng, 1024, 128))
    put("crate_x", paint_crate(rng, 256, WOOD_WARM, True, False))
    put("crate_d", paint_crate(rng, 256, WOOD, False, True))
    put("barrel", paint_barrel(rng, 512, 256))
    put("banner", paint_banner(rng, 384, 256))
    put("wheel", paint_wheel(rng, 192))
    put("log_end", paint_log_end(rng, 128))
    put("barrel_top", paint_barrel_top(rng, 128))
    put("sack", paint_sack(rng, 192, 128))
    put("iron", paint_iron(rng, 384, 64))
    put("spike", paint_spike(64))
    put("log", paint_log(rng, 512, 192))
    put("rope", paint_rope(rng, 128, 192))
    put("hay", paint_hay(rng, 384, 128))
    rgba = np.ones((ATLAS, ATLAS, 4), np.float32)
    rgba[:, :, :3] = np.clip(img, 0, 1)  # byte images hold sRGB values as they are
    image = bpy.data.images.new("props_atlas", ATLAS, ATLAS, alpha=False)
    image.pixels.foreach_set(rgba[::-1].ravel())
    image.filepath_raw = os.path.join(TEX, "props_atlas.png")
    image.file_format = "PNG"
    image.save()
    print("wrote", image.filepath_raw)


# --- Geometry --------------------------------------------------------------

def V(*a):
    return np.array(a, float)


def unit(v):
    n = np.linalg.norm(v)
    return v / n if n > 1e-9 else v


def rot_z(a):
    c, s = math.cos(a), math.sin(a)
    return np.array([[c, -s, 0, 0], [s, c, 0, 0], [0, 0, 1, 0], [0, 0, 0, 1]], float)


def rot_x(a):
    c, s = math.cos(a), math.sin(a)
    return np.array([[1, 0, 0, 0], [0, c, -s, 0], [0, s, c, 0], [0, 0, 0, 1]], float)


def rot_y(a):
    c, s = math.cos(a), math.sin(a)
    return np.array([[c, 0, s, 0], [0, 1, 0, 0], [-s, 0, c, 0], [0, 0, 0, 1]], float)


def move(x, y, z):
    m = np.eye(4)
    m[:3, 3] = (x, y, z)
    return m


def scale(x, y, z):
    return np.diag([x, y, z, 1.0])


def full(name, pad=2.5):
    """UVs over a whole region: s right, t down, both 0..1."""
    x0, y0, x1, y1 = REG[name]
    return lambda s, t: ((x0 + pad + s * (x1 - x0 - 2 * pad)) / ATLAS,
                         1.0 - (y0 + pad + t * (y1 - y0 - 2 * pad)) / ATLAS)


def window(name, s0, t0, s1, t1, pad=2.5):
    f = full(name, pad)
    return lambda s, t: f(s0 + (s1 - s0) * s, t0 + (t1 - t0) * t)


def strip(name, u0, u1):
    """A stretch of a repeating strip: s along it (u0..u1), t across it."""
    _x0, y0, _x1, y1 = REG[name]
    return lambda s, t: (u0 + (u1 - u0) * s, 1.0 - (y0 + 1.0 + t * (y1 - y0 - 2.0)) / ATLAS)


def turned(f):
    return lambda s, t: f(t, 1.0 - s)


class Mesh:
    def __init__(self):
        self.verts = []
        self.faces = []
        self.uvs = []
        self.cols = []
        self.smooth = []

    def face(self, pts, uvs, col=1.0, away=None, smooth=False):
        """A polygon. `away`: a point the face must look away from."""
        pts = [np.asarray(p, float) for p in pts]
        cols = col if isinstance(col, list) else [col] * len(pts)
        cols = [float(c) for c in cols]
        uvs = list(uvs)
        if away is not None:
            n = np.cross(pts[1] - pts[0], pts[2] - pts[0])
            c = sum(pts) / len(pts)
            if np.dot(n, c - np.asarray(away, float)) < 0:
                pts, uvs, cols = pts[::-1], uvs[::-1], cols[::-1]
        i = len(self.verts)
        self.verts += pts
        self.faces.append(list(range(i, i + len(pts))))
        self.uvs.append(uvs)
        self.cols.append(cols)
        self.smooth.append(smooth)

    def add(self, other, mat=None):
        i = len(self.verts)
        for v in other.verts:
            self.verts.append((mat @ np.append(v, 1.0))[:3] if mat is not None else v)
        for f in other.faces:
            self.faces.append([k + i for k in f])
        self.uvs += [list(u) for u in other.uvs]
        self.cols += [list(c) for c in other.cols]
        self.smooth += other.smooth

    def normal(self, f):
        p = [self.verts[k] for k in f]
        n = np.zeros(3)
        for k in range(len(p)):
            a, b = p[k], p[(k + 1) % len(p)]
            n += np.cross(a, b)
        return unit(n)

    def light(self, ground=0.3):
        """Painted light: tops catch the sun, undersides are dark, the side
        towards the player keeps its colour, and feet stand in shade."""
        normals = [self.normal(f) for f in self.faces]
        soft = {}
        for f, n, s in zip(self.faces, normals, self.smooth):
            if s:
                for k in f:
                    key = tuple(np.round(self.verts[k], 4))
                    soft[key] = soft.get(key, np.zeros(3)) + n
        for f, n, s, cols in zip(self.faces, normals, self.smooth, self.cols):
            for i, k in enumerate(f):
                v = self.verts[k]
                nn = unit(soft[tuple(np.round(v, 4))]) if s else n
                side = 0.9 - 0.1 * nn[1] + 0.04 * nn[0]
                shade = side + (1.16 - side) * nn[2] if nn[2] > 0 else side + (0.55 - side) * -nn[2]
                if ground > 0.0:
                    shade *= 0.68 + 0.32 * smooth(min(1.0, max(0.0, v[2] / ground)))
                cols[i] *= shade

    def tris(self):
        return sum(len(f) - 2 for f in self.faces)


def beam(m, p0, p1, w, h, board="board0", edge=None, up=(0, 0, 1), seg=10.0, jit=0.008, tint=1.0,
         caps=(True, True), ends=0.84, point=None, skip=()):
    """A hewn timber from p0 to p1: w across, h along `up`. The corners wander
    a little and the colour changes along it. `point`: the last ring is
    narrowed to this share (a chamfered top). `skip`: faces left out
    (0 under, 1 right, 2 top, 3 left, seen along the beam with `up` up)."""
    p0, p1 = V(*p0), V(*p1)
    d = p1 - p0
    length = np.linalg.norm(d)
    d = d / length
    side = unit(np.cross(d, V(*up)))
    upv = np.cross(side, d)
    n = max(1, round(length / seg))
    stops = [length * i / n for i in range(n + 1)]
    if point is not None:
        stops.insert(-1, length - min(w, h) * 0.45)
    rings = []
    for i, at in enumerate(stops):
        last = i == len(stops) - 1
        k = rnd.uniform(0.9, 1.07) * tint * (ends if i == 0 or last else 1.0)
        f = point if (point is not None and last) else 1.0
        ring = [p0 + d * at + side * (sx * w / 2 * f + rnd.uniform(-jit, jit))
                + upv * (sz * h / 2 * f + rnd.uniform(-jit, jit))
                for sx, sz in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
        rings.append((ring, k, at))
    edge = edge or board
    for j in range(4):
        if j in skip:
            continue
        name = board if j in (0, 2) else edge
        across = w if j in (0, 2) else h
        _x0, y0, _x1, y1 = REG[name]
        per_m = min(0.7, (y1 - y0) / ATLAS / across)
        u0 = rnd.random()
        j2 = (j + 1) % 4
        for (ra, ka, la), (rb, kb, lb) in zip(rings, rings[1:]):
            f = strip(name, u0 + la * per_m, u0 + lb * per_m)
            t0, t1 = (1.0, 0.0) if j == 1 else (0.0, 1.0)
            mid = (sum(ra) + sum(rb)) / 8.0
            m.face([ra[j], ra[j2], rb[j2], rb[j]], [f(0, t0), f(0, t1), f(1, t1), f(1, t0)],
                   [ka, ka, kb, kb], away=mid)
    centre = (p0 + p1) / 2
    for flag, (ring, k, _at) in zip(caps, (rings[0], rings[-1])):
        if flag:
            u0 = rnd.random()
            f = strip(board, u0, u0 + 0.03)
            m.face(ring, [f(0, 0.3), f(1, 0.3), f(1, 0.7), f(0, 0.7)], k * 0.8, away=centre)


def lathe(m, prof, segs, uvf, away=None, smooth=True, wobble=0.0):
    """prof: [(radius, z, t, colour)] turned about Z; s runs round it, from a
    seam at the back (+Y)."""
    wob = [[1.0 + rnd.uniform(-wobble, wobble) for _ in range(segs)] for _ in prof]
    rings = []
    for (r, z, t, c), wb in zip(prof, wob):
        rings.append(([(r * wb[k] * math.cos(math.pi / 2 + math.tau * k / segs),
                        r * wb[k] * math.sin(math.pi / 2 + math.tau * k / segs), z) for k in range(segs)], z, t, c))
    for (lo, zl, tl, cl), (hi, zh, th, ch) in zip(rings, rings[1:]):
        for k in range(segs):
            k2 = (k + 1) % segs
            s0, s1 = k / segs, (k + 1) / segs
            m.face([lo[k], lo[k2], hi[k2], hi[k]], [uvf(s0, tl), uvf(s1, tl), uvf(s1, th), uvf(s0, th)],
                   [cl, cl, ch, ch], away=away if away is not None else (0, 0, (zl + zh) / 2), smooth=smooth)


def disc(m, r, z, segs, uvf, up=True, col=1.0, rho=1.0):
    """A flat round face about Z; the picture's middle is the axis and `rho`
    of its half width is the rim."""
    pts = [(r * math.cos(math.pi / 2 + math.tau * k / segs), r * math.sin(math.pi / 2 + math.tau * k / segs), z)
           for k in range(segs)]
    uvs = [uvf(0.5 + 0.5 * rho * p[0] / r, 0.5 - 0.5 * rho * p[1] / r) for p in pts]
    m.face(pts, uvs, col, away=(0, 0, z - (1 if up else -1)))


def planar(uvf, r, rho=1.0):
    return lambda p: uvf(0.5 + 0.5 * rho * p[0] / r, 0.5 - 0.5 * rho * p[1] / r)


def annulus(m, r0, z0, r1, z1, segs, uvf, r_tex, away, col=1.0, smooth=False):
    """A ring from (r0, z0) to (r1, z1), its picture laid flat from above."""
    pf = planar(uvf, r_tex)
    ang = [math.pi / 2 + math.tau * k / segs for k in range(segs)]
    a = [(r0 * math.cos(t), r0 * math.sin(t), z0) for t in ang]
    b = [(r1 * math.cos(t), r1 * math.sin(t), z1) for t in ang]
    for k in range(segs):
        k2 = (k + 1) % segs
        pts = [a[k], a[k2], b[k2], b[k]]
        m.face(pts, [pf(p) for p in pts], col, away=away, smooth=smooth)


def box(m, lo, hi, tex, skip=("-z",), col=1.0):
    """An upright box. tex: {face: uv function}, with "side" and "all" as
    fallbacks. On the sides s runs to the right and t down; on top s runs
    along x and t towards the player."""
    x0, y0, z0 = lo
    x1, y1, z1 = hi
    quads = {
        "-y": [(x0, y0, z1), (x1, y0, z1), (x1, y0, z0), (x0, y0, z0)],
        "+y": [(x1, y1, z1), (x0, y1, z1), (x0, y1, z0), (x1, y1, z0)],
        "+x": [(x1, y0, z1), (x1, y1, z1), (x1, y1, z0), (x1, y0, z0)],
        "-x": [(x0, y1, z1), (x0, y0, z1), (x0, y0, z0), (x0, y1, z0)],
        "+z": [(x0, y1, z1), (x1, y1, z1), (x1, y0, z1), (x0, y0, z1)],
        "-z": [(x0, y0, z0), (x1, y0, z0), (x1, y1, z0), (x0, y1, z0)],
    }
    centre = ((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2)
    for name, pts in quads.items():
        if name in skip:
            continue
        f = tex.get(name) or (tex.get("side") if name[1] in "xy" else None) or tex["all"]
        m.face(pts, [f(0, 0), f(1, 0), f(1, 1), f(0, 1)], col, away=centre)


def run_of(name, length, across):
    """A stretch of a repeating strip for a face `length` long and `across` wide."""
    _x0, y0, _x1, y1 = REG[name]
    u0 = rnd.random()
    return strip(name, u0, u0 + length * (y1 - y0) / ATLAS / across)


def export(name, m):
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    for me in list(bpy.data.meshes):
        bpy.data.meshes.remove(me)
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in m.verts], [], m.faces)
    uv = me.uv_layers.new(name="UVMap")
    col = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
    li = 0
    for fi, poly in enumerate(me.polygons):
        poly.use_smooth = m.smooth[fi]
        for k in range(len(m.faces[fi])):
            uv.data[li].uv = m.uvs[fi][k]
            c = min(1.0, max(0.0, m.cols[fi][k] * 0.5))
            col.data[li].color = (c, c, c, 1.0)
            li += 1
    me.color_attributes.active_color = col
    me.color_attributes.render_color_index = 0
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(obj)
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    path = os.path.join(OUT, name + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_format="GLB", export_yup=True,
                              export_apply=True, export_materials="NONE", export_vertex_color="ACTIVE",
                              export_active_vertex_color_when_no_material=True, export_normals=True,
                              export_texcoords=True)
    lo = np.min(np.array(m.verts), axis=0)
    hi = np.max(np.array(m.verts), axis=0)
    print("wrote %s: %d tris, x %.2f..%.2f, y %.2f..%.2f, z %.2f..%.2f"
          % (name, m.tris(), lo[0], hi[0], lo[1], hi[1], lo[2], hi[2]))


# --- Parts -----------------------------------------------------------------

def barrel_mesh(segs=12):
    """Radius 0.45 at the belly, 0.9 tall, centred on its middle, axis Z."""
    m = Mesh()
    hz, r_end, r_mid, r_in, deep = 0.45, 0.37, 0.45, 0.325, 0.04

    def radius(z):
        return r_end + (r_mid - r_end) * (1.0 - (z / hz) ** 2)

    side = full("barrel", 1.0)
    light = {-hz: 0.86, -0.25: 0.96, 0.0: 1.06, 0.25: 1.04, hz: 0.98}
    lathe(m, [(radius(z), z, 0.5 - z / (2 * hz), light[z]) for z in (-hz, -0.25, 0.0, 0.25, hz)], segs, side)
    iron = full("iron", 3.0)
    for t in BARREL_BANDS:
        z = hz - t * 2 * hz
        lathe(m, [(radius(z - 0.05) + 0.014, z - 0.05, 1.0, 1.0), (radius(z + 0.05) + 0.014, z + 0.05, 0.0, 1.05)],
              segs, iron)
    top = full("barrel_top", 2.0)
    for s in (1.0, -1.0):
        z = s * hz
        annulus(m, r_end, z, r_in, z, segs, top, r_end, (0, 0, z - s))
        annulus(m, r_in, z, r_in, z - s * deep, segs, top, r_end, (r_in * 3, 0, z))
        disc(m, r_in, z - s * deep, segs, top, up=s > 0, rho=0.84)
    return m


def crate_mesh(sx, sy, sz, front="crate_x", side="crate_d", fw=0.11, boards=("board0", "board1")):
    """A crate standing on z = 0, centred in x and y: planked faces behind a
    frame of timbers. No back, no bottom."""
    m = Mesh()
    i = fw * 0.32
    box(m, (-sx / 2 + i, -sy / 2 + i, i), (sx / 2 - i, sy / 2 - i, sz - i),
        {"-y": full(front), "side": full(side), "+z": full(side)}, skip=("-z", "+y"))
    ex, ey = (sx - fw) / 2, (sy - fw) / 2
    for dx in (-1, 1):
        for dy in (-1, 1):
            beam(m, (dx * ex, dy * ey, 0), (dx * ex, dy * ey, sz), fw, fw, boards[0], up=(0, -1, 0),
                 caps=(False, True), jit=0.006)
    for z in (fw / 2, sz - fw / 2):
        for dy in (-1, 1):
            if dy == 1 and z < sz / 2:
                continue
            beam(m, (-sx / 2 + fw, dy * ey, z), (sx / 2 - fw, dy * ey, z), fw, fw, boards[1], up=(0, 0, 1),
                 caps=(False, False), jit=0.006)
        for dx in (-1, 1):
            beam(m, (dx * ex, -sy / 2 + fw, z), (dx * ex, sy / 2 - fw, z), fw, fw, boards[1], up=(0, 0, 1),
                 caps=(False, False), jit=0.006)
    return m


def sack_mesh(segs=8):
    """A tied sack slumped on z = 0, about 0.55 tall."""
    m = Mesh()
    tex = full("sack", 3.0)
    prof = [(0.26, 0.0, 1.0, 0.75), (0.34, 0.12, 0.8, 0.95), (0.33, 0.3, 0.5, 1.05), (0.2, 0.44, 0.24, 1.05),
            (0.075, 0.5, 0.14, 0.8), (0.13, 0.57, 0.02, 1.05)]
    lathe(m, prof, segs, tex, wobble=0.07)
    disc(m, 0.13, 0.57, segs, window("sack", 0.1, 0.02, 0.3, 0.12), col=0.9)
    return m


def wheel_mesh(r=0.42, t=0.12, segs=12):
    """A plank wheel with an iron tyre and hub, axis Z, its face at z = t / 2."""
    m = Mesh()
    disc(m, r, t / 2, segs, full("wheel", 2.0))
    iron = full("iron", 3.0)
    lathe(m, [(r, -t / 2, 0.75, 0.8), (r, t / 2, 0.25, 1.0)], segs, iron)
    lathe(m, [(0.095, t / 2, 0.75, 0.9), (0.08, t / 2 + 0.07, 0.3, 1.05)], 6, window("iron", 0.0, 0.0, 0.3, 1.0))
    disc(m, 0.08, t / 2 + 0.07, 6, full("wheel", 2.0), rho=0.19)
    return m


def hay_mesh(wid, length, z0, z1):
    m = Mesh()
    tex = full("hay", 3.0)

    def ring(hw, hl, z, cut, jit):
        pts = [(hw - cut, -hl), (hw, -hl + cut), (hw, hl - cut), (hw - cut, hl), (-hw + cut, hl), (-hw, hl - cut),
               (-hw, -hl + cut), (-hw + cut, -hl)]
        return [(x + rnd.uniform(-jit, jit), y + rnd.uniform(-jit, jit), z) for x, y in pts]

    hw, hl = wid / 2, length / 2
    rings = [(ring(hw - 0.1, hl - 0.1, z0, 0.08, 0.0), 0.62), (ring(hw + 0.03, hl + 0.03, z0 + 0.26, 0.14, 0.03), 0.98),
             (ring(hw - 0.01, hl - 0.01, z1 - 0.12, 0.2, 0.03), 1.04), (ring(hw - 0.15, hl - 0.15, z1, 0.22, 0.02), 1.08)]

    def uv(p, k):
        along = (p[1] + hl) / length if k in (1, 5) else (p[0] + hw) / wid
        return tex(min(1.0, max(0.0, along)), min(1.0, max(0.0, (z1 - p[2]) / (z1 - z0))))

    for (lo, cl), (hi, ch) in zip(rings, rings[1:]):
        for k in range(8):
            k2 = (k + 1) % 8
            pts = [lo[k], lo[k2], hi[k2], hi[k]]
            m.face(pts, [uv(p, k) for p in pts], [cl, cl, ch, ch], away=(0, 0, (z0 + z1) / 2), smooth=True)
    top = rings[-1][0]
    m.face(top, [tex((p[0] + hw) / wid, (p[1] + hl) / length) for p in top], 1.08, away=(0, 0, z0))
    return m


def ribbon(m, pts, normals, width, along, tex="rope", col=1.0):
    """A flat strap through the points, lying on a surface with these normals."""
    f = full(tex, 1.0)
    run = 0.0
    rows = []
    for i, (p, n) in enumerate(zip(pts, normals)):
        p, n = V(*p), unit(V(*n))
        if i > 0:
            run += np.linalg.norm(p - V(*pts[i - 1]))
        a = unit(V(*along))
        rows.append((p + n * 0.012 - a * width / 2, p + n * 0.012 + a * width / 2, run, p - n))
    for (a0, a1, ra, ia), (b0, b1, rb, ib) in zip(rows, rows[1:]):
        m.face([a0, a1, b1, b0], [f(0.1, ra * 1.2 % 1.0), f(0.9, ra * 1.2 % 1.0), f(0.9, ra * 1.2 % 1.0 + (rb - ra) * 1.2),
                                  f(0.1, ra * 1.2 % 1.0 + (rb - ra) * 1.2)], col, away=(ia + ib) / 2)


def wagon_body(wid=2.0, length=3.0, height=1.8):
    """A hay cart standing along Y: bed, plank sides, posts, a load of hay
    flat on top at `height`, four wheels on the X sides. `wid` is the body;
    the wheels stand 0.15 further out on each side."""
    m = Mesh()
    hw, hl = wid / 2, length / 2
    bed0, bed1, wall1 = 0.5, 0.64, 1.24
    box(m, (-hw + 0.03, -hl + 0.02, bed0), (hw - 0.03, hl - 0.02, bed1),
        {"-y": run_of("board2", wid, 0.14), "+y": run_of("board2", wid, 0.14), "side": run_of("board2", length, 0.14)},
        skip=("-z", "+z"), col=0.85)
    th = 0.07
    for s in (-1, 1):
        x0, x1 = sorted((s * hw, s * (hw - th)))
        box(m, (x0, -hl, bed1), (x1, hl, wall1),
            {"side": run_of("panel", length, 0.6), "+z": turned(run_of("board1", length, th * 2.0)),
             "-y": run_of("board1", th, 0.6), "+y": run_of("board1", th, 0.6)},
            skip=("-z", "-x" if s > 0 else "+x"))
        y0, y1 = sorted((s * hl, s * (hl - th)))
        box(m, (-hw + th, y0, bed1), (hw - th, y1, wall1),
            {"side": run_of("panel", wid, 0.6), "+z": run_of("board1", wid, th * 2.0)},
            skip=("-z", "-x", "+x", "-y" if s > 0 else "+y"))
    posts = [(sx * (hw + 0.012), sy * (hl + 0.012)) for sx in (-1, 1) for sy in (-1, 1)]
    if length > 2.6:
        posts += [(-hw - 0.012, 0.0), (hw + 0.012, 0.0)]
    for x, y in posts:
        beam(m, (x, y, 0.42), (x, y, 1.36), 0.11, 0.11, "board0", up=(0, -1, 0), caps=(False, True), point=0.7)
    m.add(hay_mesh(wid - 2 * th, length - 2 * th, wall1 - 0.1, height))
    # Ropes over the load.
    top_w = (wid - 2 * th) / 2 - 0.15
    for y in ((-hl * 0.5, hl * 0.5) if length > 2.6 else (-hl * 0.42, hl * 0.42)):
        side = (wid - 2 * th) / 2
        pts = [(-side + 0.02, y, wall1), (-side - 0.03, y, wall1 + 0.16), (-side + 0.01, y, height - 0.12),
               (-top_w, y, height), (top_w, y, height), (side - 0.01, y, height - 0.12), (side + 0.03, y, wall1 + 0.16),
               (side - 0.02, y, wall1)]
        nrm = [(-1, 0, 0), (-1, 0, 0.2), (-1, 0, 0.6), (-0.3, 0, 1), (0.3, 0, 1), (1, 0, 0.6), (1, 0, 0.2), (1, 0, 0)]
        ribbon(m, pts, nrm, 0.06, (0, 1, 0))
    # Axles and wheels.
    wheel_y = hl - 0.6 if length > 2.6 else hl - 0.5
    for y in (-wheel_y, wheel_y):
        beam(m, (-hw - 0.02, y, 0.42), (hw + 0.02, y, 0.42), 0.1, 0.1, "board0", caps=(False, False), tint=0.75)
        for s in (-1, 1):
            turn = rot_z(rnd.uniform(0, math.tau))
            face = rot_y(s * math.pi / 2)
            m.add(wheel_mesh(), move(s * (hw + 0.09), y, 0.42) @ face @ turn)
    return m


# --- Props -----------------------------------------------------------------

def barrel():
    """Jump over. Centred on its middle (the game lifts it 0.45 m; lying, it
    is spun about its own axis), so no painted light."""
    export("barrel", barrel_mesh())


def log():
    """The rolling obstacle: a spiked log along X, centred on its axis. The
    wood is 0.35 in radius and the spikes reach 0.47, as far as it hits."""
    m = Mesh()
    r, half = 0.35, 0.8
    tex = full("log", 1.0)
    prof = [(r * 0.86, -half, 0.0, 0.8), (r, -half + 0.05, 0.03, 0.95), (r * 1.03, -0.3, 0.31, 1.03),
            (r * 0.98, 0.3, 0.69, 1.03), (r, half - 0.05, 0.97, 0.95), (r * 0.86, half, 1.0, 0.8)]
    lathe(m, prof, 10, tex, wobble=0.035)
    end = full("log_end", 2.0)
    disc(m, r * 0.86, half, 10, end, up=True, rho=0.9)
    disc(m, r * 0.86, -half, 10, end, up=False, rho=0.9)
    iron = full("iron", 3.0)
    for t in LOG_BANDS:
        z = -half + t * 2 * half
        lathe(m, [(r + 0.022, z - 0.055, 1.0, 0.95), (r + 0.022, z + 0.055, 0.0, 1.05)], 10, iron)
    spike = full("spike", 2.0)
    for ring, z in enumerate((-0.56, -0.19, 0.19, 0.56)):
        for k in range(5):
            a = math.tau * (k + 0.5 * (ring % 2)) / 5 + 0.2
            out = V(math.cos(a), math.sin(a), 0.0)
            tang = V(-math.sin(a), math.cos(a), 0.0)
            base = out * (r + 0.01) + V(0, 0, z)
            tip = out * 0.47 + V(0, 0, z)
            b = 0.05
            corners = [base + tang * b, base + V(0, 0, b), base - tang * b, base - V(0, 0, b)]
            for i in range(4):
                c0, c1 = corners[i], corners[(i + 1) % 4]
                lit = i in (0, 1)
                s0 = 0.05 if lit else 0.55
                m.face([c0, c1, tip], [spike(s0, 1.0), spike(s0 + 0.4, 1.0), spike(s0 + 0.2, 0.0)],
                       1.1 if lit else 0.85, away=base)
    out_m = Mesh()
    out_m.add(m, rot_y(math.pi / 2))
    export("log", out_m)


def fence():
    """Hurdle to jump: 2.2 wide, 0.8 high, 0.3 deep, standing on the deck."""
    m = Mesh()
    for x, lean, top in ((-0.93, -0.025, 0.8), (0.04, 0.01, 0.76), (0.93, 0.03, 0.8)):
        beam(m, (x, 0.03, 0.0), (x + lean, 0.03, top), 0.14, 0.13, "board0", up=(0, -1, 0), seg=0.45, jit=0.012,
             caps=(False, True), point=0.6)
    for z, dz, board, w in ((0.2, 0.025, "board2", 0.13), (0.43, -0.03, "board1", 0.12), (0.655, 0.015, "board3", 0.13)):
        beam(m, (-1.1, -0.065, z - dz), (1.1, -0.065, z + dz), 0.055, w, board, edge=board, up=(0, 0, 1), seg=0.75,
             jit=0.012)
    for x in (-0.93, 0.93):
        beam(m, (x, -0.15, 0.0), (x, 0.0, 0.3), 0.08, 0.07, "board0", up=(0, -1, 0), caps=(False, False))
        beam(m, (x, 0.15, 0.0), (x, 0.06, 0.3), 0.08, 0.07, "board0", up=(0, 1, 0), caps=(False, False))
    m.light(0.2)
    export("fence", m)


def banner():
    """Slide under: a rune banner on a crossbar between two posts. Nothing
    solid below 1.1 m but the posts at the lane's edges."""
    m = Mesh()
    for s in (-1, 1):
        x = s * 1.115
        beam(m, (x, 0.0, 0.0), (x, 0.0, 2.74), 0.15, 0.15, "board0", up=(0, -1, 0), seg=0.95, jit=0.014,
             caps=(False, True), point=0.55)
        beam(m, (x, -0.26, 0.0), (x, -0.02, 0.5), 0.09, 0.08, "board2", up=(0, -1, 0), caps=(False, False))
        beam(m, (x, 0.26, 0.0), (x, 0.02, 0.5), 0.09, 0.08, "board2", up=(0, 1, 0), caps=(False, False))
        # Rope lashing where the crossbar meets the post.
        rope = full("rope", 1.0)
        lo, hi = (x - 0.1, -0.2, 2.42), (x + 0.1, 0.1, 2.6)
        box(m, lo, hi, {"all": window("rope", 0.0, 0.0, 1.0, 0.6, 1.0)}, skip=("-z", "+y"))
    beam(m, (-1.19, -0.125, 2.5), (1.19, -0.125, 2.52), 0.11, 0.11, "board1", seg=0.8, jit=0.012)
    # The cloth: waved, its lower edge cut in points.
    tex = full("banner", 3.0)
    cols = 8
    left, right, top, low = -0.97, 0.97, 2.47, 1.1
    rows = []
    for f in (0.0, 0.45, 1.0):
        row = []
        for i in range(cols + 1):
            x = left + (right - left) * i / cols
            bottom = low if i % 2 == 1 else low + 0.24
            if i in (0, cols):
                bottom = low + 0.1
            z = top + (bottom - top) * f
            y = -0.13 - 0.045 * math.sin(i * 1.7 + 0.6) * (0.25 + 0.75 * f) - 0.02 * f
            row.append((x, y, z))
        rows.append(row)
    for (a, fa), (b, fb) in zip(zip(rows, (1.0, 1.02, 0.94)), zip(rows[1:], (1.02, 0.94))):
        for i in range(cols):
            pts = [a[i], a[i + 1], b[i + 1], b[i]]
            uvs = [tex((p[0] - left) / (right - left), (top - p[2]) / (top - low)) for p in pts]
            m.face(pts, uvs, [fa, fa, fb, fb], away=(0, 5, 1.8), smooth=True)
    m.light(0.25)
    export("banner", m)


def crates():
    """A block: 2.2 wide, 2.5 high, 1.5 deep. Three crates, a barrel and a sack."""
    m = Mesh()
    m.add(crate_mesh(1.12, 1.4, 1.3, "crate_x", "crate_d"), move(-0.53, 0.0, 0.0) @ rot_z(0.03))
    m.add(crate_mesh(1.0, 1.3, 1.1, "crate_d", "crate_x", boards=("board2", "board0")),
          move(0.57, 0.03, 0.0) @ rot_z(-0.05))
    m.add(crate_mesh(1.04, 1.22, 1.17, "crate_d", "crate_x", boards=("board0", "board3")),
          move(-0.5, 0.06, 1.3) @ rot_z(0.13))
    m.light(0.35)
    extra = Mesh()
    extra.add(barrel_mesh(), move(0.58, -0.02, 1.1 + 0.45) @ rot_z(0.7))
    extra.add(sack_mesh(), move(0.6, 0.0, 2.0 - 0.035) @ rot_z(0.4) @ scale(1.0, 0.9, 0.86))
    extra.light(0.0)
    m.add(extra)
    export("crates", m)


def cart():
    """Run up it: a hay cart 1.8 high from y = -1.5 to 1.5, and a plank ramp
    from the deck 4.5 m before its middle up to its top."""
    m = wagon_body(2.0, 3.0, 1.8)
    a, b = V(0, -4.5, 0.0), V(0, -1.5, 1.8)
    d = unit(b - a)
    nrm = V(0, -d[2], d[1])
    for x in (-0.5, 0.5):
        off = V(x, 0, 0) - nrm * 0.035
        beam(m, a + off, b + off, 0.98, 0.07, "panel", edge="board0", up=tuple(nrm), seg=1.2, jit=0.012)
    for x in (-0.82, 0.82):
        off = V(x, 0, 0) - nrm * 0.14
        beam(m, a + off + d * 0.3, b + off - d * 0.1, 0.1, 0.14, "board2", up=tuple(nrm), caps=(True, False), tint=0.8)
    for f in (0.1, 0.3, 0.5, 0.7, 0.9):
        c = a + (b - a) * f + nrm * 0.018
        beam(m, c + V(-1.0, 0, 0), c + V(1.0, 0, 0), 0.08, 0.036, "board1", up=tuple(nrm), jit=0.006)
    # Trestle under the middle of the ramp.
    for x in (-0.82, 0.82):
        beam(m, (x, -3.0, 0.0), (x, -3.0, 0.72), 0.11, 0.11, "board0", up=(0, -1, 0), caps=(False, False))
    beam(m, (-0.95, -3.0, 0.38), (0.95, -3.0, 0.42), 0.06, 0.1, "board2", up=(0, 0, 1))
    # Boards laid over the hay, on from the ramp.
    for x in (-0.5, 0.5):
        beam(m, (x, -1.52, 1.795), (x + rnd.uniform(-0.04, 0.04), 1.3, 1.795), 0.9, 0.05, "panel", edge="board0",
             seg=1.5, jit=0.01)
    m.light(0.3)
    export("cart", m)


def wall_cart():
    """As the cart, but a high plank wall with iron straps faces the player."""
    m = wagon_body(2.0, 3.0, 1.8)
    y = -1.57
    for i in range(5):
        x = -0.88 + i * 0.44
        top = 2.0 + rnd.uniform(-0.07, 0.06)
        beam(m, (x, y, 0.1), (x + rnd.uniform(-0.015, 0.015), y, top), 0.42, 0.07,
             ("board0", "board2", "board1", "board0", "board3")[i], up=(0, -1, 0), seg=1.0, jit=0.012,
             caps=(False, True), skip=(0,))
    for z in (0.55, 1.6):
        _x0, y0, _x1, y1 = REG["iron"]
        box(m, (-1.1, y - 0.065, z - 0.07), (1.1, y - 0.03, z + 0.07),
            {"all": window("iron", 0.0, 0.0, 1.0, 1.0, 3.0), "+z": window("iron", 0.0, 0.05, 1.0, 0.3, 3.0),
             "+x": window("iron", 0.0, 0.0, 0.05, 1.0, 3.0), "-x": window("iron", 0.0, 0.0, 0.05, 1.0, 3.0)},
            skip=("-z", "+y"))
    beam(m, (-0.95, y - 0.06, 0.68), (0.95, y - 0.06, 1.47), 0.05, 0.15, "board1", up=(0, 0, 1), jit=0.008)
    m.light(0.3)
    export("wall_cart", m)


def wagon():
    """Rolls sideways into one lane: 2.2 along X, 2.3 deep with its wheels
    (they turn about Y), 1.8 high."""
    body = wagon_body(2.0, 2.2, 1.8)
    m = Mesh()
    m.add(body, rot_z(math.pi / 2))
    m.light(0.3)
    export("wagon", m)


# --- Road texture ---------------------------------------------------------

ROAD_WOOD = (0.62, 0.42, 0.24)
ROAD_IRON = (0.22, 0.2, 0.2)


def road_texture():
    """Planks across the road: 512 px across 3 m of road (one lane each third),
    1024 px along 2 m, six planks with dark gaps, grain and nails."""
    w, h = 512, 1024
    rng = np.random.default_rng(7)
    img = np.zeros((h, w, 3), np.float32)
    base = np.array(ROAD_WOOD) * 1.05
    planks = 6
    ph = h // planks
    xs = np.arange(w)[None, :]
    for p in range(planks):
        tint = base * rng.uniform(0.82, 1.12) + rng.uniform(-0.03, 0.03, 3)
        y0 = p * ph
        ys = np.arange(ph)[:, None]
        grain = (np.sin(xs * rng.uniform(0.02, 0.05) + np.sin(ys * 0.11 + xs * 0.007) * 2.5
                        + rng.uniform(0, 6)) * 0.5 + 0.5)
        grain = grain * 0.12 + rng.normal(0, 0.025, (ph, w))
        block = tint[None, None, :] * (0.94 + grain[:, :, None] - 0.06)
        # Joints in different places on each plank (two joints per plank).
        for jx in rng.integers(0, w, 2):
            block[:, max(0, jx - 2):jx + 2] *= 0.62
        # Gap at the top of each plank and a soft edge under it.
        block[:5] *= 0.5
        block[5:12] *= np.linspace(0.75, 1.0, 7)[:, None, None]
        block[-6:] *= np.linspace(1.0, 0.8, 6)[:, None, None]
        img[y0:y0 + ph] = block
        for nx in (24, w - 24, w // 3, 2 * w // 3):
            for ny in (y0 + 26, y0 + ph - 20):
                img[ny - 3:ny + 3, nx - 3:nx + 3] = np.array(ROAD_IRON) * 1.3
    img = np.clip(img, 0, 1)
    image = bpy.data.images.new("road_planks", w, h, alpha=False)
    rgba = np.ones((h, w, 4), np.float32)
    rgba[:, :, :3] = img  # byte images hold sRGB values as they are
    image.pixels.foreach_set(rgba[::-1].ravel())
    image.filepath_raw = os.path.join(TEX, "road_planks.png")
    image.file_format = "PNG"
    image.save()
    print("wrote", image.filepath_raw)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    os.makedirs(TEX, exist_ok=True)
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if "models" not in args:
        atlas()
    if "atlas" not in args:
        for build in (barrel, log, fence, banner, crates, cart, wall_cart, wagon):
            build()
    if "road" in args:
        road_texture()
