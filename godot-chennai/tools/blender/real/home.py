"""Batch 5 'home': homes, food, culture and games picks, rebuilt from the untouched originals in
D:/chennai-asset-src/<id>/ (see README.md in this folder; helpers in common.py).

    export TMP=D:/tmp-build TEMP=D:/tmp-build TMPDIR=D:/tmp-build
    blender -b --factory-startup --python tools/blender/real/home.py -- [out_dir] [ids...]

out_dir defaults to godot-chennai/assets/real/home (excluded from the app export; nothing is wired
into the game). ids default to every model below; one Blender run can build any subset, and the
batch index.json is rewritten from the manifests in out_dir after every run. At the end the system
Python (with Pillow) fills the texture pixel sizes into the manifests; by hand:

    python -I tools/blender/real/home.py fill-px [out_dir]

Per model: <name>.glb, <name>_lod1.glb (and _lod2 where budgets.json lists one), <name>.json.
Frames: none of these are vehicles, so all face glTF +Z (orient(kind="prop")) and stand on y = 0.
Several models carry many materials; bake_to_one() bakes their base colour through Cycles into one
texture on a fresh UV layout so each model is one draw call (APL1 is two: body and the spinning
blades). Logo, sticker and watermark paint-outs were read off common.py texsheet crops.
"""
from __future__ import annotations

import json
import math
import re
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
DEFAULT_OUT = c.REPO / "assets" / "real" / "home"

# id -> output name, budget kind. Order is the build order.
MODELS = {
    "HOU1": ("old_tiled_house", "house"),
    "FUR1": ("wooden_cot", "furniture"),
    "APL1": ("ceiling_fan", "furniture"),
    "WEA1": ("open_face_helmet", "small_prop"),
    "TMP1": ("brass_oil_lamp", "small_prop"),
    "FES1": ("pongal_pot_set", "festival_set"),
    "PLY1": ("cricket_bat_used", "small_prop"),
    "TEA1": ("chai_glass", "small_prop"),
    "SNK1": ("samosa_plate", "food"),
    "TIF1": ("idli_leaf", "food"),
}


# ------------------------------------------------------------------ extra helpers (batch-local)

def mesh_objs():
    return c.meshes()


def separate_loose(objs=None) -> list:
    for o in (objs or mesh_objs()):
        bpy.ops.object.select_all(action="DESELECT")
        o.select_set(True)
        bpy.context.view_layer.objects.active = o
        bpy.ops.mesh.separate(type="LOOSE")
    return mesh_objs()


def keep_largest_parts(o, target: int) -> int:
    """Thin a mesh made of many loose cards (leaf clusters): keep the largest loose parts by area
    until the triangle target is reached and delete the rest. Returns the triangles kept."""
    bm = bmesh.new(); bm.from_mesh(o.data); bm.faces.ensure_lookup_table()
    seen, parts = set(), []
    for f in bm.faces:
        if f.index in seen:
            continue
        stack, part = [f], []
        seen.add(f.index)
        while stack:
            g = stack.pop(); part.append(g)
            for e in g.edges:
                for hf in e.link_faces:
                    if hf.index not in seen:
                        seen.add(hf.index); stack.append(hf)
        parts.append(part)
    def tris(part):
        return sum(len(f.verts) - 2 for f in part)
    parts.sort(key=lambda pt: -sum(f.calc_area() for f in pt))
    kept, drop = 0, []
    for pt in parts:
        t = tris(pt)
        if kept + t <= target or kept == 0:
            kept += t
        else:
            drop.extend(pt)
    bmesh.ops.delete(bm, geom=drop, context="FACES")
    bm.to_mesh(o.data); bm.free()
    return kept


def fit_tube(o, segs: int, sides: int, mat) -> int:
    """Replace a long, upright, curved part (a cane stalk) with a thin tube fitted to its centre
    line: the vertices are binned by height, each bin gives a ring centre and radius. For far LODs,
    where collapse decimation stalls on the stalk. Returns the new triangle count."""
    mw = o.matrix_world
    co = np.array([tuple(mw @ v.co) for v in o.data.vertices])
    z0, z1 = co[:, 2].min(), co[:, 2].max()
    edges = np.linspace(z0, z1, segs + 1)
    rings = []
    for k in range(segs + 1):
        lo, hi = edges[max(0, k - 1)], edges[min(segs, k + 1)]
        band = co[(co[:, 2] >= lo) & (co[:, 2] <= hi)]
        cxy = band[:, :2].mean(0)
        r = float(np.linalg.norm(band[:, :2] - cxy, axis=1).mean())
        rings.append((cxy, edges[k], r))
    rad = max(0.004, float(np.percentile([rr for _, _, rr in rings], 20)))
    rings = [(cxy, z, rad) for cxy, z, _ in rings]
    verts, faces = [], []
    for cxy, z, r in rings:
        for j in range(sides):
            a = 2 * math.pi * j / sides
            verts.append((cxy[0] + r * math.cos(a), cxy[1] + r * math.sin(a), z))
    for k in range(segs):
        for j in range(sides):
            a, b = k * sides + j, k * sides + (j + 1) % sides
            faces.append((a, b, b + sides, a + sides))
    me = bpy.data.meshes.new(o.data.name + "_tube")
    me.from_pydata(verts, [], faces)
    uvl = me.uv_layers.new(name="UVMap")
    for f in me.polygons:
        for li in f.loop_indices:
            uvl.data[li].uv = (0.5, 0.5)
    me.materials.append(mat)
    o.data = me
    o.matrix_world = Matrix.Identity(4)
    for slot in o.material_slots:  # importer links may be per object: force the flat colour
        slot.material = mat
    return segs * sides * 2


def decimate_obj(o, target: int) -> None:
    if c.tri_count([o]) > target:
        c.decimate(target, [o])


def copy_band(image_name: str, src_y0: float, dst_y0: float, height: float) -> None:
    """Copy a full-width band of rows (fractions from the top, as the texsheet shows) over another:
    hides lettering on a photo with the same photo. Call cap_textures() afterwards."""
    img = bpy.data.images[image_name]
    w, h = img.size
    px = np.empty(w * h * 4, dtype=np.float32)
    img.pixels.foreach_get(px)
    px = px.reshape(h, w, 4)
    rows = int(height * h)

    def top_to_row(fy):  # Blender rows run bottom-up
        return h - int(fy * h) - rows
    s, d = top_to_row(src_y0), top_to_row(dst_y0)
    s, d = max(0, s), max(0, d)
    n = min(rows, h - s, h - d)
    px[d:d + n] = px[s:s + n].copy()
    img.pixels.foreach_set(px.ravel())
    img.update()


def paint_circle(image_name: str, cx: float, cy: float, r: float) -> None:
    """Fill a disc (fractions from the top left, r as a fraction of the width) with the mean colour
    of a small patch at its centre (an emblem on a plain cap). Call cap_textures() afterwards."""
    img = bpy.data.images[image_name]
    w, h = img.size
    px = np.empty(w * h * 4, dtype=np.float32)
    img.pixels.foreach_get(px)
    px = px.reshape(h, w, 4)
    pcx, pcy, pr = cx * w, (1.0 - cy) * h, r * w
    yy, xx = np.mgrid[0:h, 0:w]
    mask = (xx - pcx) ** 2 + (yy - pcy) ** 2 <= pr * pr
    k = max(2, int(0.01 * w))
    patch = px[int(pcy) - k:int(pcy) + k, int(pcx) - k:int(pcx) + k, :3].reshape(-1, 3)
    px[mask, :3] = patch.mean(0)
    img.pixels.foreach_set(px.ravel())
    img.update()


def to_pbr(roughness: float = 0.8) -> int:
    """Replace every material that has no Principled BSDF (scan exports: emission, unlit) with a
    lit Principled material using the same colour image. Returns how many were replaced."""
    n = 0
    for o in mesh_objs():
        for i, m in enumerate(o.data.materials):
            if m is None or not m.use_nodes or any(nd.type == "BSDF_PRINCIPLED" for nd in m.node_tree.nodes):
                continue
            img = next((nd.image for nd in m.node_tree.nodes if nd.type == "TEX_IMAGE" and nd.image), None)
            new = bpy.data.materials.get(m.name + "_pbr")
            if new is None:
                new = bpy.data.materials.new(m.name + "_pbr")
                new.use_nodes = True
                b = next(nd for nd in new.node_tree.nodes if nd.type == "BSDF_PRINCIPLED")
                b.inputs["Roughness"].default_value = roughness
                b.inputs["Metallic"].default_value = 0.0
                if img is not None:
                    tn = new.node_tree.nodes.new("ShaderNodeTexImage")
                    tn.image = img
                    new.node_tree.links.new(tn.outputs["Color"], b.inputs["Base Color"])
                n += 1
            o.data.materials[i] = new
    for m in list(bpy.data.materials):
        if m.users == 0:
            bpy.data.materials.remove(m)
    return n


def grade_image(image_name: str, mul_linear) -> None:
    """Multiply an sRGB colour image per channel in linear light (darken an over-bright texture)."""
    img = bpy.data.images[image_name]
    px = np.empty(img.size[0] * img.size[1] * 4, dtype=np.float32)
    img.pixels.foreach_get(px)
    px = px.reshape(-1, 4)
    rgb = np.clip(px[:, :3], 0.0, 1.0)
    lin = np.where(rgb <= 0.04045, rgb / 12.92, ((rgb + 0.055) / 1.055) ** 2.4) * np.asarray(mul_linear, dtype=np.float32)
    px[:, :3] = np.where(lin <= 0.0031308, lin * 12.92, 1.055 * np.power(np.clip(lin, 0, 1), 1 / 2.4) - 0.055)
    img.pixels.foreach_set(px.ravel())
    img.update()


def new_image(name: str, rgba: "np.ndarray", alpha: bool) -> object:
    """A Blender image from an (h, w, 4) float array in sRGB, rows from the top."""
    h, w = rgba.shape[:2]
    img = bpy.data.images.new(name, w, h, alpha=alpha)
    img.pixels.foreach_set(np.ascontiguousarray(rgba[::-1]).astype(np.float32).ravel())
    img.update()
    return img


def lathe_bowl(name: str, lo, hi, sides: int, bowl_mat, fill_mat, fill_z: float):
    """A small serving bowl fitted to bounds lo/hi (Blender frame): an open lathe (foot, belly, rim,
    inner wall) plus a flat disc of its contents at height fill_z. About 8 x 7 triangles."""
    cx, cy = (lo[0] + hi[0]) / 2, (lo[1] + hi[1]) / 2
    r = min(hi[0] - lo[0], hi[1] - lo[1]) / 2
    z0, z1 = lo[2], hi[2]
    hgt = z1 - z0
    prof = [(0.55 * r, z0), (0.88 * r, z0 + 0.45 * hgt), (r, z1), (0.9 * r, z1), (0.8 * r, fill_z)]
    verts, faces, fmat = [], [], []
    for rr, zz in prof:
        for j in range(sides):
            a = 2 * math.pi * j / sides
            verts.append((cx + rr * math.cos(a), cy + rr * math.sin(a), zz))
    for k in range(len(prof) - 1):
        for j in range(sides):
            a0, a1 = k * sides + j, k * sides + (j + 1) % sides
            faces.append((a0, a1, a1 + sides, a0 + sides)); fmat.append(0)
    base = len(verts)
    verts.append((cx, cy, fill_z))
    ring = (len(prof) - 1) * sides
    for j in range(sides):
        faces.append((base, ring + j, ring + (j + 1) % sides)); fmat.append(1)
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    me.materials.append(bowl_mat)
    me.materials.append(fill_mat)
    for p, mi in zip(me.polygons, fmat):
        p.material_index = mi
    me.uv_layers.new(name="UVMap")
    me.validate()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def uv_coverage(me, layer: str) -> float:
    """Share of the unit UV square covered by the mesh's UV triangles (overlaps counted once)."""
    n = 256
    mask = np.zeros((n, n), dtype=bool)
    yy, xx = np.mgrid[0:n, 0:n]
    uu, vv = (xx + 0.5) / n, (yy + 0.5) / n
    uvl = me.uv_layers[layer].data
    for poly in me.polygons:
        uvs = [tuple(uvl[li].uv) for li in poly.loop_indices]
        for k in range(1, len(uvs) - 1):
            (x0, y0), (x1, y1), (x2, y2) = uvs[0], uvs[k], uvs[k + 1]
            bx0, bx1 = int(max(0, min(x0, x1, x2) * n)), int(min(n, max(x0, x1, x2) * n + 1))
            by0, by1 = int(max(0, min(y0, y1, y2) * n)), int(min(n, max(y0, y1, y2) * n + 1))
            if bx1 <= bx0 or by1 <= by0:
                continue
            den = (y1 - y2) * (x0 - x2) + (x2 - x1) * (y0 - y2)
            if abs(den) < 1e-12:
                continue
            u, v = uu[by0:by1, bx0:bx1], vv[by0:by1, bx0:bx1]
            a = ((y1 - y2) * (u - x2) + (x2 - x1) * (v - y2)) / den
            b = ((y2 - y0) * (u - x2) + (x0 - x2) * (v - y2)) / den
            mask[by0:by1, bx0:bx1] |= (a >= 0) & (b >= 0) & (1 - a - b >= 0)
    return float(mask.mean())


def bake_to_one(obj, px: int, name: str, roughness: float = 0.8, metallic: float = 0.0, pack: bool = False) -> None:
    """Bake the base colour of all of obj's materials (Cycles, DIFFUSE colour only) into one
    image on a new smart-projected UV layer, then give obj one material with that image."""
    scene = bpy.context.scene
    try:
        scene.render.engine = "CYCLES"
    except TypeError as e:  # engine names differ between builds
        raise RuntimeError(f"no Cycles: {e}")
    scene.cycles.samples = 4
    scene.cycles.device = "CPU"
    me = obj.data
    orig_uv = me.uv_layers.active
    if orig_uv is None:
        orig_uv = me.uv_layers.new(name="orig")
    orig_name = orig_uv.name
    for uv in me.uv_layers:
        uv.active_render = uv.name == orig_name
    bake_uv = me.uv_layers.new(name="bake")
    me.uv_layers.active = bake_uv
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    # pack: no aspect correction (smart_project otherwise stretches every island to the aspect of
    # the material's first image, 512 x 256 on TIF1, which left 12 % of the square in use), then a
    # re-pack with rotation (about 75 % in use on TIF1).
    bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.004, area_weight=0.0, correct_aspect=not pack)
    if pack:
        bpy.ops.uv.select_all(action="SELECT")
        bpy.ops.uv.pack_islands(shape_method="CONCAVE", rotate=True, rotate_method="ANY", margin=0.008)
    bpy.ops.object.mode_set(mode="OBJECT")
    if pack:
        cov = uv_coverage(me, "bake")
        print(f"bake_to_one {name}: UV islands cover {cov:.0%} of the square")
    img = bpy.data.images.new(f"{name}_base", px, px, alpha=False)
    img.generated_color = (0.5, 0.5, 0.5, 1.0)
    for slot in obj.material_slots:
        m = slot.material
        if m is None:
            continue
        m.use_nodes = True
        nt = m.node_tree
        uvn = nt.nodes.new("ShaderNodeUVMap")
        uvn.uv_map = "bake"
        tn = nt.nodes.new("ShaderNodeTexImage")
        tn.image = img
        nt.links.new(uvn.outputs["UV"], tn.inputs["Vector"])
        for n in nt.nodes:
            n.select = False
        tn.select = True
        nt.nodes.active = tn
    bpy.ops.object.bake(type="DIFFUSE", pass_filter={"COLOR"}, margin=4, use_clear=True)
    # One new material; drop the old UVs.
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    tn = mat.node_tree.nodes.new("ShaderNodeTexImage")
    tn.image = img
    mat.node_tree.links.new(tn.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    me.materials.clear()
    me.materials.append(mat)
    for p in me.polygons:
        p.material_index = 0
    me.uv_layers.remove(me.uv_layers[orig_name])
    for uv in list(me.uv_layers):
        if uv.name != "bake":
            me.uv_layers.remove(uv)
    me.uv_layers["bake"].name = "UVMap"
    me.uv_layers.active = me.uv_layers["UVMap"]
    me.uv_layers["UVMap"].active_render = True
    for m in list(bpy.data.materials):
        if m.users == 0:
            bpy.data.materials.remove(m)


def clip_below(z: float) -> int:
    """Delete geometry below height z (bisect, then drop the lower side)."""
    n = 0
    for o in mesh_objs():
        bm = bmesh.new()
        bm.from_mesh(o.data)
        geom = list(bm.verts) + list(bm.edges) + list(bm.faces)
        mw = o.matrix_world
        co = mw.inverted() @ Vector((0, 0, z))
        no = (mw.inverted().to_3x3() @ Vector((0, 0, 1))).normalized()
        res = bmesh.ops.bisect_plane(bm, geom=geom, plane_co=co, plane_no=no, clear_inner=True)
        n += len(res.get("geom_cut", []))
        bm.to_mesh(o.data)
        bm.free()
    for o in [o for o in mesh_objs() if not o.data.polygons]:
        bpy.data.objects.remove(o, do_unlink=True)
    return n


def box_of_verts_above(z_min: float) -> dict:
    """Collision box (glTF frame) of the footprint of every vertex above z_min, from the ground up."""
    pts = []
    for o in mesh_objs():
        mw = o.matrix_world
        pts += [mw @ v.co for v in o.data.vertices if (mw @ v.co).z > z_min]
    xs = [p.x for p in pts]; ys = [p.y for p in pts]; zs = [p.z for p in pts]
    lo = Vector((min(xs), min(ys), 0.0)); hi = Vector((max(xs), max(ys), max(zs)))
    cc = (lo + hi) / 2
    return {"shape": "box", "centre": [round(cc.x, 3), round(cc.z, 3), round(-cc.y, 3)],
            "size": [round(hi.x - lo.x, 3), round(hi.z - lo.z, 3), round(hi.y - lo.y, 3)]}


def simple_material(name: str, rgba, roughness: float, alpha: float = 1.0, metallic: float = 0.0):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    b = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Base Color"].default_value = rgba
    b.inputs["Roughness"].default_value = roughness
    b.inputs["Metallic"].default_value = metallic
    b.inputs["Alpha"].default_value = alpha
    if alpha < 1.0:
        try:
            mat.surface_render_method = "BLENDED"
        except (AttributeError, TypeError):
            mat.blend_method = "BLEND"
    return mat


def export_objs(objs, path: Path) -> dict:
    """Export only `objs` as GLB (Y up), re-encode its images with Pillow, return glb_info."""
    path = Path(path); path.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", export_yup=True, use_selection=True,
                              export_animations=False, export_skins=False, export_apply=False,
                              export_image_format="AUTO", export_jpeg_quality=85, export_morph=False,
                              export_cameras=False, export_lights=False)
    c.run_plain("repack", str(path))
    return c.glb_info(path)


def save_image(img, tmp: Path) -> None:
    tmp.mkdir(parents=True, exist_ok=True)
    px = np.empty(img.size[0] * img.size[1] * 4, dtype=np.float32)
    img.pixels.foreach_get(px)
    alpha = bool(img.channels == 4 and px[3::4].min() < 0.98)
    path = tmp / (re.sub(r"[^A-Za-z0-9_.-]", "_", img.name) + (".png" if alpha else ".jpg"))
    img.filepath_raw = str(path)
    img.file_format = "PNG" if alpha else "JPEG"
    img.save()
    img.source = "FILE"
    img.filepath = str(path)
    img.reload()


def dup_objs(objs) -> list:
    out = []
    for o in objs:
        d = o.copy()
        d.data = o.data.copy()
        bpy.context.scene.collection.objects.link(d)
        out.append(d)
    return out


def scaled_material_copies(objs, px: int, tmp: Path, tag: str) -> None:
    """Give the (already duplicated) objects copies of their materials whose images are scaled to px."""
    done = {}
    for o in objs:
        for i, m in enumerate(o.data.materials):
            if m is None:
                continue
            if m.name not in done:
                m2 = m.copy()
                m2.name = f"{m.name}_{tag}"
                if m2.node_tree:
                    for n in m2.node_tree.nodes:
                        if n.type == "TEX_IMAGE" and n.image and n.image.size[0]:
                            im = n.image.copy()
                            im.name = f"{n.image.name.rsplit('.', 1)[0]}_{tag}"
                            w, h = im.size
                            s = min(1.0, px / max(w, h))
                            if s < 1.0:
                                im.scale(max(1, int(w * s)), max(1, int(h * s)))
                            save_image(im, tmp)
                            n.image = im
                done[m.name] = m2
            o.data.materials[i] = done[m.name]


def voxel_proxy(src, voxel: float, target: int, px: int, tmp: Path, tag: str, skip_mat: str | None = None):
    """A closed stand-in for far LODs when decimation stalls on open cards (fence pickets, roof tiles,
    plates): voxel-remesh a copy, decimate it, unwrap it and bake the source's base colour onto it."""
    parts = dup_objs(src)
    p = c.join(parts, name=f"proxy_{tag}")
    if skip_mat:  # parts left out of the far stand-in (an alpha decal would turn into a solid slab)
        rx = re.compile(skip_mat, re.I)
        bm = bmesh.new(); bm.from_mesh(p.data)
        idx = {i for i, m in enumerate(p.data.materials) if m and rx.search(m.name)}
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.material_index in idx], context="FACES")
        bm.to_mesh(p.data); bm.free()
    p.data.materials.clear()
    for uv in list(p.data.uv_layers):
        p.data.uv_layers.remove(uv)
    bpy.context.view_layer.objects.active = p
    m = p.modifiers.new("remesh", "REMESH")
    m.mode = "VOXEL"
    m.voxel_size = voxel
    bpy.ops.object.modifier_apply(modifier=m.name)
    c.decimate(target, [p])
    p.data.uv_layers.new(name="UVMap")
    bpy.ops.object.select_all(action="DESELECT")
    p.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.01, area_weight=0.0)
    bpy.ops.object.mode_set(mode="OBJECT")
    img = bpy.data.images.new(f"proxy_{tag}", px, px, alpha=False)
    mat = bpy.data.materials.new(f"proxy_{tag}")
    mat.use_nodes = True
    bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Roughness"].default_value = 0.85
    tn = mat.node_tree.nodes.new("ShaderNodeTexImage")
    tn.image = img
    mat.node_tree.links.new(tn.outputs["Color"], bsdf.inputs["Base Color"])
    mat.node_tree.nodes.active = tn
    p.data.materials.append(mat)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 4
    scene.cycles.device = "CPU"
    bpy.ops.object.select_all(action="DESELECT")
    for o in src:
        o.select_set(True)
    p.select_set(True)
    bpy.context.view_layer.objects.active = p
    bpy.ops.object.bake(type="DIFFUSE", pass_filter={"COLOR"}, use_selected_to_active=True,
                        cage_extrusion=voxel * 2.0, max_ray_distance=voxel * 5.0, margin=4, use_clear=True)
    save_image(img, tmp)
    return p


def make_lods(out_base: Path, targets: list, tex_px: list, proxy_voxel: list | None,
              proxy_skip_mat: str | None = None) -> tuple[list, list]:
    """LOD0 is the scene as built (decimated to targets[0]). Each further LOD is derived from LOD0:
    a decimated copy with its own smaller textures, or (when decimation stalls more than 15 % over
    the target and proxy_voxel[i] is set) a voxel proxy with a baked texture. Every LOD aims for at
    most half the triangles of the one before."""
    tmp = c.TMP_ROOT / "home_tex" / out_base.stem
    src = mesh_objs()
    names = [o.name for o in src]
    c.decimate(targets[0], src)
    lods, methods = [], []
    info = export_objs(src, out_base.with_suffix(".glb"))
    info["lod"] = 0
    lods.append(info); methods.append("source")
    print(f"LOD0 {out_base.stem}: {info['triangles']} tris, {info['bytes'] // 1024} KB")
    for o in src:
        o.name = o.name + "__src"
    for i in range(1, len(targets)):
        t = min(targets[i], lods[-1]["triangles"] // 2)
        d = dup_objs(src)
        for o, n in zip(d, names):
            o.name = n
        scaled_material_copies(d, tex_px[i], tmp, f"lod{i}")
        c.decimate(t, d)
        method = "decimate"
        if c.tri_count(d) > t * 1.15 and proxy_voxel and proxy_voxel[i]:
            print(f"LOD{i}: decimation stalled at {c.tri_count(d)} (target {t}); voxel proxy")
            for o in d:
                bpy.data.objects.remove(o, do_unlink=True)
            p = voxel_proxy(src, proxy_voxel[i], t, tex_px[i], tmp, f"{out_base.stem}_lod{i}", proxy_skip_mat)
            p.name = names[0]
            d = [p]
            method = f"voxel proxy {proxy_voxel[i]} m, baked"
        info = export_objs(d, out_base.with_name(f"{out_base.stem}_lod{i}.glb"))
        info["lod"] = i
        info["target"] = t
        lods.append(info); methods.append(method)
        print(f"LOD{i} {out_base.stem}: {info['triangles']} tris (target {t}, {method}), {info['bytes'] // 1024} KB")
        for o in d:
            bpy.data.objects.remove(o, do_unlink=True)
    for o, n in zip(src, names):
        o.name = n
    return lods, methods


def finish_rebuilt(out: Path, pid: str, name: str, kind: str, preps: list, coll_fn, extra: dict | None = None,
                   problems: list | None = None, methods: list | None = None, tex_px: list | None = None) -> dict:
    """For models whose far LODs cannot come from decimating LOD0: preps[i]() leaves the scene at
    LOD i (it may reset and rebuild from the source, or change the scene left by the previous one).
    Size and collision are read after LOD0."""
    b = BUDGETS[kind]
    targets = [b["lod0"], b["lod1"]] + ([b["lod2"]] if b["lod2"] else [])
    tex_px = tex_px or [max(64, b["texture_px"] >> i) for i in range(len(targets))]
    lods, size, coll = [], None, None
    for i, prep in enumerate(preps):
        prep()
        if i == 0:
            size, coll = c.size_m(), coll_fn()
        c.cap_textures(c.TMP_ROOT / "home_tex" / name / f"lod{i}", base_px=tex_px[i], data_px=min(512, tex_px[i]))
        path = out / (f"{name}.glb" if i == 0 else f"{name}_lod{i}.glb")
        info = export_objs(mesh_objs(), path)
        info["lod"] = i
        lods.append(info)
        print(f"LOD{i} {name}: {info['triangles']} tris (budget {targets[i]}), {info['bytes'] // 1024} KB")
    problems = list(problems or [])
    for l, t in zip(lods, targets):
        if l["triangles"] > t * 1.15:
            problems.append(f"{Path(l['file']).name}: {l['triangles']} triangles, over the {t} budget")
    ex = {"status": "pass", "lod_distances_m": b["lod_distances_m"], "budget": {k: b[k] for k in ("lod0", "lod1", "lod2", "texture_px")},
          "lod_methods": methods or [], "lod_texture_px": tex_px, "problems": problems}
    if extra:
        ex.update(extra)
    man = c.write_manifest(out / f"{name}.json", name, pid, kind, size, lods, coll, extra=ex)
    print("MANIFEST", name, json.dumps({k: man[k] for k in ("size_m", "collision")}))
    for l in man["lods"]:
        print("LOD", l["file"], l["triangles"], l["bytes"])
    return man


def finish(out: Path, pid: str, name: str, kind: str, collision: list, extra: dict | None = None,
           tex_base: int | None = None, lod_targets: list | None = None, problems: list | None = None,
           proxy_voxel: list | None = None, proxy_skip_mat: str | None = None) -> dict:
    """Cap textures, export the LOD chain and write the manifest (status pass)."""
    b = BUDGETS[kind]
    size = c.size_m()
    tex = tex_base or b["texture_px"]
    c.cap_textures(c.TMP_ROOT / "home_tex" / name, base_px=tex, data_px=min(512, tex))
    targets = lod_targets or [b["lod0"], b["lod1"]] + ([b["lod2"]] if b["lod2"] else [])
    tex_px = [max(64, tex >> i) for i in range(len(targets))]
    lods, methods = make_lods(out / name, targets, tex_px, proxy_voxel, proxy_skip_mat)
    problems = list(problems or [])
    for l, t in zip(lods, targets):
        if l["triangles"] > t * 1.15:
            problems.append(f"{Path(l['file']).name}: {l['triangles']} triangles, over the {t} budget")
    ex = {"status": "pass", "lod_distances_m": b["lod_distances_m"], "budget": {k: b[k] for k in ("lod0", "lod1", "lod2", "texture_px")},
          "lod_methods": methods, "lod_texture_px": tex_px, "problems": problems}
    if extra:
        ex.update(extra)
    man = c.write_manifest(out / f"{name}.json", name, pid, kind, size, lods, collision, extra=ex)
    print("MANIFEST", name, json.dumps({k: man[k] for k in ("size_m", "collision")}))
    for l in man["lods"]:
        print("LOD", l["file"], l["triangles"], l["bytes"])
    return man


def write_fail(out: Path, pid: str, name: str, kind: str, reason: str) -> None:
    cr = c.credit(pid)
    data = {"id": name, "kind": kind, "source_id": pid, "status": "fail", "reason": reason, "lods": [], "credit": cr,
            "ai_generated": cr["ai_generated"]}
    (out / f"{name}.json").write_text(json.dumps(data, indent=1, ensure_ascii=False) + "\n", encoding="utf-8", newline="\n")
    for p in out.glob(f"{name}*.glb"):  # never leave a stale GLB beside a FAIL manifest
        p.unlink()


# ------------------------------------------------------------------ original procedural textures (FES1)
# FES1's cane-stalk photo carried a stock-photo watermark, its kolam is a photo of someone's rangoli,
# and its leaf texture comes from a numbered stock model ("10454_Sugarcane_Field_v1"): none of them
# can be shown to be the artist's own. They are replaced with these original drawings.

def _ss_grid(n: int, ss: int = 2):
    """Pixel-centre coordinates in [0, 1] (x right, y down), supersampled ss x ss."""
    m = n * ss
    yy, xx = np.mgrid[0:m, 0:m].astype(np.float32)
    return (xx + 0.5) / m, (yy + 0.5) / m


def _downsample(a, ss: int):
    h, w = a.shape[0] // ss, a.shape[1] // ss
    return a.reshape(h, ss, w, ss, -1).mean((1, 3))


def stalk_texture(w: int = 256, h: int = 512):
    """Purple sugarcane stalk: slate-purple with soft vertical streaks and a pale waxy ring with a
    dark node line every 1/12 of the height (sRGB, rows from the top)."""
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    u, v = (xx + 0.5) / w, (yy + 0.5) / h
    base = np.array([0.33, 0.27, 0.36], dtype=np.float32)
    streak = 0.06 * np.sin(u * 2 * math.pi * 9) + 0.03 * np.sin(u * 2 * math.pi * 23 + 1.3)
    rgb = base[None, None, :] * (1.0 + streak[..., None])
    f = (v * 12.0) % 1.0  # position inside one internode
    wax = np.exp(-((f - 0.12) / 0.06) ** 2)[..., None]
    node = np.exp(-((f - 0.04) / 0.012) ** 2)[..., None]
    rgb = rgb * (1 - 0.55 * wax) + np.array([0.62, 0.60, 0.55]) * 0.55 * wax
    rgb = rgb * (1 - 0.6 * node) + np.array([0.12, 0.10, 0.10]) * 0.6 * node
    out = np.ones((h, w, 4), dtype=np.float32)
    out[..., :3] = np.clip(rgb, 0, 1)
    return out


def leaf_texture(n: int = 512):
    """Sugarcane leaf blades for a UV layout of 14 vertical blades between u = 0.12 and 1 in each
    half of the image: green blades, a pale midrib, darker edges and tips (sRGB, rows from top)."""
    yy, xx = np.mgrid[0:n, 0:n].astype(np.float32)
    u, v = (xx + 0.5) / n, (yy + 0.5) / n
    col = np.clip((u - 0.12) / 0.88, 0, 0.9999) * 14.0
    t = (col % 1.0) - 0.5  # -0.5 .. 0.5 across a blade
    vv = (v * 2.0) % 1.0   # along a blade, one per half
    green = np.array([0.30, 0.43, 0.17], dtype=np.float32)
    edge = np.clip(np.abs(t) * 2.0, 0, 1)[..., None]
    tip = (np.abs(vv - 0.5) * 2.0)[..., None] ** 3
    rgb = green * (1.0 - 0.35 * edge - 0.35 * tip) + 0.03 * np.sin(u * 2 * math.pi * 140)[..., None]
    mid = np.exp(-(t / 0.035) ** 2)[..., None]
    rgb = rgb * (1 - 0.7 * mid) + np.array([0.62, 0.68, 0.45]) * 0.7 * mid
    rgb = np.where((u < 0.12)[..., None], np.array([0.52, 0.48, 0.36]), rgb)
    out = np.ones((n, n, 4), dtype=np.float32)
    out[..., :3] = np.clip(rgb, 0, 1)
    return out


def kolam_texture(n: int):
    """An original pulli kolam for the square floor decal (UV 0..1 over 3.8 m): a red outer band
    between two white rings, eight yellow loops on it, a diamond grid of white dots each circled by
    a white loop inside, on a washed earth disc; transparent outside the ring (alpha 0/1, alpha-tested)."""
    ss = 3
    u, v = _ss_grid(n, ss)
    x, y = u * 2 - 1, v * 2 - 1
    r = np.sqrt(x * x + y * y)
    white = np.array([0.95, 0.94, 0.90], dtype=np.float32)
    red = np.array([0.78, 0.16, 0.10], dtype=np.float32)
    yellow = np.array([0.96, 0.74, 0.12], dtype=np.float32)
    rgb = np.zeros(r.shape + (3,), dtype=np.float32)
    a = np.zeros(r.shape, dtype=np.float32)

    def put(mask, colour):
        rgb[mask] = colour
        a[mask] = 1.0
    put(r < 0.905, np.array([0.50, 0.42, 0.33], dtype=np.float32))  # washed earth floor; hides the dark stove base disc
    put((r > 0.74) & (r < 0.90), red)
    for k in range(8):  # yellow loops on the band, white outline
        cx, cy = 0.82 * math.cos(k * math.pi / 4), 0.82 * math.sin(k * math.pi / 4)
        d = np.sqrt((x - cx) ** 2 + (y - cy) ** 2)
        put(d < 0.085, yellow)
        put(np.abs(d - 0.085) < 0.009, white)
    put(np.abs(r - 0.74) < 0.011, white)
    put(np.abs(r - 0.90) < 0.011, white)
    # Diamond dot grid with a loop round every dot, inside r < 0.62 (the stove covers the middle).
    p, q = (x + y) / math.sqrt(2), (x - y) / math.sqrt(2)
    sp = 0.15
    gp, gq = np.round(p / sp) * sp, np.round(q / sp) * sp
    d = np.sqrt((p - gp) ** 2 + (q - gq) ** 2)
    inside = np.sqrt(gp * gp + gq * gq) < 0.62
    put(inside & (d < 0.016), white)
    put(inside & (np.abs(d - 0.055) < 0.008), white)
    full = np.zeros(r.shape + (4,), dtype=np.float32)
    full[..., :3] = rgb * a[..., None]
    full[..., 3] = a
    out = _downsample(full, ss)
    keep = out[..., 3] >= 0.5
    out[keep, :3] = out[keep, :3] / out[keep, 3:4]  # unpremultiply where the texel stays
    out[~keep, :3] = red * 0.6  # cut texels: a neutral colour for filtering at the edges
    out[..., 3] = keep.astype(np.float32)
    return out


def swap_image(mat_name: str, img) -> int:
    """Point every image node of a material at img. Returns the nodes changed."""
    n = 0
    for nd in bpy.data.materials[mat_name].node_tree.nodes:
        if nd.type == "TEX_IMAGE":
            nd.image = img
            n += 1
    return n


# ------------------------------------------------------------------ the models

def build_HOU1(out: Path, name: str, kind: str) -> dict:
    """Old tiled house with a thinnai and a fenced front yard. The scan-like source is a triangle
    soup (35,565 loose triangles); weld first so decimation keeps the surfaces. Already in metres.
    Far LODs: collapse decimation stalls near 2,560 triangles on the open fence pickets and
    roof-tile cards and tears the walls on the way, and voxel-remeshed stand-ins came out as shards,
    so LOD1 and LOD2 are a block house (walls, hip roof, fence strips with the gate left open)
    measured from the scan, with the scan's colour baked onto it (256 px and 64 px)."""
    state = {}
    info = {"collision_note": "box = roofed house; the yard fence has no proxy, and its far-LOD strips leave the "
                              "gate open (fence_runs_m: x runs for front/back, y runs for left/right, Blender frame)",
            # owner decision H3 (28 Nov 2026): accept the plain block far LOD with an 80 m switch
            "lod_distances_m": [80, 200, 800],
            "lod_distances_note": "LOD1 switch at 80 m instead of the house kind's 40 m: owner-approved 28 Nov 2026 (H3), because LOD1 is a plain block house"}

    def lod0():
        c.reset(); c.import_gltf("HOU1"); c.drop_empties_and_cameras()
        c.apply_transforms()
        c.join(name="House"); c.weld(rel=5e-5)
        # The verandah already faces Blender -Y (glTF +Z): checked on the review sheet, no turn needed.
        c.ground(); c.apply_transforms()
        c.decimate(BUDGETS[kind]["lod0"])

    def block(src, px: int, tag: str):
        """A low block house measured from the scan: walls, hip roof, eave underside and fence strips
        where the scan has fence (gaps of 0.6 m or more, the gate, stay open). The walls and fence
        are baked from the scan with a short cage, the roof with a long one (its tiles curl up well
        above the block's plane); texels no ray reached are filled with the mean of their part."""
        mw = src.matrix_world
        vs = [mw @ v.co for v in src.data.vertices]
        roof = [v for v in vs if v.z > 2.2]
        rx0, rx1 = min(v.x for v in roof), max(v.x for v in roof)
        ry0, ry1 = min(v.y for v in roof), max(v.y for v in roof)
        top = max(v.z for v in vs)
        wall = [v for v in vs if 1.4 < v.z < 2.0 and rx0 + 0.4 < v.x < rx1 - 0.4 and ry0 + 0.4 < v.y < ry1 - 0.4]
        wx0, wx1 = min(v.x for v in wall), max(v.x for v in wall)
        wy0, wy1 = min(v.y for v in wall), max(v.y for v in wall)
        under = sorted(v.z for v in roof if not (wx0 < v.x < wx1 and wy0 < v.y < wy1))
        eave = under[len(under) // 20] if under else 2.4
        ax0, ax1 = min(v.x for v in vs), max(v.x for v in vs)
        ay0, ay1 = min(v.y for v in vs), max(v.y for v in vs)
        parts = {"wall": ([], []), "roof": ([], []), "fence": ([], [])}

        def quad(g, a, b, cc, d):
            verts, faces = parts[g]
            i = len(verts); verts.extend([a, b, cc, d]); faces.append((i, i + 1, i + 2, i + 3))

        def tri(g, a, b, cc):
            verts, faces = parts[g]
            i = len(verts); verts.extend([a, b, cc]); faces.append((i, i + 1, i + 2))

        def box(g, x0, x1, y0, y1, z0, z1, lid=True):
            quad(g, (x0, y0, z0), (x1, y0, z0), (x1, y0, z1), (x0, y0, z1))
            quad(g, (x1, y1, z0), (x0, y1, z0), (x0, y1, z1), (x1, y1, z1))
            quad(g, (x0, y1, z0), (x0, y0, z0), (x0, y0, z1), (x0, y1, z1))
            quad(g, (x1, y0, z0), (x1, y1, z0), (x1, y1, z1), (x1, y0, z1))
            if lid:
                quad(g, (x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1))

        box("wall", wx0, wx1, wy0, wy1, 0.0, eave, lid=False)
        quad("wall", (rx0, ry0, eave), (rx0, ry1, eave), (rx1, ry1, eave), (rx1, ry0, eave))  # eave underside
        mx, my = (rx0 + rx1) / 2, (ry0 + ry1) / 2  # hip roof, ridge along the longer side
        if rx1 - rx0 >= ry1 - ry0:
            h = (ry1 - ry0) / 2
            r0, r1 = (rx0 + h, my, top), (rx1 - h, my, top)
            quad("roof", (rx0, ry0, eave), (rx1, ry0, eave), r1, r0)
            quad("roof", (rx1, ry1, eave), (rx0, ry1, eave), r0, r1)
            tri("roof", (rx0, ry1, eave), (rx0, ry0, eave), r0)
            tri("roof", (rx1, ry0, eave), (rx1, ry1, eave), r1)
        else:
            h = (rx1 - rx0) / 2
            r0, r1 = (mx, ry0 + h, top), (mx, ry1 - h, top)
            quad("roof", (rx1, ry0, eave), (rx1, ry1, eave), r1, r0)
            quad("roof", (rx0, ry1, eave), (rx0, ry0, eave), r0, r1)
            tri("roof", (rx0, ry0, eave), (rx1, ry0, eave), r0)
            tri("roof", (rx1, ry1, eave), (rx0, ry1, eave), r1)
        # Fence runs, side by side, from the scan's points 0.25-1.1 m up near each yard edge (not the house).
        t, step, band = 0.06, 0.1, 0.35
        fp = [v for v in vs if 0.25 < v.z < 1.1 and not (wx0 - 0.15 < v.x < wx1 + 0.15 and wy0 - 0.15 < v.y < wy1 + 0.15)]
        fz = 1.2

        def runs(vals, lo, hi):
            n = max(1, int(math.ceil((hi - lo) / step)))
            occ = np.zeros(n, dtype=int)
            for x in vals:
                occ[min(n - 1, max(0, int((x - lo) / step)))] += 1
            filled = occ >= 2
            out, k = [], 0
            while k < n:
                if not filled[k]:
                    k += 1
                    continue
                j = k
                while True:  # close gaps under 0.6 m (missing pickets), keep wider ones (the gate)
                    nxt = next((m for m in range(j + 1, min(n, j + 7)) if filled[m]), None)
                    if nxt is None:
                        break
                    j = nxt
                if (j - k + 1) * step >= 0.4:
                    out.append((lo + k * step, min(hi, lo + (j + 1) * step)))
                k = j + 1
            return out
        sides = {
            "front": runs([v.x for v in fp if v.y < ay0 + band], ax0, ax1),
            "back": runs([v.x for v in fp if v.y > ay1 - band], ax0, ax1),
            "left": runs([v.y for v in fp if v.x < ax0 + band], ay0, ay1),
            "right": runs([v.y for v in fp if v.x > ax1 - band], ay0, ay1),
        }
        print(f"HOU1 {tag} fence runs (m): " + json.dumps({k: [[round(a, 2), round(b, 2)] for a, b in r] for k, r in sides.items()}))
        for a, b in sides["front"]:
            box("fence", a, b, ay0, ay0 + t, 0.0, fz)
        for a, b in sides["back"]:
            box("fence", a, b, ay1 - t, ay1, 0.0, fz)
        for a, b in sides["left"]:
            box("fence", ax0, ax0 + t, a, b, 0.0, fz)
        for a, b in sides["right"]:
            box("fence", ax1 - t, ax1, a, b, 0.0, fz)
        state["fence_runs"] = {k: [[round(a, 2), round(b, 2)] for a, b in r] for k, r in sides.items()}
        objs = {}
        for g, (verts, faces) in parts.items():
            if not faces:
                continue
            me = bpy.data.meshes.new(f"House_{g}")
            me.from_pydata(verts, [], faces)
            me.validate()
            ob = bpy.data.objects.new(f"House_{g}", me)
            bpy.context.scene.collection.objects.link(ob)
            me.uv_layers.new(name="UVMap")
            objs[g] = ob
        bpy.ops.object.select_all(action="DESELECT")
        for ob in objs.values():
            ob.select_set(True)
        bpy.context.view_layer.objects.active = objs["wall"]
        bpy.ops.object.mode_set(mode="EDIT")  # all parts in one edit: one shared UV layout
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.03, area_weight=0.0)
        bpy.ops.object.mode_set(mode="OBJECT")
        img = bpy.data.images.new(f"house_{tag}", px, px, alpha=False)
        mat = bpy.data.materials.new(f"house_{tag}")
        mat.use_nodes = True
        bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        bsdf.inputs["Roughness"].default_value = 0.9
        tn = mat.node_tree.nodes.new("ShaderNodeTexImage")
        tn.image = img
        mat.node_tree.links.new(tn.outputs["Color"], bsdf.inputs["Base Color"])
        mat.node_tree.nodes.active = tn
        for ob in objs.values():
            ob.data.materials.append(mat)
        scene = bpy.context.scene
        scene.render.engine = "CYCLES"
        scene.cycles.samples = 4
        scene.cycles.device = "CPU"
        first = True
        for g, cage, dist in (("wall", 0.3, 2.0), ("fence", 0.25, 0.8), ("roof", 1.2, 2.6)):
            if g not in objs:
                continue
            bpy.ops.object.select_all(action="DESELECT")
            src.select_set(True)
            objs[g].select_set(True)
            bpy.context.view_layer.objects.active = objs[g]
            bpy.ops.object.bake(type="DIFFUSE", pass_filter={"COLOR"}, use_selected_to_active=True,
                                cage_extrusion=cage, max_ray_distance=dist, margin=2, use_clear=first)
            first = False
        # Fill texels that no ray reached (they bake black) with the mean of their part's hits.
        pix = np.empty(px * px * 4, dtype=np.float32)
        img.pixels.foreach_get(pix)
        pix = pix.reshape(px, px, 4)
        yy, xx = np.mgrid[0:px, 0:px]
        uu, vv = (xx + 0.5) / px, (yy + 0.5) / px
        luma = pix[..., :3].mean(-1)
        fallback = {"wall": (0.62, 0.6, 0.56), "roof": (0.42, 0.26, 0.2), "fence": (0.36, 0.3, 0.24)}
        filled, gains, target = {}, {}, {}
        simg = next((nd.image for m in src.data.materials if m and m.use_nodes
                     for nd in m.node_tree.nodes if nd.type == "TEX_IMAGE" and nd.image), None)
        if simg is not None and src.data.uv_layers.active is not None:
            sw, sh = simg.size
            spx = np.empty(sw * sh * 4, dtype=np.float32)
            simg.pixels.foreach_get(spx)
            spx = spx.reshape(sh, sw, 4)
            suv = src.data.uv_layers.active.data
            acc = {"wall": [], "roof": [], "fence": []}
            nm = mw.to_3x3()
            for poly in src.data.polygons:
                cpos = mw @ poly.center
                nz = (nm @ poly.normal).normalized().z
                if nz > 0.3 and cpos.z > eave:
                    g = "roof"
                elif abs(nz) < 0.3 and 0.3 < cpos.z < eave - 0.2 and wx0 - 0.3 < cpos.x < wx1 + 0.3 and wy0 - 0.3 < cpos.y < wy1 + 0.3:
                    g = "wall"
                elif abs(nz) < 0.4 and 0.2 < cpos.z < 1.2 and not (wx0 - 0.15 < cpos.x < wx1 + 0.15 and wy0 - 0.15 < cpos.y < wy1 + 0.15):
                    g = "fence"
                else:
                    continue
                u = sum(suv[li].uv[0] for li in poly.loop_indices) / poly.loop_total
                v = sum(suv[li].uv[1] for li in poly.loop_indices) / poly.loop_total
                col = spx[min(sh - 1, max(0, int((v % 1.0) * sh))), min(sw - 1, max(0, int((u % 1.0) * sw))), :3]
                acc[g].append((poly.area, col))
            for g, rows in acc.items():
                if len(rows) >= 20:
                    w = np.array([a for a, _ in rows]); cols = np.array([cc for _, cc in rows])
                    target[g] = (cols * w[:, None]).sum(0) / w.sum()
            print(f"HOU1 {tag} scan colour per part (sRGB): " + json.dumps({g: [round(float(x), 3) for x in t] for g, t in target.items()}))
        for g, ob in objs.items():
            mask = np.zeros((px, px), dtype=bool)
            uvl = ob.data.uv_layers["UVMap"].data
            for poly in ob.data.polygons:
                uvs = [tuple(uvl[li].uv) for li in poly.loop_indices]
                for k in range(1, len(uvs) - 1):
                    (x0, y0), (x1, y1), (x2, y2) = uvs[0], uvs[k], uvs[k + 1]
                    den = (y1 - y2) * (x0 - x2) + (x2 - x1) * (y0 - y2)
                    if abs(den) < 1e-12:
                        continue
                    a = ((y1 - y2) * (uu - x2) + (x2 - x1) * (vv - y2)) / den
                    b = ((y2 - y0) * (uu - x2) + (x0 - x2) * (vv - y2)) / den
                    mask |= (a >= -0.02) & (b >= -0.02) & (1 - a - b >= -0.02)
            for _ in range(2):  # cover the island edge texels too
                mask = mask | np.roll(mask, 1, 0) | np.roll(mask, -1, 0) | np.roll(mask, 1, 1) | np.roll(mask, -1, 1)
            hit = mask & (luma > 0.03)
            miss = mask & (luma <= 0.03)
            if hit.sum() > 0.25 * mask.sum():
                mean = pix[hit][:, :3].mean(0)
            else:
                mean = np.array(fallback[g], dtype=np.float32)
            pix[miss, :3] = mean
            filled[g] = round(float(miss.sum()) / max(1, int(mask.sum())), 3)
            # Rays from a flat block catch the scan's undersides, gaps and shadowed recesses, so the
            # bake comes out far darker than the scan reads (the first fix round's roof was almost
            # black). Match each part's mean colour to the scan's own texture sampled on its outward
            # faces (roof: facing up above the eave; walls: upright, within the house; fence: upright,
            # in the yard edge band), keeping the baked detail.
            if g in target:
                cur = pix[mask][:, :3].mean(0)
                gain = np.clip(target[g] / np.maximum(cur, 1e-3), 0.6, 4.0)
                pix[mask, :3] = np.clip(pix[mask, :3] * gain, 0, 1)
                gains[g] = [round(float(x), 2) for x in gain]
        img.pixels.foreach_set(pix.ravel())
        img.update()
        print(f"HOU1 {tag} texels filled (share of each part): {json.dumps(filled)}; colour gains {json.dumps(gains)}")
        state.setdefault("filled", {})[tag] = filled
        state.setdefault("gains", {})[tag] = gains
        return c.join(list(objs.values()), name="House")

    def lod1():
        src = mesh_objs()[0]
        src.name = "House_scan"
        block(src, 256, "lod1")
        bpy.context.scene.collection.objects.unlink(src)  # kept out of the export, kept for LOD2's bake
        state["src"] = src
        info["fence_runs_m"] = state["fence_runs"]
        info["far_lod_texels_filled"] = state["filled"]
        info["far_lod_colour_gains"] = state["gains"]

    def lod2():
        for o in mesh_objs():
            bpy.data.objects.remove(o, do_unlink=True)
        src = state["src"]
        bpy.context.scene.collection.objects.link(src)
        block(src, 64, "lod2")
        bpy.data.objects.remove(src, do_unlink=True)

    return finish_rebuilt(out, "HOU1", name, kind, [lod0, lod1, lod2], lambda: [box_of_verts_above(2.2)],
                          methods=["decimated scan",
                                   "block house (walls, hip roof, fence strips) measured from the scan, colour baked 256 px",
                                   "the same block house, colour baked 64 px"],
                          tex_px=[1024, 256, 64],
                          problems=["LOD1 is a block house (under 150 triangles), much plainer than LOD0, so it switches at "
                                    "80 m, not the house kind's 40 m (owner-approved 28 Nov 2026, H3)"],
                          extra=info)


def build_FUR1(out: Path, name: str, kind: str) -> dict:
    """Traditional wooden cot (centimetres -> metres). Two materials (frame, woven top) baked into one."""
    c.reset(); c.import_gltf("FUR1"); c.drop_empties_and_cameras()
    c.apply_transforms()
    o = c.join(name="Cot")
    c.weld()
    c.scale_to(1.96, "length")
    c.ground(); c.apply_transforms()
    c.decimate(BUDGETS[kind]["lod0"])
    bake_to_one(o, 1024, "cot", roughness=0.7)
    return finish(out, "FUR1", name, kind, [c.collision_box()])


def build_APL1(out: Path, name: str, kind: str) -> dict:
    """Ceiling fan, 1200 mm sweep. Blades and their irons become node 'Blades' with its origin on the
    fan's axis at hub height, so the game can spin it about local Y. The end-cap emblem is painted out."""
    c.reset(); c.import_gltf("APL1"); c.drop_empties_and_cameras()
    paint_circle("Scene_-_Root_baseColor.png", 0.783, 0.845, 0.128)
    paint_circle("Scene_-_Root_metallicRoughness.png", 0.783, 0.845, 0.128)  # the emblem shows in the shine too
    c.apply_transforms()
    parts = separate_loose()
    lo, hi = c.bounds()
    axis = Vector((0.0, 0.0))  # every motor/rod/canopy part is centred on x = y = 0 (exploration run)
    blades, body = [], []
    for o in parts:
        plo, phi = c.bounds([o])
        ctr = Vector(((plo.x + phi.x) / 2, (plo.y + phi.y) / 2))
        (blades if (ctr - axis).length > 3.0 else body).append(o)
    bl = c.join(blades, name="Blades")
    bd = c.join(body, name="Body")
    # Sweep = 2 x the farthest blade vertex from the axis.
    r = max(math.hypot(v.co.x, v.co.y) for v in bl.data.vertices)
    s = 1.2 / (2 * r)
    root = c.make_root()
    root.matrix_world = Matrix.Scale(s, 4) @ root.matrix_world
    bpy.context.view_layer.update()
    c.ground(centre=False); c.apply_transforms()
    for o in (bl, bd):
        c.weld([o])
    # LOD0 to budget, split by share, before setting the pivot.
    c.decimate(BUDGETS[kind]["lod0"])
    blo, bhi = c.bounds([bl])
    hub = Vector((0.0, 0.0, (blo.z + bhi.z) / 2))
    bl.data.transform(Matrix.Translation(-hub))
    bl.location = hub
    _, top = c.bounds()
    coll = [{"shape": "cylinder", "centre": [0.0, round(top.z / 2, 3), 0.0], "radius": 0.6, "height": round(top.z, 3)}]
    return finish(out, "APL1", name, kind, coll, extra={
        "spin_node": "Blades", "spin_axis": [0, 1, 0], "hub_height_m": round(hub.z, 3),
        "mount": "the top of the canopy is the ceiling: place the origin at ceiling height minus size_m.height",
        "sweep_m": 1.2})


def build_WEA1(out: Path, name: str, kind: str) -> dict:
    """Open-face helmet with hanging straps (no brand on the texture: checked on the texsheet)."""
    c.reset(); c.import_gltf("WEA1"); c.drop_empties_and_cameras()
    c.apply_transforms()
    o = c.join(name="Helmet"); c.weld()
    c.orient("-y", kind="prop")
    c.scale_to(0.29, "max")
    c.ground(); c.apply_transforms()
    # The chin-strap buckle hangs 5-7 cm below the shell rim, so grounding on the lowest vertex left
    # the shell hovering. Rest it on the rim instead: the rim is the lowest point of the large
    # connected parts (shell, liner, ear pieces); anything lower (the strap ends) is laid flat on the
    # floor at rim height. Every LOD is decimated from this mesh, so all of them stand the same way.
    co = np.array([tuple(v.co) for v in o.data.vertices])
    bm = bmesh.new(); bm.from_mesh(o.data); bm.verts.ensure_lookup_table()
    seen, rim = set(), None
    for v in bm.verts:
        if v.index in seen:
            continue
        stack, part = [v], []
        seen.add(v.index)
        while stack:
            x = stack.pop(); part.append(x.index)
            for e in x.link_edges:
                w = e.other_vert(x)
                if w.index not in seen:
                    seen.add(w.index); stack.append(w)
        if len(part) >= 150:
            z = float(co[part, 2].min())
            rim = z if rim is None else min(rim, z)
    bm.free()
    low = co[:, 2] < rim
    co[low, 2] = rim
    o.data.vertices.foreach_set("co", co.ravel())
    o.data.update()
    print(f"WEA1 rim at {rim:.3f} m; {int(low.sum())} strap vertices laid flat")
    c.ground(); c.apply_transforms()
    return finish(out, "WEA1", name, kind, [c.collision_box()],
                  extra={"grounding": f"rests on the shell rim; the hanging strap ends ({int(low.sum())} vertices) are laid flat on the floor"})


def build_TMP1(out: Path, name: str, kind: str) -> dict:
    """Four-tier standing brass oil lamp (kuthu vilakku style) with lotus trays; the source's cotton
    wicks do not survive the small_prop budget (owner decision H2, 28 Nov 2026: downloaded again and built). The source is 1.5 M triangles in
    14 chunks split at 65k vertices, already in metres (1.18 m tall, about real size for a floor
    lamp): weld the chunk seams, then collapse straight to the small_prop budget. One material, the
    4k base colour capped to the kind's 256 px; the source's clearcoat is dropped (Godot's
    Compatibility renderer has none; glb_postfix strips the extension Blender still writes) and a moderate roughness gives the brass some sheen.
    No lettering or marks (texture sheet checked). Round, so the front is arbitrary (+Z)."""
    if not (c.pick_dir("TMP1") / "source.json").exists():
        raise FileNotFoundError("TMP1 not downloaded: no D:/chennai-asset-cache/TMP1/model.zip, nothing unpacked")
    c.reset(); c.import_gltf("TMP1"); c.drop_empties_and_cameras()
    c.apply_transforms()
    c.join(name="BrassLamp"); c.weld(rel=5e-5)
    for m in bpy.data.materials:
        b = next((n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None) if m.use_nodes else None
        if b is None:
            continue
        for sock in ("Coat Weight", "Clearcoat"):
            if sock in b.inputs:
                b.inputs[sock].default_value = 0.0
        b.inputs["Roughness"].default_value = TMP1_CONF["roughness"]
        b.inputs["Metallic"].default_value = 0.0
    c.orient("-y", kind="prop")
    c.scale_to(TMP1_CONF["height_m"], "height")
    c.ground(); c.apply_transforms()
    man = finish(out, "TMP1", name, kind, [c.collision_cylinder()], problems=TMP1_CONF["problems"],
                 extra={"notes": "Four-tier standing brass oil lamp with lotus-edged trays. The source's cotton wicks are lost at "
                                 "this budget, so the model has no wick or flame points: a game feature that lights it places "
                                 "its own flames on the tray rims. Owner decision H2, 28 Nov 2026."})
    # Blender exports KHR_materials_clearcoat even at Coat Weight 0 (its coat roughness), and the
    # decimated LOD1 lost the flat foot (its lowest point rose 1.8 cm): strip the extension and
    # stand every LOD on y = 0 in the written files.
    for lod in man["lods"]:
        print("TMP1 postfix", lod["file"], glb_postfix(out / lod["file"], strip_ext=("KHR_materials_clearcoat",), ground=True))
        lod["bytes"] = (out / lod["file"]).stat().st_size
    (out / f"{name}.json").write_text(json.dumps(man, indent=1, ensure_ascii=False) + "\n", encoding="utf-8", newline="\n")
    return man


def glb_postfix(path: Path, strip_ext: tuple = (), ground: bool = False) -> dict:
    """Edit a written static GLB without Blender: drop the named material extensions (and their
    extensionsUsed/Required entries) and, with ground, shift every POSITION so the lowest vertex is
    at y = 0 (accessor min/max updated). Nodes must carry no transform. Returns what changed."""
    import struct
    doc, binary = c.read_glb(Path(path))
    binary = bytearray(binary)
    done = {"stripped": [], "moved_y_m": 0.0}
    for m in doc.get("materials", []):
        for e in strip_ext:
            if e in m.get("extensions", {}):
                del m["extensions"][e]
                done["stripped"].append(f"{m.get('name')}:{e}")
        if "extensions" in m and not m["extensions"]:
            del m["extensions"]
    for key in ("extensionsUsed", "extensionsRequired"):
        if key in doc:
            doc[key] = [e for e in doc[key] if e not in strip_ext]
            if not doc[key]:
                del doc[key]
    if ground:
        for nd in doc.get("nodes", []):
            if "mesh" in nd and any(k in nd for k in ("matrix", "rotation", "scale", "translation")):
                raise ValueError(f"{Path(path).name}: node {nd.get('name')} has a transform")
        accs = sorted({p["attributes"]["POSITION"] for me in doc["meshes"] for p in me["primitives"]})
        low = min(doc["accessors"][i]["min"][1] for i in accs)
        for i in accs:
            a = doc["accessors"][i]
            v = doc["bufferViews"][a["bufferView"]]
            if v.get("byteStride", 12) != 12 or a["componentType"] != 5126:
                raise ValueError(f"{Path(path).name}: unexpected POSITION layout")
            off = v.get("byteOffset", 0) + a.get("byteOffset", 0)
            for k in range(a["count"]):
                o = off + k * 12 + 4
                binary[o:o + 4] = struct.pack("<f", struct.unpack_from("<f", binary, o)[0] - low)
            a["min"][1] -= low
            a["max"][1] -= low
        done["moved_y_m"] = round(-low, 4)
    jbytes = c._pad4(json.dumps(doc, separators=(",", ":")).encode("utf-8"), b" ")
    bbytes = c._pad4(bytes(binary))
    total = 12 + 8 + len(jbytes) + 8 + len(bbytes)
    Path(path).write_bytes(struct.pack("<4sII", b"glTF", 2, total) + struct.pack("<II", len(jbytes), 0x4E4F534A) + jbytes
                           + struct.pack("<II", len(bbytes), 0x004E4942) + bbytes)
    return done


TMP1_CONF = {"height_m": 1.18, "roughness": 0.55,
             # what the review sheets showed (small_prop 800 / 200 triangles from a 1.5 M source)
             "problems": ["weak: at 800 triangles the 40 cotton wicks are gone, the turned column is faceted and the 256 px "
                          "brass texture looks mottled on the collapsed UVs; LOD1 (200) trays read as twisted star shapes, fine past 12 m"]}


def build_FES1(out: Path, name: str, kind: str) -> dict:
    """Pongal pot on a brick stove with four sugarcanes over a kolam. The canes are rigged (4 x 9
    bones, no actions): the rest pose is baked and the armatures dropped. Roots below the kolam are
    cut off; the stock-photo watermark on the cane-stalk texture is covered with the same photo.
    Every LOD is rebuilt from the source with per-part budgets (decimating the joined LOD0 deleted
    the pot; a voxel stand-in lost the canes), then baked to one texture. The kolam keeps its own
    alpha-tested material (its corners are transparent) and is left out of LOD2.
    The cane-stalk, cane-leaf and kolam textures are replaced with original drawings (see the
    procedural textures above). Status needs_owner: the leaf meshes carry a numbered stock-model
    material name and the stalk texture was a watermarked stock photo, so the provenance of the cane
    geometry cannot be confirmed from here."""
    base = {"10454_Sugarcane_Field_v1.002": 200, "bofy": 280, "root.001": 20, "material": 1100, "form": 300, "stow": 300}
    factors = [1.0, 0.25, 0.05]
    bake_px = [1024, 512, 256]
    kolam_px = [256, 128, 0]

    def prep(i: int):
        c.reset(); c.import_gltf("FES1"); c.drop_empties_and_cameras()
        # Original textures instead of the stock photo (stalks), the stock-model leaf texture and the
        # photographed rangoli (kolam); each LOD draws its kolam at its own size.
        swap_image("bofy", new_image("cane_stalk", stalk_texture(), alpha=False))
        swap_image("10454_Sugarcane_Field_v1.002", new_image("cane_leaf", leaf_texture(), alpha=False))
        if kolam_px[i]:
            swap_image("kolam", new_image(f"kolam_lod{i}" if i else "kolam", kolam_texture(kolam_px[i]), alpha=True))
        c.delete_matching(r"^Icosphere")
        for o in mesh_objs():
            for m in list(o.modifiers):
                if m.type == "ARMATURE":
                    bpy.context.view_layer.objects.active = o
                    bpy.ops.object.modifier_apply(modifier=m.name)
        for a in [o for o in bpy.context.scene.objects if o.type == "ARMATURE"]:
            for ch in list(a.children):
                mw = ch.matrix_world.copy(); ch.parent = None; ch.matrix_world = mw
            bpy.data.objects.remove(a, do_unlink=True)
        c.apply_transforms()
        kolam = next(o for o in mesh_objs() if o.data.materials and o.data.materials[0] and o.data.materials[0].name == "kolam")
        clip_below(c.bounds([kolam])[1].z - 0.002)
        kb = next(n for n in kolam.data.materials[0].node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        kb.inputs["Roughness"].default_value = 1.0
        c.scale_to(2.0, "height")
        c.ground(); c.apply_transforms()
        if i == 2:  # a 2-triangle decal is not worth its own draw call past 100 m
            bpy.data.objects.remove(kolam, do_unlink=True)
            kolam = None
        stalk_mat = None
        if i > 0:  # flat stalk colour for the fitted tubes
            # The photo's mean is dominated by the bright field behind the canes; this dark slate
            # (linear) matches the stalks on the LOD0 review sheet.
            stalk_mat = simple_material("stalk", (0.10, 0.10, 0.14, 1.0), 0.6)
        for o in mesh_objs():
            mn = o.data.materials[0].name if o.data.materials and o.data.materials[0] else ""
            if i == 2 and mn in ("wood", "root.001"):  # firewood and cane roots vanish past 100 m
                bpy.data.objects.remove(o, do_unlink=True)
                continue
            if mn == "bofy" and stalk_mat is not None:
                fit_tube(o, 8 if i == 1 else 3, 5 if i == 1 else 3, stalk_mat)
                print(f"FES1 LOD{i} part {o.name} stalk tube {c.tri_count([o])}")
                continue
            c.weld([o])  # unwelded triangles fall apart under collapse decimation
            if mn in base:
                t = max(4, int(base[mn] * factors[i]))
                decimate_obj(o, t)
                if c.tri_count([o]) > t * 1.3:  # many loose cards stall collapse decimation: thin them
                    keep_largest_parts(o, t)
            print(f"FES1 LOD{i} part {o.name} {mn} {c.tri_count([o])}")
        o = c.join([m for m in mesh_objs() if m is not kolam], name="PongalSet")
        bake_to_one(o, bake_px[i], f"pongal_set_lod{i}" if i else "pongal_set", roughness=0.85, pack=True)
        if kolam is not None:
            c.join([o, kolam], name="PongalSet")

    def coll():
        cy = c.collision_cylinder()
        cy["radius"] = 0.30
        return [cy]

    return finish_rebuilt(out, "FES1", name, kind, [lambda: prep(0), lambda: prep(1), lambda: prep(2)], coll,
                          methods=["per-part decimation, baked", "per-part decimation x0.25, stalks as fitted tubes, baked",
                                   "per-part decimation x0.05, baked; no kolam, firewood or roots"],
                          tex_px=[1024, 512, 256],
                          extra={"rig": "rest pose baked; armatures removed (no actions in the source)",
                                 "status": "needs_owner",
                                 "reason": "licence doubt, owner to decide: the source's cane-stalk texture was a stock photo "
                                           "with a watermark (Chinese text, phone number), its kolam a photo of a real rangoli, "
                                           "and the cane leaves use a material named after a numbered stock model "
                                           "('10454_Sugarcane_Field_v1', Free3D-style naming, usually personal-use only). The three "
                                           "textures are replaced with original drawings here, but the cane geometry may come "
                                           "from that stock model; ask the artist or accept the risk before use",
                                 "replaced_textures": ["bofy (cane stalk) -> procedural stalk 256x512",
                                                       "10454_Sugarcane_Field_v1.002 (leaf) -> procedural leaf 512",
                                                       "kolam -> original pulli kolam, 256 px LOD0 / 128 px LOD1"]},
                          problems=["LOD0 and LOD1 have two materials: the baked set and the alpha-tested kolam floor decal",
                                    "needs the owner's licence decision (see reason)"])


def build_PLY1(out: Path, name: str, kind: str) -> dict:
    """Used cricket bat photoscan, standing on its toe. One sticker remnant painted out."""
    c.reset(); c.import_gltf("PLY1"); c.drop_empties_and_cameras()
    c.paint_rect("bat_1_texture_baseColor.jpeg", (0.425, 0.748, 0.512, 0.797), mode="border")
    c.apply_transforms()
    c.join(name="Bat"); c.weld()
    c.orient("+x", kind="prop")
    c.ground(); c.apply_transforms()
    return finish(out, "PLY1", name, kind, [c.collision_box()])


def build_TEA1(out: Path, name: str, kind: str) -> dict:
    """Chai glass with tea. Backdrop and the condensation shell dropped; glass (alpha blended) and
    tea (opaque) are two materials, no textures. Scaled to a 90 mm cutting-chai glass."""
    c.reset(); c.import_gltf("TEA1"); c.drop_empties_and_cameras()
    c.delete_matching(r"Background|Condensation", by="material")
    c.apply_transforms()
    glass = simple_material("glass", (0.86, 0.92, 0.9, 1.0), 0.05, alpha=0.28)
    tea = simple_material("tea", (0.723, 0.321, 0.1, 1.0), 0.15)
    budget = {"Glass": 420, "Material": 60, "Liquid": 220}
    for o in mesh_objs():
        mn = o.data.materials[0].name if o.data.materials and o.data.materials[0] else ""
        c.weld([o])
        decimate_obj(o, budget.get(mn, 100))
        o.data.materials.clear()
        o.data.materials.append(tea if mn == "Liquid" else glass)
    c.join(name="ChaiGlass")
    c.scale_to(0.09, "height")
    c.ground(); c.apply_transforms()
    return finish(out, "TEA1", name, kind, [c.collision_cylinder()],
                  problems=["two materials (alpha-blended glass + tea): transparency needs its own material"])


def build_SNK1(out: Path, name: str, kind: str) -> dict:
    """Two samosas on a plate (phone scan, 160k triangles in 1,033 fragments): weld, decimate hard."""
    c.reset(); c.import_gltf("SNK1"); c.drop_empties_and_cameras()
    c.apply_transforms()
    c.join(name="Samosas"); c.weld(rel=4e-4)
    c.scale_to(0.075, "height")
    c.ground(); c.apply_transforms()
    # The phone-scan export is an unlit (emission) material, which the glTF exporter writes as
    # KHR_materials_unlit and Godot imports unshaded (no sun, no shadow, glows at night): rebuild it
    # as a plain lit PBR material with the same colour texture.
    to_pbr(roughness=0.8)
    return finish(out, "SNK1", name, kind, [c.collision_box()],
                  extra={"material": "lit PBR (roughness 0.8); the source's unlit scan material was replaced"})


def build_TIF1(out: Path, name: str, kind: str) -> dict:
    """Five idlis, sambar and two chutneys on a banana leaf. Table and duplicated idli and bowl
    meshes (same place, second material) dropped; parts decimated to set budgets; baked to one
    256 px material (the food budget) on a packed UV layout.
    The two small chutney bowls are open shells that stall at 416 triangles under collapse
    decimation, and a voxel remesh closes them over their chutney; they are rebuilt as fitted lathe
    bowls (terracotta and white) with a disc of their chutney (coconut and green, the source's own
    colours). The source's leaf texture is a saturated lime green; it is graded in linear light to
    the darker banana-leaf green of the artist's preview."""
    c.reset(); c.import_gltf("TIF1"); c.drop_empties_and_cameras()
    c.delete_matching(r"^Plane_Material\.026|^Sphere\.008_|^Sphere\.009_|^Circle\.002_")
    c.apply_transforms()
    grade_image("Material.002_baseColor.jpeg", (0.42, 0.33, 0.62))  # mean sRGB (0.34, 0.76, 0.17) -> about (0.23, 0.46, 0.13)
    mid = next(nd for nd in bpy.data.materials["Material.001"].node_tree.nodes if nd.type == "BSDF_PRINCIPLED")
    mid.inputs["Base Color"].default_value = (0.36, 0.40, 0.05, 1.0)  # the yellow midrib, toned with the leaf
    img = bpy.data.images["Material.020_baseColor.jpeg"]
    pxs = np.empty(img.size[0] * img.size[1] * 4, dtype=np.float32)
    img.pixels.foreach_get(pxs)
    srgb = pxs.reshape(-1, 4)[:, :3].mean(0)  # image pixels are sRGB; Base Color wants linear
    terracotta = tuple(float(((v + 0.055) / 1.055) ** 2.4) for v in srgb) + (1.0,)

    def flat_of(mn):
        b = next(nd for nd in bpy.data.materials[mn].node_tree.nodes if nd.type == "BSDF_PRINCIPLED")
        return tuple(b.inputs["Base Color"].default_value)

    bowls = []  # (object prefix, bowl material, chutney material name)
    for prefix, bowl_mat, fill in (("Sphere.010_", simple_material("bowl_terracotta", terracotta, 0.9), "Material.021"),
                                   ("Sphere.007_", simple_material("bowl_white", (0.8, 0.8, 0.8, 1.0), 0.5), "Material.024")):
        grp = [o for o in mesh_objs() if o.name.startswith(prefix)]
        shell = next(o for o in grp if o.data.materials[0].name in ("Material.020", "Material.023"))
        disc = next(o for o in grp if o.data.materials[0].name == fill)
        lo, hi = c.bounds([shell])
        fz = c.bounds([disc])[1].z
        fill_mat = simple_material(f"chutney_{fill}", flat_of(fill), 0.7)
        for o in grp:  # shell, chutney disc and the hidden inner sphere (black / red, under the chutney)
            bpy.data.objects.remove(o, do_unlink=True)
        bowls.append(lathe_bowl(f"bowl_{prefix}", tuple(lo), tuple(hi), 8, bowl_mat, fill_mat, fz))
    per_mat = {"Material.004": 64, "Material.016": 64, "Material.006": 48, "Material.005": 16}
    for o in mesh_objs():
        if o in bowls:
            continue
        mn = o.data.materials[0].name if o.data.materials and o.data.materials[0] else ""
        c.weld([o])
        if mn in per_mat:
            decimate_obj(o, per_mat[mn])
    o = c.join(name="IdliLeaf")
    c.scale_to(0.45, "max")
    c.ground(); c.apply_transforms()
    bake_to_one(o, 256, "idli_leaf", roughness=0.75, pack=True)
    return finish(out, "TIF1", name, kind, [c.collision_box()], proxy_voxel=[None, 0.006],
                  extra={"colour": "leaf texture graded from lime to banana-leaf green (linear x0.42/0.33/0.62)",
                         "bowls": "sambar bowl from the source; coconut and green chutney bowls rebuilt as lathe bowls with the source's colours"})


# ------------------------------------------------------------------ driver

def write_index(out: Path) -> None:
    rows = []
    for pid, (name, kind) in MODELS.items():
        p = out / f"{name}.json"
        if not p.exists():
            rows.append({"id": name, "source_id": pid, "kind": kind, "status": "not built"})
            continue
        m = json.loads(p.read_text(encoding="utf-8"))
        rows.append({"id": name, "source_id": pid, "kind": kind, "status": m.get("status", "pass"),
                     "reason": m.get("reason", ""), "ai_generated": m.get("ai_generated", False),
                     "files": [l["file"] for l in m.get("lods", [])],
                     "triangles": [l["triangles"] for l in m.get("lods", [])],
                     "bytes": sum(l["bytes"] for l in m.get("lods", [])), "size_m": m.get("size_m"),
                     "problems": m.get("problems", [])})
    data = {"batch": "home", "about": "Batch 5: homes, food, culture, games. Built by tools/blender/real/home.py; review only, not wired into the game.",
            "models": rows}
    (out / "index.json").write_text(json.dumps(data, indent=1, ensure_ascii=False) + "\n", encoding="utf-8", newline="\n")


def fill_texture_px(out: Path) -> int:
    """Plain Python with Pillow: put each texture's pixel size (px) into every manifest's
    lods[].textures (Blender's Python has no Pillow, so the build cannot read them), then rewrite
    index.json. Returns the manifests updated."""
    n = 0
    for p in sorted(out.glob("*.json")):
        if p.name == "index.json":
            continue
        m = json.loads(p.read_text(encoding="utf-8"))
        if not m.get("lods"):
            continue
        for lod in m["lods"]:
            lod["textures"] = c.glb_info(out / lod["file"])["textures"]
            missing = [t["name"] for t in lod["textures"] if "px" not in t]
            if missing:
                raise RuntimeError(f"{lod['file']}: no pixel size for {missing} (is Pillow installed?)")
        p.write_text(json.dumps(m, indent=1, ensure_ascii=False) + "\n", encoding="utf-8", newline="\n")
        n += 1
    write_index(out)
    return n


def main() -> None:
    if not c.IN_BLENDER:  # python -I home.py fill-px [out_dir]
        args = sys.argv[1:]
        if args[:1] != ["fill-px"]:
            print(__doc__)
            sys.exit(2)
        out = Path(args[1]) if len(args) > 1 else DEFAULT_OUT
        print("fill-px: manifests updated", fill_texture_px(out))
        return
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out = Path(args[0]) if args and not args[0] in MODELS else DEFAULT_OUT
    ids = [a for a in args if a in MODELS] or list(MODELS)
    out.mkdir(parents=True, exist_ok=True)
    for pid in ids:
        name, kind = MODELS[pid]
        try:
            globals()[f"build_{pid}"](out, name, kind)
            print("BUILD_OK", pid, name)
        except Exception as e:  # noqa: BLE001 - one model failing must not stop the batch
            traceback.print_exc()
            write_fail(out, pid, name, kind, f"{type(e).__name__}: {e}")
            print("BUILD_FAIL", pid, name, e)
    write_index(out)
    import subprocess  # texture sizes need Pillow: the system Python fills them in
    res = subprocess.run([c.system_python(), "-I", str(Path(__file__).resolve()), "fill-px", str(out)],
                         capture_output=True, text=True, timeout=600)
    print(res.stdout.strip(), res.stderr[-2000:].strip())


if __name__ == "__main__":
    main()
