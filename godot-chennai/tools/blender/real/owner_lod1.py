"""A second LOD for a built owner model whose pipeline LOD stalled (UV seams stop the collapse).

    blender -b --factory-startup --python tools/blender/real/owner_lod1.py -- <lod0.glb> <out_lod1.glb> <target_tris> [wheel_tris]

Imports the LOD0 GLB, collapses every mesh by one ratio (wheels to wheel_tris each, everything else to what is left of
the target), ignoring UV borders (at LOD1 distance the texture stretch is not visible) and writes the GLB. Nodes
(wheels, anchors, lights) are kept."""
import sys
from pathlib import Path

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
import common as c  # noqa: E402


def main() -> None:
    a = sys.argv[sys.argv.index("--") + 1:]
    src, out, target = a[0], a[1], int(a[2])
    wheel_tris = int(a[3]) if len(a) > 3 else 120
    c.reset(); c.import_gltf(src)
    meshes = [o for o in c.meshes() if o.data.polygons]
    wheels = [o for o in meshes if o.name.startswith("wheel_")]
    rest = [o for o in meshes if o not in wheels]
    def collapse(objs, tris):
        have = c.tri_count(objs)
        if have <= tris:
            return
        r = tris / have
        for o in objs:
            bpy.context.view_layer.objects.active = o
            m = o.modifiers.new("d", "DECIMATE"); m.decimate_type = "COLLAPSE"; m.ratio = r; m.use_collapse_triangulate = True
            bpy.ops.object.modifier_apply(modifier=m.name)
    for w in wheels:
        collapse([w], wheel_tris)
    collapse(rest, max(200, target - c.tri_count(wheels) - 40))
    print("LOD1 tris", c.tri_count(c.meshes()))
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", use_selection=False, export_apply=False)


main()
