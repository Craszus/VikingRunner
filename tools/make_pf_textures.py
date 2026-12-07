"""Turns the pictures painted for the 2D sections (art/generated/pf, made by
tools/comfy/pf_paint.py from the 2.5D references) into the textures the
sections are drawn with (scripts/platformer/pf_batch.gd):

  textures/pf/pf_tiles.png   surfaces that repeat (stone, planks, turf ...),
                             4 x 2 slices of 1024: imported as a texture array
  textures/pf/pf_atlas.png   everything cut out: props, edges, plants, and
                             the lights (flames, glows), which are drawn added
  textures/pf/bg_<name>.png  the far painting of each kind of place
  scripts/platformer/pf_atlas.gd   where each piece lies (PfAtlas)

Run:  python tools/make_pf_textures.py   (needs Pillow and numpy)
"""
import os
import sys

import numpy as np
from PIL import Image, ImageFilter

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import make_env_textures as env  # noqa: E402
from make_env_textures import bleed, noise, smooth  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
SRC = os.path.join(ROOT, "art", "generated", "pf")
NAT = os.path.join(ROOT, "art", "generated", "env")
OUT = os.path.join(ROOT, "textures", "pf")

# --- Surfaces that repeat ------------------------------------------------------

TILE = 512
## name: (metres a repeat covers, brightness, saturation, tint, picture)
## Turf is the one painted for the runner's ground (art/generated/env).
TILES = {
    "stone": (5.0, 1.0, 0.6, (1, 1, 0.97), "mat_stone_a", (0.3, 0.1, 0.7, 0.9)),
    "planks": (4.0, 1.0, 1.0, (1, 1, 1), "tex_planks"),
    "logs": (4.0, 0.8, 0.85, (1, 0.97, 0.93), "tex_logs"),
    "rock": (5.0, 0.8, 0.62, (0.97, 1.0, 1.04), "mat_cliff_a", (0.3, 0.1, 0.7, 0.9)),
    "turf": (4.0, 1.0, 1.0, (1, 1, 1), "nat:tex_grass"),
    "timber": (4.0, 0.72, 0.9, (1, 0.97, 0.94), "tex_timber"),
    "hull": (5.0, 0.62, 0.85, (1, 0.96, 0.92), "tex_hull"),
    "boards": (3.0, 1.0, 1.0, (1, 1, 1), "tex_boards"),
}


def cool(a):
    """Takes the warm light of a torch out of a stone wall: what is warmer
    than stone goes to the grey-blue of the wall (the moss stays)."""
    r, g, b = a[:, :, 0], a[:, :, 1], a[:, :, 2]
    warm = (smooth((r - b + 0.03) / 0.1) * smooth((r - g * 0.97 + 0.01) / 0.04))[:, :, None]
    mean = a.reshape(-1, 3).mean(axis=0)
    flat = a.mean(axis=2, keepdims=True) * (mean / mean.mean())
    return a * (1 - warm) + flat * warm


def even(a, strength=0.8, radius=110):
    """Takes out slow changes in light (a glow in the middle of the painting),
    so the repeats do not show as patches."""
    lum = a.mean(axis=2)
    im = Image.fromarray((np.clip(lum, 0, 1) * 255).astype(np.uint8))
    # Wrapped before blurring, so the edges agree.
    big = Image.fromarray(np.tile(np.asarray(im), (3, 3))).filter(ImageFilter.GaussianBlur(radius))
    n = a.shape[0]
    low = np.asarray(big, float)[n:2 * n, n:2 * n] / 255.0
    gain = (lum.mean() / np.maximum(low, 0.02)) ** strength
    return np.clip(a * gain[:, :, None], 0, 1)


def soft_tile(a, band=0.1):
    """Cross-fades each edge into the other side, so the picture repeats."""
    for axis in (0, 1):
        n = a.shape[axis]
        w = int(n * band)
        ramp = smooth(np.arange(w) / w)
        shape = [1, 1, 1]
        shape[axis] = w
        ramp = ramp.reshape(shape)
        head = np.take(a, range(0, w), axis=axis)
        tail = np.take(a, range(n - w, n), axis=axis)
        # The last strip turns into what lies before the first: n - w long.
        body = np.take(a, range(0, n - w), axis=axis).copy()
        mix = tail * (1 - ramp) + head * ramp
        idx = [slice(None)] * 3
        idx[axis] = slice(0, w)
        body[tuple(idx)] = mix
        a = np.asarray(Image.fromarray((np.clip(body, 0, 1) * 255).astype(np.uint8)).resize(
            (TILE, TILE), Image.LANCZOS), float) / 255.0
    return a


def tiles():
    sheet = np.zeros((TILE * 2, TILE * 4, 3))
    for i, (name, info) in enumerate(TILES.items()):
        _, gain, sat, tint, src = info[:5]
        stem, folder = load(src)
        path = os.path.join(folder, stem + ".png")
        if not os.path.exists(path):
            print("missing", path)
            continue
        im = Image.open(path).convert("RGB")
        if len(info) > 5:
            box = info[5]
            im = im.crop((int(box[0] * im.width), int(box[1] * im.height), int(box[2] * im.width), int(box[3] * im.height)))
        im = im.resize((TILE, TILE), Image.LANCZOS)
        a = np.asarray(im, float) / 255.0
        a = soft_tile(even(a))
        grey = a.mean(axis=2, keepdims=True)
        a = np.clip((grey + (a - grey) * sat) * gain * np.array(tint), 0, 1)
        x, y = (i % 4) * TILE, (i // 4) * TILE
        sheet[y:y + TILE, x:x + TILE] = a
    Image.fromarray((sheet * 255).astype(np.uint8)).save(os.path.join(OUT, "pf_tiles.png"))


# --- Cut-outs --------------------------------------------------------------------

ATLAS_W, ATLAS_H = 4096, 2048
PAD = 6

## piece: (picture, longest side in the atlas, how)
##   how: "cut" one thing on magenta; "cut3" three things side by side
##   (pieces <name>_a, _b, _c); "add" a light on black.
##   "+glow": a second piece <name>_glow with its golden paint alone, for
##   drawing added on top (runes that shine).
PIECES = {
    "torch": ("cut_torch", 220, "cut"),
    "brazier": ("cut_brazier", 256, "cut"),
    "runestone": ("cut_runestones", 300, "cut3+glow"),
    "shield": ("cut_shields", 200, "cut3"),
    "barrel": ("cut_barrel", 256, "cut"),
    "crate": ("cut_crate", 256, "cut"),
    "ladder": ("cut_ladder", 560, "cut"),
    "chain": ("cut_chain", 512, "cut"),
    "rope": ("cut_rope", 512, "cut"),
    "pillar": ("cut_pillar", 640, "cut+glow"),
    "post": ("cut_post", 512, "cut"),
    "bench": ("cut_bench", 448, "cut"),
    "weapons": ("cut_weapons", 280, "cut"),
    "fur": ("cut_fur", 300, "cut"),
    "hearth": ("cut_hearth", 400, "cut+glow"),
    "niche": ("cut_niche", 380, "cut"),
    "column": ("cut_column", 440, "cut"),
    "arch": ("cut_arch", 448, "cut+glow"),
    "door": ("cut_door", 448, "cut+glow"),
    "house": ("cut_house", 512, "cut"),
    "cliff": ("cut_cliff", 520, "cut"),
    "statue": ("cut_statue", 380, "cut"),
    "frame": ("cut_frame", 420, "cut"),
    "banner": ("cut_banner", 400, "cut"),
    "gate": ("cut_gate", 448, "cut"),
    "spikes": ("cut_spikes", 300, "cut"),
    "chest": ("cut_chest", 256, "cut"),
    "prow": ("cut_prow", 560, "cut"),
    "mast": ("cut_mast", 760, "cut"),
    "stern": ("cut_stern", 560, "cut"),
    "wave": ("cut_wave", 768, "cut"),
    "longship": ("cut_longship", 320, "cut"),
    "cliff_fall": ("cut_cliff_fall", 520, "cut"),
    "spruce": ("cut_pines", 460, "even3"),
    "ropefence": ("cut_ropefence", 320, "cut"),
    "boulders": ("cut_boulders", 300, "cut"),
    "roots_hang": ("cut_roots_hang", 420, "cut"),
    "rubble": ("cut_rubble", 320, "cut"),
    "rigging": ("cut_rigging", 380, "cut"),
    "edge_moss": ("edge_moss", 768, "cut"),
    "edge_bridge": ("edge_bridge", 768, "cut"),
    "edge_beam": ("edge_beam", 768, "cut"),
    "edge_timber": ("edge_timber", 768, "cut"),
    "edge_rail": ("edge_rail", 768, "cut"),
    "flame": ("glow_flame", 256, "add"),
    "fire": ("glow_fire", 384, "add"),
    # Plants painted for the runner's roadside (art/generated/env).
    "fern": ("nat:nat_fern", 200, "cut"),
    "grass": ("nat:nat_grass", 200, "cut"),
    "bough": ("nat:nat_bough", 400, "cut"),
}


def load(name):
    if name.startswith("nat:"):
        return name[4:], NAT
    return name, SRC


def cut(name):
    """A painting without its magenta ground (RGBA floats, cropped tight)."""
    stem, folder = load(name)
    keep, env.SRC = env.SRC, folder
    try:
        return env.cut_out(stem)
    finally:
        env.SRC = keep


## Lights painted with something under them (a torch, stones): the share
## of the picture kept, from the top.
KEEP = {"glow_flame": 0.585, "glow_fire": 0.8}


def added(name):
    """A light painted on black: its colours, and how bright as alpha."""
    a = np.asarray(Image.open(os.path.join(SRC, name + ".png")).convert("RGB"), float) / 255.0
    a = a[:int(a.shape[0] * KEEP.get(name, 1.0))]
    peak = a.max(axis=2)
    # The black is not quite black: lift the floor out.
    a = np.clip((a - 0.06) / 0.94, 0, 1)
    alpha = smooth((peak - 0.06) / 0.3)
    ys, xs = np.where(alpha > 0.05)
    box = (max(xs.min() - 8, 0), max(ys.min() - 8, 0), min(xs.max() + 9, a.shape[1]), min(ys.max() + 9, a.shape[0]))
    out = np.dstack([a, alpha])[box[1]:box[3], box[0]:box[2]]
    # Fades out to the edges of its box whatever was left there.
    h, w = out.shape[:2]
    fy = smooth(np.minimum(np.arange(h), h - 1 - np.arange(h)) / 10.0)[:, None, None]
    fx = smooth(np.minimum(np.arange(w), w - 1 - np.arange(w)) / 10.0)[None, :, None]
    return out * fy * fx


def split3(rgba):
    """Three things painted side by side: cut at the two widest empty gaps."""
    solid = (rgba[:, :, 3] > 0.3).any(axis=0)
    gaps = []
    start = None
    for x, s in enumerate(solid):
        if not s and start is None:
            start = x
        elif s and start is not None:
            if start > 0:
                gaps.append((x - start, (start + x) // 2))
            start = None
    cuts = sorted(mid for _, mid in sorted(gaps, reverse=True)[:2])
    parts = []
    for x0, x1 in zip([0] + cuts, cuts + [rgba.shape[1]]):
        part = rgba[:, x0:x1]
        ys, xs = np.where(part[:, :, 3] > 0.3)
        parts.append(part[max(ys.min() - 3, 0):ys.max() + 4, max(xs.min() - 3, 0):xs.max() + 4])
    return parts


def gold(rgba):
    """The golden paint of a piece alone (runes, firelight), for drawing added."""
    r, g, b = rgba[:, :, 0], rgba[:, :, 1], rgba[:, :, 2]
    m = smooth((np.minimum(r, g * 1.25) - b - 0.3) / 0.25) * smooth((r - 0.55) / 0.25) * rgba[:, :, 3]
    soft = np.asarray(Image.fromarray((m * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(5)), float) / 255.0
    m = np.clip(m + soft * 0.8, 0, 1)
    rgb = np.dstack([np.ones_like(m), 0.78 + 0.2 * g, 0.25 + 0.5 * b]) * m[:, :, None]
    return np.dstack([rgb, m])


def fit(rgba, longest):
    h, w = rgba.shape[:2]
    k = longest / max(w, h)
    size = (max(1, round(w * k)), max(1, round(h * k)))
    im = Image.fromarray((np.clip(rgba, 0, 1) * 255).astype(np.uint8), "RGBA").resize(size, Image.LANCZOS)
    return np.asarray(im, float) / 255.0


def grey_cloth(rgba):
    """The banner before it is taken: its red cloth gone grey."""
    r, g, b = rgba[:, :, 0], rgba[:, :, 1], rgba[:, :, 2]
    red = smooth((r - np.maximum(g, b) * 1.35) / 0.15)[:, :, None]
    lum = rgba[:, :, :3].mean(axis=2, keepdims=True) * np.array((1.05, 1.1, 1.2)) + 0.12
    out = rgba.copy()
    out[:, :, :3] = np.clip(rgba[:, :, :3] * (1 - red) + lum * red, 0, 1)
    return out


def made():
    """Pieces that are not painted: plain colour, soft light, soft shadow."""
    out = {}
    out["white"] = np.ones((24, 24, 4))
    n = 128
    ys, xs = np.mgrid[0:n, 0:n]
    d = np.hypot(xs - n / 2 + 0.5, ys - n / 2 + 0.5) / (n / 2)
    g = np.clip(1 - d, 0, 1) ** 2.2
    out["glow"] = np.dstack([np.ones((n, n, 3)), g])
    s = smooth(np.clip(1 - d, 0, 1) / 0.75)
    out["shadow"] = np.dstack([np.zeros((n, n, 3)), s])
    # A fade from clear (top) to full (bottom): depths, fog banks.
    f = np.tile(smooth(np.arange(n) / (n - 1))[:, None], (1, 16))
    out["fade"] = np.dstack([np.ones((n, 16, 3)), f])
    # A bank of fog: soft noise, fading out all round.
    rng = np.random.default_rng(5)
    m = noise(256, (3, 6, 12), rng)[64:192]
    hh, ww = m.shape
    fy = smooth(np.minimum(np.arange(hh), hh - 1 - np.arange(hh)) / (hh * 0.45))[:, None]
    fx = smooth(np.minimum(np.arange(ww), ww - 1 - np.arange(ww)) / (ww * 0.3))[None, :]
    out["mist"] = np.dstack([np.ones((hh, ww, 3)), np.clip(m * 1.3, 0, 1) * fy * fx])
    out.update(life())
    return out


# --- The life of the background (PfBatch.move) -------------------------------

FRAME_W = 96 ## a frame of the birds and the bats, side by side in one piece


def _drawn(size, draw, scale=4, blur=0.0):
    """A piece drawn with PIL at `scale` times its size, then made smaller
    (soft edges): draw(d, s) gets the ImageDraw and the scale."""
    from PIL import ImageDraw
    w, h = size
    im = Image.new("RGBA", (w * scale, h * scale), (0, 0, 0, 0))
    draw(ImageDraw.Draw(im), scale)
    im = im.resize((w, h), Image.LANCZOS)
    if blur:
        im = im.filter(ImageFilter.GaussianBlur(blur))
    return np.asarray(im, float) / 255.0


def _bird(d, s, x0, wing):
    """A bird seen from the side, flying left, in a frame from x0: `wing` 1
    up, 0 level, -1 down. Light grey with dark ink, so it can be tinted dark
    (ravens) or left light (gulls)."""
    ink = (24, 20, 18, 255)
    body = (200, 200, 204, 255)
    cx, cy = (x0 + 48) * s, 26 * s
    # Where the wing bends and where it ends, for each beat.
    elbow_y = {1: -12, 0: -3, -1: 4}[wing]
    tip_y = {1: -20, 0: 2, -1: 16}[wing]
    for colour, grow in ((ink, 2.0), (body, 0.0)):
        g = grow * s
        for side in (-1, 1):
            # Each wing a curved blade: thick at the shoulder, thin at the tip.
            shoulder = (cx + side * 4 * s, cy)
            elbow = (cx + side * 18 * s, cy + elbow_y * s)
            tip = (cx + side * (41 if wing != 1 else 36) * s, cy + tip_y * s)
            d.polygon([(shoulder[0], shoulder[1] - 3 * s - g), (elbow[0], elbow[1] - 2.5 * s - g),
                       (tip[0] + side * g, tip[1] - g), (elbow[0] + side * 2 * s, elbow[1] + 3 * s + g),
                       (shoulder[0], shoulder[1] + 4 * s + g)], fill=colour)
        d.ellipse((cx - 6 * s - g, cy - 5 * s - g, cx + 6 * s + g, cy + 6 * s + g), fill=colour)
        # Head and tail, so it reads as flying sideways.
        d.ellipse((cx - 11 * s - g, cy - 6 * s - g, cx - 3 * s + g, cy + 1 * s + g), fill=colour)
        d.polygon([(cx + 4 * s, cy - 1 * s - g), (cx + 14 * s + g, cy + 1 * s - g), (cx + 14 * s + g, cy + 5 * s + g),
                   (cx + 4 * s, cy + 4 * s + g)], fill=colour)
    d.polygon([(cx - 10 * s, cy - 4 * s), (cx - 16 * s, cy - 2 * s), (cx - 10 * s, cy)], fill=ink)


def _bat(d, s, x0, wing):
    """A bat, front on: dark with webbed wings, three beats like the birds."""
    ink = (16, 14, 16, 255)
    cx, cy = (x0 + 48) * s, 22 * s
    tip_y = cy - wing * 14 * s
    for side in (-1, 1):
        tip = (cx + side * 40 * s, tip_y)
        mid = (cx + side * 22 * s, cy - wing * 8 * s - 6 * s)
        d.polygon([(cx, cy - 4 * s), mid, tip, (cx + side * 33 * s, tip_y + 9 * s), (cx + side * 25 * s, cy + 3 * s - wing * 4 * s),
                   (cx + side * 15 * s, cy + 8 * s - wing * 3 * s), (cx, cy + 6 * s)], fill=ink)
    d.ellipse((cx - 6 * s, cy - 8 * s, cx + 6 * s, cy + 9 * s), fill=ink)
    d.polygon([(cx - 5 * s, cy - 6 * s), (cx - 4 * s, cy - 13 * s), (cx - 1 * s, cy - 7 * s)], fill=ink)
    d.polygon([(cx + 5 * s, cy - 6 * s), (cx + 4 * s, cy - 13 * s), (cx + 1 * s, cy - 7 * s)], fill=ink)


def life():
    """Birds and bats (three frames each, FRAME_W apart), a falling leaf, a
    streak of falling water and a drop."""
    out = {}
    out["bird"] = _drawn((FRAME_W * 3, 48), lambda d, s: [_bird(d, s, i * FRAME_W, w) for i, w in enumerate((1, 0, -1))])
    out["bat"] = _drawn((FRAME_W * 3, 48), lambda d, s: [_bat(d, s, i * FRAME_W, w) for i, w in enumerate((1, 0, -1))])

    def leaf(d, s):
        ink = (60, 34, 14, 255)
        d.polygon([(4 * s, 20 * s), (14 * s, 6 * s), (30 * s, 3 * s), (26 * s, 16 * s), (12 * s, 26 * s)], fill=ink)
        d.polygon([(7 * s, 19 * s), (15 * s, 8 * s), (27 * s, 6 * s), (24 * s, 15 * s), (12 * s, 23 * s)],
                  fill=(232, 160, 60, 255))
        d.line([(6 * s, 21 * s), (26 * s, 6 * s)], fill=ink, width=s)
    out["leaf"] = _drawn((32, 30), leaf)
    n = 160
    ys = np.arange(n)[:, None] / (n - 1)
    xs = np.arange(20)[None, :] / 19.0
    across = np.clip(1 - np.abs(xs - 0.5) * 2, 0, 1) ** 1.5
    along = np.sin(np.pi * ys) ** 0.7
    out["streak"] = np.dstack([np.ones((n, 20, 3)), across * along])
    out["drop"] = _drawn((12, 24), lambda d, s: d.ellipse((3 * s, 4 * s, 9 * s, 22 * s), fill=(220, 236, 244, 230)), blur=0.4)
    return out


def atlas():
    pieces = {}
    for name, (src, longest, how) in PIECES.items():
        stem, folder = load(src)
        if not os.path.exists(os.path.join(folder, stem + ".png")):
            print("missing", stem)
            continue
        kind = how.split("+")[0]
        if kind == "add":
            parts = {name: added(stem)}
        elif kind == "even3":
            whole = cut(src)
            third = whole.shape[1] // 3
            parts = {}
            for i in range(3):
                part = whole[:, i * third:(i + 1) * third]
                ys, xs = np.where(part[:, :, 3] > 0.3)
                parts["%s_%s" % (name, "abc"[i])] = part[ys.min():ys.max() + 1, xs.min():xs.max() + 1]
        elif kind == "cut3":
            parts = {"%s_%s" % (name, "abc"[i]): p for i, p in enumerate(split3(cut(src)))}
        else:
            parts = {name: cut(src)}
        for key, rgba in parts.items():
            if key == "crate":
                # Its own square only (not the shadow painted under it): the
                # rows and columns that are mostly solid.
                solid = rgba[:, :, 3] > 0.9
                ys = np.where(solid.mean(axis=1) > 0.5)[0]
                xs = np.where(solid.mean(axis=0) > 0.5)[0]
                rgba = rgba[ys.min():ys.max() + 1, xs.min():xs.max() + 1]
            if kind != "add":
                if how.endswith("+glow"):
                    pieces[key + "_glow"] = fit(gold(rgba), longest)
                rgba = bleed(rgba, rounds=8)
            pieces[key] = fit(rgba, longest)
    if "banner" in pieces:
        pieces["banner_grey"] = grey_cloth(pieces["banner"])
    # The painted water of the sea's backdrop, as a strip that repeats.
    sea_path = os.path.join(SRC, "bg_sea.png")
    if os.path.exists(sea_path):
        im = Image.open(sea_path).convert("RGB")
        im = im.crop((0, int(im.height * 0.7), im.width, int(im.height * 0.97))).resize((1024, 104), Image.LANCZOS)
        a = np.asarray(im, float) / 255.0
        # Its top edge fades out, so rows of it lie over each other.
        fade = smooth(np.arange(a.shape[0]) / 26.0)[:, None] * np.ones((1, a.shape[1]))
        pieces["sea"] = np.dstack([a, fade])
    pieces.update(made())
    # Shelves, tallest first.
    sheet = np.zeros((ATLAS_H, ATLAS_W, 4))
    regions = {}
    x = y = PAD
    shelf = 0
    for key in sorted(pieces, key=lambda k: -pieces[k].shape[0]):
        a = pieces[key]
        h, w = a.shape[:2]
        if x + w + PAD > ATLAS_W:
            x = PAD
            y += shelf + PAD
            shelf = 0
        if y + h + PAD > ATLAS_H:
            raise SystemExit("the atlas is full at %s" % key)
        sheet[y:y + h, x:x + w] = a
        regions[key] = (x, y, w, h)
        x += w + PAD
        shelf = max(shelf, h)
    print("atlas used down to", y + shelf, "of", ATLAS_H)
    Image.fromarray((np.clip(sheet, 0, 1) * 255).astype(np.uint8), "RGBA").save(os.path.join(OUT, "pf_atlas.png"))
    return regions


def backdrops():
    for name in ("barrow", "longhouse", "fjord", "sea"):
        path = os.path.join(SRC, "bg_%s.png" % name)
        if os.path.exists(path):
            im = Image.open(path).convert("RGB").resize((2048, 768), Image.LANCZOS)
            if name == "fjord":
                # Cooler and a little deeper: the play plane is what is warm.
                a = np.asarray(im, float) / 255.0
                grey = a.mean(axis=2, keepdims=True)
                a = (grey + (a - grey) * 0.85) * np.array((0.9, 0.95, 1.02))
                a = np.clip((a - 0.5) * 1.08 + 0.46, 0, 1)
                im = Image.fromarray((a * 255).astype(np.uint8))
            im.save(os.path.join(OUT, "bg_%s.png" % name))


IMPORT = """[remap]

importer="%s"
type="%s"

[deps]

source_file="res://textures/pf/%s"

[params]

compress/mode=2
mipmaps/generate=%s
%s"""


def imports():
    """Import settings for files Godot has not seen yet: compressed for the
    GPU, and the tiles as an array of slices."""
    jobs = [("pf_tiles.png", "2d_array_texture", "CompressedTexture2DArray", "true",
             "slices/horizontal=4\nslices/vertical=2\n"),
            ("pf_atlas.png", "texture", "CompressedTexture2D", "true", "process/fix_alpha_border=false\n")]
    for name in sorted(os.listdir(OUT)):
        if name.startswith("bg_") and name.endswith(".png"):
            jobs.append((name, "texture", "CompressedTexture2D", "false", ""))
    for name, importer, kind, mips, more in jobs:
        path = os.path.join(OUT, name + ".import")
        if not os.path.exists(path):
            open(path, "w", newline="\n").write(IMPORT % (importer, kind, name, mips, more))


def script(regions):
    lines = ["class_name PfAtlas",
             "## Where the pieces of the 2D sections' textures lie. Written by",
             "## tools/make_pf_textures.py: do not edit by hand.",
             "",
             "const SIZE := Vector2(%d, %d)" % (ATLAS_W, ATLAS_H),
             "",
             "## Surfaces that repeat (textures/pf/pf_tiles.png): [slice, metres a repeat].",
             "const TILES := {"]
    for i, (name, info) in enumerate(TILES.items()):
        metres = info[0]
        lines.append('\t"%s": [%d, %.1f],' % (name, i, metres))
    lines += ["}", "", "## Cut-outs (textures/pf/pf_atlas.png), in pixels.", "const REGIONS := {"]
    for key in sorted(regions):
        lines.append('\t"%s": Rect2(%d, %d, %d, %d),' % ((key,) + regions[key]))
    lines += ["}", "", "",
              "## A piece's place in the atlas, 0..1.",
              "static func uv(name: String) -> Rect2:",
              "\tvar r: Rect2 = REGIONS[name]",
              "\treturn Rect2(r.position / SIZE, r.size / SIZE)",
              "", "",
              "## Width over height.",
              "static func aspect(name: String) -> float:",
              "\tvar r: Rect2 = REGIONS[name]",
              "\treturn r.size.x / r.size.y",
              ""]
    open(os.path.join(ROOT, "scripts", "platformer", "pf_atlas.gd"), "w", newline="\n").write("\n".join(lines))


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    tiles()
    script(atlas())
    backdrops()
    imports()
    print("wrote", OUT)
