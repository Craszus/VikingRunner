"""Builds the runner's obstacles and the plank texture of the road.

Run:  blender -b --python tools/blender/make_props.py
Writes models/props/*.glb and textures/road_planks.png.

Every prop keeps the exact size of its hit volume (scripts/track/obstacle_types.gd).
Blender is Z up; the glTF export turns it into Godot's Y up, and Blender -Y
becomes Godot +Z, the side that faces the player. Colours are plain materials:
Godot swaps them for its toon material of the same colour.
"""
import math
import os

import bmesh
import bpy
import numpy as np

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "models", "props")
TEX = os.path.join(ROOT, "textures")

WOOD = (0.62, 0.42, 0.24)
WOOD_LIGHT = (0.74, 0.55, 0.33)
WOOD_DARK = (0.38, 0.24, 0.13)
IRON = (0.22, 0.2, 0.2)
HAY = (0.9, 0.74, 0.36)
CLOTH = (0.72, 0.16, 0.12)
CLOTH_LIGHT = (0.93, 0.85, 0.66)
ROPE = (0.7, 0.58, 0.38)
BARK = (0.36, 0.25, 0.16)
LOG_END = (0.86, 0.68, 0.44)

_materials = {}


def mat(rgb):
    if rgb not in _materials:
        m = bpy.data.materials.new("c_%02x%02x%02x" % tuple(int(c * 255) for c in rgb))
        m.diffuse_color = (*rgb, 1.0)
        m.use_nodes = True
        bsdf = m.node_tree.nodes.get("Principled BSDF")
        bsdf.inputs["Base Color"].default_value = (*rgb, 1.0)
        bsdf.inputs["Roughness"].default_value = 1.0
        _materials[rgb] = m
    return _materials[rgb]


def clear():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    for me in list(bpy.data.meshes):
        bpy.data.meshes.remove(me)


def _finish(obj, rgb, bevel=0.0):
    obj.data.materials.append(mat(rgb))
    if bevel > 0.0:
        mod = obj.modifiers.new("bevel", "BEVEL")
        mod.width = bevel
        mod.segments = 1
        mod.limit_method = "ANGLE"
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.modifier_apply(modifier=mod.name)
    return obj


def box(size, loc, rgb, rot=(0, 0, 0), bevel=0.025):
    """size in metres (x across, y along, z up), loc = centre."""
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc, rotation=rot)
    o = bpy.context.active_object
    o.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return _finish(o, rgb, bevel)


def cylinder(radius, depth, loc, rgb, rot=(0, 0, 0), verts=12, bevel=0.0):
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=radius, depth=depth, location=loc, rotation=rot)
    return _finish(bpy.context.active_object, rgb, bevel)


def lathe(profile, rgb, segments=14, loc=(0, 0, 0), rot=(0, 0, 0), cap=True):
    """profile: [(radius, z)] bottom to top, turned about Z."""
    bm = bmesh.new()
    rings = []
    for r, z in profile:
        ring = []
        for i in range(segments):
            a = math.tau * i / segments
            ring.append(bm.verts.new((r * math.cos(a), r * math.sin(a), z)))
        rings.append(ring)
    for lo, hi in zip(rings, rings[1:]):
        for i in range(segments):
            j = (i + 1) % segments
            bm.faces.new((lo[i], lo[j], hi[j], hi[i]))
    if cap:
        bm.faces.new(list(reversed(rings[0])))
        bm.faces.new(rings[-1])
    me = bpy.data.meshes.new("lathe")
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new("lathe", me)
    bpy.context.collection.objects.link(o)
    o.location = loc
    o.rotation_euler = rot
    bpy.context.view_layer.objects.active = o
    o.select_set(True)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    for p in me.polygons:
        p.use_smooth = True
    return _finish(o, rgb)


def export(name):
    objs = [o for o in bpy.data.objects if o.type == "MESH"]
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    joined = bpy.context.active_object
    joined.name = name
    path = os.path.join(OUT, name + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_format="GLB",
                              export_yup=True, export_apply=True, export_materials="EXPORT")
    tris = sum(len(p.vertices) - 2 for p in joined.data.polygons)
    print("wrote %s (%d tris)" % (path, tris))
    clear()


# --- Props ---------------------------------------------------------------

def barrel():
    """Radius 0.45, 0.9 tall, centred (it replaces a centred cylinder)."""
    h = 0.45
    lathe([(0.39, -h), (0.43, -0.3), (0.45, 0.0), (0.43, 0.3), (0.39, h)], WOOD)
    for z in (-0.3, 0.3):
        lathe([(0.44, z - 0.04), (0.445, z + 0.04)], IRON, cap=False)
        lathe([(0.445, z + 0.04), (0.44, z - 0.04)], IRON, cap=False)
    cylinder(0.36, 0.02, (0, 0, h), WOOD_DARK, verts=14)
    cylinder(0.36, 0.02, (0, 0, -h), WOOD_DARK, verts=14)
    # Stave lines.
    for i in range(7):
        a = math.tau * i / 7
        box((0.02, 0.012, 0.86), (0.452 * math.cos(a), 0.452 * math.sin(a), 0), WOOD_DARK,
            rot=(0, 0, a), bevel=0.0)
    export("barrel")


def log():
    """The rolling obstacle: a log, radius 0.45, 1.6 long, centred, along Z."""
    lathe([(0.43, -0.8), (0.45, -0.4), (0.44, 0.0), (0.46, 0.4), (0.43, 0.8)], BARK, segments=12)
    cylinder(0.4, 0.02, (0, 0, 0.8), LOG_END, verts=12)
    cylinder(0.4, 0.02, (0, 0, -0.8), LOG_END, verts=12)
    cylinder(0.2, 0.024, (0, 0, 0.8), WOOD, verts=10)
    cylinder(0.2, 0.024, (0, 0, -0.8), WOOD, verts=10)
    # Stubs of branches, kept inside the radius plus a little.
    for z, a in ((-0.35, 0.6), (0.25, 2.8), (0.55, 4.4)):
        cylinder(0.07, 0.16, (0.46 * math.cos(a), 0.46 * math.sin(a), z), BARK,
                 rot=(math.pi / 2, 0, a + math.pi / 2), verts=6)
    export("log")


def fence():
    """Hurdle: 2.2 wide, 0.8 high, 0.3 deep, origin on the floor."""
    for x in (-1.0, 1.0):
        box((0.16, 0.16, 0.8), (x, 0, 0.4), WOOD_DARK)
    box((2.2, 0.08, 0.16), (0, -0.04, 0.68), WOOD)
    box((2.2, 0.08, 0.14), (0, -0.04, 0.3), WOOD_LIGHT)
    a = math.atan2(0.34, 1.84)
    for s in (1, -1):
        box((1.9, 0.06, 0.12), (0, 0.05, 0.49), WOOD, rot=(0, s * a, 0))
    export("fence")


def banner():
    """Slide under: hangs from 1.1 m to 2.5 m between two posts at the lane edges."""
    for x in (-1.12, 1.12):
        box((0.16, 0.16, 2.7), (x, 0, 1.35), WOOD_DARK)
    box((2.5, 0.18, 0.2), (0, 0, 2.6), WOOD)
    # Striped cloth in three strips, the lower edge cut in points.
    for i, x in enumerate((-0.7, 0.0, 0.7)):
        rgb = CLOTH if i % 2 == 0 else CLOTH_LIGHT
        box((0.68, 0.04, 1.2), (x, 0, 1.9), rgb, bevel=0.0)
        tip = box((0.48, 0.04, 0.48), (x, 0, 1.3), rgb, rot=(0, math.pi / 4, 0), bevel=0.0)
    for x in (-1.0, 1.0):
        cylinder(0.025, 0.45, (x * 0.95, 0, 2.38), ROPE, verts=6)
    export("banner")


def crate(size, loc, rot_z=0.0):
    sx, sy, sz = size
    x, y, z = loc
    c = box((sx - 0.08, sy - 0.08, sz - 0.08), (x, y, z), WOOD_LIGHT, rot=(0, 0, rot_z), bevel=0.0)
    parts = []
    t = 0.1
    for dx in (-1, 1):
        for dy in (-1, 1):
            parts.append(box((t, t, sz), (dx * (sx - t) / 2, dy * (sy - t) / 2, 0), WOOD_DARK))
    for dz in (-1, 1):
        for dy in (-1, 1):
            parts.append(box((sx, t, t), (0, dy * (sy - t) / 2, dz * (sz - t) / 2), WOOD_DARK))
        for dx in (-1, 1):
            parts.append(box((t, sy, t), (dx * (sx - t) / 2, 0, dz * (sz - t) / 2), WOOD_DARK))
    # A diagonal brace on the face towards the player.
    ang = math.atan2(sz - 2 * t, sx - 2 * t)
    parts.append(box((math.hypot(sx, sz) - 0.25, 0.05, t), (0, -sy / 2, 0), WOOD, rot=(0, -ang, 0)))
    for p in parts:
        p.rotation_euler = (0, 0, rot_z)
        p.location = (x + p.location.x * math.cos(rot_z) - p.location.y * math.sin(rot_z),
                      y + p.location.x * math.sin(rot_z) + p.location.y * math.cos(rot_z),
                      z + p.location.z)


def crates():
    """2.2 wide, 2.5 high, 1.5 deep: two crates with one on top and a barrel."""
    crate((1.1, 1.5, 1.25), (-0.55, 0, 0.625))
    crate((1.1, 1.5, 1.25), (0.55, 0, 0.625), 0.0)
    crate((1.2, 1.3, 1.25), (-0.4, 0.05, 1.875), 0.08)
    lathe([(0.33, 1.25), (0.37, 1.55), (0.33, 1.85)], WOOD, segments=12, loc=(0.62, 0.15, 0))
    cylinder(0.3, 0.02, (0.62, 0.15, 1.85), WOOD_DARK, verts=12)
    export("crates")


def wheel(loc, axis):
    rot = (0, math.pi / 2, 0) if axis == "x" else (math.pi / 2, 0, 0)
    cylinder(0.35, 0.14, loc, WOOD_DARK, rot=rot, verts=12)
    cylinder(0.36, 0.06, loc, IRON, rot=rot, verts=12)
    cylinder(0.08, 0.2, loc, IRON, rot=rot, verts=8)
    for i in range(3):
        a = i * math.pi / 3
        if axis == "x":
            box((0.04, 0.6, 0.06), loc, WOOD, rot=(a, 0, 0), bevel=0.0)
        else:
            box((0.6, 0.04, 0.06), loc, WOOD, rot=(0, a, 0), bevel=0.0)


def cart_body(width, length, height, wheels_axis):
    """A hay cart: plank bed, low sides, hay heaped flat to the top."""
    floor = 0.55
    box((width, length, 0.16), (0, 0, floor), WOOD_DARK)
    side_h = height - floor - 0.35
    for s in (-1, 1):
        box((0.1, length, side_h), (s * (width - 0.1) / 2, 0, floor + side_h / 2), WOOD)
        box((width, 0.1, side_h), (0, s * (length - 0.1) / 2, floor + side_h / 2), WOOD)
        for k in range(3):
            z = floor + 0.12 + k * side_h / 3
            box((0.11, length + 0.02, 0.04), (s * (width - 0.1) / 2, 0, z), WOOD_DARK, bevel=0.0)
    box((width - 0.24, length - 0.24, height - floor - 0.08), (0, 0, (height + floor) / 2 - 0.04), HAY, bevel=0.06)
    if wheels_axis == "x":
        for s in (-1, 1):
            for e in (-1, 1):
                wheel((s * (width / 2 + 0.06), e * (length / 2 - 0.5), 0.35), "x")
    else:
        for s in (-1, 1):
            for e in (-1, 1):
                wheel((e * (width / 2 - 0.4), s * (length / 2 + 0.06), 0.35), "y")


def cart():
    """2.2 wide, 1.8 high, 3 long, a plank ramp 3 m towards the player (-Y)."""
    cart_body(2.2, 3.0, 1.8, "x")
    slope = math.atan2(1.8, 3.0)
    length = math.hypot(1.8, 3.0)
    box((2.0, length, 0.12), (0, -1.5 - 1.5, 0.9), WOOD, rot=(slope, 0, 0))
    for k in range(6):
        y = -1.5 - 3.0 * (k + 0.5) / 6
        z = 1.8 * (1 - (k + 0.5) / 6) + 0.07
        box((2.0, 0.06, 0.04), (0, y, z), WOOD_DARK, bevel=0.0)
    export("cart")


def wall_cart():
    """As the cart, but a high plank wall faces the player: no way up."""
    cart_body(2.2, 3.0, 1.8, "x")
    for i in range(5):
        x = -0.9 + i * 0.45
        box((0.43, 0.14, 2.0), (x, -1.57, 1.0), WOOD if i % 2 else WOOD_LIGHT)
    box((2.3, 0.18, 0.14), (0, -1.66, 1.6), WOOD_DARK)
    box((2.3, 0.18, 0.14), (0, -1.66, 0.5), WOOD_DARK)
    export("wall_cart")


def wagon():
    """Sideways in one lane: 2.2 across, 1.8 high, 2.2 deep, no ramp."""
    cart_body(2.2, 2.2, 1.8, "y")
    export("wagon")


# --- Road texture ---------------------------------------------------------

def road_texture():
    """Planks across the road: 512 px across 3 m of road (one lane each third),
    1024 px along 2 m, six planks with dark gaps, grain and nails."""
    w, h = 512, 1024
    rng = np.random.default_rng(7)
    img = np.zeros((h, w, 3), np.float32)
    base = np.array(WOOD) * 1.05
    planks = 6
    ph = h // planks
    xs = np.arange(w)[None, :]
    for p in range(planks):
        tint = base * rng.uniform(0.82, 1.12) + rng.uniform(-0.03, 0.03, 3)
        y0 = p * ph
        ys = np.arange(ph)[:, None]
        grain = (np.sin(xs * rng.uniform(0.02, 0.05) + np.sin(ys * 0.11 + xs * 0.007) * 2.5
                        + rng.uniform(0, 6)) * 0.5 + 0.5)
        grain = grain * 0.12 + rng.normal(0, 0.025, (ph, w))
        block = tint[None, None, :] * (0.94 + grain[:, :, None] - 0.06)
        # Joints in different places on each plank (two joints per plank).
        for jx in rng.integers(0, w, 2):
            block[:, max(0, jx - 2):jx + 2] *= 0.62
        # Gap at the top of each plank and a soft edge under it.
        block[:5] *= 0.5
        block[5:12] *= np.linspace(0.75, 1.0, 7)[:, None, None]
        block[-6:] *= np.linspace(1.0, 0.8, 6)[:, None, None]
        img[y0:y0 + ph] = block
        for nx in (24, w - 24, w // 3, 2 * w // 3):
            for ny in (y0 + 26, y0 + ph - 20):
                img[ny - 3:ny + 3, nx - 3:nx + 3] = np.array(IRON) * 1.3
    img = np.clip(img, 0, 1)
    image = bpy.data.images.new("road_planks", w, h, alpha=False)
    rgba = np.ones((h, w, 4), np.float32)
    rgba[:, :, :3] = img  # byte images hold sRGB values as they are
    image.pixels.foreach_set(rgba[::-1].ravel())
    image.filepath_raw = os.path.join(TEX, "road_planks.png")
    image.file_format = "PNG"
    image.save()
    print("wrote", image.filepath_raw)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    os.makedirs(TEX, exist_ok=True)
    clear()
    for build in (barrel, log, fence, banner, crates, cart, wall_cart, wagon):
        build()
    road_texture()
