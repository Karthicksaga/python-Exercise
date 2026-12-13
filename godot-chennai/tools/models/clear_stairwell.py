#!/usr/bin/env python3
"""Opens the stairwell of a bus's front door.

The buses' floor slab ran to the outside wall, over the entrance steps: everyone who climbed in, or was
dragged out, went through it. The dashboard ran across the doorway too. This takes the slab out over the
steps, and the dashboard out of the doorway. Run once per model; the original is
kept in `--src`.

    python3 tools/models/clear_stairwell.py [--src DIR] bus_city ...
"""
import json
import os
import shutil
import sys

import numpy as np

import clear_doorways as cw
import cut_doors as cd

MODELS = ["bus_city", "bus_intercity", "bus_mofussil", "bus_school"]
EDGE = -0.9      # the floor starts here, the steps are outside it, metres
INSET = 0.04     # inside the two door posts
BAND = (-0.12, 0.06)  # the slab, about the floor's height
DASH_EDGE = -0.68     # the dashboard ends here
DASH = (0.06, 0.32)   # its height over the floor


def clip(poly, axis, at, keep):
    """The part of `poly` (rows of position, normal, uv) on the `keep` side (+1 above) of `axis` = `at`."""
    out = []
    for i, p in enumerate(poly):
        q = poly[(i + 1) % len(poly)]
        a, b = (p[axis] - at) * keep, (q[axis] - at) * keep
        if a >= 0:
            out.append(p)
        if (a > 0 > b) or (a < 0 < b):
            out.append(p + (q - p) * (a / (a - b)))
    return out


def clear(model, src):
    path = os.path.join(cd.VEHICLES, model + ".glb")
    saved = os.path.join(src, model + ".glb")
    if not os.path.exists(saved):
        os.makedirs(src, exist_ok=True)
        shutil.copy2(path, saved)
    g = cd.Glb(saved)
    jpath = os.path.join(cd.VEHICLES, model + ".json")
    with open(jpath, encoding="utf-8", newline="") as f:
        raw = f.read()
    manifest = json.loads(raw)
    posts = sorted(d["hinge"][2] for d in manifest["doors"])[:2]
    floor = manifest["entry"]["aisle"][-1][1]
    nodes = g.j["nodes"]
    bodies, gone = [], 0.0
    for i, n in enumerate(nodes):
        if "mesh" not in n or n.get("name") != "body":
            continue
        assert not any(k in n for k in ("matrix", "rotation", "scale", "translation")), model
        kept = []
        for prim in g.j["meshes"][n["mesh"]]["primitives"]:
            stay = list(cw.rows(g, prim))
            for edge, band, at_post in ((EDGE, BAND, INSET), (DASH_EDGE, DASH, -0.06)):
              todo, stay = stay, []
              for t in todo:
                inside, outside = list(t), []
                for axis, at, keep in ((0, edge, -1), (2, posts[0] + at_post, 1), (2, posts[1] - INSET, -1), (1, floor + band[0], 1), (1, floor + band[1], -1), (0, -1.21, 1)):
                    o = clip(inside, axis, at, -keep)
                    if len(o) >= 3:
                        outside.append(o)
                    inside = clip(inside, axis, at, keep)
                    if len(inside) < 3:
                        break
                if len(inside) < 3:
                    stay.append(t)
                    continue
                for f in cd.fan(inside):
                    gone += np.linalg.norm(np.cross(f[1][:3] - f[0][:3], f[2][:3] - f[0][:3])) * 0.5
                stay += [np.array(f) for o in outside for f in cd.fan(o)]
            kept.append((prim["material"], np.array(stay).reshape(-1, 3, 8)))
        bodies.append((i, kept))
    assert bodies, model
    cd.write(g, path, bodies, {}, {})
    near = cd.Glb(path)
    count = sum(near.j["accessors"][p["indices"]]["count"] // 3 for n in near.j["nodes"] if "mesh" in n for p in near.j["meshes"][n["mesh"]]["primitives"])
    was = manifest["lods"][0]["triangles"]
    at = raw.index('"triangles"', raw.index('"lods"'))
    raw = raw[:at] + raw[at:].replace(str(was), str(count), 1)
    assert json.loads(raw)["lods"][0]["triangles"] == count
    with open(jpath, "w", encoding="utf-8", newline="") as f:
        f.write(raw)
    print("%s: %.2f m2 of floor gone over the steps, %d triangles (was %d)" % (model, gone, count, was))


if __name__ == "__main__":
    args = sys.argv[1:]
    where = "D:/tmp-build/vehicle_glb_uncut"
    if "--src" in args:
        k = args.index("--src")
        where = args[k + 1]
        del args[k:k + 2]
    for name in args or MODELS:
        clear(name, where)
