"""Game model of the troll (and of the small trolls that tag along) from its AI-made parts.

Run:  blender -b --python tools/blender/troll_build.py -- [sheet.png [anim,anim,...]] [--noexport] [--front] [--small]

In (art/generated/troll/):
    troll_body_hi.glb   Pixal3D model of the troll in a T-pose (tools/comfy/make_model.py, seed 7,
                        from troll_body.png: the concept redrawn in a T-pose with Qwen)
    troll_back.png      the same T-pose drawn from behind (Qwen, from the concept's back view)
Out:
    models/characters/troll.glb   two skinned meshes on one skeleton with one material and one
                                  1024 px texture: "troll" (the big one) and "troll_small" (a
                                  lighter copy with a bigger head, hands and feet: the small
                                  trolls), and the animations of tools/blender/troll_anim.py
    art/generated/troll/troll_atlas.png

The pipeline is the enemies' (enemy_build.py, enemy_common.py): a low-poly copy
with clean UVs, the AI texture baked onto it, a simple skeleton fitted to the
mesh, weights by distance to the bones. Two things are the troll's own:
 - The runner shows the troll from behind, and the AI only guesses the back.
   So the picture of the back is laid straight onto every texel that looks
   backwards (both are the same T-pose seen square on), matched in colour to
   the bake and blended over where the surface turns to the side.
 - The small trolls are the same figure: a decimated copy whose head, hands
   and feet are scaled up in the rest shape (by their skin weights), on the
   same bones, so every animation fits both.

Axes: the figure faces -Y (glTF/Godot +Z), its left is +X, up is +Z.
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
SHEET_SMALL = "--small" in argv
SHEET_FRONT = "--front" in argv
argv = [a for a in argv if not a.startswith("--")]
SHEET = argv[0] if len(argv) > 0 else ""
WHAT = argv[1].split(",") if len(argv) > 1 else []
ROOT = os.path.normpath(os.path.join(HERE, "..", ".."))
GEN = os.path.join(ROOT, "art", "generated", "troll")
DST = os.path.join(ROOT, "models", "characters", "troll.glb")
KIND = "troll"
FPS = 30
WORK = 2048  # the texture is baked at this size
FINAL = 1024  # ... and shipped at this one
H = 2.5  # metres to the top of the head in the T-pose
TRIS = 8600
SMALL_TRIS = 2400
# Joints as fractions of the height (z for the spine and legs, |x| along the arms).
ZF = {"hips": 0.33, "spine": 0.44, "chest": 0.57, "neck": 0.755, "head": 0.795,
      "hip": 0.30, "knee": 0.165, "ankle": 0.05}
XF = {"shoulder": 0.20, "elbow": 0.325, "wrist": 0.455}
# The small trolls' rest shape: how much bigger what follows these bones is.
SMALL = {"head": 1.42, "neck": 1.42, "hand.L": 1.3, "hand.R": 1.3, "foot.L": 1.3, "foot.R": 1.3}

scene = C.init()
scene.render.fps = FPS

# --- Body ---------------------------------------------------------------------------
body_hi = C.load(os.path.join(GEN, "troll_body_hi.glb"), "body_hi")
v = C.co(body_hi)
v *= H / (v[:, 2].max() - v[:, 2].min())
v[:, 2] -= v[:, 2].min()
head = v[:, 2] > 0.85 * H
v[:, 0] -= (v[head, 0].max() + v[head, 0].min()) / 2
v[:, 1] -= np.median(v[(v[:, 2] > 0.3 * H) & (v[:, 2] < 0.6 * H) & (np.abs(v[:, 0]) < 0.1 * H), 1])
# The AI draws the nose out like a sausage: pushed back towards the face, it is the concept's big bulb.
nz = (v[:, 2] > 0.78 * H) & (v[:, 2] < 0.95 * H)
cheeks = nz & (np.abs(v[:, 0]) > 0.07 * H) & (np.abs(v[:, 0]) < 0.11 * H)
face_y = np.percentile(v[cheeks, 1], 8)
wx = np.clip((0.1 * H - np.abs(v[:, 0])) / (0.05 * H), 0, 1)
wx = wx * wx * (3 - 2 * wx)
out = nz & (v[:, 1] < face_y)
print("nose: %.2f m in front of the cheeks" % (face_y - v[out & (np.abs(v[:, 0]) < 0.03 * H), 1].min()))
v[out, 1] = face_y + (v[out, 1] - face_y) * (1.0 - 0.42 * wx[out])
C.set_co(body_hi, v)
C.emissive(body_hi)
ARM_X0 = XF["shoulder"] * H * 1.15


def bands(c):
    """UV regions: head, chest, hips, upper and lower legs (left/right), arms (left/right, inner/outer)."""
    z, x = c[:, 2] / H, c[:, 0]
    arm = (np.abs(x) > ARM_X0) & (z > ZF["spine"])
    part = np.where(arm, np.where(np.abs(x) > XF["elbow"] * H, 1, 2),
                    np.where(z > ZF["neck"], 3, np.where(z > ZF["spine"], 4, np.where(
                        z > ZF["hip"] - 0.03, 5, np.where(z > ZF["knee"], 6, 7)))))
    sided = (part != 3) & (part != 4) & (part != 5) & (x < 0)
    return np.where(sided, part + 8, part)


body = C.lowpoly(body_hi, "body", TRIS, min_faces=60, bands=bands)
print("body", C.tris(body), "tris")
px = C.bake(body_hi, body, WORK, 0.012 * H / 1.7, "bake_body")
bv = C.co(body)


def bake_self(obj, what, size):
    """Position or normal of `obj` at each of its own texels: (size, size, 3) and a mask."""
    img = bpy.data.images.new("self_" + what, size, size, alpha=True, float_buffer=True)
    img.colorspace_settings.name = "Non-Color"
    img.generated_color = (0, 0, 0, 0)
    mat = bpy.data.materials.new("self_" + what)
    mat.use_nodes = True
    nt = mat.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    geo = nt.nodes.new("ShaderNodeNewGeometry")
    em = nt.nodes.new("ShaderNodeEmission")
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    # Into 0..1, so nothing is clipped on the way.
    mad = nt.nodes.new("ShaderNodeVectorMath")
    mad.operation = "MULTIPLY_ADD"
    k = 0.5 if what == "normal" else 0.1
    mad.inputs[1].default_value = (k, k, k)
    mad.inputs[2].default_value = (0.5, 0.5, 0.5)
    nt.links.new(geo.outputs["Normal" if what == "normal" else "Position"], mad.inputs[0])
    nt.links.new(mad.outputs[0], em.inputs["Color"])
    nt.links.new(em.outputs[0], out.inputs["Surface"])
    node = nt.nodes.new("ShaderNodeTexImage")
    node.image = img
    nt.nodes.active = node
    old = list(obj.data.materials)
    obj.data.materials.clear()
    obj.data.materials.append(mat)
    C.only(obj)
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 1
    bpy.ops.object.bake(type="EMIT", use_selected_to_active=False, margin=0, use_clear=True)
    a = np.array(img.pixels[:], np.float32).reshape(size, size, 4)
    obj.data.materials.clear()
    for m in old:
        obj.data.materials.append(m)
    return (a[..., :3] - 0.5) / k, a[..., 3] > 0.5


# --- The back, from its picture ---------------------------------------------------------
pos, covered = bake_self(body, "position", WORK)
nrm, _ = bake_self(body, "normal", WORK)
pic = C.load_rgb(os.path.join(GEN, "troll_back.png"))  # row 0 is the bottom
ink = pic.min(axis=2) < 0.86
ys, xs = np.where(ink)
# The figure in the picture, hand tip to hand tip and sole to crown, is the mesh's.
px0, px1, py0, py1 = xs.min(), xs.max(), ys.min(), ys.max()
mx0, mx1 = bv[:, 0].min(), bv[:, 0].max()
# Seen from behind, the figure's left (+X) is on the left of the picture.
u = px0 + (mx1 - pos[..., 0]) / (mx1 - mx0) * (px1 - px0)
w = py0 + pos[..., 2] / H * (py1 - py0)
ui = np.clip(np.round(u).astype(int), 0, pic.shape[1] - 1)
wi = np.clip(np.round(w).astype(int), 0, pic.shape[0] - 1)
back = pic[wi, ui]
# Where the picture is paper (the outline is a little off here and there), keep the bake.
paper = back.min(axis=2) > 0.9
facing = nrm[..., 1]
k = np.clip((facing - 0.18) / 0.4, 0, 1)
k = k * k * (3 - 2 * k)
k[paper | ~covered | (px[..., 3] < 0.5)] = 0.0
# Not the soles, and not up between the legs under the cloth.
k[pos[..., 2] < 0.012 * H] = 0.0
band = k > 0.3
base = px[..., :3]
if band.sum() > 500:
    gain = base[band].mean(axis=0) / np.maximum(back[band].mean(axis=0), 1e-3)
    gain = np.clip(gain, 0.6, 1.6)
    print("back picture gain", [round(float(g), 2) for g in gain], "on %.0f %% of the texels" % (100 * (k > 0.5).mean()))
    back = np.clip(back * gain, 0, 1)
px[..., :3] = base * (1 - k[..., None]) + back * k[..., None]

atlas = np.zeros((WORK, WORK, 3), np.float32)
C.paste(atlas, C.dilate(px, 48), (0, 0, 1, 1), gain=1.06, sat=1.12, contrast=1.08, sharpen=0.35)
img = C.save_atlas(atlas, os.path.join(GEN, "troll_atlas.png"), FINAL)
mat = C.atlas_material("troll", img)
body.data.materials.clear()
body.data.materials.append(mat)


def span(mask, axis):
    if not mask.any():
        return 0.0
    return float(bv[mask, axis].min() + bv[mask, axis].max()) / 2


# --- Joints, fitted to the mesh --------------------------------------------------------
Z = {k_: f * H for k_, f in ZF.items()}
X = {k_: f * H for k_, f in XF.items()}
J = {}
for name in ("hips", "spine", "chest", "neck", "head"):
    m = (np.abs(bv[:, 2] - Z[name]) < 0.025 * H) & (np.abs(bv[:, 0]) < 0.09 * H)
    J[name] = Vector((0.0, span(m, 1), Z[name]))
# The beard and the nose pull the middle of the head forward: the skull is over the neck.
J["head"].y = J["neck"].y = (J["chest"].y + J["neck"].y) / 2
J["head_end"] = Vector((0.0, J["head"].y, H))
tip_x = float(np.abs(bv[:, 0]).max())
m = np.abs(bv[:, 0]) > X["wrist"]
arm_y, arm_z = float(np.median(bv[m, 1])), span(m, 2)
m = (np.abs(bv[:, 0] - X["elbow"]) < 0.03 * H) & (bv[:, 2] > Z["chest"])
arm_z = (arm_z + span(m, 2)) / 2
m = (np.abs(bv[:, 0] - X["shoulder"]) < 0.03 * H) & (bv[:, 2] > arm_z - 0.08 * H)
J["shoulder"] = Vector((X["shoulder"], (span(m, 1) + arm_y) / 2, arm_z))
J["elbow"] = Vector((X["elbow"], arm_y, arm_z))
J["wrist"] = Vector((X["wrist"], arm_y, arm_z))
J["hand_end"] = Vector((tip_x, arm_y, arm_z))
for name in ("hip", "knee", "ankle"):
    m = (np.abs(bv[:, 2] - Z[name]) < 0.02 * H) & (bv[:, 0] > 0.012 * H) & (bv[:, 0] < 0.3 * H)
    J[name] = Vector((span(m, 0), span(m, 1), Z[name]))
J["hip"].x = min(J["hip"].x, J["knee"].x + 0.02 * H)
# The legs' joints one above the other, seen from the side (the cloth misleads at the hip).
J["hip"].y = J["knee"].y = (J["knee"].y + J["ankle"].y) / 2 + 0.01 * H
J["ankle"].y = J["knee"].y + 0.012 * H
m = (bv[:, 2] < 0.035 * H) & (bv[:, 0] > 0.012 * H)
J["toe"] = Vector((J["ankle"].x, float(bv[m, 1].min()) if m.any() else J["ankle"].y - 0.1 * H, 0.0))
print("joints", {k_: tuple(round(c, 3) for c in p) for k_, p in J.items()})


def side(p, s):
    return Vector((s * p.x, p.y, p.z))


# --- Skeleton ---------------------------------------------------------------------------------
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


bone("root", (0, 0, 0), (0, 0, 0.12 * H))
bone("hips", J["hips"], J["spine"], "root")
bone("spine", J["spine"], J["chest"], "hips", True)
bone("chest", J["chest"], J["neck"], "spine", True)
bone("neck", J["neck"], J["head"], "chest", True)
bone("head", J["head"], J["head_end"], "neck", True)
for s, tag in ((1, "L"), (-1, "R")):
    bone("upper_arm." + tag, side(J["shoulder"], s), side(J["elbow"], s), "chest")
    bone("forearm." + tag, side(J["elbow"], s), side(J["wrist"], s), "upper_arm." + tag, True)
    bone("hand." + tag, side(J["wrist"], s), side(J["hand_end"], s), "forearm." + tag, True)
    bone("thigh." + tag, side(J["hip"], s), side(J["knee"], s), "hips")
    bone("shin." + tag, side(J["knee"], s), side(J["ankle"], s), "thigh." + tag, True)
    bone("foot." + tag, side(J["ankle"], s), side(J["toe"], s), "shin." + tag, True)
BODY_BONES = [b.name for b in eb if b.name != "root"]
bpy.ops.object.mode_set(mode="OBJECT")

# --- Skin weights -----------------------------------------------------------------------------
names = BODY_BONES
bones = rig.data.bones
heads = np.array([bones[n].head_local[:] for n in names])
tails = np.array([bones[n].tail_local[:] for n in names])
vside = np.sign(bv[:, 0:1])
bside = np.array([1.0 if n.endswith(".L") else (-1.0 if n.endswith(".R") else 0.0) for n in names])[None]
is_arm = np.array([n.split(".")[0] in ("upper_arm", "forearm", "hand") for n in names])[None]
is_leg = np.array([n.split(".")[0] in ("thigh", "shin", "foot") for n in names])[None]
is_head = np.array([n in ("head", "neck") for n in names])[None]
inner = np.abs(bv[:, 0:1]) < X["shoulder"] * 0.8
outer = np.abs(bv[:, 0:1]) > X["shoulder"] * 1.35
vz = bv[:, 2:3]


def keep_apart(dist):
    dist = np.where((bside != 0) & (vside != bside) & (np.abs(bv[:, 0:1]) > 0.012 * H), dist * 5.0, dist)
    dist = np.where(is_arm & inner, dist * 4.0, dist)
    dist = np.where(~is_arm & outer & (vz > Z["spine"]), dist * 4.0, dist)
    dist = np.where(is_leg & (vz > Z["spine"]), dist * 4.0, dist)
    dist = np.where(is_head & (vz < Z["chest"]), dist * 3.0, dist)
    # The head is big and round: all of it above the chin follows the skull.
    dist = np.where(~is_head & (vz > Z["head"] + 0.03 * H) & (np.abs(bv[:, 0:1]) < 0.16 * H), dist * 3.0, dist)
    return dist


edges = np.array([e.vertices[:] for e in body.data.edges])
weights = C.distance_weights(bv, names, heads, tails, keep_apart, smooth_edges=edges, rounds=4)
C.assign_weights(body, names, weights)
body.name = "troll"
body.data.name = "troll"
C.only(body)
bpy.ops.object.shade_smooth()
body.parent = rig
body.modifiers.new("rig", "ARMATURE").object = rig

# --- The small troll: fewer triangles, a big head, big hands and feet ---------------------------
small = body.copy()
small.data = body.data.copy()
small.name = "troll_small"
small.data.name = "troll_small"
scene.collection.objects.link(small)
C.only(small)
for m_ in list(small.modifiers):
    small.modifiers.remove(m_)
dec = small.modifiers.new("decimate", "DECIMATE")
dec.ratio = SMALL_TRIS / C.tris(small)
dec.use_collapse_triangulate = True
bpy.ops.object.modifier_apply(modifier=dec.name)
sv = C.co(small)
grow = np.zeros((len(sv), 3))
gi = {g.index: g.name for g in small.vertex_groups}
pivots = {"head": J["neck"], "neck": J["neck"], "hand.L": side(J["wrist"], 1), "hand.R": side(J["wrist"], -1),
          "foot.L": Vector((J["ankle"].x, J["ankle"].y, 0.0)), "foot.R": Vector((-J["ankle"].x, J["ankle"].y, 0.0))}
for i, vert in enumerate(small.data.vertices):
    for g in vert.groups:
        name = gi[g.group]
        if name in SMALL:
            grow[i] += g.weight * (SMALL[name] - 1.0) * (sv[i] - np.array(pivots[name]))
C.set_co(small, sv + grow)
small.parent = rig
small.modifiers.new("rig", "ARMATURE").object = rig
print("small", C.tris(small), "tris")
for o in list(scene.objects):
    if o not in (body, small, rig):
        bpy.data.objects.remove(o, do_unlink=True)

# --- Animations -------------------------------------------------------------------------------
pb = rig.pose.bones
apply = C.make_apply(rig, ())
exec(compile(open(os.path.join(HERE, "enemy_anim.py"), encoding="utf-8").read(), "enemy_anim.py", "exec"))
exec(compile(open(os.path.join(HERE, "troll_anim.py"), encoding="utf-8").read(), "troll_anim.py", "exec"))
ANIMATIONS = ANIMS["troll"]
C.bake_actions(rig, ANIMATIONS, apply)
C.report_poses(body, ANIMATIONS, apply)
if EXPORT:
    bpy.ops.object.select_all(action="DESELECT")
    for o in (rig, body, small):
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=DST, export_format="GLB", use_selection=True, export_yup=True,
                              export_animations=True, export_animation_mode="NLA_TRACKS",
                              export_force_sampling=True, export_def_bones=True, export_optimize_animation_size=True,
                              export_apply=False, export_skins=True, export_image_format="WEBP",
                              export_image_quality=92, export_tangents=False, export_morph=False)
    print("wrote %s: %d + %d tris, %d bones, %d bytes, animations %s" % (
        DST, C.tris(body), C.tris(small), len(rig.data.bones), os.path.getsize(DST), ", ".join(ANIMATIONS)))

# --- Turnaround ---------------------------------------------------------------------------------
TURNAROUND = os.environ.get("TURNAROUND", "")
if TURNAROUND:
    # TURNAROUND=out.png [TURN_ANIM=name TURN_FRAME=n TURN_SIZE=px]: one of the two figures from six sides.
    who = small if SHEET_SMALL else body
    (body if SHEET_SMALL else small).hide_render = True
    size = int(os.environ.get("TURN_SIZE", "512"))
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x = scene.render.resolution_y = size
    scene.view_settings.view_transform = "Standard"
    world = bpy.data.worlds.new("w")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.8, 0.82, 0.86, 1)
    world.node_tree.nodes["Background"].inputs[1].default_value = 1.0
    scene.world = world
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = H * 1.45
    scene.collection.objects.link(cam)
    scene.camera = cam
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 1.6
    scene.collection.objects.link(sun)
    for t in rig.animation_data.nla_tracks:
        t.mute = True
    if os.environ.get("TURN_ANIM"):
        rig.animation_data.action = bpy.data.actions[os.environ["TURN_ANIM"]]
        scene.frame_set(int(os.environ.get("TURN_FRAME", "1")))
    shots = []
    for i, (angle, pitch) in enumerate(((0, 0), (45, 0), (90, 0), (135, 0), (180, 0), (180, 30))):
        a_, p_ = math.radians(angle), math.radians(pitch)
        d = Vector((math.sin(a_) * math.cos(p_), -math.cos(a_) * math.cos(p_), math.sin(p_)))
        cam.location = Vector((0, 0.1, H * 0.5)) + d * 12
        cam.rotation_euler = (math.radians(90) - p_, 0, a_)
        sun.rotation_euler = (math.radians(55) - p_, 0, a_ + math.radians(25))
        scene.render.filepath = TURNAROUND.replace(".png", "_%d.png" % i)
        bpy.ops.render.render(write_still=True)
        im = bpy.data.images.load(scene.render.filepath)
        shots.append(np.array(im.pixels[:], np.float32).reshape(size, size, 4))
        bpy.data.images.remove(im)
        os.remove(scene.render.filepath)
    strip = np.concatenate(shots, axis=1)
    out = bpy.data.images.new("turn", strip.shape[1], strip.shape[0])
    out.pixels.foreach_set(strip.ravel())
    out.filepath_raw = TURNAROUND
    out.file_format = "PNG"
    out.save()
    rig.animation_data.action = None
    for o in (cam, sun):
        bpy.data.objects.remove(o, do_unlink=True)
    body.hide_render = small.hide_render = False
    print("turnaround", TURNAROUND)

# --- Pose sheet ---------------------------------------------------------------------------------
if SHEET:
    (body if SHEET_SMALL else small).hide_render = True
    exec(compile(open(os.path.join(HERE, "enemy_sheet.py"), encoding="utf-8").read(), "enemy_sheet.py", "exec"))
    TURN = float(os.environ.get("SHEET_TURN", "20"))
    render_sheet(scene, rig, body, ANIMATIONS, WHAT or list(ANIMATIONS), SHEET, H * float(os.environ.get("SHEET_ZOOM", "1")), FPS,
                 per_row=int(os.environ.get("SHEET_COLS", "6")), front=SHEET_FRONT,
                 size=int(os.environ.get("SHEET_SIZE", "300")))
