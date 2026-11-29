"""Turns the downloaded Sketchfab animals (G-576) into the game's GLBs:

    blender -b --factory-startup --python tools/blender/animals/build_real_animals.py -- <cache> [ids...]

<cache> is the folder `fetch_sketchfab.py` filled (one sub-folder per id with scene.gltf and
source.json). For every animal: keep only the parts we use (no colour-checker cards from the
photo-scans, no roast chicken, one cow of three, no scanned road under the sleeping dog), turn it
to face Blender -Y (glTF +Z, like the cast), scale it to the real size in real_animals.json, stand
it on the ground, reduce photo-scans to a phone budget, shrink textures to 1024 px (PNG where the
texture has transparency, JPEG otherwise), rename its clips to the game's names and export
assets/animals/real/<id>.glb plus assets/animals/real/animals.json (sizes, triangles, clips, clip
speeds and the credit line).

The street dog (a dingo model, the look of an Indian pariah dog) comes with breathing idles only, so
its walk, trot and run are made here: each paw follows a stance-and-swing path on the ground through
IK on the leg (planted while it carries weight, so it neither slides nor floats), the pelvis bobs,
the head counters and the tail sways; then the IK is baked into plain bone keys. `eat` lowers the
head to the ground. `lie` is the artist's own lying idle from the sister model.
"""
from __future__ import annotations

import json
import math
import re
import sys
from pathlib import Path

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Quaternion, Vector

ROOT = Path(__file__).resolve().parents[3]
OUT = ROOT / "assets" / "animals" / "real"
HERE = Path(__file__).resolve().parent
SPEC = json.loads((HERE / "real_animals.json").read_text(encoding="utf-8"))["animals"]
FPS = 30

# Per animal: where the head points after import (+x, -x, +y, -y), which parts to keep, clip names.
CONF: dict[str, dict] = {
    "street_dog": {"head": "+y", "clips": {"idle": "idle"}, "gait": True, "lie_from": "street_dog_sit"},
    "street_dog_mat": {"head": "+y"},
    "pet_dog": {"head": "-y", "clips": {"Animation": "idle"}, "faces": 16000},
    "cat_ginger": {"head": "-y"},
    "cat_black": {"head": "+x", "clips": {"Take 001": "groom"}},
    "zebu_bull": {"head": "-y", "clips": {"Base Layer.001": "idle", "Base Layer.002": "walk", "Base Layer.004": "turn"}, "measure": "idle", "bind_pose": False},
    "cow_white": {"head": "-y", "keep_material": "WhiteBrahmanCow", "clips": {"Animation": "walk"}},
    "buffalo": {"head": "-y", "clips": {"Animation": "graze"}},
    "goat_brown": {"head": "-y"},
    "goat_white": {"head": "-y"},
    "beach_pony": {"head": "-y", "clips": {"1 Ilde": "idle", "2 Ilde": "idle_look", "Walk": "walk", "Gallop": "run", "6 Eat": "eat", "Sleep": "sleep"},
                   "measure": "idle", "bind_pose": False,
                   # green batch check (28 Nov 2026): the mane and tail arrive with a greyscale strand map and
                   # no alpha (a black and white lattice in Godot): alpha from the strand mask, dark brown
                   # (owner decision G4), PNG, alpha MASK; same numbers as green.py pony_hair
                   "hair_from_strands": {"material": "Hair", "colour": [62, 44, 32], "lo": 40, "hi": 90},
                   "gltf_materials": {"Hair": {"alphaMode": "MASK", "alphaCutoff": 0.5, "doubleSided": True}}},
    "crow": {"head": "-y", "clips": {"TakeOff": "takeoff"}},
    "crow_perched": {"head": "-y"},
    "myna": {"head": "+x"},
    "hen": {"head": "-y", "drop_material": "chicken_roasted",
            "clips": {"idle01": "idle", "walk01": "walk", "run01": "run", "peck_idle2": "peck", "flap": "flap", "chicken_scared01": "scared"}, "measure": "idle"},
    "hen_brown": {"head": "+x"},
    # was -y: built facing -Z; it also rendered black (no metallicFactor, so glTF's default 1.0) and
    # alpha-blended (green batch check, 28 Nov 2026): metallic 0 and alpha MASK after the export
    "fish_mackerel": {"head": "+y", "gltf_materials": {"material": {"alphaMode": "MASK", "alphaCutoff": 0.5, "metallicFactor": 0.0}}},
    "fish_snapper": {"head": "-x", "drop_material": "Material.001"},
    "fish_tuna": {"head": "-x", "drop_material": "Material.001"},
    "prawn": {"head": "-x", "drop_material": "Material.001"},
    "crab": {"head": "+y"},
    "fish_swim": {"head": "-y", "clips": {"Swim": "swim"}},
}

YAW = {"-y": 0.0, "+y": math.pi, "+x": -math.pi / 2, "-x": math.pi / 2}


# ---------------------------------------------------------------- helpers

def scene_meshes() -> list[bpy.types.Object]:
    return [o for o in bpy.context.scene.objects if o.type == "MESH"]


def bounds(objs) -> tuple[Vector, Vector]:
    dg = bpy.context.evaluated_depsgraph_get()
    lo = Vector((1e18, 1e18, 1e18)); hi = Vector((-1e18, -1e18, -1e18))
    for o in objs:
        ev = o.evaluated_get(dg)
        me = ev.to_mesh()
        n = len(me.vertices)
        if n:
            co = np.empty(n * 3, dtype=np.float32)
            me.vertices.foreach_get("co", co)
            co = co.reshape(-1, 3)
            mw = np.array(ev.matrix_world, dtype=np.float64)
            w = co @ mw[:3, :3].T + mw[:3, 3]
            lo = Vector(np.minimum(np.array(lo), w.min(0)))
            hi = Vector(np.maximum(np.array(hi), w.max(0)))
        ev.to_mesh_clear()
    return lo, hi


def tri_count(objs) -> int:
    n = 0
    for o in objs:
        o.data.calc_loop_triangles()
        n += len(o.data.loop_triangles)
    return n


def remove(obj) -> None:
    for c in list(obj.children):
        remove(c)
    bpy.data.objects.remove(obj, do_unlink=True)


def strip_suffix(name: str) -> str:
    return re.sub(r"_\d+$", "", name)


def make_root() -> bpy.types.Object:
    """One empty over everything, so a single transform places the animal."""
    root = bpy.data.objects.new("Animal", None)
    bpy.context.scene.collection.objects.link(root)
    for o in list(bpy.context.scene.objects):
        if o is not root and o.parent is None:
            mw = o.matrix_world.copy()
            o.parent = root
            o.matrix_parent_inverse = Matrix.Identity(4)
            o.matrix_world = mw
    return root


def set_action(arms, action) -> None:
    for a in arms:
        if a.animation_data is None:
            a.animation_data_create()
        a.animation_data.action = action
        if action is not None and hasattr(a.animation_data, "action_slot") and action.slots:
            slot = next((s for s in action.slots if s.target_id_type == "OBJECT"), action.slots[0])
            try:
                a.animation_data.action_slot = slot
            except Exception:  # noqa: BLE001 - a slot made for another object of the same file
                pass


# ---------------------------------------------------------------- clean-up steps

def drop_by_material(name_part: str, keep: bool) -> None:
    for o in scene_meshes():
        has = any(m and (m.name.startswith(name_part) if keep else name_part in m.name) for m in o.data.materials)
        if has != keep:
            bpy.data.objects.remove(o, do_unlink=True)


def drop_unused_armatures() -> None:
    used = {m.object for o in scene_meshes() for m in o.modifiers if m.type == "ARMATURE" and m.object}
    used |= {o.parent for o in scene_meshes() if o.parent and o.parent.type == "ARMATURE"}
    for a in [o for o in bpy.context.scene.objects if o.type == "ARMATURE"]:
        if a not in used:
            for c in list(a.children):
                if c.type != "MESH":
                    bpy.data.objects.remove(c, do_unlink=True)
            bpy.data.objects.remove(a, do_unlink=True)


def cut_ground(obj) -> None:
    """Photo-scan of a dog asleep on a road: keep the dog by its warm coat colour (the road and kerb
    are grey), level the road's plane to the ground, and drop everything else."""
    me = obj.data
    img = next(n.image for m in me.materials if m and m.node_tree for n in m.node_tree.nodes if n.type == "TEX_IMAGE" and n.image)
    small = img.copy(); small.scale(512, 512)
    px = np.empty(512 * 512 * 4, dtype=np.float32); small.pixels.foreach_get(px); px = px.reshape(512, 512, 4)
    bpy.data.images.remove(small)
    uv = me.uv_layers.active.data
    n = len(me.vertices)
    co = np.empty(n * 3); me.vertices.foreach_get("co", co); co = co.reshape(-1, 3)
    warm_face = np.zeros(len(me.polygons), dtype=bool)
    for poly in me.polygons:
        u = sum(uv[li].uv.x for li in poly.loop_indices) / poly.loop_total
        v = sum(uv[li].uv.y for li in poly.loop_indices) / poly.loop_total
        r, g, bl, _ = px[min(511, max(0, int(v * 512))), min(511, max(0, int(u * 512)))]
        warm_face[poly.index] = (r - bl) > 0.07 and r > 0.18
    bm = bmesh.new(); bm.from_mesh(me)
    bm.faces.ensure_lookup_table(); bm.verts.ensure_lookup_table()
    keep = {f for f in bm.faces if warm_face[f.index]}
    # Largest connected warm piece is the dog; grow it two rings to take its dark nose, eyes and shadowed belly.
    seen = set(); best = []
    for f in keep:
        if f in seen:
            continue
        stack = [f]; part = []
        seen.add(f)
        while stack:
            x = stack.pop(); part.append(x)
            for e in x.edges:
                for y in e.link_faces:
                    if y in keep and y not in seen:
                        seen.add(y); stack.append(y)
        if len(part) > len(best):
            best = part
    dog = set(best)
    for _ in range(2):
        dog |= {y for f in list(dog) for e in f.edges for y in e.link_faces}
    dog_verts = {v.index for f in dog for v in f.verts}
    road = np.array([i for i in range(n) if i not in dog_verts])
    pts = co[road] if len(road) > 100 else co
    c = pts.mean(0)
    _, _, vt = np.linalg.svd(pts - c, full_matrices=False)
    normal = Vector(vt[2])
    dc = co[list(dog_verts)].mean(0)
    if (Vector(dc - c)) @ normal < 0:
        normal = -normal
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f not in dog], context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.to_mesh(me); bm.free()
    me.transform(normal.rotation_difference(Vector((0, 0, 1))).to_matrix().to_4x4())
    print("cut ground: kept the dog,", len(me.vertices), "of", n, "vertices")


def weld(objs) -> list:
    """Scans arrive split at every UV seam and in 65k-vertex chunks: join a static model's pieces into
    one mesh and weld coincident vertices so the decimator can work across seams. Shape keys are
    cleared first (the export drops morph targets anyway)."""
    for o in objs:
        if o.data.shape_keys:
            o.shape_key_clear()
    statics = [o for o in objs if not any(m.type == "ARMATURE" for m in o.modifiers)]
    if len(statics) > 1:
        bpy.ops.object.select_all(action="DESELECT")
        for o in statics:
            o.select_set(True)
        bpy.context.view_layer.objects.active = statics[0]
        bpy.ops.object.join()
    for o in scene_meshes():
        bm = bmesh.new(); bm.from_mesh(o.data)
        lo = [min(v.co[i] for v in bm.verts) for i in range(3)]; hi = [max(v.co[i] for v in bm.verts) for i in range(3)]
        size = max(h - l for h, l in zip(hi, lo))
        before = len(bm.verts)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=size * 2e-4)
        bm.to_mesh(o.data); bm.free()
        print("weld", o.name, before, "->", len(o.data.vertices))
    return scene_meshes()


def decimate(objs, target_faces: int) -> None:
    total = tri_count(objs)
    if total <= target_faces * 1.1:
        return
    ratio = target_faces / total
    for o in objs:
        bpy.context.view_layer.objects.active = o
        mod = o.modifiers.new("dec", "DECIMATE")
        mod.ratio = ratio
        mod.use_collapse_triangulate = True
        while o.modifiers[0] != mod:
            bpy.ops.object.modifier_move_up(modifier=mod.name)
        bpy.ops.object.modifier_apply(modifier=mod.name)
    print("decimate", total, "->", tri_count(objs))


def shrink_textures(tmp: Path, limits: dict[str, int], default: int = 1024) -> None:
    tmp.mkdir(parents=True, exist_ok=True)
    for img in list(bpy.data.images):
        if img.size[0] == 0:
            continue
        users = [m.name for m in bpy.data.materials if m.node_tree and any(n.type == "TEX_IMAGE" and n.image == img for n in m.node_tree.nodes)]
        if not users:
            continue
        low = img.name.lower()
        cap = 512 if ("normal" in low or "metallic" in low or "rough" in low) else default
        for part, px in limits.items():
            if any(part in u for u in users) and cap == default:
                cap = max(cap, px)
        w, h = img.size
        s = min(1.0, cap / max(w, h))
        if s < 1.0:
            img.scale(max(1, int(w * s)), max(1, int(h * s)))
        px = np.empty(img.size[0] * img.size[1] * 4, dtype=np.float32)
        img.pixels.foreach_get(px)
        alpha = px[3::4].min() < 0.98 if img.channels == 4 else False
        fmt = "PNG" if alpha else "JPEG"
        path = tmp / (re.sub(r"[^A-Za-z0-9_.-]", "_", img.name).rsplit(".", 1)[0] + (".png" if alpha else ".jpg"))
        img.filepath_raw = str(path)
        img.file_format = fmt
        img.save()
        img.source = "FILE"
        img.filepath = str(path)
        img.reload()
        if img.packed_file:
            img.unpack(method="REMOVE")


# ---------------------------------------------------------------- the street dog's gaits

def hair_from_strands(material: str, colour: list, lo: float, hi: float) -> bool:
    """Mane and tail cards whose base colour is a greyscale strand map without alpha: build an RGBA
    image (alpha = strand luminance lo..hi of 0..255 mapped to 0..1; colour = `colour` (sRGB 0..255)
    shaded by 0.6 + 0.5 * luminance) and link its alpha to the BSDF. shrink_textures() then saves it
    as PNG (it has transparency); patch_gltf_materials() sets alpha MASK after the export. Returns
    False when the material or its image is missing."""
    mat = bpy.data.materials.get(material)
    if mat is None or not mat.use_nodes:
        return False
    nt = mat.node_tree
    bsdf = next((n for n in nt.nodes if n.type == "BSDF_PRINCIPLED"), None)
    link = next((l for l in nt.links if bsdf is not None and l.to_node == bsdf and l.to_socket.name == "Base Color"), None)
    tex = link.from_node if link is not None and link.from_node.type == "TEX_IMAGE" else None
    if tex is None or tex.image is None or tex.image.size[0] == 0:
        return False
    src = tex.image
    w, h = src.size
    px = np.empty(w * h * 4, dtype=np.float32)
    src.pixels.foreach_get(px)  # byte images: the stored (sRGB) values in 0..1
    px = px.reshape(-1, 4)
    lum = (px[:, 0] * 0.299 + px[:, 1] * 0.587 + px[:, 2] * 0.114) * 255.0  # as Pillow's convert("L")
    alpha = np.clip((lum - lo) / (hi - lo), 0.0, 1.0)
    shade = 0.6 + 0.5 * (lum / 255.0)
    rgb = np.clip(np.array(colour, dtype=np.float32)[None, :] * shade[:, None], 0, 255) / 255.0
    img = bpy.data.images.new(f"{material}_baseColor", w, h, alpha=True)
    img.pixels.foreach_set(np.column_stack([rgb, alpha]).astype(np.float32).ravel())
    img.update()  # generated, in memory: shrink_textures() writes it as PNG
    tex.image = img
    nt.links.new(tex.outputs["Alpha"], bsdf.inputs["Alpha"])
    return True


def patch_gltf_materials(glb: Path, patches: dict) -> list:
    """Set glTF material fields after the export, by material name: e.g. alphaMode MASK with a cutoff,
    metallicFactor 0 (Blender leaves it out when the factor is 1, the glTF default). Rewrites only the
    JSON chunk. Returns the names patched."""
    import struct
    raw = Path(glb).read_bytes()
    jlen = struct.unpack("<I", raw[12:16])[0]
    doc = json.loads(raw[20:20 + jlen])
    rest = raw[20 + jlen:]
    done = []
    for m in doc.get("materials", []):
        fields = patches.get(m.get("name", ""))
        if not fields:
            continue
        for k, v in fields.items():
            if k in ("metallicFactor", "roughnessFactor", "baseColorFactor"):
                m.setdefault("pbrMetallicRoughness", {})[k] = v
            else:
                m[k] = v
        if m.get("alphaMode") != "MASK":
            m.pop("alphaCutoff", None)
        done.append(m["name"])
    jb = json.dumps(doc, separators=(",", ":")).encode("utf-8")
    jb += b" " * ((4 - len(jb) % 4) % 4)
    Path(glb).write_bytes(struct.pack("<4sII", b"glTF", 2, 20 + len(jb) + len(rest)) + struct.pack("<II", len(jb), 0x4E4F534A) + jb + rest)
    return done


def lateral_axis_local(arm, pb, world_axis: Vector) -> Vector:
    rest = (arm.matrix_world @ pb.bone.matrix_local).to_3x3().normalized()
    return (rest.inverted() @ world_axis).normalized()


def make_gaits(arm) -> dict[str, float]:
    """walk, trot, run and eat for the dingo rig; returns clip speeds in model units per second."""
    pbs = {strip_suffix(p.name): p for p in arm.pose.bones}
    idle = arm.animation_data.action
    bpy.context.scene.frame_set(int(idle.frame_range[0]))
    base = {n: (p.location.copy(), p.rotation_quaternion.copy()) for n, p in pbs.items()}
    mw = arm.matrix_world

    def wpos(name, tail=False):
        p = pbs[name]
        return mw @ (p.tail if tail else p.head)

    legs = {  # IK bone, chain length, paw point
        "lf": ("dingo_l_Metacarpus_bone", 3), "rf": ("dingo_r_Metacarpus_bone", 3),
        "lh": ("dingo_l_Ankle_bone", 3), "rh": ("dingo_r_Ankle_bone", 3),
    }
    home = {k: wpos(b, tail=True) for k, (b, _) in legs.items()}
    ground = min(v.z for v in home.values())
    shoulder = wpos("dingo_l_Humerus_bone").z - ground
    fwd = (wpos("dingo_Head_bone") - wpos("dingo_Pelvis_bone")); fwd.z = 0; fwd.normalize()
    side = fwd.cross(Vector((0, 0, 1))).normalized()
    up = Vector((0, 0, 1))
    print("dog: shoulder", round(shoulder, 3), "fwd", tuple(round(v, 2) for v in fwd))

    # Gait table: frames per cycle, duty factor, stride (x shoulder height), lift, phase per leg, bob.
    gaits = {
        "walk": (24, 0.62, 1.7, 0.16, {"lh": 0.0, "lf": 0.25, "rh": 0.5, "rf": 0.75}, 0.012),
        "trot": (16, 0.45, 2.6, 0.22, {"lf": 0.0, "rh": 0.0, "rf": 0.5, "lh": 0.5}, 0.028),
        "run": (12, 0.32, 3.8, 0.30, {"rh": 0.0, "lh": 0.1, "rf": 0.45, "lf": 0.55}, 0.06),
    }
    speeds: dict[str, float] = {}
    targets = {}
    for k, (b, chain) in legs.items():
        e = bpy.data.objects.new(f"ik_{k}", None)
        bpy.context.scene.collection.objects.link(e)
        targets[k] = e
        c = pbs[b].constraints.new("IK")
        c.target = e
        c.chain_count = chain
        c.use_tail = True
        c.use_stretch = False

    pelvis = pbs["dingo_Pelvis_bone"]
    head = pbs["dingo_Head_bone"]; neck = pbs["dingo_Neck_bone"]
    tails = [pbs[f"dingo_Tail{i}_bone"] for i in range(1, 7)]
    spine = [pbs[f"dingo_Spine{i}_bone"] for i in (1, 2, 3)]
    ax = {p.name: lateral_axis_local(arm, p, side) for p in [head, neck, *spine]}
    ax_up = {p.name: lateral_axis_local(arm, p, up) for p in tails}
    pelvis_up_local = (pelvis.bone.matrix_local.to_3x3().inverted() @ (mw.to_3x3().inverted() @ up)).normalized()

    def ease(s):
        return s * s * (3 - 2 * s)

    for gname, (n, duty, stride_k, lift_k, phase, bob_k) in gaits.items():
        act = bpy.data.actions.new(gname + "_src")
        set_action([arm], act)
        stride = stride_k * shoulder
        stance = stride * duty
        for f in range(n + 1):
            t = f / n
            for k, e in targets.items():
                p = (t + phase[k]) % 1.0
                if p < duty:
                    x = stance * (0.5 - p / duty); z = 0.0
                else:
                    s = (p - duty) / (1 - duty)
                    x = stance * (-0.5 + ease(s)); z = lift_k * shoulder * math.sin(math.pi * s)
                e.location = home[k] + fwd * x + up * z
                e.keyframe_insert("location", frame=f)
            for name, p in pbs.items():
                p.location, p.rotation_quaternion = base[name][0].copy(), base[name][1].copy()
            bob = bob_k * shoulder * math.cos(4 * math.pi * t)
            pelvis.location = base["dingo_Pelvis_bone"][0] + pelvis_up_local * bob / max(mw.to_scale().z, 1e-6)
            pelvis.keyframe_insert("location", frame=f)
            flex = (0.05 if gname == "walk" else 0.08 if gname == "trot" else 0.12) * math.sin(2 * math.pi * t)
            for i, sp in enumerate(spine):
                sp.rotation_quaternion = base[strip_suffix(sp.name)][1] @ Quaternion(ax[sp.name], flex * (1 if i < 2 else -1) * (1 if gname == "run" else 0.3))
                sp.keyframe_insert("rotation_quaternion", frame=f)
            nod = 0.06 * math.sin(4 * math.pi * t + 0.6) if gname != "run" else 0.07 * math.sin(2 * math.pi * t + 1.2)
            head.rotation_quaternion = base[strip_suffix(head.name)][1] @ Quaternion(ax[head.name], nod)
            head.keyframe_insert("rotation_quaternion", frame=f)
            for i, tb in enumerate(tails):
                sway = (0.12 if gname == "walk" else 0.18) * math.sin(2 * math.pi * t - i * 0.5)
                tb.rotation_quaternion = base[strip_suffix(tb.name)][1] @ Quaternion(ax_up[tb.name], sway)
                tb.keyframe_insert("rotation_quaternion", frame=f)
        # Bake the IK into bone keys.
        bpy.context.view_layer.objects.active = arm
        arm.select_set(True)
        bpy.ops.object.mode_set(mode="POSE")
        bpy.ops.pose.select_all(action="SELECT")
        bpy.ops.nla.bake(frame_start=0, frame_end=n, only_selected=False, visual_keying=True,
                         clear_constraints=False, use_current_action=False, bake_types={"POSE"})
        bpy.ops.object.mode_set(mode="OBJECT")
        baked = arm.animation_data.action
        baked.name = gname
        baked.use_fake_user = True
        bpy.data.actions.remove(act)
        speeds[gname] = stride / (n / FPS)
        print("gait", gname, "frames", n, "speed", round(speeds[gname], 3), "units/s")
    for k, (b, _) in legs.items():
        for c in list(pbs[b].constraints):
            pbs[b].constraints.remove(c)
    for e in targets.values():
        bpy.data.objects.remove(e, do_unlink=True)
    # eat: head down to the ground and a little chewing, from the idle pose.
    act = bpy.data.actions.new("eat")
    set_action([arm], act)
    n = 48
    for f in range(n + 1):
        t = f / n
        for name, p in pbs.items():
            p.location, p.rotation_quaternion = base[name][0].copy(), base[name][1].copy()
        down = 1.05 + 0.04 * math.sin(6 * math.pi * t)  # + is down on this rig (checked in renders)
        neck.rotation_quaternion = base[strip_suffix(neck.name)][1] @ Quaternion(ax[neck.name], down)
        head.rotation_quaternion = base[strip_suffix(head.name)][1] @ Quaternion(ax[head.name], 0.35 + 0.05 * math.sin(8 * math.pi * t))
        spine[2].rotation_quaternion = base[strip_suffix(spine[2].name)][1] @ Quaternion(ax[spine[2].name], 0.22)
        for p in arm.pose.bones:
            p.keyframe_insert("location", frame=f)
            p.keyframe_insert("rotation_quaternion", frame=f)
        for i, tb in enumerate(tails):
            tb.rotation_quaternion = base[strip_suffix(tb.name)][1] @ Quaternion(ax_up[tb.name], 0.08 * math.sin(2 * math.pi * t - i * 0.5))
            tb.keyframe_insert("rotation_quaternion", frame=f)
    act.use_fake_user = True
    set_action([arm], idle)
    return speeds


def action_fcurves(act) -> list:
    out = []
    for layer in act.layers:
        for strip in layer.strips:
            for cb in strip.channelbags:
                out.extend(cb.fcurves)
    return out


def ground_clip(arm, act, bone_name: str, meshes, target_centre: Vector) -> None:
    """Moves a clip's root bone so the body rests on z = 0 and sits over target_centre (x, y)."""
    set_action([arm], act)
    s0, s1 = int(act.frame_range[0]), int(act.frame_range[1])
    bpy.context.scene.frame_set(s0)
    lo, hi = bounds(meshes)
    d = Vector((target_centre.x - (lo.x + hi.x) / 2, target_centre.y - (lo.y + hi.y) / 2, -lo.z))
    pb = arm.pose.bones[bone_name]
    new_locs = []  # read every frame first: the clip's keys are sparse, so writing as we go would compound
    for f in range(s0, s1 + 1):
        bpy.context.scene.frame_set(f)
        parent = pb.parent.matrix if pb.parent else Matrix.Identity(4)
        rel = (pb.parent.bone.matrix_local.inverted() if pb.parent else Matrix.Identity(4)) @ pb.bone.matrix_local
        basis_to_world = (arm.matrix_world @ parent @ rel).to_3x3()
        new_locs.append(pb.location + basis_to_world.inverted() @ d)
    for f, loc in zip(range(s0, s1 + 1), new_locs):
        pb.location = loc
        pb.keyframe_insert("location", frame=f)
    bpy.context.scene.frame_set(s0)
    lo2, _ = bounds(meshes)
    print("ground_clip", act.name, "moved", tuple(round(v, 3) for v in d), "lowest now", round(lo2.z, 4))


def bring_lie_clip(cache: Path, arm, sister: str) -> None:
    """The sister model is the same dog lying with its head up: take its clip as `lie`."""
    before = set(bpy.data.objects)
    acts_before = set(bpy.data.actions)
    bpy.ops.import_scene.gltf(filepath=str(cache / sister / "scene.gltf"), import_pack_images=False)
    new_objs = [o for o in bpy.data.objects if o not in before]
    for o in [o for o in new_objs if o.type == "MESH" and o.name.startswith("Icosphere")]:
        new_objs.remove(o); bpy.data.objects.remove(o, do_unlink=True)
    src = next(o for o in new_objs if o.type == "ARMATURE")
    act = next(a for a in bpy.data.actions if a not in acts_before)
    set_action([src], act)
    def bare(n: str) -> str:
        return re.sub(r"(_\d+)+$", "", n)
    by_bare = {bare(b.name): b.name for b in arm.data.bones}
    renamed = 0
    for fc in action_fcurves(act):
        m = re.match(r'pose\.bones\["(.+?)"\](.*)', fc.data_path)
        if m and bare(m.group(1)) in by_bare:
            fc.data_path = f'pose.bones["{by_bare[bare(m.group(1))]}"]{m.group(2)}'
            renamed += 1
    print("lie: matched", renamed, "channels to the dog's bones")
    act.name = "lie"
    act.use_fake_user = True
    for o in new_objs:
        if o.name in bpy.data.objects:
            bpy.data.objects.remove(o, do_unlink=True)
    print("lie clip from", sister, round(act.frame_range[1] - act.frame_range[0]), "frames")


# ---------------------------------------------------------------- one animal

def build(cache: Path, aid: str) -> dict:
    spec, conf = SPEC[aid], CONF[aid]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.render.fps = FPS
    bpy.ops.import_scene.gltf(filepath=str(cache / aid / "scene.gltf"), import_pack_images=False,
                              guess_original_bind_pose=conf.get("bind_pose", True))  # False for FBX-converted rigs
    source = json.loads((cache / aid / "source.json").read_text(encoding="utf-8"))
    for o in list(bpy.data.objects):  # the importer's bone-display spheres are not part of the animal
        if o.type == "MESH" and o.name.startswith("Icosphere"):
            bpy.data.objects.remove(o, do_unlink=True)
    if "drop_material" in conf:
        drop_by_material(conf["drop_material"], keep=False)
    if "keep_material" in conf:
        drop_by_material(conf["keep_material"], keep=True)
    drop_unused_armatures()
    arms = [o for o in bpy.context.scene.objects if o.type == "ARMATURE"]
    for a in arms:  # clean bone names (the importer appends node numbers)
        for b in a.data.bones:
            nb = strip_suffix(b.name)
            if nb not in a.data.bones:
                b.name = nb
    if conf.get("cut_ground"):
        for o in scene_meshes():
            cut_ground(o)
    faces = conf.get("faces", spec.get("faces"))
    if faces:
        weld(scene_meshes())
        for _ in range(4):  # many separate scan pieces need several passes to reach the budget
            if tri_count(scene_meshes()) <= int(faces) * 1.15:
                break
            decimate(scene_meshes(), int(faces))

    # Clips: keep and rename the ones the game uses.
    clipmap = conf.get("clips", {})
    keep = {}
    for a in list(bpy.data.actions):
        game = next((g for src, g in clipmap.items() if a.name == src or a.name.endswith("|" + src) or a.name.endswith(src)), None)
        if game and game not in keep:
            keep[game] = a
        else:
            bpy.data.actions.remove(a)
    for game, a in keep.items():
        a.name = game
        a.use_fake_user = True
    speeds: dict[str, float] = {}
    if conf.get("gait") and arms:
        set_action(arms, keep.get("idle"))
        speeds = make_gaits(arms[0])
    if conf.get("lie_from") and arms:
        bring_lie_clip(cache, arms[0], conf["lie_from"])

    # Place: face -Y, real size, centred, on the ground.
    root = make_root()
    measure = bpy.data.actions.get(conf.get("measure", next(iter(keep), "")) or "")
    set_action(arms, measure or (next(iter(keep.values()), None)))
    bpy.context.scene.frame_set(int(measure.frame_range[0]) if measure else 0)
    root.matrix_world = Matrix.Rotation(YAW[conf["head"]], 4, "Z") @ root.matrix_world
    bpy.context.view_layer.update()
    lo, hi = bounds(scene_meshes())
    kind, metres = spec["size"]
    span = (hi.z - lo.z) if kind == "height" else max(hi.x - lo.x, hi.y - lo.y)
    s = metres / span
    root.matrix_world = Matrix.Scale(s, 4) @ root.matrix_world
    bpy.context.view_layer.update()
    lo, hi = bounds(scene_meshes())
    c = (lo + hi) / 2
    root.matrix_world = Matrix.Translation(Vector((-c.x, -c.y, -lo.z))) @ root.matrix_world
    bpy.context.view_layer.update()
    lo, hi = bounds(scene_meshes())
    if conf.get("lie_from") and arms and "lie" in bpy.data.actions:
        idle = bpy.data.actions.get("idle")
        set_action(arms, idle); bpy.context.scene.frame_set(int(idle.frame_range[0]))
        ilo, ihi = bounds(scene_meshes())
        ground_clip(arms[0], bpy.data.actions["lie"], "dingo_Pelvis_bone", scene_meshes(), (ilo + ihi) / 2)
    if "hair_from_strands" in conf:
        hs = conf["hair_from_strands"]
        print("hair from strands", aid, hair_from_strands(hs["material"], hs["colour"], hs["lo"], hs["hi"]))
    shrink_textures(cache / "_tex" / aid, conf.get("tex", {}))

    OUT.mkdir(parents=True, exist_ok=True)
    out = OUT / f"{aid}.glb"
    set_action(arms, keep.get("idle") or (next(iter(keep.values()), None)))
    bpy.ops.export_scene.gltf(filepath=str(out), export_format="GLB", export_yup=True, use_selection=False,
                              export_animations=bool(arms), export_animation_mode="ACTIONS", export_force_sampling=True,
                              export_skins=True, export_apply=False, export_image_format="AUTO",
                              export_jpeg_quality=85, export_morph=False, export_cameras=False, export_lights=False)
    if "gltf_materials" in conf:
        print("glTF materials patched", aid, patch_gltf_materials(out, conf["gltf_materials"]))
    tris = tri_count(scene_meshes())
    clips = {a.name: round((a.frame_range[1] - a.frame_range[0]) / FPS, 3) for a in bpy.data.actions if a.use_fake_user}
    info = {
        "file": out.name, "use": spec["use"],
        "height": round(hi.z - lo.z, 3), "length": round(hi.y - lo.y, 3), "width": round(hi.x - lo.x, 3),
        "triangles": tris, "bytes": out.stat().st_size, "clips": clips,
        "clip_speeds": {k: round(v * s, 3) for k, v in speeds.items()},  # metres per second at speed_scale 1
        "source": {"name": source["name"], "artist": source["artist"], "licence": source["licence"],
                   "licence_url": source.get("licence_url"), "url": source["url"]},
    }
    print("MODEL", aid, out.stat().st_size // 1024, "KB", tris, "tris", info["height"], "m high", clips, info["clip_speeds"])
    return info


def main() -> None:
    args = sys.argv[sys.argv.index("--") + 1:]
    cache = Path(args[0])
    ids = args[1:] or list(CONF)
    manifest_path = OUT / "animals.json"
    manifest = json.loads(manifest_path.read_text(encoding="utf-8")) if manifest_path.exists() else {"version": 1, "animals": {}}
    for aid in ids:
        manifest["animals"][aid] = build(cache, aid)
        manifest_path.write_text(json.dumps(manifest, indent=1, ensure_ascii=False) + "\n", encoding="utf-8", newline="\n")


if __name__ == "__main__":
    main()
