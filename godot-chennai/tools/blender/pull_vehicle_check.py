"""The theft pull pairs against the real vehicles, in Blender (coordinator, 12 Dec 2026: check the clips on
the vehicles before handing them over, not after).

Each vehicle's LOD0 model (assets/vehicles/<name>.glb) is put where the game puts the pair
(src/app/city_life/carjacking.gd, `_start_pull_clip`, `_pose_pull`, `_pose_carjacker`):

- the driver's hips on the clip's path from his seat (the manifest's driver `hip`), the seated part at the
  seat's height and the rest on the ground (`PullOut.hips_on`, lift 1.9-2.6 s); on a bus moved to the door
  from 0.9 to 1.95 s (`_bus_door`), and the landing bent to the spot beside the door from 2.3 s
  (`_landing_shift`, with nothing in the way);
- the carjacker at the clip's stand beside the seat (a bus's at its door), on the ground;
- the driver's door open (`open_deg` about its hinge); a bus's folding leaves folded away.

Then every clip frame from 0.9 s (the clip's start in the game) to the end: each bone (the game's
`VehicleChecks.LIMBS`, joint to joint) through the bodywork deeper than THROUGH counts the frame, as
`VehicleChecks._depth_in` measures it. A driver's bone already through something at 0.9 s is the seat's
matter until it comes clear (the game's `Watch.resting`). While the grip is full, the carjacker's
elbows are put where his arms reach the driver as the game holds them (two-bone, the clip's elbow plane)
and measured against his shoulders.

    blender -b --python tools/blender/author_carjack.py -- <out dir> --only=none --vehicles=hatchback,sedan
"""
import json
import math
import os

import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

import author_carjack as cj
import cast_animation as ca

REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
VEHICLE_DIR = os.path.join(REPO, "assets", "vehicles")
# The game's limbs (tests/support/vehicle_checks.gd LIMBS), joint to joint.
LIMBS = [("Hips", "Spine2"), ("Spine2", "Head"), ("Spine2", "LeftArm"), ("LeftArm", "LeftForeArm"),
         ("LeftForeArm", "LeftHand"), ("Spine2", "RightArm"), ("RightArm", "RightForeArm"),
         ("RightForeArm", "RightHand"), ("LeftUpLeg", "LeftLeg"), ("LeftLeg", "LeftFoot"),
         ("RightUpLeg", "RightLeg"), ("RightLeg", "RightFoot")]
LIMB_NAMES = ["trunk", "neck", "left shoulder", "left upper arm", "left forearm", "right shoulder",
              "right upper arm", "right forearm", "left thigh", "left shin", "right thigh", "right shin"]
THROUGH = 0.03
START = 0.9
BUS_AT_DOOR = 1.95
BUS_SILL = 0.45
LAND_OUT, LAND_BACK, AIM_FROM = 1.25, 0.6, 2.3
LIFT = (1.9, 2.6)
OUT_FIT = 2.55


def smoothstep(a, b, x):
    t = min(1.0, max(0.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def grip(t, bus):
    if bus:
        return smoothstep(1.7, BUS_AT_DOOR, t) * (1 - smoothstep(cj.THROW0, cj.THROW0 + 0.3, t))
    return smoothstep(cj.GRAB, cj.GRIP_FULL, t) * (1 - smoothstep(cj.THROW0, cj.THROW0 + 0.3, t))


def manifest(name):
    with open(os.path.join(VEHICLE_DIR, name + ".json"), encoding="utf8") as f:
        return json.load(f)


def clip_for(m):
    """(CHECK key, side) the game picks (`PullOut.pair_name`): the side the player stands on, the entry's."""
    side = int(m.get("entry", {}).get("side", 1))
    bike = m.get("kind") == "bike" or bool(m.get("leans"))
    base = "bike" if bike else ("pull_bus" if m.get("kind") == "bus" else "pull")
    return base + ("_r" if side >= 0 else "_l"), side


def to_b(g, seat):
    """A point of the vehicle frame (+X right, +Y up, front -Z) in the authoring frame: the seated hips over
    the origin, the driver facing -Y, his left +X."""
    return Vector((-(g[0] - seat[0]), g[2] - seat[2], g[1]))


def place(m, seat_auth, d):
    """The offsets the game adds (authoring frame): (carjacker, driver at clip time t)."""
    import bpy  # noqa: F401
    seat = m_seat(m)
    _, side = clip_for(m)
    door = Vector((0, 0, 0))
    if m.get("kind") == "bus":
        hx = half_x(m)
        e = m["entry"]["point"]
        door = Vector((-(side * (hx - BUS_SILL) - seat[0]), e[2] - seat[2], 0.0))
    k0 = int(round(START * cj.FPS))
    h0 = d[k0][1]["Hips"].translation
    h_end = d[-1][1]["Hips"].translation
    natural = door + Vector((h_end.x - h0.x, h_end.y - h0.y, 0))
    e = m["entry"]["point"]
    spot = to_b((side * (half_x(m) + LAND_OUT), 0.0, e[2] + LAND_BACK), seat)
    aim = Vector((spot.x - natural.x, spot.y - natural.y, 0))
    drop = seat[1] - seat_auth
    # The game puts the authored sill (author_carjack.SILL out from the seat) on this car's body side:
    # the carjacker and the driver's way out move out by the difference (CJ_SIDE_FIT=1; not yet in the game).
    fit = Vector((0, 0, 0))
    if os.environ.get("CJ_SIDE_FIT") and m.get("kind") not in ("bus", "bike") and not m.get("leans"):
        fit = Vector((-side * max(0.0, half_x(m) - abs(seat[0]) - cj.SILL), 0, 0))
    natural = natural + fit
    aim = Vector((spot.x - natural.x, spot.y - natural.y, 0))

    def driver(t):
        return (door * smoothstep(START, BUS_AT_DOOR, t) + fit * smoothstep(1.7, OUT_FIT, t)
                + aim * smoothstep(AIM_FROM, cj.LANDED, t) + Vector((0, 0, drop * (1 - smoothstep(LIFT[0], LIFT[1], t)))))
    return door + fit, driver


def m_seat(m):
    return next(s["hip"] for s in m["seats"] if s.get("role") in ("driver", "rider"))


def half_x(m):
    p = m.get("physics", {})
    if "halfExtents" in p:
        return float(p["halfExtents"][0])
    boxes = m.get("collision") or []
    return float(boxes[0]["half_extents"][0]) if boxes else 0.8


def load_vehicle(m):
    """Imports the LOD0 model in the authoring frame with the driver's door open; returns (objects, bvh)."""
    import bpy
    seat = m_seat(m)
    _, side = clip_for(m)
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(VEHICLE_DIR, m["name"] + ".glb"))
    objs = [o for o in set(bpy.data.objects) - before]
    put = Matrix.Translation((seat[0], -seat[2], 0.0)) @ Matrix.Rotation(math.pi, 4, "Z")
    for o in objs:
        if o.parent is None:
            o.matrix_world = put @ o.matrix_world
    bpy.context.view_layer.update()
    skip = set()
    doors = [dd for dd in m.get("doors", []) if dd.get("node")]
    near = [dd for dd in doors if dd["hinge"][0] * side > 0]
    folding = [dd for dd in near if "folding" in str(dd.get("notes", "")) or m.get("kind") == "bus"]
    hinged = [dd for dd in near if dd not in folding and dd["hinge"][2] < seat[2]]
    by_name = {o.name.split(".")[0]: o for o in objs}
    for dd in folding:
        o = by_name.get(dd["node"])
        if o is not None:
            skip.add(o)
            skip.update(o.children_recursive)
    if hinged:
        dd = min(hinged, key=lambda q: abs(q["hinge"][2] - seat[2]))
        o = by_name.get(dd["node"])
        if o is not None:
            at = o.matrix_world.translation.copy()
            ang = math.radians(float(dd.get("open_deg", 65.0)))
            o.matrix_world = Matrix.Translation(at) @ Matrix.Rotation(ang, 4, "Z") @ Matrix.Translation(-at) @ o.matrix_world
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    verts, polys = [], []
    for o in objs:
        if o.type != "MESH" or o in skip or o.name.startswith("Stand"):
            continue
        ev = o.evaluated_get(dg)
        me = ev.to_mesh()
        me.calc_loop_triangles()
        base = len(verts)
        mw = o.matrix_world
        verts.extend(mw @ v.co for v in me.vertices)
        polys.extend(tuple(base + i for i in tri.vertices) for tri in me.loop_triangles)
        ev.to_mesh_clear()
    return objs, BVHTree.FromPolygons(verts, polys, all_triangles=True)


def depth(bvh, a, b):
    """`VehicleChecks._depth_in`: the first face the bone crosses, the nearer end's distance to its plane."""
    v = b - a
    n = v.length
    if n < 1e-4:
        return 0.0
    loc, nor, _, _ = bvh.ray_cast(a, v / n, n)
    if loc is None:
        return 0.0
    return min(abs((a - loc).dot(nor)), abs((b - loc).dot(nor)))


def elbow_reaching(s, e, w, target):
    """The elbow of a two-bone arm (shoulder s, elbow e, wrist w) whose wrist goes to `target`, kept in the
    plane the clip bent it in."""
    a, b = (e - s).length, (w - e).length
    dv = target - s
    dist = max(1e-4, min(dv.length, a + b - 1e-4))
    u = dv.normalized()
    pole = (e - s) - u * (e - s).dot(u)
    if pole.length < 1e-6:
        pole = Vector((0, 0, -1))
    pole.normalize()
    x = (a * a - b * b + dist * dist) / (2 * dist)
    return s + u * x + pole * math.sqrt(max(0.0, a * a - x * x))


def measure(name, d, pf, root):
    """{vehicle: report} for one vehicle (its pair from CHECK)."""
    m = manifest(name)
    bus = m.get("kind") == "bus"
    k0 = int(round(START * cj.FPS))
    seat_auth = d[k0][1]["Hips"].translation.z
    c_off, d_off = place(m, seat_auth, d)
    objs, bvh = load_vehicle(m)
    out = {"vehicle": name, "frames": {"driver": 0, "player": 0}, "worst": {"driver": (0.0, 0.0, ""), "player": (0.0, 0.0, "")},
           "elbow": -1.0, "tally": {"driver": {}, "player": {}}, "worst_k": k0, "objs": objs, "c_off": c_off, "d_off": d_off}
    resting = set()
    for k in range(k0, len(d)):
        t = d[k][0]
        dm = {nm: mt.translation + d_off(t) for nm, mt in d[k][1].items()}
        pm = {nm: (root @ mt).translation + c_off for nm, mt in pf[k][1].items()}
        for who, js in (("driver", dm), ("player", pm)):
            hit, deep, what = False, 0.0, ""
            for i, (a, b) in enumerate(LIMBS):
                dep = depth(bvh, js[a], js[b])
                if who == "driver":
                    if k == k0 and dep > 0.0:
                        resting.add(i)
                    if i in resting:
                        if dep > 0.0:
                            continue
                        resting.discard(i)
                if dep > THROUGH:
                    hit = True
                    tl = out["tally"][who].setdefault(LIMB_NAMES[i], [0, t, t, 0.0])
                    tl[0] += 1
                    tl[2] = t
                    tl[3] = max(tl[3], dep)
                    if dep > deep:
                        deep, what = dep, LIMB_NAMES[i]
            if hit:
                out["frames"][who] += 1
                if deep > out["worst"][who][0]:
                    out["worst"][who] = (deep, t, what)
        # The game holds his palms on the driver: the clip's palms moved by how much the game moved the
        # driver against him, at the grip's weight.
        w = grip(t, bus)
        if w >= 0.99:
            shift = d_off(t) - c_off
            for s in ("Left", "Right"):
                sh, el, wr = pm[s + "Arm"], pm[s + "ForeArm"], pm[s + "Hand"]
                e2 = elbow_reaching(sh, el, wr, wr + shift * w)
                out["elbow"] = max(out["elbow"], e2.z - sh.z)
    worst = max(out["worst"].values(), key=lambda q: q[0])
    out["worst_k"] = int(round(worst[1] * cj.FPS)) if worst[0] > 0 else int(round(2.1 * cj.FPS))
    return out


OUT = ["."]


def run(names, check, tgt, rig, out_dir):
    import bpy
    OUT[0] = out_dir
    rows, reports = [], []
    prig = _carjacker(bpy)
    ptgt = ca.TargetRig(prig)
    for r in (rig, prig):
        r.animation_data_clear()
        for pb in r.pose.bones:
            pb.rotation_mode = "QUATERNION"
    for name in names:
        key, _ = clip_for(manifest(name))
        d, pf, root, _ = check[key]
        rep = measure(name, d, pf, root)
        reports.append(rep)
        fr = rep["frames"]
        wd, wp = rep["worst"]["driver"], rep["worst"]["player"]
        print("VEH %-15s %-11s driver %3d frames (%.2f m %s %.2f s), carjacker %3d frames (%.2f m %s %.2f s), elbow over shoulder %.1f cm" % (
            name, key, fr["driver"], wd[0], wd[2], wd[1], fr["player"], wp[0], wp[2], wp[1], rep["elbow"] * 100))
        for who in ("driver", "player"):
            for limb, (n, a, b, dp) in rep["tally"][who].items():
                print("   %s %s %d frames %.2f-%.2f s, %.2f m" % (who, limb, n, a, b, dp))
        rows.append(_tiles(bpy, rep, d, pf, root, rig, tgt, prig, ptgt))
        for o in rep["objs"]:
            bpy.data.objects.remove(o, do_unlink=True)
    tot_d = sum(r["frames"]["driver"] for r in reports)
    tot_p = sum(r["frames"]["player"] for r in reports)
    print("VEHTOTAL driver %d carjacker %d frames over %d vehicles (clip frames at %d/s); worst elbow %.1f cm" % (
        tot_d, tot_p, len(reports), cj.FPS, max(r["elbow"] for r in reports) * 100))
    sheet = np.concatenate(rows[::-1], axis=0)
    img = bpy.data.images.new("vehicles", sheet.shape[1], sheet.shape[0])
    img.pixels = sheet.ravel()
    img.filepath_raw = os.path.join(out_dir, "pull_vehicles.png")
    img.file_format = "PNG"
    img.save()
    print("SHEET", img.filepath_raw)


def _carjacker(bpy):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(REPO, "assets", "people", "it_professional_m.glb"))
    return next(o for o in set(bpy.data.objects) - before if o.type == "ARMATURE")


def _tiles(bpy, rep, d, pf, root, rig, tgt, prig, ptgt):
    """One row: the worst frame from outside the door and from above, the vehicle's name burnt in by the
    tile order (the VEH lines name the rows top to bottom)."""
    scn = bpy.context.scene
    scn.render.engine = "BLENDER_WORKBENCH"
    scn.display.shading.light = "STUDIO"
    scn.display.shading.color_type = "MATERIAL"
    scn.render.resolution_x, scn.render.resolution_y = 480, 480
    if scn.camera is None:
        cd = bpy.data.cameras.new("vc")
        cd.type = "ORTHO"
        cam = bpy.data.objects.new("vc", cd)
        scn.collection.objects.link(cam)
        scn.camera = cam
    cam = scn.camera
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = 3.2
    k = min(rep["worst_k"], len(d) - 1)
    t = d[k][0]
    basis = ca.basis_matrices(tgt, d[k][1])
    for nm in tgt.order:
        rig.pose.bones[ca.P + nm].matrix_basis = basis[nm]
    rig.matrix_world = Matrix.Translation(rep["d_off"](t))
    basis = ca.basis_matrices(ptgt, pf[k][1])
    for nm in ptgt.order:
        prig.pose.bones[ca.P + nm].matrix_basis = basis[nm]
    prig.matrix_world = Matrix.Translation(rep["c_off"]) @ root
    centre = (rig.matrix_world @ d[k][1]["Hips"].translation + prig.matrix_world @ pf[k][1]["Hips"].translation) / 2
    side = 1 if (prig.matrix_world @ pf[0][1]["Hips"].translation).x > 0 else -1
    row = []
    for view in ((-side, 0, 0), (0, 0, -1), (0, -1, 0)):
        v = Vector(view)
        if view[2] < 0:
            cam.location = centre + Vector((0, 0, 4.0))
            cam.data.ortho_scale = 4.5
            cam.rotation_euler = Vector((0, 0.001, -1)).to_track_quat("-Z", "Y").to_euler()
        else:
            cam.data.ortho_scale = 3.2
            cam.location = centre - v * 6 + Vector((0, 0, 0.2))
            cam.rotation_euler = v.to_track_quat("-Z", "Y").to_euler()
        path = os.path.join(OUT[0], "_vtile.png")
        scn.render.filepath = path
        bpy.ops.render.render(write_still=True)
        img = bpy.data.images.load(path)
        a = np.array(img.pixels[:]).reshape(img.size[1], img.size[0], 4)
        bpy.data.images.remove(img)
        row.append(a)
    rig.matrix_world = Matrix()
    return np.concatenate(row, axis=1)
