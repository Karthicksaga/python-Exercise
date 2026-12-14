"""Batch 4 'green': trees, flowers, plants and shore from the Sketchfab picks (headless rebuild).

    blender -b --factory-startup --python tools/blender/real/green.py -- <out_dir> [PICK ...]

Rebuilds every model of the batch (or only the picks given) from the untouched originals in
D:/chennai-asset-src/<id>/ into <out_dir> (normally assets/real/green), writing <name>.glb,
<name>_lod1.glb, <name>_lod2.glb and <name>.json per model, then rewrites <out_dir>/index.json from
all manifests found there plus the review verdicts in REVIEW below.
SEA1 (104 MB of 8k textures) needs both Blender slots (shared rules); build it alone.

Frames: everything here faces glTF +Z (kind 'prop' in common.orient); all of it is round or flat,
so the 'front' is the side the artist's preview shows. Every LOD stands on y = 0 (snapped after its
reduction), centred. After the build, plain-Python 'finalize' writes size_m (from the exported LOD0),
texture pixel sizes and each LOD's lowest vertex into the manifests and rewrites index.json:
    python -I green.py finalize <out_dir>
Animal check fix: python -I green.py pony_hair assets/animals/real/beach_pony.glb
Alpha-cut leaves (COC1 fronds, BAN1 leaf strokes) keep glTF alphaMode MASK (alpha scissor in
Godot), never BLEND: checked after export (alpha_modes in the manifest).
"""
from __future__ import annotations

import json
import math
import random
import sys
import traceback
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import common as c  # noqa: E402

if c.IN_BLENDER:
    import bmesh
    import bpy
    import numpy as np
    from mathutils import Matrix, Vector

HERE = Path(__file__).resolve().parent
BUDGETS = json.loads((HERE / "budgets.json").read_text(encoding="utf-8"))["kinds"]

# Budgets proposed by this batch (decision fragment). 'hero_tree' is for one-off landmark trees
# (a temple banyan/peepal) placed a few times in the whole city; ordinary near trees use 'tree'.
GREEN_KINDS = {
    "hero_tree": {"lod0": 15000, "lod1": 3000, "lod2": 400, "texture_px": 1024, "lod_distances_m": [40, 150, 800]},
    "tree": dict(BUDGETS["tree"]),
    "plant": dict(BUDGETS["plant"]),
    "garland": {"lod0": 2, "lod1": 2, "lod2": 2, "texture_px": 1024, "lod_distances_m": [10, 35, 90]},
    "street_furniture": dict(BUDGETS["street_furniture"]),
    "coast": dict(BUDGETS["coast"]),
}

# Verdicts after looking at the review sheets (tests/tools/real_shot.gd) and the texture sheets.
# Filled in by hand after review; a model with no entry is listed as 'unreviewed'.
REVIEW: dict[str, dict] = {
    "coconut_palms_twin": {"status": "pass", "reason": "12 m twin palms, tree budget 5,999 / 1,200 / 4; fronds alpha MASK; LOD0 and LOD1 keep 5 materials (5 draws: tiling bark and frond maps cannot share an atlas without a bake); LOD2 is two crossed alpha cards in one atlas (1 draw)"},
    "peepal_tree": {"status": "pass", "reason": "14 m tree at the budgets.json 'tree' budget (5,892 / 1,200 / 4); Tilt Brush vertex colours baked into a bark palette and a tinted leaf atlas (Godot ignored COLOR_0); mound and stray stroke removed; LOD2 two crossed alpha cards with the foliage; canopy thinner than the source, LOD1 sparse"},
    "banana_tree": {"status": "pass", "reason": "4 m, two bunches; source pot and loose banana removed"},
    "hibiscus_clump": {"status": "pass", "reason": "weak but within the plant budget (1,960 triangles, 512 x 256 atlas): 0.58 m upright clump of seven copies of the one scanned sprig (the CC0 scan is a cut sprig, not a shrub); colour checker removed; faceted and repetitive up close"},
    "marigold_garland": {"status": "pass", "reason": "AI-generated (Meshy); plant budget: every LOD is a 2-triangle alpha-cut card baked from the full mesh (512 / 256 / 128 px); decimating to 2k, 6k and 12k triangles broke it into speckles; edge-on it is invisible (meant to hang flat on a door frame)"},
    "tulsi_plant": {"status": "pass", "reason": "AI-generated (Meshy); 0.58 m, no pot"},
    "bougainvillea_wall": {"status": "pass", "reason": "owner decision G2 (28 Nov 2026): rebuilt from crossed alpha cards (MASK, one material) made from the scan's front render with the wall and fallen petals keyed out; 360 / 24 / 4 triangles (5 bent, 3 and 2 cards), 512 / 256 / 128 px; reads as a free-standing 3.4 m flowering bush from every side on the review sheets; one image repeated (mirrored copies), flowers in the upper two thirds over bare stems, no wall comes with it"},
    "parasol_rainbow": {"status": "pass", "reason": "2.3 m, canopy 3.0 m (a little wide for a beach umbrella); 436 triangles, one 256 px palette texture"},
    "parasol_green": {"status": "pass", "reason": "2.3 m, canopy 3.0 m; 436 triangles, one 256 px palette texture"},
    "breakwater_rocks_a": {"status": "pass", "reason": "10 m tile of the scanned rock band; flat sand apron trimmed; high grassy land side towards +Z; surface shell without underside, open cut ends; own 1024 px crop of the 8k maps"},
    "breakwater_rocks_b": {"status": "pass", "reason": "as breakwater_rocks_a"},
    "breakwater_rocks_c": {"status": "pass", "reason": "as breakwater_rocks_a"},
    "breakwater_rocks_d": {"status": "pass", "reason": "as breakwater_rocks_a"},
}


# ----------------------------------------------------------------------------- helpers

def delete_faces_in_box(lo, hi, objs=None) -> int:
    """Delete faces whose centre lies inside the world box lo..hi (Blender frame, after apply_transforms)."""
    lo = Vector(lo); hi = Vector(hi)
    n = 0
    for o in (c.meshes() if objs is None else objs):
        bm = bmesh.new(); bm.from_mesh(o.data)
        mw = o.matrix_world
        dead = []
        for f in bm.faces:
            p = mw @ f.calc_center_median()
            if lo.x <= p.x <= hi.x and lo.y <= p.y <= hi.y and lo.z <= p.z <= hi.z:
                dead.append(f)
        n += len(dead)
        bmesh.ops.delete(bm, geom=dead, context="FACES")
        bm.to_mesh(o.data); bm.free()
    return n


def drop_small_islands(min_faces: int, objs=None) -> int:
    """Delete loose parts with fewer than min_faces faces (scan crumbs, floating petals)."""
    n = 0
    for o in (c.meshes() if objs is None else objs):
        bm = bmesh.new(); bm.from_mesh(o.data)
        bm.faces.ensure_lookup_table()
        seen = set()
        dead = []
        for f in bm.faces:
            if f.index in seen:
                continue
            island = []
            stack = [f]
            seen.add(f.index)
            while stack:
                g = stack.pop(); island.append(g)
                for e in g.edges:
                    for h in e.link_faces:
                        if h.index not in seen:
                            seen.add(h.index); stack.append(h)
            if len(island) < min_faces:
                dead.extend(island)
        n += len(dead)
        bmesh.ops.delete(bm, geom=dead, context="FACES")
        bm.to_mesh(o.data); bm.free()
    return n


def drop_loose_geometry(objs=None) -> int:
    """Delete vertices and edges that belong to no face (the glTF exporter drops them anyway)."""
    n = 0
    for o in (c.meshes() if objs is None else objs):
        bm = bmesh.new(); bm.from_mesh(o.data)
        loose = [v for v in bm.verts if not v.link_faces]
        edges = [e for e in bm.edges if not e.link_faces]
        if loose or edges:
            if edges:
                bmesh.ops.delete(bm, geom=edges, context="EDGES")
            loose = [v for v in bm.verts if v.is_valid and not v.link_faces]
            bmesh.ops.delete(bm, geom=loose, context="VERTS")
            n += len(loose)
            bm.to_mesh(o.data)
        bm.free()
    return n


def world_verts(objs=None) -> "np.ndarray":
    pts = []
    for o in (c.meshes() if objs is None else objs):
        n = len(o.data.vertices)
        co = np.empty(n * 3, dtype=np.float32); o.data.vertices.foreach_get("co", co)
        co = co.reshape(-1, 3).astype(np.float64)
        mw = np.array(o.matrix_world, dtype=np.float64)
        pts.append(co @ mw[:3, :3].T + mw[:3, 3])
    return np.concatenate(pts) if pts else np.zeros((0, 3))


def trunk_cylinders(objs, z_max: float, clusters: int = 1) -> list[dict]:
    """Upright cylinders (glTF frame) around the vertices below z_max, split into `clusters`
    groups along the axis of widest spread (k-means on X/Y): one per trunk."""
    p = world_verts(objs)
    p = p[p[:, 2] <= z_max]
    if len(p) == 0:
        return []
    groups = [p]
    if clusters > 1:
        cent = p[np.random.default_rng(1).choice(len(p), clusters, replace=False), :2]
        for _ in range(20):
            lab = np.argmin(((p[:, None, :2] - cent[None]) ** 2).sum(-1), 1)
            cent = np.array([p[lab == k, :2].mean(0) if (lab == k).any() else cent[k] for k in range(clusters)])
        groups = [p[lab == k] for k in range(clusters) if (lab == k).sum() > 10]
    out = []
    for g in groups:
        lo = g.min(0); hi = g.max(0); ctr = (lo + hi) / 2
        r = float(np.sqrt(((g[:, :2] - ctr[:2]) ** 2).sum(1)).max())
        out.append({"shape": "cylinder", "centre": [round(ctr[0], 3), round((lo[2] + hi[2]) / 2, 3), round(-ctr[1], 3)],
                    "radius": round(r, 3), "height": round(float(hi[2] - lo[2]), 3)})
    return out


def box_of(objs=None, z_min: float | None = None, z_max: float | None = None) -> dict:
    p = world_verts(objs)
    if z_min is not None:
        p = p[p[:, 2] >= z_min]
    if z_max is not None:
        p = p[p[:, 2] <= z_max]
    lo = p.min(0); hi = p.max(0); ctr = (lo + hi) / 2
    return {"shape": "box", "centre": [round(ctr[0], 3), round(ctr[2], 3), round(-ctr[1], 3)],
            "size": [round(hi[0] - lo[0], 3), round(hi[2] - lo[2], 3), round(hi[1] - lo[1], 3)]}


def uv_range(objs=None) -> tuple:
    lo = np.full(2, 1e9); hi = np.full(2, -1e9)
    for o in (c.meshes() if objs is None else objs):
        if not o.data.uv_layers:
            continue
        uv = np.empty(len(o.data.loops) * 2, dtype=np.float32)
        o.data.uv_layers.active.data.foreach_get("uv", uv)
        uv = uv.reshape(-1, 2)
        lo = np.minimum(lo, uv.min(0)); hi = np.maximum(hi, uv.max(0))
    return lo.tolist(), hi.tolist()


def base_image(mat):
    """The image feeding Base Color of a material (directly or through mix/multiply nodes)."""
    bsdf = next((n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
    if bsdf is None:  # unlit (KHR_materials_unlit) scans: the one image in the material
        return next(n.image for n in mat.node_tree.nodes if n.type == "TEX_IMAGE" and n.image)
    stack = [bsdf.inputs["Base Color"]]
    while stack:
        s = stack.pop()
        for l in s.links:
            n = l.from_node
            if n.type == "TEX_IMAGE":
                return n.image
            stack.extend(i for i in n.inputs if i.is_linked)
    return None


def atlas_materials(obj, side_px: int, name: str) -> None:
    """Merge the materials of `obj` (each with one base-colour image, UVs inside 0..1) into the first
    material, with the images side by side in one atlas of side_px x side_px*N. Draw calls: N -> 1."""
    mats = [m for m in obj.data.materials]
    imgs = [base_image(m) for m in mats]
    n = len(mats)
    W, H = side_px * n, side_px
    atlas = np.zeros((H, W, 4), dtype=np.float32)
    for k, img in enumerate(imgs):
        tmp = img.copy(); tmp.scale(side_px, side_px)
        px = np.empty(side_px * side_px * 4, dtype=np.float32); tmp.pixels.foreach_get(px)
        atlas[:, k * side_px:(k + 1) * side_px] = px.reshape(side_px, side_px, 4)
        bpy.data.images.remove(tmp)
    aimg = bpy.data.images.new(name, W, H, alpha=False)
    aimg.pixels.foreach_set(atlas.ravel()); aimg.update()
    me = obj.data
    uv = me.uv_layers.active.data
    for poly in me.polygons:
        k = poly.material_index
        off = math.floor(min(uv[li].uv[0] for li in poly.loop_indices) + 1e-4)  # UDIM-style tiles (u in 1..2)
        for li in poly.loop_indices:
            u, v = uv[li].uv
            uv[li].uv = ((min(max(u - off, 0.0), 1.0) + k) / n, v)
        poly.material_index = 0
    # one new lit material (scans often arrive unlit, which would ignore the game's sun and night)
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = next(nd for nd in nt.nodes if nd.type == "BSDF_PRINCIPLED")
    tex = nt.nodes.new("ShaderNodeTexImage"); tex.image = aimg
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.8
    bsdf.inputs["Metallic"].default_value = 0.0
    me.materials.clear()
    me.materials.append(mat)


def _face_colours(me) -> "np.ndarray":
    """Mean sRGB colour per face from the active colour attribute (point or corner domain)."""
    ca = me.color_attributes.active_color or me.color_attributes[0]
    vals = np.array([d.color_srgb[:3] for d in ca.data], dtype=np.float32)
    out = np.zeros((len(me.polygons), 3), dtype=np.float32)
    for p in me.polygons:
        if ca.domain == "CORNER":
            out[p.index] = vals[list(p.loop_indices)].mean(0)
        else:
            out[p.index] = vals[list(p.vertices)].mean(0)
    return out


def _palette(cols: "np.ndarray", k_max: int) -> tuple:
    """Distinct colours (quantised to 1/50), reduced to at most k_max by k-means. Returns (palette, label per row)."""
    q = np.round(cols * 50) / 50
    pal, lab = np.unique(q, axis=0, return_inverse=True)
    lab = lab.ravel()
    if len(pal) > k_max:
        rng = np.random.default_rng(3)
        cent = pal[rng.choice(len(pal), k_max, replace=False)]
        for _ in range(25):
            lab = np.argmin(((cols[:, None] - cent[None]) ** 2).sum(-1), 1)
            cent = np.array([cols[lab == j].mean(0) if (lab == j).any() else cent[j] for j in range(k_max)])
        pal = cent
    return pal, lab


def _srgb_to_lin(x):
    return np.where(x <= 0.04045, x / 12.92, ((x + 0.055) / 1.055) ** 2.4)


def _lin_to_srgb(x):
    x = np.clip(x, 0, 1)
    return np.where(x <= 0.0031308, x * 12.92, 1.055 * np.power(x, 1 / 2.4) - 0.055)


def bake_vertex_colours(obj, plain_pattern: str, tinted_pattern: str, name: str, k_plain: int = 16, k_tint: int = 8) -> dict:
    """Godot's GLTFDocument does not multiply COLOR_0 into the albedo here (Tilt Brush models are
    coloured only by vertex colour), so bake them into textures:
    - faces whose material matches plain_pattern (no base texture: bark strokes) get a palette
      texture of solid 8 px cells, every corner of a face on its cell's centre;
    - faces whose material matches tinted_pattern (leaf strokes: an alpha leaf texture times the
      vertex colour) get an atlas of the leaf texture tinted once per palette colour, stacked in
      rows, their UVs moved into their row.
    The colour attributes are removed afterwards (no COLOR_0 in the GLB). Two new materials:
    '<name>_bark' (opaque) and '<name>_leaves' (alpha; set to MASK after export)."""
    import re as _re
    me = obj.data
    cols = _face_colours(me)
    mats = list(me.materials)
    plain_idx = [i for i, m in enumerate(mats) if m and _re.search(plain_pattern, m.name)]
    tint_idx = [i for i, m in enumerate(mats) if m and _re.search(tinted_pattern, m.name)]
    uv = me.uv_layers.active.data
    report = {}
    new_mats = []
    # bark palette
    pf = [p.index for p in me.polygons if p.material_index in plain_idx]
    if pf:
        pal, lab = _palette(cols[pf], k_plain)
        cell = 8; n = len(pal); side = int(math.ceil(math.sqrt(n)))
        W = side * cell
        px = np.ones((W, W, 4), dtype=np.float32)
        for j, col in enumerate(pal):
            cx, cy = j % side, j // side
            px[cy * cell:(cy + 1) * cell, cx * cell:(cx + 1) * cell, :3] = col
        img = bpy.data.images.new(f"{name}_bark", W, W, alpha=False)
        img.pixels.foreach_set(px.ravel()); img.update()
        for fi, j in zip(pf, lab):
            cx, cy = j % side, j // side
            u, v = (cx + 0.5) / side, (cy + 0.5) / side
            for li in me.polygons[fi].loop_indices:
                uv[li].uv = (u, v)
        m = bpy.data.materials.new(f"{name}_bark"); m.use_nodes = True
        b = next(nd for nd in m.node_tree.nodes if nd.type == "BSDF_PRINCIPLED")
        t = m.node_tree.nodes.new("ShaderNodeTexImage"); t.image = img; t.interpolation = "Closest"
        m.node_tree.links.new(t.outputs["Color"], b.inputs["Base Color"])
        b.inputs["Roughness"].default_value = 0.9
        new_mats.append(("bark", m, pf))
        report["bark_colours"] = n
    # tinted leaf atlas
    tf = [p.index for p in me.polygons if p.material_index in tint_idx]
    if tf:
        pal, lab = _palette(cols[tf], k_tint)
        src = base_image(mats[tint_idx[0]])
        w, h = src.size
        s = np.empty(w * h * 4, dtype=np.float32); src.pixels.foreach_get(s); s = s.reshape(h, w, 4)
        n = len(pal)
        atlas = np.zeros((h * n, w, 4), dtype=np.float32)
        lin = _srgb_to_lin(s[..., :3])
        for j, col in enumerate(pal):
            atlas[j * h:(j + 1) * h, :, :3] = _lin_to_srgb(lin * _srgb_to_lin(col)[None, None, :])
            atlas[j * h:(j + 1) * h, :, 3] = s[..., 3]
        img = bpy.data.images.new(f"{name}_leaves", w, h * n, alpha=True)
        img.pixels.foreach_set(atlas.ravel()); img.update()
        for fi, j in zip(tf, lab):
            for li in me.polygons[fi].loop_indices:
                u, v = uv[li].uv
                v = min(max(v - math.floor(v) if v != 1.0 else 1.0, 0.0), 1.0)
                uv[li].uv = (u, (v + j) / n)
        m = bpy.data.materials.new(f"{name}_leaves"); m.use_nodes = True; m.use_backface_culling = False
        b = next(nd for nd in m.node_tree.nodes if nd.type == "BSDF_PRINCIPLED")
        t = m.node_tree.nodes.new("ShaderNodeTexImage"); t.image = img
        m.node_tree.links.new(t.outputs["Color"], b.inputs["Base Color"])
        m.node_tree.links.new(t.outputs["Alpha"], b.inputs["Alpha"])
        b.inputs["Roughness"].default_value = 0.85
        new_mats.append(("leaves", m, tf))
        report["leaf_colours"] = n
    # swap materials
    me.materials.clear()
    for k, (_, m, faces) in enumerate(new_mats):
        me.materials.append(m)
        for fi in faces:
            me.polygons[fi].material_index = k
    while me.color_attributes:
        me.color_attributes.remove(me.color_attributes[0])
    return report


def pre_decimate(objs, target: int) -> None:
    reduce(target, objs)


def _islands(bm) -> list[list]:
    bm.faces.ensure_lookup_table()
    seen = set(); out = []
    for f in bm.faces:
        if f.index in seen:
            continue
        isl = []; stack = [f]; seen.add(f.index)
        while stack:
            g = stack.pop(); isl.append(g)
            for e in g.edges:
                for h in e.link_faces:
                    if h.index not in seen:
                        seen.add(h.index); stack.append(h)
        out.append(isl)
    return out


def reduce(target: int, objs=None) -> int:
    """Collapse-decimate to the target; when the collapse stalls (many small loose leaves or cards
    that cannot shrink further), delete the smallest loose parts by area until the target is met,
    then collapse again. Far LODs of plants lose their smallest leaves first."""
    objs = c.meshes() if objs is None else objs
    for o in objs:  # edges shared by 3+ faces (AI and scan meshes) stop the collapse: split them
        bm = bmesh.new(); bm.from_mesh(o.data)
        nm = [e for e in bm.edges if not e.is_manifold and not e.is_boundary and not e.is_wire]
        if nm:
            bmesh.ops.split_edges(bm, edges=nm)
            bm.to_mesh(o.data)
        bm.free()
    n = c.decimate(target, objs)
    if n <= target * 1.1:
        return n
    for o in objs:  # still stalled: split at UV seams too (as a glTF round trip would) and retry
        bm = bmesh.new(); bm.from_mesh(o.data)
        uvl = bm.loops.layers.uv.active
        if uvl is not None:
            seams = []
            for e in bm.edges:
                if len(e.link_loops) != 2:
                    continue
                l1, l2 = e.link_loops
                # the loops run in opposite directions on the two faces: compare matching corners
                a1, b1 = l1[uvl].uv, l1.link_loop_next[uvl].uv
                a2, b2 = l2.link_loop_next[uvl].uv, l2[uvl].uv
                if (a1 - a2).length > 1e-5 or (b1 - b2).length > 1e-5:
                    seams.append(e)
            if seams:
                bmesh.ops.split_edges(bm, edges=seams)
                bm.to_mesh(o.data)
        bm.free()
    n = c.decimate(target, objs)
    if n <= target * 1.1:
        return n
    for o in objs:
        share = c.tri_count([o]) / max(n, 1)
        goal = max(2, int(target * share))
        bm = bmesh.new(); bm.from_mesh(o.data)
        isl = _islands(bm)
        isl.sort(key=lambda fs: sum(f.calc_area() for f in fs))
        tris = sum(len(f.verts) - 2 for f in bm.faces)
        dead = []
        for fs in isl[:-1]:  # never the biggest part
            if tris <= goal:
                break
            dead.extend(fs); tris -= sum(len(f.verts) - 2 for f in fs)
        bmesh.ops.delete(bm, geom=dead, context="FACES")
        bm.to_mesh(o.data); bm.free()
    return c.decimate(target, objs)


def strip_maps(orm: bool = True, normals: bool = False, roughness: float = 0.9) -> None:
    """Drop metallic/roughness maps (plants are not metal: constant roughness) and, for far LODs,
    normal maps. Fewer textures in each GLB, smaller files."""
    for m in bpy.data.materials:
        if not m.node_tree:
            continue
        nt = m.node_tree
        bsdf = next((n for n in nt.nodes if n.type == "BSDF_PRINCIPLED"), None)
        if bsdf is None:
            continue
        if orm:
            for sock in ("Roughness", "Metallic"):
                for l in list(bsdf.inputs[sock].links):
                    nt.links.remove(l)
            bsdf.inputs["Roughness"].default_value = roughness
            bsdf.inputs["Metallic"].default_value = 0.0
            for n in list(nt.nodes):  # occlusion rides in a separate glTF settings group
                if n.type == "GROUP" and n.node_tree and "glTF" in n.node_tree.name:
                    for i in n.inputs:
                        for l in list(i.links):
                            nt.links.remove(l)
        if normals:
            for l in list(bsdf.inputs["Normal"].links):
                nt.links.remove(l)


def bake_cards(tmp: Path, views: list[str], px: int = 1024) -> list[dict]:
    """Render the current model's albedo (Workbench, flat light, texture colour, Standard view
    transform, transparent film) orthographically from the front (-Y) and optionally the side (+X)
    into RGBA PNGs: the textures of alpha-cut card LODs. Returns one dict per view."""
    tmp = Path(tmp); tmp.mkdir(parents=True, exist_ok=True)
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.display.shading.light = "FLAT"; sc.display.shading.color_type = "TEXTURE"
    sc.view_settings.view_transform = "Standard"
    sc.render.film_transparent = True
    sc.render.image_settings.file_format = "PNG"; sc.render.image_settings.color_mode = "RGBA"
    lo, hi = c.bounds(); ctr = (lo + hi) / 2
    cards = []
    for v in views:
        w = (hi.x - lo.x) if v == "front" else (hi.y - lo.y)
        h = hi.z - lo.z
        cam_d = bpy.data.cameras.new("card_cam"); cam_d.type = "ORTHO"; cam_d.ortho_scale = max(w, h)
        cam = bpy.data.objects.new("card_cam", cam_d); sc.collection.objects.link(cam); sc.camera = cam
        d = max(hi - lo) * 4
        if v == "front":
            cam.location = (ctr.x, lo.y - d, ctr.z); cam.rotation_euler = (math.pi / 2, 0, 0)
        else:
            cam.location = (hi.x + d, ctr.y, ctr.z); cam.rotation_euler = (math.pi / 2, 0, math.pi / 2)
        cam_d.clip_end = d * 3
        sc.render.resolution_x = max(8, int(px * w / max(w, h))); sc.render.resolution_y = max(8, int(px * h / max(w, h)))
        path = tmp / f"card_{v}.png"
        sc.render.filepath = str(path)
        bpy.ops.render.render(write_still=True)
        bpy.data.objects.remove(cam, do_unlink=True)
        cards.append({"view": v, "png": path, "w": w, "h": h, "ctr": Vector(ctr), "lo": Vector(lo)})
    return cards


def _card_atlas(cards: list[dict]) -> tuple:
    """Put the card PNGs side by side (bottom-aligned) into one RGBA image, so crossed cards are
    one material and one draw call. Returns (image, [(u0, u1, v1) per card])."""
    imgs = [bpy.data.images.load(str(cd["png"]), check_existing=False) for cd in cards]
    W = sum(i.size[0] for i in imgs); H = max(i.size[1] for i in imgs)
    atlas = np.zeros((H, W, 4), dtype=np.float32)
    boxes = []; x = 0
    for im in imgs:
        w, h = im.size
        px = np.empty(w * h * 4, dtype=np.float32); im.pixels.foreach_get(px)
        atlas[:h, x:x + w] = px.reshape(h, w, 4)  # Blender rows run bottom-up: bottom-aligned
        boxes.append((x / W, (x + w) / W, h / H)); x += w
        bpy.data.images.remove(im)
    img = bpy.data.images.new("card_atlas", W, H, alpha=True)
    img.pixels.foreach_set(atlas.ravel()); img.update()
    return img, boxes


def replace_with_cards(cards: list[dict]) -> None:
    """Delete every mesh and put upright double-sided alpha cards in their place (the front card in
    the XZ plane through the centre, the side card crossing it in the YZ plane). Two crossed cards
    share one atlas material (one draw call)."""
    for o in c.meshes():
        bpy.data.objects.remove(o, do_unlink=True)
    if len(cards) > 1:
        img, boxes = _card_atlas(cards)
        mat = bpy.data.materials.new("card_atlas")
        mat.use_nodes = True
        mat.use_backface_culling = False
        nt = mat.node_tree
        bsdf = next(nd for nd in nt.nodes if nd.type == "BSDF_PRINCIPLED")
        tex = nt.nodes.new("ShaderNodeTexImage"); tex.image = img
        nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
        nt.links.new(tex.outputs["Alpha"], bsdf.inputs["Alpha"])
        bsdf.inputs["Roughness"].default_value = 0.9
        for cd, (u0, u1, v1) in zip(cards, boxes):
            hw, z0, z1 = cd["w"] / 2, cd["lo"].z, cd["lo"].z + cd["h"]
            cx, cy = cd["ctr"].x, cd["ctr"].y
            if cd["view"] == "front":
                verts = [(cx - hw, cy, z0), (cx + hw, cy, z0), (cx + hw, cy, z1), (cx - hw, cy, z1)]
            else:
                verts = [(cx, cy - hw, z0), (cx, cy + hw, z0), (cx, cy + hw, z1), (cx, cy - hw, z1)]
            me = bpy.data.meshes.new(f"card_{cd['view']}")
            me.from_pydata(verts, [], [(0, 1, 2, 3)])
            uvl = me.uv_layers.new(name="UVMap")
            for li, uv in enumerate([(u0, 0), (u1, 0), (u1, v1), (u0, v1)]):
                uvl.data[li].uv = uv
            me.materials.append(mat)
            ob = bpy.data.objects.new(f"card_{cd['view']}", me)
            bpy.context.scene.collection.objects.link(ob)
        c.join(name="Cards")
        return
    for cd in cards:
        img = bpy.data.images.load(str(cd["png"]), check_existing=False)
        mat = bpy.data.materials.new(f"card_{cd['view']}")
        mat.use_nodes = True
        mat.use_backface_culling = False
        nt = mat.node_tree
        bsdf = next(nd for nd in nt.nodes if nd.type == "BSDF_PRINCIPLED")
        tex = nt.nodes.new("ShaderNodeTexImage"); tex.image = img
        nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
        nt.links.new(tex.outputs["Alpha"], bsdf.inputs["Alpha"])
        bsdf.inputs["Roughness"].default_value = 0.9
        hw, z0, z1 = cd["w"] / 2, cd["lo"].z, cd["lo"].z + cd["h"]
        cx, cy = cd["ctr"].x, cd["ctr"].y
        if cd["view"] == "front":
            verts = [(cx - hw, cy, z0), (cx + hw, cy, z0), (cx + hw, cy, z1), (cx - hw, cy, z1)]
        else:  # seen from +X: screen right is +Y
            verts = [(cx, cy - hw, z0), (cx, cy + hw, z0), (cx, cy + hw, z1), (cx, cy - hw, z1)]
        me = bpy.data.meshes.new(f"card_{cd['view']}")
        me.from_pydata(verts, [], [(0, 1, 2, 3)])
        uvl = me.uv_layers.new(name="UVMap")
        for li, uv in enumerate([(0, 0), (1, 0), (1, 1), (0, 1)]):
            uvl.data[li].uv = uv
        me.materials.append(mat)
        ob = bpy.data.objects.new(f"card_{cd['view']}", me)
        bpy.context.scene.collection.objects.link(ob)


def set_alpha_mask(glb: Path, pattern: str = r"^card_", cutoff: float = 0.5) -> None:
    """Force alphaMode MASK (alpha scissor in Godot) on matching materials of a written GLB."""
    import re as _re
    import struct as _st
    raw = Path(glb).read_bytes()
    jlen = _st.unpack("<I", raw[12:16])[0]
    doc = json.loads(raw[20:20 + jlen])
    rest = raw[20 + jlen:]
    hit = False
    for m in doc.get("materials", []):
        if _re.search(pattern, m.get("name", "")):
            m["alphaMode"] = "MASK"; m["alphaCutoff"] = cutoff; m["doubleSided"] = True
            hit = True
    if not hit:
        return
    jb = json.dumps(doc, separators=(",", ":")).encode("utf-8")
    jb += b" " * ((4 - len(jb) % 4) % 4)
    out = _st.pack("<4sII", b"glTF", 2, 12 + 8 + len(jb) + len(rest)) + _st.pack("<II", len(jb), 0x4E4F534A) + jb + rest
    Path(glb).write_bytes(out)


def lod_chain(out_base: Path, targets: list[int], tex_tmp: Path, tex_px: list[int], normals_lod0_only: bool = True,
              overrides: dict | None = None, cards: list[dict] | None = None, card_from: int = 99,
              cross_last: bool = False) -> list[dict]:
    """common.lod_chain with reduce() (handles stalled collapses), normal maps only on LOD0 and,
    from LOD `card_from` on, alpha-cut cards baked from LOD0 instead of a decimated mesh (the last
    LOD keeps only the front card unless cross_last). Every LOD is snapped to y = 0 after its
    reduction (decimation moves the lowest vertex) and its size is measured as exported."""
    lods = []
    last = len(targets) - 1
    for i, target in enumerate(targets):
        if i > 0:
            target = min(target, lods[-1]["triangles"] // 2)
            if normals_lod0_only:
                strip_maps(orm=False, normals=True)
        if cards and i >= card_from:
            use = cards if (cross_last or (i == card_from and i < last)) else cards[:1]
            if i == card_from or len(use) != len(cards):
                replace_with_cards(use)
            target = 2 * len(use)
        if not (cards and i >= card_from):
            reduce(target)
        drop_loose_geometry()  # decimation leaves loose vertices: not exported, but they skew bounds
        c.ground(centre=False); c.apply_transforms()  # lowest vertex back on y = 0
        size = c.size_m()
        ov = {rx: max(32, px >> i) for rx, px in (overrides or {}).items()}
        c.cap_textures(Path(tex_tmp) / f"lod{i}", base_px=tex_px[i], data_px=min(512, tex_px[i]), overrides=ov)
        name = out_base.with_suffix(".glb") if i == 0 else out_base.with_name(f"{out_base.stem}_lod{i}.glb")
        c.export_glb(name)
        set_alpha_mask(name, r"^card_|_leaves$")
        info = c.glb_info(name)
        info["lod"] = i; info["target"] = target; info["size_m"] = size
        lods.append(info)
        print(f"LOD{i} {name.name}: {info['triangles']} tris (target {target}), {info['bytes'] // 1024} KB")
    return lods


def alpha_modes(glb: Path) -> dict:
    doc, _ = c.read_glb(glb)
    return {m.get("name", ""): m.get("alphaMode", "OPAQUE") for m in doc.get("materials", [])}


def finish(out: Path, name: str, pick: str, kind: str, collision: list, tex_px: list[int] | None = None,
           targets: list[int] | None = None, extra: dict | None = None, overrides: dict | None = None,
           strip_orm: bool = True, card_views: list[str] | None = None, card_from: int = 99,
           cross_last: bool = False) -> dict:
    """Weld, export the LOD chain and write the manifest (size_m as LOD0 was exported)."""
    b = GREEN_KINDS[kind]
    if targets is None:
        targets = [b["lod0"], b["lod1"], b["lod2"] or b["lod1"] // 4]
    if tex_px is None:
        tp = b["texture_px"]
        tex_px = [tp, max(128, tp // 2), max(64, tp // 4)]
    tmp = c.TMP_ROOT / "green" / "_tex" / name
    if strip_orm:
        strip_maps(orm=True)
    cards = bake_cards(tmp / "cards", card_views, px=1024) if card_views else None
    lods = lod_chain(out / name, targets, tmp, tex_px, overrides=overrides, cards=cards, card_from=card_from,
                     cross_last=cross_last)
    size = lods[0]["size_m"]
    ex = {"lod_distances_m": b["lod_distances_m"], "budget": {k: b[k] for k in ("lod0", "lod1", "lod2", "texture_px")},
          "alpha_modes": alpha_modes(out / f"{name}.glb")}
    if extra:
        ex.update(extra)
    man = c.write_manifest(out / f"{name}.json", name, pick, kind, size, lods, collision, extra=ex)
    if pick == "BAN1":  # the artist asked for the project to be credited too (licence_check.md)
        man["credit"]["artist_credit"] = "Lorna Inman (Girmit project, Nutkhut)"
        man["credit_line"] = man["credit_line"].replace("by Lorna Inman", "by Lorna Inman (Girmit project, Nutkhut)")
        (out / f"{name}.json").write_text(json.dumps(man, indent=1, ensure_ascii=False) + "\n", encoding="utf-8", newline="\n")
    print("BUILT", name, json.dumps({"size": size, "lods": [(l["file"], l["triangles"], l["bytes"]) for l in man["lods"]],
                                     "alpha": ex["alpha_modes"]}))
    return man


# ----------------------------------------------------------------------------- models

def build_COC1(out: Path) -> list[str]:
    """Twin coconut palms, 12 m. Fronds keep alpha MASK (cutoff from the source, 0.26)."""
    c.reset(); c.import_gltf("COC1"); c.apply_transforms()
    c.scale_to(12.0, "height"); c.ground(); c.apply_transforms()
    trunks = [o for o in c.meshes() if o.name.startswith("Tree_0")]
    col = trunk_cylinders(trunks, z_max=6.0, clusters=2)
    c.join(name="CoconutPalms"); c.weld()
    # fronds keep 1024 px (their alpha cut is the silhouette); trunk, crown shaft and nuts 512 px.
    # LOD2 (120-600 m) is two crossed alpha cards baked from LOD0 in one atlas: 1 material, not 5.
    finish(out, "coconut_palms_twin", "COC1", "tree", col, tex_px=[1024, 512, 256],
           overrides={r"Tree_[0134]Mat_baseColor": 512, r"_normal": 256},
           card_views=["front", "side"], card_from=2, cross_last=True)
    return ["coconut_palms_twin"]


def build_BAN1(out: Path) -> list[str]:
    """Peepal/banyan with aerial roots (Tilt Brush strokes, vertex colours). The mound, its grass
    strokes and a stray 2-triangle stroke far below are dropped; the tree is set to 14 m."""
    c.reset(); c.import_gltf("BAN1")
    c.delete_matching(r"MatteHull|DoubleTaperedMarker|CoarseBristles", by="material")
    c.apply_transforms()
    c.scale_to(14.0, "height"); c.ground(); c.apply_transforms()
    wood = [o for o in c.meshes() if o.data.materials and "Icing" in o.data.materials[0].name]
    leaves = [o for o in c.meshes() if o not in wood]
    lo, hi = c.bounds()
    col = trunk_cylinders(wood, z_max=lo.z + 4.0)
    # the 'tree' budget of budgets.json (6,000 / 1,200 / 150): wood and leaf strokes reduced
    # separately so the leaves keep their share; LOD2 is two crossed alpha cards of LOD0 (foliage kept)
    pre_decimate(wood, BAN1_CONF["wood"])
    pre_decimate(leaves, BAN1_CONF["leaves"])
    tree = c.join(name="PeepalTree"); c.weld(rel=5e-5)
    print("vertex colours baked", bake_vertex_colours(tree, r"Icing", r"CelVinyl", "peepal"))
    finish(out, "peepal_tree", "BAN1", "tree", col, tex_px=[512, 512, 256],
           card_views=["front", "side"], card_from=2, cross_last=True,
           extra={"note": "Tilt Brush strokes coloured by vertex colour; baked into a bark palette and a tinted leaf atlas because Godot ignores COLOR_0 here; LOD2 crossed cards"})
    return ["peepal_tree"]


def build_FRT1(out: Path) -> list[str]:
    """Banana plant with two bunches, 4 m, planted in the ground: the source's pot and the loose
    banana on the floor are dropped (a Chennai banana grows in the yard)."""
    c.reset(); c.import_gltf("FRT1")
    c.delete_matching(r"^Pot_|^Banana_Banana")
    c.apply_transforms()
    c.scale_to(4.0, "height"); c.ground(); c.apply_transforms()
    col = trunk_cylinders(None, z_max=1.2)
    c.join(name="BananaTree"); c.weld()
    finish(out, "banana_tree", "FRT1", "tree", col, tex_px=[1024, 512, 256])
    return ["banana_tree"]


def build_FLW1(out: Path) -> list[str]:
    """Red hibiscus: the CC0 scan is one cut sprig (flower, bud, five leaves) plus a colour checker
    card. The checker is dropped, the sprig is reduced to ~300 triangles and set seven times
    (two tiers, turned and tilted) into a 0.6 m clump: a small shrub of one scanned sprig."""
    c.reset(); c.import_gltf("FLW1")
    c.delete_matching(r"^Object_4$")
    c.apply_transforms()
    c.join(name="Sprig")
    sprig = c.meshes()[0]
    print("UV range", uv_range([sprig]))
    atlas_materials(sprig, 1024, "hibiscus_atlas")
    c.weld()
    c.scale_to(0.45, "height"); c.ground(); c.apply_transforms()
    reduce(FLW1_CONF["sprig_tris"], [sprig])
    # stem foot to the origin: the lowest vertices
    p = world_verts([sprig]); foot = p[p[:, 2] < p[:, 2].min() + 0.01].mean(0)
    sprig.data.transform(Matrix.Translation(Vector((-foot[0], -foot[1], -foot[2]))))
    rng = random.Random(7)
    placed = [(0.0, 0.0, 0.0, 0, 0.0, 1.0)]  # x, y, z, yaw deg, tilt deg, scale
    for k in range(4):
        yaw = k * 90 + rng.uniform(-20, 20)
        placed.append((0.06 * math.cos(math.radians(yaw)), 0.06 * math.sin(math.radians(yaw)), 0.0, yaw,
                       FLW1_CONF["tilt_outer"], rng.uniform(0.85, 1.05)))
    for k in range(2):
        yaw = 45 + k * 180 + rng.uniform(-20, 20)
        placed.append((0.03 * math.cos(math.radians(yaw)), 0.03 * math.sin(math.radians(yaw)), FLW1_CONF["upper_z"], yaw,
                       FLW1_CONF["tilt_upper"], rng.uniform(0.8, 0.95)))
    copies = []
    for x, y, z, yaw, tilt, s in placed:
        o = sprig.copy(); o.data = sprig.data.copy(); bpy.context.scene.collection.objects.link(o)
        m = (Matrix.Translation(Vector((x, y, z))) @ Matrix.Rotation(math.radians(yaw), 4, "Z")
             @ Matrix.Rotation(math.radians(tilt), 4, "X") @ Matrix.Scale(s, 4))
        o.data.transform(m)
        copies.append(o)
    bpy.data.objects.remove(sprig, do_unlink=True)
    c.ground(); c.apply_transforms()
    c.join(name="HibiscusClump")
    col = [c.collision_box()]
    finish(out, "hibiscus_clump", "FLW1", "plant", col, tex_px=[512, 256, 128],
           extra={"note": "seven copies of the one scanned sprig; atlas 512 x 256 holds the scan's two 4k textures side by side"})
    return ["hibiscus_clump"]


def build_FLW5(out: Path) -> list[str]:
    """Marigold door garland (thoranam), AI-generated (Meshy): 1.2 m wide, hung by its top bar; an alpha card.
    Grounded like every model (tassels on y = 0); the game hangs it from the top (size_m.height)."""
    c.reset(); c.import_gltf("FLW5"); c.apply_transforms()
    c.scale_to(1.2, "width"); c.ground(); c.apply_transforms()
    c.join(name="Garland")
    col = [c.collision_box()]
    # The 1.6M-face Meshy mesh breaks into speckles at any phone budget (tried 2,000, 6,000 and
    # 12,000 triangles), so every LOD is an alpha-cut card baked from the full mesh, seen from the front.
    # budgets.json 'plant' (texture 512 px): the card is 2 triangles, its texture 512 / 256 / 128 px
    finish(out, "marigold_garland", "FLW5", "plant", col, tex_px=[512, 256, 128], card_views=["front"], card_from=0,
           extra={"hang_point_m": "top centre", "ai_generated_by": "Meshy (per the artist's listing)"})
    return ["marigold_garland"]


def build_PLT1(out: Path) -> list[str]:
    """Bougainvillea clump from crossed alpha cards (owner decision G2, 28 Nov 2026). The source is
    one-sided street photogrammetry fused with a wall, a pole with a sign and two wheelie bins: as a
    mesh it broke into crumbs at any plant budget. Cut away the pole, fence, bins and pavement as
    before, render the scan's FRONT (albedo, orthographic) into an RGBA card, key out the beige wall
    and the fallen petals at the foot, crop to what is left and stand that card in a clump: a few
    bent, crossed copies (turned, scaled and mirrored), one material, alpha MASK. The far LODs keep
    fewer and flatter cards."""
    c.reset(); c.import_gltf("PLT1"); c.apply_transforms()
    n1 = delete_faces_in_box((-5, -5, -5), (-0.45, 5, 5))
    n2 = delete_faces_in_box((-0.46, -5, -5), (1.20, 0.80, 1.25))
    n2 += delete_faces_in_box((-5, -5, -5), (5, 5, 0.10))  # the scanned pavement with fallen petals
    c.join(name="Bougainvillea")
    n3 = drop_small_islands(40)
    print("cut faces", n1, n2, n3)
    c.weld()
    c.ground(); c.apply_transforms()
    name = "bougainvillea_wall"
    tmp = c.TMP_ROOT / "green" / "_tex" / name
    strip_maps(orm=True)
    card = bake_cards(tmp / "cards", ["front"], px=PLT1_CONF["card_px"])[0]
    img, crop = key_card(card["png"], tmp / "cards" / "card_keyed.png")
    w_m = card["w"] * (crop[1] - crop[0])
    h_m = card["h"] * (crop[3] - crop[2])
    print(f"PLT1 card: crop {crop}, {w_m:.2f} x {h_m:.2f} m")
    b = GREEN_KINDS["plant"]
    lods = []
    size, col = None, None
    for i, layout in enumerate(PLT1_CONF["lods"]):
        for o in c.meshes():
            bpy.data.objects.remove(o, do_unlink=True)
        card_clump(img, w_m, h_m, layout)
        c.ground(centre=False); c.apply_transforms()
        if i == 0:
            size = c.size_m()
            col = [box_of(None, z_max=PLT1_CONF["collision_z_max"])]
        c.cap_textures(tmp / f"lod{i}", base_px=PLT1_CONF["tex_px"][i], data_px=None)
        path = out / (f"{name}.glb" if i == 0 else f"{name}_lod{i}.glb")
        c.export_glb(path)
        set_alpha_mask(path, r"^card_")
        info = c.glb_info(path)
        info["lod"] = i
        info["size_m"] = c.size_m()
        info["cards"] = len(layout)
        lods.append(info)
        print(f"LOD{i} {path.name}: {info['triangles']} tris, {len(layout)} cards, {info['bytes'] // 1024} KB")
    for k in range(len(lods), 3):
        stale = out / f"{name}_lod{k}.glb"
        if stale.exists():
            stale.unlink()
    ex = {"lod_distances_m": b["lod_distances_m"], "budget": {k: b[k] for k in ("lod0", "lod1", "lod2", "texture_px")},
          "alpha_modes": alpha_modes(out / f"{name}.glb"),
          "cards_per_lod": [len(l) for l in PLT1_CONF["lods"]],
          "note": "crossed alpha cards (MASK) made from the scan's front render, wall and fallen petals keyed out; "
                  "owner decision G2, 28 Nov 2026. Stands free: place it against a compound wall or a gate post."}
    man = c.write_manifest(out / f"{name}.json", name, "PLT1", "plant", size, lods, col, extra=ex)
    print("BUILT", name, json.dumps({"size": size, "lods": [(l["file"], l["triangles"], l["bytes"]) for l in man["lods"]]}))
    return [name]


def key_card(src_png: Path, dst_png: Path):
    """Key the front render: drop light beige/tan pixels (the plastered wall: hue 15-55 degrees,
    value over 0.45, low-to-mid saturation) and everything below PLT1_CONF['foot_cut'] of the
    height (fallen petals on the pavement would stand up as a pink strip), then crop to the
    remaining pixels and bleed colour into the transparent ones (no dark fringe in the mipmaps).
    Returns (image, (x0, x1, y0, y1) as fractions, y from the bottom)."""
    im = bpy.data.images.load(str(src_png), check_existing=False)
    w, h = im.size
    px = np.empty(w * h * 4, dtype=np.float32)
    im.pixels.foreach_get(px)
    a = px.reshape(h, w, 4).copy()  # rows bottom-up
    bpy.data.images.remove(im)
    rgb = a[..., :3]
    mx = rgb.max(-1)
    mn = rgb.min(-1)
    sat = np.where(mx > 1e-4, (mx - mn) / np.maximum(mx, 1e-4), 0)
    r, g, bb = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    hue = (np.degrees(np.arctan2(np.sqrt(3) * (g - bb), 2 * r - g - bb)) + 360) % 360
    wall = (hue > 15) & (hue < 55) & (mx > 0.45) & (sat < 0.6)
    wall |= (mx > 0.45) & (sat < 0.25)  # the shaded wall corner reads pale lavender-grey
    rows = np.arange(h)[:, None] * np.ones((1, w))
    foot = rows < PLT1_CONF["foot_cut"] * h
    keep = (a[..., 3] > 0.5) & ~wall & ~foot
    k = keep.astype(np.int32)  # drop lone specks: a pixel needs 3 kept neighbours of 8
    nb = np.zeros_like(k)
    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            if dy or dx:
                nb += np.roll(np.roll(k, dy, 0), dx, 1)
    keep &= nb >= 3
    ys, xs = np.nonzero(keep)
    y0, y1, x0, x1 = ys.min(), ys.max() + 1, xs.min(), xs.max() + 1
    a = a[y0:y1, x0:x1]
    keep = keep[y0:y1, x0:x1]
    a[..., 3] = keep.astype(np.float32)
    col = a[..., :3] * keep[..., None]
    cnt = keep.astype(np.float32)
    for _ in range(12):  # bleed colour outwards into the cut-away pixels
        sc = np.zeros_like(col)
        sn = np.zeros_like(cnt)
        for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            sc += np.roll(np.roll(col, dy, 0), dx, 1)
            sn += np.roll(np.roll(cnt, dy, 0), dx, 1)
        fill = (cnt == 0) & (sn > 0)
        col[fill] = sc[fill] / sn[fill][:, None]
        cnt = np.where(fill, 1.0, cnt)
    a[..., :3] = col
    hh, ww = a.shape[:2]
    img = bpy.data.images.new("card_bougainvillea", ww, hh, alpha=True)
    img.pixels.foreach_set(a.ravel())
    img.update()
    # Square power-of-two texture (safer for phone VRAM compression): the UVs span 0..1, so
    # stretching the crop keeps the mapping; the card's metres come from the crop fractions.
    side = 1 << math.ceil(math.log2(max(ww, hh)))
    img.scale(side, side)
    img.filepath_raw = str(dst_png)
    img.file_format = "PNG"
    img.save()
    img.source = "FILE"
    img.filepath = str(dst_png)
    img.reload()
    print(f"key_card: kept {keep.mean():.0%} of the crop, {ww} x {hh} px, saved {side} x {side}")
    return img, (x0 / w, x1 / w, y0 / h, y1 / h)


def card_clump(img, w_m: float, h_m: float, layout: list) -> None:
    """Upright cards with the one keyed image, all in one mesh and one material (card_bougainvillea,
    double-sided). layout rows: (yaw degrees, scale, offset along the card's normal in m, mirror,
    bend in m, grid cells). A bent card bulges towards its viewer in the middle (more volume from
    the side than a flat card); each card stands on z = 0 at its own scale."""
    mat = bpy.data.materials.get("card_bougainvillea")
    if mat is None:
        mat = bpy.data.materials.new("card_bougainvillea")
        mat.use_nodes = True
        mat.use_backface_culling = False
        nt = mat.node_tree
        bsdf = next(nd for nd in nt.nodes if nd.type == "BSDF_PRINCIPLED")
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = img
        nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
        nt.links.new(tex.outputs["Alpha"], bsdf.inputs["Alpha"])
        bsdf.inputs["Roughness"].default_value = 0.9
        bsdf.inputs["Metallic"].default_value = 0.0
    verts, faces, uvs = [], [], []
    for yaw, scale, off, mirror, bend, n in layout:
        base = len(verts)
        cw, chh = w_m * scale, h_m * scale
        ca, sa = math.cos(math.radians(yaw)), math.sin(math.radians(yaw))
        for iy in range(n + 1):
            for ix in range(n + 1):
                u, v = ix / n, iy / n
                x = (u - 0.5) * cw
                d = off - bend * (1 - (2 * u - 1) ** 2) * math.sin(math.pi * v)  # bulge towards the viewer (-Y)
                z = v * chh
                verts.append((x * ca - d * sa, x * sa + d * ca, z))  # the XZ card turned by yaw about Z
                uvs.append((1 - u if mirror else u, v))
        for iy in range(n):
            for ix in range(n):
                q = base + iy * (n + 1) + ix
                faces.append((q, q + 1, q + n + 2, q + n + 1))
    me = bpy.data.meshes.new("card_clump")
    me.from_pydata(verts, [], faces)
    uvl = me.uv_layers.new(name="UVMap")
    for poly in me.polygons:
        for li in poly.loop_indices:
            uvl.data[li].uv = uvs[me.loops[li].vertex_index]
    me.materials.append(mat)
    ob = bpy.data.objects.new("card_clump", me)
    bpy.context.scene.collection.objects.link(ob)


def build_PLT3(out: Path) -> list[str]:
    """Tulsi (holy basil) plant, AI-generated (Meshy), 0.6 m, without a pot (the game's pot/maadam
    is separate)."""
    c.reset(); c.import_gltf("PLT3"); c.apply_transforms()
    c.scale_to(0.6, "height"); c.ground(); c.apply_transforms()
    c.join(name="Tulsi"); c.weld()
    col = [c.collision_box()]
    finish(out, "tulsi_plant", "PLT3", "plant", col)
    return ["tulsi_plant"]


def build_BCH1(out: Path) -> list[str]:
    """Two beach parasols (rainbow and green-white), split into two models, 2.3 m tall."""
    names = {"parasol_green": (r"^Sphere_0$|^Sphere\.001_0$"), "parasol_rainbow": (r"^Sphere\.002_0$|^Sphere\.003_0$")}
    done = []
    for name, rx in names.items():
        c.reset(); c.import_gltf("BCH1")
        c.keep_only(rx)
        c.apply_transforms()
        c.scale_to(2.3, "height"); c.ground(); c.apply_transforms()
        pole = [o for o in c.meshes() if c.tri_count([o]) < 100]
        col = [c.collision_cylinder(pole)]
        c.join(name="Parasol"); c.weld()
        finish(out, name, "BCH1", "street_furniture", col, tex_px=[256, 128, 64])
        done.append(name)
    return done


def build_SEA1(out: Path) -> list[str]:
    """Breakwater: the drone photogrammetry (a 92 m x 17 m height-field strip, rocks on sand, in
    metres) is cut into four 10 m rock-band tiles whose texture charts are compact in the 8k atlas;
    each tile gets its own crop of the base and normal maps (about 1.8k px, saved at 1024). The strip
    beyond the rocks (source y < 1.5 m) is dropped, then the remaining flat sand apron round the rocks
    (faces within 18 degrees of level and below 0.35 m, two passes). Each tile is turned so its high,
    grassy land side faces glTF +Z (measured, not assumed) and the low sea/beach side faces -Z;
    length on X. A tile is a surface shell (no underside; open cut ends), made to be laid end to end."""
    done = []
    tmp_root = c.TMP_ROOT / "green" / "_tex" / "sea1"
    tmp_root.mkdir(parents=True, exist_ok=True)
    for name, (x0, x1) in SEA1_CONF["pieces"].items():
        c.reset(); c.import_gltf("SEA1"); c.apply_transforms()
        scan = c.join(name="Rocks"); c.weld()
        delete_faces_in_box((-1e3, -1e3, -1e3), (x0, 1e3, 1e3))
        delete_faces_in_box((x1, -1e3, -1e3), (1e3, 1e3, 1e3))
        delete_faces_in_box((-1e3, -1e3, -1e3), (1e3, SEA1_CONF["sand_y"], 1e3))
        drop_small_islands(8)
        me = scan.data
        uvd = me.uv_layers.active.data
        uv = np.empty(len(me.loops) * 2, dtype=np.float32); uvd.foreach_get("uv", uv); uv = uv.reshape(-1, 2)
        pad = 4 / 8192
        lo = np.clip(uv.min(0) - pad, 0, 1); hi = np.clip(uv.max(0) + pad, 0, 1)
        src = c.pick_dir("SEA1") / "textures"
        crops = {}
        for role, fname in (("base", "material_baseColor.jpeg"), ("normal", "material_normal.png")):
            dst = tmp_root / f"{name}_{role}.png"
            # Pillow (system Python): image rows run top-down, Blender's v runs bottom-up
            run_plain_green("crop", str(src / fname), str(dst), f"{lo[0]:.6f}", f"{1 - hi[1]:.6f}",
                              f"{hi[0]:.6f}", f"{1 - lo[1]:.6f}", "1024")
            crops[role] = dst
        uv = (uv - lo) / (hi - lo)
        uvd.foreach_set("uv", uv.ravel())
        old_mats = [m for m in me.materials]
        mat = bpy.data.materials.new(f"{name}_rock"); mat.use_nodes = True
        nt = mat.node_tree
        bsdf = next(nd for nd in nt.nodes if nd.type == "BSDF_PRINCIPLED")
        tb = nt.nodes.new("ShaderNodeTexImage"); tb.image = bpy.data.images.load(str(crops["base"]))
        nt.links.new(tb.outputs["Color"], bsdf.inputs["Base Color"])
        tn = nt.nodes.new("ShaderNodeTexImage"); tn.image = bpy.data.images.load(str(crops["normal"]))
        tn.image.colorspace_settings.name = "Non-Color"
        nm = nt.nodes.new("ShaderNodeNormalMap")
        nt.links.new(tn.outputs["Color"], nm.inputs["Color"]); nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
        bsdf.inputs["Roughness"].default_value = 0.85; bsdf.inputs["Metallic"].default_value = 0.0
        me.materials.clear(); me.materials.append(mat)
        for m in old_mats:  # never let cap_textures touch the 8k originals (1 GB each as floats)
            bpy.data.materials.remove(m)
        for img in [i for i in bpy.data.images if i.size[0] >= 4096 or "material_" in i.name]:
            bpy.data.images.remove(img)
        c.ground(); c.apply_transforms()
        turned = land_towards_plus_z()
        trimmed = trim_flat_sand(SEA1_CONF["apron_z"], SEA1_CONF["apron_tilt_deg"])
        print(name, "turned 180" if turned else "kept", "flat apron faces trimmed", trimmed)
        c.ground(); c.apply_transforms()
        col = [c.collision_box()]
        finish(out, name, "SEA1", "coast", col, targets=SEA1_CONF["targets"], tex_px=[1024, 512, 256], strip_orm=False,
               extra={"note": "10 m tile of a scanned breakwater rock band; surface shell without underside, lay end to end along X; high grassy land side towards +Z, low sea/beach side towards -Z",
                      "land_side": "+Z", "turned_180": turned, "apron_faces_trimmed": trimmed,
                      "source_cut_x_m": [x0, x1], "uv_crop": [round(float(v), 4) for v in (*lo, *hi)]})
        done.append(name)
    return done


def land_towards_plus_z() -> bool:
    """Turn the tile 180 degrees about the vertical if its high side (the land, area-weighted mean
    height of the faces) lies on Blender +Y (glTF -Z). Returns whether it turned."""
    hi_side = {1: [0.0, 0.0], -1: [0.0, 0.0]}
    for o in c.meshes():
        for p in o.data.polygons:
            k = 1 if p.center.y >= 0 else -1
            hi_side[k][0] += p.area * p.center.z; hi_side[k][1] += p.area
    mean = {k: v[0] / max(v[1], 1e-9) for k, v in hi_side.items()}
    print("SEA1 mean height +Y %.2f m, -Y %.2f m" % (mean[1], mean[-1]))
    if mean[1] > mean[-1]:
        c.rotate("Z", 180.0); c.ground(); c.apply_transforms()
        return True
    return False


def trim_flat_sand(z_max: float, tilt_deg: float, passes: int = 2) -> int:
    """Delete near-level faces low on the ground (the sand apron round scanned rocks), then crumbs."""
    cos_t = math.cos(math.radians(tilt_deg))
    total = 0
    for _ in range(passes):
        c.ground(centre=False); c.apply_transforms()
        n = 0
        for o in c.meshes():
            bm = bmesh.new(); bm.from_mesh(o.data); bm.normal_update()
            dead = [f for f in bm.faces if abs(f.normal.z) >= cos_t and f.calc_center_median().z < z_max]
            n += len(dead)
            bmesh.ops.delete(bm, geom=dead, context="FACES")
            bm.to_mesh(o.data); bm.free()
        drop_small_islands(8)
        total += n
        if n == 0:
            break
    return total


SEA1_CONF: dict = {"pieces": {"breakwater_rocks_a": (-46.0, -36.0), "breakwater_rocks_b": (-16.0, -6.0),
                              "breakwater_rocks_c": (4.0, 14.0), "breakwater_rocks_d": (34.0, 44.0)},
                   "sand_y": 1.5, "apron_z": 0.35, "apron_tilt_deg": 18.0, "targets": [10000, 2500, 500]}
BAN1_CONF: dict = {"wood": 2500, "leaves": 3400}
FLW1_CONF: dict = {"sprig_tris": 280, "tilt_outer": 22, "tilt_upper": 8, "upper_z": 0.22}
# G2 card rebuild: (yaw deg, scale, offset m, mirror, bend m, grid cells) per card and LOD;
# LOD0 5 bent cards (6 x 6 cells), LOD1 3 lightly bent (2 x 2), LOD2 2 flat crossed cards.
PLT1_CONF: dict = {"card_px": 1024, "tex_px": [512, 256, 128], "foot_cut": 0.06, "collision_z_max": 2.4,
                   "lods": [[(0, 1.0, 0.0, False, 0.30, 6), (55, 0.85, 0.15, True, 0.25, 6), (-55, 0.85, 0.15, False, 0.25, 6),
                             (90, 0.75, 0.0, True, 0.2, 6), (180, 0.7, 0.25, True, 0.2, 6)],
                            [(0, 1.0, 0.0, False, 0.2, 2), (60, 0.85, 0.1, True, 0.15, 2), (-60, 0.85, 0.1, False, 0.15, 2)],
                            [(0, 1.0, 0.0, False, 0.0, 1), (90, 0.8, 0.0, True, 0.0, 1)]]}

BUILDERS = {"COC1": build_COC1, "BAN1": build_BAN1, "FRT1": build_FRT1, "FLW1": build_FLW1, "FLW5": build_FLW5,
            "PLT1": build_PLT1, "PLT3": build_PLT3, "BCH1": build_BCH1, "SEA1": build_SEA1}


def write_index(out: Path) -> None:
    models = []
    for mf in sorted(out.glob("*.json")):
        if mf.name == "index.json":
            continue
        m = json.loads(mf.read_text(encoding="utf-8"))
        if "lods" not in m:
            continue
        r = REVIEW.get(m["id"], {"status": "unreviewed", "reason": ""})
        models.append({"id": m["id"], "source_id": m["source_id"], "kind": m["kind"], "status": r["status"],
                       "reason": r.get("reason", ""), "ai_generated": m["ai_generated"], "size_m": m["size_m"],
                       "lods": [{"file": l["file"], "triangles": l["triangles"], "bytes": l["bytes"]} for l in m["lods"]],
                       "manifest": mf.name, "credit_line": m["credit_line"]})
    for pid, r in REVIEW.items():  # picks that failed before producing a manifest
        if r.get("status") == "fail" and r.get("pick_only"):
            models.append({"id": pid, "source_id": r.get("source_id", pid), "status": "fail", "reason": r["reason"], "lods": []})
    total = sum(l["bytes"] for m in models for l in m["lods"])
    (out / "index.json").write_text(json.dumps({"batch": "green", "models": models, "glb_bytes_total": total},
                                               indent=1, ensure_ascii=False) + "\n", encoding="utf-8", newline="\n")


def main() -> None:
    args = sys.argv[sys.argv.index("--") + 1:]
    out = Path(args[0])
    picks = args[1:] or list(BUILDERS)  # SEA1 included: hold both Blender slots for a full rebuild
    for pid in picks:
        try:
            print("BUILD", pid, BUILDERS[pid](out))
        except Exception:  # noqa: BLE001 - keep going with the next model
            print("FAILED", pid)
            traceback.print_exc()
    print(run_plain_green("finalize", str(out)))  # sizes, texture px and min y from the written GLBs; index.json


GLTF_CT = {5120: "i1", 5121: "u1", 5122: "i2", 5123: "u2", 5125: "u4", 5126: "f4"}
GLTF_NC = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


def glb_bounds(path: Path) -> tuple:
    """(lo, hi) of every vertex of a GLB in the glTF frame, node transforms applied (plain Python)."""
    import numpy as _np
    doc, binary = c.read_glb(Path(path))

    def acc(i):
        a = doc["accessors"][i]; v = doc["bufferViews"][a["bufferView"]]
        n = GLTF_NC[a["type"]]; dt = _np.dtype("<" + GLTF_CT[a["componentType"]])
        off = v.get("byteOffset", 0) + a.get("byteOffset", 0); stride = v.get("byteStride", 0) or dt.itemsize * n
        if stride == dt.itemsize * n:
            flat = _np.frombuffer(binary, dtype=dt, count=n * a["count"], offset=off)
        else:
            flat = _np.concatenate([_np.frombuffer(binary, dtype=dt, count=n, offset=off + k * stride) for k in range(a["count"])])
        return flat.reshape(-1, n).astype(_np.float64)

    def local(nd):
        if "matrix" in nd:
            return _np.array(nd["matrix"], dtype=_np.float64).reshape(4, 4).T
        x, y, z, w = nd.get("rotation", [0, 0, 0, 1])
        R = _np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                       [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                       [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])
        M = _np.eye(4); M[:3, :3] = R @ _np.diag(nd.get("scale", [1, 1, 1])); M[:3, 3] = nd.get("translation", [0, 0, 0])
        return M

    pts = []

    def walk(i, M):
        nd = doc["nodes"][i]; W = M @ local(nd)
        if "mesh" in nd:
            for pr in doc["meshes"][nd["mesh"]]["primitives"]:
                P = acc(pr["attributes"]["POSITION"])
                pts.append(P @ W[:3, :3].T + W[:3, 3])
        for ch in nd.get("children", []):
            walk(ch, W)

    for r in doc.get("scenes", [{}])[doc.get("scene", 0)].get("nodes", []):
        walk(r, _np.eye(4))
    P = _np.vstack(pts)
    return P.min(0), P.max(0)


def finalize(out: Path) -> None:
    """After a build (plain Python, Pillow): write into every manifest the texture pixel sizes, the
    lowest vertex of each LOD and size_m measured from the exported LOD0, then rewrite index.json."""
    for mf in sorted(out.glob("*.json")):
        if mf.name == "index.json":
            continue
        m = json.loads(mf.read_text(encoding="utf-8"))
        if "lods" not in m:
            continue
        for l in m["lods"]:
            g = out / l["file"]
            info = c.glb_info(g)
            lo, hi = glb_bounds(g)
            l["textures"] = info["textures"]
            l["bytes"] = info["bytes"]; l["triangles"] = info["triangles"]
            l["min_y_m"] = round(float(lo[1]), 4)
            if l is m["lods"][0]:
                m["size_m"] = {"length": round(float(hi[2] - lo[2]), 3), "width": round(float(hi[0] - lo[0]), 3),
                               "height": round(float(hi[1] - lo[1]), 3)}
        mf.write_text(json.dumps(m, indent=1, ensure_ascii=False) + "\n", encoding="utf-8", newline="\n")
        print("FINAL", m["id"], m["size_m"], [(l["triangles"], l["min_y_m"]) for l in m["lods"]])
    write_index(out)


def run_plain_green(*args: str) -> str:
    """Run this file's plain-Python mode (Pillow) from inside Blender."""
    import subprocess
    res = subprocess.run([c.system_python(), "-I", str(Path(__file__).resolve()), *args], capture_output=True, text=True, timeout=600)
    if res.returncode != 0:
        raise RuntimeError(f"{args[0]} failed: {res.stderr[-2000:]}")
    return res.stdout


def crop_image(src: str, dst: str, x0: float, y0: float, x1: float, y1: float, px: int) -> None:
    """Crop a fraction box (from the top left) of an image and fit it into px x px (Pillow)."""
    from PIL import Image
    Image.MAX_IMAGE_PIXELS = 300_000_000
    with Image.open(src) as im:
        W, H = im.size
        box = (int(x0 * W), int(y0 * H), max(int(x1 * W), int(x0 * W) + 1), max(int(y1 * H), int(y0 * H) + 1))
        cr = im.crop(box).convert("RGB")
    cr.thumbnail((px, px), Image.LANCZOS)
    cr.save(dst)


PONY_HAIR = {"colour": (62, 44, 32), "lo": 40, "hi": 90, "cutoff": 0.5}


def pony_hair(glb: Path) -> None:
    """Patch assets/animals/real/beach_pony.glb in place (animal check, green batch): its 'Hair'
    material (mane and tail cards) arrived OPAQUE with a greyscale strand texture (white strands on
    black, the alpha lost before the repack), which renders as a black and white lattice. The source
    could not be fetched again (Sketchfab API 401), so the alpha is rebuilt from the strand mask
    (luminance PONY_HAIR lo..hi -> alpha 0..1), the colour set to a dark brown shaded by the strand
    luminance, saved as PNG, and the material set to alpha MASK. Idempotent (skips a patched file)."""
    import io as _io
    import struct as _st
    from PIL import Image
    import numpy as _np
    doc, binary = c.read_glb(Path(glb))
    mat = next(m for m in doc["materials"] if m.get("name") == "Hair")
    if mat.get("alphaMode") == "MASK":
        print("pony hair already patched"); return
    img_i = doc["textures"][mat["pbrMetallicRoughness"]["baseColorTexture"]["index"]]["source"]
    vi = doc["images"][img_i]["bufferView"]
    views = doc["bufferViews"]
    v = views[vi]
    with Image.open(_io.BytesIO(binary[v.get("byteOffset", 0):v.get("byteOffset", 0) + v["byteLength"]])) as im:
        lum = _np.asarray(im.convert("L"), dtype=_np.float32)
    a = _np.clip((lum - PONY_HAIR["lo"]) / (PONY_HAIR["hi"] - PONY_HAIR["lo"]), 0, 1)
    shade = 0.6 + 0.5 * (lum / 255.0)
    rgb = _np.clip(_np.array(PONY_HAIR["colour"], dtype=_np.float32)[None, None, :] * shade[..., None], 0, 255)
    rgba = _np.dstack([rgb, a[..., None] * 255]).astype(_np.uint8)
    buf = _io.BytesIO(); Image.fromarray(rgba, "RGBA").save(buf, "PNG", optimize=True)
    doc["images"][img_i]["mimeType"] = "image/png"
    new_bin = bytearray()
    for k, vw in enumerate(views):
        data = buf.getvalue() if k == vi else binary[vw.get("byteOffset", 0):vw.get("byteOffset", 0) + vw["byteLength"]]
        while len(new_bin) % 4:
            new_bin.append(0)
        vw["byteOffset"] = len(new_bin); vw["byteLength"] = len(data)
        new_bin += data
    doc["buffers"][0]["byteLength"] = len(new_bin)
    mat["alphaMode"] = "MASK"; mat["alphaCutoff"] = PONY_HAIR["cutoff"]; mat["doubleSided"] = True
    jb = json.dumps(doc, separators=(",", ":")).encode("utf-8"); jb += b" " * ((4 - len(jb) % 4) % 4)
    bb = bytes(new_bin) + b"\0" * ((4 - len(new_bin) % 4) % 4)
    Path(glb).write_bytes(_st.pack("<4sII", b"glTF", 2, 28 + len(jb) + len(bb)) + _st.pack("<II", len(jb), 0x4E4F534A) + jb
                          + _st.pack("<II", len(bb), 0x004E4942) + bb)
    print("pony hair patched", Path(glb).stat().st_size, "bytes")


if __name__ == "__main__":
    if c.IN_BLENDER:
        main()
    elif len(sys.argv) > 1 and sys.argv[1] == "crop":
        a = sys.argv[2:]
        crop_image(a[0], a[1], float(a[2]), float(a[3]), float(a[4]), float(a[5]), int(a[6]))
    elif len(sys.argv) > 1 and sys.argv[1] == "index":
        write_index(Path(sys.argv[2]))
    elif len(sys.argv) > 1 and sys.argv[1] == "finalize":
        finalize(Path(sys.argv[2]))
    elif len(sys.argv) > 1 and sys.argv[1] == "pony_hair":
        pony_hair(Path(sys.argv[2]))
