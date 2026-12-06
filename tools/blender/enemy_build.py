"""Game model of a 2D-section enemy (vette, viking, draug, volve) from its AI-made parts.

Run:  blender -b --python tools/blender/enemy_build.py -- <kind> [sheet.png [anim,anim,...]] [--noexport]

In (art/generated/enemies/, made by tools/comfy/enemy_gen.py):
    <kind>_body_hi.glb                  Pixal3D model of the figure in a T-pose, without weapons
    <kind>_axe_hi.glb / volve_staff_hi.glb   the weapon
    <kind>_shield.png, draug_cape.png   pictures for the lathed shield and the cape sheet
Out:
    models/characters/enemy_<kind>.glb  one skinned mesh, one material, one 512 px texture, animations
    art/generated/enemies/<kind>_atlas.png
With `sheet.png` it also renders the named animations (default: all) as a strip
of poses seen as in the game (from the figure's right, turned a little to the
camera).

Steps: low-poly copy of each part with clean UVs, the AI texture baked onto
it, all tiles in one atlas; a simple humanoid skeleton fitted to the T-pose by
the mesh's own proportions (JOINTS below) and weighted by distance to the
bones; weapons, shield and cape follow their own bones only, so they stay
rigid. The animations are in enemy_anim.py.

Axes: the figure faces -Y (glTF/Godot +Z), its left is +X, up is +Z.
"""
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import enemy_common as C  # noqa: E402

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
EXPORT = "--noexport" not in argv
argv = [a for a in argv if not a.startswith("--")]
KIND = argv[0]
SHEET = argv[1] if len(argv) > 1 else ""
WHAT = argv[2].split(",") if len(argv) > 2 else []
ROOT = os.path.normpath(os.path.join(HERE, "..", ".."))
GEN = os.path.join(ROOT, "art", "generated", "enemies")
DST = os.path.join(ROOT, "models", "characters", "enemy_%s.glb" % KIND)
FPS = 30
WORK = 1024  # the atlas is put together at this size
FINAL = 512  # ... and shipped at this one

# Per kind: height in metres to the top of the T-posed mesh, triangles of the
# body, joints as fractions of the height (z for the spine and legs, |x| along
# the arms; the other coordinates are fitted to the mesh), atlas tiles
# (u0, v0, u1, v1) and how the bake is graded.
KINDS = {
    "vette": {
        "height": 1.5, "tris": 3600,
        "z": {"hips": 0.36, "spine": 0.47, "chest": 0.60, "neck": 0.775, "head": 0.81,
              "hip": 0.335, "knee": 0.17, "ankle": 0.045},
        "x": {"shoulder": 0.115, "elbow": 0.31, "wrist": 0.475},
        "tiles": {"body": (0, 0, 1, 1)},
        "grade": dict(gain=1.02, sat=0.8, contrast=1.08, sharpen=0.5, tint=(0.9, 1.0, 0.86)),
    },
    "viking": {
        "height": 1.86, "tris": 3900,
        "z": {"hips": 0.36, "spine": 0.47, "chest": 0.60, "neck": 0.79, "head": 0.83,
              "hip": 0.33, "knee": 0.18, "ankle": 0.05},
        "x": {"shoulder": 0.16, "elbow": 0.31, "wrist": 0.44},
        "tiles": {"body": (0, 0, 0.625, 1), "shield": (0.625, 0.625, 1, 1), "axe": (0.625, 0, 0.8125, 0.625)},
        "grade": dict(gain=0.98, sat=1.1, contrast=1.08, sharpen=0.5),
    },
    "draug": {
        "height": 1.84, "tris": 3600,
        "z": {"hips": 0.36, "spine": 0.46, "chest": 0.57, "neck": 0.745, "head": 0.78,
              "hip": 0.33, "knee": 0.18, "ankle": 0.05},
        "x": {"shoulder": 0.13, "elbow": 0.29, "wrist": 0.43},
        "tiles": {"body": (0, 0, 0.625, 1), "shield": (0.625, 0.625, 1, 1), "axe": (0.625, 0, 0.8125, 0.625),
                  "cape": (0.8125, 0, 1, 0.625)},
        "grade": dict(gain=1.05, sat=1.1, contrast=1.08, sharpen=0.5),
    },
    "volve": {
        "height": 1.66, "tris": 4200,
        "z": {"hips": 0.42, "spine": 0.52, "chest": 0.64, "neck": 0.80, "head": 0.83,
              "hip": 0.40, "knee": 0.22, "ankle": 0.05},
        "x": {"shoulder": 0.11, "elbow": 0.25, "wrist": 0.37},
        "tiles": {"body": (0, 0, 0.8125, 1), "staff": (0.8125, 0, 1, 1)},
        "grade": dict(gain=1.22, sat=1.12, contrast=1.06, sharpen=0.5),
    },
}
CFG = KINDS[KIND]
H = CFG["height"]
scene = C.init()
scene.render.fps = FPS
atlas = np.zeros((WORK, WORK, 3), np.float32)
atlas[:] = (0.25, 0.2, 0.15)

# --- Body ---------------------------------------------------------------------------
body_hi = C.load(os.path.join(GEN, KIND + "_body_hi.glb"), "body_hi")
v = C.co(body_hi)
v *= H / (v[:, 2].max() - v[:, 2].min())
v[:, 2] -= v[:, 2].min()
head = v[:, 2] > 0.85 * H  # the head (not the hands) says where the middle is
v[:, 0] -= (v[head, 0].max() + v[head, 0].min()) / 2
feet = v[:, 2] < 0.08 * H
v[:, 1] -= np.median(v[(v[:, 2] > 0.3 * H) & (v[:, 2] < 0.6 * H) & (np.abs(v[:, 0]) < 0.1 * H), 1])
C.set_co(body_hi, v)
C.emissive(body_hi)
ARM_X0 = CFG["x"]["shoulder"] * H * 1.25


def bands(c):
    """UV regions: head, chest, hips, upper and lower legs (left/right), arms (left/right, inner/outer)."""
    z, x = c[:, 2] / H, c[:, 0]
    zz = CFG["z"]
    arm = (np.abs(x) > ARM_X0) & (z > zz["spine"])
    part = np.where(arm, np.where(np.abs(x) > CFG["x"]["elbow"] * H, 1, 2),
                    np.where(z > zz["neck"], 3, np.where(z > zz["spine"], 4, np.where(
                        z > zz["hip"] - 0.03, 5, np.where(z > zz["knee"], 6, 7)))))
    sided = (part != 3) & (part != 4) & (part != 5) & (x < 0)
    return np.where(sided, part + 8, part)


body = C.lowpoly(body_hi, "body", CFG["tris"], min_faces=50, bands=bands)
print("body", C.tris(body), "tris")
px = C.bake(body_hi, body, WORK, 0.012 * H / 1.7, "bake_body")
C.paste(atlas, C.dilate(px, 32), CFG["tiles"]["body"], **CFG["grade"])
C.to_tile(body, CFG["tiles"]["body"])
bv = C.co(body)
parts = {"body": body}


def span(mask, axis):
    """Middle of the body's extent along `axis` among the vertices in `mask`."""
    if not mask.any():
        return 0.0
    return float(bv[mask, axis].min() + bv[mask, axis].max()) / 2


# --- Joints, fitted to the mesh --------------------------------------------------------
Z = {k: f * H for k, f in CFG["z"].items()}
X = {k: f * H for k, f in CFG["x"].items()}
J = {}
for name in ("hips", "spine", "chest", "neck", "head"):
    m = (np.abs(bv[:, 2] - Z[name]) < 0.025 * H) & (np.abs(bv[:, 0]) < 0.09 * H)
    J[name] = Vector((0.0, span(m, 1), Z[name]))
J["head_end"] = Vector((0.0, J["head"].y, H))
tip_x = float(np.abs(bv[:, 0]).max())
# The arms are straight and level in the T-pose: the hands say how high. (Sleeves
# and cloaks hang down from the upper arm, so the mesh there misleads.)
m = np.abs(bv[:, 0]) > X["wrist"]
arm_y, arm_z = float(np.median(bv[m, 1])), span(m, 2)
m = (np.abs(bv[:, 0] - X["shoulder"]) < 0.03 * H) & (bv[:, 2] > arm_z - 0.08 * H)
J["shoulder"] = Vector((X["shoulder"], (span(m, 1) + arm_y) / 2, arm_z))
J["elbow"] = Vector((X["elbow"], arm_y, arm_z))
J["wrist"] = Vector((X["wrist"], arm_y, arm_z))
J["hand_end"] = Vector((tip_x, arm_y, arm_z))
for name in ("hip", "knee", "ankle"):
    m = (np.abs(bv[:, 2] - Z[name]) < 0.02 * H) & (bv[:, 0] > 0.012 * H) & (bv[:, 0] < 0.3 * H)
    J[name] = Vector((span(m, 0), span(m, 1), Z[name]))
J["hip"].x = min(J["hip"].x, J["knee"].x + 0.02 * H) if KIND != "volve" else J["hip"].x
m = (bv[:, 2] < 0.035 * H) & (bv[:, 0] > 0.012 * H)
J["toe"] = Vector((J["ankle"].x, float(bv[m, 1].min()) if m.any() else J["ankle"].y - 0.1 * H, 0.0))
print("joints", {k: tuple(round(c, 3) for c in p) for k, p in J.items()})


def side(p, s):
    return Vector((s * p.x, p.y, p.z))


# --- Weapons, shield, cape ---------------------------------------------------------------
PROP_BONES = {}  # name: (head, tail, parent)
PARK = 3.0  # props are baked beside the body


def baked_prop(name, hi, target, extrusion, tile_name, shape):
    """Low-poly copy of the weapon `hi` (already upright at the origin), baked into its tile."""
    vv = C.co(hi)
    vv[:, 0] += PARK
    C.set_co(hi, vv)
    C.emissive(hi)
    low = C.lowpoly(hi, name, target, min_faces=10)
    px = C.bake(hi, low, WORK, extrusion, "bake_" + name)
    C.paste(atlas, C.dilate(px, 32), CFG["tiles"][tile_name], **CFG["grade"])
    C.to_tile(low, CFG["tiles"][tile_name])
    vv = C.co(low)
    vv[:, 0] -= PARK
    C.set_co(low, shape(vv))
    parts[name] = low
    print(name, C.tris(low), "tris")
    return low


def upright(hi):
    """Turns a long thin AI model so that its long axis is +Z, standing on z = 0, centred on its shaft."""
    vv = C.co(hi)
    c = vv.mean(axis=0)
    _, _, vt = np.linalg.svd(vv - c, full_matrices=False)
    axis = Vector(vt[0])
    if axis.z < 0:
        axis = -axis
    rot = np.array(axis.rotation_difference(Vector((0, 0, 1))).to_matrix())
    vv = (rot @ (vv - c).T).T
    return vv


hand_r = side((J["wrist"] + J["hand_end"]) / 2, -1)
hand_l = side((J["wrist"] + J["hand_end"]) / 2, 1)

if KIND in ("viking", "draug"):
    # The axe: handle upright first, the flat blade in the XZ plane with its edge to +X.
    axe_hi = C.load(os.path.join(GEN, KIND + "_axe_hi.glb"), "axe_hi")
    vv = upright(axe_hi)
    top = vv[vv[:, 2] > np.percentile(vv[:, 2], 70)]
    _, _, vt = np.linalg.svd(top[:, :2] - top[:, :2].mean(axis=0), full_matrices=False)
    ang = math.atan2(vt[0][1], vt[0][0])
    vv = (np.array(Matrix.Rotation(-ang, 3, "Z")) @ vv.T).T
    # The head is the wide end: it goes to the top.
    if np.ptp(vv[vv[:, 2] > np.percentile(vv[:, 2], 75), 0]) < np.ptp(vv[vv[:, 2] < np.percentile(vv[:, 2], 25), 0]):
        vv[:, 2] *= -1
        vv[:, 0] *= -1
    shaft = vv[vv[:, 2] < np.percentile(vv[:, 2], 40)]
    vv[:, 0] -= np.median(shaft[:, 0])
    vv[:, 1] -= np.median(shaft[:, 1])
    top = vv[vv[:, 2] > np.percentile(vv[:, 2], 70)]
    if top[:, 0].max() < -top[:, 0].min():
        vv[:, 0] *= -1
        vv[:, 1] *= -1
    AXE_LEN = 0.66
    GRIP = 0.2  # of the length, from the butt
    vv *= AXE_LEN / (vv[:, 2].max() - vv[:, 2].min())
    vv[:, 2] -= vv[:, 2].min()
    C.set_co(axe_hi, vv)

    def in_hand(a):
        # Carried: the handle points forward (-Y) from the fist, the edge down (-Z).
        out = np.empty_like(a)
        out[:, 0] = a[:, 1] + hand_r.x
        out[:, 1] = -(a[:, 2] - GRIP * AXE_LEN) + hand_r.y
        out[:, 2] = -a[:, 0] + hand_r.z
        return out

    baked_prop("axe", axe_hi, 420, 0.006, "axe", in_hand)
    PROP_BONES["axe"] = (hand_r, hand_r + Vector((0, -0.3, 0)), "hand.R")

    # The shield: turned on a lathe, the picture on its face. It is held by the grip
    # behind its boss in the left fist and follows that hand; like the axe it is
    # turned by the pose itself (it looks forward, -Y, at rest).
    RADIUS = 0.36 if KIND == "viking" else 0.34
    centre = Vector((hand_l.x, hand_l.y - 0.07, hand_l.z))
    prof = [(0.0, 0.08), (0.045, 0.072), (0.085, 0.048), (0.1, 0.026), (0.118, 0.016), (0.285, 0.006),
            (0.29, 0.018), (0.322, 0.018), (0.33, 0.004), (0.33, -0.014), (0.316, -0.022), (0.0, -0.01)]
    prof = [(r * RADIUS / 0.33, d) for r, d in prof]
    SEG = 20
    bm = bmesh.new()
    rings = []
    for r, d in prof:
        if r == 0.0:
            rings.append([bm.verts.new((0, -d, 0))])
        else:
            rings.append([bm.verts.new((r * math.cos(2 * math.pi * i / SEG), -d, r * math.sin(2 * math.pi * i / SEG)))
                          for i in range(SEG)])
    for a, b in zip(rings, rings[1:]):
        for i in range(SEG):
            j = (i + 1) % SEG
            if len(a) == 1:
                bm.faces.new((a[0], b[j], b[i]))
            elif len(b) == 1:
                bm.faces.new((a[i], a[j], b[0]))
            else:
                bm.faces.new((a[i], a[j], b[j], b[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    uv = bm.loops.layers.uv.new("UVMap")
    for f in bm.faces:
        back = f.calc_center_median().y > 0.008
        for l in f.loops:
            x, z = l.vert.co.x / RADIUS, l.vert.co.z / RADIUS
            # Seen from the front (-Y), +X is on the right of the picture. The
            # back shows a patch of plain planks from the face.
            l[uv].uv = (0.5 + 0.09 * x, 0.86 + 0.06 * z) if back else (0.5 + 0.5 * x, 0.5 + 0.5 * z)
    mesh = bpy.data.meshes.new("shield")
    bm.to_mesh(mesh)
    bm.free()
    for p in mesh.polygons:
        p.use_smooth = True
    shield = bpy.data.objects.new("shield", mesh)
    scene.collection.objects.link(shield)
    pic = C.load_rgb(os.path.join(GEN, KIND + "_shield.png"))
    ink = pic.min(axis=2) < 0.9
    ys, xs = np.where(ink)
    cx, cy = (xs.min() + xs.max()) / 2, (ys.min() + ys.max()) / 2
    rad = ((xs.max() - xs.min()) + (ys.max() - ys.min())) / 4 * 0.985
    crop = pic[max(int(round(cy - rad)), 0):int(round(cy + rad)), max(int(round(cx - rad)), 0):int(round(cx + rad))]
    hh, ww = crop.shape[:2]
    yy, xx = np.mgrid[0:hh, 0:ww]
    rr = np.hypot(xx - ww / 2, yy - hh / 2) / (ww / 2)
    buf = np.concatenate([crop, (rr < 0.985).astype(np.float32)[..., None]], axis=2)
    C.paste(atlas, C.dilate(buf, 64), CFG["tiles"]["shield"], gain=0.72 if KIND == "draug" else 0.85, sat=0.85 if KIND == "draug" else 1.0, contrast=1.05, sharpen=0.3)
    C.to_tile(shield, CFG["tiles"]["shield"])
    sv = C.co(shield)
    C.set_co(shield, sv + np.array(centre))
    parts["shield"] = shield
    PROP_BONES["shield"] = (centre, centre + Vector((0, 0, 0.2)), "hand.L")
    print("shield", C.tris(shield), "tris")

if KIND == "draug":
    # The cape: a ragged sheet hanging from the shoulders behind the body, on a chain of three bones.
    COLS, ROWS = 9, 9
    TOP, HEM = Z["neck"] - 0.01 * H, 0.2 * H
    HALF = 0.27

    def back_y(z, x):
        m = (np.abs(bv[:, 2] - z) < 0.05) & (np.abs(bv[:, 0] - x) < 0.08)
        return float(bv[m, 1].max()) if m.any() else -1.0

    rng = np.random.default_rng(3)
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    grid = []
    for r in range(ROWS):
        k = r / (ROWS - 1)
        z = TOP + (HEM - TOP) * k
        row = []
        for c in range(COLS):
            s = c / (COLS - 1) * 2 - 1
            x = s * HALF * (0.75 + 0.35 * k)
            y = max(back_y(max(z, Z["hips"]), x * 0.6), back_y(TOP - 0.1, 0.0) - 0.05) + 0.035 + 0.16 * k * k \
                + 0.025 * math.sin(c * 2.4) * k - 0.06 * (1 - k) * s * s
            zz = z + (0.0 if r < ROWS - 1 else (0.09 if c % 2 else -0.04) + rng.uniform(-0.03, 0.03))
            row.append((bm.verts.new((x, y, zz)), bm.verts.new((x, y - 0.012, zz)), (0.04 + 0.92 * c / (COLS - 1), 0.97 - 0.94 * k)))
        grid.append(row)
    for r in range(ROWS - 1):
        for c in range(COLS - 1):
            quad = (grid[r][c], grid[r][c + 1], grid[r + 1][c + 1], grid[r + 1][c])
            for layer, order in ((0, (0, 1, 2, 3)), (1, (3, 2, 1, 0))):
                f = bm.faces.new([quad[i][layer] for i in order])
                for l, i in zip(f.loops, order):
                    l[uv].uv = quad[i][2]
    mesh = bpy.data.meshes.new("cape")
    bm.to_mesh(mesh)
    bm.free()
    for p in mesh.polygons:
        p.use_smooth = True
    cape = bpy.data.objects.new("cape", mesh)
    scene.collection.objects.link(cape)
    pic = C.load_rgb(os.path.join(GEN, "draug_cape.png"))
    ink = pic.min(axis=2) < 0.85
    ys, xs = np.where(ink)
    x0, x1 = xs.min() + (xs.max() - xs.min()) * 0.12, xs.max() - (xs.max() - xs.min()) * 0.12
    y0, y1 = ys.min() + (ys.max() - ys.min()) * 0.2, ys.max() - (ys.max() - ys.min()) * 0.08
    crop = pic[int(y0):int(y1), int(x0):int(x1)]
    C.paste(atlas, crop, CFG["tiles"]["cape"], gain=1.0, sat=1.0, contrast=1.05)
    C.to_tile(cape, CFG["tiles"]["cape"])
    parts["cape"] = cape
    cy = back_y(TOP - 0.1, 0.0) + 0.03
    cz = [TOP, TOP + (HEM - TOP) * 0.33, TOP + (HEM - TOP) * 0.66, HEM]
    for i in range(3):
        PROP_BONES["cape%d" % (i + 1)] = (Vector((0, cy + 0.16 * (i / 3) ** 2, cz[i])),
                                         Vector((0, cy + 0.16 * ((i + 1) / 3) ** 2, cz[i + 1])),
                                         "chest" if i == 0 else "cape%d" % i)
    print("cape", C.tris(cape), "tris")

if KIND == "volve":
    # The staff: upright through the right hand, the crystal at the top.
    staff_hi = C.load(os.path.join(GEN, "volve_staff_hi.glb"), "staff_hi")
    vv = upright(staff_hi)
    # The crystal is the thick end.
    def girth(a):
        return np.ptp(a[:, 0]) + np.ptp(a[:, 1])
    if girth(vv[vv[:, 2] > np.percentile(vv[:, 2], 85)]) < girth(vv[vv[:, 2] < np.percentile(vv[:, 2], 15)]):
        vv[:, 2] *= -1
        vv[:, 0] *= -1
    STAFF_LEN = 1.9
    vv *= STAFF_LEN / (vv[:, 2].max() - vv[:, 2].min())
    vv[:, 2] -= vv[:, 2].min()
    mid = vv[(vv[:, 2] > 0.5 * STAFF_LEN) & (vv[:, 2] < 0.6 * STAFF_LEN)]
    vv[:, 0] -= np.median(mid[:, 0])
    vv[:, 1] -= np.median(mid[:, 1])
    C.set_co(staff_hi, vv)
    HOLD = 1.02  # the fist is this far up the staff
    foot = Vector((hand_r.x, hand_r.y, hand_r.z - HOLD))

    def in_fist(a):
        return a + np.array(foot)

    staff = baked_prop("staff", staff_hi, 520, 0.008, "staff", in_fist)
    sv = C.co(staff)
    thick = [np.ptp(sv[np.abs(sv[:, 2] - foot.z - z) < 0.04, 0]) if (np.abs(sv[:, 2] - foot.z - z) < 0.04).any() else 0
             for z in np.arange(0, STAFF_LEN, 0.02)]
    top = sv[sv[:, 2] > foot.z + STAFF_LEN * 0.84]
    crystal = Vector((float(np.median(top[:, 0])), float(np.median(top[:, 1])), foot.z + STAFF_LEN * 0.915))
    PROP_BONES["staff"] = (hand_r, hand_r + Vector((0, 0, 0.5)), "hand.R")  # it turns about the fist
    PROP_BONES["crystal"] = (crystal, crystal + Vector((0, 0, 0.1)), "staff")
    CRYSTAL_Z = foot.z + STAFF_LEN * 0.83

# --- Atlas and material -------------------------------------------------------------------
img = C.save_atlas(atlas, os.path.join(GEN, KIND + "_atlas.png"), FINAL)
mat = C.atlas_material("enemy_" + KIND, img)
for o in parts.values():
    o.data.materials.clear()
    o.data.materials.append(mat)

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
for name, (a, b, parent) in PROP_BONES.items():
    bone(name, a, b, parent)
bpy.ops.object.mode_set(mode="OBJECT")

# --- Skin weights -----------------------------------------------------------------------------
# By distance to the bones (see enemy_common.distance_weights), with limbs kept
# to their own side and the trunk, arms and head kept apart.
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
outer = np.abs(bv[:, 0:1]) > X["shoulder"] * 1.5
vz = bv[:, 2:3]


def keep_apart(dist):
    dist = np.where((bside != 0) & (vside != bside) & (np.abs(bv[:, 0:1]) > 0.012 * H), dist * 5.0, dist)
    # The trunk (inside the shoulders) does not follow the arms; the arms (outside)
    # do not follow the trunk; the legs and the head keep to their own ends.
    dist = np.where(is_arm & inner, dist * 4.0, dist)
    dist = np.where(~is_arm & outer & (vz > Z["chest" if KIND == "volve" else "spine"]), dist * 4.0, dist)
    dist = np.where(is_leg & (vz > Z["spine"]), dist * 4.0, dist)
    dist = np.where(is_head & (vz < Z["chest"]), dist * 3.0, dist)
    if KIND == "volve":
        # The robe hides her legs: the skirt hangs from the hips and sways a little with the legs.
        dist = np.where(is_leg, dist * 1.6, dist)
    return dist


edges = np.array([e.vertices[:] for e in body.data.edges])
C.assign_weights(body, names, C.distance_weights(bv, names, heads, tails, keep_apart, smooth_edges=edges))

for name, obj in parts.items():
    if name == "body":
        continue
    pv = C.co(obj)
    if name == "cape":
        chain = ["cape1", "cape2", "cape3"]
        zs = [PROP_BONES[c][0].z for c in chain] + [PROP_BONES["cape3"][1].z]
        gs = [obj.vertex_groups.new(name=c) for c in chain]
        for i, p in enumerate(pv):
            # Each bone carries the cloth below its head, blended in over 60 % of its length.
            w2 = min(1.0, max(0.0, (zs[1] - p[2]) / (0.6 * (zs[1] - zs[2]))))
            w3 = min(1.0, max(0.0, (zs[2] - p[2]) / (0.6 * (zs[2] - zs[3]))))
            for g, wt in zip(gs, (1.0 - w2, w2 * (1.0 - w3), w2 * w3)):
                if wt > 0.0:
                    g.add([i], wt, "REPLACE")
    elif name == "staff":
        g = obj.vertex_groups.new(name="staff")
        gc = obj.vertex_groups.new(name="crystal")
        up = pv[:, 2] > CRYSTAL_Z
        g.add([int(i) for i in np.nonzero(~up)[0]], 1.0, "REPLACE")
        gc.add([int(i) for i in np.nonzero(up)[0]], 1.0, "REPLACE")
    else:
        obj.vertex_groups.new(name=name).add(list(range(len(pv))), 1.0, "REPLACE")

# One mesh, one material.
bpy.ops.object.select_all(action="DESELECT")
for o in parts.values():
    o.select_set(True)
bpy.context.view_layer.objects.active = body
bpy.ops.object.join()
body.name = "enemy_" + KIND
body.data.name = "enemy_" + KIND
C.only(body)
bpy.ops.object.shade_smooth()
body.parent = rig
mod = body.modifiers.new("rig", "ARMATURE")
mod.object = rig
for o in list(scene.objects):
    if o not in (body, rig):
        bpy.data.objects.remove(o, do_unlink=True)

# --- Animations -------------------------------------------------------------------------------
pb = rig.pose.bones
apply = C.make_apply(rig, ("axe", "staff", "shield"))  # weapons and shield are posed in the rig's axes whatever the arm does
exec(compile(open(os.path.join(HERE, "enemy_anim.py"), encoding="utf-8").read(), "enemy_anim.py", "exec"))
ANIMATIONS = ANIMS[KIND]
C.bake_actions(rig, ANIMATIONS, apply)
C.report_poses(body, ANIMATIONS, apply)
C.report_slip(rig, ANIMATIONS, apply, SPEEDS, {"foot.L": J["ankle"].z, "foot.R": J["ankle"].z})
if EXPORT:
    C.export(DST, rig, body, ANIMATIONS)

# --- Pose sheet ---------------------------------------------------------------------------------
if SHEET:
    exec(compile(open(os.path.join(HERE, "enemy_sheet.py"), encoding="utf-8").read(), "enemy_sheet.py", "exec"))
    render_sheet(scene, rig, body, ANIMATIONS, WHAT or list(ANIMATIONS), SHEET, H, FPS,
                 per_row=int(os.environ.get("SHEET_COLS", "6")), front="--front" in sys.argv)

