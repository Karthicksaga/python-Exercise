#!/usr/bin/env python3
"""Opens the doorway behind a car's working doors.

The cars' door leaves swung away from a body that was still closed: its own side panel stood some
centimetres behind the leaf, so an open door showed a wall and everyone got in, out and was dragged out
through it. This takes the panel out of the body inside the leaf's outline (the sill, the pillars and the
cabin stay). Run once per model; the original is kept in `--src`.

    python3 tools/models/clear_doorways.py [--src DIR] hatchback sedan ...
"""
import json
import os
import shutil
import sys

import numpy as np

import cut_doors as cd

MODELS = ["hatchback", "sedan", "taxi", "saloon", "suv", "coupe", "ambulance"]
BEHIND = 0.17   # what stands this close behind the leaf's skin is the panel, metres
INSET = 0.035   # the sill and the pillars keep this much inside the leaf's outline


def hull(points):
    pts = sorted(set((round(float(a), 3), round(float(b), 3)) for a, b in points))
    def half(seq):
        out = []
        for p in seq:
            while len(out) > 1 and (out[-1][0] - out[-2][0]) * (p[1] - out[-2][1]) - (out[-1][1] - out[-2][1]) * (p[0] - out[-2][0]) <= 0:
                out.pop()
            out.append(p)
        return out[:-1]
    return half(pts) + half(pts[::-1])


def rows(g, prim):
    a = prim["attributes"]
    pos = g.accessor(a["POSITION"]).astype(float)
    nor = g.accessor(a["NORMAL"]).astype(float)
    uv = g.accessor(a["TEXCOORD_0"]).astype(float) if "TEXCOORD_0" in a else np.zeros((len(pos), 2))
    idx = g.accessor(prim["indices"]).reshape(-1).astype(int) if "indices" in prim else np.arange(len(pos))
    return np.hstack([pos, nor, uv])[idx].reshape(-1, 3, 8)


def clear(model, src):
    path = os.path.join(cd.VEHICLES, model + ".glb")
    saved = os.path.join(src, model + ".glb")
    if not os.path.exists(saved):
        os.makedirs(src, exist_ok=True)
        shutil.copy2(path, saved)
        shutil.copy2(os.path.join(cd.VEHICLES, model + ".json"), os.path.join(src, model + ".json"))
    g = cd.Glb(saved)
    with open(os.path.join(src, model + ".json"), encoding="utf-8") as f:
        raw = f.read()
    manifest = json.loads(raw)
    nodes = g.j["nodes"]
    place = {}

    def walk(i, at):
        n = nodes[i]
        assert not any(k in n for k in ("matrix", "rotation", "scale")) or n.get("name", "").startswith(("wheel", "steer")), "%s: %s is turned" % (model, n.get("name"))
        place[i] = at + np.array(n.get("translation", [0, 0, 0]), float)
        for c in n.get("children", []):
            walk(c, place[i])

    for r in g.j["scenes"][g.j.get("scene", 0)]["nodes"]:
        walk(r, np.zeros(3))
    front = []
    for d in manifest["doors"]:
        if abs(d["hinge"][2]) < 0.8 * manifest["size_m"]["length"] / 2 if "size_m" in manifest else True:
            front.append(next(i for i, n in enumerate(nodes) if n.get("name") == d["node"]))
    moving = set()

    def mark(i):
        moving.add(i)
        for c in nodes[i].get("children", []):
            mark(c)

    for d in manifest["doors"]:
        mark(next(i for i, n in enumerate(nodes) if n.get("name") == d["node"]))
    bodies = []
    for i, n in enumerate(nodes):
        if "mesh" in n and i in place and i not in moving and not n.get("name", "").startswith(("wheel", "steer")):
            bodies.append([i, [(p["material"], rows(g, p)) for p in g.j["meshes"][n["mesh"]]["primitives"]]])
    gone = 0.0
    for leaf in front:
        tris = np.concatenate([rows(g, p) for p in g.j["meshes"][nodes[leaf]["mesh"]]["primitives"]])
        tris = tris.copy()
        tris[:, :, :3] += place[leaf]
        side = 1.0 if tris[:, :, 0].mean() > 0 else -1.0
        outline = hull([(v[2], v[1]) for t in tris for v in t])
        c = np.mean(outline, 0)
        inner = cd.planes(outline)
        inner = [(a, b, k - INSET) for a, b, k in inner]
        skin = cd.outer_skin(list(tris), outline, side)
        for body in bodies:
            off = place[body[0]]
            kept = []
            for mat, ts in body[1]:
                stay = []
                for t in ts:
                    w = t.copy()
                    w[:, :3] += off
                    mid = w[:, :3].mean(0)
                    if (w[:, 0] * side).max() < 0.2 or skin(mid[2], mid[1]) - mid[0] * side > BEHIND:
                        stay.append(t)
                        continue
                    inside, outside = list(w), []
                    for a, b, k in inner:
                        o = cd.clip(inside, a, b, k, -1.0)
                        if len(o) >= 3:
                            outside.append(o)
                        inside = cd.clip(inside, a, b, k, 1.0)
                        if len(inside) < 3:
                            break
                    if len(inside) < 3:
                        stay.append(t)
                        continue
                    for f in cd.fan(inside):
                        gone += np.linalg.norm(np.cross(f[1][:3] - f[0][:3], f[2][:3] - f[0][:3])) * 0.5
                    for o in outside:
                        for f in cd.fan(o):
                            f = np.array(f)
                            f[:, :3] -= off
                            stay.append(f)
                kept.append((mat, np.array(stay).reshape(-1, 3, 8)))
            body[1] = kept
    cd.write(g, path, [tuple(b) for b in bodies], {}, {})
    near = cd.Glb(path)
    count = sum(near.j["accessors"][p["indices"]]["count"] // 3 for n in near.j["nodes"] if "mesh" in n for p in near.j["meshes"][n["mesh"]]["primitives"])
    was = manifest["lods"][0]["triangles"]
    manifest["lods"][0]["triangles"] = count
    with open(os.path.join(cd.VEHICLES, model + ".json"), "w", encoding="utf-8", newline="\n") as f:
        f.write(json.dumps(manifest, ensure_ascii=False, indent=2 if "\n  " in raw else None) + ("\n" if raw.endswith("\n") else ""))
    print("%s: %.2f m2 of panel gone, %d triangles (was %d)" % (model, gone, count, was))


if __name__ == "__main__":
    args = sys.argv[1:]
    where = "D:/tmp-build/vehicle_glb_uncut"
    if "--src" in args:
        k = args.index("--src")
        where = args[k + 1]
        del args[k:k + 2]
    for name in args or MODELS:
        clear(name, where)
