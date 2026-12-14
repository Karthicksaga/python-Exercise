"""Batch 1 (vehicles): rebuilds every Sketchfab vehicle pick into phone-ready GLBs with wheel nodes.

    export TMP=D:/tmp-build TEMP=D:/tmp-build TMPDIR=D:/tmp-build
    blender -b --factory-startup --python tools/blender/real/vehicles.py -- <out_dir> [A1 B1 ...]

<out_dir> is normally godot-chennai/assets/real/vehicles. Sources come untouched from
D:/chennai-asset-src/<id>/ (never modified). One model per CONF entry below; with no ids every
model is built (M1 is heavy: about 400 MB of 4k textures, build it alone with both Blender slots).
After all models: `python -I tools/blender/real/vehicles.py index <out_dir>` writes index.json.

What this adds to common.py (the per-model options are in CONFS):
- wheels: the tyres are found as ground-touching mesh islands, grouped per wheel; every island
  that lies wholly inside that wheel's cylinder (rim, hub, disc, spokes) moves into its own node
  `wheel_*` with its origin on the hub and no rotation (vehicle_model.gd spins it about X and
  steers it about Y). A model whose tyres are fused to the body has no islands to find: FAIL.
- steering: on two- and three-wheelers the islands inside `steering_box` (handlebar, fork) become
  the node `steering` with its origin on the column (manifest `steering.axis`); when no box is
  given it is an empty anchor.
- lights and markers: empty anchors `light_head_*`, `light_tail_*`, `light_brake_*`,
  `light_indicator_*` (at the lamp material's faces when the model names one, else estimated) and
  `marker_front`; seats `seat_driver` (estimated hip points). Anchors cost no draw calls.
- draw calls: every untextured material becomes a cell of one generated 256 px palette texture
  (one material `atlas`), materials sharing a base image are merged, glass turns opaque and dark
  (docs/vehicles.md: no transparency). A plain body colour can stay apart as `paint`.
- origin centred between the axles, front towards Godot -Z (docs/vehicles.md), ground at y = 0.
"""
from __future__ import annotations

import json
import math
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import common as c  # noqa: E402

if c.IN_BLENDER:
    import bmesh
    import bpy
    import numpy as np
    from mathutils import Matrix, Vector

HERE = Path(__file__).resolve().parent
BUDGETS = json.loads((HERE / "budgets.json").read_text(encoding="utf-8"))
TMP = c.TMP_ROOT / "vehicles"

INTERIOR = r"interior|seat|dash|fabric|steer(?!ing_ok)|pedal|gauge|cluster"

# Paint-out rectangles are (x0, y0, x1, y1, mode) as fractions from the top left of the image as the
# texsheet shows it (python -I common.py texsheet D:/chennai-asset-src/<id> <png>).
CONFS: dict[str, dict] = {
    "A1": {"name": "auto_rickshaw_black", "kind": "auto_rickshaw", "replaces": "auto_rickshaw", "length_m": 2.65,
           "front": "-y", "layout": "trike", "steering_box": None, "paint_material": None,
           "paint": {"body_baseColor.png": [(0.44, 0.51, 0.50, 0.555, "border"), (0.49, 0.71, 0.55, 0.76, "border"),
                                            (0.93, 0.90, 0.98, 0.95, "border"),
                                            # owner decision V6 (28 Nov): the front plate is plain yellow, no lettering
                                            # (the first rect above is the rear plate, the second the front one)
                                            (0.492, 0.723, 0.540, 0.751, "color", (0.95, 0.78, 0.10))]}},  # two plates, maker badge
    "B1": {"name": "auto_rickshaw_green", "kind": "auto_rickshaw", "replaces": "auto_rickshaw", "length_m": 2.65,
           "front": "+y", "layout": "trike", "steering_box": None, "paint_material": None,
           "wheel_faces": True,  # tyre tops are fused to the mudguards: split the wheel by faces, not islands
           "paint": {"Autorickshaw_baseColor.png": [(0.862, 0.064, 0.888, 0.140, "color", (0.82, 0.72, 0.42))]}},  # rear number plate
    "D1": {"name": "motorbike_125", "status": "pass",
           "reason": "rebuilt after owner decision V3 (28 Nov): levelled onto both wheels (the source stands nose-up on its centre stand), stand deleted, voxel-remeshed and baked (vehicles_rework.d1_clean), round rebuilt tyres, plain white plate, decals painted out; far LODs hand-made",
           "kind": "two_wheeler", "replaces": "motorbike", "length_m": 2.02,
           # the clean source: levelled, stand deleted, debranded (rear plate, engine-size decals) and retopologised
           "src": str(TMP / "rework" / "D1_clean" / "motorbike_125_clean.glb"),
           "front": "+y", "layout": "bike", "paint_material": None, "far": "hand"},
    "E1": {"name": "motorbike_sport", "kind": "two_wheeler", "status": "pass", "far": "hand",
           "reason": "far LODs hand-made after owner decision V1 (28 Nov); LOD0 keeps 7 materials (not traffic-ready)", "replaces": "motorbike (new sports commuter)", "length_m": 2.0,
           "lod_targets": [6000, 1500, 240],  # collapse stalls about 15 % over the LOD2 aim on this mesh
           "front": "+y", "layout": "bike", "paint_material": None,
           # the maker's script name (four times) and its hexagon emblem, also embossed in the normal map
           "paint": {img: [(0.17, 0.035, 0.31, 0.11, "border"), (0.69, 0.03, 0.83, 0.105, "border"),
                           (0.23, 0.38, 0.31, 0.53, "border"), (0.51, 0.38, 0.59, 0.53, "border"),
                           (0.85, 0.25, 0.94, 0.34, "border"), (0.64, 0.59, 0.73, 0.68, "border")]
                     for img in ("plastico_0_baseColor.jpeg", "plastico_0_normal.png", "plastico_metallicRoughness.png")}},
    "F1": {"name": "scooter", "kind": "two_wheeler", "replaces": "scooter (new)", "length_m": 1.76,
           "front": "+x", "layout": "bike", "paint_material": None, "wheel_faces": True,
           "paint": {"mat0_baseColor.png": [(0.56, 0.50, 0.67, 0.56, "smear"), (0.06, 0.70, 0.20, 0.80, "smear")]}},  # side-panel lettering
    "H1": {"name": "bicycle_roadster", "kind": "bicycle", "status": "pass", "far": "hand",
           "reason": "far LODs hand-made after owner decision V1 (28 Nov): thin tubes for the frame, ring wheels", "replaces": "bicycle (new)", "length_m": 1.80,
           "front": "-x", "layout": "bike", "paint_material": None, "keep": r"^Object_10$", "wheel_style": "ring"},
    "I1": {"name": "hatchback_tall", "kind": "car", "replaces": "hatchback", "length_m": 3.655, "atlas": True,
           "front": "-x", "layout": "car", "delete": r"^interior|steering_ok|seat",
           "delete_image": r"^New_Material_1[24]_baseColor",  # door cards and dashboard hidden behind the dark glass
           "paint_material": r"^Body_d2$",
           # maker badges (two) and the model name on the decal sheet, the badge on the lamp sheet
           "paint": {"New_Material_d1_baseColor.png": [(0.07, 0.81, 0.23, 0.92, "border"), (0.72, 0.73, 0.81, 1.0, "border")],
                     "Mat_moonbeam_001_baseColor.png": [(0.0, 0.0, 0.09, 0.16, "border")]},
           "paints": [{"name": "beige", "srgb": [0.80, 0.68, 0.48]}, {"name": "white", "srgb": [0.92, 0.92, 0.9]},
                      {"name": "red", "srgb": [0.62, 0.08, 0.08]}, {"name": "silver", "srgb": [0.7, 0.71, 0.72]}]},
    "J1": {"name": "sedan_compact", "kind": "car", "replaces": "sedan, taxi", "length_m": 3.995,
           "front": "-y", "layout": "car", "paint_material": None, "badges": True,
           "recolour": {r"^(Unnamed)?Material(_\d)?$": (0.05, 0.05, 0.055), r"^Material_[1357]$": (0.20, 0.20, 0.21)}},
    "K2": {"name": "mpv_k2", "status": "fail",
           "reason": "built for review only: the artist adds terms to CC BY (do not resell; ask permission or credit their username), and the owner's rule is that such a model is not used as is. The badge removal also took grille islands (grille visibly damaged), and its headlamp texture is a photograph of a real product. Clean alternative: K_ALT", "kind": "car", "replaces": "mpv (new; compare suv)", "length_m": 4.585,
           "front": "+y", "layout": "car", "delete_mat": r"^INTERIOR|^STEERPLAST", "paint_material": r"^pAINT$", "badges": True,
           "paints": [{"name": "silver", "srgb": [0.72, 0.73, 0.74]}, {"name": "white", "srgb": [0.92, 0.92, 0.9]},
                      {"name": "grey", "srgb": [0.35, 0.36, 0.38]}]},
    "L1": {"name": "goods_mini", "kind": "goods_carrier", "replaces": "goods_carrier", "length_m": 3.80, "atlas": True,
           "front": "-x", "layout": "car", "paint_material": None,
           "paint": {"Material_1_baseColor.jpeg": [(0.44, 0.33, 0.57, 0.60, "border"), (0.10, 0.66, 0.32, 0.82, "smear"),
                                                   (0.68, 0.64, 0.95, 0.82, "smear")],
                     "Material_6_baseColor.jpeg": [(0.28, 0.15, 0.86, 0.85, "smear")]}},
    "M1": {"name": "lorry", "kind": "lorry", "status": "pass", "far": "hand",
           "reason": "far LODs hand-made after owner decision V1 (28 Nov); LOD0 keeps 18 materials (not traffic-ready)", "replaces": "lorry (new)", "length_m": 9.8,
           "front": "-y", "layout": "car", "paint_material": None, "fwd": False, "wheels_expected": 10, "front_axles": 2,
           "lod_targets": [15000, 3500, 520],  # collapse stalls about 15 % over the LOD2 aim
           "cab": {"x": 0.55, "seat_back": 1.25, "seat_z": 1.85, "steer_back": 0.80, "steer_z": 2.15},
           "drop_data_maps": True, "base_px": 512, "scale_x": 0.83, "tex_overrides": {r"aiStandardSurface(7|8|9)SG_baseColor": 1024},
           # fleet number, the maker's name on the cab sides and grille, the row of small stickers
           # + the maker's name in tricolour letters on the tail board (10SG), its small mark on a black plate (17SG),
           # ghost outlines of the fleet lettering on the cab boards and the badge boxes on the top board (6SG)
           "paint": {"aiStandardSurface10SG_baseColor.png": [(0.20, 0.25, 0.35, 0.31, "border"), (0.18, 0.59, 0.63, 0.91, "border")],
                     "aiStandardSurface17SG_baseColor.png": [(0.50, 0.255, 0.52, 0.297, "color", (0.04, 0.04, 0.04))],
                     "aiStandardSurface6SG_baseColor.png": [(0.03, 0.02, 0.97, 0.08, "color", (0.72, 0.38, 0.0)),
                                                            (0.03, 0.16, 0.17, 0.245, "color", (0.255, 0.26, 0.205)),
                                                            (0.35, 0.164, 0.575, 0.236, "color", (0.255, 0.26, 0.205)),
                                                            (0.718, 0.16, 0.86, 0.245, "color", (0.255, 0.26, 0.205))],
                     "aiStandardSurface8SG_baseColor.png": [(0.75, 0.08, 0.81, 0.20, "border"), (0.65, 0.42, 0.70, 0.61, "border")],
                     "aiStandardSurface9SG_baseColor.png": [(0.0, 0.42, 0.08, 0.54, "border"), (0.0, 0.94, 0.08, 1.0, "border")],
                     "aiStandardSurface7SG_baseColor.png": [(0.03, 0.57, 0.11, 0.77, "smear"), (0.62, 0.57, 0.72, 0.77, "smear")],
                     "aiStandardSurface13SG_baseColor.png": [(0.05, 0.10, 0.78, 0.16, "border"), (0.05, 0.52, 0.78, 0.58, "border")]}},
    "N1": {"name": "bus_city_real", "kind": "bus", "status": "pass", "far": "hand",
           "reason": "far LODs hand-made after owner decision V1 (28 Nov)", "replaces": "bus_city", "length_m": 8.804,
           "front": "-y", "layout": "car", "paint_material": None, "fwd": False,
           "cab": {"x": 0.75, "seat_back": 1.25, "seat_z": 1.45, "steer_back": 0.75, "steer_z": 1.75},
           # interior, dashboard, devotional frame and garland go (opaque dark windows hide the cabin)
           "delete_mat": r"^(Interior_|Fabric_|Dash_|Leather|Button_|Shift_Pattern|Switch_Plate|Marigold|Flower_Red|Lemon|Chilli"
                         r"|Extinguisher|FirstAid|Black_Webbing|Devotional_Frame|Light_Interior|Cluster_Glass|Brass|Front_Badge|Horn_Badge"
                         r"|Exit_Sign|No_Smoking|Info_Sign|Ladies_Sign|Step_Sticker|Safety_Yellow|Gold_Trim)",
           # operator name, slogans, route board, plates and tyre lettering become plain panels
           "flatten": {r"^(Decal_Side|Decal_Rear|Led_Display|Windshield_Text)$": (0.01, 0.01, 0.01),
                       r"^(Number_Plate|Ladies_Plate|Rear_Sign)$": (0.85, 0.85, 0.82), r"^Tyre_Text$": (0.03, 0.03, 0.03)},
           "recolour": {r"^Paint_White$": (0.80, 0.68, 0.42), r"^Hub_Red$": (0.30, 0.02, 0.03)},
           "pre_hooks": [lambda: recolour_bus_paint("Body_Paint_baseColor.png")]},
    "P1": {"name": "ambulance_van", "kind": "car", "replaces": "ambulance", "length_m": 5.38,
           "front": "-y", "layout": "car", "paint_material": None,
           "recolour": {r"^Flashlights$": (0.75, 0.02, 0.02)},
           "cab": {"x": 0.42, "seat_back": 1.75, "seat_z": 1.05, "steer_back": 1.30, "steer_z": 1.30}},
    "Q1": {"name": "police_jeep", "kind": "car", "replaces": "police jeep (new)", "length_m": 3.995,
           "front": "-y", "layout": "car", "delete": r"^Logo_", "paint_material": None, "fwd": False,
           "post_hooks": [lambda body, wheels, log: police_light_bar(body)]},
}


# ====================================================================== mesh islands

def _islands(obj):
    """Connected vertex groups of one mesh: (vertex label per vertex, face label per face, coords)."""
    me = obj.data
    nv = len(me.vertices)
    co = np.empty(nv * 3, dtype=np.float64); me.vertices.foreach_get("co", co); co = co.reshape(-1, 3)
    ev = np.empty(len(me.edges) * 2, dtype=np.int64); me.edges.foreach_get("vertices", ev); ev = ev.reshape(-1, 2)
    lab = np.arange(nv, dtype=np.int64)
    if len(ev):
        a, b = ev[:, 0], ev[:, 1]
        for _ in range(200):
            m = np.minimum(lab[a], lab[b])
            old = lab.copy()
            np.minimum.at(lab, a, m); np.minimum.at(lab, b, m)
            for _ in range(8):
                lab = lab[lab]
            if np.array_equal(lab, old):
                break
    ls = np.empty(len(me.polygons), dtype=np.int64); me.polygons.foreach_get("loop_start", ls)
    lv = np.empty(len(me.loops), dtype=np.int64); me.loops.foreach_get("vertex_index", lv)
    flab = lab[lv[ls]] if len(ls) else np.zeros(0, dtype=np.int64)
    return lab, flab, co


def _island_boxes(lab, co):
    out = {}
    order = np.argsort(lab, kind="stable")
    sl = lab[order]
    cuts = np.flatnonzero(np.diff(sl)) + 1
    starts = np.concatenate([[0], cuts]); ends = np.concatenate([cuts, [len(sl)]])
    for s, e in zip(starts, ends):
        idx = order[s:e]
        p = co[idx]
        out[int(sl[s])] = (p.min(0), p.max(0), idx)
    return out


def _split_faces(obj, face_mask, name):
    """Move the faces in face_mask (bool per polygon) into a new object; returns it."""
    if not face_mask.any():
        return None
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="DESELECT")
    bpy.ops.object.mode_set(mode="OBJECT")
    obj.data.polygons.foreach_set("select", face_mask.tolist())
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.separate(type="SELECTED")
    bpy.ops.object.mode_set(mode="OBJECT")
    new = [o for o in bpy.context.selected_objects if o is not obj][0]
    new.name = name; new.data.name = name
    return new


def _set_origin(obj, p):
    obj.data.transform(Matrix.Translation(-Vector(p)))
    obj.location = Vector(p)


# ====================================================================== wheels

def find_wheels(body, layout, expect=None, ground_tol=0.04):
    """Ground-touching tyre islands grouped per wheel -> [{centre (Blender), radius, x0, x1}]."""
    lab, flab, co = _islands(body)
    boxes = _island_boxes(lab, co)
    zmin = co[:, 2].min()
    cands = []
    for k, (lo, hi, _) in boxes.items():
        h = hi[2] - lo[2]
        if lo[2] - zmin < ground_tol and 0.2 < h < 1.4 and (hi[0] - lo[0]) < 0.6 and (hi[1] - lo[1]) > 0.6 * h:
            cands.append((k, lo, hi))
    groups = []
    for k, lo, hi in cands:
        cx, cy = (lo[0] + hi[0]) / 2, (lo[1] + hi[1]) / 2
        for g in groups:
            if abs(g["cy"] - cy) < 0.25 and abs(g["cx"] - cx) < 0.45:
                g["lo"] = np.minimum(g["lo"], lo); g["hi"] = np.maximum(g["hi"], hi); g["keys"].append(k)
                g["cx"] = (g["lo"][0] + g["hi"][0]) / 2; g["cy"] = (g["lo"][1] + g["hi"][1]) / 2
                break
        else:
            groups.append({"lo": lo.copy(), "hi": hi.copy(), "keys": [k], "cx": cx, "cy": cy})
    wheels = []
    for g in groups:
        r = (g["hi"][2] - g["lo"][2]) / 2
        wheels.append({"centre": [float(g["cx"]), float(g["cy"]), float(g["lo"][2] + r)], "radius": float(r),
                       "x0": float(g["lo"][0]), "x1": float(g["hi"][0])})
    return wheels, (lab, flab, co, boxes)


def contact_wheels(cache, conf):
    """Fallback when tyres are not single islands: cluster the islands touching the ground by their
    contact point; the hub is above it at the radius given in conf['wheel_r'] (one value or per axle,
    front first)."""
    lab, flab, co, boxes = cache
    zmin = co[:, 2].min()
    pts = [((lo[0] + hi[0]) / 2, (lo[1] + hi[1]) / 2) for lo, hi, _ in boxes.values() if lo[2] - zmin < 0.03]
    groups = []
    for x, y in sorted(pts, key=lambda p: -p[1]):
        side = 0 if conf["layout"] == "bike" or abs(x) < 0.2 else (1 if x > 0 else -1)
        for gp in groups:
            if abs(gp["y"] - y) < 0.3 and gp["side"] == side:
                gp["xs"].append(x); gp["ys"].append(y); break
        else:
            groups.append({"y": y, "side": side, "xs": [x], "ys": [y]})
    groups = [gp for gp in groups if len(gp["xs"]) >= 3]
    rs = conf["wheel_r"] if isinstance(conf["wheel_r"], list) else [conf["wheel_r"]] * 8
    hw = conf.get("tyre_half_w", 0.09)
    out = []
    for i, gp in enumerate(sorted(groups, key=lambda gp: -np.mean(gp["ys"]))):
        cx, cy = float(np.mean(gp["xs"])), float(np.mean(gp["ys"]))
        r = rs[min(i, len(rs) - 1)] if conf["layout"] == "bike" else rs[0]
        out.append({"centre": [cx, cy, float(zmin + r)], "radius": float(r), "x0": cx - hw, "x1": cx + hw})
    return out


def hub_wheels(cache, conf):
    """Wheels at hubs given in conf['wheel_hubs'] as (y, radius) pairs (two-wheelers) in the oriented,
    scaled frame before centring; the tyre bottom of each sits at the ground."""
    lab, flab, co, boxes = cache
    zmin = co[:, 2].min()
    hw = conf.get("tyre_half_w", 0.09)
    return [{"centre": [0.0, float(y), float(zmin + r)], "radius": float(r), "x0": -hw, "x1": hw} for y, r in conf["wheel_hubs"]]


def drop_badges(body, max_diag=0.16, ends=0.35):
    """Delete small islands on the centre line at the very front and back (maker badges, emblems)."""
    lab, flab, co = _islands(body)
    boxes = _island_boxes(lab, co)
    ymin, ymax = co[:, 1].min(), co[:, 1].max()
    zmax = co[:, 2].max()
    keys = set()
    for k, (lo, hi, _) in boxes.items():
        cx, cy, cz = (lo + hi) / 2
        if np.linalg.norm(hi - lo) < max_diag and abs(cx) < 0.12 and (cy > ymax - ends or cy < ymin + ends)                 and 0.25 < cz < 0.8 * zmax:
            keys.add(k)
    if keys:
        bm = bmesh.new(); bm.from_mesh(body.data); bm.faces.ensure_lookup_table()
        bmesh.ops.delete(bm, geom=[bm.faces[i] for i, l in enumerate(flab) if int(l) in keys], context="FACES")
        bm.to_mesh(body.data); bm.free()
    return len(keys)


def name_wheels(wheels, layout, front_axles=1):
    """Game names: car wheel_fl/fr/rl/rr (a second steering axle wheel_f2l/r, extra rear axles
    wheel_r2l/r...), trike wheel_front + wheel_rear_left/right, bike wheel_front/wheel_rear.
    Blender +Y is the front, +X the right. The first `front_axles` axles steer."""
    ys = sorted({round(w["centre"][1], 1) for w in wheels}, reverse=True)
    axles = []
    for w in sorted(wheels, key=lambda w: -w["centre"][1]):
        for a in axles:
            if abs(a[0]["centre"][1] - w["centre"][1]) < 0.3:
                a.append(w); break
        else:
            axles.append([w])
    for ai, axle in enumerate(axles):
        for w in axle:
            side = "l" if w["centre"][0] < -0.05 else ("r" if w["centre"][0] > 0.05 else "c")
            if layout == "bike" or (layout == "trike" and side == "c"):
                w["node"] = "wheel_front" if ai == 0 else "wheel_rear"
            elif layout == "trike":
                w["node"] = "wheel_rear_left" if side == "l" else "wheel_rear_right"
            else:
                if ai < front_axles:
                    tag = "f" if ai == 0 else f"f{ai + 1}"
                else:
                    ri = ai - front_axles
                    tag = "r" if ri == 0 else f"r{ri + 1}"
                w["node"] = f"wheel_{tag}{side}" if side != "c" else f"wheel_{tag}"
            w["steers"] = ai < (front_axles if layout == "car" else 1)
            w["axle"] = ai
    return axles


def separate_wheels(body, wheels, cache, by_faces=False):
    """Islands wholly inside each wheel's cylinder become the wheel node. by_faces=True also takes
    every remaining face whose vertices all lie inside the tyre cylinder (tyres fused to a mudguard
    or fork), so the whole tyre and rim spin."""
    lab, flab, co, boxes = cache
    objs = []
    taken = set()
    for w in wheels:
        cx, cy, cz = w["centre"]; r = w["radius"]
        x0, x1 = w["x0"] - 0.06, w["x1"] + 0.06
        keys = []
        for k, (lo, hi, idx) in boxes.items():
            if k in taken or lo[0] < x0 or hi[0] > x1:
                continue
            if hi[1] - lo[1] > 2.1 * r or hi[2] - lo[2] > 2.1 * r:
                continue
            p = co[idx]
            rad = np.sqrt((p[:, 1] - cy) ** 2 + (p[:, 2] - cz) ** 2).max()
            if rad <= r * 1.04 + 0.005:
                keys.append(k)
        taken.update(keys)
        w["islands"] = len(keys)
        w["_keys"] = keys
    # split in one pass per wheel (face labels refer to the original body)
    face_owner = {}
    for wi, w in enumerate(wheels):
        for k in w["_keys"]:
            face_owner[k] = wi
    owner = np.array([face_owner.get(int(f), -1) for f in flab], dtype=np.int64)
    if by_faces:
        me = body.data
        ls = np.empty(len(me.polygons), dtype=np.int64); me.polygons.foreach_get("loop_start", ls)
        lt = np.empty(len(me.polygons), dtype=np.int64); me.polygons.foreach_get("loop_total", lt)
        lv = np.empty(len(me.loops), dtype=np.int64); me.loops.foreach_get("vertex_index", lv)
        for wi, w in enumerate(wheels):
            cx, cy, cz = w["centre"]; r = w["radius"]
            inside = (np.sqrt((co[:, 1] - cy) ** 2 + (co[:, 2] - cz) ** 2) <= r * 1.03 + 0.004)                 & (co[:, 0] >= w["x0"] - 0.01) & (co[:, 0] <= w["x1"] + 0.01)
            # a face is inside when its loop with the fewest inside vertices still is (min over loops)
            vin = inside[lv].astype(np.int64)
            face_in = np.minimum.reduceat(vin, ls) if len(ls) else np.zeros(0, dtype=np.int64)
            take = (face_in == 1) & (owner == -1)
            owner[take] = wi
            w["faces_added"] = int(take.sum())
    # separate one by one: after each separate the body's polygons shrink, so recompute the mask by order
    remaining = owner
    for wi, w in enumerate(wheels):
        mask = remaining == wi
        o = _split_faces(body, mask, w["node"])
        remaining = remaining[~mask]
        if o is not None:
            _set_origin(o, w["centre"])
            objs.append(o)
        w["object"] = o
    return objs


def separate_box(body, box, name):
    """Islands of `body` wholly inside box (x0, x1, y0, y1, z0, z1, Blender metres) -> new object."""
    lab, flab, co = _islands(body)
    boxes = _island_boxes(lab, co)
    x0, x1, y0, y1, z0, z1 = box
    keys = {k for k, (lo, hi, _) in boxes.items()
            if lo[0] >= x0 and hi[0] <= x1 and lo[1] >= y0 and hi[1] <= y1 and lo[2] >= z0 and hi[2] <= z1}
    mask = np.array([int(f) in keys for f in flab], dtype=bool)
    return _split_faces(body, mask, name)


# ====================================================================== materials

def _principled(mat):
    if not mat or not mat.node_tree:
        return None
    return next((n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)


def _base_image(mat):
    bsdf = _principled(mat)
    if bsdf is None:
        return None
    stack = [l.from_node for l in bsdf.inputs["Base Color"].links]
    seen = 0
    while stack and seen < 20:
        n = stack.pop(); seen += 1
        if n.type == "TEX_IMAGE" and n.image:
            return n.image
        for i in n.inputs:
            stack.extend(l.from_node for l in i.links)
    return None


def _make_opaque(mat, dark=False):
    bsdf = _principled(mat)
    if bsdf is None:
        return
    for l in list(bsdf.inputs["Alpha"].links):
        mat.node_tree.links.remove(l)
    bsdf.inputs["Alpha"].default_value = 1.0
    try:
        mat.surface_render_method = "DITHERED"
    except Exception:  # noqa: BLE001
        pass
    if dark:
        for l in list(bsdf.inputs["Base Color"].links):
            mat.node_tree.links.remove(l)
        bsdf.inputs["Base Color"].default_value = (0.035, 0.045, 0.055, 1.0)
        bsdf.inputs["Roughness"].default_value = 0.15
        bsdf.inputs["Metallic"].default_value = 0.0


GLASS = r"glass|window|vidrio|cristal|windshield|windscreen|mica"


def merge_materials(paint_rx=None, glass_rx=GLASS, keep_alpha_rx=None, tex_tmp=None, recolour=None):
    """Untextured materials -> one 256 px palette `atlas`; materials sharing a base image merged;
    everything opaque, glass dark. The material matching paint_rx (untextured) stays apart as
    `paint`. recolour = {material regex: (r, g, b)} overrides plain colours (linear 0..1).
    Returns {material name: palette colour} for the manifest notes."""
    objs = c.meshes()
    mats = {m for o in objs for m in o.data.materials if m}
    plain, by_image, paint = {}, {}, None
    for m in mats:
        bsdf = _principled(m)
        img = _base_image(m)
        is_glass = bool(re.search(glass_rx, m.name, re.I)) or (bsdf is not None and not bsdf.inputs["Alpha"].links
                                                              and bsdf.inputs["Alpha"].default_value < 0.6)
        if keep_alpha_rx and re.search(keep_alpha_rx, m.name, re.I):
            by_image.setdefault(img.name if img else m.name, []).append(m)
            continue
        if is_glass:
            _make_opaque(m, dark=True)
            img = None
        else:
            _make_opaque(m)
        if paint_rx and re.search(paint_rx, m.name, re.I) and img is None and paint is None:
            paint = m
            continue
        if img is not None:
            by_image.setdefault(img.name, []).append(m)
        else:
            col = (0.5, 0.5, 0.5)
            if bsdf is not None:
                col = tuple(bsdf.inputs["Base Color"].default_value[:3])
                if bsdf.inputs["Base Color"].links:  # vertex colour or a node: take a neutral grey
                    col = (0.4, 0.4, 0.4)
            for rx, rgb in (recolour or {}).items():
                if re.search(rx, m.name, re.I):
                    col = rgb
            plain[m] = col
    # palette image: 8 x 8 cells of 32 px
    replace = {}
    if plain:
        cells = list(plain.items())[:64]
        img = bpy.data.images.new("vehicle_palette", 256, 256, alpha=False)
        px = np.zeros((256, 256, 4), dtype=np.float32); px[..., 3] = 1
        uv_of = {}
        for i, (m, col) in enumerate(cells):
            cx, cy = i % 8, i // 8
            px[cy * 32:(cy + 1) * 32, cx * 32:(cx + 1) * 32, :3] = col
            uv_of[m] = ((cx + 0.5) / 8, (cy + 0.5) / 8)  # Blender image rows run bottom-up = UV v
        img.pixels.foreach_set(px.ravel()); img.update()
        if tex_tmp:
            Path(tex_tmp).mkdir(parents=True, exist_ok=True)
            img.filepath_raw = str(Path(tex_tmp) / "vehicle_palette.png"); img.file_format = "PNG"; img.save()
        atlas = bpy.data.materials.new("atlas")
        atlas.use_nodes = True
        bsdf = _principled(atlas)
        tex = atlas.node_tree.nodes.new("ShaderNodeTexImage"); tex.image = img; tex.interpolation = "Closest"
        atlas.node_tree.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
        bsdf.inputs["Roughness"].default_value = 0.55
        bsdf.inputs["Metallic"].default_value = 0.0
        for o in objs:
            me = o.data
            if not me.uv_layers:
                me.uv_layers.new(name="UVMap")
            uv = me.uv_layers[0].data
            slot_uv = {i: uv_of[m] for i, m in enumerate(me.materials) if m in uv_of}
            if not slot_uv:
                continue
            if atlas.name not in [m.name for m in me.materials if m]:
                me.materials.append(atlas)
            ai = [i for i, m in enumerate(me.materials) if m == atlas][0]
            mi = np.empty(len(me.polygons), dtype=np.int64); me.polygons.foreach_get("material_index", mi)
            ls = np.empty(len(me.polygons), dtype=np.int64); me.polygons.foreach_get("loop_start", ls)
            lt = np.empty(len(me.polygons), dtype=np.int64); me.polygons.foreach_get("loop_total", lt)
            uvs = np.empty(len(uv) * 2, dtype=np.float32); uv.foreach_get("uv", uvs); uvs = uvs.reshape(-1, 2)
            for si, (u, v) in slot_uv.items():
                sel = np.flatnonzero(mi == si)
                if not len(sel):
                    continue
                loops = np.concatenate([np.arange(ls[f], ls[f] + lt[f]) for f in sel])
                uvs[loops] = (u, v)
                mi[sel] = ai
            uv.foreach_set("uv", uvs.ravel())
            me.polygons.foreach_set("material_index", mi)
            # every UV layer but the first is dropped (one TEXCOORD per vertex)
            while len(me.uv_layers) > 1:
                me.uv_layers.remove(me.uv_layers[-1])
    # merge materials that share one base image
    for name, ms in by_image.items():
        keep = ms[0]
        for m in ms[1:]:
            replace[m] = keep
    for o in objs:
        me = o.data
        for i, m in enumerate(me.materials):
            if m in replace:
                me.materials[i] = replace[m]
    if paint is not None:
        paint.name = "paint"
    for o in objs:
        _drop_unused_slots(o)
    return {m.name: [round(v, 3) for v in col] for m, col in plain.items()}


def _drop_unused_slots(o):
    me = o.data
    mi = np.empty(len(me.polygons), dtype=np.int64); me.polygons.foreach_get("material_index", mi)
    used = sorted(set(mi.tolist()))
    # merge duplicate slots (same material) first
    first = {}
    remap = {}
    for i, m in enumerate(me.materials):
        key = m.name if m else None
        if key in first:
            remap[i] = first[key]
        else:
            first[key] = i
    if remap:
        mi = np.array([remap.get(int(x), int(x)) for x in mi], dtype=np.int64)
    used = sorted(set(mi.tolist()))
    mats = [me.materials[i] for i in used]
    newidx = {u: k for k, u in enumerate(used)}
    mi = np.array([newidx[int(x)] for x in mi], dtype=np.int64)
    me.materials.clear()
    for m in mats:
        me.materials.append(m)
    me.polygons.foreach_set("material_index", mi)


def material_count():
    return len({m.name for o in c.meshes() for m in o.data.materials if m})


# ====================================================================== geometry helpers

def add_box(name, centre, size, colour, emissive=False):
    """A plain box (beacon bars, police light bar) in its own material appended to the palette later."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2])) + Vector(centre)
    me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free()
    o = bpy.data.objects.new(name, me); bpy.context.scene.collection.objects.link(o)
    m = bpy.data.materials.new(name + "_mat"); m.use_nodes = True
    b = _principled(m); b.inputs["Base Color"].default_value = (*colour, 1)
    if emissive:
        b.inputs["Emission Color"].default_value = (*colour, 1); b.inputs["Emission Strength"].default_value = 2.0
    me.materials.append(m)
    me.uv_layers.new(name="UVMap")
    return o


def empty(name, p):
    e = bpy.data.objects.new(name, None)
    e.empty_display_size = 0.05
    bpy.context.scene.collection.objects.link(e)
    e.location = Vector(p)
    return e


def mesh_bounds(objs):
    return c.bounds(objs)


def g(p):
    """Blender (x, y, z) -> glTF / Godot (x, y, z) rounded."""
    return [round(p[0], 3), round(p[2], 3), round(-p[1], 3)]


def faces_centroid(rx):
    """Centroids of faces whose material matches rx, grouped left/right x front/back."""
    pts = []
    for o in c.meshes():
        mw = o.matrix_world
        for poly in o.data.polygons:
            m = o.data.materials[poly.material_index] if o.data.materials else None
            if m and re.search(rx, m.name, re.I):
                pts.append(mw @ poly.center)
    return pts


def recolour_bus_paint(image_name):
    """Blue-and-white body strip -> the Chennai city family: cream body, maroon bands and skirt (sRGB)."""
    img = bpy.data.images[image_name]
    w, h = img.size
    px = np.empty(w * h * 4, dtype=np.float32); img.pixels.foreach_get(px); px = px.reshape(-1, 4)
    r, gg, b = px[:, 0], px[:, 1], px[:, 2]
    white = np.minimum(np.minimum(r, gg), b) > 0.75
    dark = (b - r > 0.2) & (b < 0.72)
    cream = np.array([0.93, 0.86, 0.66], dtype=np.float32); maroon = np.array([0.45, 0.07, 0.09], dtype=np.float32)
    shade = np.clip(b / max(float(np.percentile(b, 90)), 1e-3), 0.75, 1.05)[:, None]
    out = np.where((white | dark)[:, None], maroon[None, :], cream[None, :] * shade)
    px[:, :3] = out
    img.pixels.foreach_set(px.ravel()); img.update()


def flatten(rx_to_rgb):
    """Drop the base-colour texture of matching materials (lettering, plates) so they become plain panels."""
    for m in bpy.data.materials:
        for rx, rgb in rx_to_rgb.items():
            if re.search(rx, m.name, re.I):
                b = _principled(m)
                if b is None:
                    continue
                for l in list(b.inputs["Base Color"].links):
                    m.node_tree.links.remove(l)
                b.inputs["Base Color"].default_value = (*rgb, 1.0)
                for l in list(b.inputs["Emission Color"].links):
                    m.node_tree.links.remove(l)
                b.inputs["Emission Strength"].default_value = 0.0


def opaque_images(cap, overrides=None):
    """Every material is opaque, so a stray alpha channel would only make cap_textures keep a large
    PNG: scale each image to its cap first, then set alpha to 1 (it is then saved as JPEG)."""
    for img in list(bpy.data.images):
        if img.size[0] == 0 or img.channels != 4 or not img.users:
            continue
        c_px = cap
        for rx, px in (overrides or {}).items():
            if re.search(rx, img.name, re.I):
                c_px = px
        w, h = img.size
        sc = min(1.0, c_px / max(w, h))
        if sc < 1.0:
            img.scale(max(1, int(w * sc)), max(1, int(h * sc)))
        px = np.empty(img.size[0] * img.size[1] * 4, dtype=np.float32); img.pixels.foreach_get(px)
        if px[3::4].min() < 0.98:
            px[3::4] = 1.0
            img.pixels.foreach_set(px); img.update()


def drop_data_maps():
    """Unlink normal, metallic and roughness textures (phone budget: base colour only)."""
    for m in bpy.data.materials:
        b = _principled(m)
        if b is None:
            continue
        for sock in ("Normal", "Metallic", "Roughness"):
            for l in list(b.inputs[sock].links):
                m.node_tree.links.remove(l)
        b.inputs["Metallic"].default_value = 0.0
        b.inputs["Roughness"].default_value = 0.7


def police_light_bar(body):
    """A plain red / blue light bar on the roof (no insignia, no lettering)."""
    co = np.array([v.co for v in body.data.vertices])
    top = co[:, 2].max()
    roof = co[co[:, 2] > top - 0.06]
    y = roof[:, 1].max() - 0.35
    add_box("lightbar_base", (0.0, y, top + 0.04), (1.10, 0.26, 0.08), (0.02, 0.02, 0.02))
    add_box("lightbar_red", (-0.30, y, top + 0.12), (0.48, 0.22, 0.09), (0.80, 0.02, 0.02))
    add_box("lightbar_blue", (0.30, y, top + 0.12), (0.48, 0.22, 0.09), (0.02, 0.10, 0.85))
    for n in ("lightbar_base", "lightbar_red", "lightbar_blue"):
        o = bpy.data.objects[n]
        c.join([body, o], name="body")


BRANDS = r"bolero|mahindra|caterham|suzuki|maruti|ertiga|toyota|innova|tata|ashok|leyland|bajaj|pulsar|activa|honda|hero|tvs|yamaha|force|eicher|piaggio"


def rename_brands():
    """Real makers' or models' names left in material, image, object and mesh names -> neutral words."""
    n = 0
    for coll in (bpy.data.materials, bpy.data.images, bpy.data.objects, bpy.data.meshes):
        for d in coll:
            new = re.sub(BRANDS, "part", d.name, flags=re.I)
            if new != d.name:
                d.name = new
                n += 1
    return n


def delete_faces_by_image(rx):
    """Delete the faces whose material's base-colour image name matches rx (hidden interior sheets)."""
    n = 0
    for o in c.meshes():
        bad = {i for i, m in enumerate(o.data.materials) if m and _base_image(m) is not None
               and re.search(rx, _base_image(m).name, re.I)}
        if not bad:
            continue
        bm = bmesh.new(); bm.from_mesh(o.data)
        faces = [f for f in bm.faces if f.material_index in bad]
        n += len(faces)
        bmesh.ops.delete(bm, geom=faces, context="FACES")
        bm.to_mesh(o.data); bm.free()
    return n


def prune_small(target, objs=None, max_diag=None):
    """Delete the smallest mesh islands (bolts, cables, badges) until `objs` are near target. Only
    islands smaller than max_diag go, so a big panel or one side of the body is never deleted."""
    objs = [o for o in (c.meshes() if objs is None else objs) if o.data.polygons]
    total = c.tri_count(objs)
    if total <= target * 1.1:
        return total
    cand = []
    for o in objs:
        lab, flab, co = _islands(o)
        boxes = _island_boxes(lab, co)
        lt = np.empty(len(o.data.polygons), dtype=np.int64); o.data.polygons.foreach_get("loop_total", lt)
        tri_per_face = np.maximum(lt - 2, 0)
        tris = {}
        for f, l in enumerate(flab):
            tris[int(l)] = tris.get(int(l), 0) + int(tri_per_face[f])
        for k, (lo, hi, _) in boxes.items():
            d = float(np.linalg.norm(hi - lo))
            t = tris.get(k, 0)
            if t and (max_diag is None or d < max_diag):
                # least visible area per triangle first: bolts and cables go, window panes and panels stay
                cand.append((d * d / t, o.name, k, t))
    cand.sort()
    excess = total - target
    drop = {}
    for diag, on, k, t in cand:
        if excess <= 0:
            break
        drop.setdefault(on, set()).add(k)
        excess -= t
    for on, keys in drop.items():
        o = bpy.data.objects[on]
        lab, flab, co = _islands(o)
        bm = bmesh.new(); bm.from_mesh(o.data); bm.faces.ensure_lookup_table()
        bmesh.ops.delete(bm, geom=[bm.faces[i] for i, l in enumerate(flab) if int(l) in keys], context="FACES")
        bm.to_mesh(o.data); bm.free()
    return c.tri_count(objs)


def decimate_sym(target, objs, passes=4):
    """Collapse decimation mirrored about X (vehicles are left/right symmetric): keeps both flanks
    alike instead of eating one side first."""
    for _ in range(passes):
        total = c.tri_count(objs)
        if total <= target * 1.08:
            break
        ratio = max(0.01, target / total)
        for o in objs:
            bpy.context.view_layer.objects.active = o
            mod = o.modifiers.new("dec", "DECIMATE")
            mod.ratio = ratio
            mod.use_collapse_triangulate = True
            mod.use_symmetry = True
            mod.symmetry_axis = "X"
            while o.modifiers[0] != mod:
                bpy.ops.object.modifier_move_up(modifier=mod.name)
            bpy.ops.object.modifier_apply(modifier=mod.name)
    return c.tri_count(objs)


def planar(objs, degrees=3.0):
    """Planar dissolve (UV seams and material borders kept), then triangulate so counts are real."""
    for o in objs:
        bpy.context.view_layer.objects.active = o
        mod = o.modifiers.new("planar", "DECIMATE")
        mod.decimate_type = "DISSOLVE"
        mod.angle_limit = math.radians(degrees)
        mod.delimit = {"UV", "MATERIAL"}
        while o.modifiers[0] != mod:
            bpy.ops.object.modifier_move_up(modifier=mod.name)
        bpy.ops.object.modifier_apply(modifier=mod.name)
        tri = o.modifiers.new("tri", "TRIANGULATE")
        bpy.ops.object.modifier_apply(modifier=tri.name)


def drop_spikes(objs, lo, hi, margin=0.03):
    """Faces with a vertex outside the LOD0 bounds (+ margin) are decimation spikes: delete them."""
    n = 0
    for o in objs:
        bm = bmesh.new(); bm.from_mesh(o.data)
        mw = o.matrix_world
        bad = []
        for f in bm.faces:
            for v in f.verts:
                p = mw @ v.co
                if (p.x < lo.x - margin or p.x > hi.x + margin or p.y < lo.y - margin or p.y > hi.y + margin
                        or p.z < lo.z - margin or p.z > hi.z + margin):
                    bad.append(f)
                    break
        n += len(bad)
        if bad:
            bmesh.ops.delete(bm, geom=bad, context="FACES")
            bm.to_mesh(o.data)
        bm.free()
    return n


# ---------------------------------------------------------------- simple far wheels

_PIX = {}


def _image_px(img):
    if img.name not in _PIX:
        w, h = img.size
        px = np.empty(w * h * 4, dtype=np.float32); img.pixels.foreach_get(px)
        _PIX[img.name] = px.reshape(h, w, 4)
    return _PIX[img.name]


def wheel_look(o, radius):
    """From a detailed wheel: (material, tyre UV, hub UV). The tyre UV is the darkest texel under the
    outer faces, the hub UV the brightest under the inner faces, both from the wheel's main textured
    material, so the far wheel needs no new material or texture."""
    me = o.data
    if not me.polygons or not me.uv_layers:
        return None
    uv = np.empty(len(me.loops) * 2, dtype=np.float32); me.uv_layers[0].data.foreach_get("uv", uv); uv = uv.reshape(-1, 2)
    per_mat = {}
    for poly in me.polygons:
        m = me.materials[poly.material_index] if me.materials else None
        if m is None:
            continue
        u = uv[poly.loop_start:poly.loop_start + poly.loop_total].mean(0)
        rad = math.hypot(poly.center.y, poly.center.z)
        per_mat.setdefault(m.name, (m, []))[1].append((u, rad, poly.area))
    if not per_mat:
        return None
    ranked = sorted(per_mat.values(), key=lambda kv: -sum(a for _, _, a in kv[1]))
    ranked = [kv for kv in ranked if _base_image(kv[0]) is not None] + [kv for kv in ranked if _base_image(kv[0]) is None]
    m, faces = ranked[0]
    img = _base_image(m)
    if img is None or img.size[0] == 0:
        u = faces[0][0]
        return m, (float(u[0]), float(u[1])), (float(u[0]), float(u[1]))
    px = _image_px(img)
    h, w = px.shape[:2]

    def lum(u):
        x = int((u[0] % 1.0) * (w - 1)); y = int((u[1] % 1.0) * (h - 1))
        r, g_, b_ = px[y, x, :3]
        return 0.3 * r + 0.59 * g_ + 0.11 * b_
    outer = [f for f in faces if f[1] > 0.75 * radius] or faces
    inner = [f for f in faces if f[1] < 0.6 * radius] or faces
    tyre = min(outer, key=lambda f: lum(f[0]))[0]
    inner = sorted(inner, key=lambda f: lum(f[0]))
    hub = inner[int(0.7 * (len(inner) - 1))][0]  # a light texel of the rim, not the brightest highlight
    return m, (float(tyre[0]), float(tyre[1])), (float(hub[0]), float(hub[1]))


def wheel_proxy(o, look, radius, half_w, allow, style, outer_sign, x_mid=0.0, phase=0.0):
    """Replace a wheel's mesh by a simple one of about `allow` triangles (axis X, origin on the hub):
    'disc' = tyre band + side annulus + hub disc (outer side only when outer_sign is +-1, both sides
    when 0); 'ring' = open tyre ring (bicycles: the wheel is see-through between the spokes)."""
    m, uv_t, uv_h = look
    sides = [outer_sign] if outer_sign else [-1, 1]
    bm = bmesh.new()
    faces = []  # (face, is_hub, expected normal)

    def ring_pts(rr, x, n):
        # phase -pi/2 puts a vertex at the very bottom, so a coarse far wheel stands on the ground
        return [bm.verts.new((x_mid + x, rr * math.cos(2 * math.pi * k / n + phase), rr * math.sin(2 * math.pi * k / n + phase))) for k in range(n)]

    def add(vs, is_hub, normal):
        f = bm.faces.new(vs)
        faces.append((f, is_hub, Vector(normal)))

    if style == "ring":
        inner_r = 0.86 * radius
        bands = allow >= 64
        n = max(6, min(18, int(allow // 8))) if bands else max(6, min(12, int(allow // 4)))
        a0, a1 = ring_pts(radius, -half_w, n), ring_pts(radius, half_w, n)
        b0, b1 = ring_pts(inner_r, -half_w, n), ring_pts(inner_r, half_w, n)
        for k in range(n):
            k2 = (k + 1) % n
            mid = (0, math.cos(2 * math.pi * (k + 0.5) / n + phase), math.sin(2 * math.pi * (k + 0.5) / n + phase))
            if bands:
                add([a0[k], a0[k2], a1[k2], a1[k]], False, mid)
                add([b0[k], b1[k], b1[k2], b0[k2]], False, (0, -mid[1], -mid[2]))
            add([a1[k], a1[k2], b1[k2], b1[k]], False, (1, 0, 0))
            add([a0[k], b0[k], b0[k2], a0[k2]], False, (-1, 0, 0))
    else:
        per_n = 5 if outer_sign else 8  # triangles per segment: band 2 + per side annulus 2 + hub about 1
        n = max(6, min(16, int((allow + 4) // per_n)))
        with_annulus = n >= 8
        a0, a1 = ring_pts(radius, -half_w, n), ring_pts(radius, half_w, n)
        for k in range(n):
            k2 = (k + 1) % n
            mid = (0, math.cos(2 * math.pi * (k + 0.5) / n + phase), math.sin(2 * math.pi * (k + 0.5) / n + phase))
            add([a0[k], a0[k2], a1[k2], a1[k]], False, mid)
        for sgn in sides:
            rim = a1 if sgn > 0 else a0
            if with_annulus:
                hub_ring = ring_pts(0.6 * radius, sgn * half_w, n)
                for k in range(n):
                    k2 = (k + 1) % n
                    add([rim[k], rim[k2], hub_ring[k2], hub_ring[k]], False, (sgn, 0, 0))
                add(list(hub_ring), True, (sgn, 0, 0))
            else:
                add(list(rim), False, (sgn, 0, 0))
    for f, _, nrm in faces:
        f.normal_update()
        if f.normal.dot(nrm) < 0:
            f.normal_flip()
    hub_faces = {f for f, h, _ in faces if h}
    res = bmesh.ops.triangulate(bm, faces=[f for f, _, _ in faces])
    hub_tris = set()
    for new_f, orig in res["face_map"].items():  # new triangle -> the face it came from
        if orig in hub_faces:
            hub_tris.add(new_f)
    uvl = bm.loops.layers.uv.new("UVMap")
    for f in bm.faces:
        uvv = uv_h if (f in hub_faces or f in hub_tris) else uv_t
        for lp in f.loops:
            lp[uvl].uv = uvv
    old = o.data
    me = bpy.data.meshes.new(old.name)
    bm.to_mesh(me); bm.free()
    me.materials.append(m)
    o.data = me
    bpy.data.meshes.remove(old)
    return len(me.polygons)


def lod_chain(out_base, targets, tex_tmp, base_px=512, wheels=(), style="disc", layout="car"):
    """LOD0 as before (the whole scene to its budget). Every further LOD: each wheel node gets a
    simple far wheel (wheel_proxy, at least 16 triangles, so every LOD keeps its wheel nodes), then
    only the body is decimated (mirrored about X) to the rest of the target; small islands (under
    6 % of the largest span) go when decimation stalls, and faces poking out of the LOD0 bounds
    (collapse spikes) are deleted."""
    out_base = Path(out_base)
    lods = []
    looks = {}
    wobj = {w["node"]: w for w in wheels if w.get("object") is not None}
    lo0 = hi0 = None
    span = 1.0
    for i, target in enumerate(targets):
        if i > 0:
            target = min(target, lods[-1]["triangles"] // 2)
        if i == 0:
            c.decimate(target)
            if c.tri_count() > target * 1.1:
                prune_small(target)
                c.decimate(target)
            lo0, hi0 = c.bounds()
            span = max(hi0.x - lo0.x, hi0.y - lo0.y, hi0.z - lo0.z)
            for node, w in wobj.items():
                o = bpy.data.objects.get(node)
                if o is not None and o.data.polygons:
                    co = np.array([v.co for v in o.data.vertices])
                    # tyre half width: the detailed wheel's, at most 0.2 r on two-wheelers (0.33 r on cars)
                    frac = 0.2 if layout == "bike" else 0.33
                    hw = float(max(0.012, min(frac * w["radius"], (co[:, 0].max() - co[:, 0].min()) / 2)))
                    if style == "ring":  # a bicycle tyre is about 4 cm wide
                        hw = min(hw, 0.022)
                    looks[node] = (wheel_look(o, w["radius"]), hw, float(co[:, 0].max() + co[:, 0].min()) / 2)
        else:
            nw = max(1, len(looks))
            allow = max(16, int(0.3 * target / nw))
            for node, (look, hw, xm) in looks.items():
                o = bpy.data.objects.get(node)
                if o is None or look is None:
                    continue
                w = wobj[node]
                sgn = 0 if abs(w["centre"][0]) < 0.05 else (1 if w["centre"][0] > 0 else -1)
                wheel_proxy(o, look, w["radius"], hw, allow, style, sgn, xm)
            wheel_objs = [bpy.data.objects[n] for n in looks if bpy.data.objects.get(n)]
            body_objs = [o for o in c.meshes() if o not in wheel_objs and o.data.polygons]
            body_target = max(int(target * 0.4), target - c.tri_count(wheel_objs))
            # (no extra weld: it fuses the two faces of double-sided glass, which then vanish)
            if layout == "bike":  # two-wheelers are not mirror images (chain, exhaust, stand on one side)
                c.decimate(body_target, objs=body_objs)
            else:
                decimate_sym(body_target, body_objs)
            # collapse stalls on many small closed islands (a closed island keeps at least 4 triangles):
            # delete the smallest ones, widening the size cap step by step, never past 30 % of the span
            for cap in (0.06, 0.12, 0.2, 0.3):
                if c.tri_count(body_objs) <= body_target * 1.1:
                    break
                prune_small(body_target, body_objs, max_diag=cap * span)
                c.decimate(body_target, objs=body_objs)
            spikes = drop_spikes(body_objs, lo0, hi0)
            print(f"LOD{i}: wheels {c.tri_count(wheel_objs)} tris, body {c.tri_count(body_objs)} (target {body_target}), {spikes} spike faces deleted")
        for o in list(c.meshes()):
            if not o.data.polygons and not o.name.startswith("wheel_"):
                bpy.data.objects.remove(o, do_unlink=True)
        if i > 0:  # every LOD file carries its own textures: halve them per step (min 64 px)
            px = max(64, base_px >> i)
            c.cap_textures(Path(tex_tmp) / f"lod{i}", base_px=px, data_px=max(64, min(512, base_px) >> i))
        nm = out_base.with_suffix(".glb") if i == 0 else out_base.with_name(f"{out_base.stem}_lod{i}.glb")
        info = c.export_glb(nm)
        info["lod"] = i
        info["target"] = target
        lods.append(info)
        print(f"LOD{i} {nm.name}: {info['triangles']} tris (target {target}), {info['bytes'] // 1024} KB")
    return lods


# ====================================================================== build one model

def build(pid, out_dir):
    conf = CONFS[pid]
    name, kind = conf["name"], conf["kind"]
    b = BUDGETS["kinds"][kind]
    tex = TMP / "_tex" / pid
    log = {"id": pid, "name": name, "problems": list(conf.get("known_problems", []))}
    c.reset()
    c.import_gltf(conf.get("src", pid))
    c.drop_empties_and_cameras()
    if conf.get("keep"):
        c.keep_only(conf["keep"])
    if conf.get("delete"):
        c.delete_matching(conf["delete"])
    if conf.get("delete_by_material"):
        c.delete_matching(conf["delete_by_material"], by="material")
    if conf.get("delete_mat"):
        c.delete_faces_by_material(conf["delete_mat"])
    if conf.get("delete_image"):
        log["interior_faces_deleted"] = delete_faces_by_image(conf["delete_image"])
    for image, rects in conf.get("paint", {}).items():
        for x0, y0, x1, y1, mode, *col in rects:
            c.paint_rect(image, (x0, y0, x1, y1), mode=mode, color=col[0] if col else None)
    for hook in conf.get("pre_hooks", []):
        hook()
    if conf.get("far") == "hand":  # far LODs are hand-made afterwards (vehicles_rework.py, owner decision V1)
        conf = dict(conf, lod_targets=(conf.get("lod_targets") or [b["lod0"]])[:1])
    if conf.get("flatten"):
        flatten(conf["flatten"])
    c.apply_transforms()
    for ax, deg in conf.get("rotate", []):
        c.rotate(ax, deg)
    c.orient(conf["front"], kind="vehicle")
    c.scale_to(conf["length_m"], "length")
    if conf.get("scale_x"):  # a model built too wide for its length (M1)
        root = c.make_root()
        root.matrix_world = Matrix.Diagonal((conf["scale_x"], 1.0, 1.0, 1.0)) @ root.matrix_world
        bpy.context.view_layer.update()
    c.ground()
    c.apply_transforms()
    for o in c.meshes():
        if not o.data.polygons:
            bpy.data.objects.remove(o, do_unlink=True)
    body = c.join(name="body")
    log["source_triangles"] = c.tri_count()
    if conf.get("badges"):
        log["badge_islands_deleted"] = drop_badges(body)
    # wheels
    wheels, cache = find_wheels(body, conf["layout"], ground_tol=conf.get("ground_tol", 0.04))
    expect = {"bike": 2, "trike": 3}.get(conf["layout"], conf.get("wheels_expected", 4))
    if conf.get("wheel_hubs"):
        wheels = hub_wheels(cache, conf)
        log["problems"].append("tyres are split into many islands (tread blocks) and the bike stands on its stand: hubs given in the conf")
    elif len(wheels) < expect and conf.get("wheel_r"):
        wheels = contact_wheels(cache, conf)
        log["problems"].append("tyres are split into many islands (tread blocks): wheels found from ground contacts and a given radius")
    if conf.get("wheel_filter"):
        wheels = [w for w in wheels if conf["wheel_filter"](w)]
    if len(wheels) < expect:
        log["problems"].append(f"found {len(wheels)} ground-touching wheel groups, expected {expect}")
    axles = name_wheels(wheels, conf["layout"], conf.get("front_axles", 1))
    # centre between the axles (docs/vehicles.md)
    ys = [a[0]["centre"][1] for a in axles]
    if len(ys) >= 2:
        ymid = (max(ys) + min(ys)) / 2
        body.data.transform(Matrix.Translation((0, -ymid, 0)))
        lab, flab, co, boxes = cache
        co[:, 1] -= ymid
        boxes = {k: (lo - np.array([0, ymid, 0]), hi - np.array([0, ymid, 0]), idx) for k, (lo, hi, idx) in boxes.items()}
        cache = (lab, flab, co, boxes)
        for w in wheels:
            w["centre"][1] -= ymid
    wobjs = separate_wheels(body, wheels, cache, by_faces=conf.get("wheel_faces", False))
    for w in wheels:
        if w.get("object") is None:
            log["problems"].append(f"{w['node']}: no islands separated")
    # steering
    steer = None
    if conf.get("steering_box"):
        steer = separate_box(body, conf["steering_box"], "steering")
    # extra parts (light bar etc.)
    for hook in conf.get("post_hooks", []):
        hook(body, wheels, log)
    # weld body only (wheels keep their islands)
    c.weld([body])
    # materials
    palette = merge_materials(conf.get("paint_material"), keep_alpha_rx=conf.get("keep_alpha"), tex_tmp=tex,
                              recolour=conf.get("recolour"))
    log["materials"] = material_count()
    # measurements (Blender frame)
    lo, hi = c.bounds()
    size = {"length": round(hi.y - lo.y, 3), "width": round(hi.x - lo.x, 3), "height": round(hi.z - lo.z, 3)}
    blo, bhi = c.bounds([body])
    front_axle = max(ys) - (max(ys) + min(ys)) / 2 if len(ys) >= 2 else 0.0
    # ground clearance: lowest body vertex between the axles (middle 60 %)
    co = np.array([v.co for v in body.data.vertices])
    if len(ys) >= 2:
        span = front_axle
        mid = co[np.abs(co[:, 1]) < 0.6 * span]
        clearance = float(mid[:, 2].min()) if len(mid) else float(co[:, 2].min())
    else:
        clearance = float(co[:, 2].min())
    # anchors
    steer_axis = None
    front_w = [w for w in wheels if w["axle"] == 0]
    if conf["layout"] in ("bike", "trike") and front_w:
        rake = math.radians(conf.get("rake_deg", 25 if conf["layout"] == "bike" else 15))
        fw = front_w[0]
        hub_h = conf.get("bar_height", size["height"] * 0.75 if conf["layout"] == "bike" else 1.05)
        t = (hub_h - fw["centre"][2]) / math.cos(rake)
        col_top = (fw["centre"][0], fw["centre"][1] - math.sin(rake) * t, hub_h)
        steer_axis = [0.0, round(math.cos(rake), 4), round(math.sin(rake), 4)]  # Godot: up and back (+Z)
        if steer is not None:
            _set_origin(steer, col_top)
        else:
            steer = empty("steering", col_top)
            log["problems"].append("steering is an empty anchor (handlebar not separated from the body)")
    elif front_w:
        # cars: the steering wheel stays in the body (interior removed or fused): anchor only
        sx = size["width"] * 0.21 * (1 if conf.get("rhd", True) else -1)
        hub = (sx, front_axle - conf.get("wheel_back_m", 0.85), conf.get("steer_z", min(1.0, 0.62 * size["height"])))
        if conf.get("cab"):  # cab-forward vehicles: the driver sits over or ahead of the front axle
            cab = conf["cab"]
            hub = (cab["x"], hi.y - cab["steer_back"], cab["steer_z"])
        steer = empty("steering", hub)
        steer_axis = [0.0, 0.42, 0.91]
    seat = conf.get("seat") or _seat_guess(conf["layout"], size, front_axle)
    if conf.get("cab"):
        seat = (conf["cab"]["x"], hi.y - conf["cab"]["seat_back"], conf["cab"]["seat_z"])
    empty("seat_driver", seat)
    # lights
    lights = []
    for role, rx, default in (("head", conf.get("head_rx"), "front"), ("tail", conf.get("tail_rx"), "rear")):
        pts = faces_centroid(rx) if rx else []
        if pts:
            for side, sel in (("l", [p for p in pts if p.x < 0]), ("r", [p for p in pts if p.x >= 0])):
                if sel:
                    p = sum(sel, Vector()) / len(sel)
                    lights.append((f"light_{role}_{side}", (p.x, p.y, p.z), "from the lamp material"))
        else:
            yy = hi.y - 0.02 if default == "front" else lo.y + 0.02
            zz = conf.get(f"{role}_z", size["height"] * (0.45 if conf["layout"] == "car" else 0.55))
            sides = [("c", 0.0)] if conf["layout"] == "bike" or (conf["layout"] == "trike" and role == "head") else \
                [("l", lo.x + size["width"] * 0.15), ("r", hi.x - size["width"] * 0.15)]
            for side, xx in sides:
                lights.append((f"light_{role}_{side}", (xx, yy, zz), "estimated"))
    for n, p, how in list(lights):
        if n.startswith("light_tail"):
            lights.append((n.replace("tail", "brake"), p, how))
        if n.startswith("light_head") or n.startswith("light_tail"):
            side = n.rsplit("_", 1)[1]
            if side != "c":
                lights.append((f"light_indicator_{'front' if 'head' in n else 'rear'}_{side}",
                               (p[0] + (-0.04 if side == "l" else 0.04), p[1], p[2] - 0.05), "estimated"))
    for n, p, _ in lights:
        empty(n, p)
    empty("marker_front", (0.0, hi.y, size["height"] * 0.5))
    # LODs
    lod2 = b["lod2"]
    targets = conf.get("lod_targets") or [b["lod0"], b["lod1"]] + ([lod2] if lod2 else [])
    for o in c.meshes():  # no shape keys or modifiers left
        if o.data.shape_keys:
            o.shape_key_clear()
    if conf.get("drop_data_maps"):
        drop_data_maps()
    opaque_images(conf.get("base_px", b["texture_px"]), conf.get("tex_overrides"))
    log["brand_names_renamed"] = rename_brands()
    c.cap_textures(tex, base_px=conf.get("base_px", b["texture_px"]), data_px=min(512, b["texture_px"]),
                   overrides=conf.get("tex_overrides"))
    lods = lod_chain(Path(out_dir) / name, targets, tex, base_px=conf.get("base_px", b["texture_px"]),
                     wheels=wheels, style=conf.get("wheel_style", "disc"), layout=conf["layout"])
    # manifest
    rh = _ride_height(conf)
    wl = []
    for w in sorted(wheels, key=lambda w: (w["axle"], w["centre"][0])):
        if w.get("object") is None:
            continue
        cx, cy, cz = w["centre"]
        wl.append({"node": w["node"], "centre": g((cx, cy, cz)), "radius": round(w["radius"], 3),
                   "steers": bool(w["steers"]), "driven": _driven(conf, w), "islands": w["islands"]})
    phys_wheels = [{"x": wl_["centre"][0], "y": round(wl_["radius"] + 0.3 - rh, 3), "z": wl_["centre"][2],
                    "radius": wl_["radius"], "steers": wl_["steers"], "driven": wl_["driven"]} for wl_ in wl]
    collision = [{"shape": "box", "centre": [0.0, round((max(clearance, 0.1) + size["height"]) / 2, 3), round(-(lo.y + hi.y) / 2, 3)],
                  "size": [size["width"], round(size["height"] - max(clearance, 0.1), 3), size["length"]]}]
    extra = {
        "frame": "metres; +Y up, front faces -Z, +X right; ground at y = 0; origin centred between the axles",
        "replaces": conf["replaces"], "lod_distances_m": b["lod_distances_m"],
        "wheels": wl,
        "steering": {"node": "steering", "hub": g(steer.location) if steer else None, "axis": steer_axis,
                     "kind": "handlebar" if conf["layout"] in ("bike", "trike") else "wheel",
                     "mesh": bool(steer is not None and steer.type == "MESH")},
        "seats": [{"node": "seat_driver", "hip": g(seat), "role": "driver", "estimated": True}],
        "lights": [{"node": n, "at": g(p), "how": how} for n, p, how in lights],
        "anchors": {"marker_front": g((0.0, hi.y, size["height"] * 0.5))},
        "measured": {"wheelbase_m": round(max(ys) - min(ys), 3) if len(ys) >= 2 else None,
                     "track_m": _track(wheels), "ground_clearance_m": round(clearance, 3),
                     "materials": log["materials"]},
        "physics_proposed": {"rideHeight": rh, "wheels": phys_wheels,
                             "note": "wheel.y = radius + 0.3 - rideHeight (docs/vehicles.md), rideHeight of the type it would replace; handling numbers unchanged"},
        "palette": palette,
        "notes": conf.get("notes", ""),
    }
    if conf.get("paint_material"):
        extra["paint_surface"] = "material named `paint`: set albedo_color = Color(srgb)"
        extra["paints"] = conf.get("paints", [])
    man = c.write_manifest(Path(out_dir) / f"{name}.json", name, pid, kind, size, lods, collision, extra=extra)
    log.update({"lods": [(l["triangles"], l["bytes"]) for l in man["lods"]], "size_m": size, "wheels": wl,
                "measured": extra["measured"]})
    print("BUILD_LOG", json.dumps(log))
    return log


def _track(wheels):
    xs = [abs(w["centre"][0]) for w in wheels if abs(w["centre"][0]) > 0.05]
    return round(2 * sum(xs) / len(xs), 3) if xs else None


def _driven(conf, w):
    if conf["layout"] == "bike":
        return w["axle"] == 1
    if conf["layout"] == "trike":
        return w["axle"] == 1
    if conf.get("fwd", conf["kind"] == "car"):
        return w["axle"] == 0
    return w["axle"] >= conf.get("front_axles", 1)


def _ride_height(conf):
    try:
        rep = conf.get("physics_from") or conf["replaces"].split(",")[0].split(" ")[0]
        p = c.REPO / "assets" / "vehicles" / f"{rep}.json"
        if not p.exists():
            p = c.REPO / "assets" / "vehicles" / "legacy" / f"{rep}.json"
        return float(json.loads(p.read_text(encoding="utf-8"))["physics"]["rideHeight"])
    except Exception:  # noqa: BLE001
        return {"bike": 0.62, "trike": 0.7}.get(conf["layout"], 0.72)


def _seat_guess(layout, size, front_axle):
    if layout == "bike":
        return (0.0, -0.15 * front_axle, size["height"] * 0.62)
    if layout == "trike":
        return (0.0, front_axle * 0.35, 0.9)
    return (size["width"] * 0.2, front_axle * 0.1, min(size["height"] * 0.45, 0.75))


# ====================================================================== index

MATERIAL_CAP = 4  # proposed rule (decision fragment): at most 4 materials per vehicle LOD before traffic use


def write_index(out_dir):
    """index.json: every pick with status pass/fail, triangles and bytes per LOD, materials per LOD
    and traffic_ready (all LODs within MATERIAL_CAP materials; otherwise an atlas bake is still due)."""
    out_dir = Path(out_dir)
    rows = []
    confs = dict(CONFS)
    confs["K_ALT"] = {"name": "mpv_scripted", "kind": "car", "status": "pass",
                      "reason": "original model built by script (tools/blender/real/mpv_scripted.py) instead of a Sketchfab MPV"}
    for pid, conf in confs.items():
        p = out_dir / f"{conf['name']}.json"
        if p.exists():
            m = json.loads(p.read_text(encoding="utf-8"))
            mats = [len(c.glb_info(out_dir / l["file"])["materials"]) for l in m["lods"]]
            status = conf.get("status", "pass")
            ready = status == "pass" and max(mats) <= MATERIAL_CAP
            note = "" if status != "pass" or ready else \
                f"pass, not traffic-ready: {max(mats)} materials in a LOD (cap {MATERIAL_CAP}); needs an atlas bake first"
            rows.append({"id": pid, "name": conf["name"], "kind": conf["kind"], "status": status,
                         "reason": conf.get("reason", ""), "traffic_ready": ready, "note": note, "manifest": p.name,
                         "triangles": [l["triangles"] for l in m["lods"]], "materials": mats,
                         "bytes": sum(l["bytes"] for l in m["lods"])})
        else:
            rows.append({"id": pid, "name": conf["name"], "kind": conf["kind"], "status": "fail",
                         "reason": conf.get("reason", "not built"), "traffic_ready": False})
    (out_dir / "index.json").write_text(json.dumps({"batch": "vehicles", "models": rows}, indent=1) + "\n", encoding="utf-8")


def _glb_write(path, doc, views_data):
    """Write a GLB from a glTF dict and the bytes of each buffer view (in order)."""
    import struct
    new_bin = bytearray()
    for v, data in zip(doc["bufferViews"], views_data):
        while len(new_bin) % 4:
            new_bin.append(0)
        v["byteOffset"] = len(new_bin)
        v["byteLength"] = len(data)
        v["buffer"] = 0
        new_bin += data
    doc["buffers"] = [{"byteLength": len(new_bin)}]
    jb = c._pad4(json.dumps(doc, separators=(",", ":")).encode("utf-8"), b" ")
    bb = c._pad4(bytes(new_bin))
    total = 12 + 8 + len(jb) + 8 + len(bb)
    Path(path).write_bytes(struct.pack("<4sII", b"glTF", 2, total) + struct.pack("<II", len(jb), 0x4E4F534A) + jb
                           + struct.pack("<II", len(bb), 0x004E4942) + bb)


def mpv_fix(out_dir):
    """Plain Python, run after mpv_scripted.py: adds the light anchors (light_head/tail/brake/
    indicator_*) every other vehicle of the batch has, to the GLBs and the manifest. Positions come
    from the body bounds (front faces -Z). Idempotent. The kit's three small PNG palettes (albedo,
    metal/roughness, emission) are different images and stay PNG (JPEG would smear the cells)."""
    out_dir = Path(out_dir)
    man_p = out_dir / "mpv_scripted.json"
    man = json.loads(man_p.read_text(encoding="utf-8"))
    lights = None
    for lod in man["lods"]:
        path = out_dir / lod["file"]
        doc, binary = c.read_glb(path)
        views = [binary[v.get("byteOffset", 0):v.get("byteOffset", 0) + v["byteLength"]] for v in doc["bufferViews"]]
        # body bounds from the POSITION accessors of the non-wheel meshes (nodes only translated)
        lo = [1e9, 1e9, 1e9]
        hi = [-1e9, -1e9, -1e9]
        for n in doc["nodes"]:
            if "mesh" not in n or n.get("name", "").startswith("wheel_"):
                continue
            t = n.get("translation", [0, 0, 0])
            for pr in doc["meshes"][n["mesh"]]["primitives"]:
                a = doc["accessors"][pr["attributes"]["POSITION"]]
                for k in range(3):
                    lo[k] = min(lo[k], a["min"][k] + t[k])
                    hi[k] = max(hi[k], a["max"][k] + t[k])
        width, height = hi[0] - lo[0], hi[1] - lo[1]
        if lights is None:
            lights = []
            for role, zz in (("head", lo[2] + 0.03), ("tail", hi[2] - 0.03)):
                for side, xx in (("l", lo[0] + width * 0.16), ("r", hi[0] - width * 0.16)):
                    yy = round(0.47 * height if role == "head" else 0.55 * height, 3)
                    lights.append({"node": f"light_{role}_{side}", "at": [round(xx, 3), yy, round(zz, 3)], "how": "estimated"})
            for l in list(lights):
                n, (x, y, z) = l["node"], l["at"]
                side = n[-1]
                if "tail" in n:
                    lights.append({"node": n.replace("tail", "brake"), "at": [x, y, z], "how": "estimated"})
                front = "front" if "head" in n else "rear"
                lights.append({"node": f"light_indicator_{front}_{side}",
                               "at": [round(x + (-0.04 if side == "l" else 0.04), 3), round(y - 0.05, 3), z], "how": "estimated"})
        names = {n.get("name") for n in doc["nodes"]}
        scene = doc["scenes"][doc.get("scene", 0)]
        for l in lights:
            if l["node"] in names:
                continue
            doc["nodes"].append({"name": l["node"], "translation": l["at"]})
            scene["nodes"].append(len(doc["nodes"]) - 1)
        _glb_write(path, doc, views)
        info = c.glb_info(path)
        lod["bytes"] = info["bytes"]
        lod["textures"] = info["textures"]
    man["lights"] = lights
    man_p.write_text(json.dumps(man, indent=1, ensure_ascii=False) + "\n", encoding="utf-8", newline="\n")
    print("MPV_FIX", json.dumps({"lights": len(lights), "lods": [(l["file"], l["bytes"]) for l in man["lods"]]}))


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    if args and args[0] == "index":
        write_index(args[1]); return
    if args and args[0] == "mpvfix":
        mpv_fix(args[1]); return
    out_dir = Path(args[0])
    ids = args[1:] or [k for k in CONFS if k != "M1"]
    import vehicles_rework  # owner-approved rework of 28 Nov: D1 clean source, hand-made far LODs, atlases
    for pid in ids:
        try:
            vehicles_rework.before_build(pid)
            build(pid, out_dir)
            vehicles_rework.after_build(pid, out_dir)
        except Exception as e:  # noqa: BLE001 - keep going, the report says which failed
            import traceback
            traceback.print_exc()
            print("BUILD_FAIL", pid, repr(e))


if __name__ == "__main__":
    main()
