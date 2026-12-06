"""Game model of the 2D sections' wolf from its AI-made mesh.

Run:  blender -b --python tools/blender/enemy_wolf.py -- wolf [sheet.png [anim,anim,...]] [--noexport]

In:   art/generated/enemies/wolf_body_hi.glb  Pixal3D model of the wolf standing, seen from the side
      (made by tools/comfy/enemy_gen.py)
Out:  models/characters/enemy_wolf.glb  one skinned mesh, one material, one 512 px texture, animations
      art/generated/enemies/wolf_atlas.png

The same steps as enemy_build.py (low-poly copy with clean UVs, the AI texture
baked onto it, weights by distance to the bones), with a four-legged skeleton
fitted to where the mesh has its legs, head and tail. The animations are in
enemy_anim.py.

Axes: the wolf faces -Y (glTF/Godot +Z), its left is +X, up is +Z.
"""
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import enemy_common as C  # noqa: E402

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
EXPORT = "--noexport" not in argv
argv = [a for a in argv if not a.startswith("--")]
KIND = "wolf"
SHEET = argv[1] if len(argv) > 1 else ""
WHAT = argv[2].split(",") if len(argv) > 2 else []
ROOT = os.path.normpath(os.path.join(HERE, "..", ".."))
GEN = os.path.join(ROOT, "art", "generated", "enemies")
DST = os.path.join(ROOT, "models", "characters", "enemy_wolf.glb")
FPS = 30
WORK, FINAL = 1024, 512
BACK = 0.74  # metres from the ground to the top of the back
TRIS = 3800
GRADE = dict(gain=1.05, sat=0.85, contrast=1.1, sharpen=0.5, tint=(0.95, 0.98, 1.04))

scene = C.init()
scene.render.fps = FPS

# --- Mesh: nose to -Y, standing on the floor -------------------------------------------------
hi = C.load(os.path.join(GEN, "wolf_body_hi.glb"), "body_hi")
v = C.co(hi)
c = v.mean(axis=0)
_, _, vt = np.linalg.svd((v - c)[:, :2], full_matrices=False)
ang = math.atan2(vt[0][1], vt[0][0])
ca, sa = math.cos(math.pi / 2 - ang), math.sin(math.pi / 2 - ang)
v = v - c
v[:, 0], v[:, 1] = ca * v[:, 0] - sa * v[:, 1], sa * v[:, 0] + ca * v[:, 1]
# The head end is the high one.
lo_end, hi_end = v[v[:, 1] < np.percentile(v[:, 1], 12)], v[v[:, 1] > np.percentile(v[:, 1], 88)]
if hi_end[:, 2].max() > lo_end[:, 2].max():
    v[:, 0] *= -1
    v[:, 1] *= -1
v[:, 2] -= v[:, 2].min()
mid = np.abs(v[:, 1] - np.median(v[:, 1])) < 0.1 * np.ptp(v[:, 1])
v *= BACK / v[mid, 2].max()
v[:, 0] -= np.median(v[mid, 0])
C.set_co(hi, v)
C.emissive(hi)
LEN = float(np.ptp(v[:, 1]))


def bands(cc):
    """UV regions: head and neck, trunk, tail, the four legs."""
    y, z, x = cc[:, 1], cc[:, 2], cc[:, 0]
    y0, y1 = v[:, 1].min(), v[:, 1].max()
    k = (y - y0) / (y1 - y0)
    leg = z < 0.45 * BACK
    part = np.where(leg, np.where(k < 0.5, 1, 2), np.where(k < 0.3, 3, np.where(k > 0.74, 4, 5)))
    return np.where(leg & (x < 0), part + 8, part)


body = C.lowpoly(hi, "body", TRIS, min_faces=50, bands=bands)
atlas = np.zeros((WORK, WORK, 3), np.float32)
px = C.bake(hi, body, WORK, 0.008, "bake_body")
C.paste(atlas, C.dilate(px, 32), (0, 0, 1, 1), **GRADE)
img = C.save_atlas(atlas, os.path.join(GEN, "wolf_atlas.png"), FINAL)
mat = C.atlas_material("enemy_wolf", img)
body.data.materials.clear()
body.data.materials.append(mat)
bv = C.co(body)

# --- Joints, fitted to the mesh ------------------------------------------------------------------
# The paws say where the legs are (the tail hangs low too, but not that low).
paws = bv[:, 2] < 0.1 * BACK
ymid = (bv[paws, 1].min() + bv[paws, 1].max()) / 2
J = {}


def mid_of(mask, axis):
    return float(bv[mask, axis].min() + bv[mask, axis].max()) / 2 if mask.any() else 0.0


for end, front in (("f", True), ("h", False)):
    for tag, s in (("L", 1.0), ("R", -1.0)):
        corner = ((bv[:, 1] < ymid) == front) & (bv[:, 0] * s > 0)
        paw_y = mid_of(paws & corner, 1)
        leg = corner & (np.abs(bv[:, 1] - paw_y) < 0.13 * LEN) & (bv[:, 2] < 0.45 * BACK)
        at = {}
        for name, zf in (("mid", 0.34), ("low", 0.09)):
            m = leg & (np.abs(bv[:, 2] - zf * BACK) < 0.04 * BACK)
            at[name] = Vector((mid_of(m, 0), mid_of(m, 1), zf * BACK))
        top = Vector((at["mid"].x, at["mid"].y + (0.03 if front else -0.02) * LEN, 0.62 * BACK))
        toe = Vector((at["low"].x, float(bv[leg & (bv[:, 2] < 0.05 * BACK), 1].min()), 0.0))
        J[end, tag] = (top, at["mid"], at["low"], toe)
y_f = (J["f", "L"][0].y + J["f", "R"][0].y) / 2
y_h = (J["h", "L"][0].y + J["h", "R"][0].y) / 2
y_nose, y_tail = float(bv[:, 1].min()), float(bv[:, 1].max())


def spine_at(y, zmin=0.45):
    m = (np.abs(bv[:, 1] - y) < 0.04 * LEN) & (bv[:, 2] > zmin * BACK)
    return Vector((0.0, y, mid_of(m, 2)))


centre = spine_at((y_f + y_h) / 2)
shoulders = spine_at(y_f - 0.02 * LEN)
rump = spine_at(y_h + 0.04 * LEN)
head_y = y_nose + 0.52 * (y_f - y_nose)
m = bv[:, 1] < head_y
head_base = Vector((0.0, head_y + 0.02 * LEN, mid_of((np.abs(bv[:, 1] - head_y) < 0.03 * LEN) & (bv[:, 2] > 0.5 * BACK), 2)))
tip = bv[np.argmin(bv[:, 1])]
nose = Vector((0.0, float(tip[1]), float(tip[2])))
tail_y0 = y_h + 0.1 * LEN
m = bv[:, 1] > tail_y0 + 0.02 * LEN
tail0 = Vector((0.0, tail_y0, mid_of((np.abs(bv[:, 1] - tail_y0 - 0.03 * LEN) < 0.03 * LEN) & (bv[:, 2] > 0.4 * BACK), 2)))
tail2 = Vector((0.0, y_tail, mid_of(bv[:, 1] > y_tail - 0.05 * LEN, 2)))
tail1 = (tail0 + tail2) / 2
tail1.z = mid_of(np.abs(bv[:, 1] - tail1.y) < 0.03 * LEN, 2)
# The ears: the highest point of the head on each side, and a hand's breadth below it.
EARS = {}
for tag, s_ in (("L", 1.0), ("R", -1.0)):
    m = (bv[:, 1] < head_y + 0.04 * LEN) & (bv[:, 0] * s_ > 0.03)
    tip_e = bv[m][np.argmax(bv[m][:, 2])]
    EARS[tag] = (Vector((float(tip_e[0]) * 0.8, float(tip_e[1]) - 0.015, float(tip_e[2]) - 0.085)), Vector(tip_e))
EAR_Z = min(e[0].z for e in EARS.values())
print("ears", {k: tuple(round(c_, 2) for c_ in e[1]) for k, e in EARS.items()})
print("wolf length %.2f, joints: centre %s shoulders %s rump %s head %s nose %s tail %s %s" % (
    LEN, *[tuple(round(c_, 2) for c_ in p) for p in (centre, shoulders, rump, head_base, nose, tail0, tail2)]))

bpy.ops.object.armature_add(location=(0, 0, 0))
rig = bpy.context.active_object
rig.name = "rig"
rig.data.name = "rig"
bpy.ops.object.mode_set(mode="EDIT")
eb = rig.data.edit_bones
eb.remove(eb[0])


def bone(name, a, b, parent=None, connect=False):
    e = eb.new(name)
    e.head, e.tail = Vector(a), Vector(b)
    if parent:
        e.parent = eb[parent]
        e.use_connect = connect
    return e


bone("root", (0, 0, 0), (0, 0, 0.1))
bone("hips", centre, rump, "root")  # the rear half; everything hangs from it
bone("chest", centre, shoulders, "hips")
bone("neck", shoulders, head_base, "chest", True)
bone("head", head_base, nose, "neck", True)
for tag, s_ in (("L", 1.0), ("R", -1.0)):
    bone("ear." + tag, EARS[tag][0], EARS[tag][1], "head")
bone("tail1", tail0, tail1, "hips")
bone("tail2", tail1, tail2, "tail1", True)
for end, parent in (("f", "chest"), ("h", "hips")):
    for tag in ("L", "R"):
        top, knee, ankle, toe = J[end, tag]
        bone("%s_upper.%s" % (end, tag), top, knee, parent)
        bone("%s_lower.%s" % (end, tag), knee, ankle, "%s_upper.%s" % (end, tag), True)
        bone("%s_paw.%s" % (end, tag), ankle, toe, "%s_lower.%s" % (end, tag), True)
names = [b.name for b in eb if b.name != "root"]
bpy.ops.object.mode_set(mode="OBJECT")

bones = rig.data.bones
heads = np.array([bones[n].head_local[:] for n in names])
tails = np.array([bones[n].tail_local[:] for n in names])
is_leg = np.array(["_" in n for n in names])[None]
b_front = np.array([n.startswith("f_") for n in names])[None]
b_side = np.array([1.0 if n.endswith(".L") else (-1.0 if n.endswith(".R") else 0.0) for n in names])[None]
is_tail = np.array([n.startswith("tail") for n in names])[None]
is_head = np.array([n in ("head", "neck") for n in names])[None]
is_ear = np.array([n.startswith("ear") for n in names])[None]
v_front = bv[:, 1:2] < ymid
v_side = np.sign(bv[:, 0:1])
vz, vy = bv[:, 2:3], bv[:, 1:2]


def keep_apart(dist):
    # Each leg keeps to its own corner and below the back; the trunk does not
    # reach down the legs; head and tail keep to their ends.
    dist = np.where(is_leg & ((b_front != v_front) | ((b_side != v_side) & (np.abs(bv[:, 0:1]) > 0.01))), dist * 6.0, dist)
    dist = np.where(is_leg & (vz > 0.7 * BACK), dist * 3.0, dist)
    dist = np.where(~is_leg & (vz < 0.36 * BACK), dist * 4.0, dist)
    dist = np.where(is_tail & (vy < y_h), dist * 4.0, dist)
    dist = np.where(is_head & (vy > y_f), dist * 4.0, dist)
    # The ears move only what stands up above the skull, on their own side.
    dist = np.where(is_ear & ((vz < EAR_Z + 0.01) | ((b_side != v_side) & (np.abs(bv[:, 0:1]) > 0.005))), dist * 8.0, dist)
    return dist


edges = np.array([e.vertices[:] for e in body.data.edges])
C.assign_weights(body, names, C.distance_weights(bv, names, heads, tails, keep_apart, smooth_edges=edges))
body.name = "enemy_wolf"
body.data.name = "enemy_wolf"
body.parent = rig
mod = body.modifiers.new("rig", "ARMATURE")
mod.object = rig
for o in list(scene.objects):
    if o not in (body, rig):
        bpy.data.objects.remove(o, do_unlink=True)

# --- Animations -----------------------------------------------------------------------------------
H = BACK
LEG = {end: (J[end, "L"][0] - J[end, "L"][1]).length + (J[end, "L"][1] - J[end, "L"][2]).length for end in ("f", "h")}
SPAN = abs(y_h - y_f)
apply = C.make_apply(rig)
exec(compile(open(os.path.join(HERE, "enemy_anim.py"), encoding="utf-8").read(), "enemy_anim.py", "exec"))
ANIMATIONS = ANIMS[KIND]
C.bake_actions(rig, ANIMATIONS, apply)
C.report_poses(body, ANIMATIONS, apply)
C.report_slip(rig, ANIMATIONS, apply, SPEEDS, {"%s_paw.%s" % (e_, t_): 0.0 for e_ in "fh" for t_ in "LR"})
if EXPORT:
    C.export(DST, rig, body, ANIMATIONS)
if SHEET:
    exec(compile(open(os.path.join(HERE, "enemy_sheet.py"), encoding="utf-8").read(), "enemy_sheet.py", "exec"))
    render_sheet(scene, rig, body, ANIMATIONS, WHAT or list(ANIMATIONS), SHEET, 1.2, FPS,
                 per_row=int(os.environ.get("SHEET_COLS", "6")), front="--front" in sys.argv)
