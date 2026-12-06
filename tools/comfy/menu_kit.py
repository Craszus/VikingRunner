"""Drawing helpers for the menu concept mock-ups (tools/comfy/menu_concepts.py):
chroma-key cut-outs, 9-slice stretching, glass panels and styled text with PIL.
"""
import os
import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

FONTS = {
    "nunito9": "C:/Users/jbi_2/Documents/Odin-prosjekter/Chronario/assets/fonts/Nunito-900.ttf",
    "nunito8": "C:/Users/jbi_2/Documents/Odin-prosjekter/Chronario/assets/fonts/Nunito-800.ttf",
    "nunito7": "C:/Users/jbi_2/Documents/Odin-prosjekter/Chronario/assets/fonts/Nunito-700.ttf",
    "serif9": "C:/Program Files (x86)/Epic Games/Launcher/Portal/Content/Font/NotoSerif-Black.ttf",
    "serif7": "C:/Program Files/Android/Android Studio/plugins/design-tools/resources/layoutlib/data/fonts/NotoSerif-Bold.ttf",
    "serif4": "C:/Program Files/Android/Android Studio/plugins/design-tools/resources/layoutlib/data/fonts/NotoSerif-Regular.ttf",
    "serifi": "C:/Program Files/Android/Android Studio/plugins/design-tools/resources/layoutlib/data/fonts/NotoSerif-Italic.ttf",
    "serifbi": "C:/Program Files/Android/Android Studio/plugins/design-tools/resources/layoutlib/data/fonts/NotoSerif-BoldItalic.ttf",
    "carrois": "C:/Program Files/Android/Android Studio/plugins/design-tools/resources/layoutlib/data/fonts/CarroisGothicSC-Regular.ttf",
    "runic": "C:/Program Files/Android/Android Studio/plugins/design-tools/resources/layoutlib/data/fonts/NotoSansRunic-Regular.ttf",
}
_cache = {}


def font(name, size):
    key = (name, int(size))
    if key not in _cache:
        _cache[key] = ImageFont.truetype(FONTS[name], int(size))
    return _cache[key]


def rgba(c, a=None):
    if isinstance(c, str):
        c = c.lstrip("#")
        c = tuple(int(c[i:i + 2], 16) for i in range(0, len(c), 2))
    if len(c) == 3:
        c = c + (255,)
    if a is not None:
        c = c[:3] + (int(a),)
    return c


def cover(im, size, focus=(0.5, 0.5)):
    """Scales and crops to fill size."""
    w, h = size
    s = max(w / im.width, h / im.height)
    im = im.resize((max(w, round(im.width * s)), max(h, round(im.height * s))), Image.LANCZOS)
    x = round((im.width - w) * focus[0])
    y = round((im.height - h) * focus[1])
    return im.crop((x, y, x + w, y + h))


def key(im, colour="green", lo=18, hi=90, trim=True, pad=0):
    """Cuts a picture painted on a flat green, magenta or black background."""
    a = np.asarray(im.convert("RGB")).astype(np.float32)
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    if colour == "green":
        k = g - np.maximum(r, b)
        g2 = np.minimum(g, np.maximum(r, b) + 4)
        rgb = np.stack([r, g2, b], -1)
    elif colour == "magenta":
        k = np.minimum(r, b) - g
        m = g + 4
        rgb = np.stack([np.minimum(r, np.maximum(m, (r + g) / 2)), g, np.minimum(b, np.maximum(m, (b + g) / 2))], -1)
        rgb = np.stack([np.where(k > 0, np.minimum(r, g + (r - b).clip(0) + 6), r), g,
                        np.where(k > 0, np.minimum(b, g + (b - r).clip(0) + 6), b)], -1)
    else:  # black: light is the alpha
        m = a.max(-1)
        alpha = np.clip((m - lo) / max(1, hi - lo), 0, 1)
        rgb = a / np.maximum(m, 1)[..., None] * np.maximum(m, hi)[..., None]
        k = None
    if k is not None:
        alpha = 1 - np.clip((k - lo) / (hi - lo), 0, 1)
    out = np.dstack([np.clip(rgb, 0, 255), alpha * 255]).astype(np.uint8)
    res = Image.fromarray(out, "RGBA")
    if k is not None:
        # eat one pixel of fringe
        al = res.getchannel("A").filter(ImageFilter.MinFilter(3)).filter(ImageFilter.GaussianBlur(0.7))
        res.putalpha(al)
    if trim:
        box = res.getchannel("A").point(lambda v: 255 if v > 24 else 0).getbbox()
        if box:
            box = (max(0, box[0] - pad), max(0, box[1] - pad), min(res.width, box[2] + pad), min(res.height, box[3] + pad))
            res = res.crop(box)
    return res


def fit(im, w=None, h=None):
    if w and h:
        s = min(w / im.width, h / im.height)
    elif w:
        s = w / im.width
    else:
        s = h / im.height
    return im.resize((max(1, round(im.width * s)), max(1, round(im.height * s))), Image.LANCZOS)


def nine(im, size, m, scale=1.0):
    """9-slice stretch. m = (left, top, right, bottom) in source pixels."""
    w, h = size
    l, t, r, b = m
    L, T, R, B = (round(v * scale) for v in m)
    out = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    xs = [(0, l, 0, L), (l, im.width - r, L, w - R), (im.width - r, im.width, w - R, w)]
    ys = [(0, t, 0, T), (t, im.height - b, T, h - B), (im.height - b, im.height, h - B, h)]
    for sx0, sx1, dx0, dx1 in xs:
        for sy0, sy1, dy0, dy1 in ys:
            if dx1 <= dx0 or dy1 <= dy0:
                continue
            out.paste(im.crop((sx0, sy0, sx1, sy1)).resize((dx1 - dx0, dy1 - dy0), Image.LANCZOS), (dx0, dy0))
    return out


def paste(base, im, xy, anchor="lt", opacity=1.0):
    x, y = xy
    ax = {"l": 0, "m": 0.5, "r": 1}[anchor[0]]
    ay = {"t": 0, "m": 0.5, "b": 1}[anchor[1]]
    x = round(x - im.width * ax)
    y = round(y - im.height * ay)
    if opacity < 1:
        im = im.copy()
        im.putalpha(im.getchannel("A").point(lambda v: int(v * opacity)))
    base.alpha_composite(im, (x, y)) if _inside(base, im, x, y) else _clip_paste(base, im, x, y)
    return (x, y, x + im.width, y + im.height)


def _inside(base, im, x, y):
    return x >= 0 and y >= 0 and x + im.width <= base.width and y + im.height <= base.height


def _clip_paste(base, im, x, y):
    layer = Image.new("RGBA", base.size, (0, 0, 0, 0))
    layer.paste(im, (x, y))
    base.alpha_composite(layer)


def shadow_of(im, blur=14, colour=(0, 0, 0), opacity=0.55, grow=0):
    pad = blur * 3 + grow
    a = Image.new("L", (im.width + pad * 2, im.height + pad * 2), 0)
    a.paste(im.getchannel("A"), (pad, pad))
    if grow:
        a = a.filter(ImageFilter.MaxFilter(grow * 2 + 1))
    a = a.filter(ImageFilter.GaussianBlur(blur)).point(lambda v: int(v * opacity))
    out = Image.new("RGBA", a.size, rgba(colour, 255))
    out.putalpha(a)
    return out, pad


def drop(base, im, xy, anchor="lt", blur=14, offset=(0, 8), colour=(0, 0, 0), opacity=0.55, glow=None):
    """Pastes with a soft shadow (and an optional glow=(blur, colour, opacity))."""
    x, y = xy
    ax = {"l": 0, "m": 0.5, "r": 1}[anchor[0]]
    ay = {"t": 0, "m": 0.5, "b": 1}[anchor[1]]
    x = round(x - im.width * ax)
    y = round(y - im.height * ay)
    sh, pad = shadow_of(im, blur, colour, opacity)
    paste(base, sh, (x - pad + offset[0], y - pad + offset[1]))
    if glow:
        gl, gp = shadow_of(im, glow[0], glow[1], glow[2], grow=2)
        paste(base, gl, (x - gp, y - gp))
    return paste(base, im, (x, y))


def vgrad(size, top, bottom, mid=None):
    w, h = size
    top, bottom = rgba(top), rgba(bottom)
    t = np.linspace(0, 1, h)[:, None]
    if mid is None:
        col = np.array(top)[None, :] * (1 - t) + np.array(bottom)[None, :] * t
    else:
        mid = rgba(mid)
        t2 = np.clip(t * 2, 0, 1)
        t3 = np.clip(t * 2 - 1, 0, 1)
        col = np.array(top)[None, :] * (1 - t2) + np.array(mid)[None, :] * (t2 - t3) + np.array(bottom)[None, :] * t3
    a = np.repeat(col[:, None, :], w, 1).astype(np.uint8)
    return Image.fromarray(a, "RGBA")


def rmask(size, radius, ss=3):
    w, h = size
    m = Image.new("L", (w * ss, h * ss), 0)
    ImageDraw.Draw(m).rounded_rectangle((0, 0, w * ss - 1, h * ss - 1), radius * ss, fill=255)
    return m.resize((w, h), Image.LANCZOS)


def rrect(size, radius, top, bottom=None, mid=None, border=None, border_w=0, inner_hi=None):
    """A rounded rectangle with a vertical gradient, optional border colour and
    an inner top highlight (colour, alpha)."""
    w, h = size
    out = vgrad(size, top, bottom or top, mid)
    m = rmask(size, radius)
    if border and border_w:
        b = Image.new("RGBA", size, rgba(border))
        inner = Image.new("L", size, 0)
        im = rmask((w - border_w * 2, h - border_w * 2), max(0, radius - border_w))
        inner.paste(im, (border_w, border_w))
        out = Image.composite(out, b, inner)
    if inner_hi:
        hi = Image.new("RGBA", size, rgba(inner_hi[0], 255))
        hm = Image.new("L", size, 0)
        inset = border_w + 3
        hh = int(h * 0.46)
        g = np.linspace(inner_hi[1], 0, hh)[:, None].repeat(w - inset * 2, 1).astype(np.uint8)
        gm = Image.fromarray(g, "L")
        rm = rmask((w - inset * 2, h - inset * 2), max(0, radius - inset)).crop((0, 0, w - inset * 2, hh))
        hm.paste(ImageChops.multiply(gm, rm), (inset, inset))
        hi.putalpha(hm)
        out.alpha_composite(hi)
    a = out.getchannel("A")
    out.putalpha(ImageChops.multiply(a, m))
    return out


def glass(base, box, radius=36, tint=(12, 22, 38), alpha=0.62, blur=22, border=(255, 255, 255, 60), border_w=2, shadow=True):
    """A frosted glass panel: the backdrop blurred and tinted under box."""
    x0, y0, x1, y1 = (round(v) for v in box)
    w, h = x1 - x0, y1 - y0
    if shadow:
        sh = Image.new("RGBA", (w, h), (0, 0, 0, 255))
        sh.putalpha(rmask((w, h), radius))
        s, pad = shadow_of(sh, 26, (0, 0, 0), 0.5)
        paste(base, s, (x0 - pad, y0 - pad + 14))
    region = base.crop((x0, y0, x1, y1)).filter(ImageFilter.GaussianBlur(blur))
    t = Image.new("RGBA", (w, h), rgba(tint, 255 * alpha))
    region.alpha_composite(t)
    # a soft light from the top
    hi = vgrad((w, h), (255, 255, 255, 34), (255, 255, 255, 0), (255, 255, 255, 0))
    region.alpha_composite(hi)
    m = rmask((w, h), radius)
    if border_w:
        b = Image.new("RGBA", (w, h), rgba(border))
        inner = Image.new("L", (w, h), 0)
        inner.paste(rmask((w - border_w * 2, h - border_w * 2), radius - border_w), (border_w, border_w))
        ring = ImageChops.subtract(m, inner)
        b.putalpha(ImageChops.multiply(ring, b.getchannel("A")))
        region.alpha_composite(b)
    region.putalpha(m)
    base.alpha_composite(region, (x0, y0))


def text_mask(s, f, tracking=0):
    """Returns (mask, baseline offset): the text drawn white on black."""
    asc, desc = f.getmetrics()
    if tracking:
        widths = [f.getlength(ch) for ch in s]
        w = int(sum(widths) + tracking * (len(s) - 1)) + 8
    else:
        w = int(f.getlength(s)) + 8
    h = asc + desc + 8
    m = Image.new("L", (max(1, w), h), 0)
    d = ImageDraw.Draw(m)
    if tracking:
        x = 4
        for ch, cw in zip(s, widths):
            d.text((x, 4), ch, font=f, fill=255)
            x += cw + tracking
    else:
        d.text((4, 4), s, font=f, fill=255)
    return m


def text_size(s, f, tracking=0):
    w = f.getlength(s) + tracking * max(0, len(s) - 1)
    asc, desc = f.getmetrics()
    return w, asc + desc


def text(base, xy, s, f, fill=(255, 255, 255), anchor="mm", tracking=0, stroke=0, stroke_fill=(0, 0, 0),
         shadow=None, glow=None, gradient=None, opacity=1.0, bevel=None):
    """Styled text. shadow=(dx, dy, blur, colour, opacity); glow=(blur, colour, opacity);
    gradient=(top, bottom); bevel=(light colour, alpha) draws a light top edge.
    Returns the box."""
    m = text_mask(s, f, tracking)
    asc, desc = f.getmetrics()
    w = m.width - 8
    cap = f.getbbox("H")
    x, y = xy
    ax = {"l": 0, "m": 0.5, "r": 1}[anchor[0]]
    x = x - w * ax - 4
    if anchor[1] == "m":      # centre on the capital height
        y = y - 4 - (cap[1] + cap[3]) / 2
    elif anchor[1] == "t":
        y = y - 4 - cap[1]
    else:                      # baseline
        y = y - 4 - asc
    x, y = round(x), round(y)
    pad = 0
    if stroke or glow or shadow:
        pad = int(max(stroke, (glow[0] * 3 if glow else 0), (shadow[2] * 3 + max(abs(shadow[0]), abs(shadow[1])) if shadow else 0))) + 4
    big = Image.new("L", (m.width + pad * 2, m.height + pad * 2), 0)
    big.paste(m, (pad, pad))
    layer = Image.new("RGBA", big.size, (0, 0, 0, 0))
    outline = big.filter(ImageFilter.MaxFilter(int(stroke) * 2 + 1)) if stroke else big
    if stroke and stroke > 1:
        outline = outline.filter(ImageFilter.GaussianBlur(0.8)).point(lambda v: min(255, int(v * 1.6)))
    if shadow:
        dx, dy, bl, col, op = shadow
        sm = ImageChops.offset(outline, dx, dy)
        if bl:
            sm = sm.filter(ImageFilter.GaussianBlur(bl))
        sl = Image.new("RGBA", big.size, rgba(col, 255))
        sl.putalpha(sm.point(lambda v: int(v * op)))
        layer.alpha_composite(sl)
    if glow:
        bl, col, op = glow
        gm = outline.filter(ImageFilter.GaussianBlur(bl)).point(lambda v: min(255, int(v * op)))
        gl = Image.new("RGBA", big.size, rgba(col, 255))
        gl.putalpha(gm)
        layer.alpha_composite(gl)
    if stroke:
        st = Image.new("RGBA", big.size, rgba(stroke_fill, 255))
        st.putalpha(outline)
        layer.alpha_composite(st)
    if gradient:
        fl = Image.new("RGBA", big.size, (0, 0, 0, 0))
        top_y = pad + 4 + cap[1]
        gh = max(1, cap[3] - cap[1])
        g = vgrad((big.width, gh), gradient[0], gradient[1], gradient[2] if len(gradient) > 2 else None)
        fl.paste(Image.new("RGBA", (big.width, top_y), rgba(gradient[0])), (0, 0))
        fl.paste(g, (0, top_y))
        fl.paste(Image.new("RGBA", (big.width, big.height - top_y - gh), rgba(gradient[1])), (0, top_y + gh))
    else:
        fl = Image.new("RGBA", big.size, rgba(fill, 255))
    fl.putalpha(big)
    layer.alpha_composite(fl)
    if bevel:
        hi = ImageChops.subtract(big, ImageChops.offset(big, 0, 2))
        hl = Image.new("RGBA", big.size, rgba(bevel[0], 255))
        hl.putalpha(ImageChops.multiply(hi, big).point(lambda v: int(v * bevel[1])))
        layer.alpha_composite(hl)
    if opacity < 1:
        layer.putalpha(layer.getchannel("A").point(lambda v: int(v * opacity)))
    paste(base, layer, (x - pad, y - pad))
    return (x + 4, y + 4, x + 4 + w, y + 4 + asc + desc)


def fit_font(name, s, size, max_w, tracking=0):
    while size > 10 and text_size(s, font(name, size), tracking)[0] > max_w:
        size -= 1
    return font(name, size)


def tint(im, colour, amount):
    c = Image.new("RGBA", im.size, rgba(colour, 255))
    out = Image.blend(im.convert("RGBA"), c, amount)
    out.putalpha(im.getchannel("A") if im.mode == "RGBA" else 255)
    return out


def grey(im, amount=1.0, dark=0.75):
    a = im.getchannel("A")
    g = im.convert("L").point(lambda v: int(v * dark)).convert("RGBA")
    out = Image.blend(im, g, amount)
    out.putalpha(a)
    return out


def darken(base, amount=0.4, colour=(6, 12, 22)):
    base.alpha_composite(Image.new("RGBA", base.size, rgba(colour, 255 * amount)))


def vignette(base, strength=0.5):
    w, h = base.size
    y, x = np.ogrid[0:h, 0:w]
    d = np.sqrt(((x - w / 2) / (w / 2)) ** 2 + ((y - h / 2) / (h / 2)) ** 2)
    a = (np.clip((d - 0.55) / 0.9, 0, 1) ** 1.6 * 255 * strength).astype(np.uint8)
    v = Image.new("RGBA", (w, h), (4, 8, 16, 255))
    v.putalpha(Image.fromarray(a, "L"))
    base.alpha_composite(v)
