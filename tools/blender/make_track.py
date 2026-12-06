"""Builds the pieces of the runner's track and what stands right around it.

Run:  blender -b --python tools/blender/make_track.py
Writes models/track/*.glb and textures/track_wood.png.

The look (docs/references/runner_*.jpg): chunky weathered timber, planks laid
across the road with worn light edges, rope rails on posts, trestles down to
the fjord, rock with turf on top, turf-roofed houses.

Every piece has ONE surface, drawn in Godot (scripts/track/track_art.gd) with
one shared material: textures/track_wood.png times the vertex colour. The
texture is painted wood grain (along U, 4 m per tile) below v = 0.86 and plain
white above v = 0.9, where rope, rock and turf put their UVs. Vertex colours
are written as sRGB numbers; the shader turns them linear.

Blender is Z up; the glTF export makes it Godot's Y up, and Blender +Y becomes
Godot -Z, the way the runner runs. Sizes are metres and exact where the game
depends on them (see the piece docstrings).
"""
import math
import os
import random

import bmesh
import bpy
import numpy as np

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "models", "track")
TEX = os.path.join(ROOT, "textures")

# sRGB tints; the wood texture is about 0.8 bright, so these are a bit high.
PLANK = (0.86, 0.78, 0.70)
TIMBER = (0.62, 0.52, 0.44)
TIMBER_DARK = (0.47, 0.38, 0.33)
ROPE = (0.80, 0.66, 0.42)
ROPE_DARK = (0.60, 0.47, 0.28)
ROCK = (0.57, 0.54, 0.50)
ROCK_WARM = (0.72, 0.68, 0.62)
ROCK_DARK = (0.43, 0.41, 0.40)
TURF = (0.44, 0.52, 0.26)
TURF_LIGHT = (0.60, 0.62, 0.30)
TURF_DARK = (0.30, 0.40, 0.24)
PINE = (0.17, 0.36, 0.27)
PINE_LIGHT = (0.33, 0.52, 0.30)
SNOW = (0.97, 0.96, 1.0)
HAZE = (0.62, 0.68, 0.80)
WHITE_UV = (0.5, 0.95)
U_PER_M = 0.25
V_PER_M = 0.5
V_WOOD = 0.84

rnd = random.Random(11)


def V(*a):
    return np.array(a, float)


def unit(v):
    n = np.linalg.norm(v)
    return v / n if n > 1e-9 else v


def mul(rgb, k):
    return tuple(min(1.0, max(0.0, c * k)) for c in rgb)


def mix(a, b, t):
    return tuple(x + (y - x) * t for x, y in zip(a, b))


def vary(rgb, amount=0.08):
    """A little lighter or darker, and warmer or cooler."""
    k = 1.0 + rnd.uniform(-amount, amount)
    w = rnd.uniform(-amount, amount) * 0.4
    return (min(1, rgb[0] * (k + w)), min(1, rgb[1] * k), min(1, rgb[2] * (k - w)))


class Mesh:
    def __init__(self):
        self.verts = []
        self.faces = []
        self.uvs = []
        self.cols = []
        self.smooth = []

    def face(self, pts, cols, uvs=None, away=None, smooth=False):
        """A triangle or quad. `away`: a point the face must look away from."""
        pts = [np.asarray(p, float) for p in pts]
        if not isinstance(cols, list):
            cols = [cols] * len(pts)
        if uvs is None:
            uvs = [WHITE_UV] * len(pts)
        if away is not None:
            n = np.cross(pts[1] - pts[0], pts[2] - pts[0])
            c = sum(pts) / len(pts)
            if np.dot(n, c - np.asarray(away, float)) < 0:
                pts, uvs, cols = pts[::-1], uvs[::-1], cols[::-1]
        i = len(self.verts)
        self.verts += [tuple(p) for p in pts]
        self.faces.append(list(range(i, i + len(pts))))
        self.uvs.append(list(uvs))
        self.cols.append(list(cols))
        self.smooth.append(smooth)

    def haze(self, z_top, z_bottom, amount, colour=HAZE):
        """Fades to the colour of the air lower down (the foot of a trestle)."""
        for f, cols in zip(self.faces, self.cols):
            for k, vi in enumerate(f):
                t = (z_top - self.verts[vi][2]) / (z_top - z_bottom)
                t = min(1.0, max(0.0, t)) * amount
                cols[k] = mix(cols[k], colour, t)

    def tris(self):
        return sum(len(f) - 2 for f in self.faces)


def _shade(normal):
    """Painted light: tops catch the sun, undersides are dark."""
    z = normal[2]
    return 1.12 if z > 0.5 else (0.6 if z < -0.5 else 0.88 + 0.08 * normal[0])


def beam(m, p0, p1, w, h, tint, up=(0, 0, 1), seg=2.5, jit=0.015, ends=0.82, caps=True):
    """A squared timber from p0 to p1: w across, h along `up`. Hewn by hand:
    the corners wander a little, and the colour changes along it."""
    p0, p1 = V(*p0), V(*p1)
    d = p1 - p0
    length = np.linalg.norm(d)
    d = d / length
    side = np.cross(d, V(*up))
    if np.linalg.norm(side) < 1e-6:
        side = V(1, 0, 0)
    side = unit(side)
    upv = np.cross(side, d)
    n = max(1, round(length / seg))
    rings = []
    for i in range(n + 1):
        c = p0 + d * length * i / n
        k = rnd.uniform(0.86, 1.08) * (ends if i in (0, n) and n > 1 else 1.0)
        ring = [c + side * (sx * w / 2 + rnd.uniform(-jit, jit)) + upv * (sz * h / 2 + rnd.uniform(-jit, jit))
                for sx, sz in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
        rings.append((ring, k, length * i / n, c))
    u0 = rnd.random()
    span = max(w, h) * V_PER_M
    v0 = rnd.uniform(0.02, max(0.03, V_WOOD - span))
    span = min(span, V_WOOD - v0)
    for (ra, ka, la, ca), (rb, kb, lb, cb) in zip(rings, rings[1:]):
        mid = (ca + cb) / 2
        for j in range(4):
            j2 = (j + 1) % 4
            pts = [ra[j], ra[j2], rb[j2], rb[j]]
            nrm = unit(sum(pts) / 4 - mid)
            s = _shade(nrm)
            uv = [(u0 + la * U_PER_M, v0), (u0 + la * U_PER_M, v0 + span),
                  (u0 + lb * U_PER_M, v0 + span), (u0 + lb * U_PER_M, v0)]
            m.face(pts, [mul(tint, s * ka)] * 2 + [mul(tint, s * kb)] * 2, uv, away=mid)
    if caps:
        centre = (p0 + p1) / 2
        for ring, k, _l, _c in (rings[0], rings[-1]):
            uv = [(u0, v0), (u0 + 0.03, v0), (u0 + 0.03, v0 + 0.05), (u0, v0 + 0.05)]
            m.face(ring, mul(tint, 0.95 * _shade(unit(ring[0] - centre)) / 0.88), uv, away=centre)


def pole(m, pts, radii, tint, sides=7, wood=True, smooth=True, cap_ends=True, stripes=0.0):
    """A round pole or rope through the points."""
    pts = [V(*p) for p in pts]
    if not isinstance(radii, (list, tuple)):
        radii = [radii] * len(pts)
    rings = []
    run = 0.0
    u0, v0 = rnd.random(), rnd.uniform(0.05, 0.4)
    for i, p in enumerate(pts):
        a = pts[max(i - 1, 0)]
        b = pts[min(i + 1, len(pts) - 1)]
        d = unit(b - a)
        ref = V(0, 0, 1) if abs(d[2]) < 0.9 else V(1, 0, 0)
        sx = unit(np.cross(d, ref))
        sy = np.cross(sx, d)
        if i > 0:
            run += np.linalg.norm(p - pts[i - 1])
        ring = [p + (sx * math.cos(math.tau * k / sides) + sy * math.sin(math.tau * k / sides)) * radii[i]
                for k in range(sides)]
        k_col = rnd.uniform(0.9, 1.08) * (1.0 - stripes * (i % 2))
        rings.append((ring, run, k_col, p))
    for (ra, la, ka, ca), (rb, lb, kb, cb) in zip(rings, rings[1:]):
        for k in range(sides):
            k2 = (k + 1) % sides
            pts4 = [ra[k], ra[k2], rb[k2], rb[k]]
            nrm = unit(sum(pts4) / 4 - (ca + cb) / 2)
            s = 0.8 + 0.25 * max(0.0, nrm[2]) + 0.1 * nrm[0]
            if wood:
                uv = [(u0 + la * U_PER_M, v0 + 0.4 * k / sides), (u0 + la * U_PER_M, v0 + 0.4 * (k + 1) / sides),
                      (u0 + lb * U_PER_M, v0 + 0.4 * (k + 1) / sides), (u0 + lb * U_PER_M, v0 + 0.4 * k / sides)]
            else:
                uv = None
            m.face(pts4, [mul(tint, s * ka)] * 2 + [mul(tint, s * kb)] * 2, uv, away=(ca + cb) / 2, smooth=smooth)
    if cap_ends:
        mid = sum(pts) / len(pts)
        for ring, _l, k, c in (rings[0], rings[-1]):
            for i in range(sides):
                m.face([c, ring[i], ring[(i + 1) % sides]], mul(tint, 1.0 * k),
                       [(u0, v0)] * 3 if wood else None, away=mid)


# Made rounder and painted by make_env.py since; still built here so the
# random numbers the later pieces draw stay the same, but not written.
SUPERSEDED = ("trestle", "trestle_narrow", "cliff", "rock", "pine", "pine_far")


def export(name, m, merge=True):
    if name in SUPERSEDED and not os.environ.get("MAKE_ENV"):
        print("skipped %s (see make_env.py)" % name)
        return
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    for me in list(bpy.data.meshes):
        bpy.data.meshes.remove(me)
    me = bpy.data.meshes.new(name)
    me.from_pydata(m.verts, [], m.faces)
    uv = me.uv_layers.new(name="UVMap")
    col = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
    li = 0
    for fi, poly in enumerate(me.polygons):
        poly.use_smooth = m.smooth[fi]
        for k in range(len(m.faces[fi])):
            uv.data[li].uv = m.uvs[fi][k]
            col.data[li].color = (*m.cols[fi][k], 1.0)
            li += 1
    me.color_attributes.active_color = col
    me.color_attributes.render_color_index = 0
    if merge:
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
        bm.to_mesh(me)
        bm.free()
    obj = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(obj)
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    path = os.path.join(OUT, name + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_format="GLB", export_yup=True,
                              export_apply=True, export_materials="NONE", export_vertex_color="ACTIVE",
                              export_active_vertex_color_when_no_material=True, export_normals=True,
                              export_texcoords=True)
    print("wrote %s (%d tris)" % (path, m.tris()))


# --- Deck -----------------------------------------------------------------

PLANK_LENGTH = 2.4
PLANK_WIDTH = 0.66
PLANK_THICK = 0.12


def plank():
    """One deck plank across a lane: 2.4 m (x) by 0.66 m (y), 0.12 thick, the
    top at z = 0 and the origin in the middle of the top. Godot scales x to
    the lane and shifts the UV per copy, so no two show the same grain."""
    m = Mesh()
    hl, hw, c = PLANK_LENGTH / 2, PLANK_WIDTH / 2, 0.03
    # The saw did not cut square: each corner sits a little off.
    corners = [(-hl, -hw + 0.03), (hl - 0.05, -hw), (hl, hw - 0.04), (-hl + 0.035, hw - 0.008)]
    top = [V(x - math.copysign(c, x), y - math.copysign(c, y), 0.0) for x, y in corners]
    rim = [V(x, y, -c) for x, y in corners]
    low = [V(x, y, -PLANK_THICK) for x, y in corners]
    v_base = 0.5

    def uv(p):
        return ((p[0] + hl) * U_PER_M, v_base + (p[1] + hw) * V_PER_M)

    m.face(top, [mul(PLANK, k) for k in (1.0, 0.97, 1.03, 0.98)], [uv(p) for p in top], away=(0, 0, -1))
    for i in range(4):
        j = (i + 1) % 4
        end = i in (1, 3)
        # Worn, sun-bleached edges; dark sides in the gaps between planks.
        m.face([top[i], top[j], rim[j], rim[i]], mul(PLANK, 1.16 if not end else 1.08),
               [uv(top[i]), uv(top[j]), uv(rim[j]), uv(rim[i])], away=(0, 0, -0.06))
        m.face([rim[i], rim[j], low[j], low[i]], mul(PLANK, 0.5 if not end else 0.74),
               [uv(top[i]), uv(top[j]), uv(rim[j]), uv(rim[i])], away=(0, 0, -0.06))
    export("plank", m)


def stringer():
    """A beam under the deck, 4 m along +Y from the origin; its top (z = 0)
    goes under the planks. Godot stretches it to the next point of the curve."""
    m = Mesh()
    beam(m, (0, 0, -0.15), (0, 4.0, -0.15), 0.24, 0.3, TIMBER_DARK, seg=4.0, ends=1.0, caps=False)
    export("stringer", m)


def cross_beam():
    """A dark beam across one lane (2.4 m): the edge of a hole in the road."""
    m = Mesh()
    beam(m, (-1.2, 0, -0.2), (1.2, 0, -0.2), 0.3, 0.26, mul(TIMBER_DARK, 0.8), up=(0, 0, 1), seg=1.2)
    export("cross_beam", m)


# --- Supports -------------------------------------------------------------

def _trestle(m, half, height, legs, batter, tier, top=-0.42):
    """A timber bent: cap beam, legs (the outer ones lean out), girts and
    cross braces down to the water."""
    cap_h = 0.5
    beam(m, (-half - 0.6, 0, top - cap_h / 2), (half + 0.6, 0, top - cap_h / 2), 0.62, cap_h, TIMBER, seg=4.0)
    z0 = top - cap_h
    z1 = -height

    def leg_x(x, z):
        return x + math.copysign(batter, x) * (z0 - z) if abs(x) > half * 0.6 else x

    for x in legs:
        beam(m, (x, 0, z0), (leg_x(x, z1), 0, z1), 0.62, 0.62, vary(TIMBER, 0.06), up=(0, 1, 0), seg=14.0, jit=0.03)
    outer = max(legs)
    z = z0 - 1.6
    flip = 1
    while z - tier > z1 + 1.0:
        za, zb = z, z - tier
        xa, xb = leg_x(outer, za), leg_x(outer, zb)
        beam(m, (-xa - 0.5, 0.4, za), (xa + 0.5, 0.4, za), 0.26, 0.46, vary(TIMBER_DARK), up=(0, 0, 1), seg=40.0)
        beam(m, (-xa * flip, -0.4, za - 0.3), (xb * flip, -0.4, zb + 0.3), 0.24, 0.42, vary(TIMBER_DARK),
             up=(0, 1, 0), seg=40.0)
        beam(m, (xa * flip, 0.42, za - 0.3), (-xb * flip, 0.42, zb + 0.3), 0.24, 0.42, vary(TIMBER_DARK),
             up=(0, 1, 0), seg=40.0)
        z -= tier
        flip = -flip
    xa = leg_x(outer, z)
    beam(m, (-xa - 0.5, 0.4, z), (xa + 0.5, 0.4, z), 0.26, 0.46, vary(TIMBER_DARK), seg=40.0)
    # Knee braces along the road, up to the beams under the deck.
    for x in (-outer, outer):
        for way in (-1, 1):
            beam(m, (x, way * 0.15, z0 - 2.6), (x, way * 2.6, top - 0.05), 0.3, 0.36, vary(TIMBER_DARK),
                 up=(1, 0, 0), seg=4.0)
    m.haze(-5.0, -height, 0.6)


def trestle():
    """Under the full road (7.5 m): 40 m tall, the deck top at z = 0."""
    m = Mesh()
    _trestle(m, 3.75, 40.0, (-3.2, -1.1, 1.1, 3.2), 0.07, 7.6)
    export("trestle", m)


def trestle_narrow():
    """Under one lane on its own (2.5 m)."""
    m = Mesh()
    _trestle(m, 1.25, 40.0, (-0.95, 0.95), 0.045, 7.4)
    export("trestle_narrow", m)


def frame():
    """Legs under the high route: 2.3 m wide, 1 m high (Godot scales the
    height), the top at z = 0."""
    m = Mesh()
    beam(m, (-1.25, 0, -0.06), (1.25, 0, -0.06), 0.3, 0.12, TIMBER, seg=1.3)
    for x in (-1.0, 1.0):
        beam(m, (x, 0, -0.12), (x, 0, -1.0), 0.24, 0.24, vary(TIMBER), up=(0, 1, 0), seg=1.0, ends=1.0)
    beam(m, (-1.0, 0.02, -0.2), (1.0, 0.02, -0.95), 0.08, 0.14, TIMBER_DARK, up=(0, 1, 0), seg=3.0)
    export("frame", m)


# --- Rails ----------------------------------------------------------------

RAIL_HEIGHT = 0.95
RAIL_SPAN = 5.0


def rail_post():
    """A post on the edge of the deck, the origin on the deck edge at deck
    height: it reaches 0.6 m down the side and 1.1 m up, with rope wound
    round where the rail rope is tied (z = 0.95)."""
    m = Mesh()
    beam(m, (0, 0, -0.6), (0, 0, 1.02), 0.27, 0.27, TIMBER, up=(0, 1, 0), seg=1.7, jit=0.02, caps=False)
    # A cut top, lighter end grain.
    t = 0.135
    ring = [V(-t, -t, 1.02), V(t, -t, 1.02), V(t, t, 1.02), V(-t, t, 1.02)]
    tip = [V(x * 0.55, y * 0.55, 1.1) for x, y, _ in ring]
    for i in range(4):
        j = (i + 1) % 4
        m.face([ring[i], ring[j], tip[j], tip[i]], mul(TIMBER, 1.2), [(0.1, 0.1)] * 4, away=(0, 0, 1.0))
    m.face(tip, mul(PLANK, 1.05), [(0.1, 0.1), (0.13, 0.1), (0.13, 0.13), (0.1, 0.13)], away=(0, 0, 0))
    # Rope wound round it: a thick collar in two turns.
    for k, z in enumerate((0.82, 0.92)):
        ring_lo = [V(0.215 * math.cos(math.tau * i / 6), 0.215 * math.sin(math.tau * i / 6), z) for i in range(6)]
        ring_hi = [p + V(0, 0, 0.1) for p in ring_lo]
        for i in range(6):
            j = (i + 1) % 6
            tone = mul(ROPE, (1.0 if k else 0.84) * (0.92 + 0.16 * (i % 2)))
            m.face([ring_lo[i], ring_lo[j], ring_hi[j], ring_hi[i]], tone, away=(0, 0, z))
    top = [V(0.215 * math.cos(math.tau * i / 6), 0.215 * math.sin(math.tau * i / 6), 1.02) for i in range(6)]
    m.face(top, mul(ROPE, 1.08), away=(0, 0, 0))
    export("rail_post", m)


def rope():
    """The rail rope: hangs from (0, 0, 0) to (0, 5, 0), sagging 0.32 m.
    Godot stretches it between two post tops."""
    m = Mesh()
    n = 5
    pts = []
    for i in range(n + 1):
        t = i / n
        pts.append((0, RAIL_SPAN * t, -0.32 * 4 * t * (1 - t)))
    pole(m, pts, 0.055, ROPE, sides=4, wood=False, cap_ends=False, stripes=0.2)
    export("rope", m)


# --- Land -----------------------------------------------------------------

def _blob(angle, power=3.2):
    """Radius of a rounded square at this angle."""
    c, s = abs(math.cos(angle)), abs(math.sin(angle))
    return (c ** power + s ** power) ** (-1.0 / power)


def cliff():
    """A crag with turf on top: the top is level at z = 0 and about
    2 m by 2 m (-1..1); Godot scales x and y to the ground it needs. 46 m
    tall, widening towards the water."""
    m = Mesh()
    sides = 14
    levels = [(0.0, 1.0, "turf"), (-0.7, 1.05, "turf"), (-2.4, 0.95, "rock"), (-7.0, 0.84, "rock"),
              (-13.0, 0.98, "rock"), (-15.0, 1.08, "rock"), (-24.0, 1.0, "rock"), (-33.0, 1.28, "rock"),
              (-46.0, 1.5, "rock")]
    rings = []
    for li, (z, r, _kind) in enumerate(levels):
        ring = []
        for k in range(sides):
            a = math.tau * (k + (0.5 if li % 2 else 0.0)) / sides
            rr = r * _blob(a) * (1.0 + (rnd.uniform(-0.12, 0.12) if li > 1 else rnd.uniform(-0.03, 0.03)))
            ring.append(V(rr * math.cos(a), rr * math.sin(a), z + (rnd.uniform(-1.2, 1.2) if li > 1 else 0.0)))
        rings.append(ring)
    for li in range(len(levels) - 1):
        ra, rb = rings[li], rings[li + 1]
        kind = levels[li][2]
        for k in range(sides):
            k2 = (k + 1) % sides
            # Two triangles per quad, each its own tone: facets of rock.
            for tri in ((ra[k], ra[k2], rb[k]), (ra[k2], rb[k2], rb[k])):
                if kind == "turf":
                    colour = vary(TURF_DARK if li == 1 else TURF, 0.1)
                else:
                    nrm = unit(np.cross(tri[1] - tri[0], tri[2] - tri[0]))
                    lit = abs(nrm[2])
                    colour = vary(mix(ROCK, ROCK_WARM, min(1.0, lit * 1.6)) if rnd.random() > 0.25
                                  else ROCK_DARK, 0.1)
                m.face(list(tri), colour, away=(0, 0, tri[0][2] - 4.0))
    # The top: turf in patches.
    inner = [V(p[0] * 0.55 + rnd.uniform(-0.06, 0.06), p[1] * 0.55 + rnd.uniform(-0.06, 0.06), 0.0) for p in rings[0]]
    for k in range(sides):
        k2 = (k + 1) % sides
        m.face([rings[0][k], rings[0][k2], inner[k2], inner[k]],
               [vary(TURF, 0.1), vary(TURF, 0.1), vary(TURF_LIGHT, 0.1), vary(TURF_LIGHT, 0.1)], away=(0, 0, -5))
        m.face([inner[k], inner[k2], V(0, 0, 0)], [vary(TURF_LIGHT, 0.1), vary(TURF_LIGHT, 0.1), vary(TURF, 0.1)],
               away=(0, 0, -5))
    m.haze(-10.0, -46.0, 0.55)
    export("cliff", m)


def rock():
    """A boulder about 2 m across, the origin under it."""
    m = Mesh()
    sides = 7
    levels = [(0.0, 1.0), (0.5, 1.08), (1.1, 0.8), (1.45, 0.35)]
    rings = []
    for li, (z, r) in enumerate(levels):
        rings.append([V(r * rnd.uniform(0.85, 1.1) * math.cos(math.tau * (k + 0.5 * li) / sides),
                        r * rnd.uniform(0.85, 1.1) * math.sin(math.tau * (k + 0.5 * li) / sides),
                        z + rnd.uniform(-0.08, 0.08) * (li > 0)) for k in range(sides)])
    for li in range(len(levels) - 1):
        ra, rb = rings[li], rings[li + 1]
        for k in range(sides):
            k2 = (k + 1) % sides
            for tri in ((ra[k], ra[k2], rb[k]), (ra[k2], rb[k2], rb[k])):
                nrm = unit(np.cross(tri[1] - tri[0], tri[2] - tri[0]))
                colour = vary(mix(ROCK, ROCK_WARM, min(1.0, abs(nrm[2]) * 1.5)), 0.08)
                if li == 0 and rnd.random() < 0.3:
                    colour = vary(TURF_DARK)
                m.face(list(tri), colour, away=(0, 0, 0.3))
    top = sum(rings[-1]) / sides + V(0, 0, 0.12)
    for k in range(sides):
        m.face([rings[-1][k], rings[-1][(k + 1) % sides], top], vary(ROCK_WARM, 0.06), away=(0, 0, 0.3))
    export("rock", m)


def pine():
    """A fir, 9 m tall, the origin at its foot."""
    m = Mesh()
    pole(m, [(0, 0, -0.5), (0, 0, 2.6)], [0.3, 0.2], mul(TIMBER_DARK, 0.9), sides=5, cap_ends=False)
    tiers = [(1.6, 2.5, 4.4), (3.4, 2.0, 6.2), (5.2, 1.45, 7.7), (6.7, 0.9, 9.0)]
    sides = 7
    for ti, (z0, r, z1) in enumerate(tiers):
        tip = V(0, 0, z1)
        ring = [V(r * rnd.uniform(0.85, 1.1) * math.cos(math.tau * (k + 0.5 * ti) / sides),
                  r * rnd.uniform(0.85, 1.1) * math.sin(math.tau * (k + 0.5 * ti) / sides),
                  z0 + rnd.uniform(-0.25, 0.15)) for k in range(sides)]
        for k in range(sides):
            a, b = ring[k], ring[(k + 1) % sides]
            sun = 0.5 + 0.5 * unit((a + b) / 2)[0]
            base = mix(PINE, PINE_LIGHT, sun * 0.8)
            m.face([a, b, tip], [vary(mul(base, 0.8), 0.06), vary(mul(base, 0.8), 0.06), mul(base, 1.15)],
                   away=(0, 0, z0 + 0.5))
        m.face(ring, mul(PINE, 0.55), away=(0, 0, z1))
    export("pine", m)


def pine_far():
    """A fir for the far shore: 9 m tall, two cones and no trunk."""
    m = Mesh()
    sides = 5
    for ti, (z0, r, z1) in enumerate(((0.0, 2.6, 6.0), (3.6, 1.8, 9.0))):
        tip = V(0, 0, z1)
        ring = [V(r * math.cos(math.tau * (k + 0.5 * ti) / sides), r * math.sin(math.tau * (k + 0.5 * ti) / sides), z0)
                for k in range(sides)]
        for k in range(sides):
            m.face([ring[k], ring[(k + 1) % sides], tip], [vary(mul(PINE, 0.9), 0.08)] * 2 + [mul(PINE_LIGHT, 1.0)],
                   away=(0, 0, z0 + 0.5))
    export("pine_far", m)


def mountain():
    """A peak for the horizon: 1 high, about 1 in radius, the foot at z = 0.
    Snow on top, haze at the foot; Godot scales and tints it."""
    m = Mesh()
    sides = 11
    levels = [(0.0, 1.0), (0.2, 0.74), (0.42, 0.5), (0.62, 0.31), (0.8, 0.15)]
    rings = []
    ridge = [rnd.uniform(0.75, 1.25) for _ in range(sides)]
    for li, (z, r) in enumerate(levels):
        ring = []
        for k in range(sides):
            a = math.tau * k / sides
            rr = r * (1.0 + (ridge[k] - 1.0) * (0.5 + 0.5 * li / 4)) * rnd.uniform(0.92, 1.08)
            ring.append(V(rr * math.cos(a), rr * math.sin(a), z + (rnd.uniform(-0.04, 0.04) if li else 0.0)))
        rings.append(ring)
    peak = V(rnd.uniform(-0.04, 0.04), rnd.uniform(-0.04, 0.04), 1.0)

    def colour(tri):
        z = sum(p[2] for p in tri) / 3
        nrm = unit(np.cross(tri[1] - tri[0], tri[2] - tri[0]))
        steep = 1.0 - abs(nrm[2])
        if z > 0.5 + rnd.uniform(-0.14, 0.1) or (z > 0.34 and rnd.random() < 0.3 and steep < 0.75):
            return vary((0.97, 0.97, 1.0), 0.02)
        return vary((0.60, 0.63, 0.74), 0.07)

    for li in range(len(levels) - 1):
        ra, rb = rings[li], rings[li + 1]
        for k in range(sides):
            k2 = (k + 1) % sides
            for tri in ((ra[k], ra[k2], rb[k]), (ra[k2], rb[k2], rb[k])):
                m.face(list(tri), colour(tri), away=(0, 0, tri[0][2] - 0.3))
    for k in range(sides):
        tri = (rings[-1][k], rings[-1][(k + 1) % sides], peak)
        m.face(list(tri), colour(tri), away=(0, 0, 0.5))
    m.haze(0.5, 0.0, 0.8, (0.84, 0.84, 0.9))
    export("mountain", m)


def hill():
    """A wooded hill for the near shore: 1 high, about 1 in radius. Green
    below, bare rock on top, haze at the foot."""
    m = Mesh()
    sides = 10
    levels = [(0.0, 1.0), (0.3, 0.72), (0.62, 0.42), (0.86, 0.18)]
    rings = []
    for li, (z, r) in enumerate(levels):
        rings.append([V(r * rnd.uniform(0.82, 1.15) * math.cos(math.tau * (k + 0.5 * li) / sides),
                        r * rnd.uniform(0.82, 1.15) * math.sin(math.tau * (k + 0.5 * li) / sides),
                        z + (rnd.uniform(-0.06, 0.06) if li else 0.0)) for k in range(sides)])
    peak = V(0.05, -0.03, 1.0)

    def colour(tri):
        z = sum(p[2] for p in tri) / 3
        if z > 0.62 or rnd.random() < 0.15:
            return vary((0.60, 0.60, 0.64), 0.06)
        return vary((0.26, 0.40, 0.36), 0.1)

    for li in range(len(levels) - 1):
        ra, rb = rings[li], rings[li + 1]
        for k in range(sides):
            k2 = (k + 1) % sides
            for tri in ((ra[k], ra[k2], rb[k]), (ra[k2], rb[k2], rb[k])):
                m.face(list(tri), colour(tri), away=(0, 0, tri[0][2] - 0.3))
    for k in range(sides):
        tri = (rings[-1][k], rings[-1][(k + 1) % sides], peak)
        m.face(list(tri), colour(tri), away=(0, 0, 0.5))
    m.haze(0.55, 0.0, 0.8, (0.84, 0.86, 0.9))
    export("hill", m)


# --- Houses ---------------------------------------------------------------

def house():
    """A turf-roofed house: 6 m (x) by 4.4 m (y) on the ground, walls 2.2 m,
    ridge along x at 4.5 m, the door in the -Y long wall. Origin on the
    ground in the middle."""
    m = Mesh()
    hx, hy, wall, ridge = 3.0, 2.2, 2.2, 4.5
    # Stone footing.
    for k, (a, b) in enumerate((((-hx, -hy), (hx, -hy)), ((hx, -hy), (hx, hy)), ((hx, hy), (-hx, hy)),
                                ((-hx, hy), (-hx, -hy)))):
        n = 5 if k % 2 == 0 else 4
        for i in range(n):
            pa = V(*a) + (V(*b) - V(*a)) * i / n
            pb = V(*a) + (V(*b) - V(*a)) * (i + 1) / n
            out = unit(V(pa[1] - pb[1], pb[0] - pa[0])) * 0.14
            h = rnd.uniform(0.38, 0.52)
            q = [V(pa[0] + out[0], pa[1] + out[1], -0.3), V(pb[0] + out[0], pb[1] + out[1], -0.3),
                 V(pb[0] + out[0], pb[1] + out[1], h), V(pa[0] + out[0], pa[1] + out[1], h)]
            m.face(q, vary(ROCK, 0.12), away=(0, 0, 0.2))
            m.face([q[3], q[2], V(pb[0], pb[1], h), V(pa[0], pa[1], h)], vary(ROCK_WARM, 0.08), away=(0, 0, -1))
    # Walls of lying logs: each course a rounded face.
    courses = 5
    ch = (wall - 0.4) / courses
    for (ax, ay), (bx, by) in (((-hx, -hy), (hx, -hy)), ((hx, -hy), (hx, hy)), ((hx, hy), (-hx, hy)),
                               ((-hx, hy), (-hx, -hy))):
        a3, b3 = V(ax, ay, 0), V(bx, by, 0)
        out = unit(V(ay - by, bx - ax, 0))
        if np.dot(out, (a3 + b3) / 2) < 0:
            out = -out
        length = np.linalg.norm(b3 - a3)
        for c in range(courses):
            z = 0.4 + ch * c
            tint = vary(TIMBER, 0.12)
            u0, v0 = rnd.random(), rnd.uniform(0.05, 0.6)
            prof = [(z, 0.0, 0.7), (z + ch * 0.22, 0.1, 1.0), (z + ch * 0.78, 0.1, 1.1), (z + ch, 0.0, 0.8)]
            for (z0, o0, k0), (z1, o1, k1) in zip(prof, prof[1:]):
                q = [a3 + out * o0 + V(0, 0, z0), b3 + out * o0 + V(0, 0, z0),
                     b3 + out * o1 + V(0, 0, z1), a3 + out * o1 + V(0, 0, z1)]
                uv = [(u0, v0 + (z0 - z) * 0.4), (u0 + length * U_PER_M, v0 + (z0 - z) * 0.4),
                      (u0 + length * U_PER_M, v0 + (z1 - z) * 0.4), (u0, v0 + (z1 - z) * 0.4)]
                m.face(q, [mul(tint, k0)] * 2 + [mul(tint, k1)] * 2, uv, away=(0, 0, 1.0))
    for x in (-hx, hx):
        for y in (-hy, hy):
            beam(m, (x, y, 0.3), (x, y, wall + 0.05), 0.36, 0.36, vary(TIMBER_DARK, 0.06), up=(0, 1, 0), seg=5.0,
                 caps=False)
    # Gables: upright boards.
    for x in (-hx + 0.12, hx - 0.12):
        tri = [V(x, -hy, wall), V(x, hy, wall), V(x, 0, ridge - 0.25)]
        m.face(tri, [mul(TIMBER, 0.8), mul(TIMBER, 0.8), mul(TIMBER, 1.05)],
               [(0.1, 0.02), (0.1, 0.82), (0.1 + (ridge - wall) * U_PER_M, 0.42)], away=(0, 0, 2.0))
    # Roof: two thick slabs of turf on boards, hanging over the walls.
    ox, oy, thick = hx + 0.55, hy + 0.6, 0.38
    eave_z = wall - 0.25
    for s in (-1, 1):
        a0, a1 = V(-ox, s * oy, eave_z), V(ox, s * oy, eave_z)
        r0, r1 = V(-ox, 0, ridge), V(ox, 0, ridge)
        up = unit(np.cross(a1 - a0, r0 - a0)) * (thick if s < 0 else -thick)
        if up[2] < 0:
            up = -up
        # Lumpy turf in patches: green, sun-dried and dark.
        nu, nv = 5, 3
        grid = [[a0 + (a1 - a0) * (i / nu) + ((r0 - a0) * (j / nv)) + up
                 + V(0, 0, rnd.uniform(-0.1, 0.1) if 0 < j else rnd.uniform(-0.14, 0.04)) for i in range(nu + 1)]
                for j in range(nv + 1)]
        tones = [[vary(rnd.choice((TURF, TURF, TURF_LIGHT, TURF_DARK, (0.62, 0.58, 0.30))), 0.1)
                  for _ in range(nu + 1)] for _ in range(nv + 1)]
        for j in range(nv):
            for i in range(nu):
                m.face([grid[j][i], grid[j][i + 1], grid[j + 1][i + 1], grid[j + 1][i]],
                       [tones[j][i], tones[j][i + 1], tones[j + 1][i + 1], tones[j + 1][i]], away=(0, 0, 0))
        # The thick edges of the turf and the boards under it.
        top = [a0 + up, a1 + up, r1 + up, r0 + up]
        low = [a0, a1, r1, r0]
        m.face([low[0], low[1], top[1], top[0]], vary(TURF_DARK, 0.06), away=(0, 0, 3))
        m.face([low[1], low[2], top[2], top[1]], vary(TURF_DARK, 0.06), away=(0, 0, 3))
        m.face([low[3], low[0], top[0], top[3]], vary(TURF_DARK, 0.06), away=(0, 0, 3))
        m.face(low, mul(TIMBER_DARK, 0.7), [(0.1, 0.1), (0.9, 0.1), (0.9, 0.6), (0.1, 0.6)], away=(0, 0, 10))
        # Barge boards on both gables, crossing above the ridge.
        for x in (-ox - 0.06, ox + 0.06):
            d = unit(V(0, -s * oy, ridge - eave_z))
            p0 = V(x, s * (oy + 0.1), eave_z - 0.05) + V(0, 0, 0.18)
            p1 = V(x, 0, ridge + 0.18) + d * 0.9
            beam(m, p0, p1, 0.12, 0.3, vary(TIMBER_DARK, 0.06), up=(1, 0, 0), seg=5.0)
    # Door with a frame, and a step.
    y = -hy - 0.03
    m.face([V(-0.6, y, 0.3), V(0.6, y, 0.3), V(0.6, y, 2.0), V(-0.6, y, 2.0)], mul(TIMBER_DARK, 0.62),
           [(0.2, 0.2), (0.2, 0.6), (0.7, 0.6), (0.7, 0.2)], away=(0, 0, 1))
    for x in (-0.7, 0.7):
        beam(m, (x, y - 0.05, 0.25), (x, y - 0.05, 2.1), 0.18, 0.16, PLANK, up=(0, 1, 0), seg=3.0)
    beam(m, (-0.85, y - 0.05, 2.15), (0.85, y - 0.05, 2.15), 0.18, 0.2, PLANK, seg=3.0)
    beam(m, (-0.8, y - 0.4, 0.12), (0.8, y - 0.4, 0.12), 0.6, 0.24, ROCK_WARM, seg=3.0)
    export("house", m)


# --- Texture --------------------------------------------------------------

def _noise(rng, w, h, cells_x, cells_y):
    """Smooth noise, w by h, that repeats across (x)."""
    grid = rng.random((cells_y + 1, cells_x))
    xs = np.arange(w) * cells_x / w
    ys = np.arange(h) * cells_y / h
    x0 = np.floor(xs).astype(int)
    y0 = np.floor(ys).astype(int)
    fx = xs - x0
    fy = ys - y0
    fx = fx * fx * (3 - 2 * fx)
    fy = fy * fy * (3 - 2 * fy)
    x1 = (x0 + 1) % cells_x
    y1 = np.minimum(y0 + 1, cells_y)
    top = grid[y0][:, x0] * (1 - fx) + grid[y0][:, x1] * fx
    bottom = grid[y1][:, x0] * (1 - fx) + grid[y1][:, x1] * fx
    return top * (1 - fy)[:, None] + bottom * fy[:, None]


def wood_texture():
    """Painted wood, the grain along x (repeats), and a white band on top."""
    size = 512
    wood_rows = int(size * 0.885)
    rng = np.random.default_rng(5)
    w, h = size, wood_rows
    t = (0.30 * _noise(rng, w, h, 2, 9) + 0.34 * _noise(rng, w, h, 4, 46)
         + 0.22 * _noise(rng, w, h, 8, 120) + 0.14 * _noise(rng, w, h, 28, 230))
    t = (t - t.min()) / (t.max() - t.min())
    # Brush strokes: a few flat tones with soft edges between them.
    steps = 5.0
    f = t * steps
    frac = f - np.floor(f)
    soft = np.clip((frac - 0.25) / 0.5, 0, 1)
    soft = soft * soft * (3 - 2 * soft)
    t = 0.55 * (np.floor(f) + soft) / steps + 0.45 * t
    # Knots: a dark eye with a light ring.
    yy, xx = np.mgrid[0:h, 0:w]
    for _ in range(7):
        cx, cy = rng.integers(0, w), rng.integers(20, h - 20)
        rx, ry = rng.uniform(12, 22), rng.uniform(5, 9)
        dx = np.minimum(np.abs(xx - cx), w - np.abs(xx - cx)) / rx
        d = np.sqrt(dx * dx + ((yy - cy) / ry) ** 2)
        t = t - 0.42 * np.exp(-(d * 1.4) ** 2) + 0.12 * np.exp(-((d - 1.5) * 2.2) ** 2)
    # Cracks along the grain, thin and dark, fading at both ends.
    for _ in range(26):
        x0, y = rng.integers(0, w), rng.uniform(4, h - 4)
        length = int(rng.uniform(50, 260))
        thick = rng.uniform(0.7, 1.7)
        for i in range(length):
            y += rng.uniform(-0.22, 0.22)
            fade = math.sin(math.pi * i / length)
            x = (x0 + i) % w
            for dy in (-1, 0, 1):
                yi = int(y) + dy
                if 0 <= yi < h:
                    k = max(0.0, 1.0 - abs(yi - y) / thick) * fade
                    t[yi, x] -= 0.4 * k
    # Light scratches.
    for _ in range(30):
        x0, y = rng.integers(0, w), rng.integers(2, h - 2)
        length = int(rng.uniform(20, 120))
        for i in range(length):
            t[y, (x0 + i) % w] += 0.1 * math.sin(math.pi * i / length)
    t = np.clip(t, 0, 1)
    dark = np.array((0.46, 0.37, 0.31))
    mid = np.array((0.80, 0.74, 0.66))
    light = np.array((1.0, 0.97, 0.91))
    lo = np.clip(t * 2, 0, 1)[:, :, None]
    hi = np.clip(t * 2 - 1, 0, 1)[:, :, None]
    rgb = dark * (1 - lo) + mid * lo
    rgb = rgb * (1 - hi) + light * hi
    # Patches a little greyer or warmer.
    hue = (_noise(rng, w, h, 3, 6) - 0.5)[:, :, None] * 0.14
    rgb = rgb * (1 + hue * np.array((1.0, 0.1, -1.0)))
    img = np.ones((size, size, 4), np.float32)
    img[size - h:, :, :3] = np.clip(rgb, 0, 1)
    image = bpy.data.images.new("track_wood", size, size, alpha=False)
    image.pixels.foreach_set(img[::-1].ravel())
    image.filepath_raw = os.path.join(TEX, "track_wood.png")
    image.file_format = "PNG"
    image.save()
    print("wrote", image.filepath_raw)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    os.makedirs(TEX, exist_ok=True)
    for build in (plank, stringer, cross_beam, trestle, trestle_narrow, frame, rail_post, rope,
                  cliff, rock, pine, pine_far, mountain, hill, house):
        build()
    wood_texture()
