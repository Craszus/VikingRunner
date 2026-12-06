"""Paints the pieces the menus are built from (art/generated/ui), locally with
ComfyUI's Qwen Image Edit, in the style of the menu references in
docs/references (ui_pause.jpg, ui_settings.jpg, ui_chapters.jpg).
tools/make_ui_textures.py turns them into the game's textures.

Usage: python tools/comfy/ui_paint.py [name ...] [--force] [--seed N]
Without names every picture that is missing is painted.
Needs ComfyUI on 127.0.0.1:8188.
"""
import json
import os
import sys
import urllib.error
import urllib.parse
import urllib.request
import uuid

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from make_model import HOST, post, upload, wait  # noqa: E402
from qwen_edit import build  # noqa: E402

ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
REF = os.path.join(ROOT, "docs", "references")
OUT = os.path.join(ROOT, "art", "generated", "ui")

STYLE = ("Same hand-painted cartoon game interface style as the reference picture: thick dark ink outlines, "
         "soft painted shading, warm wood, dark iron, bronze. ")
CUT = ("Painted alone, seen straight from the front, flat, no perspective, whole object inside the picture "
       "with a margin, on a perfectly flat plain magenta background (#FF00FF), no shadow on the background, "
       "no text, no letters. ")
MEDAL = ("One single large round bronze medallion button exactly like the round medallions on the left of the "
         "buttons in the reference picture: a thick rim of polished bronze with a rope pattern, a dark brown "
         "bronze disc inside, and in the middle, embossed in glowing warm gold: %s. " + CUT + STYLE)
ICON = ("One single game icon painted in warm gold and bronze with a thick dark ink outline: %s. " + CUT + STYLE)
PAUSE, SET, MAP = "ui_pause.jpg", "ui_settings.jpg", "ui_chapters.jpg"

## name: (reference picture, size, prompt[, seed])
JOBS = {
    # --- The panel ------------------------------------------------------------
    "header": (PAUSE, "1536x512",
        "Remove everything except the wooden header sign at the top. Paint only that sign, wide: one thick "
        "rough-edged horizontal wooden board with wood grain, with a dark iron band with rivets wrapped "
        "around it near the left end and one near the right end. No ravens, no word, the wood in the middle "
        "is empty. " + CUT + STYLE),
    "ravens": (PAUSE, "1024x512",
        "Paint only the two black ravens from the header sign, large, side by side with a gap between them: "
        "the left raven looks to the right, the right raven looks to the left. Dark blue-black feathers, "
        "ink outlines. " + CUT + STYLE),
    "button": (PAUSE, "1536x512",
        "Paint only one single empty button from the reference picture, wide: a long flat pill-shaped bar "
        "of dark slate-grey wood with fully rounded ends. A thin twisted tan rope runs all the way around "
        "its outer edge as a frame, like the rope frame around the buttons in the reference. No medallion, "
        "no icon, no word: inside the rope frame the dark bar is empty. " + CUT + STYLE),
    # --- Medallions on the buttons ----------------------------------------------
    "m_rune": (PAUSE, "768x768", MEDAL % "the rune letter R (raido rune), angular"),
    "m_controls": (PAUSE, "768x768", MEDAL % "a viking battle axe crossed over a round shield"),
    "m_settings": (PAUSE, "768x768", MEDAL % "a cog wheel with a small hammer"),
    "m_ship": (PAUSE, "768x768", MEDAL % "a viking longship with a striped sail, seen from the side"),
    "m_play": (PAUSE, "768x768", MEDAL % "a running viking boot with a small wing, pointing right"),
    "m_shop": (PAUSE, "768x768", MEDAL % "a small pile of coins with a rune on the top coin"),
    "m_back": (PAUSE, "768x768", MEDAL % "a thick arrow pointing to the left"),
    "m_again": (PAUSE, "768x768", MEDAL % "a thick circular arrow, a restart symbol"),
    "m_camera": (PAUSE, "768x768", MEDAL % "an open eye"),
    "m_update": (PAUSE, "768x768", MEDAL % "a thick arrow pointing down into a small chest"),
    "m_buy": (PAUSE, "768x768", MEDAL % "a single round coin with a small plus sign"),
    "m_map": (PAUSE, "768x768", MEDAL % "a rolled parchment map with a dotted path and a cross"),
    "m_lock": (MAP, "768x768",
        "One single large round dark medallion exactly like the locked chapter markers in the reference "
        "picture: a dark brown-grey round disc with a thick dark rim, and in the middle a grey iron padlock. "
        + CUT + STYLE),
    "m_blank": (PAUSE, "768x768", MEDAL % "nothing, the dark disc is empty and plain"),
    # --- Sliders, switches, the selector ----------------------------------------
    "groove": (SET, "1536x384",
        "Paint only one single empty slider bar from the reference picture, wide: a long bronze frame with "
        "rounded ends around a dark, empty carved groove. No knob, no shield, no icons, no glow inside: the "
        "groove is dark and empty. " + CUT + STYLE),
    "knob": (SET, "768x768",
        "Paint only the round viking shield that is the slider knob in the reference picture, large: a round "
        "wooden shield with an iron rim with rivets and a round iron boss in the middle. " + CUT + STYLE),
    "selector": (SET, "1536x512",
        "Paint only the carved three-position lever selector under the word GRAFIKK in the reference "
        "picture, wide: a dark wooden bar with three carved iron blocks, each with a rune, left, middle and "
        "right. No words under it. " + CUT + STYLE),
    "i_horn": (SET, "768x768", ICON % "a viking drinking horn used as a blowing horn, with bronze bands"),
    "i_speaker": (SET, "768x768", ICON % "a loudspeaker symbol with three sound waves"),
    "i_harp": (SET, "768x768", ICON % "a small golden lyre harp"),
    # --- The pause button ---------------------------------------------------------
    "pause": (PAUSE, "768x768",
        "Paint only the round pause button from the top right corner of the reference picture, very large: "
        "a thick polished bronze ring around a round disc of deep blue enamel, with two short vertical "
        "cream-white bars (a pause symbol) in the middle. " + CUT + STYLE),
    # --- Behind the panels -------------------------------------------------------
    "backdrop": (PAUSE, "1344x768",
        "Remove the wooden menu panel, the buttons, the words and the pause icon completely. Paint only the "
        "room behind: the inside of a dark viking longhouse, a doorway with cold misty daylight on the left, "
        "a big warm fire burning in a stone hearth on the right, dark timber walls and beams, barrels. "
        "Soft, blurred, out of focus, dark. " + STYLE),
    # --- The chapter map -----------------------------------------------------------
    "map": (MAP, "1536x1024",
        "Remove the parchment scroll, its wooden rollers, the title, the chapter markers, the padlocks, the "
        "ship, the dotted path, all words, the two arrow buttons, the compass and the pause icon. Paint only "
        "the old hand-painted Nordic map behind, filling the whole picture: aged parchment with green "
        "forested land, fjords, blue-grey sea, rivers and snowy mountains, ink outlines, no words, no letters. "
        + STYLE),
    "scroll": (MAP, "1536x1024",
        "Remove the title, the chapter markers, the padlocks, the ship, the dotted path, all words, the two "
        "arrow buttons, the compass, the pause icon and the map behind. Paint only the empty parchment "
        "scroll: a wide sheet of aged parchment with torn edges, hanging from a dark wooden roller with "
        "iron caps along the top, with a painted pale map of land, fjords and mountains on the parchment "
        "but nothing else on it. The scroll is very large and fills almost the whole picture from the left "
        "edge to the right edge. No shadow under it. " + CUT + STYLE),
    "compass": (MAP, "768x768",
        "Paint only the compass rose from the bottom right corner of the reference picture, large: a brown "
        "ink compass rose with eight points and a ring, drawn in dark brown ink. No letters at all, no N, "
        "no words, only the star and the ring. " + CUT + STYLE),
    "arrow": (MAP, "1024x512",
        "Paint only one single carved wooden arrow sign button like the two at the bottom of the reference "
        "picture: a pale carved wooden plank shaped like a thick arrow pointing to the right, with a dark "
        "outline. No word on it, the wood is empty. " + CUT + STYLE),
    # --- More medallions: the controls, the shop --------------------------------
    "m_axe": (PAUSE, "768x768", MEDAL % "one single viking battle axe"),
    "m_shield": (PAUSE, "768x768", MEDAL % "one single round viking shield with a boss in the middle"),
    "m_stick": (PAUSE, "768x768", MEDAL % "a round joystick knob seen from above inside a ring, with four small arrow heads pointing up, down, left and right around it"),
    "m_jump": (PAUSE, "768x768", MEDAL % "a thick arrow pointing straight up"),
    "m_slide": (PAUSE, "768x768", MEDAL % "a thick arrow pointing straight down"),
    "m_swipe": (PAUSE, "768x768", MEDAL % "a thick double arrow pointing both left and right"),
    "i_ship": (MAP, "768x768",
        "Paint only the small viking longship from the first chapter marker in the reference picture, large: "
        "a wooden longship with a red and white striped sail and a dragon head, seen from the side, with a "
        "warm golden glow outline. " + CUT + STYLE),
    "hammer": (PAUSE, "768x768",
        "One single Thor's hammer pendant, large, alone: a silver-grey iron Mjolnir with engraved knotwork "
        "and a small bronze ring at the top of its short handle. Nothing else: no sign, no board, no rope. "
        + CUT + STYLE),
    "panel": (PAUSE, "1024x1280",
        "Remove the four buttons, the hammer pendant, the header sign with the ravens and the word, the pause "
        "icon and the whole room behind. Keep only the empty wooden panel, very large, filling almost the "
        "whole picture: vertical wooden planks, a dark iron strip with carved runes down the left side and "
        "down the right side, an iron band with runes and rivets along the bottom. Empty in the middle, plain "
        "planks. " + CUT + STYLE),
    "i_lute": (SET, "768x768", ICON % "a small wooden lute with a dark ink outline, no white border"),
}


def paint(name, seed):
    job = JOBS[name]
    ref, size, prompt = job[0], job[1], job[2]
    if len(job) > 3:
        seed = job[3]
    images = [upload(os.path.join(REF, ref))]
    g = build(images, prompt, size, seed, 4, 1.0, "vr_ui/" + name)
    try:
        pid = post("/prompt", json.dumps({"prompt": g, "client_id": uuid.uuid4().hex}).encode())["prompt_id"]
    except urllib.error.HTTPError as e:
        print(e.read().decode()[:3000])
        raise
    entry = wait(pid)
    for node in entry["outputs"].values():
        for f in node.get("images", []):
            q = urllib.parse.urlencode({"filename": f["filename"], "subfolder": f.get("subfolder", ""),
                                        "type": f.get("type", "output")})
            path = os.path.join(OUT, name + ".png")
            open(path, "wb").write(urllib.request.urlopen(f"{HOST}/view?{q}").read())
            print("wrote", path, flush=True)
            return
    print("no image:", name, json.dumps(entry["outputs"])[:500])


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    force = "--force" in sys.argv
    seed = 1
    if "--seed" in sys.argv:
        seed = int(sys.argv[sys.argv.index("--seed") + 1])
        args = [a for a in args if a != str(seed)]
    os.makedirs(OUT, exist_ok=True)
    for name in args or list(JOBS):
        if force or args or not os.path.exists(os.path.join(OUT, name + ".png")):
            paint(name, seed)


if __name__ == "__main__":
    main()
