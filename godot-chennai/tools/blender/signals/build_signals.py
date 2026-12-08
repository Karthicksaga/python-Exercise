"""Builds the traffic-signal prototype GLBs from the Sketchfab downloads (review only, assets/real/signals/).

    blender -b --factory-startup --python build_signals.py -- <cache folder> <out folder> [ids...]

Each GLB: Body (LOD0), BodyFar (LOD1), LensR / LensA / LensG (one mesh per aspect, no lit colour,
so the game lights one aspect per instance). Metres, origin at the pole foot, head faces +Z (glTF),
a mast arm (if any) reaches toward +X. Textures are re-encoded as PNG at <= 1024 px.
Sources (licence CC BY, rows in assets/LICENSES.md): SIG1 kunkun, SIG2 Pieter Ferreira, SIG5 Signalrenders.
"""
import bpy
import bmesh
import sys
import math
import os
from mathutils import Matrix

ARGS = sys.argv[sys.argv.index("--") + 1:]
CACHE, OUT, WANT = ARGS[0], ARGS[1], ARGS[2:]


def reset(tag):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=CACHE + "/" + tag + "/scene.gltf")
    objs = {o.name: o for o in bpy.data.objects if o.type == "MESH"}
    for o in objs.values():  # bake the node hierarchy into the mesh
        m = o.matrix_world.copy()
        o.parent = None
        o.data.transform(m)
        o.matrix_world = Matrix.Identity(4)
    return objs


def xf(objs, M):
    for o in objs:
        o.data.transform(M)
        if M.determinant() < 0:
            o.data.flip_normals()


def join(objs, name):
    for o in bpy.context.selected_objects:
        o.select_set(False)
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1:
        bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active
    o.name = name
    o.data.name = name
    return o


def decimate(o, ratio):
    bpy.context.view_layer.objects.active = o
    md = o.modifiers.new("d", "DECIMATE")
    md.ratio = ratio
    bpy.ops.object.modifier_apply(modifier="d")


def tris(o):
    return sum(len(p.vertices) - 2 for p in o.data.polygons)


def lens_mat():
    m = bpy.data.materials.new("lens")
    m.use_nodes = True
    return m


def split_faces(o, pred):
    """Move the faces for which pred(face, uv_layer) holds into a new object."""
    bm = bmesh.new()
    bm.from_mesh(o.data)
    uv = bm.loops.layers.uv.active
    pick = {f.index for f in bm.faces if pred(f, uv)}
    bm2 = bm.copy()
    bm2.faces.ensure_lookup_table()
    bmesh.ops.delete(bm2, geom=[f for f in bm2.faces if f.index not in pick], context="FACES")
    me = bpy.data.meshes.new("l")
    bm2.to_mesh(me)
    bm2.free()
    for m in o.data.materials:
        me.materials.append(m)
    bm.faces.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.index in pick], context="FACES")
    bm.to_mesh(o.data)
    bm.free()
    ob = bpy.data.objects.new("l", me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


PAINT = {  # linear base colours per source material: black polycarbonate housing, galvanised steel pole
    "polycarbonate_signal": (0.025, 0.026, 0.03, 1.0),
    "inner_visor": (0.008, 0.008, 0.01, 1.0),
    "Material": (0.06, 0.06, 0.065, 1.0),
    "pole_steel": (0.42, 0.44, 0.45, 1.0),
}


def vertex_colour(o):
    """Body in one material: each source material's base colour goes to a vertex colour."""
    mats = list(o.data.materials)
    col = o.data.color_attributes.new("Col", "BYTE_COLOR", "CORNER")
    for p in o.data.polygons:
        m = mats[p.material_index] if p.material_index < len(mats) else None
        c = PAINT.get(m.name if m else "", (0.5, 0.5, 0.5, 1.0))
        for li in p.loop_indices:
            col.data[li].color = c
    o.data.color_attributes.active_color = col


def finish(tag_out, body, lenses, far_ratio, textured):
    for o in bpy.data.objects:
        o.select_set(False)
    body.name = "Body"
    far = body.copy()
    far.data = body.data.copy()
    far.name = "BodyFar"
    bpy.context.scene.collection.objects.link(far)
    decimate(far, far_ratio)
    for k, o in zip("RAG", lenses):
        o.name = "Lens" + k
        o.data.transform(o.matrix_world)  # primitives carry their place in the object, not the mesh
        o.matrix_world = Matrix.Identity(4)
        o.data.materials.clear()
        o.data.materials.append(lens_mat())
    for im in bpy.data.images:
        if max(im.size) > 1024:
            im.scale(1024, 1024)
        im.file_format = "PNG"
    if not textured:
        for o in (body, far):
            o.data.materials.clear()
            m = bpy.data.materials.new("signal_body")
            m.use_nodes = True
            o.data.materials.append(m)
    for o in [body, far] + list(lenses):
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=OUT + "/" + tag_out + ".glb", export_format="GLB", use_selection=True,
                              export_image_format="AUTO", export_apply=True, export_yup=True,
                              export_vertex_color="ACTIVE", export_active_vertex_color_when_no_material=True)
    print("BUILT", tag_out, "body", tris(body), "far", tris(far), "lens", [tris(o) for o in lenses])


def sig1():
    objs = reset("SIG1")
    keepn = ["Object_4", "Object_28", "Object_18", "Object_26", "Object_22", "Object_24", "Object_32"]
    plates = [objs["Object_5"], objs["Object_19"]]
    for n, o in list(objs.items()):
        if n not in keepn and o not in plates:
            bpy.data.objects.remove(o)
    foot = Matrix.Translation((0.735, 0.115, 0.0))
    mirror = Matrix.Diagonal((1, -1, 1, 1))  # front +Y -> -Y (glTF +Z), arm stays +X
    xf([o for o in bpy.data.objects if o.type == "MESH"], mirror @ foot)
    lens = []
    for k in range(3):
        parts = []
        lo = 4.49 + 0.2475 * (2 - k)  # top third is red
        for pl in plates:
            parts.append(split_faces(pl, lambda f, uv, lo=lo: lo <= f.calc_center_median().z < lo + 0.2475))
        lens.append(join(parts, "L"))
    body = join([bpy.data.objects[n] for n in keepn] + plates, "Body")
    decimate(body, 0.2)
    finish("sig1_mast_kunkun", body, lens, 0.5, True)


def sig2():
    objs = reset("SIG2")
    body = objs["Object_2"]
    low = [v.co for v in body.data.vertices if v.co.z < 0.3]
    cx = sum(v.x for v in low) / len(low)
    cy = sum(v.y for v in low) / len(low)
    xf([body], Matrix.Translation((-cx, -cy, 0.0)))
    # the three lit discs are in the emissive map at these UV circles
    disc = {"R": (0.420, 0.326), "A": (0.297, 0.342), "G": (0.174, 0.342)}
    lens = []
    for k in "RAG":
        cu, cv = disc[k]

        def pred(f, uv, cu=cu, cv=cv):
            u = sum(lp[uv].uv.x for lp in f.loops) / len(f.loops)
            v = sum(lp[uv].uv.y for lp in f.loops) / len(f.loops)
            return (u - cu) ** 2 + (v - cv) ** 2 < 0.055 ** 2
        lens.append(split_faces(body, pred))
    for m in body.data.materials:  # the baked lit colours go
        b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        for lk in list(m.node_tree.links):
            if lk.to_node == b and lk.to_socket.name.startswith("Emission"):
                m.node_tree.links.remove(lk)
        b.inputs["Emission Strength"].default_value = 0.0
    for im in list(bpy.data.images):
        if "emissive" in im.name:
            bpy.data.images.remove(im)
    finish("sig2_kerb_ferreira", body, lens, 0.4, True)


def cyl(r1, r2, depth, loc, rot=(0, 0, 0), verts=12, name="p"):
    bpy.ops.mesh.primitive_cone_add(radius1=r1, radius2=r2, depth=depth, vertices=verts, location=loc, rotation=rot)
    o = bpy.context.active_object
    o.name = name
    o.data.materials.append(bpy.data.materials["pole_steel"])
    return o


def sig5():
    objs = reset("SIG5")
    keep = ["Object_10", "Object_11", "Object_12", "Object_14", "Object_15", "Object_16", "Object_18", "Object_19", "Object_20"]
    for n, o in list(objs.items()):
        if n not in keep:
            bpy.data.objects.remove(o)
    head = [bpy.data.objects[n] for n in keep]
    hz = 2.65
    xf(head, Matrix.Translation((-0.015, 0.0, hz)))
    pm = bpy.data.materials.new("pole_steel")
    pm.use_nodes = True
    b = next(n for n in pm.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Base Color"].default_value = (0.5, 0.52, 0.53, 1)
    parts = list(head)
    py = 0.30
    parts.append(cyl(0.085, 0.07, 4.0, (0, py, 2.0), name="pole"))
    parts.append(cyl(0.16, 0.12, 0.5, (0, py, 0.25), verts=16, name="foot"))
    parts.append(cyl(0.07, 0.0, 0.15, (0, py, 4.07), name="cap"))
    for z in (hz + 0.25, hz + 0.95):
        parts.append(cyl(0.03, 0.03, 0.26, (0, py - 0.12, z), rot=(math.pi / 2, 0, 0), name="strap"))
    lens = []
    for zc in (1.02, 0.62, 0.22):  # R top, A, G
        bpy.ops.mesh.primitive_cone_add(radius1=0.125, radius2=0.125, depth=0.02, vertices=24,
                                        location=(0.0, 0.03, zc + hz), rotation=(math.pi / 2, 0, 0))
        lens.append(bpy.context.active_object)
    body = join(parts, "Body")
    vertex_colour(body)
    finish("sig5_kerb_sinowatcher", body, lens, 0.4, False)


os.makedirs(OUT, exist_ok=True)
for name, fn in (("sig1", sig1), ("sig2", sig2), ("sig5", sig5)):
    if not WANT or name in WANT:
        fn()
