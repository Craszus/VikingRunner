"""Source pictures and raw AI models for the 2D sections' enemies.

Usage: python tools/comfy/enemy_gen.py [name ...] [--force] [--images-only] [--seed N]

For each part below: cleans the concept picture (docs/references/enemy_*.jpg)
with Qwen Image Edit into a single front-view figure in a T-pose without its
weapons (or into the weapon alone), then makes a textured model of it with
Pixal3D. Needs ComfyUI on 127.0.0.1:8188; about 20 s per picture and 75 s per
model. Results in art/generated/enemies/<name>.png and <name>_hi.glb; these
are the inputs of tools/blender/enemy_build.py.
"""
import os
import subprocess
import sys

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, "..", ".."))
OUT = os.path.join(ROOT, "art", "generated", "enemies")
REF = os.path.join(ROOT, "docs", "references")

STYLE = (" Keep exactly the same character design, colours, clothing details and hand-painted cartoon style."
         " Full body visible from head to feet, centred, flat even lighting, no shadow on the ground,"
         " plain white background, no text.")
TPOSE = ("standing upright and straight in a symmetric T-pose seen exactly from the front, facing the viewer,"
         " both arms stretched straight out horizontally to the sides with open hands, legs straight and slightly"
         " apart, feet flat on the ground")

# name: (concept, crop box or None, prompt, model faces; 0: picture only, the mesh is built in Blender)
PARTS = {
    "vette_body": ("enemy_vette.jpg", None,
                   "Redraw this goblin creature " + TPOSE + ", back straight, not crouching." + STYLE, 60000),
    "viking_body": ("enemy_viking.jpg", None,
                    "Redraw this viking warrior " + TPOSE + ". Remove the shield and remove the axe: his hands are"
                    " empty. Horned helmet, red beard, dark leather armour." + STYLE, 60000),
    "viking_axe": ("enemy_viking.jpg", None,
                   "Show only the viking's hand axe as a single object, upright with the blade at the top pointing"
                   " to the right, seen flat from the side, whole axe visible, nothing else in the picture, no hand,"
                   " same painted cartoon style, plain white background.", 20000),
    "viking_shield": ("enemy_viking.jpg", None,
                      "Show only the viking's round wooden shield as a single object seen exactly from the front,"
                      " a perfect circle: dark wood planks, iron rim with rivets, a black raven painted on it, an"
                      " iron boss in the middle. Nothing else in the picture, no arm, same painted cartoon style,"
                      " plain white background.", 0),
    "draug_body": ("enemy_draug.jpg", None,
                   "Redraw this undead draug warrior " + TPOSE + ", back straight. Remove the shield and remove the"
                   " axe: its hands are empty. Remove the long cape, keep the short ragged hood and collar on the"
                   " shoulders. Rusty helmet with one broken horn, glowing pale eyes, grey-green skin, torn clothes,"
                   " bare feet." + STYLE, 60000),
    "draug_cape": ("enemy_draug.jpg", None,
                   "Show only the draug's long tattered dark grey-green cape as a single object, hanging flat and"
                   " straight seen from behind, a tall rectangle of ragged cloth with a torn frayed lower edge and"
                   " holes, filling the picture from top to bottom. Nothing else in the picture, same painted"
                   " cartoon style, plain white background.", 0),
    "draug_axe": ("enemy_draug.jpg", None,
                  "Show only the draug's old rusty hand axe as a single object, upright with the chipped blade at the"
                  " top pointing to the right, seen flat from the side, whole axe visible, nothing else in the"
                  " picture, no hand, same painted cartoon style, plain white background.", 20000),
    "draug_shield": ("enemy_draug.jpg", None,
                     "Show only the draug's old round wooden shield as a single object seen exactly from the front,"
                     " a perfect circle: weathered cracked planks, rusty iron rim, a faded black raven painted on"
                     " it, a rusty boss in the middle. Nothing else in the picture, no arm, same painted cartoon"
                     " style, plain white background.", 0),
    "volve_body": ("enemy_volve.jpg", (290, 0, 750, 460),
                   "Redraw this old seeress " + TPOSE + ". Remove the staff: her hands are empty. Long dark robe to"
                   " the ground, fur mantle over the shoulders, silver braids, golden winged headdress, bead"
                   " necklaces, wide sleeves." + STYLE, 60000),
    "volve_staff": ("enemy_volve.jpg", (290, 0, 750, 460),
                    "Show only the seeress's long twisted wooden staff as a single object, perfectly upright and"
                    " straight from the bottom to the top of the picture, with the glowing teal rune crystal held in"
                    " the gnarled wood at the top. Nothing else in the picture, no hand, same painted cartoon style,"
                    " plain white background.", 20000),
    "wolf_body": ("enemy_wolf.jpg", None,
                  "Redraw this grey wolf standing still seen exactly from the side, facing left, all four legs"
                  " straight down and clearly apart from each other, head up and looking ahead with a snarl, tail"
                  " straight out behind, leather collar with runes." + STYLE, 60000),
}


def run(*cmd):
    print(">", " ".join(cmd[:3]), "...", flush=True)
    subprocess.run([sys.executable, *cmd], check=True)


def main():
    args = sys.argv[1:]
    force = "--force" in args
    images_only = "--images-only" in args
    seed = args[args.index("--seed") + 1] if "--seed" in args else "1"
    names = [a for a in args if a in PARTS] or list(PARTS)
    os.makedirs(OUT, exist_ok=True)
    for name in names:
        concept, crop, prompt, faces = PARTS[name]
        src = os.path.join(OUT, "_%s_src.png" % name.split("_")[0])
        im = Image.open(os.path.join(REF, concept)).convert("RGB")
        if crop:
            im = im.crop(crop)
        side = max(im.size)
        pad = Image.new("RGB", (side, side), im.getpixel((2, 2)))
        pad.paste(im, ((side - im.width) // 2, (side - im.height) // 2))
        pad.resize((1024, 1024), Image.LANCZOS).save(src)
        png = os.path.join(OUT, name + ".png")
        if force or not os.path.exists(png):
            run(os.path.join(HERE, "qwen_edit.py"), png, prompt, src, "--size", "1024x1024", "--seed", seed)
        glb = os.path.join(OUT, name + "_hi.glb")
        if faces and not images_only and (force or not os.path.exists(glb)):
            run(os.path.join(HERE, "make_model.py"), png, glb, "--seed", "42", "--faces", str(faces))


if __name__ == "__main__":
    main()
