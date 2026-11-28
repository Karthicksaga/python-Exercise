"""Converts the CC0 Quaternius dog and horse into the game's animals (G-556):

    blender -b --factory-startup --python tools/blender/animals/build_animals.py -- <folder with the two packs>

The packs (CC0 1.0, Quaternius, from OpenGameArt; hashes in assets/LICENSES.md) are not committed:
`Animal Pack Vol.2 by @Quaternius/Blends/Dog.blend` and `Farm Animals by @Quaternius/Blends/Horse.blend`.

Each animal is scaled to a real size (an Indian street dog 0.68 m to the top of the head; a beach
pony 1.95 m), turned to face Blender -Y (glTF +Z, like the cast), stood on the ground, coloured, and
exported with its clips renamed to the game's names (`idle`, `walk`, `walk_slow`, `run`). The
street dog gets vertex colours: fawn coat, pale chest, belly, muzzle and paws, a darker saddle and
ear tips (the Indian pariah dog's look); the horse gets plain materials of the pack's two colours.
Output: assets/animals/<id>.glb and assets/animals/animals.json.
"""
from __future__ import annotations

import json
import math
import sys
from pathlib import Path

import bpy
from mathutils import Matrix, Vector

ROOT = Path(__file__).resolve().parents[3]
OUT = ROOT / "assets" / "animals"

# id: (blend path inside the folder, height of the top of the head in metres, clip renames)
ANIMALS = {
    "street_dog": ("Animal Pack Vol.2 by @Quaternius/Blends/Dog.blend", 0.68, {"Idle": "idle", "Walking": "walk"}),
    "beach_horse": ("Farm Animals by @Quaternius/Blends/Horse.blend", 1.95, {"Idle": "idle", "Walk": "walk", "WalkSlow": "walk_slow", "Run": "run"}),
}


def evaluated_points(mesh) -> list[Vector]:
    dg = bpy.context.evaluated_depsgraph_get()
    ev = mesh.evaluated_get(dg)
    me = ev.to_mesh()
    pts = [ev.matrix_world @ v.co for v in me.vertices]
    ev.to_mesh_clear()
    return pts


def bounds(pts: list[Vector]) -> tuple[Vector, Vector]:
    lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    return lo, hi


def head_point(pts: list[Vector]) -> Vector:
    top = sorted(pts, key=lambda p: -p.z)[: max(3, len(pts) // 20)]
    return sum(top, Vector()) / len(top)


def street_dog_colours(mesh) -> None:
    """Fawn coat, pale underside and muzzle and paws, darker back: by position in the rest pose."""
    me = mesh.data
    attr = me.color_attributes.new("Col", "BYTE_COLOR", "CORNER")
    lo, hi = bounds(evaluated_points(mesh))
    size = hi - lo
    fawn = Vector((0.72, 0.52, 0.32))
    pale = Vector((0.93, 0.86, 0.74))
    dark = Vector((0.42, 0.28, 0.17))
    mw = mesh.matrix_world
    for poly in me.polygons:
        c = mw @ poly.center
        n = (mw.to_3x3() @ poly.normal).normalized()
        u = c - lo
        h = u.z / size.z  # 0 at the paws, 1 at the ears
        front = 1.0 - u.y / size.y if size.y > 0 else 0.5  # the head is at -Y after the turn
        col = fawn.copy()
        if n.z < -0.35 or h < 0.16:
            col = pale  # belly, chest underside, paws
        elif front > 0.86 and h < 0.72:
            col = pale.lerp(fawn, 0.35)  # muzzle
        elif n.z > 0.55 and 0.25 < front < 0.8:
            col = fawn.lerp(dark, 0.55)  # saddle along the back
        if h > 0.9:
            col = fawn.lerp(dark, 0.4)  # ear tips
        for li in poly.loop_indices:
            attr.data[li].color = (col.x, col.y, col.z, 1.0)
    for m in me.materials:
        m.use_nodes = True
        nt = m.node_tree
        nt.nodes.clear()
        out = nt.nodes.new("ShaderNodeOutputMaterial")
        bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
        vc = nt.nodes.new("ShaderNodeVertexColor")
        vc.layer_name = "Col"
        bsdf.inputs["Roughness"].default_value = 0.9
        nt.links.new(vc.outputs["Color"], bsdf.inputs["Base Color"])
        nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])


def horse_materials(mesh) -> None:
    """The pack's diffuse nodes do not export: plain Principled materials of the same colours."""
    for m in mesh.data.materials:
        base = (0.45, 0.27, 0.16, 1.0) if m.name.endswith("003") else (0.06, 0.05, 0.05, 1.0)
        m.use_nodes = True
        nt = m.node_tree
        nt.nodes.clear()
        out = nt.nodes.new("ShaderNodeOutputMaterial")
        bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
        bsdf.inputs["Base Color"].default_value = base
        bsdf.inputs["Roughness"].default_value = 0.85
        nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])


def build(folder: Path, animal_id: str) -> dict:
    blend, head_height, clips = ANIMALS[animal_id]
    bpy.ops.wm.open_mainfile(filepath=str(folder / blend))
    mesh = next(o for o in bpy.data.objects if o.type == "MESH")
    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    for o in list(bpy.data.objects):
        if o not in (mesh, arm):
            bpy.data.objects.remove(o)
    if arm.animation_data is None:
        arm.animation_data_create()
    arm.animation_data.action = bpy.data.actions[next(iter(clips))]
    bpy.context.scene.frame_set(0)
    pts = evaluated_points(mesh)
    lo, hi = bounds(pts)
    size = hi - lo
    # Facing: the body lies along the longer horizontal axis; the head is the higher end.
    d = head_point(pts) - (lo + hi) / 2
    heading = Vector((1.0 if d.x > 0 else -1.0, 0.0, 0.0)) if size.x > size.y else Vector((0.0, 1.0 if d.y > 0 else -1.0, 0.0))
    # Turn about Z so the head points to -Y.
    arm.matrix_world = Matrix.Rotation(math.atan2(heading.x, heading.y) + math.pi, 4, "Z") @ arm.matrix_world
    bpy.context.view_layer.update()
    lo, hi = bounds(evaluated_points(mesh))
    arm.matrix_world = Matrix.Scale(head_height / (hi.z - lo.z), 4) @ arm.matrix_world
    bpy.context.view_layer.update()
    lo, hi = bounds(evaluated_points(mesh))
    centre = (lo + hi) / 2
    arm.matrix_world = Matrix.Translation(Vector((-centre.x, -centre.y, -lo.z))) @ arm.matrix_world
    bpy.context.view_layer.update()
    pts = evaluated_points(mesh)
    lo, hi = bounds(pts)
    print(animal_id, "bounds", tuple(round(v, 3) for v in lo), tuple(round(v, 3) for v in hi), "head y", round(head_point(pts).y, 3))
    if animal_id == "street_dog":
        street_dog_colours(mesh)
    else:
        horse_materials(mesh)
    for a in list(bpy.data.actions):
        if a.name in clips:
            a.name = clips[a.name]
            a.use_fake_user = True
        else:
            bpy.data.actions.remove(a)
    lengths = {a.name: (a.frame_range[1] - a.frame_range[0]) / bpy.context.scene.render.fps for a in bpy.data.actions}
    arm.animation_data.action = bpy.data.actions["idle"]
    OUT.mkdir(parents=True, exist_ok=True)
    out = OUT / f"{animal_id}.glb"
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(filepath=str(out), export_format="GLB", export_yup=True, use_selection=True,
                              export_animations=True, export_animation_mode="ACTIONS", export_force_sampling=True,
                              export_vertex_color="ACTIVE" if animal_id == "street_dog" else "MATERIAL",
                              export_skins=True, export_apply=False)
    tris = sum(len(p.vertices) - 2 for p in mesh.data.polygons)
    print("MODEL", out, out.stat().st_size, "bytes", tris, "triangles", lengths)
    return {"file": out.name, "height": round(hi.z - lo.z, 3), "length": round(hi.y - lo.y, 3), "width": round(hi.x - lo.x, 3),
            "triangles": tris, "clips": {k: round(v, 3) for k, v in lengths.items()}}


def main() -> None:
    folder = Path(sys.argv[sys.argv.index("--") + 1])
    out = {animal_id: build(folder, animal_id) for animal_id in ANIMALS}
    (OUT / "animals.json").write_text(json.dumps({"version": 1, "animals": out}, indent=1) + "\n", encoding="utf-8", newline="\n")


if __name__ == "__main__":
    main()
