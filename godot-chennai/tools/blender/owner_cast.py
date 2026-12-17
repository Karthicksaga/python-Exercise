"""
The owner's own characters (the GLBs in `NewCharacter/`, Dec 2026) made into cast people, in Blender:
the same file as every other person of `assets/people/` (docs/characters.md), so everything the game
does with the cast (the five clips, the motion-capture gaits and actions retargeted at run time, fights,
carjacks, seats, guns, swimming, falls) works on them unchanged.

These are not MakeHuman builds, so `characters.py` does not make them; this script does, from the
source files, every time the same way:

1. Import the source, keep the visible parts (eyes' corneas, teeth, tongues, eyelashes and the like
   dropped), bake every transform, turn it to face glTF +Z (Blender -Y), scale it to its height in
   metres and stand its soles on the origin.
2. Decimate to the cast's budget (LOD0 under 10,000 triangles) and bake its textures into the cast's
   two materials: `Skin` and `Outfit` (512 px each, Outfit cut-out and double-sided).
3. Rig it on the cast's skeleton: a copy of a cast person's 52-bone MPFB `mixamo` armature (same names,
   order and parents), its joints moved to this body's joints (from the source's own rig where it has
   one, else found on the mesh), skinned with the source's own weights renamed to our bones (or
   Blender's automatic weights for an unrigged source), long cloth (saree, kurta, coat) skinned as one
   tube (`skirt_weights`, as `tools/characters/cloth_weights.py` does for the MakeHuman cast).
4. Pose it into the cast's rest pose (every bone turned to the donor's rest rotation, the A-pose) and
   make that the rest, so the rest rotations are the cast's own; soles on the ground again.
5. LOD1 (under 3,500), the five clips baked by `cast_animation.py` exactly as for the cast (sole
   planting, seat height and the walk and run's ground speeds measured the same way), export.
6. Its entry in `assets/people/people.json` (others kept).

    blender -b --factory-startup --python tools/blender/owner_cast.py -- <src dir> <assets/people> \
        --raw <dir> [--only id,id] [--preview <dir>] [--donors <dir>]

`tools/build_owner_cast.sh` runs this, the optimiser and the Godot import. Needs the CC0 clips (UAL_GLB,
as for characters.py).
"""
import json
import math
import os
import re
import sys
import tempfile

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.kdtree import KDTree

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import cast_animation  # noqa: E402

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
SRC = os.path.abspath(argv[0]) if argv else os.path.join(HERE, "..", "..", "..", "NewCharacter")
OUT = os.path.abspath(argv[1]) if len(argv) > 1 else os.path.join(HERE, "..", "..", "assets", "people")
RAW = os.path.abspath(argv[argv.index("--raw") + 1]) if "--raw" in argv else os.path.join(tempfile.gettempdir(), "owner-cast-raw")
ONLY = set(argv[argv.index("--only") + 1].split(",")) if "--only" in argv else None
PREVIEW = os.path.abspath(argv[argv.index("--preview") + 1]) if "--preview" in argv else None
DONORS = os.path.abspath(argv[argv.index("--donors") + 1]) if "--donors" in argv else OUT
LOCOMOTION = os.environ.get("UAL_GLB", "/opt/tools/ual/AnimationLibrary_Godot_Standard.glb")

P = "mixamorig:"
LOD0_TARGET = 9700
LOD1_TARGET = 3400
TEXTURE = 512
BOARD = "NewCharacter (the owner's own characters, Dec 2026)"
# The cast person whose skeleton (names, order, parents, rest rotations) each new person gets.
DONOR = {"male": "police_constable.glb", "female": "nurse.glb"}

# Parts never drawn (inside the head, or cards too fine for the budget).
DROP_ALWAYS = ("tongue", "teeth", "cornea", "occlusion", "tearline", "eyelash")

# ----------------------------------------------------------------------------------------------
# The people. `turn`: degrees about the up axis that make the source face -Y (glTF +Z). `rig`: the
# source's skeleton naming ("mixamo", "cc") or None (unrigged: joints found on the mesh). `skin`:
# material names (substrings) that are skin; None: told apart by colour (one texture for all).
# `skirt`: long cloth skinned as one tube: the materials it is in and its kind.
# ----------------------------------------------------------------------------------------------
OWNER_CAST = [
    {
        "id": "police-officer", "src": "indian_police_officer.glb", "file": "police_officer.glb",
        "sex": "male", "age": "middle", "years": 44, "height": 1.79, "turn": 0, "rig": None, "skin": None,
        "bake_from_source": True, "remesh": 0.005,
        "roles": ["police"], "clothing": ["uniform"],
        "outfit": "khaki police uniform with half sleeves, dark belt with a holster, peaked cap, dark boots, moustache",
        "label": "Police Officer", "note": "the owner's model (the source's badges and name plate are kept as modelled)",
    },
    {
        "id": "brawler", "src": "brawler_-_game-ready_character.glb", "file": "brawler.glb",
        "sex": "male", "age": "young", "years": 30, "height": 1.80, "turn": 0, "rig": None,
        "skin": ("brawler", "low-poly"), "hide_under": True,
        "roles": ["pedestrian", "worker"], "clothing": ["casual"],
        "outfit": "white ribbed vest, blue jeans, tattooed arms, short hair",
        "label": "Brawler", "note": "the owner's model",
    },
    {
        "id": "kurta-man", "src": "indian_man_in_kurta.glb", "file": "kurta_man.glb", "keep_uv": True,
        "sex": "male", "age": "middle", "years": 40, "height": 1.74, "turn": 0, "rig": "mixamo",
        "skin": ("AvatarBody", "AvatarHead", "Eyeball"),
        "roles": ["pedestrian", "passenger", "traditional"], "clothing": ["kurta", "traditional"],
        "outfit": "dark brown knee-length kurta and matching pyjama trousers, sandals, short beard",
        "label": "Man in Kurta", "note": "the owner's model",
        "skirt": {"materials": ("outfit",), "kind": "kurta"},
    },
    {
        "id": "saree-woman", "src": "indian_woman_in_saree.glb", "file": "saree_woman.glb", "keep_uv": True,
        "sex": "female", "age": "young", "years": 32, "height": 1.60, "turn": 0, "rig": "mixamo",
        "skin": ("AvatarBody", "AvatarHead", "Eyeball", "Skin"), "feet_from": "homemaker.glb",
        "roles": ["pedestrian", "passenger", "homemaker", "traditional"], "clothing": ["saree", "traditional"],
        "outfit": "dark teal printed saree with a rust border, dark blouse, long dark hair",
        "label": "Woman in Saree", "note": "the owner's model",
        "skirt": {"materials": ("outfit",), "kind": "saree"},
    },
    {
        "id": "coat-woman", "src": "lady_in_coat.glb", "file": "coat_woman.glb", "keep_uv": True,
        "sex": "female", "age": "young", "years": 29, "height": 1.74, "turn": -90, "rig": "cc",
        "skin": ("Std_Skin", "Std_Nails", "Std_Eye_"),
        "roles": ["pedestrian", "passenger", "office"], "clothing": ["office", "casual"],
        "outfit": "long camel coat over a white shirt, grey jeans, black heeled shoes, dark hair",
        "label": "Lady in Coat", "note": "the owner's model", "keep_feet": True,
        "skirt": {"materials": ("Long_slim_coat",), "kind": "coat"},
    },
    {
        "id": "striped-tee-man", "src": "alex_texel_a-pose.glb", "file": "striped_tee_man.glb",
        "sex": "male", "age": "young", "years": 26, "height": 1.76, "turn": 0, "rig": "mixamo", "skin": None,
        "roles": ["pedestrian", "passenger"], "clothing": ["casual"],
        "outfit": "brown-and-cream striped T-shirt, black trousers, dark shoes, short hair",
        "label": "Man in Striped T-shirt", "note": "the owner's model",
    },
]

# Our bone names (without the prefix) in the donor's order, filled from the donor.
BONES = []
FINGERS = ("Thumb", "Index", "Middle", "Ring", "Pinky")
SIDES = (("Left", "L", 1.0), ("Right", "R", -1.0))


# ----------------------------------------------------------------------------------------------
# Scene helpers
# ----------------------------------------------------------------------------------------------
def clear():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for a in list(bpy.data.actions):
        bpy.data.actions.remove(a)


def import_glb(path):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    new = [o for o in bpy.data.objects if o not in before]
    for o in new:
        if o.animation_data:
            o.animation_data_clear()
    return new


def select_only(objs, active=None):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = active or (objs[0] if objs else None)


def triangles(obj):
    return sum(len(p.vertices) - 2 for p in obj.data.polygons)


def world_verts(obj):
    m = np.array(obj.matrix_world)
    co = np.empty(len(obj.data.vertices) * 3, np.float32)
    obj.data.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3)
    return co @ m[:3, :3].T + m[:3, 3]


# ----------------------------------------------------------------------------------------------
# 1. Source: one mesh in world space (rest pose), the source joints, the donor skeleton
# ----------------------------------------------------------------------------------------------
def load_donor(sex):
    """The donor armature (rest only) and its body's vertices (for proportions)."""
    objs = import_glb(os.path.join(DONORS, DONOR[sex]))
    arm = next(o for o in objs if o.type == "ARMATURE")
    body = next(o for o in objs if o.type == "MESH" and o.name.startswith("Body") and "LOD" not in o.name)
    verts = world_verts(body)
    for o in objs:
        if o is not arm:
            bpy.data.objects.remove(o, do_unlink=True)
    for a in list(bpy.data.actions):
        bpy.data.actions.remove(a)
    arm.name = "Donor"
    arm.data.pose_position = "REST"
    BONES.clear()
    BONES.extend(b.name.replace(P, "") for b in arm.data.bones)
    return arm, verts


def load_source(spec):
    objs = import_glb(os.path.join(SRC, spec["src"]))
    arm = next((o for o in objs if o.type == "ARMATURE"), None)
    if arm:
        arm.data.pose_position = "REST"
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    parts = []
    for o in objs:
        if o.type != "MESH" or not o.data.polygons or o.name.startswith("Icosphere"):
            continue
        mats = " ".join(m.name.lower() for m in o.data.materials if m)
        if any(d in mats for d in DROP_ALWAYS):
            continue
        ev = o.evaluated_get(dg)
        me = bpy.data.meshes.new_from_object(ev, preserve_all_data_layers=True, depsgraph=dg)
        me.transform(o.matrix_world)
        part = bpy.data.objects.new("part", me)
        bpy.context.scene.collection.objects.link(part)
        # One UV map per part, all of the same name, so the joined mesh has one UV map.
        for u in [u.name for u in me.uv_layers][1:]:
            me.uv_layers.remove(me.uv_layers[u])
        if me.uv_layers:
            me.uv_layers[0].name = "UVMap"
        if len(part.vertex_groups) == 0:
            for g in o.vertex_groups:
                part.vertex_groups.new(name=g.name)
        parts.append(part)
    joints, parents = {}, {}
    if arm:
        for b in arm.data.bones:
            parents[b.name] = b.parent.name if b.parent else None
        # Blender's importer leaves the unweighted main bones of a CC rig at the origin: those come from the
        # file's scene graph, when it agrees with the importer on the bones both place.
        graph = bind_joints(os.path.join(SRC, spec["src"]))
        heads = {b.name: arm.matrix_world @ b.head_local for b in arm.data.bones}
        both = [k for k, p in heads.items() if k in graph and p.length > 1e-4]
        agree = both and max((heads[k] - graph[k]).length for k in both) < 0.01 * max(p.length for p in heads.values())
        for k, p in heads.items():
            joints[k] = graph[k] if p.length <= 1e-4 and agree and k in graph else p
        print(f"{spec['id']}: scene graph {'agrees' if agree else 'differs'} with the imported rig on {len(both)} bones")
    for o in objs:
        bpy.data.objects.remove(o, do_unlink=True)
    for a in list(bpy.data.actions):
        bpy.data.actions.remove(a)
    select_only(parts)
    bpy.ops.object.join()
    src = bpy.context.view_layer.objects.active
    src.name = "Source"
    return src, joints, parents


def bind_joints(path):
    """{node name: position in Blender axes} of every joint of the file's first skin, from the scene graph's
    own transforms (the bind pose of these files). Blender's importer, and the files' inverse bind matrices,
    leave the unweighted main bones of a CC rig (hip, thighs, upper arms) at the origin."""
    import struct
    data = open(path, "rb").read()
    n = struct.unpack("<I", data[12:16])[0]
    gltf = json.loads(data[20:20 + n])
    nodes = gltf["nodes"]

    def local(nd):
        if "matrix" in nd:
            return np.array(nd["matrix"], np.float64).reshape(4, 4).T
        t = nd.get("translation", (0, 0, 0))
        x, y, z, w = nd.get("rotation", (0, 0, 0, 1))
        sc = nd.get("scale", (1, 1, 1))
        r = np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                      [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                      [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])
        m = np.eye(4)
        m[:3, :3] = r * np.array(sc)
        m[:3, 3] = t
        return m

    world = {}

    def walk(i, parent):
        world[i] = parent @ local(nodes[i])
        for c in nodes[i].get("children", []):
            walk(c, world[i])

    for root in gltf["scenes"][gltf.get("scene", 0)]["nodes"]:
        walk(root, np.eye(4))
    out = {}
    for node in gltf["skins"][0]["joints"]:
        t = world[node][:3, 3]
        out[nodes[node].get("name", "")] = Vector((t[0], -t[2], t[1]))
    return out


def normalise(spec, src, joints):
    """Turn to face -Y, scale to the height, soles on the origin (the feet's middle at x = y = 0)."""
    v = world_verts(src)
    turn = Matrix.Rotation(math.radians(spec["turn"]), 4, "Z")
    vt = v @ np.array(turn)[:3, :3].T
    low, high = vt[:, 2].min(), vt[:, 2].max()
    s = spec["height"] / (high - low)
    feet = vt[vt[:, 2] < low + 0.08 * (high - low)]
    centre = Vector((float((feet[:, 0].min() + feet[:, 0].max()) / 2), float((feet[:, 1].min() + feet[:, 1].max()) / 2), float(low)))
    g = Matrix.Diagonal((s, s, s, 1)) @ Matrix.Translation(-centre) @ turn
    src.data.transform(g)
    src.matrix_world = Matrix.Identity(4)
    return {k: g @ p for k, p in joints.items()}


def add_feet(spec, src, j):
    """A source with no feet under a long garment gets a cast person's feet (with their sandals, skin and
    weights) set under its ankles, joined to the decimated source before it is baked."""
    objs = import_glb(os.path.join(DONORS, spec["feet_from"]))
    arm = next(o for o in objs if o.type == "ARMATURE")
    body = next(o for o in objs if o.type == "MESH" and o.name == "Body")
    ankle = {side: arm.matrix_world @ arm.data.bones[P + side + "Foot"].head_local for side, _, _ in SIDES}
    feet = body.copy()
    feet.data = body.data.copy()
    bpy.context.scene.collection.objects.link(feet)
    feet.parent = None
    feet.matrix_world = body.matrix_world.copy()
    for m in list(feet.modifiers):
        feet.modifiers.remove(m)
    names = {g.index: g.name for g in feet.vertex_groups}
    keep = set()
    for vv in feet.data.vertices:
        g = max(vv.groups, key=lambda g: g.weight, default=None)
        nm = names.get(g.group, "") if g else ""
        if (nm.endswith("Foot") or nm.endswith("ToeBase")) and vv.co.z < ankle["Left"].z + 0.03:
            keep.add(vv.index)
    bm = bmesh.new()
    bm.from_mesh(feet.data)
    bm.faces.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if not all(v.index in keep for v in f.verts)], context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    # Each foot moved from the donor's ankle to this body's, and the toe joints with it: the feet's weights
    # are the donor's about its own toe joints (the source's toes, under a hem with no feet, pivoted the sole
    # somewhere else and the feet slid in the run).
    shift = {side: j[side + "Foot"] - ankle[side] for side, _, _ in SIDES}
    for v in bm.verts:
        side = "Left" if v.co.x > 0 else "Right"
        v.co += shift[side]
    for side, _, _ in SIDES:
        for nm in ("ToeBase", "Toe_End"):
            bone = arm.data.bones.get(P + side + nm)
            if bone is not None:
                j[side + nm] = arm.matrix_world @ bone.head_local + shift[side]
    bm.to_mesh(feet.data)
    bm.free()
    feet.data.transform(feet.matrix_world)
    feet.matrix_world = Matrix.Identity(4)
    for u in [u.name for u in feet.data.uv_layers][1:]:
        feet.data.uv_layers.remove(feet.data.uv_layers[u])
    feet.data.uv_layers[0].name = "UVMap"
    for o in objs:
        bpy.data.objects.remove(o, do_unlink=True)
    for a in list(bpy.data.actions):
        bpy.data.actions.remove(a)
    select_only([src, feet], src)
    bpy.ops.object.join()
    print(f"{spec['id']}: feet from {spec['feet_from']} ({len(keep)} points)")
    return src


def merge_close(obj, dist=0.0004):
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=dist)
    bmesh.ops.dissolve_degenerate(bm, dist=1e-7, edges=bm.edges)
    bm.to_mesh(obj.data)
    bm.free()


def decimate_to(obj, target):
    for _ in range(4):
        n = triangles(obj)
        if n <= target:
            return
        mod = obj.modifiers.new("decimate", "DECIMATE")
        mod.ratio = max(0.005, target / n * (0.985 if _ else 1.0))
        mod.use_collapse_triangulate = True
        with bpy.context.temp_override(object=obj, active_object=obj):
            bpy.ops.object.modifier_move_to_index(modifier=mod.name, index=0)
            bpy.ops.object.modifier_apply(modifier=mod.name)


# ----------------------------------------------------------------------------------------------
# 2. Joints: the source's own rig, or found on the mesh
# ----------------------------------------------------------------------------------------------
def donor_joints(donor):
    """Every joint of the donor, plus the end joints its bones' directions use (tails)."""
    j = {b.name.replace(P, ""): b.head_local.copy() for b in donor.data.bones}
    for b in donor.data.bones:
        nm = b.name.replace(P, "")
        child = cast_animation.DIRECTION_CHILD.get(nm)
        if child and child not in j:
            j[child] = b.tail_local.copy()
    return j


def mixamo_map(name):
    base = re.sub(r"_\d+$", "", name)
    base = base.replace("mixamorig:", "").replace("mixamorig_", "")
    return base


CC_JOINTS = {"Hip": "Hips", "Waist": "Spine", "Spine01": "Spine1", "Spine02": "Spine2", "NeckTwist01": "Neck", "Head": "Head"}
CC_SIDE = {"Clavicle": "Shoulder", "Upperarm": "Arm", "Forearm": "ForeArm", "Hand": "Hand", "Thigh": "UpLeg",
           "Calf": "Leg", "Foot": "Foot", "ToeBase": "ToeBase"}
CC_FINGER = {"Thumb": "Thumb", "Index": "Index", "Mid": "Middle", "Ring": "Ring", "Pinky": "Pinky"}


def cc_map(name):
    """CC (Character Creator) bone name -> our joint name, or None."""
    base = re.sub(r"_\d+$", "", name).replace("CC_Base_", "")
    if base in CC_JOINTS:
        return CC_JOINTS[base]
    m = re.match(r"([LR])_(.+)$", base)
    if not m:
        return None
    side = "Left" if m.group(1) == "L" else "Right"
    part = m.group(2)
    if part in CC_SIDE:
        return side + CC_SIDE[part]
    f = re.match(r"(Thumb|Index|Mid|Ring|Pinky)(\d)$", part)
    if f:
        return f"{side}Hand{CC_FINGER[f.group(1)]}{f.group(2)}"
    return None


def source_joint_names(spec, joints):
    """{our joint name: position} from the source's own rig."""
    out = {}
    mapper = cc_map if spec["rig"] == "cc" else mixamo_map
    for name, p in joints.items():
        ours = mapper(name)
        # End joints of these sources sit at the origin: made from the mesh and the donor instead.
        if ours and ours.endswith("_End"):
            continue
        if ours and ours not in out:
            out[ours] = p.copy()
    return out


def weight_target(spec, name, parents):
    """The bone of ours a source bone's weights go to: its own, else its nearest mapped ancestor's."""
    mapper = cc_map if spec["rig"] == "cc" else mixamo_map
    n = name
    while n:
        ours = mapper(n)
        if ours:
            ours = re.sub(r"(Hand(?:Thumb|Index|Middle|Ring|Pinky))4$", r"\g<1>3", ours)
            ours = {"HeadTop_End": "Head", "LeftToe_End": "LeftToeBase", "RightToe_End": "RightToeBase",
                    "Neck1": "Neck", "Neck2": "Neck", "LeftEye": "Head", "RightEye": "Head"}.get(ours, ours)
            ours = re.sub(r"(Left|Right)ForeArm\d$", r"\1ForeArm", ours)
            if ours in BONES:
                return ours
        n = parents.get(n)
    return "Hips"


def slab(v, axis, value, half, mask=None):
    sel = np.abs(v[:, axis] - value) < half
    if mask is not None:
        sel &= mask
    return v[sel]


def mid(a):
    return float((a.min() + a.max()) / 2) if len(a) else 0.0


def similarity(a0, a1, b0, b1):
    """The rotation-and-scale map taking segment a0->a1 onto b0->b1 (as a function)."""
    da, db = a1 - a0, b1 - b0
    rot = da.rotation_difference(db).to_matrix()
    s = db.length / max(da.length, 1e-6)
    return lambda p: b0 + (rot @ (p - a0)) * s


def estimate_joints(v, dj, dv, height):
    """Joints of an unrigged body standing in an A-pose (v: vertices, soles at 0, facing -Y), from the
    donor's joints `dj` and vertices `dv`, refined on cross-sections of the mesh."""
    dh = float(dv[:, 2].max())
    s = height / dh
    j = {k: p * s for k, p in dj.items()}
    # Trunk, neck and head on the middle line: the middle of each cross-section's depth.
    for nm in ("Hips", "Spine", "Spine1", "Spine2", "Neck", "Head"):
        sl = slab(v, 2, j[nm].z, 0.015, np.abs(v[:, 0]) < 0.11 * s)
        j[nm] = Vector((0.0, mid(sl[:, 1]) if len(sl) else j[nm].y, j[nm].z))
    j["HeadTop_End"] = Vector((0.0, j["Head"].y, float(v[:, 2].max())))
    # Widths, measured the same way on both bodies (the arms kept out by |x|).
    def width(verts, z, limit):
        sl = slab(verts, 2, z, 0.015, np.abs(verts[:, 0]) < limit)
        return float(np.abs(sl[:, 0]).max()) if len(sl) else 0.0
    hip_r = width(v, dj["LeftUpLeg"].z * s, 0.26 * s) / max(1e-6, width(dv, dj["LeftUpLeg"].z, 0.26) * s)
    sh_r = width(v, dj["LeftArm"].z * s, 0.30 * s) / max(1e-6, width(dv, dj["LeftArm"].z, 0.30) * s)
    for side, _, sign in SIDES:
        leg = v[(v[:, 0] * sign > 0.01) & (np.abs(v[:, 0]) < 0.3 * s)]
        up = j[side + "UpLeg"]
        j[side + "UpLeg"] = Vector((up.x * hip_r, mid(slab(v, 2, up.z, 0.015, np.abs(v[:, 0]) < 0.2 * s)[:, 1]), up.z))
        for nm in ("Leg", "Foot"):
            sl = slab(leg, 2, j[side + nm].z, 0.012)
            if len(sl):
                j[side + nm] = Vector((mid(sl[:, 0]), mid(sl[:, 1]), j[side + nm].z))
        foot = leg[leg[:, 2] < 0.06 * s]
        dfoot = dv[(dv[:, 0] * sign > 0.01) & (dv[:, 2] < 0.06)]
        if len(foot) and len(dfoot):
            d_front, d_heel = float(dfoot[:, 1].min()), float(dfoot[:, 1].max())
            t = (dj[side + "ToeBase"].y - d_heel) / (d_front - d_heel)
            front, heel = float(foot[:, 1].min()), float(foot[:, 1].max())
            ty = heel + t * (front - heel)
            sl = slab(foot, 1, ty, 0.01)
            tx = mid(sl[:, 0]) if len(sl) else j[side + "Foot"].x
            j[side + "ToeBase"] = Vector((tx, ty, j[side + "ToeBase"].z))
            j[side + "Toe_End"] = Vector((tx, front, j[side + "ToeBase"].z))
        # Arms: shoulder from the donor scaled to this body's shoulder width, the chain mapped
        # from the donor's shoulder-to-fingertip line onto this one, then elbow and wrist centred.
        for nm in ("Shoulder", "Arm"):
            p = j[side + nm]
            j[side + nm] = Vector((p.x * sh_r, p.y, p.z))
        tip = Vector(v[np.argmax(v[:, 0] * sign)].tolist())
        dtip = Vector(dv[np.argmax(dv[:, 0] * sign)].tolist())
        f = similarity(dj[side + "Arm"], dtip, j[side + "Arm"], tip)
        chain = [k for k in dj if k.startswith(side) and ("Hand" in k or "ForeArm" in k)]
        for k in chain:
            j[k] = f(dj[k])
        arm_v = v[v[:, 0] * sign > 0.12 * s]
        for nm in ("ForeArm", "Hand"):
            p = j[side + nm]
            axis = (tip - j[side + "Arm"]).normalized()
            d = (arm_v - np.array(p)) @ np.array(axis)
            near = arm_v[(np.abs(d) < 0.012) & (np.linalg.norm(arm_v - np.array(p), axis=1) < 0.09 * s)]
            if len(near) > 8:
                j[side + nm] = Vector(near.mean(0).tolist())
        # The hand and fingers again from the centred wrist.
        g = similarity(dj[side + "Hand"], dtip, j[side + "Hand"], tip)
        for k in chain:
            if k != side + "ForeArm" and k != side + "Hand":
                j[k] = g(dj[k])
    return j


def complete_joints(j, dj):
    """Joints the source rig lacks (finger ends, toe ends, the head's top, whole fingers): from the donor,
    carried by the nearest joint chain the source has."""
    for side, _, _ in SIDES:
        hand = side + "Hand"
        ref = next((side + f"Hand{f}1" for f in ("Middle", "Index", "Ring") if side + f"Hand{f}1" in j), None)
        if ref is None:
            g = lambda p, h=hand: j[h] + (p - dj[h])  # noqa: E731
        else:
            g = similarity(dj[hand], dj[ref], j[hand], j[ref])
        for f in FINGERS:
            for k in (1, 2, 3, 4):
                nm = f"{side}Hand{f}{k}"
                if nm in j:
                    continue
                prev = f"{side}Hand{f}{k - 1}"
                if k == 4 and prev in j and f"{side}Hand{f}{k - 2}" in j:
                    j[nm] = j[prev] + (j[prev] - j[f"{side}Hand{f}{k - 2}"]) * 0.8
                elif nm in dj:
                    j[nm] = g(dj[nm])
        if side + "Toe_End" not in j and side + "ToeBase" in j:
            j[side + "Toe_End"] = j[side + "ToeBase"] + (dj[side + "Toe_End"] - dj[side + "ToeBase"]) * \
                ((j[side + "ToeBase"] - j[side + "Foot"]).length / max(1e-6, (dj[side + "ToeBase"] - dj[side + "Foot"]).length))
    if "HeadTop_End" not in j:
        j["HeadTop_End"] = j["Head"] + (dj["HeadTop_End"] - dj["Head"])
    return j


def head_top(j, v):
    """The head's end joint straight above the head joint, at the top of the mesh over it."""
    h = j["Head"]
    near = v[np.linalg.norm(v[:, :2] - np.array(h[:2]), axis=1) < 0.12]
    top = float(near[:, 2].max()) if len(near) else h.z + 0.2
    j["HeadTop_End"] = Vector((h.x, h.y, top))
    return j


# ----------------------------------------------------------------------------------------------
# 3. Materials: Skin and Outfit atlases baked from the source's own materials
# ----------------------------------------------------------------------------------------------
def base_image(mat):
    if not mat or not mat.use_nodes:
        return None
    bsdf = next((n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
    if not bsdf or not bsdf.inputs["Base Color"].links:
        return None
    n = bsdf.inputs["Base Color"].links[0].from_node
    for _ in range(4):
        if n.type == "TEX_IMAGE":
            return n.image
        ins = [i for i in n.inputs if i.links]
        if not ins:
            return None
        n = ins[0].links[0].from_node
    return None


def segment_distance(p, a, b):
    ab = b - a
    t = max(0.0, min(1.0, (p - a).dot(ab) / max(ab.length_squared, 1e-9)))
    return (a + ab * t - p).length


def smooth_classes(obj, flags, rounds=3):
    """Majority of each face and its edge neighbours, a few rounds: no lone skin faces in the cloth."""
    me = obj.data
    edge_faces = {}
    for p in me.polygons:
        for k in p.edge_keys:
            edge_faces.setdefault(k, []).append(p.index)
    nbrs = [[q for k in p.edge_keys for q in edge_faces[k] if q != p.index] for p in me.polygons]
    for _ in range(rounds):
        flags = [(sum(flags[q] for q in nbrs[i]) + flags[i]) * 2 > len(nbrs[i]) + 1 for i in range(len(flags))]
    return flags


def classify_faces(spec, obj, j, high=None):
    """Per face: True for skin. By material where the source has skin materials of its own, else by
    the texture's colour on the parts of the body that are bare (head, neck, forearms, hands)."""
    me = obj.data
    if spec["skin"]:
        skin_slots = {i for i, m in enumerate(me.materials) if m and any(s.lower() in m.name.lower() for s in spec["skin"])}
        return [p.material_index in skin_slots for p in me.polygons]
    # By colour: the base texture, made small, read at each face's UV centre.
    pixels = {}
    for i, m in enumerate(me.materials):
        img = base_image(m)
        if img is None:
            continue
        small = img.copy()
        small.scale(512, 512)
        a = np.array(small.pixels[:], np.float32).reshape(512, 512, 4)
        pixels[i] = a
        bpy.data.images.remove(small)
    look = obj if high is None else high
    uv = look.data.uv_layers[0].data
    tree = None
    if high is not None:
        from mathutils.bvhtree import BVHTree
        tree = BVHTree.FromObject(high, bpy.context.evaluated_depsgraph_get())
    bare = []
    for side, _, _ in SIDES:
        bare += [(j[side + "ForeArm"], j[side + "Hand"]), (j[side + "Hand"], j[side + f"HandMiddle3"])]
    bare += [(j["Neck"], j["Head"]), (j["Head"], j["HeadTop_End"])]
    trunk = [(j["Hips"], j["Spine2"]), (j["Spine2"], j["Neck"])]
    for side, _, _ in SIDES:
        trunk += [(j[side + "Arm"], j[side + "ForeArm"]), (j[side + "UpLeg"], j[side + "Foot"]), (j["Spine2"], j[side + "Arm"])]
    out = []
    for p in me.polygons:
        src_poly = p
        if tree is not None:
            _, _, k, _ = tree.find_nearest(p.center)
            src_poly = look.data.polygons[k] if k is not None else None
        a = pixels.get(p.material_index if tree is None else (src_poly.material_index if src_poly else -1))
        if a is None:
            out.append(False)
            continue
        c = p.center
        d_bare = min(segment_distance(c, x, y) for x, y in bare)
        d_trunk = min(segment_distance(c, x, y) for x, y in trunk)
        if d_bare >= d_trunk:
            out.append(False)
            continue
        u = sum(uv[li].uv.x for li in src_poly.loop_indices) / src_poly.loop_total
        w = sum(uv[li].uv.y for li in src_poly.loop_indices) / src_poly.loop_total
        px = a[int((w % 1.0) * 511), int((u % 1.0) * 511), :3]
        mx, mn = float(px.max()), float(px.min())
        sat = (mx - mn) / mx if mx > 1e-4 else 0.0
        hue = 0.0
        if mx - mn > 1e-4:
            r, g, b = px
            if mx == r:
                hue = ((g - b) / (mx - mn)) / 6.0 % 1.0
            elif mx == g:
                hue = ((b - r) / (mx - mn) + 2) / 6.0
            else:
                hue = ((r - g) / (mx - mn) + 4) / 6.0
        out.append(bool((hue < 0.11 or hue > 0.97) and 0.22 < sat < 0.8 and 0.08 < mx < 0.75))
    return smooth_classes(obj, out)


def smart_uv(obj, faces, keep=False):
    """New atlas islands for `faces` in the active UV map. `keep`: the source's own islands (the active map
    starts as a copy of them), evened to one texel size and packed; a source of many loose parts (hair cards,
    layered cloth) has a good layout already, which a fresh unwrap of the decimated mesh cuts to splinters."""
    me = obj.data
    # Only this object in edit mode: with another mesh selected, the islands of both are packed together.
    select_only([obj])
    bpy.ops.object.mode_set(mode="EDIT")
    bm = bmesh.from_edit_mesh(me)
    bm.faces.ensure_lookup_table()
    for f in bm.faces:
        f.select = f.index in faces
    bmesh.update_edit_mesh(me)
    if faces and keep:
        bpy.ops.uv.select_all(action="SELECT")
        bpy.ops.uv.average_islands_scale()
        # Hair cards are most of a figure's surface and need little detail; the face needs the most.
        uv = bm.loops.layers.uv.active
        for f in bm.faces:
            if f.index not in faces:
                continue
            m = me.materials[f.material_index]
            nm = m.name.lower() if m else ""
            k = 0.3 if "hair" in nm else (2.0 if "head" in nm or "face" in nm else 1.0)
            if k != 1.0:
                for loop in f.loops:
                    loop[uv].uv *= k
        bmesh.update_edit_mesh(me)
        bpy.ops.uv.pack_islands(margin=0.003, rotate=True)
    elif faces:
        # A wide angle: a figure decimated hard has many sharp folds, which at 60 degrees cut it into
        # thousands of tiny islands (the police officer's 584k triangles, 60 times fewer).
        bpy.ops.uv.smart_project(angle_limit=math.radians(85), island_margin=0.002, scale_to_bounds=False,
                                 area_weight=0.0)
        bpy.ops.uv.select_all(action="SELECT")
        bpy.ops.uv.pack_islands(margin=0.003, rotate=True)
    bpy.ops.object.mode_set(mode="OBJECT")


def alpha_socket(mat):
    bsdf = next((n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None) if mat and mat.use_nodes else None
    return bsdf.inputs["Alpha"] if bsdf else None


def hide_under(obj, skin):
    """Deletes skin hidden under clothes (a ray out from the skin meets cloth within 4 cm), so a belly or a
    knee cannot come through the cloth in a move (as hide_under.py does for the MakeHuman cast). Returns the
    skin flags of the faces left."""
    from mathutils.bvhtree import BVHTree
    me = obj.data
    cloth = [p.index for p in me.polygons if not skin[p.index]]
    if not cloth:
        return skin
    verts = [v.co.copy() for v in me.vertices]
    tree = BVHTree.FromPolygons(verts, [tuple(me.polygons[i].vertices) for i in cloth])
    drop = []
    for p in me.polygons:
        if not skin[p.index]:
            continue
        hit = tree.ray_cast(p.center + p.normal * 0.001, p.normal, 0.04)
        if hit[0] is not None:
            drop.append(p.index)
    keep = [skin[p.index] for p in me.polygons if p.index not in set(drop)]
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.faces.ensure_lookup_table()
    gone = set(drop)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.index in gone], context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.to_mesh(me)
    bm.free()
    print(f"hide_under: {len(drop)} skin faces under the clothes deleted")
    return keep


def bake_materials(obj, skin, workdir, name, high=None, keep_uv=False):
    """Bakes the source materials into Skin and Outfit images (alpha in Outfit's), returns their paths."""
    me = obj.data
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 4
    scene.render.bake.margin = 6
    # Faces of one material split between skin and outfit: the skin ones get a copy of it.
    slots = len(me.materials)
    copies = {}
    for p in me.polygons:
        if skin[p.index]:
            key = p.material_index
            mats_skin = [s for s in range(slots) if s == key]
            if mats_skin and key not in copies:
                copies[key] = None
    split = {}
    for key in copies:
        used_outfit = any(not skin[p.index] and p.material_index == key for p in me.polygons)
        if used_outfit:
            mat = me.materials[key].copy() if me.materials[key] else None
            me.materials.append(mat)
            split[key] = len(me.materials) - 1
    for p in me.polygons:
        if skin[p.index] and p.material_index in split:
            p.material_index = split[p.material_index]
    cls = {}
    for p in me.polygons:
        cls.setdefault(p.material_index, skin[p.index])
    if not me.uv_layers:  # remeshed: its colours come from the source by rays
        me.uv_layers.new(name="UVMap")
    original = me.uv_layers[0].name
    print(f"{name}: UV maps {[u.name for u in me.uv_layers]}, materials {[m.name if m else None for m in me.materials]}")
    me.uv_layers.active = me.uv_layers[original]
    me.uv_layers.new(name="atlas", do_init=True)
    me.uv_layers.active = me.uv_layers["atlas"]
    smart_uv(obj, {p.index for p in me.polygons if skin[p.index]}, keep_uv)
    smart_uv(obj, {p.index for p in me.polygons if not skin[p.index]}, keep_uv)
    me.uv_layers.active = me.uv_layers["atlas"]
    me.uv_layers[original].active_render = True
    images = {c: bpy.data.images.new(f"{name}_{c}", TEXTURE, TEXTURE, alpha=True) for c in ("Skin", "Outfit", "SkinA", "OutfitA")}
    for c in images.values():
        c.generated_color = (0.5, 0.5, 0.5, 1.0)
    for i, mat in enumerate(me.materials):
        if mat is None:
            mat = bpy.data.materials.new(f"plain{i}")
            me.materials[i] = mat
        mat.use_nodes = True
        node = mat.node_tree.nodes.new("ShaderNodeTexImage")
        node.image = images["Skin" if cls.get(i, False) else "Outfit"]
        mat.node_tree.nodes.active = node
    # From the full-detail source by rays where decimating its many small UV islands smeared them.
    ray = {}
    if high is not None:
        select_only([high, obj], obj)
        ray = {"use_selected_to_active": True, "cage_extrusion": 0.015, "max_ray_distance": 0.05}
    else:
        select_only([obj])
    bpy.ops.object.bake(type="DIFFUSE", pass_filter={"COLOR"}, margin=6, use_clear=True, target="IMAGE_TEXTURES", **ray)
    # Alpha: each material's alpha as emission, into the alpha images.
    for i, mat in enumerate(me.materials):
        tree = mat.node_tree
        sock = alpha_socket(mat)
        emit = tree.nodes.new("ShaderNodeEmission")
        if sock is not None and sock.links:
            tree.links.new(sock.links[0].from_socket, emit.inputs["Color"])
        else:
            a = sock.default_value if sock is not None else 1.0
            emit.inputs["Color"].default_value = (a, a, a, 1.0)
        out = next(n for n in tree.nodes if n.type == "OUTPUT_MATERIAL")
        tree.links.new(emit.outputs[0], out.inputs["Surface"])
        node = tree.nodes.active
        node.image = images[("Skin" if cls.get(i, False) else "Outfit") + "A"]
    bpy.ops.object.bake(type="EMIT", margin=6, use_clear=True, target="IMAGE_TEXTURES", **ray)
    paths = {}
    for c in ("Skin", "Outfit"):
        rgb = np.array(images[c].pixels[:], np.float32).reshape(-1, 4)
        alpha = np.array(images[c + "A"].pixels[:], np.float32).reshape(-1, 4)[:, 0]
        rgb[:, 3] = 1.0 if c == "Skin" else np.clip(alpha, 0.0, 1.0)
        images[c].pixels[:] = rgb.ravel()
        path = os.path.join(workdir, f"{name}_{c}.png")
        images[c].filepath_raw = path
        images[c].file_format = "PNG"
        images[c].save()
        paths[c] = path
    # The two materials of the cast, faces by class; the source UVs dropped.
    me.materials.clear()
    me.materials.append(material("Skin", bpy.data.images.load(paths["Skin"]), False))
    me.materials.append(material("Outfit", bpy.data.images.load(paths["Outfit"]), True))
    for p in me.polygons:
        p.material_index = 0 if skin[p.index] else 1
    for u in [u.name for u in me.uv_layers if u.name != "atlas"]:
        me.uv_layers.remove(me.uv_layers[u])
    me.uv_layers["atlas"].name = "UVMap"
    me.uv_layers.active = me.uv_layers["UVMap"]
    me.uv_layers["UVMap"].active_render = True
    return paths


def material(name, image, alpha):
    """As characters.material: Skin opaque, Outfit cut out (rounded alpha) and double-sided."""
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    tree = mat.node_tree
    bsdf = tree.nodes.get("Principled BSDF")
    tex = tree.nodes.new("ShaderNodeTexImage")
    tex.image = image
    tree.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.62 if name == "Skin" else 0.85
    bsdf.inputs["Metallic"].default_value = 0.0
    mat.use_backface_culling = not alpha
    if alpha:
        cut = tree.nodes.new("ShaderNodeMath")
        cut.operation = "ROUND"
        tree.links.new(tex.outputs["Alpha"], cut.inputs[0])
        tree.links.new(cut.outputs[0], bsdf.inputs["Alpha"])
    return mat


# ----------------------------------------------------------------------------------------------
# 4. Rig: the donor's skeleton fitted to the joints, skinned, posed into the donor's rest
# ----------------------------------------------------------------------------------------------
def fitted_rig(donor, dj, j):
    """A copy of the donor armature with every bone's head at this body's joint, pointing at its child
    joint, its roll the donor's carried by the least turn."""
    rig = donor.copy()
    rig.data = donor.data.copy()
    rig.name = "Armature"
    rig.data.name = "Armature"
    bpy.context.scene.collection.objects.link(rig)
    select_only([rig])
    bpy.ops.object.mode_set(mode="EDIT")
    ebs = rig.data.edit_bones
    for eb in ebs:
        eb.use_connect = False
    for nm in BONES:
        eb = ebs[P + nm]
        head = j[nm]
        child = cast_animation.DIRECTION_CHILD.get(nm)
        d_old = (dj[child] - dj[nm]) if child and child in dj else (eb.tail - eb.head)
        d_new = (j[child] - head) if child and child in j else None
        if d_new is None or d_new.length < 1e-4:
            d_new = d_old.copy()
        rot = d_old.rotation_difference(d_new).to_matrix()
        donor_rot = eb.matrix.to_3x3().normalized()
        m = (rot @ donor_rot).to_4x4()
        m.translation = head
        length = max(0.01, d_new.length if child and child in j else eb.length)
        eb.matrix = m
        eb.length = length
    bpy.ops.object.mode_set(mode="OBJECT")
    return rig


def rename_weights(spec, obj, parents):
    """The source's weights summed onto our bones (vertex groups `mixamorig:<Bone>`)."""
    groups = list(obj.vertex_groups)
    target = {g.index: weight_target(spec, g.name, parents) for g in groups}
    n = len(obj.data.vertices)
    w = np.zeros((n, len(BONES)), np.float32)
    col = {nm: i for i, nm in enumerate(BONES)}
    for v in obj.data.vertices:
        for g in v.groups:
            if g.group in target:
                w[v.index, col[target[g.group]]] += g.weight
    for g in groups:
        obj.vertex_groups.remove(g)
    set_weights(obj, w)


def get_weights(obj):
    col = {P + nm: i for i, nm in enumerate(BONES)}
    gi = {g.index: col.get(g.name) for g in obj.vertex_groups}
    w = np.zeros((len(obj.data.vertices), len(BONES)), np.float32)
    for v in obj.data.vertices:
        for g in v.groups:
            c = gi.get(g.group)
            if c is not None:
                w[v.index, c] += g.weight
    return w


def set_weights(obj, w):
    """Writes per-vertex weights (columns = BONES): at most four, normalised; a vertex with none takes
    its nearest weighted neighbour's."""
    w = np.array(w, np.float32)
    total = w.sum(1)
    empty = total <= 1e-6
    if empty.any() and (~empty).any():
        co = np.array([v.co for v in obj.data.vertices], np.float32)
        tree = KDTree(int((~empty).sum()))
        idx = np.nonzero(~empty)[0]
        for k, i in enumerate(idx):
            tree.insert(co[i], k)
        tree.balance()
        for i in np.nonzero(empty)[0]:
            _, k, _ = tree.find(co[i])
            w[i] = w[idx[k]]
    top = np.argsort(-w, axis=1)[:, 4:]
    np.put_along_axis(w, top, 0.0, axis=1)
    w /= np.maximum(w.sum(1, keepdims=True), 1e-9)
    for g in list(obj.vertex_groups):
        obj.vertex_groups.remove(g)
    groups = [obj.vertex_groups.new(name=P + nm) for nm in BONES]
    for c, g in enumerate(groups):
        nz = np.nonzero(w[:, c] > 1e-5)[0]
        for i in nz:
            g.add([int(i)], float(w[i, c]), "REPLACE")


def auto_weights(spec, body, rig, skin, j):
    """An unrigged source: Blender's automatic (bone heat) weights on the body. Where the source has a body
    of its own under separate clothes, only that body is weighted and every cloth point takes the weights of
    the nearest point of the body's surface (as characters.weights_from_body does for MakeHuman clothes), so
    the clothes move with the skin under them. The head above the neck moves as one piece."""
    for g in list(body.vertex_groups):
        body.vertex_groups.remove(g)
    me = body.data
    skin_faces = [p.index for p in me.polygons if skin[p.index]]
    separate = bool(spec["skin"]) and len(skin_faces) > 0.15 * len(me.polygons)
    if separate:
        under = body.copy()
        under.data = me.copy()
        bpy.context.scene.collection.objects.link(under)
        bm = bmesh.new()
        bm.from_mesh(under.data)
        bm.faces.ensure_lookup_table()
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if not skin[f.index]], context="FACES")
        bm.to_mesh(under.data)
        bm.free()
        target = under
    else:
        target = body
    select_only([target, rig], rig)
    bpy.ops.object.parent_set(type="ARMATURE_AUTO")
    w = get_weights(target)
    whole = None
    if separate:
        # Heat weights of the whole figure too: below the hips (trousers) they keep the cloth whole
        # between the legs, where the nearest skin jumps from one thigh to the other.
        select_only([body, rig], rig)
        bpy.ops.object.parent_set(type="ARMATURE_AUTO")
        whole = get_weights(body)
    if separate:
        from mathutils.bvhtree import BVHTree
        um = under.data
        um.calc_loop_triangles()
        tris = [tuple(t.vertices) for t in um.loop_triangles]
        tree = BVHTree.FromPolygons([v.co for v in um.vertices], tris)
        out = np.zeros((len(me.vertices), len(BONES)), np.float32)
        from mathutils.geometry import barycentric_transform
        for v in me.vertices:
            loc, _, k, _ = tree.find_nearest(v.co)
            if k is None:
                continue
            a, b, c = (um.vertices[i].co for i in tris[k])
            bary = barycentric_transform(loc, a, b, c, Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1)))
            for wt, i in zip(bary, tris[k]):
                out[v.index] += max(0.0, wt) * w[i]
        co = np.array([v.co for v in me.vertices], np.float32)
        hip = float(j["LeftUpLeg"].z)
        up = smoothstep((co[:, 2] - (hip - 0.06)) / 0.14)[:, None]
        w = up * out + (1 - up) * whole
        bpy.data.objects.remove(under, do_unlink=True)
        # Cloth over the back and chest, inside the shoulder joints, follows the shoulder, not the upper arm:
        # the skin under a loose vest takes the arm's weights there, and a reach forward pulled the vest's back
        # out like a sail.
        cloth = np.ones(len(me.vertices), bool)
        for p in me.polygons:
            if skin[p.index]:
                cloth[list(p.vertices)] = False
        col = {nm: i for i, nm in enumerate(BONES)}
        for side in ("Left", "Right"):
            arm = np.array(j[side + "Arm"])
            inner = smoothstep((abs(arm[0]) - np.abs(co[:, 0])) / 0.05) * (co[:, 2] < arm[2] + 0.04) * cloth
            inner *= np.sign(co[:, 0]) == np.sign(arm[0])
            moved = np.zeros(len(co), np.float32)
            for b in BONES:
                if b.startswith(side) and ("Arm" in b or "Hand" in b) and "Shoulder" not in b:
                    moved += w[:, col[b]] * inner
                    w[:, col[b]] *= 1 - inner
            w[:, col[side + "Shoulder"]] += moved
    # The head moves as one piece above the neck (heat weights reach the mouth's inside from the neck).
    co = np.array([v.co for v in me.vertices], np.float32)
    head = np.array(j["Head"])
    col = {nm: i for i, nm in enumerate(BONES)}
    rigid = smoothstep((co[:, 2] - head[2] + 0.01) / 0.04) * (np.linalg.norm(co[:, :2] - head[:2], axis=1) < 0.16)
    w = w * (1 - rigid[:, None])
    w[:, col["Head"]] += rigid
    body.parent = rig
    if not any(m.type == "ARMATURE" for m in body.modifiers):
        body.modifiers.new("Armature", "ARMATURE").object = rig
    for m in body.modifiers:
        if m.type == "ARMATURE":
            m.object = rig
    set_weights(body, w)


def smoothstep(x):
    x = np.clip(x, 0.0, 1.0)
    return x * x * (3 - 2 * x)


def skirt_weights(spec, obj, rig, skirt_faces):
    """Long cloth as one tube (cloth_weights.py's rule for the MakeHuman cast): across its whole width it
    blends from one leg to the other, the hips keep a share that fades below the hip joints, and the shins
    take part of a long hem. Only cloth hanging free of the legs (its points further from the thigh than
    the leg's own surface, or between the legs) is changed; trousers under it keep their weights."""
    sk = spec["skirt"]
    kind = sk["kind"]
    me = obj.data
    verts = sorted({i for f in skirt_faces for i in me.polygons[f].vertices})
    if not verts:
        return 0
    bones = rig.data.bones
    hip = bones[P + "LeftUpLeg"].head_local.z
    knee = (bones[P + "LeftLeg"].head_local.z + bones[P + "RightLeg"].head_local.z) / 2
    ankle = (bones[P + "LeftFoot"].head_local.z + bones[P + "RightFoot"].head_local.z) / 2
    co = np.array([me.vertices[i].co for i in verts], np.float32)
    w = get_weights(obj)
    col = {nm: i for i, nm in enumerate(BONES)}
    # Only below the hips, and for a kurta only the free-hanging cloth (not the pyjama under it).
    low = co[:, 2] < hip
    if kind == "kurta":
        hem = co[low, 2].min() if low.any() else hip
        free = np.zeros(len(verts), bool)
        for side, _, sign in SIDES:
            a = np.array(bones[P + side + "UpLeg"].head_local)
            b = np.array(bones[P + side + "Leg"].head_local)
            ab = b - a
            t = np.clip(((co - a) @ ab) / (ab @ ab), 0, 1)
            d = np.linalg.norm(co - (a + t[:, None] * ab), axis=1)
            free |= (d > 0.085) & (co[:, 0] * sign > -0.02)
        free |= np.abs(co[:, 0]) < 0.035
        sel = low & free & (co[:, 2] > knee - 0.05)
    else:
        sel = low
    if not sel.any():
        return 0
    ids = np.array(verts)[sel]
    c = co[sel]
    # Half width of the cloth at each height (bands of 4 cm).
    hw = np.zeros(len(c), np.float32)
    for k in range(len(c)):
        band = c[np.abs(c[:, 2] - c[k, 2]) < 0.02]
        hw[k] = max(0.05, float(np.abs(band[:, 0]).max()))
    s_left = smoothstep(0.5 + 0.5 * c[:, 0] / hw)
    depth = (hip - c[:, 2])
    hips_keep = {"saree": 0.45, "kurta": 0.3, "coat": 0.3}[kind]
    h = 1.0 - smoothstep(depth / 0.24) * (1.0 - hips_keep)
    below_knee = smoothstep((knee - c[:, 2]) / max(0.05, knee - ankle))
    shin = {"saree": 0.3, "kurta": 0.35, "coat": 0.35}[kind] * below_knee
    new = np.zeros((len(c), len(BONES)), np.float32)
    new[:, col["Hips"]] = h
    for side, share in (("Left", s_left), ("Right", 1.0 - s_left)):
        new[:, col[side + "UpLeg"]] = (1 - h) * share * (1 - shin)
        new[:, col[side + "Leg"]] = (1 - h) * share * shin
    # Blend in from the waist so the cloth above keeps its own weights (no seam at the hip line).
    keep = smoothstep((c[:, 2] - (hip - 0.06)) / 0.08)[:, None]
    w[ids] = keep * w[ids] + (1 - keep) * new
    set_weights(obj, w)
    return len(ids)


def pose_to_donor_rest(rig, donor, body, keep_feet):
    """Turns every bone to the donor's rest rotation (heads carried by their parents), applies that pose
    to the mesh and makes it the rest: the cast's rest rotations with this body's proportions."""
    rest = {b.name: b.matrix_local.copy() for b in rig.data.bones}
    dro = {b.name: b.matrix_local.to_3x3().normalized() for b in donor.data.bones}
    posed = {}
    order = []
    seen = set()

    def visit(b):
        if b.name in seen:
            return
        if b.parent:
            visit(b.parent)
        seen.add(b.name)
        order.append(b)

    for b in rig.data.bones:
        visit(b)
    for b in order:
        nm = b.name
        foot = nm.endswith("Foot") or nm.endswith("ToeBase")
        if b.parent:
            pp = posed[b.parent.name]
            rel = rest[b.parent.name].inverted() @ rest[nm]
            if keep_feet and foot:
                posed[nm] = pp @ rel
                continue
            head = pp @ rel.to_translation()
        else:
            head = rest[nm].to_translation()
        m = dro[nm].to_4x4()
        m.translation = head
        posed[nm] = m
    for b in order:
        pb = rig.pose.bones[b.name]
        pb.rotation_mode = "QUATERNION"
        if b.parent:
            rest_rel = rest[b.parent.name].inverted() @ rest[b.name]
            basis = rest_rel.inverted() @ posed[b.parent.name].inverted() @ posed[b.name]
        else:
            basis = rest[b.name].inverted() @ posed[b.name]
        pb.matrix_basis = basis
    rig.data.pose_position = "POSE"
    bpy.context.view_layer.update()
    for mesh in body:
        select_only([mesh])
        with bpy.context.temp_override(object=mesh, active_object=mesh):
            mod = next(m for m in mesh.modifiers if m.type == "ARMATURE")
            bpy.ops.object.modifier_apply(modifier=mod.name)
    select_only([rig])
    bpy.ops.object.mode_set(mode="POSE")
    bpy.ops.pose.armature_apply(selected=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    for mesh in body:
        mesh.modifiers.new("Armature", "ARMATURE").object = rig


def ground(rig, meshes):
    """Soles back on the ground (the lowest point of the feet at 0) after the pose."""
    v = np.concatenate([world_verts(m) for m in meshes])
    dz = -float(v[:, 2].min())
    if abs(dz) < 1e-5:
        return
    for m in meshes:
        m.data.transform(Matrix.Translation((0, 0, dz)))
    select_only([rig])
    bpy.ops.object.mode_set(mode="EDIT")
    for eb in rig.data.edit_bones:
        eb.head.z += dz
        eb.tail.z += dz
    bpy.ops.object.mode_set(mode="OBJECT")


def finish_mesh(rig, body, name):
    for me in [m for m in bpy.data.meshes if m.users == 0]:
        bpy.data.meshes.remove(me)
    # No points on top of each other or faces of no area: the optimiser drops them, and the manifest's
    # triangle counts must be the file's.
    bm = bmesh.new()
    bm.from_mesh(body.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.dissolve_degenerate(bm, edges=bm.edges, dist=1e-5)
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
    bm.to_mesh(body.data)
    bm.free()
    body.name = name
    body.data.name = name
    # Smooth shading, as the cast: flat faces (a remesh or a decimate leaves them) split every vertex three
    # ways in the exported file, three times the size.
    body.data.shade_smooth()
    if body.data.has_custom_normals:
        body.data.free_normals_split() if hasattr(body.data, "free_normals_split") else None
    for attr in ("sharp_edge", "sharp_face"):
        if attr in body.data.attributes:
            body.data.attributes.remove(body.data.attributes[attr])
    bm = bmesh.new()
    bm.from_mesh(body.data)
    bmesh.ops.dissolve_degenerate(bm, dist=1e-7, edges=bm.edges)
    loose = [v for v in bm.verts if not v.link_faces]
    bmesh.ops.delete(bm, geom=loose, context="VERTS")
    bm.to_mesh(body.data)
    bm.free()
    body.parent = rig
    body.matrix_parent_inverse = Matrix.Identity(4)
    for attr in list(body.data.color_attributes):
        body.data.color_attributes.remove(attr)
    for key in list(body.data.shape_keys.key_blocks) if body.data.shape_keys else []:
        body.shape_key_remove(key)


def export(rig, meshes, path):
    """As characters.export: skeleton, both LODs, the five clips (one per NLA track), no vertex colours."""
    os.makedirs(os.path.dirname(path), exist_ok=True)
    select_only([rig] + meshes, rig)
    bpy.ops.export_scene.gltf(
        filepath=path, export_format="GLB", use_selection=True, export_yup=True, export_apply=False,
        export_skins=True, export_morph=False, export_animations=True, export_animation_mode="NLA_TRACKS",
        export_force_sampling=True, export_optimize_animation_size=True, export_frame_range=False,
        export_vertex_color="NONE", export_materials="EXPORT", export_image_format="AUTO",
        export_texcoords=True, export_normals=True, export_tangents=False, export_extras=False)


# ----------------------------------------------------------------------------------------------
# Review renders (Workbench, textured): rest front and side, and frames of the clips
# ----------------------------------------------------------------------------------------------
def render_views(rig, path, shots):
    scene = bpy.context.scene
    engine = scene.render.engine
    scene.render.engine = "BLENDER_WORKBENCH"
    scene.display.shading.light = "STUDIO"
    scene.display.shading.color_type = "TEXTURE"
    scene.render.resolution_x, scene.render.resolution_y = 300, 520
    scene.render.film_transparent = False
    cam = bpy.data.objects.get("cam") or bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    if cam.name not in scene.collection.objects:
        scene.collection.objects.link(cam)
    scene.camera = cam
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = 2.1
    out = []
    for i, (clip, t, angle) in enumerate(shots):
        if clip:
            track = rig.animation_data.nla_tracks[clip]
            for tr in rig.animation_data.nla_tracks:
                tr.mute = tr != track
            scene.frame_set(int(round(t * cast_animation.SCENE_FPS)))
        elif rig is not None:
            if rig.animation_data:
                for tr in rig.animation_data.nla_tracks:
                    tr.mute = True
            for pb in rig.pose.bones:
                pb.matrix_basis = Matrix.Identity(4)
            scene.frame_set(0)
        a = math.radians(angle)
        target = Vector((0, 0, 0.9))
        cam.location = target + Vector((math.sin(a) * 6, -math.cos(a) * 6, 0.0))
        cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
        f = f"{path}_{i}.png"
        scene.render.filepath = f
        bpy.ops.render.render(write_still=True)
        out.append(f)
    if rig is not None and rig.animation_data:
        for tr in rig.animation_data.nla_tracks:
            tr.mute = False
    scene.render.engine = engine
    return out


# ----------------------------------------------------------------------------------------------
# Manifest
# ----------------------------------------------------------------------------------------------
def source_credit(path):
    import struct
    data = open(path, "rb").read()
    n = struct.unpack("<I", data[12:16])[0]
    extras = json.loads(data[20:20 + n]).get("asset", {}).get("extras", {})
    return {k: extras.get(k, "") for k in ("title", "author", "license", "source")}


def manifest_entry(spec, stats, credit):
    return {
        "id": spec["id"], "file": spec["file"], "sex": spec["sex"], "age": spec["age"], "years": spec["years"],
        "child": False, "roles": spec["roles"], "clothing": spec["clothing"], "outfit": spec["outfit"],
        "board": BOARD, "figure": spec["src"], "figureLabel": spec["label"], "alsoFigures": [], "note": spec["note"],
        "heightM": stats["heightM"], "seatHeightM": stats["seatHeightM"], "clipSpeedsMps": stats["clipSpeedsMps"],
        "lods": [{"mesh": "Body", "triangles": stats["triangles"], "until": 30.0},
                 {"mesh": "Body_LOD1", "triangles": stats["lod1Triangles"], "from": 30.0}],
        "texture": TEXTURE, "animations": list(cast_animation.CLIPS),
        "licence": (f"\"{credit['title']}\" by {credit['author']}, {credit['license']}, {credit['source']}; rigged on the cast "
                    "skeleton by tools/blender/owner_cast.py; idle/walk/run retargeted from Quaternius' Universal Animation "
                    "Library (CC0 1.0), sit/talk original (CC0); see assets/LICENSES.md"),
        "assets": [f"NewCharacter/{spec['src']}"],
    }


def write_manifest(entries):
    """Adds or replaces these people in people.json; everyone else stays where they are."""
    path = os.path.join(OUT, "people.json")
    data = json.load(open(path)) if os.path.exists(path) else {"version": 1, "people": []}
    people = data["people"]
    for e in entries:
        at = next((i for i, p in enumerate(people) if p["id"] == e["id"]), None)
        if at is None:
            people.append(e)
        else:
            people[at] = e
    with open(path, "w") as f:
        json.dump(data, f, indent=2)
        f.write("\n")


# ----------------------------------------------------------------------------------------------
# One person
# ----------------------------------------------------------------------------------------------
def glb_triangles(path):
    """Triangles per mesh name in a binary glTF file."""
    import json
    import struct
    with open(path, "rb") as f:
        data = f.read()
    size = struct.unpack("<I", data[12:16])[0]
    doc = json.loads(data[20:20 + size])
    return {m["name"]: sum(doc["accessors"][p["indices"]]["count"] // 3 for p in m["primitives"]) for m in doc["meshes"]}


def build(spec, src_clips, workdir):
    clear()
    donor, dv = load_donor(spec["sex"])
    dj = donor_joints(donor)
    src, sj, sparents = load_source(spec)
    sj = normalise(spec, src, sj)
    if "--look-source" in argv:
        for stage in ("loaded", "merged"):
            if stage == "merged":
                merge_close(src)
            me = src.data
            bm = bmesh.new()
            bm.from_mesh(me)
            seen, parts = set(), 0
            for f in bm.faces:
                if f in seen:
                    continue
                parts += 1
                stack = [f]
                while stack:
                    g = stack.pop()
                    if g in seen:
                        continue
                    seen.add(g)
                    stack.extend(h for e in g.edges for h in e.link_faces if h not in seen)
            print("LOOK", stage, len(me.vertices), "verts", len(me.polygons), "faces", parts, "connected parts",
                  sum(1 for e in bm.edges if not e.is_manifold), "non-manifold edges")
            bm.free()
            print("LOOK", stage, [u.name for u in me.uv_layers], [m.name for m in me.materials])
            for m in me.materials:
                for n in m.node_tree.nodes:
                    print("  node", n.type, n.name, getattr(n, "image", None) and n.image.name, getattr(n, "uv_map", ""))
            render_views(None, os.path.join(PREVIEW, f"{spec['id']}_look_{stage}"), [(None, 0, 0)])
        raise SystemExit(0)
    merge_close(src)
    v = world_verts(src)
    if spec["rig"]:
        j = head_top(complete_joints(source_joint_names(spec, sj), dj), v)
    else:
        j = complete_joints(estimate_joints(v, dj, dv, spec["height"]), dj)
    for nm in ("Hips", "Spine2", "Neck", "Head", "HeadTop_End", "LeftArm", "LeftHand", "LeftUpLeg", "LeftFoot", "LeftToeBase", "LeftToe_End"):
        print(f"{spec['id']}: joint {nm} {tuple(round(x, 3) for x in j[nm])}")
    for side, _, sign in SIDES:
        assert j[side + "ToeBase"].y < j[side + "Foot"].y and j[side + "Arm"].x * sign > 0, \
            f"{spec['id']}: not facing -Y with its left at +X (check 'turn')"
    missing = [nm for nm in BONES if nm not in j]
    assert not missing, f"{spec['id']}: joints missing {missing}"
    print(f"{spec['id']}: source {triangles(src)} triangles, {len(src.data.materials)} materials")
    high = None
    if spec.get("bake_from_source"):
        high = src.copy()
        high.data = src.data.copy()
        bpy.context.scene.collection.objects.link(high)
    if spec.get("remesh"):
        # A clean surface first (the generated model's many thin shells decimate into thousands of
        # folds, which the UV atlas cannot keep in large pieces); its colours come from the source by rays.
        mod = src.modifiers.new("remesh", "REMESH")
        mod.mode = "VOXEL"
        mod.voxel_size = spec["remesh"]
        with bpy.context.temp_override(object=src, active_object=src):
            bpy.ops.object.modifier_apply(modifier=mod.name)
        print(f"{spec['id']}: remeshed to {triangles(src)} triangles")
    if spec.get("feet_from"):
        # Feet already at the cast's density: joined after the source is decimated, so they keep their soles.
        decimate_to(src, LOD0_TARGET - 900)
        src = add_feet(spec, src, j)
    decimate_to(src, LOD0_TARGET)
    skin = classify_faces(spec, src, j, high)
    if spec.get("hide_under"):
        skin = hide_under(src, skin)
    skirt_mats = set()
    if spec.get("skirt"):
        skirt_mats = {i for i, m in enumerate(src.data.materials) if m and any(s.lower() in m.name.lower() for s in spec["skirt"]["materials"])}
    skirt_faces = [p.index for p in src.data.polygons if p.material_index in skirt_mats and not skin[p.index]]
    bake_materials(src, skin, workdir, spec["id"], high, spec.get("keep_uv", False))
    if high is not None:
        bpy.data.objects.remove(high, do_unlink=True)
    rig = fitted_rig(donor, dj, j)
    body = src
    if spec["rig"]:
        rename_weights(spec, body, sparents)
        body.modifiers.new("Armature", "ARMATURE").object = rig
        body.parent = rig
    else:
        auto_weights(spec, body, rig, skin, j)
    if skirt_faces:
        print(f"{spec['id']}: {skirt_weights(spec, body, rig, skirt_faces)} cloth points skinned as a tube")
    pose_to_donor_rest(rig, donor, [body], spec.get("keep_feet", False))
    ground(rig, [body])
    bpy.data.objects.remove(donor, do_unlink=True)
    finish_mesh(rig, body, "Body")
    lod1 = body.copy()
    lod1.data = body.data.copy()
    bpy.context.scene.collection.objects.link(lod1)
    for m in list(lod1.modifiers):
        lod1.modifiers.remove(m)
    decimate_to(lod1, LOD1_TARGET)
    set_weights(lod1, get_weights(lod1))
    lod1.modifiers.new("Armature", "ARMATURE").object = rig
    finish_mesh(rig, lod1, "Body_LOD1")
    low = [vv for vv in body.data.vertices if vv.co.z < 0.06]
    dom = {}
    for vv in low:
        g = max(vv.groups, key=lambda g: g.weight, default=None)
        nm = body.vertex_groups[g.group].name if g else "-"
        dom[nm] = dom.get(nm, 0) + 1
    print(f"{spec['id']}: {len(low)} points under 6 cm, by bone {dom}")
    tgt = cast_animation.TargetRig(rig)
    clips = cast_animation.make_clips(src_clips, tgt, body)
    cast_animation.bake_to_rig(rig, tgt, clips)
    stats = {
        "heightM": round(float(world_verts(body)[:, 2].max()), 3),
        "triangles": triangles(body), "lod1Triangles": triangles(lod1),
        "seatHeightM": round(cast_animation.seat_height(tgt, clips) - 0.1, 3),
        "clipSpeedsMps": {c: round(cast_animation.ground_speed(clips, c), 3) for c in ("walk", "run")},
    }
    assert len(rig.data.bones) == 52
    export(rig, [body, lod1], os.path.join(RAW, spec["file"]))
    # The counts as the file has them (the exporter leaves out faces of no area).
    written = glb_triangles(os.path.join(RAW, spec["file"]))
    stats["triangles"], stats["lod1Triangles"] = written["Body"], written["Body_LOD1"]
    assert stats["triangles"] <= 10000 and stats["lod1Triangles"] <= 3500, stats
    print(f"{spec['id']}: {stats}")
    if PREVIEW:
        os.makedirs(PREVIEW, exist_ok=True)
        lod1.hide_render = True
        render_views(rig, os.path.join(PREVIEW, spec["id"]),
                     [(None, 0, 0), (None, 0, 90), ("walk", 0.3, 0), ("walk", 0.3, 90), ("run", 0.25, 90),
                      ("run", 0.25, 30), ("sit", 0.0, 90), ("sit", 0.0, 0)])
    return stats


def main():
    os.makedirs(RAW, exist_ok=True)
    src_clips = cast_animation.SourceClips(LOCOMOTION, cast_animation.UAL_BONES, cast_animation.UAL_CLIPS)
    entries = []
    workdir = os.path.join(RAW, "textures")
    os.makedirs(workdir, exist_ok=True)
    if True:
        for spec in OWNER_CAST:
            if ONLY and spec["id"] not in ONLY:
                continue
            stats = build(spec, src_clips, workdir)
            entries.append(manifest_entry(spec, stats, source_credit(os.path.join(SRC, spec["src"]))))
            write_manifest(entries)  # after each person: a crash keeps the rest
    print(f"owner_cast: {len(entries)} people written to {RAW}")


main()
