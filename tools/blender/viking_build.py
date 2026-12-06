"""Stage 1 of the viking hero: game mesh and texture atlas from the AI-made parts.

Run:  blender -b --python tools/blender/viking_build.py -- [body_tris]

In:
    art/generated/viking/body_hi.glb  Pixal3D model of the viking without cape, shield and axe (T-pose)
    art/generated/viking/axe_hi.glb   Pixal3D model of the hand axe
    art/source/viking_shield.png      painted front of the raven shield
    art/source/viking_cape.png        painted cloak cloth
  The pictures in art/source (viking_body/_axe/_shield/_cape.png) were made from
  the concept with tools/comfy/qwen_edit.py; the two models with
    python tools/comfy/make_model.py art/source/viking_body.png art/generated/viking/body_hi.glb --faces 150000
    python tools/comfy/make_model.py art/source/viking_axe.png art/generated/viking/axe_hi.glb --faces 30000
Out (art/generated/viking/):
    viking_mesh.blend  objects body, cape, shield, axe: low-poly, one UV atlas
    viking_atlas_raw.png  2048 x 2048 albedo
Stage 2 (viking_rig.py) rigs, animates and exports it.

The figure stands on the floor at the origin, 1.8 m to the tips of the horns,
facing -Y (glTF/Godot +Z), the character's left towards +X.
"""
import math
import os
import random
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
BODY_TRIS = int(argv[0]) if argv else 9500
ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
GEN = os.path.join(ROOT, "art", "generated", "viking")
SRC = os.path.join(ROOT, "art", "source")
HEIGHT = 1.8
ATLAS = 2048
# Atlas tiles (u0, v0, u1, v1).
T_BODY = (0.0, 0.0, 0.75, 0.75)
T_CAPE = (0.0, 0.75, 0.375, 1.0)
T_SHIELD = (0.75, 0.75, 1.0, 1.0)
T_AXE = (0.75, 0.375, 1.0, 0.75)

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene


def only(obj):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj


def load(name):
    before = set(scene.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(GEN, name))
    new = [o for o in scene.objects if o not in before]
    meshes = [o for o in new if o.type == "MESH"]
    bpy.ops.object.select_all(action="DESELECT")
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    if len(meshes) > 1:
        bpy.ops.object.join()
    obj = bpy.context.active_object
    bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    for o in new:
        if o != obj:
            bpy.data.objects.remove(o, do_unlink=True)
    return obj


def co(obj):
    a = np.empty(len(obj.data.vertices) * 3, np.float64)
    obj.data.vertices.foreach_get("co", a)
    return a.reshape(-1, 3)


def set_co(obj, a):
    obj.data.vertices.foreach_set("co", np.asarray(a, np.float64).ravel())
    obj.data.update()


def tris(obj):
    return sum(len(p.vertices) - 2 for p in obj.data.polygons)


def lowpoly(hi, name, target, weld=1e-5):
    """A welded, decimated, smooth-shaded copy of `hi` with new UVs."""
    low = hi.copy()
    low.data = hi.data.copy()
    low.name = name
    scene.collection.objects.link(low)
    only(low)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.remove_doubles(threshold=weld)
    bpy.ops.mesh.delete_loose()
    bpy.ops.object.mode_set(mode="OBJECT")
    # Drop small floating shells (AI debris): keep the big connected pieces.
    bm = bmesh.new()
    bm.from_mesh(low.data)
    seen = set()
    islands = []
    for v in bm.verts:
        if v.index in seen:
            continue
        stack, isle = [v], []
        seen.add(v.index)
        while stack:
            a = stack.pop()
            isle.append(a)
            for e in a.link_edges:
                b = e.other_vert(a)
                if b.index not in seen:
                    seen.add(b.index)
                    stack.append(b)
        islands.append(isle)
    islands.sort(key=len, reverse=True)
    print(name, "islands", [len(i) for i in islands[:8]], "of", len(islands))
    for isle in islands[1:]:
        if len(isle) < 0.002 * len(bm.verts):
            bmesh.ops.delete(bm, geom=isle, context="VERTS")
    bm.to_mesh(low.data)
    bm.free()
    mod = low.modifiers.new("decimate", "DECIMATE")
    mod.ratio = min(1.0, target / tris(low))
    mod.use_collapse_triangulate = True
    bpy.ops.object.modifier_apply(modifier=mod.name)
    for p in low.data.polygons:
        p.use_smooth = True
    unwrap(low, 60 if target > 2000 else 12, target > 2000)
    return low


def unwrap(obj, min_faces=60, parts=False):
    """Clean UVs: a few big islands. The faces are sorted by which of the six
    sides they look at (by their normals, smoothed so that fur and folds do
    not break them up), with seams between those regions; each region is then
    unwrapped flat."""
    while obj.data.uv_layers:
        obj.data.uv_layers.remove(obj.data.uv_layers[0])
    obj.data.uv_layers.new(name="UVMap")
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.faces.ensure_lookup_table()
    n = len(bm.faces)
    normal = np.array([f.normal[:] for f in bm.faces])
    area = np.array([f.calc_area() for f in bm.faces])
    nb = [[g.index for e in f.edges for g in e.link_faces if g is not f] for f in bm.faces]
    sm = normal * area[:, None]
    for _ in range(12):
        new = sm.copy()
        for i in range(n):
            for j in nb[i]:
                new[i] += sm[j]
        sm = new / (np.linalg.norm(new, axis=1, keepdims=True) + 1e-12) * area[:, None]
    axes = np.array([(1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1)], float)
    label = np.argmax(sm @ axes.T, axis=1)
    if parts:
        # ... and by body part, so that no island is too big to lie flat.
        c = np.array([f.calc_center_median()[:] for f in bm.faces])
        ax, z = np.abs(c[:, 0]), c[:, 2]
        part = np.where(ax > 0.72, 1, np.where(ax > 0.29, 2, np.where(
            (z > 1.42), 3, np.where(z > 1.02, 4, np.where(z > 0.66, 5, np.where(z > 0.40, 6, 7))))))
        part = np.where((part != 3) & (part != 4) & (part != 5) & (c[:, 0] < 0), part + 8, part)
        label = label + 6 * part
    # Small patches join their biggest neighbour.
    for _ in range(6):
        seen = np.zeros(n, bool)
        changed = False
        for i in range(n):
            if seen[i]:
                continue
            comp, stack = [i], [i]
            seen[i] = True
            while stack:
                a = stack.pop()
                for b in nb[a]:
                    if not seen[b] and label[b] == label[i]:
                        seen[b] = True
                        comp.append(b)
                        stack.append(b)
            if len(comp) < min_faces:
                votes = {}
                for a in comp:
                    for b in nb[a]:
                        if label[b] != label[i]:
                            votes[label[b]] = votes.get(label[b], 0) + 1
                if votes:
                    label[comp] = max(votes, key=votes.get)
                    changed = True
        if not changed:
            break
    for e in bm.edges:
        fs = e.link_faces
        e.seam = bool(len(fs) != 2 or label[fs[0].index] != label[fs[1].index])
    bm.to_mesh(obj.data)
    bm.free()
    only(obj)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.unwrap(method="ANGLE_BASED", margin=0.003)
    bpy.ops.uv.average_islands_scale()
    bpy.ops.uv.pack_islands(margin=0.006, rotate=True, shape_method="CONCAVE")
    bpy.ops.object.mode_set(mode="OBJECT")


def emissive(obj):
    """The AI model's colour texture straight to the surface, for baking."""
    for m in obj.data.materials:
        nt = m.node_tree
        bsdf = nt.nodes.get("Principled BSDF")
        tex = bsdf.inputs["Base Color"].links[0].from_node
        out = [n for n in nt.nodes if n.type == "OUTPUT_MATERIAL"][0]
        em = nt.nodes.new("ShaderNodeEmission")
        nt.links.new(tex.outputs["Color"], em.inputs["Color"])
        nt.links.new(em.outputs["Emission"], out.inputs["Surface"])


def bake(hi, low, size, extrusion, name):
    """Colour of `hi` onto the UVs of `low`; returns an (size, size, 4) array, alpha 0 where empty."""
    img = bpy.data.images.new(name, size, size, alpha=True, float_buffer=False)
    img.generated_color = (0, 0, 0, 0)
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    node = mat.node_tree.nodes.new("ShaderNodeTexImage")
    node.image = img
    mat.node_tree.nodes.active = node
    low.data.materials.clear()
    low.data.materials.append(mat)
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 4
    scene.cycles.device = "CPU"
    scene.render.bake.margin = 0
    scene.render.bake.use_clear = True
    bpy.ops.object.select_all(action="DESELECT")
    hi.select_set(True)
    low.select_set(True)
    bpy.context.view_layer.objects.active = low
    bpy.ops.object.bake(type="EMIT", use_selected_to_active=True, cage_extrusion=extrusion,
                        max_ray_distance=extrusion * 2.5, margin=0, use_clear=True)
    px = np.array(img.pixels[:], np.float32).reshape(size, size, 4)
    cover = float((px[..., 3] > 0.5).mean())
    print(name, "covers %.0f %% of its tile" % (cover * 100))
    if cover < 0.2:
        raise RuntimeError("the UV islands of %s are packed badly (%.0f %% used)" % (name, cover * 100))
    return px


def dilate(px, passes=24):
    """Spreads the colours outwards into the empty texels (alpha 0)."""
    rgb = px[..., :3].copy()
    ok = px[..., 3] > 0.5
    rgb[~ok] = 0
    for _ in range(passes):
        if ok.all():
            break
        acc = np.zeros_like(rgb)
        cnt = np.zeros(ok.shape, np.float32)
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0), (1, 1), (1, -1), (-1, 1), (-1, -1)):
            acc += np.roll(rgb * ok[..., None], (dy, dx), (0, 1))
            cnt += np.roll(ok, (dy, dx), (0, 1))
        new = (~ok) & (cnt > 0)
        rgb[new] = acc[new] / cnt[new][:, None]
        ok = ok | new
    mean = rgb[ok].mean(axis=0) if ok.any() else np.zeros(3)
    rgb[~ok] = mean
    return rgb


def resize(rgb, w, h):
    """Box/area resample with Blender's image scaling."""
    img = bpy.data.images.new("tmp", rgb.shape[1], rgb.shape[0], alpha=True)
    buf = np.ones((rgb.shape[0], rgb.shape[1], 4), np.float32)
    buf[..., :3] = rgb
    img.pixels.foreach_set(buf.ravel())
    img.scale(w, h)
    out = np.array(img.pixels[:], np.float32).reshape(h, w, 4)[..., :3]
    bpy.data.images.remove(img)
    return out


def load_rgb(path):
    img = bpy.data.images.load(path)
    w, h = img.size
    px = np.array(img.pixels[:], np.float32).reshape(h, w, 4)[..., :3]
    return px  # row 0 is the bottom of the picture


def to_tile(obj, tile):
    """Squeezes the 0..1 UVs of `obj` into its atlas tile."""
    uv = obj.data.uv_layers[0].data
    a = np.empty(len(uv) * 2, np.float32)
    uv.foreach_get("uv", a)
    a = a.reshape(-1, 2)
    a[:, 0] = tile[0] + a[:, 0] * (tile[2] - tile[0])
    a[:, 1] = tile[1] + a[:, 1] * (tile[3] - tile[1])
    uv.foreach_set("uv", a.ravel())


def grade(rgb, gain=1.0, sat=1.0, contrast=1.0, sharpen=0.0, tint=(1.0, 1.0, 1.0)):
    """Paint-over in numbers: brightness, saturation, contrast about mid grey
    , an unsharp mask for crisp edges, a colour tint."""
    c = np.clip(rgb, 0, 1)  # Blender hands 8-bit pictures over in display space already
    if sharpen:
        blur = sum(np.roll(c, (dy, dx), (0, 1)) for dy in (-1, 0, 1) for dx in (-1, 0, 1)) / 9.0
        c = c + sharpen * (c - blur)
    c = c * gain * np.array(tint, np.float32)
    grey = c.mean(axis=2, keepdims=True)
    c = grey + (c - grey) * sat
    c = 0.5 + (c - 0.5) * contrast
    return np.clip(c, 0, 1)


def paste(atlas, rgb, tile, **look):
    x0, y0 = round(tile[0] * ATLAS), round(tile[1] * ATLAS)
    w, h = round((tile[2] - tile[0]) * ATLAS), round((tile[3] - tile[1]) * ATLAS)
    atlas[y0:y0 + h, x0:x0 + w] = grade(resize(rgb, w, h), **look)


atlas = np.zeros((ATLAS, ATLAS, 3), np.float32)

# --- Body ---------------------------------------------------------------------
body_hi = load("body_hi.glb")
body_hi.name = "body_hi"
v = co(body_hi)
scale = HEIGHT / (v[:, 2].max() - v[:, 2].min())
v *= scale
v[:, 2] -= v[:, 2].min()
v[:, 0] -= (v[:, 0].max() + v[:, 0].min()) / 2
hips = (v[:, 2] > 0.45 * HEIGHT) & (v[:, 2] < 0.6 * HEIGHT)
v[:, 1] -= (v[hips, 1].max() + v[hips, 1].min()) / 2
# The head (not the hands) says where the middle is.
head = v[:, 2] > 0.8 * HEIGHT
v[:, 0] -= (v[head, 0].max() + v[head, 0].min()) / 2
set_co(body_hi, v)
emissive(body_hi)
body = lowpoly(body_hi, "body", BODY_TRIS)
print("body", tris(body), "tris")
px = bake(body_hi, body, 2048, 0.012, "bake_body")
paste(atlas, dilate(px), T_BODY, gain=1.06, sat=1.15, contrast=1.06, sharpen=0.5)
to_tile(body, T_BODY)
body_hi.hide_render = True
body_hi.hide_set(True)

# --- Axe: handle upright first, then laid in the right hand by the rig stage ----
axe_hi = load("axe_hi.glb")
axe_hi.name = "axe_hi"
v = co(axe_hi)
# The handle is the long axis: principal direction of the lower half.
c = v.mean(axis=0)
_, _, vt = np.linalg.svd(v[v[:, 2] < c[2]] - v[v[:, 2] < c[2]].mean(axis=0), full_matrices=False)
axis = Vector(vt[0])
if axis.z < 0:
    axis = -axis
rot = axis.rotation_difference(Vector((0, 0, 1))).to_matrix()
v = (np.array(rot) @ (v - c).T).T
# The blade is flat: its thin direction becomes Y, the edge points +X.
top = v[v[:, 2] > np.percentile(v[:, 2], 70)]
_, _, vt = np.linalg.svd(top[:, :2] - top[:, :2].mean(axis=0), full_matrices=False)
ang = math.atan2(vt[0][1], vt[0][0])
rz = np.array(Matrix.Rotation(-ang, 3, "Z"))
v = (rz @ v.T).T
top = v[v[:, 2] > np.percentile(v[:, 2], 70)]
shaft = v[v[:, 2] < np.percentile(v[:, 2], 40)]
if top[:, 0].mean() < shaft[:, 0].mean():
    v[:, 0] *= -1
    v[:, 1] *= -1
v[:, 0] -= np.median(shaft[:, 0]) if top[:, 0].mean() >= shaft[:, 0].mean() else -np.median(shaft[:, 0])
shaft = v[v[:, 2] < np.percentile(v[:, 2], 40)]
v[:, 0] -= np.median(shaft[:, 0])
v[:, 1] -= np.median(shaft[:, 1])
v *= 0.62 / (v[:, 2].max() - v[:, 2].min())
v[:, 2] -= v[:, 2].min()
v[:, 0] += 3.0  # parked beside the body for the bake
set_co(axe_hi, v)
emissive(axe_hi)
axe = lowpoly(axe_hi, "axe", 560, weld=1e-5)
print("axe", tris(axe), "tris")
px = bake(axe_hi, axe, 1024, 0.006, "bake_axe")
paste(atlas, dilate(px), T_AXE, gain=1.12, sat=1.1, contrast=1.05, sharpen=0.4)
to_tile(axe, T_AXE)
for o in (axe, axe_hi):
    vv = co(o)
    vv[:, 0] -= 3.0
    set_co(o, vv)
axe_hi.hide_render = True
axe_hi.hide_set(True)


# --- Shield: turned on a lathe, the painting projected onto its face ------------
def shield_mesh(radius=0.33, seg=28):
    # Profile (r, depth); depth > 0 towards the painted face. In the model the
    # face looks along +Y (behind the viking).
    prof = [(0.0, 0.085), (0.045, 0.078), (0.085, 0.052), (0.098, 0.030), (0.115, 0.024),  # boss + flange
            (0.118, 0.016), (0.285, 0.006),  # planks, very slightly domed
            (0.290, 0.018), (0.322, 0.018), (0.33, 0.006),  # iron rim
            (0.33, -0.014), (0.318, -0.022), (0.292, -0.022), (0.288, -0.012),  # rim, back
            (0.0, -0.006)]  # back planks
    prof = [(r * radius / 0.33, d) for r, d in prof]
    bm = bmesh.new()
    rings = []
    for r, d in prof:
        if r == 0.0:
            rings.append([bm.verts.new((0, d, 0))])
        else:
            rings.append([bm.verts.new((r * math.cos(2 * math.pi * i / seg), d, r * math.sin(2 * math.pi * i / seg)))
                          for i in range(seg)])
    for a, b in zip(rings, rings[1:]):
        for i in range(seg):
            j = (i + 1) % seg
            if len(a) == 1:
                bm.faces.new((a[0], b[i], b[j]))
            elif len(b) == 1:
                bm.faces.new((a[j], a[i], b[0]))
            else:
                bm.faces.new((a[i], b[i], b[j], a[j]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    uv = bm.loops.layers.uv.new("UVMap")
    for f in bm.faces:
        back = f.calc_center_median().y < -0.008 and abs(f.normal.y) > 0.5
        for l in f.loops:
            x, z = l.vert.co.x / radius, l.vert.co.z / radius
            if back:
                # plain planks: a patch of the painted face without the raven
                l[uv].uv = (0.5 + 0.10 * x, 0.83 + 0.07 * z)
            else:
                # seen from behind the viking, +X is on the right of the picture
                l[uv].uv = (0.5 + 0.5 * x, 0.5 + 0.5 * z)
    mesh = bpy.data.meshes.new("shield")
    bm.to_mesh(mesh)
    bm.free()
    for p in mesh.polygons:
        p.use_smooth = True
    obj = bpy.data.objects.new("shield", mesh)
    scene.collection.objects.link(obj)
    return obj


shield = shield_mesh()
pic = load_rgb(os.path.join(SRC, "viking_shield.png"))
# Crop to the shield's circle: everything that is not the white background.
ink = pic.min(axis=2) < 0.9
ys, xs = np.where(ink)
cx, cy = (xs.min() + xs.max()) / 2, (ys.min() + ys.max()) / 2
rad = ((xs.max() - xs.min()) + (ys.max() - ys.min())) / 4 * 0.985
x0, x1, y0, y1 = (int(round(cx - rad)), int(round(cx + rad)), int(round(cy - rad)), int(round(cy + rad)))
crop = pic[max(y0, 0):y1, max(x0, 0):x1]
# Outside the circle: the rim colour instead of white (mip-maps bleed).
h, w = crop.shape[:2]
yy, xx = np.mgrid[0:h, 0:w]
rr = np.hypot(xx - w / 2, yy - h / 2) / (w / 2)
buf = np.concatenate([crop, (rr < 0.985).astype(np.float32)[..., None]], axis=2)
paste(atlas, dilate(buf, 64), T_SHIELD, gain=1.12, sat=1.12, contrast=1.05, sharpen=0.3)
to_tile(shield, T_SHIELD)
print("shield", tris(shield), "tris")

# --- Cape: a pleated sheet hanging from the shoulders, behind the body ----------
v = co(body)
COLS, ROWS = 17, 9
TOP, HEM = 1.40, 0.36


def back_y(z, x):
    """How far back the body reaches around (x, z)."""
    m = (np.abs(v[:, 2] - z) < 0.05) & (np.abs(v[:, 0] - x) < 0.08)
    return v[m, 1].max() if m.any() else -1.0


random.seed(4)
bm = bmesh.new()
uv = bm.loops.layers.uv.new("UVMap")
grid = []
for r in range(ROWS):
    t = r / (ROWS - 1)
    z = TOP + (HEM - TOP) * t
    half = 0.25 + 0.17 * t ** 0.8
    row = []
    for c in range(COLS):
        s = c / (COLS - 1) * 2 - 1
        x = s * half
        # Clear of the body (and its neighbours above), further out lower down.
        reach = max(back_y(zz, xx) for zz in (z, z + 0.08, z - 0.08) for xx in (x, x * 0.6))
        y = max(reach, 0.02) + 0.035 + 0.05 * t
        if r == 0:
            y = max(back_y(z, x * 0.8), 0.0) - 0.02  # tucked into the fur collar
        y += 0.03 * t * math.cos(s * 4.6 * math.pi + 0.6 * math.sin(3.0 * t))  # soft folds
        y -= 0.05 * s * s * (0.4 + 0.6 * t)  # wraps round the sides a little
        dz = 0.0
        if r == ROWS - 1:
            dz = random.uniform(-0.035, 0.03) - 0.03 * abs(s)  # ragged hem
        row.append(bm.verts.new((x, y, z + dz)))
    grid.append(row)
for r in range(ROWS - 1):
    for c in range(COLS - 1):
        f = bm.faces.new((grid[r][c], grid[r + 1][c], grid[r + 1][c + 1], grid[r][c + 1]))
        for l in f.loops:
            rr_ = next(i for i, row in enumerate(grid) if l.vert in row)
            cc_ = grid[rr_].index(l.vert)
            l[uv].uv = (0.03 + 0.94 * cc_ / (COLS - 1), 0.98 - 0.96 * rr_ / (ROWS - 1))
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
mesh = bpy.data.meshes.new("cape")
bm.to_mesh(mesh)
bm.free()
cape = bpy.data.objects.new("cape", mesh)
scene.collection.objects.link(cape)
only(cape)
# The normals must look backwards (+Y) before it gets its thickness.
if sum(p.normal.y for p in cape.data.polygons) < 0:
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.flip_normals()
    bpy.ops.object.mode_set(mode="OBJECT")
mod = cape.modifiers.new("solid", "SOLIDIFY")
mod.thickness = 0.016
mod.offset = -1.0
bpy.ops.object.modifier_apply(modifier=mod.name)
for p in cape.data.polygons:
    p.use_smooth = True
cloth = load_rgb(os.path.join(SRC, "viking_cape.png"))
paste(atlas, cloth, T_CAPE, gain=1.3, sat=1.2, tint=(1.05, 0.98, 0.92))
to_tile(cape, T_CAPE)
print("cape", tris(cape), "tris")

# Shield on the back, over the cape, leaning with the back.
v = co(shield)
sz = 1.09
sy = max(c_.y for c_ in (cape.matrix_world @ vv.co for vv in cape.data.vertices) if abs(c_.z - sz) < 0.2 and abs(c_.x) < 0.2)
v[:, 1] += sy + 0.018
v[:, 2] += sz
set_co(shield, v)

# --- One material, one picture ---------------------------------------------------
img = bpy.data.images.new("viking_atlas", ATLAS, ATLAS, alpha=False)
buf = np.ones((ATLAS, ATLAS, 4), np.float32)
buf[..., :3] = atlas
img.pixels.foreach_set(buf.ravel())
img.filepath_raw = os.path.join(GEN, "viking_atlas_raw.png")
img.file_format = "PNG"
img.save()
mat = bpy.data.materials.new("viking")
mat.use_nodes = True
tex = mat.node_tree.nodes.new("ShaderNodeTexImage")
tex.image = img
bsdf = mat.node_tree.nodes["Principled BSDF"]
mat.node_tree.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
bsdf.inputs["Roughness"].default_value = 1.0
bsdf.inputs["Metallic"].default_value = 0.0
for o in (body, cape, shield, axe):
    o.data.materials.clear()
    o.data.materials.append(mat)
for o in (body_hi, axe_hi):
    bpy.data.objects.remove(o, do_unlink=True)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(GEN, "viking_mesh.blend"))
print("saved; tris", {o.name: tris(o) for o in (body, cape, shield, axe)})
bpy.ops.object.select_all(action="DESELECT")
for o in (body, cape, shield, axe):
    o.select_set(True)
bpy.ops.export_scene.gltf(filepath=os.path.join(GEN, "viking_mesh.glb"), export_format="GLB", use_selection=True)
