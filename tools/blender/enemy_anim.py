"""The enemies' animations: run by enemy_build.py / enemy_wolf.py (not on its own).

ANIMS[kind][name] = (frames at 30 fps, fn(u)) where fn takes u in 0..1 and
returns a pose for enemy_common.make_apply(): {bone: (rx, ry, rz)} in degrees
about the rig's axes relative to the parent bone, "<bone>_loc": metres,
"<bone>_at": (x, y, z, weight) pulls an absolute bone (axe, shield, staff)
towards a fixed spot in the rig's space (a dropped weapon on the ground).

    +X the figure's left, -Y forward, +Z up
    rx(+) leans the body forward / swings a hanging limb back
    ry(+) lowers the left arm from the T-pose (the right one with ry(-))
    rz(+) turns to the figure's left

The clips are written as key poses with eases (anticipation, a fast action,
overshoot and settle), with the head, weapons, cloth, tail and ears running a
little late (overlap). The legs are placed with IK, so in the gaits a foot on
the ground moves back at exactly the clip's speed: SPEEDS[name] is the ground
speed in m/s the clip is made for at speed 1 (PlatformEnemy.GAIT mirrors it
and scales the playback by the real speed, so the feet do not slide).

The names are what scripts/platformer/platform_enemy.gd plays; LOOPS are
the ones that repeat (EnemyArt.LOOPS mirrors it).
"""
from math import acos, atan2, cos, degrees, hypot, pi, radians, sin

TAU = 2 * pi
SPEEDS = {}
LOOPS = ("idle", "walk", "run", "stalk", "wait", "flee", "block_hold", "stagger_hold")


def clamp(k, a=0.0, b=1.0):
    return max(a, min(b, k))


def smooth(k):
    k = clamp(k)
    return k * k * (3.0 - 2.0 * k)


def ease_in(k):
    k = clamp(k)
    return k * k


def ease_out(k):
    k = clamp(k)
    return 1.0 - (1.0 - k) ** 2


def whip(k):
    """Slow start, very fast end: a blow."""
    k = clamp(k)
    return k ** 3


def over(k):
    """Arrives fast, goes a little past and comes back."""
    k = clamp(k) - 1.0
    return k * k * (2.70158 * k + 1.70158) + 1.0


def ch(u, *keys, ease=smooth):
    """A channel: (u, value) keys, eased from one to the next."""
    if u <= keys[0][0]:
        return keys[0][1]
    for (u0, v0), (u1, v1) in zip(keys, keys[1:]):
        if u <= u1:
            return v0 + (v1 - v0) * ease((u - u0) / (u1 - u0))
    return keys[-1][1]


def mix(a, b, k):
    out = {}
    for key in set(a) | set(b):
        va = a.get(key)
        vb = b.get(key)
        if va is None:
            va = (vb[:3] + (0,)) if key.endswith("_at") else (0,) * len(vb)
        if vb is None:
            vb = (va[:3] + (0,)) if key.endswith("_at") else (0,) * len(va)
        out[key] = tuple(x + (y - x) * k for x, y in zip(va, vb))
    return out


def seq(u, *keys):
    """Key poses (u, pose[, ease]): the ease is the one used to arrive at that key."""
    if u <= keys[0][0]:
        return dict(keys[0][1])
    for k0, k1 in zip(keys, keys[1:]):
        if u <= k1[0]:
            e = k1[2] if len(k1) > 2 else smooth
            return mix(k0[1], k1[1], e((u - k0[0]) / (k1[0] - k0[0])))
    return dict(keys[-1][1])


def add(*poses):
    """Sums poses (angles and offsets add up)."""
    out = {}
    for p in poses:
        for key, val in p.items():
            old = out.get(key)
            out[key] = tuple(val) if old is None else tuple(a + b for a, b in zip(old, val))
    return out


def late(fn, u, delays):
    """Overlap: the bones in `delays` show the pose of a moment (in u) ago."""
    pose = fn(u)
    for bone, d in delays.items():
        old = fn(max(0.0, u - d))
        if bone in old:
            pose[bone] = old[bone]
    return pose


def arm(tag, down=75.0, fwd=0.0, elbow=10.0, yaw=0.0, wrist=0.0):
    """An arm lowered `down` degrees from the T-pose (negative: raised), swung
    `fwd` degrees forward about the shoulder (for a hanging arm), turned `yaw`
    degrees forward about the vertical (for an arm held out), elbow bent."""
    s = 1.0 if tag == "L" else -1.0
    return {"upper_arm." + tag: (-fwd, s * down, -s * yaw), "forearm." + tag: (0, 0, -s * elbow),
            "hand." + tag: (0, s * wrist, 0)}


def step_cycle(th, reach, lift, stance, toe_off=25.0, strike=-10.0, kick=30.0):
    """Where one foot is in its stride (th 0..1; at 0 it lands in front):
    (forward, up, pitch). On the ground it moves back at a steady speed."""
    th %= 1.0
    if th < stance:
        k = th / stance
        return reach * (1.0 - 2.0 * k), 0.0, ch(k, (0.0, strike), (0.2, 0.0), (0.62, 0.0), (1.0, toe_off))
    k = (th - stance) / (1.0 - stance)
    fwd = -reach + 2.0 * reach * smooth(k ** 0.9)
    up = lift * sin(pi * k ** 0.8) ** 1.2
    return fwd, up, ch(k, (0.0, toe_off), (0.3, kick), (0.75, 4.0), (1.0, strike))


def stride(name, frames, speed, stance):
    """Registers a gait clip's ground speed; returns the reach (half a step) that fits it."""
    SPEEDS[name] = speed
    return speed * stance * (frames / 30.0) / 2.0


ANIMS = {}

# =============================================================================================
# Two-legged figures
# =============================================================================================
if KIND != "wolf":
    def _f(v):
        return -v.y

    TH0 = atan2(_f(J["knee"]) - _f(J["hip"]), J["hip"].z - J["knee"].z)
    LL1 = hypot(_f(J["knee"]) - _f(J["hip"]), J["hip"].z - J["knee"].z)
    SH0 = atan2(_f(J["ankle"]) - _f(J["knee"]), J["knee"].z - J["ankle"].z)
    LL2 = hypot(_f(J["ankle"]) - _f(J["knee"]), J["knee"].z - J["ankle"].z)
    AX = _f(J["ankle"]) - _f(J["hip"])
    AZ = J["ankle"].z - J["hip"].z
    FOOT = hypot(_f(J["toe"]) - _f(J["ankle"]), J["ankle"].z - J["toe"].z)

    def leg(tag, fwd=0.0, up=0.0, pitch=0.0, shift=0.0, drop=0.0, splay=0.0):
        """IK in the side plane: the ankle `fwd` metres ahead of and `up` above
        where it stands in the rest pose, the hips moved `shift` forward and
        `drop` down; `pitch` lifts the heel."""
        s = 1.0 if tag == "L" else -1.0
        if pitch > 0.0:
            up += 0.55 * FOOT * sin(radians(pitch))
        dx = AX + fwd - shift
        dz = AZ + up + drop
        d = clamp(hypot(dx, dz), abs(LL1 - LL2) + 1e-3, LL1 + LL2 - 1e-4)
        th = atan2(dx, -dz) + acos(clamp((LL1 * LL1 + d * d - LL2 * LL2) / (2 * LL1 * d), -1, 1))
        ph = th - (pi - acos(clamp((LL1 * LL1 + LL2 * LL2 - d * d) / (2 * LL1 * LL2), -1, 1)))
        return {"thigh." + tag: (-degrees(th - TH0), -s * splay, 0),
                "shin." + tag: (degrees((th - TH0) - (ph - SH0)), 0, 0),
                "foot." + tag: (degrees(ph - SH0) + pitch, 0, 0)}

    def feet(L=(0, 0, 0), R=(0, 0, 0), drop=0.0, shift=0.0, sway=0.0, yaw=0.0, splay=0.0):
        # The hips' turn carries one hip joint forward and the other back.
        turn = J["hip"].x * sin(radians(yaw))
        pose = leg("L", *L, shift=shift - turn, drop=drop, splay=splay)
        pose.update(leg("R", *R, shift=shift + turn, drop=drop, splay=splay))
        pose["hips_loc"] = (sway, -shift, -drop)
        pose["hips"] = (0, 0, yaw)
        return pose

    def torso(lean=0.0, twist=0.0, side=0.0, hunch=0.0, nod=0.0, look=0.0, tilt=0.0):
        return {"spine": (lean * 0.5, side * 0.5, twist * 0.4), "chest": (lean * 0.5 + hunch, side * 0.5, twist * 0.6),
                "neck": (nod * 0.4, 0, look * 0.4), "head": (nod * 0.6, tilt, look * 0.6)}

    def hp(L=(0, 0, 0), R=(0, 0, 0), drop=0.0, shift=0.0, sway=0.0, yaw=0.0, lean=0.0, twist=0.0, side=0.0,
           hunch=0.0, nod=0.0, look=0.0, tilt=0.0, la=(75, 0, 10, 0), ra=(75, 0, 10, 0), lw=0.0, rw=0.0, **extra):
        """A whole key pose. la/ra: (down, fwd, elbow, yaw) of each arm; extra: other bones by name."""
        p = feet(L, R, drop, shift, sway, yaw)
        p.update(torso(lean, twist, side, hunch, nod, look, tilt))
        p.update(arm("L", *la, wrist=lw))
        p.update(arm("R", *ra, wrist=rw))
        p.update(extra)
        return p

    def gait(u, base, reach, lift, stance, cl=0.0, cr=0.0, drop=0.05, bounce=0.012, sway=0.012, yaw=5.0, twist=7.0,
             low=0.0, lift_r=None, reach_r=None, **cyc):
        """A stride on top of the pose `base` (u 0..1: the left foot lands at 0,
        the right at 0.5). The hips are lowest at u = `low` of each step, sway
        over the standing foot and turn with the legs; the chest turns the
        other way."""
        a = TAU * u
        fl = step_cycle(u, reach, lift, stance, **cyc)
        fr = step_cycle(u + 0.5, reach if reach_r is None else reach_r, lift if lift_r is None else lift_r, stance, **cyc)
        p = dict(base)
        p.update(feet((fl[0] + cl, fl[1], fl[2]), (fr[0] + cr, fr[1], fr[2]),
                      drop=drop + bounce * cos(2 * (a - TAU * low)), sway=sway * sin(a + 0.4), yaw=-yaw * cos(a)))
        return add(p, {"spine": (0, -1.5 * sin(a), yaw * 0.5 * cos(a)), "chest": (1.2 * sin(2 * a), 0, (twist + yaw * 0.5) * cos(a)),
                       "head": (-1.2 * sin(2 * a - 0.8), 0, -twist * 0.6 * cos(a))})

    def reel(u, base, back=0.1, arch=20.0, fling=30.0):
        """Hit from the front: the chest is knocked back first, the head and the
        arms follow, a step back catches the weight, then it comes back up."""
        k = ch(u, (0.0, 0.0), (0.22, 1.0), (0.55, 0.75), (1.0, 0.12))
        kh = ch(u, (0.0, 0.0), (0.12, -0.3), (0.38, 1.0), (1.0, 0.1))  # the head whips after the chest
        p = add(base, {"spine": (-arch * 0.5 * k, 0, 6 * k), "chest": (-arch * k, 0, 0), "neck": (arch * 0.3 * kh, 0, 0),
                       "head": (-arch * kh, 6 * kh, 0), "upper_arm.L": (10 * k, -fling * k, 0),
                       "upper_arm.R": (10 * k, fling * k, 0)})
        hl = base.get("hips_loc", (0, 0, 0))
        p["hips_loc"] = (hl[0], hl[1] + back * k, hl[2] - 0.03 * k)
        return p

# ---------------------------------------------------------------------------------------------
# Vette: a goblin. Crouched and wide, long arms; fidgets, scurries, hops, pounces, steals.
# ---------------------------------------------------------------------------------------------
if KIND == "vette":
    def v_base(c=1.0, look=0.0):
        return hp(L=(0.2 * c, 0, 0), R=(-0.16 * c, 0, 0), drop=0.17 * c + 0.02, shift=0.02, lean=52 * c, hunch=6 * c,
                  twist=-10, nod=-46 * c, look=look - 12, tilt=6, la=(60, 52, 50, 0), ra=(56, 30, 66, 0),
                  lw=10, rw=-10)

    V = v_base()

    def v_wait(u):
        a = TAU * u
        dart = ch(u, (0.0, 0.0), (0.1, 26.0), (0.4, 26.0), (0.5, -18.0), (0.85, -18.0), (1.0, 0.0), ease=over)
        p = add(v_base(1.0 + 0.05 * sin(a * 2)), {"head": (0, 0, dart), "neck": (0, 0, dart * 0.3),
                                                 "upper_arm.L": (5 * sin(a * 2), 0, 0), "upper_arm.R": (-6 * sin(a * 2 + 1), 0, 0),
                                                 "hand.L": (0, 0, 14 * sin(a * 4)), "hand.R": (0, 0, 16 * sin(a * 4 + 2)),
                                                 "chest": (2.5 * sin(a * 2), 0, 0)})
        return p

    V_RUN_R = stride("run", 10, 3.2, 0.42)
    V_RUN = hp(drop=0.14, lean=58, hunch=4, nod=-52, look=-8, la=(74, -4, 40, 0), ra=(70, -10, 46, 0))

    def v_run(u, flee=False):
        a = TAU * u
        p = gait(u, V_RUN, V_RUN_R, 0.16, 0.42, drop=0.15, bounce=0.03, low=0.2, sway=0.02, yaw=12, twist=14,
                 toe_off=35, strike=-6, kick=60)
        if flee:
            # Arms over its head with the loot, cackling.
            p.update(arm("L", -58, 0, 50 + 10 * sin(a), 30))
            p.update(arm("R", -52, 0, 46 - 10 * sin(a), 30))
            return add(p, {"head": (-10, 0, 8 * sin(a))})
        # The long arms trail behind and flap with the stride.
        return add(p, {"upper_arm.L": (14 * sin(a - 1.0), 0, 0), "upper_arm.R": (-14 * sin(a - 1.0), 0, 0),
                       "forearm.L": (0, 0, -12 * sin(a - 2.0)), "forearm.R": (0, 0, -12 * sin(a - 2.0))})

    V_COIL = hp(L=(0.1, 0, 0), R=(-0.08, 0, 0), drop=0.29, shift=-0.02, lean=64, nod=-56, look=-8,
                la=(66, -46, 24, 0), ra=(62, -50, 28, 0))
    V_AIR = hp(L=(0.16, 0.2, 30), R=(-0.3, 0.1, 50), drop=0.0, lean=30, nod=-30, look=-8,
               la=(10, 0, 20, 60), ra=(14, 0, 24, 54), lw=-20, rw=20)
    V_TUCK = hp(L=(0.22, 0.24, 0), R=(0.1, 0.2, 0), drop=0.02, lean=44, nod=-36, look=-8,
                la=(40, 40, 60, 20), ra=(44, 50, 66, 20))
    V_LAND = hp(L=(0.24, 0, 0), R=(-0.2, 0, 10), drop=0.31, lean=66, nod=-50, look=-8,
                la=(62, 60, 30, 0), ra=(58, 40, 40, 0))

    def v_hop(u):
        # Off the ground with a stretch (the game has already launched it), tucked over the top, reaching down.
        return late(lambda k: seq(k, (0.0, V_COIL), (0.22, V_AIR, ease_out), (0.6, V_TUCK), (1.0, add(V_TUCK, {"thigh.L": (20, 0, 0), "thigh.R": (10, 0, 0)}))),
                    u, {"head": 0.08, "forearm.L": 0.1, "forearm.R": 0.1})

    def v_land(u):
        return seq(u, (0.0, V_LAND), (0.5, v_base(0.9), over), (1.0, V))

    def v_pounce_windup(u):
        # Sinks low, rump up and wiggling, claws drawn back: here it comes.
        wig = 9.0 * sin(TAU * u * 3.0) * smooth(u * 2.5)
        return add(seq(u, (0.0, V), (0.35, V_COIL, ease_out), (1.0, add(V_COIL, {"hips_loc": (0, 0.03, -0.02)}))),
                   {"hips": (0, wig, 0), "spine": (0, -wig, 0), "head": (0, 0, -wig * 0.6)})

    V_POUNCE = hp(L=(-0.22, 0.12, 50), R=(-0.36, 0.06, 60), drop=-0.02, lean=40, nod=-44, look=-8,
                  la=(4, 0, 30, 78), ra=(8, 0, 34, 74), lw=-30, rw=30)

    def v_pounce(u):
        return late(lambda k: seq(k, (0.0, V_COIL), (0.3, V_POUNCE, ease_out), (1.0, add(V_POUNCE, {"forearm.L": (0, 0, 14), "forearm.R": (0, 0, -14)}))),
                    u, {"head": 0.1})

    def v_rest(u):
        # Lands in a heap, shakes its head, back up.
        shake = 16.0 * sin(TAU * u * 4.0) * (1.0 - u) * smooth(u * 4)
        return add(seq(u, (0.0, V_LAND), (0.2, add(V_LAND, {"hips_loc": (0, 0, -0.04)})), (0.7, v_base(1.05)), (1.0, V)),
                   {"head": (0, 0, shake)})

    def v_stagger(u):
        # Dizzy: wobbling round with its arms hanging.
        a = TAU * u
        wob = hp(L=(0.1, 0, 0), R=(-0.1, 0, 0), drop=0.12, lean=20, nod=-10, la=(74, 0, 14, 0), ra=(74, 0, 14, 0))
        k = smooth(u * 5) * (1.0 - smooth((u - 0.8) * 5))
        return mix(V, add(wob, {"spine": (10 * sin(a * 2), 12 * cos(a * 2), 0), "head": (14 * sin(a * 2 - 1), 18 * cos(a * 2 - 1), 0),
                                "hips_loc": (0.04 * cos(a * 2), 0.05, 0), "upper_arm.L": (10 * sin(a * 2 - 2), 0, 0),
                                "upper_arm.R": (10 * cos(a * 2 - 2), 0, 0)}), k)

    def v_death(u):
        # A comic backflip: flung up, legs over head, lands on its head and flops flat on its back.
        k = ch(u, (0.0, 0.0), (0.5, 1.0), ease=ease_out)
        flail = hp(L=(0.1, 0.25, 0), R=(-0.1, 0.3, 0), drop=0.0, lean=-10, nod=-20,
                   la=(-20, 0, 30, 0), ra=(-30, 0, 20, 0))
        flop = hp(L=(0.3, 0.2, 0), R=(0.1, 0.3, 0), drop=0.0, lean=-6, nod=-10, la=(20, 0, 10, 0), ra=(10, 0, 30, 0))
        a = TAU * u
        p = seq(u, (0.0, V), (0.12, flail, ease_out), (0.62, add(flail, {"thigh.L": (-30, 0, 0), "shin.R": (40, 0, 0)})), (0.8, flop), (1.0, flop))
        p = add(p, {"shin.L": (20 * sin(a * 3) * (1 - u), 0, 0), "forearm.R": (0, 0, 20 * sin(a * 3) * (1 - u))})
        spin = ch(u, (0.0, 0.0), (0.56, -180.0), (0.7, -176.0), (0.76, -184.0), (1.0, -90.0))
        height = 0.5 * H * sin(pi * clamp(u / 0.56)) ** 0.8
        p["root"] = (spin, 0, 0)
        # It turns about its middle (not its feet), lands on its head, teeters, and topples on its back.
        mid = 0.36 * H
        ang = radians(spin)
        centre = mid + height - (mid - 0.14) * smooth((u - 0.76) / 0.24)
        p["root_loc"] = (0, mid * sin(ang), centre - mid * cos(ang))
        return p

    ANIMS["vette"] = {
        "wait": (44, v_wait),
        "run": (10, v_run),
        "flee": (10, lambda u: v_run(u, True)),
        "hop": (12, v_hop),
        "land": (8, v_land),
        "pounce_windup": (12, v_pounce_windup),
        "pounce": (10, v_pounce),
        "rest": (16, v_rest),
        "hurt": (9, lambda u: reel(u, V, 0.1, 30, 40)),
        "stagger": (36, v_stagger),
        "death": (27, v_death),
    }

# ---------------------------------------------------------------------------------------------
# Viking: a guarded fighting stance behind his shield; shuffles; chop, jab, shield bash.
# ---------------------------------------------------------------------------------------------
if KIND in ("viking", "draug"):
    GROUND_AXE = (-0.34, -0.5, 0.05)  # where a dropped axe lies: to his right, in front
    SH_HOLD = (0, 0, 0)

if KIND == "viking":
    def k_pose(**kw):
        d = dict(L=(0.17, 0, 0), R=(-0.17, 0, 0), drop=0.08, lean=8, twist=-14, look=2, nod=2,
                 la=(72, 20, 74, 20), ra=(70, -18, 48, 0), axe=(-25, 0, 0), shield=(0, 0, -30))
        d.update(kw)
        return hp(**d)

    G = k_pose()

    def k_idle(u):
        a = TAU * u
        b = sin(a * 2)  # two breaths a loop; the weight goes from foot to foot once
        return add(k_pose(drop=0.08 + 0.008 * b, sway=0.014 * sin(a), shift=0.01 * sin(a)),
                   {"chest": (-2.2 * b, 0, 1.5 * sin(a)), "upper_arm.L": (2.0 * sin(a * 2 - 0.8), 1.5 * b, 0),
                    "upper_arm.R": (0, -1.5 * b, 0), "axe": (4 * sin(a * 2 - 1.2), 0, 0), "shield": (1.5 * sin(a * 2 - 1.0), 0, 2 * sin(a)),
                    "head": (1.5 * b, 0, 5 * sin(a - 0.6))})

    K_WALK_R = stride("walk", 16, 1.1, 0.62)

    def k_walk(u):
        # A fighter's shuffle: the shield foot leads, the back foot follows, they never cross.
        a = TAU * u
        p = gait(u, G, K_WALK_R, 0.07, 0.62, cl=0.17, cr=-0.17, drop=0.09, bounce=0.014, low=0.05, sway=0.016, yaw=3, twist=4,
                 toe_off=18, strike=-8, kick=12)
        return add(p, {"upper_arm.L": (3 * sin(2 * a - 1.2), 0, 0), "shield": (2.5 * sin(2 * a - 1.5), 0, 2 * sin(a - 0.5)),
                       "axe": (6 * sin(2 * a - 1.6), 0, 0), "upper_arm.R": (5 * sin(a - 0.6), 0, 0)})

    # --- the chop: a big overhead blow ---
    K_DIP = k_pose(drop=0.14, lean=16, twist=-18, ra=(66, 10, 60, 0), axe=(10, 0, 0), shift=0.03)
    K_UP = k_pose(L=(0.2, 0, 0), R=(-0.2, 0, 0), drop=0.05, shift=-0.07, lean=-12, twist=-30, look=18, nod=-4,
                  la=(62, 12, 70, 0), ra=(-72, 12, -34, 0), axe=(-128, 0, 0), shield=(0, 0, -62))
    K_DOWN = k_pose(L=(0.36, 0, 0), R=(-0.22, 0, 30), drop=0.2, shift=0.16, lean=38, twist=22, look=-14, nod=-16,
                    la=(66, -24, 50, 0), ra=(26, 0, 12, 74), axe=(52, 0, 0), shield=(10, 0, -78))
    K_STUCK = k_pose(L=(0.36, 0, 0), R=(-0.22, 0, 24), drop=0.24, shift=0.15, lean=34, twist=16, look=-8, nod=0,
                     la=(70, -10, 40, 0), ra=(52, 30, 22, 30), axe=(66, 0, 0), shield=(14, 0, -74))

    def k_chop_windup(u):
        shake = 2.2 * sin(TAU * u * 5) * smooth((u - 0.45) * 3)
        f = lambda k: seq(k, (0.0, G), (0.2, K_DIP, ease_out), (0.55, K_UP, over),
                          (1.0, add(K_UP, {"spine": (-4, 0, 0), "axe": (-10, 0, 0), "hips_loc": (0, 0.02, 0)})))
        return add(late(f, u, {"head": 0.06, "axe": 0.05, "shield": 0.08}), {"axe": (shake, 0, 0), "upper_arm.R": (0, shake, 0)})

    def k_chop(u):
        f = lambda k: seq(k, (0.0, K_UP), (0.5, K_DOWN, whip), (0.7, add(K_DOWN, {"axe": (12, 0, 0), "hips_loc": (0, 0, -0.03)})),
                          (1.0, K_STUCK))
        return late(f, u, {"head": 0.1, "shield": 0.12})

    def k_chop_rest(u):
        # The axe is stuck in the ground: he heaves at it, wrenches it free, and is back on guard.
        b = sin(TAU * u * 3) * (1.0 - smooth((u - 0.5) * 3))
        heave = add(K_STUCK, {"spine": (-8, 0, 0), "chest": (-6, 0, 0), "upper_arm.R": (0, 8, 0), "hips_loc": (0, 0.02, 0.03)})
        f = lambda k: seq(k, (0.0, K_STUCK), (0.45, K_STUCK), (0.62, heave, ease_in), (0.8, add(G, {"axe": (-50, 0, 0), "spine": (-8, 0, 0)}), ease_out),
                          (1.0, G))
        return add(late(f, u, {"head": 0.07, "shield": 0.06}), {"chest": (3 * b, 0, 0), "head": (2 * b, 0, 0)})

    # --- the jab: quick, from behind the shield ---
    K_COIL = k_pose(drop=0.15, shift=-0.03, lean=16, twist=-34, look=24, la=(60, 40, 92, 26), ra=(58, -52, 96, 0),
                    axe=(-6, 0, 0), shield=(0, 0, -20))
    K_JAB = k_pose(L=(0.34, 0, 0), R=(-0.2, 0, 24), drop=0.15, shift=0.17, lean=24, twist=26, look=-20,
                   la=(68, -6, 60, 0), ra=(10, 0, 4, 84), axe=(-4, 0, 0), shield=(6, 0, -70))

    def k_jab_windup(u):
        return late(lambda k: seq(k, (0.0, G), (0.6, K_COIL, over), (1.0, add(K_COIL, {"hips_loc": (0, 0.015, -0.01)}))),
                    u, {"head": 0.08})

    def k_jab(u):
        return late(lambda k: seq(k, (0.0, K_COIL), (0.55, K_JAB, whip), (1.0, add(K_JAB, {"upper_arm.R": (0, 0, 4)}))),
                    u, {"head": 0.12, "shield": 0.1})

    def k_jab_rest(u):
        return late(lambda k: seq(k, (0.0, K_JAB), (0.3, K_JAB), (0.75, add(G, {"hips_loc": (0, 0.02, 0)}), smooth), (1.0, G)),
                    u, {"head": 0.06})

    # --- the shield bash: breaks a guard ---
    K_BCOIL = k_pose(L=(0.12, 0, 0), R=(-0.24, 0, 0), drop=0.17, shift=-0.1, lean=10, twist=38, look=-30,
                     la=(52, 30, 112, 50), ra=(74, -26, 40, 0), axe=(-30, 0, 0), shield=(0, 0, 34))
    K_BASH = k_pose(L=(0.4, 0, 0), R=(-0.26, 0, 34), drop=0.16, shift=0.22, lean=26, twist=-34, look=30,
                    la=(18, 0, 14, 82), ra=(76, -44, 30, 0), axe=(10, 0, 0), shield=(-6, 0, 0))

    def k_bash_windup(u):
        shake = 1.6 * sin(TAU * u * 6) * smooth((u - 0.5) * 3)
        return add(late(lambda k: seq(k, (0.0, G), (0.16, add(G, {"hips_loc": (0, -0.03, 0)}), ease_out), (0.6, K_BCOIL, over), (1.0, K_BCOIL)),
                        u, {"head": 0.07, "axe": 0.08}), {"shield": (0, 0, shake), "upper_arm.L": (0, shake, 0)})

    def k_bash(u):
        return late(lambda k: seq(k, (0.0, K_BCOIL), (0.4, K_BASH, whip), (0.6, add(K_BASH, {"hips_loc": (0, -0.03, 0)})), (1.0, K_BASH)),
                    u, {"head": 0.12, "axe": 0.15, "upper_arm.R": 0.1})

    def k_bash_rest(u):
        # Overreached: stumbles a step, shield arm wide, then pulls himself together.
        open_ = k_pose(L=(0.3, 0, 0), R=(-0.1, 0, 0), drop=0.18, shift=0.14, lean=30, twist=-10,
                       la=(40, -10, 30, 30), ra=(76, 10, 30, 0), axe=(30, 0, 0), shield=(0, 0, -60))
        return late(lambda k: seq(k, (0.0, K_BASH), (0.3, open_, ease_out), (0.6, open_), (1.0, G)), u, {"head": 0.07, "axe": 0.08})

    # --- reactions ---
    K_BLOCK = k_pose(drop=0.15, shift=-0.02, lean=14, twist=-8, nod=10, la=(40, 50, 104, 34), ra=(72, -30, 60, 0),
                     axe=(-40, 0, 0), shield=(-4, 0, -18))
    K_BLOCK_UP = k_pose(drop=0.2, lean=6, twist=-6, nod=14, la=(-46, 20, 70, 40), ra=(72, -24, 56, 0),
                        axe=(-34, 0, 0), shield=(-74, 0, -10))

    def k_block(u):
        return late(lambda k: seq(k, (0.0, G), (0.55, K_BLOCK, over), (1.0, K_BLOCK)), u, {"head": 0.1})

    def k_block_up(u):
        return late(lambda k: seq(k, (0.0, G), (0.55, K_BLOCK_UP, over), (1.0, K_BLOCK_UP)), u, {"head": 0.1})

    def k_block_hit(u):
        # A blow lands on the shield: it gives, he is shoved back on his heels, and braces again.
        k = ch(u, (0.0, 0.0), (0.2, 1.0), (1.0, 0.0), ease=ease_out)
        return add(K_BLOCK, {"upper_arm.L": (-14 * k, 0, 0), "forearm.L": (0, 0, -10 * k), "spine": (-8 * k, 0, 0),
                             "shield": (-8 * k, 0, 6 * k), "hips_loc": (0, 0.06 * k, -0.03 * k), "head": (6 * k, 0, 0)})

    def k_stagger(u):
        # Parried or guard broken: the shield is thrown wide, he reels back off balance, wide open.
        a = TAU * u
        open_ = k_pose(L=(0.1, 0, 0), R=(-0.26, 0, 0), drop=0.12, shift=-0.14, lean=-20, twist=24, look=-10, nod=-16,
                       la=(24, -30, 30, -20), ra=(50, -30, 40, 0), axe=(30, 0, 0), shield=(-20, 0, 60))
        sag = k_pose(L=(0.14, 0, 0), R=(-0.2, 0, 0), drop=0.2, shift=-0.04, lean=22, twist=6, nod=14,
                     la=(60, 0, 40, 0), ra=(72, 0, 30, 0), axe=(40, 0, 0), shield=(10, 0, -50))
        f = lambda k: seq(k, (0.0, G), (0.12, open_, ease_out), (0.4, add(open_, {"hips_loc": (0, 0.05, 0)})), (0.7, sag), (0.88, sag), (1.0, G))
        return add(late(f, u, {"head": 0.07, "axe": 0.06}), {"head": (3 * sin(a * 3), 4 * sin(a * 2), 0)})

    def k_death(u):
        # Staggers, drops to his knees (the axe slips from his hand), and topples forward on his face;
        # the shield rolls away.
        hit = k_pose(L=(0.12, 0, 0), R=(-0.26, 0, 0), drop=0.1, shift=-0.12, lean=-24, twist=10, nod=-20,
                     la=(30, -20, 40, 0), ra=(40, -30, 30, 0), axe=(20, 0, 0), shield=(-10, 0, 20))
        knees = hp(L=(-0.3, 0.02, 60), R=(-0.4, 0.02, 60), drop=0.52, shift=0.0, lean=10, nod=24,
                   la=(76, 0, 14, 0), ra=(78, 0, 10, 0))
        flat = hp(L=(0.0, 0.0, 30), R=(-0.06, 0.0, 40), drop=0.0, shift=0.0, lean=-6, nod=-10,
                  la=(40, 60, 30, 0), ra=(30, 40, 50, 0))
        f = lambda k: seq(k, (0.0, G), (0.1, hit, ease_out), (0.26, hit), (0.48, knees, ease_in), (0.62, add(knees, {"spine": (6, 0, 0)})),
                          (0.84, flat, ease_in), (1.0, flat))
        p = late(f, u, {"head": 0.05, "upper_arm.L": 0.03, "upper_arm.R": 0.03})
        topple = ch(u, (0.62, 0.0), (0.84, 80.0), (0.9, 76.0), (1.0, 80.0), ease=ease_in)
        p["root"] = (topple, 0, 0)
        p["root_loc"] = (0, 0.4 * topple / 80.0, 0.2 * sin(radians(topple)))
        drop = ch(u, (0.26, 0.0), (0.5, 1.0), ease=ease_in)
        p["axe"] = (ch(u, (0.26, 20.0), (0.5, 4.0)), ch(u, (0.26, 0.0), (0.5, 90.0)), ch(u, (0.26, 0.0), (0.5, 40.0), (0.58, 28.0), (0.66, 34.0)))
        p["axe_at"] = GROUND_AXE + (drop,)
        # The shield comes off, lands on its rim and rolls ahead, then wobbles flat.
        roll = ch(u, (0.4, 0.0), (0.92, 1.0), ease=ease_out)
        p["shield"] = (ch(u, (0.9, 0.0), (1.0, -60.0)), -520 * roll, -90 * smooth((u - 0.36) / 0.12))
        p["shield_at"] = (0.3, -0.5 - 1.1 * roll, 0.36 - 0.26 * smooth((u - 0.9) / 0.1), smooth((u - 0.34) / 0.14))
        return p

    ANIMS["viking"] = {
        "idle": (60, k_idle),
        "walk": (16, k_walk),
        "chop_windup": (18, k_chop_windup),
        "chop": (6, k_chop),
        "chop_rest": (24, k_chop_rest),
        "jab_windup": (11, k_jab_windup),
        "jab": (4, k_jab),
        "jab_rest": (14, k_jab_rest),
        "bash_windup": (17, k_bash_windup),
        "bash": (8, k_bash),
        "bash_rest": (21, k_bash_rest),
        "block": (8, k_block),
        "block_up": (8, k_block_up),
        "block_hit": (9, k_block_hit),
        "hurt": (10, lambda u: reel(u, G, 0.1, 22, 26)),
        "stagger": (40, k_stagger),
        "death": (39, k_death),
    }

# ---------------------------------------------------------------------------------------------
# Draug: stiff, slouching, dragging a leg and its axe; a slow heavy swing, a grab; falls to a
# heap of bones and rises again, angrier; bursts apart at the end.
# ---------------------------------------------------------------------------------------------
if KIND == "draug":
    def d_pose(**kw):
        d = dict(L=(0.1, 0, 0), R=(-0.14, 0, 0), drop=0.07, lean=26, hunch=6, twist=-8, nod=-12, tilt=10, look=-4,
                 la=(72, 12, 46, 8), ra=(80, 4, 14, 0), axe=(52, 0, 0), shield=(8, 0, -36),
                 cape1=(-24, 0, 0), cape2=(-4, 0, 0), cape3=(0, 0, 0))
        d.update(kw)
        return hp(**d)

    D = d_pose()

    def d_cape(a, amount=1.0, lift=0.0):
        return {"cape1": (lift * 0.5 + 3 * amount * sin(a - 0.6), 0, 2 * amount * sin(a)),
                "cape2": (lift * 0.8 + 5 * amount * sin(a - 1.4), 0, 0), "cape3": (lift + 8 * amount * sin(a - 2.2), 0, 0)}

    def d_idle(u):
        a = TAU * u
        twitch = ch(u, (0.6, 0.0), (0.64, 14.0), (0.7, -6.0), (0.78, 0.0), ease=ease_out)
        return add(d_pose(drop=0.07 + 0.006 * sin(a), sway=0.02 * sin(a)), d_cape(a, 0.5),
                   {"chest": (2 * sin(a), 3 * sin(a), 0), "head": (0, twitch, 5 * sin(a * 2)), "upper_arm.R": (2 * sin(a - 1), 0, 0),
                    "axe": (2 * sin(a - 1.2), 0, 0)})

    def d_gait(u, name, reach, speed_up=1.0):
        a = TAU * u
        # The left leg steps and takes the weight with a lurch; the right is stiff and dragged after it.
        p = gait(u, D, reach, 0.08, 0.68, cl=0.1, cr=-0.12, drop=0.08, bounce=0.02, low=0.08, sway=0.035, yaw=4, twist=5,
                 lift_r=0.012, toe_off=10, strike=-4, kick=8)
        lurch = sin(a - 0.5)
        return add(p, d_cape(a, 1.0 * speed_up, 1.5 * speed_up),
                   {"spine": (4 * lurch, 5 * sin(a), 0), "chest": (3 * lurch, 4 * sin(a), 0), "head": (-4 * sin(a - 1.2), 6 * sin(a - 0.9), 0),
                    "upper_arm.R": (7 * sin(a - 0.8), 0, 0), "upper_arm.L": (-4 * sin(a - 0.8), 0, 0), "axe": (5 * sin(a - 1.5), 0, 0),
                    "shield": (3 * sin(a - 1.2), 0, 0)})

    D_WALK_R = stride("walk", 40, 0.7, 0.68)
    D_RUN_R = stride("run", 24, 1.2, 0.62)

    def d_run(u):
        # Risen again and angry: the same broken gait, faster, leaning into it, arms reaching.
        a = TAU * u
        base = d_pose(lean=36, nod=-26, la=(60, 40, 40, 10), ra=(70, 24, 30, 0), axe=(30, 0, 0), cape1=(-30, 0, 0))
        p = gait(u, base, D_RUN_R, 0.1, 0.62, cl=0.1, cr=-0.12, drop=0.1, bounce=0.03, low=0.08, sway=0.04, yaw=6, twist=8,
                 lift_r=0.02, toe_off=14, strike=-4, kick=10)
        return add(p, d_cape(a, 1.6, 5), {"spine": (5 * sin(a - 0.5), 6 * sin(a), 0), "head": (-5 * sin(a - 1.2), 8 * sin(a - 0.9), 6 * sin(a * 2)),
                                           "upper_arm.R": (10 * sin(a - 0.8), 0, 0), "upper_arm.L": (-8 * sin(a - 0.8), 0, 0),
                                           "axe": (8 * sin(a - 1.5), 0, 0)})

    # --- the heavy swing ---
    D_UP = d_pose(L=(0.14, 0, 0), R=(-0.18, 0, 0), drop=0.04, shift=-0.08, lean=-10, twist=-26, nod=-10, look=14,
                  la=(66, 0, 40, 0), ra=(-66, 10, -30, 0), axe=(-136, 0, 0), shield=(4, 0, -56), cape1=(8, 0, 0), cape2=(6, 0, 0))
    D_DOWN = d_pose(L=(0.34, 0, 0), R=(-0.2, 0, 26), drop=0.22, shift=0.16, lean=44, twist=20, nod=-24, look=-10,
                    la=(70, -30, 30, 0), ra=(30, 0, 10, 72), axe=(58, 0, 0), shield=(14, 0, -70), cape1=(-30, 0, 0), cape2=(-14, 0, 0))

    def d_swing_windup(u):
        shake = 3.0 * sin(TAU * u * 6) * smooth((u - 0.5) * 3)
        dip = d_pose(drop=0.14, lean=36, ra=(76, 16, 30, 0), axe=(40, 0, 0))
        f = lambda k: seq(k, (0.0, D), (0.18, dip, ease_out), (0.66, D_UP, smooth), (1.0, add(D_UP, {"spine": (-5, 0, 0), "axe": (-8, 0, 0)})))
        return add(late(f, u, {"head": 0.08, "axe": 0.06, "cape2": 0.08, "cape3": 0.14}), {"axe": (shake, 0, 0), "head": (0, shake, 0)})

    def d_swing(u):
        f = lambda k: seq(k, (0.0, D_UP), (0.5, D_DOWN, whip), (0.72, add(D_DOWN, {"axe": (10, 0, 0), "hips_loc": (0, 0, -0.03)})), (1.0, D_DOWN))
        return late(f, u, {"head": 0.12, "cape2": 0.15, "cape3": 0.3, "shield": 0.1})

    def d_swing_rest(u):
        b = sin(TAU * u * 2)
        f = lambda k: seq(k, (0.0, D_DOWN), (0.5, add(D_DOWN, {"hips_loc": (0, 0, -0.02)})), (0.8, add(D, {"axe": (-30, 0, 0), "spine": (-6, 0, 0)}), ease_in),
                          (1.0, D))
        return add(late(f, u, {"head": 0.08, "cape2": 0.06, "cape3": 0.12}), {"head": (0, 4 * b, 0), "chest": (2 * b, 0, 0)})

    # --- the grab: both arms reach for you ---
    D_REACH0 = d_pose(drop=0.16, shift=-0.06, lean=30, nod=-30, twist=10, la=(60, -30, 70, 0), ra=(70, -30, 60, 0),
                      axe=(60, 0, 0), shield=(0, 0, 40))
    D_REACH = d_pose(L=(0.38, 0, 0), R=(-0.24, 0, 30), drop=0.14, shift=0.2, lean=46, nod=-44, twist=-6,
                     la=(14, 0, 16, 74), ra=(18, 0, 20, 70), lw=-20, rw=20, axe=(70, 0, 30), shield=(0, 0, 70),
                     cape1=(-34, 0, 0), cape2=(-12, 0, 0))

    def d_grab_windup(u):
        shake = 2.0 * sin(TAU * u * 5) * smooth((u - 0.4) * 3)
        f = lambda k: seq(k, (0.0, D), (0.5, D_REACH0, over), (1.0, add(D_REACH0, {"hips_loc": (0, 0.02, -0.01)})))
        return add(late(f, u, {"head": 0.08, "cape3": 0.12}), {"forearm.L": (0, 0, shake), "forearm.R": (0, 0, -shake), "head": (0, shake * 2, 0)})

    def d_grab(u):
        f = lambda k: seq(k, (0.0, D_REACH0), (0.45, D_REACH, whip), (1.0, add(D_REACH, {"forearm.L": (0, 0, -30), "forearm.R": (0, 0, 30)})))
        return late(f, u, {"head": 0.1, "cape2": 0.15, "cape3": 0.3})

    def d_grab_rest(u):
        f = lambda k: seq(k, (0.0, add(D_REACH, {"forearm.L": (0, 0, -30), "forearm.R": (0, 0, 30)})), (0.4, D_REACH), (1.0, D))
        return late(f, u, {"head": 0.08, "cape3": 0.12})

    # --- bones ---
    D_HEAP = d_pose(L=(0.2, 0.0, 0), R=(0.05, 0.0, 0), drop=0.5, shift=0.14, lean=96, hunch=10, nod=30, tilt=14, twist=6,
                    la=(78, 46, 30, 0), ra=(82, 60, 24, 0), axe=(4, 90, 24), shield=(62, 0, -30),
                    cape1=(-58, 0, 0), cape2=(-22, 0, 0), cape3=(-10, 0, 0))
    D_HEAP["axe_at"] = GROUND_AXE + (1.0,)
    D_BUCKLE = d_pose(drop=0.3, lean=40, nod=20, la=(76, 10, 20, 0), ra=(80, 10, 10, 0), cape1=(10, 0, 0), cape2=(14, 0, 0), cape3=(20, 0, 0))
    D_BUCKLE["axe_at"] = GROUND_AXE + (0.5,)

    def d_bones(u):
        f = lambda k: seq(k, (0.0, D), (0.1, add(D, {"spine": (-12, 0, 0), "head": (-16, 0, 0), "hips_loc": (0, 0.05, 0.02)}), ease_out),
                          (0.3, D_BUCKLE, ease_in), (0.5, D_HEAP, ease_in), (0.58, add(D_HEAP, {"hips_loc": (0, 0, 0.03), "head": (-8, 0, 0)})),
                          (0.68, D_HEAP), (1.0, D_HEAP))
        return late(f, u, {"head": 0.06, "cape2": 0.05, "cape3": 0.1, "upper_arm.L": 0.03})

    def d_rise(u):
        # A twitch, the head snaps up, it drags itself upright in jerks and shudders.
        shake = 4.0 * sin(TAU * u * 7) * (1.0 - u) * smooth(u * 4)
        up1 = add(D_HEAP, {"head": (-40, 0, -14), "neck": (-20, 0, 0), "chest": (-14, 0, 0)})
        half = add(mix(D_HEAP, D, 0.55), {"spine": (16, 0, 0), "head": (-26, 0, 0), "chest": (0, 0, 12)})
        half.pop("axe_at", None)
        f = lambda k: seq(k, (0.0, D_HEAP), (0.12, add(D_HEAP, {"upper_arm.R": (14, 0, 0)}), over), (0.28, up1, over), (0.4, up1),
                          (0.66, half, ease_in), (0.72, half), (0.92, add(D, {"spine": (-8, 0, 0), "head": (-10, 0, 0)}), over), (1.0, D))
        return add(late(f, u, {"head": 0.04, "cape2": 0.06, "cape3": 0.12}), {"chest": (0, shake, 0), "head": (0, 0, shake)})

    def d_stagger(u):
        a = TAU * u
        open_ = d_pose(L=(0.06, 0, 0), R=(-0.24, 0, 0), drop=0.1, shift=-0.14, lean=-16, twist=20, nod=-24,
                       la=(30, -30, 30, -20), ra=(56, -30, 30, 0), axe=(40, 0, 0), shield=(-16, 0, 50), cape1=(-30, 0, 0))
        f = lambda k: seq(k, (0.0, D), (0.14, open_, ease_out), (0.5, add(open_, {"hips_loc": (0, 0.04, 0)})), (0.85, D), (1.0, D))
        return add(late(f, u, {"head": 0.08, "cape2": 0.08, "cape3": 0.16}), {"head": (0, 6 * sin(a * 3) * (1 - u), 0)})

    def d_death(u):
        # The final blow: it is thrown back and flies apart, limbs every way (the game adds the
        # bone shards, the mist and the bouncing helmet, and dissolves it).
        burst = d_pose(L=(0.3, 0.3, 0), R=(-0.4, 0.2, 0), drop=-0.1, shift=-0.2, lean=-40, twist=30, nod=-50, tilt=30,
                       la=(-30, -40, 60, 0), ra=(-10, -50, 40, 0), axe=(-80, 0, 40), shield=(-50, 60, 80),
                       cape1=(40, 0, 0), cape2=(30, 0, 0), cape3=(30, 0, 0))
        k = ch(u, (0.0, 0.0), (0.3, 1.0), ease=ease_out)
        p = mix(D, burst, k)
        p["root"] = (-50 * ease_out(u / 0.6), 0, 0)
        p["root_loc"] = (0, 0.25 * ease_out(u / 0.5), 0.35 * sin(pi * clamp(u / 0.9)) ** 0.7)
        p["axe_at"] = (-0.5, 0.2, 1.6 * sin(pi * clamp(u * 0.8)), smooth(u * 3))
        p["shield_at"] = (0.4, -0.9 * k, 0.9 * sin(pi * clamp(u * 0.9)) + 0.2, smooth(u * 3))
        for b, s in (("upper_arm.L", 1), ("upper_arm.R", -1), ("thigh.L", 1), ("thigh.R", -1), ("head", 0)):
            p[b + "_loc"] = (0.25 * s * k, -0.1 * k if b != "head" else 0.1 * k, 0.3 * k if b == "head" else (0.12 * k if "arm" in b else -0.05 * k))
        return p

    ANIMS["draug"] = {
        "idle": (70, d_idle),
        "walk": (40, lambda u: d_gait(u, "walk", D_WALK_R)),
        "run": (24, d_run),
        "swing_windup": (26, d_swing_windup),
        "swing": (8, d_swing),
        "swing_rest": (30, d_swing_rest),
        "grab_windup": (18, d_grab_windup),
        "grab": (9, d_grab),
        "grab_rest": (24, d_grab_rest),
        "bones": (30, d_bones),
        "rise": (30, d_rise),
        "hurt": (10, lambda u: reel(u, D, 0.05, 14, 14)),
        "stagger": (40, d_stagger),
        "death": (24, d_death),
    }

# ---------------------------------------------------------------------------------------------
# Volve: an old seeress who hovers a hand above the ground, her robe flowing; she glides,
# casts with her staff, plants rune traps, and comes apart in runes.
# ---------------------------------------------------------------------------------------------
if KIND == "volve":
    def s_pose(**kw):
        d = dict(lean=10, hunch=6, twist=-8, nod=-12, look=-10, la=(52, 0, 56, 40), ra=(30, 0, 10, 84), staff=(14, 0, 0),
                 robe=(8, 14), toes=30)
        d.update(kw)
        robe, toes = d.pop("robe"), d.pop("toes")
        p = {}
        p.update(torso(d.get("lean", 0), d.get("twist", 0), d.get("side", 0), d.get("hunch", 0), d.get("nod", 0), d.get("look", 0), d.get("tilt", 0)))
        p.update(arm("L", *d["la"], wrist=d.get("lw", 0)))
        p.update(arm("R", *d["ra"], wrist=d.get("rw", 0)))
        # The robe hangs from the legs: both swept back a little, the hem trailing, toes pointing down.
        for tag in ("L", "R"):
            p["thigh." + tag] = (robe[0], 0, 0)
            p["shin." + tag] = (robe[1], 0, 0)
            p["foot." + tag] = (toes, 0, 0)
        p["staff"] = d["staff"]
        p["root_loc"] = (0, 0, d.get("hover", 0.12))
        for k in ("hips", "hips_loc", "staff_loc", "staff_at", "root"):
            if k in d:
                p[k] = d[k]
        return p

    S = s_pose()

    def s_flow(a, amount=1.0, drag=0.0):
        """The robe: a slow wave down the legs, out of step left and right; `drag` sweeps it back."""
        return {"thigh.L": (drag + 4 * amount * sin(a), 0, 0), "shin.L": (drag * 0.8 + 7 * amount * sin(a - 1.1), 0, 0),
                "thigh.R": (drag + 4 * amount * sin(a + 1.7), 0, 0), "shin.R": (drag * 0.8 + 7 * amount * sin(a + 0.6), 0, 0)}

    def s_idle(u):
        a = TAU * u
        return add(s_pose(hover=0.12 + 0.035 * sin(a)), s_flow(a - 0.9, 1.0),
                   {"chest": (2 * sin(a * 2), 0, 0), "spine": (1.5 * sin(a - 0.5), 0, 0), "head": (2 * sin(a - 1.2), 0, 4 * sin(a)),
                    "upper_arm.L": (0, 3 * sin(a - 0.8), 0), "forearm.L": (0, 0, -5 * sin(a - 1.4)), "hand.L": (0, 8 * sin(a * 2 - 1), 0),
                    "staff": (2.5 * sin(a - 1.0), 0, 0)})

    SPEEDS["walk"] = 1.0

    def s_walk(u):
        # A glide: leaning into it, the robe and sleeves streaming behind, a slow bob.
        a = TAU * u
        return add(s_pose(lean=18, nod=-18, hover=0.14 + 0.03 * sin(a), la=(58, -20, 40, 20)), s_flow(2 * a, 1.2, 14),
                   {"chest": (1.5 * sin(a * 2), 0, 2 * sin(a)), "head": (2 * sin(a - 1.2), 0, 0), "upper_arm.L": (5 * sin(2 * a - 1), 0, 0),
                    "staff": (10 + 3 * sin(a - 1.0), 0, 0)})

    S_CAST_UP = s_pose(lean=-8, hunch=-6, twist=12, nod=-14, look=-16, la=(-34, 0, 50, 58), ra=(-14, 0, 14, 78), lw=-30,
                       staff=(26, 0, 0), robe=(-4, 4), hover=0.2)
    S_THRUST = s_pose(lean=26, twist=-22, nod=-26, look=4, la=(60, -40, 30, 0), ra=(4, 0, 4, 86), staff=(70, 0, 0),
                      robe=(22, 20), hover=0.1)

    def s_charge(u):
        shake = 1.8 * sin(TAU * u * 7) * smooth(u * 2)
        f = lambda k: seq(k, (0.0, S), (0.14, add(S, {"spine": (6, 0, 0), "root_loc": (0, 0, -0.03)}), ease_out), (0.5, S_CAST_UP, over),
                          (1.0, add(S_CAST_UP, {"staff": (6, 0, 0), "spine": (-3, 0, 0), "root_loc": (0, 0, 0.03)})))
        return add(late(f, u, {"head": 0.06, "thigh.L": 0.1, "thigh.R": 0.12, "shin.L": 0.18, "shin.R": 0.2}),
                   {"staff": (shake, shake, 0), "hand.L": (0, shake * 3, 0)})

    def s_cast(u):
        f = lambda k: seq(k, (0.0, S_CAST_UP), (0.22, S_THRUST, whip), (0.36, add(S_THRUST, {"staff": (8, 0, 0), "root_loc": (0, 0.04, 0)})),
                          (0.7, S_THRUST), (1.0, S))
        return late(f, u, {"head": 0.06, "thigh.L": 0.1, "thigh.R": 0.12, "shin.L": 0.16, "shin.R": 0.2})

    S_WIDE = s_pose(lean=-12, hunch=-8, twist=0, nod=-20, look=-10, la=(-40, 0, 20, 20), ra=(-40, 0, 20, 30), staff=(-30, 0, 0),
                    robe=(-8, 2), hover=0.3)

    def s_charge3(u):
        # The big one: she rises, arms spread wide, the staff swept back over her shoulder.
        shake = 2.2 * sin(TAU * u * 7) * smooth(u * 2)
        f = lambda k: seq(k, (0.0, S), (0.14, add(S, {"spine": (8, 0, 0), "root_loc": (0, 0, -0.05)}), ease_out), (0.55, S_WIDE, over),
                          (1.0, add(S_WIDE, {"root_loc": (0, 0, 0.05), "spine": (-4, 0, 0)})))
        return add(late(f, u, {"head": 0.06, "thigh.L": 0.1, "thigh.R": 0.12, "shin.L": 0.18, "shin.R": 0.2}),
                   {"staff": (shake, shake, 0), "hand.L": (0, shake * 3, 0), "hand.R": (0, shake * 2, 0)})

    def s_cast3(u):
        f = lambda k: seq(k, (0.0, S_WIDE), (0.22, S_THRUST, whip), (0.36, add(S_THRUST, {"staff": (8, 0, 0), "root_loc": (0, 0.04, 0)})),
                          (0.7, S_THRUST), (1.0, S))
        return late(f, u, {"head": 0.06, "thigh.L": 0.1, "thigh.R": 0.12, "shin.L": 0.16, "shin.R": 0.2})

    S_LIFT = s_pose(lean=-6, twist=6, nod=-4, look=-8, la=(20, 0, 80, 70), ra=(-20, 0, 60, 80), staff=(0, 0, 0),
                    staff_loc=(0, 0, 0.25), robe=(0, 6), hover=0.24)
    S_SLAM = s_pose(lean=30, twist=-6, nod=-10, look=-8, la=(50, 20, 70, 50), ra=(40, 0, 60, 70), staff=(0, 0, 0),
                    staff_loc=(0, 0, -0.1), robe=(16, 16), hover=0.02)

    def s_trap_windup(u):
        f = lambda k: seq(k, (0.0, S), (0.6, S_LIFT, over), (1.0, add(S_LIFT, {"root_loc": (0, 0, 0.03)})))
        return late(f, u, {"head": 0.06, "shin.L": 0.18, "shin.R": 0.2})

    def s_trap(u):
        f = lambda k: seq(k, (0.0, S_LIFT), (0.18, S_SLAM, whip), (0.3, add(S_SLAM, {"root_loc": (0, 0, 0.02)})), (0.7, S_SLAM), (1.0, S))
        return late(f, u, {"head": 0.06, "thigh.L": 0.1, "thigh.R": 0.12, "shin.L": 0.16, "shin.R": 0.2})

    def s_rest(u):
        # Spent: she sags on her staff and gets her breath back.
        a = TAU * u
        sag = s_pose(lean=22, hunch=10, nod=6, look=-6, la=(66, 10, 30, 20), ra=(30, 0, 30, 80), staff=(10, 0, 0), hover=0.08)
        k = smooth(u * 4) * (1.0 - smooth((u - 0.75) * 4))
        return add(mix(S, sag, k), s_flow(a * 2, 0.6), {"chest": (4 * sin(a * 3) * k, 0, 0), "head": (2 * sin(a * 3 - 1) * k, 0, 0)})

    def s_hurt(u):
        k = ch(u, (0.0, 0.0), (0.22, 1.0), (1.0, 0.1))
        return add(S, s_flow(0.0, 0.0, -20 * k), {"spine": (-12 * k, 0, 6 * k), "chest": (-14 * k, 0, 0), "head": (-18 * ch(u, (0, 0), (0.36, 1), (1, 0.1)), 0, 0),
                                                 "upper_arm.L": (0, -30 * k, 0), "staff": (-16 * k, 0, 0), "root_loc": (0, 0.08 * k, 0.03 * k)})

    def s_stagger(u):
        a = TAU * u
        reelp = s_pose(lean=-20, hunch=-6, nod=-20, look=0, la=(20, -30, 30, 0), ra=(20, -20, 30, 40), staff=(-30, 0, 20), robe=(-16, -4), hover=0.06)
        k = smooth(u * 6) * (1.0 - smooth((u - 0.8) * 5))
        return add(mix(S, reelp, k), s_flow(a * 2, 1.0), {"spine": (0, 8 * sin(a * 2) * k, 0), "head": (0, 10 * sin(a * 2 - 1) * k, 0),
                                                         "root_loc": (0.03 * sin(a * 2) * k, 0, 0)})

    def s_death(u):
        # Her crystal bursts: she is flung upright, arms out, spins faster and faster as she rises,
        # and the staff falls from her hand (the game dissolves her into runes).
        arch = s_pose(lean=-24, hunch=-10, nod=-30, look=0, la=(-10, -20, 20, 0), ra=(0, -20, 20, 20), staff=(-20, 0, 0), robe=(10, 20), hover=0.3)
        k = ch(u, (0.0, 0.0), (0.18, 1.0), ease=ease_out)
        p = mix(S, arch, k)
        a = TAU * u
        p = add(p, s_flow(a * 3, 2.0 * k, 10 * k))
        p["root"] = (0, 0, -720.0 * ease_in(clamp((u - 0.1) / 0.9)))
        p["root_loc"] = (0, 0, 0.12 + 0.5 * smooth(u))
        fall = ease_in(clamp((u - 0.15) / 0.45))
        p["staff"] = (-20 + 110 * fall, 0, 30 * fall)
        p["staff_at"] = (-0.45, -0.3, 0.06 + 0.05 * sin(pi * clamp((u - 0.6) / 0.15)), fall)
        return p

    ANIMS["volve"] = {
        "idle": (70, s_idle),
        "walk": (40, s_walk),
        "charge": (24, s_charge),
        "cast": (18, s_cast),
        "charge3": (33, s_charge3),
        "cast3": (18, s_cast3),
        "trap_windup": (18, s_trap_windup),
        "trap": (18, s_trap),
        "rest": (40, s_rest),
        "hurt": (10, s_hurt),
        "stagger": (36, s_stagger),
        "death": (30, s_death),
    }

# =============================================================================================
# Wolf: head low and snarling; trots, stalks low, crouches and lunges, snaps, leaps back.
# =============================================================================================
if KIND == "wolf":
    def _fz(v):
        return (-v.y, v.z)

    W_IK = {}
    for (_end, _tag), (_top, _mid, _low, _toe) in J.items():
        t_, m_, l_ = _fz(_top), _fz(_mid), _fz(_low)
        W_IK[_end, _tag] = (atan2(m_[0] - t_[0], t_[1] - m_[1]), hypot(m_[0] - t_[0], t_[1] - m_[1]),
                            atan2(l_[0] - m_[0], m_[1] - l_[1]), hypot(l_[0] - m_[0], m_[1] - l_[1]),
                            l_[0] - t_[0], l_[1] - t_[1])

    def w_leg(end, tag, fwd, up, drop, shift, pitch, toe=0.0):
        """One leg by where its paw is: `fwd` ahead of and `up` above where it
        stands at rest (IK in the side plane; the paw stays level), the body
        at this end lowered by `drop`, moved `shift` forward and tipped `pitch`."""
        th0, l1, sh0, l2, ax, az = W_IK[end, tag]
        dx = ax + fwd - shift
        dz = az + up + drop
        d = clamp(hypot(dx, dz), abs(l1 - l2) + 1e-3, l1 + l2 - 1e-4)
        th = atan2(dx, -dz) + acos(clamp((l1 * l1 + d * d - l2 * l2) / (2 * l1 * d), -1, 1))
        ph = th - (pi - acos(clamp((l1 * l1 + l2 * l2 - d * d) / (2 * l1 * l2), -1, 1)))
        dth, dph = degrees(th - th0), degrees(ph - sh0)
        return {"%s_upper.%s" % (end, tag): (-dth - pitch, 0, 0), "%s_lower.%s" % (end, tag): (dth - dph, 0, 0),
                "%s_paw.%s" % (end, tag): (dph + toe, 0, 0)}

    def w_pose(fl=(0, 0), fr=(0, 0), hl=(0, 0), hr=(0, 0), front=0.0, rear=0.0, shift=0.0, neck=34.0, head=-12.0, look=0.0,
               tail=0.0, wag=0.0, ears=0.0, chest=0.0, roll=0.0, **extra):
        """A whole wolf: the four paws (forward, up[, toe pitch]), how far the
        shoulders (`front`) and the rump (`rear`) are lowered, the neck and
        head (positive: down), the tail (positive: down) and the ears
        (positive: laid back)."""
        pitch = degrees(atan2(front - rear, SPAN))
        p = {}
        for end, tag, t, drop in (("f", "L", fl, front), ("f", "R", fr, front), ("h", "L", hl, rear), ("h", "R", hr, rear)):
            p.update(w_leg(end, tag, t[0], t[1], drop, shift, pitch + (chest if end == "f" else 0.0), t[2] if len(t) > 2 else 0.0))
        p["hips"] = (pitch, roll, 0)
        p["hips_loc"] = (0, -shift, -(front + rear) / 2)
        p["chest"] = (chest, -roll * 0.5, 0)
        p["neck"] = (neck - pitch, 0, look * 0.5)
        p["head"] = (head, 0, look * 0.5)
        p["tail1"] = (-tail, 0, wag)
        p["tail2"] = (-tail * 0.6, 0, wag * 1.3)
        p["ear.L"] = (-ears, 0, 0)
        p["ear.R"] = (-ears, 0, 0)
        p.update(extra)
        return p

    def w_step(th, reach, lift, stance):
        f, up, pitch = step_cycle(th, reach, lift, stance, toe_off=0, strike=0, kick=50)
        return f, up, pitch * 0.6

    def w_tail(a, amount=1.0):
        return {"tail1": (0, 0, 6 * amount * sin(a)), "tail2": (4 * amount * sin(2 * a - 1.0), 0, 10 * amount * sin(a - 1.0))}

    W = w_pose()

    def w_idle(u):
        a = TAU * u
        flick = ch(u, (0.5, 0.0), (0.54, 30.0), (0.6, -6.0), (0.66, 0.0), ease=ease_out)
        b = sin(a * 2)
        return add(w_pose(front=0.012 + 0.006 * b, rear=0.006 - 0.004 * b, neck=34 + 2 * b, look=5 * sin(a)), w_tail(a, 0.8),
                   {"ear.L": (-flick, 0, 0), "chest": (1.5 * b, 0, 0), "head": (1.5 * sin(a * 2 - 1), 0, 0)})

    W_TROT_R = stride("walk", 14, 2.2, 0.5)

    def w_trot(u):
        # A trot: the diagonal pairs land together, the back bounces twice a stride, head carried low.
        a = TAU * u
        A, B = w_step(u, W_TROT_R, 0.1, 0.5), w_step(u + 0.5, W_TROT_R, 0.1, 0.5)
        bob = 0.016 * cos(2 * a - 0.9)
        p = w_pose(fl=A, hr=A, fr=B, hl=B, front=0.03 + bob, rear=0.03 + bob * 0.8, neck=36 + 3 * cos(2 * a - 1.6), head=-12 - 2 * cos(2 * a - 2.2),
                   tail=-6, ears=4)
        return add(p, w_tail(a, 1.0), {"chest": (0, 0, 3 * sin(a)), "hips": (0, 0, -3 * sin(a)), "ear.L": (4 * sin(2 * a - 2), 0, 0),
                                       "ear.R": (4 * sin(2 * a - 2), 0, 0)})

    W_STALK_R = stride("stalk", 20, 1.3, 0.66)

    def w_stalk(u):
        # Stalking: low on bent legs, one paw at a time (four beats), shoulders rolling, head level and still.
        a = TAU * u
        legs = [w_step(u + ph, W_STALK_R, 0.07, 0.66) for ph in (0.0, 0.5, 0.75, 0.25)]  # fl, fr, hl, hr
        p = w_pose(fl=legs[0], fr=legs[1], hl=legs[2], hr=legs[3], front=0.15 + 0.01 * cos(2 * a), rear=0.1 + 0.01 * cos(2 * a - 1.5),
                   neck=24, head=-2, tail=14, ears=22, roll=3 * sin(a))
        return add(p, w_tail(a, 0.4), {"chest": (0, 4 * sin(a - 0.4), 4 * sin(a)), "head": (0, -3 * sin(a - 0.4), 0)})

    W_CROUCH = w_pose(fl=(0.1, 0), fr=(0.06, 0), hl=(0.08, 0), hr=(0.04, 0), front=0.2, rear=0.2, shift=-0.12, neck=20, head=6,
                      tail=24, ears=60)
    W_LEAP = w_pose(fl=(0.42, 0.14), fr=(0.34, 0.2), hl=(-0.44, 0.02, 40), hr=(-0.36, 0.06, 40), front=-0.1, rear=0.04, shift=0.06,
                    neck=10, head=-26, tail=-30, ears=40)
    W_REACH = w_pose(fl=(0.36, 0.04), fr=(0.3, 0.0), hl=(-0.2, 0.2, 30), hr=(-0.1, 0.24, 30), front=0.06, rear=-0.1, shift=0.04,
                     neck=30, head=-20, tail=-40, ears=30)
    W_SKID = w_pose(fl=(0.2, 0), fr=(0.14, 0), hl=(0.12, 0), hr=(0.06, 0), front=0.2, rear=0.08, shift=0.06, neck=44, head=-4,
                    tail=-20, ears=30)

    def w_crouch(u):
        # The tell: it sinks back on its haunches, ears flat, head low, hackles up; the rump wiggles.
        wig = 4.0 * sin(TAU * u * 4) * smooth((u - 0.4) * 3)
        f = lambda k: seq(k, (0.0, W), (0.5, W_CROUCH, ease_out), (1.0, add(W_CROUCH, {"hips_loc": (0, 0.03, -0.015)})))
        return add(late(f, u, {"head": 0.08, "tail1": 0.08, "tail2": 0.16}), {"hips": (0, wig, 0), "tail1": (0, 0, wig * 2), "head": (wig * 0.5, 0, 0)})

    def w_lunge(u):
        f = lambda k: seq(k, (0.0, W_CROUCH), (0.3, W_LEAP, ease_out), (0.75, add(W_LEAP, {"head": (-8, 0, 0)})), (1.0, W_REACH))
        return late(f, u, {"tail1": 0.1, "tail2": 0.2, "ear.L": 0.1, "ear.R": 0.1})

    def w_rest(u):
        # Lands, skids on its forepaws, pants a breath, and gathers itself.
        b = sin(TAU * u * 3)
        f = lambda k: seq(k, (0.0, W_REACH), (0.2, W_SKID, ease_out), (0.6, add(W_SKID, {"hips_loc": (0, 0.02, 0)})), (1.0, W))
        return add(late(f, u, {"head": 0.08, "tail1": 0.08, "tail2": 0.16}), {"chest": (2 * b, 0, 0), "neck": (3 * b, 0, 0)})

    W_REAR = w_pose(fl=(0.04, 0), fr=(0.0, 0), hl=(0.06, 0), hr=(0.02, 0), front=0.04, rear=0.14, shift=-0.1, neck=20, head=-18,
                    tail=10, ears=60)
    W_SNAP = w_pose(fl=(0.26, 0), fr=(0.16, 0.0), hl=(-0.12, 0, 20), hr=(-0.18, 0, 20), front=0.14, rear=0.02, shift=0.16, neck=40, head=-34,
                    tail=-20, ears=50)

    def w_snap_windup(u):
        f = lambda k: seq(k, (0.0, W), (0.6, W_REAR, over), (1.0, add(W_REAR, {"head": (4, 0, 0)})))
        return late(f, u, {"tail1": 0.1, "tail2": 0.2})

    def w_snap(u):
        f = lambda k: seq(k, (0.0, W_REAR), (0.5, W_SNAP, whip), (1.0, add(W_SNAP, {"head": (14, 0, 0)})))
        return late(f, u, {"tail1": 0.15, "tail2": 0.3})

    def w_snap_rest(u):
        f = lambda k: seq(k, (0.0, add(W_SNAP, {"head": (14, 0, 0)})), (0.3, W_SNAP), (1.0, W))
        return late(f, u, {"tail1": 0.1, "tail2": 0.2})

    W_BACK = w_pose(fl=(0.1, 0.16), fr=(0.2, 0.1), hl=(0.14, 0.12), hr=(0.2, 0.08), front=-0.04, rear=0.06, shift=-0.06, neck=30, head=-8,
                    tail=30, ears=50)

    def w_backhop(u):
        # A spring backwards, facing you all the while.
        f = lambda k: seq(k, (0.0, W_CROUCH), (0.3, W_BACK, ease_out), (0.8, W_BACK), (1.0, W_SKID))
        return late(f, u, {"tail1": 0.1, "tail2": 0.2, "head": 0.06})

    def w_hurt(u):
        k = ch(u, (0.0, 0.0), (0.22, 1.0), (1.0, 0.1))
        kh = ch(u, (0.0, 0.0), (0.36, 1.0), (1.0, 0.1))
        return add(w_pose(fl=(0.1 * k, 0.05 * k), fr=(0.14 * k, 0), front=-0.03 * k, rear=0.1 * k, shift=-0.12 * k, neck=34 - 18 * kh,
                          head=-12 - 14 * kh, tail=40 * k, ears=70 * k), {"chest": (-8 * k, 0, 0)})

    def w_stagger(u):
        # Dazed: splay-legged, head hanging and shaking.
        a = TAU * u
        k = smooth(u * 6) * (1.0 - smooth((u - 0.8) * 5))
        daze = w_pose(fl=(0.12, 0), fr=(-0.06, 0), hl=(0.08, 0), hr=(-0.1, 0), front=0.16, rear=0.1, neck=56, head=10, tail=30, ears=40)
        return add(mix(W, daze, k), {"head": (0, 16 * sin(a * 4) * k, 12 * sin(a * 4) * k), "hips": (0, 5 * sin(a * 2) * k, 0)})

    def w_death(u):
        # Knocked off its feet with a yelp: it tumbles right over along the ground and ends on its side.
        curl = w_pose(fl=(0.2, 0.22), fr=(0.1, 0.26), hl=(0.24, 0.2), hr=(0.14, 0.24), front=0.0, rear=0.0, neck=60, head=20,
                      tail=60, ears=70)
        limp = w_pose(fl=(0.3, 0.08), fr=(0.16, 0.2), hl=(-0.1, 0.1), hr=(-0.26, 0.2), front=0.0, rear=0.0, neck=14, head=-6,
                      tail=-10, ears=20)
        p = late(lambda k: seq(k, (0.0, W), (0.14, curl, ease_out), (0.6, curl), (0.82, limp), (1.0, limp)), u,
                 {"tail1": 0.08, "tail2": 0.16, "head": 0.05})
        roll = ch(u, (0.0, 0.0), (0.66, 300.0), (0.8, 272.0), (0.9, 266.0), (1.0, 270.0), ease=ease_out)
        mid = 0.52 * H
        ang = radians(roll)
        p["root"] = (0, roll, 0)
        centre = 0.16 + (mid - 0.16) * abs(cos(ang)) + 0.2 * sin(pi * clamp(u / 0.3)) + 0.07 * sin(pi * clamp((u - 0.34) / 0.26))
        p["root_loc"] = (-mid * sin(ang), 0, centre - mid * cos(ang))
        return p

    ANIMS["wolf"] = {
        "idle": (56, w_idle),
        "walk": (14, w_trot),
        "stalk": (20, w_stalk),
        "crouch": (15, w_crouch),
        "lunge": (12, w_lunge),
        "rest": (14, w_rest),
        "snap_windup": (9, w_snap_windup),
        "snap": (4, w_snap),
        "snap_rest": (12, w_snap_rest),
        "backhop": (12, w_backhop),
        "hurt": (10, w_hurt),
        "stagger": (36, w_stagger),
        "death": (27, w_death),
    }

print("speeds %s %s" % (KIND, {k: round(v, 2) for k, v in SPEEDS.items()}))
