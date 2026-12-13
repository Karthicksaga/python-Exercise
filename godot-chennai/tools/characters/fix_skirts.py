"""Skirts that hang on the body (11 Dec 2026, owner: "hands properly down", and the coordinator's look at the
sheets: the trailing shin came out through the back of every saree and veshti).

- MakeHuman's sarees, veshtis, kurtas and aprons stood up to 12 cm out beside the hips, so the hands had to be
  held out to clear them: each is drawn in sideways to lie on the body.
- Their cloth was skinned part to the hips, so it stayed behind as the leg in it moved: below the hips each half
  now goes with its own leg (the strip between the legs with both), whole down to the hem.

    python tools/characters/fix_skirts.py [--write] [--ids=a,b]

Writes assets/people/*.glb (near and far body); each file once (extras.skirtsMended).
"""
import json
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from close_arm_gaps import Glb  # noqa: E402
from fix_clothes import HERE, pieces  # noqa: E402

MARK = "skirtsMended"
# Half the distance from the one leg's cloth to the other's, metres.
BETWEEN = 0.09


def smooth(x):
    x = np.clip(x, 0, 1)
    return x * x * (3 - 2 * x)


def belt(g, nd, prims, bone, at, done):
    """What a belt holds stays under it: the shirt's edge came out below it, ragged, at every stride."""
    for p, P, I, c in prims:
        for k in np.unique(c):
            m = c == k
            b = P[m]
            lo, hi = b.min(0), b.max(0)
            if g.j["materials"][p["material"]]["name"] != "Outfit" or not 60 < len(b) < 150 or hi[1] - lo[1] > 0.05 or lo[0] > -0.12 or hi[0] < 0.12 or not bone["LeftUpLeg"][1] < lo[1] < bone["Spine1"][1] + 0.05:
                continue
            zc = float(np.median(b[:, 2]))
            a = np.arctan2(b[:, 0], b[:, 2] - zc)
            r = np.hypot(b[:, 0], b[:, 2] - zc)
            o = np.argsort(a)
            a3, r3 = np.concatenate([a[o] - 2 * np.pi, a[o], a[o] + 2 * np.pi]), np.tile(r[o], 3)
            n = 0
            for p2, P2, _, c2 in prims:
                A = p2["attributes"]
                if g.j["materials"][p2["material"]]["name"] != "Outfit":
                    continue
                J, W = g.read(A["JOINTS_0"]).copy(), g.read(A["WEIGHTS_0"]).copy()
                J = g.new.get(A["JOINTS_0"], J).copy()
                W = g.new.get(A["WEIGHTS_0"], W).copy()
                wide = {k2: np.ptp(P2[c2 == k2][:, 0]) for k2 in np.unique(c2)}
                low = {k2: P2[c2 == k2][:, 1].min() for k2 in np.unique(c2)}
                for i in range(len(P2)):
                    x, y, z = P2[i]
                    own = (p2 is p and c2[i] == k) or wide[c2[i]] < 0.1  # (the buckle)
                    # A shirt of its own piece ends behind the belt.
                    if not own and lo[1] - 0.1 < low[c2[i]] and y < lo[1] + 0.012 and abs(x) < 0.25 and y > lo[1] - 0.06:
                        P2[i, 1] = y = lo[1] + 0.012
                        n += 1
                    if not lo[1] - 0.06 < y < hi[1] + 0.03 or abs(x) > 0.25:
                        continue
                    if not own and lo[1] - 0.012 < y < hi[1] + 0.012:
                        aa, rr = np.arctan2(x, z - zc), np.hypot(x, z - zc)
                        most = np.interp(aa, a3, r3) - 0.007
                        if rr > most:
                            P2[i, 0] *= most / rr
                            P2[i, 2] = zc + (z - zc) * most / rr
                            n += 1
                    # And moves with the hips, as the belt does.
                    f = 1.0 if y > lo[1] - 0.01 else float(smooth((y - lo[1] + 0.06) / 0.05))
                    full = float(W[i].sum())
                    w = {}
                    for s in range(4):
                        w[int(J[i, s])] = w.get(int(J[i, s]), 0.0) + float(W[i, s]) / full * (1 - f)
                    w[at["Hips"]] = w.get(at["Hips"], 0.0) + f
                    w = sorted(w.items(), key=lambda e: -e[1])[:4]
                    for s in range(4):
                        J[i, s], v = w[s] if s < len(w) else (0, 0.0)
                        W[i, s] = v if W.dtype.kind == "f" else round(v * np.iinfo(W.dtype).max)
                g.new[A["JOINTS_0"]], g.new[A["WEIGHTS_0"]] = J, W
                g.new[A["POSITION"]] = P2.astype(np.float32)
            done.append("%s belt over %d points" % (nd["name"], n))
            return


def mend(g, nd):
    sk = g.j["skins"][nd["skin"]]
    names = [g.j["nodes"][k]["name"].split("mixamorig")[-1].lstrip("_:") for k in sk["joints"]]
    ibm = g.read(sk["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1)
    bone = {n: np.linalg.inv(m)[:3, 3] for n, m in zip(names, ibm)}
    at = {n: i for i, n in enumerate(names)}
    hip, knee, ankle = bone["LeftUpLeg"], bone["LeftLeg"], bone["LeftFoot"]
    man = hip[0] > 0.107
    done = []
    prims = []
    for p in g.j["meshes"][nd["mesh"]]["primitives"]:
        P = g.read(p["attributes"]["POSITION"]).copy()
        I = g.read(p["indices"]).ravel().astype(int).reshape(-1, 3)
        prims.append((p, P, I, pieces(P, I)))
    trunk, legs = [], []
    for p, P, I, c in prims:
        J, W = g.read(p["attributes"]["JOINTS_0"]), g.read(p["attributes"]["WEIGHTS_0"]).astype(float)
        body = np.array([names[j] in ("Hips", "Spine", "Spine1") for j in range(len(names))])
        # The trunk's points, skirts left out (they are what is being drawn in).
        on = (body[J] * W).sum(1) > 0.5 * W.sum(1)
        for k in np.unique(c):
            q = P[c == k]
            if q[:, 1].max() < bone["Spine1"][1] + 0.1:
                on &= c != k
        trunk.append((P, on))
        hips = np.array([names[j] in ("Hips", "Spine", "Spine1", "LeftUpLeg", "RightUpLeg", "LeftLeg", "RightLeg") for j in range(len(names))])
        near = (hips[J] * W).sum(1) > 0.5 * W.sum(1)
        for k in np.unique(c):
            q = P[c == k]
            # (skirts and aprons themselves)
            if np.ptp(q[:, 0]) > 0.3 and (np.abs(q[q[:, 1] < q[:, 1].min() + 0.05][:, 0]) < 0.06).any() and q[:, 1].max() < hip[1] + 0.22:
                near &= c != k
        legs.append((P, near))
    belt(g, nd, prims, bone, at, done)
    for p, P, I, c in prims:
        if g.j["materials"][p["material"]]["name"] != "Outfit":
            continue
        A = p["attributes"]
        J, W = g.new.get(A["JOINTS_0"], g.read(A["JOINTS_0"])).copy(), g.new.get(A["WEIGHTS_0"], g.read(A["WEIGHTS_0"])).copy()
        touched = False
        for k in np.unique(c):
            m = c == k
            q = P[m]
            lo, hi = q.min(0), q.max(0)
            if len(q) < 30 or lo[0] > -0.12 or hi[0] < 0.12 or hi[1] > hip[1] + 0.22 or lo[1] > hip[1] - 0.1:
                continue
            if not (np.abs(q[q[:, 1] < lo[1] + 0.05][:, 0]) < 0.06).any():
                continue  # trousers
            # Sideways in, to the body.
            want_hip, want_hem = hip[0] + (0.1 if man else 0.092), ankle[0] + 0.075
            long = lo[1] < knee[1] - 0.15
            widest, ends = 0.0, False
            # At its top as wide as what it meets there (kurtas and sarees stood out in a shelf).
            rim = [np.abs(v[(np.abs(v[:, 1] - hi[1]) < 0.04) & on][:, 0]) for v, on in trunk]
            rim = np.concatenate(rim)
            rim = float(rim.max()) + 0.008 if len(rim) else 9.0
            under = [v[on & (np.abs(v[:, 0]) < 0.28)] for v, on in legs]
            if hi[2] - lo[2] < 0.2:
                under = []  # an apron
            for i in np.where(m)[0]:
                y = P[i, 1]
                band = np.abs(q[np.abs(q[:, 1] - y) < 0.05][:, 0]).max()
                t = np.clip((hip[1] - y) / (hip[1] - ankle[1]), 0, 1)
                most = want_hip + (max(want_hem, want_hip) - want_hip) * t
                f = float(smooth((hi[1] - y) / 0.14))
                most = min(most, rim * (1 - f) + most * f)
                # Never inside what is worn under it.
                for v in under:
                    v = v[np.abs(v[:, 1] - y) < 0.03]
                    if len(v):
                        most = max(most, float(np.abs(v[:, 0]).max()) + 0.008)
                if band > most:
                    widest = max(widest, band - most)
                    P[i, 0] *= most / band
            # The blouse's and the pallu's ends, over it, do not stick out past it at the sides.
            for v, on in trunk:
                for i in np.where(on & (v[:, 1] < hi[1]) & (v[:, 1] > hi[1] - 0.2))[0]:
                    ring = P[m & (np.abs(P[:, 1] - v[i, 1]) < 0.04)]
                    if len(ring) and long and abs(v[i, 0]) > 0.1:
                        most = np.abs(ring[:, 0]).max() + 0.004
                        if abs(v[i, 0]) > most:
                            v[i, 0] = np.sign(v[i, 0]) * most
                            ends = True
            # Each half with its own leg.
            for i in np.where(m)[0]:
                x, y, _ = P[i]
                t = smooth((hip[1] + 0.03 - y) / 0.18)
                if t <= 0:
                    continue
                left = smooth((x + BETWEEN) / (2 * BETWEEN))
                shin = smooth((knee[1] + 0.08 - y) / 0.16) * 0.92
                w = [("Hips", 1 - t), ("LeftUpLeg", t * (1 - shin) * left), ("RightUpLeg", t * (1 - shin) * (1 - left)),
                     ("LeftLeg", t * shin * left), ("RightLeg", t * shin * (1 - left))]
                w = sorted(w, key=lambda e: -e[1])[:4]
                total = sum(e[1] for e in w)
                for s in range(W.shape[1]):
                    n, v = w[s] if s < len(w) else ("Hips", 0)
                    J[i, s] = at[n]
                    v = v / total
                    W[i, s] = v if W.dtype.kind == "f" else round(v * np.iinfo(W.dtype).max)
            touched = True
            done.append("%s %.0f cm in%s" % (nd["name"], widest * 100, ", long" if long else ""))
        if touched:
            g.new[A["POSITION"]] = P.astype(np.float32)
            g.new[A["JOINTS_0"]] = J
            g.new[A["WEIGHTS_0"]] = W
    return done


def main():
    people = json.load(open(os.path.join(HERE, "people.json"), encoding="utf8"))
    people = people["people"] if isinstance(people, dict) else people
    ids = [a[6:].split(",") for a in sys.argv if a.startswith("--ids=")]
    for e in people:
        if e["id"] in ("jogger", "cyclist"):
            continue  # shorts
        if ids and e["id"] not in ids[0]:
            continue
        path = os.path.join(HERE, os.path.basename(e["file"]))
        g = Glb(path)
        if g.j.get("extras", {}).get(MARK):
            continue
        done = []
        for nd in g.j["nodes"]:
            if "mesh" in nd and "skin" in nd:
                done += mend(g, nd)
        if done:
            print(e["id"], "; ".join(done))
            if "--write" in sys.argv:
                g.j.setdefault("extras", {})[MARK] = True
                g.save(path)


if __name__ == "__main__":
    main()
