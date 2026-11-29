"""
Batch 6 (people): fits the Sketchfab people picks to the cast's skeleton, or reports why not.

    blender -b --factory-startup --python tools/blender/real/people.py -- <work dir> [MAN1 WOM1 WRK1]

The owner's rule: a person is used only if it works with our skeleton and clips (G-19: MPFB
`mixamo` skeleton, A-pose rest, the five clips idle, walk, run, sit, talk). The picks are
unrigged scans/generations, so each one is fitted to a cast person of similar build and clothing
(`REF`, a file in assets/people/) with the cast pipeline's own idea (characters.py
weights_from_body: weights from the nearest point of the body surface):

1. Import the reference cast GLB (skeleton, Body, Body_LOD1, the five baked CC0 clips).
2. Import the pick, weld, drop loose specks, decimate to the cast budget (budgets.json 'person'),
   scale to the reference's height, centre on its torso, front towards glTF +Z.
3. Pose the reference's arms to the pick's arm pose (coordinate search on shoulder, upper arm
   and elbow angles; cost = distance of the reference's arm surface to the pick's surface, with
   a penalty for sinking inside it).
4. Transfer the posed reference body's skin weights to the pick, then undo the pose exactly
   (inverse of the blended bone matrices per vertex), so the pick rests in our A-pose and every
   cast clip plays on it unchanged.
5. LOD1 = the same mesh decimated, on the same skeleton (G-10: one GLB, Body + Body_LOD1).
6. Measure: per clip, edge stretch of the skinned pick against its rest (and the reference
   body's own stretch for comparison); arm/torso and leg/leg interpenetration counts.
7. Export <work>/<name>.glb + <name>_report.json. The caller (or the PASS list below) copies
   passing models into assets/real/people/.

Nothing Mixamo-derived is used: the clips are the cast's CC0 clips (G-100) already inside the
reference GLB; the bone names are MPFB's.
"""
from __future__ import annotations

import json
import math
import sys
from pathlib import Path

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import common as c  # noqa: E402

PEOPLE = HERE.parent.parent.parent / "assets" / "people"
BUDGET = json.loads((HERE / "budgets.json").read_text(encoding="utf-8"))
PERSON = BUDGET.get("kinds", BUDGET).get("person", {"lod0": 9700, "lod1": 3400, "texture_px": 512})

MODELS = {
    "MAN1": {"name": "veshti_man", "ref": "shopkeeper_m.glb", "turn_deg": 0.0,
             # arms hang straight in the source (preview.jpg); once correctly centred, the free search
             # bent the elbows 115-120 deg into the veshti front and un-posing flung those faces away
             "elbow_max": 30},
    "WOM1": {"name": "saree_woman_green", "ref": "flower_vendor.glb", "turn_deg": 0.0},
    # WRK1 was rejected on 28 Nov 2026 (G-665: Reallusion base content and copied real insignia); the
    # entry stays only so the batch-6 record reproduces. Do not ship it.
    "WRK1": {"name": "police_man", "ref": "police_constable.glb", "turn_deg": 0.0},
}
CLIPS = ("idle", "walk", "run", "sit", "talk")


def log(*a):
    print("PEOPLE", *a, flush=True)


def bone(arm, suffix):
    for b in arm.pose.bones:
        if b.name.split(":")[-1] == suffix:
            return b
    raise KeyError(suffix)


def verts_world(obj, evaluated=True):
    dg = bpy.context.evaluated_depsgraph_get()
    ev = obj.evaluated_get(dg) if evaluated else obj
    me = ev.to_mesh()
    co = np.empty(len(me.vertices) * 3, dtype=np.float64)
    me.vertices.foreach_get("co", co)
    ev.to_mesh_clear()
    co = co.reshape(-1, 3)
    mw = np.array(obj.matrix_world)
    return co @ mw[:3, :3].T + mw[:3, 3]


def weights_matrix(obj, names):
    idx = {g.index: names.index(g.name) for g in obj.vertex_groups if g.name in names}
    w = np.zeros((len(obj.data.vertices), len(names)))
    for v in obj.data.vertices:
        for g in v.groups:
            if g.group in idx:
                w[v.index, idx[g.group]] = g.weight
    s = w.sum(1, keepdims=True)
    s[s == 0] = 1
    return w / s


ARM_CHAIN = ("Arm", "ForeArm", "Hand", "HandThumb", "HandIndex", "HandMiddle", "HandRing", "HandPinky")


def arm_side(name):
    """'Left' / 'Right' when the bone is part of an arm below the shoulder, else ''."""
    n = name.split(":")[-1]
    for side in ("Left", "Right"):
        if n.startswith(side) and n[len(side):].startswith(ARM_CHAIN) and not n[len(side):].startswith("Shoulder"):
            return side
    return ""


def segment_dist(p, a, b):
    ab = b - a
    t = np.clip(((p - a) @ ab) / max(float(ab @ ab), 1e-9), 0.0, 1.0)
    return np.linalg.norm(p - (a + t[:, None] * ab), axis=1)


def cut_contacts(scan, arm, region, fill=True):
    """Where a hand or forearm touches the body in the scan (fused into one surface), delete the
    faces that join an arm region to the body below the armpits, so the arm can swing free.
    The shoulders keep their faces. Small holes left behind are closed (fill)."""
    A = arm.matrix_world
    armpit = min((A @ bone(arm, s + "Arm").head).z for s in ("Left", "Right")) - 0.10
    bm = bmesh.new(); bm.from_mesh(scan.data)
    bm.faces.ensure_lookup_table(); bm.verts.ensure_lookup_table()
    kill = []
    for f in bm.faces:
        regs = {int(region[v.index]) for v in f.verts}
        if len(regs) > 1 and f.calc_center_median().z < armpit:
            kill.append(f)
    nverts = len(bm.verts)
    bmesh.ops.delete(bm, geom=kill, context="FACES_ONLY")
    loose = [v for v in bm.verts if not v.link_faces]
    bmesh.ops.delete(bm, geom=loose, context="VERTS")
    filled = 0
    if fill and kill:
        edges = [e for e in bm.edges if e.is_boundary]
        res = bmesh.ops.holes_fill(bm, edges=edges, sides=40)
        filled = len(res.get("faces", []))
        bmesh.ops.triangulate(bm, faces=res.get("faces", []))
    bm.to_mesh(scan.data); bm.free()
    scan.data.update()
    return {"faces": len(kill), "loose_verts": len(loose), "fill_faces": filled, "verts_before": nverts}


def region_transfer(scan, ref_body, arm, names, opts, k=4):
    """Skin weights from the posed reference body, by region. A scan vertex counts as arm only
    inside capsules around the posed arm bones (sized from the reference's own arm flesh), and
    then takes weights from the reference's arm vertices only; every other vertex takes weights
    from the reference's body (non-arm) vertices only. Stops cloth that a hand touches (a veshti
    or saree at the hip) from swinging with the arm."""
    from mathutils.kdtree import KDTree
    rp = verts_world(ref_body)
    RW = weights_matrix(ref_body, names)
    sides = np.array([arm_side(n) for n in names])
    dom_side = sides[RW.argmax(1)]
    sp = verts_world(scan, evaluated=False)
    A = arm.matrix_world
    region = np.zeros(len(sp), dtype=np.int64)
    scale = float(opts.get("arm_capsule_scale", 1.8))
    for si, side in ((1, "Left"), (2, "Right")):
        inside = np.zeros(len(sp), dtype=bool)
        for seg, tip in (("Arm", None), ("ForeArm", None), ("Hand", f"{side}HandMiddle3")):
            pb = bone(arm, side + seg)
            a = np.array(A @ pb.head)
            try:
                b = np.array(A @ bone(arm, tip).tail) if tip else np.array(A @ pb.tail)
            except KeyError:
                b = np.array(A @ pb.tail)
            if seg == "Arm":  # leave the shoulder cap to the body weights
                a = a + (b - a) * 0.12
            own = RW[:, names.index(pb.name)] > 0.5
            if seg == "Hand":
                own = own | np.array([names[j].split(":")[-1].startswith(side + "Hand") for j in RW.argmax(1)])
            r = np.percentile(segment_dist(rp[own], a, b), 90) * scale + 0.01 if own.any() else 0.06
            inside |= segment_dist(sp, a, b) < r
        region[inside & (region == 0)] = si
    if opts.get("lock_arms"):  # experiment: arms ride on the shoulders/spine/hips, no arm bones
        region[:] = 0
    W = np.zeros((len(sp), len(names)))
    for si, side in ((0, ""), (1, "Left"), (2, "Right")):
        src = np.nonzero(dom_side == side)[0]
        dst = np.nonzero(region == si)[0]
        if not len(src) or not len(dst):
            continue
        kd = KDTree(len(src))
        for j, vi in enumerate(src):
            kd.insert(rp[vi], j)
        kd.balance()
        for vi in dst:
            hits = kd.find_n(sp[vi], k)
            ws = np.array([1.0 / max(h[2], 1e-4) for h in hits])
            W[vi] = (ws[:, None] * RW[[src[h[1]] for h in hits]]).sum(0) / ws.sum()
        if side:  # an arm vertex only moves with its own arm and the shoulder above it
            keep = np.array([sides[j] == side or names[j].split(":")[-1] == side + "Shoulder" for j in range(len(names))])
        else:
            keep = sides == ""
        W[dst] = W[dst] * keep
    return W, region


def clean_weights(obj, names, smooth=2, limit=4, W=None, region=None):
    """Smooth along edges (scan triangles are uneven; only within a region when given), keep the 4
    largest, normalise, write back."""
    W = weights_matrix(obj, names) if W is None else W
    e = edge_list(obj)
    if region is not None:
        e = e[region[e[:, 0]] == region[e[:, 1]]]
    for _ in range(smooth):
        acc = np.zeros_like(W); cnt = np.zeros(len(W))
        np.add.at(acc, e[:, 0], W[e[:, 1]]); np.add.at(acc, e[:, 1], W[e[:, 0]])
        np.add.at(cnt, e[:, 0], 1); np.add.at(cnt, e[:, 1], 1)
        cnt[cnt == 0] = 1
        W = 0.5 * W + 0.5 * acc / cnt[:, None]
    if W.shape[1] > limit:
        cut = np.sort(W, axis=1)[:, -limit][:, None]
        W = np.where(W >= cut, W, 0.0)
    empty = W.sum(1) == 0
    if empty.any():
        W[empty, [i for i, n in enumerate(names) if n.endswith(":Hips")][0]] = 1.0
    W = W / W.sum(1, keepdims=True)
    for g in list(obj.vertex_groups):
        obj.vertex_groups.remove(g)
    for bi, n in enumerate(names):
        g = obj.vertex_groups.new(name=n)
        nz = np.nonzero(W[:, bi] > 1e-4)[0]
        for vi in nz:
            g.add([int(vi)], float(W[vi, bi]), "REPLACE")
    return W


def deform_matrices(arm, names):
    A = np.array(arm.matrix_world)
    Ai = np.linalg.inv(A)
    out = []
    for n in names:
        pb = arm.pose.bones[n]
        out.append(A @ np.array(pb.matrix) @ np.linalg.inv(np.array(pb.bone.matrix_local)) @ Ai)
    return np.array(out)


def rotate_world(arm, pb, axis, deg):
    """Turn a pose bone about a world axis through its head (children follow)."""
    A = arm.matrix_world
    head = A @ pb.head
    R = Matrix.Translation(head) @ Matrix.Rotation(math.radians(deg), 4, Vector(axis)) @ Matrix.Translation(-head)
    pb.matrix = A.inverted() @ R @ A @ pb.matrix
    bpy.context.view_layer.update()


def loose_cleanup(obj, keep_frac=0.02):
    bm = bmesh.new(); bm.from_mesh(obj.data)
    bm.verts.ensure_lookup_table()
    seen = set(); parts = []
    for v in bm.verts:
        if v.index in seen:
            continue
        stack = [v]; part = []
        seen.add(v.index)
        while stack:
            x = stack.pop(); part.append(x)
            for e in x.link_edges:
                o = e.other_vert(x)
                if o.index not in seen:
                    seen.add(o.index); stack.append(o)
        parts.append(part)
    big = max(len(p) for p in parts)
    drop = [v for p in parts if len(p) < big * keep_frac for v in p]
    bmesh.ops.delete(bm, geom=drop, context="VERTS")
    bm.to_mesh(obj.data); bm.free()
    return len(parts), len(drop)


def torso_centre(p, hh, lo=0.70, hi=0.80, half_width=0.10):
    z0 = p[:, 2].min()
    band = p[(p[:, 2] > z0 + lo * hh) & (p[:, 2] < z0 + hi * hh)]
    xm = np.median(band[:, 0])
    col = band[np.abs(band[:, 0] - xm) < half_width]
    if len(col) < 20:
        col = band
    y = 0.5 * (np.percentile(col[:, 1], 3) + np.percentile(col[:, 1], 97))
    return np.array([float(np.median(col[:, 0])), float(y), float(z0)])


def band_centres(p, hh):
    """Centre (x, depth) of the chest column, the head and the feet; same measure for pick and ref."""
    z0 = p[:, 2].min()
    out = {"chest": torso_centre(p, hh)[:2], "head": torso_centre(p, hh, 0.90, 0.99, 0.12)[:2]}
    feet = p[p[:, 2] < z0 + 0.06 * hh]
    out["feet"] = np.array([float(np.median(feet[:, 0])), float(0.5 * (feet[:, 1].min() + feet[:, 1].max()))])
    return out


def build(pick, opts, work: Path) -> dict:
    rep = {"id": pick, "name": opts["name"], "ref": opts["ref"], "problems": []}
    c.reset()
    # The cast clips were authored at 30 fps (walk has 40 samples over 1.333 s). Import at 30 fps so
    # the keys stay on whole frames, and export slid to zero: clip lengths then match the cast exactly
    # (fix round: at the default 24 fps the clips came out 1/24 s late and resampled).
    bpy.context.scene.render.fps = 30
    bpy.context.scene.render.fps_base = 1.0
    # 1. reference
    bpy.ops.import_scene.gltf(filepath=str(PEOPLE / opts["ref"]))
    arm = next(o for o in bpy.context.scene.objects if o.type == "ARMATURE")
    ref_body = next(o for o in bpy.context.scene.objects if o.type == "MESH" and o.name == "Body")
    ref_lod1 = next((o for o in bpy.context.scene.objects if o.type == "MESH" and o.name == "Body_LOD1"), None)
    actions = sorted(a.name for a in bpy.data.actions)
    rep["ref_actions"] = actions
    log(pick, "ref", opts["ref"], "armature", arm.name, "bones", len(arm.data.bones), "actions", actions,
        "arm matrix identity", arm.matrix_world == Matrix.Identity(4))
    # rest pose: no action on the rig while fitting
    if arm.animation_data:
        arm.animation_data.action = None
        for t in arm.animation_data.nla_tracks:
            t.mute = True
    for pb in arm.pose.bones:
        pb.matrix_basis = Matrix.Identity(4)
    bpy.context.view_layer.update()
    ref_co = verts_world(ref_body)
    ref_h = float(ref_co[:, 2].max() - ref_co[:, 2].min())

    # 2. the pick
    before = set(bpy.context.scene.objects)
    bpy.ops.import_scene.gltf(filepath=str(c.find_gltf(pick)))
    new = [o for o in bpy.context.scene.objects if o not in before]
    scan_objs = [o for o in new if o.type == "MESH"]
    if any(o.type == "ARMATURE" for o in new):
        rep["source_rig"] = [o.name for o in new if o.type == "ARMATURE"]
        log(pick, "source has its own armature", rep["source_rig"])
    for o in scan_objs:
        mw = o.matrix_world.copy()
        o.parent = None
        o.matrix_world = Matrix.Identity(4)
        o.data.transform(mw)
        for m in list(o.modifiers):
            o.modifiers.remove(m)
        for g in list(o.vertex_groups):
            o.vertex_groups.remove(g)
    for o in new:
        if o.type != "MESH":
            bpy.data.objects.remove(o, do_unlink=True)
    rep["source_triangles"] = c.tri_count(scan_objs)
    scan = c.join(scan_objs, name="Scan")
    c.weld([scan], rel=1e-4)
    parts, dropped = loose_cleanup(scan)
    rep["loose_parts"] = parts
    rep["loose_vertices_dropped"] = dropped
    if opts.get("turn_deg"):
        scan.data.transform(Matrix.Rotation(math.radians(opts["turn_deg"]), 4, "Z"))
    co = verts_world(scan, evaluated=False)
    h = float(co[:, 2].max() - co[:, 2].min())
    s = ref_h / h
    scan.data.transform(Matrix.Scale(s, 4))
    co = verts_world(scan, evaluated=False)
    # Centre on the chest, feet on the ground. Fix round: the old 45-65 % height median caught the
    # reference's A-pose hands, so the pick sat 0.1-0.25 m in front of its bones. torso_centre uses
    # the upper chest band (70-80 % of height) and only its central column (|x| < 0.10 m from the
    # band median), which leaves the arms out for both A-pose and arms-down figures; the depth
    # centre is the mid-point of the front and back of that column.
    d = torso_centre(ref_co, ref_h) - torso_centre(co, ref_h)
    scan.data.transform(Matrix.Translation(Vector(d)))
    co = verts_world(scan, evaluated=False)
    rep["align_offset_m"] = [round(float(x), 3) for x in d]
    # front check: toes stick out forward (-Y in Blender = glTF +Z)
    low = co[co[:, 2] < co[:, 2].min() + 0.06]
    rep["toes_y_minus_centre"] = round(float(np.median(low[:, 1]) - np.median(co[:, 1])), 3)
    rep["height_m"] = round(ref_h, 3)
    log(pick, "scaled", round(s, 4), "height", round(ref_h, 3), "toes dy", rep["toes_y_minus_centre"],
        "loose parts", parts, "dropped verts", dropped)

    # decimate a fitting copy (fast BVH) and the LOD0 mesh
    c.decimate(int(PERSON["lod0"]), [scan])
    rep["lod0_triangles_blender"] = c.tri_count([scan])
    bvh = BVHTree.FromObject(scan, bpy.context.evaluated_depsgraph_get())

    # 3. fit the arms
    names = [b.name for b in arm.data.bones]
    groups = {g.index: g.name for g in ref_body.vertex_groups}

    def side_verts(side):
        keys = [f"{side}Arm", f"{side}ForeArm", f"{side}Hand"]
        sel = []
        for v in ref_body.data.vertices:
            best = max(v.groups, key=lambda g: g.weight, default=None)
            if best is not None and any(groups[best.group].endswith(":" + k) or groups[best.group].split(":")[-1].startswith(f"{side}Hand") for k in keys):
                sel.append(v.index)
        return np.array(sel)

    def cost(sel):
        p = verts_world(ref_body)[sel]
        tot = 0.0
        for q in p:
            loc, nrm, _, dist = bvh.find_nearest(Vector(q))
            if loc is None:
                tot += 0.3
                continue
            inside = (Vector(q) - loc).dot(nrm) < 0
            tot += dist * (3.0 if inside else 1.0)
        return tot / len(p)

    fit = {}
    for side, sign in (("Left", 1.0), ("Right", -1.0)):
        sel = side_verts(side)
        if len(sel) == 0:
            rep["problems"].append(f"no {side} arm vertices on the reference")
            continue
        sel = sel[:: max(1, len(sel) // 400)]
        up, fore = bone(arm, f"{side}Arm"), bone(arm, f"{side}ForeArm")
        # which way is "down" for this arm: rotating about world Y; pick the sign that lowers the hand
        hand = bone(arm, f"{side}Hand")
        z0 = (arm.matrix_world @ hand.head).z
        rotate_world(arm, up, (0, 1, 0), 10)
        down = 1.0 if (arm.matrix_world @ hand.head).z < z0 else -1.0
        rotate_world(arm, up, (0, 1, 0), -10)
        params = {"abduct": 0.0, "flex": 0.0, "elbow": 0.0}
        applied = dict(params)

        def apply(pr):
            # reset arm chain then apply in order
            for pb in (up, fore):
                pb.matrix_basis = Matrix.Identity(4)
            bpy.context.view_layer.update()
            rotate_world(arm, up, (0, 1, 0), down * pr["abduct"])
            rotate_world(arm, up, (1, 0, 0), -pr["flex"])
            rotate_world(arm, fore, (1, 0, 0), -pr["elbow"])

        # optional per-model knobs in MODELS: "abduct_min" (deg, default -10; more negative lets the reference
        # arm rise above its A-pose to meet a T-pose source) and "elbow_max" (deg, default 120)
        ranges = {"abduct": range(int(opts.get("abduct_min", -10)), 75, 5), "flex": range(-30, 45, 5),
                  "elbow": range(0, int(opts.get("elbow_max", 120)) + 5, 5)}
        best_c = None
        for _round in range(2):
            for k in ("abduct", "flex", "elbow"):
                for val in ranges[k]:
                    trial = dict(params); trial[k] = float(val)
                    apply(trial)
                    cc = cost(sel)
                    if best_c is None or cc < best_c:
                        best_c, params = cc, trial
        apply(params)
        fit[side] = {**params, "cost_m": round(best_c, 4)}
        log(pick, side, "arm fit", fit[side])
    rep["arm_fit"] = fit

    # 4. weights from the posed reference, then undo the pose
    W, region = region_transfer(scan, ref_body, arm, names, opts)
    cut = cut_contacts(scan, arm, region, fill=opts.get("fill_cuts", True))
    rep["contact_faces_cut"] = cut
    if cut["faces"] or cut["loose_verts"] or cut["fill_faces"]:
        W, region = region_transfer(scan, ref_body, arm, names, opts)
    rep["arm_region_vertices"] = {k: int((region == i).sum()) for i, k in enumerate(("body", "left_arm", "right_arm"))}
    # contacts are cut now, so smoothing may cross the shoulder seams (no hard weight step there)
    W = clean_weights(scan, names, smooth=opts.get("smooth", 3), W=W, region=None)
    M = deform_matrices(arm, names)
    co = verts_world(scan, evaluated=False)
    blend = np.einsum("vb,bij->vij", W, M)
    homo = np.c_[co, np.ones(len(co))]
    rest = np.linalg.solve(blend, homo[:, :, None])[:, :3, 0]
    scan.data.vertices.foreach_set("co", rest.astype(np.float32).ravel())
    scan.data.update()
    # alignment gate: the rest mesh's chest/head/feet sit where the reference's do (the reference is
    # bound to these bones, so this is "mesh centred on Spine2/Head/feet"). Skeleton joints logged too.
    A = arm.matrix_world
    joints = {k: [round(float(x), 3) for x in (A @ bone(arm, k).head)] for k in ("Hips", "Spine2", "Head", "LeftFoot", "RightFoot")}
    bc_ref = band_centres(ref_co, ref_h)
    bc_pick = band_centres(rest, ref_h)
    align = {k: {"dx": round(float(bc_pick[k][0] - bc_ref[k][0]), 3), "d_depth": round(float(bc_pick[k][1] - bc_ref[k][1]), 3)} for k in bc_ref}
    rep["alignment_vs_reference"] = align
    rep["joints_blender"] = joints
    log(pick, "alignment vs reference (m)", align)
    for k, lim in (("chest", 0.03), ("head", 0.05), ("feet", 0.05)):
        if max(abs(align[k]["dx"]), abs(align[k]["d_depth"])) > lim:
            rep["problems"].append(f"{k} band off the reference/skeleton by more than {lim} m: {align[k]}")
    for pb in arm.pose.bones:
        pb.matrix_basis = Matrix.Identity(4)
    bpy.context.view_layer.update()
    scan.parent = arm
    scan.matrix_parent_inverse = arm.matrix_world.inverted()
    mod = scan.modifiers.new("Armature", "ARMATURE")
    mod.object = arm

    # material: base colour only, capped (cast: 512 px, no normal maps)
    for m in scan.data.materials:
        if m and m.use_nodes:
            bsdf = next((n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
            if bsdf:
                for inp in ("Normal", "Metallic", "Roughness"):
                    for l in list(bsdf.inputs[inp].links):
                        m.node_tree.links.remove(l)
                bsdf.inputs["Metallic"].default_value = 0.0
                bsdf.inputs["Roughness"].default_value = 0.85
            for n in list(m.node_tree.nodes):
                if n.type == "TEX_IMAGE" and not any(l.to_node == bsdf and l.to_socket.name == "Base Color" for o in n.outputs for l in o.links):
                    m.node_tree.nodes.remove(n)
            m.name = "Body"

    # drop the reference meshes, LOD1 by decimating a copy
    for o in (ref_body, ref_lod1):
        if o:
            bpy.data.objects.remove(o, do_unlink=True)
    for o in list(bpy.context.scene.objects):
        if o.type == "MESH" and o is not scan:
            bpy.data.objects.remove(o, do_unlink=True)
    for me in list(bpy.data.meshes):  # the reference's mesh data, so ours can take the name "Body"
        if me.users == 0:
            bpy.data.meshes.remove(me)
    # only the UV set the base-colour texture uses (TEXCOORD_0); Meshy files carry 3 more (~320 KB)
    uvs = scan.data.uv_layers
    rep["uv_layers_dropped"] = [u.name for u in list(uvs)[1:]]
    while len(uvs) > 1:
        uvs.remove(uvs[len(uvs) - 1])
    uvs.active = uvs[0]; uvs[0].active_render = True
    scan.name = "Body"; scan.data.name = "Body"
    lod1 = scan.copy(); lod1.data = scan.data.copy(); lod1.name = "Body_LOD1"; lod1.data.name = "Body_LOD1"
    bpy.context.scene.collection.objects.link(lod1)
    dec = lod1.modifiers.new("dec", "DECIMATE")
    dec.ratio = min(1.0, int(PERSON["lod1"]) / max(1, c.tri_count([scan])))
    with bpy.context.temp_override(object=lod1, active_object=lod1):
        bpy.ops.object.modifier_move_to_index(modifier=dec.name, index=0)
        bpy.ops.object.modifier_apply(modifier=dec.name)
    clean_weights(lod1, names, smooth=0)
    for o in (scan, lod1):
        for a in list(o.data.color_attributes):
            o.data.color_attributes.remove(a)
    rep["triangles"] = {"Body": c.tri_count([scan]), "Body_LOD1": c.tri_count([lod1])}

    # 6. measure every clip
    rep["clips"] = measure(arm, scan, names)
    # textures
    tex = c.cap_textures(work / "tex" / pick, base_px=int(PERSON.get("texture_px", 512)), data_px=512)
    rep["textures"] = tex
    # export
    out = work / f"{opts['name']}.glb"
    bpy.ops.object.select_all(action="DESELECT")
    for o in (arm, scan, lod1):
        o.select_set(True)
    bpy.context.view_layer.objects.active = arm
    if arm.animation_data:
        for tr in arm.animation_data.nla_tracks:
            tr.mute = False
        arm.animation_data.action = None
    bpy.ops.export_scene.gltf(filepath=str(out), export_format="GLB", use_selection=True, export_yup=True,
                              export_apply=False, export_skins=True, export_morph=False, export_animations=True,
                              export_animation_mode="NLA_TRACKS", export_force_sampling=True,
                              export_optimize_animation_size=True, export_vertex_color="NONE",
                              export_image_format="AUTO", export_tangents=False, export_extras=False,
                              export_anim_slide_to_zero=True,
                              export_cameras=False, export_lights=False)
    c.run_plain("repack", str(out))
    info = c.glb_info(out)
    rep["glb"] = info
    rep["size_m"] = c.size_m() if False else None
    (work / f"{opts['name']}_report.json").write_text(json.dumps(rep, indent=1), encoding="utf-8")
    log(pick, "DONE", json.dumps({k: rep[k] for k in ("triangles", "arm_fit")}), info.get("bytes"))
    return rep


def edge_list(obj):
    e = np.empty(len(obj.data.edges) * 2, dtype=np.int64)
    obj.data.edges.foreach_get("vertices", e)
    return e.reshape(-1, 2)


def measure(arm, scan, names):
    """Per clip: edge stretch of the skinned mesh against rest, sampled over the clip."""
    edges = edge_list(scan)
    rest = verts_world(scan, evaluated=False)
    rest = rest @ np.array(scan.matrix_world)[:3, :3].T * 0 + rest  # world == local here (identity)
    L0 = np.linalg.norm(rest[edges[:, 0]] - rest[edges[:, 1]], axis=1)
    L0[L0 < 1e-6] = 1e-6
    W = weights_matrix(scan, names)
    groups = np.array(names)
    dom = groups[W.argmax(1)]
    leg_l = np.array([n.split(":")[-1].startswith(("LeftUpLeg", "LeftLeg", "LeftFoot", "LeftToe")) for n in dom])
    leg_r = np.array([n.split(":")[-1].startswith(("RightUpLeg", "RightLeg", "RightFoot", "RightToe")) for n in dom])
    out = {}
    ad = arm.animation_data
    tracks = {t.name: t for t in ad.nla_tracks} if ad else {}
    for clip in CLIPS:
        act = bpy.data.actions.get(clip)
        if act is None:
            out[clip] = {"missing": True}
            continue
        for t in tracks.values():
            t.mute = True
        ad.action = act
        f0, f1 = act.frame_range
        frames = np.linspace(f0, f1, 12)
        worst = []
        pen = 0
        for f in frames:
            bpy.context.scene.frame_set(int(round(f)))
            p = verts_world(scan)
            L = np.linalg.norm(p[edges[:, 0]] - p[edges[:, 1]], axis=1)
            r = L / L0
            worst.append((float(np.percentile(r, 99.5)), float(r.max()), int((r > 1.6).sum())))
            # leg crossing: left-leg vertices that are right of right-leg centre (x) at same height
            if leg_l.any() and leg_r.any():
                cl = p[leg_l][:, 0].mean(); cr = p[leg_r][:, 0].mean()
                pen = max(pen, int(((p[leg_l][:, 0] - cr) * np.sign(cl - cr) < 0).sum()))
        ad.action = None
        out[clip] = {"stretch_p99_5": round(max(w[0] for w in worst), 3), "stretch_max": round(max(w[1] for w in worst), 3),
                     "edges_over_1_6x": max(w[2] for w in worst), "edges": int(len(edges)),
                     "frames": [int(f0), int(f1)], "leg_cross_verts": pen}
        log("clip", clip, out[clip])
    for t in tracks.values():
        t.mute = False
    return out


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    work = Path(args[0] if args else "D:/tmp-build/people/build")
    work.mkdir(parents=True, exist_ok=True)
    picks = [a for a in args[1:] if not a.startswith("--")] or list(MODELS)
    if "--lock-arms" in args:  # variant: arms locked to the body (no arm swing), name suffix _lockedarms
        for m in MODELS.values():
            m["lock_arms"] = True
            m["name"] += "_lockedarms"
    for p in picks:
        if not (c.pick_dir(p) / "scene.gltf").exists() and not list(c.pick_dir(p).glob("*.gl*")):
            log(p, "SKIP: no source in", c.pick_dir(p))
            (work / f"{MODELS[p]['name']}_report.json").write_text(json.dumps({"id": p, "error": "source not downloaded"}), encoding="utf-8")
            continue
        try:
            build(p, MODELS[p], work)
        except Exception as e:  # keep going with the next model
            import traceback
            traceback.print_exc()
            (work / f"{MODELS[p]['name']}_report.json").write_text(json.dumps({"id": p, "error": repr(e)}), encoding="utf-8")


main()
