"""The troll's animations: run by troll_build.py after enemy_anim.py (whose
helpers and conventions it uses: hp(), gait(), seq(), late(), ... and poses as
{bone: (rx, ry, rz)} in degrees about the rig's axes; +X the figure's left,
-Y forward, +Z up).

One skeleton and one set of clips for the big troll and the small ones
(scripts/game/troll_actor.gd says which the game loops):

    the big troll   run      a heavy, rolling gallop: the whole trunk heaves and sways
                    roar     the same legs, arms thrown wide and the head back (as it closes in)
                    swipe    a grab at the runner with the right hand, in stride
                    grab     the lunge that catches you, ending in ...
                    gloat    ... standing over you, chuckling (loops)
                    stumble  catches a toe, windmills, and is running again
    both            bonk     knocked flat on its back (a beam, another troll's head)
                    faceplant  trips and lands on its belly, arms out
    the small ones  scurry   a frantic little run, arms in the air
                    taunt    running backwards, hands at its ears (the game turns it round)
                    splat    flat against a post, peels off and falls on its back like a plank
                    tumble   head over heels, twice, ending in ...
                    dizzy    ... sitting with its head going round (loops)
                    hop      a leap with everything tucked up (over a barrel)
"""
T_UPPER = ("spine", "chest", "neck", "head", "upper_arm.L", "upper_arm.R", "forearm.L", "forearm.R", "hand.L", "hand.R")
S = H / 1.8  # the helpers' metres were written for man-sized figures


def t_over(p, q, k, bones=T_UPPER):
    """The pose p with `bones` taken a share k of the way to the pose q."""
    out = dict(p)
    for b in bones:
        a_ = p.get(b, (0, 0, 0))
        b_ = q.get(b, (0, 0, 0))
        out[b] = tuple(x + (y - x) * k for x, y in zip(a_, b_))
    return out


def t_spin(p, angle, height, mid=0.42 * H):
    """Turns the whole figure `angle` degrees forward about its middle, that middle `height` above the ground."""
    ang = radians(angle)
    p = dict(p)
    p["root"] = (angle, 0, 0)
    p["root_loc"] = (0, mid * sin(ang), height - mid * cos(ang))
    return p


# --- the gallop ---------------------------------------------------------------------------------
T_RUN_N = 16
T_RUN_R = stride("run", T_RUN_N, 3.6, 0.42)
T_RUN = hp(drop=0.08 * S, lean=30, hunch=8, nod=-32, la=(72, 34, 30, 0), ra=(72, 34, 30, 0))


def t_run(u, heave=1.0):
    a = TAU * u
    p = gait(u, T_RUN, T_RUN_R, 0.2 * S, 0.42, drop=0.1 * S, bounce=0.05 * S, low=0.14, sway=0.06 * S, yaw=11, twist=15,
             toe_off=32, strike=-8, kick=58)
    sw = 30.0 * cos(a)  # the left foot lands at u = 0: the right arm is forward
    return add(p, {
        # The trunk rolls from side to side over the standing foot and pitches into every footfall.
        "spine": (4 * heave * sin(2 * a - 0.5), -6 * heave * sin(a + 0.3), 0),
        "chest": (5 * heave * sin(2 * a - 1.1), -5 * heave * sin(a), 0),
        "neck": (-3 * sin(2 * a - 1.6), 3 * sin(a - 0.5), 0),
        "head": (-6 * sin(2 * a - 2.0), 6 * sin(a - 0.8), 0),
        # Long heavy arms: a big slow swing from the shoulder, the forearm and the hand trailing after.
        "upper_arm.L": (sw, 5 * sin(a), 0), "upper_arm.R": (-sw, -5 * sin(a), 0),
        "forearm.L": (0, 0, -(16 - 20 * cos(a - 0.7))), "forearm.R": (0, 0, 16 + 20 * cos(a - 0.7)),
        "hand.L": (0, 12 * cos(a - 1.3), 0), "hand.R": (0, 12 * cos(a - 1.3), 0),
    })


def t_roar(u):
    # Three strides: up come the arms, the chest opens, the head goes back and shakes with the roar.
    legs = t_run((u * 3.0) % 1.0, 0.6)
    k = smooth(u / 0.16) * (1.0 - smooth((u - 0.78) / 0.22))
    wind = smooth(u / 0.1) * (1.0 - smooth((u - 0.1) / 0.1))  # a dip first
    a = TAU * u
    shake = 7.0 * sin(a * 9.0) * k
    top = hp(lean=-6, hunch=-10, nod=-46, la=(-34, 0, 24, 14), ra=(-40, 0, 20, 14), lw=-20, rw=20)
    top = add(top, {"head": (0, shake * 0.6, shake), "upper_arm.L": (0, 3 * sin(a * 9), 0), "upper_arm.R": (0, -3 * sin(a * 9), 0),
                    "hand.L": (0, 0, 16 * sin(a * 7)), "hand.R": (0, 0, -16 * sin(a * 7))})
    p = t_over(legs, top, k)
    return add(p, {"spine": (12 * wind, 0, 0), "chest": (10 * wind, 0, 0)})


def t_swipe(u):
    # Two strides: the right arm goes up and back, comes down and across where the runner is, and swings through.
    legs = t_run((u * 2.0) % 1.0, 0.7)
    up = hp(lean=14, twist=-26, nod=-34, look=10, la=(60, 30, 40, 0), ra=(-48, 0, 62, -30), rw=20)
    hit = hp(lean=50, twist=30, nod=-44, look=-12, la=(70, -40, 30, 0), ra=(-6, 0, 12, 84), rw=-30)
    past = hp(lean=40, twist=40, nod=-36, look=-14, la=(70, -46, 34, 0), ra=(30, 0, 40, 112), rw=-30)
    rest = dict(legs)
    f = lambda k_: seq(k_, (0.0, rest), (0.34, up, ease_out), (0.42, up), (0.56, hit, whip), (0.68, past, ease_out), (1.0, rest))
    top = late(f, u, {"head": 0.05, "hand.R": 0.04, "forearm.R": 0.02})
    p = t_over(legs, top, 1.0)
    reach = ch(u, (0.0, 0.0), (0.4, -0.03 * S), (0.56, 0.1 * S), (0.75, 0.06 * S), (1.0, 0.0))
    hl = p["hips_loc"]
    p["hips_loc"] = (hl[0], hl[1] - reach, hl[2])
    return p


# --- caught ---------------------------------------------------------------------------------------
def t_gloat(u):
    a = TAU * u
    chuckle = sin(a * 4.0) * (0.5 + 0.5 * sin(a))
    return add(hp(L=(0.16 * S, 0, 0), R=(-0.14 * S, 0, 0), drop=0.05 * S + 0.012 * S * sin(a), lean=16, hunch=4, nod=6,
                  la=(40, 0, 74, 56), ra=(40, 0, 74, 56), lw=-10, rw=10),
               {"chest": (2.5 * sin(a) + 1.5 * chuckle, 0, 0), "head": (5 * chuckle, 4 * sin(a), 5 * sin(a * 2)),
                "upper_arm.L": (2 * chuckle, -2 * sin(a), 0), "upper_arm.R": (2 * chuckle, 2 * sin(a), 0),
                "forearm.L": (0, 0, 4 * sin(a * 2)), "forearm.R": (0, 0, -4 * sin(a * 2))})


T_COIL = hp(L=(0.05 * S, 0, 0), R=(-0.1 * S, 0, 0), drop=0.2 * S, shift=-0.05 * S, lean=38, nod=-40,
            la=(40, -50, 60, -30), ra=(40, -50, 60, -30))
T_LUNGE = hp(L=(0.42 * S, 0, 0), R=(-0.3 * S, 0, 36), drop=0.17 * S, shift=0.24 * S, lean=58, nod=-52,
             la=(-28, 0, 10, 86), ra=(-28, 0, 10, 86), lw=-30, rw=30)
T_CLAMP = hp(L=(0.36 * S, 0, 0), R=(-0.22 * S, 0, 20), drop=0.14 * S, shift=0.16 * S, lean=46, nod=-30,
             la=(-6, 0, 66, 78), ra=(-6, 0, 66, 78), lw=-10, rw=10)


def t_grab(u):
    f = lambda k_: seq(k_, (0.0, t_run(0.0)), (0.2, T_COIL, ease_out), (0.44, T_LUNGE, whip), (0.6, T_CLAMP, over),
                       (0.72, T_CLAMP), (1.0, t_gloat(0.0)))
    return late(f, u, {"head": 0.06, "hand.L": 0.03, "hand.R": 0.03})


# --- mishaps ----------------------------------------------------------------------------------------
def t_stumble(u):
    # A toe catches: the trunk pitches over, the arms windmill, one great step saves it.
    a = TAU * u
    env = smooth(u / 0.15) * (1.0 - smooth((u - 0.7) / 0.3))
    s1 = hp(L=(0.2 * S, 0, 0), R=(-0.4 * S, 0.05 * S, 50), drop=0.1 * S, shift=0.14 * S, lean=62, nod=-10,
            la=(30, 0, 20, 40), ra=(20, 0, 30, 50))
    s2 = hp(L=(-0.2 * S, 0.02 * S, 30), R=(0.1 * S, 0.26 * S, 20), drop=0.02 * S, shift=0.2 * S, lean=74, nod=-40,
            la=(-30, 0, 30, -20), ra=(50, -40, 20, 0))
    s3 = hp(L=(-0.36 * S, 0.1 * S, 50), R=(0.44 * S, 0, -6), drop=0.3 * S, shift=0.1 * S, lean=54, nod=-48,
            la=(10, 0, 20, -30), ra=(10, 0, 24, -30))
    f = lambda k_: seq(k_, (0.0, t_run(0.0)), (0.16, s1, ease_out), (0.4, s2), (0.64, s3, ease_in),
                       (0.78, add(s3, {"hips_loc": (0, 0, -0.04 * S)})), (1.0, t_run(0.0)))
    p = late(f, u, {"head": 0.07})
    return add(p, {"upper_arm.L": (70 * sin(a * 2.0) * env, 0, 0), "upper_arm.R": (-70 * sin(a * 2.0 + 1.0) * env, 0, 0),
                   "head": (0, 8 * sin(a * 3) * env, 0)})


T_FLAT = hp(L=(0.02 * S, 0.02 * S, 0), R=(-0.02 * S, 0.02 * S, 0), drop=0.0, lean=-4, nod=-8, la=(8, 0, 6, -6), ra=(12, 0, 8, -6))
T_BACK_Z = 0.115 * H  # the middle of the trunk above the ground, lying on its belly
T_ON_BACK_Z = 0.235 * H  # ... and on its back (the shoulders are behind the spine)
T_ARMS_UP = {"upper_arm.L": (0, 0, -28), "upper_arm.R": (0, 0, 28)}  # lying on its back: off the ground


def t_bonk(u):
    # The head stops; the feet run on. Flat on its back, the legs come down last.
    snap = hp(L=(0.3 * S, 0.06 * S, -10), R=(0.16 * S, 0.02 * S, -10), drop=0.04 * S, lean=-30, nod=-50,
              la=(-10, 0, 20, 30), ra=(-14, 0, 24, 30))
    air = hp(L=(0.34 * S, 0.3 * S, -20), R=(0.4 * S, 0.24 * S, -20), drop=0.0, lean=-16, nod=30,
             la=(-30, 0, 30, 20), ra=(-36, 0, 20, 20))
    down = add(T_FLAT, T_ARMS_UP, {"thigh.L": (-50, -14, 0), "thigh.R": (-36, 14, 0), "shin.L": (30, 0, 0), "shin.R": (50, 0, 0), "head": (-10, 0, 0)})
    rest = add(T_FLAT, T_ARMS_UP, {"thigh.L": (0, -12, 0), "thigh.R": (0, 12, 0), "head": (0, 10, 0)})
    f = lambda k_: seq(k_, (0.0, t_run(0.25)), (0.12, snap, ease_out), (0.36, air), (0.56, down, ease_in), (0.8, down), (1.0, rest, ease_in))
    p = late(f, u, {"head": 0.05, "forearm.L": 0.05, "forearm.R": 0.05})
    turn = ch(u, (0.0, 0.0), (0.12, -14.0), (0.5, -90.0), ease=ease_in)
    stand = 0.42 * H
    height = ch(u, (0.0, stand), (0.12, stand * 1.04), (0.5, T_ON_BACK_Z), (0.6, T_ON_BACK_Z + 0.05 * H), (0.72, T_ON_BACK_Z), ease=smooth)
    return t_spin(p, turn, height)


def t_faceplant(u):
    # Over its own feet: a long flat dive, a bounce on the belly, the heels come down last.
    trip = hp(L=(-0.3 * S, 0.04 * S, 50), R=(-0.1 * S, 0.02 * S, 30), drop=0.06 * S, shift=0.16 * S, lean=40, nod=-30,
              la=(30, 0, 20, 60), ra=(24, 0, 20, 66))
    dive = add(T_FLAT, {"upper_arm.L": (0, -60, -20), "upper_arm.R": (0, 60, 20), "thigh.L": (34, 0, 0), "shin.L": (-60, 0, 0),
                        "thigh.R": (20, 0, 0), "shin.R": (-80, 0, 0), "head": (-36, 0, 0), "neck": (-14, 0, 0), "spine": (-8, 0, 0)})
    rest = add(T_FLAT, {"upper_arm.L": (0, -40, -6), "upper_arm.R": (0, 44, 8), "thigh.L": (0, -10, 0), "thigh.R": (0, 12, 0),
                        "foot.L": (40, 0, 0), "foot.R": (40, 0, 0), "head": (-10, 0, 30), "forearm.L": (0, 0, -20), "forearm.R": (0, 0, 14)})
    f = lambda k_: seq(k_, (0.0, t_run(0.0)), (0.16, trip, ease_out), (0.44, dive), (0.7, dive), (1.0, rest, ease_in))
    p = late(f, u, {"head": 0.05, "shin.L": 0.08, "shin.R": 0.12})
    turn = ch(u, (0.0, 0.0), (0.16, 26.0), (0.44, 90.0), ease=ease_in)
    stand = 0.42 * H
    height = ch(u, (0.0, stand), (0.16, stand * 0.96), (0.44, T_BACK_Z), (0.56, T_BACK_Z + 0.06 * H), (0.7, T_BACK_Z), ease=smooth)
    return t_spin(p, turn, height)


# --- the small ones ---------------------------------------------------------------------------------
T_SC_N = 10
T_SC_R = stride("scurry", T_SC_N, 2.6, 0.4)


def t_scurry(u):
    a = TAU * u
    base = hp(drop=0.05 * S, lean=12, nod=-16, la=(-62, 0, 16, 0), ra=(-58, 0, 20, 0))
    p = gait(u, base, T_SC_R, 0.2 * S, 0.4, drop=0.06 * S, bounce=0.045 * S, low=0.15, sway=0.04 * S, yaw=14, twist=12,
             toe_off=36, strike=-6, kick=70)
    return add(p, {"upper_arm.L": (10 * sin(a * 2), 14 * sin(a), 0), "upper_arm.R": (10 * sin(a * 2 + 1), 14 * sin(a), 0),
                   "forearm.L": (0, 0, -16 * sin(a * 2 - 1)), "forearm.R": (0, 0, 16 * sin(a * 2 - 2)),
                   "hand.L": (0, 0, 24 * sin(a * 2)), "hand.R": (0, 0, -24 * sin(a * 2 + 1)),
                   "head": (0, 9 * sin(a), 6 * sin(a - 1)), "spine": (0, 4 * sin(a), 0)})


def t_taunt(u):
    # Backwards (the game turns the figure round): leaning back, hands at its ears, fingers waggling, head wagging.
    a = TAU * u
    base = hp(drop=0.05 * S, lean=-14, hunch=6, nod=14, la=(-8, 0, 118, 0), ra=(-8, 0, 118, 0))
    p = gait(1.0 - u, base, T_SC_R * 0.8, 0.16 * S, 0.4, drop=0.06 * S, bounce=0.04 * S, low=0.15, sway=0.04 * S, yaw=10, twist=8,
             toe_off=20, strike=-6, kick=40)
    return add(p, {"head": (0, 16 * sin(a), 10 * sin(a)), "neck": (0, 5 * sin(a), 0),
                   "hand.L": (0, 0, 34 * sin(a * 2)), "hand.R": (0, 0, -34 * sin(a * 2)),
                   "upper_arm.L": (0, 6 * sin(a * 2), 0), "upper_arm.R": (0, -6 * sin(a * 2), 0), "spine": (0, 5 * sin(a), 0)})


def t_splat(u):
    # Spread flat on whatever it ran into; a moment stuck there; then back like a felled tree.
    star = add(hp(L=(0, 0, 0), R=(0, 0, 0), drop=0.0, lean=-3, nod=-14, look=74, tilt=10, la=(-34, 0, 0, 0), ra=(-26, 0, 0, 0)),
               {"thigh.L": (0, -26, 0), "thigh.R": (0, 26, 0), "hand.L": (0, 0, 0)})
    stuck = add(star, {"hips_loc": (0, 0, -0.03 * S), "upper_arm.L": (0, 8, 0), "upper_arm.R": (0, -10, 0), "head": (4, 0, 0)})
    fall = add(star, {"head": (-16, 0, -30), "upper_arm.L": (0, -10, 0), "upper_arm.R": (0, 12, 0)})
    rest = add(T_FLAT, T_ARMS_UP, {"upper_arm.L": (0, -20, 0), "upper_arm.R": (0, 24, 0), "thigh.L": (0, -18, 0), "thigh.R": (0, 14, 0),
                        "head": (0, 12, 20)})
    f = lambda k_: seq(k_, (0.0, star), (0.07, add(star, {"chest": (6, 0, 0), "head": (8, 0, 0)}), ease_out), (0.34, stuck),
                       (0.62, fall, ease_in), (0.74, add(rest, {"thigh.L": (-40, 0, 0), "thigh.R": (-24, 0, 0), "shin.R": (30, 0, 0)})),
                       (1.0, rest, ease_in))
    p = late(f, u, {"forearm.L": 0.04, "forearm.R": 0.04})
    turn = ch(u, (0.0, 0.0), (0.34, -3.0), (0.62, -90.0), ease=ease_in)
    stand = 0.42 * H
    height = ch(u, (0.0, stand), (0.34, stand * 0.97), (0.62, T_ON_BACK_Z), (0.7, T_ON_BACK_Z + 0.04 * H), (0.8, T_ON_BACK_Z), ease=smooth)
    p = t_spin(p, turn, height)
    return p


T_BALL = hp(L=(0.12 * S, 0.22 * S, 0), R=(0.08 * S, 0.2 * S, 0), drop=0.0, lean=70, hunch=24, nod=44, la=(72, 60, 84, 0), ra=(72, 64, 80, 0))
T_SIT = hp(L=(0.44 * S, 0.34 * S, -30), R=(0.4 * S, 0.34 * S, -30), drop=0.0, lean=-10, hunch=10, nod=10, la=(74, 16, 10, 0), ra=(76, 12, 12, 0))
T_SIT = add(T_SIT, {"thigh.L": (0, -14, 0), "thigh.R": (0, 14, 0)})
T_SIT_Z = 0.215 * H  # the trunk's middle above the ground, sitting


def t_dizzy(u):
    a = TAU * u
    return t_spin(add(T_SIT, {"spine": (7 * sin(a), 7 * cos(a), 0), "chest": (4 * sin(a - 0.5), 4 * cos(a - 0.5), 0),
                              "neck": (6 * sin(a - 0.9), 6 * cos(a - 0.9), 0), "head": (12 * sin(a - 1.3), 14 * cos(a - 1.3), 0),
                              "forearm.L": (0, 0, -6 * sin(a)), "forearm.R": (0, 0, 6 * cos(a)),
                              "foot.L": (8 * sin(a * 2), 0, 0)}), 0.0, T_SIT_Z)


def t_tumble(u):
    # Head over heels, twice, bouncing; unrolls sitting up and none the wiser.
    trip = hp(L=(-0.2 * S, 0.04 * S, 40), R=(0.1 * S, 0.1 * S, 0), drop=0.1 * S, shift=0.1 * S, lean=50, nod=10, la=(30, 0, 30, 60), ra=(30, 0, 30, 60))
    f = lambda k_: seq(k_, (0.0, t_scurry(0.0)), (0.1, trip, ease_out), (0.22, T_BALL), (0.72, T_BALL), (0.9, T_SIT, over), (1.0, t_dizzy(0.0)))
    p = late(f, u, {"head": 0.04})
    turn = ch(u, (0.0, 0.0), (0.1, 30.0), (0.8, 720.0), ease=lambda k_: k_) if u < 0.8 else 720.0
    stand = 0.42 * H
    k = clamp((u - 0.1) / 0.7)
    bounce = abs(sin(pi * k * 2.5)) * 0.2 * H * (1.0 - 0.6 * k)
    height = ch(u, (0.0, stand), (0.12, 0.26 * H), (0.8, 0.24 * H), (0.9, T_SIT_Z), ease=smooth) + (bounce if 0.1 < u < 0.8 else 0.0)
    return t_spin(p, turn % 360.0 if turn < 720.0 else 0.0, height)


def t_hop(u):
    coil = hp(L=(0.06 * S, 0, 0), R=(-0.06 * S, 0, 0), drop=0.2 * S, lean=36, nod=-30, la=(60, -40, 30, 0), ra=(60, -40, 30, 0))
    air = hp(L=(0.2 * S, 0.3 * S, 0), R=(0.06 * S, 0.34 * S, 0), drop=0.0, lean=20, nod=-24, la=(-70, 0, 10, 0), ra=(-66, 0, 14, 0))
    air = add(air, {"thigh.L": (0, -24, 0), "thigh.R": (0, 24, 0)})
    land = hp(L=(0.14 * S, 0, 0), R=(-0.12 * S, 0, 10), drop=0.2 * S, lean=40, nod=-34, la=(40, 20, 30, 0), ra=(44, 10, 30, 0))
    f = lambda k_: seq(k_, (0.0, coil), (0.2, air, ease_out), (0.72, air), (0.86, land, ease_in), (1.0, t_scurry(0.0)))
    return late(f, u, {"head": 0.06, "forearm.L": 0.06, "forearm.R": 0.06})


ANIMS["troll"] = {
    "run": (T_RUN_N, t_run),
    "roar": (T_RUN_N * 3, t_roar),
    "swipe": (T_RUN_N * 2, t_swipe),
    "grab": (26, t_grab),
    "gloat": (60, t_gloat),
    "stumble": (30, t_stumble),
    "bonk": (26, t_bonk),
    "faceplant": (24, t_faceplant),
    "scurry": (T_SC_N, t_scurry),
    "taunt": (12, t_taunt),
    "splat": (46, t_splat),
    "tumble": (40, t_tumble),
    "dizzy": (36, t_dizzy),
    "hop": (16, t_hop),
}
