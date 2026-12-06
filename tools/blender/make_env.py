"""Builds what carries the track and what stands beside it in each environment
(docs/references/runner_trestle_bridges.jpg, runner_fjord_pier.jpg,
runner_pier_runes.jpg, runner_shore_path.jpg, env_forest_uphill.jpg).

Run:  blender -b --python tools/blender/make_env.py
Writes models/track/*.glb with the helpers of make_track.py; the pieces are
drawn by scripts/track/track_art.gd like the rest (one surface, the wood
texture times the vertex colour). It replaces the trestles, crag, boulder
and firs of make_track.py with rounder, painted ones. Trees and plants are
cut-out paintings on cards (textures/env/foliage_atlas.png).

Blender is Z up and +Y is the way the runner runs; the deck top is z = 0.
"""
import json
import math
import os
import sys

import bmesh
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
os.environ["MAKE_ENV"] = "1"
import make_track as mt  # noqa: E402
from make_track import V, Mesh, beam, export, mix, mul, pole, unit, vary  # noqa: E402

rnd = mt.rnd
IRON = (0.24, 0.24, 0.27)
BARK = (0.52, 0.40, 0.33)
BARK_DARK = (0.36, 0.29, 0.27)
MOSS = (0.33, 0.42, 0.25)
MOSS_DARK = (0.20, 0.33, 0.22)
NEEDLE = (0.13, 0.30, 0.27)
NEEDLE_LIGHT = (0.30, 0.47, 0.30)
LEAF = (0.22, 0.38, 0.24)
LEAF_LIGHT = (0.42, 0.55, 0.28)
# Warm grey-brown rock (runner_shore_path.jpg), not blue.
STONE = (0.47, 0.45, 0.42)
STONE_LIGHT = (0.66, 0.63, 0.57)
STONE_DARK = (0.33, 0.31, 0.30)
# Boulders are drawn with TrackArt's stone material: the painted rock of the
# cliffs times these, which say only where the light falls (0.75 is plain).
ROCK_TINT = (0.75, 0.74, 0.72)
ROCK_EDGE = (0.90, 0.88, 0.84)
ROCK_FOOT = (0.56, 0.57, 0.48)
BANNER = (0.66, 0.15, 0.11)
GOLD = (0.98, 0.76, 0.26)
SUN = unit(V(0.45, 0.35, 0.82))


def lathe(m, rings, cols, smooth=True, top=None, bottom=None, away=None, uv=None):
    """Skin between rings of points (all the same count), a colour per point.
    `top`/`bottom`: (point, colour) closing the ends. `away`: the point the
    faces look away from (the middle if not given), or "axis": each face
    looks away from the z axis at its own height, which is what a tall thin
    shape needs (seen from one point far below, the faces of an overhang
    near the top would count as facing inwards and be turned inside out)."""
    n = len(rings[0])
    mid = sum(sum(r) / n for r in rings) / len(rings) if away is None or isinstance(away, str) else V(*away)
    for (ra, ca), (rb, cb) in zip(zip(rings, cols), zip(rings[1:], cols[1:])):
        for k in range(n):
            k2 = (k + 1) % n
            if away == "axis":
                # Two triangles, each turned by itself: a quad that is not
                # flat would otherwise be cut either way by the exporter.
                for tri, tc in (((ra[k], ra[k2], rb[k]), [ca[k], ca[k2], cb[k]]),
                                ((ra[k2], rb[k2], rb[k]), [ca[k2], cb[k2], cb[k]])):
                    z = sum(p[2] for p in tri) / 3.0
                    m.face(list(tri), tc, uvs=None if uv is None else [uv] * 3, away=(0, 0, z), smooth=smooth)
                continue
            m.face([ra[k], ra[k2], rb[k2], rb[k]], [ca[k], ca[k2], cb[k2], cb[k]], away=mid, smooth=smooth)
    for end, ring, col in ((top, rings[-1], cols[-1]), (bottom, rings[0], cols[0])):
        if end is None:
            continue
        for k in range(n):
            k2 = (k + 1) % n
            m.face([ring[k], ring[k2], V(*end[0])], [col[k], col[k2], end[1]], away=mid, smooth=smooth)


def painted(base, normal, light=None, shade=0.55, glow=1.18):
    """Painted light: bright towards the sun and sky, dark underneath."""
    d = float(np.dot(unit(normal), SUN))
    k = shade + (glow - shade) * max(0.0, min(1.0, d * 0.6 + 0.5))
    c = mul(base, k)
    if light is not None and d > 0.45:
        c = mix(c, light, min(1.0, (d - 0.45) * 1.6))
    return c


def blob(m, centre, radius, base, light, sides=7, bands=3, squash=1.0, lumpy=0.14, moss=None, flat=0.0):
    """A rounded lump (boulder, bush clump): smooth, painted by where the
    light falls. `flat`: how much of the bottom is cut off."""
    cx, cy, cz = centre
    rx, ry, rz = (radius, radius, radius * squash) if not isinstance(radius, tuple) else radius
    rings, cols = [], []
    lumps = [rnd.uniform(1 - lumpy, 1 + lumpy) for _ in range(sides)]
    lo = -math.pi / 2 + flat
    for b in range(1, bands + 1):
        lat = lo + (math.pi / 2 - lo) * (b - 0.35) / (bands + 0.3)
        ring, col = [], []
        for k in range(sides):
            a = math.tau * (k + 0.5 * (b % 2)) / sides
            n = V(math.cos(lat) * math.cos(a), math.cos(lat) * math.sin(a), math.sin(lat))
            r = lumps[k] * rnd.uniform(1 - lumpy * 0.6, 1 + lumpy * 0.6)
            ring.append(V(cx + n[0] * rx * r, cy + n[1] * ry * r, cz + n[2] * rz * r))
            c = painted(vary(base, 0.07), n, light)
            if moss is not None and n[2] > 0.62 and rnd.random() < 0.6:
                c = painted(vary(moss, 0.08), n)
            col.append(c)
        rings.append(ring)
        cols.append(col)
    tip = (cx, cy, cz + rz * rnd.uniform(0.92, 1.02))
    tip_col = painted(moss if moss is not None and rnd.random() < 0.7 else base, V(0, 0, 1), light)
    foot = (cx, cy, cz + rz * math.sin(lo))
    lathe(m, rings, cols, top=(tip, tip_col), bottom=(foot, mul(base, 0.45)), away=centre)


def chain(m, x, y, z0, z1, hook=True):
    """An iron chain hanging from z0 to z1, with a block and hook."""
    pts = [(x, y, z0 - (z0 - z1) * i / 4) for i in range(5)]
    pole(m, pts, 0.055, IRON, sides=4, wood=False, cap_ends=False, stripes=0.35)
    if hook:
        beam(m, (x, y, z1 + 0.02), (x, y, z1 - 0.36), 0.26, 0.2, mul(mt.TIMBER_DARK, 0.9), up=(0, 1, 0), seg=1.0)
        pole(m, [(x, y, z1 - 0.36), (x, y, z1 - 0.6), (x + 0.16, y, z1 - 0.74), (x + 0.3, y, z1 - 0.6)], 0.04, IRON,
             sides=4, wood=False, cap_ends=False)


# --- Trestle: a tall timber tower ----------------------------------------

TOP = -0.42  # under the beams that carry the planks
LEVELS = (-1.0, -6.5, -12.5, -19.5, -27.5, -36.5, -47.0)


def _bent(m, y, legs, batter, half, girt_side, levels=LEVELS, cross=True, cap=True):
    """One frame across the road: cap beam, legs, girts and cross braces."""
    def leg_x(x, z):
        return x + math.copysign(batter, x) * (TOP - z) if abs(x) > half * 0.6 else x

    outer = max(legs)
    if cap:
        beam(m, (-outer - 1.2, y, TOP - 0.25), (outer + 1.2, y, TOP - 0.25), 0.5, 0.5, vary(mt.TIMBER, 0.05), seg=20.0)
    for x in legs:
        beam(m, (x, y, TOP - 0.5), (leg_x(x, levels[-1]), y, levels[-1]), 0.56, 0.56, vary(mt.TIMBER, 0.06),
             up=(0, 1, 0), seg=60.0, jit=0.03, caps=False)
    flip = 1
    for za, zb in zip(levels, levels[1:]):
        xa, xb = leg_x(outer, za), leg_x(outer, zb)
        face = y + girt_side * 0.36
        beam(m, (-xa - 0.55, face, za), (xa + 0.55, face, za), 0.2, 0.42, vary(mt.TIMBER_DARK), seg=60.0)
        if zb == levels[-1]:
            break
        beam(m, (-xa * flip, face, za - 0.25), (xb * flip, face, zb + 0.25), 0.18, 0.36, vary(mt.TIMBER_DARK),
             up=(0, 1, 0), seg=60.0, caps=False)
        if cross:
            beam(m, (xa * flip, y - girt_side * 0.36, za - 0.25), (-xb * flip, y - girt_side * 0.36, zb + 0.25), 0.18,
                 0.36, vary(mt.TIMBER_DARK), up=(0, 1, 0), seg=60.0, caps=False)
        flip = -flip
    return leg_x


def trestle():
    """A tower under the full road (7.5 m): two frames 3.2 m apart tied with
    beams and braces, 47 m tall, the legs spreading towards the foot."""
    rnd.seed(101)
    m = Mesh()
    half, deep = 3.75, 1.6
    leg_x = None
    for y, side in ((-deep, -1), (deep, 1)):
        leg_x = _bent(m, y, (-3.7, -1.25, 1.25, 3.7), 0.085, half, side)
    flip = 1
    for za, zb in zip(LEVELS, LEVELS[1:]):
        for sx in (-1, 1):
            xa, xb = sx * (leg_x(3.7, za) + 0.34), sx * (leg_x(3.7, zb) + 0.34)
            beam(m, (xa, -deep - 0.5, za - 0.3), (xa, deep + 0.5, za - 0.3), 0.2, 0.4, vary(mt.TIMBER_DARK), seg=60.0)
            if zb > LEVELS[-1]:
                beam(m, (xa, -deep * flip, za - 0.5), (xb, deep * flip, zb), 0.18, 0.34, vary(mt.TIMBER_DARK),
                     up=(1, 0, 0), seg=60.0, caps=False)
        flip = -flip
    # Knee braces along the road, up to the beams under the deck.
    for x in (-3.7, 3.7):
        for way in (-1, 1):
            beam(m, (x, way * deep, TOP - 2.4), (x, way * (deep + 2.3), TOP - 0.05), 0.28, 0.32,
                 vary(mt.TIMBER_DARK), up=(1, 0, 0), seg=6.0, caps=False)
    m.haze(-8.0, -47.0, 0.6, (0.60, 0.68, 0.76))
    export("trestle", m)


def trestle_far():
    """The tower from afar, and under the roads seen in the distance: one frame."""
    rnd.seed(102)
    m = Mesh()
    _bent(m, 0.0, (-3.7, -1.25, 1.25, 3.7), 0.085, 3.75, 1, levels=(-1.0, -8.0, -17.0, -27.5, -47.0), cross=True)
    m.haze(-8.0, -47.0, 0.6, (0.60, 0.68, 0.76))
    export("trestle_far", m)


def trestle_narrow():
    """Under one lane on its own (2.5 m): one frame, cross braced."""
    rnd.seed(103)
    m = Mesh()
    _bent(m, 0.0, (-1.0, 1.0), 0.06, 1.25, 1)
    m.haze(-8.0, -47.0, 0.6, (0.60, 0.68, 0.76))
    export("trestle_narrow", m)


POST_X = 4.4  # outside the rail (the deck edge is 3.75)


def trestle_top():
    """What rises above the deck at a tower: a post on each side and a beam
    high over the road (7.2 m: over the runner on any high route and over the
    camera), with knee braces, a chain with a hook and a lantern."""
    rnd.seed(104)
    m = Mesh()
    for sx in (-1, 1):
        beam(m, (sx * POST_X, 0, -1.3), (sx * POST_X, 0, 7.5), 0.42, 0.42, vary(mt.TIMBER, 0.05), up=(0, 1, 0), seg=4.5,
             jit=0.025)
        beam(m, (sx * POST_X, 0.02, 5.6), (sx * (POST_X - 1.6), 0.02, 7.1), 0.22, 0.3, vary(mt.TIMBER_DARK),
             up=(0, 1, 0), seg=9.0, caps=False)
        # Rope lashing where the beam sits.
        pole(m, [(sx * POST_X, 0, 6.85), (sx * POST_X, 0, 7.05)], 0.36, mt.ROPE, sides=6, wood=False)
    beam(m, (-POST_X - 0.7, 0, 7.2), (POST_X + 0.7, 0, 7.2), 0.42, 0.46, vary(mt.TIMBER, 0.05), seg=3.0, jit=0.025)
    chain(m, -3.3, 0.0, 6.97, 5.3)
    # A lantern: warm light in an iron cage.
    chain(m, 3.2, 0.0, 6.97, 6.2, hook=False)
    beam(m, (3.2, 0, 6.2), (3.2, 0, 5.78), 0.3, 0.3, (1.0, 0.78, 0.36), up=(0, 1, 0), seg=1.0, jit=0.0)
    beam(m, (3.2, 0, 5.8), (3.2, 0, 5.7), 0.38, 0.38, IRON, up=(0, 1, 0), seg=1.0, jit=0.0)
    beam(m, (3.2, 0, 6.28), (3.2, 0, 6.18), 0.38, 0.38, IRON, up=(0, 1, 0), seg=1.0, jit=0.0)
    export("trestle_top", m)


def trestle_crane():
    """A hoist on one side (+x) of a tower: a tall post with a jib out over
    the gorge, a chain and hook hanging from it."""
    rnd.seed(105)
    m = Mesh()
    x = POST_X
    beam(m, (x, 0, -1.3), (x, 0, 6.6), 0.42, 0.42, vary(mt.TIMBER, 0.05), up=(0, 1, 0), seg=4.0, jit=0.025)
    beam(m, (x - 0.5, 0.05, 5.5), (x + 3.3, 0.05, 6.6), 0.3, 0.36, vary(mt.TIMBER, 0.05), up=(0, 1, 0), seg=5.0)
    beam(m, (x, -0.05, 3.6), (x + 2.2, -0.05, 6.1), 0.2, 0.26, vary(mt.TIMBER_DARK), up=(0, 1, 0), seg=5.0, caps=False)
    pole(m, [(x, 0, 5.35), (x, 0, 5.6)], 0.34, mt.ROPE, sides=6, wood=False)
    chain(m, x + 3.0, 0.05, 6.35, 3.4)
    # A rope from the jib tip back to the post foot.
    pole(m, [(x + 3.2, 0.05, 6.5), (x + 1.6, 0.0, 3.4), (x + 0.3, 0, 1.0)], 0.045, mt.ROPE, sides=4, wood=False,
         cap_ends=False, stripes=0.2)
    export("trestle_crane", m)


# --- Pier: piles standing in the water -----------------------------------

def _pile(m, x, y, z_top, z_foot, r=0.21, lean=0.0, collar=False):
    pts = [(x + lean * (z_top - z) * 0.03, y, z) for z in (z_foot, (z_foot + z_top) * 0.5, z_top)]
    pole(m, pts, [r * 1.12, r * 1.04, r], vary(mt.TIMBER, 0.08), sides=6)
    if collar:
        # Mooring rope wound round the head, and a pale cut top.
        pole(m, [(pts[2][0], y, z_top - 0.42), (pts[2][0], y, z_top - 0.16)], r + 0.07, mt.ROPE, sides=6, wood=False,
             stripes=0.0)
        pole(m, [(pts[2][0], y, z_top), (pts[2][0], y, z_top + 0.02)], r * 0.9, mul(mt.PLANK, 1.05), sides=6, wood=False)


def pier_bent():
    """Under the full road on a pier: four piles in the water, the outer two
    standing up past the deck as mooring posts, a cap beam and cross braces
    just over the water (which lies about 2.4 m under the deck)."""
    rnd.seed(111)
    m = Mesh()
    xs = (-4.3, -1.45, 1.45, 4.3)
    for i, x in enumerate(xs):
        outer = i in (0, 3)
        _pile(m, x, 0.0, 1.15 + rnd.uniform(-0.12, 0.2) if outer else TOP, -15.0, r=0.24 if outer else 0.2,
              lean=rnd.uniform(-1, 1), collar=outer)
    beam(m, (-4.75, 0.26, TOP - 0.2), (4.75, 0.26, TOP - 0.2), 0.3, 0.4, vary(mt.TIMBER, 0.05), seg=20.0)
    beam(m, (-4.75, -0.26, -2.05), (4.75, -0.26, -2.05), 0.16, 0.3, vary(mt.TIMBER_DARK), seg=20.0)
    beam(m, (-4.75, 0.26, -6.0), (4.75, 0.26, -6.0), 0.16, 0.3, vary(mt.TIMBER_DARK), seg=20.0, caps=False)
    for a, b in zip(xs, xs[1:]):
        beam(m, (a, 0.25, TOP - 0.45), (b, 0.25, -1.95), 0.12, 0.22, vary(mt.TIMBER_DARK), up=(0, 1, 0), seg=20.0,
             caps=False)
        beam(m, (b, -0.25, TOP - 0.45), (a, -0.25, -1.95), 0.12, 0.22, vary(mt.TIMBER_DARK), up=(0, 1, 0), seg=20.0,
             caps=False)
    beam(m, (xs[0], -0.25, -2.3), (xs[3], -0.25, -5.8), 0.12, 0.22, vary(mt.TIMBER_DARK), up=(0, 1, 0), seg=20.0,
         caps=False)
    beam(m, (xs[3], 0.25, -2.3), (xs[0], 0.25, -5.8), 0.12, 0.22, vary(mt.TIMBER_DARK), up=(0, 1, 0), seg=20.0,
         caps=False)
    m.haze(-3.0, -15.0, 0.5, (0.16, 0.34, 0.40))
    export("pier_bent", m)


def pier_narrow():
    """Under one lane on its own on a pier, and under plank crossings on land."""
    rnd.seed(112)
    m = Mesh()
    for x in (-1.05, 1.05):
        _pile(m, x, 0.0, TOP, -15.0, r=0.19, lean=rnd.uniform(-1, 1))
    beam(m, (-1.5, 0.24, TOP - 0.18), (1.5, 0.24, TOP - 0.18), 0.26, 0.36, vary(mt.TIMBER, 0.05), seg=20.0)
    beam(m, (-1.05, 0.22, TOP - 0.45), (1.05, 0.22, -2.0), 0.12, 0.2, vary(mt.TIMBER_DARK), up=(0, 1, 0), seg=20.0,
         caps=False)
    beam(m, (1.05, -0.22, TOP - 0.45), (-1.05, -0.22, -2.0), 0.12, 0.2, vary(mt.TIMBER_DARK), up=(0, 1, 0), seg=20.0,
         caps=False)
    beam(m, (-1.4, -0.22, -2.1), (1.4, -0.22, -2.1), 0.14, 0.26, vary(mt.TIMBER_DARK), seg=20.0)
    m.haze(-3.0, -15.0, 0.5, (0.16, 0.34, 0.40))
    export("pier_narrow", m)


def banner_post():
    """A tall post at the edge of a pier with a rune banner on a crossbar.
    The origin is at deck height at its foot; the cloth faces along the road
    and hangs towards -x (Godot turns that towards the road)."""
    rnd.seed(113)
    m = Mesh()
    beam(m, (0, 0, -1.2), (0.06, 0, 5.3), 0.26, 0.26, vary(mt.TIMBER_DARK, 0.05), up=(0, 1, 0), seg=2.2, jit=0.02)
    beam(m, (-1.15, 0, 4.9), (0.5, 0, 4.9), 0.18, 0.18, vary(mt.TIMBER_DARK, 0.05), seg=2.0)
    pole(m, [(0.03, 0, 4.72), (0.03, 0, 5.08)], 0.24, mt.ROPE, sides=6, wood=False)
    # The cloth: 0.75 wide, 1.9 long, ending in a point, both sides painted.
    x0, x1, zt, zb = -1.05, -0.3, 4.8, 3.05
    xm = (x0 + x1) / 2
    for y, look in ((-0.012, (0, -1, 0)), (0.012, (0, 1, 0))):
        away = (xm, -look[1], 4.0)
        rows = [(zt, 1.0), (zt - 0.7, 0.93), (zb + 0.25, 0.8)]
        for (za, ka), (zb2, kb) in zip(rows, rows[1:]):
            sway = 0.05 * (zt - zb2)
            m.face([V(x0, y, za), V(x1, y, za), V(x1, y + sway * 0, zb2), V(x0, y, zb2)],
                   [mul(BANNER, ka)] * 2 + [mul(BANNER, kb)] * 2, away=away)
        m.face([V(x0, y, zb + 0.25), V(x1, y, zb + 0.25), V(xm, y, zb - 0.3)], mul(BANNER, 0.72), away=away)
        # Gold trim along the top, and a rune.
        yy = y + look[1] * 0.006
        m.face([V(x0, yy, zt), V(x1, yy, zt), V(x1, yy, zt - 0.1), V(x0, yy, zt - 0.1)], GOLD, away=away)
        for (ax, az), (bx, bz) in (((xm - 0.05, 4.5), (xm - 0.05, 3.45)), ((xm - 0.05, 4.45), (xm + 0.22, 4.62)),
                                   ((xm - 0.05, 4.1), (xm + 0.2, 4.27))):
            d = unit(V(bx - ax, 0, bz - az))
            nrm = V(-d[2], 0, d[0]) * 0.045
            m.face([V(ax, yy, az) - nrm, V(bx, yy, bz) - nrm, V(bx, yy, bz) + nrm, V(ax, yy, az) + nrm], GOLD, away=away)
    export("banner_post", m)


def gallows():
    """A tall post with an arm and ropes hanging from it (the pier pictures)."""
    rnd.seed(114)
    m = Mesh()
    beam(m, (0, 0, -1.2), (0.05, 0, 5.9), 0.3, 0.3, vary(mt.TIMBER_DARK, 0.05), up=(0, 1, 0), seg=2.4, jit=0.02)
    beam(m, (-1.7, 0, 5.5), (0.45, 0, 5.5), 0.22, 0.22, vary(mt.TIMBER_DARK, 0.05), seg=2.0)
    beam(m, (0, 0.02, 4.5), (-0.9, 0.02, 5.4), 0.14, 0.18, vary(mt.TIMBER_DARK), up=(0, 1, 0), seg=4.0, caps=False)
    pole(m, [(0.03, 0, 5.3), (0.03, 0, 5.7)], 0.27, mt.ROPE, sides=6, wood=False)
    for x, z in ((-1.5, 3.3), (-1.05, 4.0)):
        pole(m, [(x, 0, 5.4), (x, 0.02, (5.4 + z) / 2), (x, 0, z)], 0.045, mt.ROPE, sides=4, wood=False, cap_ends=False,
             stripes=0.2)
        pole(m, [(x, 0, z), (x + 0.1, 0, z - 0.22), (x, 0, z - 0.4), (x - 0.1, 0, z - 0.22), (x, 0, z)], 0.04,
             mt.ROPE_DARK, sides=4, wood=False, cap_ends=False)
    export("gallows", m)


# --- Land: rounder, painted ----------------------------------------------

def boulder(m, centre, size, points=12, bevel=0.07, lumpy=0.22, sink=0.3, turn=None):
    """A chunky angular boulder (runner_shore_path.jpg, env_forest_uphill.jpg):
    the hull of a few points, so its faces are big and flat, with the edges
    chiselled off and painted lighter, as if worn. `size`: half its width,
    depth and height; `sink`: how much of it lies under z of the centre.
    Painted by where the light falls, darker and earthy towards the ground it
    sits in. Flat shaded: every face is its own plane."""
    sx, sy, sz = size
    turn = rnd.uniform(0, math.tau) if turn is None else turn
    ca, sa = math.cos(turn), math.sin(turn)
    bm = bmesh.new()
    for i in range(points):
        while True:
            d = unit(V(rnd.gauss(0, 1), rnd.gauss(0, 1), rnd.gauss(0, 1)))
            if d[2] > -0.55:
                break
        r = rnd.uniform(1.0 - lumpy, 1.0 + lumpy * 0.4)
        x, y, z = d[0] * sx * r, d[1] * sy * r, max(d[2], -sink) * sz * r
        bm.verts.new((x * ca - y * sa, x * sa + y * ca, z))
    # A flat foot, so it sits in the ground and not on a point.
    for k in range(5):
        a = math.tau * k / 5 + turn
        bm.verts.new((math.cos(a) * sx * 0.8, math.sin(a) * sy * 0.8, -sink * sz))
    hull = bmesh.ops.convex_hull(bm, input=bm.verts)
    inside = list({v for v in hull["geom_interior"] + hull["geom_unused"] if isinstance(v, bmesh.types.BMVert)})
    if inside:
        bmesh.ops.delete(bm, geom=inside, context="VERTS")
    bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(16), verts=bm.verts, edges=bm.edges)
    worn = set()
    if bevel > 0.0:
        res = bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel, offset_type="OFFSET", segments=1, profile=0.5,
                              affect="EDGES")
        worn = set(res["faces"])
    bm.normal_update()
    top = max(v.co.z for v in bm.verts)
    low = -sink * sz
    for f in bm.faces:
        n = V(*f.normal)
        if n[2] < -0.9:
            continue  # the foot is in the ground
        base = vary(ROCK_TINT, 0.07)
        if f in worn:
            # Worn edges catch the light on top and lie dark below.
            base = mix(base, ROCK_EDGE, 0.75) if n[2] > -0.1 else mul(base, 0.8)
        cols = []
        for v in f.verts:
            c = painted(base, n, shade=0.8, glow=1.12)
            # Damp, dark and a little green where it meets the ground.
            t = 1.0 - min(1.0, max(0.0, (v.co.z - low) / max((top - low) * 0.38, 1e-3)))
            cols.append(mix(c, mul(ROCK_FOOT, 0.9 + 0.2 * rnd.random()), 0.6 * t * t))
        m.face([V(*v.co) + V(*centre) for v in f.verts], cols, away=centre)
    bm.free()


def rock():
    """A boulder about 2 m across with a smaller one leaning on it, the origin
    under it. Angular and chunky; the stone material paints rock and moss on it."""
    rnd.seed(121)
    m = Mesh()
    boulder(m, (-0.05, 0, 0.5), (0.92, 0.8, 0.8), points=12, bevel=0.08, sink=0.55)
    boulder(m, (0.72, 0.32, 0.22), (0.46, 0.42, 0.36), points=9, bevel=0.05, sink=0.6)
    export("rock", m)


def rock_b():
    """A long low slab of rock with a block on its end, about 2 m; the origin
    under it."""
    rnd.seed(133)
    m = Mesh()
    boulder(m, (0, 0, 0.3), (0.98, 0.62, 0.5), points=11, bevel=0.07, sink=0.5, turn=0.3)
    boulder(m, (-0.55, 0.38, 0.42), (0.45, 0.4, 0.55), points=9, bevel=0.05, sink=0.6)
    boulder(m, (0.6, -0.5, 0.12), (0.3, 0.26, 0.24), points=8, bevel=0.035, sink=0.5)
    export("rock_b", m)


def cairn():
    """A stack of flat stones, about 1.3 m tall."""
    rnd.seed(122)
    m = Mesh()
    z = 0.0
    for i, r in enumerate((0.62, 0.5, 0.4, 0.3, 0.2)):
        h = r * 0.3
        boulder(m, (rnd.uniform(-0.06, 0.06), rnd.uniform(-0.06, 0.06), z + h), (r, r * 0.88, h), points=10,
                bevel=0.035, lumpy=0.16, sink=1.0)
        z += h * 1.75
    export("cairn", m)


TURF_UV = (0.1, 0.95)  # TrackArt's stone material: plain colour, not rock (turf)


def cliff():
    """A crag with turf on top: the top is level at z = 0 and about 2 m by
    2 m (-1..1); Godot scales x and y to the ground it needs. 60 m tall, so
    its foot is under the water whatever stands on it, widening downwards.
    Drawn with TrackArt's stone material (the painted rock of the cliffs by
    the path), in angular faces: rock painted in bands, lighter ledges and
    dark clefts; turf (TURF_UV) on top and hanging over the rim.

    It is a closed skin all the way round and every face looks outwards
    (see lathe, "axis"): no holes to see the sky through."""
    rnd.seed(123)
    m = Mesh()
    sides = 16
    levels = [(0.0, 1.0), (-0.6, 1.06), (-2.2, 1.0), (-6.0, 0.9), (-11.0, 1.0), (-15.0, 1.1), (-24.0, 1.04),
              (-34.0, 1.3), (-46.0, 1.55), (-60.0, 1.75)]
    bulge = [rnd.uniform(0.86, 1.14) for _ in range(sides)]
    rings, cols = [], []
    for li, (z, r) in enumerate(levels):
        ring, col = [], []
        for k in range(sides):
            a = math.tau * (k + (0.5 if li % 2 else 0.0)) / sides
            rr = r * mt._blob(a) * (1.0 + ((bulge[k] - 1.0) + rnd.uniform(-0.07, 0.07) if li > 1 else 0.0))
            p = V(rr * math.cos(a), rr * math.sin(a), z + (rnd.uniform(-0.9, 0.9) if li > 1 else 0.0))
            ring.append(p)
            if li < 2:
                col.append(vary(mt.TURF if li == 0 else mt.TURF_DARK, 0.08))
            else:
                ledge = 1.0 if li in (2, 5) else 0.0
                base = mix(ROCK_TINT, ROCK_EDGE, 0.5 * ledge + rnd.uniform(0.0, 0.25))
                if rnd.random() < 0.16:
                    base = mul(ROCK_TINT, 0.74)
                col.append(painted(vary(base, 0.06), V(math.cos(a), math.sin(a), 0.15 + 0.5 * ledge), shade=0.7,
                                   glow=1.12))
        rings.append(ring)
        cols.append(col)
    # The turf rim, then the rock under it (flat faces: angular).
    lathe(m, rings[1::-1], cols[1::-1], away="axis", uv=TURF_UV)
    lathe(m, rings[:0:-1], cols[:0:-1], away="axis", smooth=False)
    inner = [V(p[0] * 0.55 + rnd.uniform(-0.06, 0.06), p[1] * 0.55 + rnd.uniform(-0.06, 0.06), 0.0) for p in rings[0]]
    for k in range(sides):
        k2 = (k + 1) % sides
        m.face([rings[0][k], rings[0][k2], inner[k2], inner[k]],
               [cols[0][k], cols[0][k2], vary(mt.TURF_LIGHT, 0.08), vary(mt.TURF_LIGHT, 0.08)], [TURF_UV] * 4,
               away=(0, 0, -5), smooth=True)
        m.face([inner[k], inner[k2], V(0, 0, 0)], [vary(mt.TURF_LIGHT, 0.08), vary(mt.TURF_LIGHT, 0.08), mt.TURF],
               [TURF_UV] * 3, away=(0, 0, -5), smooth=True)
    m.haze(-8.0, -46.0, 0.45, (0.72, 0.78, 0.84))
    # Checked here, so it cannot come back: every face of the wall looks
    # away from the axis, every face of the top looks up.
    for f in m.faces:
        a, b, c = (np.array(m.verts[i]) for i in f[:3])
        n = np.cross(b - a, c - a)
        mid = sum(np.array(m.verts[i]) for i in f) / len(f)
        assert n[2] > 0 if abs(mid[2]) < 1e-6 else n[0] * mid[0] + n[1] * mid[1] > 0, "cliff: a face looks inwards"
    export("cliff", m)


# --- Painted trees and plants ----------------------------------------------
# Cut-out paintings (textures/env/foliage_atlas.png, made by
# tools/make_env_textures.py) on flat cards, drawn with TrackArt's foliage
# material: the atlas times the vertex colour, see-through where the painting
# is. Where each painting lies in the atlas comes from foliage_regions.json.

with open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "foliage_regions.json")) as _f:
    _ATLAS = json.load(_f)


def ruv(name, u, v):
    """Atlas UV of a point of a painting: u to the right, v up, both 0..1."""
    x, y, w, h = _ATLAS["regions"][name]
    size = _ATLAS["size"]
    return ((x + w * u) / size, 1.0 - (y + h * (1.0 - v)) / size)


def aspect(name):
    """Width over height of a painting."""
    _x, _y, w, h = _ATLAS["regions"][name]
    return w / h


def card(m, name, a, b, c, d, tone=1.0, v0=0.0, v1=1.0, top_tone=None):
    """A painting on a quad: a and b its lower corners (left, right), c and
    d the upper ones (right, left)."""
    low = (tone, tone, tone)
    high = low if top_tone is None else (top_tone, top_tone, top_tone)
    m.face([a, b, c, d], [low, low, high, high], [ruv(name, 0, v0), ruv(name, 1, v0), ruv(name, 1, v1), ruv(name, 0, v1)])


def tree_card(m, name, angle, height, z=0.0, tone=1.0, v0=0.0, v1=1.0, wide=1.0, off=(0.0, 0.0)):
    """A whole painted tree standing on a card through the trunk line."""
    w = height * aspect(name) / (v1 - v0) * wide
    side = V(math.cos(angle), math.sin(angle), 0.0) * (w / 2)
    foot = V(off[0], off[1], z)
    card(m, name, foot - side, foot + side, foot + side + V(0, 0, height), foot - side + V(0, 0, height),
         tone * 0.82, v0, v1, top_tone=tone)


def bough(m, angle, z, reach, inner=0.15, droop=0.3, tone=1.0):
    """A drooping needle branch from the trunk outwards: the painting hangs
    from its upper inner corner."""
    out = V(math.cos(angle), math.sin(angle), 0.0)
    h = reach / aspect("bough")
    top_in = out * inner + V(0, 0, z)
    top_out = out * (inner + reach) + V(0, 0, z - droop * reach)
    card(m, "bough", top_out - V(0, 0, h), top_in - V(0, 0, h), top_in, top_out, tone * 0.8, top_tone=tone)


def moss_branch(m, angle, z, reach, inner=0.3, rise=0.1, tone=1.0):
    """A bare broken branch hung with moss, its thick end at the trunk."""
    out = V(math.cos(angle), math.sin(angle), 0.0)
    h = reach / aspect("mossbranch")
    low_in = out * inner + V(0, 0, z - h * 0.35)
    low_out = out * (inner + reach) + V(0, 0, z - h * 0.35 + rise * reach)
    card(m, "mossbranch", low_in, low_out, low_out + V(0, 0, h), low_in + V(0, 0, h), tone)


def limb(m, pts, radii, sides, tone=1.0, across=1.0, v_of=None, lean=0.0):
    """A trunk, root or branch through the points, painted with bark.
    `across`: how much of the bark's width goes round it."""
    pts = [V(*p) for p in pts]
    rings = []
    run = 0.0
    for i, p in enumerate(pts):
        a = pts[max(i - 1, 0)]
        b = pts[min(i + 1, len(pts) - 1)]
        d = unit(b - a)
        ref = V(0, 1, 0) if abs(d[1]) < 0.9 else V(1, 0, 0)
        sx = unit(np.cross(ref, d))
        sy = np.cross(d, sx)
        if i > 0:
            run += float(np.linalg.norm(p - pts[i - 1]))
        ring = []
        for k in range(sides + 1):
            ang = math.tau * k / sides
            n = sx * math.cos(ang) + sy * math.sin(ang)
            wob = 1.0 + (0.1 * math.sin(k * 2.4 + i * 1.7) if k < sides else 0.1 * math.sin(i * 1.7))
            lit = 0.74 + 0.3 * max(0.0, min(1.0, float(np.dot(n, SUN)) * 0.6 + 0.5))
            ring.append((p + n * radii[i] * wob, lit * tone))
        v = v_of(run) if v_of is not None else 0.45 + 0.5 * abs(((run / 5.0) % 2.0) - 1.0)
        rings.append((ring, v))
    for (ra, va), (rb, vb) in zip(rings, rings[1:]):
        for k in range(sides):
            u0, u1 = across * k / sides, across * (k + 1) / sides
            m.face([ra[k][0], ra[k + 1][0], rb[k + 1][0], rb[k][0]],
                   [(ra[k][1],) * 3, (ra[k + 1][1],) * 3, (rb[k + 1][1],) * 3, (rb[k][1],) * 3],
                   [ruv("bark", u0, va), ruv("bark", u1, va), ruv("bark", u1, vb), ruv("bark", u0, vb)], smooth=True)


def pine():
    """A pine, 9 m tall, the origin at its foot: the painted tree on three
    crossed cards, and drooping boughs standing out from it all round."""
    rnd.seed(124)
    m = Mesh()
    for k in range(3):
        tree_card(m, "pine_b", math.tau * k / 6 + 0.3, 9.2, z=-0.4, tone=1.0 - 0.06 * k)
    for z, reach, n in ((2.6, 2.3, 4), (4.2, 1.9, 4), (5.8, 1.4, 3)):
        start = rnd.uniform(0, math.tau)
        for k in range(n):
            bough(m, start + math.tau * (k + rnd.uniform(-0.2, 0.2)) / n, z + rnd.uniform(-0.3, 0.3),
                  reach * rnd.uniform(0.85, 1.15), inner=0.1, droop=rnd.uniform(0.2, 0.4), tone=rnd.uniform(0.8, 1.0))
    export("pine", m, merge=False)


def pine_small():
    """A young pine, 4 m tall: two crossed cards."""
    rnd.seed(131)
    m = Mesh()
    tree_card(m, "pine_b", 0.4, 4.0, z=-0.15)
    tree_card(m, "pine_b", 0.4 + math.pi / 2, 4.0, z=-0.15, tone=0.9)
    export("pine_small", m, merge=False)


def pine_far():
    """A pine for the back rows: 9.5 m tall, two crossed cards, each its own tree."""
    rnd.seed(125)
    m = Mesh()
    tree_card(m, "pine_a", 0.2, 9.5, z=-0.3, tone=0.95)
    tree_card(m, "pine_b", 0.2 + math.pi / 2, 9.0, z=-0.3, tone=0.9)
    export("pine_far", m, merge=False)


def big_pine():
    """An old giant of the forest (env_forest_uphill.jpg): a dark trunk a
    metre thick in painted bark, mossy at the foot, with roots running out
    over the ground, bare branches hung with moss low down, and the crown of
    drooping boughs high up. 27 m tall, the origin at its foot."""
    rnd.seed(126)
    m = Mesh()
    heights = [(-0.7, 1.3), (0.35, 0.82), (1.9, 0.62), (7.0, 0.5), (14.0, 0.38), (21.0, 0.2), (26.0, 0.05)]

    def trunk_v(run):
        # Moss at the foot (the bottom of the bark picture), plain bark above.
        z = run - 0.7
        return 0.02 + 0.96 * max(z, 0.0) / 7.0 if z < 7.0 else 0.5 + 0.48 * abs((((z - 7.0) / 7.0) % 2.0) - 1.0)

    limb(m, [(0.1 * math.sin(z * 0.3), 0, z) for z, _r in heights], [r for _z, r in heights], 7, v_of=trunk_v)
    # Roots over the ground.
    for k in range(5):
        a = math.tau * (k + rnd.uniform(-0.25, 0.25)) / 5 + 0.4
        reach = rnd.uniform(1.9, 2.5)
        bend = rnd.uniform(-0.35, 0.35)
        pts = [(0.45 * math.cos(a), 0.45 * math.sin(a), 1.05),
               (reach * 0.5 * math.cos(a + bend * 0.4), reach * 0.5 * math.sin(a + bend * 0.4), 0.52),
               (reach * math.cos(a + bend), reach * math.sin(a + bend), 0.1)]
        limb(m, pts, [0.34, 0.2, 0.07], 3, tone=0.95, across=0.3, v_of=lambda run: 0.05 + 0.1 * run)
    # Broken branches hung with moss, low down.
    for z, a, reach in ((4.6, 0.6, 4.6), (6.4, 3.6, 5.2), (8.2, 2.0, 4.0), (7.2, 5.1, 4.4)):
        moss_branch(m, a, z, reach, inner=0.25, rise=rnd.uniform(0.0, 0.18), tone=0.95)
    # The crown: the painted tree on crossed cards, and boughs all round it.
    for k in range(2):
        tree_card(m, "pine_a", math.tau * k / 4 + 0.5, 18.5, z=9.0, v0=0.2, tone=0.95 - 0.08 * k, wide=1.15)
    for z, reach, n in ((10.5, 5.6, 5), (12.6, 5.0, 5), (14.8, 4.4, 4), (17.0, 3.6, 4), (19.2, 2.8, 3), (21.6, 2.0, 3)):
        start = rnd.uniform(0, math.tau)
        for k in range(n):
            bough(m, start + math.tau * (k + rnd.uniform(-0.25, 0.25)) / n, z + rnd.uniform(-0.5, 0.5),
                  reach * rnd.uniform(0.8, 1.2), inner=0.2, droop=rnd.uniform(0.22, 0.45), tone=rnd.uniform(0.72, 1.0))
    export("big_pine", m, merge=False)


def fern():
    """A fern, about 1.2 m across: three crossed cards."""
    rnd.seed(132)
    m = Mesh()
    w = 1.25
    h = w / aspect("fern")
    for k in range(3):
        a = math.tau * k / 6 + 0.2
        side = V(math.cos(a), math.sin(a), 0.0) * (w / 2)
        lean = V(-math.sin(a), math.cos(a), 0.0) * 0.12
        card(m, "fern", -side - lean, side - lean, side + lean + V(0, 0, h), -side + lean + V(0, 0, h), 0.8 - 0.05 * k,
             top_tone=1.0 - 0.05 * k)
    export("fern", m, merge=False)


def log():
    """A fallen trunk, 5.5 m along y, mossy on top, with a broken branch."""
    rnd.seed(127)
    m = Mesh()
    sides = 6
    rings, cols = [], []
    for y, r in ((-2.75, 0.34), (-1.0, 0.38), (1.0, 0.36), (2.75, 0.3)):
        ring, col = [], []
        for k in range(sides):
            a = math.tau * k / sides
            n = V(math.cos(a), 0, math.sin(a))
            ring.append(V(r * math.cos(a), y, 0.3 + r * math.sin(a)))
            c = painted(vary(BARK, 0.08), n, shade=0.55, glow=1.2)
            if n[2] > 0.4 and rnd.random() < 0.8:
                c = painted(vary(MOSS, 0.1), n)
            col.append(c)
        rings.append(ring)
        cols.append(col)
    lathe(m, rings, cols, top=((0, 2.75, 0.3), mul(mt.PLANK, 0.9)), bottom=((0, -2.75, 0.3), mul(mt.PLANK, 0.8)),
          away=(0, 0, 0.3))
    pole(m, [(0, 0.8, 0.5), (0.5, 1.2, 1.1), (0.7, 1.3, 1.6)], [0.12, 0.08, 0.03], vary(BARK_DARK, 0.06), sides=4,
         cap_ends=False)
    export("log", m)


def stump():
    rnd.seed(128)
    m = Mesh()
    pole(m, [(0, 0, -0.3), (0, 0, 0.25), (0, 0, 0.7)], [0.6, 0.42, 0.38], BARK, sides=7, cap_ends=False)
    ring = [V(0.38 * math.cos(math.tau * k / 7), 0.38 * math.sin(math.tau * k / 7), 0.7 + rnd.uniform(-0.04, 0.08))
            for k in range(7)]
    for k in range(7):
        m.face([ring[k], ring[(k + 1) % 7], V(0, 0, 0.72)], mul(mt.PLANK, rnd.uniform(0.9, 1.05)), away=(0, 0, 0))
    export("stump", m)


def shrub(m, name, width, cards=3, spread=0.16, lean=0.12):
    """A painted bush on crossed cards (docs/references/runner_shore_path.jpg:
    leafy, twiggy, a broken outline): each card stands a little off the
    middle and leans outwards, so it has some depth from every side. Dark
    towards the ground, light on top."""
    h = width / aspect(name)
    for k in range(cards):
        a = math.pi * k / cards + 0.35
        side = V(math.cos(a), math.sin(a), 0.0) * (width / 2) * rnd.uniform(0.88, 1.0)
        out = V(-math.sin(a), math.cos(a), 0.0)
        off = out * spread * (1 if k % 2 else -1) + V(0, 0, -0.04)
        tip = out * lean * (1 if k % 2 else -1) + V(0, 0, h * rnd.uniform(0.92, 1.0))
        if k % 2:
            side = -side  # the painting the other way round
        card(m, name, off - side, off + side, off + side + tip, off - side + tip, 0.7 - 0.04 * k, top_tone=1.0 - 0.04 * k)


def bush():
    """A leafy shrub, about 1.9 m across."""
    rnd.seed(129)
    m = Mesh()
    shrub(m, "bush_a", 1.9)
    export("bush", m, merge=False)


def bush_b():
    """A low twiggy bramble with sparse leaves, about 2 m across."""
    rnd.seed(134)
    m = Mesh()
    shrub(m, "bush_b", 2.0, spread=0.2, lean=0.16)
    export("bush_b", m, merge=False)


def tuft():
    """A tuft of tall grass, about 0.8 m: two crossed cards."""
    rnd.seed(130)
    m = Mesh()
    h = 0.8
    w = h * aspect("grass")
    for k in range(2):
        a = math.pi * k / 2 + 0.5
        side = V(math.cos(a), math.sin(a), 0.0) * (w / 2)
        card(m, "grass", -side, side, side + V(0, 0, h), -side + V(0, 0, h), 0.8, top_tone=1.0)
    export("tuft", m, merge=False)


# --- Things people left beside the road ------------------------------------
# (docs/references/runner_fjord_pier.jpg, props_sheet.jpg.) Timber, rope and
# iron like the rest of the track, drawn with the same material. Never in a
# lane: on small stages outside the rail of a pier or bridge, and on the
# ground beside a path.

HAY = (0.88, 0.72, 0.30)
CLAY = (0.74, 0.44, 0.30)
CREAM = (0.86, 0.80, 0.62)
STEEL = (0.60, 0.62, 0.66)


def glow_uv(sway=0.0):
    """UV that makes the track shader light a face up by itself (fire,
    embers); `sway` 0..1 is how much it flickers sideways."""
    return (sway, 0.995)


def add(m, sub, at=(0, 0, 0), yaw=0.0, rot=None, scale=1.0):
    """Puts the mesh `sub` into m, turned and moved."""
    c, s_ = math.cos(yaw), math.sin(yaw)
    r = np.array(((c, -s_, 0), (s_, c, 0), (0, 0, 1)), float)
    if rot is not None:
        r = r @ np.array(rot, float)
    n = len(m.verts)
    m.verts += [tuple(r @ (np.array(v) * scale) + np.array(at, float)) for v in sub.verts]
    m.faces += [[i + n for i in f] for f in sub.faces]
    m.uvs += sub.uvs
    m.cols += sub.cols
    m.smooth += sub.smooth


def _rope_coil():
    m = Mesh()
    for j, (r, z) in enumerate(((0.42, 0.06), (0.36, 0.15), (0.3, 0.06))):
        pts = [(r * math.cos(math.tau * k / 7 + j), r * math.sin(math.tau * k / 7 + j), z) for k in range(8)]
        pole(m, pts, 0.06, ROPE_C, sides=3, wood=False, cap_ends=False, stripes=0.25)
    pole(m, [(0.42, 0, 0.06), (0.62, 0.2, 0.05), (0.7, 0.5, 0.04)], 0.05, ROPE_C, sides=3, wood=False, cap_ends=False)
    return m


ROPE_C = mt.ROPE


def _spear(m, foot, tip):
    foot, tip = V(*foot), V(*tip)
    pole(m, [foot, tip], 0.03, mt.TIMBER, sides=3, cap_ends=False)
    d = unit(tip - foot)
    side = unit(np.cross(d, V(0, 1, 0))) * 0.075
    for s_ in (1, -1):
        m.face([tip - side * s_, tip + side * s_, tip + d * 0.36][::s_], [mul(STEEL, 0.8), STEEL, mul(STEEL, 1.25)])


def _axe(m, foot, tip):
    foot, tip = V(*foot), V(*tip)
    pole(m, [foot, tip], 0.035, mt.TIMBER_DARK, sides=3, cap_ends=False)
    d = unit(tip - foot)
    side = unit(np.cross(d, V(0, 1, 0)))
    a, b = tip - d * 0.32, tip - d * 0.04
    pts = [a, b, b + side * 0.3 + d * 0.1, a + side * 0.3 - d * 0.12]
    for s_ in (1, -1):
        m.face(pts[::s_], [mul(STEEL, 0.75), mul(STEEL, 0.75), mul(STEEL, 1.25), mul(STEEL, 1.25)][::s_])


def _weapon_rack():
    """A rack along y, 1.7 m long, with two spears and two axes leaning in it."""
    m = Mesh()
    for y in (-0.8, 0.8):
        for x in (-0.34, 0.34):
            beam(m, (x, y, 0.0), (0.0, y, 1.5), 0.1, 0.1, vary(mt.TIMBER_DARK, 0.06), up=(0, 1, 0), seg=3.0, caps=False)
    beam(m, (0, -0.95, 1.5), (0, 0.95, 1.5), 0.11, 0.11, vary(mt.TIMBER, 0.05), seg=3.0)
    beam(m, (0.18, -0.85, 0.55), (0.18, 0.85, 0.55), 0.08, 0.08, vary(mt.TIMBER, 0.05), seg=3.0, caps=False)
    _spear(m, (0.4, -0.5, 0.0), (-0.06, -0.5, 2.25))
    _spear(m, (0.42, 0.1, 0.0), (-0.06, 0.1, 2.05))
    _axe(m, (0.36, -0.2, 0.0), (-0.04, -0.2, 1.72))
    _axe(m, (0.38, 0.45, 0.0), (-0.04, 0.45, 1.66))
    return m


def _brazier():
    """An iron fire basket on three legs, embers and flames in it. The flames
    and embers light up by themselves and flicker (TrackArt's shader)."""
    m = Mesh()
    sides = 6
    rings, cols = [], []
    for z, r, k in ((0.52, 0.16, 0.7), (0.68, 0.36, 0.9), (0.86, 0.43, 1.15)):
        rings.append([V(r * math.cos(math.tau * i / sides), r * math.sin(math.tau * i / sides), z) for i in range(sides)])
        cols.append([mul(IRON, k * (1.0 + 0.25 * math.cos(math.tau * i / sides - 0.6))) for i in range(sides)])
    lathe(m, rings, cols, smooth=False, bottom=((0, 0, 0.5), mul(IRON, 0.6)), away=(0, 0, 0.7))
    for i in range(3):
        a = math.tau * i / 3 + 0.3
        pole(m, [(0.42 * math.cos(a), 0.42 * math.sin(a), 0.0), (0.22 * math.cos(a), 0.22 * math.sin(a), 0.6)], 0.04, IRON,
             sides=3, wood=False, cap_ends=False)
    # Embers.
    rim = [V(0.4 * math.cos(math.tau * i / sides), 0.4 * math.sin(math.tau * i / sides), 0.84) for i in range(sides)]
    for i in range(sides):
        m.face([rim[i], rim[(i + 1) % sides], V(0, 0, 0.9)], [(0.75, 0.2, 0.05)] * 2 + [(1.0, 0.5, 0.1)], [glow_uv(0.0)] * 3,
               away=(0, 0, 0))
    # Flames: leaves of fire, crossed.
    for i in range(3):
        a = math.pi * i / 3 + 0.2
        side = V(math.cos(a), math.sin(a), 0.0)
        lean = V(rnd.uniform(-0.06, 0.06), rnd.uniform(-0.06, 0.06), 0.0)
        tall = rnd.uniform(0.5, 0.68)
        pts = [side * -0.26 + V(0, 0, 0.86), side * 0.26 + V(0, 0, 0.86), side * 0.15 + lean + V(0, 0, 0.86 + tall * 0.5),
               lean * 2.5 + V(0, 0, 0.86 + tall), side * -0.15 + lean + V(0, 0, 0.86 + tall * 0.5)]
        cs = [(1.0, 0.36, 0.05), (1.0, 0.36, 0.05), (1.0, 0.62, 0.1), (1.0, 0.86, 0.3), (1.0, 0.62, 0.1)]
        uv = [glow_uv(0.0), glow_uv(0.0), glow_uv(0.5), glow_uv(1.0), glow_uv(0.5)]
        for s_ in (1, -1):
            m.face(pts[::s_], cs[::s_], uv[::s_])
    return m


def _shield_stand():
    """A round shield on an easel, facing -y (towards the runner)."""
    m = Mesh()
    for x in (-0.36, 0.36):
        beam(m, (x, -0.05, 0.0), (x * 0.3, 0.12, 1.3), 0.08, 0.08, vary(mt.TIMBER_DARK, 0.06), up=(0, 1, 0), seg=3.0, caps=False)
    beam(m, (0.0, 0.62, 0.0), (0.0, 0.14, 1.25), 0.08, 0.08, vary(mt.TIMBER_DARK, 0.06), up=(1, 0, 0), seg=3.0, caps=False)
    n = 10
    c = V(0, -0.02, 0.72)
    tilt = V(0, 0.16, 1.0)
    tilt = unit(tilt)
    right = V(1, 0, 0)

    def at(r, i, out=0.0):
        a = math.tau * i / n
        return c + right * (r * math.cos(a)) + tilt * (r * math.sin(a)) + V(0, -1, 0.16) * out

    for i in range(n):
        j = (i + 1) % n
        paint = BANNER if (i * 4 // n) % 2 == 0 else CREAM
        m.face([at(0.5, i), at(0.5, j), at(0.44, j, 0.03), at(0.44, i, 0.03)], mul(mt.TIMBER_DARK, 0.8), away=c + V(0, 1, 0))
        m.face([at(0.44, i, 0.03), at(0.44, j, 0.03), at(0.13, j, 0.05), at(0.13, i, 0.05)],
               [mul(paint, 0.85), mul(paint, 0.85), paint, paint], away=c + V(0, 1, 0))
        m.face([at(0.13, i, 0.05), at(0.13, j, 0.05), at(0.0, 0, 0.14)], [mul(STEEL, 0.8), mul(STEEL, 0.8), mul(STEEL, 1.3)],
               away=c + V(0, 1, 0))
    m.face([at(0.5, i) for i in range(n)], mul(mt.TIMBER_DARK, 0.6), away=c + V(0, -1, 0))
    return m


def _crate(size=0.8):
    m = Mesh()
    beam(m, (0, 0, 0), (0, 0, size), size, size, vary(mt.PLANK, 0.08), up=(0, 1, 0), seg=size, jit=0.01, ends=1.0)
    h = size / 2
    for y, way in ((-h - 0.02, 1), (h + 0.02, -1)):
        beam(m, (-h * way, y, 0.06), (h * way, y, size - 0.06), 0.11, 0.05, vary(mt.TIMBER_DARK, 0.05), up=(0, 1, 0), seg=3.0,
             caps=False)
    for x in (-h - 0.02, h + 0.02):
        beam(m, (x, -h, 0.06), (x, h, size - 0.06), 0.05, 0.11, vary(mt.TIMBER_DARK, 0.05), up=(1, 0, 0), seg=3.0, caps=False)
    return m


def _barrel(lying=False):
    m = Mesh()
    sides = 7
    rings, cols = [], []
    for z, r, tint in ((0.0, 0.31, mul(mt.TIMBER, 0.75)), (0.22, 0.39, mul(IRON, 1.1)), (0.46, 0.42, mul(mt.TIMBER, 1.1)),
                       (0.7, 0.39, mul(IRON, 1.1)), (0.92, 0.31, mul(mt.TIMBER, 0.9))):
        rings.append([V(r * math.cos(math.tau * i / sides), r * math.sin(math.tau * i / sides), z) for i in range(sides)])
        cols.append([mul(tint, 0.82 + 0.3 * max(0.0, math.cos(math.tau * i / sides - 0.7))) for i in range(sides)])
    lathe(m, rings, cols, top=((0, 0, 0.9), mul(mt.PLANK, 0.95)), bottom=((0, 0, 0.02), mul(mt.TIMBER_DARK, 0.6)),
          away=(0, 0, 0.45))
    return m


def _hay_bale():
    m = Mesh()
    beam(m, (-0.55, 0, 0.27), (0.55, 0, 0.27), 0.62, 0.52, HAY, seg=0.55, jit=0.03, ends=0.95)
    for x in (-0.26, 0.26):
        beam(m, (x - 0.03, 0, 0.27), (x + 0.03, 0, 0.27), 0.66, 0.56, mt.ROPE_DARK, seg=1.0, jit=0.0, caps=False)
    return m


def _wheelbarrow():
    """A wooden wheelbarrow, its wheel towards +y, 1.9 m long."""
    m = Mesh()
    beam(m, (0, -0.45, 0.5), (0, 0.4, 0.42), 0.62, 0.3, vary(mt.TIMBER, 0.06), seg=1.0, jit=0.015, ends=0.9)
    # The hollow of the tray, painted dark.
    m.face([V(-0.25, -0.38, 0.655), V(0.25, -0.38, 0.655), V(0.22, 0.32, 0.58), V(-0.22, 0.32, 0.58)],
           mul(mt.TIMBER_DARK, 0.55), away=(0, 0, 0))
    for x in (-0.27, 0.27):
        beam(m, (x, -1.15, 0.6), (x * 0.5, 0.75, 0.3), 0.07, 0.08, vary(mt.TIMBER_DARK, 0.06), seg=3.0)
        beam(m, (x, -0.4, 0.4), (x * 1.15, -0.5, 0.0), 0.07, 0.07, vary(mt.TIMBER_DARK, 0.06), up=(0, 1, 0), seg=3.0, caps=False)
    n = 8
    for x, way in ((-0.05, -1), (0.05, 1)):
        ring = [V(x, 0.75 + 0.3 * math.cos(math.tau * i / n), 0.3 + 0.3 * math.sin(math.tau * i / n)) for i in range(n)]
        for i in range(n):
            m.face([ring[i], ring[(i + 1) % n], V(x + way * 0.02, 0.75, 0.3)],
                   [mul(mt.TIMBER, 0.8), mul(mt.TIMBER, 0.8), mul(IRON, 1.2)], away=(0, 0.75, 0.3))
    for i in range(n):
        a0, a1 = math.tau * i / n, math.tau * (i + 1) / n
        m.face([V(-0.05, 0.75 + 0.3 * math.cos(a0), 0.3 + 0.3 * math.sin(a0)), V(0.05, 0.75 + 0.3 * math.cos(a0), 0.3 + 0.3 * math.sin(a0)),
                V(0.05, 0.75 + 0.3 * math.cos(a1), 0.3 + 0.3 * math.sin(a1)), V(-0.05, 0.75 + 0.3 * math.cos(a1), 0.3 + 0.3 * math.sin(a1))],
               mul(IRON, 0.9), away=(0, 0.75, 0.3))
    return m


def _pot(r=0.26):
    m = Mesh()
    sides = 7
    rings, cols = [], []
    for z, k, tone in ((0.0, 0.55, 0.7), (0.16, 1.0, 0.95), (0.34, 0.95, 1.1), (0.45, 0.55, 0.85), (0.5, 0.68, 1.0)):
        rings.append([V(r * k * math.cos(math.tau * i / sides), r * k * math.sin(math.tau * i / sides), z * r / 0.26)
                      for i in range(sides)])
        cols.append([mul(CLAY, tone * (0.85 + 0.25 * max(0.0, math.cos(math.tau * i / sides - 0.7)))) for i in range(sides)])
    lathe(m, rings, cols, top=((0, 0, 0.44 * r / 0.26), (0.12, 0.09, 0.08)), away=(0, 0, 0.2))
    return m


def _mooring_post():
    m = Mesh()
    pole(m, [(0, 0, -0.5), (0.02, 0, 0.6), (0, 0, 1.25)], [0.2, 0.19, 0.17], vary(mt.TIMBER, 0.06), sides=6)
    pole(m, [(0, 0, 0.78), (0, 0, 1.02)], 0.25, mt.ROPE, sides=6, wood=False, stripes=0.0)
    pole(m, [(0.2, 0.05, 0.85), (0.5, 0.2, 0.3), (0.75, 0.5, 0.05), (0.6, 0.9, 0.04)], 0.05, mt.ROPE, sides=3, wood=False,
         cap_ends=False, stripes=0.2)
    return m


def _stage():
    """A small landing outside the rail: the origin on the deck edge at deck
    height, +x outwards; 3.2 m along the road and 2.1 m out, on braces."""
    m = Mesh()
    y = -1.6
    while y < 1.5:
        w = rnd.uniform(0.5, 0.68)
        beam(m, (0.22 + rnd.uniform(-0.04, 0.04), y + w / 2, -0.07), (2.32 + rnd.uniform(-0.08, 0.14), y + w / 2, -0.07),
             w - 0.03, 0.12, vary(mt.PLANK, 0.1), seg=3.0, jit=0.012, ends=0.9)
        y += w
    for x in (0.55, 2.0):
        beam(m, (x, -1.7, -0.27), (x, 1.7, -0.27), 0.2, 0.26, vary(mt.TIMBER_DARK, 0.05), seg=4.0)
    for yy in (-1.3, 1.3):
        beam(m, (2.05, yy, -0.4), (0.1, yy, -1.9), 0.16, 0.2, vary(mt.TIMBER_DARK, 0.05), up=(0, 1, 0), seg=4.0, caps=False)
    return m


def stage_arms():
    """Weapons, a fire basket and a coil of rope."""
    rnd.seed(141)
    m = _stage()
    add(m, _weapon_rack(), (1.75, -0.45, 0.0))
    add(m, _brazier(), (0.95, 1.0, 0.0))
    add(m, _rope_coil(), (0.85, -0.6, 0.0), yaw=0.8)
    export("stage_arms", m)


def stage_goods():
    """Crates, a barrel and a shield on its stand."""
    rnd.seed(142)
    m = _stage()
    add(m, _crate(0.8), (1.75, 0.95, 0.0), yaw=0.15)
    add(m, _crate(0.62), (1.72, 0.9, 0.8), yaw=-0.3)
    add(m, _crate(0.7), (0.95, 1.1, 0.0), yaw=0.5)
    add(m, _barrel(), (1.8, -0.1, 0.0))
    add(m, _shield_stand(), (1.1, -0.95, 0.0), yaw=-0.25)
    export("stage_goods", m)


def stage_farm():
    """Hay bales, a wheelbarrow and a mooring post with its rope."""
    rnd.seed(143)
    m = _stage()
    add(m, _hay_bale(), (1.6, 0.9, 0.0), yaw=0.1)
    add(m, _hay_bale(), (1.55, 0.85, 0.52), yaw=-0.25)
    add(m, _hay_bale(), (0.9, -1.05, 0.0), yaw=1.4)
    add(m, _wheelbarrow(), (1.55, -0.45, 0.0), yaw=2.6)
    add(m, _mooring_post(), (2.05, -1.45, 0.0), yaw=2.2)
    add(m, _pot(0.22), (0.7, 0.2, 0.0))
    export("stage_farm", m)


def wheelbarrow():
    """Left beside a path, a hay bale in it."""
    rnd.seed(144)
    m = _wheelbarrow()
    add(m, _hay_bale(), (0.0, -0.05, 0.56), yaw=1.57, scale=0.7)
    export("wheelbarrow", m)


def pots():
    """Clay pots beside a path, one fallen over."""
    rnd.seed(145)
    m = Mesh()
    add(m, _pot(0.3), (0, 0, 0))
    add(m, _pot(0.22), (0.55, 0.2, 0.0))
    add(m, _pot(0.26), (-0.2, 0.6, 0.24), rot=((1, 0, 0), (0, 0, -1), (0, 1, 0)), yaw=0.7)
    export("pots", m)


def brazier():
    """A fire basket on its own, for the ground."""
    rnd.seed(146)
    m = _brazier()
    export("brazier", m)


if __name__ == "__main__":
    os.makedirs(mt.OUT, exist_ok=True)
    for build in (trestle, trestle_far, trestle_narrow, trestle_top, trestle_crane, pier_bent, pier_narrow,
                  banner_post, gallows, rock, rock_b, cairn, cliff, pine, pine_small, pine_far, big_pine, fern, log, stump, bush,
                  bush_b, tuft, stage_arms, stage_goods, stage_farm, wheelbarrow, pots, brazier):
        build()
