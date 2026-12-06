"""Paints the ground of each 2D level as one unique picture (no tiles), for
scripts/platformer/pf_batch.gd's LEVEL band:

  textures/pf/lv_<theme>.png   the cells of the level that have paint in
                               them, 56 px a metre, packed side by side
  scripts/platformer/pf_levels.gd   where each cell went (PfLevels)

The level's solid cells (scripts/platformer/levels.gd) are cut out of big
paintings of rock, masonry, log walls or hull (art/generated/pf/mat_*.png,
painted by tools/comfy/pf_paint.py) with an irregular, inked edge; the tops
get painted strips of turf, moss or rail that hang over the edge; and the
morning light (warm from the upper left, cool in the depths) is painted in.
Where you stand is never moved: the top of every floor stays a level line.

Run:  python tools/make_pf_levels.py [theme ...]   (needs Pillow and numpy)
"""
import os
import re
import sys

import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import make_env_textures as env  # noqa: E402
from make_env_textures import smooth  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
SRC = os.path.join(ROOT, "art", "generated", "pf")
OUT = os.path.join(ROOT, "textures", "pf")

PX = 56  ## pixels a metre
WIN = 2048  ## pixels a window is wide
WINDOWS = 4
ROWS = 18  ## metres a window is tall
BELOW = 2  ## rows of ground painted below the level's bottom row
MARGIN = 5  ## metres painted before the level's first column and after its last
W, H = WIN * WINDOWS, ROWS * PX
INK = np.array((0.09, 0.06, 0.05), np.float32)


# --- Small tools -----------------------------------------------------------------

def box(a, r, axis):
    """Box blur of radius r pixels along an axis."""
    if r < 1:
        return a
    pad = [(0, 0)] * a.ndim
    pad[axis] = (r + 1, r)
    c = np.cumsum(np.pad(a, pad, mode="edge"), axis=axis, dtype=np.float64)
    n = a.shape[axis]
    hi = np.take(c, range(2 * r + 1, 2 * r + 1 + n), axis=axis)
    lo = np.take(c, range(0, n), axis=axis)
    return ((hi - lo) / (2 * r + 1)).astype(np.float32)


def blur(a, sigma):
    """Close to a Gaussian blur: three box blurs each way."""
    r = max(1, int(round(sigma * 0.95)))
    for _ in range(3):
        a = box(box(a, r, 0), r, 1)
    return a


def field(rng, cell, h=H, w=W):
    """Smooth noise 0..1 with features `cell` pixels across."""
    g = rng.random((h // cell + 3, w // cell + 3)).astype(np.float32)
    im = Image.fromarray(g, "F").resize(((w // cell + 3) * cell, (h // cell + 3) * cell), Image.BICUBIC)
    return np.clip(np.asarray(im)[cell:cell + h, cell:cell + w], 0, 1)


def levels():
    """{theme: rows, bottom row first} from levels.gd."""
    src = open(os.path.join(ROOT, "scripts", "platformer", "levels.gd"), encoding="utf-8").read()
    out = {}
    for m in re.finditer(r'"theme":\s*"(\w+)".*?"map":\s*"""(.*?)"""', src, re.S):
        rows = [r.strip() for r in m.group(2).split("\n") if r.strip()]
        width = max(len(r) for r in rows)
        out[m.group(1)] = [r.ljust(width, ".") for r in rows][::-1]
    return out


def picture(name, crop=(0.0, 0.0, 1.0, 1.0), scale=1.0):
    im = Image.open(os.path.join(SRC, name + ".png")).convert("RGB")
    w, h = im.size
    im = im.crop((int(crop[0] * w), int(crop[1] * h), int(crop[2] * w), int(crop[3] * h)))
    if scale != 1.0:
        im = im.resize((max(1, round(im.width * scale)), max(1, round(im.height * scale))), Image.LANCZOS)
    return np.asarray(im, np.float32) / 255.0


def cut(name, height_px):
    """A strip painted on magenta, cut out and scaled to `height_px` tall."""
    keep, env.SRC = env.SRC, SRC
    try:
        rgba = env.cut_out(name)
    finally:
        env.SRC = keep
    k = height_px / rgba.shape[0]
    im = Image.fromarray((np.clip(rgba, 0, 1) * 255).astype(np.uint8), "RGBA")
    im = im.resize((max(1, round(im.width * k)), height_px), Image.LANCZOS)
    return np.asarray(im, np.float32) / 255.0


def quilt(rng, mats, h=H, w=W):
    """A canvas filled with pieces of the paintings `mats`, never the same
    twice in a row, their joins faded into each other."""
    out = np.zeros((h, w, 3), np.float32)
    weight = np.zeros((h, w, 1), np.float32)
    for layer in range(1):
        last = -1
        y = -int(rng.integers(0, mats[0].shape[0] // 2)) - (mats[0].shape[0] // 2) * layer
        while y < h:
            x = -int(rng.integers(0, mats[0].shape[1] // 2)) - (mats[0].shape[1] // 2) * layer
            tall = 0
            while x < w:
                i = int(rng.integers(0, len(mats)))
                if i == last:
                    i = (i + 1) % len(mats)
                last = i
                m = mats[i]
                if rng.random() < 0.5:
                    m = m[:, ::-1]
                mh, mw = m.shape[:2]
                fy = smooth(np.minimum(np.arange(mh), mh - 1 - np.arange(mh)) / (mh * 0.2))[:, None, None]
                fx = smooth(np.minimum(np.arange(mw), mw - 1 - np.arange(mw)) / (mw * 0.2))[None, :, None]
                a = ((fy * fx) ** 8 + 1e-6).astype(np.float32)
                x0, y0, x1, y1 = max(x, 0), max(y, 0), min(x + mw, w), min(y + mh, h)
                if x1 > x0 and y1 > y0:
                    out[y0:y1, x0:x1] += (m * a)[y0 - y:y1 - y, x0 - x:x1 - x]
                    weight[y0:y1, x0:x1] += a[y0 - y:y1 - y, x0 - x:x1 - x]
                x += mw - int(mw * 0.2)
                tall = max(tall, mh)
            # (By the lowest painting, so no row leaves a gap under a short piece.)
            y += int(min(m.shape[0] for m in mats) * 0.8)
    return out / np.maximum(weight, 1e-4)


def greener(rgba):
    """Turf painted too yellow: its yellows towards green, a little darker."""
    r, g, b = rgba[:, :, 0], rgba[:, :, 1], rgba[:, :, 2]
    yellow = smooth((np.minimum(r, g) - b - 0.2) / 0.3) * smooth((r - g * 0.82) / 0.15)
    out = rgba.copy()
    out[:, :, 0] = r * (1 - 0.3 * yellow)
    out[:, :, 1] = g * (1 - 0.08 * yellow)
    return out


def over(dst, src, x, y):
    """Lays the RGBA piece `src` over the RGBA canvas at (x, y) pixels."""
    h, w = src.shape[:2]
    x0, y0, x1, y1 = max(x, 0), max(y, 0), min(x + w, dst.shape[1]), min(y + h, dst.shape[0])
    if x1 <= x0 or y1 <= y0:
        return
    s = src[y0 - y:y1 - y, x0 - x:x1 - x]
    d = dst[y0:y1, x0:x1]
    a = s[:, :, 3:4]
    d[:, :, :3] = d[:, :, :3] * (1 - a) + s[:, :, :3] * a
    d[:, :, 3:4] = np.maximum(d[:, :, 3:4], a)


def run_strip(rng, pieces, length, ends=0.12):
    """A strip `length` pixels long made from the strip paintings `pieces`:
    a painted end at each end, the middle from here and there."""
    piece = pieces[int(rng.integers(0, len(pieces)))]
    ph, pw = piece.shape[:2]
    cap = int(pw * ends)
    out = np.zeros((ph, length, 4), np.float32)
    if length <= cap * 2 + 8:
        im = Image.fromarray((piece * 255).astype(np.uint8), "RGBA").resize((length, ph), Image.LANCZOS)
        return np.asarray(im, np.float32) / 255.0
    x = cap
    while x < length - cap:
        piece2 = pieces[int(rng.integers(0, len(pieces)))]
        if piece2.shape[0] != ph:
            piece2 = piece
        pw2 = piece2.shape[1]
        cap2 = int(pw2 * ends)
        span = pw2 - 2 * cap2
        take = min(int(rng.integers(span // 3, span)), length - cap - x)
        at = cap2 + int(rng.integers(0, span - take + 1))
        part = piece2[:, at:at + take]
        if rng.random() < 0.5:
            part = part[:, ::-1]
        # Joins fade into what is there already.
        part = part.copy()
        f = min(10, take // 3)
        if f > 0 and x > cap:
            part[:, :f, 3] *= np.linspace(0, 1, f)[None, :]
        over(out, part, x, 0)
        x += take - f
    over(out, piece[:, :cap + 6], 0, 0)
    over(out, piece[:, pw - cap - 6:], length - cap - 6, 0)
    return out


# --- Themes ------------------------------------------------------------------------

## mats: paintings the ground is cut from [name, crop, scale]; strips: what
## lies along the tops [name, metres tall, share of it above the floor line];
## rough: how far the edge wanders (0..1); deep: what the depths fade into;
## warm, cool: the light on top and in the depths; gain: overall brightness.
THEMES = {
    "fjord": {
        "mats": [("mat_cliff_a", (0, 0.03, 1, 0.9), 0.36), ("mat_cliff_c", (0, 0.03, 1, 0.9), 0.36),
                 ("mat_cliff_d", (0, 0.03, 1, 0.9), 0.36)],
        "strips": [("edge_turf_a", 1.6, 0.17), ("edge_turf_b", 1.5, 0.14)],
        "rough": 1.0, "deep": (0.2, 0.25, 0.33), "warm": (1.04, 1.0, 0.92), "cool": (0.62, 0.74, 1.0),
        "gain": 0.86, "sat": 0.7, "rim": 1.0, "grass": True, "tint": (0.97, 0.99, 1.03), "moss": True,
        "contrast": 1.25,
    },
    "barrow": {
        "mats": [("mat_stone_a", (0.08, 0.08, 0.92, 0.92), 0.4), ("mat_stone_b", (0.16, 0.06, 0.84, 0.7), 0.4)],
        "strips": [("edge_slab_a", 1.0, 0.1), ("edge_slab_b", 1.1, 0.12)],
        "rough": 0.75, "deep": (0.05, 0.065, 0.085), "warm": (1.0, 1.0, 1.0), "cool": (0.7, 0.78, 0.95),
        "gain": 1.2, "sat": 0.6, "rim": 0.45, "solid": "#B", "tint": (1.0, 1.0, 0.97),
    },
    "ship": {
        "mats": [("mat_hull", (0, 0.04, 1, 0.66), 0.5)],
        "strips": [("edge_gunwale", 0.42, 0.3)],
        "rough": 0.0, "deep": (0.07, 0.11, 0.12), "warm": (1.05, 1.0, 0.92), "cool": (0.6, 0.66, 0.7),
        "gain": 1.0, "sat": 0.95, "rim": 0.5, "depth": 3.2, "plain": True,
    },
}
THEMES["roofs"] = dict(THEMES["fjord"], houses=["mat_house_a", "mat_house_b", "mat_house_c"],
                       roof=("edge_roof_a", 1.15, 0.2))


def solid_map(rows, theme):
    """The level's ground as a picture: 1 where there is ground. Like
    PlatformArt._ground: the ends go on as walls (not at sea), the bottom row
    goes on downwards and the top row upwards."""
    h, w = len(rows), len(rows[0])
    cells = np.zeros((ROWS, W // PX + 1), bool)
    for ry in range(ROWS):
        cy = ROWS - 1 - ry - BELOW
        for cx in range(cells.shape[1]):
            lx = cx - MARGIN
            if lx < 0 or lx >= w:
                cells[ry, cx] = theme != "ship"
            else:
                cells[ry, cx] = rows[min(max(cy, 0), h - 1)][lx] in THEMES[theme].get("solid", "#")
    return cells


def tops(cells):
    """Runs of floor: (row, first column, one past the last) where a solid
    cell has nothing on it."""
    runs = []
    for ry in range(1, cells.shape[0]):
        cx = 0
        while cx < cells.shape[1]:
            if cells[ry, cx] and not cells[ry - 1, cx]:
                start = cx
                while cx < cells.shape[1] and cells[ry, cx] and not cells[ry - 1, cx]:
                    cx += 1
                runs.append((ry, start, cx))
            else:
                cx += 1
    return runs


def paint(theme, rows):
    t = THEMES[theme]
    rng = np.random.default_rng(sum(map(ord, theme)))
    cells = solid_map(rows, theme)
    mask = np.kron(cells, np.ones((PX, PX), np.float32))[:H, :W]
    mask = np.pad(mask, ((0, 0), (0, max(0, W - mask.shape[1]))), mode="edge")[:, :W]

    # Where the edge may not wander: along the floors.
    hold = np.zeros((H, W), np.float32)
    for ry, c0, c1 in tops(cells):
        hold[max(ry * PX - 10, 0):ry * PX + int(0.45 * PX), max(c0 * PX - 6, 0):c1 * PX + 6] = 1.0
    # Houses (over the roofs): stretches of floor with a house wall under them.
    houses = []
    if "houses" in t:
        for ry, c0, c1 in tops(cells):
            lo, hi = max(c0, MARGIN), min(c1, MARGIN + len(rows[0]))
            if hi - lo < 4 or ry + 2 > ROWS or not cells[ry:ry + 2, lo:hi].all():
                continue
            count = max(1, round((hi - lo) / 4.6))
            for i in range(count):
                a, b = lo + (hi - lo) * i // count, lo + (hi - lo) * (i + 1) // count
                if i == 0 or rng.random() < 0.72:
                    houses.append((ry, a, b))
        for ry, a, b in houses:
            hold[ry * PX - 10:(ry + 2) * PX + 4, a * PX - 6:b * PX + 6] = 1.0
    if t.get("plain"):
        hold[:] = 1.0
    hold = np.clip(blur(hold, 5.0) * 1.6, 0, 1)

    # The edge: the cells' own, pushed in and out by chunky noise.
    soft = blur(mask, 11.0)
    chunk = field(rng, 70) * 0.6 + field(rng, 26) * 0.4
    chunk = smooth((chunk - 0.3) / 0.4)
    wander = (chunk - 0.5) * 0.62 * t["rough"] * (1.0 - hold)
    shape = (soft + wander > 0.5).astype(np.float32)
    shape = np.where(hold > 0.6, mask, shape)
    alpha = np.clip((blur(shape, 1.1) - 0.5) * 3.0 + 0.5, 0, 1)

    # What it is made of.
    mats = [picture(name, crop, scale) for name, crop, scale in t["mats"] if os.path.exists(os.path.join(SRC, name + ".png"))]
    rgb = quilt(rng, mats)
    grey = rgb.mean(axis=2, keepdims=True)
    rgb = np.clip(grey + (rgb - grey) * t["sat"], 0, 1) * t["gain"] * np.array(t.get("tint", (1, 1, 1)), np.float32)

    if "contrast" in t:
        rgb = np.clip((rgb - 0.45) * t["contrast"] + 0.45, 0, 1)
    if t.get("moss"):
        # Moss and lichen in patches, thicker near the tops: its own green
        # over the rock's light and dark.
        patch = field(rng, 90) * 0.6 + field(rng, 34) * 0.4
        patch = smooth((patch - 0.63) / 0.07)[:, :, None] * 0.62
        lum = rgb.mean(axis=2, keepdims=True)
        rgb = rgb * (1 - patch) + np.array((0.36, 0.46, 0.2), np.float32) * (0.4 + lum * 0.9) * patch
    # The light. How far below the top of its own column each point lies:
    depth = np.zeros((H, W), np.float32)
    run = np.zeros(W, np.float32)
    for y in range(H):
        run = np.where(shape[y] > 0.5, run + 1.0, 0.0)
        depth[y] = run
    depth = box(depth, 24, 1) / PX
    deep = smooth(depth / t.get("depth", 7.0))[:, :, None]
    warm, cool = np.array(t["warm"], np.float32), np.array(t["cool"], np.float32)
    rgb = rgb * (warm * (1 - deep) + cool * (0.62 + 0.38 * (1 - deep)) * deep)
    # Which way the edge faces: lit from the upper left, dark under and to the right.
    wide = blur(shape, 16.0)
    gy, gx = np.gradient(wide)
    lit = np.clip((gx * 0.75 + gy * 0.65) * 26.0, -1, 1) * (1.0 - smooth((wide - 0.55) / 0.45))[...]
    lit = lit[:, :, None] * t["rim"]
    # The houses' walls, each painting fitted to its stretch.
    for n, (ry, a, b) in enumerate(houses):
        name = t["houses"][(n + int(rng.integers(0, 3))) % len(t["houses"])]
        im = Image.open(os.path.join(SRC, name + ".png")).convert("RGB")
        wall = np.asarray(im.resize(((b - a) * PX, 2 * PX), Image.LANCZOS), np.float32) / 255.0
        if rng.random() < 0.5:
            wall = wall[:, ::-1]
        # Darker under the eaves, and where it meets the rock.
        shade = np.ones((2 * PX, 1, 1), np.float32)
        shade[:int(0.75 * PX), 0, 0] = np.linspace(0.5, 1.0, int(0.75 * PX))
        shade[-8:, 0, 0] = np.linspace(1.0, 0.45, 8)
        rgb[ry * PX:(ry + 2) * PX, a * PX:b * PX] = wall * shade * np.array((1.02, 0.97, 0.9), np.float32)
        rgb[ry * PX:(ry + 2) * PX, a * PX:a * PX + 3] *= 0.35
        rgb[ry * PX:(ry + 2) * PX, b * PX - 3:b * PX] *= 0.35
    rgb = rgb * (1.0 + np.maximum(lit, 0) * np.array((0.55, 0.42, 0.2), np.float32)
                 - np.maximum(-lit, 0) * np.array((0.5, 0.44, 0.3), np.float32))
    # The ink line round it all.
    near = blur(shape, 2.2)
    ink = (1.0 - smooth((near - 0.56) / 0.36))[:, :, None] * 0.92
    rgb = rgb * (1 - ink) + INK * ink
    # Below the level the ground sinks into the depths.
    yy = (np.arange(H, dtype=np.float32) / PX)[:, None, None]
    sink = smooth((yy - (ROWS - BELOW - 0.5)) / (BELOW + 0.3))
    rgb = rgb * (1 - sink) + np.array(t["deep"], np.float32) * sink

    canvas = np.dstack([np.clip(rgb, 0, 1), alpha]).astype(np.float32)

    # What lies along the tops, hanging out over open ends.
    strips = {}
    for name, tall, above in t["strips"] + ([t["roof"]] if "roof" in t else []):
        if os.path.exists(os.path.join(SRC, name + ".png")):
            piece = cut(name, int(tall * PX))
            if t.get("grass"):
                piece = greener(piece)
            strips[name] = (piece, above)
    names = [n for n, _, _ in t["strips"] if n in strips]
    roofed = {}
    for ry, a, b in houses:
        roofed.setdefault(ry, []).append((a, b))
    for ry, c0, c1 in tops(cells):
        # The run in stretches: a roof over each house, the theme's own between them.
        parts = []
        x = c0
        for a, b in sorted(roofed.get(ry, [])):
            if a >= c0 and b <= c1:
                if a > x:
                    parts.append((x, a, False))
                parts.append((a, b, True))
                x = b
        if x < c1:
            parts.append((x, c1, False))
        for a, b, roof in parts:
            name = t["roof"][0] if roof else names[int(rng.integers(0, len(names)))]
            if name not in strips:
                continue
            piece, above = strips[name]
            hang = 0.4 if roof else 0.3
            open_l = a == c0 and c0 > 0 and not cells[ry, c0 - 1]
            open_r = b == c1 and c1 < cells.shape[1] and not cells[ry, c1]
            out_l = int(hang * PX) if open_l else (int(0.2 * PX) if roof else 0)
            out_r = int(hang * PX) if open_r else (int(0.2 * PX) if roof else 0)
            strip = run_strip(rng, [piece], (b - a) * PX + out_l + out_r)
            over(canvas, strip, a * PX - out_l, ry * PX - int(piece.shape[0] * above))
    return canvas


CELL = PX + 2  ## a cell in the texture: its picture and a pixel of its neighbours all round
ACROSS = 2048 // CELL


def pack(canvas, limit):
    """Only the cells with paint in them, side by side: the picture (2048
    wide, as tall as it must be) and where each cell went (-1: nowhere),
    row by row from the top."""
    # Colour under the see-through edge, so filtering finds no black there.
    a = canvas[:, :, 3:4]
    rgb = canvas[:, :, :3] * a
    wsum = a.copy()
    for _ in range(3):
        rgb = box(box(rgb, 2, 0), 2, 1)
        wsum = box(box(wsum, 2, 0), 2, 1)
    fill = rgb / np.maximum(wsum, 1e-4)
    canvas = canvas.copy()
    canvas[:, :, :3] = np.where(a > 0.99, canvas[:, :, :3], fill * (1 - a) + canvas[:, :, :3] * a)
    padded = np.pad(canvas, ((1, 1), (1, 1), (0, 0)), mode="edge")
    cols = W // PX
    slots = []
    pieces = []
    for ry in range(ROWS):
        for cx in range(cols):
            part = canvas[ry * PX:(ry + 1) * PX, cx * PX:(cx + 1) * PX, 3]
            if part.max() > 0.02 and cx < limit:
                slots.append(len(pieces))
                pieces.append(padded[ry * PX:ry * PX + CELL, cx * PX:cx * PX + CELL])
            else:
                slots.append(-1)
    rows_needed = -(-len(pieces) // ACROSS)
    tall = 1024
    while tall < rows_needed * CELL:
        tall *= 2
    sheet = np.zeros((tall, 2048, 4), np.float32)
    for n, piece in enumerate(pieces):
        x, y = (n % ACROSS) * CELL, (n // ACROSS) * CELL
        sheet[y:y + CELL, x:x + CELL] = piece
    return sheet, slots


## Small on disk (lossy WebP) and not compressed again for the GPU: the
## picture is drawn at about its own size, so it needs no mipmaps either.
IMPORT = """[remap]

importer="texture"
type="CompressedTexture2D"

[deps]

source_file="res://textures/pf/%s"

[params]

compress/mode=1
compress/lossy_quality=0.82
mipmaps/generate=false
process/fix_alpha_border=false
detect_3d/compress_to=0
"""


def script():
    """scripts/platformer/pf_levels.gd: where each level's cells lie in its picture."""
    import json
    lines = ["class_name PfLevels",
             "## Where the cells of each level's own painting lie in its texture",
             "## (textures/pf/lv_<theme>.png). Written by tools/make_pf_levels.py: do",
             "## not edit by hand.",
             "",
             "const PX := %d ## pixels a metre" % PX,
             "const CELL := %d ## pixels a cell takes in the texture (one of margin all round)" % CELL,
             "const ACROSS := %d ## cells in a row of the texture" % ACROSS,
             "const COLS := %d ## cells across the painting" % (W // PX),
             "const ROWS := %d ## and down it" % ROWS,
             "const MARGIN := %d ## cells painted before the level's first column" % MARGIN,
             "const BELOW := %d ## rows painted under the level's bottom row" % BELOW,
             "",
             "## Per theme: the texture's height, and each cell's place in it (-1: no",
             "## paint there), row by row from the top.",
             "const TALL := {"]
    tables = {}
    for name in sorted(os.listdir(SRC)):
        if name.startswith("_slots_") and name.endswith(".json"):
            tables[name[7:-5]] = json.load(open(os.path.join(SRC, name)))
    for theme, t in tables.items():
        lines.append('\t"%s": %d,' % (theme, t["tall"]))
    lines += ["}", "", "const SLOTS := {"]
    for theme, t in tables.items():
        lines.append('\t"%s": [%s],' % (theme, ",".join(str(v) for v in t["slots"])))
    lines += ["}", ""]
    open(os.path.join(ROOT, "scripts", "platformer", "pf_levels.gd"), "w", newline="\n").write("\n".join(lines))


def main():
    import json
    all_levels = levels()
    os.makedirs(OUT, exist_ok=True)
    for theme in [a for a in sys.argv[1:] if not a.startswith("--")] or list(THEMES):
        canvas = paint(theme, all_levels[theme])
        sheet, slots = pack(canvas, len(all_levels[theme][0]) + 2 * MARGIN)
        name = "lv_%s.png" % theme
        Image.fromarray((np.clip(sheet, 0, 1) * 255).astype(np.uint8), "RGBA").save(os.path.join(OUT, name))
        json.dump({"tall": sheet.shape[0], "slots": slots}, open(os.path.join(SRC, "_slots_%s.json" % theme), "w"))
        if not os.path.exists(os.path.join(OUT, name + ".import")):
            open(os.path.join(OUT, name + ".import"), "w", newline="\n").write(IMPORT % name)
        print("wrote %s: %d cells, 2048 x %d" % (name, max(slots) + 1, sheet.shape[0]), flush=True)
        if "--preview" in sys.argv:
            Image.fromarray((np.clip(canvas, 0, 1) * 255).astype(np.uint8), "RGBA").save(
                os.path.join(SRC, "_preview_%s.png" % theme))
    script()


if __name__ == "__main__":
    main()
