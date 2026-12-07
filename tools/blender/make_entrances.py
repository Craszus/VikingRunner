"""Builds the ways into the 2D sections that stand on the runner's road: a
burial mound with a stone-lined passage, a turf-roofed longhouse and a gate
of rune stones (docs/references/25d_gravhaug.jpg, transition_longhouse.jpg,
25d_klipper_gresstak.jpg).

Run:  blender -b --python tools/blender/make_entrances.py [-- mound longhouse portal]
(then godot --headless --path . --import; tools/entrance_shots.gd takes pictures)
Writes models/entrances/<kind>_<part>.glb with the helpers of make_track.py
and make_env.py. PlatformArt.entrance() (scripts/platformer/platform_art.gd)
puts the parts of a kind together, each drawn with a material the runner has
already:

  <kind>_stone  TrackArt's stone material: the painted rock of the cliffs
                times the vertex colour; faces with UV.x under 0.25 are turf,
                in the grass of the ground (the earth of the mound).
  <kind>_wood   TrackArt's shared material: the wood texture times the vertex
                colour; turf (UV.y over 2.5 in Godot) in the grass of the
                ground, as on the houses; fire (UV.y under 0.02) lights up.
  <kind>_glow   the light in the doorway (PlatformArt.ENTRANCE_GLOW): the
                vertex colour, not lit. UV.x says how solid it is (1: solid,
                0: light laid over what is behind), UV.y over 0.5 in Godot:
                it shimmers (the veil between the rune stones).

Blender is Z up; +Y is the way the runner runs (Godot -Z). The doorway is
centred on the origin and faces -Y; the deck of the road is z = 0 and the
ground beside it GROUND. The opening is about 2.1 m wide: the game runs the
player through it.
"""
import math
import os
import sys

import bmesh
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
os.environ["MAKE_ENV"] = "1"
import make_track as mt  # noqa: E402
import make_env as me  # noqa: E402
from make_track import V, Mesh, beam, mix, mul, pole, unit, vary  # noqa: E402

mt.OUT = os.path.join(mt.ROOT, "models", "entrances")
rnd = mt.rnd

GROUND = -0.14  # the turf beside the road (Chunk.add_village: the crag's top)
TURF_UV = me.TURF_UV
WARM = (1.0, 0.66, 0.36)  # stone in the light from the door
DRY = (0.62, 0.58, 0.30)
EARTH = (0.20, 0.17, 0.12)
TURF_V = 3.0  # TrackArt.TURF_V: Godot UV.y of roof turf starts here


def smooth(t):
    t = min(1.0, max(0.0, t))
    return t * t * (3.0 - 2.0 * t)


def wave(x, y, seed=0.0):
    """Smooth noise, -1..1: a few crossed waves."""
    return (math.sin(x * 0.83 + y * 0.41 + seed) + math.sin(x * 0.37 - y * 0.92 + seed * 1.7 + 1.3)
            + 0.6 * math.sin(x * 1.9 + y * 1.3 + seed * 0.6 + 4.0) + 0.5 * math.sin(-x * 1.4 + y * 2.3 + seed + 2.2)) / 3.1


def turf_tone(x, y, seed=0.0):
    """The colour of turf at a place: patches lush, sun-dried and dark."""
    a = wave(x * 1.3, y * 1.3, seed)
    b = wave(x * 0.6 + 7.0, y * 0.6 - 3.0, seed + 2.0)
    c = mix(mt.TURF, mt.TURF_LIGHT, smooth(0.5 + a * 0.9))
    c = mix(c, mt.TURF_DARK, smooth(-b * 1.4 - 0.25) * 0.8)
    c = mix(c, DRY, smooth(b * 1.5 - 0.6) * 0.45)
    return vary(c, 0.05)


# --- Stone ------------------------------------------------------------------

def hewn(m, pts, bevel=0.06, keep_foot=False, damp=True, warm=None, tint=1.0):
    """A stone: the hull of the points, its edges chiselled off and painted
    lighter, as if worn (make_env.boulder). Flat shaded. `damp`: dark and a
    little green where it stands in the ground. `warm`: a point the light of
    the door comes from; faces that look to it and lie near are lit warm."""
    bm = bmesh.new()
    for p in pts:
        bm.verts.new(tuple(p))
    hull = bmesh.ops.convex_hull(bm, input=bm.verts)
    inside = list({v for v in hull["geom_interior"] + hull["geom_unused"] if isinstance(v, bmesh.types.BMVert)})
    if inside:
        bmesh.ops.delete(bm, geom=inside, context="VERTS")
    bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(12), verts=bm.verts, edges=bm.edges)
    worn = set()
    if bevel > 0.0:
        res = bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel, offset_type="OFFSET", segments=1, profile=0.5,
                              affect="EDGES")
        worn = set(res["faces"])
    bm.normal_update()
    low = min(v.co.z for v in bm.verts)
    centre = sum((V(*v.co) for v in bm.verts), V(0, 0, 0)) / len(bm.verts)
    for f in bm.faces:
        n = V(*f.normal)
        if n[2] < -0.9 and not keep_foot:
            continue
        base = mul(vary(me.ROCK_TINT, 0.07), tint)
        if f in worn:
            base = mix(base, me.ROCK_EDGE, 0.75) if n[2] > -0.1 else mul(base, 0.8)
        cols = []
        for v in f.verts:
            c = me.painted(base, n, shade=0.8, glow=1.12)
            if damp:
                t = 1.0 - min(1.0, max(0.0, (v.co.z - low) / 0.75))
                c = mix(c, mul(me.ROCK_FOOT, 0.9 + 0.2 * rnd.random()), 0.6 * t * t)
            if warm is not None:
                to = V(*warm) - V(*v.co)
                d = float(np.linalg.norm(to))
                k = max(0.0, 1.0 - d / 3.4) * max(0.0, float(np.dot(n, to / max(d, 1e-6))) * 0.8 + 0.2)
                c = mix(c, WARM, min(0.85, k * 1.5))
            cols.append(c)
        m.face([V(*v.co) for v in f.verts], cols, away=centre)
    bm.free()


def slab(m, centre, half, jit=0.05, taper=0.08, extra=3, bevel=0.06, turn=0.0, lean=(0.0, 0.0), slant=0.0, **how):
    """A hewn block or standing slab: a box of half sizes `half` about
    `centre`, its corners knocked about (`jit`), narrower towards the top
    (`taper`), the top higher on one side (`slant`), turned about z and
    leaning (`lean`: metres sideways per metre up). The foot is flat."""
    hx, hy, hz = half
    pts = []
    for sz in (-1, 1):
        k = 1.0 - (taper if sz > 0 else 0.0)
        for sx in (-1, 1):
            for sy in (-1, 1):
                z = sz * hz + ((slant * sx * hx + rnd.uniform(-jit, jit)) if sz > 0 else 0.0)
                pts.append([sx * hx * k + rnd.uniform(-jit, jit), sy * hy * k + rnd.uniform(-jit, jit), z])
    for _ in range(extra):
        # A bulge on one of the sides.
        axis = rnd.choice((0, 0, 1))
        p = [rnd.uniform(-0.6, 0.6) * hx, rnd.uniform(-0.6, 0.6) * hy, rnd.uniform(-0.5, 0.7) * hz]
        p[axis] = rnd.choice((-1, 1)) * half[axis] * rnd.uniform(1.03, 1.1)
        pts.append(p)
    ca, sa = math.cos(turn), math.sin(turn)
    out = []
    for x, y, z in pts:
        x += lean[0] * (z + hz)
        y += lean[1] * (z + hz)
        out.append((centre[0] + x * ca - y * sa, centre[1] + x * sa + y * ca, centre[2] + z))
    hewn(m, out, bevel=bevel, **how)


# --- Wood -------------------------------------------------------------------

def carved(m, outline, origin, along, across, thick, tint, shade=None):
    """A board sawn to a shape: `outline` is a list of (s, w) in metres along
    and across the board from `origin`; `thick` through. The grain runs along."""
    along, across = unit(V(*along)), unit(V(*across))
    normal = unit(np.cross(along, across))
    origin = V(*origin)
    u0, v0 = rnd.random(), rnd.uniform(0.05, 0.3)
    w_lo = min(w for _s, w in outline)

    def uv(s, w):
        return (u0 + s * mt.U_PER_M, min(mt.V_WOOD, v0 + (w - w_lo) * mt.V_PER_M))

    for side in (1, -1):
        pts = [origin + along * s + across * w + normal * (side * thick / 2) for s, w in outline]
        uvs = [uv(s, w) for s, w in outline]
        cols = [mul(tint, (1.0 if side < 0 else 0.92) * (shade(s, w) if shade else 1.0)) for s, w in outline]
        # Counter-clockwise seen from the side the face looks to.
        area = sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(outline, outline[1:] + outline[:1]))
        if (area > 0) != (side > 0):
            pts, uvs, cols = pts[::-1], uvs[::-1], cols[::-1]
        m.face(pts, cols, uvs)
    area = sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(outline, outline[1:] + outline[:1]))
    turn = 1.0 if area > 0 else -1.0
    for (sa, wa), (sb, wb) in zip(outline, outline[1:] + outline[:1]):
        pa, pb = origin + along * sa + across * wa, origin + along * sb + across * wb
        q = [pa - normal * thick / 2, pb - normal * thick / 2, pb + normal * thick / 2, pa + normal * thick / 2]
        # The way out of the board across this edge.
        edge = unit(along * (wb - wa) - across * (sb - sa)) * turn
        k = 1.1 if edge[2] > 0.3 else (0.62 if edge[2] < -0.3 else 0.8)
        m.face(q, mul(tint, k), [uv(sa, wa), uv(sb, wb), uv(sb, wb), uv(sa, wa)], away=(pa + pb) / 2 - edge)


def log_wall(m, a, b, z0, z1, courses, tint=mt.TIMBER, away=(0, 0, 1.0), skip=None):
    """Lying logs from a to b (x, y), each course a rounded face, as on the
    houses (make_track.house)."""
    a3, b3 = V(a[0], a[1], 0), V(b[0], b[1], 0)
    out = unit(V(a[1] - b[1], b[0] - a[0], 0))
    if np.dot(out, (a3 + b3) / 2 - V(away[0], away[1], 0)) < 0:
        out = -out
    length = np.linalg.norm(b3 - a3)
    ch = (z1 - z0) / courses
    for c in range(courses):
        z = z0 + ch * c
        t = vary(tint, 0.12)
        u0, v0 = rnd.random(), rnd.uniform(0.05, 0.6)
        prof = [(z, 0.0, 0.62), (z + ch * 0.22, 0.11, 0.98), (z + ch * 0.78, 0.11, 1.1), (z + ch, 0.0, 0.8)]
        for (za, oa, ka), (zb, ob, kb) in zip(prof, prof[1:]):
            q = [a3 + out * oa + V(0, 0, za), b3 + out * oa + V(0, 0, za),
                 b3 + out * ob + V(0, 0, zb), a3 + out * ob + V(0, 0, zb)]
            uv = [(u0, v0 + (za - z) * 0.4), (u0 + length * mt.U_PER_M, v0 + (za - z) * 0.4),
                  (u0 + length * mt.U_PER_M, v0 + (zb - z) * 0.4), (u0, v0 + (zb - z) * 0.4)]
            m.face(q, [mul(t, ka)] * 2 + [mul(t, kb)] * 2, uv, away=away)


def torch(m, foot, tall=1.9, lean=(0.0, 0.0)):
    """A torch on a stake: a head wound with tarred rope in an iron cage, and
    flames that light up by themselves and flicker (TrackArt's shader)."""
    x, y, z = foot
    top = V(x + lean[0] * tall, y + lean[1] * tall, z + tall)
    pole(m, [(x, y, z - 0.25), tuple((V(x, y, z) + top) / 2 + V(0.02, 0.0, 0.0)), tuple(top)], [0.075, 0.065, 0.06],
         vary(mt.TIMBER_DARK, 0.06), sides=5)
    pole(m, [tuple(top - V(0, 0, 0.1)), tuple(top + V(0, 0, 0.1)), tuple(top + V(0, 0, 0.26))], [0.075, 0.13, 0.11],
         mul(me.IRON, 0.9), sides=6, wood=False, smooth=False, stripes=0.2)
    base = top + V(0, 0, 0.24)
    rim = [base + V(0.1 * math.cos(math.tau * i / 6), 0.1 * math.sin(math.tau * i / 6), 0.0) for i in range(6)]
    for i in range(6):
        m.face([rim[i], rim[(i + 1) % 6], base + V(0, 0, 0.05)], [(0.8, 0.22, 0.05)] * 2 + [(1.0, 0.5, 0.1)],
               [me.glow_uv(0.0)] * 3, away=tuple(base - V(0, 0, 1)))
    for i in range(3):
        a = math.pi * i / 3 + 0.3
        side = V(math.cos(a), math.sin(a), 0.0)
        bend = V(rnd.uniform(-0.04, 0.04), rnd.uniform(-0.04, 0.04), 0.0)
        high = rnd.uniform(0.42, 0.58)
        pts = [base + side * -0.13, base + side * 0.13, base + side * 0.1 + bend + V(0, 0, high * 0.45),
               base + bend * 2.5 + V(0, 0, high), base + side * -0.1 + bend + V(0, 0, high * 0.45)]
        cs = [(1.0, 0.36, 0.05), (1.0, 0.36, 0.05), (1.0, 0.62, 0.1), (1.0, 0.86, 0.3), (1.0, 0.62, 0.1)]
        uv = [me.glow_uv(0.0), me.glow_uv(0.0), me.glow_uv(0.5), me.glow_uv(1.0), me.glow_uv(0.5)]
        for s_ in (1, -1):
            m.face(pts[::s_], cs[::s_], uv[::s_])


def shield(m, centre, r, colours, tilt=0.0):
    """A round shield hung on a wall, facing -y: painted in quarters, a
    wooden rim and an iron boss."""
    cx, cy, cz = centre
    n = 12

    def at(k, rr, out):
        a = math.tau * k / n + tilt
        return V(cx + rr * math.cos(a), cy - out, cz + rr * math.sin(a))

    for k in range(n):
        c = colours[(k * 4 // n) % len(colours)]
        c = mul(c, 0.82 + 0.18 * math.sin(math.tau * k / n + tilt + 0.9))
        m.face([at(k, 0.2 * r, 0.09), at(k + 1, 0.2 * r, 0.09), at(k + 1, 0.86 * r, 0.05), at(k, 0.86 * r, 0.05)], c,
               away=(cx, cy + 1.0, cz))
        m.face([at(k, 0.86 * r, 0.05), at(k + 1, 0.86 * r, 0.05), at(k + 1, r, 0.03), at(k, r, 0.03)],
               mul(mt.TIMBER_DARK, 0.9), away=(cx, cy + 1.0, cz))
        m.face([at(k, r, 0.03), at(k + 1, r, 0.03), at(k + 1, r, -0.04), at(k, r, -0.04)], mul(mt.TIMBER_DARK, 0.6),
               away=(cx, cy, cz))
        m.face([at(k, 0.2 * r, 0.09), at(k + 1, 0.2 * r, 0.09), V(cx, cy - 0.2, cz)],
               mul((0.62, 0.62, 0.66), 0.8 + 0.3 * math.sin(math.tau * k / n + 1.2)), away=(cx, cy + 1.0, cz))


# --- The light in the doorway -------------------------------------------------

def guv(solid, shimmer=0.0):
    """UV of the glow material: how solid, and whether it shimmers."""
    return (solid, 1.0 - shimmer)


DEEP = (0.06, 0.04, 0.035)  # the dark just inside
EMBER = (0.50, 0.20, 0.06)
FIRE = (1.0, 0.60, 0.24)
HEART = (1.0, 0.86, 0.52)


def passage(m, wide, high, y0, deep, glow_z=0.9, posts=(), post=0.24, fire=FIRE, heart=HEART, ember=EMBER):
    """The inside seen through a doorway: a passage `deep` m long from y0,
    dark at the mouth, lit by a fire at its far end. Not lit by the sun: the
    colours are the picture. `posts`: how far in pairs of uprights stand
    against the walls with a beam across (standing stones, roof posts), dark
    against the light behind them, their inner sides lit."""
    hw = wide / 2
    y1 = y0 + deep

    def lit(t, floor=False):
        """The colour of the walls a share t of the way in."""
        c = mix(DEEP, ember, smooth(t * 1.1) * 0.8)
        return mix(c, fire, smooth((t - 0.6) / 0.4) * (0.3 if not floor else 0.6))

    steps = 5
    ring0 = [(-hw, 0.02), (-hw, high), (hw, high), (hw, 0.02)]
    for i in range(steps):
        ta, tb = i / steps, (i + 1) / steps
        ya, yb = y0 + deep * ta, y0 + deep * tb
        for k in range(4):
            (xa, za), (xb, zb) = ring0[k], ring0[(k + 1) % 4]
            ca, cb = lit(ta), lit(tb)
            if k == 1:  # the roof stays darker
                ca, cb = mul(ca, 0.6), mul(cb, 0.6)
            if k == 3:
                # The light lies along the middle of the floor.
                ca, cb = mul(ca, 0.8), mul(cb, 0.8)
                mid_a, mid_b = mix(lit(ta, True), fire, 0.3 * ta), mix(lit(tb, True), fire, 0.3 * tb)
                m.face([V(xa, ya, za), V(0, ya, za), V(0, yb, zb), V(xa, yb, zb)], [ca, mid_a, mid_b, cb], [guv(1.0)] * 4,
                       away=(0, ya, -1))
                m.face([V(0, ya, za), V(xb, ya, zb), V(xb, yb, zb), V(0, yb, za)], [mid_a, ca, cb, mid_b], [guv(1.0)] * 4,
                       away=(0, ya, -1))
            else:
                # Walls: darker up under the roof.
                top_a, top_b = (mul(ca, 0.6), mul(cb, 0.6)) if k != 1 else (ca, cb)
                if k == 0:
                    cols = [ca, top_a, top_b, cb]
                elif k == 2:
                    cols = [top_a, ca, cb, top_b]
                else:
                    cols = [ca, ca, cb, cb]
                m.face([V(xa, ya, za), V(xb, ya, zb), V(xb, yb, zb), V(xa, yb, za)], cols, [guv(1.0)] * 4,
                       away=(xa * 3, ya, za + zb))
    # Uprights and a beam across, dark against the light.
    for y in posts:
        t = (y - y0) / deep
        dark = mul(mix(DEEP, ember, 0.25 * t), 0.9)
        side = mix(lit(t), fire, 0.35 + 0.3 * t)
        for s in (-1, 1):
            xi = s * (hw - post)
            m.face([V(s * hw, y, 0.02), V(xi, y, 0.02), V(xi * 0.97, y, high - post), V(s * hw, y, high - post)],
                   [dark, dark, mul(dark, 0.7), mul(dark, 0.7)], [guv(1.0)] * 4, away=(0, y + 5, 1))
            m.face([V(xi, y, 0.02), V(xi, y + post, 0.02), V(xi * 0.97, y + post, high - post), V(xi * 0.97, y, high - post)],
                   [side, side, mul(side, 0.5), mul(side, 0.5)], [guv(1.0)] * 4, away=(s * 9, y, 1))
        m.face([V(-hw, y, high - post), V(hw, y, high - post), V(hw, y, high), V(-hw, y, high)], mul(dark, 0.7),
               [guv(1.0)] * 4, away=(0, y + 5, 1))
        m.face([V(-hw, y, high - post), V(hw, y, high - post), V(hw, y + post, high - post), V(-hw, y + post, high - post)],
               mul(side, 0.6), [guv(1.0)] * 4, away=(0, y, 9))
    # The far end: the glow of the fire, brightest low in the middle, dying
    # away to the walls.
    n = 16
    centre = V(0, y1, glow_z)
    rings = []
    edge_col = mix(ember, DEEP, 0.72)
    for share, colour in ((0.16, mix(heart, fire, 0.6)), (0.4, mix(fire, ember, 0.75)), (1.0, edge_col)):
        ring = []
        for k in range(n):
            a = math.tau * (k + 0.5) / n
            c, s = math.cos(a), math.sin(a)
            reach = min(hw / max(abs(c), 1e-6), ((high - glow_z) if s > 0 else (glow_z - 0.02)) / max(abs(s), 1e-6))
            # Rings of the inner part are round, the last one the wall's edge.
            r = reach if share == 1.0 else min(reach, share * 1.5)
            ring.append(V(c * r, y1, glow_z + s * r))
        rings.append((ring, colour))
    for k in range(n):
        k2 = (k + 1) % n
        m.face([centre, rings[0][0][k], rings[0][0][k2]], [heart, rings[0][1], rings[0][1]], [guv(1.0)] * 3,
               away=(0, y1 + 1, 1))
        for (ra, ca), (rb, cb) in zip(rings, rings[1:]):
            m.face([ra[k], rb[k], rb[k2], ra[k2]], [ca, cb, cb, ca], [guv(1.0)] * 4, away=(0, y1 + 1, 1))


def spill(m, y_from, y_to, half_from, half_to, colour=(0.42, 0.22, 0.07), z=0.035):
    """Light from the door lying on the road in front of it: laid over the
    planks, fading out."""
    black = (0.0, 0.0, 0.0)
    ym = (y_from + y_to) / 2
    hm = (half_from + half_to) / 2
    rows = [(y_from, half_from, colour, mul(colour, 0.35)), (ym, hm, mul(colour, 0.45), black), (y_to, half_to, black, black)]
    for (ya, ha, ca, ea), (yb, hb, cb, eb) in zip(rows, rows[1:]):
        for s in (-1, 1):
            m.face([V(0, ya, z), V(s * ha, ya, z), V(s * hb, yb, z), V(0, yb, z)], [ca, ea, eb, cb], [guv(0.0)] * 4,
                   away=(0, 0, -5))


def halo(m, centre, rx, rz, colour=(0.30, 0.15, 0.05), y=-0.02):
    """A soft glow in the air in front of the opening, laid over the picture."""
    n = 12
    cx, cz = centre
    for k in range(n):
        a, b = math.tau * k / n, math.tau * (k + 1) / n
        m.face([V(cx, y, cz), V(cx + rx * math.cos(a), y, cz + rz * math.sin(a)),
                V(cx + rx * math.cos(b), y, cz + rz * math.sin(b))], [colour, (0, 0, 0), (0, 0, 0)], [guv(0.0)] * 3,
               away=(cx, y + 1, cz))


# --- The burial mound -----------------------------------------------------------

MOUND_Y = 5.4  # its middle, behind the doorway
MOUND_RX = 6.0
MOUND_RY_FRONT = 6.0
MOUND_RY_BACK = 8.6
MOUND_H = 5.3
FRONT_X = 3.3  # the stone front reaches this far to each side


def _front_y(x):
    """Where the stones of the front stand: a shallow bay."""
    return 0.55 + 0.05 * x * x


def _mound_height(x, y):
    """Metres over the ground: a low round hill, and a ridge of earth over
    the roof slabs of the passage."""
    dx = x / MOUND_RX
    dy = (y - MOUND_Y) / (MOUND_RY_FRONT if y < MOUND_Y else MOUND_RY_BACK)
    d = min(1.0, math.hypot(dx, dy))
    # A broad round top, and a foot that runs out softly into the ground.
    d = max(0.0, d - 0.14) / 0.86
    hill = MOUND_H * math.cos(d * math.pi / 2) ** 1.2
    ridge = 3.9 * (1.0 - smooth((abs(x) - 1.35) / 1.95)) * (1.0 - smooth((y - 4.5) / 3.0))
    k = 3.0
    both = math.log(math.exp(k * hill) + math.exp(k * ridge)) / k if ridge > 0.05 else hill
    # Lumpy, but not at the very foot.
    return both + wave(x * 1.6, y * 1.6, 5.0) * 0.16 * smooth(both / 0.8)


def mound_stone():
    """The earth of the mound (turf), the slabs of its doorway and the stones
    round it."""
    rnd.seed(301)
    m = Mesh()
    spokes = 48
    shares = (0.15, 0.3, 0.45, 0.6, 0.73, 0.84, 0.93, 1.0)
    grid = []  # per spoke: [(point, colour)]
    for k in range(spokes):
        a = math.tau * (k + 0.5) / spokes
        ux, uy = math.sin(a), -math.cos(a)
        ry = MOUND_RY_FRONT if uy < 0 else MOUND_RY_BACK
        foot = 1.0 / math.hypot(ux / MOUND_RX, uy / ry)
        foot *= 1.0 + 0.07 * math.sin(a * 3.0 + 1.0) + 0.05 * math.sin(a * 7.0 + 0.4) + 0.03 * math.sin(a * 13.0)
        # Does this spoke end at the stone front?
        front = None
        if uy < 0:
            r = 0.0
            while r < foot:
                x, y = ux * r, MOUND_Y + uy * r
                if y <= _front_y(x):
                    front = r if abs(x) < FRONT_X else None
                    break
                r += 0.02
        reach = front if front is not None else foot
        column = []
        for t in shares:
            x, y = ux * reach * t, MOUND_Y + uy * reach * t
            h = _mound_height(x, y)
            tone = turf_tone(x, y, 3.0)
            if front is None:
                # Towards the foot it is the grass of the ground around it.
                tone = mix(tone, vary(mt.TURF_LIGHT, 0.05), smooth((t - 0.7) / 0.3) * 0.85)
                if t == 1.0:
                    h = 0.02 + 0.05 * math.sin(a * 5.0)
            column.append((V(x, y, GROUND + h), tone))
        x, y = ux * reach, MOUND_Y + uy * reach
        if front is not None:
            # The turf hangs over the stones in a thick lip.
            h = _mound_height(x, y)
            out = 0.2 + 0.08 * math.sin(a * 23.0)
            column.append((V(x + ux * out, y + uy * out, GROUND + h - 0.14), mul(mt.TURF_DARK, 0.9)))
            column.append((V(x + ux * out * 0.3, y + uy * out * 0.3, GROUND + h - 0.6), mul(EARTH, 1.3)))
        else:
            # It runs out into the ground and under it.
            column.append((V(ux * reach * 1.08, MOUND_Y + uy * reach * 1.08, GROUND - 0.08), vary(mt.TURF_LIGHT, 0.05)))
            column.append((V(ux * reach * 1.2, MOUND_Y + uy * reach * 1.2, GROUND - 0.5), vary(mt.TURF_LIGHT, 0.05)))
        grid.append(column)
    top = (V(0, MOUND_Y, GROUND + _mound_height(0, MOUND_Y)), turf_tone(0, MOUND_Y, 3.0))
    for k in range(spokes):
        a, b = grid[k], grid[(k + 1) % spokes]
        m.face([top[0], a[0][0], b[0][0]], [top[1], a[0][1], b[0][1]], [TURF_UV] * 3, away=(0, MOUND_Y, -30), smooth=True)
        for i in range(len(a) - 1):
            # Two triangles, each turned by itself: the lips and the foot fold over.
            for tri in ((a[i], a[i + 1], b[i]), (a[i + 1], b[i + 1], b[i])):
                m.face([p for p, _c in tri], [c for _p, c in tri], [TURF_UV] * 3, away=(0, MOUND_Y, -30 if i < 8 else 40),
                       smooth=True)
    # Dark earth behind the stones of the front, so no light comes through
    # between them.
    xs = [-FRONT_X + i * (2 * FRONT_X) / 12 for i in range(13)]
    for xa, xb in zip(xs, xs[1:]):
        if max(abs(xa), abs(xb)) <= 1.15:
            continue  # the doorway
        q = [V(xa, _front_y(xa) + 0.12, GROUND - 0.3), V(xb, _front_y(xb) + 0.12, GROUND - 0.3),
             V(xb, _front_y(xb) + 0.12, GROUND + _mound_height(xb, _front_y(xb)) - 0.1),
             V(xa, _front_y(xa) + 0.12, GROUND + _mound_height(xa, _front_y(xa)) - 0.1)]
        m.face(q, mul(EARTH, 0.8), [TURF_UV] * 4, away=(0, 30, 0))
    door = (0.0, 0.5, 1.3)
    # The doorway: two great standing slabs and a lintel across them.
    for s in (-1, 1):
        slab(m, (s * 1.54, 0.3, 1.25), (0.46, 0.44, 1.45), taper=0.1, turn=s * 0.06, lean=(-s * 0.012, 0.02),
             slant=-s * 0.12, warm=door)
    slab(m, (0.0, 0.26, 2.99), (2.3, 0.56, 0.41), taper=0.06, jit=0.07, slant=0.03, keep_foot=True, damp=False,
         bevel=0.08, warm=(0.0, 0.3, 1.9))
    # Packing over the lintel, under the turf.
    slab(m, (-0.2, 0.5, 3.52), (1.05, 0.36, 0.27), taper=0.3, jit=0.06, damp=False, keep_foot=True)
    slab(m, (1.25, 0.56, 3.4), (0.5, 0.3, 0.2), taper=0.2, damp=False, turn=0.2)
    slab(m, (-1.5, 0.56, 3.38), (0.42, 0.3, 0.18), taper=0.2, damp=False, turn=-0.15)
    # Kerb stones to both sides, lower and lower.
    for s in (-1, 1):
        for x, hx, hz, turn in ((2.5, 0.52, 1.15, 0.16), (3.3, 0.44, 0.72, 0.3), (3.95, 0.36, 0.42, 0.5)):
            hz *= rnd.uniform(0.92, 1.08)
            slab(m, (s * x, _front_y(x) - 0.22 - (0.25 if x > 3.5 else 0.0), GROUND - 0.25 + hz), (hx, 0.36, hz), taper=0.16,
                 jit=0.07, turn=-s * turn, lean=(0.0, 0.03), slant=-s * 0.15, warm=door)
    # Stones lying about its foot, and two small standing stones by the road.
    for x, y, size, sink in ((4.7, 0.2, (0.5, 0.42, 0.4), 0.5), (-4.5, -0.3, (0.62, 0.5, 0.46), 0.5),
                             (-5.3, 0.9, (0.34, 0.3, 0.26), 0.5), (5.9, 3.2, (0.4, 0.34, 0.3), 0.5),
                             (3.1, -1.0, (0.3, 0.26, 0.2), 0.5), (-6.1, 6.4, (0.55, 0.45, 0.4), 0.5)):
        me.boulder(m, (x, y, GROUND + size[2] * 0.3), size, points=10, bevel=0.05, sink=sink)
    slab(m, (2.75, -2.3, GROUND + 0.55), (0.3, 0.2, 0.8), taper=0.35, lean=(0.04, -0.03), slant=0.3, turn=0.3)
    slab(m, (-2.8, -3.6, GROUND + 0.35), (0.26, 0.18, 0.6), taper=0.35, lean=(-0.05, 0.02), slant=-0.3, turn=-0.2)
    mt.export("mound_stone", m)


def mound_wood():
    """Torches on stakes at the door of the mound."""
    rnd.seed(302)
    m = Mesh()
    torch(m, (2.3, -0.75, GROUND), 2.0, lean=(0.03, -0.03))
    torch(m, (-2.3, -0.75, GROUND), 1.85, lean=(-0.04, -0.02))
    mt.export("mound_wood", m)


def mound_glow():
    rnd.seed(303)
    m = Mesh()
    passage(m, 2.5, 2.75, 0.3, 8.5, glow_z=0.8, posts=(2.0, 4.4, 6.6), post=0.3)
    spill(m, 0.3, -3.6, 1.05, 1.7)
    halo(m, (0.0, 1.25), 2.0, 2.2, y=-0.2)
    mt.export("mound_glow", m)


# --- The longhouse ------------------------------------------------------------------

HALL_X = 3.0  # half its width at the walls
HALL_LONG = 11.0
HALL_WALL = 2.3
HALL_RIDGE = 6.2
HALL_EAVE = 0.78  # the roof hangs this far out over the walls
HALL_FRONT = 0.75  # and over the gable


def _dragon(length, width):
    """The outline of a gable board ending in a dragon's head, (s, w): the
    snout on along the board, the horn to +w."""
    h = width / 2
    e = length
    return [(0.0, -h), (e, -h), (e + 0.3, -h - 0.16), (e + 0.7, -h - 0.06), (e + 1.0, 0.0), (e + 0.98, 0.16),
            (e + 0.72, 0.2), (e + 0.64, 0.34), (e + 0.8, 0.66), (e + 0.46, 0.5), (e + 0.26, h + 0.12), (e, h), (0.0, h)]


def longhouse_wood():
    """A hall of timber under a steep turf roof, its gable to the road: an
    open door in a heavy frame, shields and torches beside it, and gable
    boards that cross over the ridge in two dragons' heads."""
    rnd.seed(311)
    m = Mesh()
    hx, long, wall, ridge = HALL_X, HALL_LONG, HALL_WALL, HALL_RIDGE
    slope = (ridge - wall) / hx
    foot = 0.45
    # Stone footing along the sides and the back.
    for a, b in (((hx, 0.0), (hx, long)), ((hx, long), (-hx, long)), ((-hx, long), (-hx, 0.0))):
        n = max(3, round(math.dist(a, b) / 1.3))
        for i in range(n):
            pa = V(*a) + (V(*b) - V(*a)) * i / n
            pb = V(*a) + (V(*b) - V(*a)) * (i + 1) / n
            out = unit(V(pa[1] - pb[1], pb[0] - pa[0])) * 0.16
            if np.dot(out, (pa + pb) / 2 - V(0, long / 2)) < 0:
                out = -out
            h = rnd.uniform(foot - 0.06, foot + 0.08)
            q = [V(pa[0] + out[0], pa[1] + out[1], -0.9), V(pb[0] + out[0], pb[1] + out[1], -0.9),
                 V(pb[0] + out[0], pb[1] + out[1], h), V(pa[0] + out[0], pa[1] + out[1], h)]
            # Painted as the footing of the houses is (TrackArt.SHADER, FOOT_V:
            # Godot UV.y 2): mossy stone the grass grows up round.
            fa, fb = ((pa[0] + pa[1]) * 0.5, -1.0), ((pb[0] + pb[1]) * 0.5, -1.0)
            m.face(q, vary(mt.ROCK, 0.12), [fa, fb, fb, fa], away=(0, long / 2, 0.2))
            m.face([q[3], q[2], V(pb[0], pb[1], h), V(pa[0], pa[1], h)], vary(mt.ROCK_WARM, 0.08), [fa, fb, fb, fa],
                   away=(0, long / 2, -1))
    # Side walls and back wall of lying logs.
    log_wall(m, (hx, 0.1), (hx, long), foot - 0.05, wall, 5, away=(0, long / 2, 1.0))
    log_wall(m, (-hx, 0.1), (-hx, long), foot - 0.05, wall, 5, away=(0, long / 2, 1.0))
    log_wall(m, (-hx, long), (hx, long), foot - 0.05, wall, 5, away=(0, long / 2, 1.0))
    m.face([V(-hx, long, wall), V(hx, long, wall), V(0, long, ridge - 0.2)],
           [mul(mt.TIMBER, 0.7), mul(mt.TIMBER, 0.7), mul(mt.TIMBER, 0.9)],
           [(0.1, 0.02), (0.1, 0.82), (0.1 + (ridge - wall) * mt.U_PER_M, 0.42)], away=(0, 0, 2.0))
    for x in (-hx, hx):
        for y in (0.0, long):
            beam(m, (x, y, -0.2), (x, y, wall + 0.1), 0.42, 0.42, vary(mt.TIMBER_DARK, 0.06), up=(0, 1, 0), seg=5.0,
                 caps=False)
    # The gable to the road: upright boards, every other one proud of its
    # neighbours, darker under the roof and down by the ground.
    boards = 17
    width = 2 * (hx - 0.2) / boards
    for i in range(boards):
        xa = -hx + 0.2 + i * width
        xb = xa + width
        proud = 0.07 if i % 2 else 0.0
        y = -proud
        low = 2.9 if min(abs(xa), abs(xb)) < 1.2 else 0.2
        tint = vary(mix(mt.TIMBER, mt.PLANK, 0.45), 0.13)
        u0, v0 = rnd.random(), rnd.uniform(0.05, 0.6)

        def top(x):
            return wall + (hx - abs(x)) * slope - 0.12

        def uv(x, z):
            return (u0 + z * mt.U_PER_M, v0 + (x - xa) * mt.V_PER_M * 0.6)

        def tone(z, x):
            t = top(x)
            k = 1.0 - 0.26 * smooth((z - (t - 1.0)) / 1.0) - 0.22 * (1.0 - smooth((z - foot) / 0.9))
            return mul(tint, k * (1.06 if proud else 0.94))

        for za_of, zb_of in ((lambda x: low, lambda x: max(low, top(x) - 1.0)), (lambda x: max(low, top(x) - 1.0), top)):
            q = [(xa, za_of(xa)), (xb, za_of(xb)), (xb, zb_of(xb)), (xa, zb_of(xa))]
            m.face([V(x, y, z) for x, z in q], [tone(z, x) for x, z in q], [uv(x, z) for x, z in q], away=(0, 5, 2))
        if proud:
            for x, sx in ((xa, -1), (xb, 1)):
                q = [V(x, y, low), V(x, 0.0, low), V(x, 0.0, top(x)), V(x, y, top(x))]
                m.face(q, mul(tint, 0.62), [uv(x, low), uv(x, low), uv(x, top(x)), uv(x, top(x))], away=(x - sx, y, 2))
    # A beam across the gable over the name board, and a smoke hole above it.
    beam(m, (-1.72, -0.12, 4.28), (1.72, -0.12, 4.28), 0.2, 0.24, vary(mt.TIMBER_DARK, 0.06), seg=4.0)
    m.face([V(-0.42, -0.09, 4.7), V(0.42, -0.09, 4.7), V(0.0, -0.09, 5.35)], [(0.09, 0.06, 0.05)] * 3,
           [(0.5, 0.95)] * 3, away=(0, 5, 5))
    for a, b in (((-0.52, 4.62), (0.52, 4.62)), ((-0.5, 4.62), (0.0, 5.46)), ((0.5, 4.62), (0.0, 5.46))):
        beam(m, (a[0], -0.13, a[1]), (b[0], -0.13, b[1]), 0.1, 0.12, mt.PLANK, up=(0, 1, 0), seg=3.0)
    # The door: heavy posts on stone, heads on them, a lintel and two knees.
    frame = mix(mt.PLANK, mt.TIMBER, 0.35)
    for s in (-1, 1):
        beam(m, (s * 1.23, -0.14, -0.1), (s * 1.23, -0.14, 2.78), 0.36, 0.44, vary(frame, 0.05), up=(0, 1, 0), seg=1.4,
             jit=0.02, ends=1.0)
        beam(m, (s * 1.23, -0.16, 2.36), (s * 1.23, -0.16, 2.6), 0.5, 0.56, mul(frame, 0.82), up=(0, 1, 0), seg=1.0,
             ends=1.0)
        beam(m, (s * 1.23, -0.16, -0.05), (s * 1.23, -0.16, 0.34), 0.5, 0.56, mul(mt.ROCK_WARM, 0.9), up=(0, 1, 0), seg=1.0,
             ends=1.0)
        beam(m, (s * 1.06, -0.16, 2.22), (s * 0.5, -0.16, 2.76), 0.2, 0.16, mul(frame, 0.9), up=(0, 1, 0), seg=2.0)
    beam(m, (-1.75, -0.16, 2.95), (1.75, -0.16, 2.95), 0.5, 0.36, vary(frame, 0.05), seg=1.2, jit=0.02, ends=0.9)
    # Shields beside the door.
    shield(m, (-2.08, -0.07, 1.72), 0.5, ((0.62, 0.16, 0.12), (0.84, 0.76, 0.56)), tilt=0.3)
    shield(m, (2.08, -0.07, 1.72), 0.5, ((0.26, 0.36, 0.42), (0.86, 0.66, 0.26)), tilt=0.9)
    # The roof: thick turf on boards, hanging low over the walls.
    eave_z = wall - HALL_EAVE * slope
    y0, y1 = -HALL_FRONT, long + 0.45
    thick = 0.5
    for s in (-1, 1):
        a0, a1 = V(s * (hx + HALL_EAVE), y0, eave_z), V(s * (hx + HALL_EAVE), y1, eave_z)
        r0, r1 = V(0, y0, ridge), V(0, y1, ridge)
        up = unit(np.cross(a1 - a0, r0 - a0))
        if up[2] < 0:
            up = -up
        run = float(np.linalg.norm(r0 - a0))
        nu, nv = 12, 5
        grid, tones, uvs = [], [], []
        for j in range(nv + 1):
            row, trow, urow = [], [], []
            for i in range(nu + 1):
                p = a0 + (a1 - a0) * (i / nu) + (r0 - a0) * (j / nv)
                lump = wave(p[1] * 2.1 + s * 9.0, j * 1.7, 2.0) * 0.07 + rnd.uniform(-0.03, 0.03)
                if j == 0:
                    # A ragged eave, sagging here and there.
                    p = p - (r0 - a0) / run * (0.1 + 0.1 * wave(p[1] * 1.5, s * 4.0, 8.0))
                    lump -= 0.05
                elif j == nv:
                    lump = 0.02
                if j == nv:
                    # Both sides meet in one line over the ridge.
                    row.append(V(0.0, p[1], ridge + thick / up[2] + 0.03 * wave(p[1] * 1.7, 0.0, 4.0)))
                else:
                    row.append(p + up * (thick + lump))
                trow.append(turf_tone(p[1] * 0.9 + s * 20.0, j * 1.1, 11.0))
                # Godot UV.y over 2.5: the turf of TrackArt.SHADER.
                urow.append((p[1] * 0.42, 1.0 - (TURF_V + run * (j / nv) * 0.42)))
            grid.append(row)
            tones.append(trow)
            uvs.append(urow)
        for j in range(nv):
            for i in range(nu):
                m.face([grid[j][i], grid[j][i + 1], grid[j + 1][i + 1], grid[j + 1][i]],
                       [tones[j][i], tones[j][i + 1], tones[j + 1][i + 1], tones[j + 1][i]],
                       [uvs[j][i], uvs[j][i + 1], uvs[j + 1][i + 1], uvs[j + 1][i]], away=(0, long / 2, 0), smooth=True)
        # The thick edges of the turf: dark earth and roots.
        edge = mul(mt.TURF_DARK, 0.62)
        for i in range(nu):
            pa, pb = grid[0][i], grid[0][i + 1]
            la = a0 + (a1 - a0) * (i / nu) - up * 0.02
            lb = a0 + (a1 - a0) * ((i + 1) / nu) - up * 0.02
            m.face([la, lb, pb, pa], [mul(EARTH, 1.1), mul(EARTH, 1.1), edge, edge], away=(0, long / 2, 3))
        for i_end, y_out in ((0, -1), (nu, 1)):
            for j in range(nv):
                pa, pb = grid[j][i_end], grid[j + 1][i_end]
                la = pa - up * (thick + 0.02)
                lb = pb - up * (thick + 0.02)
                # Grass hangs over the gable boards: painted as the turf is.
                ua, ub = uvs[j][i_end], uvs[j + 1][i_end]
                under = mul(mt.TURF_DARK, 0.75)
                m.face([la, lb, pb, pa], [under, under, tones[j + 1][i_end], tones[j][i_end]],
                       [(ua[0] - 0.2, ua[1]), (ub[0] - 0.2, ub[1]), ub, ua], away=(0, long / 2, 3))
        # The boards under it, seen under the eaves and the gable.
        low = [a0, a1, r1, r0]
        m.face(low, mul(mt.TIMBER_DARK, 0.62), [(0.1, 0.1), (0.9, 0.1), (0.9, 0.6), (0.1, 0.6)], away=(0, long / 2, 30))
        # Rafter ends under the eave.
        for i in range(7):
            y = 0.4 + i * (long - 0.8) / 6
            p_in = V(s * (hx + 0.05), y, wall - 0.12)
            p_out = V(s * (hx + HALL_EAVE - 0.06), y, eave_z - 0.08)
            beam(m, p_in, p_out, 0.16, 0.18, vary(mt.TIMBER_DARK, 0.08), seg=3.0)
        # Gable boards: at the front they cross over the ridge and end in
        # dragons' heads; plain at the back.
        for y, head in ((y0 - 0.07 - (0.11 if s > 0 else 0.0), True), (y1 + 0.06, False)):
            start = V(s * (hx + HALL_EAVE + 0.1), y, eave_z - 0.1)
            cross = V(0, y, ridge + 0.2)
            along = unit(cross - start)
            across = V(-along[2], 0, along[0])
            if across[2] < 0:
                across = -across
            length = float(np.linalg.norm(cross - start))
            tint = vary(mul(mt.TIMBER_DARK, 0.95), 0.06)
            if head:
                outline = _dragon(length + 0.75, 0.36)
            else:
                outline = [(0.0, -0.17), (length + 0.2, -0.17), (length + 0.2, 0.17), (0.0, 0.17)]
            carved(m, outline, start, along, across, 0.1, tint,
                   shade=lambda s_, w: 1.0 + 0.5 * max(0.0, w - 0.1))
    # The ridge: a log along it.
    pole(m, [(0, y0 - 0.2, ridge + thick + 0.04), (0, long / 2, ridge + thick + 0.08), (0, y1 + 0.15, ridge + thick + 0.04)],
         0.15, vary(mt.TIMBER_DARK, 0.05), sides=6)
    # Torches on stakes before the door.
    torch(m, (2.95, -1.7, GROUND), 1.95, lean=(0.03, -0.03))
    torch(m, (-2.9, -1.9, GROUND), 1.8, lean=(-0.04, -0.02))
    mt.export("longhouse_wood", m)


def longhouse_stone():
    """The stones the gable stands on, and a few lying by the corners."""
    rnd.seed(312)
    m = Mesh()
    for s in (-1, 1):
        x = 1.55
        while x < HALL_X + 0.1:
            w = rnd.uniform(0.3, 0.42)
            hz = rnd.uniform(0.3, 0.4)
            slab(m, (s * (x + w), -0.08, GROUND - 0.2 + hz), (w, 0.3, hz), taper=0.12, jit=0.05, extra=2,
                 turn=rnd.uniform(-0.1, 0.1))
            x += 2 * w - 0.04
        me.boulder(m, (s * 3.75, -0.7, GROUND + 0.12), (0.5, 0.42, 0.36), points=10, bevel=0.05, sink=0.5)
    me.boulder(m, (4.3, 0.2, GROUND + 0.08), (0.3, 0.26, 0.22), points=9, bevel=0.04, sink=0.5)
    me.boulder(m, (-4.2, 1.5, GROUND + 0.1), (0.4, 0.3, 0.26), points=9, bevel=0.04, sink=0.5)
    mt.export("longhouse_stone", m)


def longhouse_glow():
    rnd.seed(313)
    m = Mesh()
    passage(m, 2.6, 3.0, 0.02, 9.0, glow_z=0.7, posts=(3.0, 6.0), post=0.22)
    spill(m, 0.0, -4.0, 1.05, 1.8, colour=(0.46, 0.24, 0.08))
    halo(m, (0.0, 1.3), 2.0, 2.3, y=-0.42)
    mt.export("longhouse_glow", m)


# --- The gate of rune stones -----------------------------------------------------------

GOLD = (1.0, 0.80, 0.34)
RUNES = {
    "f": [((0.2, 0.0), (0.2, 1.0)), ((0.2, 0.42), (0.78, 0.8)), ((0.2, 0.7), (0.66, 1.0))],
    "u": [((0.2, 0.0), (0.2, 1.0)), ((0.2, 1.0), (0.76, 0.62)), ((0.76, 0.62), (0.76, 0.0))],
    "th": [((0.25, 0.0), (0.25, 1.0)), ((0.25, 0.78), (0.74, 0.52)), ((0.74, 0.52), (0.25, 0.26))],
    "r": [((0.2, 0.0), (0.2, 1.0)), ((0.2, 1.0), (0.72, 0.76)), ((0.72, 0.76), (0.2, 0.5)), ((0.2, 0.5), (0.76, 0.0))],
    "k": [((0.72, 0.92), (0.26, 0.5)), ((0.26, 0.5), (0.72, 0.08))],
    "t": [((0.48, 0.0), (0.48, 1.0)), ((0.48, 1.0), (0.12, 0.66)), ((0.48, 1.0), (0.84, 0.66))],
    "h": [((0.2, 0.0), (0.2, 1.0)), ((0.76, 0.0), (0.76, 1.0)), ((0.2, 0.68), (0.76, 0.34))],
    "o": [((0.22, 0.0), (0.74, 0.56)), ((0.74, 0.0), (0.22, 0.56)), ((0.22, 0.56), (0.48, 1.0)), ((0.74, 0.56), (0.48, 1.0))],
}
STONE_X = 1.7
STONE_HALF = (0.58, 0.36, 2.28)
STONE_TAPER = 0.22


def portal_stone():
    """Two tall rune stones and a third laid across them, wedged with rocks."""
    rnd.seed(321)
    m = Mesh()
    door = (0.0, 0.0, 1.6)
    for s in (-1, 1):
        slab(m, (s * STONE_X, 0.0, GROUND - 0.2 + STONE_HALF[2]), STONE_HALF, taper=STONE_TAPER, jit=0.03, extra=0,
             bevel=0.08, slant=s * 0.22, warm=door)
    slab(m, (0.05, 0.0, 4.5), (2.7, 0.52, 0.38), taper=0.1, jit=0.07, slant=-0.03, keep_foot=True, damp=False, bevel=0.09,
         warm=(0.0, -0.3, 3.2))
    for x, y, size in ((2.5, 0.25, (0.5, 0.42, 0.42)), (-2.45, -0.1, (0.42, 0.4, 0.34)), (-2.0, 0.6, (0.4, 0.34, 0.3)),
                       (2.05, -0.6, (0.3, 0.28, 0.22)), (-3.1, 0.5, (0.3, 0.26, 0.2)), (1.9, 0.62, (0.36, 0.3, 0.3))):
        me.boulder(m, (x, y, GROUND + size[2] * 0.3), size, points=10, bevel=0.05, sink=0.5)
    # A small cairn to one side.
    z = GROUND
    for r in (0.42, 0.33, 0.25, 0.17):
        h = r * 0.32
        me.boulder(m, (3.5 + rnd.uniform(-0.04, 0.04), -1.2 + rnd.uniform(-0.04, 0.04), z + h), (r, r * 0.88, h), points=9,
                   bevel=0.03, lumpy=0.16, sink=1.0)
        z += h * 1.75
    mt.export("portal_stone", m)


def _rune(m, name, x, z, size, y_of):
    """A rune cut in the front of a stone, glowing: strokes of gold with a
    soft light round them."""
    thick = 0.075 * size
    for (ua, va), (ub, vb) in RUNES[name]:
        a = V(x + (ua - 0.5) * size * 0.8, 0, z + va * size)
        b = V(x + (ub - 0.5) * size * 0.8, 0, z + vb * size)
        d = unit(b - a)
        side = V(-d[2], 0, d[0])
        for wide, colour, solid, lift in ((thick * 3.2, (0.34, 0.2, 0.05), 0.0, 0.035), (thick, GOLD, 1.0, 0.05)):
            q = [a - d * wide * 0.5 - side * wide * 0.5, b + d * wide * 0.5 - side * wide * 0.5,
                 b + d * wide * 0.5 + side * wide * 0.5, a - d * wide * 0.5 + side * wide * 0.5]
            q = [V(p[0], y_of(p[2]) - lift, p[2]) for p in q]
            if solid:
                cols = [colour] * 4
            else:
                cols = [(0, 0, 0)] * 4
                mid = (a + b) / 2
                mid = V(mid[0], y_of(mid[2]) - lift, mid[2])
                for i in range(4):
                    m.face([q[i], q[(i + 1) % 4], mid], [(0, 0, 0), (0, 0, 0), colour], [guv(0.0)] * 3, away=(0, 5, 2))
                continue
            m.face(q, cols, [guv(solid)] * 4, away=(0, 5, 2))


def portal_glow():
    """The veil of light between the stones, the runes cut in them, and the
    light on the road."""
    rnd.seed(323)
    m = Mesh()
    # The veil: bright and nearly solid in the middle and near the ground,
    # thin at the stones and the lintel.
    nx, nz = 8, 10
    rows = []
    for j in range(nz + 1):
        z = 0.02 + (4.14 - 0.02) * j / nz
        row = []
        for i in range(nx + 1):
            u = -1.0 + 2.0 * i / nx
            # The stones lean apart a little towards the top.
            x = u * 1.2 * (1.0 + 0.1 * z / 4.2)
            k = (1.0 - smooth(abs(u) ** 1.6) * 0.7) * (1.0 - 0.4 * smooth((z - 1.2) / 3.2))
            colour = mix((0.86, 0.46, 0.12), (1.0, 0.92, 0.66), smooth(k))
            row.append((V(x, 0.06, z), mul(colour, 0.6 + 0.4 * k), 0.74 + 0.24 * smooth(k * 1.2)))
        rows.append(row)
    for ra, rb in zip(rows, rows[1:]):
        for i in range(nx):
            q = [ra[i], ra[i + 1], rb[i + 1], rb[i]]
            m.face([p for p, _c, _a in q], [c for _p, c, _a in q], [guv(a, 1.0) for _p, _c, a in q], away=(0, 5, 2))
    spill(m, 0.0, -4.2, 1.1, 1.9, colour=(0.44, 0.27, 0.09))
    halo(m, (0.0, 1.9), 2.3, 3.2, colour=(0.26, 0.15, 0.05), y=-0.5)
    # Runes down the front of both stones.
    hz = STONE_HALF[2]
    def y_of(z):
        """The front of a stone at this height: it narrows towards the top."""
        t = (z - (GROUND - 0.2)) / (2 * hz)
        return -STONE_HALF[1] * (1.0 - STONE_TAPER * t)

    for s, names in ((-1, ("f", "u", "r", "k")), (1, ("th", "h", "o", "t"))):
        for i, name in enumerate(names):
            _rune(m, name, s * STONE_X, 3.25 - i * 0.74, 0.5, y_of)
    mt.export("portal_glow", m)


if __name__ == "__main__":
    os.makedirs(mt.OUT, exist_ok=True)
    only = [a for a in sys.argv[sys.argv.index("--") + 1:]] if "--" in sys.argv else []
    for build in (mound_stone, mound_wood, mound_glow, longhouse_wood, longhouse_stone, longhouse_glow, portal_stone,
                  portal_glow):
        if not only or build.__name__.split("_")[0] in only:
            build()
