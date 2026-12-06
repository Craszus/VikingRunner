"""Builds what carries the track and what stands beside it in each environment
(docs/references/runner_trestle_bridges.jpg, runner_fjord_pier.jpg,
runner_pier_runes.jpg, runner_shore_path.jpg, env_forest_uphill.jpg).

Run:  blender -b --python tools/blender/make_env.py
Writes models/track/*.glb with the helpers of make_track.py; the pieces are
drawn by scripts/track/track_art.gd like the rest (one surface, the wood
texture times the vertex colour). It replaces the trestles, crag, boulder
and firs of make_track.py with rounder, painted ones.

Blender is Z up and +Y is the way the runner runs; the deck top is z = 0.
"""
import math
import os
import sys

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
STONE = (0.42, 0.44, 0.47)
STONE_LIGHT = (0.62, 0.61, 0.58)
STONE_DARK = (0.30, 0.33, 0.38)
BANNER = (0.66, 0.15, 0.11)
GOLD = (0.98, 0.76, 0.26)
SUN = unit(V(0.45, 0.35, 0.82))


def lathe(m, rings, cols, smooth=True, top=None, bottom=None, away=None):
    """Skin between rings of points (all the same count), a colour per point.
    `top`/`bottom`: (point, colour) closing the ends."""
    n = len(rings[0])
    mid = sum(sum(r) / n for r in rings) / len(rings) if away is None else V(*away)
    for (ra, ca), (rb, cb) in zip(zip(rings, cols), zip(rings[1:], cols[1:])):
        for k in range(n):
            k2 = (k + 1) % n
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

def rock():
    """A rounded boulder about 2 m across with moss on top, the origin under it."""
    rnd.seed(121)
    m = Mesh()
    blob(m, (0, 0, 0.45), (1.0, 0.85, 0.95), STONE, STONE_LIGHT, sides=9, bands=4, lumpy=0.13, moss=MOSS, flat=0.5)
    blob(m, (0.75, 0.3, 0.2), (0.5, 0.45, 0.42), STONE, STONE_LIGHT, sides=6, bands=2, lumpy=0.14, flat=0.5)
    export("rock", m)


def cairn():
    """A stack of stones, about 1.3 m tall."""
    rnd.seed(122)
    m = Mesh()
    z = 0.0
    for i, r in enumerate((0.62, 0.5, 0.4, 0.3, 0.2)):
        h = r * 0.55
        blob(m, (rnd.uniform(-0.06, 0.06), rnd.uniform(-0.06, 0.06), z + h), (r, r * 0.9, h),
             vary(STONE, 0.1), STONE_LIGHT, sides=6, bands=2, lumpy=0.1, moss=MOSS if i == 0 else None, flat=0.25)
        z += h * 1.55
    export("cairn", m)


def cliff():
    """A crag with turf on top: the top is level at z = 0 and about 2 m by
    2 m (-1..1); Godot scales x and y to the ground it needs. 46 m tall,
    widening towards the water. Rounded rock painted in bands, lighter
    ledges and dark clefts."""
    rnd.seed(123)
    m = Mesh()
    sides = 16
    levels = [(0.0, 1.0), (-0.6, 1.06), (-2.2, 1.0), (-6.0, 0.9), (-11.0, 1.0), (-15.0, 1.1), (-24.0, 1.04),
              (-34.0, 1.3), (-46.0, 1.55)]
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
                base = mix(STONE, STONE_LIGHT, 0.35 * ledge + rnd.uniform(0.0, 0.25))
                if rnd.random() < 0.16:
                    base = STONE_DARK
                col.append(painted(vary(base, 0.06), V(math.cos(a), math.sin(a), 0.15 + 0.5 * ledge), shade=0.62,
                                   glow=1.12))
        rings.append(ring)
        cols.append(col)
    lathe(m, rings[::-1], cols[::-1], away=(0, 0, -20))
    inner = [V(p[0] * 0.55 + rnd.uniform(-0.06, 0.06), p[1] * 0.55 + rnd.uniform(-0.06, 0.06), 0.0) for p in rings[0]]
    for k in range(sides):
        k2 = (k + 1) % sides
        m.face([rings[0][k], rings[0][k2], inner[k2], inner[k]],
               [cols[0][k], cols[0][k2], vary(mt.TURF_LIGHT, 0.08), vary(mt.TURF_LIGHT, 0.08)], away=(0, 0, -5), smooth=True)
        m.face([inner[k], inner[k2], V(0, 0, 0)], [vary(mt.TURF_LIGHT, 0.08), vary(mt.TURF_LIGHT, 0.08), mt.TURF],
               away=(0, 0, -5), smooth=True)
    m.haze(-8.0, -46.0, 0.6, (0.60, 0.68, 0.76))
    export("cliff", m)


def _fir_tiers(m, tiers, sides, sun_gain=1.0):
    """Layered skirts of a fir: each a rounded cone that droops at the rim."""
    for ti, (z0, r, z1) in enumerate(tiers):
        rim, belly, col_rim, col_belly = [], [], [], []
        for k in range(sides):
            a = math.tau * (k + 0.5 * ti) / sides
            wob = rnd.uniform(0.86, 1.12)
            out = V(math.cos(a), math.sin(a), 0.0)
            rim.append(V(out[0] * r * wob, out[1] * r * wob, z0 - 0.12 * r + rnd.uniform(-0.15, 0.1)))
            belly.append(V(out[0] * r * 0.62, out[1] * r * 0.62, z0 + (z1 - z0) * 0.34))
            lit = max(0.0, float(np.dot(unit(out + V(0, 0, 0.5)), SUN)))
            col_rim.append(mul(mix(NEEDLE, NEEDLE_LIGHT, lit * 0.5 * sun_gain), rnd.uniform(0.72, 0.86)))
            col_belly.append(mix(NEEDLE, NEEDLE_LIGHT, min(1.0, lit * 1.1 * sun_gain)))
        tip = (0, 0, z1)
        lathe(m, [rim, belly], [col_rim, col_belly], top=(tip, mix(NEEDLE, NEEDLE_LIGHT, 0.75)),
              bottom=((0, 0, z0 + 0.2), mul(NEEDLE, 0.45)), away=(0, 0, (z0 + z1) / 2))


def pine():
    """A fir, 9 m tall, the origin at its foot."""
    rnd.seed(124)
    m = Mesh()
    pole(m, [(0, 0, -0.5), (0, 0, 2.6)], [0.3, 0.2], BARK, sides=5, cap_ends=False)
    _fir_tiers(m, [(1.5, 2.5, 4.6), (3.3, 2.05, 6.3), (5.1, 1.5, 7.8), (6.7, 0.95, 9.1)], 7)
    export("pine", m)


def pine_far():
    """A fir for the back rows: 9 m tall, two skirts and no trunk."""
    rnd.seed(125)
    m = Mesh()
    sides = 5
    for ti, (z0, r, z1) in enumerate(((0.0, 2.6, 6.0), (3.6, 1.8, 9.0))):
        tip = V(0, 0, z1)
        ring = [V(r * math.cos(math.tau * (k + 0.5 * ti) / sides), r * math.sin(math.tau * (k + 0.5 * ti) / sides), z0)
                for k in range(sides)]
        for k in range(sides):
            m.face([ring[k], ring[(k + 1) % sides], tip], [vary(mul(NEEDLE, 0.85), 0.06)] * 2 + [NEEDLE_LIGHT],
                   away=(0, 0, z0 + 0.5), smooth=True)
    export("pine_far", m)


def big_pine():
    """An old giant of the forest: a trunk a metre thick with roots running
    out over the ground, moss on its foot, bare broken branches and the
    crown high up. 26 m tall, the origin at its foot."""
    rnd.seed(126)
    m = Mesh()
    sides = 7
    heights = [(-0.7, 1.25), (0.25, 0.78), (1.6, 0.58), (6.0, 0.5), (13.0, 0.4), (21.0, 0.22)]
    rings, cols = [], []
    for li, (z, r) in enumerate(heights):
        ring, col = [], []
        for k in range(sides):
            a = math.tau * k / sides
            flare = 1.0 + (0.35 * (k % 2) if li == 0 else 0.0)
            n = V(math.cos(a), math.sin(a), 0.2)
            ring.append(V(r * flare * math.cos(a) + 0.12 * math.sin(z * 0.3), r * flare * math.sin(a), z))
            c = painted(vary(BARK if k % 2 else BARK_DARK, 0.08), n, shade=0.6, glow=1.25)
            if li <= 2 and (k in (0, 1, 6) or li == 0) and rnd.random() < 0.8:
                c = painted(vary(MOSS if li else MOSS_DARK, 0.1), n)
            col.append(c)
        rings.append(ring)
        cols.append(col)
    lathe(m, rings, cols, away=(0, 0, 10))
    # Roots over the ground.
    for k in range(4):
        a = math.tau * (k + rnd.uniform(-0.2, 0.2)) / 4 + 0.4
        reach = rnd.uniform(2.2, 3.4)
        pts = [(0.5 * math.cos(a), 0.5 * math.sin(a), 0.5),
               (reach * 0.5 * math.cos(a + 0.15), reach * 0.5 * math.sin(a + 0.15), 0.16),
               (reach * math.cos(a - 0.1), reach * math.sin(a - 0.1), -0.25)]
        pole(m, pts, [0.3, 0.2, 0.08], vary(BARK, 0.08), sides=4, cap_ends=False)
    # Broken, mossy branches low down.
    for z, a, reach in ((5.2, 0.6, 2.6), (7.4, 3.5, 3.2), (9.0, 2.0, 2.2)):
        pts = [(0.3 * math.cos(a), 0.3 * math.sin(a), z), (reach * 0.6 * math.cos(a), reach * 0.6 * math.sin(a), z + 0.25),
               (reach * math.cos(a), reach * math.sin(a), z - 0.2)]
        pole(m, pts, [0.16, 0.11, 0.04], vary(mix(BARK_DARK, MOSS_DARK, 0.4), 0.08), sides=4, cap_ends=False)
    _fir_tiers(m, [(10.5, 5.2, 16.0), (14.0, 4.3, 20.0), (18.0, 3.2, 23.5), (21.5, 2.0, 26.5)], 7, sun_gain=0.8)
    export("big_pine", m)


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


def bush():
    """A low leafy bush, about 1.8 m across."""
    rnd.seed(129)
    m = Mesh()
    for c, r in (((0, 0, 0.45), 0.8), ((0.7, 0.25, 0.35), 0.55), ((-0.55, -0.35, 0.3), 0.5), ((0.1, -0.2, 0.95), 0.5)):
        blob(m, c, (r, r, r * 0.8), LEAF, LEAF_LIGHT, sides=8, bands=3, lumpy=0.16, flat=0.4)
    export("bush", m)


def tuft():
    """A tuft of grass: blades about 0.5 m tall, seen from both sides."""
    rnd.seed(130)
    m = Mesh()
    for k in range(7):
        a = math.tau * k / 7 + rnd.uniform(-0.3, 0.3)
        out = V(math.cos(a), math.sin(a), 0.0)
        side = V(-out[1], out[0], 0.0)
        foot = out * rnd.uniform(0.02, 0.14)
        h = rnd.uniform(0.35, 0.62)
        tip = foot + out * rnd.uniform(0.12, 0.3) + V(0, 0, h)
        a0, b0 = foot - side * 0.05, foot + side * 0.05
        cols = [mul(LEAF, 0.7), mul(LEAF, 0.7), vary(LEAF_LIGHT, 0.12)]
        m.face([a0, b0, tip], cols)
        m.face([b0, a0, tip], [cols[1], cols[0], cols[2]])
    export("tuft", m, merge=False)


if __name__ == "__main__":
    os.makedirs(mt.OUT, exist_ok=True)
    for build in (trestle, trestle_far, trestle_narrow, trestle_top, trestle_crane, pier_bent, pier_narrow,
                  banner_post, gallows, rock, cairn, cliff, pine, pine_far, big_pine, log, stump, bush, tuft):
        build()
