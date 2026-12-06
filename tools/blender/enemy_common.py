"""Shared helpers of the enemy pipeline (enemy_build.py, enemy_wolf.py): low-poly
copies of AI meshes, clean UVs, texture bakes and atlas tiles. The mesh/UV/bake
helpers follow tools/blender/viking_build.py.
"""
import os

import math

import bmesh
import bpy
import numpy as np
from mathutils import Euler, Matrix, Vector

scene = None  # set by init()


def init():
    global scene
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    return scene


def only(obj):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj


def load(path, name):
    """Imports a GLB and joins its meshes into one object with applied transforms."""
    before = set(scene.objects)
    bpy.ops.import_scene.gltf(filepath=path)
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
    obj.name = name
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


def lowpoly(hi, name, target, weld=1e-5, min_faces=40, bands=None):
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
    total = len(bm.verts)
    for isle in islands[1:]:
        if len(isle) < 0.002 * total:
            bmesh.ops.delete(bm, geom=isle, context="VERTS")
    bm.to_mesh(low.data)
    bm.free()
    mod = low.modifiers.new("decimate", "DECIMATE")
    mod.ratio = min(1.0, target / tris(low))
    mod.use_collapse_triangulate = True
    bpy.ops.object.modifier_apply(modifier=mod.name)
    for p in low.data.polygons:
        p.use_smooth = True
    unwrap(low, min_faces, bands)
    return low


def unwrap(obj, min_faces=40, bands=None):
    """Clean UVs: a few big islands. The faces are sorted by which of the six
    sides they look at (by their normals, smoothed so that fur and folds do
    not break them up) and, with `bands` (a function from face centres (n, 3)
    to an int label per face), by body part; seams go between those regions
    and each region is unwrapped flat."""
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
    if bands is not None:
        c = np.array([f.calc_center_median()[:] for f in bm.faces])
        label = label + 6 * bands(c)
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
    bpy.ops.uv.pack_islands(margin=0.008, rotate=True, shape_method="CONCAVE")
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
    """Colour of `hi` onto the UVs of `low`; returns a (size, size, 4) array, alpha 0 where empty."""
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
    hi.hide_set(False)
    hi.hide_render = False
    hi.select_set(True)
    low.select_set(True)
    bpy.context.view_layer.objects.active = low
    bpy.ops.object.bake(type="EMIT", use_selected_to_active=True, cage_extrusion=extrusion,
                        max_ray_distance=extrusion * 2.5, margin=0, use_clear=True)
    px = np.array(img.pixels[:], np.float32).reshape(size, size, 4)
    print(name, "covers %.0f %% of its tile" % (float((px[..., 3] > 0.5).mean()) * 100))
    hi.hide_render = True
    hi.hide_set(True)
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
    """Area resample with Blender's image scaling."""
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
    return np.array(img.pixels[:], np.float32).reshape(h, w, 4)[..., :3]  # row 0 is the bottom


def to_tile(obj, tile):
    """Squeezes the 0..1 UVs of `obj` into its atlas tile (u0, v0, u1, v1)."""
    uv = obj.data.uv_layers[0].data
    a = np.empty(len(uv) * 2, np.float32)
    uv.foreach_get("uv", a)
    a = a.reshape(-1, 2)
    a[:, 0] = tile[0] + a[:, 0] * (tile[2] - tile[0])
    a[:, 1] = tile[1] + a[:, 1] * (tile[3] - tile[1])
    uv.foreach_set("uv", a.ravel())


def grade(rgb, gain=1.0, sat=1.0, contrast=1.0, sharpen=0.0, tint=(1.0, 1.0, 1.0)):
    """Paint-over in numbers: brightness, saturation, contrast about mid grey,
    an unsharp mask for crisp edges, a colour tint."""
    c = np.clip(rgb, 0, 1)
    if sharpen:
        blur = sum(np.roll(c, (dy, dx), (0, 1)) for dy in (-1, 0, 1) for dx in (-1, 0, 1)) / 9.0
        c = c + sharpen * (c - blur)
    c = c * gain * np.array(tint, np.float32)
    grey = c.mean(axis=2, keepdims=True)
    c = grey + (c - grey) * sat
    c = 0.5 + (c - 0.5) * contrast
    return np.clip(c, 0, 1)


def paste(atlas, rgb, tile, **look):
    size = atlas.shape[0]
    x0, y0 = round(tile[0] * size), round(tile[1] * size)
    w, h = round((tile[2] - tile[0]) * size), round((tile[3] - tile[1]) * size)
    atlas[y0:y0 + h, x0:x0 + w] = grade(resize(rgb, w, h), **look)


def save_atlas(atlas, path, size):
    """Writes the atlas (float rgb, row 0 at the bottom) scaled to size x size; returns the image."""
    img = bpy.data.images.new(os.path.basename(path), atlas.shape[1], atlas.shape[0], alpha=False)
    buf = np.ones((atlas.shape[0], atlas.shape[1], 4), np.float32)
    buf[..., :3] = atlas
    img.pixels.foreach_set(buf.ravel())
    if atlas.shape[0] != size:
        img.scale(size, size)
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    return img


def atlas_material(name, img):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = img
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 1.0
    bsdf.inputs["Metallic"].default_value = 0.0
    return mat




# --- Skinning, posing, export ---------------------------------------------------------------

def distance_weights(verts, names, heads, tails, penalty=None, power=4, smooth_edges=None, rounds=3):
    """Skin weights by distance: each vertex follows its nearest bones
    (1 / d^power, the three nearest), smoothed along the mesh edges. AI meshes
    are full of holes and loose shells, where Blender's bone heat fails.
    `penalty(dist)` may stretch distances (n verts x n bones) to keep parts
    with their own bones. Returns weights (n verts x n bones), at most four
    bones per vertex."""
    seg = tails - heads
    t = np.clip(np.einsum("vbk,bk->vb", verts[:, None, :] - heads[None], seg) / np.einsum("bk,bk->b", seg, seg), 0, 1)
    dist = np.linalg.norm(verts[:, None, :] - (heads[None] + t[..., None] * seg[None]), axis=2) + 1e-4
    if penalty is not None:
        dist = penalty(dist)
    w = dist ** -power
    keep = np.argsort(-w, axis=1)[:, :3]
    mask = np.zeros_like(w, bool)
    np.put_along_axis(mask, keep, True, axis=1)
    w = np.where(mask, w, 0.0)
    w /= w.sum(axis=1, keepdims=True)
    if smooth_edges is not None:
        for _ in range(rounds):
            acc = w.copy()
            cnt = np.ones(len(w))
            np.add.at(acc, smooth_edges[:, 0], w[smooth_edges[:, 1]])
            np.add.at(acc, smooth_edges[:, 1], w[smooth_edges[:, 0]])
            np.add.at(cnt, smooth_edges[:, 0], 1)
            np.add.at(cnt, smooth_edges[:, 1], 1)
            w = acc / cnt[:, None]
    keep = np.argsort(-w, axis=1)[:, :4]
    mask = np.zeros_like(w, bool)
    np.put_along_axis(mask, keep, True, axis=1)
    w = np.where(mask & (w > 0.02), w, 0.0)
    return w / w.sum(axis=1, keepdims=True)


def assign_weights(obj, names, w):
    for b, name in enumerate(names):
        g = obj.vertex_groups.new(name=name)
        for i in np.nonzero(w[:, b])[0]:
            g.add([int(i)], float(w[i, b]), "REPLACE")


def rot(angles):
    return Euler([math.radians(a) for a in angles], "YXZ").to_matrix()


def make_apply(rig, absolute=()):
    """Returns apply(pose, frame=None, loc_bones=()). A pose is {bone: (rx, ry, rz)} in
    degrees about the rig's own axes (X: the figure's left, -Y: forward, Z:
    up; Y is applied first, then X, then Z), relative to the parent bone;
    "<bone>_loc": (x, y, z) moves a bone in metres along the rig's axes. The
    bones in `absolute` are turned relative to the rig instead of their
    parent, so a weapon points where the pose says whatever the arm does;
    for them "<bone>_at": (x, y, z, weight) also pulls the bone towards a
    fixed spot in the rig's space (a dropped axe on the ground)."""
    pb = rig.pose.bones
    for p in pb:
        p.rotation_mode = "QUATERNION"
    rest3 = {p.name: p.bone.matrix_local.to_3x3() for p in pb}

    def apply(pose, frame=None, loc_bones=()):
        for p in pb:
            r3 = rest3[p.name]
            if p.name in absolute:
                p.rotation_quaternion = (1, 0, 0, 0)
                p.location = Vector()
                continue
            p.rotation_quaternion = (r3.inverted() @ rot(pose.get(p.name, (0, 0, 0))) @ r3).to_quaternion()
            off = pose.get(p.name + "_loc")
            p.location = r3.inverted() @ Vector(off) if off is not None else Vector()
        for name in absolute:
            if name not in pb:
                continue
            p = pb[name]
            bpy.context.view_layer.update()
            want = rot(pose.get(name, (0, 0, 0))) @ rest3[name]
            at = p.matrix.translation + Vector(pose.get(name + "_loc", (0, 0, 0)))
            pull = pose.get(name + "_at")
            if pull is not None:
                at = at.lerp(Vector(pull[:3]), pull[3])
            p.matrix = Matrix.LocRotScale(at, want.to_quaternion(), None)
        if frame is not None:
            for p in pb:
                p.keyframe_insert("rotation_quaternion", frame=frame)
                if p.name in ("root", "hips") or p.name in absolute or p.name in loc_bones:
                    p.keyframe_insert("location", frame=frame)

    return apply


def bake_actions(rig, animations, apply):
    """One action and NLA track per animation: {name: (frames, fn(u) -> pose)}, sampled every frame."""
    rig.animation_data_create()
    poses = {name: [fn(f / length) for f in range(length + 1)] for name, (length, fn) in animations.items()}
    loc_bones = {k[:-4] for frames in poses.values() for pose in frames for k in pose if k.endswith("_loc")}
    for name, frames in poses.items():
        act = bpy.data.actions.new(name)
        rig.animation_data.action = act
        for f, pose in enumerate(frames):
            apply(pose, f + 1, loc_bones)
        track = rig.animation_data.nla_tracks.new()
        track.name = name
        track.strips.new(name, 1, act)
        rig.animation_data.action = None
    apply({})


def report_slip(rig, animations, apply, speeds, feet):
    """Prints how far the planted feet slide in each gait clip: for every frame
    step, the foot nearest the ground should move back by speed / 30."""
    for name, speed in speeds.items():
        if name not in animations or speed <= 0:
            continue
        length, fn = animations[name]
        prev = None
        worst = total = 0.0
        n = 0
        for f in range(length + 1):
            apply(fn(f / length))
            bpy.context.view_layer.update()
            now = {b: (rig.pose.bones[b].tail.copy() if b.endswith("paw.L") or b.endswith("paw.R") else rig.pose.bones[b].head.copy()) for b in feet}
            if prev is not None:
                for b in feet:
                    # On the ground in both frames: low and not rising.
                    lo = min(v[b].z for v in (prev, now))
                    if max(prev[b].z, now[b].z) < lo + 0.004 and lo < feet[b] + 0.012:
                        slip = abs((now[b].y - prev[b].y) - speed / 30.0)
                        worst = max(worst, slip)
                        total += slip
                        n += 1
            prev = now
        print("slip %-6s %.2f m/s: mean %.1f mm, worst %.1f mm per frame over %d planted steps" % (
            name, speed, 1000 * total / max(n, 1), 1000 * worst, n))
    apply({})


def report_poses(body, animations, apply):
    """Prints how tall and long each animation stands at its start (the hitboxes are in PlatformEnemy.SIZES)."""
    for name, (length, fn) in animations.items():
        apply(fn(0.0))
        bpy.context.view_layer.update()
        ev = body.evaluated_get(bpy.context.evaluated_depsgraph_get())
        pts = np.array([(ev.matrix_world @ v.co)[:] for v in ev.data.vertices])
        print("pose %-7s height %.2f, front %.2f, back %.2f" % (name, pts[:, 2].max(), -pts[:, 1].min(), pts[:, 1].max()))
    apply({})


def export(path, rig, body, animations):
    """Writes the GLB: one skinned mesh, its texture as WebP (Godot extracts it beside the model)."""
    bpy.ops.object.select_all(action="DESELECT")
    rig.select_set(True)
    body.select_set(True)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_yup=True,
                              export_animations=True, export_animation_mode="NLA_TRACKS",
                              export_force_sampling=True, export_def_bones=True, export_optimize_animation_size=True,
                              export_apply=False, export_skins=True, export_image_format="WEBP",
                              export_image_quality=90, export_tangents=False, export_morph=False)
    print("wrote %s: %d tris, %d bones, %d bytes, animations %s" % (
        path, tris(body), len(rig.data.bones), os.path.getsize(path), ", ".join(animations)))
