"""Renders a GLB from the front, the side and three-quarter view, side by side.

Run:  blender -b --python tools/blender/preview.py -- model.glb out.png
"""
import math
import sys

import bpy
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:]
SRC, DST = argv[0], argv[1]

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SRC)
meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
pts = [o.matrix_world @ Vector(c) for o in meshes for c in o.bound_box]
lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
centre = (lo + hi) / 2
radius = max(hi - lo) * 0.6

scene = bpy.context.scene
scene.render.engine = "BLENDER_EEVEE"
scene.render.resolution_x = 512
scene.render.resolution_y = 512
scene.render.film_transparent = False
world = bpy.data.worlds.new("w")
world.color = (0.8, 0.8, 0.82)
scene.world = world
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
sun.data.energy = 3.0
sun.rotation_euler = (math.radians(50), 0, math.radians(30))
scene.collection.objects.link(sun)
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
cam.data.type = "ORTHO"
cam.data.ortho_scale = radius * 2
scene.collection.objects.link(cam)
scene.camera = cam

shots = []
for i, angle in enumerate((0, 45, 90, 180)):
    a = math.radians(angle)
    # Blender front is -Y.
    cam.location = centre + Vector((math.sin(a) * radius * 4, -math.cos(a) * radius * 4, 0))
    cam.rotation_euler = (math.radians(90), 0, a)
    path = DST.replace(".png", "_%d.png" % i)
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    shots.append(path)

# Stitch side by side.
imgs = [bpy.data.images.load(p) for p in shots]
w, h = imgs[0].size
out = bpy.data.images.new("sheet", w * len(imgs), h)
import numpy as np
sheet = np.zeros((h, w * len(imgs), 4), np.float32)
for i, im in enumerate(imgs):
    px = np.array(im.pixels[:], np.float32).reshape(h, w, 4)
    sheet[:, i * w:(i + 1) * w] = px
out.pixels.foreach_set(sheet.ravel())
out.filepath_raw = DST
out.file_format = "PNG"
out.save()
print("wrote", DST, "size", tuple(round(v, 2) for v in (hi - lo)))
