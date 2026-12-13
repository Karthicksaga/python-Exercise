"""Renders a vehicle model for review in Blender: doors shut, doors open, the cabin through the
driver's doorway, and (buses) the stairwell. For the cut doors, cleared doorways and bus stairwells
made by `cut_doors.py`, `clear_doorways.py` and `clear_stairwell.py` (owner rule of 12 Dec: every
design is made and looked at in Blender).

    blender --background --factory-startup --python tools/models/render_vehicle_review.py -- \
        <out_dir> <model> [model ...]

Reads `assets/vehicles/<model>.glb` and its manifest (`doors`, `entry`, `driver`); each door node is
turned about its manifest hinge by its `open_deg`. Writes `<out_dir>/<model>_<view>.png`.
"""
import json
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
VEHICLES = os.path.join(ROOT, "assets", "vehicles")
SIZE = (960, 640)


def to_blender(p):
    """glTF (x, y up, z back) to Blender (x, y = -z, z up)."""
    return Vector((p[0], -p[2], p[1]))


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    # Workbench with the model's own textures and lit studio shading: light on memory, and the shape
    # is what is reviewed.
    scene.render.engine = "BLENDER_WORKBENCH"
    scene.display.shading.light = "STUDIO"
    scene.display.shading.color_type = "TEXTURE"
    scene.display.shading.show_shadows = True
    scene.display.shading.show_cavity = True
    # As the game draws it: single-sided faces are not seen from behind.
    scene.display.shading.show_backface_culling = True
    scene.render.film_transparent = False
    scene.render.resolution_x, scene.render.resolution_y = SIZE
    world = bpy.data.worlds.new("w")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.75, 0.8, 0.85, 1.0)
    world.node_tree.nodes["Background"].inputs[1].default_value = 0.9
    scene.world = world
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 3.5
    sun.rotation_euler = (math.radians(50), math.radians(10), math.radians(35))
    scene.collection.objects.link(sun)
    bpy.ops.mesh.primitive_plane_add(size=60)
    ground = bpy.context.active_object
    mat = bpy.data.materials.new("ground")
    mat.diffuse_color = (0.35, 0.34, 0.32, 1)
    mat.use_nodes = True
    mat.node_tree.nodes["Principled BSDF"].inputs[0].default_value = (0.35, 0.34, 0.32, 1)
    ground.data.materials.append(mat)
    return scene


def camera(scene, eye, at, lens=28):
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.data.lens = lens
    cam.data.clip_start = 0.05
    scene.collection.objects.link(cam)
    cam.location = eye
    cam.rotation_euler = (Vector(at) - Vector(eye)).to_track_quat("-Z", "Y").to_euler()
    scene.camera = cam
    return cam


def shoot(scene, path):
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    print("wrote", path)


def door_objects(doors):
    found = []
    for d in doors:
        ob = bpy.data.objects.get(d["node"])
        if ob is not None:
            found.append((ob, d, ob.matrix_world.copy()))
    return found


def open_doors(found, share):
    for ob, d, rest in found:
        hinge = to_blender(d["hinge"])
        turn = Matrix.Translation(hinge) @ Matrix.Rotation(math.radians(d["open_deg"] * share), 4, "Z") @ Matrix.Translation(-hinge)
        ob.matrix_world = turn @ rest


def review(model, out_dir):
    scene = reset()
    with open(os.path.join(VEHICLES, model + ".json"), encoding="utf-8") as f:
        manifest = json.load(f)
    bpy.ops.import_scene.gltf(filepath=os.path.join(VEHICLES, model + ".glb"))
    meshes = [o for o in scene.objects if o.type == "MESH" and o.name != "Plane"]
    lo = Vector((min((o.matrix_world @ Vector(c))[i] for o in meshes for c in o.bound_box) for i in range(3)))
    hi = Vector((max((o.matrix_world @ Vector(c))[i] for o in meshes for c in o.bound_box) for i in range(3)))
    mid = (lo + hi) * 0.5
    half = (hi - lo) * 0.5
    entry = manifest.get("entry", {})
    side = 1.0 if entry.get("side", 1) in ("right", 1) else -1.0
    point = entry.get("point", [half.x * side, 0.0, 0.0])
    door_y = -float(point[2])
    found = door_objects(manifest.get("doors", []))
    reach = max(half.x, half.y)
    front = Vector((side * (half.x + reach * 1.6), mid.y - reach * 1.4, hi.z + 0.8))
    camera(scene, front, mid)
    shoot(scene, os.path.join(out_dir, "%s_shut.png" % model))
    open_doors(found, 1.0)
    shoot(scene, os.path.join(out_dir, "%s_open.png" % model))
    # The driver's doorway, from 2 m out at eye height, looking across the cabin.
    eye_z = lo.z + min(1.5, (hi.z - lo.z) * 0.75)
    camera(scene, Vector((side * (half.x + 2.2), door_y + 0.3, eye_z)), Vector((0.0, door_y - 0.1, lo.z + (hi.z - lo.z) * 0.4)), lens=24)
    shoot(scene, os.path.join(out_dir, "%s_cabin.png" % model))
    if found and not entry.get("aisle"):
        # From the driver's eye, doors shut, out through the driver's window: it must stay clear.
        open_doors(found, 0.0)
        eye = Vector((side * max(0.1, half.x - 0.55), door_y - 0.45, lo.z + (hi.z - lo.z) * 0.72))
        camera(scene, eye, eye + Vector((side * 1.0, 0.25, -0.1)), lens=16)
        shoot(scene, os.path.join(out_dir, "%s_inside.png" % model))
    if entry.get("aisle"):
        # The stairwell from the foot of the steps.
        camera(scene, Vector((side * (half.x + 1.2), door_y, lo.z + 1.6)), Vector((side * (half.x - 1.0), door_y, lo.z + 0.5)), lens=20)
        shoot(scene, os.path.join(out_dir, "%s_steps.png" % model))


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out_dir, models = argv[0], argv[1:]
    os.makedirs(out_dir, exist_ok=True)
    for m in models:
        review(m, out_dir)


main()
