"""Measures a person's clothes on poses recorded from the game, outside Godot, to tune cloth weights fast
(`cloth_weights.py`). The poses come from `tests/tools/cloth_fit.gd -- --dump=poses.json` (the skinning matrices of
the near mesh at every moment `ClothFit` looks at); the measures are those of `tests/support/cloth_fit.gd`: points
of skin or inner cloth more than 1 cm out of the cloth that covers them at rest, cloth edges stretched past 1.5
times (and 4 mm), torn seams.

    python tools/characters/cloth_tune.py poses.json --ids=homemaker [--glb=other.glb]

Prints per action the worst moment. Numbers come close to the game's checker, not exactly (no posed holes).
"""
import json
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from close_arm_gaps import Glb  # noqa: E402
from fix_clothes import HERE  # noqa: E402

OUT, STRETCH, TEAR, NEAR, INNER, BIG, ACROSS = 0.01, 1.5, 0.004, 0.1, 0.03, 150, 0.7


def closest(p, a, b, c):
    """Closest points on triangles abc to points p (all (n, 3)), Ericson 5.1.5, vectorised."""
    ab, ac, ap = b - a, c - a, p - a
    d1, d2 = (ab * ap).sum(1), (ac * ap).sum(1)
    bp = p - b
    d3, d4 = (ab * bp).sum(1), (ac * bp).sum(1)
    cp = p - c
    d5, d6 = (ab * cp).sum(1), (ac * cp).sum(1)
    va, vb, vc = d3 * d6 - d5 * d4, d5 * d2 - d1 * d6, d1 * d4 - d3 * d2
    den = np.where(np.abs(va + vb + vc) < 1e-20, 1e-20, va + vb + vc)
    out = a + ab * (vb / den)[:, None] + ac * (vc / den)[:, None]
    with np.errstate(divide="ignore", invalid="ignore"):
        e_bc = b + (c - b) * np.nan_to_num((d4 - d3) / ((d4 - d3) + (d5 - d6)))[:, None]
        e_ac = a + ac * np.nan_to_num(d2 / (d2 - d6))[:, None]
        e_ab = a + ab * np.nan_to_num(d1 / (d1 - d3))[:, None]
    m = (va <= 0) & (d4 - d3 >= 0) & (d5 - d6 >= 0)
    out[m] = e_bc[m]
    m = (vb <= 0) & (d2 >= 0) & (d6 <= 0)
    out[m] = e_ac[m]
    m = (d6 >= 0) & (d5 <= d6)
    out[m] = c[m]
    m = (vc <= 0) & (d1 >= 0) & (d3 <= 0)
    out[m] = e_ab[m]
    m = (d3 >= 0) & (d4 <= d3)
    out[m] = b[m]
    m = (d1 <= 0) & (d2 <= 0)
    out[m] = a[m]
    return out


class Person:
    def __init__(self, path):
        g = Glb(path)
        nd = [n for n in g.j["nodes"] if n.get("name") == "Body" and "skin" in n][0]
        sk = g.j["skins"][nd["skin"]]
        self.joint_names = [g.j["nodes"][k]["name"] for k in sk["joints"]]
        P, N, J, W, skin, tris = [], [], [], [], [], []
        base = 0
        for p in g.j["meshes"][nd["mesh"]]["primitives"]:
            A = p["attributes"]
            pos = g.read(A["POSITION"]).astype(float)
            P.append(pos)
            N.append(g.read(A["NORMAL"]).astype(float))
            J.append(g.read(A["JOINTS_0"]).astype(int))
            w = g.read(A["WEIGHTS_0"]).astype(float)
            W.append(w / np.maximum(w.sum(1, keepdims=True), 1e-9))
            bare = g.j["materials"][p["material"]]["name"] == "Skin"
            skin.append(np.full(len(pos), bare))
            I = g.read(p["indices"]).ravel().astype(int).reshape(-1, 3) + base
            if not bare:
                tris.append(I)
            base += len(pos)
        self.P, self.N, self.J, self.W = np.vstack(P), np.vstack(N), np.vstack(J), np.vstack(W)
        self.skin = np.concatenate(skin)
        self.tris = np.vstack(tris) if tris else np.zeros((0, 3), int)
        # Welds: skin and cloth apart.
        key = np.hstack([np.round(self.P * 10000).astype(np.int64), self.skin[:, None].astype(np.int64)])
        _, self.weld = np.unique(key, axis=0, return_inverse=True)
        self.weld = self.weld.ravel()
        nw = self.weld.max() + 1
        first = np.full(nw, -1)
        first[self.weld[::-1]] = np.arange(len(self.P))[::-1]
        self.first = first
        # Pieces through the cloth triangles.
        par = np.arange(nw)

        def top(x):
            while par[x] != x:
                par[x] = par[par[x]]
                x = par[x]
            return x
        for t in self.weld[self.tris]:
            a = top(t[0])
            for q in t[1:]:
                b = top(q)
                if a != b:
                    par[b] = a
        roots = np.array([top(x) for x in range(nw)])
        self.piece = np.where(self.skin, -1, roots[self.weld])
        cloth_w = np.unique(self.weld[self.tris.ravel()]) if len(self.tris) else np.zeros(0, int)
        sizes = np.bincount(roots[cloth_w], minlength=nw)
        self.piece_size = sizes
        e = np.sort(np.vstack([self.tris[:, [0, 1]], self.tris[:, [1, 2]], self.tris[:, [2, 0]]]), 1)
        ew = np.unique(np.sort(self.weld[e], 1), axis=0)
        ew = ew[ew[:, 0] != ew[:, 1]]
        self.edges = np.stack([first[ew[:, 0]], first[ew[:, 1]]], 1)
        self.edge_rest = np.linalg.norm(self.P[self.edges[:, 0]] - self.P[self.edges[:, 1]], axis=1)
        # Seams: pairs of points at one place.
        order = np.argsort(self.weld, kind="stable")
        same = self.weld[order[1:]] == self.weld[order[:-1]]
        self.dups = np.stack([order[:-1][same], order[1:][same]], 1)
        # Triangles at each cloth point (welded).
        self.cloth_points = np.unique(self.tris.ravel())
        self.tri_of = [[] for _ in range(nw)]
        for k, t in enumerate(self.tris):
            for v in t:
                self.tri_of[self.weld[v]].append(k)
        self.covered, self.bound = self._covers()

    def _against(self, X, Nn, pts, tri_ids):
        t = self.tris[tri_ids]
        on = closest(X[pts], X[t[:, 0]], X[t[:, 1]], X[t[:, 2]])
        n = Nn[t[:, 0]] + Nn[t[:, 1]] + Nn[t[:, 2]]
        n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
        d = ((X[pts] - on) * n).sum(1)
        return d, np.linalg.norm(X[pts] - on, axis=1)

    def nearest(self, X, Nn, pts, reach):
        """Per point: (d, dist, tri) against the nearest other-piece cloth, or nan when none within `reach`."""
        cw = self.first[np.unique(self.weld[self.cloth_points])]
        C = X[cw]
        out_d, out_r, out_t = np.full(len(pts), np.nan), np.full(len(pts), np.nan), np.full(len(pts), -1)
        for s in range(0, len(pts), 256):
            q = pts[s:s + 256]
            D2 = ((X[q][:, None, :] - C[None, :, :]) ** 2).sum(2)
            own = self.piece[q][:, None] == self.piece[cw][None, :]
            D2[own] = np.inf
            k = np.argmin(D2, 1)
            for n, i in enumerate(q):
                if D2[n, k[n]] > reach * reach:
                    continue
                tids = self.tri_of[self.weld[cw[k[n]]]]
                d, r = self._against(X, Nn, np.full(len(tids), i), np.array(tids))
                b = int(np.argmin(r))
                out_d[s + n], out_r[s + n], out_t[s + n] = d[b], r[b], tids[b]
        return out_d, out_r, out_t

    def _covers(self):
        pts = np.arange(len(self.P))
        d, r, t = self.nearest(self.P, self.N, pts, 0.12)
        ok = (d < -0.001) & (r < NEAR) & (-d > ACROSS * r)
        tp = np.where(t >= 0, t, 0)
        big = self.piece_size[self.piece[self.tris[tp, 0]]] >= BIG
        ok &= self.skin | ((r <= INNER) & big)
        return pts[ok], t[ok]

    def pose(self, mats):
        M = mats.reshape(-1, 4, 3)
        X = np.zeros_like(self.P)
        Nn = np.zeros_like(self.N)
        for k in range(self.J.shape[1]):
            m = M[self.J[:, k]]
            X += self.W[:, k:k + 1] * (np.einsum("nij,ni->nj", m[:, :3, :], self.P) + m[:, 3, :])
            Nn += self.W[:, k:k + 1] * np.einsum("nij,ni->nj", m[:, :3, :], self.N)
        Nn /= np.maximum(np.linalg.norm(Nn, axis=1, keepdims=True), 1e-9)
        return X, Nn

    def faults(self, X, Nn):
        d, r, t = self.nearest(X, Nn, self.covered, 0.06)
        miss = np.isnan(d)
        if miss.any():
            d2, r2 = self._against(X, Nn, self.covered[miss], self.bound[miss])
            d[miss], r[miss] = d2, r2
        lim = np.where(miss, 0.5, ACROSS)
        out = (d > OUT) & (d > lim * r)
        now = np.linalg.norm(X[self.edges[:, 0]] - X[self.edges[:, 1]], axis=1)
        ok = self.edge_rest >= 0.002
        st = ok & (now > STRETCH * self.edge_rest) & (now - self.edge_rest > TEAR)
        gap = np.linalg.norm(X[self.dups[:, 0]] - X[self.dups[:, 1]], axis=1) if len(self.dups) else np.zeros(0)
        return {"out": int(out.sum()), "out_skin": int((out & self.skin[self.covered]).sum()), "deep": float(d[out].max()) if out.any() else 0.0,
                "stretch": int(st.sum()), "most": float((now[ok] / self.edge_rest[ok]).max()), "tear": int((gap > TEAR).sum()),
                "out_at": self.P[self.covered[out]], "stretch_at": (self.P[self.edges[st, 0]] + self.P[self.edges[st, 1]]) / 2}


def mapping(person, names):
    """glTF joint index -> recorded bind index (by bone name)."""
    plain = [n.split("mixamorig")[-1].lstrip("_:") for n in names]
    return np.array([plain.index(n.split("mixamorig")[-1].lstrip("_:")) for n in person.joint_names])


def measure(person, poses, pid, actions=None):
    names = poses["%s names" % pid]
    remap = mapping(person, names)
    rows = {}
    for key, frames in poses.items():
        if not key.startswith(pid + " ") or key.endswith(" names"):
            continue
        action = key.split(" ", 1)[1]
        if actions and action not in actions:
            continue
        worst = {"out": 0, "out_skin": 0, "deep": 0.0, "stretch": 0, "most": 0.0, "tear": 0}
        for f in frames:
            M = np.array(f, float).reshape(-1, 12)[remap]
            X, Nn = person.pose(M)
            m = person.faults(X, Nn)
            for k in worst:
                worst[k] = max(worst[k], m[k])
        rows[action] = worst
    return rows


def main():
    poses = json.load(open(sys.argv[1]))
    ids = [a[6:] for a in sys.argv if a.startswith("--ids=")][0].split(",")
    glb = [a[6:] for a in sys.argv if a.startswith("--glb=")]
    people = {e["id"]: e for e in json.load(open(os.path.join(HERE, "people.json"), encoding="utf8"))["people"]}
    for pid in ids:
        person = Person(glb[0] if glb else os.path.join(HERE, people[pid]["file"]))
        for action, w in measure(person, poses, pid).items():
            print("%s %s out %d (skin %d, %.1f cm) stretch %d (x%.2f) tear %d" % (pid, action, w["out"], w["out_skin"], w["deep"] * 100, w["stretch"], w["most"], w["tear"]))


if __name__ == "__main__":
    main()
