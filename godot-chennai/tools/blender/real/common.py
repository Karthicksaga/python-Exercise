"""Shared helpers for building the Sketchfab picks into phone-ready GLBs (Blender 5.3, headless).

Two ways to run it (see README.md in this folder):

In Blender (import it from a batch build script, or use the CLI):
    blender -b --factory-startup --python tools/blender/real/common.py -- inspect D:/chennai-asset-src/L1 [--json out.json]

In the system Python (needs Pillow; Blender 5.3 ships without it):
    python -I tools/blender/real/common.py texsheet D:/chennai-asset-src/L1 D:/tmp-build/sheets/L1.png [--tile 384]
    python -I tools/blender/real/common.py repack <file.glb> [...]
    python -I tools/blender/real/common.py glbinfo <file.glb> [...]

`inspect` lists objects, materials and textures with triangle counts and bounds as JSON.
`texsheet` writes every texture of a model (glTF folder, .gltf or .glb) into one labelled
contact sheet, so a batch agent can look for logos, lettering, number plates and faces.
`repack` re-encodes the images inside a GLB with Pillow (Godot 4.7 cannot decode the JPEGs
Blender 5.3 writes, G-576). `glbinfo` prints triangles per mesh, textures and size of a GLB.

Frames: Blender is Z up; the glTF exporter (export_yup) writes Blender +Y as glTF -Z, which is
Godot's forward (-Z). So orient(kind="vehicle") turns the model's front to Blender +Y (Godot -Z,
like docs/vehicles.md) and orient(kind="prop") turns its front to Blender -Y (glTF +Z, like the
cast and the animals). Manifests use the glTF / Godot frame (Y up, metres).
"""
from __future__ import annotations

import io
import json
import math
import os
import re
import shutil
import struct
import subprocess
import sys
from pathlib import Path

try:  # Blender
    import bmesh
    import bpy
    import numpy as np
    from mathutils import Matrix, Vector
    IN_BLENDER = True
except ImportError:  # plain Python: only the GLB and Pillow helpers below are available
    IN_BLENDER = False

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[2]
SRC_ROOT = Path(os.environ.get("CHENNAI_ASSET_SRC", "D:/chennai-asset-src"))
PICKS = REPO / "tools" / "assets" / "sketchfab_picks.json"
TMP_ROOT = Path(os.environ.get("CHENNAI_BUILD_TMP", "D:/tmp-build"))


# =============================================================== GLB helpers (no Blender needed)

def read_glb(path: Path) -> tuple[dict, bytes]:
    raw = Path(path).read_bytes()
    magic, version, _ = struct.unpack("<4sII", raw[:12])
    if magic != b"glTF" or version != 2:
        raise ValueError(f"{path}: not a glTF 2 binary")
    jlen = struct.unpack("<I", raw[12:16])[0]
    doc = json.loads(raw[20:20 + jlen])
    pos = 20 + jlen
    binary = b""
    if pos + 8 <= len(raw):
        blen = struct.unpack("<I", raw[pos:pos + 4])[0]
        binary = raw[pos + 8:pos + 8 + blen]
    return doc, binary


def _pad4(b: bytes, fill: bytes = b"\x00") -> bytes:
    return b + fill * ((4 - len(b) % 4) % 4)


def glb_info(path: Path) -> dict:
    """Triangles per mesh (all primitives), total triangles, textures and bytes of a GLB."""
    doc, binary = read_glb(path)
    acc = doc.get("accessors", [])
    meshes = {}
    total = 0
    for i, m in enumerate(doc.get("meshes", [])):
        t = 0
        for pr in m.get("primitives", []):
            if pr.get("mode", 4) != 4:
                continue
            if "indices" in pr:
                t += acc[pr["indices"]]["count"] // 3
            else:
                t += acc[pr["attributes"]["POSITION"]]["count"] // 3
        # A mesh used by several nodes is drawn several times.
        uses = sum(1 for n in doc.get("nodes", []) if n.get("mesh") == i) or 1
        meshes[m.get("name", f"mesh{i}")] = {"triangles": t, "instances": uses}
        total += t * uses
    textures = []
    views = doc.get("bufferViews", [])
    for im in doc.get("images", []):
        entry = {"name": im.get("name", ""), "mime": im.get("mimeType", "")}
        if "bufferView" in im:
            v = views[im["bufferView"]]
            data = binary[v.get("byteOffset", 0):v.get("byteOffset", 0) + v["byteLength"]]
            entry["bytes"] = len(data)
            try:
                from PIL import Image
                with Image.open(io.BytesIO(data)) as pim:
                    entry["px"] = list(pim.size)
            except Exception:  # noqa: BLE001 - Pillow missing (Blender) or unreadable image
                pass
        textures.append(entry)
    return {"file": str(path), "bytes": Path(path).stat().st_size, "triangles": total, "meshes": meshes,
            "materials": [m.get("name", "") for m in doc.get("materials", [])], "textures": textures,
            "animations": [a.get("name", "") for a in doc.get("animations", [])],
            "skins": len(doc.get("skins", []))}


def _encode_image(data: bytes) -> tuple[bytes, str]:
    from PIL import Image
    im = Image.open(io.BytesIO(data))
    im.load()
    if im.mode in ("RGBA", "LA", "PA") or (im.mode == "P" and "transparency" in im.info):
        rgba = im.convert("RGBA")
        if rgba.getchannel("A").getextrema()[0] < 250:
            out = io.BytesIO(); rgba.save(out, "PNG", optimize=True)
            return out.getvalue(), "image/png"
        im = rgba.convert("RGB")
    if im.mode not in ("RGB", "L"):
        im = im.convert("RGB")
    out = io.BytesIO(); im.save(out, "JPEG", quality=85, optimize=True, progressive=False)
    return out.getvalue(), "image/jpeg"


def repack_glb(path: Path) -> dict:
    """Re-encode every embedded image with Pillow (baseline JPEG q85, or PNG when it has real alpha)."""
    path = Path(path)
    doc, binary = read_glb(path)
    before = path.stat().st_size
    views = doc.get("bufferViews", [])
    image_views = {im["bufferView"]: i for i, im in enumerate(doc.get("images", [])) if "bufferView" in im}
    new_bin = bytearray()
    for vi, v in enumerate(views):
        data = binary[v.get("byteOffset", 0):v.get("byteOffset", 0) + v["byteLength"]]
        if vi in image_views:
            data, mime = _encode_image(data)
            doc["images"][image_views[vi]]["mimeType"] = mime
        while len(new_bin) % 4:
            new_bin.append(0)
        v["byteOffset"] = len(new_bin)
        v["byteLength"] = len(data)
        new_bin += data
    if doc.get("buffers"):
        doc["buffers"][0]["byteLength"] = len(new_bin)
    jbytes = _pad4(json.dumps(doc, separators=(",", ":")).encode("utf-8"), b" ")
    bbytes = _pad4(bytes(new_bin))
    total = 12 + 8 + len(jbytes) + 8 + len(bbytes)
    out = struct.pack("<4sII", b"glTF", 2, total) + struct.pack("<II", len(jbytes), 0x4E4F534A) + jbytes \
        + struct.pack("<II", len(bbytes), 0x004E4942) + bbytes
    path.write_bytes(out)
    return {"file": path.name, "images": len(image_views), "kb_before": before // 1024, "kb_after": len(out) // 1024}


def _model_images(model: Path) -> list[tuple[str, bytes]]:
    """(label, encoded bytes) for every image of a glTF folder, .gltf or .glb."""
    model = Path(model)
    if model.is_dir():
        found = sorted(model.rglob("*.gltf")) + sorted(model.rglob("*.glb"))
        if not found:
            raise FileNotFoundError(f"no .gltf or .glb in {model}")
        model = found[0]
    out = []
    if model.suffix.lower() == ".glb":
        doc, binary = read_glb(model)
        views = doc.get("bufferViews", [])
        for i, im in enumerate(doc.get("images", [])):
            if "bufferView" in im:
                v = views[im["bufferView"]]
                out.append((im.get("name") or f"image{i}", binary[v.get("byteOffset", 0):v.get("byteOffset", 0) + v["byteLength"]]))
        return out
    doc = json.loads(model.read_text(encoding="utf-8"))
    base = model.parent.resolve()
    for i, im in enumerate(doc.get("images", [])):
        uri = im.get("uri", "")
        if not uri or uri.startswith("data:"):
            continue
        from urllib.parse import unquote
        p = (base / unquote(uri)).resolve()
        if base not in p.parents or not p.exists():  # untrusted archive: never read outside it
            continue
        out.append((p.name, p.read_bytes()))
    return out


def texsheet(model: Path, out_png: Path, tile: int = 384) -> dict:
    """Contact sheet of all textures, each with its name and pixel size, so logos can be spotted."""
    from PIL import Image, ImageDraw
    imgs = []
    for label, data in _model_images(model):
        try:
            im = Image.open(io.BytesIO(data)); im.load()
            imgs.append((label, im.size, im.convert("RGB")))
        except Exception as e:  # noqa: BLE001 - list unreadable textures too
            imgs.append((f"{label} (unreadable: {e})", (0, 0), Image.new("RGB", (8, 8), (255, 0, 255))))
    cols = max(1, min(4, math.ceil(math.sqrt(len(imgs) or 1))))
    rows = max(1, math.ceil(len(imgs) / cols))
    head = 22
    sheet = Image.new("RGB", (cols * tile, rows * (tile + head)), (40, 40, 40))
    draw = ImageDraw.Draw(sheet)
    for i, (label, size, im) in enumerate(imgs):
        x, y = (i % cols) * tile, (i // cols) * (tile + head)
        th = im.copy(); th.thumbnail((tile - 4, tile - 4))
        sheet.paste(th, (x + 2, y + head + 2))
        tw, tht = th.size
        for k in range(1, 10):  # 10 % grid so paint_rect fractions can be read off
            gx = x + 2 + tw * k // 10; gy = y + head + 2 + tht * k // 10
            col = (0, 255, 255) if k == 5 else (0, 160, 160)
            for yy in range(y + head + 2, y + head + 2 + tht, 3):
                sheet.putpixel((gx, yy), col)
            for xx in range(x + 2, x + 2 + tw, 3):
                sheet.putpixel((xx, gy), col)
        draw.text((x + 4, y + 4), f"{i}: {label[:40]} {size[0]}x{size[1]}", fill=(255, 255, 0))
    out_png = Path(out_png)
    out_png.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(out_png)
    return {"sheet": str(out_png), "textures": [{"index": i, "name": l, "px": list(s)} for i, (l, s, _) in enumerate(imgs)]}


def system_python() -> str:
    """The Python with Pillow (Blender's own Python has none). Override with CHENNAI_PYTHON."""
    env = os.environ.get("CHENNAI_PYTHON")
    if env:
        return env
    for name in ("python", "python3", "py"):
        p = shutil.which(name)
        if p and "blender" not in p.lower():
            return p
    raise RuntimeError("no system Python found; set CHENNAI_PYTHON to a Python with Pillow")


def run_plain(*args: str) -> str:
    """Run this file's plain-Python mode (repack, glbinfo, texsheet) from inside Blender."""
    res = subprocess.run([system_python(), "-I", str(Path(__file__).resolve()), *args],
                         capture_output=True, text=True, timeout=600)
    if res.returncode != 0:
        raise RuntimeError(f"{args[0]} failed: {res.stderr[-2000:]}")
    return res.stdout


# =============================================================== pick data

def pick_dir(pick_id: str) -> Path:
    return SRC_ROOT / pick_id


def find_gltf(pick_id_or_path: str | Path) -> Path:
    p = Path(pick_id_or_path)
    if not p.exists():
        p = pick_dir(str(pick_id_or_path))
    if p.is_file():
        return p
    found = sorted(p.rglob("*.gltf")) + sorted(p.rglob("*.glb"))
    if not found:
        raise FileNotFoundError(f"no glTF in {p} (run tools/assets/unpack_picks.py)")
    return found[0]


def credit(pick_id: str) -> dict:
    """Credit block for the manifest and LICENSES.md, from source.json and sketchfab_picks.json."""
    picks = json.loads(PICKS.read_text(encoding="utf-8"))["picks"]
    pick = picks.get(pick_id, {})
    src = {}
    sj = pick_dir(pick_id) / "source.json"
    if sj.exists():
        src = json.loads(sj.read_text(encoding="utf-8"))
    return {"source_id": pick_id, "name": src.get("name", pick.get("name")), "artist": src.get("artist", pick.get("artist")),
            "artist_url": src.get("artist_url"), "licence": src.get("licence"), "licence_url": src.get("licence_url"),
            "url": src.get("url", pick.get("url")), "ai_generated": bool(pick.get("ai_generated", src.get("ai_generated", False)))}


# =============================================================== Blender helpers

if IN_BLENDER:

    def reset() -> None:
        bpy.ops.wm.read_factory_settings(use_empty=True)

    def import_gltf(path: str | Path, bind_pose: bool = True) -> list:
        """Import a glTF/GLB into an empty scene. bind_pose=False for FBX-converted rigs (G-576).
        Drops the importer's bone-display spheres. Returns the mesh objects."""
        path = find_gltf(path)
        bpy.ops.import_scene.gltf(filepath=str(path), import_pack_images=False, guess_original_bind_pose=bind_pose)
        for o in list(bpy.data.objects):
            if o.type == "MESH" and o.name.startswith("Icosphere") and o.parent and o.parent.type == "ARMATURE":
                bpy.data.objects.remove(o, do_unlink=True)
        return meshes()

    def meshes() -> list:
        return [o for o in bpy.context.scene.objects if o.type == "MESH"]

    def tri_count(objs=None) -> int:
        n = 0
        for o in (meshes() if objs is None else objs):
            o.data.calc_loop_triangles()
            n += len(o.data.loop_triangles)
        return n

    def bounds(objs=None) -> tuple:
        """World-space (lo, hi) over the evaluated meshes (modifiers and pose applied)."""
        objs = meshes() if objs is None else objs
        dg = bpy.context.evaluated_depsgraph_get()
        lo = np.full(3, 1e18); hi = np.full(3, -1e18)
        for o in objs:
            ev = o.evaluated_get(dg)
            me = ev.to_mesh()
            n = len(me.vertices)
            if n:
                co = np.empty(n * 3, dtype=np.float32)
                me.vertices.foreach_get("co", co)
                co = co.reshape(-1, 3).astype(np.float64)
                mw = np.array(ev.matrix_world, dtype=np.float64)
                w = co @ mw[:3, :3].T + mw[:3, 3]
                lo = np.minimum(lo, w.min(0)); hi = np.maximum(hi, w.max(0))
            ev.to_mesh_clear()
        return Vector(lo), Vector(hi)

    def _image_role(mat, node) -> str:
        """base / normal / orm / emission / other, from where the texture's output leads."""
        seen = set()
        stack = [(node, 0)]
        while stack:
            n, d = stack.pop()
            for out in n.outputs:
                for link in out.links:
                    t = link.to_node
                    if t.type == "NORMAL_MAP" or (t.type == "BSDF_PRINCIPLED" and link.to_socket.name == "Normal"):
                        return "normal"
                    if t.type == "BSDF_PRINCIPLED":
                        s = link.to_socket.name
                        if s in ("Roughness", "Metallic"):
                            return "orm"
                        if s.startswith("Emission"):
                            return "emission"
                        if s in ("Base Color", "Alpha"):
                            return "base"
                        return "other"
                    if t.name not in seen and d < 4:
                        seen.add(t.name)
                        stack.append((t, d + 1))
        return "other"

    def texture_list() -> list[dict]:
        out = {}
        for m in bpy.data.materials:
            if not m.node_tree:
                continue
            for n in m.node_tree.nodes:
                if n.type == "TEX_IMAGE" and n.image:
                    e = out.setdefault(n.image.name, {"name": n.image.name, "px": list(n.image.size), "file": n.image.filepath,
                                                       "materials": [], "roles": []})
                    if m.name not in e["materials"]:
                        e["materials"].append(m.name)
                    r = _image_role(m, n)
                    if r not in e["roles"]:
                        e["roles"].append(r)
        return list(out.values())

    def inspect() -> dict:
        """Objects (type, triangles, materials, world bounds), materials and textures of the scene."""
        objs = []
        for o in bpy.context.scene.objects:
            e = {"name": o.name, "type": o.type, "parent": o.parent.name if o.parent else None}
            if o.type == "MESH":
                lo, hi = bounds([o])
                e.update({"triangles": tri_count([o]), "vertices": len(o.data.vertices),
                          "materials": [m.name if m else None for m in o.data.materials],
                          "bounds_min": [round(v, 4) for v in lo], "bounds_max": [round(v, 4) for v in hi],
                          "skinned": any(md.type == "ARMATURE" for md in o.modifiers),
                          "shape_keys": bool(o.data.shape_keys)})
            elif o.type == "ARMATURE":
                e["bones"] = len(o.data.bones)
            objs.append(e)
        lo, hi = bounds()
        return {"objects": objs, "triangles": tri_count(), "bounds_min": [round(v, 4) for v in lo],
                "bounds_max": [round(v, 4) for v in hi], "size_xyz": [round(h - l, 4) for h, l in zip(hi, lo)],
                "materials": [m.name for m in bpy.data.materials if m.users],
                "textures": texture_list(), "actions": [a.name for a in bpy.data.actions]}

    # ------------------------------------------------------------ selecting parts

    def keep_only(pattern: str, by: str = "object") -> list[str]:
        """Keep meshes whose object (by='object') or any material (by='material') name matches the
        regex; delete the other meshes. Returns the deleted names."""
        rx = re.compile(pattern, re.I)
        gone = []
        for o in meshes():
            names = [o.name] if by == "object" else [m.name for m in o.data.materials if m]
            if not any(rx.search(n) for n in names):
                gone.append(o.name)
                bpy.data.objects.remove(o, do_unlink=True)
        return gone

    def delete_matching(pattern: str, by: str = "object") -> list[str]:
        """Delete meshes whose object or material name matches the regex (materials: the whole object)."""
        rx = re.compile(pattern, re.I)
        gone = []
        for o in meshes():
            names = [o.name] if by == "object" else [m.name for m in o.data.materials if m]
            if any(rx.search(n) for n in names):
                gone.append(o.name)
                bpy.data.objects.remove(o, do_unlink=True)
        return gone

    def delete_faces_by_material(pattern: str) -> int:
        """Delete only the faces that use a matching material (for parts inside one mesh)."""
        rx = re.compile(pattern, re.I)
        n = 0
        for o in meshes():
            idx = {i for i, m in enumerate(o.data.materials) if m and rx.search(m.name)}
            if not idx:
                continue
            bm = bmesh.new(); bm.from_mesh(o.data)
            faces = [f for f in bm.faces if f.material_index in idx]
            n += len(faces)
            bmesh.ops.delete(bm, geom=faces, context="FACES")
            bm.to_mesh(o.data); bm.free()
        return n

    def drop_empties_and_cameras() -> None:
        for o in list(bpy.context.scene.objects):
            if o.type in ("CAMERA", "LIGHT"):
                bpy.data.objects.remove(o, do_unlink=True)

    def drop_unused_armatures() -> None:
        used = {m.object for o in meshes() for m in o.modifiers if m.type == "ARMATURE" and m.object}
        for a in [o for o in bpy.context.scene.objects if o.type == "ARMATURE"]:
            if a not in used:
                bpy.data.objects.remove(a, do_unlink=True)

    # ------------------------------------------------------------ geometry

    def apply_transforms() -> None:
        """Bake every static mesh's world transform into its vertices and drop the parent chain
        (Sketchfab files nest meshes under scaled, rotated empties). Skinned meshes are left alone."""
        for o in meshes():
            if any(m.type == "ARMATURE" for m in o.modifiers):
                continue
            mw = o.matrix_world.copy()
            o.parent = None
            o.matrix_world = Matrix.Identity(4)
            o.data.transform(mw)
            if mw.determinant() < 0:
                o.data.flip_normals()
        while True:
            bare = [o for o in bpy.context.scene.objects if o.type == "EMPTY" and not o.children]
            if not bare:
                break
            for o in bare:
                bpy.data.objects.remove(o, do_unlink=True)

    def join(objs=None, name: str = "Model") -> object:
        """Join static meshes into one object (fewer draw calls). Skinned meshes are kept apart."""
        objs = [o for o in (meshes() if objs is None else objs) if not any(m.type == "ARMATURE" for m in o.modifiers)]
        if not objs:
            return None
        for o in objs:
            if o.data.shape_keys:
                o.shape_key_clear()
        if len(objs) > 1:
            bpy.ops.object.select_all(action="DESELECT")
            for o in objs:
                o.select_set(True)
            bpy.context.view_layer.objects.active = objs[0]
            bpy.ops.object.join()
        objs[0].name = name
        objs[0].data.name = name
        return objs[0]

    def weld(objs=None, rel: float = 2e-4) -> int:
        """Merge coincident vertices (scans arrive split at every UV seam). Distance = rel * size."""
        removed = 0
        for o in (meshes() if objs is None else objs):
            if not o.data.vertices:
                continue
            bm = bmesh.new(); bm.from_mesh(o.data)
            co = np.array([v.co for v in bm.verts])
            size = float((co.max(0) - co.min(0)).max())
            before = len(bm.verts)
            bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=max(size * rel, 1e-6))
            removed += before - len(bm.verts)
            bm.to_mesh(o.data); bm.free()
        return removed

    def decimate(target: int, objs=None, passes: int = 4) -> int:
        """Collapse-decimate the given meshes until their total is near the triangle target."""
        objs = meshes() if objs is None else objs
        for _ in range(passes):
            total = tri_count(objs)
            if total <= target * 1.08:
                break
            ratio = max(0.01, target / total)
            for o in objs:
                bpy.context.view_layer.objects.active = o
                mod = o.modifiers.new("dec", "DECIMATE")
                mod.ratio = ratio
                mod.use_collapse_triangulate = True
                while o.modifiers[0] != mod:
                    bpy.ops.object.modifier_move_up(modifier=mod.name)
                bpy.ops.object.modifier_apply(modifier=mod.name)
        return tri_count(objs)

    def make_root(name: str = "Root") -> object:
        """One empty over everything so a single transform places the model (keeps rigs intact)."""
        root = bpy.context.scene.objects.get(name)
        if root is None or root.type != "EMPTY":
            root = bpy.data.objects.new(name, None)
            bpy.context.scene.collection.objects.link(root)
        for o in list(bpy.context.scene.objects):
            if o is not root and o.parent is None:
                mw = o.matrix_world.copy()
                o.parent = root
                o.matrix_parent_inverse = Matrix.Identity(4)
                o.matrix_world = mw
        return root

    _AXIS_ANGLE = {"+y": math.pi / 2, "-y": -math.pi / 2, "+x": 0.0, "-x": math.pi}

    def orient(front: str, kind: str = "prop") -> None:
        """Turn the model about Z so its front (now pointing along `front`: +x, -x, +y, -y in Blender)
        faces the game frame: kind='vehicle' -> Blender +Y (Godot -Z); kind='prop' -> Blender -Y
        (glTF +Z, like the cast and animals). Look at a render or the preview to know `front`."""
        target = "+y" if kind == "vehicle" else "-y"
        yaw = _AXIS_ANGLE[target] - _AXIS_ANGLE[front]
        root = make_root()
        root.matrix_world = Matrix.Rotation(yaw, 4, "Z") @ root.matrix_world
        bpy.context.view_layer.update()

    def rotate(axis: str, degrees: float) -> None:
        """Extra rotation for files that arrive lying down (axis 'X', 'Y' or 'Z')."""
        root = make_root()
        root.matrix_world = Matrix.Rotation(math.radians(degrees), 4, axis.upper()) @ root.matrix_world
        bpy.context.view_layer.update()

    def scale_to(metres: float, measure: str = "length") -> float:
        """Uniform scale so `measure` is `metres`: length (Blender Y, after orient), width (X),
        height (Z) or max (largest horizontal span). Returns the factor used."""
        lo, hi = bounds()
        span = {"length": hi.y - lo.y, "width": hi.x - lo.x, "height": hi.z - lo.z,
                "max": max(hi.x - lo.x, hi.y - lo.y)}[measure]
        s = metres / max(span, 1e-9)
        root = make_root()
        root.matrix_world = Matrix.Scale(s, 4) @ root.matrix_world
        bpy.context.view_layer.update()
        return s

    def ground(centre: bool = True) -> None:
        """Put the lowest point on z = 0 (glTF y = 0) and, by default, centre X and Y on the origin."""
        lo, hi = bounds()
        c = (lo + hi) / 2
        root = make_root()
        root.matrix_world = Matrix.Translation(Vector((-c.x if centre else 0, -c.y if centre else 0, -lo.z))) @ root.matrix_world
        bpy.context.view_layer.update()

    def bake_root() -> None:
        """For static models: apply the root transform into the meshes (clean nodes in the GLB)."""
        apply_transforms()

    # ------------------------------------------------------------ textures

    def cap_textures(tmp: Path, base_px: int = 1024, data_px: int | None = 512, overrides: dict | None = None) -> list[dict]:
        """Scale every used texture down to base_px (normal/roughness/metallic maps to data_px when
        given). overrides = {image name regex: px}. Saves each as PNG (real alpha) or JPEG into tmp
        and relinks it, so the exporter embeds the small file. Returns what was done."""
        tmp = Path(tmp); tmp.mkdir(parents=True, exist_ok=True)
        roles = {t["name"]: t["roles"] for t in texture_list()}
        done = []
        for img in list(bpy.data.images):
            if img.name not in roles or img.size[0] == 0:
                continue
            cap = base_px
            if data_px and any(r in ("normal", "orm") for r in roles[img.name]):
                cap = data_px
            for rx, px in (overrides or {}).items():
                if re.search(rx, img.name, re.I):
                    cap = px
            w, h = img.size
            s = min(1.0, cap / max(w, h))
            if s < 1.0:
                img.scale(max(1, int(w * s)), max(1, int(h * s)))
            px = np.empty(img.size[0] * img.size[1] * 4, dtype=np.float32)
            img.pixels.foreach_get(px)
            alpha = bool(img.channels == 4 and px[3::4].min() < 0.98)
            path = tmp / (re.sub(r"[^A-Za-z0-9_.-]", "_", img.name).rsplit(".", 1)[0] + (".png" if alpha else ".jpg"))
            img.filepath_raw = str(path)
            img.file_format = "PNG" if alpha else "JPEG"
            img.save()
            img.source = "FILE"
            img.filepath = str(path)
            img.reload()
            if img.packed_file:
                img.unpack(method="REMOVE")
            done.append({"name": img.name, "from": [w, h], "to": list(img.size), "alpha": alpha, "roles": roles[img.name]})
        return done

    def paint_rect(image_name: str, rect: tuple, color=None, mode: str = "border") -> None:
        """Paint over a texture region (logos, plates, lettering). rect = (x0, y0, x1, y1) as
        fractions of the image AS THE TEXSHEET SHOWS IT: x from the left, y from the top (the sheet
        draws a 10 % grid to read them off). mode='color' fills with `color` (r, g, b in 0..1, as
        stored); 'border' fills with the mean of a 3 px ring around the rectangle (plain paint);
        'smear' blends the left border column into the right one (gradients, shading).
        Always call cap_textures() afterwards: it writes the edited pixels to the file the exporter
        embeds (nothing reloads the original in between)."""
        img = bpy.data.images[image_name]
        w, h = img.size
        px = np.empty(w * h * 4, dtype=np.float32)
        img.pixels.foreach_get(px)
        px = px.reshape(h, w, 4)  # Blender rows run bottom-up
        fx0, fy0, fx1, fy1 = [max(0.0, min(1.0, float(v))) for v in rect]
        x0, x1 = sorted((int(fx0 * w), int(fx1 * w)))
        y0, y1 = sorted((int((1.0 - fy1) * h), int((1.0 - fy0) * h)))
        x1, y1 = max(x1, x0 + 1), max(y1, y0 + 1)
        if mode == "color":
            px[y0:y1, x0:x1, :3] = np.array(color[:3], dtype=np.float32)
        elif mode == "smear":
            left = px[y0:y1, max(0, x0 - 1), :3]
            right = px[y0:y1, min(w - 1, x1), :3]
            t = np.linspace(0, 1, x1 - x0, dtype=np.float32)[None, :, None]
            px[y0:y1, x0:x1, :3] = left[:, None, :] * (1 - t) + right[:, None, :] * t
        else:
            r = 3
            ring = np.concatenate([
                px[max(0, y0 - r):y0, x0:x1, :3].reshape(-1, 3), px[y1:min(h, y1 + r), x0:x1, :3].reshape(-1, 3),
                px[y0:y1, max(0, x0 - r):x0, :3].reshape(-1, 3), px[y0:y1, x1:min(w, x1 + r), :3].reshape(-1, 3)])
            px[y0:y1, x0:x1, :3] = ring.mean(0) if len(ring) else 0.5
        img.pixels.foreach_set(px.ravel())
        img.update()  # in memory only: cap_textures() must run after painting (it saves the pixels)

    def axis_towards(pattern: str, by: str = "material") -> str:
        """Which horizontal axis (+x, -x, +y, -y) points from the model's centre to the part whose
        material (or object) name matches `pattern`: e.g. the grille or headlamps give a vehicle's
        front for orient(). Check it on a render; symmetric parts give no answer."""
        rx = re.compile(pattern, re.I)
        lo, hi = bounds()
        c = (lo + hi) / 2
        pts = []
        for o in meshes():
            mw = o.matrix_world
            for poly in o.data.polygons:
                names = [o.name] if by == "object" else [o.data.materials[poly.material_index].name if o.data.materials and o.data.materials[poly.material_index] else ""]
                if any(rx.search(n) for n in names):
                    pts.append(mw @ poly.center)
        if not pts:
            raise ValueError(f"no part matches {pattern!r}")
        d = sum(pts, Vector()) / len(pts) - c
        if abs(d.x) >= abs(d.y):
            return "+x" if d.x > 0 else "-x"
        return "+y" if d.y > 0 else "-y"

    # ------------------------------------------------------------ export and measure

    def export_glb(out: Path, animations: bool = False, repack: bool = True) -> dict:
        """Export the scene as GLB (Y up), then re-encode its images with Pillow so Godot 4.7 can
        read them. Returns glb_info (triangles counted in the written file)."""
        out = Path(out); out.parent.mkdir(parents=True, exist_ok=True)
        arms = any(o.type == "ARMATURE" for o in bpy.context.scene.objects)
        bpy.ops.export_scene.gltf(filepath=str(out), export_format="GLB", export_yup=True, use_selection=False,
                                  export_animations=animations and arms, export_animation_mode="ACTIONS",
                                  export_force_sampling=True, export_skins=arms, export_apply=False,
                                  export_image_format="AUTO", export_jpeg_quality=85, export_morph=False,
                                  export_cameras=False, export_lights=False)
        if repack:
            run_plain("repack", str(out))
        return glb_info(out)

    def lod_chain(out_base: Path, targets: list[int], tex_tmp: Path, tex_px: list[int] | None = None,
                  animations: bool = False) -> list[dict]:
        """Export LOD0 as <base>.glb, then decimate in place to each further target and export
        <base>_lod1.glb, <base>_lod2.glb... targets[0] is the LOD0 budget (decimated to it first if
        over). tex_px optionally caps textures per LOD (e.g. [1024, 512, 256]). Leaves the scene at
        the last LOD. Returns one glb_info per LOD."""
        out_base = Path(out_base)
        lods = []
        for i, target in enumerate(targets):
            if i > 0:  # a source already under budget still gets a real step down at each LOD
                target = min(target, lods[-1]["triangles"] // 2)
            decimate(target)
            if tex_px:
                cap_textures(Path(tex_tmp) / f"lod{i}", base_px=tex_px[i], data_px=min(512, tex_px[i]))
            name = out_base.with_suffix(".glb") if i == 0 else out_base.with_name(f"{out_base.stem}_lod{i}.glb")
            info = export_glb(name, animations=animations and i == 0)
            info["lod"] = i
            info["target"] = target
            lods.append(info)
            print(f"LOD{i} {name.name}: {info['triangles']} tris (target {target}), {info['bytes'] // 1024} KB")
        return lods

    def collision_box() -> dict:
        """Axis box of the whole model in the glTF/Godot frame (Y up): centre and size in metres."""
        lo, hi = bounds()
        c = (lo + hi) / 2
        return {"shape": "box", "centre": [round(c.x, 3), round(c.z, 3), round(-c.y, 3)],
                "size": [round(hi.x - lo.x, 3), round(hi.z - lo.z, 3), round(hi.y - lo.y, 3)]}

    def collision_cylinder(objs=None, z_max: float | None = None) -> dict:
        """Upright cylinder around the given meshes (a trunk, a pole), optionally up to height z_max."""
        lo, hi = bounds(objs)
        c = (lo + hi) / 2
        top = min(hi.z, z_max) if z_max else hi.z
        return {"shape": "cylinder", "centre": [round(c.x, 3), round((lo.z + top) / 2, 3), round(-c.y, 3)],
                "radius": round(max(hi.x - lo.x, hi.y - lo.y) / 2, 3), "height": round(top - lo.z, 3)}

    def size_m() -> dict:
        lo, hi = bounds()
        return {"length": round(hi.y - lo.y, 3), "width": round(hi.x - lo.x, 3), "height": round(hi.z - lo.z, 3)}


def write_manifest(path: Path, asset_id: str, pick_id: str, kind: str, size: dict, lods: list[dict],
                   collision: list[dict], extra: dict | None = None) -> dict:
    """Manifest beside the GLBs: size, triangles per LOD, textures, collision proxies, credit."""
    cr = credit(pick_id)
    data = {
        "id": asset_id, "kind": kind, "source_id": pick_id, "ai_generated": cr["ai_generated"],
        "frame": "glTF / Godot: Y up, metres, origin centred on the ground; vehicles face -Z, props face +Z",
        "size_m": size,
        "lods": [{"file": Path(l["file"]).name, "triangles": l["triangles"], "bytes": l["bytes"],
                  "textures": l["textures"]} for l in lods],
        "collision": collision,
        "credit": cr,
        "credit_line": f"\"{cr['name']}\" by {cr['artist']} ({cr['url']}), {cr['licence']}" + (", modified" if cr["licence"] and "CC0" not in cr["licence"] else ""),
    }
    if extra:
        data.update(extra)
    path = Path(path); path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(data, indent=1, ensure_ascii=False) + "\n", encoding="utf-8", newline="\n")
    return data


# =============================================================== CLI

def _cli_args() -> list[str]:
    return sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]


def main() -> int:
    args = _cli_args()
    if not args:
        print(__doc__)
        return 2
    mode, rest = args[0], args[1:]
    if mode == "inspect":
        if not IN_BLENDER:
            print("inspect runs in Blender: blender -b --factory-startup --python common.py -- inspect <model>")
            return 2
        reset()
        import_gltf(rest[0])
        data = inspect()
        text = json.dumps(data, indent=1, ensure_ascii=False)
        if "--json" in rest:
            Path(rest[rest.index("--json") + 1]).write_text(text, encoding="utf-8")
        print("INSPECT_JSON_BEGIN"); print(text); print("INSPECT_JSON_END")
        return 0
    if mode == "texsheet":
        tile = int(rest[rest.index("--tile") + 1]) if "--tile" in rest else 384
        print(json.dumps(texsheet(Path(rest[0]), Path(rest[1]), tile), indent=1, ensure_ascii=False))
        return 0
    if mode == "repack":
        for p in rest:
            print(json.dumps(repack_glb(Path(p))))
        return 0
    if mode == "glbinfo":
        for p in rest:
            print(json.dumps(glb_info(Path(p)), indent=1, ensure_ascii=False))
        return 0
    print(f"unknown mode {mode!r}")
    return 2


if __name__ == "__main__":
    code = main()
    if not IN_BLENDER:
        sys.exit(code)
