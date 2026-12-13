#!/usr/bin/env python3
"""Gives a vehicle's far models the near model's surface: same materials, same textures, same paint.

    python3 tools/models/lod_from_near.py [model ...] [--src <folder of the originals>] [--out <folder>] [--check]
    python3 tools/models/lod_from_near.py --plan    (the choice recorded in far_models.json)

Bug 7 of the owner's list ("cars changing colour"): the far models (`<model>_lod1.glb`, buses also
`_lod2`) were collapsed ignoring UV borders and many carry a texture atlas baked of their own, so a
car seen from beyond 28 m showed other colours than close up (on hatch_a 42% of the body, sedan_b and
sport_coupe a quarter to a third; measured ray by ray, `tests/unit/test_vehicle_far_colour.gd`).

The far shape stays as it is (its triangles, normals and nodes: the wheels, the anchors). Every far
triangle takes the material of the nearest near triangle that faces the same way (the body paint
stays the body paint, so traffic paints it the same at every distance), and each of its corners the
texture coordinate of that near triangle at the corner's closest point on it: all three corners in one
chart of the near model's atlas, never across a seam. The far model then uses the near model's own
materials and images, so near and far draw from one texture. The near model's inside (door linings,
the cabin and seats `cut_doors.py` added) is never matched: a far model has no inside.

The first run saves the far models to `--src` (default D:/tmp-build/vehicle_glb_far_orig); running
again works from those. `--out` writes the new far models there instead of over the old ones (to
look at first); `--check` only prints how many far triangles change material. Needs numpy
only. After it: `godot --headless --path . --import`.
"""
import json
import os
import shutil
import struct
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from cut_doors import Glb  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
VEHICLES = os.path.join(ROOT, "assets", "vehicles")
## Near materials that are the inside of the car (`cut_doors.py`): never on a far model's skin.
INSIDE = {"door_lining", "cabin_dark", "cabin_seat"}
## Near triangles looked at per far triangle (by centroid distance) before the exact test.
CANDIDATES = 96
## How far along its normal, out and in, a far triangle looks for the near skin it stands for, metres:
## the outermost near triangle facing its way that the line crosses (what a viewer sees there; a
## collapsed far bonnet sinks below the near one, and the nearest near surface was then the engine bay).
REACH = 0.2
## Without such a crossing: the nearest near triangle, one facing away (normals' dot below FACING)
## counting FACING_COST metres further.
FACING = 0.25
FACING_COST = 0.05
## Materials painted as one flat picture per side (`straighten`), and how nearly the same way a near
## triangle faces to be that side.
LIVERY = "livery"
## Materials of decal quads lying on the body, with an alpha-clipped texture of their own (bus lettering).
DECAL = "lettering"
LIVERY_FACING = 0.7
## A far wheel whose box is further than this from the near wheel's is stretched to it, metres.
WHEEL_OFF = 0.02


def node_matrices(j):
    """World matrix of every node (4x4, numpy) from the default scene."""
    def local(n):
        if "matrix" in n:
            return np.array(n["matrix"], dtype=np.float64).reshape(4, 4).T
        t = np.array(n.get("translation", [0, 0, 0]), dtype=np.float64)
        x, y, z, w = n.get("rotation", [0, 0, 0, 1])
        r = np.array([
            [1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
            [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
            [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])
        s = np.array(n.get("scale", [1, 1, 1]), dtype=np.float64)
        m = np.eye(4)
        m[:3, :3] = r * s
        m[:3, 3] = t
        return m
    out = {}
    def walk(i, parent):
        m = parent @ local(j["nodes"][i])
        out[i] = m
        for c in j["nodes"][i].get("children", []):
            walk(c, m)
    for i in j["scenes"][j.get("scene", 0)]["nodes"]:
        walk(i, np.eye(4))
    return out


def triangles(g, world):
    """Every drawn triangle: (node, primitive index, material, local corners (n,3,3), normals (n,3,3),
    uvs (n,3,2), world corners (n,3,3))."""
    out = []
    for i, m in world.items():
        n = g.j["nodes"][i]
        if "mesh" not in n:
            continue
        for k, p in enumerate(g.j["meshes"][n["mesh"]]["primitives"]):
            if p.get("mode", 4) != 4:
                continue
            pos = g.accessor(p["attributes"]["POSITION"]).astype(np.float64)
            nor = g.accessor(p["attributes"]["NORMAL"]).astype(np.float64) if "NORMAL" in p["attributes"] else np.zeros_like(pos)
            uv = g.accessor(p["attributes"]["TEXCOORD_0"]).astype(np.float64) if "TEXCOORD_0" in p["attributes"] else np.zeros((len(pos), 2))
            idx = g.accessor(p["indices"]).reshape(-1).astype(np.int64) if "indices" in p else np.arange(len(pos))
            idx = idx[: len(idx) // 3 * 3].reshape(-1, 3)
            wpos = pos @ m[:3, :3].T + m[:3, 3]
            out.append((i, k, p.get("material", -1), pos[idx], nor[idx], uv[idx], wpos[idx]))
    return out


def closest_on_triangles(p, a, b, c):
    """Closest points to p (n,3) on triangles a,b,c (n,3) each, as barycentric weights (n,3) (Ericson)."""
    ab, ac, ap = b - a, c - a, p - a
    d1, d2 = (ab * ap).sum(-1), (ac * ap).sum(-1)
    bp = p - b
    d3, d4 = (ab * bp).sum(-1), (ac * bp).sum(-1)
    cp = p - c
    d5, d6 = (ab * cp).sum(-1), (ac * cp).sum(-1)
    va = d3 * d6 - d5 * d4
    vb = d5 * d2 - d1 * d6
    vc = d1 * d4 - d3 * d2
    w = np.zeros(p.shape[:-1] + (3,))
    done = np.zeros(p.shape[:-1], dtype=bool)
    def put(mask, wa, wb, wc):
        nonlocal done
        m = mask & ~done
        w[m, 0], w[m, 1], w[m, 2] = wa[m], wb[m], wc[m]
        done |= m
    one, zero = np.ones_like(d1), np.zeros_like(d1)
    put((d1 <= 0) & (d2 <= 0), one, zero, zero)
    put((d3 >= 0) & (d4 <= d3), zero, one, zero)
    put((d6 >= 0) & (d5 <= d6), zero, zero, one)
    with np.errstate(divide="ignore", invalid="ignore"):
        v = np.nan_to_num(d1 / (d1 - d3))
        put((vc <= 0) & (d1 >= 0) & (d3 <= 0), 1 - v, v, zero)
        v = np.nan_to_num(d2 / (d2 - d6))
        put((vb <= 0) & (d2 >= 0) & (d6 <= 0), 1 - v, zero, v)
        v = np.nan_to_num((d4 - d3) / ((d4 - d3) + (d5 - d6)))
        put((va <= 0) & ((d4 - d3) >= 0) & ((d5 - d6) >= 0), zero, 1 - v, v)
        den = np.where(np.abs(va + vb + vc) > 1e-20, va + vb + vc, 1.0)
        put(np.ones_like(done), 1 - vb / den - vc / den, vb / den, vc / den)
    return w


def fit_wheels(g0, g1, far):
    """A wheel collapsed to a hundred triangles loses its round: it floats or sinks (the model check:
    a wheel touches the ground, within 3 cm). Each far wheel is stretched back to the near wheel's box."""
    def boxes(tris, g):
        out = {}
        for t in tris:
            name = g.j["nodes"][t[0]].get("name", "")
            if name.startswith("wheel_"):
                p = t[6].reshape(-1, 3)
                lo, hi = out.get(name, (p.min(0), p.max(0)))
                out[name] = (np.minimum(lo, p.min(0)), np.maximum(hi, p.max(0)))
        return out
    near_box, far_box = boxes(triangles(g0, node_matrices(g0.j)), g0), boxes(far, g1)
    world = node_matrices(g1.j)
    out = []
    for node, k, mat, loc, nor, uv, wpos in far:
        name = g1.j["nodes"][node].get("name", "")
        if name in near_box and name in far_box:
            (a, b), (c, d) = near_box[name], far_box[name]
            if max(np.abs(a - c).max(), np.abs(b - d).max()) > WHEEL_OFF:
                wpos = a + (wpos - c) * (b - a) / np.maximum(d - c, 1e-6)
                back = np.linalg.inv(world[node])
                loc = wpos @ back[:3, :3].T + back[:3, 3]
        out.append((node, k, mat, loc, nor, uv, wpos))
    return out


def straighten(uv, wpos, fn, rows, near_ids, tri_w, tri_uv, nrm):
    """Bus liveries: a big far triangle spans many near ones, and clamping its corners into one of
    them bent the painted stripes. A livery is one flat picture per side, so each corner takes the
    coordinate of the nearest near livery triangle facing the triangle's way, wherever that is."""
    for i in rows:
        ids = near_ids[(nrm[near_ids] @ fn[i]) > LIVERY_FACING]
        if len(ids) == 0:
            continue
        t = tri_w[ids]
        for c in range(3):
            p = np.repeat(wpos[i, c][None], len(ids), 0)
            w = closest_on_triangles(p, t[:, 0], t[:, 1], t[:, 2])
            d = np.linalg.norm((w[..., None] * t).sum(1) - p, axis=-1)
            k = int(d.argmin())
            uv[i, c] = (w[k, :, None] * tri_uv[ids[k]]).sum(0)


def transfer(near_path, far_path, out_path):
    """Writes far_path's shape with near_path's surface to out_path; returns (triangles, material changed)."""
    g0, g1 = Glb(near_path), Glb(far_path)
    mats0 = g0.j.get("materials", [])
    near = [t for t in triangles(g0, node_matrices(g0.j)) if t[2] < 0 or mats0[t[2]].get("name") not in INSIDE]
    tri_w = np.concatenate([t[6] for t in near])
    tri_uv = np.concatenate([t[5] for t in near])
    tri_mat = np.concatenate([np.full(len(t[6]), t[2]) for t in near])
    nrm = np.cross(tri_w[:, 1] - tri_w[:, 0], tri_w[:, 2] - tri_w[:, 0])
    nl = np.linalg.norm(nrm, axis=1)
    keep = nl > 1e-12
    all_w, all_uv, all_mat, all_nrm = tri_w[keep], tri_uv[keep], tri_mat[keep], nrm[keep] / nl[keep, None]
    decal = np.array([(mats0[m].get("name", "") if m >= 0 else "").startswith(DECAL) for m in all_mat])
    mats1 = g1.j.get("materials", [])
    name0 = {i: m.get("name") for i, m in enumerate(mats0)}
    far = fit_wheels(g0, g1, triangles(g1, node_matrices(g1.j)))
    total = changed = 0
    parts = {}  # node -> material -> rows
    for node, _, mat1, loc, nor, _, wpos in far:
        # A decal is matched only by a far decal: its cut-out texture would hole a body panel.
        on_decal = mat1 >= 0 and mats1[mat1].get("name", "").startswith(DECAL)
        sel = decal == on_decal if (decal == on_decal).any() else ~decal
        tri_w, tri_uv, tri_mat, nrm = all_w[sel], all_uv[sel], all_mat[sel], all_nrm[sel]
        cen = tri_w.mean(1)
        fc = wpos.mean(1)
        fn = np.cross(wpos[:, 1] - wpos[:, 0], wpos[:, 2] - wpos[:, 0])
        fl = np.linalg.norm(fn, axis=1)
        fn = fn / np.where(fl > 1e-12, fl, 1.0)[:, None]
        best = np.zeros(len(fc), dtype=np.int64)
        for s in range(0, len(fc), 256):
            e = min(len(fc), s + 256)
            d = ((fc[s:e, None, :] - cen[None, :, :]) ** 2).sum(-1)
            k = min(CANDIDATES, len(cen) - 1)
            cand = np.argpartition(d, k, axis=1)[:, :CANDIDATES]
            p = np.repeat(fc[s:e, None, :], cand.shape[1], 1)
            t = tri_w[cand]
            w = closest_on_triangles(p, t[..., 0, :], t[..., 1, :], t[..., 2, :])
            q = (w[..., :, None] * t).sum(-2)
            dist = np.linalg.norm(q - p, axis=-1)
            facing = (nrm[cand] * fn[s:e, None, :]).sum(-1)
            dist = dist + np.where(facing < FACING, FACING_COST, 0.0)
            best[s:e] = cand[np.arange(e - s), dist.argmin(1)]
            # The outermost crossing of the far triangle's normal line (Moller-Trumbore).
            o = p
            dv = np.repeat(fn[s:e, None, :], cand.shape[1], 1)
            e1, e2 = t[..., 1, :] - t[..., 0, :], t[..., 2, :] - t[..., 0, :]
            h = np.cross(dv, e2)
            a = (e1 * h).sum(-1)
            ok = np.abs(a) > 1e-12
            f = np.where(ok, 1.0 / np.where(ok, a, 1.0), 0.0)
            sv = o - t[..., 0, :]
            u = f * (sv * h).sum(-1)
            qv = np.cross(sv, e1)
            v = f * (dv * qv).sum(-1)
            tt = f * (e2 * qv).sum(-1)
            hit = ok & (u >= 0) & (v >= 0) & (u + v <= 1) & (np.abs(tt) <= REACH) & (facing > FACING)
            score = np.where(hit, tt, -np.inf)
            pick = score.argmax(1)
            got = np.isfinite(score[np.arange(e - s), pick])
            best[s:e] = np.where(got, cand[np.arange(e - s), pick], best[s:e])
        src = tri_w[best]
        uv = np.zeros(loc.shape[:2] + (2,))
        for c in range(3):
            w = closest_on_triangles(wpos[:, c], src[:, 0], src[:, 1], src[:, 2])
            uv[:, c] = (w[..., None] * tri_uv[best]).sum(1)
        new_mat = tri_mat[best]
        for m in np.unique(new_mat):
            if name0.get(int(m), "").startswith(LIVERY):
                straighten(uv, wpos, fn, np.nonzero(new_mat == m)[0], np.nonzero(tri_mat == m)[0], tri_w, tri_uv, nrm)
        total += len(best)
        changed += int(sum(1 for m in new_mat if name0.get(int(m)) != (mats1[mat1].get("name") if mat1 >= 0 else None)))
        rows = np.concatenate([loc, nor, uv], axis=-1)  # (n,3,8)
        bucket = parts.setdefault(node, {})
        for m in np.unique(new_mat):
            bucket.setdefault(int(m), []).append(rows[new_mat == m])
    if out_path:
        write(g0, g1, parts, out_path)
    return total, changed


def write(g0, g1, parts, path):
    out = bytearray()
    views, accs = [], []

    def put(data, target=None):
        while len(out) % 4:
            out.append(0)
        v = {"buffer": 0, "byteOffset": len(out), "byteLength": len(data)}
        if target:
            v["target"] = target
        views.append(v)
        out.extend(data)
        return len(views) - 1

    def array(a, kind, target=None, bounds=False):
        a = np.ascontiguousarray(a)
        comp = {np.dtype(np.float32): 5126, np.dtype(np.uint16): 5123, np.dtype(np.uint32): 5125}[a.dtype]
        acc = {"bufferView": put(a.tobytes(), target), "componentType": comp, "count": len(a), "type": kind}
        if bounds:
            acc["min"] = [float(x) for x in a.min(0)]
            acc["max"] = [float(x) for x in a.max(0)]
        accs.append(acc)
        return len(accs) - 1

    def primitive(mat, rows):
        rows = np.concatenate(rows).reshape(-1, 8).astype(np.float32)
        uniq, inv = np.unique(np.round(rows, 5), axis=0, return_inverse=True)
        uniq = uniq.astype(np.float32)
        idx = inv.reshape(-1).astype(np.uint16 if len(uniq) < 65535 else np.uint32).reshape(-1, 1)
        return {"material": mat, "indices": array(idx, "SCALAR", 34963), "attributes": {
            "POSITION": array(uniq[:, :3], "VEC3", 34962, True), "NORMAL": array(uniq[:, 3:6], "VEC3", 34962),
            "TEXCOORD_0": array(uniq[:, 6:8], "VEC2", 34962)}}

    j = json.loads(json.dumps(g1.j))
    meshes = []
    for i, n in enumerate(j["nodes"]):
        n.pop("skin", None)
        if "mesh" not in n:
            continue
        name = g1.j["meshes"][n["mesh"]].get("name", n.get("name", "mesh"))
        prims = [primitive(m, r) for m, r in sorted(parts.get(i, {}).items()) if m >= 0]
        if not prims:
            n.pop("mesh")
            continue
        meshes.append({"name": name, "primitives": prims})
        n["mesh"] = len(meshes) - 1
    # The near model's materials, textures and images (the images' bytes carried over).
    for key in ("materials", "textures", "samplers"):
        if key in g0.j:
            j[key] = json.loads(json.dumps(g0.j[key]))
        else:
            j.pop(key, None)
    images = json.loads(json.dumps(g0.j.get("images", [])))
    for im in images:
        if "bufferView" in im:
            im["bufferView"] = put(g0.view(im["bufferView"]))
    if images:
        j["images"] = images
    else:
        j.pop("images", None)
    for key in ("extensionsUsed", "extensionsRequired"):
        if key in g0.j:
            j[key] = list(g0.j[key])
        else:
            j.pop(key, None)
    j.pop("skins", None)
    j.pop("animations", None)
    j["meshes"], j["accessors"], j["bufferViews"] = meshes, accs, views
    while len(out) % 4:
        out.append(0)
    j["buffers"] = [{"byteLength": len(out)}]
    js = json.dumps(j, separators=(",", ":")).encode()
    while len(js) % 4:
        js += b" "
    body = struct.pack("<I", len(js)) + b"JSON" + js + struct.pack("<I", len(out)) + b"BIN\x00" + bytes(out)
    with open(path, "wb") as f:
        f.write(struct.pack("<4sII", b"glTF", 2, 12 + len(body)) + body)


def far_files(model):
    return [os.path.join(VEHICLES, f"{model}_lod{k}.glb") for k in (1, 2) if os.path.exists(os.path.join(VEHICLES, f"{model}_lod{k}.glb"))]


PLAN = os.path.join(os.path.dirname(os.path.abspath(__file__)), "far_models.json")
REBUILT = "D:/tmp-build/vehicle_glb_far_rebuilt3"


def main():
    args = sys.argv[1:]
    if "--plan" in args:
        # The recorded choice per far file (far_models.json): rebuilt ones need far_rebuild.py's output
        # in REBUILT first.
        plan = json.load(open(PLAN))["far"]
        src = "D:/tmp-build/vehicle_glb_far_orig"
        for name, how in sorted(plan.items()):
            if how["how"] == "kept":
                continue
            orig = os.path.join(src, name)
            if not os.path.exists(orig):
                shutil.copy2(os.path.join(VEHICLES, name), orig)
            base = os.path.join(REBUILT, name) if how["how"] == "rebuilt" else orig
            model = name.rsplit("_lod", 1)[0]
            total, _ = transfer(os.path.join(VEHICLES, f"{model}.glb"), base, os.path.join(VEHICLES, name))
            print(f"{name}: {how['how']}, {total} triangles")
        return
    src = "D:/tmp-build/vehicle_glb_far_orig"
    if "--src" in args:
        i = args.index("--src")
        src = args[i + 1]
        del args[i:i + 2]
    dest = VEHICLES
    if "--out" in args:
        i = args.index("--out")
        dest = args[i + 1]
        del args[i:i + 2]
        os.makedirs(dest, exist_ok=True)
    check = "--check" in args
    models = [a for a in args if not a.startswith("--")]
    if not models:
        models = sorted(f[:-9] for f in os.listdir(VEHICLES) if f.endswith("_lod1.glb"))
    os.makedirs(src, exist_ok=True)
    for model in models:
        for far in far_files(model):
            orig = os.path.join(src, os.path.basename(far))
            if not os.path.exists(orig):
                shutil.copy2(far, orig)
            total, changed = transfer(os.path.join(VEHICLES, f"{model}.glb"), orig, None if check else os.path.join(dest, os.path.basename(far)))
            print(f"{os.path.basename(far)}: {total} triangles, {changed} change material")


if __name__ == "__main__":
    main()
