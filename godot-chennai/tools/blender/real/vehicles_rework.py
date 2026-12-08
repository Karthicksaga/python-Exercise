"""Owner-approved rework of the batch 1 vehicles (owner decisions of 28 Nov 2026, V1 V3 V4 V6).

    export TMP=D:/tmp-build TEMP=D:/tmp-build TMPDIR=D:/tmp-build
    blender -b --factory-startup --python tools/blender/real/vehicles_rework.py -- far <out_dir> [N1 M1 E1 H1]
    blender -b --factory-startup --python tools/blender/real/vehicles_rework.py -- atlas <out_dir> [I1 L1]
    blender -b --factory-startup --python tools/blender/real/vehicles_rework.py -- d1clean

`vehicles.py` calls these itself (far LODs and atlases after it builds N1 M1 E1 H1 I1 L1, the D1 clean
source before it builds D1), so `vehicles.py <out_dir> <id>` still rebuilds any model in one go. The
modes above redo only the rework step on the GLBs already in <out_dir>.

- far (V1): hand-made LOD1/LOD2 for the bus, lorry, sports bike and bicycle. Each far LOD is a few boxes
  (and, on the bicycle, thin tubes) fitted to the LOD0 by hand (FAR below, Blender metres, front +Y).
  Every box face is a grid of cells; each cell takes the colour seen there on the LOD0 (rays cast at the
  LOD0 from just outside the face), cells that see nothing (or a wheel) are left open, and neighbouring
  cells of the same colour merge into one quad. Colours are drawn from the LOD0's own textures: each
  quad's UVs all point at the centre of a uniform 4x4 texel block (so block compression and filtering
  keep it), in at most `materials` of the LOD0's materials. Wheels stay `wheel_*` nodes with their hub
  pivot (vehicles.wheel_proxy). Normal, metal/roughness and emission maps are dropped in far LODs.
- atlas (V4): every textured material of a LOD GLB is packed into one atlas (metal parts into a second
  one); the untextured `paint` material stays apart (the game recolours it). At most 1024 px.
- d1clean (V3): the 125 cc motorbike source (189k triangles in 9,100 islands, parked nose-up on its
  centre stand) is levelled onto both wheels, the stand is deleted, and body and wheels are each
  thickened, voxel-remeshed, decimated and given the source's colours by a Cycles bake (emission of the
  base colour, so metal parts keep their colour). vehicles.py then builds D1 from that clean GLB.
"""
from __future__ import annotations

import json
import math
import os
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import common as c  # noqa: E402
import vehicles as v  # noqa: E402

if c.IN_BLENDER:
    import bmesh
    import bpy
    import numpy as np
    from mathutils import Matrix, Vector
    from mathutils.bvhtree import BVHTree

TMP = c.TMP_ROOT / "vehicles" / "rework"

# ====================================================================== far LOD parts
# box: (x0, x1, y0, y1, z0, z1) in the LOD0's Blender frame (front +Y, ground z = 0), measured on ortho
# views of the LOD0. faces: letters of the faces to build (x = -X side, X = +X side, y back, Y front,
# z bottom, Z top). front/depth: how far in front of / behind the face a ray may hit the LOD0.
# mirror: also build the box mirrored about X. lods: which far LODs use the part.
# tube: (p0, p1) centre line with radius r (bicycle frame); colour from the LOD0 around it.
FAR: dict[str, dict] = {
    "N1": {"name": "bus_city_real", "style": "disc", "layout": "car", "materials": 3,
           "lod": {1: {"cell": 0.10, "k": 12, "ystretch": 1.5}, 2: {"cell": 0.22, "k": 8, "ystretch": 2.5, "filter": 3, "medoid": True, "ss": 4}},
           "parts": [
               {"box": (-1.21, 1.21, -4.56, 4.20, 0.40, 2.97), "faces": "xXyYZ"},
               {"box": (1.22, 1.52, 3.80, 4.15, 1.88, 2.52), "faces": "xXyYZ", "mirror": True, "lods": (1,), "cell": 0.06},
           ]},
    "M1": {"name": "lorry", "style": "disc", "layout": "car", "materials": 4,
           "lod": {1: {"cell": 0.11, "k": 12, "ystretch": 1.5, "filter": 3}, 2: {"cell": 0.30, "k": 6, "ystretch": 2.5, "filter": 3, "min_share": 0.05}},
           "parts": [
               {"box": (-1.25, 1.25, 2.47, 4.40, 0.85, 3.58), "faces": "xXYZ"},                 # cab
               {"box": (-1.20, 1.20, 2.62, 4.20, 3.58, 4.02), "faces": "xXyYZ", "depth": 0.2},  # painted top board
               {"box": (-1.39, 1.39, -5.05, 2.45, 1.15, 3.55), "faces": "xXyY", "depth": 0.5},
               {"box": (-1.39, 1.39, -5.05, 2.45, 1.15, 3.55), "faces": "Z", "depth": 0.25},  # cargo body (open top; materials are double-sided)
               {"box": (-1.30, 1.30, -5.00, 2.40, 1.10, 1.30), "faces": "Z", "depth": 0.4, "front": 2.0},    # cargo floor
               {"box": (-0.60, 0.60, -5.20, 2.47, 0.30, 1.15), "faces": "xXyY", "depth": 0.5},  # chassis, tanks, spare wheel
           ]},
    "E1": {"name": "motorbike_sport", "style": "disc", "layout": "bike", "materials": 4,
           "lod": {1: {"cell": 0.03, "k": 4, "filter": 3, "min_share": 0.06, "snap": 0.04},
                   2: {"cell": 0.085, "k": 2, "filter": 3, "min_share": 0.1, "snap": 0.1, "min_cells": 2}},  # no even mid-grey texel exists: black and dark grey
           # side faces stay on the box (the side silhouette); top and end faces snap onto the bike
           "parts": [
               {"box": (-0.14, 0.14, -1.02, 0.95, 0.08, 1.16), "faces": "xXyYZ", "depth": 0.16, "snap": "yYZ"},  # the bike in side view
               {"box": (-0.42, 0.42, 0.20, 0.42, 0.90, 1.05), "faces": "xXyYZ", "depth": 0.1, "lods": (1,), "snap": "xXyYZ"},  # handlebar
               {"box": (-0.32, 0.32, 0.22, 0.40, 1.05, 1.28), "faces": "yYZ", "depth": 0.08, "lods": (1,), "snap": "yYZ"},   # mirrors
           ]},
    # D1 is rebuilt by d1_clean (V3); its voxel-remeshed body does not collapse below about 1,800 triangles
    # (thin shells and tunnels), so its far LODs are hand-made the same way as E1's
    "D1": {"name": "motorbike_125", "style": "disc", "layout": "bike", "materials": 1,
           "lod": {1: {"cell": 0.03, "k": 5, "filter": 3, "min_share": 0.05, "snap": 0.04},
                   2: {"cell": 0.085, "k": 4, "filter": 3, "min_share": 0.1, "snap": 0.1, "min_cells": 2, "medoid": True, "ss": 4}},  # medoid: no blue-grey blend (lilac)
           "parts": [
               {"box": (-0.15, 0.15, -1.01, 1.01, 0.04, 1.06), "faces": "xXyYZ", "depth": 0.17, "snap": "yYZ"},
               {"box": (-0.30, 0.30, 0.26, 0.50, 1.00, 1.12), "faces": "xXyYZ", "depth": 0.1, "lods": (1,), "snap": "xXyYZ"},  # handlebar
               {"box": (-0.37, 0.37, 0.26, 0.46, 1.12, 1.26), "faces": "yYZ", "depth": 0.08, "lods": (1,), "snap": "yYZ"},   # mirrors
           ]},
    "H1": {"name": "bicycle_roadster", "style": "ring", "layout": "bike", "materials": 1,
           "lod": {1: {"cell": 0.05, "k": 6, "r": 0.016, "sides": 4}, 2: {"cell": 0.2, "k": 3, "r": 0.02, "sides": 3}},
           # frame plane x = -0.05 (wheels at x = -0.063); key points read off the LOD0 side view
           "tubes": [
               ((-0.257, 0.75), (0.326, 0.757), (1, 2)),   # top tube
               ((0.345, 0.69), (-0.083, 0.25), (1, 2)),    # down tube
               ((-0.257, 0.75), (-0.083, 0.25), (1, 2)),   # seat tube
               ((-0.083, 0.25), (-0.564, 0.314), (1, 2)),  # chain stay
               ((-0.257, 0.75), (-0.564, 0.314), (1, 2)),  # seat stay
               ((0.326, 0.757), (0.382, 0.611), (1,)),     # head tube
               ((0.382, 0.611), (0.564, 0.314), (1, 2)),   # fork
               ((0.326, 0.757), (0.29, 0.89), (1, 2)),     # stem
               ((-0.257, 0.75), (-0.28, 0.85), (1,)),      # seat post
           ],
           "bar": {"centre": (0.29, 0.89), "ends": (0.10, 0.95), "half": 0.21},  # swept-back handlebar
           "parts": [{"box": (-0.065, 0.065, -0.36, -0.15, 0.835, 0.905), "faces": "xXyYZ", "depth": 0.08, "cell": 1.0}],  # saddle
           "frame_x": -0.05},
}

FACE_AXIS = {"x": (0, -1), "X": (0, 1), "y": (1, -1), "Y": (1, 1), "z": (2, -1), "Z": (2, 1)}


def _srgb(lin):
    lin = np.clip(np.asarray(lin, dtype=np.float64), 0, 1)
    return np.where(lin <= 0.0031308, lin * 12.92, 1.055 * np.power(lin, 1 / 2.4) - 0.055)


def _img_array(img):
    w, h = img.size
    px = np.empty(w * h * 4, dtype=np.float32)
    img.pixels.foreach_get(px)
    return px.reshape(h, w, 4)[..., :3]  # rows bottom-up = UV v; values as stored (sRGB)


METAL_DIM = 0.55


class Sampler:
    """World-space ray casts against meshes; returns the base colour (sRGB) of the hit point."""

    def __init__(self, objs, wheel_names=()):
        verts, tris, owner, loops = [], [], [], []
        self.mats, self.uvs = [], []
        self.is_wheel = []
        for o in objs:
            me = o.data
            me.calc_loop_triangles()
            mw = o.matrix_world
            base = len(verts)
            verts.extend([tuple(mw @ vv.co) for vv in me.vertices])
            uvl = me.uv_layers[0].data if me.uv_layers else None
            for lt in me.loop_triangles:
                tris.append(tuple(base + i for i in lt.vertices))
                m = me.materials[lt.material_index] if me.materials else None
                self.mats.append(m)
                self.uvs.append([tuple(uvl[li].uv) if uvl else (0.5, 0.5) for li in lt.loops])
                self.is_wheel.append(o.name in wheel_names)
        self.verts = np.array(verts, dtype=np.float64)
        self.tris = np.array(tris, dtype=np.int64)
        self.uvs = np.array(self.uvs, dtype=np.float64)
        self.bvh = BVHTree.FromPolygons([tuple(p) for p in verts], [tuple(t) for t in tris]) if tris else None
        self._px = {}
        # metal renders dark in the game's renderer (no reflections to show): its far colour is dimmed
        self.dim = {}
        for m in {m for m in self.mats if m}:
            b = v._principled(m)
            metal = b is not None and (b.inputs["Metallic"].links or b.inputs["Metallic"].default_value >= 0.5)
            self.dim[m.name] = METAL_DIM if metal else 1.0

    def colour(self, m, uv):
        img = v._base_image(m) if m else None
        if img is None or img.size[0] == 0:
            b = v._principled(m) if m else None
            return _srgb(b.inputs["Base Color"].default_value[:3]) if b else np.array([0.5, 0.5, 0.5])
        if img.name not in self._px:
            self._px[img.name] = _img_array(img)
        a = self._px[img.name]
        h, w = a.shape[:2]
        x = int((uv[0] % 1.0) * w) % w
        y = int((uv[1] % 1.0) * h) % h
        return a[y, x].astype(np.float64) * self.dim.get(m.name, 1.0)

    def cast(self, origin, direction, maxd):
        """-> (colour, is_wheel, hit distance) or None."""
        if self.bvh is None:
            return None
        loc, _, idx, dist = self.bvh.ray_cast(Vector(origin), Vector(direction), maxd)
        if idx is None:
            return None
        if self.is_wheel[idx]:
            return (None, True, dist)
        a, b, cc = self.verts[self.tris[idx]]
        p = np.array(loc)
        v0, v1, v2 = b - a, cc - a, p - a
        d00, d01, d11 = v0 @ v0, v0 @ v1, v1 @ v1
        d20, d21 = v2 @ v0, v2 @ v1
        den = d00 * d11 - d01 * d01
        if abs(den) < 1e-18:
            wb = np.array([1.0, 0.0, 0.0])
        else:
            vv = (d11 * d20 - d01 * d21) / den
            ww = (d00 * d21 - d01 * d20) / den
            wb = np.array([1.0 - vv - ww, vv, ww])
        uv = wb @ self.uvs[idx]
        return (self.colour(self.mats[idx], uv), False, dist)


# ---------------------------------------------------------------- cells

def _boxes(conf, lod, lo0, hi0):
    out = []
    for part in conf.get("parts", []):
        if lod not in part.get("lods", (1, 2)):
            continue
        x0, x1, y0, y1, z0, z1 = part["box"]
        boxes = [(x0, x1)] + ([(-x1, -x0)] if part.get("mirror") else [])
        for bx0, bx1 in boxes:
            lo = np.maximum([bx0, y0, z0], np.array(lo0))
            hi = np.minimum([bx1, y1, z1], np.array(hi0))
            if (hi - lo).min() <= 0:
                continue
            out.append((part, lo, hi))
    return out


def face_cells(sampler, lo, hi, face, cell, front, depth, inner=False, ss=3, ystretch=1.0, medoid=False):
    """Cells of one box face on a nu x nv grid: the mean colour the LOD0 shows there (ss x ss rays per
    cell), or None where most rays see nothing or a wheel. Cells run ystretch times longer along the
    vehicle (bands and stripes run lengthwise). medoid: the cell takes the one ray colour closest to
    all the others instead of the mean (big far cells over stripes and windows: no blended colour that
    the LOD0 does not have). Each cell also keeps how deep behind the face plane the LOD0 was hit."""
    ax, sgn = FACE_AXIS[face]
    ua, va = [a for a in range(3) if a != ax]
    nu = max(1, int(round((hi[ua] - lo[ua]) / (cell * (ystretch if ua == 1 else 1.0)))))
    nv = max(1, int(round((hi[va] - lo[va]) / (cell * (ystretch if va == 1 else 1.0)))))
    du = (hi[ua] - lo[ua]) / nu
    dv = (hi[va] - lo[va]) / nv
    plane = hi[ax] if sgn > 0 else lo[ax]
    n = np.zeros(3); n[ax] = sgn
    if inner:  # the inside of a wall: look from inside the box outwards
        n = -n
    grid = [[None] * nv for _ in range(nu)]
    deep = [[0.0] * nv for _ in range(nu)]
    for i in range(nu):
        for j in range(nv):
            cols, hits, ds = [], 0, []
            for a in range(ss):
                for b in range(ss):
                    p = np.zeros(3)
                    p[ax] = plane
                    p[ua] = lo[ua] + (i + (a + 0.5) / ss) * du
                    p[va] = lo[va] + (j + (b + 0.5) / ss) * dv
                    r = sampler.cast(p + n * front, -n, front + depth)
                    if r is not None and r[0] is not None:
                        cols.append(r[0]); hits += 1; ds.append(r[2] - front)
            if hits * 2 >= ss * ss:
                ca = np.array(cols)
                if medoid:
                    grid[i][j] = ca[int(np.argmin(_cdist(ca[:, None, :], ca[None]).sum(1)))]
                else:
                    grid[i][j] = np.mean(ca, axis=0)
                deep[i][j] = float(np.median(ds))
    return {"face": face, "ax": ax, "sgn": sgn, "ua": ua, "va": va, "lo": lo, "hi": hi, "nu": nu, "nv": nv,
            "du": du, "dv": dv, "plane": plane, "grid": grid, "deep": deep, "inner": inner}


def _drop_specks(labels, min_cells):
    """Clear 4-connected groups of filled cells smaller than min_cells (lone specks a few rays hit)."""
    nu = len(labels); nv = len(labels[0]) if nu else 0
    seen = [[False] * nv for _ in range(nu)]
    dropped = 0
    for i in range(nu):
        for j in range(nv):
            if labels[i][j] is None or seen[i][j]:
                continue
            comp, stack = [], [(i, j)]
            seen[i][j] = True
            while stack:
                a, b = stack.pop(); comp.append((a, b))
                for a2, b2 in ((a - 1, b), (a + 1, b), (a, b - 1), (a, b + 1)):
                    if 0 <= a2 < nu and 0 <= b2 < nv and not seen[a2][b2] and labels[a2][b2] is not None:
                        seen[a2][b2] = True; stack.append((a2, b2))
            if len(comp) < min_cells:
                for a, b in comp:
                    labels[a][b] = None
                dropped += len(comp)
    return labels, dropped


def _majority(labels, passes=2):
    """Salt-and-pepper filter on a label grid: a cell unlike all its 4 neighbours takes the label most
    of them share (also a lone hole inside a filled area)."""
    nu = len(labels); nv = len(labels[0]) if nu else 0
    for _ in range(passes):
        new = [row[:] for row in labels]
        for i in range(nu):
            for j in range(nv):
                nb = [labels[a][b] for a, b in ((i - 1, j), (i + 1, j), (i, j - 1), (i, j + 1)) if 0 <= a < nu and 0 <= b < nv]
                filled = [x for x in nb if x is not None]
                if labels[i][j] is None:
                    if len(filled) >= 4:
                        new[i][j] = max(sorted(set(filled), key=repr), key=filled.count)
                    continue
                if labels[i][j] in nb or len(filled) < 2:
                    continue
                best = max(sorted(set(filled), key=repr), key=filled.count)
                if filled.count(best) >= 2:
                    new[i][j] = best
        labels = new
    return labels


def _merge_rects(labels):
    """Greedy rectangles over a 2-D label grid (None = hole) -> [(i0, j0, i1, j1, label)]."""
    nu = len(labels); nv = len(labels[0]) if nu else 0
    used = [[False] * nv for _ in range(nu)]
    out = []
    for j in range(nv):
        for i in range(nu):
            lab = labels[i][j]
            if lab is None or used[i][j]:
                continue
            i1 = i
            while i1 + 1 < nu and labels[i1 + 1][j] == lab and not used[i1 + 1][j]:
                i1 += 1
            j1 = j
            while j1 + 1 < nv and all(labels[k][j1 + 1] == lab and not used[k][j1 + 1] for k in range(i, i1 + 1)):
                j1 += 1
            for k in range(i, i1 + 1):
                for l in range(j, j1 + 1):
                    used[k][l] = True
            out.append((i, j, i1 + 1, j1 + 1, lab))
    return out


def _kmeans(cols, weights, k, iters=12):
    cols = np.asarray(cols, dtype=np.float64)
    w = np.asarray(weights, dtype=np.float64)
    k = max(1, min(k, len(cols)))
    rng = np.random.default_rng(7)
    centres = [cols[int(np.argmax(w))]]
    for _ in range(1, k):
        d = np.min([((cols - cc) ** 2).sum(1) for cc in centres], axis=0) * w
        if d.sum() <= 0:
            break
        centres.append(cols[rng.choice(len(cols), p=d / d.sum())])
    centres = np.array(centres)
    for _ in range(iters):
        lab = np.argmin(((cols[:, None, :] - centres[None]) ** 2).sum(2), axis=1)
        for q in range(len(centres)):
            m = lab == q
            if m.any():
                centres[q] = (cols[m] * w[m, None]).sum(0) / w[m].sum()
    lab = np.argmin(((cols[:, None, :] - centres[None]) ** 2).sum(2), axis=1)
    return centres, lab


# ---------------------------------------------------------------- texel candidates

STD_WEIGHT = 1.5


def _cdist(a, b):
    """Colour distance that weighs hue twice as much as brightness: a grey must stay grey (a darker grey
    is a better far colour than a tan of the same brightness)."""
    a = np.asarray(a, dtype=np.float64); b = np.asarray(b, dtype=np.float64)
    ya = (a * [0.3, 0.59, 0.11]).sum(-1, keepdims=True); yb = (b * [0.3, 0.59, 0.11]).sum(-1, keepdims=True)
    return np.sqrt(((ya - yb) ** 2).sum(-1) + 4.0 * (((a - ya) - (b - yb)) ** 2).sum(-1))


def candidates(mat):
    """Uniform 4x4 texel blocks of a material's (capped) base image -> (colours N x 3, uvs N x 2)."""
    img = v._base_image(mat)
    if img is None or img.size[0] == 0:
        b = v._principled(mat)
        col = _srgb(b.inputs["Base Color"].default_value[:3]) if b else np.array([0.5, 0.5, 0.5])
        return np.array([col]), np.array([[0.5, 0.5]]), np.zeros(1)
    a = _img_array(img).astype(np.float64)
    h, w = a.shape[:2]
    if h < 4 or w < 4:
        ys, xs = np.mgrid[0:h, 0:w]
        return a.reshape(-1, 3), np.stack([(xs.ravel() + 0.5) / w, (ys.ravel() + 0.5) / h], 1), np.zeros(h * w)
    bh, bw = h // 4, w // 4
    blk = a[:bh * 4, :bw * 4].reshape(bh, 4, bw, 4, 3)
    mean = blk.mean((1, 3))
    std = blk.std((1, 3)).max(-1)
    by, bx = np.mgrid[0:bh, 0:bw]
    uv = np.stack([(bx * 4 + 2.0) / w, (by * 4 + 2.0) / h], -1)
    # every block, with its unevenness: pick() weighs colour distance against it (a texel in an even
    # block survives filtering and block compression)
    return mean.reshape(-1, 3), uv.reshape(-1, 2), std.ravel()


def choose_materials(cands, targets, weights, max_mats, penalty=0.006):
    """The set of at most max_mats materials with the lowest weighted colour error, plus `penalty`
    (in colour distance) per material, so a material is added only when it buys real accuracy."""
    import itertools
    t = np.asarray(targets); w = np.asarray(weights, dtype=np.float64)
    w = np.maximum(w / max(w.sum(), 1e-9), 0.06)  # every colour counts, not only the biggest areas
    w = w / w.sum()
    mats = list(cands)
    err = {}
    for m in mats:
        cols, _, sd = cands[m]
        err[m] = (_cdist(t[:, None, :], cols[None]) + STD_WEIGHT * sd[None]).min(1)
    best = None
    for n in range(1, max_mats + 1):
        for combo in itertools.combinations(mats, n):
            e = float((np.min([err[m] for m in combo], axis=0) * w).sum()) + penalty * n
            if best is None or e < best[0]:
                best = (e, list(combo))
    return best[1]


def pick(cands, chosen, col):
    best = None
    for m in chosen:
        cols, uvs, sd = cands[m]
        d = _cdist(cols, np.asarray(col)[None]) + STD_WEIGHT * sd
        k = int(np.argmin(d))
        if best is None or d[k] < best[0]:
            best = (float(d[k]), m, (float(uvs[k][0]), float(uvs[k][1])))
    return best


# ---------------------------------------------------------------- geometry

def tube_geom(p0, p1, r, sides):
    p0, p1 = np.array(p0, dtype=np.float64), np.array(p1, dtype=np.float64)
    ax = p1 - p0
    ax /= np.linalg.norm(ax)
    ref = np.array([1.0, 0, 0]) if abs(ax[0]) < 0.9 else np.array([0, 0, 1.0])
    e1 = np.cross(ax, ref); e1 /= np.linalg.norm(e1)
    e2 = np.cross(ax, e1)
    quads = []
    for k in range(sides):
        a0 = 2 * math.pi * (k + 0.5) / sides; a1 = 2 * math.pi * (k + 1.5) / sides
        o0 = r * (math.cos(a0) * e1 + math.sin(a0) * e2); o1 = r * (math.cos(a1) * e1 + math.sin(a1) * e2)
        mid = (o0 + o1) / 2
        quads.append(([p0 + o0, p0 + o1, p1 + o1, p1 + o0], mid / max(np.linalg.norm(mid), 1e-9)))
    return quads


def tube_colour(sampler, p0, p1, r):
    p0, p1 = np.array(p0), np.array(p1)
    ax = p1 - p0; L = np.linalg.norm(ax); ax /= L
    cols = []
    for t in (0.2, 0.4, 0.6, 0.8):
        p = p0 + ax * L * t
        for dvec in ((1, 0, 0), (-1, 0, 0), (0, 0, 1), (0, 1, 0), (0, -1, 0)):
            dv = np.array(dvec, dtype=np.float64)
            dv -= ax * (dv @ ax)
            if np.linalg.norm(dv) < 0.3:
                continue
            dv /= np.linalg.norm(dv)
            res = sampler.cast(p + dv * 0.25, -dv, 0.25 + 0.04)
            if res is not None and res[0] is not None:
                cols.append(res[0])
    return np.median(np.array(cols), axis=0) if cols else None


def _wheel_info(manifest):
    return {w["node"]: w for w in manifest.get("wheels", [])}


def _strip_maps():
    """Far LODs: keep only the base-colour image of every material (no normal, ORM, specular or
    emission maps: a constant texel would light them wrongly and they cost bytes)."""
    for m in bpy.data.materials:
        if not m.node_tree:
            continue
        keep = v._base_image(m)
        for n in list(m.node_tree.nodes):
            if n.type == "TEX_IMAGE" and (keep is None or n.image != keep):
                m.node_tree.nodes.remove(n)
        b = v._principled(m)
        if b is not None:
            # unlink every input but the base colour and alpha (a Separate/ORM node left on Metallic or
            # Roughness makes the exporter drop the factors: glTF then reads metallic 1, roughness 1)
            for inp in b.inputs:
                if inp.name in ("Base Color", "Alpha"):
                    continue
                for l in list(inp.links):
                    m.node_tree.links.remove(l)
            b.inputs["Metallic"].default_value = 0.0
            b.inputs["Roughness"].default_value = 0.65
            b.inputs["Emission Strength"].default_value = 0.0
            # nodes that no longer feed anything (separate, normal-map nodes) go too
            for _ in range(4):
                for n in list(m.node_tree.nodes):
                    if n.type not in ("OUTPUT_MATERIAL", "BSDF_PRINCIPLED") and not any(o.links for o in n.outputs):
                        m.node_tree.nodes.remove(n)


def build_far(pid, out_dir):
    """Hand-made LOD1 and LOD2 from the LOD0 GLB in out_dir; updates the manifest."""
    conf = FAR[pid]
    vconf = v.CONFS[pid]
    out_dir = Path(out_dir)
    name = conf["name"]
    man_p = out_dir / f"{name}.json"
    man = json.loads(man_p.read_text(encoding="utf-8"))
    kind = vconf["kind"]
    b = v.BUDGETS["kinds"][kind]
    base_px = vconf.get("base_px", b["texture_px"])
    winfo = _wheel_info(man)
    lods = [man["lods"][0]]
    report = {"id": pid, "lods": []}
    for lod in (1, 2):
        budget = b["lod1"] if lod == 1 else b["lod2"]
        if budget is None:
            break
        target = min(budget, lods[-1]["triangles"] // 2)
        lc = conf["lod"][lod]
        c.reset()
        bpy.ops.import_scene.gltf(filepath=str(out_dir / f"{name}.glb"))
        meshes = c.meshes()
        wheels = [o for o in meshes if o.name.startswith("wheel_")]
        body = [o for o in meshes if o not in wheels]
        lo0, hi0 = c.bounds()
        lo0, hi0 = np.array(lo0), np.array(hi0)
        sampler = Sampler(meshes, {o.name for o in wheels})
        # wheel colours from the detailed wheels (texel picked by vehicles.wheel_look)
        wlooks = {}
        for o in wheels:
            wi = winfo.get(o.name)
            r = wi["radius"] if wi else 0.3
            look = v.wheel_look(o, r)
            wsamp = Sampler([o])
            co = np.array([vv.co for vv in o.data.vertices])
            frac = 0.2 if conf["layout"] == "bike" else 0.33
            hw = float(max(0.012, min(frac * r, (co[:, 0].max() - co[:, 0].min()) / 2)))
            if conf["style"] == "ring":
                hw = min(hw, 0.022)
            xm = float(co[:, 0].max() + co[:, 0].min()) / 2
            if conf["layout"] == "bike":  # a bike wheel sits under the frame: one centred disc, both sides
                xm = 0.0 if abs(o.location.x) < 0.1 else xm
            # what the wheel shows from its outer side: the tyre band and the rim/hub (rays at the LOD0 wheel)
            out_s = 1.0 if o.location.x >= 0 else -1.0
            ring = {}
            for nm_, fr_ in (("tyre", (0.86, 0.95)), ("hub", (0.15, 0.3, 0.45, 0.6, 0.7))):
                cs_ = []
                for f_ in fr_:
                    for k_ in range(16):
                        an = 2 * math.pi * (k_ + 0.5) / 16
                        p_ = np.array(o.location) + np.array([out_s * 0.6, f_ * r * math.cos(an), f_ * r * math.sin(an)])
                        res = wsamp.cast(p_, (-out_s, 0, 0), 1.2)
                        if res is not None and res[0] is not None:
                            cs_.append(res[0])
                ring[nm_] = np.median(np.array(cs_), axis=0) if cs_ else None
            tyre = ring["tyre"] if ring["tyre"] is not None else np.array([0.05, 0.05, 0.05])
            hub = ring["hub"] if ring["hub"] is not None else np.array([0.5, 0.5, 0.5])
            wlooks[o.name] = {"r": r, "hw": hw, "xm": xm, "tyre": tyre, "hub": hub,
                              "sgn": 0 if conf["layout"] == "bike" or abs(o.location.x) < 0.05 else (1 if o.location.x > 0 else -1)}
        nw = max(1, len(wheels))
        allow = max(16, int(0.3 * target / nw))
        # strip and cap textures (texels are picked on what the LOD file will embed)
        _strip_maps()
        px = lc.get("tex_px", max(64, base_px >> lod))
        c.cap_textures(TMP / pid / f"lod{lod}", base_px=px, data_px=px)
        used = {m for o in meshes for m in o.data.materials if m}
        cands = {m: candidates(m) for m in sorted(used, key=lambda m_: m_.name)}  # sorted: same result every run
        # cells and tubes, coarser until the body fits its share of the target
        wheel_tris_est = sum(_proxy_tris(conf["style"], allow, w["sgn"]) for w in wlooks.values())
        body_target = max(int(target * 0.4), target - wheel_tris_est)
        cell_scale = 1.0
        for attempt in range(12):
            faces, tubes = [], []
            for part, lo, hi in _boxes(conf, lod, lo0, hi0):
                cs = part.get("cell", lc["cell"]) * cell_scale
                for f in part["faces"]:
                    dep = part.get("depth", 0.3) * (part.get("end_depth", 2.0) if f in "yY" else 1.0)
                    fc_ = face_cells(sampler, lo, hi, f, cs, part.get("front", 0.12), dep,
                                     ss=lc.get("ss", 3), medoid=lc.get("medoid", False),
                                     ystretch=part.get("ystretch", lc.get("ystretch", 1.0)))
                    # snap: this face's cells sit on the LOD0 surface they see (depth layers of `snap` m)
                    # instead of on the box plane, so a top or end face does not float off the model
                    fc_["snap"] = lc.get("snap", 0.0) if f in part.get("snap", "") else 0.0
                    faces.append(fc_)
            fx = conf.get("frame_x", 0.0)
            for (a, bb, lods_) in conf.get("tubes", []):
                if lod in lods_:
                    tubes.append(((fx, a[0], a[1]), (fx, bb[0], bb[1])))
            if conf.get("bar") and lod in (1, 2):
                br = conf["bar"]
                for s in (-1, 1):
                    tubes.append(((fx, br["centre"][0], br["centre"][1]), (fx + s * br["half"], br["ends"][0], br["ends"][1])))
            # colours -> clusters
            cols, wts, refs = [], [], []
            for fi, fc in enumerate(faces):
                for i in range(fc["nu"]):
                    for j in range(fc["nv"]):
                        if fc["grid"][i][j] is not None:
                            cols.append(fc["grid"][i][j]); wts.append(fc["du"] * fc["dv"]); refs.append((fi, i, j))
            tube_cols = []
            for (p0, p1) in tubes:
                tc = tube_colour(sampler, p0, p1, lc.get("r", 0.016))
                tube_cols.append(tc if tc is not None else np.array([0.08, 0.08, 0.08]))
            for k, tc in enumerate(tube_cols):
                cols.append(tc); wts.append(0.05); refs.append(("tube", k, 0))
            centres, lab = _kmeans(cols, wts, lc["k"])
            # clusters with a tiny share of the area (highlights, specks) join the nearest larger one
            wa = np.array(wts)
            share = np.array([wa[lab == q].sum() for q in range(len(centres))]) / max(wa.sum(), 1e-9)
            big = [q for q in range(len(centres)) if share[q] >= lc.get("min_share", 0.03)] or [int(np.argmax(share))]
            remap = {q: (q if q in big else min(big, key=lambda b_: ((centres[b_] - centres[q]) ** 2).sum())) for q in range(len(centres))}
            lab = np.array([remap[int(q)] for q in lab])
            # materials: cluster colours + wheel colours
            tcols = list(centres) + [w["tyre"] for w in wlooks.values()] + [w["hub"] for w in wlooks.values()]
            tw = [float(np.array(wts)[lab == q].sum()) for q in range(len(centres))] + [0.3] * (2 * len(wlooks))
            chosen = choose_materials(cands, tcols, tw, conf["materials"])
            picks = [pick(cands, chosen, cc) for cc in centres]
            print(f"FAR {pid} LOD{lod} colours: " + ", ".join(f"{np.round(cc, 2).tolist()}->{pk[1].name} err {pk[0]:.3f}" for cc, pk in zip(centres, picks)))
            # merged rectangles
            for fc in faces:
                fc["labels"] = [[None] * fc["nv"] for _ in range(fc["nu"])]
            tube_pick = {}
            for (ref, q) in zip(refs, lab):
                pk = picks[int(q)]
                key = (pk[1].name, pk[2])
                if ref[0] == "tube":
                    tube_pick[ref[1]] = pk
                else:
                    fc = faces[ref[0]]
                    layer = 0
                    if fc["snap"] > 0:
                        span_ = fc["hi"][fc["ax"]] - fc["lo"][fc["ax"]]
                        layer = int(round(min(max(fc["deep"][ref[1]][ref[2]], 0.0), span_) / fc["snap"]))
                    fc["labels"][ref[1]][ref[2]] = key + (layer,)
            specks = 0
            for fc in faces:
                fc["labels"] = _majority(fc["labels"], lc.get("filter", 2))
                if fc["snap"] > 0:
                    fc["labels"], n_ = _drop_specks(fc["labels"], lc.get("min_cells", 3))
                    specks += n_
            rects = sum(len(_merge_rects(fc["labels"])) for fc in faces if fc["nu"])
            sides = lc.get("sides", 4)
            body_tris = 2 * rects + 2 * sides * len(tubes)
            print(f"FAR {pid} LOD{lod} try {attempt}: cell x{cell_scale:.2f}, {rects} quads, {len(tubes)} tubes -> {body_tris} body tris (target {body_target}), {specks} speck cells dropped, materials {[m.name for m in chosen]}")
            if body_tris <= body_target:
                break
            cell_scale *= 1.2
        # build the body mesh
        mat_index = {m.name: i for i, m in enumerate(chosen)}
        bm = bmesh.new()
        uvl = bm.loops.layers.uv.new("UVMap")

        def add_quad(pts, normal, mname, uv):
            vs = [bm.verts.new(tuple(p)) for p in pts]
            f = bm.faces.new(vs)
            f.normal_update()
            if f.normal.dot(Vector(normal)) < 0:
                f.normal_flip()
            f.material_index = mat_index[mname]
            for lp in f.loops:
                lp[uvl].uv = uv
        for fc in faces:
            for (i0, j0, i1, j1, key) in _merge_rects(fc["labels"]):
                ax, ua, va = fc["ax"], fc["ua"], fc["va"]
                pts = []
                span_ = fc["hi"][ax] - fc["lo"][ax]
                plane = fc["plane"] - fc["sgn"] * min(key[2] * fc["snap"], span_)
                for (ii, jj) in ((i0, j0), (i1, j0), (i1, j1), (i0, j1)):
                    p = np.zeros(3)
                    p[ax] = plane
                    p[ua] = fc["lo"][ua] + ii * fc["du"]
                    p[va] = fc["lo"][va] + jj * fc["dv"]
                    pts.append(p)
                nrm = np.zeros(3); nrm[ax] = fc["sgn"] * (-1 if fc["inner"] else 1)
                add_quad(pts, nrm, key[0], key[1])
        for k, (p0, p1) in enumerate(tubes):
            pk = tube_pick.get(k) or pick(cands, chosen, tube_cols[k])
            for pts, nrm in tube_geom(p0, p1, lc.get("r", 0.016), sides):
                pts = [np.clip(p, lo0, hi0) for p in pts]
                add_quad(pts, nrm, pk[1].name, pk[2])
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
        bmesh.ops.triangulate(bm, faces=bm.faces)
        me = bpy.data.meshes.new("body")
        bm.to_mesh(me); bm.free()
        for m in chosen:
            me.materials.append(m)
        for o in body:
            bpy.data.objects.remove(o, do_unlink=True)
        ob = bpy.data.objects.new("body", me)
        bpy.context.scene.collection.objects.link(ob)
        # wheels: simple far wheels, colours picked from the chosen materials
        for o in wheels:
            w = wlooks[o.name]
            t = pick(cands, chosen, w["tyre"]); h = pick(cands, chosen, w["hub"])
            if t[1] is not h[1]:  # one wheel, one material: the hub takes the tyre material's nearest texel
                h = pick(cands, [t[1]], w["hub"])
            v.wheel_proxy(o, (t[1], t[2], h[2]), w["r"], w["hw"], allow, conf["style"], w["sgn"], w["xm"], phase=-math.pi / 2)
        for m in bpy.data.materials:  # double-sided like LOD0 (open cargo body, thin parts)
            m.use_backface_culling = False
        path = out_dir / f"{name}_lod{lod}.glb"
        info = c.export_glb(path)
        info["lod"] = lod; info["target"] = target
        lods.append(info)
        mats = c.glb_info(path)["materials"]
        report["lods"].append({"lod": lod, "triangles": info["triangles"], "target": target, "kb": info["bytes"] // 1024,
                               "materials": len(mats), "material_names": mats, "cell_m": round(lc["cell"] * cell_scale, 3)})
        print(f"FAR {pid} LOD{lod}: {info['triangles']} tris (target {target}), {info['bytes'] // 1024} KB, materials {mats}")
    man["lods"] = [man["lods"][0]] + [{"file": Path(l["file"]).name, "triangles": l["triangles"], "bytes": l["bytes"],
                                       "textures": l["textures"]} for l in lods[1:]]
    man["far_lods"] = {"how": "hand-made (tools/blender/real/vehicles_rework.py FAR): boxes fitted to the LOD0, faces as "
                              "colour cells sampled from the LOD0 with merged quads, texel colours from the LOD0's own "
                              "textures, simple far wheels kept as wheel nodes" + (", frame as thin tubes" if conf.get("tubes") else ""),
                       "lods": report["lods"]}
    man_p.write_text(json.dumps(man, indent=1, ensure_ascii=False) + "\n", encoding="utf-8", newline="\n")
    print("FAR_REPORT", json.dumps(report))
    return report


def _proxy_tris(style, allow, sgn):
    if style == "ring":
        bands = allow >= 64
        n = max(6, min(18, int(allow // 8))) if bands else max(6, min(12, int(allow // 4)))
        return n * (8 if bands else 4)
    per_n = 5 if sgn else 8
    n = max(6, min(16, int((allow + 4) // per_n)))
    sides = 1 if sgn else 2
    return 2 * n + sides * ((2 * n + n - 2) if n >= 8 else (n - 2))


# ====================================================================== atlas (V4)

def _pack(sizes, W, H, gutter):
    """Shelf packing: sizes [(w, h)] -> offsets [(x, y)] (y from the bottom) or None."""
    order = sorted(range(len(sizes)), key=lambda i: -sizes[i][1])
    pos = [None] * len(sizes)
    x = y = shelf = 0
    for i in order:
        w, h = sizes[i][0] + 2 * gutter, sizes[i][1] + 2 * gutter
        if x + w > W:
            x, y, shelf = 0, y + shelf, 0
        if w > W or y + h > H:
            return None
        pos[i] = (x + gutter, y + gutter)
        x += w; shelf = max(shelf, h)
    return pos


# vehicle id -> {material-name regex: [(x0, y0, x1, y1, mode[, colour])]}: badges, roundels and lettering painted out of a
# material's tile before it is packed into the atlas (the same for every LOD). Rects are fractions of that material's
# image as ATLAS_DUMP saves it (x from the left, y from the top); mode "color" fills with the colour (stored sRGB),
# "border" with the mean of a 3 px ring around the rectangle. owner_models.py fills it from its CONFS ("mat_paint").
_MAT_PAINT: dict = {}


def _paint_array(a, rects):
    """paint_rect for a numpy tile (rows bottom-up, as _img_array returns it)."""
    h, w = a.shape[:2]
    for x0f, y0f, x1f, y1f, mode, *col in rects:
        x0, x1 = sorted((int(max(0.0, min(1.0, x0f)) * w), int(max(0.0, min(1.0, x1f)) * w)))
        y0, y1 = sorted((int((1.0 - max(0.0, min(1.0, y1f))) * h), int((1.0 - max(0.0, min(1.0, y0f))) * h)))
        x1, y1 = max(x1, x0 + 1), max(y1, y0 + 1)
        if mode == "color":
            a[y0:y1, x0:x1, :3] = np.array(col[0][:3], dtype=np.float32)
        else:
            r = 3
            ring = np.concatenate([a[max(0, y0 - r):y0, x0:x1].reshape(-1, 3), a[y1:min(h, y1 + r), x0:x1].reshape(-1, 3),
                                   a[y0:y1, max(0, x0 - r):x0].reshape(-1, 3), a[y0:y1, x1:min(w, x1 + r)].reshape(-1, 3)])
            a[y0:y1, x0:x1, :3] = ring.mean(0) if len(ring) else 0.5
    return a


def atlas_glb(path, max_px=1024, gutter=4):
    """Pack every textured material of one GLB into one atlas (metal parts into a second one)."""
    path = Path(path)
    c.reset()
    bpy.ops.import_scene.gltf(filepath=str(path))
    meshes = c.meshes()
    used = []
    for o in meshes:
        for m in o.data.materials:
            if m and m not in used:
                used.append(m)
    groups = {}
    for m in used:
        if re.match(r"^paint$", m.name):
            continue
        bsd = v._principled(m)
        metal = bsd is not None and bsd.inputs["Metallic"].default_value >= 0.5 and not bsd.inputs["Metallic"].links
        groups.setdefault("metal" if metal else "base", []).append(m)
    tmp = TMP / "atlas" / path.stem
    tmp.mkdir(parents=True, exist_ok=True)
    report = {"file": path.name, "materials_before": len(used), "groups": {}}
    for gname, mats in groups.items():
        if len(mats) < 2 and gname == "metal" and "base" in groups:
            groups["base"].extend(mats)  # a lone metal material joins the main atlas
            continue
    for gname, mats in list(groups.items()):
        if gname == "metal" and len(mats) < 2:
            continue
        imgs, arrs = [], []
        for m in mats:
            img = v._base_image(m)
            if img is None or img.size[0] == 0:
                b = v._principled(m)
                col = _srgb(b.inputs["Base Color"].default_value[:3]) if b else np.array([0.5, 0.5, 0.5])
                a = np.ones((8, 8, 3)) * col
            else:
                a = _img_array(img).astype(np.float32)
            for rx, rects in (_MAT_PAINT.get(path.stem.split("_lod")[0]) or {}).items():  # build-script paint-out, per source material
                if re.search(rx, m.name):
                    a = _paint_array(a.copy(), rects)
            imgs.append(m); arrs.append(a)
            if os.environ.get("ATLAS_DUMP"):  # review aid: every material's tile as a PNG, to read paint-out rectangles off
                dump = Path(os.environ["ATLAS_DUMP"]) / path.stem
                dump.mkdir(parents=True, exist_ok=True)
                h_, w_ = a.shape[:2]
                di = bpy.data.images.new("dump_" + m.name, w_, h_, alpha=False)
                d4 = np.ones((h_, w_, 4), dtype=np.float32); d4[..., :3] = np.clip(a, 0, 1)
                di.pixels.foreach_set(d4.ravel()); di.update()
                di.filepath_raw = str(dump / (re.sub(r"[^A-Za-z0-9_.-]", "_", m.name) + ".png")); di.file_format = "PNG"; di.save()
                bpy.data.images.remove(di)
        scale = 1.0
        for _ in range(12):
            sizes = [(max(1, int(a.shape[1] * scale)), max(1, int(a.shape[0] * scale))) for a in arrs]
            area = sum((w + 2 * gutter) * (h + 2 * gutter) for w, h in sizes)
            done = None
            for W, H in ((128, 128), (256, 128), (256, 256), (512, 256), (512, 512), (1024, 512), (1024, 1024)):
                if W > max_px or H > max_px or W * H < area:
                    continue
                pos = _pack(sizes, W, H, gutter)
                if pos:
                    done = (W, H, pos)
                    break
            if done:
                break
            scale *= 0.85
        W, H, pos = done
        atlas = np.zeros((H, W, 3), dtype=np.float32)
        place = {}
        for m, a, (w, h), (x, y) in zip(imgs, arrs, sizes, pos):
            if (w, h) != (a.shape[1], a.shape[0]):
                yi = (np.arange(h) * a.shape[0] / h).astype(int); xi = (np.arange(w) * a.shape[1] / w).astype(int)
                a = a[yi][:, xi]
            padded = np.pad(a, ((gutter, gutter), (gutter, gutter), (0, 0)), mode="edge")
            atlas[y - gutter:y + h + gutter, x - gutter:x + w + gutter] = padded
            place[m.name] = (x, y, w, h)
        img = bpy.data.images.new(f"atlas_{gname}", W, H, alpha=False)
        px4 = np.ones((H, W, 4), dtype=np.float32); px4[..., :3] = atlas
        img.pixels.foreach_set(px4.ravel()); img.update()
        img.filepath_raw = str(tmp / f"atlas_{gname}.png"); img.file_format = "PNG"; img.save()
        img.source = "FILE"; img.filepath = str(tmp / f"atlas_{gname}.png"); img.reload()
        nm = bpy.data.materials.new(f"atlas_{gname}")
        nm.use_nodes = True
        nm.use_backface_culling = all(m.use_backface_culling for m in mats)
        nb = v._principled(nm)
        tex = nm.node_tree.nodes.new("ShaderNodeTexImage"); tex.image = img
        nm.node_tree.links.new(tex.outputs["Color"], nb.inputs["Base Color"])
        mets = [v._principled(m).inputs["Metallic"].default_value for m in mats if v._principled(m)]
        rgh = [v._principled(m).inputs["Roughness"].default_value for m in mats if v._principled(m)]
        nb.inputs["Metallic"].default_value = float(np.mean(mets)) if mets else 0.0
        nb.inputs["Roughness"].default_value = float(np.mean(rgh)) if rgh else 0.6
        spanning = 0
        for o in meshes:
            me = o.data
            slots = {i: place[m.name] for i, m in enumerate(me.materials) if m and m.name in place}
            if not slots:
                continue
            if nm.name not in [m.name for m in me.materials if m]:
                me.materials.append(nm)
            ni = [i for i, m in enumerate(me.materials) if m == nm][0]
            uv = np.empty(len(me.loops) * 2, dtype=np.float64); me.uv_layers[0].data.foreach_get("uv", uv); uv = uv.reshape(-1, 2)
            for p in me.polygons:
                if p.material_index not in slots:
                    continue
                x, y, w, h = slots[p.material_index]
                sl = slice(p.loop_start, p.loop_start + p.loop_total)
                u = uv[sl]
                off = np.floor(u.min(0) + 1e-6)
                if (np.floor(u.max(0) - 1e-6) != off).any():
                    spanning += 1
                u = np.clip(u - off, 0.0, 1.0)
                uv[sl, 0] = (x + u[:, 0] * w) / W
                uv[sl, 1] = (y + u[:, 1] * h) / H
                p.material_index = ni
            me.uv_layers[0].data.foreach_set("uv", uv.astype(np.float32).ravel())
            while len(me.uv_layers) > 1:
                me.uv_layers.remove(me.uv_layers[-1])
            v._drop_unused_slots(o)
        report["groups"][gname] = {"materials": [m.name for m in mats], "atlas_px": [W, H], "scale": round(scale, 3),
                                   "faces_spanning_tiles": spanning}
        if os.environ.get("ATLAS_DUMP"):  # x, y, w, h of every material's tile in atlas pixels (y from the bottom)
            print("ATLAS_TILES", path.stem, gname, W, H, json.dumps({k: list(t) for k, t in place.items()}))
    info = c.export_glb(path)
    report["materials_after"] = len(info["materials"])
    report["triangles"] = info["triangles"]
    report["kb"] = info["bytes"] // 1024
    print("ATLAS", json.dumps(report))
    return report


def atlas_model(pid, out_dir):
    out_dir = Path(out_dir)
    name = v.CONFS[pid]["name"]
    man_p = out_dir / f"{name}.json"
    man = json.loads(man_p.read_text(encoding="utf-8"))
    if man.get("atlas"):  # already packed (vehicles.py writes a fresh manifest when it rebuilds the model)
        print("ATLAS", pid, "already done"); return man["atlas"]["lods"]
    reps = []
    for i, l in enumerate(man["lods"]):
        # LOD0 keeps the texel density of its source textures (up to 1024 px, a recorded exception to the
        # 512 px car figure); the far LODs (28 m and more) get at most 512 px
        reps.append(atlas_glb(out_dir / l["file"], max_px=1024 if i == 0 else 512))
        info = c.glb_info(out_dir / l["file"])
        l["bytes"] = info["bytes"]; l["textures"] = info["textures"]; l["triangles"] = info["triangles"]
    man["atlas"] = {"how": "textured materials packed into atlas_base (and atlas_metal) per LOD by "
                           "tools/blender/real/vehicles_rework.py atlas; `paint` stays apart",
                    "lods": [{"file": r["file"], "materials": r["materials_after"], "groups": r["groups"]} for r in reps]}
    man["measured"]["materials"] = reps[0]["materials_after"]
    man_p.write_text(json.dumps(man, indent=1, ensure_ascii=False) + "\n", encoding="utf-8", newline="\n")
    return reps


# ====================================================================== D1 clean source (V3)

D1_CLEAN = TMP / "D1_clean" / "motorbike_125_clean.glb"
D1 = {
    "front": "-y", "length_m": 2.02,
    # read off the ortho side view of the source after orient + scale (Blender metres, front +Y):
    # rear hub (y, z, r) and front hub before levelling; the bike stands nose-up on its centre stand
    "rear": (-0.553, 0.298, 0.293), "front_hub": (0.712, 0.403, 0.30),
    "stand_box": (-0.20, 0.20, -0.25, 0.12, -0.05, 0.45),  # the centre stand: islands wholly inside that reach below 0.15 m
    "tyre_half_w": 0.075,
    "voxel": 0.0045, "solidify": 0.004,
    # the body shell is thickened more before its remesh: a thin shell (mudguard, side covers) collapsed
    # to a few thousand triangles pokes its inner side through the outer one (dark triangles)
    "body_voxel": 0.006, "body_solidify": 0.009,
    # body and wheel hubs are remeshed and decimated; each tyre is replaced by a clean round tyre
    # (`tyre`: 32 segments, 7-step profile, from the rim lip at 0.70 r out to r), baked like the rest
    "targets": {"body": 4450, "wheel": 280}, "tex_px": 1024,
    "tyre": {"segments": 32, "cut": 0.70, "bead": 0.69},
    "uv_body": 0.84,  # body and hubs fill the lower-left 0.84 of the sheet, the two tyre strips sit above
    # a wheel island reaching farther than 0.45 r from the hub and beside the tyre is the chain, not the wheel
    "chain_r": 0.45,
    # the rear plate is green in the source and its edges and sides sit in several places on the sheet:
    # every clearly green texel becomes the plain plate white
    "green_to": (0.86, 0.86, 0.84),
    # sheet coordinates (x from the left, y from the top). "patch" = blend of the four borders plus the
    # grain of a neighbouring block (no flat square on the mottled paint)
    "paint": {"material_baseColor.jpeg": [# rear number plate face and its rim (green in the source): plain
                                          # white, no lettering
                                          (0.0, 0.645, 0.055, 0.715, "color", (0.86, 0.86, 0.84)),
                                          (0.384, 0.643, 0.433, 0.713, "color", (0.86, 0.86, 0.84)),
                                          # its plate lettering, on a dark panel near the plate
                                          (0.668, 0.611, 0.704, 0.661, "color", (0.118, 0.11, 0.114)),
                                          # the four engine-size script decals with their swooshes (two on the
                                          # tank, two on the side panels)
                                          (0.222, 0.502, 0.263, 0.554, "patch"), (0.455, 0.158, 0.496, 0.206, "patch"),
                                          (0.586, 0.573, 0.613, 0.625, "patch"), (0.223, 0.602, 0.250, 0.652, "patch")]},
}


def _recolour_green(image_name, colour):
    """Every texel clearly greener than red and blue -> colour. Returns how many changed."""
    img = bpy.data.images[image_name]
    w, h = img.size
    px = np.empty(w * h * 4, dtype=np.float32)
    img.pixels.foreach_get(px)
    px = px.reshape(h, w, 4)
    r, g, b = px[..., 0], px[..., 1], px[..., 2]
    m = (g > r + 0.08) & (g > b + 0.08) & (g > 0.12)
    px[m, :3] = np.array(colour, dtype=np.float32)
    img.pixels.foreach_set(px.ravel())
    img.update()
    print("D1 green texels recoloured:", int(m.sum()))
    return int(m.sum())


def _patch_rect(image_name, rect):
    """Fill a rectangle (sheet coordinates) with a Coons blend of its four 3 px borders plus the fine
    grain of the most similar neighbouring block of the same size, so it matches the paint around it."""
    img = bpy.data.images[image_name]
    w, h = img.size
    px = np.empty(w * h * 4, dtype=np.float32)
    img.pixels.foreach_get(px)
    px = px.reshape(h, w, 4)
    x0, x1 = sorted((int(rect[0] * w), int(rect[2] * w)))
    y0, y1 = sorted((int((1.0 - rect[3]) * h), int((1.0 - rect[1]) * h)))
    bw, bh = x1 - x0, y1 - y0
    a = px[..., :3]
    B = a[max(0, y0 - 3):y0, x0:x1].mean(0)
    T = a[y1:y1 + 3, x0:x1].mean(0)
    Lc = a[y0:y1, max(0, x0 - 3):x0].mean(1)
    R = a[y0:y1, x1:x1 + 3].mean(1)
    u = np.linspace(0, 1, bw, dtype=np.float32)[None, :, None]
    t = np.linspace(0, 1, bh, dtype=np.float32)[:, None, None]
    c00, c10, c01, c11 = B[0], B[-1], T[0], T[-1]
    fill = ((1 - t) * B[None] + t * T[None] + (1 - u) * Lc[:, None] + u * R[:, None]
            - ((1 - u) * (1 - t) * c00 + u * (1 - t) * c10 + (1 - u) * t * c01 + u * t * c11))
    best = None
    for dy, dx in ((0, -bw - 4), (0, bw + 4), (-bh - 4, 0), (bh + 4, 0)):
        yy, xx = y0 + dy, x0 + dx
        if yy < 0 or xx < 0 or yy + bh > h or xx + bw > w:
            continue
        blk = a[yy:yy + bh, xx:xx + bw]
        d = float(np.abs(blk.mean((0, 1)) - fill.mean((0, 1))).sum() + blk.std((0, 1)).sum())
        if best is None or d < best[0]:
            best = (d, blk)
    if best is not None:
        blk = best[1]
        k = 7  # grain = the block minus its 15 px box blur
        pad = np.pad(blk, ((k, k), (k, k), (0, 0)), mode="edge")
        cs = np.pad(pad.cumsum(0).cumsum(1), ((1, 0), (1, 0), (0, 0)))
        n = 2 * k + 1
        blur = (cs[n:, n:] - cs[:-n, n:] - cs[n:, :-n] + cs[:-n, :-n]) / (n * n)
        fill = fill + np.clip(blk - blur[:bh, :bw], -0.08, 0.08)
    a[y0:y1, x0:x1] = np.clip(fill, 0, 1)
    px[..., :3] = a
    img.pixels.foreach_set(px.ravel())
    img.update()


def _tyre_fit(co, yc, zc, r, hw):
    """Refine a hand-measured wheel centre and radius on the tyre's outer surface (side view circle,
    trimmed least squares). The swing arm, chain and mudguard sit near the tyre, so a refit that
    moves more than 2 cm is rejected and the hand values are kept."""
    y0, z0, r0 = yc, zc, r
    for _ in range(3):
        d = np.sqrt((co[:, 1] - yc) ** 2 + (co[:, 2] - zc) ** 2)
        sel = co[(d > 0.92 * r) & (d < 1.06 * r) & (np.abs(co[:, 0]) < hw)]
        if len(sel) < 50:
            break
        A = np.c_[2 * sel[:, 1], 2 * sel[:, 2], np.ones(len(sel))]
        bb = sel[:, 1] ** 2 + sel[:, 2] ** 2
        sol = np.linalg.lstsq(A, bb, rcond=None)[0]
        yn, zn = sol[0], sol[1]
        rn = float(np.sqrt(max(sol[2] + yn ** 2 + zn ** 2, 1e-9)))
        res = np.abs(np.sqrt((sel[:, 1] - yn) ** 2 + (sel[:, 2] - zn) ** 2) - rn)
        keep = sel[res < np.percentile(res, 70)]
        A = np.c_[2 * keep[:, 1], 2 * keep[:, 2], np.ones(len(keep))]
        sol = np.linalg.lstsq(A, keep[:, 1] ** 2 + keep[:, 2] ** 2, rcond=None)[0]
        yc, zc = float(sol[0]), float(sol[1])
        r = float(np.sqrt(max(sol[2] + yc ** 2 + zc ** 2, 1e-9)))
    if abs(yc - y0) > 0.02 or abs(zc - z0) > 0.02 or abs(r - r0) > 0.02:
        return float(y0), float(z0), float(r0)
    return float(yc), float(zc), float(r)


def _remesh(o, voxel, thick, target):
    bpy.context.view_layer.objects.active = o
    sol = o.modifiers.new("solid", "SOLIDIFY"); sol.thickness = thick; sol.offset = 0.0; sol.use_rim = True
    bpy.ops.object.modifier_apply(modifier=sol.name)
    rm = o.modifiers.new("remesh", "REMESH"); rm.mode = "VOXEL"; rm.voxel_size = voxel; rm.use_smooth_shade = True
    bpy.ops.object.modifier_apply(modifier=rm.name)
    before = c.tri_count([o])
    if target:
        c.decimate(target, objs=[o])
    return before, c.tri_count([o])


def _cut_radius(o, centre, rcut):
    """Delete the faces of a wheel mesh whose centre lies farther than rcut from the hub (side view)."""
    bm = bmesh.new(); bm.from_mesh(o.data)
    cy, cz = centre[1], centre[2]
    dead = [f for f in bm.faces
            if math.hypot(f.calc_center_median().y - cy, f.calc_center_median().z - cz) > rcut]
    bmesh.ops.delete(bm, geom=dead, context="FACES")
    bm.to_mesh(o.data); bm.free()


def _join_into(target, other):
    """Join `other` into `target` (keeps target's name and data)."""
    bpy.ops.object.select_all(action="DESELECT")
    target.select_set(True); other.select_set(True)
    bpy.context.view_layer.objects.active = target
    bpy.ops.object.join()
    return target


TYRE_PROFILE = ((-0.7, 0.0), (-1.0, 0.38), (-0.9, 0.75), (-0.45, 1.0), (0.45, 1.0), (0.9, 0.75), (1.0, 0.38), (0.7, 0.0))


def _tyre_mesh(centre, r, r_in, xm, hw, n, band=(0.86, 0.065)):
    """A clean round tyre (axis X): TYRE_PROFILE (x / half width, (radius - bead) / (r - bead)) swept
    round in n segments, with a vertex ring at the very bottom so it stands on the ground; smooth shaded.
    UVs: one unbroken strip (u round the tyre, v across the profile) in the sheet band (v0, height), so
    the tyre stays one connected piece (vehicles.py finds wheels by connected pieces) and its tread runs on."""
    bm = bmesh.new()
    rings = []
    for k in range(n):
        an = 2 * math.pi * k / n - math.pi / 2
        ca, sa = math.cos(an), math.sin(an)
        ring = []
        for px_, pr in TYRE_PROFILE:
            rad = r_in + pr * (r - r_in)
            ring.append(bm.verts.new((xm + px_ * hw, centre[1] + rad * ca, centre[2] + rad * sa)))
        rings.append(ring)
    uvl = bm.loops.layers.uv.new("UVMap")
    np_ = len(TYRE_PROFILE) - 1
    for k in range(n):
        a_, b_ = rings[k], rings[(k + 1) % n]
        for j in range(np_):
            vs = [a_[j], b_[j], b_[j + 1], a_[j + 1]]
            uvs = [(k / n, j / np_), ((k + 1) / n, j / np_), ((k + 1) / n, (j + 1) / np_), (k / n, (j + 1) / np_)]
            f = bm.faces.new(vs)
            f.smooth = True
            for lp in f.loops:
                u_, v_ = uvs[vs.index(lp.vert)]
                lp[uvl].uv = (0.004 + u_ * 0.992, band[0] + v_ * band[1])
    # outward normals: every face points away from the tyre's own centre line (the bead circle)
    for f in bm.faces:
        cen = f.calc_center_median()
        dy, dz = cen.y - centre[1], cen.z - centre[2]
        rr = math.hypot(dy, dz) or 1.0
        mid_r = (r + r_in) / 2
        out = Vector((cen.x - xm, dy * (1 - mid_r / rr), dz * (1 - mid_r / rr)))
        f.normal_update()
        if f.normal.dot(out) < 0:
            f.normal_flip()
    bmesh.ops.triangulate(bm, faces=bm.faces)
    me = bpy.data.meshes.new("tyre")
    bm.to_mesh(me); bm.free()
    ob = bpy.data.objects.new("tyre", me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def d1_clean():
    """Level D1 onto both wheels, drop the stand, retopologise and bake: writes D1_CLEAN."""
    D1_CLEAN.parent.mkdir(parents=True, exist_ok=True)
    c.reset()
    c.import_gltf("D1")
    c.drop_empties_and_cameras()
    c.delete_faces_by_material(r"^ground$")
    for image, rects in D1["paint"].items():
        for x0, y0, x1, y1, mode, *col in rects:
            if mode == "patch":
                _patch_rect(image, (x0, y0, x1, y1))
            else:
                c.paint_rect(image, (x0, y0, x1, y1), mode=mode, color=col[0] if col else None)
        if D1.get("green_to"):
            log_green = _recolour_green(image, D1["green_to"])
    # write the painted pixels to files the bake reads (base colour at full size; data maps are not baked)
    c.cap_textures(TMP / "D1_clean" / "src_tex", base_px=4096, data_px=256)
    c.apply_transforms()
    c.orient(D1["front"], kind="vehicle")
    c.scale_to(D1["length_m"], "length")
    c.ground(); c.apply_transforms()
    for o in c.meshes():
        if not o.data.polygons:
            bpy.data.objects.remove(o, do_unlink=True)
    src = c.join(name="source")
    co = np.array([vv.co for vv in src.data.vertices])
    hw = D1["tyre_half_w"]
    ry, rz, rr = _tyre_fit(co, *D1["rear"], hw)
    fy, fz, fr = _tyre_fit(co, *D1["front_hub"], hw)
    # pitch the bike nose-down about the rear contact until both tyres touch the ground
    pitch = math.atan2((fz - fr) - (rz - rr), fy - ry)
    pivot = Vector((0.0, ry, rz - rr))
    M = Matrix.Translation(pivot) @ Matrix.Rotation(-pitch, 4, "X") @ Matrix.Translation(-pivot)
    src.data.transform(M)
    log = {"rear": [ry, rz, rr], "front": [fy, fz, fr], "pitch_deg": math.degrees(pitch)}
    # stand: islands wholly inside the stand box (after levelling)
    x0, x1, y0, y1, z0, z1 = D1["stand_box"]
    n = 0
    lab, flab, co = v._islands(src)
    boxes = v._island_boxes(lab, co)
    keys = {k for k, (lo, hi, _) in boxes.items() if lo[0] >= x0 and hi[0] <= x1 and lo[1] >= y0 and hi[1] <= y1
            and lo[2] >= z0 and hi[2] <= z1 and lo[2] < 0.15}
    if keys:
        bm = bmesh.new(); bm.from_mesh(src.data); bm.faces.ensure_lookup_table()
        dead = [bm.faces[i] for i, l in enumerate(flab) if int(l) in keys]
        n = len(dead)
        bmesh.ops.delete(bm, geom=dead, context="FACES")
        bm.to_mesh(src.data); bm.free()
    log["stand_islands"] = len(keys); log["stand_faces"] = n
    # re-ground (the levelled tyres touch z = 0)
    co = np.array([vv.co for vv in src.data.vertices])
    src.data.transform(Matrix.Translation((0, 0, -float(co[:, 2].min()))))
    co = np.array([vv.co for vv in src.data.vertices])
    # wheel centres after levelling
    wc = []
    for (yy, zz, r) in ((fy, fz, fr), (ry, rz, rr)):
        p = M @ Vector((0.0, yy, zz))
        wc.append((p.y, p.z - float(0), r))
    zmin_shift = 0.0
    wheels = []
    lab, flab, co = v._islands(src)
    boxes = v._island_boxes(lab, co)
    for (yy, zz, r), nm in zip(wc, ("wheel_front", "wheel_rear")):
        yy, zz, r = _tyre_fit(co, yy, zz + zmin_shift, r, hw)
        # tyre half width and middle: the sidewall band (0.85-0.98 r) within the tyre's reach
        d_ = np.sqrt((co[:, 1] - yy) ** 2 + (co[:, 2] - zz) ** 2)
        sw = co[(d_ > 0.85 * r) & (d_ < 0.98 * r) & (np.abs(co[:, 0]) < hw)]
        # the tyre is centred on the bike's middle plane; the chain side (-X) reads too wide, so the
        # narrower side gives the half width
        txm = 0.0
        sides_ = [np.abs(sw[m_, 0]) for m_ in (sw[:, 0] > 0, sw[:, 0] < 0) if m_.sum() > 20]
        thw = float(min(np.percentile(x_, 97) for x_ in sides_)) if sides_ else 0.05
        keys, chain = [], 0
        for k, (lo, hi, idx) in boxes.items():
            if lo[0] < -0.11 or hi[0] > 0.11:
                continue
            p = co[idx]
            dd = np.sqrt((p[:, 1] - yy) ** 2 + (p[:, 2] - zz) ** 2)
            if dd.max() <= r * 1.02 + 0.004:
                # chain links running off the sprocket: outside the hub zone and beside the tyre
                if dd.max() > D1["chain_r"] * r and np.abs(p[:, 0] - txm).max() > thw + 0.012:
                    chain += 1
                    continue
                keys.append(k)
        wheels.append({"name": nm, "centre": (0.0, yy, zz), "r": r, "keys": set(keys), "tyre_x": txm, "tyre_hw": thw})
        log[nm + "_chain_islands_to_body"] = chain
    owner = np.full(len(flab), -1)
    for wi, w in enumerate(wheels):
        m = np.isin(flab, list(w["keys"]))
        owner[m & (owner == -1)] = wi
    hi_parts = {"body": src}
    rem = owner
    for wi, w in enumerate(wheels):
        mask = rem == wi
        o = v._split_faces(src, mask, w["name"] + "_src")
        rem = rem[~mask]
        hi_parts[w["name"]] = o
        log[w["name"]] = {"centre": [round(x, 4) for x in w["centre"]], "r": round(w["r"], 4), "islands": len(w["keys"]),
                          "tyre_x": round(w["tyre_x"], 4), "tyre_half_w": round(w["tyre_hw"], 4)}
    # low-poly copies: thicken, voxel remesh, decimate
    lows = {}
    tyre_from = {}  # low wheel -> index of its first tyre face (the tyre is joined after the hub)
    for nm, o in hi_parts.items():
        lo_o = o.copy(); lo_o.data = o.data.copy(); lo_o.name = nm + "_low"
        bpy.context.scene.collection.objects.link(lo_o)
        lo_o.data.materials.clear()
        tgt = D1["targets"]["body"] if nm == "body" else D1["targets"]["wheel"]
        vox = D1["voxel"] if nm == "body" else D1["voxel"] * 0.8
        if nm == "body":
            before, after = _remesh(lo_o, D1["body_voxel"], D1["body_solidify"], tgt)
        else:  # the hub only: the remeshed tyre is cut off and rebuilt round (a decimated tyre goes polygonal)
            w = next(w_ for w_ in wheels if w_["name"] == nm)
            before, _ = _remesh(lo_o, vox, D1["solidify"], None)
            _cut_radius(lo_o, w["centre"], D1["tyre"]["cut"] * w["r"])
            c.decimate(tgt, objs=[lo_o])
            after = c.tri_count([lo_o])
            band = (D1["uv_body"] + 0.01 + 0.075 * (0 if nm == "wheel_front" else 1), 0.065)
            tyre = _tyre_mesh(w["centre"], w["r"], D1["tyre"]["bead"] * w["r"], w["tyre_x"], w["tyre_hw"],
                              D1["tyre"]["segments"], band)
            log[nm + "_tyre_tris"] = c.tri_count([tyre])
            if not lo_o.data.uv_layers:
                lo_o.data.uv_layers.new(name="UVMap")
            n_hub = len(lo_o.data.polygons)
            lo_o = _join_into(lo_o, tyre)
            tyre_from[nm] = n_hub
        log[nm + "_remesh"] = [before, after]
        lows[nm] = lo_o
    # one UV layout for the three low meshes, one baked base-colour image: body and hubs by smart
    # project into the lower-left uv_body square, the tyres keep their own strips in the band above
    bpy.ops.object.select_all(action="DESELECT")
    for nm, o in lows.items():
        o.select_set(True)
        if not o.data.uv_layers:
            o.data.uv_layers.new(name="UVMap")
        t0 = tyre_from.get(nm, len(o.data.polygons))
        for pi, poly in enumerate(o.data.polygons):
            poly.select = pi < t0
    bpy.context.view_layer.objects.active = lows["body"]
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.004, scale_to_bounds=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    for nm, o in lows.items():
        me = o.data
        t0 = tyre_from.get(nm, len(me.polygons))
        uv = np.empty(len(me.loops) * 2, dtype=np.float32); me.uv_layers[0].data.foreach_get("uv", uv); uv = uv.reshape(-1, 2)
        lend = me.polygons[t0].loop_start if t0 < len(me.polygons) else len(me.loops)
        uv[:lend] *= D1["uv_body"]
        me.uv_layers[0].data.foreach_set("uv", uv.ravel())
    px = D1["tex_px"]
    img = bpy.data.images.new("motorbike_125_baked", px, px, alpha=False)
    mat = bpy.data.materials.new("bike")
    mat.use_nodes = True
    tex = mat.node_tree.nodes.new("ShaderNodeTexImage"); tex.image = img
    mat.node_tree.links.new(tex.outputs["Color"], v._principled(mat).inputs["Base Color"])
    v._principled(mat).inputs["Roughness"].default_value = 0.5
    mat.node_tree.nodes.active = tex
    for o in lows.values():
        o.data.materials.append(mat)
    # source materials: base colour -> emission (bake EMIT gives the plain albedo, metal parts included)
    for m in {m for o in hi_parts.values() for m in o.data.materials if m}:
        bimg = v._base_image(m)
        nt = m.node_tree
        out = next(n for n in nt.nodes if n.type == "OUTPUT_MATERIAL")
        em = nt.nodes.new("ShaderNodeEmission")
        if bimg is not None:
            t2 = nt.nodes.new("ShaderNodeTexImage"); t2.image = bimg
            nt.links.new(t2.outputs["Color"], em.inputs["Color"])
        else:
            em.inputs["Color"].default_value = v._principled(m).inputs["Base Color"].default_value
        nt.links.new(em.outputs["Emission"], out.inputs["Surface"])
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = 4
    sc.render.bake.use_selected_to_active = True
    sc.render.bake.margin = 6
    sc.render.bake.use_clear = False
    pairs = [("body", ["body"]), ("wheel_front", ["wheel_front"]), ("wheel_rear", ["wheel_rear"])]
    # two passes: a tight cage first (the right surface on thin parts), then a wider one only for the
    # texels the first pass missed (a miss stays black: the dark specks on the mudguard). Which texels a
    # pass reached comes from baking the same pass with every source surface emitting plain white.
    white = bpy.data.materials.new("bake_white")
    white.use_nodes = True
    wnt = white.node_tree
    wem = wnt.nodes.new("ShaderNodeEmission"); wem.inputs["Color"].default_value = (1, 1, 1, 1)
    wnt.links.new(wem.outputs["Emission"], next(n for n in wnt.nodes if n.type == "OUTPUT_MATERIAL").inputs["Surface"])
    hi_slots = {o.name: list(o.data.materials) for o in hi_parts.values()}

    def _bake(cage, dist, as_white):
        for o in hi_parts.values():
            for i_, m_ in enumerate(hi_slots[o.name]):
                o.data.materials[i_] = white if as_white else m_
        im_ = bpy.data.images.new("bake_pass", px, px, alpha=False)
        tex.image = im_
        mat.node_tree.nodes.active = tex
        sc.render.bake.cage_extrusion = cage
        sc.render.bake.max_ray_distance = dist
        for low, highs in pairs:
            bpy.ops.object.select_all(action="DESELECT")
            for h in highs:
                hi_parts[h].select_set(True)
            lows[low].select_set(True)
            bpy.context.view_layer.objects.active = lows[low]
            bpy.ops.object.bake(type="EMIT")
        arr = np.empty(px * px * 4, dtype=np.float32)
        im_.pixels.foreach_get(arr)
        bpy.data.images.remove(im_)
        return arr.reshape(px, px, 4)

    passes = []
    for cage, dist in ((0.012, 0.03), (0.03, 0.08)):
        hit = _bake(cage, dist, True)[..., :3].mean(-1) > 0.5
        passes.append((_bake(cage, dist, False), hit))
    for o in hi_parts.values():
        for i_, m_ in enumerate(hi_slots[o.name]):
            o.data.materials[i_] = m_
    (a0, h0), (a1, h1) = passes
    miss0, miss1 = ~h0, ~h1
    out = a0.copy()
    take = miss0 & ~miss1
    out[take] = a1[take]
    hole = miss0 & miss1
    log["bake_texels"] = {"pass1_missed": int(miss0.sum()), "filled_by_pass2": int(take.sum()), "empty": int(hole.sum())}
    # what neither pass reached (the space between UV islands, mostly): grow the colours outwards
    rgb = out[..., :3]
    for _ in range(24):
        if not hole.any():
            break
        acc = np.zeros_like(rgb); cnt = np.zeros(hole.shape, dtype=np.float32)
        for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            sh_ok = np.roll(~hole, (dy, dx), (0, 1))
            acc += np.roll(rgb, (dy, dx), (0, 1)) * sh_ok[..., None]
            cnt += sh_ok
        grow = hole & (cnt > 0)
        rgb[grow] = acc[grow] / cnt[grow][:, None]
        hole = hole & ~grow
    rgb[hole] = 0.2
    out[..., :3] = rgb; out[..., 3] = 1.0
    img.pixels.foreach_set(out.ravel()); img.update()
    tex.image = img
    img.filepath_raw = str(D1_CLEAN.parent / "motorbike_125_baked.png"); img.file_format = "PNG"; img.save()
    for o in hi_parts.values():
        bpy.data.objects.remove(o, do_unlink=True)
    for nm, o in lows.items():
        o.name = nm; o.data.name = nm
    img.source = "FILE"; img.filepath = str(D1_CLEAN.parent / "motorbike_125_baked.png"); img.reload()
    info = c.export_glb(D1_CLEAN)
    log["clean"] = {"triangles": info["triangles"], "kb": info["bytes"] // 1024}
    print("D1_CLEAN", json.dumps(log))
    return log


# ====================================================================== hooks for vehicles.py

def _d1_key():
    """What the clean D1 depends on: the D1 table and the code of this file."""
    import hashlib
    h = hashlib.sha1(json.dumps(D1, sort_keys=True, default=str).encode())
    h.update(Path(__file__).read_bytes())
    return h.hexdigest()


def before_build(pid):
    """D1: (re)build the clean source when it is missing or its inputs changed since it was made."""
    if pid != "D1":
        return
    stamp = D1_CLEAN.with_suffix(".key")
    if D1_CLEAN.exists() and stamp.exists() and stamp.read_text().strip() == _d1_key():
        return
    d1_clean()
    stamp.write_text(_d1_key())


def after_build(pid, out_dir):
    if pid in FAR:
        build_far(pid, out_dir)
    if v.CONFS[pid].get("atlas"):
        atlas_model(pid, out_dir)


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    mode = args[0]
    if mode == "d1clean":
        d1_clean()
        D1_CLEAN.with_suffix(".key").write_text(_d1_key())
        return
    out_dir = Path(args[1])
    ids = args[2:] or (list(FAR) if mode == "far" else ["I1", "L1"])
    for pid in ids:
        if mode == "far":
            build_far(pid, out_dir)
        elif mode == "atlas":
            atlas_model(pid, out_dir)


if __name__ == "__main__":
    main()
