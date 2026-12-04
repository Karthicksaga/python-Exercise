"""Owner-supplied raw models (godot-chennai/Asserts/*.glb, never committed) through the Sketchfab pipeline.

    export TMP=D:/tmp-build TEMP=D:/tmp-build TMPDIR=D:/tmp-build
    blender -b --factory-startup --python tools/blender/real/owner_models.py -- <out_dir> [ids...]

It adds one CONF per raw file (cited as "owner-supplied file N") to `vehicles.CONFS` (sources are read from Asserts/, untouched) and then runs
`vehicles.build` and `vehicles_rework.after_build` exactly as `vehicles.py` does for the numbered picks.
Ids are neutral on purpose (AGENTS.md: no real brands); the raw file names, which carry real maker names,
appear only in `SOURCE_FILES` below and in the licence row. The owner confirmed that all files are free
downloads (4 Dec 2026); the exact author and licence text were not recorded, so the manifests say that.
Paint-out rectangles are read from `python -I tools/blender/real/common.py texsheet <glb> <png>`.
"""
from __future__ import annotations

import math
import os
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import common as c  # noqa: E402
import vehicles as v  # noqa: E402

ASSERTS = c.REPO / "Asserts"

# id -> 1-based position of the raw file in the sorted listing of Asserts/ ("owner-supplied file N"; the raw
# file names carry real maker names, so they are never written down here)
SOURCE_INDEX = {
    "police_suv": 10, "hatch_a": 3, "hatch_b": 4, "mini_hatch": 13, "sedan_b": 14,
    "sport_coupe": 1, "sport_coupe_b": 9, "super_gt": 2, "electric_suv": 11,
    "truck_a": 5, "truck_b": 15, "green_bike": 6, "sport_bike": 12, "cruiser_bike": 7,
    "loco_wag": 16, "loco_wap": 17, "station_shop": 8,
}


def source_file(pid: str) -> Path:
    return sorted(ASSERTS.glob("*.glb"))[SOURCE_INDEX[pid] - 1]


# real maker, model and sponsor names to scrub from node, mesh, material and image names (added to vehicles.BRANDS)
EXTRA_BRANDS = (r"|mercedes|benz|amg|skoda|elroq|ford|swift|dzire|celerio|presso|sx4|vitara|harley|davidson|red.?bull|racing"
                r"|wag|wap|railway|indian_railway|evo|gt3|black.?series|police_interceptor")

OWNER_CREDIT = {"licence": "Sketchfab free download, owner-confirmed free licence (exact author and licence text not recorded; owner to add a per-model credit if CC-BY)", "licence_url": None,
                "artist": "unknown (owner-supplied)", "artist_url": None, "url": None}

def prep_lod0(wheel_tris: int = 500, budget: int = 12000, planar_deg: float = 4.0):
    """post_hook for the very dense raw sources (100k to 1.5M triangles): wheels first to wheel_tris each, then a
    planar dissolve of the body (UV seams and material borders kept) and a mirrored collapse to what is left of the
    LOD0 budget, in two steps, so flat panels merge before curved ones are thinned (a single 10:1 collapse crumples
    the panels)."""
    def hook(body, wheels, log):
        import bpy
        wobjs = [w["object"] for w in wheels if w.get("object") is not None]
        for o in wobjs:
            c.decimate(wheel_tris, objs=[o])
        left = max(2000, budget - 400 - c.tri_count(wobjs))
        bobjs = [o for o in c.meshes() if o not in wobjs and o.data.polygons]
        v.planar(bobjs, planar_deg)
        log["prep"] = {"after_planar": c.tri_count(bobjs)}
        if c.tri_count(bobjs) > left * 3:
            v.decimate_sym(left * 2, bobjs, passes=2)
        v.decimate_sym(left, bobjs, passes=4)
        log["prep"]["body"] = c.tri_count(bobjs)
    return hook


def drop_box(zmin: float, ymax: float):
    """post_hook: delete every face of the model whose centre is above zmin and behind ymax (metres, front +Y).
    Removes a rear wing whose maker lettering is cut into the blade."""
    def hook(body, wheels, log):
        import bmesh
        n = 0
        for o in c.meshes():
            if not o.data.polygons:
                continue
            bm = bmesh.new(); bm.from_mesh(o.data)
            dead = [f for f in bm.faces if (o.matrix_world @ f.calc_center_median()).z > zmin
                    and (o.matrix_world @ f.calc_center_median()).y < ymax]
            n += len(dead)
            if dead:
                bmesh.ops.delete(bm, geom=dead, context="FACES")
                bm.to_mesh(o.data)
            bm.free()
        log["drop_box_faces"] = n
        print("DROP_BOX faces", n)
    return hook


def remesh_paint(mat_rx: str, voxel: float = 0.02, thick: float = 0.03):
    """post_hook: the objects whose material matches mat_rx (the plain body paint) are joined, thickened and voxel
    remeshed into one clean shell. A model made of several overlapping copies of the same panels (z-fighting streaks)
    becomes one surface; the paint has no texture, so no UV is lost."""
    import re
    def hook(body, wheels, log):
        import bpy
        objs = [o for o in c.meshes() if o.data.polygons and o.data.materials and o.data.materials[0]
                and re.search(mat_rx, o.data.materials[0].name)]
        if not objs:
            return
        for o in c.meshes():
            o.select_set(False)
        for o in objs:
            o.select_set(True)
        bpy.context.view_layer.objects.active = objs[0]
        bpy.ops.object.join()
        o = bpy.context.view_layer.objects.active
        sol = o.modifiers.new("solid", "SOLIDIFY"); sol.thickness = thick; sol.offset = 0.0
        bpy.ops.object.modifier_apply(modifier=sol.name)
        rm = o.modifiers.new("remesh", "REMESH"); rm.mode = "VOXEL"; rm.voxel_size = voxel; rm.use_smooth_shade = True
        bpy.ops.object.modifier_apply(modifier=rm.name)
        o.data.materials.clear()
        o.data.materials.append(bpy.data.materials[next(m.name for m in bpy.data.materials if re.search(mat_rx, m.name))])
        log["remesh_paint_tris"] = c.tri_count([o])
        print("REMESH_PAINT tris", c.tri_count([o]))
    return hook


def _bake_proxy(o, tris: int, px: int, voxel: float, thick: float, dist: float, smooth: int = 0):
    """Replace the mesh of `o` (hundreds of thousands of triangles, any number of materials) by a clean voxel-remeshed,
    collapsed proxy of `tris` triangles with a smart-projected UV, and bake the original's base colour onto it (one
    `px` image). The object keeps its name, parent and transform."""
    import bpy
    hi = o.copy(); hi.data = o.data.copy(); hi.name = o.name + "_hi"
    bpy.context.collection.objects.link(hi)
    bpy.context.view_layer.objects.active = o
    for ob in bpy.context.view_layer.objects:
        ob.select_set(False)
    o.select_set(True)
    sol = o.modifiers.new("solid", "SOLIDIFY"); sol.thickness = thick; sol.offset = 0.0
    bpy.ops.object.modifier_apply(modifier=sol.name)
    rm = o.modifiers.new("remesh", "REMESH"); rm.mode = "VOXEL"; rm.voxel_size = voxel; rm.use_smooth_shade = True
    bpy.ops.object.modifier_apply(modifier=rm.name)
    c.decimate(tris, objs=[o])
    if smooth:  # a few relaxation passes take the thorns off thin collapsed parts (the bake reads the original shape)
        sm = o.modifiers.new("smooth", "SMOOTH"); sm.factor = 0.5; sm.iterations = smooth
        bpy.ops.object.modifier_apply(modifier=sm.name)
    o.data.materials.clear()
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.004)
    bpy.ops.object.mode_set(mode="OBJECT")
    img = bpy.data.images.new(o.name + "_bake", px, px, alpha=False)
    m = bpy.data.materials.new(o.name + "_baked")
    m.use_nodes = True
    nt = m.node_tree
    tex = nt.nodes.new("ShaderNodeTexImage"); tex.image = img
    nt.links.new(tex.outputs["Color"], nt.nodes["Principled BSDF"].inputs["Base Color"])
    nt.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.6
    nt.nodes.active = tex
    o.data.materials.append(m)
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"; sc.cycles.samples = 1; sc.cycles.device = "CPU"
    for ob in bpy.context.view_layer.objects:
        ob.select_set(False)
    hi.select_set(True); o.select_set(True)
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.bake(type="DIFFUSE", pass_filter={"COLOR"}, use_selected_to_active=True, cage_extrusion=dist,
                        max_ray_distance=dist * 2.5, margin=6, use_clear=True)
    bpy.data.objects.remove(hi, do_unlink=True)
    print("BAKED", o.name, c.tri_count([o]))


def shrink_paint(mat_rx: str, k: float = 0.992):
    """post_hook: the body-paint objects shrink by k about the car's middle so the glass, trim and lamp layers that
    lie on the same surface stand clear of them (the bake then reads those layers, not a coin-flip of both)."""
    import re
    from mathutils import Vector
    def hook(body, wheels, log):
        lo, hi = c.bounds()
        mid = Vector(((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, (lo.z + hi.z) / 2))
        n = 0
        for o in c.meshes():
            if o.data.materials and o.data.materials[0] and re.search(mat_rx, o.data.materials[0].name):
                for vtx in o.data.vertices:
                    w = o.matrix_world @ vtx.co
                    vtx.co = o.matrix_world.inverted() @ (mid + (w - mid) * k)
                o.data.update(); n += 1
        print("SHRINK_PAINT objects", n)
    return hook


def proxy_bake(body_tris=4500, body_px=1024, wheel_tris=800, wheel_px=256, voxel=0.011, dist=0.05, smooth=0):
    """post_hook for the heaviest sources (600k to 1.1M triangles) where a collapse alone shreds the surface:
    wheels and body are each remeshed to a proxy and the colour is baked from the original."""
    def hook(body, wheels, log):
        wobjs = [w["object"] for w in wheels if w.get("object") is not None]
        for o in wobjs:
            _bake_proxy(o, wheel_tris, wheel_px, voxel * 0.7, 0.004, 0.02)
        bobjs = [o for o in c.meshes() if o not in wobjs and o.data.polygons]
        import bpy
        for ob in bpy.context.view_layer.objects:
            ob.select_set(False)
        for o in bobjs:
            o.select_set(True)
        bpy.context.view_layer.objects.active = bobjs[0]
        bpy.ops.object.join()
        ob = bpy.context.view_layer.objects.active
        _bake_proxy(ob, body_tris, body_px, voxel, 0.008, dist, smooth)
        log["proxy_bake"] = {"body": c.tri_count([ob])}
    return hook


INTERIOR_OBJ = r"interior|seat|dashboard|speedo|steer|pedal|engine|suspension|calliper|badge|plate|windowinside"

CONFS = {
    "police_suv": {"name": "police_suv", "kind": "car", "replaces": "police car", "physics_from": "sedan", "length_m": 4.9,
                   "front": "-y", "layout": "car", "atlas": True, "paint_material": None,
                   "delete": r"^Object_(9|10)$",           # side decal sheet (maker's oval, motto) and the grille's maker badge
                   "delete_mat": r"^interior_material$", "post_hooks": [prep_lod0()]},
    # compact sedan; interior sheets, seats and dashboard go (dark glass hides the cabin); body paint stays a `paint` material
    "hatch_a": {"name": "hatch_a", "kind": "car", "replaces": "sedan", "physics_from": "sedan", "length_m": 3.995,
                "front": "+y", "layout": "car", "atlas": True, "paint_material": r"^primary$",
                "delete": r"^(seats|dashboard|speedometer|movsteer|steering)", "delete_mat": r"^(chassis\.[0-9]|seats_|movsteer)",
                "post_hooks": [prep_lod0()],
                "paints": [{"name": "white", "srgb": [0.9, 0.9, 0.88]}, {"name": "silver", "srgb": [0.7, 0.71, 0.72]},
                           {"name": "red", "srgb": [0.62, 0.08, 0.08]}]},
    "hatch_b": {"name": "hatch_b", "kind": "car", "replaces": "hatchback", "physics_from": "hatchback", "length_m": 3.695,
                "front": "-y", "layout": "car", "atlas": True, "paint_material": r"^EXT_CarPaint$",
                "delete": r"_IN_|^YNC_IN_|IRVM", "delete_mat": r"^(In_|YNC_ZXIP_IN_|Decals$)", "badges": True,
                "post_hooks": [prep_lod0()],
                "paints": [{"name": "white", "srgb": [0.9, 0.9, 0.88]}, {"name": "silver", "srgb": [0.7, 0.71, 0.72]},
                           {"name": "red", "srgb": [0.62, 0.08, 0.08]}]},
    # the source holds several overlapping copies of the same panels: a remesh-and-bake proxy replaces the body
    "mini_hatch": {"name": "mini_hatch", "kind": "car", "replaces": "hatchback", "physics_from": "hatchback", "length_m": 3.565,
                   "front": "+y", "layout": "car", "atlas": True, "paint_material": None,
                   "delete": r"^(int|body\.001|body blk|body 3_black)", "post_hooks": [shrink_paint(r"^primary$"), proxy_bake(body_tris=10800, body_px=512, wheel_tris=500, wheel_px=128, voxel=0.014, dist=0.04)]},
    "sedan_b": {"name": "sedan_b", "kind": "car", "replaces": "sedan", "physics_from": "sedan", "length_m": 4.25,
                "front": "+y", "layout": "car", "atlas": True, "paint_material": None,
                "delete": r"^Plane|^bump_(rear|front)_ok_bump|^chassis_chassis\.4_0|^boot_ok_chassis\.[45]_0|^bonnet_ok_chassis\.2_0|^bump_front_ok\.001_chassis\.[45]_0",
                "delete_mat": r"^interior$", "badges": True,
                # the decal strip (maker's emblem, model and maker names), the grille emblem and the foreign plate text
                "paint": {"Image_4": [(0.0, 0.84, 1.0, 1.0, "color", (1.0, 1.0, 1.0))],
                          "Image_1": [(0.5, 0.0, 0.96, 0.45, "border")],
                          "Image_5": [(0.5, 0.0, 0.75, 0.08, "border")],
                          "Image_11": [(0.0, 0.0, 1.0, 1.0, "color", (0.92, 0.92, 0.94))]}, "post_hooks": [prep_lod0()]},
    # GT3 race coupes: the interior, engine, calipers, badges and plates go; sponsor livery is painted out
    "sport_coupe": {"name": "sport_coupe", "kind": "car", "replaces": "coupe", "physics_from": "coupe", "length_m": 4.57,
                    "front": "-y", "layout": "car", "atlas": True, "paint_material": None, "badges": True, "delete_mat": r"^white$",
                    # the livery sheet's lettering and stripes become one plain colour; the windscreen banner is blacked out
                    "paint": {"Image_27": [(0.0, 0.0, 1.0, 1.0, "color", (0.85, 0.30, 0.02))],
                              "Image_25": [(0.0, 0.0, 1.0, 1.0, "color", (0.03, 0.03, 0.03))]},
                    "delete": INTERIOR_OBJ + r"|^uv2|^Icosphere", "post_hooks": [drop_box(1.15, -1.65), prep_lod0(wheel_tris=400)]},
    "sport_coupe_b": {"name": "sport_coupe_b", "kind": "car", "replaces": "coupe", "physics_from": "coupe", "length_m": 4.65,
                      "front": "+x", "layout": "car", "atlas": True, "paint_material": None, "badges": True,
                      "delete_mat": r"Interior|Engine|Cockpit|Steering|Suspension|Brake|Pedals|Seat|Stickers|Grille_Logo|Interactive|Caliper",
                      # the sponsor livery sheet becomes one plain colour; the tyre brand band is blacked out
                      "paint": {"Image_29": [(0.0, 0.0, 1.0, 1.0, "color", (0.07, 0.12, 0.30))],
                                "Image_35": [(0.78, 0.40, 1.0, 0.72, "color", (0.03, 0.03, 0.03))]},
                      "post_hooks": [prep_lod0(wheel_tris=400)]},
    "super_gt": {"name": "super_gt", "kind": "car", "replaces": "coupe", "physics_from": "coupe", "length_m": 4.55,
                 "front": "-y", "layout": "car", "atlas": True, "paint_material": None, "badges": True,
                 "delete": INTERIOR_OBJ + r"|manufacturer|^Icosphere|grille1_geo",
                 # the grille sheets carry the maker's star: the grilles become plain dark
                 "paint": {k: [(0.0, 0.0, 1.0, 1.0, "color", (0.03, 0.03, 0.035))] for k in ["Image_%d" % i for i in range(12, 22)]},
                 "post_hooks": [prep_lod0(wheel_tris=400)]},
    "electric_suv": {"name": "electric_suv", "kind": "car", "replaces": "suv", "physics_from": "suv", "length_m": 4.49,
                     "front": "-x", "layout": "car", "atlas": True,
                     "paint_material": r"CARPAINT",
                     "delete_mat": r"^(i_|I_|leather|Stitch|text_|Texts_|USB|RZ|material_0|plastic_dark_pyramid|Plastic_Speaker)",
                     "post_hooks": [prep_lod0()],
                     "paints": [{"name": "green", "srgb": [0.1, 0.4, 0.3]}, {"name": "white", "srgb": [0.9, 0.9, 0.88]},
                                {"name": "grey", "srgb": [0.4, 0.4, 0.42]}]},
    # two-wheelers: the phone budget of a two-wheeler (6,000 / 1,500 / 300); decal sheets (maker names) go
    "sport_bike": {"name": "sport_bike", "kind": "two_wheeler", "replaces": "motorbike", "physics_from": "motorbike", "length_m": 2.05,
                   "front": "-y", "layout": "bike", "atlas": True, "paint_material": None, "delete_mat": r"^decals$",
                   "post_hooks": [proxy_bake(voxel=0.013, smooth=4, dist=0.06)]},
    "cruiser_bike": {"name": "cruiser_bike", "kind": "two_wheeler", "replaces": "motorbike", "physics_from": "motorbike", "length_m": 2.4,
                     "front": "-y", "layout": "bike", "atlas": True, "paint_material": None,
                     "post_hooks": [proxy_bake()]},
    "green_bike": {"name": "green_bike", "kind": "two_wheeler", "replaces": "motorbike", "physics_from": "motorbike", "length_m": 1.9,
                   "front": "-y", "layout": "bike", "atlas": True, "paint_material": None,
                   "post_hooks": [proxy_bake()]},
    # trucks (lorry kind, 512 px textures so they pass the vehicle checks; the second one is an AI-generated mesh)
    "truck_a": {"name": "truck_a", "kind": "lorry", "replaces": "lorry", "physics_from": "ambulance", "length_m": 7.2,
                "front": "-y", "layout": "car", "atlas": True, "paint_material": None, "base_px": 512, "wheels_expected": 4,
                # the maker's wordmark and emblems (grille, header, mud flap), the steering wheel hub and number plates
                "paint": {"Image_0": [(0.745, 0.236, 0.870, 0.254, "border"), (0.795, 0.207, 0.822, 0.231, "border"),
                                      (0.950, 0.215, 0.990, 0.255, "border"), (0.89, 0.0, 0.935, 0.02, "color", (0.9, 0.75, 0.1)),
                                      (0.90, 0.024, 0.922, 0.045, "border"), (0.88, 0.043, 0.95, 0.054, "border"),
                                      (0.318, 0.455, 0.405, 0.485, "color", (0.9, 0.75, 0.1)),
                                      (0.775, 0.283, 0.845, 0.312, "color", (0.9, 0.75, 0.1)),
                                      (0.440, 0.50, 0.475, 0.58, "border"), (0.535, 0.548, 0.585, 0.58, "border")]},
                "post_hooks": [prep_lod0(wheel_tris=500, budget=11800)]},
    "truck_b": {"name": "truck_b", "kind": "lorry", "replaces": "lorry", "physics_from": "ambulance", "length_m": 5.2,
                "front": "+y", "layout": "car", "atlas": True, "paint_material": None, "base_px": 512, "wheels_expected": 4, "prepared": True,
                "post_hooks": [prep_lod0(wheel_tris=500, budget=11800)]},
}


def install() -> None:
    v.BRANDS = v.BRANDS + EXTRA_BRANDS
    for pid, conf in CONFS.items():
        conf = dict(conf)
        # "prepared": a model first run through owner_prep_<id>.py, its output in $OWNER_PREP_DIR (default ./tmp_prep)
        conf["src"] = str(Path(os.environ.get("OWNER_PREP_DIR", "tmp_prep")) / f"{pid}.glb") if conf.pop("prepared", False) else str(source_file(pid))
        v.CONFS[pid] = conf

    def credit(pick_id: str) -> dict:
        return {"source_id": pick_id, "name": f"owner-supplied file {SOURCE_INDEX[pick_id]}", "ai_generated": False, **OWNER_CREDIT}
    c.credit = credit
    # a few raw meshes carry faces without any material slot: give them a plain grey one instead of failing
    real_drop = v._drop_unused_slots

    def drop_unused_slots(o):
        import bpy
        if not o.data.materials:
            m = bpy.data.materials.get("plain_grey") or bpy.data.materials.new("plain_grey")
            m.diffuse_color = (0.3, 0.3, 0.3, 1.0)
            o.data.materials.append(m)
        real_drop(o)
    v._drop_unused_slots = drop_unused_slots
    # "towards:<regex>:<by>" in a conf's front: the front axis is found from that part (common.axis_towards)
    real_orient = c.orient

    def orient(front: str, kind: str = "prop") -> None:
        if front.startswith("towards:"):
            _, rx, by = front.split(":", 2)
            front = c.axis_towards(rx, by)
            print("FRONT_FOUND", front)
        real_orient(front, kind)
    c.orient = orient
    # textures of a promoted vehicle are at most 512 px (tests/models/model_checks.gd), so the LOD0 atlas is capped too
    import vehicles_rework as vr
    real_atlas = vr.atlas_glb
    vr.atlas_glb = lambda path, max_px=512, **kw: real_atlas(path, max_px=min(max_px, 512), **kw)


def main() -> None:
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    out_dir = Path(args[0])
    ids = args[1:] or list(CONFS)
    install()
    import vehicles_rework  # noqa: E402
    for pid in ids:
        try:
            v.build(pid, out_dir)
            vehicles_rework.after_build(pid, out_dir)
        except Exception as e:  # noqa: BLE001
            import traceback
            traceback.print_exc()
            print("BUILD_FAIL", pid, repr(e))


if __name__ == "__main__":
    main()
