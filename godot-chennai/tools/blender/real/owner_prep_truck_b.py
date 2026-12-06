"""Prepare owner-supplied file 15 (a photo-scan truck: one fused mesh, wheels not separable).

    blender -b --factory-startup --python tools/blender/real/owner_prep_truck_b.py -- <out.glb>

Puts the model in the game frame (front +Y, 5.2 m long, on the ground), cuts the scanned tyres out of the body
(faces inside four wheel discs at measured axle positions) and adds four clean tyre-and-hub wheels as separate objects,
so the normal pipeline (owner_models.py, conf truck_b) finds wheels. Axles were read off the built model's side view."""
import math
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
import common as c  # noqa: E402

ROOT = Path(__file__).resolve().parents[3]
SRC = [f for f in sorted((ROOT / "Asserts").glob("*.glb")) if "tata_truck" in f.name][0]
AXLES_Y = (1.70, -1.40)   # front, rear (Blender +Y = front)
X_OUT = 0.93              # wheel centre, each side
R = 0.46
WIDTH = 0.30


def cylinder(name: str, radius: float, width: float, x: float, y: float, z: float, mat_rubber, mat_hub):
    bm = bmesh.new()
    seg = 24
    for hub, (rad, w, mi) in enumerate(((radius, width, 0), (radius * 0.55, width + 0.02, 1))):
        ring = []
        for sgn in (-1, 1):
            ring.append([bm.verts.new((sgn * w / 2, rad * math.cos(2 * math.pi * k / seg), rad * math.sin(2 * math.pi * k / seg))) for k in range(seg)])
        for k in range(seg):
            f = bm.faces.new((ring[0][k], ring[0][(k + 1) % seg], ring[1][(k + 1) % seg], ring[1][k])); f.material_index = mi
        for r in ring:
            f = bm.faces.new(r if r is ring[1] else r[::-1]); f.material_index = mi
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me); bm.free()
    me.materials.append(mat_rubber); me.materials.append(mat_hub)
    ob = bpy.data.objects.new(name, me)
    ob.location = (x, y, z)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def mat(name: str, rgb):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*rgb, 1.0)
    m.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.9
    return m


def main() -> None:
    out = Path(sys.argv[sys.argv.index("--") + 1])
    c.reset(); c.import_gltf(str(SRC)); c.apply_transforms()
    c.orient("-x", kind="vehicle"); c.scale_to(5.2, "length"); c.ground(); c.apply_transforms()
    cut = 0
    for o in c.meshes():
        bm = bmesh.new(); bm.from_mesh(o.data)
        dead = []
        for f in bm.faces:
            p = o.matrix_world @ f.calc_center_median()
            if abs(p.x) > 0.5 and any((p.y - ay) ** 2 + (p.z - R) ** 2 < (R + 0.14) ** 2 for ay in AXLES_Y):
                dead.append(f)
        cut += len(dead)
        bmesh.ops.delete(bm, geom=dead, context="FACES")
        bm.to_mesh(o.data); bm.free()
    print("CUT faces", cut)
    rub, hub = mat("rubber", (0.035, 0.035, 0.04)), mat("hub", (0.45, 0.45, 0.47))
    for i, (sx, ay) in enumerate(((-1, AXLES_Y[0]), (1, AXLES_Y[0]), (-1, AXLES_Y[1]), (1, AXLES_Y[1]))):
        cylinder(f"tyre_{i}", R, WIDTH, sx * X_OUT, ay, R, rub, hub)
    # glTF export converts Blender +Y (front) to -Z, so the next import has the front on +Y again
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(filepath=str(out), export_format="GLB", use_selection=False)
    print("PREP_DONE", out)


main()
