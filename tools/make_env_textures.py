"""Turns the pictures painted locally with ComfyUI/Qwen (art/generated/env,
made with tools/comfy/qwen_edit.py from the reference images) into the
textures the environments use:

  textures/env/backdrop_fjord.png   the painted horizon, 360 degrees round
  textures/env/ground_layers.png    the ground surfaces (they repeat, 4 m a
                                    tile) side by side in a grid, imported as
                                    one GPU-compressed texture array
                                    (ground_layers.png.import; the order is
                                    LAYERS below, the same as Envs.LAYERS).
                                    Alpha is each surface's height: stones
                                    and slabs high, joints, ruts and hollows
                                    low. GroundArt's shader lets one surface
                                    break into the next by it. The last
                                    layer, "blend", is not a surface but
                                    noise in metres (64 m a tile) that bends
                                    the borders between surfaces
  textures/env/mist.png             soft noise that repeats (fog, ripples)
  textures/env/foliage_atlas.png    painted pines, boughs, bark, fern, bushes
                                    and animals, cut out (alpha); where each
                                    lies is written to tools/blender/
                                    foliage_regions.json for make_env.py.
                                    One block of it is a sheet of small
                                    plants in equal cells (TUFTS), for the
                                    tufts GroundArt scatters along the path
  textures/runes.png                the gold runes the runner picks up

Run:  python tools/make_env_textures.py   (needs Pillow and numpy)
"""
import json
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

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


## The layers of textures/env/ground_layers.png, in the order of Envs.LAYERS
## (scripts/track/environments.gd), then the noise GroundArt blends them by.
LAYERS = ["gravel", "mud", "flag", "grass", "floor", "rock", "earth", "trail", "trailfloor", "soil", "blend"]
GRID = (4, 3)  # layers across and down in the picture
TILE = 512
_layers = {}


def blur(a, radius):
    """Gaussian blur of a 0..1 array that repeats."""
    n = a.shape[0]
    big = Image.fromarray((np.clip(np.tile(a, (3, 3)), 0, 1) * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(radius))
    return np.asarray(big, float)[n:2 * n, n:2 * n] / 255.0


def spread(x, low=2.0, high=98.0):
    """Stretched so nearly the whole of 0..1 is used."""
    a, b = np.percentile(x, low), np.percentile(x, high)
    return np.clip((x - a) / max(b - a, 1e-6), 0, 1)


def band_noise(size, lo, hi, rng):
    """Noise that repeats, with features between `lo` and `hi` waves across
    the picture, as even shares of 0..1 (as much under 0.3 as over 0.7)."""
    f = np.fft.fftfreq(size) * size
    r = np.hypot(f[:, None], f[None, :])
    shape = np.exp(-0.5 * (np.log(np.maximum(r, 1e-3) / np.sqrt(lo * hi)) / np.log(np.sqrt(hi / lo) * 1.25)) ** 2)
    shape[0, 0] = 0.0
    x = np.fft.ifft2(np.fft.fft2(rng.standard_normal((size, size))) * shape).real
    rank = np.argsort(np.argsort(x.ravel())).reshape(x.shape)
    return rank / float(x.size - 1)


def height_of(a, kind, rng):
    """What stands proud in a painted surface, 0..1 (see the list at the end):
    its alpha, by which one surface breaks into another."""
    lum = a.mean(axis=2)
    # Light against what lies around it: a stone, a blade, a ridge.
    local = blur(lum, 1.3) - blur(lum, 9.0)
    grain = band_noise(TILE, 6, 20, rng)
    if kind == "stones":
        # Pebbles stand up, the dark sand between them lies low.
        h = 0.72 * spread(local) + 0.28 * grain
    elif kind == "slabs":
        # Flat stones high and level; the mossy joints between them low, so
        # gravel, mud and grass fill the joints first.
        r, g, b = a[:, :, 0], a[:, :, 1], a[:, :, 2]
        moss = smooth((g - np.maximum(r, b)) / 0.07)
        dark = smooth((blur(lum, 6.0) - lum) / 0.10)
        joint = blur(np.maximum(moss, dark), 2.0)
        h = (1.0 - spread(joint, 5, 95)) * (0.82 + 0.18 * spread(blur(lum, 3.0))) * 0.9 + 0.1 * grain
    elif kind == "mud":
        # Ruts and footprints (dark) low; wide hollows where water gathers.
        h = 0.45 * spread(local) + 0.55 * band_noise(TILE, 3, 9, rng)
    elif kind == "rock":
        # The faces of the rock stand proud, the cracks between them lie low
        # (grass and soil come up in the cracks first).
        h = 0.7 * spread(blur(lum, 2.5) - 0.5 * blur(lum, 14.0)) + 0.3 * grain
    elif kind == "grass":
        # Thick light clumps high, the darker grass between them low: bare
        # soil and rock show between the clumps first.
        h = 0.5 * spread(blur(lum, 5.0)) + 0.25 * spread(local) + 0.25 * grain
    else:
        # Grass, needles, earth: tufts and ridges over a rolling ground.
        h = 0.55 * spread(local) + 0.45 * grain
    return spread(h, 1, 99)


def ground(name, crop=1.0, gain=1.0, tint=(1, 1, 1), sat=1.0, height="soft"):
    im = Image.open(os.path.join(SRC, "tex_%s.png" % name)).convert("RGB")
    w = im.size[0]
    c = int(w * crop)
    o = (w - c) // 2
    im = im.crop((o, o, o + c, o + c)).resize((TILE, TILE), Image.LANCZOS)
    a = tileable(np.asarray(im, float) / 255.0)
    grey = a.mean(axis=2, keepdims=True)
    a = np.clip((grey + (a - grey) * sat) * gain * np.array(tint), 0, 1)
    h = height_of(a, height, np.random.default_rng(len(name) * 7 + ord(name[0])))
    _layers[name] = np.dstack([a, h])


def blend_noise():
    """The noise GroundArt bends the borders between surfaces by. It is laid
    over the land 64 m a tile, so a pixel is 12.5 cm:
      alpha   lobes of 5-12 m with patches of 1-3 m on them: where one
              surface reaches into the next
      colour  (grey) other wide lobes: the hollows where puddles lie
    Only these two: the GPU formats keep alpha and one grey well, but not
    three colours that each go their own way. Colours are stored as sRGB
    numbers in the game's array (alpha is not), so the grey is stored to
    come out even again."""
    rng = np.random.default_rng(64)
    bend = 1.5 * band_noise(TILE, 5, 13, rng) + 0.8 * band_noise(TILE, 22, 64, rng)
    rank = np.argsort(np.argsort(bend.ravel())).reshape(bend.shape) / float(bend.size - 1)
    hollows = band_noise(TILE, 6, 16, rng)
    grey = np.where(hollows <= 0.0031308, hollows * 12.92, 1.055 * np.power(np.maximum(hollows, 1e-9), 1 / 2.4) - 0.055)
    _layers["blend"] = np.dstack([grey, grey, grey, rank])


def ground_layers():
    """All layers in one picture, a grid of tiles in the order of LAYERS (the
    cells left over repeat the first ones). Godot cuts it into a texture
    array and compresses it for the GPU: ground_layers.png.import."""
    cols, rows = GRID
    sheet = np.zeros((rows * TILE, cols * TILE, 4))
    for i in range(cols * rows):
        name = LAYERS[i] if i < len(LAYERS) else LAYERS[i - len(LAYERS)]
        y, x = (i // cols) * TILE, (i % cols) * TILE
        sheet[y:y + TILE, x:x + TILE] = _layers[name]
    Image.fromarray((np.clip(sheet, 0, 1) * 255).astype(np.uint8), "RGBA").save(os.path.join(OUT, "ground_layers.png"))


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


# --- Cut-out paintings: trees, plants and animals ---------------------------

ATLAS = 2048
## name -> (source picture, cell x, y, w, h, how it sits: "fit" centred,
## "foot" standing on the bottom of the cell, "fill" (not cut out)).
CELLS = {
    "pine_a": ("nat_pine_a", 0, 0, 448, 1024, "foot"),
    "pine_b": ("nat_pine_b", 448, 0, 448, 1024, "foot"),
    "bough": ("nat_bough", 896, 0, 768, 512, "fit"),
    "mossbranch": ("nat_mossbranch", 896, 512, 768, 512, "fit"),
    "bark": ("nat_bark", 1664, 0, 384, 1024, "fill"),
    "fern": ("nat_fern", 0, 1024, 512, 512, "foot"),
    # Bushes (runner_shore_path.jpg): a leafy shrub and a twiggy bramble.
    "bush_a": ("nat_bush_a", 512, 1024, 384, 288, "foot"),
    "bush_b": ("nat_bush_b", 512, 1312, 512, 224, "foot"),
    # Animals: whole cells of 512, so the game can find them without the list.
    "deer": ("nat_deer", 0, 1536, 512, 512, "foot"),
    "boar": ("nat_boar", 512, 1536, 512, 512, "foot"),
    "raven": ("nat_raven", 1024, 1536, 512, 512, "fit"),
    "raven_perch": ("nat_raven_perch", 1536, 1536, 512, 512, "foot"),
}
WHITE = (896, 1024, 64, 64)
## Paintings that are made (lighter or darker, more or less colourful) to sit
## with the rest: name -> (gain, saturation).
TONED = {"bush_a": (1.12, 0.9), "bush_b": (1.5, 1.0)}
## The sheet of small plants beside and on the edge of the path (grass tufts
## tall and short, a weed, a fern sprig): equal cells, row by row, each plant
## standing on the bottom of its cell. GroundArt draws them all with one mesh
## and picks the cell per copy, so the block and the order here are the same
## as GroundArt.TUFT_SHEET and the TUFT_ cells (scripts/track/ground_art.gd).
TUFT_SHEET = (1024, 1024, 1024, 512)
TUFT_CELL = 256
TUFTS = ["nat_tuft_tall", "nat_tuft_mid", "nat_tuft_dry", "nat_grass",
         "nat_tuft_short", "nat_tuft_wisp", "nat_tuft_weed", "nat_fern"]


def cut_out(name):
    """The painting without its magenta ground: RGBA floats, cropped tight."""
    a = np.asarray(Image.open(os.path.join(SRC, name + ".png")).convert("RGB"), float) / 255.0
    r, g, b = a[:, :, 0], a[:, :, 1], a[:, :, 2]
    m = np.minimum(r, b) - g
    alpha = 1.0 - smooth((m - 0.12) / 0.3)
    # Magenta spilled on the edges goes: red and blue never above green there.
    edge = (alpha < 0.98)[:, :, None]
    lim = np.dstack([np.minimum(r, g * 1.15 + 0.03), g, np.minimum(b, g * 1.15 + 0.03)])
    a = np.where(edge, lim, a)
    # Specks left in the ground are dropped: keep what hangs together with the big shape.
    solid = Image.fromarray((alpha > 0.5).astype(np.uint8) * 255).filter(ImageFilter.MaxFilter(9))
    keep = np.asarray(solid.filter(ImageFilter.GaussianBlur(6)), float) / 255.0
    alpha = alpha * (keep > 0.25)
    ys, xs = np.where(alpha > 0.3)
    box = (max(xs.min() - 3, 0), max(ys.min() - 3, 0), min(xs.max() + 4, a.shape[1]), min(ys.max() + 4, a.shape[0]))
    rgba = np.dstack([a, alpha])[box[1]:box[3], box[0]:box[2]]
    return rgba


def without_soil(rgba):
    """A painted plant without the lump of dark earth it was painted on: it
    stands in the game's own ground. Cropped tight again."""
    r, g, b, a = (rgba[:, :, k] for k in range(4))
    soil = (r > g * 0.97) & ((r + g + b) / 3.0 < 0.3)
    a = np.where(soil, 0.0, a)
    ys, xs = np.where(a > 0.3)
    out = np.dstack([rgba[:, :, :3], a])
    return out[max(ys.min() - 2, 0):ys.max() + 1, max(xs.min() - 2, 0):xs.max() + 3]


def bleed(rgba, rounds=24):
    """Spreads the colours of the painting out under the see-through part,
    so no dark or magenta rim shows when the picture is drawn small."""
    rgb = rgba[:, :, :3] * (rgba[:, :, 3:] > 0.5)
    w = (rgba[:, :, 3] > 0.5).astype(float)
    for _ in range(rounds):
        acc = np.zeros_like(rgb)
        cnt = np.zeros_like(w)
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
            acc += np.roll(rgb, (dy, dx), axis=(0, 1))
            cnt += np.roll(w, (dy, dx), axis=(0, 1))
        fill = (w == 0) & (cnt > 0)
        rgb[fill] = acc[fill] / cnt[fill][:, None]
        w[fill] = 1.0
    out = rgba.copy()
    hole = rgba[:, :, 3] <= 0.5
    out[hole, :3] = rgb[hole]
    return out


def foliage():
    atlas = np.zeros((ATLAS, ATLAS, 4))
    regions = {}
    for key, (src, x, y, w, h, how) in CELLS.items():
        if how == "fill":
            im = Image.open(os.path.join(SRC, src + ".png")).convert("RGB").resize((w, h), Image.LANCZOS)
            a = np.asarray(im, float) / 255.0
            # Repeats round the trunk.
            n = a.shape[1]
            xs = np.arange(n) / n
            mask = smooth(np.minimum(xs, 1 - xs) / 0.18)[None, :, None]
            a = a * mask + np.roll(a, n // 2, axis=1) * (1 - mask)
            atlas[y:y + h, x:x + w, :3] = a
            atlas[y:y + h, x:x + w, 3] = 1.0
            regions[key] = [x + 2, y + 2, w - 4, h - 4]
            continue
        rgba = cut_out(src)
        if key in TONED:
            # Thin twigs keep none of the magenta they were painted on.
            lim = rgba[:, :, 1] * 1.3 + 0.03
            rgba[:, :, 0] = np.minimum(rgba[:, :, 0], lim * 1.1)
            rgba[:, :, 2] = np.minimum(rgba[:, :, 2], lim * 0.62)
            gain, sat = TONED[key]
            grey = rgba[:, :, :3].mean(axis=2, keepdims=True)
            rgba[:, :, :3] = np.clip((grey + (rgba[:, :, :3] - grey) * sat) * gain, 0, 1)
        sh, sw = rgba.shape[:2]
        k = min((w - 12) / sw, (h - 12) / sh)
        tw, th = max(1, int(sw * k)), max(1, int(sh * k))
        im = Image.fromarray((np.clip(bleed(rgba), 0, 1) * 255).astype(np.uint8), "RGBA").resize((tw, th), Image.LANCZOS)
        ox = x + (w - tw) // 2
        oy = y + (h - th - 6 if how == "foot" else (h - th) // 2)
        atlas[oy:oy + th, ox:ox + tw] = np.asarray(im, float) / 255.0
        regions[key] = [ox, oy, tw, th]
    # The small plants: each fills its cell as far as it can, foot on the
    # bottom line, with a clear rim so the cells do not run into each other.
    x0, y0, w, h = TUFT_SHEET
    for i, src in enumerate(TUFTS):
        rgba = without_soil(cut_out(src))
        sh, sw = rgba.shape[:2]
        room = TUFT_CELL - 20
        k = min(room / sw, room / sh)
        tw, th = max(1, int(sw * k)), max(1, int(sh * k))
        im = Image.fromarray((np.clip(bleed(rgba), 0, 1) * 255).astype(np.uint8), "RGBA").resize((tw, th), Image.LANCZOS)
        ox = x0 + (i % (w // TUFT_CELL)) * TUFT_CELL + (TUFT_CELL - tw) // 2
        oy = y0 + (i // (w // TUFT_CELL)) * TUFT_CELL + TUFT_CELL - th - 4
        cell = np.asarray(im, float) / 255.0
        # Thin blades keep their place when the picture is drawn small.
        cell[:, :, 3] = np.clip(cell[:, :, 3] * 1.5, 0, 1)
        atlas[oy:oy + th, ox:ox + tw] = cell
    regions["tufts"] = [x0, y0, w, h]
    # The tall grass of the sheet on its own, for the tuft piece (make_env.py).
    regions["grass"] = [x0 + 3 * TUFT_CELL + 8, y0 + 8, TUFT_CELL - 16, TUFT_CELL - 12]
    x, y, w, h = WHITE
    atlas[y:y + h, x:x + w] = 1.0
    regions["white"] = [x + 8, y + 8, w - 16, h - 16]
    # Colour under everything that is see-through, for the small sizes of the picture.
    atlas = bleed(atlas, rounds=40)
    Image.fromarray((np.clip(atlas, 0, 1) * 255).astype(np.uint8), "RGBA").save(os.path.join(OUT, "foliage_atlas.png"))
    with open(os.path.join(ROOT, "tools", "blender", "foliage_regions.json"), "w") as f:
        json.dump({"size": ATLAS, "regions": regions}, f, indent=1)


# --- Gold runes -------------------------------------------------------------

## Elder Futhark, as strokes in a square (x to the right, y up): fehu, uruz,
## raidho, ansuz, tiwaz, othala.
RUNES = [
    [((0.36, 0.1), (0.36, 0.9)), ((0.36, 0.62), (0.72, 0.9)), ((0.36, 0.36), (0.72, 0.64))],
    [((0.3, 0.1), (0.3, 0.9)), ((0.3, 0.9), (0.7, 0.62)), ((0.7, 0.62), (0.7, 0.1))],
    [((0.32, 0.1), (0.32, 0.9)), ((0.32, 0.9), (0.68, 0.7)), ((0.68, 0.7), (0.32, 0.5)), ((0.32, 0.5), (0.7, 0.1))],
    [((0.36, 0.1), (0.36, 0.9)), ((0.36, 0.9), (0.7, 0.66)), ((0.36, 0.62), (0.7, 0.38))],
    [((0.5, 0.1), (0.5, 0.9)), ((0.5, 0.9), (0.22, 0.62)), ((0.5, 0.9), (0.78, 0.62))],
    [((0.5, 0.9), (0.25, 0.62)), ((0.5, 0.9), (0.75, 0.62)), ((0.75, 0.62), (0.27, 0.1)), ((0.25, 0.62), (0.73, 0.1))],
]
RUNE_CELL = 256


def _strokes(size, strokes, width, box=(0.2, 0.2, 0.8, 0.8)):
    """The strokes as a mask, drawn inside `box` of the cell."""
    im = Image.new("L", (size, size), 0)
    d = ImageDraw.Draw(im)
    x0, y0, x1, y1 = box

    def px(p):
        return (size * (x0 + (x1 - x0) * p[0]), size * (1 - (y0 + (y1 - y0) * p[1])))

    r = width * size / 2
    for a, b in strokes:
        d.line([px(a), px(b)], fill=255, width=int(width * size))
        for p in (a, b):
            c = px(p)
            d.ellipse([c[0] - r, c[1] - r, c[0] + r, c[1] + r], fill=255)
    return im


def _blur(im, radius):
    return np.asarray(im.filter(ImageFilter.GaussianBlur(radius)), float) / 255.0


def _gold(size, body, halo_from, glow=0.62):
    """A glowing gold shape from its mask: dark amber rim, bright body
    lighter at the top, and a soft halo round it."""
    b = np.asarray(body, float) / 255.0
    rim = np.asarray(body.filter(ImageFilter.MaxFilter(2 * int(size * 0.012) + 1)), float) / 255.0
    halo = np.clip(_blur(halo_from, size * 0.06) * 1.5, 0, 1) * glow + np.clip(_blur(halo_from, size * 0.022) * 1.3, 0, 1) * 0.3
    yy = np.linspace(0, 1, size)[:, None, None]
    top, low = np.array((1.0, 0.92, 0.48)), np.array((1.0, 0.62, 0.08))
    fill = top * (1 - yy) + low * yy
    # A lighter core along the middle of each stroke.
    core = np.asarray(body.filter(ImageFilter.MinFilter(2 * int(size * 0.016) + 1)), float)[:, :, None] / 255.0
    fill = fill * (1 - core * 0.3) + np.array((1.0, 1.0, 0.8)) * core * 0.3
    rgb = np.ones((size, size, 3)) * np.array((1.0, 0.78, 0.22))
    rgb = rgb * (1 - rim[:, :, None]) + np.array((0.55, 0.26, 0.03)) * rim[:, :, None]
    rgb = rgb * (1 - b[:, :, None]) + fill * b[:, :, None]
    alpha = np.maximum(rim, np.clip(halo, 0, 1))
    return rgb, alpha


def runes():
    """Eight cells in two rows: six runes, the rune stone that is the big
    treasure, and sparkles."""
    big = RUNE_CELL * 4
    sheet = np.zeros((RUNE_CELL * 2, RUNE_CELL * 4, 4))

    def put(i, rgb, alpha):
        im = Image.fromarray((np.clip(np.dstack([rgb, alpha]), 0, 1) * 255).astype(np.uint8), "RGBA").resize(
            (RUNE_CELL, RUNE_CELL), Image.LANCZOS)
        x, y = (i % 4) * RUNE_CELL, (i // 4) * RUNE_CELL
        sheet[y:y + RUNE_CELL, x:x + RUNE_CELL] = np.asarray(im, float) / 255.0

    for i, strokes in enumerate(RUNES):
        body = _strokes(big, strokes, 0.085)
        put(i, *_gold(big, body, body))
    # The rune stone: a grey standing stone with a gold rune cut in it.
    stone = Image.new("L", (big, big), 0)
    d = ImageDraw.Draw(stone)
    outline = [(0.30, 0.14), (0.27, 0.45), (0.31, 0.72), (0.40, 0.86), (0.52, 0.90), (0.64, 0.84), (0.72, 0.68),
               (0.74, 0.40), (0.71, 0.14)]
    d.polygon([(x * big, (1 - y) * big) for x, y in outline], fill=255)
    stone = stone.filter(ImageFilter.GaussianBlur(big * 0.012)).point(lambda v: 255 if v > 127 else 0)
    s = np.asarray(stone, float)[:, :, None] / 255.0
    rim = np.asarray(stone.filter(ImageFilter.MaxFilter(2 * int(big * 0.014) + 1)), float)[:, :, None] / 255.0
    rng = np.random.default_rng(4)
    grain = noise(big, (6, 14, 30), rng)[:, :, None]
    xx = np.linspace(0, 1, big)[None, :, None]
    yy = np.linspace(0, 1, big)[:, None, None]
    rock = (np.array((0.36, 0.40, 0.47)) * (0.75 + 0.5 * grain)) * (1.15 - 0.55 * yy) * (0.75 + 0.5 * xx)
    moss = smooth((noise(big, (4, 9), rng)[:, :, None] - 0.55) / 0.1) * smooth((yy - 0.62) / 0.15)
    rock = rock * (1 - moss * 0.8) + np.array((0.33, 0.45, 0.24)) * moss * 0.8
    glyph = _strokes(big, RUNES[5], 0.075, box=(0.33, 0.3, 0.69, 0.78))
    g_rgb, g_alpha = _gold(big, glyph, glyph, glow=0.75)
    halo_all = _blur(stone, big * 0.07)[:, :, None]
    rgb = np.ones((big, big, 3)) * np.array((1.0, 0.78, 0.22))
    rgb = rgb * (1 - rim) + np.array((0.10, 0.11, 0.14)) * rim
    rgb = rgb * (1 - s) + rock * s
    ga = g_alpha[:, :, None] * s
    rgb = rgb * (1 - ga) + g_rgb * ga
    alpha = np.maximum(rim[:, :, 0], np.clip(halo_all[:, :, 0] * 1.3, 0, 1) * 0.6)
    put(6, rgb, alpha)
    # Sparkles: small four-pointed stars.
    sp = np.zeros((big, big))
    ys, xs = np.mgrid[0:big, 0:big] / big
    for cx, cy, r in ((0.2, 0.24, 0.10), (0.8, 0.3, 0.13), (0.72, 0.8, 0.09), (0.24, 0.72, 0.12), (0.5, 0.1, 0.07)):
        dx, dy = np.abs(xs - cx) / r, np.abs(ys - cy) / r
        star = np.clip(1 - (np.sqrt(dx) + np.sqrt(dy)), 0, 1) ** 1.2 * 2.2 + np.clip(1 - np.hypot(dx, dy) * 2.5, 0, 1)
        sp = np.maximum(sp, np.clip(star, 0, 1))
    put(7, np.ones((big, big, 3)) * np.array((1.0, 0.95, 0.7)), sp)
    Image.fromarray((np.clip(sheet, 0, 1) * 255).astype(np.uint8), "RGBA").save(os.path.join(ROOT, "textures", "runes.png"))


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    ground("gravel", crop=0.62, gain=1.25, sat=0.9, height="stones")
    ground("earth", crop=0.4, gain=1.1)
    # Wet umber with grey-olive in it, pale dry crust in patches
    # (runner_shore_path.jpg); GroundArt darkens it round the puddles.
    ground("mud", crop=0.86, gain=1.05, sat=0.7, tint=(0.98, 0.98, 1.02), height="mud")
    ground("flag", crop=0.75, height="slabs")
    # Muted olive green, as on the bank in runner_shore_path.jpg; GroundArt
    # varies it in patches and lets soil show through.
    ground("grass", crop=0.8, sat=0.6, gain=0.62, tint=(0.97, 1.0, 0.96), height="grass")
    ground("soil", crop=0.8, sat=0.5, gain=0.7, tint=(0.97, 0.99, 1.03), height="stones")
    ground("floor", crop=0.6, tint=(0.82, 0.92, 0.9), sat=0.75)
    # Warm grey-brown cliff rock, painted in soft strokes, cracked into big
    # faces (the cliff in runner_shore_path.jpg). Boulders use it too (TrackArt).
    ground("rock", crop=0.9, sat=0.9, gain=0.95, height="rock")
    ground("trail", crop=0.62, gain=1.0, sat=0.72, tint=(0.96, 0.98, 1.0), height="stones")
    ground("trailfloor", crop=0.9, gain=1.05, sat=0.72, tint=(0.92, 1.0, 0.98))
    blend_noise()
    ground_layers()
    foliage()
    runes()
    backdrop()
    mist()
    print("wrote", OUT)
