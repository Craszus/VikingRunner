"""Turns an AI-made character GLB (ComfyUI) into a game model.

Run:  blender -b --python tools/blender/prep_character.py -- in.glb out.glb [height] [tris]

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
from mathutils import Vector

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
reach = (hi.x - lo.x) / 2  # finger tips
J = {
    "hips": (0, 0, 0.53), "spine": (0, 0, 0.62), "chest": (0, 0, 0.74), "neck": (0, 0, 0.84),
    "head": (0, 0, 0.88), "head_end": (0, 0, 1.0),
    "shoulder": (0.09, 0, 0.81), "elbow": (0.29, 0, 0.81), "wrist": (0.47, 0, 0.81), "hand_end": (0.55, 0, 0.81),
    "hip": (0.06, 0, 0.52), "knee": (0.07, 0, 0.29), "ankle": (0.07, 0, 0.05), "toe": (0.07, -0.08, 0.0),
}


def at(name, side=1):
    x, y, z = J[name]
    # Arms reach the mesh's real span; the rest scales with height.
    if name in ("elbow", "wrist", "hand_end", "shoulder"):
        x = x / 0.55 * reach
    else:
        x = x * H
    return Vector((side * x, y * H, z * H))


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
    bone("upper_arm." + tag, at("shoulder", side), at("elbow", side), "chest")
    bone("forearm." + tag, at("elbow", side), at("wrist", side), "upper_arm." + tag, True)
    bone("hand." + tag, at("wrist", side), at("hand_end", side), "forearm." + tag, True)
    bone("thigh." + tag, at("hip", side), at("knee", side), "hips")
    bone("shin." + tag, at("knee", side), at("ankle", side), "thigh." + tag, True)
    bone("foot." + tag, at("ankle", side), at("toe", side), "shin." + tag, True)
bpy.ops.object.mode_set(mode="OBJECT")

bpy.ops.object.select_all(action="DESELECT")
body.select_set(True)
rig.select_set(True)
bpy.context.view_layer.objects.active = rig
bpy.ops.object.parent_set(type="ARMATURE_AUTO")

# --- Actions ------------------------------------------------------------------
FPS = 30
bpy.context.scene.render.fps = FPS
pb = rig.pose.bones
for p in pb:
    p.rotation_mode = "XYZ"


def key(frame, poses):
    for name, rot in poses.items():
        p = pb[name]
        p.rotation_euler = [math.radians(a) for a in rot]
        p.keyframe_insert("rotation_euler", frame=frame)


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
ARMS = {"upper_arm.L": (0, 0, -70), "upper_arm.R": (0, 0, 70)}


def stride(s):
    # s = +1 left leg forward, -1 right leg forward
    return {
        **ARMS,
        "thigh.L": (-40 * s, 0, 0), "thigh.R": (40 * s, 0, 0),
        "shin.L": (20 + 35 * max(-s, 0), 0, 0), "shin.R": (20 + 35 * max(s, 0), 0, 0),
        "upper_arm.L": (45 * s, 0, -70), "upper_arm.R": (-45 * s, 0, 70),
        "forearm.L": (0, 0, -30), "forearm.R": (0, 0, 30),
        "spine": (8, 0, 0), "chest": (0, 10 * s, 0),
    }


action("run", [(1, stride(1)), (11, stride(-1)), (21, stride(1))])
action("idle", [(1, {**ARMS, "chest": (0, 0, 0)}), (31, {**ARMS, "chest": (4, 0, 0), "head": (-3, 0, 0)}),
                (61, {**ARMS, "chest": (0, 0, 0)})])
action("jump", [(1, {**ARMS, "thigh.L": (-60, 0, 0), "shin.L": (90, 0, 0), "thigh.R": (-20, 0, 0),
                     "shin.R": (40, 0, 0), "upper_arm.L": (0, 0, -20), "upper_arm.R": (0, 0, 20)}),
                (16, {**ARMS, "thigh.L": (-30, 0, 0), "shin.L": (40, 0, 0), "thigh.R": (-10, 0, 0),
                      "shin.R": (20, 0, 0)})])
action("slide", [(1, {**ARMS, "hips": (-60, 0, 0), "thigh.L": (-30, 0, 0), "thigh.R": (-30, 0, 0),
                      "shin.L": (20, 0, 0), "shin.R": (60, 0, 0), "chest": (-10, 0, 0),
                      "upper_arm.L": (-40, 0, -50), "upper_arm.R": (-40, 0, 50)}),
                 (11, {**ARMS, "hips": (-62, 0, 0), "thigh.L": (-28, 0, 0), "thigh.R": (-28, 0, 0),
                       "shin.L": (22, 0, 0), "shin.R": (62, 0, 0), "chest": (-12, 0, 0),
                       "upper_arm.L": (-40, 0, -50), "upper_arm.R": (-40, 0, 50)})])

bpy.ops.object.select_all(action="SELECT")
bpy.ops.export_scene.gltf(filepath=DST, export_format="GLB", use_selection=True, export_yup=True,
                          export_animations=True, export_animation_mode="NLA_TRACKS",
                          export_apply=False, export_skins=True)
print("wrote %s (%d tris, %.2f m)" % (DST, faces, H))
