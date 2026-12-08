"""Police station place models from four CC BY Sketchfab downloads (decision G-919).

    blender -b --factory-startup --python tools/blender/real/police.py -- <out_dir> [id ...] [--raw]

Sources: D:/chennai-asset-cache/police_new/<pick>/model.glb with meta.json (uid, name, licence,
author, url) beside it. Writes <id>.glb, <id>_lod1.glb, <id>_lod2.glb and <id>.json per model into
<out_dir> (assets/buildings/police/ for the shipped set). --raw writes one unoriented, unscaled GLB
per model (for the first look with tests/tools/real_shot.gd) and stops.

Every lettering and emblem is painted out (the coordinates were read off the texsheets:
python -I tools/blender/real/common.py texsheet <model.glb> <png> --tile 512); the only words a
station shows in the game are its own name board, drawn by PlacePlates from the map data.
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import common as c  # noqa: E402
import home  # noqa: E402  (bake_to_one)

CACHE = Path("D:/chennai-asset-cache/police_new")

# Budgets: the "house" row of budgets.json (a hero building placed sparingly) with 512 px textures,
# and "kiosk" (new) for the booth and the post. Sizes: see each "why".
MODELS = [
    {"pick": "POL_A", "id": "police_station_a", "kind": "police_station",
     "front": "-y", "measure": "width", "metres": 18.0, "bake": False,
     "why": "Three low storeys of 18 m frontage at the back of the 22 x 18 m compound (PoliceStations.SIZES), leaving a front yard.",
     # Lettering on two light grey panels of the toy car's livery (Image_0, 1024 px; fractions from top-left).
     "paint": {"Image_0": [(0.512, 0.862, 0.572, 0.965, "border"), (0.655, 0.885, 0.760, 0.940, "border")]},
     # Boxes (Blender metres as imported) whose faces go: the toy patrol car in front, the six
     # raised letters on the tower, the shield badge on the dark wing.
     "delete_boxes": [((-12.0, -7.0, -0.5), (12.0, -4.0, 3.0)),
                      ((1.0, -2.85, 0.4), (2.2, -2.40, 10.2)),
                      ((8.4, -2.30, 4.5), (10.3, -1.80, 6.8))],
     "delete_materials": None, "slabs": []},
    {"pick": "POL_B", "id": "police_station_b", "kind": "police_station",
     "front": "-y", "measure": None, "metres": None, "bake": True,
     "why": "Real scale (2.9 m storeys); two slabs of the 55 m long block (12 m and 24 m, whole window bays of 2 m) are cut out so it is 19 m long and fits the 30 x 26 m compound.",
     "paint": {"Image_0": [(0.680, 0.262, 0.830, 0.300, "border"),    # entrance sign lettering
                           (0.738, 0.150, 0.797, 0.220, "border"),    # notice plates with emblems
                           (0.370, 0.748, 0.455, 0.772, "border"),    # balcony sign lettering
                           (0.400, 0.905, 0.425, 0.935, "border")]},  # wall emblem
     "delete_boxes": [], "delete_materials": None,
     # Slabs (x0, x1, Blender metres as imported: the block runs -23.1..31.9, the hips start at
     # -20.8 and 29.6, the cross gable over the porch spans -5.2..2.2) cut out, right one first.
     "slabs": [(4.4, 28.4), (-19.6, -7.6)]},
    {"pick": "BOOTH", "id": "guard_booth", "kind": "kiosk",
     "front": "-y", "measure": "height", "metres": 2.75, "bake": True,
     "why": "A sentry booth at a station gate: about 2.75 m to the roof top.",
     "paint": {}, "delete_boxes": [], "slabs": [],
     # The interior (locker, table, inner walls, lamp) is not seen through the small windows.
     "delete_materials": r"Booth_Locker|Booth_Table|Guard_Booth_Inside|^Light"},
    {"pick": "CHK", "id": "checkpoint_post", "kind": "kiosk",
     "front": "+x", "measure": "height", "metres": 2.6, "bake": False,
     "why": "A small brick police post at the road side: 2.6 m high, the door to the road.",
     "paint": {"Image_0": [(0.470, 0.120, 0.520, 0.180, "smear")]},  # painted triangle mark on the door
     "delete_boxes": [], "delete_materials": None, "slabs": []},
]


def delete_in_boxes(boxes: list) -> int:
    """Delete the faces whose centre lies in any of the boxes (world metres, Blender frame)."""
    n = 0
    for o in c.meshes():
        bm = c.bmesh.new(); bm.from_mesh(o.data); bm.transform(o.matrix_world)
        gone = []
        for f in bm.faces:
            p = f.calc_center_median()
            if any(lo[0] <= p.x <= hi[0] and lo[1] <= p.y <= hi[1] and lo[2] <= p.z <= hi[2] for lo, hi in boxes):
                gone.append(f)
        n += len(gone)
        bmesh_ops = c.bmesh.ops
        bmesh_ops.delete(bm, geom=gone, context="FACES")
        bm.transform(o.matrix_world.inverted())
        bm.to_mesh(o.data); bm.free()
    return n


def cut_slab(obj, x0: float, x1: float) -> None:
    """Cut the slab x0..x1 out of a joined mesh and close the gap: the part beyond x1 moves by
    -(x1 - x0). bisect_plane interpolates the UVs, so the facades keep their scale."""
    bm = c.bmesh.new(); bm.from_mesh(obj.data)
    right = bm.copy()
    geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
    c.bmesh.ops.bisect_plane(bm, geom=geom, dist=1e-5, plane_co=(x0, 0, 0), plane_no=(1, 0, 0), clear_outer=True)
    geom = right.verts[:] + right.edges[:] + right.faces[:]
    c.bmesh.ops.bisect_plane(right, geom=geom, dist=1e-5, plane_co=(x1, 0, 0), plane_no=(1, 0, 0), clear_inner=True)
    for v in right.verts:
        v.co.x -= x1 - x0
    tmp = c.bpy.data.meshes.new("right")
    right.to_mesh(tmp); right.free()
    bm.from_mesh(tmp)
    c.bpy.data.meshes.remove(tmp)
    c.bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-3)
    bm.to_mesh(obj.data); bm.free()


def meta_credit(pick: str) -> dict:
    meta = json.loads((CACHE / pick / "meta.json").read_text(encoding="utf-8"))
    lic = meta.get("license", {})
    return {"source_id": pick, "sketchfab_uid": meta.get("uid"), "name": meta.get("name"), "artist": meta.get("author"),
            "artist_url": None, "licence": "CC BY 4.0" if lic.get("slug") == "by" else lic.get("label"),
            "licence_url": lic.get("url"), "url": meta.get("url"), "ai_generated": False}


def main() -> None:
    args = sys.argv[sys.argv.index("--") + 1:]
    out_dir = Path(args[0])
    raw = "--raw" in args
    only = [a for a in args[1:] if not a.startswith("--")]
    budgets = json.loads((Path(__file__).resolve().parent / "budgets.json").read_text(encoding="utf-8"))
    c.credit = meta_credit  # write_manifest reads the credit through this name
    for conf in MODELS:
        if only and conf["id"] not in only:
            continue
        b = budgets["kinds"][conf["kind"]]
        c.reset()
        c.import_gltf(CACHE / conf["pick"] / "model.glb")
        c.drop_empties_and_cameras()
        print(conf["id"], "imported", c.tri_count(), "tris")
        if conf["delete_materials"]:
            print("deleted faces by material", c.delete_faces_by_material(conf["delete_materials"]))
        for image, rects in conf["paint"].items():
            for x0, y0, x1, y1, mode in rects:
                c.paint_rect(image, (x0, y0, x1, y1), mode=mode)
        c.apply_transforms()
        if conf["delete_boxes"]:
            print("deleted faces in boxes", delete_in_boxes(conf["delete_boxes"]))
        if raw:
            c.ground()
            c.apply_transforms()
            c.cap_textures(out_dir / "_tex" / conf["id"], base_px=512, data_px=512)
            info = c.export_glb(out_dir / f"{conf['id']}_raw.glb")
            print("RAW", conf["id"], info["triangles"], c.size_m())
            continue
        if conf["slabs"]:
            body = c.join(name="Body")
            for x0, x1 in conf["slabs"]:
                cut_slab(body, x0, x1)
        c.orient(conf["front"], kind="prop")
        if conf["measure"]:
            c.scale_to(conf["metres"], conf["measure"])
        c.ground()
        c.apply_transforms()
        body = c.join(name="Body")
        c.weld()
        if conf["bake"]:
            home.bake_to_one(body, b["texture_px"], conf["id"], pack=True)
        size = c.size_m()
        collision = [c.collision_box()]
        c.cap_textures(out_dir / "_tex" / conf["id"], base_px=b["texture_px"], data_px=min(512, b["texture_px"]))
        lods = c.lod_chain(out_dir / conf["id"], [b["lod0"], b["lod1"], b["lod2"] or b["lod1"] // 4], out_dir / "_tex" / conf["id"])
        man = c.write_manifest(out_dir / f"{conf['id']}.json", conf["id"], conf["pick"], conf["kind"], size, lods, collision,
                               extra={"lod_distances_m": b["lod_distances_m"], "why_size": conf["why"]})
        print("MANIFEST", json.dumps({k: man[k] for k in ("size_m", "collision", "credit_line")}))
        for lod in man["lods"]:
            print("LOD", lod["file"], lod["triangles"], lod["bytes"])


if __name__ == "__main__":
    main()
