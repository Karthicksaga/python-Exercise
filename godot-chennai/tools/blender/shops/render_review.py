"""Render the exported shop GLBs with the atlas for review (never into the repository).

    blender --background --factory-startup --python tools/blender/shops/render_review.py -- <out_dir> [name ...]

Names are shop kinds, ``<kind>_far``, ``kit``, ``petrol`` or ``jerrycan``. A shop is seen from the
street at eye height (1.6 m), about 3 m away and a little to one side, with the kit around it
and a plain stand-in facade; the petrol bunk from 15 m. ``sheet.py`` makes contact sheets.
"""
from __future__ import annotations

import json
import math
import sys
from pathlib import Path

import bpy
from mathutils import Vector

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
sys.dont_write_bytecode = True
import geo  # noqa: E402
import prep  # noqa: E402

ASSETS = HERE.parents[2] / "assets" / "shops"


def load(file: str, material) -> dict:
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=str(ASSETS / file))
    nodes = {}
    for o in [o for o in bpy.data.objects if o not in before]:
        if o.type == "MESH":
            o.data.materials.clear()
            o.data.materials.append(material)
            nodes[o.name.split(".")[0]] = o
    return nodes


def plain(name: str, colour, rough=0.9):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = (*colour, 1.0)
    bsdf.inputs["Roughness"].default_value = rough
    return mat


def block(lo, hi, material) -> None:
    """A box given in Godot coordinates."""
    (x0, y0, z0), (x1, y1, z1) = lo, hi
    v = [(x, -z, y) for x in (x0, x1) for y in (y0, y1) for z in (z0, z1)]
    f = [(0, 2, 3, 1), (4, 5, 7, 6), (0, 1, 5, 4), (2, 6, 7, 3), (0, 4, 6, 2), (1, 3, 7, 5)]
    mesh = bpy.data.meshes.new("b")
    mesh.from_pydata(v, [], f)
    mesh.materials.append(material)
    bpy.context.collection.objects.link(bpy.data.objects.new("b", mesh))


def stage() -> None:
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.eevee.taa_render_samples = 12
    scene.view_settings.view_transform = "Standard"
    world = bpy.data.worlds.new("w")
    scene.world = world
    world.use_nodes = True
    bg = next(n for n in world.node_tree.nodes if n.type == "BACKGROUND")
    bg.inputs["Color"].default_value = (0.75, 0.80, 0.90, 1.0)
    bg.inputs["Strength"].default_value = 0.75
    sun = bpy.data.lights.new("sun", "SUN")
    sun.energy = 2.6
    sun.color = (1.0, 0.9, 0.76)
    sun.angle = 0.03
    o = bpy.data.objects.new("sun", sun)
    o.rotation_euler = (math.radians(46), 0.0, math.radians(32))
    scene.collection.objects.link(o)


def camera(eye, target, lens, size, path: Path) -> None:
    scene = bpy.context.scene
    cam = bpy.data.cameras.new("c")
    cam.lens = lens
    o = bpy.data.objects.new("c", cam)
    scene.collection.objects.link(o)
    scene.camera = o
    e = Vector((eye[0], -eye[2], eye[1]))
    t = Vector((target[0], -target[2], target[1]))
    o.location = e
    o.rotation_euler = (t - e).to_track_quat("-Z", "Y").to_euler()
    scene.render.resolution_x, scene.render.resolution_y = size
    scene.render.filepath = str(path)
    bpy.ops.render.render(write_still=True)


def shop(kind: str, out: Path) -> None:
    far = kind.endswith("_far")
    base = kind[:-4] if far else kind
    prep.clear_scene()
    stage()
    material = prep.atlas_material(ASSETS / "shop_atlas.png")
    nodes = load("kit.glb", material)
    if base in ("carrom", "salon"):  # these two stand without a counter
        bpy.data.objects.remove(nodes["counter"], do_unlink=True)
    if base != "kit":
        nodes = load(f"goods_{base}.glb", material)
        bpy.data.objects.remove(nodes["near" if far else "far"], do_unlink=True)
    wall = plain("wall", (0.55, 0.38, 0.28))
    board = plain("board", (0.12, 0.28, 0.26))
    road = plain("road", (0.2, 0.18, 0.16))
    for s in (-1, 1):
        block((min(s * 1.61, s * 2.5), 0.0, -0.2), (max(s * 1.61, s * 2.5), 3.5, 0.0), wall)
    block((-1.61, 2.46, -0.2), (1.61, 3.5, -0.001), wall)
    block((-1.55, 2.5, 0.0), (1.55, 3.05, 0.03), board)  # where the game's signboard goes
    block((-5.0, -0.1, -0.0), (5.0, 0.0, 6.0), road)
    block((-5.0, -0.1, -3.0), (5.0, -0.001, 0.0), road)
    lamp = bpy.data.lights.new("in", "AREA")
    lamp.energy = 14.0
    lamp.size = 1.4
    lamp.color = (0.95, 0.97, 1.0)
    o = bpy.data.objects.new("in", lamp)
    o.location = (0.0, 0.5, 2.15)
    o.rotation_euler = (math.radians(25), 0.0, 0.0)
    bpy.context.scene.collection.objects.link(o)
    camera((1.25, 1.6, 3.0), (0.0, 1.12, -0.5), 33, (900, 720), out / f"{kind}.png")


def petrol(out: Path) -> None:
    prep.clear_scene()
    stage()
    material = prep.atlas_material(ASSETS / "shop_atlas.png")
    nodes = load("petrol_bunk.glb", material)
    bpy.data.objects.remove(nodes["far"], do_unlink=True)
    layout = json.loads((ASSETS / "shops_manifest.json").read_text(encoding="utf-8"))["layout"]["petrol_bunk"]
    for i, (x, y, z) in enumerate(layout["island_positions"]):
        island = nodes["island"] if i == 0 else nodes["island"].copy()
        if i:
            bpy.context.collection.objects.link(island)
        island.location = (x, -z, y)
        for px, py, _pz in layout["pump_offsets_on_island"]:
            pump = nodes["pump"].copy()
            bpy.context.collection.objects.link(pump)
            pump.location = (x + px, -z, y + py)
    bpy.data.objects.remove(nodes["pump"], do_unlink=True)
    block((-30.0, -0.1, -30.0), (30.0, 0.0, 30.0), plain("road", (0.12, 0.11, 0.1)))
    camera((8.5, 1.6, 13.5), (0.0, 2.3, -1.0), 32, (1500, 850), out / "petrol.png")
    camera((3.6, 1.6, 4.6), (0.0, 1.0, 0.6), 35, (900, 720), out / "petrol_pump.png")
    prep.clear_scene()
    stage()
    material = prep.atlas_material(ASSETS / "shop_atlas.png")
    nodes = load("petrol_bunk.glb", material)
    for name, o in nodes.items():
        if name != "far":
            bpy.data.objects.remove(o, do_unlink=True)
    block((-30.0, -0.1, -30.0), (30.0, -0.001, 30.0), plain("road2", (0.12, 0.11, 0.1)))
    camera((8.5, 1.6, 13.5), (0.0, 2.3, -1.0), 32, (900, 510), out / "petrol_far.png")


def jerrycan(out: Path) -> None:
    prep.clear_scene()
    stage()
    load("jerrycan.glb", prep.atlas_material(ASSETS / "shop_atlas.png"))
    block((-2.0, -0.1, -2.0), (2.0, 0.0, 2.0), plain("road", (0.2, 0.18, 0.16)))
    camera((0.55, 0.55, 0.65), (0.0, 0.16, 0.0), 50, (600, 600), out / "jerrycan.png")


def main() -> None:
    argv = sys.argv[sys.argv.index("--") + 1:]
    out = Path(argv[0])
    out.mkdir(parents=True, exist_ok=True)
    for name in argv[1:]:
        if name == "petrol":
            petrol(out)
        elif name == "jerrycan":
            jerrycan(out)
        else:
            shop(name, out)
        print("SHOT", name, flush=True)


if __name__ == "__main__":
    main()
