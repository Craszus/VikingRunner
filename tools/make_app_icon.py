"""Makes the app icon and the boot splash from the pictures painted for them
(art/generated/ui/icon.png, splash.png and logo.png, by tools/comfy/ui_paint.py):

  icon.png                         the project's icon (512): the viking's head on a fjord-blue plate
  textures/icon/icon_192.png       Android's plain launcher icon
  textures/icon/icon_fg_432.png    Android's adaptive icon: the head alone, inside the safe middle
  textures/icon/icon_bg_432.png    ... the fjord-blue plate behind it
  textures/icon/icon_mono_432.png  ... the head in one colour (themed icons)
  textures/ui/ui_splash.png        the boot splash: a square painting of the fjord with the logo in the middle,
                                   so it can cover a screen lying and upright

Run:  python tools/make_app_icon.py   (needs Pillow and numpy)
"""
import os
import sys

import numpy as np
from PIL import Image, ImageFilter

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
sys.path.insert(0, os.path.join(ROOT, "tools", "comfy"))
import menu_kit as K  # noqa: E402

SRC = os.path.join(ROOT, "art", "generated", "ui")
SPLASH = 1440


def plate(size):
    """Fjord blue, lighter in the middle and a little above it."""
    y, x = np.mgrid[0:size, 0:size].astype(np.float32) / size
    d = np.clip(np.sqrt((x - 0.5) ** 2 + (y - 0.42) ** 2) / 0.75, 0, 1)[..., None]
    inner = np.array([86, 176, 236], np.float32)
    outer = np.array([20, 62, 130], np.float32)
    rgb = inner * (1 - d) + outer * d
    return Image.fromarray(np.dstack([rgb, np.full((size, size, 1), 255)]).astype(np.uint8), "RGBA")


def head(size):
    im = K.key(Image.open(os.path.join(SRC, "icon.png")).convert("RGB"), "green", 12, 50)
    return K.fit(im, h=size) if im.height >= im.width else K.fit(im, w=size)


def whole(size, radius_share, share=0.8):
    """The head on the plate, with rounded corners (0.5: a circle)."""
    big = size * 2
    out = plate(big)
    h = head(int(big * share))
    K.drop(out, h, (big // 2, big // 2 + int(big * 0.02)), "mm", big // 40, (0, big // 50), (6, 20, 50), 0.5)
    out.putalpha(K.rmask((big, big), int(big * radius_share)))
    return out.resize((size, size), Image.LANCZOS)


def main():
    os.makedirs(os.path.join(ROOT, "textures", "icon"), exist_ok=True)
    whole(512, 0.22).save(os.path.join(ROOT, "icon.png"), optimize=True)
    whole(192, 0.22).save(os.path.join(ROOT, "textures", "icon", "icon_192.png"), optimize=True)
    # Adaptive: launchers cut the layers to their own shape and show the middle 66 %.
    plate(432).convert("RGB").save(os.path.join(ROOT, "textures", "icon", "icon_bg_432.png"), optimize=True)
    fg = Image.new("RGBA", (864, 864), (0, 0, 0, 0))
    h = head(int(864 * 0.56))
    K.drop(fg, h, (432, 440), "mm", 16, (0, 12), (6, 20, 50), 0.5)
    fg.resize((432, 432), Image.LANCZOS).save(os.path.join(ROOT, "textures", "icon", "icon_fg_432.png"), optimize=True)
    # One colour: the shape of the head, with its dark outlines left open.
    a = np.asarray(h).astype(np.float32)
    light = a[..., :3].max(-1)
    alpha = a[..., 3] * np.clip((light - 70.0) / 50.0, 0, 1)
    mono = Image.new("RGBA", (864, 864), (0, 0, 0, 0))
    white = Image.new("RGBA", h.size, (255, 255, 255, 255))
    white.putalpha(Image.fromarray(alpha.astype(np.uint8), "L"))
    K.paste(mono, white, (432, 440), "mm")
    mono.resize((432, 432), Image.LANCZOS).save(os.path.join(ROOT, "textures", "icon", "icon_mono_432.png"), optimize=True)

    # The splash covers the screen: lying only the middle band of it shows,
    # upright only the middle column, so the logo lies in the middle of both.
    art = Image.open(os.path.join(SRC, "splash.png")).convert("RGB")
    art = art.resize((SPLASH, SPLASH), Image.LANCZOS).convert("RGBA")
    K.vignette(art, 0.35)
    logo = K.fit(K.key(Image.open(os.path.join(SRC, "logo.png")).convert("RGB"), "green", 12, 50), w=int(SPLASH * 0.42))
    K.drop(art, logo, (SPLASH // 2, int(SPLASH * 0.48)), "mm", 18, (0, 14), (6, 16, 36), 0.55)
    art.convert("RGB").save(os.path.join(ROOT, "textures", "ui", "ui_splash.png"), optimize=True)
    print("icon and splash written")


if __name__ == "__main__":
    main()
