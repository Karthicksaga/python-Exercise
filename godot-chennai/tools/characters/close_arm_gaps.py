"""Closes the gap between a sleeve and the bare arm below it (decision G-1965).

The cast's meshes have the skin under the clothes removed. On many of them too much was removed: a
short sleeve ends a third of the way up the upper arm while the arm's skin starts at the elbow, so
nothing at all is drawn in between and the forearm floats. This carries the skin's open edge up the
limb until it is well inside the sleeve. It changes nothing on a limb that already reaches.

    python tools/characters/close_arm_gaps.py            # report
    python tools/characters/close_arm_gaps.py --write    # rewrite the GLBs (then import)

Running it again changes nothing. Needs numpy only.
"""
import glob
import json
import os
import struct
import sys
from collections import defaultdict

import numpy as np

CT = {5120: np.int8, 5121: np.uint8, 5122: np.int16, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
NC = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}
# Along the limb: 0 the wrist, 1 the elbow, 2 the shoulder.
NEED = 0.12  # the skin must reach this far past the sleeve's opening
REACH = 0.32  # and is carried this far past it when it does not
RINGS = 3


class Glb:
    def __init__(self, path):
        b = open(path, "rb").read()
        n = struct.unpack("<I", b[12:16])[0]
        self.j = json.loads(b[20:20 + n])
        self.bin = b[20 + n + 8:]
        self.new = {}

    def read(self, i):
        if i in self.new:
            return self.new[i]
        a = self.j["accessors"][i]
        v = self.j["bufferViews"][a["bufferView"]]
        dt, c = np.dtype(CT[a["componentType"]]), NC[a["type"]]
        o = v.get("byteOffset", 0) + a.get("byteOffset", 0)
        st = v.get("byteStride", c * dt.itemsize)
        raw = np.frombuffer(self.bin, np.uint8)
        idx = o + np.arange(a["count"])[:, None] * st + np.arange(c * dt.itemsize)
        return raw[idx].copy().view(dt).reshape(a["count"], c)

    def save(self, path):
        """Every accessor and picture written tightly into a fresh buffer."""
        j, out, views = self.j, bytearray(), []

        def put(data, target=None):
            while len(out) % 4:
                out.append(0)
            v = {"buffer": 0, "byteOffset": len(out), "byteLength": len(data)}
            if target:
                v["target"] = target
            out.extend(data)
            views.append(v)
            return len(views) - 1

        idx = set()
        vert = set()
        for m in j["meshes"]:
            for p in m["primitives"]:
                idx.add(p["indices"])
                vert |= set(p["attributes"].values())
        arrays = [self.read(i) for i in range(len(j["accessors"]))]
        for i, a in enumerate(j["accessors"]):
            d = arrays[i]
            a["count"] = len(d)
            a.pop("byteOffset", None)
            if i in self.new and "min" in a:
                a["min"], a["max"] = d.min(0).tolist(), d.max(0).tolist()
            old = j["bufferViews"][a["bufferView"]]
            size = d.dtype.itemsize * d.shape[1]
            if i in vert and size % 4:
                pad = np.zeros((len(d), 4 - size % 4), np.uint8)
                a["bufferView"] = put(np.hstack([d.view(np.uint8).reshape(len(d), -1), pad]).tobytes(), 34962)
                views[-1]["byteStride"] = size + 4 - size % 4
            else:
                a["bufferView"] = put(d.tobytes(), 34963 if i in idx else (34962 if i in vert else None))
        for im in j.get("images", []):
            if "bufferView" in im:
                v = self.j["bufferViews"][im["bufferView"]]
                o = v.get("byteOffset", 0)
                im["bufferView"] = put(self.bin[o:o + v["byteLength"]])
        while len(out) % 4:
            out.append(0)
        j["bufferViews"] = views
        j["buffers"] = [{"byteLength": len(out)}]
        js = json.dumps(j, separators=(",", ":")).encode()
        js += b" " * (-len(js) % 4)
        with open(path, "wb") as f:
            f.write(struct.pack("<III", 0x46546C67, 2, 28 + len(js) + len(out)))
            f.write(struct.pack("<II", len(js), 0x4E4F534A) + js)
            f.write(struct.pack("<II", len(out), 0x004E4942) + bytes(out))


def open_loops(P, I):
    """The open edges as rings: [[(vertex, vertex) in the triangle's order]]."""
    _, w = np.unique(np.round(P, 5), axis=0, return_inverse=True)
    w = w.ravel()
    seen = {}
    for t in I:
        a = w[t]
        if len(set(a.tolist())) < 3:
            continue
        for k in range(3):
            seen[(a[k], a[(k + 1) % 3])] = (t[k], t[(k + 1) % 3])
    edges = [e for e in seen if (e[1], e[0]) not in seen]
    adj = defaultdict(set)
    for x, y in edges:
        adj[x].add(y)
        adj[y].add(x)
    done, rings = set(), []
    for s in adj:
        if s in done:
            continue
        stack, comp = [s], set()
        while stack:
            q = stack.pop()
            if q not in comp:
                comp.add(q)
                stack += adj[q]
        done |= comp
        rings.append([seen[e] for e in edges if e[0] in comp])
    return rings


def work(path, write):
    g = Glb(path)
    changed = []
    for nd in g.j["nodes"]:
        if "mesh" not in nd or "skin" not in nd:
            continue
        sk = g.j["skins"][nd["skin"]]
        names = [g.j["nodes"][k]["name"].replace("mixamorig:", "").replace("mixamorig_", "") for k in sk["joints"]]
        ibm = g.read(sk["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1)
        at = {n: np.linalg.inv(m)[:3, 3] for n, m in zip(names, ibm)}
        for side in ("Left", "Right"):
            if side + "ForeArm" not in names:
                continue
            sh, el, wr = at[side + "Arm"], at[side + "ForeArm"], at[side + "Hand"]

            def along(p):
                u = (p - el) @ (wr - el) / ((wr - el) @ (wr - el))
                v = (p - el) @ (sh - el) / ((sh - el) @ (sh - el))
                return 1 - u if u > v else 1 + v

            def point(s):
                return wr + (el - wr) * s if s < 1 else el + (sh - el) * (s - 1)

            skin, sleeve = [], []
            for p in g.j["meshes"][nd["mesh"]]["primitives"]:
                A = p["attributes"]
                P, J = g.read(A["POSITION"]), g.read(A["JOINTS_0"])
                W = g.read(A["WEIGHTS_0"]).astype(float)
                W /= np.maximum(W.sum(1, keepdims=True), 1e-9)
                for ring in open_loops(P, g.read(p["indices"]).ravel().astype(int).reshape(-1, 3)):
                    vs = sorted({v for e in ring for v in e})
                    if len(ring) < 5:
                        continue
                    on = sum(float(W[v][k]) for v in vs for k in range(4)
                             if names[J[v][k]] in (side + "Arm", side + "ForeArm", side + "Hand")) / len(vs)
                    c = P[vs].mean(0)
                    s = along(c)
                    if on < 0.8 or np.linalg.norm(P[vs] - c, axis=1).mean() > 0.09:
                        continue
                    kind = skin if g.j["materials"][p["material"]]["name"].lower().startswith("skin") else sleeve
                    kind.append((s, p, ring))
            if not skin or not sleeve:
                continue
            s0, prim, ring = max(skin, key=lambda x: x[0])
            # The sleeve's opening is its lowest ring.
            cuff = min(x[0] for x in sleeve)
            if s0 >= cuff + NEED or cuff - s0 > 0.8:
                continue
            end = min(1.9, cuff + REACH)
            A = prim["attributes"]
            arr = {k: g.read(i) for k, i in A.items()}
            I = g.read(prim["indices"])
            base = len(arr["POSITION"])
            vs = sorted({v for e in ring for v in e})
            slot = {v: k for k, v in enumerate(vs)}
            P = arr["POSITION"]
            own = np.array([along(P[v]) for v in vs])
            off = np.array([P[v] - point(s) for v, s in zip(vs, own)])
            extra = {k: [] for k in A}
            tris = []
            prev = np.array(vs)
            for r in range(1, RINGS + 1):
                f = r / RINGS
                ss = own + (end - own) * f
                extra["POSITION"].append(np.array([point(s) for s in ss]) + off * ((1 + 0.06 * f) if s0 > 0.9 else 0.88))
                joints, weights = arr["JOINTS_0"][vs].copy(), np.zeros((len(vs), 4))
                lo, hi = names.index(side + "ForeArm"), names.index(side + "Arm")
                for k, s in enumerate(ss):
                    w = min(1.0, max(0.0, 0.5 + (s - 1) / 0.5))
                    joints[k] = [hi, lo, 0, 0]
                    weights[k, 0], weights[k, 1] = w, 1 - w
                extra["JOINTS_0"].append(joints)
                wd = arr["WEIGHTS_0"].dtype
                extra["WEIGHTS_0"].append(weights if wd.kind == "f" else np.round(weights * np.iinfo(wd).max))
                for k in A:
                    if k not in ("POSITION", "JOINTS_0", "WEIGHTS_0"):
                        extra[k].append(arr[k][vs])
                now = base + (r - 1) * len(vs) + np.arange(len(vs))
                for a, b in ring:
                    ka, kb = slot[a], slot[b]
                    tris += [[prev[kb], prev[ka], now[ka]], [prev[kb], now[ka], now[kb]]]
                prev = now
            for k, i in A.items():
                g.new[i] = np.vstack([arr[k]] + [e.astype(arr[k].dtype) for e in extra[k]])
            g.new[prim["indices"]] = np.vstack([I, np.array(tris).reshape(-1, 1).astype(I.dtype)])
            changed.append("%s %s %.2f -> %.2f (sleeve %.2f)" % (nd["name"], side, s0, end, cuff))
    if changed:
        print(os.path.basename(path), "; ".join(changed))
        if write:
            g.save(path)
    return bool(changed)


if __name__ == "__main__":
    here = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
    files = [a for a in sys.argv[1:] if not a.startswith("--")] or sorted(glob.glob(os.path.join(here, "assets", "people", "*.glb")))
    n = sum(work(f, "--write" in sys.argv) for f in files)
    print("%d of %d %s" % (n, len(files), "rewritten" if "--write" in sys.argv else "have a gap"))
