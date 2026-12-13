#!/usr/bin/env python3
"""Cuts working front doors out of vehicle models whose doors are part of the body.

    python3 tools/models/cut_doors.py [model ...] [--src <folder of the uncut originals>]

For each model in DOORS the near GLB (`assets/vehicles/<model>.glb`) is cut on both sides along the
door's outline: the body's skin inside the outline becomes the nodes `door_fr` (the driver's, right) and
`door_fl`, hinged at their front edge, with a dark lining and edges; the doorway gets dark jambs and,
in a hollow body, a plain dark cabin with two seats, so an open door never shows through the car. The shut
car looks as before: the same triangles, textures and paint. The far (`_lod1`) model is not touched.
The manifest gets the two doors (the driver's seat names its own).

The originals are the models before the cut: in git before the commit that added the doors, and the
first run saves them to `--src` (default D:/tmp-build/vehicle_glb_uncut). Running it again cuts the saved
originals again. Needs numpy only. After it: `godot --headless --path . --import`.
"""
import json
import os
import shutil
import struct
import sys

import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
VEHICLES = os.path.join(ROOT, "assets", "vehicles")

# Per model: the door's outline on the side of the body as convex (z, y) points, metres (front -Z; the
# first edge is the hinge), how deep the door's skin goes in from the outermost surface, whether the
# body is hollow (gets a cabin).
DOORS = {
    "hatch_a": ([(-0.82, 0.31), (-0.82, 0.98), (-0.30, 1.38), (0.28, 1.43), (0.28, 0.31)], 0.16, True),
    "hatch_b": ([(-0.83, 0.31), (-0.83, 1.00), (-0.28, 1.40), (0.22, 1.46), (0.20, 0.31)], 0.16, True),
    "sedan_b": ([(-0.82, 0.36), (-0.82, 0.93), (-0.36, 1.40), (0.24, 1.50), (0.22, 0.36)], 0.16, True),
    "electric_suv": ([(-0.88, 0.33), (-0.88, 0.96), (-0.30, 1.30), (0.30, 1.38), (0.28, 0.36)], 0.16, True),
    "police_suv": ([(-0.86, 0.48), (-0.86, 1.06), (-0.20, 1.48), (0.22, 1.50), (0.22, 0.50)], 0.16, True),
    "sport_coupe": ([(-0.34, 0.36), (-0.34, 0.78), (0.18, 1.08), (0.86, 1.10), (0.86, 0.44)], 0.16, True),
    "sport_coupe_b": ([(-0.32, 0.30), (-0.32, 0.80), (0.15, 1.10), (0.85, 1.13), (0.88, 0.36)], 0.16, True),
    "compact_coupe": ([(-0.62, 0.27), (-0.62, 0.90), (-0.10, 1.25), (0.62, 1.31), (0.62, 0.27)], 0.16, True),
    "widebody_coupe": ([(-0.64, 0.31), (-0.64, 0.88), (-0.10, 1.24), (0.62, 1.32), (0.62, 0.31)], 0.16, True),
    "super_gt": ([(-0.16, 0.31), (-0.16, 0.85), (0.20, 1.10), (0.80, 1.16), (0.84, 0.35)], 0.16, True),
}
OPEN_DEG = 65
LINING = 0.05   # the door's thickness, metres
JAMB = 0.1      # the doorway's depth, metres
COMP = {5121: np.uint8, 5123: np.uint16, 5125: np.uint32, 5126: np.float32, 5120: np.int8, 5122: np.int16}
WIDTH = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


class Glb:
    def __init__(self, path):
        d = open(path, "rb").read()
        n = struct.unpack("<I", d[12:16])[0]
        self.j = json.loads(d[20:20 + n])
        p = 20 + n
        size = struct.unpack("<I", d[p:p + 4])[0]
        self.b = d[p + 8:p + 8 + size]

    def accessor(self, i):
        a = self.j["accessors"][i]
        v = self.j["bufferViews"][a["bufferView"]]
        dt = np.dtype(COMP[a["componentType"]])
        w = WIDTH[a["type"]]
        o = v.get("byteOffset", 0) + a.get("byteOffset", 0)
        stride = v.get("byteStride", dt.itemsize * w)
        if stride == dt.itemsize * w:
            r = np.frombuffer(self.b, dt, a["count"] * w, o).reshape(a["count"], w)
        else:
            r = np.stack([np.frombuffer(self.b, dt, w, o + k * stride) for k in range(a["count"])])
        if a.get("normalized"):
            r = r.astype(np.float32) / np.iinfo(dt).max
        return r

    def view(self, i):
        v = self.j["bufferViews"][i]
        o = v.get("byteOffset", 0)
        return self.b[o:o + v["byteLength"]]


class Part:
    """Triangles of one material: rows of (pos 3, normal 3, uv 2), three rows a triangle."""

    def __init__(self, material):
        self.material = material
        self.rows = []

    def add(self, tri):
        self.rows.extend(tri)


def clip(tri, a, b, c, keep):
    """The polygon `tri` (rows) on one side of a*z + b*y + c = 0: keep +1 inside, -1 outside."""
    out = []
    n = len(tri)
    for i in range(n):
        p, q = tri[i], tri[(i + 1) % n]
        dp = keep * (a * p[2] + b * p[1] + c)
        dq = keep * (a * q[2] + b * q[1] + c)
        if dp >= 0:
            out.append(p)
        if (dp >= 0) != (dq >= 0):
            t = dp / (dp - dq)
            out.append(p + (q - p) * t)
    return out


def fan(poly):
    return [(poly[0], poly[i], poly[i + 1]) for i in range(1, len(poly) - 1)]


def planes(outline):
    """Half planes (a, b, c), positive inside, of a convex outline."""
    cz = sum(p[0] for p in outline) / len(outline)
    cy = sum(p[1] for p in outline) / len(outline)
    out = []
    for i in range(len(outline)):
        z0, y0 = outline[i]
        z1, y1 = outline[(i + 1) % len(outline)]
        a, b = (y1 - y0), -(z1 - z0)
        l = np.hypot(a, b)
        a, b = a / l, b / l
        c = -(a * z0 + b * y0)
        if a * cz + b * cy + c < 0:
            a, b, c = -a, -b, -c
        out.append((a, b, c))
    return out


def outer_skin(tris, outline, side, cell=0.02):
    """The body's outermost surface seen from `side` over the outline: grid of |x| (nan: nothing)."""
    z0, z1 = min(p[0] for p in outline), max(p[0] for p in outline)
    y0, y1 = min(p[1] for p in outline), max(p[1] for p in outline)
    nz, ny = int((z1 - z0) / cell) + 1, int((y1 - y0) / cell) + 1
    grid = np.full((ny, nz), np.nan)
    for tri in tris:
        zs, ys = tri[:, 2], tri[:, 1]
        if zs.max() < z0 or zs.min() > z1 or ys.max() < y0 or ys.min() > y1 or (tri[:, 0] * side).max() < 0.1:
            continue
        iz = np.arange(max(0, int((zs.min() - z0) / cell)), min(nz, int((zs.max() - z0) / cell) + 2))
        iy = np.arange(max(0, int((ys.min() - y0) / cell)), min(ny, int((ys.max() - y0) / cell) + 2))
        if not len(iz) or not len(iy):
            continue
        gz, gy = np.meshgrid(iz, iy)
        pz, py = z0 + gz * cell, y0 + gy * cell
        den = (ys[1] - ys[2]) * (zs[0] - zs[2]) + (zs[2] - zs[1]) * (ys[0] - ys[2])
        if abs(den) < 1e-10:
            continue
        la = ((ys[1] - ys[2]) * (pz - zs[2]) + (zs[2] - zs[1]) * (py - ys[2])) / den
        lb = ((ys[2] - ys[0]) * (pz - zs[2]) + (zs[0] - zs[2]) * (py - ys[2])) / den
        lc = 1 - la - lb
        ok = (la >= -0.01) & (lb >= -0.01) & (lc >= -0.01)
        x = (la * tri[0, 0] + lb * tri[1, 0] + lc * tri[2, 0]) * side
        g = grid[gy[ok], gz[ok]]
        grid[gy[ok], gz[ok]] = np.fmax(g, x[ok])
    # A mirror or a handle stands out of the skin: the skin itself is the middle of its row.
    there = ~np.isnan(grid)
    with np.errstate(all="ignore"):
        for r in range(ny):
            m = np.nanmedian(grid[r])
            if np.isnan(m):
                m = np.nanmedian(grid)
            grid[r] = np.where(np.isnan(grid[r]), m, np.minimum(grid[r], m + 0.08))
    # The same without the dips of seams and gaps, a little blurred.
    smooth = np.maximum(grid, np.median(grid, axis=1)[:, None] - 0.06)
    for _ in range(6):
        pad = np.pad(smooth, 1, mode="edge")
        smooth = np.minimum(smooth, (pad[:-2, 1:-1] + pad[2:, 1:-1] + pad[1:-1, :-2] + pad[1:-1, 2:]) / 4)

    def at(z, y):
        return grid[min(ny - 1, max(0, int(round((y - y0) / cell)))), min(nz - 1, max(0, int(round((z - z0) / cell))))]
    at.there = lambda z, y: bool(there[min(ny - 1, max(0, int(round((y - y0) / cell)))), min(nz - 1, max(0, int(round((z - z0) / cell))))])
    at.smooth = lambda z, y: float(smooth[min(ny - 1, max(0, int(round((y - y0) / cell)))), min(nz - 1, max(0, int(round((z - z0) / cell))))])
    return at


def line_door(outline, edge, skin, side, lining, jambs):
    """The door's inside: a dark sheet behind its skin up to the window, a rim round its edge;
    and the doorway's jamb on the body."""
    z0, z1 = min(p[0] for p in outline), max(p[0] for p in outline)
    y0, y1 = min(p[1] for p in outline), max(p[1] for p in outline)
    # The sheet stops at the waist line (the top of the hinge edge): above it is the door's window,
    # which must stay clear from inside (the driver's view; owner review of 12 Dec).
    y1 = min(y1, outline[1][1])
    nz, ny = 8, 9
    at = lambda z, y, back: np.array([side * (skin.smooth(z, y) - back), y, z])
    for i in range(nz):
        for k in range(ny):
            za, zb = z0 + (z1 - z0) * i / nz, z0 + (z1 - z0) * (i + 1) / nz
            ya, yb = y0 + (y1 - y0) * k / ny, y0 + (y1 - y0) * (k + 1) / ny
            if sum(skin.there(za + (zb - za) * u, ya + (yb - ya) * w) for u in (0.2, 0.5, 0.8) for w in (0.2, 0.5, 0.8)) < 5:
                continue
            cell = [np.array([0.0, y, z]) for z, y in ((za, ya), (zb, ya), (zb, yb), (za, yb))]
            for a, b, c in edge:
                cell = clip(cell, a, b, c, 1.0)
                if len(cell) < 3:
                    break
            for f in fan(cell) if len(cell) >= 3 else []:
                r = [np.array([*at(p[2], p[1], LINING), -side, 0, 0, 0, 0]) for p in f]
                lining.add(r if side < 0 else [r[0], r[2], r[1]])
    for i in range(len(outline)):
        (za, ya), (zb, yb) = outline[i], outline[(i + 1) % len(outline)]
        n = max(2, int(np.hypot(zb - za, yb - ya) / 0.14))
        a, b, _ = edge[i]
        for k in range(n):
            p = (za + (zb - za) * k / n, ya + (yb - ya) * k / n)
            q = (za + (zb - za) * (k + 1) / n, ya + (yb - ya) * (k + 1) / n)
            m = ((p[0] + q[0]) / 2 + a * 0.02, (p[1] + q[1]) / 2 + b * 0.02)
            if not skin.there(*m):
                continue
            # A hair inside the skin, so neither shows on the shut car.
            quad(lining, at(*p, 0.012), at(*q, 0.012), at(*q, LINING), at(*p, LINING), (0, -b, -a))
            quad(jambs, at(*p, 0.012), at(*q, 0.012), at(*q, JAMB), at(*p, JAMB), (0, b, a))


def quad(part, p0, p1, p2, p3, n):
    r = [np.array([*p, *n, 0.0, 0.0]) for p in (p0, p1, p2, p3)]
    part.add([r[0], r[1], r[2]])
    part.add([r[0], r[2], r[3]])


def box(part, lo, hi):
    (x0, y0, z0), (x1, y1, z1) = lo, hi
    quad(part, (x0, y1, z0), (x0, y1, z1), (x1, y1, z1), (x1, y1, z0), (0, 1, 0))
    quad(part, (x0, y0, z0), (x1, y0, z0), (x1, y0, z1), (x0, y0, z1), (0, -1, 0))
    quad(part, (x1, y0, z0), (x1, y1, z0), (x1, y1, z1), (x1, y0, z1), (1, 0, 0))
    quad(part, (x0, y0, z0), (x0, y0, z1), (x0, y1, z1), (x0, y1, z0), (-1, 0, 0))
    quad(part, (x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1), (0, 0, 1))
    quad(part, (x0, y0, z0), (x0, y1, z0), (x1, y1, z0), (x1, y0, z0), (0, 0, -1))


def add_material(g, name, colour):
    g.j["materials"].append({"name": name, "doubleSided": True, "pbrMetallicRoughness": {
        "baseColorFactor": [*colour, 1.0], "metallicFactor": 0.0, "roughnessFactor": 0.95}})
    return len(g.j["materials"]) - 1


def cut(model, src):
    outline, depth, hollow = DOORS[model]
    path = os.path.join(VEHICLES, model + ".glb")
    saved = os.path.join(src, model + ".glb")
    if not os.path.exists(saved):
        os.makedirs(src, exist_ok=True)
        shutil.copy2(path, saved)
        shutil.copy2(os.path.join(VEHICLES, model + ".json"), os.path.join(src, model + ".json"))
    g = Glb(saved)
    manifest = json.load(open(os.path.join(src, model + ".json"), encoding="utf-8"))
    hip = manifest["seats"][0]["hip"]
    drop = float(manifest.get("seat_drop_m", 0.0))
    # Every drawn part but the wheels, as loose triangles in the model's frame.
    bodies = []
    for i, n in enumerate(g.j["nodes"]):
        if "mesh" not in n or n.get("name", "").startswith("wheel"):
            continue
        assert not any(k in n for k in ("matrix", "rotation", "translation", "scale")), "%s: node %s is moved" % (model, n.get("name"))
        parts = []
        for p in g.j["meshes"][n["mesh"]]["primitives"]:
            pos = g.accessor(p["attributes"]["POSITION"]).astype(float)
            idx = g.accessor(p["indices"]).reshape(-1).astype(int) if "indices" in p else np.arange(len(pos))
            nor = g.accessor(p["attributes"]["NORMAL"]).astype(float) if "NORMAL" in p["attributes"] else np.zeros_like(pos)
            uv = g.accessor(p["attributes"]["TEXCOORD_0"]).astype(float) if "TEXCOORD_0" in p["attributes"] else np.zeros((len(pos), 2))
            extra = set(p["attributes"]) - {"POSITION", "NORMAL", "TEXCOORD_0"}
            assert not extra, "%s: attributes %s" % (model, extra)
            parts.append((p["material"], np.hstack([pos, nor, uv])[idx].reshape(-1, 3, 8)))
        bodies.append((i, parts))
    every = [t for _, parts in bodies for _, tris in parts for t in tris]
    dark = add_material(g, "door_lining", (0.035, 0.033, 0.032))
    jambs = Part(dark)
    doors = {}
    edge = planes(outline)
    hinge_z = outline[0][0]
    for side in (1.0, -1.0):
        skin = outer_skin(every, outline, side)
        hinge = np.array([side * skin(hinge_z, outline[0][1] + 0.35), 0.0, hinge_z])
        made = {}
        lining = Part(dark)
        area = 0.0
        for k, (node, parts) in enumerate(bodies):
            kept = []
            for mat, tris in parts:
                stay = []
                for t in tris:
                    if t[:, 2].max() <= min(p[0] for p in outline) or t[:, 2].min() >= max(p[0] for p in outline) or t[:, 1].max() <= min(p[1] for p in outline) or t[:, 1].min() >= max(p[1] for p in outline) or (t[:, 0] * side).max() < 0.2:
                        stay.append(t)
                        continue
                    mid = t.mean(axis=0)
                    gap = skin(mid[2], mid[1]) - mid[0] * side
                    if gap > 0.06:
                        # An inner layer (trim, a double skin): whole, with the door or with the body.
                        if gap <= depth and all(a * mid[2] + b * mid[1] + c >= 0 for a, b, c in edge):
                            made.setdefault(mat, Part(mat)).add(list(t))
                        else:
                            stay.append(t)
                        continue
                    inside = list(t)
                    outside = []
                    for a, b, c in edge:
                        o = clip(inside, a, b, c, -1.0)
                        if len(o) >= 3:
                            outside.append(o)
                        inside = clip(inside, a, b, c, 1.0)
                        if len(inside) < 3:
                            break
                    if len(inside) < 3:
                        stay.append(t)
                        continue
                    for o in outside:
                        stay.extend(np.array(f) for f in fan(o))
                    for f in fan(inside):
                        made.setdefault(mat, Part(mat)).add(f)
                        area += np.linalg.norm(np.cross(f[1][:3] - f[0][:3], f[2][:3] - f[0][:3])) * 0.5
                kept.append((mat, np.array(stay).reshape(-1, 3, 8)))
            bodies[k] = (node, kept)
        line_door(outline, edge, skin, side, lining, jambs)
        if lining.rows:
            made.setdefault(dark, Part(dark)).rows.extend(lining.rows)
        for part in made.values():
            rows = np.array(part.rows)
            rows[:, :3] -= hinge
            part.rows = rows
        doors[side] = (hinge, made)
        print("%s %s door: %.2f m2 of skin, hinge x %.2f z %.2f" % (model, "right" if side > 0 else "left", area, hinge[0], hinge_z))
    hide_unseen(model, bodies, doors, hip)
    extra = {dark: jambs}
    if hollow:
        extra.update(cabin(g, outline, hip, drop, doors))
    wheels = sum(g.j["accessors"][p["indices"]]["count"] // 3 for n in g.j["nodes"] if "mesh" in n and n.get("name", "").startswith("wheel") for p in g.j["meshes"][n["mesh"]]["primitives"])
    rest = wheels + sum(len(p.rows) // 3 for p in extra.values())
    leaves = [(side, [(m, np.array(p.rows).reshape(-1, 3, 8)) for m, p in made.items()]) for side, (_, made) in doors.items()]
    for i, n in enumerate(g.j["nodes"]):
        # A wheel far heavier than the others is thinned with the body.
        if "mesh" in n and n.get("name", "").startswith("wheel"):
            prims = g.j["meshes"][n["mesh"]]["primitives"]
            size = sum(g.j["accessors"][p["indices"]]["count"] // 3 for p in prims)
            if size > 600:
                parts = []
                for p in prims:
                    a = p["attributes"]
                    row = np.hstack([g.accessor(a["POSITION"]).astype(float), g.accessor(a["NORMAL"]).astype(float), g.accessor(a["TEXCOORD_0"]).astype(float)])
                    parts.append((p["material"], row[g.accessor(p["indices"]).reshape(-1).astype(int)].reshape(-1, 3, 8)))
                bodies.append((i, parts))
                rest -= size
    every = bodies + leaves
    thin(every, BUDGET - rest)
    bodies, leaves = every[:len(bodies)], every[len(bodies):]
    for side, parts in leaves:
        for m, tris in parts:
            doors[side][1][m].rows = tris.reshape(-1, 8)
    write(g, os.path.join(VEHICLES, model + ".glb"), bodies, doors, extra)
    # The manifest.
    near = Glb(os.path.join(VEHICLES, model + ".glb"))
    count = sum(near.j["accessors"][p["indices"]]["count"] // 3 for m in (n["mesh"] for n in near.j["nodes"] if "mesh" in n) for p in near.j["meshes"][m]["primitives"])
    manifest["lods"][0]["triangles"] = count
    manifest["doors"] = []
    for side, name, word in ((1.0, "door_fr", "right"), (-1.0, "door_fl", "left")):
        h = doors[side][0]
        manifest["doors"].append({"node": name, "hinge": [round(float(h[0]), 3), 0.0, round(float(h[2]), 3)], "axis": [0, 1, 0], "open_deg": int(OPEN_DEG * side), "side": word})
    manifest["seats"][0]["door"] = "door_fr"
    old = open(os.path.join(src, model + ".json"), encoding="utf-8").read()
    text = json.dumps(manifest, ensure_ascii=False, indent=2 if "\n  " in old else None)
    open(os.path.join(VEHICLES, model + ".json"), "w", encoding="utf-8", newline="\n").write(text + ("\n" if old.endswith("\n") else ""))
    print("  %d triangles, %.0f KB (was %.0f)" % (count, os.path.getsize(path) / 1024, os.path.getsize(saved) / 1024))


def depths(tris, rot, eye=None, px=220):
    """One picture's depth map of `tris`: along `rot`'s z (orthographic), or from `eye` (90 degrees)."""
    v = tris[:, :, :3].reshape(-1, 3)
    cam = project(v, rot, eye, px)
    uvd = cam.reshape(-1, 3, 3)
    grid = np.full((px, px), np.inf)
    for t in uvd:
        if not np.isfinite(t).all():
            continue
        x0, x1 = max(0, int(t[:, 0].min())), min(px, int(t[:, 0].max()) + 2)
        y0, y1 = max(0, int(t[:, 1].min())), min(px, int(t[:, 1].max()) + 2)
        if x0 >= x1 or y0 >= y1:
            continue
        den = (t[1, 1] - t[2, 1]) * (t[0, 0] - t[2, 0]) + (t[2, 0] - t[1, 0]) * (t[0, 1] - t[2, 1])
        if abs(den) < 1e-9:
            continue
        gx, gy = np.meshgrid(np.arange(x0, x1) + 0.5, np.arange(y0, y1) + 0.5)
        la = ((t[1, 1] - t[2, 1]) * (gx - t[2, 0]) + (t[2, 0] - t[1, 0]) * (gy - t[2, 1])) / den
        lb = ((t[2, 1] - t[0, 1]) * (gx - t[2, 0]) + (t[0, 0] - t[2, 0]) * (gy - t[2, 1])) / den
        lc = 1 - la - lb
        d = np.where((la >= 0) & (lb >= 0) & (lc >= 0), la * t[0, 2] + lb * t[1, 2] + lc * t[2, 2], np.inf)
        grid[y0:y1, x0:x1] = np.minimum(grid[y0:y1, x0:x1], d)
    return grid


def project(v, rot, eye, px):
    if eye is None:
        c = (v - np.array([0.0, 0.8, 0.0])) @ rot.T
        return np.stack([(c[:, 0] / 6.0 + 0.5) * px, (c[:, 1] / 6.0 + 0.5) * px, c[:, 2]], 1)
    c = (v - eye) @ rot.T
    z = np.where(c[:, 2] > 0.03, c[:, 2], np.nan)
    return np.stack([(c[:, 0] / z * 0.5 + 0.5) * px, (c[:, 1] / z * 0.5 + 0.5) * px, z], 1)


def hide_unseen(model, bodies, doors, hip):
    """Drops the body's triangles nobody can ever see: behind the skin from all sides but straight below, with the doors shut
    and off, and from the driver's eyes. Makes room for the doors within the triangle budget."""
    body = np.concatenate([t for _, parts in bodies for _, t in parts if len(t)])
    leaves = np.concatenate([np.array(p.rows).reshape(-1, 3, 8) + np.array([*h, 0, 0, 0, 0, 0]) for h, made in doors.values() for p in made.values()])
    pts = np.stack([body[:, 0, :3], body[:, 1, :3], body[:, 2, :3], (body[:, 0, :3] + body[:, 1, :3]) / 2, (body[:, 1, :3] + body[:, 2, :3]) / 2, (body[:, 0, :3] + body[:, 2, :3]) / 2, np.zeros((len(body), 3))], 1)
    middle = body[:, :, :3].mean(1)
    pts[:, 6] = middle
    pts = middle[:, None] + (pts - middle[:, None]) * 0.92
    seen = np.zeros(len(body), bool)
    looks = []
    for x in (-1, 0, 1):
        for y in (-1, 0, 1):
            for z in (-1, 0, 1):
                if x or y < 0 or z:
                    # From below only as low as a kerb shows it: nobody sees the floor pan.
                    looks.append((np.array([x, 0.35 if y > 0 else y, z], float), None))
    eye = np.array([hip[0], hip[1] + 0.62, hip[2] - 0.1])
    for e in (eye, eye * [-1, 1, 1], eye + [0, -0.25, 0], eye * [0, 1, 1]):
        for d in ((1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1)):
            looks.append((np.array(d, float), e))
    for way, e in looks:
        f = way / np.linalg.norm(way)
        up = np.array([0.0, 0.0, 1.0]) if abs(f[1]) > 0.9 else np.array([0.0, 1.0, 0.0])
        r = np.cross(up, f)
        r /= np.linalg.norm(r)
        rot = np.stack([r, np.cross(f, r), f])
        px = 420 if e is None else 260
        # Without the doors as well sees all the shut car shows.
        grid = depths(body, rot, e, px)
        c = project(pts[~seen].reshape(-1, 3), rot, e, px)
        ok = np.isfinite(c).all(1)
        iu = np.clip(np.nan_to_num(c[:, 0]).astype(int), 0, px - 1)
        iv = np.clip(np.nan_to_num(c[:, 1]).astype(int), 0, px - 1)
        inside = ok & (c[:, 0] >= 0) & (c[:, 0] < px) & (c[:, 1] >= 0) & (c[:, 1] < px)
        hit = inside & (np.nan_to_num(c[:, 2], nan=1e9) <= grid[iv, iu] + 0.02)
        idx = np.where(~seen)[0]
        seen[idx[hit.reshape(-1, 7).any(1)]] = True
    at = 0
    for k, (node, parts) in enumerate(bodies):
        new = []
        for mat, t in parts:
            new.append((mat, t[seen[at:at + len(t)]]))
            at += len(t)
        bodies[k] = (node, new)
    print("  %d hidden triangles of %d dropped" % ((~seen).sum(), len(seen)))


BUDGET = 11960


STEP_MOST = 0.012


def thin(bodies, target):
    """Takes out the body's flattest points (one inside a flat, evenly textured patch, or along a straight
    seam, slides onto a neighbour) until `target` triangles are left or the next would move the surface or
    its picture by more than STEP_MOST."""
    import heapq
    total = sum(len(t) for _, parts in bodies for _, t in parts)
    if total <= target:
        return
    verts, point, places, faces, where = [], [], [], [], []  # faces: [a, b, c, part] or None
    at, spot = {}, {}
    for k, (node, parts) in enumerate(bodies):
        for m, (mat, tris) in enumerate(parts):
            where.append((k, m))
            for t in tris:
                f = []
                for r in t:
                    pk = tuple(np.round(r[:3], 4))
                    if pk not in spot:
                        spot[pk] = len(places)
                        places.append(np.array(r[:3]))
                    key = (len(where), pk, *np.round(r[3:6], 1), *np.round(r[6:], 3))
                    if key not in at:
                        at[key] = len(verts)
                        verts.append(r)
                        point.append(spot[pk])
                    f.append(at[key])
                if len({point[v] for v in f}) == 3:
                    faces.append([*f, len(where) - 1])
                else:
                    total -= 1
    ring = [set() for _ in places]
    for i, f in enumerate(faces):
        for v in f[:3]:
            ring[point[v]].add(i)

    def cost(u, v):
        """(how far the look moves, the copy of v each copy of u becomes), or None."""
        mine = [faces[i] for i in ring[u]]
        count, copies, to = {}, {}, {}
        for f in mine:
            own = next(x for x in f[:3] if point[x] == u)
            for x in f[:3]:
                if x != own:
                    count[point[x]] = count.get(point[x], 0) + 1
                    copies.setdefault(point[x], set()).add((own, f[3]))
                    if point[x] == v:
                        if to.get(own, x) != x:
                            return None
                        to[own] = x
        if any(n > 2 for n in count.values()):
            return None
        rim = [w for w, n in count.items() if n == 1]
        pu, pv = places[u], places[v]
        worst = 0.0
        seam = [w for w, c in copies.items() if len(c) > 1] if not rim else rim
        if rim and any(len(c) > 1 for c in copies.values()):
            return None
        if seam:
            if v not in seam or len(seam) != 2:
                return None
            w = places[seam[0] if seam[1] == v else seam[1]]
            along = pv - w
            worst = np.linalg.norm(np.cross(pu - w, along)) / max(1e-9, np.linalg.norm(along))
        for f in mine:
            own = next(x for x in f[:3] if point[x] == u)
            if own not in to:
                return None
            if any(point[x] == v for x in f[:3]):
                continue
            i = f.index(own)
            b, c = verts[f[(i + 1) % 3]], verts[f[(i + 2) % 3]]
            e1, e2 = b[:3] - pu, c[:3] - pu
            n0 = np.cross(e1, e2)
            n1 = np.cross(b[:3] - pv, c[:3] - pv)
            l0, l1 = np.linalg.norm(n0), np.linalg.norm(n1)
            if l0 < 1e-12:
                continue
            if l1 < 1e-9 or n0 @ n1 < 0.94 * l0 * l1:
                return None
            # Where the picture would slide to.
            d = pv - pu
            a11, a12, a22, b1, b2 = e1 @ e1, e1 @ e2, e2 @ e2, e1 @ d, e2 @ d
            det = a11 * a22 - a12 * a12
            if det > 1e-14:
                s, r = (a22 * b1 - a12 * b2) / det, (a11 * b2 - a12 * b1) / det
                guess = verts[own][6:] + s * (b[6:] - verts[own][6:]) + r * (c[6:] - verts[own][6:])
                worst = max(worst, np.abs(guess - verts[to[own]][6:]).max() * 0.5)
            worst = max(worst, abs(d @ n0) / l0 * 0.6)
        for own, x in to.items():
            worst = max(worst, (1.0 - verts[own][3:6] @ verts[x][3:6]) * 0.015)
        return worst + 0.0003 * np.linalg.norm(pv - pu), to

    def best(u):
        found = None
        for v in {point[w] for i in ring[u] for w in faces[i][:3]} - {u}:
            c = cost(u, v)
            if c is not None and (found is None or c[0] < found[0]):
                found = (c[0], v, c[1])
        return found

    heap, age = [], [0] * len(places)
    for u in range(len(places)):
        b = best(u) if ring[u] else None
        if b:
            heapq.heappush(heap, (b[0], u, 0))
    worst = 0.0
    while total > target and heap:
        c, u, when = heapq.heappop(heap)
        if when != age[u] or not ring[u]:
            continue
        b = best(u)
        if b is None:
            continue
        if b[0] > c + 1e-9:
            age[u] += 1
            heapq.heappush(heap, (b[0], u, age[u]))
            continue
        if b[0] > STEP_MOST:
            break
        worst = max(worst, b[0])
        touched = set()
        for i in list(ring[u]):
            f = faces[i]
            touched.update(point[x] for x in f[:3])
            if any(point[x] == b[1] for x in f[:3]):
                for x in f[:3]:
                    ring[point[x]].discard(i)
                faces[i] = None
                total -= 1
            else:
                j = next(j for j in range(3) if point[f[j]] == u)
                f[j] = b[2][f[j]]
                ring[b[1]].add(i)
        ring[u].clear()
        for w in touched - {u}:
            age[w] += 1
            n = best(w) if ring[w] else None
            if n:
                heapq.heappush(heap, (n[0], w, age[w]))
    out = {p: [] for p in range(len(where))}
    for f in faces:
        if f is not None:
            out[f[3]].append([verts[f[0]], verts[f[1]], verts[f[2]]])
    for p, (k, m) in enumerate(where):
        bodies[k][1][m] = (bodies[k][1][m][0], np.array(out[p]).reshape(-1, 3, 8))
    print("  thinned to %d body triangles (wanted %d), worst step %.4f m" % (total, target, worst))


def cabin(g, outline, hip, drop, doors):
    """A plain dark cabin in a hollow body: floor, firewall, back wall and two seats, all inside the
    skin and under the windows' line (the driver's view and the glass see over it)."""
    shell = Part(add_material(g, "cabin_dark", (0.02, 0.02, 0.021)))
    seats = Part(add_material(g, "cabin_seat", (0.06, 0.052, 0.045)))
    half = min(abs(doors[1.0][0][0]), abs(doors[-1.0][0][0])) - JAMB - 0.02
    low = min(p[1] for p in outline) + 0.02
    front, rear = hip[2] - 0.85, max(p[0] for p in outline) + 0.25
    seat_top = hip[1] - drop - 0.09
    # A low coupe sits under its own sills.
    low = min(low, seat_top - 0.05)
    belt = seat_top + 0.28
    quad(shell, (-half, low, front), (-half, low, rear), (half, low, rear), (half, low, front), (0, 1, 0))
    quad(shell, (-half, low, front), (half, low, front), (half, belt, front), (-half, belt, front), (0, 0, 1))
    quad(shell, (-half, low, rear), (-half, belt + 0.1, rear), (half, belt + 0.1, rear), (half, low, rear), (0, 0, -1))
    for s in (1.0, -1.0):
        x = s * abs(hip[0])
        w = min(0.23, half - abs(x) - 0.01, abs(x) - 0.06)
        z = hip[2]
        box(seats, (x - w, low, z - 0.32), (x + w, seat_top, z + 0.24))
        box(seats, (x - w, seat_top - 0.1, z + 0.24), (x + w, seat_top + 0.42, z + 0.34))
    return {shell.material: shell, seats.material: seats}


def write(g, path, bodies, doors, extra):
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
        rows = np.asarray(rows, dtype=np.float32).reshape(-1, 8)
        l = np.linalg.norm(rows[:, 3:6], axis=1)
        rows[:, 3:6] /= np.where(l > 1e-6, l, 1.0)[:, None]
        # Triangles with no area go.
        t = rows.reshape(-1, 3, 8)
        ok = np.linalg.norm(np.cross(t[:, 1, :3] - t[:, 0, :3], t[:, 2, :3] - t[:, 0, :3]), axis=1) > 1e-8
        rows = t[ok].reshape(-1, 8)
        uniq, inv = np.unique(np.round(rows, 5), axis=0, return_inverse=True)
        uniq = uniq.astype(np.float32)
        inv = inv.reshape(-1)
        idx = inv.astype(np.uint16 if len(uniq) < 65535 else np.uint32).reshape(-1, 1)
        return {"material": mat, "indices": array(idx, "SCALAR", 34963), "attributes": {
            "POSITION": array(uniq[:, :3], "VEC3", 34962, True), "NORMAL": array(uniq[:, 3:6], "VEC3", 34962),
            "TEXCOORD_0": array(uniq[:, 6:8], "VEC2", 34962)}}

    changed = {node for node, _ in bodies}
    meshes = []
    old_accs = {}

    def carried(i):
        if i not in old_accs:
            a = dict(g.j["accessors"][i])
            v = g.j["bufferViews"][a["bufferView"]]
            b = put(g.view(a["bufferView"]), v.get("target"))
            if "byteStride" in v:
                views[b]["byteStride"] = v["byteStride"]
            a["bufferView"] = b
            accs.append(a)
            old_accs[i] = len(accs) - 1
        return old_accs[i]

    nodes = g.j["nodes"]
    for i, n in enumerate(nodes):
        if "mesh" not in n or i in changed:
            continue
        m = json.loads(json.dumps(g.j["meshes"][n["mesh"]]))
        for p in m["primitives"]:
            p["attributes"] = {k: carried(v) for k, v in p["attributes"].items()}
            if "indices" in p:
                p["indices"] = carried(p["indices"])
        meshes.append(m)
        n["mesh"] = len(meshes) - 1
    first = True
    body_node = None
    for node, parts in bodies:
        prims = [primitive(mat, t) for mat, t in parts if len(t)]
        if first:
            prims += [primitive(mat, p.rows) for mat, p in extra.items() if p.rows]
            first = False
            body_node = node
        meshes.append({"name": nodes[node].get("name", "body"), "primitives": prims})
        nodes[node]["mesh"] = len(meshes) - 1
    # The doors beside the body, under the same parent.
    parent = next((n for n in nodes if body_node in n.get("children", [])), None)
    siblings = parent["children"] if parent is not None else g.j["scenes"][g.j.get("scene", 0)]["nodes"]
    for side, name in ((1.0, "door_fr"), (-1.0, "door_fl")):
        if side not in doors:
            continue
        hinge, made = doors[side]
        meshes.append({"name": name, "primitives": [primitive(mat, p.rows) for mat, p in made.items() if len(p.rows)]})
        nodes.append({"name": name, "mesh": len(meshes) - 1, "translation": [float(x) for x in hinge]})
        siblings.append(len(nodes) - 1)
    for im in g.j.get("images", []):
        if "bufferView" in im:
            im["bufferView"] = put(g.view(im["bufferView"]))
    assert not any("skin" in n for n in nodes), "a skinned model"
    g.j.pop("skins", None)
    g.j.pop("animations", None)
    g.j["meshes"], g.j["accessors"], g.j["bufferViews"] = meshes, accs, views
    while len(out) % 4:
        out.append(0)
    g.j["buffers"] = [{"byteLength": len(out)}]
    text = json.dumps(g.j, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    with open(path, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, 28 + len(text) + len(out)))
        f.write(struct.pack("<II", len(text), 0x4E4F534A) + text)
        f.write(struct.pack("<II", len(out), 0x004E4942) + bytes(out))


if __name__ == "__main__":
    args = sys.argv[1:]
    where = "D:/tmp-build/vehicle_glb_uncut"
    if "--src" in args:
        k = args.index("--src")
        where = args[k + 1]
        del args[k:k + 2]
    for name in args or DOORS:
        cut(name, where)
