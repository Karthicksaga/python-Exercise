"""A vehicle's far model collapsed again from its near model, for `tools/models/lod_from_near.py` to paint.

    blender -b --factory-startup --python tools/blender/real/far_rebuild.py -- <near.glb> <out_far.glb> <target_tris> [wheel_tris] [min_part_m] [weld_m]

Bug 7 of the owner's list ("cars changing colour"): `owner_lod1.py` collapsed the near model with its
UV seams in place; on the owner's coupes that left a far body of torn, flipped shards (widebody_coupe,
compact_coupe, super_gt: dark splinters across the bonnet seen in Blender, 13 Dec). Here the shut
doors are joined into the body, the inside `cut_doors.py` added (door linings, cabin, seats) is dropped
(nothing of it shows from 28 m), the mesh is welded with its texture coordinates removed (the far
surface's materials and coordinates are given back afterwards from the near model by
`lod_from_near.py`), so the collapse is no longer stopped at seams, and the normals are smoothed by
angle. Wheels collapse on their own to wheel_tris each. Every node (wheels, lamps, anchors) is kept.

A model made of many loose little pieces (the sport bike) stops collapsing far above its budget, each
piece keeping a few triangles: min_part_m drops the pieces whose box diagonal is under it first, and
weld_m joins corners that near each other (0.5 mm by default), which joins pieces into one surface.
"""
import math
import sys
from pathlib import Path

import bpy
import bmesh
from mathutils import Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, str(Path(__file__).resolve().parent))
import common as c  # noqa: E402

INSIDE = {"door_lining", "cabin_dark", "cabin_seat"}
WELD = 0.0005
SMOOTH_DEG = 35.0
## Faces no ray from outside reaches are dropped before the collapse (every material is opaque): the
## underside's insides, the engine, the cabin behind the glass, skins doubled under skins. The far
## model's budget (3,000 for a car, G-92) then goes on what can be seen. A face is seen when a ray from
## just off it, in one of RAYS directions it faces, leaves the car.
RAYS = 64
OFF = 0.004


def directions(n):
    out = []
    g = math.pi * (3.0 - math.sqrt(5.0))
    for i in range(n):
        y = 1.0 - 2.0 * (i + 0.5) / n
        r = math.sqrt(1.0 - y * y)
        out.append(Vector((math.cos(g * i) * r, y, math.sin(g * i) * r)))
    return out


def drop_unseen(objs):
    """Deletes the faces of objs no outside ray reaches (all of objs occlude)."""
    verts, polys, owner = [], [], []
    for k, o in enumerate(objs):
        base = len(verts)
        mw = o.matrix_world
        verts.extend(mw @ v.co for v in o.data.vertices)
        for p in o.data.polygons:
            polys.append([base + i for i in p.vertices])
            owner.append((k, p.index))
    tree = BVHTree.FromPolygons(verts, polys)
    dirs = directions(RAYS)
    unseen = {k: [] for k in range(len(objs))}
    dropped = 0
    for (k, pi), poly in zip(owner, polys):
        pts = [verts[i] for i in poly]
        c = sum(pts, Vector()) / len(pts)
        n = (pts[1] - pts[0]).cross(pts[2] - pts[0])
        if n.length < 1e-12:
            unseen[k].append(pi)
            continue
        n.normalize()
        seen = False
        for d in dirs:
            if d.dot(n) <= 0.05:
                continue
            if tree.ray_cast(c + n * OFF, d, 30.0)[0] is None:
                seen = True
                break
        if not seen:
            unseen[k].append(pi)
            dropped += 1
    for k, o in enumerate(objs):
        if not unseen[k]:
            continue
        bm = bmesh.new()
        bm.from_mesh(o.data)
        bm.faces.ensure_lookup_table()
        bmesh.ops.delete(bm, geom=[bm.faces[i] for i in unseen[k]], context="FACES")
        bm.to_mesh(o.data)
        bm.free()
    print("unseen faces dropped", dropped, "of", len(polys))


def strip(o, weld):
    """Drops the inside faces, welds, removes texture coordinates and custom normals."""
    bm = bmesh.new()
    bm.from_mesh(o.data)
    names = [m.name.split(".")[0] if m else "" for m in o.data.materials]
    inside = [f for f in bm.faces if f.material_index < len(names) and names[f.material_index] in INSIDE]
    bmesh.ops.delete(bm, geom=inside, context="FACES")
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=weld)
    bm.to_mesh(o.data)
    bm.free()
    while o.data.uv_layers:
        o.data.uv_layers.remove(o.data.uv_layers[0])
    if o.data.has_custom_normals:
        bpy.context.view_layer.objects.active = o
        bpy.ops.mesh.customdata_custom_splitnormals_clear()


def drop_small(o, size):
    """Deletes the loose pieces of o (faces joined by edges) whose box diagonal is under size."""
    bm = bmesh.new()
    bm.from_mesh(o.data)
    seen, small = set(), []
    for f in bm.faces:
        if f in seen:
            continue
        piece, todo = [], [f]
        seen.add(f)
        while todo:
            g = todo.pop()
            piece.append(g)
            for e in g.edges:
                for h in e.link_faces:
                    if h not in seen:
                        seen.add(h)
                        todo.append(h)
        pts = [o.matrix_world @ v.co for q in piece for v in q.verts]
        span = Vector(max(p[i] for p in pts) - min(p[i] for p in pts) for i in range(3))
        if span.length < size:
            small.extend(piece)
    bmesh.ops.delete(bm, geom=small, context="FACES")
    bm.to_mesh(o.data)
    bm.free()
    print("small pieces dropped, faces", len(small))


def collapse(objs, tris):
    have = c.tri_count(objs)
    if have <= tris or have == 0:
        return
    r = tris / have
    for o in objs:
        bpy.context.view_layer.objects.active = o
        m = o.modifiers.new("d", "DECIMATE")
        m.decimate_type = "COLLAPSE"
        m.ratio = r
        m.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier=m.name)


def trim(objs, all_objs, excess):
    """Where the collapse stopped short of the budget (the sport bike: loose parts and edges it will
    not collapse), deletes the `excess` faces of objs that count for least from far away: the area,
    times the share of the outward directions it is seen from."""
    verts, polys = [], []
    for o in all_objs:
        base = len(verts)
        verts.extend(o.matrix_world @ v.co for v in o.data.vertices)
        polys.extend([base + i for i in p.vertices] for p in o.data.polygons)
    tree = BVHTree.FromPolygons(verts, polys)
    dirs = directions(RAYS)
    scores = []
    for k, o in enumerate(objs):
        mw = o.matrix_world
        for p in o.data.polygons:
            pts = [mw @ o.data.vertices[i].co for i in p.vertices]
            mid = sum(pts, Vector()) / len(pts)
            n = (pts[1] - pts[0]).cross(pts[2] - pts[0])
            area = 0.5 * n.length
            if area < 1e-9:
                scores.append((0.0, k, p.index))
                continue
            n.normalize()
            seen = sum(1 for d in dirs if d.dot(n) > 0.05 and tree.ray_cast(mid + n * OFF, d, 30.0)[0] is None)
            scores.append((area * seen / len(dirs), k, p.index))
    scores.sort()
    gone = {}
    for _score, k, pi in scores[:excess]:
        gone.setdefault(k, []).append(pi)
    for k, faces in gone.items():
        bm = bmesh.new()
        bm.from_mesh(objs[k].data)
        bm.faces.ensure_lookup_table()
        bmesh.ops.delete(bm, geom=[bm.faces[i] for i in faces], context="FACES")
        bm.to_mesh(objs[k].data)
        bm.free()
    print("faces trimmed", excess)


def main() -> None:
    a = sys.argv[sys.argv.index("--") + 1:]
    src, out, target = a[0], a[1], int(a[2])
    wheel_tris = int(a[3]) if len(a) > 3 else 120
    min_part = float(a[4]) if len(a) > 4 else 0.0
    weld = float(a[5]) if len(a) > 5 else WELD
    c.reset()
    c.import_gltf(src)
    meshes = [o for o in c.meshes() if o.data.polygons]
    body = next((o for o in meshes if o.name.split(".")[0] == "body"), None)
    doors = [o for o in meshes if o.name.startswith("door_")]
    if body is not None and doors:
        bpy.ops.object.select_all(action="DESELECT")
        for o in doors:
            o.select_set(True)
        body.select_set(True)
        bpy.context.view_layer.objects.active = body
        bpy.ops.object.join()
    meshes = [o for o in c.meshes() if o.data.polygons]
    wheels = [o for o in meshes if o.name.startswith("wheel_")]
    rest = [o for o in meshes if o not in wheels]
    for o in meshes:
        strip(o, weld)
    drop_unseen(meshes)
    if min_part > 0.0:
        for o in rest:
            drop_small(o, min_part)
    for w in wheels:
        collapse([w], wheel_tris)
    body_tris = max(200, target - c.tri_count(wheels))
    for _pass in range(4):
        # One pass of the modifier can stop well short on a model of many loose pieces (the bikes).
        collapse(rest, body_tris)
    excess = c.tri_count(meshes) - target
    if excess > 0:
        trim(rest, meshes, excess)
    for o in c.meshes():
        bpy.ops.object.select_all(action="DESELECT")
        o.select_set(True)
        bpy.context.view_layer.objects.active = o
        bpy.ops.object.shade_smooth_by_angle(angle=math.radians(SMOOTH_DEG))
    print("far tris", c.tri_count(c.meshes()))
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", use_selection=False, export_apply=True)


main()
