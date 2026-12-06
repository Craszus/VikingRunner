"""Pose sheets for the enemy pipeline: run by enemy_build.py / enemy_wolf.py (not on its own).

render_sheet() renders some frames of each named animation as the game shows
the figure (from its right side, turned a little towards the camera) and
writes them side by side, one row per animation.
"""
import math
import os

import bpy
import numpy as np
from mathutils import Vector

TURN = 20.0  # degrees the figure is turned towards the camera in the game (EnemyArt.TURN)


def render_sheet(scene, rig, body, animations, names, path, height, fps, per_row=5, size=300, front=False):
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x = scene.render.resolution_y = size
    scene.view_settings.view_transform = "Standard"
    world = bpy.data.worlds.new("w")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.62, 0.66, 0.7, 1)
    world.node_tree.nodes["Background"].inputs[1].default_value = 1.0
    scene.world = world
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = max(height * 1.5, 1.5)
    scene.collection.objects.link(cam)
    scene.camera = cam
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 2.0
    scene.collection.objects.link(sun)
    a = math.radians(0.0 if front else 90.0 - TURN)
    d = Vector((-math.sin(a), -math.cos(a), 0.12))
    cam.location = Vector((0, -0.1, height * 0.52)) + d * 10
    cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
    sun.rotation_euler = (Vector((-0.3, -0.5, 1.0))).to_track_quat("Z", "Y").to_euler()
    # A floor line to judge the feet by.
    bpy.ops.mesh.primitive_plane_add(size=6, location=(0, 0, 0))
    floor = bpy.context.active_object
    mat = bpy.data.materials.new("floor")
    mat.diffuse_color = (0.3, 0.3, 0.3, 1)
    floor.data.materials.append(mat)
    for t in rig.animation_data.nla_tracks:
        t.mute = True
    rows = []
    for name in names:
        length = animations[name][0]
        rig.animation_data.action = bpy.data.actions[name]
        row = []
        for i in range(per_row):
            frame = 1 + round(length * i / (per_row - 1)) if per_row > 1 else 1
            if name in ("walk", "run", "stalk", "flee", "idle", "wait"):
                frame = 1 + round(length * i / per_row)
            scene.frame_set(frame)
            scene.render.filepath = path.replace(".png", "_%s_%d.png" % (name, i))
            bpy.ops.render.render(write_still=True)
            im = bpy.data.images.load(scene.render.filepath)
            row.append(np.array(im.pixels[:], np.float32).reshape(size, size, 4))
            bpy.data.images.remove(im)
            os.remove(scene.render.filepath)
        rows.append(np.concatenate(row, axis=1))
    sheet = np.concatenate(rows[::-1], axis=0)
    out = bpy.data.images.new("sheet", sheet.shape[1], sheet.shape[0])
    out.pixels.foreach_set(sheet.ravel())
    out.filepath_raw = path
    out.file_format = "PNG"
    out.save()
    rig.animation_data.action = None
    print("sheet", path, "rows:", ", ".join(names))
