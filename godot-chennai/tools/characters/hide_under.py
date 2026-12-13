"""Takes away the skin and the leggings that cloth covers (11 Dec 2026: knees came out through trousers, calves
through the backs of sarees and veshtis, leggings through the fronts of kurtas at every stride). What nobody can
see cannot come through, and is less to draw.

    python tools/characters/hide_under.py [--write] [--ids=a,b]

Run after fix_clothes.py and fix_skirts.py. Writes assets/people/*.glb; each file once (extras.underHidden).
"""
import json
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from close_arm_gaps import Glb  # noqa: E402
from fix_clothes import HERE, pieces  # noqa: E402

MARK = "underHidden"


def surface(P, I):
    """Points all over the triangles, about 1.5 cm apart."""
    out = []
    for t in I:
        a, b, c = P[t]
        n = int(np.ceil(max(np.linalg.norm(b - a), np.linalg.norm(c - a), np.linalg.norm(c - b)) / 0.015))
        for i in range(n + 1):
            for k in range(n + 1 - i):
                out.append(a + (b - a) * i / n + (c - a) * k / n)
    return np.array(out)


def covered(v, axis, cloth, angles, drops, tight):
    """Cloth stands outside `v`, seen from the leg's middle line, at each of the angles and heights given."""
    for d in drops:
        y = v[1] - d
        s = cloth[np.abs(cloth[:, 1] - y) < 0.02]
        m = axis(v[1], v[0])
        if not len(s):
            return False
        a, r = np.arctan2(v[0] - m[0], v[2] - m[1]), np.hypot(v[0] - m[0], v[2] - m[1])
        sa, sr = np.arctan2(s[:, 0] - m[0], s[:, 2] - m[1]), np.hypot(s[:, 0] - m[0], s[:, 2] - m[1])
        for e in angles:
            off = np.abs((sa - a - e + np.pi) % (2 * np.pi) - np.pi)
            if not ((off < 0.35) & (sr > r - 0.03) & (sr < max(0.45, r + tight))).any():
                return False
    return True


def hide(g, nd):
    sk = g.j["skins"][nd["skin"]]
    names = [g.j["nodes"][k]["name"].split("mixamorig")[-1].lstrip("_:") for k in sk["joints"]]
    ibm = g.read(sk["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1)
    bone = {n: np.linalg.inv(m)[:3, 3] for n, m in zip(names, ibm)}
    chain = [bone["LeftUpLeg"], bone["LeftLeg"], bone["LeftFoot"]]
    ys = [b[1] for b in chain][::-1]
    xs, zs = [b[0] for b in chain][::-1], [b[2] for b in chain][::-1]

    def axis(y, x):
        return np.sign(x) * np.interp(y, ys, xs), np.interp(y, ys, zs)

    leg = np.array([n in ("LeftUpLeg", "LeftLeg", "RightUpLeg", "RightLeg") for n in names])
    top, hip = chain[0][1] - 0.02, chain[0][1]
    prims = []
    for p in g.j["meshes"][nd["mesh"]]["primitives"]:
        A = p["attributes"]
        I = g.read(p["indices"]).ravel().astype(int).reshape(-1, 3)
        J, W = g.read(A["JOINTS_0"]), g.read(A["WEIGHTS_0"]).astype(float)
        prims.append((p, g.read(A["POSITION"]), I, (leg[J] * W).sum(1) / W.sum(1), g.j["materials"][p["material"]]["name"]))
    done = []
    for p, P, I, on_leg, what in prims:
        if what == "Skin":
            cloth = np.concatenate([surface(q[1], q[2][(q[1][q[2]][:, :, 1] < hip + 0.1).all(1)]) for q in prims if q[4] == "Outfit"])
            gone = np.zeros(len(P), bool)
            for i in np.where((on_leg > 0.5) & (P[:, 1] < top) & (P[:, 1] > ys[0] + 0.03))[0]:
                gone[i] = covered(P[i], axis, cloth, (0.0,), (0.0, 0.05), 0.2)
        else:
            c = pieces(P, I)
            gone = np.zeros(len(P), bool)
            for k in np.unique(c):
                q = P[c == k]
                lo, hi = q.min(0), q.max(0)
                # (a kurta: a skirt that ends above the shin, with something worn under it)
                if len(q) < 30 or lo[0] > -0.12 or hi[0] < 0.12 or hi[1] > hip + 0.22 or lo[1] > hip - 0.1 or lo[1] < ys[0] + 0.1 or hi[2] - lo[2] < 0.2:
                    continue
                if not (np.abs(q[q[:, 1] < lo[1] + 0.05][:, 0]) < 0.06).any():
                    continue
                cloth = surface(P, I[c[I[:, 0]] == k])
                for i in np.where((c != k) & (on_leg > 0.3) & (P[:, 1] < hip + 0.06) & (P[:, 1] > lo[1] + 0.15))[0]:
                    gone[i] = gone[i] or covered(P[i], axis, cloth, (-0.6, 0.0, 0.6), (0.0, 0.05), 0.2)
        f = gone[I].all(1)
        if f.any():
            old = g.read(p["indices"])
            g.new[p["indices"]] = I[~f].reshape(-1, 1).astype(old.dtype)
            done.append("%s %s -%d of %d" % (nd["name"], what, f.sum(), len(I)))
    return done


def main():
    people = json.load(open(os.path.join(HERE, "people.json"), encoding="utf8"))
    people = people["people"] if isinstance(people, dict) else people
    ids = [a[6:].split(",") for a in sys.argv if a.startswith("--ids=")]
    for e in people:
        if ids and e["id"] not in ids[0]:
            continue
        path = os.path.join(HERE, os.path.basename(e["file"]))
        g = Glb(path)
        if g.j.get("extras", {}).get(MARK):
            continue
        done = []
        for nd in g.j["nodes"]:
            if "mesh" in nd and "skin" in nd:
                done += hide(g, nd)
        print(e["id"], "; ".join(done), flush=True)
        if done and "--write" in sys.argv:
            g.j.setdefault("extras", {})[MARK] = True
            g.save(path)


if __name__ == "__main__":
    main()
