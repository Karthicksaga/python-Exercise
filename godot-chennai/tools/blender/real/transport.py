"""Batch 3 (transport): trains, aircraft, boats from the Sketchfab picks, rebuilt headless from
D:/chennai-asset-src (the untouched originals).

    blender -b --factory-startup --python tools/blender/real/transport.py -- <out_dir> [LOC1 PAS1 RLP1 BUS1 PLN1 HEL1 BOT1]

Writes <name>.glb, <name>_lod1.glb, <name>_lod2.glb and <name>.json per model into out_dir
(normally assets/real/transport/). index.json is written by the caller (see the end of main()).
Frames follow docs/vehicles.md: trains, aircraft, the bus and the boat face Godot -Z (Blender +Y);
train origins are mid-car on the rail top (flanges 28 mm below), aircraft origins on the ground
under the main gear (aeroplane) or the rotor mast (helicopter). The track segment runs along Z
with its lowest ballast point on y = 0. Size, the overall collision box and draw calls in each manifest
are read back from the written GLBs (main()).

Paint-out rectangles were read off texsheets (common.py texsheet) as fractions from the top left.
"""
from __future__ import annotations

import colorsys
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

BUDGETS = json.loads((Path(__file__).resolve().parent / "budgets.json").read_text(encoding="utf-8"))["kinds"]
RAIL_FLANGE_M = 0.028  # docs/vehicles.md: flanges reach 28 mm below the rail top
PAS1_LENGTH = 21.30   # ICF coach over buffers, lower end of 21.3-22.3 m
PAS1_HEIGHT = 4.10    # rail top to roof (ICF 4.025 m plus roof vents)

# ======================================================================= generic helpers


def alive(o) -> bool:
    try:
        return o is not None and o.name in bpy.data.objects
    except ReferenceError:
        return False


def single_user() -> None:
    for o in c.meshes():
        if o.data.users > 1:
            o.data = o.data.copy()


def principled(mat):
    if not mat or not mat.node_tree:
        return None
    return next((n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)


def upstream_image(sock):
    """The TEX_IMAGE node feeding a socket (through a few nodes), or None."""
    stack = [l.from_node for l in sock.links]
    seen = 0
    while stack and seen < 12:
        n = stack.pop(); seen += 1
        if n.type == "TEX_IMAGE":
            return n
        for i in n.inputs:
            stack.extend(l.from_node for l in i.links)
    return None


def srgb_to_lin(v):
    v = np.asarray(v, dtype=np.float64)
    return np.where(v <= 0.04045, v / 12.92, ((v + 0.055) / 1.055) ** 2.4)


def is_textured(mat) -> bool:
    p = principled(mat)
    return bool(p and upstream_image(p.inputs["Base Color"]))


def drop_maps(roles=("normal", "orm"), keep_mats: str | None = None, rough: float = 0.6) -> None:
    """Unlink normal and/or metallic-roughness maps (flat or not worth their bytes on a phone)."""
    import re
    for m in bpy.data.materials:
        p = principled(m)
        if not p or (keep_mats and re.search(keep_mats, m.name)):
            continue
        if "normal" in roles:
            for l in list(p.inputs["Normal"].links):
                m.node_tree.links.remove(l)
        if "orm" in roles:
            for s in ("Roughness", "Metallic"):
                for l in list(p.inputs[s].links):
                    m.node_tree.links.remove(l)
            p.inputs["Roughness"].default_value = rough
            p.inputs["Metallic"].default_value = 0.0
        for s in ("Specular IOR Level", "Specular Tint"):
            if s in p.inputs:
                for l in list(p.inputs[s].links):
                    m.node_tree.links.remove(l)


def face_uv_mean_colour(mat, img) -> tuple[np.ndarray, float]:
    """Area-weighted mean colour (linear) and alpha of `img` sampled at the UV centre of every face
    that uses `mat` (so atlas textures give the colour actually seen)."""
    w, h = img.size
    if w == 0:
        return np.array([0.5, 0.5, 0.5]), 1.0
    px = np.empty(w * h * 4, dtype=np.float32); img.pixels.foreach_get(px); px = px.reshape(h, w, 4)
    cols, wts = [], []
    for o in c.meshes():
        slots = [i for i, mm in enumerate(o.data.materials) if mm == mat]
        if not slots or not o.data.uv_layers:
            continue
        me = o.data
        uv = np.empty(len(me.loops) * 2, dtype=np.float32); me.uv_layers.active.data.foreach_get("uv", uv); uv = uv.reshape(-1, 2)
        n = len(me.polygons)
        mi = np.empty(n, dtype=np.int32); me.polygons.foreach_get("material_index", mi)
        ls = np.empty(n, dtype=np.int32); me.polygons.foreach_get("loop_start", ls)
        lt = np.empty(n, dtype=np.int32); me.polygons.foreach_get("loop_total", lt)
        ar = np.empty(n, dtype=np.float32); me.polygons.foreach_get("area", ar)
        sel = np.isin(mi, slots)
        if not sel.any():
            continue
        # mean UV per polygon
        idx = np.repeat(np.arange(n), lt)
        su = np.bincount(idx, uv[:, 0], n) / lt; sv = np.bincount(idx, uv[:, 1], n) / lt
        xs = (np.mod(su[sel], 1.0) * (w - 1)).astype(int); ys = (np.mod(sv[sel], 1.0) * (h - 1)).astype(int)
        cols.append(px[ys, xs]); wts.append(ar[sel] + 1e-9)
    if not cols:
        m = px.reshape(-1, 4).mean(0)
        return srgb_to_lin(m[:3]), float(m[3])
    cc = np.concatenate(cols); ww = np.concatenate(wts)
    m = (cc * ww[:, None]).sum(0) / ww.sum()
    lin = img.colorspace_settings.name.lower().startswith("non") or img.colorspace_settings.name == "Linear Rec.709"
    rgb = m[:3] if lin else srgb_to_lin(m[:3])
    return np.asarray(rgb), float(m[3])


def flatten_textures(keep: str | None = None) -> int:
    """Replace each textured material's base map by its mean colour as seen on the faces (photo
    textures, dashboards, destination boards: this also removes any lettering in them) and unlink
    every other map. Materials whose name matches `keep` stay textured. Returns how many."""
    import re
    n = 0
    for m in bpy.data.materials:
        p = principled(m)
        if not p or (keep and re.search(keep, m.name)):
            continue
        tex = upstream_image(p.inputs["Base Color"])
        if tex and tex.image:
            rgb, a = face_uv_mean_colour(m, tex.image)
            for l in list(p.inputs["Base Color"].links):
                m.node_tree.links.remove(l)
            p.inputs["Base Color"].default_value = (float(rgb[0]), float(rgb[1]), float(rgb[2]), 1.0)
            if p.inputs["Alpha"].links:
                for l in list(p.inputs["Alpha"].links):
                    m.node_tree.links.remove(l)
                p.inputs["Alpha"].default_value = a if a < 0.97 else 1.0
            n += 1
        for s in ("Normal", "Roughness", "Metallic", "Emission Color", "Specular IOR Level"):
            if s in p.inputs:
                for l in list(p.inputs[s].links):
                    m.node_tree.links.remove(l)
    return n


def dedupe_slots(o) -> None:
    me = o.data
    mats = list(me.materials)
    if not mats:
        return
    n = len(me.polygons)
    mi = np.empty(n, dtype=np.int32); me.polygons.foreach_get("material_index", mi)
    first = {}
    remap = np.array([first.setdefault(m.name if m else None, i) for i, m in enumerate(mats)], dtype=np.int32)
    mi = remap[np.clip(mi, 0, len(mats) - 1)]
    used = sorted(set(mi.tolist()))
    newi = {old: k for k, old in enumerate(used)}
    mi = np.array([newi[v] for v in mi], dtype=np.int32) if n else mi
    keep = [mats[u] for u in used]
    me.materials.clear()
    for m in keep:
        me.materials.append(m)
    if n:
        me.polygons.foreach_set("material_index", mi)
    me.update()


def merge_flat_materials(q: float = 0.08) -> int:
    """Map every untextured material onto one canonical material per (quantised colour, alpha,
    metal) so a model with 60 plain colours draws with a handful. Returns the materials left."""
    canon = {}
    remap = {}
    for m in bpy.data.materials:
        if not m.users or is_textured(m):
            continue
        p = principled(m)
        if not p:
            continue
        col = p.inputs["Base Color"].default_value
        # quantise in sRGB-ish space so dark colours are not all merged
        k = tuple(int(round((max(0.0, col[i]) ** (1 / 2.2)) / q)) for i in range(3))
        a = p.inputs["Alpha"].default_value
        key = k + (int(round(a * 4)), int(p.inputs["Metallic"].default_value > 0.5),
                   int(any(p.inputs[s].links for s in ("Emission Color",)) or (p.inputs["Emission Strength"].default_value > 0 and sum(p.inputs["Emission Color"].default_value[:3]) > 0.05)))
        remap[m.name] = canon.setdefault(key, m)
    for o in c.meshes():
        for i, m in enumerate(o.data.materials):
            if m and m.name in remap:
                o.data.materials[i] = remap[m.name]
        dedupe_slots(o)
    return len({m.name for o in c.meshes() for m in o.data.materials if m})


def obj_area(o) -> float:
    me = o.data
    a = np.empty(len(me.polygons), dtype=np.float32); me.polygons.foreach_get("area", a)
    s = np.array(o.matrix_world.to_scale())
    return float(a.sum()) * float(abs(s[0] * s[1] * s[2]) ** (2 / 3))


def decimate_obj(o, ratio: float) -> None:
    if ratio >= 0.999 or not len(o.data.vertices):
        return
    bpy.context.view_layer.objects.active = o
    co0 = np.empty(len(o.data.vertices) * 3); o.data.vertices.foreach_get("co", co0); co0 = co0.reshape(-1, 3)
    ext = co0.max(0) - co0.min(0)
    marg = np.maximum(0.05, 0.03 * ext)
    blo, bhi = co0.min(0) - marg, co0.max(0) + marg
    mod = o.modifiers.new("dec", "DECIMATE")
    mod.ratio = max(0.0005, ratio)
    mod.use_collapse_triangulate = True
    while o.modifiers[0] != mod:
        bpy.ops.object.modifier_move_up(modifier=mod.name)
    bpy.ops.object.modifier_apply(modifier=mod.name)
    o.data.validate(clean_customdata=False)
    # collapse can throw a vertex far out (a long spike): drop faces that leave the part's bounds
    me = o.data
    co = np.empty(len(me.vertices) * 3); me.vertices.foreach_get("co", co); co = co.reshape(-1, 3)
    out_v = np.any((co < blo) | (co > bhi), axis=1)
    if out_v.any():
        lv = np.empty(len(me.loops), dtype=np.int64); me.loops.foreach_get("vertex_index", lv)
        ls = np.empty(len(me.polygons), dtype=np.int64); me.polygons.foreach_get("loop_start", ls)
        lt = np.empty(len(me.polygons), dtype=np.int64); me.polygons.foreach_get("loop_total", lt)
        bad = np.add.reduceat(out_v[lv].astype(np.int64), ls) > 0 if len(ls) else np.zeros(0, bool)
        _delete_faces(o, bad)


def bbox_weight(o) -> float:
    """Sum of the bounding-box surface areas of the islands of `o`: a shell counts by its size, a
    cluster of dense little coils by their small boxes (surface area would favour the coils)."""
    me = o.data
    if not len(me.polygons):
        return 1e-9
    isl = islands(me)
    k = isl.max() + 1
    cen = np.empty(len(me.polygons) * 3, dtype=np.float64); me.polygons.foreach_get("center", cen); cen = cen.reshape(-1, 3)
    lo = np.full((k, 3), 1e9); hi = np.full((k, 3), -1e9)
    np.minimum.at(lo, isl, cen); np.maximum.at(hi, isl, cen)
    e = np.maximum(hi - lo, 0.01)
    return float((2 * (e[:, 0] * e[:, 1] + e[:, 1] * e[:, 2] + e[:, 0] * e[:, 2])).sum())


def area_decimate(target: int, objs=None, protect: tuple = (), min_tris: int = 8, passes: int = 4, weight: str = "area") -> int:
    """Share `target` triangles between objects by surface area (big panels get many, tiny dense
    parts few), decimate each to its share and delete parts too small to keep (not `protect`)."""
    objs = [o for o in (c.meshes() if objs is None else objs)]
    for _ in range(passes):
        objs = [o for o in objs if alive(o)]
        n = np.array([c.tri_count([o]) for o in objs], dtype=np.float64)
        if n.sum() <= target * 1.05:
            break
        a = np.array([(bbox_weight(o) if weight == "bbox" else obj_area(o)) for o in objs]) + 1e-9
        lo, hi = 0.0, target / a.min() * 10
        for _ in range(60):  # water-filling: sum(min(n, k a)) = target
            k = (lo + hi) / 2
            if np.minimum(n, k * a).sum() > target:
                hi = k
            else:
                lo = k
        share = np.minimum(n, lo * a)
        for i, o in enumerate(objs):  # named nodes keep a usable minimum
            if o.name in protect:
                share[i] = max(share[i], min(n[i], 24))
        for o, ni, si in zip(objs, n, share):
            if si < min_tris and o.name not in protect and ni > si:
                bpy.data.objects.remove(o, do_unlink=True)
            elif ni > si:
                decimate_obj(o, si / ni)
    objs = [o for o in objs if alive(o)]
    total = c.tri_count(objs)
    if total > target * 1.05:  # collapse stalls on many small islands (bolts, insulators, stones): drop the smallest
        for o in sorted(objs, key=lambda o: -c.tri_count([o])):
            total = c.tri_count(objs)
            if total <= target * 1.05:
                break
            cull_islands(o, c.tri_count([o]) - (total - target))
        total = c.tri_count(objs)
        if total > target * 1.05:
            for o in objs:
                if alive(o):
                    decimate_obj(o, target / total)
            total = c.tri_count(objs)
    return total


def drop_small_islands(objs, min_diag: float) -> int:
    """Delete islands whose bounding-box diagonal is under min_diag metres (bolts, clips, springs:
    invisible at game distance, and they stop the collapse decimator). Returns triangles removed."""
    gone = 0
    for o in objs:
        me = o.data
        if not len(me.polygons):
            continue
        isl = islands(me)
        k = isl.max() + 1
        cen = np.empty(len(me.polygons) * 3, dtype=np.float64); me.polygons.foreach_get("center", cen); cen = cen.reshape(-1, 3)
        lo = np.full((k, 3), 1e9); hi = np.full((k, 3), -1e9)
        np.minimum.at(lo, isl, cen); np.maximum.at(hi, isl, cen)
        diag = np.linalg.norm(hi - lo, axis=1)
        small = diag[isl] < min_diag
        if small.all():
            small[:] = False
        before = c.tri_count([o])
        _delete_faces(o, small)
        gone += before - c.tri_count([o])
    return gone


def cull_islands(o, keep_tris: int) -> None:
    """Delete the smallest-area islands of `o` until it has at most keep_tris triangles."""
    me = o.data
    n = len(me.polygons)
    if n == 0:
        return
    isl = islands(me)
    ar = np.empty(n, dtype=np.float32); me.polygons.foreach_get("area", ar)
    lt = np.empty(n, dtype=np.int32); me.polygons.foreach_get("loop_total", lt)
    tris = lt - 2
    k = isl.max() + 1
    ia = np.bincount(isl, ar, k); it = np.bincount(isl, tris, k)
    order = np.argsort(ia)
    excess = tris.sum() - max(0, keep_tris)
    drop = set()
    for i in order:
        if excess <= 0 or len(drop) >= k - 1:
            break
        drop.add(int(i)); excess -= it[i]
    if drop:
        _delete_faces(o, np.isin(isl, list(drop)))


def islands(me) -> np.ndarray:
    """Connected face islands (shared vertices) of a mesh: an island id per polygon."""
    n = len(me.polygons)
    nv = len(me.vertices)
    parent = np.arange(nv)

    def find(x):
        r = x
        while parent[r] != r:
            r = parent[r]
        while parent[x] != r:
            parent[x], x = r, parent[x]
        return r
    lv = np.empty(len(me.loops), dtype=np.int64); me.loops.foreach_get("vertex_index", lv)
    ls = np.empty(n, dtype=np.int64); me.polygons.foreach_get("loop_start", ls)
    lt = np.empty(n, dtype=np.int64); me.polygons.foreach_get("loop_total", lt)
    for s, t in zip(ls, lt):
        r0 = find(lv[s])
        for j in range(s + 1, s + t):
            r = find(lv[j])
            if r != r0:
                parent[r] = r0
    roots = np.array([find(lv[s]) for s in ls])
    return np.unique(roots, return_inverse=True)[1]


def split_by(o, classify, by_island: bool = True) -> dict:
    """Split a mesh into new objects per group name. classify(centre: np.array xyz) -> name or None
    (None keeps the faces in `o`). Islands are classified by their bounding-box centre."""
    me = o.data
    n = len(me.polygons)
    if n == 0:
        return {}
    cen = np.empty(n * 3, dtype=np.float32); me.polygons.foreach_get("center", cen); cen = cen.reshape(-1, 3)
    mw = np.array(o.matrix_world); cen = cen @ mw[:3, :3].T + mw[:3, 3]
    if by_island:
        isl = islands(me)
        labels = np.empty(n, dtype=object)
        for i in range(isl.max() + 1):
            sel = isl == i
            pts = cen[sel]
            labels[sel] = classify((pts.min(0) + pts.max(0)) / 2)
    else:
        labels = np.array([classify(p) for p in cen], dtype=object)
    out = {}
    for g in sorted({l for l in labels if l}):
        dup = o.copy(); dup.data = me.copy(); dup.name = f"{o.name}__{g}"
        bpy.context.scene.collection.objects.link(dup)
        _delete_faces(dup, labels != g)
        out.setdefault(g, []).append(dup)
    _delete_faces(o, labels != None)  # noqa: E711
    return out


def _delete_faces(o, mask) -> None:
    bm = bmesh.new(); bm.from_mesh(o.data); bm.faces.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[f for f, m in zip(bm.faces, mask) if m], context="FACES")
    bm.to_mesh(o.data); bm.free()


def join_named(objs, name: str):
    objs = [o for o in objs if alive(o) and len(o.data.polygons)]
    if not objs:
        return None
    ob = c.join(objs, name=name)
    dedupe_slots(ob)
    return ob


def set_origin(o, p) -> None:
    p = Vector(p)
    o.data.transform(Matrix.Translation(-p))
    o.matrix_world = Matrix.Translation(p) @ o.matrix_world


def parent_keep(child, parent) -> None:
    mw = child.matrix_world.copy()
    child.parent = parent
    child.matrix_parent_inverse = parent.matrix_world.inverted()
    child.matrix_world = mw


def shift_all(dz: float = 0.0, dy: float = 0.0, dx: float = 0.0) -> None:
    root = c.make_root()
    root.matrix_world = Matrix.Translation(Vector((dx, dy, dz))) @ root.matrix_world
    bpy.context.view_layer.update()
    c.apply_transforms()


def obj_bounds(o):
    return c.bounds([o])


def glb_frame(v) -> list:
    """Blender (x, y, z) -> glTF/Godot (x, z, -y)."""
    return [round(float(v[0]), 3), round(float(v[2]), 3), round(float(-v[1]), 3)]


ANCHOR_RX = r"^(marker_|seat_|grip_|exit_|lamp_|standing_)"


def clean_scene() -> None:
    """Drop meshes left without faces by split_by (they became empty glTF nodes) and bare empties,
    but keep anchor empties (marker_front, seat_*, lamp_*...)."""
    import re
    for o in list(bpy.context.scene.objects):
        if o.type == "MESH" and len(o.data.polygons) == 0 and not o.children:
            bpy.data.objects.remove(o, do_unlink=True)
    while True:
        bare = [o for o in bpy.context.scene.objects if o.type == "EMPTY" and not o.children and not re.match(ANCHOR_RX, o.name)]
        if not bare:
            break
        for o in bare:
            bpy.data.objects.remove(o, do_unlink=True)
    for o in c.meshes():  # loose vertices left by face deletion would widen bounds
        bm = bmesh.new(); bm.from_mesh(o.data)
        loose = [v for v in bm.verts if not v.link_faces]
        if loose:
            bmesh.ops.delete(bm, geom=loose, context="VERTS"); bm.to_mesh(o.data)
        bm.free()


def drop_anchors() -> None:
    import re
    for o in list(bpy.context.scene.objects):
        if o.type == "EMPTY" and re.match(ANCHOR_RX, o.name):
            bpy.data.objects.remove(o, do_unlink=True)


def add_anchor(name: str, p) -> object:
    e = bpy.data.objects.new(name, None)
    bpy.context.scene.collection.objects.link(e)
    e.matrix_world = Matrix.Translation(Vector(p))
    return e


def _qmat(q):
    x, y, z, w = q
    return np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                     [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                     [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])


def glb_measure(path: Path) -> dict:
    """World bounds (glTF frame, node transforms applied), primitives (draw calls) and empty nodes
    of a written GLB: the manifest's size, collision and draw-call figures come from here."""
    g, _ = c.read_glb(Path(path))
    nodes = g["nodes"]
    lo = np.full(3, 1e18); hi = np.full(3, -1e18)
    st = {"prims": 0, "empty_nodes": 0}

    def walk(i, P):
        n = nodes[i]
        M = np.eye(4); M[:3, :3] = _qmat(n.get("rotation", [0, 0, 0, 1])) @ np.diag(n.get("scale", [1, 1, 1]))
        M[:3, 3] = n.get("translation", [0, 0, 0]); M = P @ M
        nonlocal lo, hi
        if "mesh" in n:
            for pr in g["meshes"][n["mesh"]]["primitives"]:
                a = g["accessors"][pr["attributes"]["POSITION"]]
                cs = np.array([[x, y, z] for x in (a["min"][0], a["max"][0]) for y in (a["min"][1], a["max"][1]) for z in (a["min"][2], a["max"][2])])
                w = cs @ M[:3, :3].T + M[:3, 3]
                lo = np.minimum(lo, w.min(0)); hi = np.maximum(hi, w.max(0)); st["prims"] += 1
        elif not n.get("children") and not __import__("re").match(ANCHOR_RX, n.get("name", "")):
            st["empty_nodes"] += 1
        for ch in n.get("children", []):
            walk(ch, M)
    for r in g["scenes"][0]["nodes"]:
        walk(r, np.eye(4))
    return {"lo": lo, "hi": hi, **st}


def glb_box(m: dict, note: str | None = None) -> dict:
    lo, hi = m["lo"], m["hi"]
    d = {"shape": "box", "centre": [round(float(v), 3) for v in (lo + hi) / 2], "size": [round(float(v), 3) for v in hi - lo]}
    if note:
        d["note"] = note
    return d


def hull_obj(o, target: int, name: str | None = None):
    """Replace a part by its convex hull (closed, so it decimates cleanly): far-LOD bogies, wheels,
    gear. Keeps the part's main material and transfers its UVs."""
    me = o.data
    mw = np.array(o.matrix_world)
    co = np.empty(len(me.vertices) * 3); me.vertices.foreach_get("co", co); co = co.reshape(-1, 3) @ mw[:3, :3].T + mw[:3, 3]
    bm = bmesh.new()
    for p in co:
        bm.verts.new(p)
    res = bmesh.ops.convex_hull(bm, input=bm.verts[:])
    drop = {g for g in res["geom_interior"] + res["geom_unused"] if isinstance(g, bmesh.types.BMVert)}
    bmesh.ops.delete(bm, geom=list(drop), context="VERTS")
    loose = [v for v in bm.verts if not v.link_faces]
    if loose:
        bmesh.ops.delete(bm, geom=loose, context="VERTS")
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    hm = bpy.data.meshes.new((name or o.name) + "_hull"); bm.to_mesh(hm); bm.free()
    ho = bpy.data.objects.new((name or o.name) + "_hull", hm); bpy.context.scene.collection.objects.link(ho)
    if me.materials:
        mi = np.empty(len(me.polygons), dtype=np.int32); me.polygons.foreach_get("material_index", mi)
        ar = np.empty(len(me.polygons), dtype=np.float32); me.polygons.foreach_get("area", ar)
        hm.materials.append(me.materials[int(np.bincount(mi, weights=ar).argmax())] if len(mi) else me.materials[0])
    if me.uv_layers:
        hm.uv_layers.new(name="UVMap")
        dt = ho.modifiers.new("dt", "DATA_TRANSFER"); dt.object = o
        dt.use_loop_data = True; dt.data_types_loops = {"UV"}; dt.loop_mapping = "POLYINTERP_NEAREST"
        bpy.context.view_layer.objects.active = ho
        bpy.ops.object.modifier_apply(modifier=dt.name)
    n = c.tri_count([ho])
    if n > target:
        decimate_obj(ho, target / n)
    nm = name or o.name
    bpy.data.objects.remove(o, do_unlink=True)
    ho.name = nm; ho.data.name = nm
    return ho


def box_obj(lo, hi, mat, name: str, uv=(0.5, 0.5)):
    """A 12-triangle box (Blender frame) with one material and all UVs at one texel."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = Vector([lo[i] + (v.co[i] + 0.5) * (hi[i] - lo[i]) for i in range(3)])
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    uvl = bm.loops.layers.uv.new("UVMap")
    for f in bm.faces:
        for lp in f.loops:
            lp[uvl].uv = uv
    me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free()
    if mat:
        me.materials.append(mat)
    ob = bpy.data.objects.new(name, me); bpy.context.scene.collection.objects.link(ob)
    return ob


def lin_to_srgb(v):
    v = np.clip(np.asarray(v, dtype=np.float64), 0, 1)
    return np.where(v <= 0.0031308, v * 12.92, 1.055 * v ** (1 / 2.4) - 0.055)


def palette_atlas(name: str = "palette", cell: int = 16, cols: int = 8):
    """Bake every flat (untextured) material into one small palette texture: one 16 px cell per
    colour (JPEG-safe: cells align with the 16 px MCUs), each face's UVs at its cell centre, one
    material for the whole model. A flat-coloured model then draws with one call per node."""
    mats = []
    for o in c.meshes():
        for m in o.data.materials:
            if m and m not in mats:
                mats.append(m)
    rows = (len(mats) + cols - 1) // cols
    w, h = cols * cell, max(1, rows) * cell
    h = max(h, cell * 2)
    img = bpy.data.images.new(name, w, h, alpha=False)
    px = np.ones((h, w, 4), dtype=np.float32)
    uv_of = {}
    for k, m in enumerate(mats):
        p = principled(m)
        col = np.array(p.inputs["Base Color"].default_value[:3]) if p else np.array([0.5, 0.5, 0.5])
        cx, cy = k % cols, k // cols
        y0 = h - (cy + 1) * cell  # Blender rows run bottom-up; row 0 of the palette is at the top
        px[y0:y0 + cell, cx * cell:(cx + 1) * cell, :3] = lin_to_srgb(col)
        uv_of[m.name] = ((cx + 0.5) * cell / w, (y0 + 0.5 * cell) / h)
    img.pixels.foreach_set(px.ravel()); img.update()
    pm = bpy.data.materials.new(name); pm.use_nodes = True
    pr = principled(pm); t = pm.node_tree.nodes.new("ShaderNodeTexImage"); t.image = img
    t.interpolation = "Closest"
    pm.node_tree.links.new(t.outputs["Color"], pr.inputs["Base Color"])
    pr.inputs["Roughness"].default_value = 0.55; pr.inputs["Metallic"].default_value = 0.0
    for o in c.meshes():
        me = o.data
        if not me.materials:
            continue
        if not me.uv_layers:
            me.uv_layers.new(name="UVMap")
        uvd = me.uv_layers.active.data
        n = len(me.polygons)
        mi = np.empty(n, dtype=np.int32); me.polygons.foreach_get("material_index", mi)
        lt = np.empty(n, dtype=np.int32); me.polygons.foreach_get("loop_total", lt)
        table = np.array([uv_of[m.name] if m else (0.5, 0.5) for m in me.materials], dtype=np.float32)
        uvs = np.repeat(table[np.clip(mi, 0, len(table) - 1)], lt, axis=0)
        uvd.foreach_set("uv", uvs.ravel())
        me.materials.clear(); me.materials.append(pm)
        me.polygons.foreach_set("material_index", np.zeros(n, dtype=np.int32))
    return pm, len(mats)


def palette_from_ref(objs, ref_me) -> None:
    """Give each face of `objs` the palette UV of the nearest face of `ref_me` (same world frame):
    far-LOD hulls keep the source's colours face by face (no UV interpolation across cells)."""
    from mathutils.bvhtree import BVHTree
    bm = bmesh.new(); bm.from_mesh(ref_me); bm.faces.ensure_lookup_table()
    ul = bm.loops.layers.uv.active
    fuv = [tuple(f.loops[0][ul].uv) for f in bm.faces]
    tree = BVHTree.FromBMesh(bm)
    for o in objs:
        me = o.data
        if not me.uv_layers:
            me.uv_layers.new(name="UVMap")
        uvd = me.uv_layers.active.data
        mw = o.matrix_world
        rot = mw.to_3x3()
        for poly in me.polygons:
            cw = mw @ poly.center
            nw = (rot @ poly.normal).normalized()
            # what the face covers: the first surface hit looking in from just outside the face
            # (nearest-point sampling picked window frames and interior edges)
            hit = tree.ray_cast(cw + nw * 0.4, -nw, 0.8)
            if hit[2] is None:
                hit = tree.find_nearest(cw)
            uv = fuv[hit[2]] if hit[2] is not None else (0.5, 0.5)
            for li in poly.loop_indices:
                uvd[li].uv = uv
    bm.free()


def palette_bands(objs, ref_me, bin_m: float = 0.05) -> None:
    """Far-LOD colours for a box-like vehicle: side faces take the colour the LOD0 shell has at
    their height (the mode of its outer side faces in 5 cm bands), roof faces the roof colour, and
    the rest (front, back, underside) the colour seen along the face normal (palette_from_ref)."""
    from collections import Counter
    bm = bmesh.new(); bm.from_mesh(ref_me); ul = bm.loops.layers.uv.active
    cen = np.array([tuple(f.calc_center_median()) for f in bm.faces]); nrm = np.array([tuple(f.normal) for f in bm.faces])
    uvs = [tuple(round(x, 5) for x in f.loops[0][ul].uv) for f in bm.faces]
    ar = np.array([f.calc_area() for f in bm.faces]); bm.free()
    halfw = np.abs(cen[:, 0]).max(); top = cen[:, 2].max()
    side = (np.abs(nrm[:, 0]) > 0.6) & (np.abs(cen[:, 0]) > halfw - 0.25)
    bands = {}
    for i in np.nonzero(side)[0]:
        bands.setdefault(int(cen[i, 2] // bin_m), Counter())[uvs[i]] += ar[i]
    roofc = Counter()
    for i in np.nonzero((nrm[:, 2] > 0.6) & (cen[:, 2] > top - 0.35))[0]:
        roofc[uvs[i]] += ar[i]
    roof_uv = roofc.most_common(1)[0][0] if roofc else None
    keys = np.array(sorted(bands)) if bands else np.array([0])
    # cut the far-LOD mesh where the side colour changes, so no face spans two bands
    seq = [(k, bands[k].most_common(1)[0][0]) for k in keys] if bands else []
    runs = []
    for k, uv in seq:
        if runs and runs[-1][1] == uv:
            runs[-1][2] = k
        else:
            runs.append([k, uv, k])
    runs = [r for r in runs if r[2] - r[0] >= 1] or runs
    cuts = sorted({round(r[0] * bin_m, 3) for r in runs[1:] if 0.25 < r[0] * bin_m < top - 0.1})
    for o in objs:
        bmo = bmesh.new(); bmo.from_mesh(o.data)
        for zc in cuts:
            bmesh.ops.bisect_plane(bmo, geom=bmo.verts[:] + bmo.edges[:] + bmo.faces[:], plane_co=(0, 0, zc), plane_no=(0, 0, 1))
        bmesh.ops.triangulate(bmo, faces=bmo.faces[:])
        bmo.to_mesh(o.data); bmo.free()
    print("palette_bands cuts", cuts)
    rest = []
    for o in objs:
        me = o.data
        if not me.uv_layers:
            me.uv_layers.new(name="UVMap")
        uvd = me.uv_layers.active.data; mw = o.matrix_world; rot = mw.to_3x3()
        for poly in me.polygons:
            cw = mw @ poly.center; nw = (rot @ poly.normal).normalized()
            uv = None
            if abs(nw.x) > 0.5 and bands:
                k = int(cw.z // bin_m); k = int(keys[np.abs(keys - k).argmin()])
                uv = bands[k].most_common(1)[0][0]
            elif nw.z > 0.6 and roof_uv:
                uv = roof_uv
            if uv is None:
                rest.append((o, poly.index)); continue
            for li in poly.loop_indices:
                uvd[li].uv = uv
    if rest:  # front, back and underside: what the face covers along its normal
        from mathutils.bvhtree import BVHTree
        bm = bmesh.new(); bm.from_mesh(ref_me); bm.faces.ensure_lookup_table(); ul = bm.loops.layers.uv.active
        fuv = [tuple(f.loops[0][ul].uv) for f in bm.faces]; tree = BVHTree.FromBMesh(bm)
        for o, pi in rest:
            poly = o.data.polygons[pi]; mw = o.matrix_world
            cw = mw @ poly.center; nw = (mw.to_3x3() @ poly.normal).normalized()
            hit = tree.ray_cast(cw + nw * 0.4, -nw, 0.8)
            if hit[2] is None:
                hit = tree.find_nearest(cw)
            for li in poly.loop_indices:
                o.data.uv_layers.active.data[li].uv = fuv[hit[2]] if hit[2] is not None else (0.5, 0.5)
        bm.free()


def export_lod(path: Path, tex_dir: Path, px: int) -> dict:
    clean_scene()
    c.cap_textures(tex_dir, base_px=px, data_px=min(512, px))
    info = c.export_glb(path)
    print(f"EXPORT {path.name}: {info['triangles']} tris, {info['bytes'] // 1024} KB")
    return info


def lod_path(base: Path, i: int) -> Path:
    return base.with_suffix(".glb") if i == 0 else base.with_name(f"{base.stem}_lod{i}.glb")


def material_count() -> int:
    return len({m.name for o in c.meshes() for m in o.data.materials if m})


def paint_all(paints: dict) -> None:
    for image, rects in paints.items():
        for r in rects:
            x0, y0, x1, y1, mode = r[:5]
            col = None
            if mode == "sample":  # fill with the colour at (sx, sy)
                img = bpy.data.images[image]
                w, h = img.size
                px = np.empty(w * h * 4, dtype=np.float32); img.pixels.foreach_get(px); px = px.reshape(h, w, 4)
                sx, sy = r[5]
                col = px[int((1 - sy) * (h - 1)), int(sx * (w - 1)), :3].tolist()
                mode = "color"
            c.paint_rect(image, (x0, y0, x1, y1), color=col, mode=mode)


def manifest(out: Path, name: str, pick: str, kind: str, lods: list, collision: list, extra: dict) -> dict:
    b = BUDGETS[kind]
    ex = {"lod_distances_m": b["lod_distances_m"], "budget": {k: b[k] for k in ("lod0", "lod1", "lod2")}}
    ex.update(extra)
    return c.write_manifest(out / f"{name}.json", name, pick, kind, extra["size_m_final"], lods, collision, extra=ex)


def separate_by_material(objs=None) -> list:
    """One object per material for every mesh (so parts can get their own triangle share)."""
    out = []
    for o in list(c.meshes() if objs is None else objs):
        mats = list(o.data.materials)
        if len(mats) <= 1:
            out.append(o); continue
        mi = np.empty(len(o.data.polygons), dtype=np.int32); o.data.polygons.foreach_get("material_index", mi)
        for k in range(1, len(mats)):
            if not (mi == k).any():
                continue
            d = o.copy(); d.data = o.data.copy(); d.name = f"{o.name}__m{k}"
            bpy.context.scene.collection.objects.link(d)
            _delete_faces(d, mi != k); dedupe_slots(d); out.append(d)
        _delete_faces(o, mi != 0); dedupe_slots(o); out.append(o)
    return out


def hull_lod(target: int, name: str = "body", max_parts: int = 40, min_tris: int = 12, cell: float | None = None, objs=None) -> object:
    """Far LOD from convex hulls: one hull per island of the current model (fuselage, wing, engine,
    wheel, body shell), the biggest kept, each hull decimated (hulls are closed, so collapse works),
    its island's material kept and UVs transferred from the source surface. Replaces the scene."""
    src = [o for o in (c.meshes() if objs is None else objs)]
    tmp = []
    for o in src:
        d = o.copy(); d.data = o.data.copy(); d.parent = None
        bpy.context.scene.collection.objects.link(d)
        d.data.transform(o.matrix_world); d.matrix_world = Matrix.Identity(4); tmp.append(d)
    for o in src:
        bpy.data.objects.remove(o, do_unlink=True)
    ref = c.join(tmp, name="__ref")
    me = ref.data
    isl = islands(me)
    if cell:  # also split islands on a grid, so a welded aeroplane becomes fuselage, wing and tail chunks
        cen = np.empty(len(me.polygons) * 3); me.polygons.foreach_get("center", cen); cen = cen.reshape(-1, 3)
        g = np.floor((cen - cen.min(0)) / cell).astype(np.int64)
        key = isl.astype(np.int64) * 1000003 + g[:, 0] * 10007 + g[:, 1] * 101 + g[:, 2]
        isl = np.unique(key, return_inverse=True)[1]
    k = isl.max() + 1
    lv = np.empty(len(me.loops), dtype=np.int64); me.loops.foreach_get("vertex_index", lv)
    ls = np.empty(len(me.polygons), dtype=np.int64); me.polygons.foreach_get("loop_start", ls)
    lt = np.empty(len(me.polygons), dtype=np.int64); me.polygons.foreach_get("loop_total", lt)
    mi = np.empty(len(me.polygons), dtype=np.int32); me.polygons.foreach_get("material_index", mi)
    ar = np.empty(len(me.polygons), dtype=np.float32); me.polygons.foreach_get("area", ar)
    co = np.empty(len(me.vertices) * 3); me.vertices.foreach_get("co", co); co = co.reshape(-1, 3)
    pidx = np.repeat(np.arange(len(me.polygons)), lt)
    lgrp = isl[pidx]  # group of every loop
    lo = np.full((k, 3), 1e9); hi = np.full((k, 3), -1e9)
    np.minimum.at(lo, lgrp, co[lv]); np.maximum.at(hi, lgrp, co[lv])
    ext = np.maximum(hi - lo, 0.01)
    size = 2 * (ext[:, 0] * ext[:, 1] + ext[:, 1] * ext[:, 2] + ext[:, 0] * ext[:, 2])
    order = np.argsort(-size)[:max_parts]
    hulls = []
    for i in order:
        vv = co[np.unique(lv[lgrp == i])]
        if len(vv) < 4:
            continue
        bm = bmesh.new()
        for p in vv:
            bm.verts.new(p)
        try:
            res = bmesh.ops.convex_hull(bm, input=bm.verts[:])
        except Exception:
            bm.free(); continue
        drop = {g for g in res["geom_interior"] + res["geom_unused"] if isinstance(g, bmesh.types.BMVert)}
        bmesh.ops.delete(bm, geom=list(drop), context="VERTS")
        loose = [v for v in bm.verts if not v.link_faces]
        if loose:
            bmesh.ops.delete(bm, geom=loose, context="VERTS")
        if len(bm.faces) < 4:
            bm.free(); continue
        bmesh.ops.triangulate(bm, faces=bm.faces[:])
        hm = bpy.data.meshes.new(f"hull{i}"); bm.to_mesh(hm); bm.free()
        ho = bpy.data.objects.new(f"hull{i}", hm); bpy.context.scene.collection.objects.link(ho)
        m_isl = np.bincount(mi[isl == i], weights=ar[isl == i]).argmax()
        hm.materials.append(me.materials[int(m_isl)] if me.materials else None)
        hulls.append(ho)
    area_decimate(target, hulls, weight="bbox", min_tris=min_tris)
    hulls = [h for h in hulls if alive(h)]
    for h in hulls:
        h.data.uv_layers.new(name="UVMap")
        dt = h.modifiers.new("dt", "DATA_TRANSFER"); dt.object = ref
        dt.use_loop_data = True; dt.data_types_loops = {"UV"}; dt.loop_mapping = "POLYINTERP_NEAREST"
        bpy.context.view_layer.objects.active = h
        bpy.ops.object.modifier_apply(modifier=dt.name)
    bpy.data.objects.remove(ref, do_unlink=True)
    out = c.join(hulls, name=name)
    dedupe_slots(out)
    return out


# ======================================================================= trains

def build_loc1(out: Path) -> dict:
    """WAP-7: 225k faces -> body 6k + two Co-Co bogies (600 each) as nodes, pantographs as nodes."""
    name, pick, kind = "loco_wap7", "LOC1", "locomotive"
    c.reset(); c.import_gltf(pick); single_user()
    tex = "main_baseColor.png"
    paint_all({tex: [
        # long sides: "INDIAN RAILWAYS", Hindi lettering, running numbers, shed names on the solebar
        (0.200, 0.055, 0.330, 0.155, "sample", (0.300, 0.035)), (0.700, 0.050, 0.800, 0.155, "smear"),
        (0.228, 0.235, 0.290, 0.315, "smear"), (0.720, 0.235, 0.780, 0.315, "smear"),
        (0.055, 0.320, 0.435, 0.350, "smear"), (0.555, 0.320, 0.935, 0.350, "smear"),
        # cab fronts: zone and shed names, flags, class and running numbers, small stencils
        (0.026, 0.813, 0.047, 0.848, "border"), (0.097, 0.813, 0.125, 0.848, "border"),
        (0.037, 0.852, 0.062, 0.897, "smear"), (0.062, 0.797, 0.085, 0.842, "border"),
        (0.022, 0.920, 0.049, 0.958, "border"), (0.103, 0.920, 0.132, 0.958, "border"),
        (0.058, 0.958, 0.082, 0.995, "smear"),
        (0.184, 0.852, 0.207, 0.897, "smear"),
        (0.165, 0.920, 0.191, 0.958, "border"), (0.249, 0.920, 0.278, 0.958, "border"),
        (0.155, 0.958, 0.171, 0.999, "smear"), (0.267, 0.958, 0.287, 0.999, "smear"),
        (0.885, 0.965, 0.912, 0.997, "smear"),
        # small "25" zone stencil and a box mark on the solebar ends, and end-of-body marks (check round 2)
        (0.004, 0.300, 0.056, 0.348, "smear"), (0.504, 0.300, 0.556, 0.348, "smear"),
        (0.450, 0.360, 0.485, 0.410, "smear"), (0.950, 0.360, 0.985, 0.410, "smear"),
    ]})
    c.apply_transforms()
    drop_maps(("normal", "orm"))
    print("materials after merge", merge_flat_materials(0.1))
    # bogies: the underframe meshes (all below 1.6 m) split by island position along the car
    under = [o for o in c.meshes() if obj_bounds(o)[1].z < 1.6 and "booggy" in [m.name for m in o.data.materials if m]]
    groups = {"bogie_front": [], "bogie_rear": []}
    for o in under:
        for g, lst in split_by(o, lambda p: ("bogie_front" if p[1] > 2.4 else "bogie_rear" if p[1] < -2.4 else None)).items():
            groups[g] += lst
    # pantographs: the raised frames above the roof line
    pant = {"pantograph_front": [], "pantograph_rear": []}
    for o in list(c.meshes()):
        if o.name.startswith("Object_60"):
            for g, lst in split_by(o, lambda p: ("pantograph_front" if p[1] > 0 else "pantograph_rear") if (p[2] > 3.9 and abs(p[1]) > 3) else None).items():
                pant[g] += lst
    nodes = {g: join_named(l, g) for g, l in {**groups, **pant}.items()}
    body_parts = [o for o in c.meshes() if o not in nodes.values()]
    for g in ("bogie_front", "bogie_rear"):
        print("bogie small islands dropped", drop_small_islands([nodes[g]], 0.25))
    print("body small islands dropped", drop_small_islands(body_parts, 0.12))
    c.weld()
    lo, hi = c.bounds()
    s = 3.152 / (hi.x - lo.x)  # published WAP-7 width 3,152 mm
    c.make_root().matrix_world = Matrix.Scale(s, 4); bpy.context.view_layer.update()
    c.ground(); c.apply_transforms()
    shift_all(dz=-RAIL_FLANGE_M)
    b = BUDGETS[kind]
    for g in ("bogie_front", "bogie_rear"):
        if nodes[g]:
            area_decimate(600, [nodes[g]], protect=(g,))
    for g in ("bogie_front", "bogie_rear"):
        if nodes[g]:
            me = nodes[g].data
            v = np.empty(len(me.vertices) * 3); me.vertices.foreach_get("co", v); v = v.reshape(-1, 3)
            v[:, 2] = np.maximum(v[:, 2], -RAIL_FLANGE_M); me.vertices.foreach_set("co", v.ravel()); me.update()
    for g in ("pantograph_front", "pantograph_rear"):
        if nodes[g]:
            area_decimate(200, [nodes[g]], protect=(g,))
    body_parts = [o for o in body_parts if alive(o)]
    pant_tris = sum(c.tri_count([nodes[g]]) for g in pant if nodes[g])
    body_cap = 6000 - pant_tris - 60  # docs/vehicles.md: body (with the pantographs) <= 6,000
    for tgt in (4600, 4200, 3800, 3400):
        area_decimate(tgt, [o for o in body_parts if alive(o)], weight="bbox")
        if c.tri_count([o for o in body_parts if alive(o)]) <= body_cap:
            break
    body = join_named([o for o in body_parts if alive(o)], "body")
    print("LOC1 body", c.tri_count([body]), "pantographs", pant_tris, "bogies", [c.tri_count([nodes[g]]) for g in groups])
    size = c.size_m()
    collision = [c.collision_box()]
    pivots, bogies = [], []
    for g, o in nodes.items():
        if not o:
            continue
        blo, bhi = obj_bounds(o)
        if g.startswith("bogie"):
            p = Vector(((blo.x + bhi.x) / 2, (blo.y + bhi.y) / 2, 0.546 - RAIL_FLANGE_M + RAIL_FLANGE_M))
            set_origin(o, p)
            pivots.append({"node": g, "pivot": glb_frame(p), "axis": [0, 1, 0], "range_deg": [-6, 6]})
            bogies.append({"node": g, "centre": glb_frame(p), "axles": 3, "wheel_radius_m": 0.546})
        else:
            p = Vector(((blo.x + bhi.x) / 2, (blo.y + bhi.y) / 2, blo.z))
            set_origin(o, p)
            raised = (bhi.z - blo.z) > 1.0
            pivots.append({"node": g, "pivot": glb_frame(p), "axis": [1, 0, 0], "range_deg": [0, 60],
                           "note": ("raised in the source (frame %.2f m tall)" if raised else "folded in the source (frame %.2f m tall)") % (bhi.z - blo.z)})
    tex_dir = out / "_tex" / name
    base = out / name
    bpiv = {pv["node"]: Vector((pv["pivot"][0], -pv["pivot"][2], pv["pivot"][1])) for pv in pivots}
    lods = [export_lod(lod_path(base, 0), tex_dir / "l0", 512)]  # docs/vehicles.md: trains use 512 px
    # LOD1: pantographs go (thin bars), bogies become closed hulls that still reach the rail, body decimated
    for g in pant:
        if nodes[g] and alive(nodes[g]):
            bpy.data.objects.remove(nodes[g], do_unlink=True)
    for g in groups:
        h = hull_obj(bpy.data.objects[g], 48, g); set_origin(h, bpiv[g])
    hb = c.tri_count([bpy.data.objects[g] for g in groups])
    tgt = b["lod1"] - hb - 40
    body = bpy.data.objects["body"]
    spare = body.data.copy(); spare_l2 = body.data.copy()
    print("LOC1 LOD1 body before", c.tri_count([body]))
    # one body object decimated whole collapsed to ~200 triangles; per material with a bbox share works,
    # but collapse overshoots, so ask for less until it fits
    ok = False
    for f in (1.0, 0.85, 0.7, 0.55):
        if not alive(body):
            body = bpy.data.objects.new("body", spare.copy()); bpy.context.scene.collection.objects.link(body)
        parts = separate_by_material([body])
        area_decimate(int(tgt * f), parts, weight="bbox", min_tris=12)
        got = c.tri_count([o for o in parts if alive(o)])
        print("LOC1 LOD1 body per-material decimation", got, "asked", int(tgt * f), "target", tgt)
        if 0.6 * tgt <= got <= 1.02 * tgt:
            ok = True; break
        for o in parts:
            if alive(o):
                bpy.data.objects.remove(o, do_unlink=True)
    if not ok:  # collapse failed on this body: fall back to convex chunks
        nb = bpy.data.objects.new("body", spare); bpy.context.scene.collection.objects.link(nb)
        hull_lod(tgt, name="body", cell=1.5, max_parts=200, min_tris=8, objs=[nb])
        print("LOC1 LOD1 body hull chunks", c.tri_count([bpy.data.objects["body"]]))
    else:
        join_named([o for o in parts if alive(o)], "body")
    lods.append(export_lod(lod_path(base, 1), tex_dir / "l1", 256))
    # LOD2: body hull chunks plus one box per bogie (rail to bogie top, buffer beam included)
    boxes = []
    for g in groups:
        o = bpy.data.objects[g]; blo, bhi = obj_bounds(o)
        mat = o.data.materials[0] if o.data.materials else None
        bpy.data.objects.remove(o, do_unlink=True)
        boxes.append(box_obj(blo, bhi, mat, g + "_box", uv=(0.5, 0.15)))
    bpy.data.objects.remove(bpy.data.objects["body"], do_unlink=True)  # LOD2 is cut from the LOD0 body
    nb = bpy.data.objects.new("body", spare_l2); bpy.context.scene.collection.objects.link(nb)
    hull_lod(b["lod2"] - 12 * len(boxes) - 10, objs=[nb])
    join_named([bpy.data.objects["body"]] + boxes, "body")
    lods.append(export_lod(lod_path(base, 2), tex_dir / "l2", 128))
    return {"name": name, "pick": pick, "kind": kind, "lods": lods, "collision": collision,
            "extra": {"size_m_final": size, "frame_note": "front -Z (either cab; twin-cab), origin mid-car on the rail top, wheels 28 mm below",
                      "nodes": list(k for k, v in nodes.items() if v) + ["body"], "pivots": pivots, "bogies": bogies,
                      "scale_note": f"scaled x{s:.4f} to the published width 3.152 m; length {size['length']} m includes buffers and couplers (published 20.56 m over buffers); height {size['height']} m with the front pantograph raised as in the source (the rear one is folded)",
                      "wheelsets": "not separate: the source fuses wheels into the bogie meshes",
                      "texture_note": "512 px maps, as docs/vehicles.md asks for trains (budgets.json allows 1,024)",
                      "far_lods": "LOD1 drops the pantographs and turns each bogie into a closed hull; LOD2 is body hulls plus a box per bogie, so both reach the rail"}}


def build_pas1(out: Path) -> dict:
    name, pick, kind = "coach_express", "PAS1", "train_coach"
    c.reset(); c.import_gltf(pick); single_user()
    tex = "Compartmentlambert5SG_baseColor.png"
    rects = []
    for dy in (0.0, 0.215):  # the two long sides share one layout, 0.215 apart
        rects += [(0.045, 0.268 + dy, 0.080, 0.305 + dy, "border"),     # railway emblem
                  (0.103, 0.311 + dy, 0.147, 0.336 + dy, "sample", (0.200, 0.324 + dy)),     # welcome logo (light band)
                  (0.853, 0.311 + dy, 0.897, 0.336 + dy, "sample", (0.800, 0.324 + dy)),
                  (0.180, 0.376 + dy, 0.252, 0.410 + dy, "border"),     # coach number
                  (0.748, 0.376 + dy, 0.822, 0.410 + dy, "border"),
                  (0.558, 0.376 + dy, 0.642, 0.410 + dy, "border")]     # class lettering
    rects += [(0.073, 0.838, 0.147, 0.864, "border"), (0.353, 0.838, 0.427, 0.864, "border"),   # "INDIAN RAILWAYS" on the ends
              (0.196, 0.781, 0.230, 0.805, "border"), (0.476, 0.781, 0.510, 0.805, "border")]   # end stencils
    paint_all({tex: rects})
    c.apply_transforms()
    drop_maps(("normal", "orm"))
    wheels = [o for o in c.meshes() if o.name.startswith("Object_") and 6 <= int(o.name.split("_")[1].split(".")[0]) <= 13]
    # wheelsets: pair left and right wheels by their position along the car
    ws = {}
    for o in wheels:
        lo, hi = obj_bounds(o); y = round((lo.y + hi.y) / 2, 2)
        ws.setdefault(y, []).append(o)
    ys = sorted(ws)
    wnames = {}
    front = [y for y in ys if y > 0]; rear = [y for y in ys if y < 0]
    for i, y in enumerate(sorted(front, reverse=True)):
        wnames[y] = f"wheelset_f{i + 1}"
    for i, y in enumerate(sorted(rear)):
        wnames[y] = f"wheelset_r{i + 1}"
    wnodes = {wnames[y]: join_named(ws[y], wnames[y]) for y in ys}
    groups = {"bogie_front": [], "bogie_rear": []}
    for o in list(c.meshes()):
        if o in wnodes.values():
            continue
        lo, hi = obj_bounds(o)
        if hi.z < 1.2:
            for g, lst in split_by(o, lambda p: ("bogie_front" if p[1] > 0 else "bogie_rear") if (2.6 < abs(p[1]) < 5.75 and p[2] < 0.75) else None).items():
                groups[g] += lst
    bnodes = {g: join_named(l, g) for g, l in groups.items()}
    for o in list(c.meshes()):  # the berths inside: not seen through the dark windows
        if o.name.split(".")[0] in ("Object_30", "Object_31"):
            bpy.data.objects.remove(o, do_unlink=True)
    body_parts = [o for o in c.meshes() if o not in wnodes.values() and o not in bnodes.values()]
    print("materials after merge", merge_flat_materials(0.1))
    print("small islands dropped", drop_small_islands(body_parts + list(bnodes.values()), 0.08))
    c.weld()
    lo, hi = c.bounds()
    s = 3.25 / (hi.x - lo.x)  # ICF/LHB body width about 3.25 m
    c.make_root().matrix_world = Matrix.Scale(s, 4); bpy.context.view_layer.update()
    c.ground(); c.apply_transforms()
    shift_all(dz=-RAIL_FLANGE_M)
    # The source is not to scale (check round 2): at a 3.25 m width it is 20.6 m long, 4.57 m high,
    # with 1.24 m wheels 0.42 m thick. Stretch it to an ICF length, give the wheelsets real 915 mm
    # wheels on broad gauge, lower the body by the wheel-size difference and bring the roof to 4.10 m.
    lo, hi = c.bounds()
    ky = PAS1_LENGTH / (hi.y - lo.y)
    c.make_root().matrix_world = Matrix.Diagonal((1.0, ky, 1.0, 1.0)); bpy.context.view_layer.update(); c.apply_transforms()
    for g, o in wnodes.items():
        area_decimate(90, [o], protect=(g,))
    r_new = 0.4575
    r_old = []
    for w in wnodes.values():
        me = w.data
        v = np.empty(len(me.vertices) * 3); me.vertices.foreach_get("co", v); v = v.reshape(-1, 3)
        for side in (-1.0, 1.0):
            sel = v[:, 0] * side > 0
            if not sel.any():
                continue
            mn, mx = v[sel].min(0), v[sel].max(0); cen = (mn + mx) / 2; half = np.maximum((mx - mn) / 2, 1e-4)
            r_old.append(half[2])
            new_c = np.array([side * 0.874, cen[1], r_new - RAIL_FLANGE_M])
            v[sel] = new_c + (v[sel] - cen) * np.array([0.07 / half[0], r_new / half[1], r_new / half[2]])
        me.vertices.foreach_set("co", v.ravel()); me.update()
    drop = float(np.mean(r_old)) - r_new
    others = [o for o in c.meshes() if o not in wnodes.values()]
    top = c.bounds(others)[1].z
    kz = PAS1_HEIGHT / (top - drop)
    for o in others:
        me = o.data
        v = np.empty(len(me.vertices) * 3); me.vertices.foreach_get("co", v); v = v.reshape(-1, 3)
        v[:, 2] = (v[:, 2] - drop) * kz
        me.vertices.foreach_set("co", v.ravel()); me.update()
    print("PAS1 rescale: ky", round(ky, 4), "wheel r", round(float(np.mean(r_old)), 3), "->", r_new, "drop", round(drop, 3), "kz", round(kz, 4))
    b = BUDGETS[kind]
    for g, o in bnodes.items():
        area_decimate(400 - 4 * 45, [o], protect=(g,))
    body_parts = [o for o in body_parts if alive(o)]
    area_decimate(2900, body_parts, weight="bbox")
    body = join_named([o for o in body_parts if alive(o)], "body")
    print("PAS1 body", c.tri_count([body]), "bogies", [c.tri_count([o]) for o in bnodes.values()], "wheelsets", [c.tri_count([o]) for o in wnodes.values()])
    size = c.size_m(); collision = [{"shape": "auto_box"}]
    pivots, bogies, piv = [], [], {}
    for g, o in bnodes.items():
        mine = [wnodes[k] for k in wnodes if k.startswith("wheelset_" + g[6])]
        wy = np.mean([(obj_bounds(w)[0].y + obj_bounds(w)[1].y) / 2 for w in mine])  # midway between its wheelsets
        wz = np.mean([(obj_bounds(w)[0].z + obj_bounds(w)[1].z) / 2 for w in mine])
        p = Vector((0.0, float(wy), float(wz)))
        set_origin(o, p); piv[g] = p
        pivots.append({"node": g, "pivot": glb_frame(p), "axis": [0, 1, 0], "range_deg": [-6, 6]})
        bogies.append({"node": g, "centre": glb_frame(p), "axles": 2, "wheel_radius_m": r_new, "wheelsets": sorted(w.name for w in mine)})
        for w in mine:
            wlo, whi = obj_bounds(w)
            set_origin(w, (wlo + whi) / 2)
            parent_keep(w, o)
    tex_dir = out / "_tex" / name; base = out / name
    lods = [export_lod(lod_path(base, 0), tex_dir / "l0", b["texture_px"])]
    for w in wnodes.values():
        mw = w.matrix_world.copy(); w.parent = None; w.matrix_world = mw
    bpy.context.view_layer.update(); c.apply_transforms()
    # LOD1: each bogie with its wheelsets becomes one closed hull (keeps its pivot, reaches the rail)
    for g in bnodes:
        mine = [bpy.data.objects[k] for k in wnodes if k.startswith("wheelset_" + g[6])]
        jb = join_named([bpy.data.objects[g]] + mine, g)
        h = hull_obj(jb, 40, g); set_origin(h, piv[g])
    hb = c.tri_count([bpy.data.objects[g] for g in bnodes])
    area_decimate(b["lod1"] - hb - 20, [bpy.data.objects["body"]], weight="bbox", min_tris=10, protect=("body",))
    lods.append(export_lod(lod_path(base, 1), tex_dir / "l1", 256))
    boxes = []
    for g in bnodes:
        o = bpy.data.objects[g]; blo, bhi = obj_bounds(o)
        mat = o.data.materials[0] if o.data.materials else None
        bpy.data.objects.remove(o, do_unlink=True)
        boxes.append(box_obj(blo, bhi, mat, g + "_box", uv=(0.5, 0.05)))
    hull_lod(min(b["lod2"], lods[-1]["triangles"] // 2) - 12 * len(boxes) - 6, objs=[bpy.data.objects["body"]])
    join_named([bpy.data.objects["body"]] + boxes, "body")
    lods.append(export_lod(lod_path(base, 2), tex_dir / "l2", 128))
    return {"name": name, "pick": pick, "kind": kind, "lods": lods, "collision": collision,
            "extra": {"size_m_final": size, "frame_note": "front -Z (symmetric coach), origin mid-car on the rail top, wheels 28 mm below",
                      "nodes": ["body"] + list(bnodes) + list(wnodes), "pivots": pivots, "bogies": bogies,
                      "gauge_m": 1.676, "wheel_tread_x_m": 0.874,
                      "scale_note": f"the source is not to scale: scaled x{s:.4f} to a 3.25 m body width, then stretched x{ky:.3f} along the car to {PAS1_LENGTH} m (ICF 21.3-22.3 m over buffers); wheelsets resized from {2 * float(np.mean(r_old)):.2f} m to 0.915 m wheels on broad gauge (treads at x = +-0.874), body and bogie frames lowered {drop:.3f} m and scaled x{kz:.3f} in height so the roof is at {PAS1_HEIGHT} m above the rail",
                      "far_lods": "LOD1: bogies as closed hulls with their pivots; LOD2: body hulls plus a box per bogie"}}


def build_rlp1(out: Path) -> dict:
    """Track scan -> a 13 m broad-gauge segment of 11 copies of one two-sleeper slice."""
    name, pick, kind = "track_bg_13m", "RLP1", "rail_track"
    c.reset(); c.import_gltf(pick); single_user(); c.apply_transforms()
    ob = join_named(c.meshes(), "track"); c.weld()

    def verts():
        a = np.empty(len(ob.data.vertices) * 3); ob.data.vertices.foreach_get("co", a); return a.reshape(-1, 3)

    def xform(M):
        ob.data.transform(M); ob.data.update()
    v = verts()
    # level the scan plane: smallest principal axis -> Z
    m0 = v.mean(0); w, e = np.linalg.eigh(np.cov((v - m0).T)); nrm = e[:, 0] * (1 if e[2, 0] > 0 else -1)
    xform(Matrix.Translation(-Vector(m0)))
    xform(Vector(nrm).rotation_difference(Vector((0, 0, 1))).to_matrix().to_4x4())
    info = {}
    for it in range(3):
        v = verts()
        top = v[v[:, 2] > np.percentile(v[:, 2], 97)]
        cut = np.median(top[:, 1])
        for _ in range(10):  # 2-means along Y (rails run along X)
            a, b = top[top[:, 1] < cut], top[top[:, 1] >= cut]
            cut = (a[:, 1].mean() + b[:, 1].mean()) / 2
        rails = [top[top[:, 1] < cut], top[top[:, 1] >= cut]]
        ang = np.mean([math.atan(np.polyfit(r[:, 0], r[:, 1], 1)[0]) for r in rails])
        xform(Matrix.Rotation(-ang, 4, "Z"))
        v = verts(); top = v[v[:, 2] > np.percentile(v[:, 2], 97)]
        rails = [top[top[:, 1] < cut], top[top[:, 1] >= cut]]
        slope_x = np.mean([np.polyfit(r[:, 0], r[:, 2], 1)[0] for r in rails])
        zc = [np.percentile(r[:, 2], 80) for r in rails]; yc = [np.median(r[:, 1]) for r in rails]
        slope_y = (zc[1] - zc[0]) / (yc[1] - yc[0])
        xform(Matrix.Rotation(math.atan(slope_x), 4, "Y") @ Matrix.Rotation(-math.atan(slope_y), 4, "X"))
        info = {"rail_y": yc, "angle_deg": math.degrees(ang), "slope_x": slope_x, "slope_y": slope_y}
    v = verts(); top = v[v[:, 2] > np.percentile(v[:, 2], 97)]
    rails = [top[top[:, 1] < cut], top[top[:, 1] >= cut]]
    yc = [float(np.median(r[:, 1])) for r in rails]
    rail_top = float(np.mean([np.percentile(r[:, 2], 90) for r in rails]))
    spacing = yc[1] - yc[0]
    k = 1.507 / spacing  # standard gauge 1,435 mm + one 72 mm rail head = rail centre spacing
    xform(Matrix.Translation(Vector((0, -(yc[0] + yc[1]) / 2, -rail_top))))
    xform(Matrix.Scale(k, 4))
    v = verts()
    # sleepers: flat concrete tops have few scan vertices, so they show as low-density runs between the rails
    mid = v[np.abs(v[:, 1]) < 0.5]
    bins = np.arange(mid[:, 0].min(), mid[:, 0].max(), 0.02)
    dens = np.histogram(mid[:, 0], bins=np.append(bins, bins[-1] + 0.02))[0].astype(float)
    dens = np.convolve(dens, np.ones(5) / 5, mode="same")
    thr = 0.45 * np.median(dens)
    lo_ = dens < thr
    runs, run_edges, start = [], [], None
    for i, hh in enumerate(lo_):
        if hh and start is None:
            start = i
        if (not hh or i == len(lo_) - 1) and start is not None:
            if (i - start) * 0.02 >= 0.15 and start > 2 and i < len(lo_) - 3:
                runs.append(float((bins[start] + bins[i - 1] + 0.02) / 2)); run_edges.append((float(bins[start]), float(bins[i - 1] + 0.02)))
                print("SLEEPER_RUN", round(bins[start], 3), round(bins[i - 1] + 0.02, 3))
            start = None
    print("SLEEPERS", [round(r, 3) for r in runs], "thr", round(thr, 3))
    pitch = float(np.median(np.diff(runs))) if len(runs) > 1 else 0.6
    n_p = 1
    seg_len, slices = 13.0, 22          # broad-gauge pitch 13 m / 22 = 0.591 m (Indian concrete sleepers: 0.60-0.65 m)
    half = seg_len / slices / 2
    vx = verts()[:, 0]
    fits = [r for r in runs if vx.min() + 0.02 < r - half and r + half < vx.max() - 0.02]
    if not fits:
        raise RuntimeError(f"no sleeper with a full {2 * half:.3f} m window: runs {runs}, x {vx.min():.3f}..{vx.max():.3f}")
    x0c = min(fits, key=lambda r: abs(r - (vx.min() + vx.max()) / 2))
    crop = 1.78  # ballast shoulder (before widening): straight sides let the decimator work
    bm = bmesh.new(); bm.from_mesh(ob.data)
    for co, no in (((x0c - half, 0, 0), (-1, 0, 0)), ((x0c + half, 0, 0), (1, 0, 0)), ((0, -crop, 0), (0, -1, 0)), ((0, crop, 0), (0, 1, 0))):
        bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=co, plane_no=no, clear_outer=True)
    bm.to_mesh(ob.data); bm.free()
    # widen standard gauge to broad gauge: stretch only the middle (inside the rail feet)
    a, d = 0.58, (1.676 - 1.435) / 2
    v = verts()
    y = v[:, 1]
    v[:, 1] = np.where(np.abs(y) <= a, y * (a + d) / a, y + np.sign(y) * d)
    v[:, 0] = v[:, 0] - (x0c - half)    # slice runs 0..0.591 m, one sleeper in its middle, true size
    ob.data.vertices.foreach_set("co", v.ravel()); ob.data.update()
    lo, hi = c.bounds()
    rail_top_y = float(-lo.z)            # ballast bottom on the ground (y = 0); the rail top sits this high
    xform(Matrix.Translation(Vector((0, 0, -lo.z))))
    b = BUDGETS[kind]
    tex_dir = out / "_tex" / name; base = out / name
    slice_len = seg_len / slices
    lo, hi = c.bounds()
    # The welded scan has about a hundred handles, so the collapse decimator stalls near 1,300
    # triangles (it never changes topology). Instead the scan is resampled as a heightfield on
    # sample lines placed at the rail and sleeper edges, made periodic (both ends identical, so the
    # copies tile without steps), and its colour and normals are baked from the full scan.
    from mathutils.bvhtree import BVHTree
    dg = bpy.context.evaluated_depsgraph_get()
    bvh = BVHTree.FromObject(ob, dg)
    ztop = hi.z + 1.0
    L = slice_len
    rc, hw_head, hw_foot = 0.874, 0.036, 0.075
    ys_full = [0.0, 0.45, rc - 0.11, rc - hw_foot, rc - hw_head, rc + hw_head, rc + hw_foot, 1.10, 1.42, 1.47, crop + d - 0.01]
    ys_far = [0.0, rc - hw_foot, rc - hw_head, rc + hw_head, rc + hw_foot, crop + d - 0.01]

    def sym(v):
        return sorted({-x for x in v} | set(v))

    def hfield(xs, ys, name):
        zs = np.zeros((len(xs), len(ys)))
        for i, x in enumerate(xs):
            for j, yy in enumerate(ys):
                hit = bvh.ray_cast(Vector((min(max(x, 0.002), L - 0.002), yy, ztop)), Vector((0, 0, -1)))
                zs[i, j] = hit[0].z if hit[0] is not None else np.nan
        for j in range(len(ys)):  # fill misses from the column, then make the ends periodic
            col = zs[:, j]
            if np.isnan(col).all():
                col[:] = 0.0
            col[np.isnan(col)] = np.nanmean(col)
        zs[0] = zs[-1] = (zs[0] + zs[-1]) / 2
        zs = np.maximum(zs, 0.0)
        bm = bmesh.new()
        vs = [[bm.verts.new((x, yy, zs[i, j])) for j, yy in enumerate(ys)] for i, x in enumerate(xs)]
        uvl = bm.loops.layers.uv.new("UVMap")
        y0, y1 = ys[0], ys[-1]
        for i in range(len(xs) - 1):
            for j in range(len(ys) - 1):
                for tri in ((vs[i][j], vs[i + 1][j], vs[i + 1][j + 1]), (vs[i][j], vs[i + 1][j + 1], vs[i][j + 1])):
                    f = bm.faces.new(tri)
                    for lp in f.loops:
                        lp[uvl].uv = (lp.vert.co.x / L, (lp.vert.co.y - y0) / (y1 - y0))
        bm.normal_update()
        me_ = bpy.data.meshes.new(name); bm.to_mesh(me_); bm.free()
        o_ = bpy.data.objects.new(name, me_); bpy.context.scene.collection.objects.link(o_)
        if any(p.normal.z < 0 for p in me_.polygons[:4]):
            me_.flip_normals()
        return o_
    sx = L / 2
    shw = min(0.2, max(0.1, float(np.median([e1 - e0 for e0, e1 in run_edges])) / 2))
    xs0 = [0.0, sx - shw - 0.02, sx - shw + 0.01, sx + shw - 0.01, sx + shw + 0.02, L]
    low = hfield(xs0, sym(ys_full), "track")
    W, H = 256, 1024
    col_img = bpy.data.images.new("track_base", W, H, alpha=False)
    nrm_img = bpy.data.images.new("track_normal", W, H, alpha=False); nrm_img.colorspace_settings.name = "Non-Color"
    mat = bpy.data.materials.new("track"); mat.use_nodes = True
    nt = mat.node_tree; pr = principled(mat)
    tcol = nt.nodes.new("ShaderNodeTexImage"); tcol.image = col_img
    tnrm = nt.nodes.new("ShaderNodeTexImage"); tnrm.image = nrm_img
    nmap = nt.nodes.new("ShaderNodeNormalMap")
    nt.links.new(tcol.outputs["Color"], pr.inputs["Base Color"])
    nt.links.new(tnrm.outputs["Color"], nmap.inputs["Color"]); nt.links.new(nmap.outputs["Normal"], pr.inputs["Normal"])
    pr.inputs["Roughness"].default_value = 0.9
    low.data.materials.append(mat)
    sc = bpy.context.scene
    try:
        sc.render.engine = "CYCLES"
    except TypeError as e:
        print("engine", e)
    sc.cycles.device = "CPU"; sc.cycles.samples = 4
    sc.render.bake.use_selected_to_active = True
    sc.render.bake.cage_extrusion = 0.12; sc.render.bake.max_ray_distance = 0.3; sc.render.bake.margin = 4
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True); low.select_set(True); bpy.context.view_layer.objects.active = low
    for img_node, btype in ((tcol, "DIFFUSE"), (tnrm, "NORMAL")):
        nt.nodes.active = img_node
        if btype == "DIFFUSE":
            bpy.ops.object.bake(type="DIFFUSE", pass_filter={"COLOR"}, use_selected_to_active=True)
        else:
            bpy.ops.object.bake(type="NORMAL", normal_space="TANGENT", use_selected_to_active=True)
    # Export meshes (check round 2: the per-slice heightfield with the rails in it was 4,400 / 440
    # triangles against 2,000 / 400). The rails are continuous strips over the whole 13 m (a head, two
    # slanted sides and a bottom: 8 triangles each) and the ground heightfield has no rail lines, so
    # only the sleepers need lines across the track. UVs keep the bake's planar mapping (v across the
    # track, u = x / slice length, repeating), so the baked colour and normals still line up.
    edge = crop + d - 0.01
    ys_ground = sym([1.42, 1.47, edge])

    def ray(x, yy):
        hit = bvh.ray_cast(Vector((x, yy, ztop)), Vector((0, 0, -1)))
        return hit[0].z if hit[0] is not None else None
    feet = [ray(sx + dx, sgn * (rc + off)) for dx in (-0.05, 0.0, 0.05) for sgn in (-1, 1) for off in (-0.11, 0.11)]
    z_foot = float(np.median([z for z in feet if z is not None]))
    z_top = rail_top_y
    yb0, yb1 = sym(ys_full)[0], sym(ys_full)[-1]

    def rails_obj(name, length, bottoms=True):
        bm = bmesh.new(); uvl = bm.loops.layers.uv.new("UVMap")
        for sgn in (-1, 1):
            prof = [(sgn * (rc - hw_foot), z_foot), (sgn * (rc - hw_head), z_top), (sgn * (rc + hw_head), z_top), (sgn * (rc + hw_foot), z_foot)]
            quads = [(prof[i], prof[i + 1], False) for i in range(3)]
            if bottoms:
                quads.append((prof[3], prof[0], True))
            for p0, p1, bottom in quads:
                vs = [bm.verts.new((0.0, p0[0], p0[1])), bm.verts.new((length, p0[0], p0[1])),
                      bm.verts.new((length, p1[0], p1[1])), bm.verts.new((0.0, p1[0], p1[1]))]
                f = bm.faces.new(vs); f.normal_update()
                cen = f.calc_center_median()
                want = Vector((0, 0, -1)) if bottom else Vector((0, cen.y - sgn * rc, cen.z - (z_foot - 0.05)))
                if f.normal.dot(want) < 0:
                    f.normal_flip()
                for lp in f.loops:
                    lp[uvl].uv = (lp.vert.co.x / L, (lp.vert.co.y - yb0) / (yb1 - yb0))
        bmesh.ops.triangulate(bm, faces=bm.faces[:])
        me_ = bpy.data.meshes.new(name); bm.to_mesh(me_); bm.free()
        o_ = bpy.data.objects.new(name, me_); bpy.context.scene.collection.objects.link(o_)
        return o_

    def tiled(src, n):
        bm = bmesh.new(); bm.from_mesh(src.data)
        one = bm.copy()
        for i in range(1, n):
            tmp = one.copy(); bmesh.ops.translate(tmp, verts=tmp.verts, vec=(i * L, 0, 0))
            me_tmp = bpy.data.meshes.new("tmp"); tmp.to_mesh(me_tmp); bm.from_mesh(me_tmp); tmp.free(); bpy.data.meshes.remove(me_tmp)
        one.free()
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
        bm.to_mesh(src.data); bm.free()
        return src

    def stretched(src):
        vv = np.empty(len(src.data.vertices) * 3); src.data.vertices.foreach_get("co", vv); vv = vv.reshape(-1, 3)
        vv[:, 0] *= slices; src.data.vertices.foreach_set("co", vv.ravel()); src.data.update()
        uvd = src.data.uv_layers.active.data
        uvs = np.empty(len(uvd) * 2, dtype=np.float32); uvd.foreach_get("uv", uvs); uvs = uvs.reshape(-1, 2)
        uvs[:, 0] *= slices; uvd.foreach_set("uv", uvs.ravel())
        return src

    g0 = tiled(hfield(xs0, ys_ground, "g0"), slices)        # sleepers modelled
    g1 = stretched(hfield([0.0, L], ys_ground, "g1"))         # flat ballast, sleepers only in the texture
    g2 = stretched(hfield([0.0, L], [-edge, edge], "g2"))
    protos = {0: [g0, rails_obj("r0", seg_len)], 1: [g1, rails_obj("r1", seg_len)], 2: [g2, rails_obj("r2", seg_len, bottoms=False)]}
    bpy.data.objects.remove(low, do_unlink=True)
    bpy.data.objects.remove(ob, do_unlink=True)
    zmin = min(c.bounds([o])[0].z for o in protos[0])
    for li in protos:
        protos[li] = join_named(protos[li], f"track_l{li}")
        protos[li].data.materials.clear(); protos[li].data.materials.append(mat)
        protos[li].data.transform(Matrix.Translation(Vector((-seg_len / 2, 0.0, -zmin))))
        protos[li].data.transform(Matrix.Rotation(math.pi / 2, 4, "Z"))  # along the track = Blender Y = glTF Z
        bpy.context.scene.collection.objects.unlink(protos[li])
    rail_top_y -= zmin
    z_foot -= zmin
    lods = []
    for li in (0, 1, 2):
        for o in list(c.meshes()):
            bpy.context.scene.collection.objects.unlink(o)
        sobj = protos[li]; bpy.context.scene.collection.objects.link(sobj); sobj.name = sobj.data.name = "track"
        if li == 0:
            size = c.size_m(); lo2, hi2 = c.bounds()
            collision = [{"shape": "box", "centre": [0.0, round(z_foot / 2, 3), 0.0], "size": [round(hi2.x - lo2.x, 3), round(z_foot, 3), seg_len],
                          "note": "ballast up to the sleeper tops; rails are not collided"}]
        lods.append(export_lod(lod_path(base, li), tex_dir / f"l{li}", [512, 256, 128][li]))
        sobj.name = sobj.data.name = f"track_done{li}"
    return {"name": name, "pick": pick, "kind": kind, "lods": lods, "collision": collision,
            "extra": {"size_m_final": size, "frame_note": "track along Z, lowest ballast point on the ground (y = 0), rail top at rail_top_y, rail centres at x = +-0.874; tiles end to end every 13.0 m",
                      "tile_length_m": seg_len, "slices": slices, "sleepers_per_segment": slices * n_p,
                      "sleeper_pitch_m": round(seg_len / (slices * n_p), 4), "scan_sleeper_pitch_m": round(pitch, 4), "scan_pitches_used": n_p,
                      "gauge_m": 1.676, "rail_top_y": round(rail_top_y, 3), "sleeper_top_y": round(z_foot, 3), "ballast_bottom_y": 0.0,
                      "geometry_note": "LOD0: one scanned sleeper slice as a heightfield (sleeper edges modelled), tiled 22 times, plus continuous rail strips; LOD1: flat ballast strip plus rails; LOD2: one quad plus rail tops and sides. The ballast between sleepers is lower than the rail foot, so the rails span between sleepers as on real track",
                      "texture_note": "colour and tangent normal baked (Cycles) from the full-resolution scan slice onto planar UVs (256 x 1024 bake, stored at 128 x 512), repeating once per sleeper",
                      "scale_note": f"scale x{k:.4f} from the scan, assuming the scanned track is standard gauge (1,435 mm; rail centres 1.507 m). Widened to broad gauge 1,676 mm by stretching only the part between the rails by {(a + d) / a:.3f}",
                      "level_fix": info}}


# ======================================================================= bus

def build_bus1(out: Path) -> dict:
    import re
    name, pick, kind = "bus_suburban", "BUS1", "bus"
    c.reset(); c.import_gltf(pick); single_user()
    wheel_groups = {}
    for e in bpy.data.objects:
        if e.type == "EMPTY" and any("F01" in ch.name for ch in e.children):
            wheel_groups[e.name] = [ch.name for ch in e.children if ch.type == "MESH"]
    steer_names = [o.name for o in c.meshes() if re.search(r"strring|steer", o.name, re.I)]
    c.apply_transforms()
    print("flattened", flatten_textures())  # photo textures (dashboards, other buses, a drawing) go
    print("materials after merge", merge_flat_materials(0.09))
    wnodes = []
    for g, names in wheel_groups.items():
        wnodes.append(join_named([bpy.data.objects[n] for n in names if n in bpy.data.objects], g))
    steering = join_named([bpy.data.objects[n] for n in steer_names], "steering")
    body = join_named([o for o in c.meshes() if o not in wnodes and o is not steering], "body")
    c.weld()
    c.orient("+y", kind="vehicle")  # the cab (steering wheel, windscreen) is at +Y already
    c.ground(); c.apply_transforms()
    lo, hi = c.bounds(); cy = (lo.y + hi.y) / 2
    for o in wnodes:
        wlo, whi = obj_bounds(o); p = (wlo + whi) / 2
        o.name = ("wheel_f" if p.y > cy else "wheel_r") + ("r" if p.x > 0 else "l")
        o.data.name = o.name
    W = {o.name: o for o in wnodes}
    # Rear wheels (check round 2): the source's rear wheel groups are damaged (one floats 0.15 m, one
    # lost its top, neither is round). Rebuild both as duals from the intact front wheel of the same
    # side: outer tyre on the front track, inner tyre beside it, on the old rear axle line.
    for w in ("wheel_fl", "wheel_fr"):
        area_decimate(240, [W[w]], protect=(w,))
    ry = float(np.mean([(obj_bounds(W[w])[0].y + obj_bounds(W[w])[1].y) / 2 for w in ("wheel_rl", "wheel_rr")]))
    for side in ("l", "r"):
        src = W["wheel_f" + side]; slo, shi = obj_bounds(src); sc_ = (slo + shi) / 2; width = shi.x - slo.x
        sgn = 1.0 if side == "r" else -1.0
        bpy.data.objects.remove(W["wheel_r" + side], do_unlink=True)
        parts = []
        for dx in (0.0, -sgn * (width + 0.03)):
            d = src.copy(); d.data = src.data.copy(); bpy.context.scene.collection.objects.link(d)
            d.data.transform(Matrix.Translation(Vector((dx, ry - sc_.y, 0.0)))); parts.append(d)
        W["wheel_r" + side] = join_named(parts, "wheel_r" + side)
    wnodes = [W[k] for k in ("wheel_fl", "wheel_fr", "wheel_rl", "wheel_rr")]
    fy = np.mean([(obj_bounds(W[w])[0].y + obj_bounds(W[w])[1].y) / 2 for w in ("wheel_fl", "wheel_fr")])
    shift_all(dy=-(fy + ry) / 2)  # centred between the axles (docs/vehicles.md)
    pal, ncol = palette_atlas("bus_palette")
    print("palette colours", ncol)
    b = BUDGETS[kind]
    area_decimate(150, [steering], protect=("steering",))
    wt = c.tri_count(wnodes) + c.tri_count([steering])
    area_decimate(b["lod0"] - wt - 400, [bpy.data.objects["body"]], protect=("body",))
    lo, hi = c.bounds()
    wheels = []
    for o in wnodes:
        wlo, whi = obj_bounds(o); p = (wlo + whi) / 2
        set_origin(o, p)
        wheels.append({"node": o.name, "centre": glb_frame(p), "radius": round((whi.z - wlo.z) / 2, 3), "steers": o.name.startswith("wheel_f"),
                       "driven": o.name.startswith("wheel_r"), "dual": o.name.startswith("wheel_r"), "lod_max": 1})
    # steering: origin on the hub; the column is the wheel's thinnest axis, pointing up towards the driver
    me = steering.data
    v = np.empty(len(me.vertices) * 3); me.vertices.foreach_get("co", v); v = v.reshape(-1, 3)
    mw = np.array(steering.matrix_world); v = v @ mw[:3, :3].T + mw[:3, 3]
    hub = (v.min(0) + v.max(0)) / 2
    ev, evec = np.linalg.eigh(np.cov((v - v.mean(0)).T)); ax = evec[:, 0]
    if ax[2] < 0:
        ax = -ax
    set_origin(steering, Vector(hub))
    steer = {"node": "steering", "hub": glb_frame(hub), "axis": [round(float(ax[0]), 4), round(float(ax[2]), 4), round(float(-ax[1]), 4)],
             "radius": round(float(np.ptp(v, axis=0).max() / 2), 3), "note": "driver on the right; axis from the wheel's thinnest direction"}
    # anchors (empty nodes, LOD0 only)
    add_anchor("marker_front", (0.0, hi.y, 1.2))
    seat = Vector(hub) + Vector((0.0, -0.45, -0.40))
    add_anchor("seat_driver", seat)
    lamps = {"lamp_front_l": (-0.95, hi.y, 0.75), "lamp_front_r": (0.95, hi.y, 0.75), "lamp_rear_l": (-1.05, lo.y, 0.95), "lamp_rear_r": (1.05, lo.y, 0.95)}
    for k, pp in lamps.items():
        add_anchor(k, pp)
    collision = [{"shape": "auto_box"}]
    rh = 1.25
    phys = {"mass": 11500, "wheels": [{"x": w["centre"][0], "y": round(w["radius"] + 0.3 - rh, 3), "z": w["centre"][2], "radius": w["radius"],
                                        "steers": w["steers"], "driven": w["driven"]} for w in wheels],
            "gears": 5, "rideHeight": rh, "engineForce": 36000, "maxSpeed": 17, "maxSteer": 0.6, "brakeForce": 950, "drift": 0.95,
            "notes": "proposed starting values (estimated): bus_city's numbers (9,800 kg, 11.4 m) scaled for this 12.2 m body; wheel.y = radius + 0.3 - rideHeight"}
    tex_dir = out / "_tex" / name; base = out / name
    lods = [export_lod(lod_path(base, 0), tex_dir / "l0", 256)]
    drop_anchors()
    # LOD1: interior gone, the shell as convex chunks on a 1.2 m grid (closed, so no holes), each face
    # coloured from the nearest LOD0 face through the palette; wheels decimated, steering gone
    bpy.data.objects.remove(steering, do_unlink=True)
    wrefs = {}
    for o in list(wnodes):
        nm = o.name; piv = o.matrix_world.translation.copy()
        wref = o.data.copy(); wref.transform(o.matrix_world); wrefs[nm] = wref
        h = hull_obj(o, 48 if nm.startswith("wheel_f") else 64, nm); set_origin(h, piv)
        palette_from_ref([h], wref)  # per-face colours (the UV transfer blended palette cells)
    wnodes = [bpy.data.objects[k] for k in ("wheel_fl", "wheel_fr", "wheel_rl", "wheel_rr")]
    body = bpy.data.objects["body"]
    blo, bhi = obj_bounds(body)
    me = body.data; isl = islands(me); k = isl.max() + 1
    cen = np.empty(len(me.polygons) * 3); me.polygons.foreach_get("center", cen); cen = cen.reshape(-1, 3)
    ilo = np.full((k, 3), 1e9); ihi = np.full((k, 3), -1e9); np.minimum.at(ilo, isl, cen); np.maximum.at(ihi, isl, cen)
    inner_lo = np.array([blo.x + 0.25, blo.y + 0.4, 0.95]); inner_hi = np.array([bhi.x - 0.25, bhi.y - 0.4, bhi.z - 0.3])
    inside = np.all((ilo > inner_lo) & (ihi < inner_hi), axis=1)
    print("BUS1 interior islands dropped", int(inside.sum()), "of", k)
    _delete_faces(body, inside[isl])
    ref = body.data.copy()
    wt = c.tri_count(wnodes)
    bpy.data.objects.remove(body, do_unlink=True)
    for f in (0.32, 0.26, 0.21, 0.17):  # the band cuts multiply the faces about threefold
        nb = bpy.data.objects.new("body", ref.copy()); bpy.context.scene.collection.objects.link(nb)
        hull_lod(int((b["lod1"] - wt) * f), name="body", cell=1.2, max_parts=220, min_tris=6, objs=[nb])
        palette_bands([bpy.data.objects["body"]], ref)
        if c.tri_count() <= b["lod1"]:
            break
        bpy.data.objects.remove(bpy.data.objects["body"], do_unlink=True)
    lods.append(export_lod(lod_path(base, 1), tex_dir / "l1", 256))
    # LOD2: the same shell on a 3 m grid, wheels as boxes, all in one mesh (one draw call)
    for o in list(c.meshes()):
        if o.name == "body":
            bpy.data.objects.remove(o, do_unlink=True)
    hulls = []
    for w in ("wheel_fl", "wheel_fr", "wheel_rl", "wheel_rr"):
        o = bpy.data.objects[w]; wlo, whi = obj_bounds(o)
        bpy.data.objects.remove(o, do_unlink=True)
        hulls.append(box_obj(wlo, whi, pal, w + "_box"))
    for f in (0.22, 0.17, 0.13, 0.1):
        rb = bpy.data.objects.new("body", ref.copy()); bpy.context.scene.collection.objects.link(rb)
        hull_lod(int((b["lod2"] - c.tri_count(hulls)) * f), name="body", cell=3.0, max_parts=40, min_tris=6, objs=[rb])
        palette_bands([bpy.data.objects["body"]], ref)
        if c.tri_count() <= b["lod2"]:
            break
        bpy.data.objects.remove(bpy.data.objects["body"], do_unlink=True)
    for h, w in zip(hulls, ("wheel_fl", "wheel_fr", "wheel_rl", "wheel_rr")):
        palette_from_ref([h], wrefs[w])
    join_named([bpy.data.objects["body"]] + hulls, "body")
    lods.append(export_lod(lod_path(base, 2), tex_dir / "l2", 256))
    return {"name": name, "pick": pick, "kind": kind, "lods": lods, "collision": collision,
            "extra": {"size_m_final": {}, "frame_note": "front -Z, origin on the ground centred between the axles", "wheels": wheels,
                      "steering": steer, "mass_kg": {"empty": 11500}, "physics": phys,
                      "seats": [{"node": "seat_driver", "hip": glb_frame(seat), "role": "driver", "note": "estimated from the steering wheel"}],
                      "anchors": [{"node": "marker_front", "what": "leading face"}] + [{"node": k, "pos": glb_frame(v_), "what": "lamp position (estimated; lamps are painted flat colours, not separate parts)"} for k, v_ in lamps.items()],
                      "nodes": ["body", "steering", "wheel_fl", "wheel_fr", "wheel_rl", "wheel_rr", "marker_front", "seat_driver"] + list(lamps),
                      "missing": "no door leaves, passenger seats, grips, destination boards or standing_area: the source has no separate doors, and the game's bus_* data model needs them before this bus could be driven",
                      "scale_note": "source is in metres (12.2 m long, body 2.62 m wide); not rescaled",
                      "textures_note": f"all 49 source textures replaced by their mean face colour (they included photographs of dashboards and of other buses, and a technical drawing); the {ncol} flat colours are baked into one palette texture (16 px cells), so the bus draws with one material",
                      "rear_wheels_note": "rebuilt as duals from the front wheel of the same side (the source's rear wheels were damaged)"}}


# ======================================================================= aircraft

def build_pln1(out: Path) -> dict:
    import re
    name, pick, kind = "airliner_narrowbody", "PLN1", "airliner"
    c.reset(); c.import_gltf(pick); single_user(); c.apply_transforms()
    # landing gear (source units, nose at -X): nose gear near x -50, main gear x 5..15, all below the
    # belly. The tyres, rims and hubs use their own materials (Material.034-.049, not .042, the lamp),
    # so they become wheel nodes, children of their gear leg (docs/vehicles.md). Main legs are named
    # by side after orienting (check round 2: the first build had left and right swapped).
    wheel_rx = re.compile(r"^Material\.0(3[4-9]|4[013-9])")
    groups = {"gear_nose": [], "gear_main_a": [], "gear_main_b": [], "wheel_nose": [], "wheel_main_a": [], "wheel_main_b": []}

    def gear(p):
        if p[2] < 9.5 and -53 < p[0] < -47 and abs(p[1]) < 3:
            return "nose"
        if p[2] < 14.5 and 4 < p[0] < 16 and 12 < abs(p[1]) < 24:
            return "main_a" if p[1] > 0 else "main_b"
        return None
    for o in list(c.meshes()):
        lo, hi = obj_bounds(o)
        if lo.z < 14.5 and (hi.x < -45 or (lo.x > 3 and hi.x < 17)):
            is_wheel = all(m and wheel_rx.match(m.name) for m in o.data.materials)
            for g, lst in split_by(o, gear).items():
                groups[("wheel_" if is_wheel else "gear_") + g] += lst
    gnodes = {g: join_named(l, g) for g, l in groups.items()}
    body = join_named([o for o in c.meshes() if o not in gnodes.values()], "body")
    print("materials after merge", merge_flat_materials(0.12))
    c.weld()
    c.orient("-x", kind="vehicle")
    c.scale_to(37.57, "length")  # A320-200 overall length
    c.ground(); c.apply_transforms()
    mg = [o for g, o in gnodes.items() if g.startswith(("gear_main", "wheel_main")) and o]
    lo_, hi_ = c.bounds(mg)
    lo, hi = c.bounds()
    shift_all(dy=-(lo_.y + hi_.y) / 2, dx=-(lo.x + hi.x) / 2)  # origin on the ground under the main gear axle
    for tag in ("a", "b"):  # +X is the right wing (front -Z, TD-2)
        side = "r" if (obj_bounds(gnodes["gear_main_" + tag])[0].x + obj_bounds(gnodes["gear_main_" + tag])[1].x) > 0 else "l"
        for kind_ in ("gear_main_", "wheel_main_"):
            o = gnodes.pop(kind_ + tag); o.name = o.data.name = kind_ + side; gnodes[kind_ + side] = o
    b = BUDGETS[kind]
    for g in list(gnodes):
        o = gnodes[g]
        if not o:
            continue
        if g.startswith("wheel"):
            gnodes[g] = hull_lod(160 if g == "wheel_nose" else 240, name=g, max_parts=2, min_tris=8, objs=[o])
            gnodes[g].data.name = g
        else:
            area_decimate(350 if g == "gear_nose" else 520, [o], protect=(g,))
    gt = c.tri_count([o for o in gnodes.values() if o])
    area_decimate(b["lod0"] - gt - 450, [bpy.data.objects["body"]], protect=("body",))
    size = c.size_m()
    lo, hi = c.bounds()
    collision = [
        {"shape": "capsule", "axis": "z", "centre": [0.0, round(4.15 * 1.0, 3), round(-(lo.y + hi.y) / 2, 3)], "radius": 2.0, "height": round(hi.y - lo.y, 3), "note": "fuselage"},
        {"shape": "box", "centre": [0.0, 3.4, 0.6], "size": [round(hi.x - lo.x, 3), 0.8, 6.0], "note": "wings, approximate"},
        {"shape": "auto_box", "note": "overall bounds"}]
    gear_boxes = {}
    for g in ("nose", "main_l", "main_r"):
        wlo_, whi_ = c.bounds([gnodes["wheel_" + g]]); glo_, ghi_ = c.bounds([gnodes["gear_" + g]])
        gear_boxes[g] = (wlo_, Vector((whi_.x, whi_.y, ghi_.z)))  # wheel footprint up to the leg top (the leg node includes wide doors)
    pivots, wheels = [], []
    for g in ("nose", "main_l", "main_r"):
        leg, wh = gnodes["gear_" + g], gnodes["wheel_" + g]
        glo, ghi = obj_bounds(leg)
        p = Vector(((glo.x + ghi.x) / 2, (glo.y + ghi.y) / 2, ghi.z))
        set_origin(leg, p)
        pivots.append({"node": leg.name, "pivot": glb_frame(p), "axis": [0, 0, 1] if g.startswith("main") else [1, 0, 0], "range_deg": [0, 90], "note": "retract pivot at the top of the leg (estimated)"})
        wlo, whi = obj_bounds(wh); wc = (wlo + whi) / 2
        set_origin(wh, wc); parent_keep(wh, leg)
        wheels.append({"node": wh.name, "parent": leg.name, "centre": glb_frame(wc), "radius": round((whi.z - wlo.z) / 2, 3), "axis": [1, 0, 0],
                       "steers": g == "nose", "note": "both tyres of the leg in one node (convex hulls of the tyres); spins about X"})
    tex_dir = out / "_tex" / name; base = out / name
    lods = [export_lod(lod_path(base, 0), tex_dir / "l0", b["texture_px"])]
    keep = []  # a copy of LOD0 for LOD2 (LOD2 built from LOD1 chunks lost the nose, tail and gear)
    for o in c.meshes():
        d = o.copy(); d.data = o.data.copy(); d.parent = None; d.data.transform(o.matrix_world); d.matrix_world = Matrix.Identity(4)
        d.name = "keep_" + o.name; keep.append(d)
    hull_lod(b["lod1"], cell=2.5, max_parts=400, min_tris=8); lods.append(export_lod(lod_path(base, 1), tex_dir / "l1", 256))
    for o in list(c.meshes()):
        bpy.data.objects.remove(o, do_unlink=True)
    for d in keep:
        if not d.name.startswith(("keep_gear", "keep_wheel")):
            bpy.context.scene.collection.objects.link(d)
    bodym = next(d for d in keep if d.name == "keep_body")
    mat = bodym.data.materials[0] if bodym.data.materials else None
    boxes = [box_obj(lo_, hi_, mat, "gearbox_" + g) for g, (lo_, hi_) in gear_boxes.items()]
    for bx in boxes:
        bpy.context.scene.collection.objects.unlink(bx)
    hull_lod(b["lod2"] - 12 * len(boxes) - 40, cell=4.0, max_parts=90, min_tris=6)
    for bx in boxes:
        bpy.context.scene.collection.objects.link(bx)
    join_named(c.meshes(), "body")
    lods.append(export_lod(lod_path(base, 2), tex_dir / "l2", 128))
    return {"name": name, "pick": pick, "kind": kind, "lods": lods, "collision": collision,
            "extra": {"size_m_final": size, "frame_note": "front -Z, +X right, origin on the ground under the main gear axle", "pivots": pivots, "wheels": wheels,
                      "nodes": ["body"] + [g for g, o in gnodes.items() if o],
                      "mass_kg": {"empty": 42000, "max_takeoff": 73500},
                      "flight": {"rotate_ms": 72, "approach_ms": 70, "cruise_ms": 230, "stall_clean_ms": 62,
                                 "notes": "proposed starting values (estimated), the same as the game's aircraft/airliner (same class and size)"},
                      "scale_note": "scaled to the A320-200 length 37.57 m",
                      "livery_note": "the source is plain white with no textures: no airline livery or maker lettering to remove; no cheat line added",
                      "control_surfaces": "not separated (they are not separate parts in the source)",
                      "far_lods": "LOD1 and LOD2 are convex chunks of LOD0 (2.5 m and 4 m grids); LOD2 adds one box per gear leg so it stands on the ground"}}


def build_hel1(out: Path) -> dict:
    name, pick, kind = "helicopter_utility", "HEL1", "helicopter"
    c.reset(); c.import_gltf(pick); single_user()
    tex = "Material_baseColor.png"
    paint_all({tex: [
        (0.403, 0.105, 0.447, 0.218, "sample", (0.425, 0.30)),   # registration-style number, roof
        (0.528, 0.105, 0.568, 0.218, "sample", (0.548, 0.30)),
        (0.776, 0.205, 0.812, 0.298, "sample", (0.795, 0.345)),  # POLICE
        (0.833, 0.200, 0.872, 0.298, "sample", (0.852, 0.345)),  # IGPD
        (0.412, 0.725, 0.447, 0.818, "sample", (0.43, 0.70)),
        (0.468, 0.720, 0.507, 0.818, "sample", (0.49, 0.70)),
    ]})
    # civil colours: turn the police navy into a deep maroon-red (white parts stay white)
    img = bpy.data.images[tex]
    w, h = img.size
    px = np.empty(w * h * 4, dtype=np.float32); img.pixels.foreach_get(px); px = px.reshape(-1, 4)
    r, g, bl = px[:, 0], px[:, 1], px[:, 2]
    mx = np.maximum(np.maximum(r, g), bl); mn = np.minimum(np.minimum(r, g), bl)
    sat = np.where(mx > 0, (mx - mn) / np.maximum(mx, 1e-6), 0)
    hue = np.zeros_like(mx)
    m_ = (mx == bl) & (mx > mn)
    hue[m_] = (4.0 + (r[m_] - g[m_]) / (mx[m_] - mn[m_])) / 6.0
    navy = m_ & (hue > 0.60) & (hue < 0.76) & (sat > 0.35)
    nh, ns = 0.985, 0.80
    vv = mx[navy] * 1.15
    rr, gg, bb = np.vectorize(lambda v: colorsys.hsv_to_rgb(nh, ns, min(1.0, v)), otypes=[float, float, float])(vv)
    px[navy, 0], px[navy, 1], px[navy, 2] = rr, gg, bb
    img.pixels.foreach_set(px.ravel()); img.update()
    c.apply_transforms()
    main = next(o for o in c.meshes() if o.name.startswith("Cylinder_"))
    tail = next(o for o in c.meshes() if o.name.startswith("Cylinder.001"))
    main.name = main.data.name = "rotor_main"; tail.name = tail.data.name = "rotor_tail"
    body = join_named([o for o in c.meshes() if o not in (main, tail)], "body")
    c.orient("+y", kind="vehicle")  # nose at +Y (tail rotor at +Y? checked below)
    lo, hi = obj_bounds(tail); blo, bhi = c.bounds()
    if (lo.y + hi.y) / 2 > (blo.y + bhi.y) / 2:  # tail rotor must be at the back (-Y)
        c.make_root().matrix_world = Matrix.Rotation(math.pi, 4, "Z"); bpy.context.view_layer.update()
    c.apply_transforms()
    # S-70-class utility helicopter: fuselage 15.3 m (the source is a stylised, smaller-rotored version)
    flo, fhi = obj_bounds(bpy.data.objects["body"])
    s = 15.3 / (fhi.y - flo.y)
    c.make_root().matrix_world = Matrix.Scale(s, 4); bpy.context.view_layer.update()
    c.ground(); c.apply_transforms()
    mlo, mhi = obj_bounds(main); hub = (mlo + mhi) / 2
    shift_all(dx=-hub.x, dy=-hub.y)
    size = c.size_m()
    b = BUDGETS[kind]
    mlo, mhi = obj_bounds(main); tlo, thi = obj_bounds(tail)
    rotor_r = max(mhi.x - mlo.x, mhi.y - mlo.y) / 2
    flo, fhi = obj_bounds(bpy.data.objects["body"])
    collision = [{"shape": "box", "centre": glb_frame((flo + fhi) / 2), "size": [round(fhi.x - flo.x, 3), round(fhi.z - flo.z, 3), round(fhi.y - flo.y, 3)], "note": "fuselage"},
                 {"shape": "cylinder", "centre": glb_frame(Vector((0, 0, (mlo.z + mhi.z) / 2))), "radius": round(rotor_r, 3), "height": round(mhi.z - mlo.z + 0.2, 3), "note": "main rotor disc"}]
    pm = Vector((0.0, 0.0, (mlo.z + mhi.z) / 2)); pt = (tlo + thi) / 2
    set_origin(main, pm); set_origin(tail, pt)
    pivots = [{"node": "rotor_main", "pivot": glb_frame(pm), "axis": [0, 1, 0], "rpm": 258},
              {"node": "rotor_tail", "pivot": glb_frame(pt), "axis": [1, 0, 0], "rpm": 1190}]
    # landing contacts: the lowest points of the wheels (the source has wheels, not skids), clustered
    bme = bpy.data.objects["body"]
    v = np.empty(len(bme.data.vertices) * 3); bme.data.vertices.foreach_get("co", v); v = v.reshape(-1, 3)
    mwb = np.array(bme.matrix_world); v = v @ mwb[:3, :3].T + mwb[:3, 3]
    low_v = v[v[:, 2] < 0.04]
    contacts = []
    for q in low_v:
        for cl in contacts:
            if np.linalg.norm(cl[0] / cl[1] - q) < 0.8:
                cl[0] += q; cl[1] += 1; break
        else:
            contacts.append([q.copy(), 1])
    landing = [[round(float(x), 3) for x in glb_frame(cl[0] / cl[1])] for cl in contacts]
    for lc in landing:
        lc[1] = 0.0
    tex_dir = out / "_tex" / name; base = out / name
    lods = [export_lod(lod_path(base, 0), tex_dir / "l0", b["texture_px"])]
    # rotors are not decimated at LOD1 (check round 2: the tail rotor lost a blade and the mast top)
    rt = c.tri_count([main, tail])
    area_decimate(min(b["lod1"], lods[-1]["triangles"] // 2) - rt, [bpy.data.objects["body"]], protect=("body",))
    lods.append(export_lod(lod_path(base, 1), tex_dir / "l1", 256))
    area_decimate(120, [main], protect=("rotor_main",))  # the tail rotor stays whole (a hull read as a black disc)
    rt = c.tri_count([main, tail])
    area_decimate(min(b["lod2"], lods[-1]["triangles"] // 2) - rt - 10, [bpy.data.objects["body"]], protect=("body",))
    lods.append(export_lod(lod_path(base, 2), tex_dir / "l2", 128))
    return {"name": name, "pick": pick, "kind": kind, "lods": lods, "collision": collision,
            "extra": {"size_m_final": size, "frame_note": "front -Z, origin on the ground below the rotor mast", "pivots": pivots,
                      "nodes": ["body", "rotor_main", "rotor_tail"],
                      "landing_contacts": landing,
                      "landing_note": "wheel contact points (the source has a wheeled undercarriage, not skids)",
                      "mass_kg": {"empty": 4800, "max_takeoff": 9900},
                      "flight": {"max_speed_ms": 80, "cruise_ms": 70, "service_ceiling_m": 5800, "hover_power_share": 0.7,
                                 "notes": "proposed starting values for the arcade flight model (estimated, S-70-class utility helicopter)"},
                      "far_lods": "rotors kept whole at LOD1; at LOD2 the main rotor is decimated and the tail rotor kept whole",
                      "scale_note": f"scaled x{s:.3f} so the fuselage is 15.3 m (S-70 class); the stylised source has a short main rotor ({2 * rotor_r:.1f} m here, real S-70 16.4 m)",
                      "livery_note": "POLICE, IGPD and the registration-style number painted out; navy recoloured to maroon-red (civil)"}}


# ======================================================================= boat

def build_bot1(out: Path) -> dict:
    name, pick, kind = "boat_fishing", "BOT1", "boat"
    c.reset(); c.import_gltf(pick); single_user()
    paint_all({"UV_Map_Boat_baseColor.png": [  # the painted boat name (three copies on the hull planks)
        (0.088, 0.326, 0.120, 0.446, "sample", (0.150, 0.25)),
        (0.269, 0.493, 0.295, 0.607, "sample", (0.300, 0.55)),
        (0.427, 0.481, 0.458, 0.607, "sample", (0.420, 0.55))]})
    c.apply_transforms()
    gone = c.delete_matching(r"Circle_LP|Bucket|^Handle_LP")  # lifebuoy and bucket: not Chennai, 2 extra materials
    print("deleted", gone)
    drop_maps(("orm",), rough=0.75)
    c.orient("+x", kind="vehicle")  # bow (stem post and ring) at +X; boats face -Z like vehicles (coordinator's frame rule)
    c.ground(); c.apply_transforms()
    oars = [o for o in c.meshes() if o.name.startswith(("Pedal_LP", "Handle_Pedal_LP"))]
    hull_parts = [o for o in c.meshes() if o not in oars]
    hlo, hhi = c.bounds(hull_parts)
    hc = (hlo + hhi) / 2
    collision = [{"shape": "box", "centre": glb_frame(hc), "size": [round(hhi.x - hlo.x, 3), round(hhi.z - hlo.z, 3), round(hhi.y - hlo.y, 3)],
                  "note": "hull only (the oars stick out sideways and are not collided)"}]
    hull_size = {"length": round(hhi.y - hlo.y, 3), "width": round(hhi.x - hlo.x, 3), "height": round(hhi.z - hlo.z, 3)}
    body = join_named(c.meshes(), "body"); c.weld()
    b = BUDGETS[kind]
    area_decimate(b["lod0"], protect=("body",))
    size = c.size_m()
    tex_dir = out / "_tex" / name; base = out / name
    lods = [export_lod(lod_path(base, 0), tex_dir / "l0", b["texture_px"])]
    area_decimate(min(b["lod1"], lods[-1]["triangles"] // 2), protect=("body",)); lods.append(export_lod(lod_path(base, 1), tex_dir / "l1", 256))
    area_decimate(min(b["lod2"], lods[-1]["triangles"] // 2), protect=("body",)); lods.append(export_lod(lod_path(base, 2), tex_dir / "l2", 128))
    return {"name": name, "pick": pick, "kind": kind, "lods": lods, "collision": collision,
            "extra": {"size_m_final": size, "frame_note": "bow towards -Z (boats follow docs/vehicles.md like trains and aircraft), keel on the ground (beached); the waterline is not marked", "nodes": ["body"],
                      "hull_size_m": hull_size, "size_note_oars": "size_m includes the oars, which stick out sideways; hull_size_m is the hull alone",
                      "scale_note": "source is in metres (hull 5.6 m); not rescaled. Chennai FRP fishing boats are usually 7-9 m with an outboard; this is a smaller rowing skiff",
                      "edits": "lifebuoy and bucket deleted; oars and rope kept"}}


BUILDERS = {"LOC1": build_loc1, "PAS1": build_pas1, "RLP1": build_rlp1, "BUS1": build_bus1,
            "PLN1": build_pln1, "HEL1": build_hel1, "BOT1": build_bot1}


def main() -> None:
    args = sys.argv[sys.argv.index("--") + 1:]
    out = Path(args[0]); ids = args[1:] or list(BUILDERS)
    out.mkdir(parents=True, exist_ok=True)
    for pid in ids:
        try:
            r = BUILDERS[pid](out)
            # size, overall collision box and draw calls are read from the written LOD0 GLB (check
            # round 2: scene bounds counted loose vertices, and the hand-kept draw counts were stale)
            m0 = glb_measure(out / r["lods"][0]["file"]) if Path(r["lods"][0]["file"]).is_absolute() is False else glb_measure(Path(r["lods"][0]["file"]))
            lo, hi = m0["lo"], m0["hi"]
            r["extra"]["size_m_final"] = {"length": round(float(hi[2] - lo[2]), 3), "width": round(float(hi[0] - lo[0]), 3), "height": round(float(hi[1] - lo[1]), 3)}
            r["collision"] = [glb_box(m0, cl.get("note")) if cl.get("shape") == "auto_box" else cl for cl in r["collision"]]
            per = []
            for l in r["lods"]:
                mm = glb_measure(Path(l["file"]) if Path(l["file"]).is_absolute() else out / l["file"])
                per.append({"file": Path(l["file"]).name, "min_y": round(float(mm["lo"][1]), 3), "max_y": round(float(mm["hi"][1]), 3),
                            "length": round(float(mm["hi"][2] - mm["lo"][2]), 3), "draw_calls": mm["prims"], "empty_nodes": mm["empty_nodes"]})
            r["extra"]["draw_calls_lod0"] = m0["prims"]
            r["extra"]["lod_check"] = per
            man = manifest(out, r["name"], r["pick"], r["kind"], r["lods"], r["collision"], r["extra"])
            man.pop("size_m_final", None)
            Path(out / f"{r['name']}.json").write_text(json.dumps(man, indent=1, ensure_ascii=False) + "\n", encoding="utf-8", newline="\n")
            print("BUILT", pid, r["name"], [l["triangles"] for l in man["lods"]], [l["bytes"] for l in man["lods"]])
        except Exception:
            traceback.print_exc()
            print("FAILED", pid)


if __name__ == "__main__":
    main()
