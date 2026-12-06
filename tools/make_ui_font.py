"""Draws the game's own display font, "Viking Carve": angular carved block
capitals (A-Z, ÆØÅ, digits, punctuation), painted gold with a dark ink
outline. Every letter is a few thick chisel strokes, so the font is ours and
free to ship. Small letters use the capitals.

Writes fonts/viking_carve.png + fonts/viking_carve.fnt (AngelCode BMFont
text format, which Godot imports).

Run:  python tools/make_ui_font.py   (needs Pillow and numpy)
"""
import math
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
OUT = os.path.join(ROOT, "fonts")

CAP = 88          # height of a capital, pixels
T = 0.18          # stroke thickness, in capitals
SS = 4            # drawn this many times larger, then scaled down
PAD = 8           # room round each glyph for the outline
OUTLINE = 3.0     # ink outline, pixels
LINE = 128        # line height
BASE = 104        # baseline, from the top of the line
GAP = 0.1         # between letters, in capitals
SIZE = 124        # the font size this is: capitals are 0.71 of it, as in most fonts

O = [(0.28, 1), (0.72, 1), (1, 0.76), (1, 0.24), (0.72, 0), (0.28, 0), (0, 0.24), (0, 0.76), (0.28, 1), (0.72, 1)]
A = [[(0, 0), (0.5, 1), (1, 0)], [(0.2, 0.3), (0.8, 0.3)]]
P = [(0, 0), (0, 1), (0.7, 1), (1, 0.82), (1, 0.6), (0.7, 0.42), (0, 0.42)]
SIX = [(0.95, 0.84), (0.72, 1), (0.28, 1), (0, 0.76), (0, 0.22), (0.26, 0), (0.74, 0), (1, 0.2), (1, 0.38),
       (0.74, 0.56), (0, 0.56)]

## char: (width in capitals, strokes[, extras]). Stroke points are 0..1 across
## the glyph's box; a stroke may begin with a number: its own thickness.
## Extras: ("dot", x, y, size).
GLYPHS = {
    "A": (0.80, A),
    "B": (0.68, [[(0, 0), (0, 1), (0.68, 1), (0.9, 0.86), (0.9, 0.66), (0.68, 0.53), (0, 0.53)],
                 [(0.68, 0.53), (1, 0.38), (1, 0.16), (0.78, 0), (0, 0)]]),
    "C": (0.68, [[(1, 0.76), (0.75, 1), (0.28, 1), (0, 0.76), (0, 0.24), (0.28, 0), (0.75, 0), (1, 0.24)]]),
    "D": (0.72, [[(0, 0), (0, 1), (0.62, 1), (1, 0.72), (1, 0.28), (0.62, 0), (0, 0), (0, 0.5)]]),
    "E": (0.60, [[(1, 1), (0, 1), (0, 0), (1, 0)], [(0, 0.52), (0.82, 0.52)]]),
    "F": (0.58, [[(1, 1), (0, 1), (0, 0)], [(0, 0.5), (0.82, 0.5)]]),
    "G": (0.72, [[(1, 0.76), (0.75, 1), (0.28, 1), (0, 0.76), (0, 0.24), (0.28, 0), (0.75, 0), (1, 0.22),
                  (1, 0.48), (0.55, 0.48)]]),
    "H": (0.72, [[(0, 0), (0, 1)], [(1, 0), (1, 1)], [(0, 0.52), (1, 0.52)]]),
    "I": (T, [[(0.5, 0), (0.5, 1)]]),
    "J": (0.52, [[(1, 1), (1, 0.25), (0.7, 0), (0.25, 0), (0, 0.22)]]),
    "K": (0.72, [[(0, 0), (0, 1)], [(1, 1), (0.08, 0.5), (1, 0)]]),
    "L": (0.56, [[(0, 1), (0, 0), (1, 0)]]),
    "M": (0.94, [[(0, 0), (0, 1), (0.5, 0.3), (1, 1), (1, 0)]]),
    "N": (0.76, [[(0, 0), (0, 1), (1, 0), (1, 1)]]),
    "O": (0.76, [O]),
    "P": (0.66, [P]),
    "Q": (0.76, [O, [(0.58, 0.28), (1.06, -0.1)]]),
    "R": (0.70, [P, [(0.5, 0.42), (1, 0)]]),
    "S": (0.66, [[(1, 0.8), (0.76, 1), (0.26, 1), (0, 0.8), (0, 0.64), (0.24, 0.53), (0.76, 0.47), (1, 0.36),
                  (1, 0.2), (0.74, 0), (0.24, 0), (0, 0.2)]]),
    "T": (0.68, [[(0, 1), (1, 1)], [(0.5, 1), (0.5, 0)]]),
    "U": (0.72, [[(0, 1), (0, 0.24), (0.28, 0), (0.72, 0), (1, 0.24), (1, 1)]]),
    "V": (0.78, [[(0, 1), (0.5, 0), (1, 1)]]),
    "W": (1.06, [[(0, 1), (0.25, 0), (0.5, 0.72), (0.75, 0), (1, 1)]]),
    "X": (0.74, [[(0, 0), (1, 1)], [(0, 1), (1, 0)]]),
    "Y": (0.74, [[(0, 1), (0.5, 0.46), (1, 1)], [(0.5, 0.46), (0.5, 0)]]),
    "Z": (0.68, [[(0, 1), (1, 1), (0, 0), (1, 0)]]),
    "Æ": (1.06, [[(0, 0), (0.5, 1), (1, 1)], [(0.5, 1), (0.5, 0), (1, 0)], [(0.5, 0.52), (0.92, 0.52)],
                 [(0.17, 0.3), (0.5, 0.3)]]),
    "Ø": (0.76, [O, [0.6, (-0.04, -0.07), (1.04, 1.07)]]),
    "Å": (0.80, A + [[0.5, (0.5, 1.24), (0.62, 1.31), (0.62, 1.43), (0.5, 1.5), (0.38, 1.43), (0.38, 1.31),
                      (0.5, 1.24), (0.62, 1.31)]]),
    "0": (0.66, [O, [0.55, (0.3, 0.3), (0.7, 0.7)]]),
    "1": (0.40, [[(0, 0.72), (0.75, 1), (0.75, 0)]]),
    "2": (0.64, [[(0, 0.78), (0.26, 1), (0.74, 1), (1, 0.78), (1, 0.58), (0, 0), (1, 0)]]),
    "3": (0.64, [[(0, 0.82), (0.24, 1), (0.76, 1), (1, 0.82), (1, 0.66), (0.72, 0.53), (0.36, 0.53)],
                 [(0.72, 0.53), (1, 0.38), (1, 0.2), (0.76, 0), (0.24, 0), (0, 0.18)]]),
    "4": (0.70, [[(0.74, 0), (0.74, 1), (0, 0.3), (1, 0.3)]]),
    "5": (0.64, [[(1, 1), (0.06, 1), (0, 0.55), (0.7, 0.6), (1, 0.42), (1, 0.2), (0.74, 0), (0.24, 0), (0, 0.18)]]),
    "6": (0.66, [SIX]),
    "7": (0.62, [[(0, 1), (1, 1), (0.34, 0)]]),
    "8": (0.66, [[(0.26, 1), (0.74, 1), (0.95, 0.85), (0.95, 0.67), (0.72, 0.53), (0.28, 0.53), (0.05, 0.67),
                  (0.05, 0.85), (0.26, 1), (0.74, 1)],
                 [(0.28, 0.53), (0, 0.38), (0, 0.18), (0.26, 0), (0.74, 0), (1, 0.18), (1, 0.38), (0.72, 0.53)]]),
    "9": (0.66, [[(1 - x, 1 - y) for x, y in SIX]]),
    ".": (T, [], [("dot", 0.5, 0.0, 1.0)]),
    ",": (T, [[0.6, (0.6, 0.0), (0.2, -0.22)]], [("dot", 0.5, 0.0, 1.0)]),
    ":": (T, [], [("dot", 0.5, 0.0, 1.0), ("dot", 0.5, 0.5, 1.0)]),
    ";": (T, [[0.6, (0.6, 0.0), (0.2, -0.22)]], [("dot", 0.5, 0.0, 1.0), ("dot", 0.5, 0.5, 1.0)]),
    "!": (T, [[(0.5, 1), (0.5, 0.3)]], [("dot", 0.5, 0.0, 1.0)]),
    "?": (0.6, [[(0, 0.8), (0.26, 1), (0.74, 1), (1, 0.8), (1, 0.62), (0.5, 0.42), (0.5, 0.3)]],
          [("dot", 0.5, 0.0, 1.0)]),
    "-": (0.36, [[(0, 0.45), (1, 0.45)]]),
    "–": (0.6, [[(0, 0.45), (1, 0.45)]]),
    "—": (0.8, [[(0, 0.45), (1, 0.45)]]),
    "_": (0.6, [[(0, -0.12), (1, -0.12)]]),
    "+": (0.58, [[(0, 0.45), (1, 0.45)], [(0.5, 0.14), (0.5, 0.76)]]),
    "=": (0.56, [[0.8, (0, 0.6), (1, 0.6)], [0.8, (0, 0.3), (1, 0.3)]]),
    "×": (0.52, [[(0, 0.16), (1, 0.74)], [(0, 0.74), (1, 0.16)]]),
    "/": (0.5, [[(0, -0.05), (1, 1.05)]]),
    "(": (0.34, [[(1, 1.08), (0, 0.76), (0, 0.24), (1, -0.08)]]),
    ")": (0.34, [[(0, 1.08), (1, 0.76), (1, 0.24), (0, -0.08)]]),
    "'": (T, [[0.8, (0.5, 1), (0.5, 0.72)]]),
    "\"": (0.42, [[0.8, (0, 1), (0, 0.72)], [0.8, (1, 1), (1, 0.72)]]),
    "•": (0.3, [], [("dot", 0.5, 0.42, 1.3)]),
    "%": (0.82, [[0.7, (0.1, -0.04), (0.9, 1.04)],
                 [0.55, (0.12, 1), (0.3, 0.88), (0.3, 0.72), (0.12, 0.6), (-0.06, 0.72), (-0.06, 0.88), (0.12, 1),
                  (0.3, 0.88)],
                 [0.55, (0.88, 0.4), (1.06, 0.28), (1.06, 0.12), (0.88, 0), (0.7, 0.12), (0.7, 0.28), (0.88, 0.4),
                  (1.06, 0.28)]]),
    "<": (0.5, [[(1, 0.8), (0, 0.45), (1, 0.1)]]),
    ">": (0.5, [[(0, 0.8), (1, 0.45), (0, 0.1)]]),
    "←": (0.8, [[(1, 0.45), (0.05, 0.45)], [(0.4, 0.78), (0, 0.45), (0.4, 0.12)]]),
    "→": (0.8, [[(0, 0.45), (0.95, 0.45)], [(0.6, 0.78), (1, 0.45), (0.6, 0.12)]]),
    "↑": (0.62, [[(0.5, 0), (0.5, 0.95)], [(0, 0.6), (0.5, 1), (1, 0.6)]]),
    "↓": (0.62, [[(0.5, 1), (0.5, 0.05)], [(0, 0.4), (0.5, 0), (1, 0.4)]]),
}
SPACE = 0.3
NARROW = 0.84      # every letter is drawn this much narrower than set out above: tall, condensed capitals


def wide(char):
    w = GLYPHS[char][0]
    return w * NARROW if w > T else w


def draw(char):
    """The glyph's shape: a float mask, and how far its box lies in from the left and down from the top."""
    spec = GLYPHS[char]
    width, strokes = wide(char), spec[1]
    extras = spec[2] if len(spec) > 2 else []
    cap = CAP * SS
    top = int(0.62 * cap)      # room above the capitals (the ring of Å)
    bottom = int(0.3 * cap)    # and under the baseline
    margin = int(0.3 * cap)
    w = int(width * cap) + 2 * margin
    im = Image.new("L", (w, top + cap + bottom), 0)
    d = ImageDraw.Draw(im)

    def at(p, t):
        x = margin + (t / 2 + p[0] * (width - t)) * cap if width > t else margin + width * cap / 2
        y = top + cap - (t / 2 + p[1] * (1 - t)) * cap
        return (x, y)

    for stroke in strokes:
        t = T
        if isinstance(stroke[0], (int, float)):
            t = T * stroke[0]
            stroke = stroke[1:]
        # Placed as if it had the full thickness, so thin strokes share the box.
        pts = [at(p, T) for p in stroke]
        d.line(pts, fill=255, width=int(t * cap), joint="curve")
        # Chisel ends: a small wedge wider than the stroke, like a cut serif.
        for a, b in ((pts[0], pts[1]), (pts[-1], pts[-2])):
            if stroke[0] == stroke[-2] and len(stroke) > 3:
                break
            ang = math.atan2(a[1] - b[1], a[0] - b[0])
            nx, ny = -math.sin(ang), math.cos(ang)
            h = t * cap * 0.5
            fx, fy = math.cos(ang), math.sin(ang)
            d.polygon([(a[0] + nx * h * 1.22, a[1] + ny * h * 1.22), (a[0] - nx * h * 1.22, a[1] - ny * h * 1.22),
                       (a[0] - nx * h - fx * h * 0.9, a[1] - ny * h - fy * h * 0.9),
                       (a[0] + nx * h - fx * h * 0.9, a[1] + ny * h - fy * h * 0.9)], fill=255)
    for kind, x, y, size in extras:
        cx, cy = at((x, 0), T)[0], top + cap - (T / 2 + y * (1 - T)) * cap
        r = T * cap * 0.56 * size
        d.polygon([(cx, cy - r), (cx + r, cy), (cx, cy + r), (cx - r, cy)], fill=255)
    # A hand-cut wobble, the same for a letter every time.
    rng = np.random.default_rng(sum(ord(c) for c in char) * 7 + 3)
    a = np.asarray(im, np.float32) / 255.0
    h, w = a.shape
    small = (max(2, h // (cap // 3)), max(2, w // (cap // 3)))
    fields = []
    for _ in range(2):
        f = Image.fromarray((rng.random(small) * 255).astype(np.uint8)).resize((w, h), Image.BICUBIC)
        fields.append((np.asarray(f, np.float32) / 255.0 - 0.5) * 2.0 * 0.014 * cap)
    yy, xx = np.mgrid[0:h, 0:w]
    sx = np.clip(xx + fields[0], 0, w - 1).astype(np.int32)
    sy = np.clip(yy + fields[1], 0, h - 1).astype(np.int32)
    a = a[sy, sx]
    im = Image.fromarray((a * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(SS * 0.6))
    im = im.resize((w // SS, im.size[1] // SS), Image.LANCZOS)
    return np.asarray(im, np.float32) / 255.0, margin // SS, top // SS


def blur(a, r):
    return np.asarray(Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8)).filter(
        ImageFilter.GaussianBlur(r)), np.float32) / 255.0


def paint(mask, top):
    """Gold with a bevel and an ink outline: RGBA floats."""
    h, w = mask.shape
    fill = np.clip((mask - 0.45) * 6.0 + 0.5, 0, 1)
    out = np.clip((blur(mask, OUTLINE * 0.55) - 0.06) * 5.0, 0, 1)
    out = np.maximum(out, fill)
    y = (np.arange(h, dtype=np.float32)[:, None] - top) / CAP    # 0 at the top of a capital, 1 at the baseline
    y = np.clip(y, -0.4, 1.2)
    stops = [(-0.4, (1.0, 0.95, 0.66)), (0.0, (1.0, 0.90, 0.56)), (0.45, (0.99, 0.74, 0.30)),
             (0.56, (0.93, 0.60, 0.20)), (1.0, (0.84, 0.47, 0.15)), (1.2, (0.80, 0.44, 0.14))]
    col = np.zeros((h, w, 3), np.float32)
    for c in range(3):
        col[:, :, c] = np.interp(y[:, 0], [s[0] for s in stops], [s[1][c] for s in stops])[:, None]
    # Bevel: light from the top left on the inside of the edge.
    soft = blur(mask, 2.2)
    gy, gx = np.gradient(soft)
    light = np.clip((gx + gy) * 2.6, -0.5, 0.5)
    col = np.clip(col + light[:, :, None] * np.array([0.5, 0.42, 0.25]), 0, 1)
    ink = np.array([0.15, 0.08, 0.035], np.float32)
    rgb = col * fill[:, :, None] + ink * (1 - fill[:, :, None])
    return np.dstack([rgb, out])


def main():
    os.makedirs(OUT, exist_ok=True)
    cells = []
    for char in GLYPHS:
        mask, left, top = draw(char)
        rgba = paint(mask, top)
        ys, xs = np.where(rgba[:, :, 3] > 0.01)
        x0, x1, y0, y1 = xs.min(), xs.max() + 1, ys.min(), ys.max() + 1
        cells.append((char, rgba[y0:y1, x0:x1], x0 - left, y0 - top))
    size = 1024
    high = 512
    atlas = np.zeros((high, size, 4), np.float32)
    x = y = 1
    row = 0
    lines = []
    for char, img, dx, dy in cells:
        h, w = img.shape[:2]
        if x + w + 1 > size:
            x, y, row = 1, y + row + 2, 0
        atlas[y:y + h, x:x + w] = img
        advance = round((wide(char) + GAP) * CAP)
        codes = [ord(char)]
        if char.lower() != char:
            codes.append(ord(char.lower()))
        for code in codes:
            lines.append("char id=%d x=%d y=%d width=%d height=%d xoffset=%d yoffset=%d xadvance=%d page=0 chnl=15"
                         % (code, x, y, w, h, dx, BASE - CAP + dy, advance))
        x += w + 2
        row = max(row, h)
    if y + row > high:
        raise SystemExit("atlas too small")
    for code in (32, 160):
        lines.append("char id=%d x=0 y=0 width=0 height=0 xoffset=0 yoffset=0 xadvance=%d page=0 chnl=15"
                     % (code, round(SPACE * CAP)))
    # Colour bleeds out under the clear pixels, so no dark rim shows when drawn small.
    Image.fromarray((np.clip(atlas, 0, 1) * 255).astype(np.uint8), "RGBA").save(os.path.join(OUT, "viking_carve.png"))
    with open(os.path.join(OUT, "viking_carve.fnt"), "w", encoding="utf-8", newline="\n") as f:
        f.write('info face="Viking Carve" size=%d bold=0 italic=0 charset="" unicode=1 stretchH=100 smooth=1 aa=1 '
                'padding=0,0,0,0 spacing=2,2 outline=0\n' % SIZE)
        f.write("common lineHeight=%d base=%d scaleW=%d scaleH=%d pages=1 packed=0 alphaChnl=0 redChnl=0 "
                "greenChnl=0 blueChnl=0\n" % (LINE, BASE, size, high))
        f.write('page id=0 file="viking_carve.png"\n')
        f.write("chars count=%d\n" % len(lines))
        f.write("\n".join(lines) + "\n")
    print("wrote fonts/viking_carve.fnt, %d glyphs, %d rows used of %d" % (len(lines), y + row, size))
    # A sheet to look at.
    sheet = Image.new("RGBA", (1500, 640), (70, 44, 26, 255))
    pos = {c: (im, dx, dy) for c, im, dx, dy in cells}
    for n, text in enumerate(["FORTSETT KONTROLLER", "INNSTILLINGER PAUSE", "TIL HOVEDMENY ÆØÅ", "LAV MIDDELS HØY 0123456789",
                              "ABCDEFGHIJKLMNOPQRSTUVWXYZ", "REKORD: 1 250 M (+2) 50 % – KJØP! ?,.;/ ←→↑↓"]):
        px = 20
        for ch in text:
            if ch == " ":
                px += round(SPACE * CAP * 0.75)
                continue
            im, dx, dy = pos[ch]
            tile = Image.fromarray((np.clip(im, 0, 1) * 255).astype(np.uint8), "RGBA")
            tile = tile.resize((int(tile.size[0] * 0.75), int(tile.size[1] * 0.75)), Image.LANCZOS)
            sheet.alpha_composite(tile, (px + int(dx * 0.75), 30 + n * 100 + int(dy * 0.75)))
            px += round((wide(ch) + GAP) * CAP * 0.75)
    sheet.save(os.path.join(os.environ.get("UI_SCRATCH", OUT), "font_sheet.png"))


if __name__ == "__main__":
    main()
