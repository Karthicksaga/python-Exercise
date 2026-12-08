"""Blender side of the shop builder: read a Poly Haven glTF, reduce it, move its UVs into its
atlas cell (``Source.model``), and turn an ``Acc`` into a mesh object and a GLB (``export``)."""
from __future__ import annotations

import json
import math
from pathlib import Path

import bmesh
import bpy

import geo
import layout as L


def clear_scene() -> None:
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    for coll in (bpy.data.meshes, bpy.data.materials, bpy.data.images):
        for b in list(coll):
            if b.users == 0:
                coll.remove(b)


class Source:
    def __init__(self, root: Path):
        self.root = Path(root)
        self.cache: dict = {}
        self.used: set[str] = set()

    def info(self, asset: str) -> dict:
        return json.loads((self.root / asset / "info.json").read_text(encoding="utf-8"))

    def model(self, asset: str, tris: int, nodes: tuple[int, ...] | None = None) -> geo.Model:
        """The model (or only the parts ``nodes``, by their order of name) at about ``tris``."""
        self.used.add(asset)
        key = (asset, tris, nodes)
        if key not in self.cache:
            self.cache[key] = self._load(asset, tris, nodes)
        return self.cache[key]

    def _load(self, asset: str, tris: int, nodes) -> geo.Model:
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=str(self.root / asset / f"{asset}.gltf"))
        new = [o for o in bpy.data.objects if o not in before]
        meshes = sorted((o for o in new if o.type == "MESH"), key=lambda o: o.name)
        if nodes is not None:
            meshes = [meshes[i] for i in nodes]
        bm = bmesh.new()
        names: list[str] = []
        for o in meshes:
            part = o.data.copy()
            part.transform(o.matrix_world)
            slots = []
            for slot in o.material_slots:
                image = self._image_name(slot.material, asset)
                if image not in names:
                    names.append(image)
                slots.append(names.index(image))
            for p in part.polygons:
                p.material_index = slots[p.material_index] if slots else 0
            bm.from_mesh(part)
            bpy.data.meshes.remove(part)
        for o in new:
            bpy.data.objects.remove(o, do_unlink=True)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
        bmesh.ops.triangulate(bm, faces=bm.faces)
        mesh = bpy.data.meshes.new("prep")
        bm.to_mesh(mesh)
        bm.free()
        obj = bpy.data.objects.new("prep", mesh)
        bpy.context.collection.objects.link(obj)
        have = len(mesh.polygons)
        if have > tris:
            mod = obj.modifiers.new("d", "DECIMATE")
            mod.ratio = tris / have
            mod.use_collapse_triangulate = True
        result = obj.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
        result.calc_loop_triangles()
        uv = result.uv_layers.active.data
        pts = [(v.co.x, v.co.z, -v.co.y) for v in result.vertices]
        xs, ys, zs = zip(*pts)
        cx, y0, cz = (min(xs) + max(xs)) / 2, min(ys), (min(zs) + max(zs)) / 2
        verts = [(x - cx, y - y0, z - cz) for x, y, z in pts]
        faces = []
        for t in result.loop_triangles:
            cell = L.M(asset, names[t.material_index])
            if cell not in L.CELLS:
                cell = L.M(asset)
            raw = [uv[i].uv for i in t.loops]
            # a tile beside the unit square (a mirrored part) is moved back into it, face by face
            du = math.floor(sum(c.x for c in raw) / 3)
            dv = math.floor(sum(c.y for c in raw) / 3)
            uvs = [L.uv(cell, min(1.0, max(0.0, c.x - du)), min(1.0, max(0.0, 1.0 - (c.y - dv)))) for c in raw]
            faces.append((list(t.vertices), uvs))
        size = (max(xs) - min(xs), max(ys) - min(ys), max(zs) - min(zs))
        model = geo.Model(verts, faces, size)
        if len(faces) > tris * 1.15:  # many-part scans stop collapsing early: leave the small parts out
            geo.drop_small(model, int(tris * 1.1), 0.12)
            print(f"MODEL {asset}: asked {tris}, collapsed to {len(faces)}, kept {model.tris}", flush=True)
        bpy.data.objects.remove(obj, do_unlink=True)
        bpy.data.meshes.remove(mesh)
        return model

    @staticmethod
    def _image_name(material, asset: str) -> str:
        if material and material.node_tree:
            for node in material.node_tree.nodes:
                if node.type == "BSDF_PRINCIPLED":
                    links = node.inputs["Base Color"].links
                    todo = [links[0].from_node] if links else []
                    while todo:
                        n = todo.pop()
                        if n.type == "TEX_IMAGE" and n.image:
                            stem = Path(n.image.filepath or n.image.name).stem
                            return stem.split("_diff")[0]
                        todo += [l.from_node for i in n.inputs for l in i.links]
        return asset


def atlas_material(atlas: Path):
    mat = bpy.data.materials.get("shop_atlas")
    if mat:
        return mat
    mat = bpy.data.materials.new("shop_atlas")
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    bsdf = next(n for n in nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Roughness"].default_value = 0.75
    tex = nodes.new("ShaderNodeTexImage")
    tex.image = bpy.data.images.load(str(atlas), check_existing=True)
    mat.node_tree.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    mat.use_backface_culling = True
    return mat


def mesh_object(name: str, acc: geo.Acc, material):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([(x, -z, y) for x, y, z in acc.verts], [], [i for i, _ in acc.faces])
    layer = mesh.uv_layers.new(name="UVMap")
    k = 0
    for _, uvs in acc.faces:
        for uv in uvs:
            layer.data[k].uv = uv
            k += 1
    mesh.materials.append(material)
    mesh.validate()  # collapsed scans can carry doubled or flat faces; UVs stay with their loops
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bm.verts.index_update()
    for f in bm.faces:
        f.smooth = True
    for e in bm.edges:
        round_thing = e.verts[0].index in acc.soft and e.verts[1].index in acc.soft
        e.smooth = len(e.link_faces) == 2 and (round_thing or e.calc_face_angle(math.pi) < math.radians(60))
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    return obj


def triangles(acc: geo.Acc) -> int:
    return acc.tris


def aabb(acc: geo.Acc) -> dict:
    lo, hi = acc.bounds()
    return {"min": [round(v, 3) for v in lo], "max": [round(v, 3) for v in hi]}


def export(path: Path, parts: dict[str, geo.Acc], material) -> dict:
    """One GLB, one node a part, no images. Returns the manifest entry of its nodes."""
    objs = [mesh_object(name, acc, material) for name, acc in parts.items()]
    for o in bpy.context.collection.objects:
        o.select_set(o in objs)
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", use_selection=True, export_yup=True,
                              export_image_format="NONE", export_materials="EXPORT", export_cameras=False,
                              export_lights=False, export_animations=False, export_apply=True,
                              export_texcoords=True, export_normals=True)
    result = {}
    for (name, acc), o in zip(parts.items(), objs):
        assert o.name == name, (o.name, name)
        mesh = o.data
        result[name] = {"triangles": sum(len(p.vertices) - 2 for p in mesh.polygons), "aabb": aabb(acc)}
        bpy.data.objects.remove(o, do_unlink=True)
        bpy.data.meshes.remove(mesh)
    return result
