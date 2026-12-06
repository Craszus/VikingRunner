"""Paints the pictures the 2D sections are built from (art/generated/pf),
locally with ComfyUI's Qwen Image Edit, in the style of the 2.5D references
in docs/references. tools/make_pf_textures.py turns them into the game's
textures.

Usage: python tools/comfy/pf_paint.py [name ...] [--force] [--seed N]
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
OUT = os.path.join(ROOT, "art", "generated", "pf")

STYLE = ("Same hand-painted storybook illustration style as the reference picture: dark ink outlines, "
         "soft painted shading, muted Nordic colours. ")
CUT = ("Painted alone, seen straight from the side, whole object inside the picture with a margin, on a "
       "perfectly flat plain magenta background (#FF00FF), no shadow on the background, no text, no border. ")
TILE = ("A flat seamless texture filling the whole picture edge to edge, seen straight on, evenly lit, "
        "no perspective, no objects, no text, no border. ")

GLOW = ("Painted alone in the middle on a perfectly flat pure black background (#000000), nothing else in "
        "the picture, no text, no border. ")
GRAV, LANG, KAMMER, SKIP, KLIPPE = ("25d_gravhaug.jpg", "25d_langhus.jpg", "25d_gravkammer.jpg",
                                    "25d_vikingskip.jpg", "25d_klipper_gresstak.jpg")

## name: (reference picture, size, prompt[, seed])
JOBS = {
    # --- Backgrounds: wide, hazy, low contrast --------------------------------
    "bg_barrow": (GRAV, "2048x768",
        "Remove the viking, the skeleton warrior, the glowing runes, the game interface, and all the wooden "
        "platforms, bridges, beams and stone walls in front. Paint only the far background of this old burial "
        "mound, wide: a long misty stone chamber with carved burial niches holding skeletons, standing rune "
        "stones, stone arches and pillars, hanging roots, fading into cold blue-grey fog. Very low contrast, "
        "hazy, dim, no torches, no fire. " + STYLE),
    "bg_longhouse": (LANG, "2048x768",
        "Remove the viking, the game interface and the dark barrels and posts in front. Paint the back wall "
        "of this viking longhouse seen straight on, wide: dark wooden plank wall, carved pillars, benches "
        "with furs, round shields and axes hanging on the wall, a closed door, small torches, roof beams "
        "above. Dim warm brown light, soft, low contrast, slightly hazy with smoke. " + STYLE),
    "bg_fjord": (KLIPPE, "2048x768",
        "Remove the viking, the game interface, and all the cliffs, houses, platforms, bridges and trees in "
        "front. Paint only the far background, wide: a calm misty fjord between steep blue-grey mountains "
        "with snowy peaks, layers of fog, a pale morning sky with soft clouds, a few tiny longships on the "
        "water far away. Very low contrast, hazy, cool blue-grey. " + STYLE),
    "bg_sea": (SKIP, "2048x768",
        "Remove the ship, the viking, the ropes, the barrels and everything in front. Paint only the "
        "background, wide: a grey-green fjord with small waves in the lower third, steep misty mountains and "
        "cliffs with pines on both sides, layers of fog, pale grey sky. Low contrast, hazy. " + STYLE),
    # --- Surfaces that repeat --------------------------------------------------
    "tex_stone": (GRAV, "1024x1024",
        "An old wall of rough stone blocks of mixed sizes with dark ink outlines between the stones, "
        "blue-grey stone with a little moss, like the stone walls in the reference picture. " + TILE + STYLE),
    "tex_planks": (LANG, "1024x1024",
        "A wall of wide vertical dark brown wooden planks with ink outlines, wood grain, knots and a few "
        "iron nails, like the walls in the reference picture. " + TILE + STYLE),
    "tex_logs": (KLIPPE, "1024x1024",
        "A wall of thick horizontal wooden logs, warm brown, with ink outlines, wood grain and cracks, like "
        "the house walls in the reference picture. " + TILE + STYLE),
    # (These start from a texture already painted: from a whole scene the
    # model keeps the scene.)
    "tex_rock": ("env:tex_rock", "1024x1024",
        "Repaint this rock texture as a steep cliff face seen from the side: big angular cracked slabs and "
        "ledges of warm grey-brown rock with long vertical cracks, dark ink outlines, a few patches of green "
        "moss. Same flat hand-painted style, filling the whole picture, evenly lit."),
    "tex_earth": ("pf:tex_stone", "1024x1024",
        "Repaint this texture as dark brown packed earth with a few small pebbles and thin pale roots "
        "instead of the stone blocks, ink outlines. Same flat hand-painted style, filling the whole picture, "
        "evenly lit."),
    "tex_turf": ("pf:tex_stone", "1024x1024",
        "Repaint this texture as thick lush green grass seen from above instead of the stone blocks: painted "
        "tufts of grass with ink outlines, a few tiny yellow flowers. Same flat hand-painted style, filling "
        "the whole picture, evenly lit."),
    "tex_timber": ("pf:tex_logs", "1024x1024",
        "Repaint this texture as heavy dark brown squared timber beams stacked horizontally, older and "
        "darker wood, with iron nail heads and cracks, ink outlines. Same flat hand-painted style, filling "
        "the whole picture, evenly lit."),
    "tex_hull": ("pf:tex_logs", "1024x1024",
        "Repaint this texture as the side of a viking ship: long thin horizontal overlapping dark brown "
        "planks with a row of round iron rivets along each plank, ink outlines. Same flat hand-painted "
        "style, filling the whole picture, evenly lit."),
    "tex_boards": (GRAV, "1024x1024",
        "Old wooden boards side by side running top to bottom, worn brown wood with ink outlines, gaps "
        "between the boards, a little moss. " + TILE + STYLE),
    # --- Edges: long strips that repeat sideways ---------------------------------
    "edge_grass": (KLIPPE, "1536x512",
        "One long straight horizontal strip of grassy turf seen from the side, running from the left edge to "
        "the right edge of the picture: lush green grass tufts on top, moss and small roots hanging down "
        "below it. Nothing else. On a perfectly flat plain magenta background (#FF00FF), no text. " + STYLE),
    "edge_moss": (GRAV, "1536x512",
        "One long straight horizontal strip of old mossy wooden planks seen from the side, running from the "
        "left edge to the right edge of the picture: plank ends on top with green moss growing over them and "
        "hanging down a little. Nothing else. On a perfectly flat plain magenta background (#FF00FF), no "
        "text. " + STYLE),
    "edge_turfroof": (KLIPPE, "1536x512",
        "One long straight horizontal strip of a thick turf roof seen from the side, running from the left "
        "edge to the right edge of the picture: a wooden board along the bottom, thick earth and lush grass "
        "on top with grass hanging over the board. Nothing else. On a perfectly flat plain magenta background "
        "(#FF00FF), no text. " + STYLE),
    "edge_bridge": (GRAV, "1536x512",
        "One long straight horizontal wooden bridge deck seen from the side and a little from above: a row "
        "of thick short planks laid side by side across two long beams, lashed with rope, worn wood, a "
        "little moss. Nothing else. On a perfectly flat plain magenta background (#FF00FF), "
        "no text. " + STYLE),
    "edge_beam": (LANG, "1536x512",
        "One long straight horizontal carved wooden beam seen from the side, running from the left edge to "
        "the right edge of the picture, carved with viking knotwork along its whole length, dark warm wood. "
        "Nothing else. On a perfectly flat plain magenta background (#FF00FF), no text. " + STYLE),
    "edge_timber": (GRAV, "1536x512",
        "One long straight horizontal rough old timber beam seen from the side, running from the left edge "
        "to the right edge of the picture, dark weathered wood with cracks and iron bands. Nothing else. On "
        "a perfectly flat plain magenta background (#FF00FF), no text. " + STYLE),
    "edge_rail": (SKIP, "1536x512",
        "One long straight horizontal piece of a viking ship's rail seen exactly from the side, running from "
        "the left edge to the right edge of the picture, with four round painted wooden shields with iron "
        "bosses hanging on it in a row. Nothing else. On a perfectly flat plain magenta background "
        "(#FF00FF), no text. " + STYLE),
    # --- Things cut out --------------------------------------------------------
    "cut_torch": (GRAV, "768x768",
        "One unlit torch in an iron bracket for a wall: wooden shaft wrapped with cloth at the top, no flame, "
        "no glow. " + CUT + STYLE),
    "cut_brazier": (KAMMER, "768x768",
        "One iron fire bowl on three iron legs, filled with dark coals, no flame, no glow. " + CUT + STYLE),
    "cut_runestones": (KAMMER, "1536x768",
        "Three different standing rune stones side by side with wide gaps between them: grey mossy stones "
        "carved with runes and knotwork, the carved runes painted bright golden yellow. " + CUT + STYLE),
    "cut_shields": (LANG, "1536x768",
        "Three different round wooden viking shields side by side with wide gaps between them, seen from "
        "the front: one red and white, one blue and yellow, one green, each with an iron boss. " + CUT + STYLE),
    "cut_barrel": (LANG, "768x768", "One wooden barrel with iron hoops, standing. " + CUT + STYLE),
    "cut_crate": (KLIPPE, "768x768",
        "One square wooden crate seen exactly from the front, a flat square with crossed boards and iron "
        "corners. " + CUT + STYLE),
    "cut_ladder": (KLIPPE, "512x1024",
        "One tall straight wooden ladder seen exactly from the front, with ten rungs, lashed with rope, "
        "reaching from the top to the bottom of the picture. " + CUT + STYLE),
    "cut_chain": (GRAV, "512x1024",
        "One straight vertical rusty iron chain hanging from the top edge to the bottom edge of the picture, "
        "big links. " + CUT + STYLE),
    "cut_rope": (KLIPPE, "512x1024",
        "One straight thick vertical hemp rope hanging from the top edge of the picture down to a big knot "
        "near the bottom. " + CUT + STYLE),
    "cut_pillar": (LANG, "512x1024",
        "One tall straight carved wooden pillar from top to bottom of the picture, seen from the front, "
        "carved with knotwork at the top and bottom and a column of big runes in the middle painted bright "
        "golden yellow. " + CUT + STYLE),
    "cut_post": (GRAV, "512x1024",
        "One tall straight rough timber post reaching from the top edge to the bottom edge of the picture, "
        "seen from the front, old dark wood with cracks. " + CUT + STYLE),
    "cut_bench": (LANG, "1024x768",
        "One long wooden viking table with a bench, a fur thrown over it, drinking horns and a bowl on it. "
        + CUT + STYLE),
    "cut_weapons": (LANG, "768x768",
        "Two crossed viking axes behind a round wooden shield, as a wall decoration. " + CUT + STYLE),
    "cut_fur": (LANG, "768x768", "One flat brown animal hide, a skinned fur rug with no head, spread out flat and seen from the front as it hangs on a wall. " + CUT + STYLE),
    "cut_hearth": (LANG, "1024x768",
        "One fireplace: a low ring of grey stones with logs and glowing embers inside, no flames. "
        + CUT + STYLE),
    "cut_niche": (GRAV, "768x1024",
        "One arched burial niche built of stone blocks with a skeleton sitting inside, dark inside, seen "
        "from the front. " + CUT + STYLE),
    "cut_column": (KAMMER, "512x1024",
        "One tall old stone column reaching from the top edge to the bottom edge of the picture, mossy, "
        "carved with a band of runes. " + CUT + STYLE),
    "cut_arch": (KAMMER, "768x1024",
        "One doorway of big carved stone blocks seen from the front: two stone posts and a heavy stone "
        "lintel carved with runes, the opening filled with plain bright warm yellow light. " + CUT + STYLE),
    "cut_door": (LANG, "768x1024",
        "One viking doorway seen from the front: carved wooden door frame with dragon heads on top, the "
        "opening filled with plain bright warm yellow light. " + CUT + STYLE),
    "cut_house": (KLIPPE, "1024x768",
        "One small viking house with a thick grass turf roof, log walls, a door and crossed dragon gable "
        "boards. " + CUT + STYLE),
    "cut_cliff": (KLIPPE, "768x1024",
        "One tall steep grey rock cliff standing on the ground, wide at its flat bottom, with grass and a few "
        "pine trees on its top. " + CUT + STYLE),
    "cut_statue": (KAMMER, "512x1024",
        "One tall old stone statue of a viking warrior on a pedestal, mossy, weathered. " + CUT + STYLE),
    "cut_frame": (GRAV, "1024x1024",
        "One old timber support frame of a mine tunnel seen from the front: two thick upright posts, a thick "
        "beam across the top and two short diagonal braces in the upper corners, weathered dark wood with "
        "iron bands. Nothing hangs from it, the middle is empty. " + CUT + STYLE),
    "cut_banner": (KLIPPE, "512x1024",
        "One tall wooden pole with a red cloth banner hanging from a crossbar, a golden rune on the banner. "
        + CUT + STYLE),
    "cut_gate": (GRAV, "512x1024",
        "One heavy portcullis gate of upright wooden logs bound with iron bands, pointed at the bottom, "
        "filling the picture from top to bottom. " + CUT + STYLE),
    "cut_spikes": (GRAV, "1024x512",
        "One row of five sharp upright iron spikes on a low wooden base, pale steel tips. " + CUT + STYLE),
    "cut_chest": (KAMMER, "768x768", "One wooden treasure chest with iron bands, closed. " + CUT + STYLE),
    "cut_prow": (SKIP, "768x1024",
        "The carved dragon head prow of a viking ship: a tall curved wooden stem ending in a dragon head "
        "looking left. " + CUT + STYLE),
    "cut_sail": (SKIP, "768x1024",
        "Only the mast of a viking ship, nothing else: one tall wooden pole standing upright, a horizontal "
        "yard near its top with a furled pale cloth sail tied along it, a few ropes running down from the "
        "yard. No ship, no hull, no deck, no water. " + CUT + STYLE),
    "cut_rigging": ("pf:cut_rope", "1024x1024",
        "Change this into three thick hemp ropes running diagonally from the top left corner to the bottom "
        "right corner of the picture, with one wooden pulley block on them. Same painted style, same plain "
        "magenta background."),
    # --- Lights: on black, drawn added onto the picture ---------------------------
    "glow_flame": (GRAV, "512x768",
        "One bright torch flame, orange with a yellow-white core, pointed tongues, painted. " + GLOW + STYLE),
    "glow_fire": (LANG, "768x768",
        "The flames of a campfire: several bright orange and yellow tongues of fire with a white-yellow "
        "core, painted. " + GLOW + STYLE),
}


def paint(name, seed):
    job = JOBS[name]
    ref, size, prompt = job[:3]
    if len(job) > 3 and seed == 1:
        seed = job[3]
    out = os.path.join(OUT, name + ".png")
    if ref.startswith("pf:"):
        source = os.path.join(OUT, ref[3:] + ".png")
    elif ref.startswith("env:"):
        source = os.path.join(ROOT, "art", "generated", "env", ref[4:] + ".png")
    else:
        source = os.path.join(REF, ref)
    names = [upload(source)]
    g = build(names, prompt, size, seed, 4, 1.0, "vr_pf/" + name)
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
            open(out, "wb").write(urllib.request.urlopen(f"{HOST}/view?{q}").read())
            print("wrote", out, flush=True)
            return
    print("no image for", name)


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
