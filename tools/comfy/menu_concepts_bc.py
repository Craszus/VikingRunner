"""Directions B (the saga book) and C (runestone and gold) of menu_concepts.py."""
from PIL import Image, ImageDraw, ImageFilter

import menu_kit as K
import menu_concepts as M
from menu_concepts import L, P, RECORD, COINS, RUNES, STATE, UPDATE, cut, gen, glyph, shot


# =============================================================================
# B. The illustrated saga book: parchment, ink, watercolour, ribbons and wax.
# =============================================================================
class B:
    id = "b"
    pause_size = (800, 900)
    settings_size = (1640, 980)
    over_size = (1520, 820)
    map_points = [(330, 330), (760, 800), (1050, 270), (1400, 470), (1450, 760)]
    back_box = (60, 40, 400, 140)
    start_box = (1000, 930, 1420, 1050)
    INK = (62, 38, 22)
    RED = (150, 34, 26)
    CREAM = (255, 246, 222)
    DIM = (120, 92, 64)

    def icon(self, name, size):
        if name in ("play", "pause", "back", "check", "again"):
            return glyph(name, int(size * 0.66), self.CREAM)
        im = cut("b_ic_" + name, "green", 4, 24)
        return K.fit(im, h=size) if im.height >= im.width else K.fit(im, w=size)

    def backdrop(self, kind):
        if kind == "game":
            base = shot(M.PAUSE_SHOT, 8)
            K.darken(base, 0.38, (58, 36, 16))
            K.vignette(base, 0.5)
            return base
        if kind == "map":
            base = K.cover(gen("b_map"), L).convert("RGBA")
            return base

    def sheet(self, base, box, tall=False):
        x0, y0, x1, y1 = box
        if tall:
            im = cut("b_sheet2", "magenta")
            m = (110, 120, 110, 120)
        else:
            im = cut("b_sheet", "magenta")
            m = (150, 130, 150, 130)
        sc = min(1.0, (x1 - x0) / 3 / m[0], (y1 - y0) / 3 / m[1])
        im = K.nine(im, (x1 - x0, y1 - y0), m, sc)
        K.drop(base, im, (x0, y0), "lt", 24, (0, 18), opacity=0.6)

    def flourish(self, base, cx, y, w, colour=None):
        d = ImageDraw.Draw(base)
        col = K.rgba(colour or self.DIM, 210)
        d.line((cx - w // 2, y, cx - 30, y), fill=col, width=3)
        d.line((cx + 30, y, cx + w // 2, y), fill=col, width=3)
        for dx, r in ((0, 10), (-22, 5), (22, 5)):
            d.polygon([(cx + dx - r, y), (cx + dx, y - r), (cx + dx + r, y), (cx + dx, y + r)], fill=K.rgba(self.RED, 230))
        for sx in (-1, 1):
            d.arc((cx + sx * w // 2 - 14, y - 14, cx + sx * w // 2 + 14, y + 14), 90 if sx > 0 else 270, 270 if sx > 0 else 90, fill=col, width=3)

    def panel(self, base, box, title, tone="normal"):
        x0, y0, x1, y1 = box
        self.sheet(base, box, tall=(y1 - y0) > (x1 - x0))
        cx = (x0 + x1) // 2
        f = K.font("serif7", 70)
        # an illuminated first letter: red, the rest in ink
        first, rest = title[0], title[1:]
        w = K.text_size(title, f, 2)[0]
        K.text(base, (cx - w / 2, y0 + 128), first, f, self.RED, "lm", tracking=2)
        K.text(base, (cx - w / 2 + K.text_size(first, f)[0] + 2, y0 + 128), rest, f, self.RED if tone == "danger" else self.INK, "lm", tracking=2)
        self.flourish(base, cx, y0 + 190, min(460, x1 - x0 - 260))
        return (x0 + 110, y0 + 222, x1 - 110, y1 - 104)

    def heading(self, base, at, s):
        f = K.font("serif7", 54)
        w = int(K.text_size(s, f, 3)[0]) + 300
        self.ribbon(base, (at[0] - w // 2, at[1] - 62, at[0] + w // 2, at[1] + 62), "red")
        K.text(base, (at[0], at[1] - 4), s, f, self.CREAM, "mm", tracking=3, shadow=(0, 3, 2, (70, 10, 6), 0.7))

    def text(self, base, at, s, size, role="label", anchor="mm"):
        if role == "score":
            return K.text(base, at, s, K.font("serif7", size), self.RED, anchor)
        col = {"label": self.INK, "value": self.RED, "dim": self.DIM, "accent": (30, 110, 90)}[role]
        name = "serifi" if role == "dim" else ("serifbi" if role == "accent" else "serif7")
        return K.text(base, at, s, K.font(name, size), col, anchor)

    def stat(self, base, at, icon, s, size):
        f = K.font("serif7", size)
        w = K.text_size(s, f)[0]
        ic = self.icon(icon, int(size * 1.4))
        x = at[0] - (w + ic.width + 14) / 2
        K.paste(base, ic, (x, at[1]), "lm")
        K.text(base, (x + ic.width + 14, at[1]), s, f, self.INK, "lm")

    def ribbon(self, base, box, colour, grey=False):
        x0, y0, x1, y1 = (round(v) for v in box)
        im = cut("b_ribbon_red", "green", 8, 40) if colour == "red" else cut("b_ribbon_blue2", "green", 8, 40)
        im = K.fit(im, h=y1 - y0)
        end = int(im.width * 0.16)
        im = K.nine(im, (x1 - x0, y1 - y0), (end, 0, end, 0))
        if grey:
            im = K.grey(im, 0.92, 0.9)
        K.drop(base, im, (x0, y0), "lt", 9, (0, 8), (40, 20, 6), 0.45)

    def button(self, base, box, s, kind="secondary", icon=None, size=None):
        x0, y0, x1, y1 = (round(v) for v in box)
        w, h = x1 - x0, y1 - y0
        cy = (y0 + y1) // 2
        if kind == "tertiary":
            # a cream tab with an inked double border
            tab = K.rrect((w - 80, h - 16), 14, (250, 238, 208), (236, 218, 180), border=self.INK, border_w=4)
            K.drop(base, tab, (x0 + 40, y0 + 8), "lt", 6, (0, 5), (40, 20, 6), 0.35)
            d = ImageDraw.Draw(base)
            d.rounded_rectangle((x0 + 50, y0 + 18, x1 - 51, y1 - 19), 8, outline=K.rgba(self.DIM, 150), width=2)
            col, sh = self.INK, None
            if icon in ("back", "play", "again"):
                ic = glyph(icon, int(h * 0.36), self.INK)
            else:
                ic = self.icon(icon, int(h * 0.56)) if icon else None
        else:
            self.ribbon(base, (x0 - 10, y0 - int(h * 0.08), x1 + 10, y1 + int(h * 0.08)), "red" if kind in ("primary", "disabled") else "blue",
                        grey=(kind == "disabled"))
            col = self.CREAM if kind != "disabled" else (232, 226, 214)
            sh = (0, 3, 2, (70, 10, 6) if kind == "primary" else (16, 50, 60) if kind == "secondary" else (60, 60, 60), 0.7)
            ic = self.icon(icon, int(h * (0.4 if icon in ("back", "play", "again") else 0.68))) if icon else None
            if ic is not None and kind == "disabled":
                ic = K.grey(ic, 0.9)
            cy -= int(h * 0.03)
        fs = size or int(h * 0.42)
        pad = int(w * 0.11) + 14
        tx0, tx1 = x0 + pad, x1 - pad
        if ic is not None:
            K.paste(base, ic, (tx0 + ic.width // 2, cy), "mm")
            tx0 += ic.width + 14
        f = K.fit_font("serif7", s, fs, tx1 - tx0, 1)
        tw = K.text_size(s, f, 1)[0]
        cx = min(max((x0 + x1) / 2, tx0 + tw / 2), tx1 - tw / 2)
        K.text(base, (cx, cy), s, f, col, "mm", tracking=1, shadow=sh)

    def slider(self, base, box, frac):
        x0, y0, x1, y1 = (round(v) for v in box)
        cy = (y0 + y1) // 2
        d = ImageDraw.Draw(base)
        d.line((x0, cy, x1, cy), fill=K.rgba(self.INK, 230), width=5)
        for i in range(11):
            x = x0 + (x1 - x0) * i / 10
            d.line((x, cy - (12 if i % 5 == 0 else 7), x, cy + (12 if i % 5 == 0 else 7)), fill=K.rgba(self.INK, 200), width=3)
        fx = x0 + int((x1 - x0) * frac)
        d.line((x0, cy, fx, cy), fill=K.rgba(self.RED, 255), width=11)
        seal = K.fit(cut("b_seal", "green", 8, 40), w=66)
        K.drop(base, seal, (fx, cy), "mm", 5, (0, 4), (40, 20, 6), 0.45)

    def toggle(self, base, at, on):
        s = 64
        at = (int(at[0]), int(at[1]))
        x, y = at[0] - s, at[1] - s // 2
        boxim = K.rrect((s, s), 10, (252, 242, 216), (238, 222, 188), border=self.INK, border_w=5)
        base.alpha_composite(boxim, (x, y))
        if on:
            K.paste(base, glyph("check", 74, self.RED), (x + s // 2 + 8, y + s // 2 - 8), "mm")

    def segment(self, base, box, options, selected):
        x0, y0, x1, y1 = (round(v) for v in box)
        w, h = x1 - x0, y1 - y0
        gap = 16
        cw = (w - gap * (len(options) - 1)) / len(options)
        for i, s in enumerate(options):
            cx0 = round(x0 + i * (cw + gap))
            if i == selected:
                tab = K.rrect((int(cw), h), 14, (176, 48, 36), (132, 28, 22), border=(96, 16, 12), border_w=4, inner_hi=((255, 220, 200), 50))
                K.drop(base, tab, (cx0, y0), "lt", 6, (0, 5), (40, 20, 6), 0.4)
                K.text(base, (cx0 + cw / 2, y0 + h / 2), s, K.font("serif7", 40), self.CREAM, "mm")
            else:
                tab = K.rrect((int(cw), h), 14, (250, 238, 208), (236, 218, 180), border=self.INK, border_w=4)
                base.alpha_composite(tab, (cx0, y0))
                K.text(base, (cx0 + cw / 2, y0 + h / 2), s, K.font("serif7", 38), self.INK, "mm")

    def pause_button(self, base, at, r=58):
        seal = K.fit(cut("b_seal_plain", "green", 8, 40), w=r * 2 + 8)
        K.drop(base, seal, at, "mm", 8, (0, 6), (30, 12, 4), 0.5)
        K.paste(base, glyph("pause", int(r * 0.8), self.CREAM), at, "mm")

    def trail(self, base, pts):
        d = ImageDraw.Draw(base)
        for a, b in zip(pts, pts[1:]):
            n = int(((a[0] - b[0]) ** 2 + (a[1] - b[1]) ** 2) ** 0.5 // 36)
            for i in range(1, n):
                t0, t1 = (i - 0.3) / n, (i + 0.3) / n
                d.line((a[0] + (b[0] - a[0]) * t0, a[1] + (b[1] - a[1]) * t0, a[0] + (b[0] - a[0]) * t1, a[1] + (b[1] - a[1]) * t1),
                       fill=K.rgba((120, 24, 18), 235), width=5)

    def node(self, base, at, n, name, state, selected):
        r = 64 if selected else 50
        if state == "open":
            seal = K.fit(cut("b_seal_plain", "green", 8, 40), w=r * 2 + 10)
            K.drop(base, seal, at, "mm", 8, (0, 6), (40, 20, 6), 0.5, glow=(16, (255, 214, 90), 2.4) if selected else None)
            K.text(base, at, str(n), K.font("serif7", int(r * 0.95)), self.CREAM, "mm", shadow=(0, 3, 2, (70, 10, 6), 0.7))
        else:
            disc = K.rrect((r * 2, r * 2), r, (240, 226, 192), (214, 194, 152), border=self.INK, border_w=5)
            K.drop(base, disc, at, "mm", 6, (0, 5), (40, 20, 6), 0.4)
            K.paste(base, self.icon("lock", int(r * 1.2)), at, "mm")
        parts = [("text", name, K.font("serif7", 36), self.INK)]
        if STATE[state]:
            parts.append(("text", STATE[state], K.font("serifbi", 26), self.RED if state == "soon" else self.DIM))
        tag = self.tag(parts, 68, 22).rotate(-1.5 if n % 2 else 1.5, expand=True, resample=Image.BICUBIC)
        K.drop(base, tag, (at[0], at[1] + r + 6), "mt", 7, (0, 5), (40, 20, 6), 0.45)

    def tag(self, parts, h, pad=24):
        """A parchment tag with icons and text; returns the picture."""
        w = pad
        sizes = []
        for p in parts:
            if p[0] == "icon":
                ic = self.icon(p[1], int(h * 0.78))
                sizes.append(ic)
                w += ic.width + 10
            elif p[0] == "img":
                sizes.append(p[1])
                w += p[1].width + 8
            else:
                sizes.append(K.text_size(p[1], p[2])[0])
                w += int(sizes[-1]) + 14
        w += pad - 10
        im = K.rrect((w, h), 16, (252, 242, 214), (236, 216, 176), border=self.INK, border_w=4)
        d = ImageDraw.Draw(im)
        d.rounded_rectangle((9, 9, w - 10, h - 10), 9, outline=K.rgba(self.DIM, 130), width=2)
        cx = pad
        for p, sz in zip(parts, sizes):
            if p[0] in ("icon", "img"):
                K.paste(im, sz, (cx, h // 2), "lm")
                cx += sz.width + (10 if p[0] == "icon" else 8)
            else:
                K.text(im, (cx, h // 2), p[1], p[2], p[3], "lm")
                cx += int(sz) + 14
        return im

    def hud_parts(self, base):
        t1 = self.tag([("text", "1234 m", K.font("serif7", 50), self.INK)], 88, 30).rotate(-2, expand=True, resample=Image.BICUBIC)
        b = K.drop(base, t1, (34, 26), "lt", 8, (0, 6), (30, 14, 4), 0.5)
        t2 = self.tag([("icon", "rune"), ("text", "87", K.font("serif7", 46), self.RED)], 88).rotate(1.5, expand=True, resample=Image.BICUBIC)
        K.drop(base, t2, (b[2] + 10, 28), "lt", 8, (0, 6), (30, 14, 4), 0.5)
        hearts = []
        for i in range(5):
            ic = self.icon("heart", 48)
            if i >= 3:
                ic = K.grey(ic, 1.0, 1.1)
                ic.putalpha(ic.getchannel("A").point(lambda v: int(v * 0.45)))
            hearts.append(("img", ic))
        t3 = self.tag(hearts, 76).rotate(1, expand=True, resample=Image.BICUBIC)
        b = K.drop(base, t3, (36, 130), "lt", 8, (0, 6), (30, 14, 4), 0.5)
        dia = Image.new("RGBA", (40, 40), (0, 0, 0, 0))
        ImageDraw.Draw(dia).polygon([(20, 2), (38, 20), (20, 38), (2, 20)], fill=(24, 132, 150), outline=self.INK)
        t4 = self.tag([("img", dia), ("text", "1/3", K.font("serif7", 40), (20, 110, 128))], 76).rotate(-1.5, expand=True, resample=Image.BICUBIC)
        K.drop(base, t4, (b[2] + 10, 130), "lt", 8, (0, 6), (30, 14, 4), 0.5)
        self.pause_button(base, (1920 - 96, 92), 60)

    # ---- the start menu -----------------------------------------------------
    def stats(self, base, cx, y, size=36):
        f = K.font("serif7", size)
        parts = [("record", "Rekord: %d m" % RECORD), ("coin", "Mynter: %d" % COINS)]
        isz = int(size * 1.5)
        widths = [isz + 10 + K.text_size(s, f)[0] for _, s in parts]
        gap = 44
        x = cx - (sum(widths) + gap) / 2
        for (icon, s), w in zip(parts, widths):
            K.paste(base, self.icon(icon, isz), (x + isz / 2, y), "mm")
            K.text(base, (x + isz + 10, y), s, f, self.INK, "lm")
            x += w + gap
        y2 = y + int(size * 1.75)
        s1 = "Runer: %d" % RUNES
        s2 = "(9 gir et ekstra hjerte)"
        f2 = K.font("serifi", int(size * 0.86))
        w = isz + 10 + K.text_size(s1, f)[0] + 14 + K.text_size(s2, f2)[0]
        x = cx - w / 2
        K.paste(base, self.icon("rune", isz), (x + isz / 2, y2), "mm")
        b = K.text(base, (x + isz + 10, y2), s1, f, self.INK, "lm")
        K.text(base, (b[2] + 14, y2), s2, f2, self.DIM, "lm")

    def tiles(self, base, box):
        x0, y0, x1, y1 = box
        items = [("Oppgraderinger", "shop"), ("Kontroller", "controls"), ("Innstillinger", "gear")]
        gap = 14
        tw = (x1 - x0 - gap * 2) / 3
        h = y1 - y0
        for i, (s, icon) in enumerate(items):
            tx0 = round(x0 + i * (tw + gap))
            tab = K.rrect((int(tw), h), 16, (252, 242, 214), (238, 220, 184), border=self.INK, border_w=4)
            K.drop(base, tab, (tx0, y0), "lt", 6, (0, 5), (40, 20, 6), 0.35)
            d = ImageDraw.Draw(base)
            d.rounded_rectangle((tx0 + 9, y0 + 9, tx0 + int(tw) - 10, y1 - 10), 9, outline=K.rgba(self.DIM, 130), width=2)
            K.paste(base, self.icon(icon, int(h * 0.52)), (tx0 + tw / 2, y0 + h * 0.4), "mm")
            K.text(base, (tx0 + tw / 2, y1 - h * 0.18), s, K.fit_font("serif7", s, 30, tw - 26), self.INK, "mm")

    def update(self, base, cx, y, size=28):
        f = K.font("serifbi", size)
        w = K.text_size(UPDATE, f)[0]
        d = ImageDraw.Draw(base)
        K.text(base, (cx, y), UPDATE, f, (30, 110, 90), "mm")
        d.line((cx - w / 2, y + size * 0.62, cx + w / 2, y + size * 0.62), fill=(30, 110, 90, 220), width=3)

    def start_L(self):
        src = gen("b_book_L3").crop((150, 80, 1700, 952)).resize(L, Image.LANCZOS)
        base = src.convert("RGBA")
        K.vignette(base, 0.35)
        cx, x0, x1 = 1369, 1052, 1688
        logo = K.fit(cut("logo_b1", "green", 10, 45), w=470)
        K.paste(base, logo, (cx, 118), "mt")
        K.text(base, (cx, 388), "Løp fra trollet", K.font("serifi", 32), self.DIM, "mm")
        self.stats(base, cx, 452, 32)
        self.button(base, (x0, 548, x1, 548 + 130), "SPILL", "primary", "play", 70)
        y = 704
        for s, icon in [("Oppgraderinger", "shop"), ("Kontroller", "controls"), ("Innstillinger", "gear")]:
            self.button(base, (x0 + 40, y, x1 - 40, y + 72), s, "secondary", icon, 34)
            y += 72 + 10
        self.update(base, cx, 970)
        return base

    def start_P(self):
        base = gen("b_page_P2").crop((40, 70, 1030, 1830)).resize(P, Image.LANCZOS).convert("RGBA")
        cx, x0, x1 = 545, 130, 960
        logo = K.fit(cut("logo_b1", "green", 10, 45), w=600)
        K.paste(base, logo, (cx, 730), "mt")
        K.text(base, (cx, 1066), "Løp fra trollet", K.font("serifi", 38), self.DIM, "mm")
        self.stats(base, cx, 1136, 38)
        self.button(base, (x0 - 30, 1256, x1 + 30, 1256 + 164), "SPILL", "primary", "play", 92)
        y = 1450
        for s, icon in [("Oppgraderinger", "shop"), ("Kontroller", "controls"), ("Innstillinger", "gear")]:
            self.button(base, (x0 + 30, y, x1 - 30, y + 96), s, "secondary", icon, 46)
            y += 96 + 12
        self.update(base, cx, 1812, 34)
        return base


# =============================================================================
# C. Runestone and gold: dark slate, inlaid gold, teal rune light, aurora.
# =============================================================================
class C:
    id = "c"
    pause_size = (800, 900)
    settings_size = (1640, 980)
    over_size = (1520, 820)
    map_points = [(300, 560), (640, 800), (720, 300), (1210, 620), (1440, 800)]
    back_box = (60, 40, 430, 140)
    start_box = (1380, 40, 1860, 150)
    GOLD = ((255, 240, 180), (216, 150, 48))
    TEAL = (150, 255, 240)
    PALE = (226, 220, 200)
    DIM = (150, 160, 178)

    def icon(self, name, size):
        if name in ("play", "pause", "back", "check", "again"):
            return glyph(name, int(size * 0.62), (255, 222, 140))
        im = cut("c_ic_" + name, "magenta")
        return K.fit(im, h=size) if im.height >= im.width else K.fit(im, w=size)

    def gold(self, base, at, s, f, anchor="mm", tracking=2, glow=True, opacity=1.0):
        return K.text(base, at, s, f, anchor=anchor, tracking=tracking, gradient=self.GOLD, stroke=2, stroke_fill=(24, 16, 6),
                      shadow=(0, 4, 3, (0, 0, 0), 0.7), glow=(10, (255, 180, 60), 0.5) if glow else None, opacity=opacity)

    def teal(self, base, at, s, f, anchor="mm", tracking=2):
        return K.text(base, at, s, f, (226, 255, 250), anchor, tracking=tracking, stroke=2, stroke_fill=(4, 40, 44),
                      glow=(12, (30, 235, 210), 1.5))

    def backdrop(self, kind):
        if kind == "game":
            base = shot(M.PAUSE_SHOT, 9)
            K.darken(base, 0.62, (6, 12, 26))
            K.vignette(base, 0.7)
            return base
        if kind == "map":
            base = K.cover(gen("c_map"), L).convert("RGBA")
            K.darken(base, 0.12, (4, 8, 18))
            return base

    def slab(self, base, box):
        x0, y0, x1, y1 = box
        tall = (y1 - y0) > (x1 - x0) * 1.05
        im = cut("c_slab2" if tall else "c_slab1", "magenta")
        m = (130, 130, 130, 130) if tall else (150, 140, 150, 140)
        sc = min(1.0, (x1 - x0) / 3 / m[0], (y1 - y0) / 3 / m[1])
        im = K.nine(im, (x1 - x0, y1 - y0), m, sc)
        K.drop(base, im, (x0, y0), "lt", 30, (0, 20), opacity=0.75)

    def rule(self, base, cx, y, w):
        d = ImageDraw.Draw(base)
        col = (232, 180, 80, 230)
        d.line((cx - w // 2, y, cx - 30, y), fill=col, width=2)
        d.line((cx + 30, y, cx + w // 2, y), fill=col, width=2)
        for dx, r in ((0, 12), (-w // 2, 5), (w // 2, 5)):
            d.polygon([(cx + dx - r, y), (cx + dx, y - r), (cx + dx + r, y), (cx + dx, y + r)], outline=col, fill=(40, 230, 210, 255) if dx == 0 else col)

    def panel(self, base, box, title, tone="normal"):
        x0, y0, x1, y1 = box
        self.slab(base, box)
        cx = (x0 + x1) // 2
        f = K.font("carrois", 84)
        if tone == "danger":
            K.text(base, (cx, y0 + 150), title, f, (255, 150, 110), "mm", tracking=6, stroke=2, stroke_fill=(40, 8, 4),
                   glow=(12, (255, 70, 30), 1.0))
        else:
            self.gold(base, (cx, y0 + 150), title, f, tracking=8)
        self.rule(base, cx, y0 + 214, min(480, x1 - x0 - 300))
        return (x0 + 128, y0 + 250, x1 - 128, y1 - 128)

    def heading(self, base, at, s):
        f = K.font("carrois", 70)
        w = int(K.text_size(s, f, 8)[0]) + 220
        self.bar(base, (at[0] - w // 2, at[1] - 60, at[0] + w // 2, at[1] + 60), False)
        self.gold(base, (at[0], at[1] - 4), s, f, tracking=8)

    def text(self, base, at, s, size, role="label", anchor="mm"):
        if role == "score":
            return self.gold(base, at, s, K.font("carrois", int(size * 1.1)), anchor, tracking=4)
        if role == "value":
            return K.text(base, at, s, K.font("carrois", int(size * 1.1)), self.TEAL, anchor, tracking=2, glow=(8, (30, 235, 210), 0.9))
        if role == "accent":
            return self.teal(base, at, s, K.font("carrois", int(size * 1.15)), anchor)
        col = {"label": self.PALE, "dim": self.DIM}[role]
        return K.text(base, at, s, K.font("carrois", int(size * 1.1)), col, anchor, tracking=2, shadow=(0, 3, 2, (0, 0, 0), 0.7))

    def stat(self, base, at, icon, s, size):
        f = K.font("carrois", int(size * 1.1))
        w = K.text_size(s, f, 2)[0]
        ic = self.icon(icon, int(size * 1.3))
        x = at[0] - (w + ic.width + 16) / 2
        K.drop(base, ic, (x, at[1]), "lm", 6, (0, 3), opacity=0.5)
        self.gold(base, (x + ic.width + 16, at[1]), s, f, "lm", glow=False)

    def bar(self, base, box, glow, grey=False, dim=False):
        x0, y0, x1, y1 = (round(v) for v in box)
        im = cut("c_btn_glow" if glow else "c_btn", "magenta")
        if glow:
            # the glow piece has a wide rough base: keep its face
            im = im.crop((0, 0, im.width, int(im.height * 0.86)))
        im = K.fit(im, h=y1 - y0)
        end = int(im.width * 0.12)
        im = K.nine(im, (x1 - x0, y1 - y0), (end, 0, end, 0))
        if grey:
            im = K.grey(im, 0.95, 0.8)
        if dim:
            im = K.tint(im, (10, 14, 24), 0.25)
        K.drop(base, im, (x0, y0), "lt", 10, (0, 9), opacity=0.6, glow=(16, (30, 230, 210), 0.9) if glow else None)

    def button(self, base, box, s, kind="secondary", icon=None, size=None):
        x0, y0, x1, y1 = (round(v) for v in box)
        w, h = x1 - x0, y1 - y0
        self.bar(base, box, kind == "primary", grey=(kind == "disabled"), dim=(kind == "tertiary"))
        cy = (y0 + y1) // 2 - int(h * 0.05)
        fs = size or int(h * 0.48)
        pad = int(h * 0.58)
        tx0, tx1 = x0 + pad, x1 - pad
        if icon:
            ic = self.icon(icon, int(h * (0.44 if icon in ("play", "back", "again") else 0.58)))
            if kind == "primary" and icon in ("play", "back", "again"):
                ic = glyph(icon, ic.height, (200, 255, 246))
            if kind == "disabled":
                ic = K.grey(ic, 0.95, 0.8)
            K.drop(base, ic, (tx0 + ic.width // 2, cy), "mm", 5, (0, 3), opacity=0.5)
            tx0 += ic.width + 14
        f = K.fit_font("carrois", s, fs, tx1 - tx0, 3)
        tw = K.text_size(s, f, 3)[0]
        cx = min(max((x0 + x1) / 2, tx0 + tw / 2), tx1 - tw / 2)
        if kind == "primary":
            self.teal(base, (cx, cy), s, f, tracking=3)
        elif kind == "disabled":
            K.text(base, (cx, cy), s, f, (150, 152, 158), "mm", tracking=3)
        elif kind == "tertiary":
            K.text(base, (cx, cy), s, f, self.PALE, "mm", tracking=3, shadow=(0, 3, 2, (0, 0, 0), 0.7))
        else:
            self.gold(base, (cx, cy), s, f, tracking=3, glow=False)

    def groove(self, size, radius):
        return K.rrect(size, radius, (8, 10, 18), (20, 24, 36), border=(214, 164, 70), border_w=3)

    def slider(self, base, box, frac):
        x0, y0, x1, y1 = (round(v) for v in box)
        cy = (y0 + y1) // 2
        th = 26
        base.alpha_composite(self.groove((x1 - x0, th), 8), (x0, cy - th // 2))
        fw = int((x1 - x0) * frac)
        fill = K.rrect((max(12, fw - 8), th - 12), 4, (190, 255, 244), (30, 200, 190))
        K.drop(base, fill, (x0 + 6, cy - th // 2 + 6), "lt", 2, (0, 0), opacity=0, glow=(8, (30, 235, 210), 1.1))
        knob = K.fit(cut("c_medal", "magenta"), w=74)
        K.drop(base, knob, (x0 + fw, cy), "mm", 6, (0, 4), opacity=0.6)
        d = ImageDraw.Draw(base)
        d.polygon([(x0 + fw - 9, cy), (x0 + fw, cy - 9), (x0 + fw + 9, cy), (x0 + fw, cy + 9)], fill=(150, 255, 240))

    def toggle(self, base, at, on):
        w, h = 136, 66
        at = (int(at[0]), int(at[1]))
        x, y = at[0] - w, at[1] - h // 2
        base.alpha_composite(self.groove((w, h), 10), (x, y))
        k = 44
        kx = x + (w - 11 - k // 2 if on else 11 + k // 2)
        if on:
            knob = K.rrect((k, k), 6, (200, 255, 246), (30, 200, 190), border=(230, 255, 250), border_w=2)
            K.drop(base, knob, (kx, at[1]), "mm", 3, (0, 0), opacity=0, glow=(10, (30, 235, 210), 1.4))
        else:
            knob = K.rrect((k, k), 6, (96, 102, 116), (60, 64, 78), border=(150, 156, 170), border_w=2)
            K.paste(base, knob, (kx, at[1]), "mm")

    def segment(self, base, box, options, selected):
        x0, y0, x1, y1 = (round(v) for v in box)
        w, h = x1 - x0, y1 - y0
        base.alpha_composite(self.groove((w, h), 10), (x0, y0))
        cw = w / len(options)
        for i, s in enumerate(options):
            cx = x0 + cw * (i + 0.5)
            if i == selected:
                cell = K.rrect((int(cw) - 14, h - 14), 6, (20, 70, 76), (10, 40, 48), border=(120, 255, 236), border_w=3)
                K.drop(base, cell, (cx, y0 + h // 2), "mm", 3, (0, 0), opacity=0, glow=(10, (30, 235, 210), 1.0))
                self.teal(base, (cx, y0 + h // 2 - 2), s, K.font("carrois", 46))
            else:
                K.text(base, (cx, y0 + h // 2 - 2), s, K.font("carrois", 44), self.DIM, "mm", tracking=2)

    def pause_button(self, base, at, r=58):
        m = K.fit(cut("c_medal", "magenta"), w=r * 2 + 12)
        K.drop(base, m, at, "mm", 8, (0, 6), opacity=0.6)
        disc = K.rrect((int(r * 1.1), int(r * 1.1)), int(r * 0.55), (24, 28, 40), (14, 16, 26))
        K.paste(base, disc, at, "mm")
        K.paste(base, glyph("pause", int(r * 0.62), (255, 222, 140)), at, "mm")

    def trail(self, base, pts):
        layer = Image.new("RGBA", base.size, (0, 0, 0, 0))
        d = ImageDraw.Draw(layer)
        for a, b in zip(pts, pts[1:]):
            n = int(((a[0] - b[0]) ** 2 + (a[1] - b[1]) ** 2) ** 0.5 // 34)
            for i in range(1, n):
                x = a[0] + (b[0] - a[0]) * i / n
                y = a[1] + (b[1] - a[1]) * i / n
                d.polygon([(x - 9, y), (x, y - 9), (x + 9, y), (x, y + 9)], fill=(170, 255, 244, 255))
        gl = layer.filter(ImageFilter.GaussianBlur(8))
        base.alpha_composite(gl)
        base.alpha_composite(gl)
        base.alpha_composite(layer)

    def node(self, base, at, n, name, state, selected):
        r = 70 if selected else 56
        m = K.fit(cut("c_medal", "magenta"), w=r * 2)
        if state != "open":
            m = K.grey(m, 0.75, 0.75)
        K.drop(base, m, at, "mm", 10, (0, 8), opacity=0.7, glow=(20, (30, 235, 210), 1.6) if selected else None)
        disc = K.rrect((int(r * 1.04), int(r * 1.04)), int(r * 0.52), (24, 28, 40), (12, 14, 24))
        K.paste(base, disc, at, "mm")
        if state == "open":
            f = K.font("carrois", int(r * 0.9))
            if selected:
                self.teal(base, (at[0], at[1] - 2), str(n), f)
            else:
                self.gold(base, (at[0], at[1] - 2), str(n), f)
        else:
            K.paste(base, K.grey(self.icon("lock", int(r * 0.78)), 0.5, 0.9), at, "mm")
        f = K.font("carrois", 46)
        note = STATE[state]
        tw = int(K.text_size(name, f, 2)[0]) + 60
        h = 64 if not note else 100
        y0 = at[1] + r + 10
        plate = K.rrect((tw, h), 8, (16, 20, 32, 235), (8, 10, 20, 235), border=(120, 255, 236) if selected else (200, 150, 60), border_w=2)
        K.drop(base, plate, (at[0], y0), "mt", 8, (0, 5), opacity=0.6)
        if state == "open":
            self.gold(base, (at[0], y0 + 29), name, f, glow=False)
        else:
            K.text(base, (at[0], y0 + 29), name, f, self.PALE, "mm", tracking=2)
        if note:
            K.text(base, (at[0], y0 + 74), note, K.font("carrois", 30), self.TEAL if state == "soon" else self.DIM, "mm", tracking=5)

    def chip(self, base, x, y, h, parts, pad=24):
        w = pad
        sizes = []
        for p in parts:
            if p[0] == "icon":
                ic = self.icon(p[1], int(h * 0.74))
                sizes.append(ic)
                w += ic.width + 10
            elif p[0] == "img":
                sizes.append(p[1])
                w += p[1].width + 8
            else:
                sizes.append(K.text_size(p[1], p[2], 2)[0])
                w += int(sizes[-1]) + 14
        w += pad - 10
        plate = K.rrect((w, h), 10, (22, 26, 40, 232), (10, 12, 22, 232), border=(214, 164, 70), border_w=3)
        K.drop(base, plate, (x, y), "lt", 10, (0, 6), opacity=0.6)
        cx = x + pad
        for p, sz in zip(parts, sizes):
            if p[0] in ("icon", "img"):
                K.paste(base, sz, (cx, y + h // 2), "lm")
                cx += sz.width + (10 if p[0] == "icon" else 8)
            elif p[3] == "gold":
                self.gold(base, (cx, y + h // 2 - 2), p[1], p[2], "lm", glow=False)
                cx += int(sz) + 14
            else:
                K.text(base, (cx, y + h // 2 - 2), p[1], p[2], p[3], "lm", tracking=2, glow=(8, (30, 235, 210), 0.9))
                cx += int(sz) + 14
        return x + w

    def hud_parts(self, base):
        x = self.chip(base, 36, 30, 88, [("text", "1234 m", K.font("carrois", 60), "gold")], 30)
        self.chip(base, x + 14, 30, 88, [("icon", "rune"), ("text", "87", K.font("carrois", 56), "gold")])
        hearts = []
        for i in range(5):
            ic = self.icon("heart", 48)
            if i >= 3:
                ic = K.grey(ic, 1.0, 0.5)
                ic.putalpha(ic.getchannel("A").point(lambda v: int(v * 0.7)))
            hearts.append(("img", ic))
        x = self.chip(base, 36, 132, 74, hearts)
        dia = Image.new("RGBA", (40, 40), (0, 0, 0, 0))
        ImageDraw.Draw(dia).polygon([(20, 2), (38, 20), (20, 38), (2, 20)], fill=(150, 255, 240))
        self.chip(base, x + 14, 132, 74, [("img", dia), ("text", "1/3", K.font("carrois", 48), self.TEAL)])
        self.pause_button(base, (1920 - 96, 92), 60)

    # ---- the start menu -----------------------------------------------------
    def stats(self, base, cx, y, h=84, size=44, two_rows=False):
        f = K.font("carrois", size)
        fd = K.font("carrois", int(size * 0.8))
        cells = [[("icon", "record"), ("text", "Rekord: %d m" % RECORD, f, "gold")],
                 [("icon", "coin"), ("text", "Mynter: %d" % COINS, f, "gold")],
                 [("icon", "rune"), ("text", "Runer: %d" % RUNES, f, "gold"), ("text", "(9 gir et ekstra hjerte)", fd, self.TEAL)]]

        def width(parts):
            w = 24
            for p in parts:
                w += (self.icon(p[1], int(h * 0.74)).width + 10) if p[0] == "icon" else int(K.text_size(p[1], p[2], 2)[0]) + 14
            return w + 14
        rows = [cells[:2], cells[2:]] if two_rows else [cells]
        for r, row in enumerate(rows):
            ws = [width(c) for c in row]
            x = cx - (sum(ws) + 16 * (len(row) - 1)) // 2
            for c, w in zip(row, ws):
                self.chip(base, x, y + r * (h + 14), h, c)
                x += w + 16

    def update(self, base, cx, y):
        f = K.font("carrois", 36)
        w = int(K.text_size(UPDATE, f, 2)[0]) + 70
        plate = K.rrect((w, 64), 10, (10, 44, 46, 235), (6, 26, 30, 235), border=(120, 255, 236), border_w=2)
        K.drop(base, plate, (cx, y), "mm", 8, (0, 5), opacity=0.6, glow=(10, (30, 235, 210), 0.5))
        K.text(base, (cx, y - 2), UPDATE, f, (210, 255, 246), "mm", tracking=2)

    def start_L(self):
        base = K.cover(gen("c_night_L2"), L).convert("RGBA")
        K.vignette(base, 0.55)
        cx = 960
        logo = K.fit(cut("logo_c1", "black", 16, 150), w=560)
        K.paste(base, logo, (cx, 14), "mt")
        self.stats(base, cx, 348, 78, 42)
        self.button(base, (cx - 400, 452, cx + 400, 452 + 150), "SPILL", "primary", "play", 88)
        y = 630
        for s, icon in [("Oppgraderinger", "shop"), ("Kontroller", "controls"), ("Innstillinger", "gear")]:
            self.button(base, (cx - 330, y, cx + 330, y + 96), s, "secondary", icon)
            y += 96 + 14
        self.update(base, cx, 1006)
        return base

    def start_P(self):
        base = K.cover(gen("c_night_P1"), P).convert("RGBA")
        K.vignette(base, 0.5)
        cx = 540
        logo = K.fit(cut("logo_c1", "black", 16, 150), w=900)
        K.paste(base, logo, (cx, 60), "mt")
        self.stats(base, cx, 640, 84, 42, two_rows=True)
        self.button(base, (90, 1000, 990, 1000 + 180), "SPILL", "primary", "play", 100)
        y = 1230
        for s, icon in [("Oppgraderinger", "shop"), ("Kontroller", "controls"), ("Innstillinger", "gear")]:
            self.button(base, (130, y, 950, y + 122), s, "secondary", icon)
            y += 122 + 26
        self.update(base, cx, 1740)
        return base


THEMES = {"b": B, "c": C}
