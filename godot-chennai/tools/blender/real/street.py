"""Batch 2, street life: rebuilds every model of the batch from D:/chennai-asset-src (headless).

    blender -b --factory-startup --python tools/blender/real/street.py -- [out_dir] [PICK ...]

out_dir defaults to godot-chennai/assets/real/street. With pick ids (SHP1 CRT1 GRO1 DLY1 PWR1 RDF1
WAT1 VEG1 FRU1 CHR1) only those are rebuilt; index.json keeps the other rows. Every asset gets
<name>.glb, <name>_lod1.glb (+ _lod2.glb where the kind has one) and <name>.json. A failing model
is written to index.json as status "fail" with the error, and the batch goes on.

Per-model choices (sizes, paint-outs, splits) are in CONF below; the coordinates of paint-outs were
read off the texsheets (python -I common.py texsheet ...). See README.md in this folder.
"""
from __future__ import annotations

import json
import math
import sys
import traceback
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import common as c  # noqa: E402

import bmesh  # noqa: E402
import bpy  # noqa: E402
import numpy as np  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

HERE = Path(__file__).resolve().parent
BUDGETS = json.loads((HERE / "budgets.json").read_text(encoding="utf-8"))["kinds"]
TEX_TMP = c.TMP_ROOT / "street" / "_tex"

# Every asset uses the official kind of its pick (budgets.json picks_to_kinds); the fix round dropped
# the self-made kinds (street_pole, wire_span, small_street_prop, hanging_produce).
PICK_KINDS = json.loads((HERE / "budgets.json").read_text(encoding="utf-8"))["picks_to_kinds"]


def kind_budget(kind: str) -> dict:
    return dict(BUDGETS[kind])


# ------------------------------------------------------------------ extra helpers

def joined() -> object:
    c.apply_transforms()
    return c.join(name="Model")


def face_islands(obj) -> np.ndarray:
    """Island label per face (faces sharing a vertex are one island), with numpy pointer jumping."""
    me = obj.data
    nv = len(me.vertices)
    ed = np.empty(len(me.edges) * 2, dtype=np.int64)
    me.edges.foreach_get("vertices", ed)
    ed = ed.reshape(-1, 2)
    lab = np.arange(nv, dtype=np.int64)
    while True:
        a = lab[ed[:, 0]]; b = lab[ed[:, 1]]
        m = np.minimum(a, b)
        new = lab.copy()
        np.minimum.at(new, ed[:, 0], m)
        np.minimum.at(new, ed[:, 1], m)
        for _ in range(8):
            new = new[new]
        if np.array_equal(new, lab):
            break
        lab = new
    ls = np.empty(len(me.polygons), dtype=np.int64)
    me.polygons.foreach_get("loop_start", ls)
    lv = np.empty(len(me.loops), dtype=np.int64)
    me.loops.foreach_get("vertex_index", lv)
    return lab[lv[ls]]


def face_centres(obj) -> np.ndarray:
    fc = np.empty(len(obj.data.polygons) * 3, dtype=np.float64)
    obj.data.polygons.foreach_get("center", fc)
    return fc.reshape(-1, 3)


def keep_faces(obj, keep: np.ndarray) -> None:
    """Delete every face whose mask entry is False (and the loose verts left)."""
    bm = bmesh.new(); bm.from_mesh(obj.data)
    bm.faces.ensure_lookup_table()
    gone = [f for f, k in zip(bm.faces, keep) if not k]
    bmesh.ops.delete(bm, geom=gone, context="FACES")
    loose = [v for v in bm.verts if not v.link_faces]
    bmesh.ops.delete(bm, geom=loose, context="VERTS")
    bm.to_mesh(obj.data); bm.free()
    obj.data.update()


def island_boxes(obj, lab: np.ndarray) -> dict:
    """{label: (lo, hi, faces)} from face centres."""
    fc = face_centres(obj)
    out = {}
    order = np.argsort(lab, kind="stable")
    ls = lab[order]
    cuts = np.flatnonzero(np.diff(ls)) + 1
    for grp in np.split(order, cuts):
        p = fc[grp]
        out[int(lab[grp[0]])] = (p.min(0), p.max(0), len(grp))
    return out


def cluster_islands(boxes: dict, pad: float) -> list[list[int]]:
    """Group islands whose XY boxes (grown by pad) overlap: a basket and its heap become one unit."""
    keys = list(boxes)
    parent = {k: k for k in keys}

    def find(k):
        while parent[k] != k:
            parent[k] = parent[parent[k]]
            k = parent[k]
        return k
    for i, a in enumerate(keys):
        la, ha, _ = boxes[a]
        for b in keys[i + 1:]:
            lb, hb, _ = boxes[b]
            if la[0] - pad <= hb[0] and lb[0] - pad <= ha[0] and la[1] - pad <= hb[1] and lb[1] - pad <= ha[1]:
                parent[find(a)] = find(b)
    groups = {}
    for k in keys:
        groups.setdefault(find(k), []).append(k)
    out = sorted(groups.values(), key=lambda g: (round(float(min(boxes[k][0][0] for k in g)), 2),
                                                  round(float(min(boxes[k][0][1] for k in g)), 2)))
    return out


def yaw_long_axis_to_x() -> float:
    """Rotate about Z so the model's longest horizontal direction (PCA of its vertices) lies on X."""
    pts = []
    for o in c.meshes():
        co = np.empty(len(o.data.vertices) * 3); o.data.vertices.foreach_get("co", co)
        co = co.reshape(-1, 3)
        mw = np.array(o.matrix_world)
        pts.append(co @ mw[:3, :3].T + mw[:3, 3])
    p = np.concatenate(pts)[:, :2]
    p = p - p.mean(0)
    w, v = np.linalg.eigh(p.T @ p)
    ax = v[:, np.argmax(w)]
    ang = -math.atan2(ax[1], ax[0])
    root = c.make_root()
    root.matrix_world = Matrix.Rotation(ang, 4, "Z") @ root.matrix_world
    bpy.context.view_layer.update()
    return math.degrees(ang)


def ground_at_base(height: float = 0.4) -> None:
    """Lowest point on z = 0 and X/Y centred on the base (the vertices within `height` of the
    bottom), not on the whole box: a pole's origin stays at its foot even with a long arm."""
    lo, hi = c.bounds()
    pts = []
    for o in c.meshes():
        co = np.empty(len(o.data.vertices) * 3); o.data.vertices.foreach_get("co", co)
        co = co.reshape(-1, 3)
        mw = np.array(o.matrix_world)
        w = co @ mw[:3, :3].T + mw[:3, 3]
        pts.append(w[w[:, 2] < lo.z + height])
    p = np.concatenate(pts)
    cx, cy = (p[:, 0].min() + p[:, 0].max()) / 2, (p[:, 1].min() + p[:, 1].max()) / 2
    root = c.make_root()
    root.matrix_world = Matrix.Translation(Vector((-cx, -cy, -lo.z))) @ root.matrix_world
    bpy.context.view_layer.update()


def principled(mat):
    return next((n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None) if mat and mat.node_tree else None


def drop_maps(roles: tuple = ("normal",), materials: str = ".*") -> list[str]:
    """Unlink normal / emission / specular textures (flat or black maps waste bytes). The exporter
    only writes images that still feed the BSDF."""
    import re
    rx = re.compile(materials, re.I)
    done = []
    for m in bpy.data.materials:
        p = principled(m)
        if p is None or not rx.search(m.name):
            continue
        for inp in p.inputs:
            name = inp.name
            want = (("normal" in roles and name == "Normal") or ("emission" in roles and name.startswith("Emission"))
                    or ("specular" in roles and name.startswith("Specular")) or ("orm" in roles and name in ("Roughness", "Metallic")))
            if want and inp.is_linked:
                for l in list(inp.links):
                    m.node_tree.links.remove(l)
                done.append(f"{m.name}.{name}")
        if "emission" in roles and "Emission Strength" in p.inputs:
            p.inputs["Emission Strength"].default_value = 0.0
    return done


def base_image(mat):
    p = principled(mat)
    if p is None or not p.inputs["Base Color"].is_linked:
        return None
    n = p.inputs["Base Color"].links[0].from_node
    while n.type != "TEX_IMAGE":
        ins = [i for i in n.inputs if i.is_linked]
        if not ins:
            return None
        n = ins[0].links[0].from_node
    return n.image


def fold_flat_material(src_pattern: str, into: str, rect: tuple, colour=None) -> None:
    """Merge a flat-coloured material into another one (one draw call fewer): paint `rect` of the
    target's base texture (texsheet fractions) with the source's mean colour, move the source's
    faces onto the target and squash their UVs into the rect's centre."""
    import re
    rx = re.compile(src_pattern, re.I)
    obj = c.meshes()[0]
    me = obj.data
    mats = list(me.materials)
    ti = next(i for i, m in enumerate(mats) if m and m.name == into)
    si = [i for i, m in enumerate(mats) if m and rx.search(m.name) and i != ti]
    img_t = base_image(mats[ti])
    if rect is None:  # find free texture cells: the target's UV triangles marked by their boxes
        n = 24
        occ = np.zeros((n, n), bool)  # [row from top, col]
        uvl = me.uv_layers.active.data
        for poly in me.polygons:
            if poly.material_index != ti:
                continue
            us = [uvl[li].uv for li in poly.loop_indices]
            u0 = min(u.x for u in us) % 1.0; u1 = u0 + (max(u.x for u in us) - min(u.x for u in us))
            v0 = min(u.y for u in us) % 1.0; v1 = v0 + (max(u.y for u in us) - min(u.y for u in us))
            occ[max(0, int((1 - min(v1, 1)) * n) - 1):min(n, int((1 - v0) * n) + 2),
                max(0, int(u0 * n) - 1):min(n, int(min(u1, 1) * n) + 2)] = True
        free = [(r, q) for r in range(n) for q in range(n - 1) if not occ[r, q] and not occ[r, q + 1]]
        if not free:
            raise RuntimeError("no free texture cells to fold materials into")
        r, q = free[0]
        rect = (q / n, r / n, (q + 1) / n, (r + 1) / n)
        print("fold: free cells at", rect, "of", len(free))
    for s in si:
        col = colour
        if col is None:
            img = base_image(mats[s])
            if img is not None:
                px = np.empty(img.size[0] * img.size[1] * 4, dtype=np.float32); img.pixels.foreach_get(px)
                col = tuple(float(v) for v in px.reshape(-1, 4)[:, :3].mean(0))
            else:
                col = tuple(principled(mats[s]).inputs["Base Color"].default_value[:3])
        c.paint_rect(img_t.name, rect, color=col, mode="color")
        u = (rect[0] + rect[2]) / 2
        v = 1.0 - (rect[1] + rect[3]) / 2
        uv = me.uv_layers.active.data
        for poly in me.polygons:
            if poly.material_index == s:
                poly.material_index = ti
                for li in poly.loop_indices:
                    uv[li].uv = (u, v)
        rect = (rect[2], rect[1], rect[2] + (rect[2] - rect[0]), rect[3])  # next one to the right
    # drop the now unused slots
    used = {p.material_index for p in me.polygons}
    for i in reversed(range(len(me.materials))):
        if i not in used:
            me.materials.pop(index=i)


def drop_small_islands(min_faces: int = 0, min_frac: float = 0.0) -> int:
    """Delete loose islands smaller than min_faces or min_frac of the biggest (scan floaters)."""
    obj = c.meshes()[0]
    lab = face_islands(obj)
    _, inv, cnt = np.unique(lab, return_inverse=True, return_counts=True)
    keep = (cnt[inv] >= min_faces) & (cnt[inv] >= min_frac * cnt.max())
    n = int((~keep).sum())
    if n:
        keep_faces(obj, keep)
    return n


def _collapse(o, ratio: float) -> None:
    bpy.context.view_layer.objects.active = o
    mod = o.modifiers.new("dec", "DECIMATE")
    mod.ratio = max(0.01, min(1.0, ratio))
    mod.use_collapse_triangulate = True
    while o.modifiers[0] != mod:
        bpy.ops.object.modifier_move_up(modifier=mod.name)
    bpy.ops.object.modifier_apply(modifier=mod.name)


def _cluster_verts(o, dist: float) -> None:
    _cluster_mesh(o.data, dist)


def _cluster_mesh(me, dist: float) -> None:
    bm = bmesh.new(); bm.from_mesh(me)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=dist)
    bmesh.ops.dissolve_degenerate(bm, edges=bm.edges, dist=dist * 0.01)
    seen = set(); dup = []
    for f in bm.faces:
        k = frozenset(v.index for v in f.verts)
        if len(k) < 3 or k in seen:
            dup.append(f)
        else:
            seen.add(k)
    bmesh.ops.delete(bm, geom=dup, context="FACES")
    bm.to_mesh(me); bm.free()


def decimate_robust(target: int, objs=None, passes: int = 4) -> int:
    """common.decimate with a fallback: Blender's collapse decimator stalls on meshes with
    non-manifold edges (GRO1 stops at 2.1k of a 600 target). When a pass removes under 3 %,
    vertices are clustered (merged within a growing distance, 0.4 % .. 10 % of the size) and
    the collapse runs again. Far LODs lose small parts first, which is what they should lose."""
    objs = c.meshes() if objs is None else objs
    for _ in range(passes):
        total = c.tri_count(objs)
        if total <= target * 1.08:
            return total
        for o in objs:
            _collapse(o, target / total)
        if c.tri_count(objs) > total * 0.97:
            break
    rel = 0.004
    while c.tri_count(objs) > target * 1.08 and rel <= 0.1:
        for o in objs:
            lo, hi = c.bounds([o])
            _cluster_verts(o, float(max(hi - lo)) * rel)
            t = c.tri_count(objs)
            if t > target * 1.08:
                _collapse(o, target / t)
        rel *= 1.6
    return c.tri_count(objs)


c.decimate = decimate_robust  # lod_chain() looks the name up in common's globals


# ------------------------------------------------------------------ gated LOD chain (fix round)
# The first build decimated each LOD blindly; the checker found LODs with lost pole shafts, shards
# below the ground and spikes. Every LOD is now chosen from several candidate reductions and must
# pass a shape test against LOD0 (bounds, voxel coverage, no stray geometry); it is re-grounded after.

def cluster_to(obj, target: int) -> int:
    """Vertex clustering (merge within a distance found by bisection) down to the target. It only
    moves vertices onto existing ones, so it cannot throw spikes past the model the way a stalled
    collapse can."""
    me = obj.data
    lo, hi = mesh_bounds(obj)
    size = float(max(hi - lo))
    a, b = 0.0005 * size, 0.25 * size
    best = None
    for _ in range(14):
        mid = (a * b) ** 0.5
        tmp = me.copy()
        _cluster_mesh(tmp, mid)
        tmp.calc_loop_triangles()
        n = len(tmp.loop_triangles)
        bpy.data.meshes.remove(tmp)
        if 0 < n <= target:
            best, b = mid, mid
        else:
            a = mid
    if best is not None:
        _cluster_mesh(me, best)
        me.update()
    return c.tri_count([obj])


def strict_collapse(obj, target: int) -> int:
    """Collapse until the mesh is AT or under the target (common.decimate allows +8 %)."""
    for _ in range(8):
        t = c.tri_count([obj])
        if t <= target:
            return t
        _collapse(obj, target / t * 0.995)
        if c.tri_count([obj]) >= t:
            break
    if c.tri_count([obj]) > target:
        decimate_robust(target, [obj])
        for _ in range(4):
            t = c.tri_count([obj])
            if t <= target:
                break
            _collapse(obj, target / t * 0.99)
    if c.tri_count([obj]) > target:
        cluster_to(obj, target)
    return c.tri_count([obj])


def mesh_points(obj) -> tuple:
    me = obj.data
    me.calc_loop_triangles()
    co = np.empty(len(me.vertices) * 3); me.vertices.foreach_get("co", co); co = co.reshape(-1, 3)
    mw = np.array(obj.matrix_world); co = co @ mw[:3, :3].T + mw[:3, 3]
    tri = np.empty(len(me.loop_triangles) * 3, dtype=np.int64); me.loop_triangles.foreach_get("vertices", tri)
    return co, tri.reshape(-1, 3)


def mesh_bounds(obj) -> tuple:
    co, tri = mesh_points(obj)
    used = co[np.unique(tri)] if len(tri) else co
    return used.min(0), used.max(0)


def sample_cloud(obj, step: float, n: int = 30000, edges: bool = True) -> np.ndarray:
    """Points on the surface (area weighted), the vertices and, with edges, every edge every step/2."""
    co, tri = mesh_points(obj)
    if not len(tri):
        return np.zeros((0, 3))
    a, b, cc = co[tri[:, 0]], co[tri[:, 1]], co[tri[:, 2]]
    area = 0.5 * np.linalg.norm(np.cross(b - a, cc - a), axis=1)
    rng = np.random.default_rng(7)
    idx = rng.choice(len(tri), n, p=area / area.sum()) if area.sum() > 0 else rng.integers(0, len(tri), n)
    r1 = np.sqrt(rng.random(n)); r2 = rng.random(n)
    out = [a[idx] * (1 - r1)[:, None] + b[idx] * (r1 * (1 - r2))[:, None] + cc[idx] * (r1 * r2)[:, None], co[np.unique(tri)]]
    if edges:
        e = np.unique(np.sort(np.concatenate([tri[:, [0, 1]], tri[:, [1, 2]], tri[:, [2, 0]]]), axis=1), axis=0)
        ln = np.linalg.norm(co[e[:, 0]] - co[e[:, 1]], axis=1)
        k = np.clip((ln / (step / 2)).astype(int) + 1, 1, 200)
        rep = np.repeat(np.arange(len(e)), k)
        t = (np.concatenate([np.arange(m) for m in k]) + 0.5) / k[rep]
        out.append(co[e[rep, 0]] * (1 - t)[:, None] + co[e[rep, 1]] * t[:, None])
    return np.concatenate(out)


_OFFS = np.array([(i, j, k) for i in (-1, 0, 1) for j in (-1, 0, 1) for k in (-1, 0, 1)], dtype=np.int64)


def _vox(pts: np.ndarray, lo: np.ndarray, h: float, dilate: bool = False) -> np.ndarray:
    v = np.floor((pts - lo) / h).astype(np.int64) + 4
    if dilate:
        v = (v[:, None, :] + _OFFS[None, :, :]).reshape(-1, 3)
    return np.unique(v[:, 0] * 1_000_000 + v[:, 1] * 1000 + v[:, 2])


class Ref:
    """LOD0's shape for the gate."""
    def __init__(self, obj):
        self.lo, self.hi = mesh_bounds(obj)
        self.h = float(max(self.hi - self.lo)) / 56.0
        pts = sample_cloud(obj, self.h, edges=False)
        self.A = _vox(pts, self.lo, self.h)
        self.Ad = _vox(pts, self.lo, self.h, dilate=True)


def lod_quality(ref: Ref, obj, loose: bool = False) -> dict:
    lo, hi = mesh_bounds(obj)
    ext = ref.hi - ref.lo
    tol = (0.08 * ext + 0.05) if loose else (0.07 * ext + 0.01)
    pts = sample_cloud(obj, ref.h)
    B = _vox(pts, ref.lo, ref.h)
    Bd = _vox(pts, ref.lo, ref.h, dilate=True)
    cov = float(np.isin(ref.A, Bd).mean())
    spur = float((~np.isin(B, ref.Ad)).sum()) / max(1, len(ref.A))
    dev = np.maximum(np.abs(lo - ref.lo), np.abs(hi - ref.hi))
    return {"coverage": round(cov, 3), "stray": round(spur, 4), "bounds_ok": bool((dev <= tol).all()),
            "below_ground_m": round(float(max(0.0, ref.lo[2] - lo[2])), 3), "lo": [round(float(x), 3) for x in lo],
            "hi": [round(float(x), 3) for x in hi]}


def passes(q: dict, cov_min: float, loose: bool = False) -> bool:
    """loose: the box proxy of a far LOD (boxes around round poles stick out a few cm by design)."""
    return q["coverage"] >= cov_min and q["stray"] <= (0.06 if loose else 0.04) and q["bounds_ok"] and q["below_ground_m"] <= 0.01


def island_vboxes(obj) -> tuple:
    """Face island labels plus per island vertex boxes (lo, hi) and face counts."""
    me = obj.data
    lab = face_islands(obj)
    co = np.empty(len(me.vertices) * 3); me.vertices.foreach_get("co", co); co = co.reshape(-1, 3)
    lt = np.empty(len(me.polygons), dtype=np.int64); me.polygons.foreach_get("loop_total", lt)
    lv = np.empty(len(me.loops), dtype=np.int64); me.loops.foreach_get("vertex_index", lv)
    keys, inv = np.unique(lab, return_inverse=True)
    li = np.repeat(inv, lt)
    lo = np.full((len(keys), 3), 1e9); hi = np.full((len(keys), 3), -1e9)
    np.minimum.at(lo, li, co[lv]); np.maximum.at(hi, li, co[lv])
    return inv, lo, hi, np.bincount(inv)


def prism_proxy(obj, budget: int, min_len: float = 0.45, ground_z: float = 0.0) -> None:
    """Replace the mesh by one 4-sided open box (8 triangles) per long part (pole, strut, crossarm,
    concrete foot), biggest first, until the budget is used: a far LOD for thin assemblies that
    the collapse decimator destroys. Each box takes the UV of its part's largest face."""
    me = obj.data
    inv, _, _, _ = island_vboxes(obj)
    co = np.empty(len(me.vertices) * 3); me.vertices.foreach_get("co", co); co = co.reshape(-1, 3)
    uvl = me.uv_layers.active.data
    parts = []
    for k in range(inv.max() + 1):
        faces = np.flatnonzero(inv == k)
        vid = np.unique(np.concatenate([list(me.polygons[int(f)].vertices) for f in faces]))
        p = co[vid]
        m = p.mean(0)
        w, v = np.linalg.eigh(np.cov((p - m).T) + np.eye(3) * 1e-12)
        v = v[:, ::-1]
        q = (p - m) @ v
        qlo, qhi = q.min(0), q.max(0)
        big = max(faces, key=lambda f: me.polygons[int(f)].area)
        uv = tuple(uvl[me.polygons[int(big)].loop_indices[0]].uv)
        parts.append({"len": float(qhi[0] - qlo[0]), "m": m, "v": v, "qlo": qlo, "qhi": qhi, "uv": uv})
    parts.sort(key=lambda d: -d["len"])
    bm = bmesh.new()
    uvlay = bm.loops.layers.uv.new("UVMap")
    used = 0
    for d in parts:
        if d["len"] < min_len or used + 8 > budget:
            continue
        a0, a1 = d["qlo"][0], d["qhi"][0]
        b0, b1 = d["qlo"][1], d["qhi"][1]
        c0, c1 = d["qlo"][2], d["qhi"][2]
        ring = [(b0, c0), (b1, c0), (b1, c1), (b0, c1)]
        vs = [[bm.verts.new(tuple(d["m"] + d["v"] @ np.array([a, bb, cc]))) for (bb, cc) in ring] for a in (a0, a1)]
        for i in range(4):
            j = (i + 1) % 4
            f = bm.faces.new((vs[0][i], vs[0][j], vs[1][j], vs[1][i]))
            for l in f.loops:
                l[uvlay].uv = d["uv"]
        used += 8
    for v in bm.verts:  # struts cut on the slant: their boxes would poke below the ground
        if v.co.z < ground_z:
            v.co.z = ground_z
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    for f in bm.faces:
        f.smooth = False
    bm.to_mesh(me); bm.free()
    me.update()


def _candidate(obj, start, method: str, target: int, diag: float, proxy_min_len: float, ground_z: float = 0.0):
    m = start.copy()
    obj.data = m
    if method == "proxy":
        prism_proxy(obj, target, proxy_min_len, ground_z)
        return m
    if method == "drop_small":
        inv, lo, hi, _ = island_vboxes(obj)
        small = np.linalg.norm(hi - lo, axis=1) < 0.03 * diag
        if small.any() and not small.all():
            keep_faces(obj, ~small[inv])
    if method == "planar":
        bm = bmesh.new(); bm.from_mesh(m)
        bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(4.0), use_dissolve_boundaries=False, verts=bm.verts,
                                 edges=bm.edges, delimit={"NORMAL", "MATERIAL", "SEAM", "SHARP", "UV"})
        bmesh.ops.triangulate(bm, faces=bm.faces)
        bm.to_mesh(m); bm.free()
    if method == "robust":
        decimate_robust(target, [obj])
    if method == "cluster":
        cluster_to(obj, target)
    strict_collapse(obj, target)
    return obj.data


def reground(obj, z: float) -> None:
    lo, _ = mesh_bounds(obj)
    if abs(lo[2] - z) > 1e-6:
        obj.data.transform(Matrix.Translation((0.0, 0.0, z - float(lo[2]))))
        obj.data.update()


def patch_glb(path: Path, alpha_mask: bool = False, unlit_off: bool = False) -> None:
    """Material fixes the Blender exporter cannot be asked for: BLEND -> MASK (alpha scissor:
    opaque sorting and shadows in Godot), and no KHR_materials_unlit (a scan's material lit by the sun)."""
    import struct
    doc, binary = c.read_glb(path)
    changed = False
    for m in doc.get("materials", []):
        if alpha_mask and m.get("alphaMode") == "BLEND":
            m["alphaMode"] = "MASK"; m["alphaCutoff"] = 0.5; changed = True
        if unlit_off and "KHR_materials_unlit" in m.get("extensions", {}):
            del m["extensions"]["KHR_materials_unlit"]
            if not m["extensions"]:
                del m["extensions"]
            pbr = m.setdefault("pbrMetallicRoughness", {})
            pbr["metallicFactor"] = 0.0; pbr["roughnessFactor"] = 0.8
            changed = True
    if unlit_off:
        for key in ("extensionsUsed", "extensionsRequired"):
            if key in doc:
                doc[key] = [e for e in doc[key] if e != "KHR_materials_unlit"]
                if not doc[key]:
                    del doc[key]
                changed = True
    if not changed:
        return
    jb = c._pad4(json.dumps(doc, separators=(",", ":")).encode("utf-8"), b" ")
    bb = c._pad4(binary)
    total = 12 + 8 + len(jb) + (8 + len(bb) if bb else 0)
    out = struct.pack("<4sII", b"glTF", 2, total) + struct.pack("<II", len(jb), 0x4E4F534A) + jb
    if bb:
        out += struct.pack("<II", len(bb), 0x004E4942) + bb
    Path(path).write_bytes(out)


def export_lod(path: Path, patch: dict) -> dict:
    c.export_glb(path)
    if patch:
        patch_glb(path, **patch)
    return c.glb_info(path)


def gated_lods(out_base: Path, obj, targets: list, tex_px: list, tex_tmp: Path, *, patch=None, proxy_lod2=False,
               proxy_min_len: float = 0.45, pre=None) -> tuple[list, list, list]:
    """LOD0 is already in obj (decimated, grounded, measured). For each further LOD the best passing
    candidate is exported; a relaxed target is tried before giving up. When nothing passes: LOD1
    keeps LOD0's geometry with smaller textures; LOD2 is left out (the asset hides after LOD1).
    Returns (lods, quality rows, problems)."""
    ref = Ref(obj)
    ground_z = float(ref.lo[2])
    diag = float(np.linalg.norm(ref.hi - ref.lo))
    lod0 = obj.data.copy()
    c.cap_textures(Path(tex_tmp) / "lod0", base_px=tex_px[0], data_px=min(512, tex_px[0]))
    lods = [export_lod(out_base.with_suffix(".glb"), patch)]
    quality = [{"lod": 0, "method": "lod0"}]
    problems = []
    prev = lod0
    for i, budget in enumerate(targets[1:], start=1):
        prev_t = lods[-1]["triangles"]
        cov_min = 0.88 if i == 1 else 0.8
        want = min(budget, prev_t // 2)
        starts = [("prev", prev), ("lod0", lod0)] + ([("pre", pre)] if pre is not None else [])
        chosen = None
        tries = []
        t = want
        while chosen is None and t <= min(budget, int(prev_t * 0.85)):
            best = None
            methods = ["collapse", "planar", "drop_small", "robust", "cluster"] + (["proxy"] if proxy_lod2 and i == 2 else [])
            for sname, start in starts:
                for meth in methods:
                    if meth == "proxy" and sname != "lod0":
                        continue
                    m = _candidate(obj, start, meth, t, diag, proxy_min_len, ground_z)
                    n = c.tri_count([obj])
                    loose = meth == "proxy"
                    q = lod_quality(ref, obj, loose) if n else {"coverage": 0, "stray": 1, "bounds_ok": False, "below_ground_m": 9}
                    ok = n <= t and n > 0 and passes(q, cov_min, loose)
                    tries.append({"from": sname, "method": meth, "target": t, "tris": n, "pass": ok, **q})
                    score = q["coverage"] - 5 * q["stray"]
                    if ok and (best is None or score > best[0]):
                        if best is not None:
                            bpy.data.meshes.remove(best[1])
                        best = (score, m, sname, meth, q, n)
                    else:
                        obj.data = lod0
                        bpy.data.meshes.remove(m)
            if best is not None:
                chosen = best
            else:
                t = int(t * 1.5) if int(t * 1.5) > t else t + 1
        print(f"LOD{i}: {len(tries)} candidates, chosen:", None if chosen is None else chosen[2:4] + (chosen[5],))
        Path(tex_tmp).mkdir(parents=True, exist_ok=True)
        (Path(tex_tmp) / f"lod{i}_tries.json").write_text(json.dumps(tries, indent=0))
        name = out_base.with_name(f"{out_base.stem}_lod{i}.glb")
        if chosen is None:
            if i == 1:
                obj.data = lod0
                problems.append(f"No reduction of LOD0 kept its shape, so LOD1 reuses LOD0's {prev_t} triangles with smaller textures")
                quality.append({"lod": 1, "method": "lod0_geometry", "coverage": 1.0, "stray": 0.0})
            else:
                obj.data = lod0
                if name.exists():
                    name.unlink()
                if prev_t <= budget:
                    problems.append(f"No LOD{i}: LOD{i - 1} is already {prev_t} triangles (within the LOD{i} budget of {budget}) and nothing smaller kept its shape, so LOD{i - 1} stays out to the LOD{i} hide distance")
                    quality.append({"lod": i, "method": "lod1_extended"})
                else:
                    problems.append(f"No LOD{i} kept its shape at or under {min(budget, int(prev_t * 0.85))} triangles: left out, the asset hides after LOD{i - 1}")
                break
        else:
            _, m, sname, meth, q, n = chosen
            obj.data = m
            reground(obj, ground_z)
            quality.append({"lod": i, "method": f"{meth} from {sname}", "coverage": q["coverage"], "stray": q["stray"],
                            "target": want})
            if n > want:
                problems.append(f"LOD{i} is {n} triangles, more than half of LOD{i - 1} ({want}): smaller ones lost the shape")
        c.cap_textures(Path(tex_tmp) / f"lod{i}", base_px=tex_px[i], data_px=min(512, tex_px[i]))
        info = export_lod(name, patch)
        info["lod"] = i
        lods.append(info)
        prev = obj.data
        print(f"LOD{i} {name.name}: {info['triangles']} tris, {info['bytes'] // 1024} KB")
    # clean stale higher LOD files from an earlier build
    for j in range(len(lods), 3):
        stale = out_base.with_name(f"{out_base.stem}_lod{j}.glb")
        if stale.exists():
            stale.unlink()
    return lods, quality, problems


def upstream_image(inp):
    if not inp.is_linked:
        return None
    n = inp.links[0].from_node
    for _ in range(8):
        if n.type == "TEX_IMAGE":
            return n.image
        ins = [i for i in n.inputs if i.is_linked]
        if not ins:
            return None
        n = ins[0].links[0].from_node
    return None


def drop_flat_maps() -> list[str]:
    """Unlink normal / roughness / metallic maps that are one flat value (wasted bytes); the flat
    value moves into the BSDF's own input."""
    done = []
    for m in bpy.data.materials:
        p = principled(m)
        if p is None:
            continue
        for name in ("Normal", "Roughness", "Metallic"):
            inp = p.inputs.get(name)
            if inp is None or not inp.is_linked:
                continue
            img = upstream_image(inp)
            if img is None or img.size[0] == 0:
                continue
            px = np.empty(img.size[0] * img.size[1] * 4, dtype=np.float32); img.pixels.foreach_get(px)
            rgb = px.reshape(-1, 4)[:, :3]
            if float(rgb.std(0).max()) < 0.02:
                if name == "Roughness":
                    inp.default_value = float(rgb[:, 1].mean())
                elif name == "Metallic":
                    inp.default_value = float(rgb[:, 2].mean())
                for l in list(inp.links):
                    m.node_tree.links.remove(l)
                done.append(f"{m.name}.{name}")
    return done


def tint_image(img_name: str, rgb: tuple, keep_shading: bool = True) -> None:
    """Recolour a texture: luminance relative to its mean drives the new colour (a plain plastic)."""
    img = bpy.data.images[img_name]
    px = np.empty(img.size[0] * img.size[1] * 4, dtype=np.float32); img.pixels.foreach_get(px)
    px = px.reshape(-1, 4)
    lum = px[:, :3] @ np.array([0.2126, 0.7152, 0.0722], dtype=np.float32)
    mask = px[:, :3].max(1) > 0.02  # the black padding between UV islands stays
    ref = float(np.median(lum[mask])) if mask.any() else 0.5
    k = np.clip(lum / max(ref, 1e-4), 0.6, 1.3) if keep_shading else np.ones_like(lum)
    px[mask, :3] = np.clip(np.array(rgb, dtype=np.float32)[None, :] * k[mask, None], 0, 1)
    img.pixels.foreach_set(px.ravel()); img.update()


# ------------------------------------------------------------------ finishing one asset

def finish(out: Path, asset_id: str, pick: str, kind: str, *, base: bool = False, tex_px=None,
           collision=None, extra=None, targets=None, overrides=None, patch=None, proxy_lod2: bool = False,
           keep_height: bool = False, no_lod2: str | None = None) -> dict:
    b = kind_budget(kind)
    if keep_height:
        pass  # wires: already placed, they keep their hanging height
    elif base:
        ground_at_base()
    else:
        c.ground()
    c.apply_transforms()
    for o in [o for o in bpy.context.scene.objects if o.type == "EMPTY"]:
        bpy.data.objects.remove(o, do_unlink=True)
    obj = c.join(name=asset_id)
    c.weld()
    smooth_by_angle(obj)
    dropped = drop_flat_maps()
    px = tex_px or [b["texture_px"], max(64, b["texture_px"] // 2), max(64, b["texture_px"] // 4)]
    c.cap_textures(TEX_TMP / asset_id, base_px=px[0], data_px=min(512, px[0]), overrides=overrides)
    tg = list(targets or [b["lod0"], b["lod1"]] + ([b["lod2"]] if b["lod2"] else []))
    if no_lod2:
        tg = tg[:2]
    pre = obj.data.copy()
    lo_pre, _ = mesh_bounds(obj)
    strict_collapse(obj, tg[0])
    reground(obj, float(lo_pre[2]))  # keep the ground (or the wires' height) after the LOD0 cut
    q0 = lod_quality(Ref_from_mesh(obj, pre), obj)
    bpy.context.view_layer.update()
    size = c.size_m()
    col = collision(size) if callable(collision) else (collision if collision is not None else [c.collision_box()])
    lods, quality, problems = gated_lods(out / asset_id, obj, tg, px[:len(tg)] + [px[-1]] * (len(tg) - len(px)),
                                         TEX_TMP / asset_id, patch=patch, proxy_lod2=proxy_lod2,
                                         pre=pre if len(pre.polygons) > tg[0] else None)
    quality[0].update({"coverage_vs_source": q0["coverage"], "stray_vs_source": q0["stray"]})
    dist = list(b["lod_distances_m"])
    if len(lods) == 2 and len(dist) == 3 and dist[2] is not None:
        if quality[-1].get("method") == "lod1_extended":
            dist = [dist[0], dist[2], None]  # LOD1 is small enough to stay out to the LOD2 hide distance
            quality.pop()
        else:
            dist[2] = None  # no LOD2: the asset hides at the LOD1 -> LOD2 distance
    if no_lod2:
        problems.append(no_lod2)
    ex = {"lod_distances_m": dist, "budget": {k: b[k] for k in ("lod0", "lod1", "lod2", "texture_px")},
          "batch": "street", "lod_quality": quality}
    ex.update(hide_sooner(asset_id, dist, len(lods)))
    if dropped:
        ex["flat_maps_dropped"] = dropped
    ex.update(extra or {})
    if problems:
        ex["problems"] = list(ex.get("problems", [])) + problems
    man = c.write_manifest(out / f"{asset_id}.json", asset_id, pick, kind, size, lods, col, extra=ex)
    if ex.get("ai_generated"):
        man["credit"]["ai_generated"] = True
        (out / f"{asset_id}.json").write_text(json.dumps(man, indent=1, ensure_ascii=False) + "\n", encoding="utf-8", newline="\n")
    return man


# Owner decision S4 (28 Nov 2026): small props hide sooner than their kind's 400 m (shop_cart) or
# 80-250 m (street_furniture). Per asset [LOD0->LOD1, LOD1->LOD2, LOD2->hidden] in metres, by size:
# a prop is hidden when it would be about 4-6 px tall on a 1080 px phone screen (60 degree view),
# roughly 150-170 x its largest side, less for flat baskets seen from eye height. The game reads
# lod_distances_m into GeometryInstance3D.visibility_range_begin/end of each LOD node when it wires
# these props (src/game_engine/road_works/works_models.gd for RDF1, the prop loader for the rest),
# and perf_wiring.gd scales every visibility range by the quality setting.
HIDE_SOONER = {
    "veg_basket_a": [10, 30, 80], "veg_basket_b": [10, 30, 70], "veg_basket_c": [10, 30, 70],
    "veg_basket_d": [10, 30, 70], "veg_stool_basin": [10, 30, 70],
    "veg_bucket_a": [12, 40, 90], "veg_bucket_b": [12, 40, 90], "veg_bucket_c": [12, 40, 90],
    "veg_stack_tall": [12, 45, 100], "plastic_stool": [10, 60, None],
    "plastic_chair_red": [15, 70, None], "plastic_chair_white": [15, 70, None],
    "traffic_cone": [15, 50, 120],
}


def hide_sooner(asset_id: str, dist: list, n_lods: int) -> dict:
    """Manifest fields for HIDE_SOONER: the override in lod_distances_m (a model with fewer LODs hides
    at the LOD it has), the kind's own distances kept in lod_distances_kind_m."""
    want = HIDE_SOONER.get(asset_id)
    if not want:
        return {}
    d = list(want)
    if n_lods < 3:  # no LOD2: hide at the LOD1 -> LOD2 distance (the batch's rule)
        d[2] = None
    return {"lod_distances_m": d, "lod_distances_kind_m": list(dist),
            "lod_distances_note": "small prop hides sooner than its kind: owner decision S4, 28 Nov 2026"}


def Ref_from_mesh(obj, mesh) -> Ref:
    keep = obj.data
    obj.data = mesh
    r = Ref(obj)
    obj.data = keep
    return r


def smooth_by_angle(obj, degrees: float = 35.0) -> None:
    """Smooth shading with sharp edges past `degrees`, and no custom normals: decimated meshes
    otherwise export one vertex per face corner (about 100 bytes per triangle in the GLB)."""
    me = obj.data
    if me.has_custom_normals:
        bpy.context.view_layer.objects.active = obj
        obj.select_set(True)
        try:
            bpy.ops.mesh.customdata_custom_splitnormals_clear()
        except RuntimeError as e:
            print("custom normals not cleared:", e)
    bm = bmesh.new(); bm.from_mesh(me)
    lim = math.radians(degrees)
    for f in bm.faces:
        f.smooth = True
    for e in bm.edges:
        e.smooth = not (len(e.link_faces) != 2 or e.calc_face_angle(math.pi) > lim)
    bm.to_mesh(me); bm.free()


def pole_collision(radius: float = 0.16):
    def f(size):
        return [{"shape": "cylinder", "centre": [0.0, round(size["height"] / 2, 3), 0.0], "radius": radius,
                 "height": size["height"]}]
    return f


# ------------------------------------------------------------------ the models

def build_SHP1(out: Path) -> list[dict]:
    c.reset(); c.import_gltf("SHP1")
    # Hindi "paan ki dukaan" board: painted plain (Chennai signage is placed by the game, in Tamil)
    c.paint_rect("Material_baseColor.png", (0.406, 0.418, 0.437, 0.588), mode="border")
    joined()
    c.orient(CONF["SHP1"]["front"], kind="prop")
    c.scale_to(2.5, "height")
    man = finish(out, "street_shop_tin", "SHP1", "shop_cart",
                 extra={"notes": "Tin paan-shop kiosk on four legs, shutter closed; signboard painted plain for game signage."})
    return [man]


def build_CRT1(out: Path) -> list[dict]:
    c.reset(); c.import_gltf("CRT1")
    obj = joined()
    # 600+ puri balls are ~60 % of the 725k faces: drop the ones hidden inside the heap.
    lab = face_islands(obj)
    boxes = island_boxes(obj, lab)
    lo, hi = c.bounds()
    span = hi - lo
    small = {k: v for k, v in boxes.items() if float((v[1] - v[0]).max()) < 0.04 * float(max(span)) and v[2] > 40}
    if small:
        cent = np.array([(v[0] + v[1]) / 2 for v in small.values()])
        diam = float(np.median([(v[1] - v[0]).max() for v in small.values()]))
        x0, y0 = cent[:, 0].min(), cent[:, 1].min()
        x1, y1 = cent[:, 0].max(), cent[:, 1].max()
        cell = diam * 2
        gx = ((cent[:, 0] - x0) / cell).astype(int); gy = ((cent[:, 1] - y0) / cell).astype(int)
        top = {}
        for i, (a, b2) in enumerate(zip(gx, gy)):
            top[(a, b2)] = max(top.get((a, b2), -1e9), cent[i, 2])
        visible = []
        for i, k in enumerate(small):
            near_top = cent[i, 2] > top[(gx[i], gy[i])] - diam * 1.1
            near_side = min(cent[i, 0] - x0, x1 - cent[i, 0], cent[i, 1] - y0, y1 - cent[i, 1]) < diam * 1.1
            visible.append(near_top or near_side)
        hidden = {k for k, v in zip(small, visible) if not v}
        keep = ~np.isin(lab, np.array(sorted(hidden), dtype=np.int64)) if hidden else np.ones(len(lab), bool)
        print(f"CRT1 balls: {len(small)}, hidden removed: {len(hidden)}")
        keep_faces(obj, keep)
    drop_maps(("specular",))
    c.orient(CONF["CRT1"]["front"], kind="prop")
    c.scale_to(2.3, "length")
    man = finish(out, "panipuri_cart", "CRT1", "shop_cart",
                 no_lod2="No LOD2: every 250-triangle candidate left triangle shards sticking out of the wheels and box on the review sheet, so the cart hides after LOD1 (lod_distances_m [25, 120, null])",
                 extra={"notes": "Tricycle pani-puri cart; wheels fused with the frame (a prop, not drivable). Hidden puri balls removed before decimation."})
    return [man]


def build_GRO1(out: Path) -> list[dict]:
    c.reset(); c.import_gltf("GRO1")
    joined()
    c.orient(CONF["GRO1"]["front"], kind="prop")
    c.scale_to(1.5, "height")
    man = finish(out, "snack_shelf", "GRO1", "furniture",
                 extra={"ai_generated": True, "ai_note": "Material named tripo_material_*: generated with Tripo AI (uploaded to Sketchfab under CC BY 4.0).",
                        "notes": "Shop shelf of generic snack packets; packet art has no lettering or brands (checked on the texsheet and renders)."})
    return [man]


def build_DLY1(out: Path) -> list[dict]:
    c.reset(); c.import_gltf("DLY1")
    joined()
    c.orient(CONF["DLY1"]["front"], kind="prop")
    c.scale_to(1.05, "height")
    man = finish(out, "treadle_sewing_machine", "DLY1", "furniture", tex_px=[512, 256], targets=CONF["DLY1"].get("targets"),
                 extra={"notes": "Treadle sewing machine on its iron stand; no maker name found on the textures or body (checked)."})
    return [man]


PWR1_PARTS = {
    # asset: (object regex, kind); names from what the review sheets show
    "pole_lamp_arm": (r"^pillar_01_", "street_furniture"),      # lamp on a bracket, junction box, concrete foot
    "pole_crossarm": (r"^pillar_02_", "street_furniture"),      # two insulator crossarms, concrete foot
    "pole_lamp_strut": (r"^pillar_03_", "street_furniture"),    # lamp, box and a leaning strut
    "pole_a_frame": (r"^pillar_04_", "street_furniture"),       # A-frame of two poles
    "pole_h_frame": (r"^pillar_05_", "street_furniture"),       # H-frame with two struts
    "lamp_post_slim": (r"^pillar_08_", "street_furniture"),     # slim post with a curved lamp arm
    "power_wires_span": (r"^Line0(0[3-9]|1[01])_", "street_furniture"),
}
# Not built: the stand-alone lamp (Cylinder015-020, Box011-015 near x = 33 m) is a kit of loose
# parts floating apart (crossarms in mid-air), not an assembled lamp; Text001 is the artist's 3D text.
FAILS = {"PWR1": [("street_lamp", "The pack's stand-alone lamp is a disassembled kit: its crossarms, brackets and box float apart in mid-air (seen on the review sheet); not usable without re-assembly by hand. lamp_post_slim and pole_lamp_arm cover street lights.")]}


def build_PWR1(out: Path) -> list[dict]:
    mans = []
    for asset, (rx, kind) in PWR1_PARTS.items():
        if CONF["PWR1"].get("only") and asset not in CONF["PWR1"]["only"]:
            continue
        c.reset(); c.import_gltf("PWR1")
        c.keep_only(rx)
        obj = joined()
        if asset != "power_wires_span":
            # struts and feet run below the pack's ground (z = 0, down to -1.8 m): cut them there,
            # or grounding the lowest point would lift the pole into the air
            bm = bmesh.new(); bm.from_mesh(obj.data)
            geom = list(bm.verts) + list(bm.edges) + list(bm.faces)
            bmesh.ops.bisect_plane(bm, geom=geom, dist=1e-5, plane_co=(0, 0, 0), plane_no=(0, 0, 1), clear_inner=True)
            bm.to_mesh(obj.data); bm.free()
        if asset == "power_wires_span":
            c.apply_transforms()  # no grounding: the pack ground is z = 0, so the wires keep their real height
            # one span of nine wires between two poles, hung from z = its real height: keep it in the air
            lo, hi = c.bounds()
            man = finish_wires(out, asset, lo, hi)
        else:
            man = finish(out, f"{asset}", "PWR1", kind, base=True, collision=pole_collision(), proxy_lod2=True,
                         extra={"notes": "Weathered distribution / street-light pole from the abandoned street-lights pack (artist's text mesh and ground disc deleted)."})
        mans.append(man)
    return mans


def finish_wires(out: Path, asset: str, lo, hi) -> dict:
    # wires keep their height above the ground (they hang between two poles' cross-arms)
    root = c.make_root()
    root.matrix_world = Matrix.Translation(Vector((-(lo.x + hi.x) / 2, -(lo.y + hi.y) / 2, 0))) @ root.matrix_world
    bpy.context.view_layer.update()
    c.apply_transforms()
    drop_maps(("normal", "orm"))
    lo2, _ = c.bounds()
    return finish(out, asset, "PWR1", "street_furniture", keep_height=True, collision=[], tex_px=[128, 64], targets=[600, 150],
                  no_lod2="No LOD2: nine 2 cm wires are under a pixel past 80 m, so the span hides after LOD1 (lod_distances_m [20, 80, null])",
                  extra={"hang_height_m": round(lo2.z, 3),
                         "notes": "Nine sagging wires for one pole-to-pole span, origin under the span's middle on the ground; the wires keep their height (lowest point in hang_height_m). No collision."})


RDF1_PARTS = {
    "barrier_concrete": ("CementBarrier", 0.9),
    "barrier_sawhorse": ("WoodenBarrier", 1.0),
    "barrier_crowd_rail": ("MetalBarrier", 1.1),
    "traffic_cone": ("Cone", 0.75),
}


def roadworks_paint(img_name: str, board: tuple, period_frac: float = 1 / 6, yellow=(0.96, 0.76, 0.06),
                    black=(0.05, 0.05, 0.05), rest=(0.09, 0.09, 0.09)) -> None:
    """Owner decision S5 (28 Nov 2026): the sawhorse board in yellow and black roadworks chevrons.
    `board` = (x0, y0, x1, y1), the board faces' UV rectangle as fractions from the top left (read off
    the mesh: both broad faces use it, front at y 0.052-0.172 and back at 0.173-0.292). Inside it,
    diagonal stripes mirrored about the board's middle (chevrons pointing to the centre, symmetric so
    a mirrored UV reads the same); everything else (legs, board edges) becomes near-black paint. The
    wood grain survives as a mild luminance factor. Invented pattern, no lettering. Base colour only
    (pixels as stored, sRGB)."""
    img = bpy.data.images[img_name]
    w, h = img.size
    px = np.empty(w * h * 4, dtype=np.float32); img.pixels.foreach_get(px)
    px = px.reshape(h, w, 4)  # rows bottom-up
    lum = px[..., :3] @ np.array([0.2126, 0.7152, 0.0722], dtype=np.float32)
    ref = float(np.median(lum[lum > 0.01])) if (lum > 0.01).any() else 0.1
    k = np.clip(lum / max(ref, 1e-4), 0.8, 1.15)[..., None]
    out = np.array(rest, dtype=np.float32)[None, None, :] * k
    x0, y0, x1, y1 = board
    X, Y = np.meshgrid((np.arange(w) + 0.5) / w, 1.0 - (np.arange(h) + 0.5) / h)  # Y from the top
    inside = (X >= x0) & (X <= x1) & (Y >= y0) & (Y <= y1)
    period = (x1 - x0) * period_frac
    s = (np.abs(X - (x0 + x1) / 2) + (Y - y0)) / period  # 45 degree stripes, mirrored at the middle
    yel = (np.floor(s) % 2) == 0
    stripes = np.where(yel[..., None], np.array(yellow, dtype=np.float32), np.array(black, dtype=np.float32)) * k
    out = np.where(inside[..., None], stripes, out)
    px[..., :3] = np.clip(out, 0, 1)
    img.pixels.foreach_set(px.ravel()); img.update()  # cap_textures() saves it


def build_RDF1(out: Path) -> list[dict]:
    mans = []
    for asset, (mat, h) in RDF1_PARTS.items():
        c.reset(); c.import_gltf("RDF1")
        c.keep_only(rf"^{mat}$", by="material")
        if mat == "WoodenBarrier":
            for img in ("WoodenBarrier_baseColor.png", "WoodenBarrier_metallicRoughness.png", "WoodenBarrier_normal.png"):
                for r in CONF["RDF1"]["lettering"]:
                    c.paint_rect(img, r, mode="border")
            roadworks_paint("WoodenBarrier_baseColor.png", CONF["RDF1"]["board_uv"])  # S5: yellow and black
        joined()
        if asset != "traffic_cone":
            yaw_long_axis_to_x()
        c.scale_to(h, "height")
        kind = "street_furniture"
        man = finish(out, asset, "RDF1", kind,
                     extra={"notes": {"barrier_sawhorse": "Wooden sawhorse barrier; the 'POLICE - DO NOT CROSS' lettering was painted out, then the board repainted in invented yellow and black roadworks chevrons (no lettering) and the legs near-black (owner decision S5, 28 Nov 2026).",
                                      "barrier_concrete": "Concrete road-side barrier block.",
                                      "barrier_crowd_rail": "Steel crowd-control rail.",
                                      "traffic_cone": "Orange-white traffic cone."}[asset],
                            **({"repaint": "yellow_black"} if asset == "barrier_sawhorse" else {})})
        mans.append(man)
    return mans


def build_WAT1(out: Path) -> list[dict]:
    c.reset(); c.import_gltf("WAT1")
    drop_maps(("emission",))
    joined()
    fold_flat_material(r"^(material|Silver_edge)$", "Drum", CONF["WAT1"]["fold_rect"])
    c.orient("-y", kind="prop")
    c.scale_to(0.95, "height")
    man = finish(out, "water_drum_200l", "WAT1", "street_furniture", tex_px=[512, 256, 128],
                 collision=lambda s: [{"shape": "cylinder", "centre": [0.0, round(s["height"] / 2, 3), 0.0],
                                       "radius": round(max(s["width"], s["length"]) / 2, 3), "height": s["height"]}],
                 extra={"notes": "Blue 200 L HDPE drum with lid; '200 L' is a generic capacity mark (kept). Lid and rim folded into the drum texture: one material."})
    return [man]


def build_VEG1(out: Path) -> list[dict]:
    mans = []
    sel = dict(CONF["VEG1"]["units"])
    if CONF["VEG1"].get("list"):
        sel = {"_list": (0, "street_furniture")}
    for asset, (idx, kind) in sel.items():
        c.reset(); c.import_gltf("VEG1")
        obj = joined()
        lab = face_islands(obj)
        boxes = island_boxes(obj, lab)
        groups = cluster_islands(boxes, pad=CONF["VEG1"].get("pad", 0.03))
        if CONF["VEG1"].get("list"):
            for gi, g in enumerate(groups):
                lo = np.min([boxes[k][0] for k in g], 0); hi = np.max([boxes[k][1] for k in g], 0)
                print(f"VEG1 unit {gi}: islands {len(g)} faces {sum(boxes[k][2] for k in g)} lo {np.round(lo, 2)} hi {np.round(hi, 2)}")
            return []
        keep = np.isin(lab, np.array(groups[idx], dtype=np.int64))
        keep_faces(obj, keep)
        if asset in CONF["VEG1"].get("drop_small", ()):
            print("VEG1 stray faces removed:", drop_small_islands(min_frac=0.2))
        # real sizes per unit (the source is about 1.5x real size, and not uniformly so: its stool is
        # 1.05 m wide): widest horizontal span in metres, else the general 0.65 factor
        lo, hi = c.bounds()
        span = max(hi.x - lo.x, hi.y - lo.y)
        want = CONF["VEG1"]["span_m"].get(asset)
        s = want / span if want else CONF["VEG1"]["scale"]
        root = c.make_root()
        root.matrix_world = Matrix.Scale(s, 4) @ root.matrix_world
        bpy.context.view_layer.update()
        man = finish(out, asset, "VEG1", kind, tex_px=[256, 128, 64], patch={"alpha_mask": True},
                     extra={"notes": CONF["VEG1"]["notes"].get(asset, "Vegetable seller's unit."), "scale_from_source": round(s, 4)})
        mans.append(man)
    return mans


def unlit_to_principled(roughness: float = 0.7) -> int:
    """Scans with KHR_materials_unlit import as emission set-ups: give every material without a
    Principled BSDF a lit one with the same colour image (needed to bake its colour)."""
    n = 0
    for o in c.meshes():
        for i, m in enumerate(o.data.materials):
            if m is None or not m.use_nodes or principled(m) is not None:
                continue
            img = next((nd.image for nd in m.node_tree.nodes if nd.type == "TEX_IMAGE" and nd.image), None)
            new = bpy.data.materials.new(m.name + "_lit")
            new.use_nodes = True
            b = principled(new)
            b.inputs["Roughness"].default_value = roughness
            b.inputs["Metallic"].default_value = 0.0
            if img is not None:
                tn = new.node_tree.nodes.new("ShaderNodeTexImage"); tn.image = img
                new.node_tree.links.new(tn.outputs["Color"], b.inputs["Base Color"])
            o.data.materials[i] = new
            n += 1
    return n


def voxel_solid_baked(src, voxel: float, target: int, px: int, name: str, thick: float = 0.0, min_faces: int = 0):
    """A closed stand-in for a fragmented scan shell: voxel-remesh a copy (fills the cracks between
    the scan's fragments, so collapse cannot tear it into shards), collapse it to `target`, unwrap it
    and bake the source's base colour onto it (Cycles, selected to active). Returns the new object;
    the source stays in the scene for the caller to delete."""
    p = src.copy(); p.data = src.data.copy(); bpy.context.scene.collection.objects.link(p)
    p.name = name
    p.data.materials.clear()
    for uv in list(p.data.uv_layers):
        p.data.uv_layers.remove(uv)
    bpy.context.view_layer.objects.active = p
    bpy.ops.object.select_all(action="DESELECT"); p.select_set(True)
    if thick > 0:  # an open shell has no inside for the voxel remesher: give it a thickness first
        sm = p.modifiers.new("solid", "SOLIDIFY"); sm.thickness = thick; sm.offset = 0.0
        bpy.ops.object.modifier_apply(modifier=sm.name)
    m = p.modifiers.new("remesh", "REMESH"); m.mode = "VOXEL"; m.voxel_size = voxel
    bpy.ops.object.modifier_apply(modifier=m.name)
    if min_faces:  # (drop_small_islands works on the first mesh, which may be the source here)
        lab = face_islands(p)
        _, inv, cnt = np.unique(lab, return_inverse=True, return_counts=True)
        keep = cnt[inv] >= min_faces
        print(f"{name}: crumbs removed (faces):", int((~keep).sum()), "islands kept:", int((cnt >= min_faces).sum()))
        if (~keep).any():
            keep_faces(p, keep)
    print(f"{name}: voxel {voxel} m (shell {thick} m) -> {len(p.data.polygons)} faces")
    strict_collapse(p, target)
    p.data.uv_layers.new(name="UVMap")
    bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.01, area_weight=0.0)
    bpy.ops.object.mode_set(mode="OBJECT")
    img = bpy.data.images.new(f"{name}_base", px, px, alpha=False)
    mat = bpy.data.materials.new(f"{name}_mat"); mat.use_nodes = True
    b = principled(mat); b.inputs["Roughness"].default_value = 0.7; b.inputs["Metallic"].default_value = 0.0
    tn = mat.node_tree.nodes.new("ShaderNodeTexImage"); tn.image = img
    mat.node_tree.links.new(tn.outputs["Color"], b.inputs["Base Color"])
    mat.node_tree.nodes.active = tn
    p.data.materials.append(mat)
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"; sc.cycles.samples = 4; sc.cycles.device = "CPU"
    bpy.ops.object.select_all(action="DESELECT")
    src.select_set(True); p.select_set(True)
    bpy.context.view_layer.objects.active = p
    bpy.ops.object.bake(type="DIFFUSE", pass_filter={"COLOR"}, use_selected_to_active=True,
                        cage_extrusion=voxel * 2.0, max_ray_distance=voxel * 6.0, margin=8, use_clear=True)
    path = TEX_TMP / name / f"{name}_base.png"
    path.parent.mkdir(parents=True, exist_ok=True)
    img.filepath_raw = str(path); img.file_format = "PNG"; img.save()
    img.source = "FILE"; img.filepath = str(path); img.reload()
    return p


def glb_top_point(path: Path, band: float = 0.03) -> list[float]:
    """Hang point of a GLB in the glTF frame (Y up): x and z are the centroid of every vertex within
    `band` metres of the highest one, y is the highest. Needs untransformed nodes (static exports)."""
    doc, binary = c.read_glb(Path(path))
    pts = []
    for nd in doc.get("nodes", []):
        if "mesh" not in nd:
            continue
        if any(k in nd for k in ("matrix", "rotation", "scale", "translation")):
            raise ValueError(f"{Path(path).name}: node {nd.get('name')} has a transform; glb_top_point needs baked nodes")
        for prim in doc["meshes"][nd["mesh"]]["primitives"]:
            a = doc["accessors"][prim["attributes"]["POSITION"]]
            v = doc["bufferViews"][a["bufferView"]]
            if v.get("byteStride", 12) != 12 or a["componentType"] != 5126:
                raise ValueError(f"{Path(path).name}: unexpected POSITION layout")
            pts.append(np.frombuffer(binary, dtype="<f4", count=a["count"] * 3,
                                     offset=v.get("byteOffset", 0) + a.get("byteOffset", 0)).reshape(-1, 3))
    p = np.concatenate(pts)
    top = float(p[:, 1].max())
    s = p[p[:, 1] > top - band]
    return [round(float(s[:, 0].mean()), 3), round(top, 3), round(float(s[:, 2].mean()), 3)]


def build_FRU1(out: Path) -> list[dict]:
    """Owner decision S1 (28 Nov 2026): the bigger 'produce_bunch' budget (budgets.json, about 1,500
    triangles). The LiDAR shell is fragmented, so collapse alone shreds it into shards and loses the
    stalk; a voxel-remeshed solid with the scan's colour baked on keeps both, and every LOD is
    collapsed from that closed mesh through the shape gate."""
    conf = CONF["FRU1"]
    c.reset(); c.import_gltf("FRU1")
    src = joined()
    n = drop_small_islands(min_faces=40)
    print("FRU1 floaters removed (faces):", n)
    c.orient(conf["front"], kind="prop")
    c.apply_transforms()
    src = c.meshes()[0]
    print("FRU1 materials made lit:", unlit_to_principled())
    kind = PICK_KINDS["FRU1"]
    solid = voxel_solid_baked(src, conf["voxel_m"], conf["solid_tris"], conf["bake_px"], "banana_bunch_hanging",
                              thick=conf["shell_m"], min_faces=conf["crumb_faces"])
    bpy.data.objects.remove(src, do_unlink=True)
    for m in list(bpy.data.materials):
        if m.users == 0:
            bpy.data.materials.remove(m)
    man = finish(out, "banana_bunch_hanging", "FRU1", kind, tex_px=[256, 128, 64],
                 extra={"notes": "LiDAR scan of a whole green bunch with its stalk, real size kept (scan scale), rebuilt as a "
                                 "voxel-remeshed solid with the scan's colour baked on (the raw shell sharded when reduced). Hung "
                                 "from the stalk end in shops: hang it by hang_point_m (measured on LOD0), not by the origin, "
                                 "which is the bounding-box centre on the ground.",
                        "budget_note": "produce_bunch kind: owner-approved 28 Nov 2026 (S1), about 1,500 triangles LOD0",
                        "hang_point_m": None})
    # The stalk end is off-centre (the bunch hangs from one side), so the bounding-box top centre is
    # 7-18 cm off the hook: measure it on the written LOD0 (the scene now holds the last LOD).
    man["hang_point_m"] = glb_top_point(out / "banana_bunch_hanging.glb", conf["hang_band_m"])
    man["hang_point_note"] = (f"glTF frame: x and z are the centroid of the LOD0 vertices within {conf['hang_band_m']} m of "
                              "the top (the stalk end), y is the top")
    (out / "banana_bunch_hanging.json").write_text(json.dumps(man, indent=1, ensure_ascii=False) + "\n", encoding="utf-8", newline="\n")
    return [man]


def build_CHR1(out: Path) -> list[dict]:
    mans = []
    img = "0012_Material_Baked_Monobloc_Chair_baseColor.png"
    for asset, rgb in (("plastic_chair_red", None), ("plastic_chair_white", (0.86, 0.86, 0.84))):
        c.reset(); c.import_gltf("CHR1")
        drop_maps(("normal", "specular"))
        if rgb:
            tint_image(img, rgb)
        joined()
        c.orient(CONF["CHR1"]["front"], kind="prop")
        c.scale_to(0.82, "height")
        ex = {"notes": "Monobloc stacking chair."}
        if rgb:
            ex["notes"] = "White monobloc chair; tint it with albedo_color for the blue or green ones (multiply)."
            ex["tints"] = {"white": [1.0, 1.0, 1.0], "blue": [0.25, 0.42, 0.85], "green": [0.35, 0.7, 0.4], "cream": [1.0, 0.95, 0.8]}
        mans.append(finish(out, asset, "CHR1", "street_furniture", tex_px=[256, 128, 64], extra=ex))
    return mans


CONF = {
    "SHP1": {"front": "+x"},
    "CRT1": {"front": "-y"},
    "GRO1": {"front": "+x"},
    "DLY1": {"front": "-x"},
    "PWR1": {},
    "RDF1": {"lettering": [(0.28, 0.06, 0.76, 0.135), (0.28, 0.185, 0.76, 0.26)],
             # the board's two broad faces in UV (fractions from the top left, measured on the mesh)
             "board_uv": (0.115, 0.052, 0.921, 0.292)},
    "WAT1": {"fold_rect": None},  # None: find unused texture cells (1/24 wide, survive the 128 px LOD2)
    # Units picked from the cluster listing (run with "list": True to print them); the source is
    # about 1.5x real size (its plastic stool is 0.68 m), so 0.65 makes the stool 0.44 m.
    "VEG1": {"scale": 0.65, "pad": 0.03, "list": False, "drop_small": ("plastic_stool",), "units": {
        "veg_basket_a": (0, "shop_cart"), "veg_basket_b": (2, "shop_cart"),
        "veg_basket_c": (3, "shop_cart"), "veg_basket_d": (19, "shop_cart"),
        "plastic_stool": (14, "shop_cart"), "veg_stool_basin": (5, "shop_cart"),
        "veg_bucket_a": (1, "shop_cart"), "veg_bucket_b": (13, "shop_cart"),
        "veg_bucket_c": (16, "shop_cart"), "veg_stack_tall": (10, "shop_cart")},
        # fix round: stool and containers scaled on their own to real sizes (a low plastic stool about
        # 0.40 m across, produce tubs about 0.45 m); the baskets keep the 0.65 factor (0.55-0.6 m)
        "span_m": {"plastic_stool": 0.40, "veg_bucket_a": 0.45, "veg_bucket_b": 0.45, "veg_bucket_c": 0.45,
                   "veg_stack_tall": 0.45, "veg_stool_basin": 0.48},
        "notes": {"plastic_stool": "Low plastic stool (sellers sit on it or stand baskets on it).",
                  "veg_stack_tall": "Drum with a lid and a basket of produce on top."}},
    # voxel solid (S1 rework): 1 cm voxels keep each finger (about 3.5 cm thick) and the stalk;
    # the solid is collapsed to solid_tris before finish() cuts it to the kind's LOD0
    "FRU1": {"front": "-y", "voxel_m": 0.01, "shell_m": 0.025, "crumb_faces": 200, "solid_tris": 6000, "bake_px": 512,
             "hang_band_m": 0.03},
    "CHR1": {"front": "+y"},
}

BUILDERS = {"SHP1": build_SHP1, "CRT1": build_CRT1, "GRO1": build_GRO1, "DLY1": build_DLY1, "PWR1": build_PWR1,
            "RDF1": build_RDF1, "WAT1": build_WAT1, "VEG1": build_VEG1, "FRU1": build_FRU1, "CHR1": build_CHR1}

# Review verdicts after looking at the Godot sheets (see the batch's review.json)
STATUS = {
    "banana_bunch_hanging": ("pass", "Owner decision S1 (28 Nov 2026): produce_bunch kind (about 1,500 / 600 / 250 triangles, 256 px). "
                             "Rebuilt as a voxel-remeshed solid with the scan colour baked on; every LOD keeps the stalk and shows "
                             "no shards on the review sheets. Weak: up close it is a faceted green clump with the stalk; the "
                             "fingers are baked texture and cannot be told apart (it can read as a pinecone within 10 m)."),
}


def main() -> None:
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out = c.REPO / "assets" / "real" / "street"
    picks = []
    for a in args:
        if a.upper() in BUILDERS:
            picks.append(a.upper())
        else:
            out = Path(a)
    picks = picks or list(BUILDERS)
    out.mkdir(parents=True, exist_ok=True)
    idx_path = out / "index.json"
    index = json.loads(idx_path.read_text(encoding="utf-8")) if idx_path.exists() else {"batch": "street", "models": []}
    rows = [r for r in index["models"] if r["source_id"] not in picks]
    for pick in picks:
        for fid, why in FAILS.get(pick, []):
            rows.append({"id": fid, "source_id": pick, "status": "fail", "reason": why})
        try:
            mans = BUILDERS[pick](out)
            for m in mans:
                st = STATUS.get(m["id"], ("pass", ""))
                rows.append({"id": m["id"], "source_id": pick, "kind": m["kind"], "status": st[0], "reason": st[1],
                             "triangles": [l["triangles"] for l in m["lods"]], "bytes": [l["bytes"] for l in m["lods"]],
                             "size_m": m["size_m"], "ai_generated": m["ai_generated"], "manifest": f"{m['id']}.json"})
                print("BUILT", m["id"], [l["triangles"] for l in m["lods"]], [l["bytes"] // 1024 for l in m["lods"]], m["size_m"])
        except Exception as e:  # keep going: the failure is recorded
            traceback.print_exc()
            rows.append({"id": pick.lower(), "source_id": pick, "status": "fail", "reason": f"build error: {e}"})
            print("FAILED", pick, e)
    index["models"] = sorted(rows, key=lambda r: (r["source_id"], r["id"]))
    idx_path.write_text(json.dumps(index, indent=1, ensure_ascii=False) + "\n", encoding="utf-8", newline="\n")


if __name__ == "__main__":
    main()
