"""The zoo's animals, from CC0 OpenGameArt models, into the game's animal GLBs:

    blender -b --factory-startup --python tools/blender/animals/build_zoo_animals.py -- <cache> [ids...]

<cache> holds the unpacked downloads (see ZOO below for the sub-paths and the sources). Every animal is
turned to face Blender -Y (glTF +Z, like the rest of `assets/animals/real`), scaled to a real size, and
stood with its feet on the ground and its middle over the origin. The elephant keeps its rig and its own
Idle clip. The others (tiger, hippo, crocodile, deer, monkey) arrive as rigged sculpts with no clips, so
they are baked in their rest pose into one static mesh (they are drawn through MultiMeshes like the
unmoving animals). The sources came without their photographs, so the coats are painted here: plain
materials for the elephant, vertex colours for the tiger (stripes), hippo, crocodile and deer; the monkey
keeps its own diffuse textures shrunk to 512 px (normal maps dropped) and is reduced to a
phone budget. Writes assets/animals/real/<id>.glb and merges <id> into assets/animals/real/animals.json.
"""
from __future__ import annotations

import json
import math
import sys
from pathlib import Path

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

ROOT = Path(__file__).resolve().parents[3]
OUT = ROOT / "assets" / "animals" / "real"

# id: source file under <cache>, real size [measure, metres], yaw (degrees about Z to bring the head to -Y),
# the credit line for the manifest. Every source is CC0 on OpenGameArt (checked 30 Nov 2026).
ZOO: dict[str, dict] = {
    "elephant": {"src": "elephant/elephant-lowpoly.blend", "size": ("height", 2.8), "yaw": 0.0, "anim": True,
                 "use": "zoo elephant with its idle clip",
                 "source": {"name": "low poly elephant model", "artist": "syncopika", "url": "https://opengameart.org/node/92420"}},
    "tiger": {"src": "tiger/tiger.blend", "size": ("height", 1.05), "yaw": 0.0, "cuts": 2,
              "use": "zoo tiger (striped by vertex colours)",
              "source": {"name": "Tiger", "artist": "Micket", "url": "https://opengameart.org/content/tiger"}},
    "hippo": {"src": "hippo/hippo.blend", "size": ("height", 1.55), "yaw": 0.0, "cuts": 1,
              "use": "zoo hippopotamus",
              "source": {"name": "Hippo", "artist": "Micket", "url": "https://opengameart.org/node/17046"}},
    "crocodile": {"src": "crocodile/croc2.blend", "size": ("long", 3.3), "yaw": 0.0, "cuts": 1,
                  "use": "zoo crocodile",
                  "source": {"name": "Crocodile", "artist": "Micket", "url": "https://opengameart.org/content/crocodile"}},
    "deer": {"src": "deer/Deer/Finished/Rigged/Deer(rigged).blend", "size": ("height", 1.3), "yaw": -90.0,
             "use": "zoo spotted-deer stag",
             "source": {"name": "Deer Low Poly (rigged)", "artist": "crownjoshua", "url": "https://opengameart.org/content/deer-low-poly-rigged"}},
    "monkey": {"src": "monkey_a/monkey.FBX", "size": ("height", 0.55), "yaw": 0.0, "faces": 2400,
               "use": "zoo macaque",
               "source": {"name": "Monkey 3D model. Rigged. FBX.", "artist": "tomk", "url": "https://opengameart.org/content/monkey-3d-model-rigged-fbx"}},
}

ELEPHANT_COLOURS = {"Material.001": (0.26, 0.24, 0.23), "Material.002": (0.75, 0.70, 0.58), "Material.003": (0.11, 0.10, 0.10)}


def clean_scene() -> None:
    for o in list(bpy.data.objects):
        if o.type in ("CAMERA", "LIGHT"):
            bpy.data.objects.remove(o, do_unlink=True)


def world_bounds(objs) -> tuple[Vector, Vector]:
    dg = bpy.context.evaluated_depsgraph_get()
    lo = Vector((1e18,) * 3)
    hi = Vector((-1e18,) * 3)
    for o in objs:
        ev = o.evaluated_get(dg)
        me = ev.to_mesh()
        n = len(me.vertices)
        if n:
            co = np.empty(n * 3, dtype=np.float32)
            me.vertices.foreach_get("co", co)
            co = co.reshape(-1, 3)
            mw = np.array(ev.matrix_world, dtype=np.float64)
            w = co @ mw[:3, :3].T + mw[:3, 3]
            lo = Vector(np.minimum(np.array(lo), w.min(0)))
            hi = Vector(np.maximum(np.array(hi), w.max(0)))
        ev.to_mesh_clear()
    return lo, hi


def bake_static() -> bpy.types.Object:
    """Every armature to its rest pose, every modifier applied, one mesh with no rig."""
    for a in [o for o in bpy.data.objects if o.type == "ARMATURE"]:
        a.data.pose_position = "REST"
        if a.animation_data:
            a.animation_data.action = None
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    baked = []
    for o in [o for o in bpy.data.objects if o.type == "MESH"]:
        me = bpy.data.meshes.new_from_object(o.evaluated_get(dg), preserve_all_data_layers=True, depsgraph=dg)
        n = bpy.data.objects.new(o.name + "_baked", me)
        bpy.context.scene.collection.objects.link(n)
        n.matrix_world = o.matrix_world.copy()
        baked.append(n)
    for o in [o for o in bpy.data.objects if o not in baked]:
        bpy.data.objects.remove(o, do_unlink=True)
    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    bpy.ops.object.select_all(action="DESELECT")
    for o in meshes:
        o.select_set(True)
        o.vertex_groups.clear()
    bpy.context.view_layer.objects.active = meshes[0]
    if len(meshes) > 1:
        bpy.ops.object.join()
    obj = bpy.context.view_layer.objects.active
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    return obj


def subdivide(obj, cuts: int) -> None:
    """Splits the quads so vertex colours can carry stripes (flat, no smoothing)."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.subdivide_edges(bm, edges=bm.edges[:], cuts=cuts, use_grid_fill=True)
    bm.to_mesh(obj.data)
    bm.free()


def triangulate(obj) -> None:
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])  # the mirrored sculpts can come out inside-out
    bm.to_mesh(obj.data)
    bm.free()


def paint(obj, fn, tex: int = 512) -> None:
    """Face-corner colours from fn(position 0..1 in the box (x across, y along from the tail to the head, z up), normal)."""
    me = obj.data
    for old in list(me.color_attributes):  # a sculpt can bring its own, which would take the name
        me.color_attributes.remove(old)
    attr = me.color_attributes.new("Col", "BYTE_COLOR", "CORNER")
    lo, hi = world_bounds([obj])
    size = hi - lo
    for poly in me.polygons:
        n = poly.normal
        for li in poly.loop_indices:
            p = me.vertices[me.loops[li].vertex_index].co
            u = Vector(((p.x - lo.x) / size.x, 1.0 - (p.y - lo.y) / size.y, (p.z - lo.z) / size.z))
            c = fn(u, n)
            attr.data[li].color = (c[0], c[1], c[2], 1.0)
    cols = np.array([a.color[:3] for a in attr.data])
    print("COAT", obj.name, "mean colour", tuple(round(float(v), 2) for v in cols.mean(0)), "normals z mean", round(float(np.mean([p.normal.z for p in me.polygons])), 2))
    bake_to_texture(obj, tex)


def bake_to_texture(obj, size: int) -> None:
    """Vertex colours into a diffuse picture (Cycles emission bake over a smart UV unwrap): Godot's
    Compatibility renderer ignores vertex colours on MultiMesh instances, and the picture is also what
    ships well (a 512 px PNG)."""
    me = obj.data
    me.uv_layers.clear() if hasattr(me.uv_layers, "clear") else None
    me.uv_layers.new(name="UVMap")
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(70), island_margin=0.004)
    bpy.ops.object.mode_set(mode="OBJECT")
    img = bpy.data.images.new(obj.name + "_coat", size, size)
    me.materials.clear()
    m = bpy.data.materials.new("coat")
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    emit = nt.nodes.new("ShaderNodeEmission")
    vc = nt.nodes.new("ShaderNodeVertexColor")
    vc.layer_name = "Col"
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = img
    nt.links.new(vc.outputs["Color"], emit.inputs["Color"])
    nt.links.new(emit.outputs["Emission"], out.inputs["Surface"])
    nt.nodes.active = tex
    me.materials.append(m)
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = 1
    bpy.ops.object.bake(type="EMIT", margin=8, use_clear=True)
    # the baked picture on a plain Principled material
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = img
    bsdf.inputs["Roughness"].default_value = 0.9
    bsdf.inputs["Metallic"].default_value = 0.0
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    for poly in me.polygons:
        poly.material_index = 0
    me.color_attributes.remove(me.color_attributes["Col"])


def mix(a, b, t):
    t = min(1.0, max(0.0, t))
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


def tiger_coat(u, n):
    orange, white, black = (0.80, 0.36, 0.07), (0.88, 0.82, 0.70), (0.04, 0.03, 0.02)
    col = orange
    low = u.z < 0.30
    if n.z < -0.3 or low and u.z < 0.22:
        col = white
    elif u.z < 0.40:
        col = mix(orange, white, (0.40 - u.z) / 0.10)
    # stripes run down the flanks and across the back; the head is u.y > 0.78, the tail u.y < 0.12
    if 0.10 < u.y < 0.80 and u.z > 0.34:
        wave = math.sin(u.y * 58.0 + u.z * 5.0)
        if wave > 0.55:
            col = black
    if u.y <= 0.10 and math.sin(u.y * 140.0) > 0.0:
        col = black
    if u.y > 0.80 and u.z > 0.62 and abs(math.sin(u.x * 30.0 + u.z * 20.0)) > 0.85:
        col = black
    return col


def hippo_coat(u, n):
    back, belly = (0.27, 0.22, 0.22), (0.50, 0.36, 0.33)
    return mix(back, belly, (0.5 - u.z) * 3.0 if n.z < 0.2 else 0.0)


def croc_coat(u, n):
    back, belly = (0.22, 0.25, 0.16), (0.66, 0.64, 0.45)
    col = mix(back, belly, 1.0 if n.z < -0.35 else 0.0)
    if n.z > 0.35 and math.sin(u.y * 90.0) * math.sin(u.x * 60.0) > 0.4:
        col = (0.10, 0.12, 0.07)
    return col


def deer_coat(u, n):
    coat, belly, antler = (0.55, 0.33, 0.16), (0.90, 0.84, 0.74), (0.86, 0.80, 0.64)
    col = coat
    if n.z < -0.3 or u.z < 0.25:
        col = belly if u.z > 0.13 else (0.10, 0.08, 0.07)
    elif n.z > 0.3 and math.sin(u.y * 60.0) * math.sin(u.x * 70.0 + u.z * 9.0) > 0.78 and u.z < 0.62:
        col = (0.95, 0.90, 0.80)  # the white spots of a spotted deer
    if u.z > 0.80 and u.y > 0.6:
        col = antler
    return col


COATS = {"tiger": tiger_coat, "hippo": hippo_coat, "crocodile": croc_coat, "deer": deer_coat}


def plain_materials(obj, colours: dict) -> None:
    for m in [m for m in obj.data.materials if m]:
        base = colours.get(m.name, (0.4, 0.4, 0.4))
        m.use_nodes = True
        nt = m.node_tree
        nt.nodes.clear()
        out = nt.nodes.new("ShaderNodeOutputMaterial")
        bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
        bsdf.inputs["Base Color"].default_value = (*base, 1.0)
        bsdf.inputs["Roughness"].default_value = 0.9
        bsdf.inputs["Metallic"].default_value = 0.0
        nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])


def monkey_materials(obj) -> None:
    """Keep each material's diffuse picture (shrunk to 512 px); drop the normal maps."""
    for m in obj.data.materials:
        image = None
        for n in m.node_tree.nodes:
            if n.type == "BSDF_PRINCIPLED":
                link = n.inputs["Base Color"].links
                if link and link[0].from_node.type == "TEX_IMAGE":
                    image = link[0].from_node.image
        if image is None:
            for n in m.node_tree.nodes:
                if n.type == "TEX_IMAGE" and n.image and "ormal" not in n.image.name:
                    image = n.image
        print("MONKEYMAT", m.name, image.name if image else None, image.size[:] if image else None)
        nt = m.node_tree
        nt.nodes.clear()
        out = nt.nodes.new("ShaderNodeOutputMaterial")
        bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
        bsdf.inputs["Roughness"].default_value = 0.9
        bsdf.inputs["Metallic"].default_value = 0.0
        if image is not None:
            if max(image.size) > 512:
                image.scale(512, 512)
            tex = nt.nodes.new("ShaderNodeTexImage")
            tex.image = image
            nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
        nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])


def reduce_faces(obj, target_tris: int) -> None:
    triangulate(obj)
    have = len(obj.data.polygons)
    if have > target_tris:
        mod = obj.modifiers.new("dec", "DECIMATE")
        mod.ratio = target_tris / have
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.modifier_apply(modifier=mod.name)


def place(objs, yaw_deg: float, size: tuple[str, float]) -> None:
    """Turn about Z, scale to the real size, stand on the ground with the middle over the origin."""
    roots = [o for o in objs if o.parent is None]
    for o in roots:
        o.matrix_world = Matrix.Rotation(math.radians(yaw_deg), 4, "Z") @ o.matrix_world
    bpy.context.view_layer.update()
    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    lo, hi = world_bounds(meshes)
    measure, metres = size
    ext = (hi.z - lo.z) if measure == "height" else (hi.y - lo.y)
    for o in roots:
        o.matrix_world = Matrix.Scale(metres / ext, 4) @ o.matrix_world
    bpy.context.view_layer.update()
    lo, hi = world_bounds(meshes)
    c = (lo + hi) / 2
    for o in roots:
        o.matrix_world = Matrix.Translation(Vector((-c.x, -c.y, -lo.z))) @ o.matrix_world
    bpy.context.view_layer.update()


def build(cache: Path, animal_id: str) -> dict:
    spec = ZOO[animal_id]
    path = cache / spec["src"]
    if path.suffix.lower() == ".fbx":
        bpy.ops.wm.read_factory_settings(use_empty=True)
        bpy.ops.import_scene.fbx(filepath=str(path))
    else:
        bpy.ops.wm.open_mainfile(filepath=str(path))
    clean_scene()
    clips: dict[str, float] = {}
    if spec.get("anim"):
        arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
        for a in list(bpy.data.actions):
            if a.name != "Idle":
                bpy.data.actions.remove(a)
        idle = bpy.data.actions["Idle"]
        idle.name = "idle"
        arm.data.pose_position = "POSE"
        arm.animation_data_create()
        arm.animation_data.action = idle
        bpy.context.scene.frame_set(int(idle.frame_range[0]))
        clips["idle"] = round((idle.frame_range[1] - idle.frame_range[0]) / bpy.context.scene.render.fps, 3)
        place([arm], spec["yaw"], spec["size"])
        mesh = next(o for o in bpy.data.objects if o.type == "MESH")
        plain_materials(mesh, ELEPHANT_COLOURS)
    else:
        mesh = bake_static()
        if "cuts" in spec:
            subdivide(mesh, spec["cuts"])
        place([mesh], spec["yaw"], spec["size"])
        bpy.ops.object.select_all(action="DESELECT")
        mesh.select_set(True)
        bpy.context.view_layer.objects.active = mesh
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        if animal_id in COATS:
            triangulate(mesh)
            paint(mesh, COATS[animal_id], spec.get("tex", 512))
        else:
            monkey_materials(mesh)
            reduce_faces(mesh, spec["faces"])
    bpy.context.view_layer.objects.active = mesh
    for p in mesh.data.polygons:
        p.use_smooth = animal_id in ("monkey",)
    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    lo, hi = world_bounds(meshes)
    tris = 0
    for o in meshes:
        o.data.calc_loop_triangles()
        tris += len(o.data.loop_triangles)
    OUT.mkdir(parents=True, exist_ok=True)
    out = OUT / f"{animal_id}.glb"
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(filepath=str(out), export_format="GLB", export_yup=True, use_selection=True,
                              export_animations=bool(clips), export_animation_mode="ACTIONS", export_force_sampling=True,
                              export_vertex_color="MATERIAL",
                              export_image_format="AUTO", export_skins=True, export_apply=False)
    print("MODEL", out, out.stat().st_size, "bytes", tris, "triangles", "size", tuple(round(v, 3) for v in (hi - lo)))
    return {"file": out.name, "use": spec["use"], "height": round(hi.z - lo.z, 3), "length": round(hi.y - lo.y, 3),
            "width": round(hi.x - lo.x, 3), "triangles": tris, "bytes": out.stat().st_size, "clips": clips, "clip_speeds": {},
            "source": {**spec["source"], "licence": "CC0", "licence_url": "https://creativecommons.org/publicdomain/zero/1.0/"}}


def main() -> None:
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    cache = Path(args[0])
    ids = args[1:] or list(ZOO)
    manifest = OUT / "animals.json"
    doc = json.loads(manifest.read_text(encoding="utf-8"))
    for animal_id in ids:
        doc["animals"][animal_id] = build(cache, animal_id)
    doc["animals"] = dict(sorted(doc["animals"].items()))
    manifest.write_text(json.dumps(doc, indent=1, ensure_ascii=False) + "\n", encoding="utf-8")


main()
