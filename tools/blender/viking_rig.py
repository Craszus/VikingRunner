"""Stage 2 of the viking hero: skeleton, skin weights, animations, export.

Run:  blender -b art/generated/viking/viking_mesh.blend --python tools/blender/viking_rig.py -- out.glb [sheet.png [what]]

Takes the parts from viking_build.py (body, cape, shield, axe), joins them into
one skinned mesh with one material and writes models/characters/viking.glb with
the animations run, walk, idle, jump, slide, climb, attack(2, 3), hurt, and for the
2D sections crouch, crouch_walk, double_jump, fall, wall_slide, push (30 fps).
With `sheet.png` it also renders pose sheets: `what` is "poses" (rig test
poses) or a comma list of animation names.

Rig: 36 deform bones (root, hips, spine, chest, neck, head, beard, shoulders,
arms, hands, fingers, legs, feet, toes, 3 x 3 cape bones, shield, axe). The
legs are posed with IK control bones that are not exported; the exporter bakes
the result onto the deform bones.

Axes: the viking faces -Y (glTF +Z), his left is +X, up is +Z.
"""
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Quaternion, Vector

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
GEN = os.path.join(ROOT, "art", "generated", "viking")
DST = argv[0] if argv else os.path.join(ROOT, "models", "characters", "viking.glb")
SHEET = argv[1] if len(argv) > 1 else ""
WHAT = argv[2] if len(argv) > 2 else "poses"
FPS = 30

scene = bpy.context.scene
scene.render.fps = FPS
body, cape, shield, axe = (bpy.data.objects[n] for n in ("body", "cape", "shield", "axe"))


def only(obj):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj


def co(obj):
    a = np.empty(len(obj.data.vertices) * 3, np.float64)
    obj.data.vertices.foreach_get("co", a)
    return a.reshape(-1, 3)


# --- Skeleton ---------------------------------------------------------------------
# Joints measured on the model (metres).
SIDE = (("L", 1.0), ("R", -1.0))
ARM_Z, ARM_Y = 1.215, 0.02
LEG_X = 0.15
HIP, KNEE, ANKLE = (LEG_X - 0.01, 0.0, 0.80), (LEG_X, -0.015, 0.44), (LEG_X, 0.015, 0.09)
BALL, TOE = (LEG_X + 0.01, -0.15, 0.03), (LEG_X + 0.015, -0.27, 0.03)
CAPE_Z = (1.0, 0.78, 0.57, 0.36)
CAPE_X = {"L": 0.26, "C": 0.0, "R": -0.26}
AXE_GRIP = Vector((-0.865, 0.005, ARM_Z - 0.055))

only(body)
bpy.ops.object.armature_add(location=(0, 0, 0))
rig = bpy.context.active_object
rig.name = "rig"
rig.data.name = "rig"
bpy.ops.object.mode_set(mode="EDIT")
eb = rig.data.edit_bones
eb.remove(eb[0])


def bone(name, a, b, parent=None, connect=False, deform=True, roll_axis=None):
    e = eb.new(name)
    e.head, e.tail = Vector(a), Vector(b)
    if parent:
        e.parent = eb[parent]
        e.use_connect = connect
    e.use_deform = deform
    if roll_axis is not None:
        e.align_roll(Vector(roll_axis))
    return e


def mx(p, s):
    return (p[0] * s, p[1], p[2])


FWD = (0, -1, 0)
bone("root", (0, 0, 0), (0, 0, 0.2), roll_axis=FWD)
bone("hips", (0, 0, 0.82), (0, 0, 0.95), "root", roll_axis=FWD)
bone("spine", (0, 0, 0.95), (0, 0, 1.12), "hips", True, roll_axis=FWD)
bone("chest", (0, 0, 1.12), (0, 0, 1.36), "spine", True, roll_axis=FWD)
bone("neck", (0, 0, 1.36), (0, -0.01, 1.45), "chest", True, roll_axis=FWD)
bone("head", (0, -0.01, 1.45), (0, -0.01, 1.70), "neck", True, roll_axis=FWD)
bone("beard", (0, -0.17, 1.36), (0, -0.19, 1.14), "head", roll_axis=FWD)
for tag, s in SIDE:
    bone("shoulder." + tag, (0.05 * s, ARM_Y, 1.27), (0.235 * s, ARM_Y, 1.245), "chest", roll_axis=(0, 0, 1))
    bone("upper_arm." + tag, (0.235 * s, ARM_Y, 1.245), (0.52 * s, ARM_Y + 0.01, ARM_Z), "shoulder." + tag, True,
         roll_axis=(0, 0, 1))
    bone("forearm." + tag, (0.52 * s, ARM_Y + 0.01, ARM_Z), (0.755 * s, ARM_Y - 0.01, ARM_Z - 0.01),
         "upper_arm." + tag, True, roll_axis=(0, 0, 1))
    bone("hand." + tag, (0.755 * s, ARM_Y - 0.01, ARM_Z - 0.01), (0.845 * s, ARM_Y - 0.015, ARM_Z - 0.02),
         "forearm." + tag, True, roll_axis=(0, 0, 1))
    bone("fingers." + tag, (0.845 * s, ARM_Y - 0.015, ARM_Z - 0.02), (0.94 * s, ARM_Y - 0.015, ARM_Z - 0.035),
         "hand." + tag, True, roll_axis=(0, 0, 1))
    bone("thigh." + tag, mx(HIP, s), mx(KNEE, s), "hips", roll_axis=FWD)
    bone("shin." + tag, mx(KNEE, s), mx(ANKLE, s), "thigh." + tag, True, roll_axis=FWD)
    bone("foot." + tag, mx(ANKLE, s), mx(BALL, s), "shin." + tag, True, roll_axis=(0, 0, 1))
    bone("toe." + tag, mx(BALL, s), mx(TOE, s), "foot." + tag, True, roll_axis=(0, 0, 1))
    # Controls (not exported): the foot's target, and where the knee points.
    bone("ik_foot." + tag, mx(ANKLE, s), mx(BALL, s), "root", deform=False, roll_axis=(0, 0, 1))
    bone("ik_knee." + tag, (LEG_X * s, -1.2, 0.5), (LEG_X * s, -1.3, 0.5), "root", deform=False)
cape_y = {}
vc = co(cape)
for col, x in CAPE_X.items():
    pts = []
    for z in CAPE_Z:
        m = (np.abs(vc[:, 2] - z) < 0.08) & (np.abs(vc[:, 0] - x) < 0.1)
        pts.append((x * (1.0 + 0.5 * (CAPE_Z[0] - z)), float(vc[m, 1].mean()), z))
    for i in range(3):
        bone("cape_%s%d" % (col, i + 1), pts[i], pts[i + 1], "chest" if i == 0 else "cape_%s%d" % (col, i), i > 0,
             roll_axis=(0, 1, 0))
vs = co(shield)
sc = vs.mean(axis=0)
bone("shield", sc, sc + np.array((0, 0, 0.2)), "chest", roll_axis=(0, 1, 0))
bone("axe", AXE_GRIP, AXE_GRIP + Vector((0, -0.2, 0)), "hand.R", roll_axis=(0, 0, 1))
bpy.ops.object.mode_set(mode="OBJECT")

# --- The axe into the right hand ----------------------------------------------------
# Built upright (handle +Z, edge +X): in the T-pose it lies across the palm,
# head forward (-Y), edge away from the body (-X), so that it hangs edge-down
# when the arm does.
v = co(axe)
v[:, 2] -= 0.17  # the grip, on the leather wrap
M = np.array(((-1, 0, 0), (0, 0, -1), (0, -1, 0)), float).T  # columns: where X, Y, Z go
v = v @ M.T + np.array(AXE_GRIP)
axe.data.vertices.foreach_set("co", v.ravel())
axe.data.update()

# --- Skin weights ---------------------------------------------------------------------
BODY_BONES = [b.name for b in rig.data.bones
              if b.use_deform and not b.name.startswith(("cape", "shield", "axe", "root", "beard"))]
for b in rig.data.bones:
    b["was_deform"] = b.use_deform
    b.use_deform = b.name in BODY_BONES
bpy.ops.object.select_all(action="DESELECT")
body.select_set(True)
rig.select_set(True)
bpy.context.view_layer.objects.active = rig
bpy.ops.object.parent_set(type="ARMATURE_AUTO")
for b in rig.data.bones:
    b.use_deform = bool(b["was_deform"])

names = [b.name for b in rig.data.bones if b.use_deform]
index = {n: i for i, n in enumerate(names)}
vb = co(body)
nv = len(vb)
W = np.zeros((nv, len(names)))
gi = {g.index: index[g.name] for g in body.vertex_groups if g.name in index}
for vert in body.data.vertices:
    for g in vert.groups:
        if g.group in gi:
            W[vert.index, gi[g.group]] = g.weight
unweighted = int((W.sum(axis=1) < 1e-4).sum())
print("bone heat: %d of %d vertices without weights" % (unweighted, nv))

# Mesh neighbours, for smoothing.
edges = np.array([e.vertices[:] for e in body.data.edges])
adj = [[] for _ in range(nv)]
for a, b in edges:
    adj[a].append(b)
    adj[b].append(a)


def smooth(Wm, passes, mask=None, keep=0.5):
    for _ in range(passes):
        acc = np.zeros_like(Wm)
        np.add.at(acc, edges[:, 0], Wm[edges[:, 1]])
        np.add.at(acc, edges[:, 1], Wm[edges[:, 0]])
        deg = np.bincount(edges.ravel(), minlength=nv)[:, None].clip(1)
        new = keep * Wm + (1 - keep) * acc / deg
        if mask is not None:
            new[~mask] = Wm[~mask]
        Wm = new
    return Wm


# Vertices bone heat could not reach get their neighbours' weights.
for _ in range(30):
    miss = W.sum(axis=1) < 1e-4
    if not miss.any():
        break
    for i in np.where(miss)[0]:
        nb = [j for j in adj[i] if not miss[j]]
        if nb:
            W[i] = W[nb].mean(axis=0)
W /= W.sum(axis=1, keepdims=True).clip(1e-9)
W = smooth(W, 2)

# Colour at each vertex (from the atlas): the red hair and beard move with the head.
img = bpy.data.images["viking_atlas"]
aw, ah = img.size
apx = np.array(img.pixels[:], np.float32).reshape(ah, aw, 4)
vuv = np.zeros((nv, 2))
uvl = body.data.uv_layers[0].data
for loop in body.data.loops:
    vuv[loop.vertex_index] = uvl[loop.index].uv
rgb = apx[(vuv[:, 1] * ah).astype(int).clip(0, ah - 1), (vuv[:, 0] * aw).astype(int).clip(0, aw - 1), :3]
r, g, b_ = rgb[:, 0], rgb[:, 1], rgb[:, 2]
hair = (r > 0.25) & (r > 1.45 * g) & (g > 1.7 * b_)
hair = smooth(hair.astype(float)[:, None], 2)[:, 0] > 0.45
x, y, z = vb[:, 0], vb[:, 1], vb[:, 2]
centre = np.abs(x) < 0.26
H = index["head"]
# Head, helmet and horns: rigid. The neck blends into the chest under the collar.
rigid = centre & ((z > 1.47) | (hair & (z > 1.12)))
head_w = np.where(rigid, 1.0, 0.0)
neck_band = centre & ~rigid & (z > 1.40)
head_w = np.where(neck_band, np.clip((z - 1.40) / 0.07, 0, 1), head_w)
old = W.copy()
W = W * (1 - head_w)[:, None]
for n in ("head", "neck"):
    W[:, index[n]] = np.where(rigid, 0.0, W[:, index[n]])
W[:, H] += head_w
# The braid at the end of the beard swings on its own bone.
beard = rigid & hair & (y < -0.06) & (z < 1.40)
bw = np.clip((1.385 - z) / 0.16, 0, 1) ** 1.2 * beard
W[:, index["beard"]] = bw
W[:, H] -= np.minimum(bw, W[:, H])
W /= W.sum(axis=1, keepdims=True).clip(1e-9)
# Soften only the seam between the rigid part and the rest.
seam = np.zeros(nv, bool)
for a, b in edges:
    if rigid[a] != rigid[b]:
        seam[a] = seam[b] = True
seam &= ~rigid
W = smooth(W, 2, seam)

# The fingers close as one (a fist round the axe): beyond the knuckles they
# follow the finger bone alone.
for tag, sgn in SIDE:
    fw = np.clip((x * sgn - 0.835) / 0.04, 0, 1)
    fw = fw * fw * (3 - 2 * fw)
    W *= (1 - fw)[:, None]
    W[:, index["fingers." + tag]] += fw

# At most four bones per vertex.
order = np.argsort(-W, axis=1)
keep = np.zeros_like(W, bool)
np.put_along_axis(keep, order[:, :4], True, axis=1)
W = np.where(keep & (W > 0.02), W, 0.0)
W /= W.sum(axis=1, keepdims=True).clip(1e-9)

body.vertex_groups.clear()
groups = [body.vertex_groups.new(name=n) for n in names]
for j, grp in enumerate(groups):
    idx = np.where(W[:, j] > 0)[0]
    for i in idx:
        grp.add([int(i)], float(W[i, j]), "REPLACE")


def weights(obj, fn):
    """fn(vertex co) -> {bone: weight}"""
    obj.vertex_groups.clear()
    made = {}
    for vert in obj.data.vertices:
        ws = fn(vert.co)
        total = sum(ws.values())
        for n, w in ws.items():
            if w <= 0.0:
                continue
            if n not in made:
                made[n] = obj.vertex_groups.new(name=n)
            made[n].add([vert.index], w / total, "REPLACE")


def cape_weights(p):
    # Across: between the three chains. Down: chest at the top (under the
    # shield), then along the chain.
    xs = p.x / (1.0 + 0.5 * (CAPE_Z[0] - min(p.z, CAPE_Z[0])))
    u = max(-1.0, min(1.0, xs / CAPE_X["L"]))
    cols = {"C": 1.0 - abs(u), "L": max(u, 0.0), "R": max(-u, 0.0)}
    out = {}
    zs = (1.12,) + CAPE_Z[1:]  # where each bone has taken over fully
    t = [max(0.0, min(1.0, (zs[i] - p.z) / (zs[i] - zs[i + 1]))) for i in range(3)]
    t = [k * k * (3 - 2 * k) for k in t]
    rows = {0: 1.0 - t[0], 1: t[0] * (1.0 - t[1]), 2: t[1] * (1.0 - t[2]), 3: t[2]}
    out["chest"] = rows[0]
    for col, cw in cols.items():
        for i in (1, 2, 3):
            out["cape_%s%d" % (col, i)] = cw * rows[i]
    best = sorted(out.items(), key=lambda kv: -kv[1])[:4]
    return dict(best)


weights(cape, cape_weights)
weights(shield, lambda p: {"shield": 1.0})
weights(axe, lambda p: {"axe": 1.0})

# One mesh.
bpy.ops.object.select_all(action="DESELECT")
for o in (cape, shield, axe, body):
    o.select_set(True)
    if o.parent is None:
        o.parent = rig
    if not any(m.type == "ARMATURE" for m in o.modifiers):
        o.modifiers.new("rig", "ARMATURE").object = rig
bpy.context.view_layer.objects.active = body
bpy.ops.object.join()
body.name = "viking"
body.data.name = "viking"
for p in body.data.polygons:
    p.use_smooth = True

# --- Controls -----------------------------------------------------------------------
pb = rig.pose.bones
for p in pb:
    p.rotation_mode = "QUATERNION"
for tag, s in SIDE:
    c = pb["shin." + tag].constraints.new("IK")
    c.target = rig
    c.subtarget = "ik_foot." + tag
    c.pole_target = rig
    c.pole_subtarget = "ik_knee." + tag
    c.chain_count = 2
    c.use_stretch = False
    # Pole angle: so that the rest pose is the IK solution.
    c.pole_angle = math.radians(-90)
    c = pb["foot." + tag].constraints.new("COPY_ROTATION")
    c.target = rig
    c.subtarget = "ik_foot." + tag
    c.target_space = c.owner_space = "WORLD"
bpy.context.view_layer.update()
# Check the pole angle: the knee must stay where it is at rest.
dg = bpy.context.evaluated_depsgraph_get()
for tag, s in SIDE:
    best = None
    for ang in (-90, 90, 0, 180):
        pb["shin." + tag].constraints["IK"].pole_angle = math.radians(ang)
        bpy.context.view_layer.update()
        err = (pb["shin." + tag].head - Vector(mx(KNEE, s))).length
        if best is None or err < best[0]:
            best = (err, ang)
    pb["shin." + tag].constraints["IK"].pole_angle = math.radians(best[1])
    print("pole", tag, best)
bpy.context.view_layer.update()

REST = {p.name: p.bone.matrix_local.to_3x3() for p in pb}
REST_HEAD = {p.name: p.bone.head_local.copy() for p in pb}


def rx(d):
    return Matrix.Rotation(math.radians(d), 3, "X")


def ry(d):
    return Matrix.Rotation(math.radians(d), 3, "Y")


def rz(d):
    return Matrix.Rotation(math.radians(d), 3, "Z")


def compose(*rots):
    """Rotations about the rig's axes, the first one applied first."""
    m = Matrix.Identity(3)
    for r_ in rots:
        m = r_ @ m
    return m


def apply(pose, frame=None):
    """pose: {bone: 3x3 rotation in rig axes (relative to the parent), or
    (rotation, offset in rig axes)}. Bones that are not named rest."""
    for p in pb:
        v_ = pose.get(p.name)
        rot, off = (v_ if isinstance(v_, tuple) else (v_, None)) if v_ is not None else (None, None)
        rest3 = REST[p.name]
        q = (rest3.inverted() @ rot @ rest3).to_quaternion() if rot is not None else Quaternion()
        p.rotation_quaternion = q
        p.location = rest3.inverted() @ Vector(off) if off is not None else Vector()
        if frame is not None:
            p.keyframe_insert("rotation_quaternion", frame=frame)
            if off is not None or p.name in ("hips", "root") or p.name.startswith("ik_"):
                p.keyframe_insert("location", frame=frame)


exec(compile(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "viking_anim.py"), encoding="utf-8").read(),
             "viking_anim.py", "exec"))

# --- Export -------------------------------------------------------------------------
rig.animation_data_create()
for name, (length, fn) in ANIMATIONS.items():
    act = bpy.data.actions.new(name)
    rig.animation_data.action = act
    for f in range(length + 1):
        apply(fn(f / FPS, f / length), f + 1)
    track = rig.animation_data.nla_tracks.new()
    track.name = name
    track.strips.new(name, 1, act)
    rig.animation_data.action = None
apply({})

tri = sum(len(p.vertices) - 2 for p in body.data.polygons)
bpy.ops.object.select_all(action="DESELECT")
rig.select_set(True)
body.select_set(True)
if not SHEET or WHAT != "poses":
    bpy.ops.export_scene.gltf(filepath=DST, export_format="GLB", use_selection=True, export_yup=True,
                              export_animations=True, export_animation_mode="NLA_TRACKS",
                              export_force_sampling=True, export_def_bones=True, export_optimize_animation_size=False,
                              export_apply=False, export_skins=True, export_image_format="AUTO",
                              export_tangents=False, export_morph=False)
    print("wrote %s: %d tris, %d deform bones, animations %s" % (
        DST, tri, sum(1 for b in rig.data.bones if b.use_deform), ", ".join(ANIMATIONS)))
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(GEN, "viking_rigged.blend"))

# --- Pose sheets ----------------------------------------------------------------------
if SHEET:
    scene.render.engine = "BLENDER_EEVEE"
    R = int(os.environ.get("SHEET_R", "384"))
    scene.render.resolution_x = scene.render.resolution_y = R
    scene.view_settings.view_transform = "Standard"
    world = bpy.data.worlds.new("w")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.9, 0.9, 0.92, 1)
    world.node_tree.nodes["Background"].inputs[1].default_value = 0.9
    scene.world = world
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = 2.5
    scene.collection.objects.link(cam)
    scene.camera = cam
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 1.5
    scene.collection.objects.link(sun)
    floor = bpy.data.objects.new("floor", bpy.data.meshes.new("floor"))
    bm = bmesh.new()
    bmesh.ops.create_grid(bm, x_segments=1, y_segments=1, size=3.0)
    bm.to_mesh(floor.data)
    scene.collection.objects.link(floor)
    VIEWS = {"side": 90, "back": 180, "front": 0, "q": 135, "fq": 40}

    def shoot(path, angle):
        a = math.radians(angle)
        d = Vector((math.sin(a), -math.cos(a), 0.12))
        cam.location = Vector((0, 0, 0.95)) + d * 8
        cam.rotation_euler = (math.radians(90) - math.asin(0.12 / d.length), 0, a)
        sun.rotation_euler = (math.radians(50), 0, a + math.radians(25))
        scene.render.filepath = path
        bpy.ops.render.render(write_still=True)
        im = bpy.data.images.load(path)
        px = np.array(im.pixels[:], np.float32).reshape(R, R, 4)
        bpy.data.images.remove(im)
        os.remove(path)
        return px

    def save(rows, path):
        sheet = np.concatenate([np.concatenate(r_, axis=1) for r_ in rows[::-1]], axis=0)
        out = bpy.data.images.new("sheet", sheet.shape[1], sheet.shape[0])
        out.pixels.foreach_set(sheet.ravel())
        out.filepath_raw = path
        out.file_format = "PNG"
        out.save()
        print("sheet", path)

    for t in rig.animation_data.nla_tracks:
        t.mute = True
    if WHAT == "poses":
        rows = []
        for view in ("front", "side", "back"):
            row = []
            for name, pose in TEST_POSES.items():
                rig.animation_data.action = None
                apply(pose)
                bpy.context.view_layer.update()
                row.append(shoot(SHEET + ".tmp.png", VIEWS[view]))
            rows.append(row)
        save(rows, SHEET)
    else:
        for name in WHAT.split(","):
            length, fn = ANIMATIONS[name]
            rig.animation_data.action = bpy.data.actions[name]
            n = 6
            frames = [1 + round(i * length / n) for i in range(n)] if name in LOOPS else \
                     [1 + round(i * length / (n - 1)) for i in range(n)]
            rows = []
            for view in ("side", "q", "back"):
                row = []
                for f in frames:
                    scene.frame_set(f)
                    row.append(shoot(SHEET + ".tmp.png", VIEWS[view]))
                rows.append(row)
            save(rows, SHEET.replace(".png", "_%s.png" % name))
