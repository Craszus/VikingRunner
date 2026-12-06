"""Renders a GLB from six sides under even light (front, 3/4, side, 3/4 back, back, top-back).

Run:  blender -b --python tools/blender/turnaround.py -- model.glb out.png [size] [anim frame]
"""
import math
import sys

import bpy
import numpy as np
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:]
SRC, DST = argv[0], argv[1]
SIZE = int(argv[2]) if len(argv) > 2 else 512

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SRC)
if len(argv) > 4:
    for o in bpy.context.scene.objects:
        if o.type == "ARMATURE":
            o.animation_data.action = bpy.data.actions[argv[3]]
            for t in o.animation_data.nla_tracks:
                t.mute = True
    bpy.context.scene.frame_set(int(argv[4]))
dg = bpy.context.evaluated_depsgraph_get()
pts = []
for o in bpy.context.scene.objects:
    if o.type == "MESH":
        e = o.evaluated_get(dg)
        pts += [e.matrix_world @ v.co for v in e.data.vertices]
lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
centre = (lo + hi) / 2
radius = max(hi - lo) * 0.55
print("bounds", [round(v, 3) for v in lo], [round(v, 3) for v in hi],
      "tris", sum(len(p.vertices) - 2 for o in bpy.context.scene.objects if o.type == "MESH" for p in o.data.polygons))

scene = bpy.context.scene
scene.render.engine = "BLENDER_EEVEE"
scene.render.resolution_x = scene.render.resolution_y = SIZE
scene.view_settings.view_transform = "Standard"
world = bpy.data.worlds.new("w")
world.use_nodes = True
world.node_tree.nodes["Background"].inputs[0].default_value = (0.9, 0.9, 0.92, 1)
world.node_tree.nodes["Background"].inputs[1].default_value = 0.9
scene.world = world
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
cam.data.type = "ORTHO"
cam.data.ortho_scale = radius * 2
scene.collection.objects.link(cam)
scene.camera = cam
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
sun.data.energy = 1.5
scene.collection.objects.link(sun)

shots = []
for i, (angle, pitch) in enumerate(((0, 0), (45, 0), (90, 0), (135, 0), (180, 0), (180, 35))):
    a, p = math.radians(angle), math.radians(pitch)
    d = Vector((math.sin(a) * math.cos(p), -math.cos(a) * math.cos(p), math.sin(p)))
    cam.location = centre + d * radius * 4
    cam.rotation_euler = (math.radians(90) - p, 0, a)
    sun.rotation_euler = (math.radians(55) - p, 0, a + math.radians(25))
    path = DST.replace(".png", "_%d.png" % i)
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    shots.append(path)
imgs = [bpy.data.images.load(p) for p in shots]
sheet = np.zeros((SIZE, SIZE * len(imgs), 4), np.float32)
for i, im in enumerate(imgs):
    sheet[:, i * SIZE:(i + 1) * SIZE] = np.array(im.pixels[:], np.float32).reshape(SIZE, SIZE, 4)
out = bpy.data.images.new("sheet", SIZE * len(imgs), SIZE)
out.pixels.foreach_set(sheet.ravel())
out.filepath_raw = DST
out.file_format = "PNG"
out.save()
import os
for p in shots:
    os.remove(p)
print("wrote", DST)
