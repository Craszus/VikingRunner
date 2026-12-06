"""Paints the pictures the menus are made from (art/generated/ui), locally
with ComfyUI's Z-Image Turbo: the key art behind the start menu (lying and
upright), the logo, the chapter maps and the icons. Text-free, the icons and
the logo on flat green so tools/make_ui_textures.py can cut them out.

The prompts, sizes and seeds are in ui_prompts.json beside this script.

Usage: python tools/comfy/ui_paint.py [name ...] [--force] [--seed N]
Without names every picture that is missing is painted.
Needs ComfyUI on 127.0.0.1:8188.
"""
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from menu_gen import run  # noqa: E402

ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
OUT = os.path.join(ROOT, "art", "generated", "ui")
JOBS = json.load(open(os.path.join(HERE, "ui_prompts.json"), encoding="utf-8"))


def main():
    args = sys.argv[1:]
    force = "--force" in args
    seed = None
    if "--seed" in args:
        seed = int(args[args.index("--seed") + 1])
        del args[args.index("--seed"):args.index("--seed") + 2]
    names = [a for a in args if not a.startswith("--")] or list(JOBS)
    os.makedirs(OUT, exist_ok=True)
    for name in names:
        job = JOBS[name]
        out = os.path.join(OUT, name + ".png")
        if os.path.exists(out) and not force and name not in args:
            continue
        run(out, job["prompt"], "z", job["size"], seed if seed is not None else job["seed"])


if __name__ == "__main__":
    main()
