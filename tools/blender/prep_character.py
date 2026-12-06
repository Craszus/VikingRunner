"""Turns an AI-made character GLB (ComfyUI) into a game model.

Run:  blender -b --python tools/blender/prep_character.py -- in.glb out.glb [height] [tris] [poses.png] [viking|troll]

- joins the meshes, stands the figure on the floor at the origin, scaled to
  `height` metres (default 1.8), facing -Y (Godot +Z, towards the camera)
- decimates to about `tris` triangles (default 7000), keeping the texture UVs
- rigs it with a simple humanoid armature fitted to the T-pose by the mesh's
  proportions, weighted automatically
- keys four actions: run, jump, slide, idle (exported as glTF animations)
"""
import math
import sys

import bpy
from mathutils import Euler, Vector

argv = sys.argv[sys.argv.index("--") + 1:]
SRC, DST = argv[0], argv[1]
HEIGHT = float(argv[2]) if len(argv) > 2 else 1.8
TRIS = int(argv[3]) if len(argv) > 3 else 7000

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SRC)
meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
bpy.ops.object.select_all(action="DESELECT")
for o in meshes:
    o.select_set(True)
bpy.context.view_layer.objects.active = meshes[0]
if len(meshes) > 1:
    bpy.ops.object.join()
body = bpy.context.active_object
bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
for o in list(bpy.context.scene.objects):
    if o != body:
        bpy.data.objects.remove(o, do_unlink=True)


def bounds(obj):
    vs = [obj.matrix_world @ v.co for v in obj.data.vertices]
    lo = Vector((min(v.x for v in vs), min(v.y for v in vs), min(v.z for v in vs)))
    hi = Vector((max(v.x for v in vs), max(v.y for v in vs), max(v.z for v in vs)))
    return lo, hi


# The widest axis on the floor is the arms (T-pose): make it X.
lo, hi = bounds(body)
size = hi - lo
if size.y > size.x:
    body.rotation_euler.z = math.pi / 2
    bpy.ops.object.transform_apply(rotation=True)
lo, hi = bounds(body)
scale = HEIGHT / (hi.z - lo.z)
body.scale = (scale, scale, scale)
bpy.ops.object.transform_apply(scale=True)
lo, hi = bounds(body)
body.location -= Vector(((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, lo.z))
bpy.ops.object.transform_apply(location=True)

# Fewer triangles.
faces = sum(len(p.vertices) - 2 for p in body.data.polygons)
if faces > TRIS:
    mod = body.modifiers.new("decimate", "DECIMATE")
    mod.ratio = TRIS / faces
    mod.use_collapse_triangulate = True
    bpy.ops.object.modifier_apply(modifier=mod.name)
faces = sum(len(p.vertices) - 2 for p in body.data.polygons)
for p in body.data.polygons:
    p.use_smooth = True
# Phone-sized textures; metal/roughness maps are not used by the toon look.
for img in bpy.data.images:
    if img.size[0] > 1024:
        img.scale(1024, 1024)
for m in body.data.materials:
    if m and m.use_nodes:
        bsdf = m.node_tree.nodes.get("Principled BSDF")
        if bsdf:
            for name in ("Metallic", "Roughness", "Normal"):
                for link in list(bsdf.inputs[name].links):
                    m.node_tree.links.remove(link)
            bsdf.inputs["Metallic"].default_value = 0.0
            bsdf.inputs["Roughness"].default_value = 1.0

# Which way does it face? The nose and toes stick out on the front: compare
# how much of the mesh lies on each side in the upper body.
lo, hi = bounds(body)
H = hi.z - lo.z
front = [v.co.y for v in body.data.vertices if v.co.z > 0.8 * H]
if front and (sum(front) / len(front)) > 0.0:
    body.rotation_euler.z = math.pi
    bpy.ops.object.transform_apply(rotation=True)
lo, hi = bounds(body)

# --- Armature fitted to the proportions of a T-posed figure -------------------
PROFILE = argv[5] if len(argv) > 5 else "viking"
# Joint heights as fractions of the height; a troll is hunched, with short legs.
J = {
    "hips": (0, 0, 0.53), "spine": (0, 0, 0.62), "chest": (0, 0, 0.74), "neck": (0, 0, 0.84),
    "head": (0, 0, 0.88), "head_end": (0, 0, 1.0), "shoulder": (0.09, 0, 0.81),
    "hip": (0.06, 0, 0.52), "knee": (0.07, 0, 0.29), "ankle": (0.07, 0, 0.05), "toe": (0.07, -0.08, 0.0),
}
if PROFILE == "troll":
    J.update({
        "hips": (0, 0, 0.42), "spine": (0, 0, 0.52), "chest": (0, 0, 0.64), "neck": (0, 0, 0.76),
        "head": (0, 0, 0.8), "shoulder": (0.17, 0, 0.74),
        "hip": (0.1, 0, 0.41), "knee": (0.11, 0, 0.22), "ankle": (0.11, 0, 0.04), "toe": (0.11, -0.1, 0.0),
    })


def at(name, side=1):
    x, y, z = J[name]
    return Vector((side * x * H, y * H, z * H))


# The arms run from the shoulder to the furthest finger tip (T- or A-pose).
tip = max((v.co for v in body.data.vertices if v.co.x > 0), key=lambda c: c.x)
shoulder = at("shoulder")
ARM_ANGLE = math.degrees(math.atan2(shoulder.z - tip.z, tip.x - shoulder.x))
LOWER = 72 - ARM_ANGLE  # to bring the arms down by the sides


def arm(name, side):
    t = {"shoulder": 0.0, "elbow": 0.42, "wrist": 0.8, "hand_end": 1.0}[name]
    v = shoulder.lerp(Vector((tip.x, 0, tip.z)), t)
    return Vector((side * v.x, v.y, v.z))


bpy.ops.object.armature_add(location=(0, 0, 0))
rig = bpy.context.active_object
rig.name = "rig"
bpy.ops.object.mode_set(mode="EDIT")
eb = rig.data.edit_bones
eb.remove(eb[0])


def bone(name, a, b, parent=None, connect=False):
    e = eb.new(name)
    e.head, e.tail = a, b
    if parent:
        e.parent = eb[parent]
        e.use_connect = connect
    return e


bone("hips", at("hips"), at("spine"))
bone("spine", at("spine"), at("chest"), "hips", True)
bone("chest", at("chest"), at("neck"), "spine", True)
bone("neck", at("neck"), at("head"), "chest", True)
bone("head", at("head"), at("head_end"), "neck", True)
for side, tag in ((1, "L"), (-1, "R")):
    bone("upper_arm." + tag, arm("shoulder", side), arm("elbow", side), "chest")
    bone("forearm." + tag, arm("elbow", side), arm("wrist", side), "upper_arm." + tag, True)
    bone("hand." + tag, arm("wrist", side), arm("hand_end", side), "forearm." + tag, True)
    bone("thigh." + tag, at("hip", side), at("knee", side), "hips")
    bone("shin." + tag, at("knee", side), at("ankle", side), "thigh." + tag, True)
    bone("foot." + tag, at("ankle", side), at("toe", side), "shin." + tag, True)
bpy.ops.object.mode_set(mode="OBJECT")

# AI meshes are full of holes and loose shells, where Blender's bone heat
# fails. Weight by distance instead: each vertex follows its nearest bones,
# 1/d^4 over the two nearest, so limbs stay with their own bones.
import numpy as np

verts = np.array([v.co[:] for v in body.data.vertices])
names = [b.name for b in rig.data.bones]
heads = np.array([b.head_local[:] for b in rig.data.bones])
tails = np.array([b.tail_local[:] for b in rig.data.bones])
seg = tails - heads
t = np.clip(np.einsum("vbk,bk->vb", verts[:, None, :] - heads[None], seg) / np.einsum("bk,bk->b", seg, seg), 0, 1)
nearest = heads[None] + t[..., None] * seg[None]
dist = np.linalg.norm(verts[:, None, :] - nearest, axis=2) + 1e-4
# A vertex on the far side of the body must not follow the other arm or leg.
side = np.sign(verts[:, 0:1])
bone_side = np.array([1.0 if n.endswith(".L") else (-1.0 if n.endswith(".R") else 0.0) for n in names])[None]
dist = np.where((bone_side != 0) & (side != bone_side) & (np.abs(verts[:, 0:1]) > 0.03 * H), dist * 4.0, dist)
order = np.argsort(dist, axis=1)[:, :2]
groups = {n: body.vertex_groups.new(name=n) for n in names}
for i in range(len(verts)):
    a_, b_ = order[i]
    wa, wb = dist[i, a_] ** -4, dist[i, b_] ** -4
    total = wa + wb
    groups[names[a_]].add([i], float(wa / total), "REPLACE")
    groups[names[b_]].add([i], float(wb / total), "REPLACE")
body.parent = rig
arm_mod = body.modifiers.new("rig", "ARMATURE")
arm_mod.object = rig

# --- Actions ------------------------------------------------------------------
FPS = 30
bpy.context.scene.render.fps = FPS
pb = rig.pose.bones
for p in pb:
    p.rotation_mode = "QUATERNION"


def key(frame, poses):
    """Angles in degrees about the rig's own axes (X: the figure's left,
    -Y: forward, Z: up), Y applied first, then X, then Z; turned into each
    bone's local frame. -X on a leg swings it forward, +X bends a shin back,
    +Y lowers the left arm, -Y the right one, +X leans the spine forward."""
    for name, rot in poses.items():
        if name == "drop":
            continue
        p = pb[name]
        rest3 = p.bone.matrix_local.to_3x3()
        world = Euler([math.radians(a) for a in rot], "YXZ").to_matrix()
        local = rest3.inverted() @ world @ rest3
        p.rotation_quaternion = local.to_quaternion()
        p.keyframe_insert("rotation_quaternion", frame=frame)
    # The hips can also drop (slide): "drop" is metres down.
    hips = pb["hips"]
    hips.location = (0.0, -poses.get("drop", (0.0,))[0], 0.0)
    hips.keyframe_insert("location", frame=frame)


def rest():
    return {p.name: (0, 0, 0) for p in pb}


def action(name, frames):
    rig.animation_data_create()
    act = bpy.data.actions.new(name)
    rig.animation_data.action = act
    for f, poses in frames:
        pose = rest()
        pose.update(poses)
        key(f, pose)
    track = rig.animation_data.nla_tracks.new()
    track.name = name
    track.strips.new(name, 1, act)
    rig.animation_data.action = None


# Arms down from the T-pose first (about the forward axis).
ARMS = {"upper_arm.L": (0, LOWER, 0), "upper_arm.R": (0, -LOWER, 0)}


def stride(s):
    # s = +1 left leg forward, -1 right leg forward
    return {
        **ARMS,
        "thigh.L": (-40 * s, 0, 0), "thigh.R": (40 * s, 0, 0),
        "shin.L": (20 + 35 * max(-s, 0), 0, 0), "shin.R": (20 + 35 * max(s, 0), 0, 0),
        "upper_arm.L": (45 * s, LOWER, 0), "upper_arm.R": (-45 * s, -LOWER, 0),
        "forearm.L": (0, 0, -40), "forearm.R": (0, 0, 40),
        "spine": (8, 0, 0), "chest": (0, 10 * s, 0),
    }


action("run", [(1, stride(1)), (11, stride(-1)), (21, stride(1))])
action("idle", [(1, {**ARMS, "chest": (0, 0, 0)}), (31, {**ARMS, "chest": (4, 0, 0), "head": (-3, 0, 0)}),
                (61, {**ARMS, "chest": (0, 0, 0)})])
action("jump", [(1, {**ARMS, "thigh.L": (-60, 0, 0), "shin.L": (90, 0, 0), "thigh.R": (-20, 0, 0),
                     "shin.R": (40, 0, 0), "upper_arm.L": (0, LOWER - 27, 0), "upper_arm.R": (0, -LOWER + 27, 0)}),
                (16, {**ARMS, "thigh.L": (-30, 0, 0), "shin.L": (40, 0, 0), "thigh.R": (-10, 0, 0),
                      "shin.R": (20, 0, 0)})])
action("slide", [(1, {**ARMS, "drop": (0.3 * H,), "hips": (-60, 0, 0), "thigh.L": (-5, 0, 0), "thigh.R": (-5, 0, 0),
                      "shin.L": (20, 0, 0), "shin.R": (60, 0, 0), "chest": (-10, 0, 0),
                      "upper_arm.L": (-40, LOWER - 22, 0), "upper_arm.R": (-40, -LOWER + 22, 0)}),
                 (11, {**ARMS, "drop": (0.3 * H,), "hips": (-62, 0, 0), "thigh.L": (-3, 0, 0), "thigh.R": (-3, 0, 0),
                       "shin.L": (22, 0, 0), "shin.R": (62, 0, 0), "chest": (-12, 0, 0),
                       "upper_arm.L": (-40, LOWER - 22, 0), "upper_arm.R": (-40, -LOWER + 22, 0)})])

bpy.ops.object.select_all(action="SELECT")
bpy.ops.export_scene.gltf(filepath=DST, export_format="GLB", use_selection=True, export_yup=True,
                          export_animations=True, export_animation_mode="NLA_TRACKS",
                          export_apply=False, export_skins=True)
print("wrote %s (%d tris, %.2f m)" % (DST, faces, H))

# Optional: a sheet of the poses seen from the side and from behind, to check.
if len(argv) > 4:
    import numpy as np
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x = scene.render.resolution_y = 384
    world = bpy.data.worlds.new("w")
    world.color = (0.75, 0.75, 0.78)
    scene.world = world
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 3.0
    sun.rotation_euler = (math.radians(50), 0, math.radians(30))
    scene.collection.objects.link(sun)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = H * 1.3
    scene.collection.objects.link(cam)
    scene.camera = cam
    shots = []
    for name, frame in (("idle", 1), ("run", 1), ("run", 11), ("jump", 1), ("slide", 1)):
        rig.animation_data.action = bpy.data.actions[name]
        scene.frame_set(frame)
        for view, (loc, rot) in enumerate(((Vector((H * 4, 0, H * 0.5)), (math.radians(90), 0, math.radians(90))),
                                           (Vector((0, H * 4, H * 0.5)), (math.radians(90), 0, math.radians(180))))):
            cam.location = loc
            cam.rotation_euler = rot
            path = argv[4].replace(".png", "_%s%d_%d.png" % (name, frame, view))
            scene.render.filepath = path
            bpy.ops.render.render(write_still=True)
            shots.append(path)
    imgs = [bpy.data.images.load(p) for p in shots]
    w, h = imgs[0].size
    sheet = np.zeros((h * 2, w * len(imgs) // 2, 4), np.float32)
    for i, im in enumerate(imgs):
        px = np.array(im.pixels[:], np.float32).reshape(h, w, 4)
        col, row = i // 2, 1 - i % 2
        sheet[row * h:(row + 1) * h, col * w:(col + 1) * w] = px
    out = bpy.data.images.new("sheet", sheet.shape[1], sheet.shape[0])
    out.pixels.foreach_set(sheet.ravel())
    out.filepath_raw = argv[4]
    out.file_format = "PNG"
    out.save()
    print("sheet", argv[4])
