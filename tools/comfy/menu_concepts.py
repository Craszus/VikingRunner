"""Mock-ups of three new menu directions for the user to choose from.

The art comes from ComfyUI (menu_gen.py, Z-Image Turbo, text-free); this script
cuts it out, lays the screens out and sets the real Norwegian text with PIL.

Usage: python tools/comfy/menu_concepts.py [a|b|c ...] [screen ...]
Reads  <scratch>/menus2/gen/*.png, writes <scratch>/menus2/<dir>_<screen>.jpg
"""
import os
import sys

from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import menu_kit as K  # noqa: E402

SCRATCH = "C:/Users/jbi_2/AppData/Local/Temp/claude/s/456707099654/scratchpad"
OUT = SCRATCH + "/menus2"
GEN = OUT + "/gen"
SHOTS = SCRATCH + "/env3/after"
L = (1920, 1080)
P = (1080, 1920)

# What the menus really say (scripts/ui/menus.gd, chapter_map.gd, hud.gd).
RECORD, COINS, RUNES = 1840, 760, 5
CHAPTERS = [("Fjordlandet", "open"), ("Den mørke skogen", "open"), ("Tåkeheim", "locked"),
            ("Jutehavet", "locked"), ("Valhalls port", "soon")]
STATE = {"open": "", "locked": "LÅST", "soon": "KOMMER"}
UPDATE = "Ny versjon 0.20.0 – oppdater"

_img = {}


def gen(name):
    if name not in _img:
        _img[name] = Image.open("%s/%s.png" % (GEN, name)).convert("RGB")
    return _img[name]


def cut(name, colour="green", lo=12, hi=50, pad=0):
    k = (name, colour, lo, hi, pad)
    if k not in _img:
        _img[k] = K.key(gen(name), colour, lo, hi, pad=pad)
    return _img[k]


def shot(name, blur=0):
    im = Image.open("%s/%s.png" % (SHOTS, name)).convert("RGB")
    im = K.cover(im, (1990, 1120), (0.5, 0.5)).crop((70, 0, 1990, 1080))  # the version label falls outside
    if blur:
        im = im.filter(ImageFilter.GaussianBlur(blur))
    return im.convert("RGBA")


RUN_SHOT = "3_flag-mud_00074"
PAUSE_SHOT = "1_gravel-mud_00505"


def glyph(kind, size, colour=(255, 255, 255)):
    """Small drawn symbols: play, pause, back, check, restart."""
    s = size * 4
    im = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    c = K.rgba(colour)
    if kind == "play":
        d.polygon([(s * 0.22, s * 0.12), (s * 0.9, s * 0.5), (s * 0.22, s * 0.88)], fill=c)
    elif kind == "pause":
        d.rounded_rectangle((s * 0.2, s * 0.12, s * 0.42, s * 0.88), s * 0.06, fill=c)
        d.rounded_rectangle((s * 0.58, s * 0.12, s * 0.8, s * 0.88), s * 0.06, fill=c)
    elif kind == "back":
        d.polygon([(s * 0.1, s * 0.5), (s * 0.55, s * 0.1), (s * 0.55, s * 0.36), (s * 0.9, s * 0.36),
                   (s * 0.9, s * 0.64), (s * 0.55, s * 0.64), (s * 0.55, s * 0.9)], fill=c)
    elif kind == "check":
        d.line([(s * 0.15, s * 0.55), (s * 0.4, s * 0.8), (s * 0.87, s * 0.2)], fill=c, width=int(s * 0.15), joint="curve")
    elif kind == "again":
        w = int(s * 0.14)
        d.arc((s * 0.14, s * 0.14, s * 0.86, s * 0.86), 40, 330, fill=c, width=w)
        d.polygon([(s * 0.62, s * 0.02), (s * 0.98, s * 0.2), (s * 0.66, s * 0.44)], fill=c)
    return im.resize((size, size), Image.LANCZOS)


def save(im, name):
    path = "%s/%s.jpg" % (OUT, name)
    im.convert("RGB").save(path, quality=90, optimize=True)
    print("wrote", path, os.path.getsize(path) // 1024, "kB")


# =============================================================================
# Shared layouts: the theme T draws the pieces, these place the real content.
# =============================================================================
def pause(T):
    base = T.backdrop("game")
    w, h = T.pause_size
    box = (960 - w // 2, 540 - h // 2, 960 + w // 2, 540 + h // 2)
    x0, y0, x1, y1 = T.panel(base, box, "PAUSE")
    bw = x1 - x0
    gap = 22
    hs = [128, 104, 104, 104]
    total = sum(hs) + gap * 3
    y = y0 + (y1 - y0 - total) // 2
    rows = [("FORTSETT", "primary", "play"), ("KONTROLLER", "secondary", "controls"),
            ("INNSTILLINGER", "secondary", "gear"), ("TIL HOVEDMENY", "tertiary", "ship")]
    for (s, kind, icon), bh in zip(rows, hs):
        T.button(base, (x0, y, x0 + bw, y + bh), s, kind, icon)
        y += bh + gap
    T.pause_button(base, (1920 - 100, 100))
    return base


def settings(T):
    base = T.backdrop("game")
    w, h = T.settings_size
    box = (960 - w // 2, 540 - h // 2, 960 + w // 2, 540 + h // 2)
    x0, y0, x1, y1 = T.panel(base, box, "INNSTILLINGER")
    mid = (x0 + x1) // 2
    colgap = 90
    lx0, lx1 = x0, mid - colgap // 2
    rx0, rx1 = mid + colgap // 2, x1
    button_h = 104
    area = y1 - y0 - button_h - 40
    row = area // 3
    # Left: the three sliders.
    for i, (name, value, frac) in enumerate([("Lydstyrke", "80 %", 0.8), ("Musikk", "60 %", 0.6), ("Sveip", "normal", 0.5)]):
        y = y0 + row * i
        T.text(base, (lx0, y + row * 0.28), name, 44, "label", "lm")
        T.text(base, (lx1, y + row * 0.28), value, 44, "value", "rm")
        T.slider(base, (lx0, y + row * 0.5, lx1, y + row * 0.5 + 56), frac)
    # Right: graphics, the two switches.
    y = y0
    T.text(base, (rx0, y + row * 0.28), "Grafikk", 44, "label", "lm")
    T.segment(base, (rx0, y + row * 0.46, rx1, y + row * 0.46 + 88), ["Lav", "Middels", "Høy"], 2)
    for i, (name, on) in enumerate([("Vibrasjon ved treff", True), ("Vis FPS", False)]):
        yy = y0 + row * (1 + i) + row * 0.45
        T.text(base, (rx0, yy), name, 44, "label", "lm")
        T.toggle(base, (rx1, yy), on)
    # Bottom: camera reset and back.
    by = y1 - button_h
    T.button(base, (lx0, by, lx1, by + button_h), "Tilbakestill kamera", "secondary", None)
    T.button(base, (rx0, by, rx1, by + button_h), "TILBAKE", "primary", "back")
    return base


def over(T):
    base = T.backdrop("game")
    w, h = T.over_size
    box = (960 - w // 2, 540 - h // 2, 960 + w // 2, 540 + h // 2)
    x0, y0, x1, y1 = T.panel(base, box, "TATT AV TROLLET!", "danger")
    mid = x0 + int((x1 - x0) * 0.43)
    # Left: the score.
    lx = (x0 + mid - 30) // 2
    cy = (y0 + y1) // 2
    T.text(base, (lx, cy - 110), "1234 m", 136, "score", "mm")
    T.stat(base, (lx, cy + 30), "coin", "87 mynter", 48)
    T.text(base, (lx, cy + 120), "Rekord: 1840 m", 38, "dim", "mm")
    # Right: what now.
    rx0, rx1 = mid + 30, x1
    hs = [128, 108, 108]
    gap = 24
    y = cy - (sum(hs) + gap * 2) // 2
    for (s, kind, icon), bh in zip([("Fortsett: 100 mynter", "primary", "coin"), ("Spill igjen", "secondary", "again"),
                                    ("Menyen", "tertiary", "ship")], hs):
        T.button(base, (rx0, y, rx1, y + bh), s, kind, icon)
        y += bh + gap
    return base


def over_poor(T):
    """The same when the coins do not reach: the continue button is grey."""
    base = T.backdrop("game")
    w, h = T.over_size
    box = (960 - w // 2, 540 - h // 2, 960 + w // 2, 540 + h // 2)
    x0, y0, x1, y1 = T.panel(base, box, "KRASJ!", "danger")
    mid = x0 + int((x1 - x0) * 0.43)
    lx = (x0 + mid - 30) // 2
    cy = (y0 + y1) // 2
    T.text(base, (lx, cy - 110), "2210 m", 136, "score", "mm")
    T.stat(base, (lx, cy + 30), "coin", "31 mynter", 48)
    T.text(base, (lx, cy + 120), "Ny rekord!", 44, "accent", "mm")
    rx0, rx1 = mid + 30, x1
    hs = [108, 128, 108]
    gap = 24
    y = cy - (sum(hs) + gap * 2) // 2
    for (s, kind, icon), bh in zip([("Fortsett: 400 mynter (du har 60)", "disabled", "coin"),
                                    ("Spill igjen", "primary", "again"), ("Menyen", "tertiary", "ship")], hs):
        T.button(base, (rx0, y, rx1, y + bh), s, kind, icon)
        y += bh + gap
    return base


def chapters(T):
    base = T.backdrop("map")
    T.heading(base, (960, 84), "KAPITTELVALG")
    pts = T.map_points
    T.trail(base, pts)
    for i, ((name, state), at) in enumerate(zip(CHAPTERS, pts)):
        T.node(base, at, i + 1, name, state, selected=(i == 0))
    T.button(base, getattr(T, "back_box", (60, 1080 - 60 - 108, 60 + 380, 1080 - 60)), "TILBAKE", "tertiary", "back")
    T.button(base, getattr(T, "start_box", (1920 - 60 - 460, 1080 - 60 - 120, 1920 - 60, 1080 - 60)), "START", "primary", "play")
    return base


def hud(T):
    base = shot(RUN_SHOT)
    T.hud_parts(base)
    return base


# =============================================================================
# A. Clean modern mobile: painted key art, glass panels, big rounded buttons.
# =============================================================================
class A:
    id = "a"
    pause_size = (720, 770)
    settings_size = (1560, 900)
    over_size = (1400, 760)
    map_points = [(330, 390), (660, 760), (860, 250), (1330, 420), (1290, 740)]
    INK = (18, 34, 58)
    GOLD = (255, 200, 64)

    def icon(self, name, size):
        if name in ("play", "pause", "back", "check", "again"):
            return glyph(name, int(size * 0.72))
        return K.fit(cut("a_ic_" + name, "green"), h=size) if cut("a_ic_" + name).height >= cut("a_ic_" + name).width \
            else K.fit(cut("a_ic_" + name, "green"), w=size)

    def backdrop(self, kind):
        if kind == "game":
            base = shot(PAUSE_SHOT, 9)
            K.darken(base, 0.42, (8, 18, 36))
            return base
        if kind == "map":
            base = K.cover(gen("a_map"), L).convert("RGBA")
            K.vignette(base, 0.45)
            return base

    def panel(self, base, box, title, tone="normal"):
        K.glass(base, box, 44, (12, 24, 44), 0.66, 20)
        x0, y0, x1, y1 = box
        colour = (255, 255, 255) if tone == "normal" else (255, 120, 90)
        K.text(base, ((x0 + x1) // 2, y0 + 78), title, K.font("nunito9", 68), colour, "mm", tracking=3,
               shadow=(0, 4, 4, (0, 0, 0), 0.5))
        # a fine line of knots under the heading
        self.rule(base, (x0 + x1) // 2, y0 + 136, min(420, x1 - x0 - 200))
        return (x0 + 64, y0 + 170, x1 - 64, y1 - 60)

    def rule(self, base, cx, y, w):
        d = ImageDraw.Draw(base)
        col = (255, 208, 96, 200)
        d.line((cx - w // 2, y, cx - 26, y), fill=col, width=3)
        d.line((cx + 26, y, cx + w // 2, y), fill=col, width=3)
        for dx, r in ((0, 11), (-w // 2, 5), (w // 2, 5)):
            d.polygon([(cx + dx - r, y), (cx + dx, y - r), (cx + dx + r, y), (cx + dx, y + r)], fill=col)

    def heading(self, base, at, s):
        w = K.text_size(s, K.font("nunito9", 60), 3)[0] + 120
        K.glass(base, (at[0] - w // 2, at[1] - 52, at[0] + w // 2, at[1] + 52), 52, (12, 24, 44), 0.7, 14)
        K.text(base, at, s, K.font("nunito9", 60), (255, 255, 255), "mm", tracking=3)

    def text(self, base, at, s, size, role="label", anchor="mm"):
        if role == "score":
            return K.text(base, at, s, K.font("nunito9", size), anchor=anchor, gradient=((255, 244, 190), (255, 176, 40)),
                          stroke=5, stroke_fill=(90, 44, 0), shadow=(0, 8, 6, (0, 0, 0), 0.45))
        col = {"label": (255, 255, 255), "value": self.GOLD, "dim": (176, 196, 222), "accent": (120, 235, 160)}[role]
        name = "nunito9" if role in ("value", "accent") else "nunito8"
        return K.text(base, at, s, K.font(name, size), col, anchor, shadow=(0, 3, 3, (0, 0, 0), 0.45))

    def stat(self, base, at, icon, s, size):
        f = K.font("nunito9", size)
        w = K.text_size(s, f)[0]
        ic = self.icon(icon, int(size * 1.25))
        x = at[0] - (w + ic.width + 14) / 2
        K.drop(base, ic, (x, at[1]), "lm", 6, (0, 3), opacity=0.4)
        K.text(base, (x + ic.width + 14, at[1]), s, f, self.GOLD, "lm", shadow=(0, 3, 3, (0, 0, 0), 0.45))

    def button(self, base, box, s, kind="secondary", icon=None, size=None):
        x0, y0, x1, y1 = (round(v) for v in box)
        w, h = x1 - x0, y1 - y0
        lip = 10 if kind != "tertiary" else 0
        r = min(h // 2, 40)
        style = {
            "primary": ((255, 232, 130), (255, 196, 56), (255, 150, 28), (176, 84, 8), (110, 52, 0)),
            "secondary": ((98, 178, 240), (58, 138, 222), (36, 100, 196), (20, 58, 128), (14, 44, 100)),
            "disabled": ((150, 158, 170), (126, 134, 148), (104, 112, 126), (66, 72, 84), (56, 62, 74)),
        }
        if kind == "tertiary":
            face = K.rrect((w, h), r, (255, 255, 255, 34), (255, 255, 255, 16), border=(255, 255, 255, 120), border_w=3)
            sh, pad = K.shadow_of(face, 10, (0, 0, 0), 0.25)
            K.paste(base, sh, (x0 - pad, y0 - pad + 6))
            region = base.crop((x0, y0, x1, y1)).filter(ImageFilter.GaussianBlur(10))
            region.putalpha(K.rmask((w, h), r))
            base.alpha_composite(region, (x0, y0))
            base.alpha_composite(face, (x0, y0))
            ink, col = (10, 20, 36), (255, 255, 255)
        else:
            top, midc, bot, lipc, ink = style[kind]
            under = K.rrect((w, h), r, lipc)
            K.drop(base, under, (x0, y0), "lt", 12, (0, 10), opacity=0.45)
            face = K.rrect((w, h - lip), r, top, bot, midc, border=(255, 255, 255, 70), border_w=3, inner_hi=((255, 255, 255), 90))
            base.alpha_composite(face, (x0, y0))
            col = (255, 255, 255) if kind != "disabled" else (222, 226, 232)
        cy = y0 + (h - lip) // 2
        fs = size or int(h * 0.44)
        tx0, tx1 = x0 + 36, x1 - 36
        if icon:
            isz = int((h - lip) * 0.66)
            ic = self.icon(icon, isz)
            if kind == "disabled":
                ic = K.grey(ic, 0.9)
            K.drop(base, ic, (x0 + 28 + isz // 2, cy), "mm", 5, (0, 3), opacity=0.35)
            tx0 = x0 + 28 + isz + 16
        f = K.fit_font("nunito9", s, fs, tx1 - tx0, 1)
        cx = (x0 + x1) // 2 if not icon else max((x0 + x1) // 2, tx0 + K.text_size(s, f, 1)[0] / 2)
        cx = min(cx, tx1 - K.text_size(s, f, 1)[0] / 2)
        K.text(base, (cx, cy), s, f, col, "mm", tracking=1, stroke=3 if kind != "tertiary" else 0, stroke_fill=ink,
               shadow=(0, 4, 2, ink, 0.6))

    def slider(self, base, box, frac):
        x0, y0, x1, y1 = (round(v) for v in box)
        cy = (y0 + y1) // 2
        th = 20
        track = K.rrect((x1 - x0, th), th // 2, (6, 14, 28, 220), border=(255, 255, 255, 50), border_w=2)
        base.alpha_composite(track, (x0, cy - th // 2))
        fw = int((x1 - x0) * frac)
        fill = K.rrect((max(th, fw), th), th // 2, (255, 226, 120), (255, 160, 32))
        base.alpha_composite(fill, (x0, cy - th // 2))
        k = 56
        knob = K.rrect((k, k), k // 2, (255, 255, 255), (220, 228, 240), border=(255, 190, 60), border_w=6)
        K.drop(base, knob, (x0 + fw, cy), "mm", 8, (0, 5), opacity=0.5)

    def toggle(self, base, at, on):
        w, h = 132, 68
        at = (int(at[0]), int(at[1]))
        x, y = at[0] - w, at[1] - h // 2
        tr = K.rrect((w, h), h // 2, (70, 214, 140), (38, 170, 104), border=(255, 255, 255, 80), border_w=3) if on else \
            K.rrect((w, h), h // 2, (40, 52, 72, 230), (30, 40, 58, 230), border=(255, 255, 255, 60), border_w=3)
        base.alpha_composite(tr, (x, y))
        k = h - 14
        knob = K.rrect((k, k), k // 2, (255, 255, 255), (222, 230, 240))
        K.drop(base, knob, (x + (w - 7 - k // 2 if on else 7 + k // 2), at[1]), "mm", 5, (0, 3), opacity=0.45)

    def segment(self, base, box, options, selected):
        x0, y0, x1, y1 = (round(v) for v in box)
        w, h = x1 - x0, y1 - y0
        tr = K.rrect((w, h), h // 2, (6, 14, 28, 210), border=(255, 255, 255, 50), border_w=2)
        base.alpha_composite(tr, (x0, y0))
        cw = w / len(options)
        for i, s in enumerate(options):
            cx = x0 + cw * (i + 0.5)
            if i == selected:
                pill = K.rrect((int(cw) - 12, h - 12), (h - 12) // 2, (255, 232, 130), (255, 150, 28), (255, 196, 56),
                               inner_hi=((255, 255, 255), 80))
                K.drop(base, pill, (cx, y0 + h // 2), "mm", 6, (0, 4), opacity=0.4)
                K.text(base, (cx, y0 + h // 2), s, K.font("nunito9", 40), (255, 255, 255), "mm", stroke=3, stroke_fill=(110, 52, 0))
            else:
                K.text(base, (cx, y0 + h // 2), s, K.font("nunito8", 38), (190, 206, 228), "mm")

    def pause_button(self, base, at, r=52):
        K.glass(base, (at[0] - r, at[1] - r, at[0] + r, at[1] + r), r, (12, 24, 44), 0.6, 10, shadow=False)
        K.paste(base, glyph("pause", int(r * 0.95)), at, "mm")

    def trail(self, base, pts):
        d = ImageDraw.Draw(base)
        for a, b in zip(pts, pts[1:]):
            n = int(((a[0] - b[0]) ** 2 + (a[1] - b[1]) ** 2) ** 0.5 // 34)
            for i in range(1, n):
                x = a[0] + (b[0] - a[0]) * i / n
                y = a[1] + (b[1] - a[1]) * i / n
                d.ellipse((x - 9, y - 7, x + 9, y + 11), fill=(20, 30, 50, 120))
                d.ellipse((x - 8, y - 8, x + 8, y + 8), fill=(255, 255, 255, 235))

    def node(self, base, at, n, name, state, selected):
        r = 62 if selected else 50
        if state == "open":
            disc = K.rrect((r * 2, r * 2), r, (255, 232, 130), (255, 150, 28), (255, 196, 56), border=(255, 255, 255), border_w=7,
                           inner_hi=((255, 255, 255), 70))
        else:
            disc = K.rrect((r * 2, r * 2), r, (120, 132, 150), (78, 88, 106), border=(214, 222, 234), border_w=7)
        K.drop(base, disc, at, "mm", 10, (0, 8), opacity=0.55, glow=(18, (255, 240, 170), 2.2) if selected else None)
        if state == "open":
            K.text(base, at, str(n), K.font("nunito9", int(r * 1.05)), (255, 255, 255), "mm", stroke=4, stroke_fill=(110, 52, 0))
        else:
            K.paste(base, self.icon("lock", int(r * 1.15)), at, "mm")
        f = K.font("nunito9", 34)
        note = STATE[state]
        tw = K.text_size(name, f)[0]
        w = int(tw) + 56
        h = 60 if not note else 92
        y0 = at[1] + r + 14
        K.glass(base, (at[0] - w // 2, y0, at[0] + w // 2, y0 + h), 28, (12, 24, 44), 0.74, 10,
                border=(255, 214, 110, 230) if selected else (255, 255, 255, 60), border_w=3 if selected else 2)
        K.text(base, (at[0], y0 + 30), name, f, (255, 255, 255), "mm")
        if note:
            K.text(base, (at[0], y0 + 68), note, K.font("nunito8", 24), (255, 196, 110) if state == "soon" else (176, 196, 222),
                   "mm", tracking=3)

    def chip(self, base, x, y, h, parts, pad=22):
        """A glass pill holding icons and text; parts = [("icon", name) | ("text", s, font, colour)]. Returns x1."""
        w = pad
        sizes = []
        for p in parts:
            if p[0] == "icon":
                ic = self.icon(p[1], int(h * 0.74))
                sizes.append(ic)
                w += ic.width + 10
            else:
                sizes.append(K.text_size(p[1], p[2])[0])
                w += int(sizes[-1]) + 12
        w += pad - 10
        K.glass(base, (x, y, x + w, y + h), h // 2, (10, 22, 42), 0.58, 12, shadow=True)
        cx = x + pad
        for p, sz in zip(parts, sizes):
            if p[0] == "icon":
                K.drop(base, sz, (cx, y + h // 2), "lm", 4, (0, 2), opacity=0.4)
                cx += sz.width + 10
            else:
                K.text(base, (cx, y + h // 2), p[1], p[2], p[3], "lm", shadow=(0, 3, 2, (0, 0, 0), 0.5))
                cx += int(sz) + 12
        return x + w

    def hud_parts(self, base):
        x = self.chip(base, 36, 32, 84, [("text", "1234 m", K.font("nunito9", 52), (255, 255, 255))], 30)
        self.chip(base, x + 16, 32, 84, [("icon", "rune"), ("text", "87", K.font("nunito9", 48), self.GOLD)])
        # the 2D sections: hearts and the level's runes
        parts = [("icon", "heart")] * 3
        x = 36
        h = 68
        K.glass(base, (x, 132, x + 5 * 58 + 34, 132 + h), h // 2, (10, 22, 42), 0.58, 12)
        for i in range(5):
            ic = self.icon("heart", 46)
            if i >= 3:
                ic = K.grey(ic, 1.0, 0.45)
                ic.putalpha(ic.getchannel("A").point(lambda v: int(v * 0.6)))
            K.paste(base, ic, (x + 22 + i * 58, 132 + h // 2), "lm")
        x2 = x + 5 * 58 + 34 + 16
        K.glass(base, (x2, 132, x2 + 170, 132 + h), h // 2, (10, 22, 42), 0.58, 12)
        d = ImageDraw.Draw(base)
        d.polygon([(x2 + 44, 132 + 14), (x2 + 64, 132 + 34), (x2 + 44, 132 + 54), (x2 + 24, 132 + 34)], fill=(96, 240, 255))
        K.text(base, (x2 + 78, 132 + h // 2), "1/3", K.font("nunito9", 40), (96, 240, 255), "lm", shadow=(0, 3, 2, (0, 0, 0), 0.5))
        self.pause_button(base, (1920 - 92, 88), 56)

    # ---- the start menu -----------------------------------------------------
    def stats(self, base, box):
        """Record and coins side by side, the runes and what they give below."""
        x0, y0, x1, y1 = box
        gap = 14
        h = (y1 - y0 - gap) // 2
        half = (x1 - x0 - gap) // 2
        for i, (icon, label, value) in enumerate([("record", "REKORD", "%d m" % RECORD), ("coin", "MYNTER", "%d" % COINS)]):
            cx0 = x0 + i * (half + gap)
            K.glass(base, (cx0, y0, cx0 + half, y0 + h), 30, (10, 22, 42), 0.62, 16)
            ic = self.icon(icon, int(h * 0.66))
            K.drop(base, ic, (cx0 + 22, y0 + h // 2), "lm", 5, (0, 3), opacity=0.4)
            tx = cx0 + 22 + ic.width + 16
            K.text(base, (tx, y0 + h * 0.27), label, K.font("nunito8", 22), (176, 200, 230), "lm", tracking=3)
            K.text(base, (tx, y0 + h * 0.64), value, K.font("nunito9", 46), (255, 255, 255), "lm")
        ry = y0 + h + gap
        K.glass(base, (x0, ry, x1, ry + h), 30, (10, 22, 42), 0.62, 16)
        ic = self.icon("rune", int(h * 0.66))
        K.drop(base, ic, (x0 + 22, ry + h // 2), "lm", 5, (0, 3), opacity=0.4)
        tx = x0 + 22 + ic.width + 16
        K.text(base, (tx, ry + h * 0.27), "RUNER", K.font("nunito8", 22), (176, 200, 230), "lm", tracking=3)
        b = K.text(base, (tx, ry + h * 0.64), "%d" % RUNES, K.font("nunito9", 46), (255, 255, 255), "lm")
        bx0, bx1 = tx + 132, x1 - 74
        K.text(base, (bx0, ry + h * 0.27), "9 gir et ekstra hjerte", K.font("nunito8", 24), (255, 255, 255), "lm")
        by = int(ry + h * 0.56)
        base.alpha_composite(K.rrect((bx1 - bx0, 16), 8, (6, 14, 28, 230), border=(255, 255, 255, 40), border_w=1), (bx0, by))
        base.alpha_composite(K.rrect((int((bx1 - bx0) * RUNES / 9), 16), 8, (130, 246, 255), (60, 190, 230)), (bx0, by))
        K.drop(base, self.icon("heart", 46), (bx1 + 30, ry + h // 2), "mm", 4, (0, 3), opacity=0.4)

    def tiles(self, base, box, gap=22):
        x0, y0, x1, y1 = box
        items = [("Oppgraderinger", "shop"), ("Kontroller", "controls"), ("Innstillinger", "gear")]
        tw = (x1 - x0 - gap * 2) / 3
        for i, (s, icon) in enumerate(items):
            tx0 = round(x0 + i * (tw + gap))
            tx1 = round(tx0 + tw)
            K.glass(base, (tx0, y0, tx1, y1), 34, (12, 26, 48), 0.62, 14, border=(255, 255, 255, 80))
            h = y1 - y0
            ic = self.icon(icon, int(h * 0.5))
            K.drop(base, ic, ((tx0 + tx1) // 2, y0 + h * 0.4), "mm", 6, (0, 4), opacity=0.4)
            K.text(base, ((tx0 + tx1) // 2, y1 - h * 0.17), s, K.fit_font("nunito9", s, 30, tw - 24), (255, 255, 255), "mm",
                   shadow=(0, 3, 2, (0, 0, 0), 0.5))

    def update(self, base, at, anchor="lm"):
        f = K.font("nunito8", 28)
        w = int(K.text_size(UPDATE, f)[0]) + 96
        x = at[0] if anchor[0] == "l" else at[0] - w // 2
        K.glass(base, (x, at[1] - 34, x + w, at[1] + 34), 34, (16, 60, 44), 0.7, 12, border=(120, 235, 160, 200))
        d = ImageDraw.Draw(base)
        d.ellipse((x + 24, at[1] - 11, x + 46, at[1] + 11), fill=(120, 235, 160))
        K.text(base, (x + 62, at[1]), UPDATE, f, (255, 255, 255), "lm")

    def start_L(self):
        base = K.cover(gen("a_key_L3"), L).convert("RGBA")
        # calm the right side so the type reads
        g = Image.new("RGBA", L, (8, 20, 40, 0))
        m = Image.linear_gradient("L").rotate(90, expand=True).resize(L)
        g.putalpha(m.point(lambda v: int(max(0, v - 110) * 1.05)))
        base.alpha_composite(g)
        x0, x1 = 1130, 1830
        logo = K.fit(cut("logo_a2", "green", 12, 50), w=520)
        K.drop(base, logo, ((x0 + x1) // 2, 30), "mt", 16, (0, 12), opacity=0.5)
        self.stats(base, (x0, 326, x1, 516))
        self.button(base, (x0, 548, x1, 548 + 168), "SPILL", "primary", "play", 92)
        self.tiles(base, (x0, 752, x1, 752 + 190))
        self.update(base, (x0 + 350, 1000), "mm")
        K.text(base, (30, 1052), "v0.20.0", K.font("nunito7", 22), (255, 255, 255), "lm", opacity=0.6)
        return base

    def start_P(self):
        base = K.cover(gen("a_key_P2"), P).convert("RGBA")
        g = Image.new("RGBA", P, (8, 20, 40, 0))
        m = Image.linear_gradient("L").resize(P)
        g.putalpha(m.point(lambda v: int(max(0, v - 150) * 2.0)))
        base.alpha_composite(g)
        logo = K.fit(cut("logo_a2", "green", 12, 50), w=640)
        K.drop(base, logo, (540, 44), "mt", 18, (0, 14), opacity=0.5)
        self.stats(base, (70, 440, 1010, 616))
        self.button(base, (70, 1340, 1010, 1340 + 190), "SPILL", "primary", "play", 104)
        self.tiles(base, (70, 1570, 1010, 1570 + 210))
        self.update(base, (540, 1846), "mm")
        return base


SCREENS = ["start_L", "start_P", "pause", "settings", "over", "over_poor", "chapters", "hud"]
SHARED = {"pause": pause, "settings": settings, "over": over, "over_poor": over_poor, "chapters": chapters, "hud": hud}


def main():
    import importlib
    themes = {"a": A}
    sys.modules["menu_concepts"] = sys.modules[__name__]
    themes.update(importlib.import_module("menu_concepts_bc").THEMES)
    args = sys.argv[1:]
    dirs = [a for a in args if a in themes] or list(themes)
    screens = [a for a in args if a in SCREENS] or SCREENS
    for d in dirs:
        T = themes[d]()
        for s in screens:
            im = getattr(T, s)() if hasattr(T, s) else SHARED[s](T)
            save(im, "%s_%s" % (d, s))


if __name__ == "__main__":
    main()
