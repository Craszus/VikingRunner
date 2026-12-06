"""Turns the pictures painted for the menus (art/generated/ui, made by
tools/comfy/ui_paint.py from the menu references) into the textures the
menus are drawn with (scripts/ui/ui_theme.gd):

  textures/ui/ui_atlas.png     every piece: the panel, the header board, the
                               button bar, medallions, slider parts, icons
  textures/ui/ui_backdrop.png  the blurred longhouse behind the start menu
  textures/ui/ui_map.png       the painted map behind the chapter scroll
  textures/ui/ui_scroll.png    the parchment scroll of the chapter map
  scripts/ui/ui_atlas.gd       where each piece lies (UiAtlas)

Run:  python tools/make_ui_textures.py   (needs Pillow and numpy)
"""
import os
import sys

import numpy as np
from PIL import Image, ImageFilter

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from make_env_textures import bleed, smooth  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
SRC = os.path.join(ROOT, "art", "generated", "ui")
OUT = os.path.join(ROOT, "textures", "ui")
ATLAS = 2048
GUTTER = 6

## name: (painting, longest side in the atlas, how)
##   how: "cut" one thing on magenta; "round": a medallion, cut as a clean
##   circle; "panel": the panel, made to repeat downwards; "below:<f>": only
##   what lies under that share of the picture.
PIECES = {
    "panel": ("panel", 980, "panel"),
    "header": ("header", 760, "cut"),
    "button": ("button", 720, "cut"),
    "groove": ("groove", 640, "cut"),
    "selector": ("selector", 640, "cut"),
    "knob": ("knob", 144, "round"),
    "hammer": ("hammer", 200, "cut"),
    "raven_l": ("ravens", 150, "left"),
    "raven_r": ("ravens", 150, "right"),
    "pause": ("pause", 192, "round"),
    "horn": ("i_horn", 120, "cut"),
    "speaker": ("i_speaker", 120, "cut"),
    "harp": ("i_harp", 120, "cut"),
    "lute": ("i_lute", 120, "cut"),
    "ship": ("i_ship", 200, "cut"),
    "compass": ("compass", 300, "cut"),
    "arrow": ("arrow", 440, "cut"),
}
MEDALS = ["rune", "controls", "settings", "ship", "play", "shop", "back", "again", "camera", "update", "buy",
          "map", "lock", "blank", "axe", "shield", "stick", "jump", "slide", "swipe"]
for _m in MEDALS:
    PIECES["m_" + _m] = ("m_" + _m, 168, "round")


def load(name):
    return np.asarray(Image.open(os.path.join(SRC, name + ".png")).convert("RGB"), float) / 255.0


def key(a):
    """A painting without its magenta ground: RGBA floats (not cropped)."""
    r, g, b = a[:, :, 0], a[:, :, 1], a[:, :, 2]
    m = np.minimum(r, b) - g
    alpha = 1.0 - smooth((m - 0.12) / 0.3)
    edge = (alpha < 0.98)[:, :, None]
    lim = np.dstack([np.minimum(r, g * 1.15 + 0.03), g, np.minimum(b, g * 1.15 + 0.03)])
    a = np.where(edge, lim, a)
    # Specks left in the ground are dropped: keep what hangs together with the big shape.
    solid = Image.fromarray((alpha > 0.5).astype(np.uint8) * 255).filter(ImageFilter.MinFilter(5))
    solid = solid.filter(ImageFilter.MaxFilter(15))
    keep = np.asarray(solid.filter(ImageFilter.GaussianBlur(4)), float) / 255.0
    alpha = alpha * (keep > 0.25)
    return np.dstack([a, alpha])


def crop(rgba, pad=2):
    ys, xs = np.where(rgba[:, :, 3] > 0.3)
    return rgba[max(ys.min() - pad, 0):ys.max() + pad + 1, max(xs.min() - pad, 0):xs.max() + pad + 1]


def fit(rgba, longest):
    h, w = rgba.shape[:2]
    k = longest / max(h, w)
    im = Image.fromarray((np.clip(bleed(rgba, 6), 0, 1) * 255).astype(np.uint8), "RGBA")
    # Colour and coverage scaled apart, so the edge keeps the painting's colours.
    size = (max(1, round(w * k)), max(1, round(h * k)))
    rgb = im.convert("RGB").resize(size, Image.LANCZOS)
    alpha = im.getchannel("A").resize(size, Image.LANCZOS)
    return np.dstack([np.asarray(rgb, float) / 255.0, np.asarray(alpha, float) / 255.0])


def round_cut(rgba):
    """A medallion: its rim made a clean circle, whatever the keying left."""
    rgba = crop(rgba, 0)
    h, w = rgba.shape[:2]
    cy, cx, r = (h - 1) / 2.0, (w - 1) / 2.0, min(h, w) / 2.0
    yy, xx = np.mgrid[0:h, 0:w]
    d = np.hypot((yy - cy) * (w / h), xx - cx) if h != w else np.hypot(yy - cy, xx - cx)
    rgba = rgba.copy()
    rgba[:, :, 3] = np.minimum(rgba[:, :, 3], np.clip(r - 1.0 - d, 0, 1))
    return rgba


## The panel: these shares of its height are the top and the bottom that are
## kept as they are; what lies between repeats downwards.
PANEL_TOP = 0.10
PANEL_BOTTOM = 0.20
PANEL_BLEND = 0.05


def panel(rgba):
    rgba = crop(rgba, 2)
    h = rgba.shape[0]
    top, bottom, w = int(h * PANEL_TOP), int(h * (1 - PANEL_BOTTOM)), int(h * PANEL_BLEND)
    ramp = smooth(np.arange(w) / w)[:, None, None]
    out = rgba.copy()
    # The last rows of the middle turn into what lies just above its first
    # row, so the middle can follow itself ...
    out[bottom - w:bottom] = rgba[bottom - w:bottom] * (1 - ramp) + rgba[top - w:top] * ramp
    # ... and the bottom begins as the middle does, then turns into itself.
    out[bottom:bottom + w] = rgba[top:top + w] * (1 - ramp) + rgba[bottom:bottom + w] * ramp
    return out, top, h - bottom


def pieces():
    made = {}
    for name, (src, longest, how) in PIECES.items():
        path = os.path.join(SRC, src + ".png")
        if not os.path.exists(path):
            print("missing:", src)
            continue
        rgba = key(load(src))
        if how == "left":
            rgba = rgba[:, :rgba.shape[1] // 2]
        elif how == "right":
            rgba = rgba[:, rgba.shape[1] // 2:]
        if how == "panel":
            rgba, top, bottom = panel(rgba)
            k = longest / max(rgba.shape[:2])
            made["_panel_margins"] = (round(top * k), round(bottom * k))
        elif how == "round":
            rgba = round_cut(rgba)
        else:
            rgba = crop(rgba)
        made[name] = fit(rgba, longest)
    return made


def pack(made):
    atlas = np.zeros((ATLAS, ATLAS, 4))
    regions = {}
    x = y = GUTTER
    row = 0
    names = sorted((n for n in made if not n.startswith("_")), key=lambda n: -made[n].shape[0])
    for name in names:
        img = bleed(made[name], 8)
        h, w = img.shape[:2]
        if x + w + GUTTER > ATLAS:
            x, y, row = GUTTER, y + row + GUTTER, 0
        if y + h + GUTTER > ATLAS:
            raise SystemExit("atlas full at " + name)
        atlas[y:y + h, x:x + w] = img
        regions[name] = (x, y, w, h)
        x += w + GUTTER
        row = max(row, h)
    # One white pixel block, for drawing plain colour with the same texture.
    atlas[ATLAS - 12:ATLAS - 2, ATLAS - 12:ATLAS - 2] = 1.0
    regions["white"] = (ATLAS - 10, ATLAS - 10, 6, 6)
    print("atlas used down to row", y + row, "of", ATLAS)
    return atlas, regions


def save(a, path, mode="RGBA"):
    Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8), mode).save(path)
    print("wrote", os.path.relpath(path, ROOT))


def backdrop():
    im = Image.open(os.path.join(SRC, "backdrop.png")).convert("RGB").resize((896, 512), Image.LANCZOS)
    im = im.filter(ImageFilter.GaussianBlur(4))
    a = np.asarray(im, float) / 255.0
    # Darker towards the edges, so the panel stands out.
    h, w = a.shape[:2]
    yy, xx = np.mgrid[0:h, 0:w]
    v = 1.0 - 0.25 * smooth(np.hypot((xx / w - 0.5) * 1.6, (yy / h - 0.5) * 1.8) / 0.9)
    # Lifted: the painting is darker than the reference's room.
    save(np.clip(a ** 0.72 * 1.15, 0, 1) * v[:, :, None], os.path.join(OUT, "ui_backdrop.png"), "RGB")


def chapter_map():
    im = Image.open(os.path.join(SRC, "map.png")).convert("RGB").resize((1024, 683), Image.LANCZOS)
    im = im.filter(ImageFilter.GaussianBlur(1.2))
    save(np.asarray(im, float) / 255.0 * 0.86, os.path.join(OUT, "ui_map.png"), "RGB")
    rgba = crop(key(load("scroll")))
    save(bleed(fit(rgba, 1280), 8), os.path.join(OUT, "ui_scroll.png"))


def main():
    os.makedirs(OUT, exist_ok=True)
    made = pieces()
    atlas, regions = pack(made)
    save(atlas, os.path.join(OUT, "ui_atlas.png"))
    backdrop()
    chapter_map()
    top, bottom = made.get("_panel_margins", (0, 0))
    with open(os.path.join(ROOT, "scripts", "ui", "ui_atlas.gd"), "w", encoding="utf-8", newline="\n") as f:
        f.write("class_name UiAtlas\n## Where the pieces of the menus' texture lie (textures/ui/ui_atlas.png).\n"
                "## Written by tools/make_ui_textures.py: do not edit by hand.\n\n")
        f.write("const SIZE := Vector2(%d, %d)\n" % (ATLAS, ATLAS))
        f.write("## Rows of the panel kept whole at its top and bottom; what lies between repeats.\n")
        f.write("const PANEL_TOP := %d\nconst PANEL_BOTTOM := %d\n\n" % (top, bottom))
        f.write("## In pixels.\nconst REGIONS := {\n")
        for name in sorted(regions):
            f.write('\t"%s": Rect2(%d, %d, %d, %d),\n' % ((name,) + regions[name]))
        f.write("}\n")
    print("wrote scripts/ui/ui_atlas.gd")


if __name__ == "__main__":
    main()
