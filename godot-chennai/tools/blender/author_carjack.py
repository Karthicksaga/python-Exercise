"""The theft pull (12 Dec 2026, owner: the carjack poses were bad; "make it properly in Blender"): the
carjacker and the driver authored together on the cast's clip rig, so the carjacker's hands stay on the
driver's collar and upper arm in every frame.

- `driver_pulled_l/_r` (a car), `driver_pulled_bus_l/_r` (dragged down a bus's two steps): the recorded
  Mixamo "Pulled From Seat" (the bake's `car_pulled_*`) with his near hand on the door pillar while he
  struggles, then on the carjacker's forearm, and on landing his arms and legs laid out (the recording
  curls up with the legs in the air).
- `player_pull_l/_r`, `player_pull_bus_l/_r`, `player_pull_bike_l/_r`: keyed here. Square on to the door,
  feet apart, the leading foot stepped in, knees bent; he leans in for the grab, tugs twice, leans back to
  drag the driver out, turns and throws him towards the vehicle's rear, lets go, then stands. His legs and
  arms are two-bone IK: feet on the ground (on the bus's bottom step), hands on the driver.
- `bike_pulled_l/_r`: a rider astride slid off sideways over the saddle, onto his feet, then down (the
  recording's fall).
- `driver_fall_back`: standing, staggers back and falls on his back with his limbs out (the recording's
  end).

`_l`: the door (or the bike's side) on the driver's LEFT; `_r` on his right. The carjacker's clips keep
his root still (the game places it: `ROOT` from the seated hips); the driver's are in place, his hips moved
by the game along `PATHS` (printed by the bake as `PULLPATH`). All share the beats of
src/vehicles/pull_out.gd: grab 1.1 s, hips off the seat 1.9-2.6 s, out of the door 2.55 s, thrown 2.85-3.15
s, down 3.35 s, still 4.2 s, end 4.65 s.

Called by bake_mixamo_moves.py. Run alone it renders the check sheets and measures the hands:

    blender -b --python tools/blender/author_carjack.py -- <out dir>
"""
import math
import os
import sys

from mathutils import Matrix, Quaternion, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import cast_animation as ca  # noqa: E402

FPS = 30
END = 4.65
GRAB, GRIP_FULL, LIFT0, OUT, THROW0, THROW1, LANDED, STILL = 1.1, 1.35, 1.9, 2.55, 2.85, 3.15, 3.35, 4.2
# Seated hips to the door sill, sideways; the carjacker stands this far out from the sill.
SILL = 0.42
STAND_OUT = 0.46
# Ahead (-Y) of the seated hips, the middle of the door (a bus's: the carjacker at its steps).
DOOR_MID = -0.05
# At a car's door the carjacker stands this far ahead (-Y) of the seated hips, in the doorway (13 Dec
# 2026: at DOOR_MID his rear shoulder was on the B-pillar line, and the game's grip, elbow out and down,
# put his rear arm through the pillar and the closed rear door), turned this far towards the driver
# behind him, degrees.
CAR_STAND = -0.05
CAR_TURN = 0.0
# The rest a hand comes to on the body: palm this far off the joint line.
SURFACE = 0.06
# Values of 13 Dec 2026 (G-1980) chosen by the game's own clipping count replayed in Blender
# (pull_game_replay.py, 26 vehicles): the driver's frames through the bodywork 694 -> about 340.
# The footwell: while seated and struggling his feet stay this far ahead of his hips, metres (was 0.5:
# his shins went into the dash)...
FOOTWELL = 0.38
# ...and this far below his seated hips, metres (the vehicles' footwell floor is about 0.30 down, 12 Dec
# 2026: braced, his feet are a little off it; at 0.30 the shins went through the dash's underside).
FOOT_DROP = 0.24
# A bus driver's feet while he is hauled to the door: this far ahead of his hips (metres)...
BUS_FEET = 0.35
# ...and this far below his seated hips (a negative value: FOOT_DROP, as a car's).
BUS_FOOT_DROP = 0.18
# Stepping out, each foot rises this much more over the sill on its way out (metres; a low wide sill:
# the far shin went through it).
SILL_LIFT = 0.15
# The struggling driver's near hand on the door's front pillar: in from the sill, ahead of his hips, up
# from the floor (metres; was 0.55 ahead and 0.78 up: on a tall SUV's pillar his forearm went through it).
PILLAR_IN, PILLAR_AHEAD, PILLAR_UP = 0.04, 0.42, 0.66
# A rider grabbed on a bike leans this far over the tank at first (degrees; was 18, his trunk went into
# a sports bike's tank), and his far leg swings over the saddle this high (metres).
BIKE_LEAN = 8.0
BIKE_SWING = 0.95
# How much the pulled driver's far hand joins his near one on the carjacker's forearm (0..1; at 0 the
# recording's free arm swung into the dash and the roof as he was lifted out).
FAR_GRAB = 1.0
# The seated knees bend forward and this much up (the IK's pole, against forward 1).
KNEE_UP = 1.2
# How far a bus driver's trunk is dragged out of the doorway towards the carjacker below, degrees.
BUS_LEAN = 36.0
# A grabbed rider's near hand off the bars: out towards the carjacker, back from the bars, up (metres).
BIKE_FEND = (0.34, 0.3, 1.27)
# A rider pulled off a bike turns this far towards the carjacker as he slides off, degrees.
BIKE_TURN = 70.0
# The carjacker's bend (share of his lean) and crouch (share of his hips' drop) while the grip is on, up
# a bus's steps and at a two-wheeler (a car's are 1).
BUS_BEND = 0.32
BIKE_BEND = 0.9
BUS_DROP = 1.0
# (13 Dec 2026: half the crouch at a two-wheeler: his shoulders higher, the gripping elbows 3 cm lower)
BIKE_DROP = 0.5
# How far the carjacker's hips may follow a grip out of reach, metres.
REACH_ASSIST = 0.32
# Lying: the lowest main joint this high off the ground.
LYING_CLEAR = 0.07
MAIN = ("Hips", "Spine1", "Neck", "Head", "LeftArm", "RightArm", "LeftForeArm", "RightForeArm", "LeftHand", "RightHand",
        "LeftUpLeg", "RightUpLeg", "LeftLeg", "RightLeg", "LeftFoot", "RightFoot")
# Vehicles: the floor the seated feet are on, the bottom step (bus), the carjacker's root out from the sill.
VEHICLES = {
    "": {"floor": 0.10, "step": None, "out": STAND_OUT},
    "_bus": {"floor": 0.66, "step": 0.33, "out": 0.65},
}


def smooth(x):
    x = max(0.0, min(1.0, x))
    return x * x * (3 - 2 * x)


def ramp(t, a, b):
    return smooth((t - a) / max(1e-6, b - a))


def keyed(t, keys):
    """Value at `t` of (time, value) keys, eased between them."""
    if t <= keys[0][0]:
        return keys[0][1]
    for (ta, va), (tb, vb) in zip(keys, keys[1:]):
        if t <= tb:
            u = smooth((t - ta) / max(1e-6, tb - ta))
            return va + (vb - va) * u
    return keys[-1][1]


def rz(deg):
    return Matrix.Rotation(math.radians(deg), 3, "Z")


def slerp_local(a, b, w):
    if w <= 0.0:
        return a.copy()
    if w >= 1.0:
        return b.copy()
    return a.to_quaternion().slerp(b.to_quaternion(), w).to_matrix()


def locals_of(tgt, mats):
    return ca.locals_from_world(tgt, {nm: m.to_3x3().normalized() for nm, m in mats.items()})


def at(frames, t):
    k = max(0, min(len(frames) - 1, int(round(t * FPS))))
    return frames[k]


def side_name(sign):
    return "Left" if sign > 0 else "Right"


# ----------------------------------------------------------------------------------------------
# IK on a pose given as local rotations (`cast_animation` conventions, armature space, hips at rest)
# ----------------------------------------------------------------------------------------------
def two_bone(tgt, local, a, b, c, target, pole):
    """Turn `a` and `b` so the joint of `c` comes to `target` (as near as the bones reach), the middle
    joint bent towards `pole` (a direction)."""
    mats = ca.pose_matrices(tgt, local, Vector((0, 0, 0)))
    s = mats[a].translation
    l1 = (tgt.head[b] - tgt.head[a]).length
    l2 = (tgt.head[c] - tgt.head[b]).length
    to = target - s
    d = min(max(to.length, 1e-4), (l1 + l2) * 0.999)
    u = to.normalized()
    x = (l1 * l1 - l2 * l2 + d * d) / (2 * d)
    h = math.sqrt(max(0.0, l1 * l1 - x * x))
    p = pole - u * pole.dot(u)
    p = p.normalized() if p.length > 1e-6 else Vector((0, 0, -1))
    ca.aim_bone(tgt, local, a, b, s + u * x + p * h)
    ca.aim_bone(tgt, local, b, c, s + u * d)


def foot_flat(tgt, local, side, yaw_deg):
    world = ca.world_from_locals(tgt, local)
    want = rz(yaw_deg) @ tgt.rest_rot[side + "Foot"]
    local[side + "Foot"] = world[tgt.parent[side + "Foot"]].transposed() @ want
    world = ca.world_from_locals(tgt, local)
    local[side + "ToeBase"] = world[side + "Foot"].transposed() @ (rz(yaw_deg) @ tgt.rest_rot[side + "ToeBase"])


def palm(mats, side):
    return (mats[side + "Hand"].translation + mats[side + "HandMiddle1"].translation) * 0.5


def hand_to(tgt, local, side, point, pole, curl):
    """The palm on `point` (wrist IK, the hand along the reach), fingers curled by `curl`."""
    mats = ca.pose_matrices(tgt, local, Vector((0, 0, 0)))
    s = mats[side + "Arm"].translation
    reach = (point - s).normalized()
    half = ((tgt.head[side + "HandMiddle1"] - tgt.head[side + "Hand"]).length) * 0.5
    two_bone(tgt, local, side + "Arm", side + "ForeArm", side + "Hand", point - reach * half, pole)
    mats = ca.pose_matrices(tgt, local, Vector((0, 0, 0)))
    wrist = mats[side + "Hand"].translation
    ca.aim_bone(tgt, local, side + "Hand", side + "HandMiddle1", wrist + (point - wrist).normalized() * 0.1)
    ca.relax_fingers(tgt, local, curl, True)


def world_mats(tgt, local, offset, root=None):
    mats = ca.pose_matrices(tgt, local, offset)
    if root is not None:
        mats = {nm: root @ m for nm, m in mats.items()}
    return mats


# ----------------------------------------------------------------------------------------------
# The driver
# ----------------------------------------------------------------------------------------------
def driver_path(t, sign, veh, seat_h, bike=False):
    """His hips in the world (the seated hips over the origin, facing -Y; `sign` +1: out to his left, +X)."""
    if bike:
        keys = [(0.0, Vector((0, 0.05, seat_h))), (1.95, Vector((0, 0.05, seat_h))), (2.3, Vector((0.3, 0.1, 0.86))),
                (2.6, Vector((0.5, 0.15, 0.74))), (3.0, Vector((0.6, 0.58, 0.62))), (3.35, Vector((1.2, 1.35, 0.12))),
                (END, Vector((1.2, 1.35, 0.12)))]
    elif veh["step"] is None:
        keys = [(0.0, Vector((0, 0, seat_h))), (LIFT0, Vector((0, 0, seat_h))), (2.2, Vector((0.18, 0.0, seat_h + 0.18))),
                (OUT, Vector((0.5, 0.04, 0.84))), (THROW0, Vector((0.58, 0.3, 0.78))), (3.1, Vector((0.64, 0.95, 0.45))),
                (LANDED, Vector((1.2, 1.05, 0.12))), (END, Vector((1.2, 1.05, 0.12)))]
    else:
        f = veh["floor"]
        keys = [(0.0, Vector((0, 0, seat_h))), (GRAB + 0.15, Vector((0, 0, seat_h))), (1.65, Vector((0.2, -0.02, seat_h - 0.04))),
                (LIFT0, Vector((0.24, -0.02, seat_h - 0.04))), (2.2, Vector((0.4, -0.02, f + 0.46))),
                (2.4, Vector((0.5, 0.05, f + 0.36))), (OUT, Vector((0.58, 0.06, veh["step"] + 0.55))),
                (THROW0, Vector((0.66, 0.38, 0.78))), (3.1, Vector((0.72, 1.0, 0.45))), (LANDED, Vector((1.3, 1.05, 0.12))),
                (END, Vector((1.3, 1.05, 0.12)))]
    p = keyed(t, keys).copy()
    p.x *= sign
    return p


def flatten(tgt, local, w):
    """Turns the whole body (at the hips) to lie flat on its back, its head the way it fell, by `w`."""
    if w <= 0.0:
        return
    mats = ca.pose_matrices(tgt, local, Vector((0, 0, 0)))
    up = (mats["Neck"].translation - mats["Hips"].translation).normalized()
    left = (mats["LeftArm"].translation - mats["RightArm"].translation).normalized()
    front = left.cross(up).normalized()
    left = up.cross(front).normalized()
    head = Vector((up.x, up.y, 0.0))
    head = head.normalized() if head.length > 0.2 else Vector((0, 1, 0))
    want_front = Vector((0, 0, 1))
    want_left = head.cross(want_front).normalized()
    cur = Matrix((left, up, front)).transposed()
    want = Matrix((want_left, head, want_front)).transposed()
    turn = want @ cur.transposed()
    part = Quaternion().slerp(turn.to_quaternion(), w)
    local["Hips"] = part.to_matrix() @ local["Hips"]


# The thrown driver's held lie (the owner, 12 Dec 2026: "frozen mid-fall, not lying"): built once by
# `lie_pose` from his standing idle; knee bends in degrees (the far leg a little drawn up).
LIE = {}
LIE_KNEE = {"near": 14.0, "far": 24.0}
LIE_FROM, LIE_TO = 3.15, 3.7
# His hip joints this high lying on his back (the back's thickness), metres.
LIE_HIPS = 0.1


def lie_pose(tgt, stand, near):
    """Locals of a man lying on his back, head towards +Y (the way the thrown man's head goes): back and
    hips flat, heels down with the knees a little bent, feet fallen outwards, arms on the ground a little
    out from his sides, elbows soft, head turned a little."""
    local = {nm: m.copy() for nm, m in stand.items()}
    flatten(tgt, local, 1.0)
    mats = ca.pose_matrices(tgt, local, Vector((0, 0, 0)))
    up = (mats["Neck"].translation - mats["Hips"].translation).normalized()
    front = Vector((0, 0, 1))
    left = up.cross(front).normalized()
    for sgn, s in ((1, "Left"), (-1, "Right")):
        bend = math.radians(LIE_KNEE["near" if s == near else "far"])
        l1 = (tgt.head[s + "Leg"] - tgt.head[s + "UpLeg"]).length
        l2 = (tgt.head[s + "Foot"] - tgt.head[s + "Leg"]).length
        # the ankle (knee bent by `bend`, the knee up) a little under the hip joint, the leg a little out
        reach = math.sqrt(l1 * l1 + l2 * l2 + 2 * l1 * l2 * math.cos(bend))
        mats = ca.pose_matrices(tgt, local, Vector((0, 0, 0)))
        hip = mats[s + "UpLeg"].translation
        along = (-up + left * sgn * math.sin(math.radians(7))).normalized()
        along.z = 0.0
        ankle = hip + along.normalized() * math.sqrt(max(0.0, reach * reach - 0.03 * 0.03)) - Vector((0, 0, 0.03))
        two_bone(tgt, local, s + "UpLeg", s + "Leg", s + "Foot", ankle, front)
        mats = ca.pose_matrices(tgt, local, Vector((0, 0, 0)))
        toes = (front * 0.7 + left * sgn * 0.55 - up * 0.45).normalized()  # relaxed, fallen outwards
        ca.aim_bone(tgt, local, s + "Foot", s + "ToeBase", mats[s + "Foot"].translation + toes)
        # Arms along the ground, 28 degrees out from his sides, forearms a little further out.
        mats = ca.pose_matrices(tgt, local, Vector((0, 0, 0)))
        arm = (-up * math.cos(math.radians(28)) + left * sgn * math.sin(math.radians(28)) - front * 0.03).normalized()
        ca.aim_bone(tgt, local, s + "Arm", s + "ForeArm", mats[s + "Arm"].translation + arm)
        mats = ca.pose_matrices(tgt, local, Vector((0, 0, 0)))
        fore = (-up * math.cos(math.radians(42)) + left * sgn * math.sin(math.radians(42)) - front * 0.1).normalized()
        ca.aim_bone(tgt, local, s + "ForeArm", s + "Hand", mats[s + "ForeArm"].translation + fore)
        mats = ca.pose_matrices(tgt, local, Vector((0, 0, 0)))
        ca.aim_bone(tgt, local, s + "Hand", s + "HandMiddle1", mats[s + "Hand"].translation + (fore - front * 0.15).normalized())
    world = ca.world_from_locals(tgt, local)
    ca.turn_subtree(tgt, local, world, "Neck", up, 18.0)
    return local


def lie_check(tgt, mats):
    """(worst of hips, heels, hands above the ground; smallest and largest knee bend; highest foot over its
    knee), metres and degrees. Surfaces from the joints: the back 0.09 m under the hip joint, the heel
    0.05 m under the ankle, the hand 0.025 m under the wrist."""
    high = mats["Hips"].translation.z - 0.09
    bends, over = [], -1.0
    for s in ("Left", "Right"):
        high = max(high, mats[s + "Foot"].translation.z - 0.05, mats[s + "Hand"].translation.z - 0.025)
        a = mats[s + "Leg"].translation - mats[s + "UpLeg"].translation
        b = mats[s + "Foot"].translation - mats[s + "Leg"].translation
        bends.append(math.degrees(a.angle(b)))
        over = max(over, mats[s + "Foot"].translation.z - mats[s + "Leg"].translation.z)
    return high, min(bends), max(bends), over


def lay_out(tgt, local, w):
    """Arms and legs out along the ground (lying on his back), blended in by `w`."""
    if w <= 0.0:
        return
    mats = ca.pose_matrices(tgt, local, Vector((0, 0, 0)))
    up = (mats["Neck"].translation - mats["Hips"].translation).normalized()
    left = (mats["LeftArm"].translation - mats["RightArm"].translation)
    left = (left - up * left.dot(up)).normalized()
    want = {nm: m.copy() for nm, m in local.items()}
    for sgn, s in ((1, "Left"), (-1, "Right")):
        leg = (-up * math.cos(math.radians(14)) + left * sgn * math.sin(math.radians(14))).normalized()
        hip = mats[s + "UpLeg"].translation
        ca.aim_bone(tgt, want, s + "UpLeg", s + "Leg", hip + leg)
        m2 = ca.pose_matrices(tgt, want, Vector((0, 0, 0)))
        ca.aim_bone(tgt, want, s + "Leg", s + "Foot", m2[s + "Leg"].translation + (leg - up * 0.08).normalized())
        arm = (left * sgn * 0.8 - up * 0.45).normalized()
        sh = mats[s + "Arm"].translation
        ca.aim_bone(tgt, want, s + "Arm", s + "ForeArm", sh + arm)
        m2 = ca.pose_matrices(tgt, want, Vector((0, 0, 0)))
        ca.aim_bone(tgt, want, s + "ForeArm", s + "Hand", m2[s + "ForeArm"].translation + (arm + up * 0.25).normalized())
    for nm in want:
        if any(k in nm for k in ("UpLeg", "Leg", "Arm", "ForeArm", "Hand")) and "Foot" not in nm:
            local[nm] = slerp_local(local[nm], want[nm], w)


def foot_drop(veh):
    """How far the seated feet are under the seated hips in this vehicle (metres)."""
    return BUS_FOOT_DROP if veh["step"] is not None and BUS_FOOT_DROP >= 0.0 else FOOT_DROP


def driver_frames(base, tgt, sign, veh, grips=None, bike=None):
    """[(t, world mats, local, hips offset)]: the recording placed along his path. `grips`: per frame the
    carjacker's forearm point his near hand holds (None: not yet known). `bike`: the authored astride
    frames that come before the recording's fall."""
    near = side_name(sign)
    seat_h = (veh["floor"] + 0.46) if bike is None else 0.80
    n = int(round(END * FPS))
    out = []
    for k in range(n + 1):
        t = k / FPS
        if bike is not None and t < 3.0:
            local = {nm: m.copy() for nm, m in bike[k].items()}
        else:
            local = locals_of(tgt, at(base, t)[1])
            if bike is not None:
                local["Hips"] = rz(sign * BIKE_TURN) @ local["Hips"]
                w = ramp(t, 3.0, 3.25)
                local = {nm: slerp_local(bike[min(k, int(3.0 * FPS))][nm], m, w) for nm, m in local.items()}
        hips = driver_path(t, sign, veh, seat_h, bike is not None)
        offset = hips - tgt.head["Hips"]
        if bike is None and veh["step"] is not None:
            # High in a bus, the collar drags his trunk out of the doorway and down to the carjacker.
            tilt = BUS_LEAN * ramp(t, GRAB, 1.5) * (1 - ramp(t, 2.35, 2.7))
            if tilt > 0:
                world = ca.world_from_locals(tgt, local)
                for nm, part in (("Spine", 0.4), ("Spine1", 0.35), ("Spine2", 0.25)):
                    ca.turn_subtree(tgt, local, world, nm, Vector((0, 1, 0)), sign * tilt * part)
                    world = ca.world_from_locals(tgt, local)
        if bike is None:
            # The near hand on the door's front pillar while he struggles, then on the carjacker's forearm.
            pillar = Vector((sign * (SILL - PILLAR_IN), -PILLAR_AHEAD, veh["floor"] + PILLAR_UP)) - offset
            w1 = ramp(t, 1.1, 1.3) * (1 - ramp(t, 1.75, 1.95))
            w2 = ramp(t, 1.95, 2.1) * (1 - ramp(t, 2.6, 2.8)) if grips is not None else 0.0
            free = {nm: m.copy() for nm, m in local.items()}
            if w1 > 0:
                ik = {nm: m.copy() for nm, m in local.items()}
                hand_to(tgt, ik, near, pillar, Vector((sign * 0.3, 0.5, -1.0)), (55, 65, 45))
                for nm in ik:
                    local[nm] = slerp_local(free[nm], ik[nm], w1)
            if w2 > 0 and grips[k] is not None:
                ik = {nm: m.copy() for nm, m in local.items()}
                hand_to(tgt, ik, near, grips[k] - offset, Vector((sign * 0.4, 0.3, -1.0)), (55, 65, 45))
                for nm in ik:
                    local[nm] = slerp_local(local[nm], ik[nm], w2)
            # His far hand too, on the same forearm a hand's width further along, as he is lifted out (13
            # Dec 2026: the recording's free arm swung up into the dash and the roof).
            w3 = FAR_GRAB * ramp(t, 1.85, 2.0) * (1 - ramp(t, 2.75, 2.95)) if grips is not None else 0.0
            if w3 > 0 and grips[k] is not None:
                ik = {nm: m.copy() for nm, m in local.items()}
                hand_to(tgt, ik, side_name(-sign), grips[k] + Vector((0, 0, -0.07)) - offset, Vector((-sign * 0.4, 0.3, -1.0)), (55, 65, 45))
                for nm in ik:
                    local[nm] = slerp_local(local[nm], ik[nm], w3)
        if bike is not None:
            # Thrown off the bike, both hands go out to break the fall (away from the carjacker), not across him.
            # (the near hand clutches the carjacker's forearm first, as in a car)
            w2 = ramp(t, 2.1, 2.3) * (1 - ramp(t, 2.8, 2.95)) if grips is not None else 0.0
            if w2 > 0 and grips[k] is not None:
                ik = {nm: m.copy() for nm, m in local.items()}
                hand_to(tgt, ik, near, grips[k] - offset, Vector((sign * 0.4, 0.3, -1.0)), (55, 65, 45))
                for nm in ik:
                    local[nm] = slerp_local(local[nm], ik[nm], w2)
            for s, aim, t0 in ((near, Vector((-sign * 0.05, 0.55, -0.35)), 2.9), (side_name(-sign), Vector((sign * 0.3, 0.55, -0.4)), 2.6)):
                wb = ramp(t, t0, t0 + 0.18) * (1 - ramp(t, 3.3, 3.6))
                if wb > 0:
                    ik = {nm: m.copy() for nm, m in local.items()}
                    hand_to(tgt, ik, s, hips + aim - offset, Vector((sign * 0.3, 0.3, -1.0)), (30, 35, 25))
                    for nm in ik:
                        local[nm] = slerp_local(local[nm], ik[nm], wb)
        flatten(tgt, local, ramp(t, 3.1, 3.5))
        if bike is None:
            # Struggling in the seat his feet stay in the footwell (FOOTWELL ahead of his hips), not up in
            # the dashboard or through the door, until the near one steps out.
            # (from the start: the recording's seated legs reach down to street level, through a car's floor)
            seat_hips = seat_h if veh["step"] is None else veh["floor"] + 0.46
            ankle = tgt.head["LeftFoot"].z
            ik = {nm: m.copy() for nm, m in local.items()}
            weights = {}
            for s, x in (("Left", 0.13), ("Right", -0.13)):
                out_at = 1.8 if s == near else 2.3  # the near leg steps out first
                weights[s] = 1 - ramp(t, out_at, out_at + 0.2)
                if weights[s] <= 0:
                    continue
                shuffle = 0.04 * math.sin(t * 9.0 + (0 if s == "Left" else 1.7)) * ramp(t, 1.1, 1.3)
                ahead = FOOTWELL
                if veh["step"] is not None:
                    # Hauled across a bus's cab, his feet trail under him, off the dash he slides along.
                    ahead = FOOTWELL + (BUS_FEET - FOOTWELL) * ramp(t, GRAB, GRAB + 0.4)
                spot = Vector((x + hips.x, hips.y - ahead + shuffle, seat_hips - foot_drop(veh) + ankle))
                two_bone(tgt, ik, s + "UpLeg", s + "Leg", s + "Foot", spot - offset, Vector((0, -1, KNEE_UP)))
                foot_flat(tgt, ik, s, 0.0)
            for s, w in weights.items():
                for nm in (s + "UpLeg", s + "Leg", s + "Foot"):
                    local[nm] = slerp_local(local[nm], ik[nm], w)
            # Out on his own feet: the near one onto the road (the bus's step), behind the carjacker's lead
            # foot, the other after it, before he goes down (the recording kicks the near leg up high).
            wf = ramp(t, 1.8, 1.97) * (1 - ramp(t, 2.95, 3.15))
            if wf > 0:
                ankle = tgt.head["LeftFoot"].z
                low = veh["step"] if veh["step"] is not None else 0.0
                far_out = 0.66 if veh["step"] is None else SILL + 0.42
                near_y = 0.28 if veh["step"] is None else 0.4
                well = seat_hips - foot_drop(veh) + ankle  # the footwell floor inside, the sill on the way out
                feet = {near: [(1.8, Vector((sign * 0.12, -0.42, well))), (2.05, Vector((sign * 0.3, -0.1, well + 0.2 + SILL_LIFT))), (2.2, Vector((sign * 0.5, 0.12, well + 0.22 + SILL_LIFT))), (2.35, Vector((sign * 0.55, near_y, low + ankle))),
                               (END, Vector((sign * 0.55, near_y, low + ankle)))],
                        side_name(-sign): [(2.3, Vector((sign * 0.0, -0.45, well))), (2.55, Vector((sign * 0.45, 0.2, max(veh["floor"] + 0.25, well + 0.06) + SILL_LIFT))),
                                           (2.85, Vector((sign * far_out, 0.66, ankle))), (END, Vector((sign * far_out, 0.66, ankle)))]}
                ik = {nm: m.copy() for nm, m in local.items()}
                for s, keys in feet.items():
                    two_bone(tgt, ik, s + "UpLeg", s + "Leg", s + "Foot", keyed(t, keys) - offset, Vector((0, -1, 0.2)))
                    foot_flat(tgt, ik, s, 0.0)
                for nm in ik:
                    local[nm] = slerp_local(local[nm], ik[nm], wf)
        lay_out(tgt, local, ramp(t, 3.3, 3.9))
        # Down into the held lie, smoothly, from the moment he hits the ground.
        wl = smooth(ramp(t, LIE_FROM, LIE_TO))
        lie = LIE.get(sign)
        if lie is not None and wl > 0:
            for nm in local:
                local[nm] = slerp_local(local[nm], lie[nm], wl)
        mats = world_mats(tgt, local, offset)
        if t > 2.9:
            # Never into the ground: the lowest main joint LYING_CLEAR up (and, lying, down onto it).
            if wl > 0 and t >= LANDED:
                # Lying: his hip joints LIE_HIPS up (the back on the ground), as he settles.
                offset = offset + Vector((0, 0, LIE_HIPS - mats["Hips"].translation.z)) * wl
                mats = world_mats(tgt, local, offset)
            # (lying, his wrists may rest on the ground: the cast's arms retarget a few cm higher)
            low = min(mats[nm].translation.z + (0.02 * wl if nm.endswith("Hand") else 0.0) for nm in MAIN)
            floor_at = LYING_CLEAR if wl <= 0 else LYING_CLEAR * (1 - wl) + 0.03 * wl
            if low < floor_at:
                offset = offset + Vector((0, 0, floor_at - low))
                mats = world_mats(tgt, local, offset)
        out.append((t, mats, local, offset))
    return out


def grip_points(mats, sign, toward):
    """The driver's collar (near side) and his near upper arm, on the side of him facing `toward` (the
    carjacker's chest)."""
    near = side_name(sign)
    neck, sh = mats["Neck"].translation, mats[near + "Arm"].translation
    hips = mats["Hips"].translation
    up = (neck - hips).normalized()
    fwd = toward - neck
    fwd = (fwd - up * fwd.dot(up)).normalized()
    collar = neck + (sh - neck) * 0.45 - up * 0.04 + fwd * SURFACE
    fore = mats[near + "ForeArm"].translation
    arm_mid = sh + (fore - sh) * 0.45
    upper = arm_mid + fwd * SURFACE * 0.8
    return collar, upper


# ----------------------------------------------------------------------------------------------
# The carjacker
# ----------------------------------------------------------------------------------------------
def player_yaw(sign, veh, bike=False):
    """His facing, degrees about up from the vehicle's front (+ to his left): square to the door, at a
    car's door turned CAR_TURN towards the driver (the rear)."""
    car = not bike and veh["step"] is None
    return -sign * (90.0 + (CAR_TURN if car else 0.0))


def player_root(sign, veh, bike=False):
    out = (1.05 if bike else SILL + veh["out"])
    car = not bike and veh["step"] is None
    along = -0.1 if bike else (CAR_STAND if car else DOOR_MID)
    m = Matrix.Translation(Vector((sign * out, along, 0.0))) @ rz(player_yaw(sign, veh, bike)).to_4x4()
    return m


def player_frames(idle, tgt, driver, sign, veh, bike=False):
    """[(t, mats in his own frame, palm errors)]: his root still at `player_root`."""
    root = player_root(sign, veh, bike)
    inv = root.inverted()
    base = locals_of(tgt, idle[0][1])
    lead, back = side_name(sign), side_name(-sign)  # the lead hand takes the collar; the throw goes to `back`'s side
    lx = 1 if lead == "Left" else -1
    ankle = tgt.head["LeftFoot"].z
    step = veh["step"] if veh["step"] is not None else 0.0
    # Scalars over time: hips down, hips forward, trunk lean (+ forwards), turn (+ towards the throw).
    drop = [(0.0, 0.05), (0.9, 0.06), (1.15, 0.16), (1.9, 0.15), (2.4, 0.17), (2.85, 0.15), (3.15, 0.1), (3.8, 0.04), (END, 0.03)]
    fwd = [(0.0, 0.0), (0.9, 0.0), (1.15, 0.2), (1.45, 0.18), (1.55, 0.1), (1.7, 0.17), (1.8, 0.09), (1.9, 0.12), (2.2, 0.02), (2.55, -0.08), (2.85, -0.04), (3.3, 0.02), (END, 0.0)]
    lean = [(0.0, 8.0), (0.9, 12.0), (1.15, 62.0), (1.45, 60.0), (1.55, 48.0), (1.7, 58.0), (1.8, 45.0), (1.9, 50.0), (2.15, 44.0), (2.35, 22.0), (2.55, -12.0), (2.85, -4.0), (3.1, 14.0), (3.5, 6.0), (END, 2.0)]
    turn = [(0.0, 0.0), (2.1, 0.0), (2.85, 45.0), (3.15, 65.0), (3.6, 25.0), (END, 0.0)]
    shift = [(0.0, 0.0), (2.6, 0.0), (2.85, 0.04), (3.1, 0.2), (3.5, 0.15), (END, 0.0)]
    # (his lead foot stays a hand's width out from the sill: low coupes bulge out at shin height)
    lead_y = [(0.0, -0.16), (0.9, -0.16), (1.15, -0.38), (2.4, -0.38), (2.8, -0.3), (END, -0.3)]
    out = []
    n = int(round(END * FPS))
    for k in range(n + 1):
        t = k / FPS
        local = {nm: m.copy() for nm, m in base.items()}
        tw = keyed(t, turn) * (-lx)  # towards his back hand's side
        # (on the bus he reaches up from the step: less bent over)
        ln = keyed(t, lean) * ((BUS_BEND if veh["step"] is not None else BIKE_BEND if bike else 1.0) if t < 2.4 else 1.0)
        local["Hips"] = rz(tw * 0.35) @ Matrix.Rotation(math.radians(ln * 0.25), 3, "X") @ local["Hips"]
        world = ca.world_from_locals(tgt, local)
        for nm, part in (("Spine", 0.3), ("Spine1", 0.25), ("Spine2", 0.2)):
            ca.turn_subtree(tgt, local, world, nm, Vector((1, 0, 0)), ln * part)
            world = ca.world_from_locals(tgt, local)
            ca.turn_subtree(tgt, local, world, nm, Vector((0, 0, 1)), tw * 0.22)
            world = ca.world_from_locals(tgt, local)
        ca.turn_subtree(tgt, local, world, "Neck", Vector((1, 0, 0)), -ln * 0.45)
        # (his hips step aside, towards the lead foot, out of the thrown man's way)
        up = step * 0.5 * ramp(t, 0.9, 1.15) * (1 - ramp(t, 2.4, 2.8))
        # (a high driver, on a bike or up a bus's steps: he stands taller to keep his shoulders over the
        # driver's collar, his elbows below his shoulders as the game's grip holds them)
        tall = (BUS_DROP if veh["step"] is not None else BIKE_DROP if bike else 1.0) if t < 2.4 else 1.0
        offset = Vector((lx * keyed(t, shift), -keyed(t, fwd), up - keyed(t, drop) * tall))
        # Feet: the lead one stepped in (on the bus's bottom step), the other back; turned out a little.
        ly = keyed(t, lead_y)
        on_step = veh["step"] is not None and ly < -0.3
        back_at = Vector((-lx * 0.17, 0.3, ankle)) if veh["step"] is None else Vector((-lx * 0.16, 0.14, ankle))
        feet = {lead: (Vector((lx * 0.15, ly, (step if on_step else 0.0) + ankle)), 8 * lx),
                back: (back_at, -18 * lx)}
        feet[lead][0].x = lx * 0.24
        spine = {nm: m.copy() for nm, m in local.items()}
        w = ramp(t, GRAB, GRIP_FULL) * (1 - ramp(t, THROW0, THROW1))
        dm = driver[k][1]
        collar, upper = grip_points(dm, sign, root @ Vector((0, -0.1, 1.2)))
        grip = {lead: inv @ collar, back: inv @ upper}
        free = {}
        for s in (lead, back):
            sx = 1 if s == "Left" else -1
            ready = Vector((sx * 0.2, -0.38, 1.12))
            follow = Vector((-lx * 0.45 + sx * 0.12, -0.3, 1.15))
            down = Vector((sx * 0.24, -0.04, 0.8))
            f = ready if t < 2.5 else (follow if t < 3.4 else down)
            if 2.5 <= t < 3.4:
                f = ready.lerp(follow, ramp(t, 2.5, 2.9))
            elif t >= 3.4:
                f = follow.lerp(down, ramp(t, 3.4, 4.0))
            free[s] = f
        # Legs to the planted feet, hands to the grips; where a hand falls short, his hips go towards it
        # (the feet stay), at most REACH_ASSIST.
        assist = Vector((0, 0, 0))
        base_mats = ca.pose_matrices(tgt, spine, offset)
        legs = {s: (tgt.head[s + "Leg"] - tgt.head[s + "UpLeg"]).length + (tgt.head[s + "Foot"] - tgt.head[s + "Leg"]).length for s in feet}

        def feet_reach(a):
            return all((feet[s][0] - (base_mats[s + "UpLeg"].translation + a)).length <= legs[s] * 0.985 for s in feet)

        # (the keyed hips themselves no higher than both feet reach)
        while not feet_reach(Vector((0, 0, 0))) and offset.z > -0.4:
            offset = offset - Vector((0, 0, 0.005))
            base_mats = ca.pose_matrices(tgt, spine, offset)

        for _ in range(9):
            local = {nm: m.copy() for nm, m in spine.items()}
            off = offset + assist
            mats = ca.pose_matrices(tgt, local, off)
            fwd_dir = mats["Hips"].to_3x3() @ Vector((0, -1, 0))
            for s, (p, yaw) in feet.items():
                pole = (fwd_dir + Vector((0.25 if s == "Left" else -0.25, 0, 0))).normalized()
                two_bone(tgt, local, s + "UpLeg", s + "Leg", s + "Foot", p - off, pole)
                foot_flat(tgt, local, s, yaw)
            for s in (lead, back):
                sx = 1 if s == "Left" else -1
                target = free[s].lerp(grip[s], w)
                curl = (20, 28, 16) if w < 0.5 else (70, 80, 60)
                hand_to(tgt, local, s, target - off, Vector((sx * 0.55, 0.25, -1.0)), curl)
            mats = ca.pose_matrices(tgt, local, off)
            miss = Vector((0, 0, 0))
            for s in (lead, back):
                m = free[s].lerp(grip[s], w) - palm(mats, s)
                if m.length > miss.length:
                    miss = m
            if miss.length < 0.008 or w < 0.05:
                break
            assist = assist + miss * 0.8
            most = REACH_ASSIST + (0.14 if veh["step"] is not None else 0.0) + (0.08 if bike else 0.0)
            if assist.length > most:
                assist = assist.normalized() * most
            # (never so far that a foot leaves the ground: the game plants the lowest sole)
            if not feet_reach(assist):
                lo, hi = 0.0, 1.0
                for _ in range(12):
                    mid = (lo + hi) * 0.5
                    lo, hi = (mid, hi) if feet_reach(assist * mid) else (lo, mid)
                assist = assist * lo
        offset = off
        for s in feet:
            FEET_OFF[0] = max(FEET_OFF[0], (mats[s + "Foot"].translation - feet[s][0]).length)
        if w > 0.999:
            for s in (lead, back):
                ELBOW_UP[0] = max(ELBOW_UP[0], mats[s + "ForeArm"].translation.z - mats[s + "Arm"].translation.z)
        if os.environ.get("CJ_DEBUG") and w > 0.999 and miss.length > 0.025:
            print("  miss %.2f s %.1f cm, assist %.2f m" % (t, miss.length * 100, assist.length))
        errors = {}
        for s in (lead, back):
            errors[s] = (palm(mats, s) - grip[s]).length if w > 0.999 else None
            if os.environ.get("CJ_DEBUG") and k % 12 == 0 and w > 0.999:
                reach = (grip[s] - mats[s + "Arm"].translation).length
                arm = (tgt.head[s + "ForeArm"] - tgt.head[s + "Arm"]).length + (tgt.head[s + "Hand"] - tgt.head[s + "ForeArm"]).length
                nk, hp = mats["Neck"].translation, mats["Hips"].translation
                print("  body %.1f hips %s neck %s lean %.0f" % (t, tuple(round(x, 2) for x in hp), tuple(round(x, 2) for x in nk), math.degrees(math.atan2(-(nk - hp).y, (nk - hp).z))))
                print("  reach %.1f %s %.2f of %.2f, palm %s grip %s" % (t, s, reach, arm, tuple(round(x, 2) for x in palm(mats, s)), tuple(round(x, 2) for x in grip[s])))
        out.append((t, mats, errors, local, offset))
    return out


def player_forearm(pf, sign, root):
    """The carjacker's lead forearm (the hand on the collar) in the world, for the driver's near hand."""
    lead = side_name(sign)
    out = []
    for t, mats, _, _, _ in pf:
        a, b = mats[lead + "ForeArm"].translation, mats[lead + "Hand"].translation
        out.append(root @ (a.lerp(b, 0.55) + Vector((0, 0, -0.04))))
    return out


# ----------------------------------------------------------------------------------------------
# The bike rider's own start
# ----------------------------------------------------------------------------------------------
def bike_locals(idle, tgt, sign):
    """Per frame to 3.0 s: astride, then slid off sideways over the saddle onto his feet."""
    base = locals_of(tgt, idle[0][1])
    near, far = side_name(sign), side_name(-sign)
    ankle = tgt.head["LeftFoot"].z
    out = []
    for k in range(int(round(3.0 * FPS)) + 1):
        t = k / FPS
        local = {nm: m.copy() for nm, m in base.items()}
        hips = driver_path(t, sign, VEHICLES[""], 0.80, True)
        offset = hips - tgt.head["Hips"]
        local["Hips"] = rz(sign * BIKE_TURN * ramp(t, 1.95, 2.6)) @ local["Hips"]
        roll = sign * 22.0 * ramp(t, 1.95, 2.5) * (1 - ramp(t, 2.6, 2.95))
        lean = BIKE_LEAN * (1 - ramp(t, 1.95, 2.4))
        world = ca.world_from_locals(tgt, local)
        for nm, part in (("Spine", 0.35), ("Spine1", 0.35), ("Spine2", 0.3)):
            ca.turn_subtree(tgt, local, world, nm, Vector((1, 0, 0)), lean * part)
            world = ca.world_from_locals(tgt, local)
            ca.turn_subtree(tgt, local, world, nm, Vector((0, 1, 0)), roll * part)
            world = ca.world_from_locals(tgt, local)
        pegs = {s: Vector(((0.22 if s == "Left" else -0.22), 0.0, 0.32 + ankle)) for s in ("Left", "Right")}
        near_key = [(0.0, pegs[near]), (1.95, pegs[near]), (2.25, Vector((sign * 0.42, 0.22, ankle))), (2.6, Vector((sign * 0.48, 0.28, ankle))),
                    (3.0, Vector((sign * 0.55, 0.32, ankle)))]
        far_key = [(0.0, pegs[far]), (1.95, pegs[far]), (2.15, Vector((-sign * 0.1, 0.0, 0.75))), (2.32, Vector((sign * 0.15, -0.05, BIKE_SWING))),
                   (2.6, Vector((sign * 0.6, -0.1, ankle + 0.05))), (3.0, Vector((sign * 0.6, 0.15, ankle)))]
        bars = {s: Vector(((0.33 if s == "Left" else -0.33), -0.55, 1.0)) for s in ("Left", "Right")}
        # Grabbed, he lets go of the bars at once and fends (13 Dec 2026: held on the clip's bars, which
        # are not each bike's, his forearms went through the tank and the headlamp for a second):
        # the near hand up at the carjacker's arm, the far one across his chest, both over the tank.
        fend = {near: Vector((sign * BIKE_FEND[0], -BIKE_FEND[1], BIKE_FEND[2])), far: Vector((sign * 0.12, -0.36, BIKE_FEND[2] + 0.04))}
        hand_key = {near: [(0.0, bars[near]), (GRAB, bars[near]), (GRAB + 0.25, fend[near]), (1.95, fend[near]), (2.3, Vector((sign * 0.75, -0.25, 1.15))), (3.0, Vector((sign * 1.0, -0.2, 1.1)))],
                    far: [(0.0, bars[far]), (GRAB + 0.05, bars[far]), (GRAB + 0.35, fend[far]), (2.15, fend[far]), (2.5, Vector((sign * 0.3, -0.35, 1.25))), (3.0, Vector((sign * 0.75, -0.3, 1.15)))]}
        for s, key in ((near, near_key), (far, far_key)):
            p = keyed(t, key)
            pole = Vector((0.35 if s == "Left" else -0.35, -1.0, 0.0))
            two_bone(tgt, local, s + "UpLeg", s + "Leg", s + "Foot", p - offset, pole)
            foot_flat(tgt, local, s, 0.0)
        for s in (near, far):
            sx = 1 if s == "Left" else -1
            hand_to(tgt, local, s, keyed(t, hand_key[s]) - offset, Vector((sx * 0.6, 0.2, -1.0)), (45, 55, 40))
        out.append(local)
    return out


# ----------------------------------------------------------------------------------------------
def to_clip(frames, tgt, in_place=True):
    """Bake frames [(t, mats, ...)] as the bake wants them: (t, mats, offset), the hips over their seat."""
    out = []
    for f in frames:
        t, mats = f[0], f[1]
        if in_place:
            local, offset = f[2], f[3]
            off = Vector((0, 0, offset.z))
            mats = ca.pose_matrices(tgt, local, Vector((0, 0, 0)) + Vector((0, 0, 0)))
            mats = {nm: Matrix.Translation(off) @ m for nm, m in mats.items()}
        out.append((t, mats, Vector((0, 0, 0))))
    return out


PATHS = {}
CHECK = {}
# The last carjacker authored: the farthest a foot was off its planted spot, the highest an elbow over its
# shoulder while the grip is full (metres).
FEET_OFF = [0.0]
ELBOW_UP = [-1.0]


def author(clips, tgt, body):
    """{clip name: frames} of every clip above, from the bake's `idle` and `car_pulled_l/_r`."""
    out = {}
    idle = clips["idle"]
    hh = tgt.head["Hips"].z
    stand = locals_of(tgt, idle[0][1])
    for sign in (1, -1):
        LIE[sign] = lie_pose(tgt, stand, side_name(sign))
    for sign, sfx in ((1, "_l"), (-1, "_r")):
        base = clips["car_pulled" + sfx]
        for vkey, veh in VEHICLES.items():
            d = driver_frames(base, tgt, sign, veh)
            pf = player_frames(idle, tgt, d, sign, veh)
            root = player_root(sign, veh)
            d = driver_frames(base, tgt, sign, veh, grips=player_forearm(pf, sign, root))
            FEET_OFF[0], ELBOW_UP[0] = 0.0, -1.0
            pf = player_frames(idle, tgt, d, sign, veh)
            print("FEET pull%s%s feet off their spots at most %.1f cm; elbow over the shoulder at most %.1f cm" % (vkey, sfx, FEET_OFF[0] * 100, ELBOW_UP[0] * 100))
            out["driver_pulled%s%s" % (vkey, sfx)] = to_clip(d, tgt)
            # Seated, his soles never under the footwell floor nor his feet past the dash.
            top, worst, ahead = veh["floor"] + 0.46 - foot_drop(veh), 0.0, 0.0
            ankle = tgt.head["LeftFoot"].z
            for t, mats, _, _ in d:
                for s in ("Left", "Right"):
                    if t < (1.8 if s == side_name(sign) else 2.3):
                        worst = max(worst, top - (mats[s + "Foot"].translation.z - ankle), top - mats[s + "ToeBase"].translation.z + 0.01)
                        ahead = max(ahead, -mats[s + "ToeBase"].translation.y - 0.75)
            lie_print("pull%s%s" % (vkey, sfx), tgt, d)
            print("FLOOR pull%s%s seated soles under the footwell floor at most %.1f cm, toes past the dash %.1f cm" % (vkey, sfx, worst * 100, ahead * 100))
            out["player_pull%s%s" % (vkey, sfx)] = [(t, m, Vector((0, 0, 0))) for t, m, _, _, _ in pf]
            CHECK["pull%s%s" % (vkey, sfx)] = (d, pf, root, veh)
            PATHS["driver_pulled%s%s" % (vkey, sfx)] = [(f[0], -f[3].x / hh, f[3].y / hh, (f[3].z + tgt.head["Hips"].z) / hh) for f in d[::3]]
        bl = bike_locals(idle, tgt, sign)
        d = driver_frames(base, tgt, sign, VEHICLES[""], bike=bl)
        FEET_OFF[0], ELBOW_UP[0] = 0.0, -1.0
        pf = player_frames(idle, tgt, d, sign, VEHICLES[""], bike=True)
        print("FEET bike%s feet off their spots at most %.1f cm; elbow over the shoulder at most %.1f cm" % (sfx, FEET_OFF[0] * 100, ELBOW_UP[0] * 100))
        out["bike_pulled" + sfx] = to_clip(d, tgt)
        lie_print("bike" + sfx, tgt, d)
        out["player_pull_bike" + sfx] = [(t, m, Vector((0, 0, 0))) for t, m, _, _, _ in pf]
        CHECK["bike" + sfx] = (d, pf, player_root(sign, VEHICLES[""], True), None)
        PATHS["bike_pulled" + sfx] = [(f[0], -f[3].x / hh, f[3].y / hh, (f[3].z + tgt.head["Hips"].z) / hh) for f in d[::3]]
    # Standing, staggers back, falls on his back, limbs out: the recording's end from 2.85 s.
    d = CHECK["pull_l"][0]
    k0 = int(round(THROW0 * FPS))
    out["driver_fall_back"] = [(f[0] - THROW0, f[1], Vector((0, 0, 0))) for f in to_clip(d[k0:], tgt)]
    for name, rows in PATHS.items():
        print("PULLPATH %s %s" % (name, " ".join("%.1f:%.3f,%.3f,%.3f" % r for r in rows)))
    return out


def lie_print(name, tgt, d):
    """The lie check at the end, and how fast his joints move over the last half second of the fall."""
    high, lo, hi, over = lie_check(tgt, d[-1][1])
    m = d[-1][1]
    print("  lie heights: hips %.3f heels %.3f %.3f hands %.3f %.3f knees %.3f %.3f head %.3f" % (m["Hips"].translation.z, m["LeftFoot"].translation.z, m["RightFoot"].translation.z,
          m["LeftHand"].translation.z, m["RightHand"].translation.z, m["LeftLeg"].translation.z, m["RightLeg"].translation.z, m["Head"].translation.z))
    fastest = 0.0
    for k in range(1, len(d)):
        if LANDED - 0.5 <= d[k][0] <= LIE_TO + 0.1:
            fastest = max(fastest, max((d[k][1][nm].translation - d[k - 1][1][nm].translation).length for nm in MAIN) * FPS)
    ok = high <= 0.08 and 5.0 <= lo and hi <= 40.0 and over <= 0.0
    print("LIE %s %s: highest of hips, heels and hands %.1f cm; knees %.0f to %.0f deg; foot over knee %.1f cm; fastest joint into the lie %.1f m/s" % (
        name, "PASS" if ok else "FAIL", high * 100, lo, hi, over * 100, fastest))


def write_paths(path, tgt):
    """The layout of every pull for the game (`assets/animations/pull_paths.json`): the driver's hips path
    in his seated frame (x his right, y up, z back, in standing hip heights; rows (t, x, z, height) every
    0.1 s, like `PullOut.PATH`), and where the carjacker stands (`stand`: his root as x, y, z in the same
    frame and units; `yaw`: degrees about up from facing the car's front, + towards his left), all from
    the seated driver's hips over the origin."""
    import json
    hh = tgt.head["Hips"].z
    doc = {"hip_height": round(hh, 4), "beats": {"grab": GRAB, "grip_full": GRIP_FULL, "lift": [LIFT0, OUT], "throw": [THROW0, THROW1],
           "landed": LANDED, "still": STILL, "end": END}, "pulls": {}}
    for name, rows in PATHS.items():
        sign = 1 if name.endswith("_l") else -1
        bike = name.startswith("bike")
        veh = VEHICLES["_bus" if "_bus" in name else ""]
        root = player_root(sign, veh, bike).translation
        player = name.replace("driver_pulled", "player_pull").replace("bike_pulled", "player_pull_bike")
        doc["pulls"][name] = {"carjacker": player, "stand": [round(-root.x / hh, 4), round(root.z / hh, 4), round(root.y / hh, 4)],
                              "yaw": player_yaw(sign, veh, bike), "hips": [[round(v, 4) for v in r] for r in rows]}
    with open(path, "w", encoding="utf8", newline="\n") as f:
        json.dump(doc, f, indent=1)
    print("PATHS written %s" % path)


# ----------------------------------------------------------------------------------------------
# Checks and pictures (run alone)
# ----------------------------------------------------------------------------------------------
SEGMENTS = [("Hips", "Spine2"), ("Spine2", "Neck"), ("Neck", "Head"), ("LeftUpLeg", "LeftLeg"), ("LeftLeg", "LeftFoot"),
            ("RightUpLeg", "RightLeg"), ("RightLeg", "RightFoot"), ("LeftArm", "LeftForeArm"), ("RightArm", "RightForeArm"),
            ("LeftForeArm", "LeftHand"), ("RightForeArm", "RightHand")]
RADIUS = {"Hips": 0.14, "Spine2": 0.14, "Neck": 0.07, "LeftUpLeg": 0.08, "RightUpLeg": 0.08, "LeftLeg": 0.06, "RightLeg": 0.06,
          "LeftArm": 0.05, "RightArm": 0.05, "LeftForeArm": 0.045, "RightForeArm": 0.045}


def seg_dist(a, b, c, d):
    u, v, w = b - a, d - c, a - c
    aa, bb, cc, dd, ee = u.dot(u), u.dot(v), v.dot(v), u.dot(w), v.dot(w)
    den = aa * cc - bb * bb
    s = 0.0 if den < 1e-9 else max(0.0, min(1.0, (bb * ee - cc * dd) / den))
    t = max(0.0, min(1.0, (bb * s + ee) / cc)) if cc > 1e-9 else 0.0
    s = max(0.0, min(1.0, (bb * t - dd) / aa)) if aa > 1e-9 else 0.0
    return ((a + u * s) - (c + v * t)).length


def check(name, d, pf, root):
    worst_hand, worst_in, where = 0.0, 0.0, ""
    for k, (t, mats, errors, _, _) in enumerate(pf):
        for s, e in errors.items():
            if e is not None:
                worst_hand = max(worst_hand, e)
        pw = {nm: root @ m.translation for nm, m in mats.items()}
        dw = {nm: m.translation for nm, m in d[k][1].items()}
        frame_in, frame_where = 0.0, ""
        for a, b in SEGMENTS:
            if "Arm" in a:
                continue  # his hands are on the driver
            for c, e2 in SEGMENTS:
                gap = seg_dist(pw[a], pw[b], dw[c], dw[e2]) - RADIUS[a] - RADIUS[c]
                if gap < frame_in:
                    r2 = lambda v: "(%.2f %.2f %.2f)" % tuple(v)
                    frame_in, frame_where = gap, "%s/%s his %s-%s driver %s-%s" % (a, c, r2(pw[a]), r2(pw[b]), r2(dw[c]), r2(dw[e2]))
                if gap < worst_in:
                    worst_in, where = gap, "%.2f s his %s in the driver's %s" % (t, a, c)
        if os.environ.get("CJ_DEBUG") and frame_in < -0.03:
            print("  into %s %.2f s %.1f cm %s" % (name, t, -frame_in * 100, frame_where))
    for k in range(0, len(pf), 6):
        e = pf[k][2]
        print("  hands %.1f s %s" % (pf[k][0], " ".join("%s %s" % (s, "-" if v is None else "%.1f" % (v * 100)) for s, v in e.items())))
    print("CHECK %s hands off the grip at most %.1f cm; deepest body in body %.1f cm %s" % (name, worst_hand * 100, -worst_in * 100, where))
    return worst_hand, worst_in


def render(out_dir, clips_check, tgt, rig, body):
    import bpy
    import numpy as np
    scn = bpy.context.scene
    scn.render.engine = "BLENDER_WORKBENCH"
    scn.display.shading.light = "STUDIO"
    scn.display.shading.color_type = "TEXTURE"
    scn.render.resolution_x, scn.render.resolution_y = 520, 520
    scn.world = bpy.data.worlds.new("w") if scn.world is None else scn.world
    scn.world.color = (0.35, 0.5, 0.8)
    # The carjacker: a second copy of the cast body.
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))), "assets", "people", "it_professional_m.glb"))
    prig = next(o for o in set(bpy.data.objects) - before if o.type == "ARMATURE")
    ptgt = ca.TargetRig(prig)
    for r in (rig, prig):
        r.animation_data_clear()
        for pb in r.pose.bones:
            pb.rotation_mode = "QUATERNION"

    def box(name, lo, hi, colour):
        bpy.ops.mesh.primitive_cube_add(location=((lo[0] + hi[0]) / 2, (lo[1] + hi[1]) / 2, (lo[2] + hi[2]) / 2))
        o = bpy.context.active_object
        o.name = name
        o.scale = ((hi[0] - lo[0]) / 2, (hi[1] - lo[1]) / 2, (hi[2] - lo[2]) / 2)
        m = bpy.data.materials.new(name)
        m.diffuse_color = colour
        o.data.materials.append(m)
        return o

    cam_data = bpy.data.cameras.new("c")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = 3.4
    cam = bpy.data.objects.new("c", cam_data)
    scn.collection.objects.link(cam)
    scn.camera = cam

    def pose(r, t_, mats):
        basis = ca.basis_matrices(t_, mats)
        for nm in t_.order:
            r.pose.bones[ca.P + nm].matrix_basis = basis[nm]

    sheets = []
    for name, (d, pf, root, veh) in clips_check.items():
        props = []
        sign = 1 if name.endswith("_l") else -1
        props.append(box("ground", (-3, -3, -0.02), (3, 3, 0.0), (0.45, 0.45, 0.42, 1)))
        if veh is None:
            props.append(box("bike", (-0.12, -0.8, 0.35), (0.12, 0.7, 0.76), (0.15, 0.15, 0.18, 1)))
        else:
            lo, hi = (-0.6, SILL) if sign > 0 else (-SILL, 0.6)
            props.append(box("floor", (lo, -1.3, 0.0), (hi, 1.0, veh["floor"]), (0.3, 0.3, 0.32, 1)))
            props.append(box("seat", (-0.25, -0.15, veh["floor"]), (0.25, 0.25, veh["floor"] + 0.36), (0.25, 0.2, 0.18, 1)))
            # The footwell as the vehicles have it: its floor FOOT_DROP under the seated hips, the dash ahead.
            props.append(box("footwell", (-0.35, -0.75, veh["floor"]), (0.35, -0.15, veh["floor"] + 0.46 - FOOT_DROP), (0.35, 0.3, 0.25, 1)))
            props.append(box("dash", (-0.35, -0.85, veh["floor"] + 0.46 - FOOT_DROP), (0.35, -0.75, veh["floor"] + 0.46), (0.2, 0.2, 0.22, 1)))
            props.append(box("pillar", (sign * SILL - 0.04, -0.62, veh["floor"]), (sign * SILL + 0.04, -0.56, veh["floor"] + 1.0), (0.6, 0.1, 0.1, 1)))
            if veh["step"] is not None:
                lo = SILL if sign > 0 else -SILL - 0.3
                props.append(box("step", (lo, -0.6, 0.0), (lo + 0.3, 0.6, veh["step"]), (0.3, 0.3, 0.32, 1)))
        tiles = []
        # Four moments from the front, outside the door and behind; then the held lie close up, from
        # above, from his side and along him.
        for t in (1.5, 2.3, 2.95, 4.3, END):
            k = min(int(round(t * FPS)), len(d) - 1)
            pose(rig, tgt, d[k][1])
            pose(prig, ptgt, pf[k][1])
            prig.matrix_world = root
            row = []
            lie_row = t == END
            centre = d[k][1]["Hips"].translation.copy() if lie_row else Vector((sign * 0.75, -0.1, 0.8))
            views = ((0, 0, -1), (-sign, 0, 0), (0, -1, 0)) if lie_row else ((0, -1, 0), (-sign, 0, 0), (0, 1, 0))
            for view in views:
                v = Vector(view)
                if lie_row and view[2] < 0:
                    cam.location = centre + Vector((0, 0, 3.2))
                    cam.rotation_euler = Vector((0, 0.001, -1)).to_track_quat("-Z", "Y").to_euler()
                elif lie_row:
                    cam.location = centre - v * 3.2 + Vector((0, 0, 0.25))
                    cam.rotation_euler = (v + Vector((0, 0, -0.05))).to_track_quat("-Z", "Y").to_euler()
                else:
                    cam.location = centre - v * 6 + Vector((0, 0, 0.6))
                    cam.rotation_euler = (v + Vector((0, 0, -0.1))).to_track_quat("-Z", "Y").to_euler()
                path = os.path.join(out_dir, "_tile.png")
                scn.render.filepath = path
                bpy.ops.render.render(write_still=True)
                img = bpy.data.images.load(path)
                a = np.array(img.pixels[:]).reshape(img.size[1], img.size[0], 4)
                bpy.data.images.remove(img)
                row.append(a)
            tiles.append(np.concatenate(row, axis=1))
        sheet = np.concatenate(tiles[::-1], axis=0)
        img = bpy.data.images.new(name, sheet.shape[1], sheet.shape[0])
        img.pixels = sheet.ravel()
        img.filepath_raw = os.path.join(out_dir, "pull_%s.png" % name)
        img.file_format = "PNG"
        img.save()
        sheets.append(img.filepath_raw)
        for o in props:
            bpy.data.objects.remove(o, do_unlink=True)
    return sheets


def main():
    import bpy  # noqa: F401
    import bake_mixamo_moves as bm
    out_dir = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "."
    os.makedirs(out_dir, exist_ok=True)
    rig, body, _, tgt, clips = bm.prepare(only={"idle", "car_pulled_l", "car_pulled_r"})
    author(clips, tgt, body)
    for name, (d, pf, root, veh) in CHECK.items():
        check(name, d, pf, root)
    veh = [a[11:] for a in sys.argv if a.startswith("--vehicles=")]
    if veh:
        import pull_vehicle_check
        pull_vehicle_check.run(veh[0].split(","), CHECK, tgt, rig, out_dir)
        return
    only = [a[7:] for a in sys.argv if a.startswith("--only=")]
    todo = {k: v for k, v in CHECK.items() if not only or k in only[0].split(",")}
    for p in render(out_dir, todo, tgt, rig, body):
        print("SHEET", p)


if __name__ == "__main__":
    main()
