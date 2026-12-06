"""Turns the pictures painted for the menus (art/generated/ui, made by
tools/comfy/ui_paint.py) into the textures the menus are drawn with
(scripts/ui/ui_theme.gd):

  textures/ui/ui_key_wide.jpg   the key art behind the start menu, lying
  textures/ui/ui_key_tall.jpg   ... and upright
  textures/ui/ui_map_wide.jpg   the chapter map, lying
  textures/ui/ui_map_tall.jpg   ... and upright
  textures/ui/ui_logo.png       the VIKING RUNNER logo
  textures/ui/ui_atlas.png      icons, the button faces (nine-slices, drawn
                                here), the slider knob and small symbols
  scripts/ui/ui_atlas.gd        where each piece lies (UiAtlas)

Everything in the atlas is at twice the size the menus are laid out in
(720 units across the short side), so it stays sharp on a phone.

Run:  python tools/make_ui_textures.py   (needs Pillow and numpy)
"""
import os
import sys

from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
sys.path.insert(0, os.path.join(ROOT, "tools", "comfy"))
import menu_kit as K  # noqa: E402

SRC = os.path.join(ROOT, "art", "generated", "ui")
OUT = os.path.join(ROOT, "textures", "ui")
ATLAS = 1024
GUTTER = 4
ICONS = ["coin", "rune", "heart", "record", "shop", "controls", "gear", "lock", "shield", "ship", "axe", "stick"]
ICON = 144

## The button faces: top, middle, bottom of the face, the lip under it.
FACES = {
    "primary": ((255, 232, 130), (255, 196, 56), (255, 150, 28), (176, 84, 8)),
    "secondary": ((98, 178, 240), (58, 138, 222), (36, 100, 196), (20, 58, 128)),
    "disabled": ((150, 158, 170), (126, 134, 148), (104, 112, 126), (66, 72, 84)),
}
RADIUS = 54 ## of a button's corners
LIP = 14 ## the darker edge under a button's face
PAD = 28 ## room around a button for its shadow
FACE = RADIUS * 2 + 12 ## the face of a button, across and down


def load(name):
    return Image.open(os.path.join(SRC, name + ".png")).convert("RGB")


def glyph(kind, size):
    """The small white symbols, drawn here."""
    s = size * 4
    im = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    c = (255, 255, 255, 255)

    def arrow(points):
        d.polygon([(s * x, s * y) for x, y in points], fill=c)
    if kind == "play":
        arrow([(0.22, 0.12), (0.9, 0.5), (0.22, 0.88)])
    elif kind == "pause":
        d.rounded_rectangle((s * 0.2, s * 0.12, s * 0.42, s * 0.88), s * 0.06, fill=c)
        d.rounded_rectangle((s * 0.58, s * 0.12, s * 0.8, s * 0.88), s * 0.06, fill=c)
    elif kind == "back":
        arrow([(0.1, 0.5), (0.55, 0.1), (0.55, 0.36), (0.9, 0.36), (0.9, 0.64), (0.55, 0.64), (0.55, 0.9)])
    elif kind == "up":
        arrow([(0.5, 0.08), (0.9, 0.52), (0.64, 0.52), (0.64, 0.92), (0.36, 0.92), (0.36, 0.52), (0.1, 0.52)])
    elif kind == "down":
        arrow([(0.5, 0.92), (0.9, 0.48), (0.64, 0.48), (0.64, 0.08), (0.36, 0.08), (0.36, 0.48), (0.1, 0.48)])
    elif kind == "swipe":
        arrow([(0.04, 0.5), (0.34, 0.2), (0.34, 0.38), (0.66, 0.38), (0.66, 0.2), (0.96, 0.5), (0.66, 0.8), (0.66, 0.62),
               (0.34, 0.62), (0.34, 0.8)])
    elif kind == "update":
        arrow([(0.5, 0.7), (0.84, 0.36), (0.62, 0.36), (0.62, 0.06), (0.38, 0.06), (0.38, 0.36), (0.16, 0.36)])
        d.rounded_rectangle((s * 0.12, s * 0.8, s * 0.88, s * 0.94), s * 0.05, fill=c)
    elif kind == "again":
        d.arc((s * 0.14, s * 0.14, s * 0.86, s * 0.86), 40, 330, fill=c, width=int(s * 0.14))
        arrow([(0.62, 0.02), (0.98, 0.2), (0.66, 0.44)])
    elif kind == "rune":
        # the level's runes in the 2D sections: a diamond
        arrow([(0.5, 0.06), (0.94, 0.5), (0.5, 0.94), (0.06, 0.5)])
    return im.resize((size, size), Image.LANCZOS)


def face(kind, pressed):
    """A button as a nine-slice: its face over the lip, with a soft shadow."""
    top, mid, bottom, lip = FACES[kind]
    w, h = FACE + PAD * 2, FACE + LIP + PAD * 2
    out = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    under = K.rrect((FACE, FACE + LIP), RADIUS, lip)
    shadow, pad = K.shadow_of(under, 9, (0, 0, 0), 0.3 if pressed else 0.45)
    K.paste(out, shadow, (PAD - pad, PAD - pad + (5 if pressed else 12)))
    K.paste(out, under, (PAD, PAD))
    top_face = K.rrect((FACE, FACE), RADIUS, top, bottom, mid, border=(255, 255, 255, 70), border_w=4,
                       inner_hi=((255, 255, 255), 90))
    if pressed:
        top_face = K.tint(top_face, (0, 0, 0), 0.07)
    K.paste(out, top_face, (PAD, PAD + (LIP - 4 if pressed else 0)))
    return out


def glass(pressed):
    """The quiet button: clear glass with a light rim."""
    w = FACE + PAD * 2
    out = Image.new("RGBA", (w, w), (0, 0, 0, 0))
    body = K.rrect((FACE, FACE), RADIUS, (255, 255, 255, 74 if pressed else 40), (255, 255, 255, 40 if pressed else 18),
                   border=(255, 255, 255, 130), border_w=4)
    shadow, pad = K.shadow_of(body, 8, (0, 0, 0), 0.22)
    # (the shadow only shows outside the glass)
    hole = Image.new("L", shadow.size, 255)
    hole.paste(body.getchannel("A").point(lambda v: 255 - v), (pad, pad))
    shadow.putalpha(Image.composite(shadow.getchannel("A"), Image.new("L", shadow.size, 0), hole))
    K.paste(out, shadow, (PAD - pad, PAD - pad + 7))
    K.paste(out, body, (PAD, PAD))
    return out


def pill():
    """What is chosen in a row of choices: a gold pill."""
    r = 48
    return K.rrect((r * 2 + 8, r * 2 + 8), r, FACES["primary"][0], FACES["primary"][2], FACES["primary"][1],
                   inner_hi=((255, 255, 255), 80))


def knob():
    """The slider's knob: white, with a gold ring and a shadow."""
    k = 76
    out = Image.new("RGBA", (k + 32, k + 32), (0, 0, 0, 0))
    disc = K.rrect((k, k), k // 2, (255, 255, 255), (220, 228, 240), border=(255, 190, 60), border_w=8)
    K.drop(out, disc, (16, 12), "lt", 7, (0, 6), opacity=0.5)
    return out


def dot():
    """A switch's knob: plain white, with a shadow."""
    k = 72
    out = Image.new("RGBA", (k + 24, k + 24), (0, 0, 0, 0))
    disc = K.rrect((k, k), k // 2, (255, 255, 255), (222, 230, 240))
    K.drop(out, disc, (12, 9), "lt", 5, (0, 4), opacity=0.45)
    return out


def main():
    os.makedirs(OUT, exist_ok=True)
    for name in ("key_wide", "key_tall", "map_wide", "map_tall"):
        load(name).save(os.path.join(OUT, "ui_%s.jpg" % name), quality=92, optimize=True)
    logo = K.fit(K.key(load("logo"), "green", 12, 50), w=720)
    logo.save(os.path.join(OUT, "ui_logo.png"), optimize=True)

    pieces = {}
    for name in ICONS:
        im = K.key(load("ic_" + name), "green", 12, 50)
        pieces[name] = K.fit(im, h=ICON) if im.height >= im.width else K.fit(im, w=ICON)
    for name in ("play", "pause", "back", "up", "down", "swipe", "update", "again", "rune"):
        pieces["g_" + name] = glyph(name, 96)
    for kind in FACES:
        pieces["b_" + kind] = face(kind, False)
        if kind != "disabled":
            pieces["b_" + kind + "_down"] = face(kind, True)
    pieces["b_glass"] = glass(False)
    pieces["b_glass_down"] = glass(True)
    pieces["pill"] = pill()
    pieces["knob"] = knob()
    pieces["dot"] = dot()

    # Shelves, tallest first.
    atlas = Image.new("RGBA", (ATLAS, ATLAS), (0, 0, 0, 0))
    regions = {}
    x = y = GUTTER
    row = 0
    for name in sorted(pieces, key=lambda n: (-pieces[n].height, n)):
        im = pieces[name]
        if x + im.width + GUTTER > ATLAS:
            x = GUTTER
            y += row + GUTTER
            row = 0
        if y + im.height + GUTTER > ATLAS:
            raise SystemExit("the atlas is full at " + name)
        atlas.paste(im, (x, y))
        regions[name] = (x, y, im.width, im.height)
        x += im.width + GUTTER
        row = max(row, im.height)
    atlas.save(os.path.join(OUT, "ui_atlas.png"), optimize=True)
    with open(os.path.join(ROOT, "scripts", "ui", "ui_atlas.gd"), "w", encoding="utf-8", newline="\n") as f:
        f.write("class_name UiAtlas\n## Where the pieces of the menus' texture lie (textures/ui/ui_atlas.png).\n"
                "## Written by tools/make_ui_textures.py: do not edit by hand.\n\n")
        f.write("## The atlas is drawn at this share of its size (it is painted at twice the menus' units).\n")
        f.write("const SCALE := 0.5\n")
        f.write("## Buttons, in atlas pixels: the room around a face for its shadow, the corner, the lip under the face.\n")
        f.write("const PAD := %d\nconst RADIUS := %d\nconst LIP := %d\n\n" % (PAD, RADIUS, LIP))
        f.write("## In pixels.\nconst REGIONS := {\n")
        for name in sorted(regions):
            f.write('\t"%s": Rect2(%d, %d, %d, %d),\n' % ((name,) + regions[name]))
        f.write("}\n")
    print("atlas: %d pieces, %d rows used of %d" % (len(regions), y + row, ATLAS))


if __name__ == "__main__":
    main()
