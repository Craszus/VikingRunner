"""The viking's animations: run by viking_rig.py (not on its own).

A pose is {bone: rotation} or {bone: (rotation, offset)}: rotations are 3x3
matrices about the rig's axes relative to the parent bone (rx/ry/rz/compose
from viking_rig.py), offsets are metres along the rig's axes.

    +X his left, -Y forward, +Z up
    rx(+) leans forward / swings a hanging limb back
    ry(+) lowers the left arm (the right one with ry(-)), tilts the body to his left
    rz(+) turns to his left; rz(-s * a) bends the elbow of the arm on side s

The feet are placed with IK: "ik_foot.L": (rotation, offset from the standing
position); "hips": (rotation, offset).
"""
from math import cos, pi, sin

I3 = Matrix.Identity(3)
TAU = 2 * pi




def smooth(k):
    k = max(0.0, min(1.0, k))
    return k * k * (3.0 - 2.0 * k)


def ch(t, *keys):
    """A channel: (time, value) keys, eased from one to the next."""
    if t <= keys[0][0]:
        return keys[0][1]
    for (t0, v0), (t1, v1) in zip(keys, keys[1:]):
        if t <= t1:
            return v0 + (v1 - v0) * smooth((t - t0) / (t1 - t0))
    return keys[-1][1]


def arm(pose, tag, down=70.0, fwd=0.0, elbow=15.0, twist=0.0, fist=40.0, shrug=6.0, wrist=0.0, chop=0.0):
    """One arm: lowered `down` degrees from the T-pose (90: straight down),
    then swung `fwd` degrees forward about the shoulder (180: straight up),
    the elbow bent; `twist` turns the elbow out so the forearm comes across
    the belly; `chop` tips the fist (and the axe head) edge-first."""
    s = 1.0 if tag == "L" else -1.0
    pose["shoulder." + tag] = compose(ry(s * shrug), rz(s * -max(-40.0, min(60.0, fwd)) * 0.12))
    pose["upper_arm." + tag] = compose(rx(-s * twist), ry(s * (down - shrug)), rx(-fwd))
    pose["forearm." + tag] = rz(-s * elbow)
    pose["hand." + tag] = compose(ry(s * wrist), rz(s * chop))
    pose["fingers." + tag] = ry(s * fist)


def foot(pose, tag, fwd=0.0, up=0.0, pitch=0.0, side=0.0, yaw=0.0, toe=None, knee=0.0):
    """One foot: ankle `fwd` metres forward and `up` metres above standing,
    toes pitched down by `pitch` degrees (the heel lifts off the ball of the
    foot), turned out by `yaw`; `knee` points the knee outwards (metres)."""
    s = 1.0 if tag == "L" else -1.0
    if pitch > 0.0:
        up += 0.15 * sin(pitch * pi / 180.0)
    pose["ik_foot." + tag] = (compose(rx(pitch), rz(s * yaw)), (s * side, -fwd, up))
    pose["toe." + tag] = rx(-(min(pitch, 50.0) * 0.8 if toe is None and pitch > 0 and up < 0.2 else (toe or 0.0)))
    pose["ik_knee." + tag] = (I3, (s * (0.12 + knee * 6.0), 0.0, 0.0))


def cape(pose, lift=0.0, flutter=0.0, phase=0.0, sway=0.0, spread=0.0):
    """The cape streams back by `lift` degrees per bone (more at the hem);
    `flutter` waves run down it, `sway` swings it sideways."""
    for i, col in enumerate("LCR"):
        side = (1 - i)  # L: 1, C: 0, R: -1
        for j in (1, 2, 3):
            wave = flutter * sin(phase - 1.1 * j + 0.9 * side) * (0.5 + 0.25 * j)
            pose["cape_%s%d" % (col, j)] = compose(
                rx(lift * (0.55 + 0.3 * j) + wave),
                ry(sway * (0.4 + 0.3 * j) + spread * side * 0.5))


def stand(pose=None):
    """Feet on the ground, arms down, the axe in the right fist."""
    pose = {} if pose is None else pose
    arm(pose, "L", down=70, fwd=4, elbow=22, fist=50)
    arm(pose, "R", down=68, fwd=6, elbow=28, fist=88)
    foot(pose, "L", side=0.02, yaw=8)
    foot(pose, "R", side=0.02, yaw=8)
    pose["hips"] = (I3, (0, 0, -0.012))
    return pose


def step_cycle(th, reach, lift, stance, toe_off, strike, kick):
    """Where one foot is in its stride. th 0..1, 0: the foot lands in front.
    Returns (forward, up, pitch)."""
    th %= 1.0
    if th < stance:
        k = th / stance
        fwd = reach * (1.0 - 2.0 * k)
        pitch = ch(k, (0.0, strike), (0.22, 0.0), (0.6, 0.0), (1.0, toe_off))
        return fwd, 0.0, pitch
    k = (th - stance) / (1.0 - stance)
    fwd = -reach + 2.0 * reach * smooth(k ** 0.9) - 0.05 * sin(pi * min(1.0, k / 0.35))
    up = lift * sin(pi * k ** 0.75) ** 1.2 + 0.03 * smooth((k - 0.8) / 0.2) * (1.0 - k) * 5.0
    pitch = ch(k, (0.0, toe_off), (0.3, kick), (0.72, 8.0), (1.0, strike))
    return fwd, up, pitch


def gait(u, reach, lift, stance, kick, toe_off, strike, drop, bounce, lean, hip_yaw, chest_yaw, swing, elbow,
         axe_elbow, cape_lift, flutter, head_up, twist=18.0, back=0.0, flare=72.0):
    """A stride cycle (u 0..1): the left foot lands at 0, the right at 0.5."""
    a = TAU * u
    p = {}
    for tag, off in (("L", 0.0), ("R", 0.5)):
        f, up, pitch = step_cycle(u + off, reach, lift, stance, toe_off, strike, kick)
        foot(p, tag, fwd=f - back, up=up, pitch=pitch, side=0.0, yaw=4)
    # Lowest in the middle of each stance, highest in the air between.
    mid = TAU * stance * 0.55
    z = -drop + bounce * -cos(2 * a - 2 * mid)
    p["hips"] = (compose(rx(lean * 0.5), ry(3.0 * sin(a - 0.4)), rz(-hip_yaw * cos(a))),
                 (0.012 * sin(a - 0.5), 0.0, z))
    p["spine"] = compose(rx(lean * 0.3), rz(chest_yaw * 0.4 * cos(a)), ry(-2.0 * sin(a - 0.4)))
    p["chest"] = compose(rx(lean * 0.2 + 1.5 * sin(2 * a)), rz(chest_yaw * 0.6 * cos(a)))
    net = chest_yaw - hip_yaw
    p["neck"] = compose(rx(-head_up * 0.4), rz(-net * 0.4 * cos(a)))
    p["head"] = compose(rx(-head_up * 0.6 + 2.0 * sin(2 * a - 1.0)), rz(-net * 0.45 * cos(a)))
    p["beard"] = compose(rx(-6.0 + 7.0 * sin(2 * a - 2.2)), ry(5.0 * sin(a - 1.2)))
    # Arms against the legs, a touch late; the axe arm swings less (it is heavy).
    c = cos(a - 0.35)
    arm(p, "L", down=flare + 2, fwd=8 - swing * c, elbow=elbow - 0.25 * swing * c, twist=twist, fist=75)
    arm(p, "R", down=flare, fwd=6 + swing * 0.8 * c, elbow=axe_elbow + 0.2 * swing * c, twist=twist * 0.6, fist=88,
        chop=12 - 6 * c)
    cape(p, lift=cape_lift + 0.25 * cape_lift * sin(2 * a - 1.0), flutter=flutter, phase=2 * a,
         sway=4.0 * sin(a - 1.6))
    p["shield"] = compose(rx(1.5 * sin(2 * a - 0.6)), rz(2.0 * sin(a - 0.8)))
    return p


def run(t, u):
    return gait(u, reach=0.31, lift=0.30, stance=0.36, kick=70, toe_off=38, strike=-14, drop=0.105, bounce=0.035,
                lean=20, hip_yaw=9, chest_yaw=19, swing=42, elbow=82, axe_elbow=58, cape_lift=12, flutter=6,
                head_up=13, back=0.04, flare=58, twist=8)


def walk(t, u):
    return gait(u, reach=0.2, lift=0.11, stance=0.6, kick=28, toe_off=30, strike=-16, drop=0.04, bounce=0.012,
                lean=5, hip_yaw=6, chest_yaw=10, swing=20, elbow=30, axe_elbow=32, cape_lift=5, flutter=2,
                head_up=3, twist=8)


def idle(t, u):
    a = TAU * u
    breath = sin(a * 2)  # two breaths per loop
    p = stand()
    foot(p, "L", side=0.035, yaw=14, fwd=0.03)
    foot(p, "R", side=0.035, yaw=12, fwd=-0.03)
    p["hips"] = (compose(rx(1.0), rz(4.0), ry(1.2 * sin(a))), (0.012 * sin(a), 0.0, -0.022 - 0.006 * breath))
    p["spine"] = compose(rx(1.0 - 1.2 * breath), rz(-2.0))
    p["chest"] = compose(rx(-2.0 - 2.2 * breath), rz(-2.0), ry(-1.0 * sin(a)))
    p["neck"] = rx(1.0 + 1.0 * breath)
    p["head"] = compose(rx(1.5 * breath), rz(7.0 * sin(a - 0.6)), ry(1.5 * sin(a)))
    p["beard"] = compose(rx(-3.0 + 2.0 * sin(2 * a - 1.0)))
    arm(p, "L", down=71 - 1.5 * breath, fwd=2, elbow=20 + 2 * breath, fist=50, shrug=6 + 1.5 * breath)
    arm(p, "R", down=68 - 1.5 * breath, fwd=10, elbow=34 + 3 * sin(a - 1.0), fist=88, shrug=6 + 1.5 * breath,
        chop=10 + 4 * sin(a - 1.0))
    cape(p, lift=1.0, flutter=1.6, phase=a * 2, sway=1.5 * sin(a - 1.0))
    return p


def jump(t, u):
    """A leap: push off, knees up over the top, legs reaching down to land.
    The game moves the model along the arc; this plays once and holds."""
    p = {}
    foot(p, "L", fwd=ch(t, (0, -0.05), (0.16, 0.26), (0.4, 0.22), (0.62, 0.12)),
         up=ch(t, (0, 0.0), (0.16, 0.36), (0.4, 0.3), (0.62, 0.05)),
         pitch=ch(t, (0, 50), (0.16, 15), (0.4, 5), (0.62, -8)), yaw=4, toe=0.0)
    foot(p, "R", fwd=ch(t, (0, -0.22), (0.16, -0.26), (0.4, -0.12), (0.62, -0.06)),
         up=ch(t, (0, 0.0), (0.16, 0.2), (0.4, 0.26), (0.62, 0.03)),
         pitch=ch(t, (0, 55), (0.16, 70), (0.4, 45), (0.62, 12)), yaw=4, toe=0.0)
    lean = ch(t, (0, 12), (0.16, 4), (0.4, 10), (0.62, 16))
    p["hips"] = (compose(rx(lean * 0.5), rz(-6)), (0, 0, ch(t, (0, -0.02), (0.16, 0.0), (0.62, -0.03))))
    p["spine"] = rx(lean * 0.3)
    p["chest"] = compose(rx(lean * 0.2 - ch(t, (0, 0), (0.14, 8), (0.45, 0))), rz(10))
    p["neck"] = rx(-4)
    p["head"] = rx(ch(t, (0, -10), (0.3, -4), (0.62, 6)))
    p["beard"] = rx(ch(t, (0, -4), (0.14, 12), (0.4, -14), (0.62, -22)))
    # Left arm thrown up and forward, the axe arm cocked back, then both out to land.
    arm(p, "L", down=ch(t, (0, 74), (0.16, 60), (0.4, 40), (0.62, 30)),
        fwd=ch(t, (0, 30), (0.16, 105), (0.4, 70), (0.62, 25)),
        elbow=ch(t, (0, 60), (0.16, 35), (0.62, 40)), twist=10, fist=45)
    arm(p, "R", down=ch(t, (0, 72), (0.16, 50), (0.4, 38), (0.62, 30)),
        fwd=ch(t, (0, -25), (0.16, -45), (0.4, -30), (0.62, 10)),
        elbow=ch(t, (0, 55), (0.16, 75), (0.4, 60), (0.62, 45)), fist=88, chop=10)
    cape(p, lift=ch(t, (0, 12), (0.12, 2), (0.38, 20), (0.62, 27)), flutter=5, phase=t * 26,
         spread=ch(t, (0, 0), (0.62, 10)))
    p["shield"] = rx(ch(t, (0, 0), (0.14, -3), (0.45, 3), (0.62, 2)))
    return p


def slide(t, u):
    """Feet first on his hip and shield, low under the obstacle."""
    a = TAU * u
    w = sin(a)
    p = {}
    foot(p, "L", fwd=0.80, up=0.10 + 0.01 * w, pitch=-30, yaw=10)
    foot(p, "R", fwd=0.46, up=0.02, pitch=-12, yaw=6, knee=0.03)
    p["hips"] = (compose(rx(-62 + 1.5 * w), rz(-10), ry(6)), (0.0, 0.10, -0.60))
    p["spine"] = compose(rx(14), rz(4))
    p["chest"] = compose(rx(16), rz(6))
    p["neck"] = rx(12)
    p["head"] = compose(rx(22 - 1.5 * w), rz(4))
    p["beard"] = rx(-18 + 4 * sin(2 * a))
    # Left hand trails on the ground behind, the axe held up in front.
    arm(p, "L", down=62, fwd=-48 + 3 * w, elbow=22, fist=30)
    arm(p, "R", down=52, fwd=66 + 3 * sin(a + 1), elbow=62, twist=14, fist=88, chop=8)
    cape(p, lift=0, flutter=3, phase=2 * a, spread=8)
    p["shield"] = rx(-3 + 1.0 * sin(2 * a))
    return p


def climb(t, u):
    """Hand over hand up a ladder or rope, seen from behind."""
    a = TAU * u
    p = {}
    for tag, ph in (("L", 0.0), ("R", pi)):
        k = 0.5 + 0.5 * sin(a + ph)  # 1: this hand is at the top of its reach
        kf = 0.5 + 0.5 * sin(a + ph + pi + 0.5)  # the foot on this side moves with the other hand
        arm(p, tag, down=90, fwd=104 + 66 * k, elbow=100 - 76 * k, twist=-12, fist=85 if tag == "R" else 70 - 20 * k,
            shrug=4 + 12 * k)
        foot(p, tag, fwd=0.14, up=0.06 + 0.26 * kf, pitch=14, side=0.03, yaw=16, knee=0.04, toe=0.0)
    p["hips"] = (compose(rx(6), ry(5 * sin(a)), rz(5 * sin(a))), (0.02 * sin(a), 0.03, -0.07 + 0.025 * sin(2 * a)))
    p["spine"] = compose(rx(2), ry(-3 * sin(a)))
    p["chest"] = compose(rx(-4), ry(-4 * sin(a)), rz(-9 * sin(a)))
    p["neck"] = rx(-8)
    p["head"] = compose(rx(-14), rz(4 * sin(a)))
    p["beard"] = ry(5 * sin(a - 1))
    cape(p, lift=0, flutter=2, phase=a, sway=5 * sin(a - 1.2))
    p["shield"] = rz(2.5 * sin(a - 0.5))
    return p


def attack(t, u):
    """An overhead chop with the axe: 0.08 s wind-up, hits around 0.1-0.2 s, 0.3 s in all."""
    p = stand()
    step = ch(t, (0, 0.0), (0.14, 0.2), (0.3, 0.14))
    foot(p, "L", fwd=step, side=0.03, yaw=6, up=ch(t, (0, 0.0), (0.07, 0.05), (0.14, 0.0)))
    foot(p, "R", fwd=-0.12, side=0.03, yaw=18, pitch=ch(t, (0, 0), (0.16, 28), (0.3, 18)))
    lean = ch(t, (0, -8), (0.07, -12), (0.17, 24), (0.3, 16))
    turn = ch(t, (0, -16), (0.07, -24), (0.17, 26), (0.3, 16))  # winds up to his right, swings through to the left
    p["hips"] = (compose(rx(lean * 0.4), rz(turn * 0.3)),
                 (0, -step * 0.45, ch(t, (0, -0.03), (0.17, -0.11), (0.3, -0.08))))
    p["spine"] = compose(rx(lean * 0.3), rz(turn * 0.3))
    p["chest"] = compose(rx(lean * 0.3), rz(turn * 0.4))
    p["neck"] = rx(-lean * 0.3)
    p["head"] = compose(rx(-lean * 0.4), rz(-turn * 0.5))
    p["beard"] = rx(ch(t, (0, -5), (0.08, 10), (0.18, -20), (0.3, -4)))
    arm(p, "R", down=84, fwd=ch(t, (0, 140), (0.07, 168), (0.13, 112), (0.18, 62), (0.3, 48)),
        elbow=ch(t, (0, 70), (0.07, 78), (0.13, 45), (0.18, 12), (0.3, 22)), twist=6, fist=90,
        shrug=ch(t, (0, 14), (0.08, 20), (0.18, 4)),
        chop=ch(t, (0, -5), (0.07, -15), (0.13, 10), (0.18, 62), (0.3, 50)))
    arm(p, "L", down=ch(t, (0, 60), (0.08, 48), (0.18, 66)), fwd=ch(t, (0, 40), (0.07, 62), (0.18, -34), (0.3, -22)),
        elbow=ch(t, (0, 50), (0.18, 38)), fist=60)
    cape(p, lift=ch(t, (0, 4), (0.08, -3), (0.18, 16), (0.3, 8)), flutter=3, phase=t * 30,
         sway=ch(t, (0, 4), (0.17, -8), (0.3, -2)))
    p["shield"] = rz(ch(t, (0, 0), (0.17, -3), (0.3, 0)))
    return p


def attack2(t, u):
    """The second blow of the combo: a rising slash, from low by the left hip up and through.
    Hits around 0.08-0.2 s, 0.3 s in all."""
    p = stand()
    foot(p, "L", fwd=ch(t, (0, 0.14), (0.16, 0.22), (0.3, 0.18)), side=0.03, yaw=6)
    foot(p, "R", fwd=-0.14, side=0.03, yaw=18, pitch=ch(t, (0, 18), (0.07, 8), (0.18, 34), (0.3, 20)))
    lean = ch(t, (0, 16), (0.07, 22), (0.18, -10), (0.3, -4))
    turn = ch(t, (0, 16), (0.07, 28), (0.18, -22), (0.3, -12))  # coiled to his left, unwinds to the right
    p["hips"] = (compose(rx(lean * 0.4), rz(turn * 0.3)),
                 (0, -0.08, ch(t, (0, -0.08), (0.07, -0.15), (0.18, -0.01), (0.3, -0.04))))
    p["spine"] = compose(rx(lean * 0.3), rz(turn * 0.3))
    p["chest"] = compose(rx(lean * 0.3), rz(turn * 0.4))
    p["neck"] = rx(-lean * 0.3)
    p["head"] = compose(rx(-lean * 0.4), rz(-turn * 0.5))
    p["beard"] = rx(ch(t, (0, -4), (0.08, -16), (0.18, 18), (0.3, 4)))
    arm(p, "R", down=ch(t, (0, 84), (0.07, 80), (0.18, 70), (0.3, 72)),
        fwd=ch(t, (0, 48), (0.07, 14), (0.13, 84), (0.18, 138), (0.3, 150)),
        elbow=ch(t, (0, 22), (0.07, 58), (0.13, 30), (0.18, 10), (0.3, 34)), twist=ch(t, (0, 6), (0.07, 26), (0.18, 0)), fist=90,
        shrug=ch(t, (0, 4), (0.18, 18), (0.3, 12)),
        chop=ch(t, (0, 50), (0.07, 74), (0.13, 36), (0.18, -8), (0.3, -18)))
    arm(p, "L", down=ch(t, (0, 66), (0.08, 60), (0.18, 56)), fwd=ch(t, (0, -22), (0.07, 20), (0.18, -44), (0.3, -30)),
        elbow=ch(t, (0, 38), (0.18, 48)), fist=60)
    cape(p, lift=ch(t, (0, 8), (0.08, 14), (0.18, -2), (0.3, 6)), flutter=3, phase=t * 30,
         sway=ch(t, (0, -2), (0.17, 9), (0.3, 3)))
    p["shield"] = rz(ch(t, (0, 0), (0.17, 3), (0.3, 0)))
    return p


def attack3(t, u):
    """The finisher: a short leap and a two-footed overhead smash into the ground.
    0.16 s wind-up in the air, hits around 0.16-0.3 s, 0.46 s in all."""
    p = stand()
    hop = ch(t, (0, 0.0), (0.09, 0.16), (0.2, 0.0))
    foot(p, "L", fwd=ch(t, (0, 0.18), (0.1, 0.1), (0.2, 0.34), (0.46, 0.28)), side=0.04, yaw=8,
         up=hop * 1.2, pitch=ch(t, (0, 0), (0.08, 30), (0.2, 0)))
    foot(p, "R", fwd=ch(t, (0, -0.14), (0.1, -0.02), (0.2, -0.2), (0.46, -0.16)), side=0.04, yaw=18, up=hop,
         pitch=ch(t, (0, 20), (0.08, 40), (0.2, 26), (0.46, 16)))
    lean = ch(t, (0, -4), (0.12, -18), (0.22, 36), (0.32, 40), (0.46, 22))
    turn = ch(t, (0, -12), (0.12, -22), (0.22, 20), (0.46, 12))
    p["hips"] = (compose(rx(lean * 0.4), rz(turn * 0.3)),
                 (0, ch(t, (0, -0.08), (0.2, -0.16), (0.46, -0.12)),
                  ch(t, (0, -0.04), (0.1, 0.12), (0.22, -0.2), (0.3, -0.24), (0.46, -0.12))))
    p["spine"] = compose(rx(lean * 0.3), rz(turn * 0.3))
    p["chest"] = compose(rx(lean * 0.3), rz(turn * 0.4))
    p["neck"] = rx(-lean * 0.3)
    p["head"] = compose(rx(-lean * 0.4), rz(-turn * 0.5))
    p["beard"] = rx(ch(t, (0, 4), (0.12, 16), (0.22, -24), (0.34, 8), (0.46, -2)))
    arm(p, "R", down=84, fwd=ch(t, (0, 150), (0.12, 182), (0.18, 120), (0.23, 46), (0.3, 36), (0.46, 44)),
        elbow=ch(t, (0, 34), (0.12, 92), (0.18, 40), (0.23, 8), (0.46, 20)), twist=4, fist=90,
        shrug=ch(t, (0, 12), (0.12, 24), (0.23, 2)),
        chop=ch(t, (0, -18), (0.12, -26), (0.18, 14), (0.23, 72), (0.46, 54)))
    # The left hand comes up to the haft for the blow, then flies back for balance.
    arm(p, "L", down=ch(t, (0, 56), (0.12, 74), (0.23, 64), (0.46, 66)), fwd=ch(t, (0, -30), (0.12, 150), (0.2, 80), (0.26, -40), (0.46, -24)),
        elbow=ch(t, (0, 48), (0.12, 80), (0.26, 34)), twist=ch(t, (0, 0), (0.12, 20), (0.26, 0)), fist=60)
    cape(p, lift=ch(t, (0, 6), (0.12, -6), (0.24, 24), (0.46, 8)), flutter=4, phase=t * 30,
         sway=ch(t, (0, 3), (0.22, -8), (0.46, -2)), spread=ch(t, (0, 0), (0.24, 8), (0.46, 0)))
    p["shield"] = compose(rx(ch(t, (0, 0), (0.12, -4), (0.24, 5), (0.46, 0))), rz(ch(t, (0, 0), (0.22, -3), (0.46, 0))))
    return p


def hurt(t, u):
    """Knocked back: chest hollowed, head thrown back, arms flung wide."""
    k = ch(t, (0, 0.55), (0.07, 1.0), (0.33, 0.35))
    p = stand()
    foot(p, "L", fwd=0.06 * k, up=0.09 * ch(t, (0, 0.5), (0.08, 1), (0.25, 0)), side=0.05, yaw=14, pitch=10 * k)
    foot(p, "R", fwd=-0.2 * k, side=0.04, yaw=16)
    p["hips"] = (compose(rx(-6 * k), rz(8 * k)), (0, 0.09 * k, -0.07 * k))
    p["spine"] = rx(10 * k)
    p["chest"] = compose(rx(-26 * k), rz(-6 * k))
    p["neck"] = rx(-8 * k)
    p["head"] = compose(rx(-22 * k), rz(10 * k))
    p["beard"] = rx(26 * k)
    arm(p, "L", down=70 - 44 * k, fwd=-22 * k, elbow=22 + 26 * k, fist=10, shrug=6 + 12 * k)
    arm(p, "R", down=68 - 36 * k, fwd=-28 * k, elbow=28 + 30 * k, fist=88, shrug=6 + 12 * k, chop=-12 * k)
    cape(p, lift=2 * k, flutter=4, phase=t * 30, spread=10 * k)
    p["shield"] = rx(3 * k)
    return p


def crouch(t, u):
    """Down on his haunches (the 2D sections' crouch): low, leaning in, ready."""
    a = TAU * u
    b = sin(a)
    p = {}
    foot(p, "L", fwd=0.17, side=0.07, yaw=12, knee=0.03)
    foot(p, "R", fwd=-0.16, side=0.07, yaw=16, pitch=30, knee=0.03)
    p["hips"] = (compose(rx(26), rz(-6)), (0, 0.07, -0.5 - 0.012 * b))
    p["spine"] = rx(16 + 1.2 * b)
    p["chest"] = rx(8 - 1.5 * b)
    p["neck"] = rx(-20)
    p["head"] = rx(-22 + 1.0 * b)
    p["beard"] = rx(-8 + 2.0 * sin(2 * a))
    arm(p, "L", down=64, fwd=34, elbow=60 + 2 * b, fist=55, twist=10)
    arm(p, "R", down=62, fwd=28, elbow=64 + 2 * b, fist=88, chop=14, twist=8)
    cape(p, lift=3, flutter=1.5, phase=a * 2, spread=6)
    p["shield"] = rx(-4)
    return p


def crouch_walk(t, u):
    """Sneaking along low under something."""
    p = gait(u, reach=0.26, lift=0.1, stance=0.6, kick=26, toe_off=28, strike=-10, drop=0.38, bounce=0.012,
             lean=56, hip_yaw=6, chest_yaw=10, swing=16, elbow=58, axe_elbow=60, cape_lift=4, flutter=2,
             head_up=62, twist=10, back=0.02, flare=64)
    return p


def double_jump(t, u):
    """The jump in the air: knees pulled up tight (the game turns him over in
    a somersault meanwhile), then opening out to fall. 0.42 s, held."""
    k = ch(t, (0, 0.25), (0.07, 1.0), (0.28, 1.0), (0.42, 0.3))
    p = {}
    foot(p, "L", fwd=0.08 + 0.26 * k, up=0.1 + 0.5 * k, pitch=18, yaw=6, toe=0.0, knee=0.02)
    foot(p, "R", fwd=0.0 + 0.24 * k, up=0.08 + 0.46 * k, pitch=30, yaw=6, toe=0.0, knee=0.02)
    p["hips"] = (compose(rx(8 + 26 * k)), (0, 0, 0.04 * k))
    p["spine"] = rx(8 + 20 * k)
    p["chest"] = rx(8 * k)
    p["neck"] = rx(8 * k)
    p["head"] = rx(-6 + 14 * k)
    p["beard"] = rx(-12 + 6 * k)
    arm(p, "L", down=46 + 26 * k, fwd=64 - 20 * k, elbow=36 + 64 * k, fist=60, twist=10)
    arm(p, "R", down=44 + 26 * k, fwd=54 - 10 * k, elbow=46 + 56 * k, fist=88, chop=10)
    cape(p, lift=18 + 12 * k, flutter=6, phase=t * 30, spread=10 * k)
    p["shield"] = rx(-3 * k)
    return p


def fall(t, u):
    """Coming down: legs reaching for the ground, arms out, the cape streaming up."""
    a = TAU * u
    p = {}
    foot(p, "L", fwd=0.13, up=0.12 + 0.025 * sin(a), pitch=-6, yaw=4, toe=0.0)
    foot(p, "R", fwd=-0.09, up=0.2 + 0.025 * sin(a + 1.3), pitch=22, yaw=4, toe=0.0)
    p["hips"] = (compose(rx(8), rz(-4)), (0, 0, -0.02))
    p["spine"] = rx(4)
    p["chest"] = compose(rx(-4 + 1.5 * sin(2 * a)), rz(6))
    p["neck"] = rx(4)
    p["head"] = rx(8)
    p["beard"] = rx(-20 + 4 * sin(2 * a))
    arm(p, "L", down=36 + 4 * sin(2 * a), fwd=30, elbow=36, fist=45, twist=10)
    arm(p, "R", down=34 + 4 * sin(2 * a + 1.0), fwd=14, elbow=44, fist=88, chop=10)
    cape(p, lift=30, flutter=8, phase=a * 3, spread=10)
    p["shield"] = rx(2)
    return p


def wall_slide(t, u):
    """Sliding down a wall he faces: a hand flat on it above, a boot braced on
    it, looking down over his shoulder for the way off."""
    a = TAU * u
    w = sin(2 * a)
    p = {}
    foot(p, "L", fwd=0.3, up=0.44, pitch=-36, yaw=0, toe=0.0, knee=0.05)
    foot(p, "R", fwd=0.04, up=0.1, pitch=32, yaw=8, toe=0.0)
    p["hips"] = (compose(rx(-6), rz(10)), (0, 0.06, 0.0))
    p["spine"] = rx(-4)
    p["chest"] = compose(rx(-6 + 1.0 * w), rz(14))
    p["neck"] = rx(10)
    p["head"] = compose(rx(18), rz(-26))
    p["beard"] = rx(-6 + 3 * w)
    arm(p, "L", down=42, fwd=104 + 2 * w, elbow=34, fist=15, twist=-10, shrug=12)
    arm(p, "R", down=58, fwd=56, elbow=42, fist=88, chop=6)
    cape(p, lift=8 + 3 * w, flutter=4, phase=a * 2, sway=3 * sin(a))
    p["shield"] = rx(-2)
    return p


def push(t, u):
    """Leaning his weight into something heavy, both hands on it, short
    straining steps (also the shield shove, with the shield brought round)."""
    a = TAU * u
    p = gait(u, reach=0.2, lift=0.08, stance=0.7, kick=18, toe_off=36, strike=-6, drop=0.14, bounce=0.01,
             lean=62, hip_yaw=4, chest_yaw=6, swing=0, elbow=40, axe_elbow=40, cape_lift=3, flutter=2,
             head_up=56, twist=6, back=0.36)
    arm(p, "L", down=74, fwd=128 + 4 * sin(a), elbow=34, twist=10, fist=20, shrug=16)
    arm(p, "R", down=72, fwd=124 + 4 * sin(a + pi), elbow=40, twist=8, fist=88, chop=-20, shrug=16)
    return p


def _at(fn, t, length):
    return fn(t, t / length)


TEST_POSES = {
    "rest": {},
    "stand": stand(),
    "run0": run(0, 0.0),
    "run25": run(0, 0.2),
    "slide": slide(0, 0),
    "attack0": attack(0.07, 0),
    "attack1": attack(0.17, 0),
    "attack2": attack2(0.17, 0),
    "attack3": attack3(0.22, 0),
    "climb": climb(0, 0.25),
    "crouch": crouch(0, 0),
    "crouch_walk": crouch_walk(0, 0.25),
    "double_jump": double_jump(0.15, 0),
    "fall": fall(0, 0),
    "wall_slide": wall_slide(0, 0),
    "push": push(0, 0.25),
}

LOOPS = ("run", "walk", "idle", "slide", "climb", "crouch", "crouch_walk", "fall", "wall_slide", "push")
# name: (frames at 30 fps, pose(t seconds, u 0..1))
ANIMATIONS = {
    "run": (16, run),
    "walk": (28, walk),
    "idle": (90, idle),
    "jump": (21, jump),
    "slide": (20, slide),
    "climb": (20, climb),
    "attack": (9, attack),
    "attack2": (9, attack2),
    "attack3": (14, attack3),
    "hurt": (10, hurt),
    # The 2D sections.
    "crouch": (60, crouch),
    "crouch_walk": (16, crouch_walk),
    "double_jump": (13, double_jump),
    "fall": (20, fall),
    "wall_slide": (24, wall_slide),
    "push": (26, push),
}
