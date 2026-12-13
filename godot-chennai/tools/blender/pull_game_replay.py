"""The pull clips judged as the game judges them (13 Dec 2026): the vehicle matrix's theft count
(tests/support/vehicle_checks.gd `_look`, `_depth_in`, THROUGH 0.03 m) replayed on frames the game itself
recorded (`tests/tools/pull_clip_dump.gd`), with the clips changed in Blender.

Why not place the clips on the vehicles here: the game moves the driver's hips (the bus haul, the
landing shift, `PullDoorway.keep`), retargets each cast person (rotations only, their own bone lengths),
plants the carjacker's soles, puts his palms on the driver by IK (`CombatFigure.apply_grip`), samples at 60
fps of game time (clip time 0.02 s a step) and swings the door wider than its `open_deg`. A placement made
again in Blender missed most of it (hatchback driver 11 frames here against 60 in the game).

So the game's frames are the base: every joint of both figures in the vehicle model's frame, step by step,
the drawn triangles (LOD0, the door leaves apart and in their pose of the step). A changed clip moves a
joint by what it moves in Blender against the clip the dump was made with (`base`), turned into the
figure's frame and scaled to the person (hip heights); the carjacker's arms while gripping are then put on
the driver's collar and upper arm again with the game's IK (its pole, its palm offset, the nearer palm to
each target). Frames outside the pull clip (the player opening the door, sitting down) keep the game's
count.

    blender -b --python tools/blender/author_carjack.py -- <out> --only=none --replay=<dump dir> [--base=<npz>]
    (--save-base=<npz> writes the clip as it is now, for a later --base)
"""
import json
import math
import os

import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

BONES = ["Hips", "Spine", "Spine1", "Spine2", "Neck", "Head",
         "LeftShoulder", "LeftArm", "LeftForeArm", "LeftHand",
         "RightShoulder", "RightArm", "RightForeArm", "RightHand",
         "LeftUpLeg", "LeftLeg", "LeftFoot", "LeftToeBase",
         "RightUpLeg", "RightLeg", "RightFoot", "RightToeBase"]
IDX = {n: i for i, n in enumerate(BONES)}
# tests/support/vehicle_checks.gd LIMBS (PoseRig indices)
LIMBS = [(0, 3), (3, 5), (3, 7), (7, 8), (8, 9), (3, 11), (11, 12), (12, 13), (14, 15), (15, 16), (18, 19), (19, 20)]
LIMB_NAMES = ["trunk", "neck", "left shoulder", "left upper arm", "left forearm", "right shoulder",
              "right upper arm", "right forearm", "left thigh", "left shin", "right thigh", "right shin"]
THROUGH = 0.03
GRIPPED = 0.9
FPS = 30
# `CombatFigure.apply_grip`'s elbow pole: out to the arm's side, down, back (the figure's frame). The
# game's own for the base clip; POLE (pull_replay_run: CJ_SET="POLE=out/down/back", or a sweep over POLE_OUT,
# POLE_DOWN, POLE_BACK) tries another for the new clip.
GAME_POLE = (0.3, 0.6, 0.5)  # CombatFigure.GRIP_POLE (was (0.7, 0.6, 0.2) before 13 Dec 2026)
POLE = [GAME_POLE]
# The carjacker's root moved this far towards the vehicle's front for the whole pull (metres; a trial of a
# per-vehicle stand, `SHIFT` in a pull_replay_run sweep). His grip is put on the driver again.
SHIFT = [0.0]
# ...or per vehicle ({id: metres}, before SHIFT), as `stand_ahead` in src/vehicles/data/pull_fit.json.
SHIFT_BY = {}
# Where on the driver's near upper arm the other hand holds (shoulder 0 .. elbow 1): the game's
# `Carjacking.UPPER_HELD` for the base clip, UPPER_K[1] for the new one.
UPPER_K = [0.4, 0.4]
# Authoring frame (x his left, y back, z up; facing -Y) to the figure's (x right, y up, z back).
P = np.array([[-1.0, 0, 0], [0, 0, 1.0], [0, 1.0, 0]])


def pair_key(pair):
    """The dump's driver clip to author_carjack's CHECK key."""
    s = pair.rsplit("_", 1)[-1]
    if pair.startswith("bike_pulled"):
        return "bike_" + s
    if "_bus" in pair:
        return "pull_bus_" + s
    return "pull_" + s


def clip_arrays(check, tgt):
    """{CHECK key: {"driver": (n, 22, 3), "player": (n, 22, 3), "ppalm": (n, 2, 3)}} in the authoring frame:
    the driver with his hips path (world), the carjacker in his own frame (root not applied)."""
    out = {}
    for key, (d, pf, root, veh) in check.items():
        dj = np.array([[tuple(f[1][b].translation) for b in BONES] for f in d])
        # (the carjacker with his root: his stand and facing are part of the clip)
        pj = np.array([[tuple(root @ f[1][b].translation) for b in BONES] for f in pf])
        pp = np.array([[tuple(root @ f[1][s + "Hand"].translation.lerp(f[1][s + "HandMiddle1"].translation, 0.6)) for s in ("Left", "Right")] for f in pf])
        out[key] = {"driver": dj, "player": pj, "ppalm": pp}
    hh = (tgt.head["LeftUpLeg"].z + tgt.head["RightUpLeg"].z) * 0.5
    return out, hh


def save_base(path, arrays, hh):
    flat = {"hh": np.array([hh])}
    for k, v in arrays.items():
        for w, a in v.items():
            flat["%s|%s" % (k, w)] = a
    np.savez_compressed(path, **flat)


def load_base(path):
    z = np.load(path)
    out = {}
    for name in z.files:
        if name == "hh":
            continue
        k, w = name.split("|")
        out.setdefault(k, {})[w] = z[name]
    return out, float(z["hh"][0])


def sample(a, t):
    """Frames at 30/s, linear between."""
    x = min(max(t * FPS, 0.0), a.shape[0] - 1.0)
    i = int(math.floor(x))
    j = min(i + 1, a.shape[0] - 1)
    u = x - i
    return a[i] * (1 - u) + a[j] * u


def bvh_of(flat):
    v = np.array(flat, dtype=float).reshape(-1, 3)
    if v.shape[0] < 3:
        return None
    verts = [Vector(p) for p in v]
    polys = [(i, i + 1, i + 2) for i in range(0, len(verts) - 2, 3)]
    return BVHTree.FromPolygons(verts, polys, all_triangles=True, epsilon=0.0)


def depth_in(bvh, a, b):
    """`VehicleChecks._depth_in`: the first face from a towards b, the nearer end's distance to its plane."""
    if bvh is None:
        return 0.0
    v = b - a
    n = v.length
    if n < 1e-4:
        return 0.0
    loc, nor, _, _ = bvh.ray_cast(a, v / n, n)
    if loc is None:
        return 0.0
    return min(abs((a - loc).dot(nor)), abs((b - loc).dot(nor)))


def xf(row):
    m = Matrix(((row[0], row[3], row[6], row[9]), (row[1], row[4], row[7], row[10]), (row[2], row[5], row[8], row[11]), (0, 0, 0, 1)))
    return m


def two_bone(s, e, w, target, pole):
    """`PoseRig.reach`: the elbow for a wrist at `target`, bent towards the pole point."""
    l1, l2 = (e - s).length, (w - e).length
    to = target - s
    d = min(max(to.length, abs(l1 - l2) + 0.0005), l1 + l2 - 0.0005)
    u = to.normalized()
    v = pole - s
    v = v - u * v.dot(u)
    if v.length_squared < 1e-6:
        v = u.cross(Vector((1, 0, 0)) if abs(u.x) < 0.9 else Vector((0, 1, 0)))
    v.normalize()
    ca = max(-1.0, min(1.0, (l1 * l1 + d * d - l2 * l2) / (2 * l1 * d)))
    mid = s + (u * ca + v * math.sqrt(max(0.0, 1 - ca * ca))) * l1
    return mid, s + u * d


def steal_pair(st):
    """The pull's pair (clip) name and door side: the rows' own once the pull began (the first row is
    before it)."""
    for row in st["frames"]:
        if row.get("pair") and row.get("phase") in ("pull", "down"):
            return row["pair"], int(row.get("pull_side", st["side"]))
    return st.get("pair", ""), int(st["side"])


class Steal:
    def __init__(self, st):
        st["pair"], st["side"] = steal_pair(st)
        self.st = st
        self.shell = bvh_of(st["shell"])
        self.leaves = [bvh_of(l) for l in st["leaves"]]
        self.key = pair_key(st["pair"]) if st["pair"] else None

    def depth(self, a, b, leaf_x):
        worst = depth_in(self.shell, a, b)
        for i, bv in enumerate(self.leaves):
            if bv is None or i >= len(leaf_x):
                continue
            inv = xf(leaf_x[i]).inverted()
            worst = max(worst, depth_in(bv, inv @ a, inv @ b))
        return worst


# The carjacker's joints that the game's grip IK leaves alone (trunk, head, legs): the fit's points.
STILL = [0, 1, 2, 3, 4, 5, 14, 15, 16, 18, 19, 20]


def fit_player(st, base, key, hh_rig):
    """The transform from the authored (base) carjacker to the game's, over the pull: (R, t, s) with
    game = R @ (s * P @ authored) + t, least squares (Kabsch) on STILL joints."""
    A, G = [], []
    for row in st["frames"]:
        if row["who"] != "player" or row["phase"] != "pull" or not row["note"].startswith("pull"):
            continue
        s = row["hip_height"] / hh_rig
        a = sample(base[key]["player"], float(row["t"])) @ P.T * s
        for i in STILL:
            A.append(a[i])
            G.append(row["joints"][i])
    if len(A) < 6:
        return None
    A, G = np.array(A), np.array(G)
    ca, cg = A.mean(0), G.mean(0)
    H = (A - ca).T @ (G - cg)
    U, _, Vt = np.linalg.svd(H)
    dd = np.sign(np.linalg.det(Vt.T @ U.T))
    R = Vt.T @ np.diag([1, 1, dd]) @ U.T
    t = cg - R @ ca
    res = np.sqrt((((A @ R.T + t) - G) ** 2).sum(1)).mean()
    return R, t, res


def predict(st, base, new, hh_rig, vid=""):
    """Per frame [(who, joints (22 Vector) in the model frame, row)], the clip changed from `base` to `new`.
    None for `base`/`new` replays the game's own joints."""
    st["pair"], st["side"] = steal_pair(st)
    key = pair_key(st["pair"]) if st["pair"] else None
    out = []
    near = 1 if st["side"] >= 0 else 0
    driver_by_t = {}
    game_driver = {}
    fit = fit_player(st, base, key, hh_rig) if (base is not None and key in (base or {})) else None
    st["fit_residual"] = fit[2] if fit else -1.0
    ahead = Vector((0, 0, 0))
    for row in st["frames"]:
        if row["who"] == "driver":
            ahead = -(xf(row["fig"]).to_3x3() @ Vector((0, 0, 1))).normalized() * SHIFT_BY.get(vid, SHIFT[0])
            break
    # (13 Dec 2026: the dump writes each step's player row before its driver row, so the driver's frames
    # are worked out first; walked in the file's order the carjacker's grip never saw the moved driver)
    rows = st["frames"]
    done = {}
    for idx in sorted(range(len(rows)), key=lambda i: 0 if rows[i]["who"] == "driver" else 1):
        row = rows[idx]
        J = [Vector(p) for p in row["joints"]]
        G = list(J)
        who = row["who"]
        t = float(row["t"])
        if who == "driver":
            game_driver[round(t, 3)] = G
        in_clip = key is not None and base is not None and key in base and (
            (who == "driver" and row["phase"] in ("pull", "down")) or (who == "player" and row["phase"] == "pull" and row["note"].startswith("pull")))
        if in_clip:
            s = row["hip_height"] / hh_rig
            R = xf(row["fig"]).to_3x3()
            if who == "player" and fit is not None:
                R = Matrix(fit[0].tolist())
            dA = sample(base[key][who], t)
            dB = sample(new[key][who], t)
            delta = (dB - dA) @ P.T * s
            J = [J[i] + R @ Vector(delta[i]) for i in range(len(J))]
            if who == "player":
                J = [p + ahead for p in J]
            if who == "driver":
                driver_by_t[round(t, 3)] = J
            elif "grip_targets" in row and row.get("fig_grip", 0.0) > 0.001:
                # The game's own grip on the game's frames is the answer for the base clip: add only
                # what the grip changes between the base and the new clip (exact for no change).
                dj = driver_by_t.get(round(t, 3))
                ja = regrip(shift_back(J, G), row, game_driver.get(round(t, 3)), near, R, s, sample(base[key]["ppalm"], t), fit, GAME_POLE, UPPER_K[0])
                jb = regrip(J, row, dj, near, R, s, sample(new[key]["ppalm"], t), fit, POLE[0], UPPER_K[1])
                for i in (8, 9, 12, 13):
                    J[i] = G[i] + (jb[i] - ja[i])
        elif who == "driver":
            driver_by_t[round(t, 3)] = J
        done[idx] = (who, J, row)
    out = [done[i] for i in range(len(rows))]
    return out


def shift_back(J, G):
    """The game's joints (the base clip's place)."""
    return list(G)


def regrip(J, row, dj, near, R, s, clip_palms_auth, fit, pole_v=GAME_POLE, upper_k=0.4):
    """`CombatFigure.apply_grip` on the moved carjacker: each palm to its target (the driver's collar or
    near upper arm, whichever the clip's palm is nearer), elbow towards out 0.7, down 0.6, back 0.2."""
    w = min(1.0, max(0.0, row["fig_grip"]))
    if dj is not None:
        collar = dj[IDX["Neck"]].lerp(dj[IDX["LeftShoulder" if near == 0 else "RightShoulder"]], 0.5)
        arm, fore = (IDX["LeftArm"], IDX["LeftForeArm"]) if near == 0 else (IDX["RightArm"], IDX["RightForeArm"])
        upper = dj[arm].lerp(dj[fore], upper_k)
    else:
        collar, upper = (Vector(p) if p else None for p in row["grip_targets"])
    if fit is not None:
        clip_palms = [Vector((fit[0] @ (clip_palms_auth[i] @ P.T * s)) + fit[1]) for i in range(2)]
    else:
        clip_palms = [Vector(p) for p in row["palms"]]
    targets = [collar, upper]
    if (clip_palms[0] - collar).length + (clip_palms[1] - upper).length > (clip_palms[0] - upper).length + (clip_palms[1] - collar).length:
        targets = [upper, collar]
    J = list(J)
    for side in range(2):
        sh, el, wr = (7, 8, 9) if side == 0 else (11, 12, 13)
        target = targets[side]
        if target is None:
            continue
        aim = clip_palms[side].lerp(target, w)
        shoulder = J[sh]
        fingers = aim - shoulder
        if fingers.length < 0.05:
            continue
        off = (Vector(row["palms"][side]) - Vector(row["joints"][wr])).length
        out = 1.0 if side == 1 else -1.0
        pole = shoulder + xf(row["fig"]).to_3x3() @ Vector((out * pole_v[0], -pole_v[1], pole_v[2]))
        mid, end = two_bone(shoulder, J[el], J[wr], aim - fingers.normalized() * off, pole)
        J[el], J[wr] = mid, end
    return J


def judge(steal, frames):
    """The matrix's count for one steal: {who: {frames, deepest, what, tally, worst_t}} and the elbow."""
    res = {w: {"frames": 0, "deep": 0.0, "what": "", "tally": {}, "worst": None, "later": []} for w in ("driver", "player")}
    elbow = -1.0
    for who, J, row in frames:
        r = res[who]
        rest = set(int(x) for x in row["resting"])
        hit, held = False, []
        for i, (a, b) in enumerate(LIMBS):
            if row["seated"] and i in rest:
                continue
            d = steal.depth(J[a], J[b], row["leaf_x"])
            if d > THROUGH and row["wait"]:
                held.append((i, d))
            elif d > THROUGH:
                hit = True
                r["tally"][LIMB_NAMES[i]] = r["tally"].get(LIMB_NAMES[i], 0) + 1
                tr = r.setdefault("times", {}).setdefault(LIMB_NAMES[i], [9.0, -9.0, 0.0])
                tr[0], tr[1], tr[2] = min(tr[0], row["t"]), max(tr[1], row["t"]), max(tr[2], d)
                if d > r["deep"]:
                    r["deep"], r["what"], r["worst"] = d, "%s %s" % (LIMB_NAMES[i], row["note"]), (row["t"], J)
        if hit:
            r["frames"] += 1
            # (frames by the step's kind: "clip", "pull", "climb", "sitting", ...: only the pull clip's
            # own frames change with the clip)
            ph = row["note"].split(" ")[0] if row["note"] else "?"
            r.setdefault("phases", {})[ph] = r.setdefault("phases", {}).get(ph, 0) + 1
        if held:
            r["later"].append(held)
        if who == "player" and row["phase"] == "pull" and row["grip"] >= GRIPPED:
            inv = xf(row["fig"]).inverted().to_3x3()
            for sh, el in ((7, 8), (11, 12)):
                elbow = max(elbow, (inv @ (J[el] - J[sh])).y)
    return res, elbow


def settle_count(res, seated_rest):
    """`Watch.settle`: frames held while sitting down count where a bone is not through at rest seated."""
    r = res["player"]
    for held in r["later"]:
        if any(i not in seated_rest for i, _ in held):
            r["frames"] += 1


def replay(dump_dir, base, new, hh_rig, names=None):
    """{vehicle: report} over every dump in the folder (first steal: f8/f9; the second: f11)."""
    rows = {}
    for fn in sorted(os.listdir(dump_dir)):
        if not (fn.startswith("dump_") and fn.endswith(".json")):
            continue
        vid = fn[5:-5]
        if names and vid not in names:
            continue
        with open(os.path.join(dump_dir, fn), encoding="utf8") as f:
            steals = json.load(f)
        with open(os.path.join(dump_dir, "row_%s.json" % vid), encoding="utf8") as f:
            game = json.load(f)
        rep = []
        for st in steals:
            s = Steal(st)
            frames = predict(st, base, new, hh_rig, vid)
            res, elbow = judge(s, frames)
            # (seated at the end: the game's own last player frame's resting set, as `_note_rest` takes it)
            last = [r for w, _, r in frames if w == "player"]
            seated_rest = set()
            if last:
                J = [Vector(p) for p in last[-1]["joints"]]
                seated_rest = {i for i, (a, b) in enumerate(LIMBS) if s.depth(J[a], J[b], last[-1]["leaf_x"]) > 0.0}
            settle_count(res, seated_rest)
            rep.append({"steal": st, "res": res, "elbow": elbow, "key": s.key, "frames": frames})
        rows[vid] = {"steals": rep, "game": game}
    return rows


def frames_of(text):
    try:
        return int(text.split(" frames")[0].split()[-1])
    except (ValueError, IndexError):
        return -1
