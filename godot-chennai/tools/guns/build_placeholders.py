"""Builds the realistic placeholder guns (13 Dec 2026) until the owner approves real models from
suggestions/2026-12-13-godot-gun-model-shortlist.md. Original, made here from primitives: no
outside asset, no brand.

  blender -b --python tools/guns/build_placeholders.py -- <out_dir> [<render_dir>]

Writes <out_dir>/<id>.glb for each gun: the grip at the origin, the barrel along Godot's +Z, up +Y,
metres, the muzzle and fore-end where `assets/combat/guns/<id>.tres` says (`muzzle`, `foregrip`).
With <render_dir> it also renders a side and a three-quarter view of each to look at.
"""
import math
import os
import sys

import bpy
import bmesh
from mathutils import Matrix, Vector

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = ARGS[0] if ARGS else "assets/weapons/guns"
RENDER = ARGS[1] if len(ARGS) > 1 else ""


def g2b(x, y, z):
    """Godot (x right, y up, z back-to-front of the barrel) to Blender (glTF export turns it back)."""
    return Vector((x, -z, y))


def clear():
    bpy.ops.wm.read_factory_settings(use_empty=True)


_mats = {}


def mat(name, rgb, metal, rough):
    if name in _mats:
        return _mats[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    p = m.node_tree.nodes["Principled BSDF"]
    p.inputs["Base Color"].default_value = (*rgb, 1.0)
    p.inputs["Metallic"].default_value = metal
    p.inputs["Roughness"].default_value = rough
    _mats[name] = m
    return m


def palette():
    return {
        "gunmetal": mat("gunmetal", (0.045, 0.047, 0.052), 0.85, 0.38),
        "steel": mat("steel", (0.32, 0.32, 0.33), 0.9, 0.3),
        "iron": mat("rough_iron", (0.16, 0.15, 0.14), 0.7, 0.78),
        "polymer": mat("polymer", (0.03, 0.03, 0.032), 0.0, 0.72),
        "wood": mat("walnut", (0.27, 0.12, 0.045), 0.0, 0.55),
        "wood_raw": mat("raw_wood", (0.42, 0.26, 0.13), 0.0, 0.8),
        "glass": mat("lens", (0.05, 0.08, 0.1), 0.2, 0.08),
    }


def _obj(name, bm, material, bevel=0.0):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(ob)
    me.materials.append(material)
    if bevel > 0.0:
        mod = ob.modifiers.new("bevel", "BEVEL")
        mod.width = bevel
        mod.segments = 2
        mod.limit_method = "ANGLE"
    for f in me.polygons:
        f.use_smooth = False
    return ob


def box(name, size, at, material, bevel=0.0015, rot_x=0.0):
    """size and at in Godot axes (x, y, z); rot_x tilts about the gun's x axis (degrees, Godot)."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    sx, sy, sz = size
    bmesh.ops.scale(bm, vec=Vector((sx, sz, sy)), verts=bm.verts)
    if rot_x:
        bmesh.ops.rotate(bm, cent=Vector((0, 0, 0)), matrix=Matrix.Rotation(math.radians(rot_x), 3, "X"), verts=bm.verts)
    bmesh.ops.translate(bm, vec=g2b(*at), verts=bm.verts)
    return _obj(name, bm, material, bevel)


def tube(name, r0, r1, z0, z1, x, y, material, segs=16, hollow=0.0):
    """A round part along the barrel axis from z0 to z1 (Godot), radius r0 to r1."""
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=segs, radius1=r0, radius2=r1, depth=abs(z1 - z0))
    # create_cone is along Blender Z; turn it onto Blender -Y (Godot +Z).
    bmesh.ops.rotate(bm, cent=Vector((0, 0, 0)), matrix=Matrix.Rotation(math.radians(90), 3, "X"), verts=bm.verts)
    bmesh.ops.translate(bm, vec=g2b(x, y, (z0 + z1) * 0.5), verts=bm.verts)
    ob = _obj(name, bm, material)
    for f in ob.data.polygons:
        f.use_smooth = True
    if hollow > 0.0:
        bore = tube(name + "_bore", hollow, hollow, z1 - 0.004, z1 + 0.001, x, y, _mats["polymer"], segs)
        return ob
    return ob


def ring(name, r, thick, at, material, axis="X", segs=16):
    bm = bmesh.new()
    bmesh.ops.create_circle(bm, cap_ends=False, radius=r, segments=segs)
    edges = bm.edges[:]
    geom = bmesh.ops.extrude_edge_only(bm, edges=edges)
    verts = [e for e in geom["geom"] if isinstance(e, bmesh.types.BMVert)]
    bmesh.ops.translate(bm, vec=Vector((0, 0, thick)), verts=verts)
    if axis == "X":
        bmesh.ops.rotate(bm, cent=Vector((0, 0, 0)), matrix=Matrix.Rotation(math.radians(90), 3, "Y"), verts=bm.verts)
    bmesh.ops.translate(bm, vec=g2b(*at) - Vector((thick * 0.5, 0, 0)), verts=bm.verts)
    ob = _obj(name, bm, material)
    ob.modifiers.new("solid", "SOLIDIFY").thickness = 0.003
    return ob


def country_pistol(m):
    # A back-street single shot: a plain steel tube, a rough welded block, a hand-cut wooden grip,
    # a bent-wire trigger guard and a big hammer. Muzzle (0, 0.046, 0.205).
    tube("barrel", 0.0115, 0.0115, 0.025, 0.205, 0, 0.046, m["iron"], hollow=0.0055)
    tube("breech_band", 0.0135, 0.0135, 0.03, 0.045, 0, 0.046, m["iron"])
    box("frame", (0.026, 0.038, 0.08), (0, 0.038, 0.012), m["iron"], 0.003)
    box("hammer", (0.012, 0.03, 0.014), (0, 0.068, -0.03), m["iron"], 0.002, rot_x=-25)
    box("grip", (0.03, 0.105, 0.044), (0, -0.018, -0.018), m["wood_raw"], 0.006, rot_x=14)
    box("grip_cap", (0.032, 0.01, 0.046), (0, -0.071, -0.03), m["iron"], 0.002, rot_x=14)
    box("trigger", (0.005, 0.026, 0.006), (0, 0.005, 0.03), m["iron"], 0.001, rot_x=-10)
    ring("guard", 0.019, 0.004, (0, 0.006, 0.032), m["iron"])
    box("sight", (0.004, 0.008, 0.006), (0, 0.061, 0.195), m["iron"], 0.001)


def service_rifle(m):
    # Assault-style service rifle: receiver, curved magazine, wooden handguard, gas tube, barrel with
    # a flash hider, front sight post, fixed stock, pistol grip. Muzzle (0, 0.055, 0.74); fore-end
    # (0, 0.02, 0.36).
    box("receiver", (0.042, 0.06, 0.30), (0, 0.05, 0.1), m["gunmetal"], 0.004)
    box("cover", (0.038, 0.02, 0.24), (0, 0.088, 0.08), m["gunmetal"], 0.006)
    box("rear_sight", (0.02, 0.018, 0.03), (0, 0.1, 0.2), m["gunmetal"], 0.002)
    box("handguard_lo", (0.048, 0.042, 0.22), (0, 0.042, 0.36), m["wood"], 0.008)
    tube("gas_tube", 0.012, 0.012, 0.23, 0.48, 0, 0.083, m["gunmetal"])
    tube("barrel", 0.0105, 0.0105, 0.25, 0.70, 0, 0.055, m["gunmetal"])
    tube("flash_hider", 0.0135, 0.0125, 0.69, 0.74, 0, 0.055, m["gunmetal"], hollow=0.006)
    box("front_sight", (0.012, 0.055, 0.016), (0, 0.08, 0.6), m["gunmetal"], 0.002)
    box("front_post", (0.004, 0.02, 0.004), (0, 0.112, 0.6), m["gunmetal"], 0.0)
    for i, (y, z, ang) in enumerate([(-0.03, 0.17, -8), (-0.085, 0.185, -18), (-0.135, 0.21, -28)]):
        box("mag_%d" % i, (0.028, 0.06, 0.05), (0, y, z), m["polymer"], 0.003, rot_x=ang)
    box("trigger_guard", (0.008, 0.008, 0.07), (0, -0.012, 0.03), m["gunmetal"], 0.002)
    box("grip", (0.03, 0.1, 0.04), (0, -0.035, -0.012), m["polymer"], 0.006, rot_x=18)
    box("stock_neck", (0.035, 0.05, 0.12), (0, 0.03, -0.1), m["wood"], 0.006, rot_x=-6)
    box("stock", (0.04, 0.11, 0.2), (0, 0.0, -0.23), m["wood"], 0.008, rot_x=-6)
    box("butt_plate", (0.042, 0.115, 0.012), (0, -0.01, -0.335), m["polymer"], 0.003, rot_x=-6)


def hunting_rifle(m):
    # Old bolt-action hunting rifle: one long walnut stock, a blued barrel, the receiver, the bolt
    # and its handle, a telescopic sight on two rings. Muzzle (0, 0.06, 0.88); fore-end (0, 0.005, 0.34).
    box("forestock", (0.044, 0.05, 0.42), (0, 0.03, 0.3), m["wood"], 0.01)
    tube("barrel", 0.0105, 0.0085, 0.12, 0.88, 0, 0.06, m["gunmetal"], hollow=0.004)
    tube("receiver", 0.016, 0.016, -0.06, 0.14, 0, 0.058, m["gunmetal"])
    tube("bolt", 0.009, 0.009, -0.1, -0.02, 0, 0.058, m["steel"])
    box("bolt_arm", (0.05, 0.008, 0.01), (0.028, 0.056, -0.04), m["steel"], 0.002)
    tube("bolt_knob", 0.008, 0.008, -0.046, -0.034, 0.055, 0.056, m["steel"])
    tube("scope", 0.0145, 0.0145, -0.04, 0.2, 0, 0.118, m["gunmetal"])
    tube("scope_bell", 0.0145, 0.021, 0.2, 0.25, 0, 0.118, m["gunmetal"])
    tube("scope_eye", 0.018, 0.0145, -0.08, -0.04, 0, 0.118, m["gunmetal"])
    tube("lens", 0.019, 0.019, 0.249, 0.252, 0, 0.118, m["glass"])
    for z in (0.02, 0.13):
        box("ring_%d" % int(z * 100), (0.012, 0.05, 0.012), (0, 0.092, z), m["gunmetal"], 0.002)
    box("trigger_guard", (0.008, 0.008, 0.07), (0, -0.016, 0.02), m["gunmetal"], 0.002)
    box("wrist", (0.034, 0.085, 0.1), (0, 0.0, -0.05), m["wood"], 0.01, rot_x=12)
    box("butt", (0.04, 0.12, 0.26), (0, -0.015, -0.22), m["wood"], 0.012, rot_x=-4)
    box("butt_pad", (0.042, 0.125, 0.014), (0, -0.02, -0.352), m["polymer"], 0.004, rot_x=-4)


GUNS = {"country_pistol": country_pistol, "service_rifle": service_rifle, "hunting_rifle": hunting_rifle}


def export(gid):
    os.makedirs(OUT, exist_ok=True)
    for ob in bpy.context.scene.objects:
        ob.select_set(True)
    path = os.path.join(OUT, gid + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_apply=True,
                              export_yup=True, export_texcoord=False, export_normals=True)
    tris = 0
    deps = bpy.context.evaluated_depsgraph_get()
    for ob in bpy.context.scene.objects:
        if ob.type == "MESH":
            me = ob.evaluated_get(deps).to_mesh()
            me.calc_loop_triangles()
            tris += len(me.loop_triangles)
    print("gun %s: %d triangles -> %s" % (gid, tris, path))


def render(gid):
    os.makedirs(RENDER, exist_ok=True)
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE" if "BLENDER_EEVEE" in [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items] else "BLENDER_WORKBENCH"
    scene.render.resolution_x = 960
    scene.render.resolution_y = 480
    world = bpy.data.worlds.new("w")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.55, 0.57, 0.6, 1)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.9
    scene.world = world
    sun = bpy.data.lights.new("sun", "SUN")
    sun.energy = 3.5
    so = bpy.data.objects.new("sun", sun)
    so.rotation_euler = (math.radians(50), math.radians(10), math.radians(30))
    bpy.context.collection.objects.link(so)
    cam = bpy.data.cameras.new("cam")
    cam.type = "ORTHO"
    co = bpy.data.objects.new("cam", cam)
    bpy.context.collection.objects.link(co)
    scene.camera = co
    xs = [v for ob in scene.objects if ob.type == "MESH" for v in ob.bound_box]
    span = max(0.3, max(-(ob.location.y) for ob in scene.objects) + 0.0)
    length = {"country_pistol": 0.32, "service_rifle": 1.15, "hunting_rifle": 1.3}[gid]
    cam.ortho_scale = length * 1.08
    mid_y = -({"country_pistol": 0.09, "service_rifle": 0.2, "hunting_rifle": 0.26}[gid])
    for view, loc, rot in [("side", (0.9, mid_y, 0.02), (math.radians(90), 0, math.radians(90))),
                           ("three_quarter", (0.7, mid_y + 0.55, 0.35), None)]:
        co.location = loc
        if rot:
            co.rotation_euler = rot
        else:
            d = Vector((0, mid_y, 0.02)) - Vector(loc)
            co.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = os.path.join(RENDER, "%s_%s.png" % (gid, view))
        bpy.ops.render.render(write_still=True)


for gid, build in GUNS.items():
    clear()
    _mats.clear()
    m = palette()
    build(m)
    export(gid)
    if RENDER:
        render(gid)
