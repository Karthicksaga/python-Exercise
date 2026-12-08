"""
The realistic Chennai male NPC (`assets/people/chennai_v2/chennai_male.glb`) with CC0 clips only.

Its first build baked eight clips downloaded from Mixamo, which no shipped asset may carry
(`test_asset_licences`). This rebuild keeps the character as it was (MPFB 2 mesh, clothes,
textures, the 52-bone `mixamo` skeleton of `chennai_male_rigged.blend`) and bakes the clips with
the cast's own pipeline (`tools/blender/cast_animation.py`), under the names `ChennaiNpc` plays:

- idle, walk, run: Quaternius' Universal Animation Library (Standard, CC0 1.0) `Idle_Loop`,
  `Walk_Formal_Loop`, `Jog_Fwd_Loop`, retargeted and sole-planted as for the whole cast.
- talk, sitting: the cast's scripted talk and sit (original, CC0).
- jump: library 1's `Jump_Start`; using_phone: library 2's `Idle_TalkingPhone_Loop` (CC0), as
  the player's action clips (`assets/animations/actions.glb`).
- wave: scripted here (original, CC0): the idle with the right arm raised and the hand waving.

Run headless (Blender 5.2):

    blender -b tools/blender/chennai_v2/chennai_male_rigged.blend --python tools/blender/chennai_v2/build_cc0.py -- \
        --ual <AnimationLibrary_Godot_Standard.glb> --ual2 <UAL2_Standard.glb> --out assets/people/chennai_v2/chennai_male.glb \
        [--preview <dir>]

Both libraries come from opengameart.org (`universal_animation_librarystandard.zip` and
`universal_animation_library_2standard.zip`, quaternius, CC0 1.0); hashes in `assets/LICENSES.md`.
"""
import math
import os
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import cast_animation as ca  # noqa: E402

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []


def arg(name, fallback=None):
    return argv[argv.index(name) + 1] if name in argv else fallback


UAL = arg("--ual")
UAL2 = arg("--ual2")
OUT = arg("--out")
PREVIEW = arg("--preview")
RIG = "Chennai_Male_Rig"
# The meshes bound to the rig; the soles are planted on the shoes.
SOLES = "Chennai_Male.shoes04"
# Our name -> the name ChennaiNpc plays.
NAMES = {"idle": "idle", "walk": "walk", "run": "run", "talk": "talk", "sit": "sitting",
         "jump_start": "jump", "phone": "using_phone", "wave": "wave"}
WAVE_SECONDS = 2.0
WAVE_BEATS = 4  # side-to-side swings of the hand over the clip (whole cycles: it loops)


def apply_wave(tgt, local, phase):
    """The right arm up beside the head, the forearm upright, the hand swinging side to side;
    the head turned a little towards the one waved at. Whole cycles over the clip, so it loops."""
    two_pi = 2 * math.pi
    world = ca.world_from_locals(tgt, local)
    # Upper arm raised out to the side and a little forward (the A-pose arm hangs ~45 degrees out).
    ca.turn_subtree(tgt, local, world, "RightArm", Vector((0, 1, 0)), 80)
    world = ca.world_from_locals(tgt, local)
    ca.turn_subtree(tgt, local, world, "RightArm", Vector((1, 0, 0)), -20)
    world = ca.world_from_locals(tgt, local)
    # Forearm up in the body's front plane (about the forward axis, as the upper arm), then swinging.
    ca.turn_subtree(tgt, local, world, "RightForeArm", Vector((0, 1, 0)), 85)
    world = ca.world_from_locals(tgt, local)
    swing = math.sin(two_pi * WAVE_BEATS * phase)
    ca.turn_subtree(tgt, local, world, "RightForeArm", Vector((0, 1, 0)), 22 * swing)
    world = ca.world_from_locals(tgt, local)
    ca.turn_subtree(tgt, local, world, "RightHand", world["RightForeArm"] @ Vector((0, 1, 0)), 10 * swing)
    world = ca.world_from_locals(tgt, local)
    ca.turn_subtree(tgt, local, world, "Neck", Vector((0, 0, 1)), -6 + 2 * math.sin(two_pi * phase))


def wave_clip(src, tgt, body):
    align = ca.build_alignment(src, tgt)
    sampler = ca.SoleSampler(tgt, body)
    idle_dur = src.duration("idle")
    n = ca.frames_for(WAVE_SECONDS)
    frames = []
    for k in range(n + 1):
        t = (WAVE_SECONDS * k / n) % WAVE_SECONDS
        local = ca.retarget_pose(src, tgt, align, "idle", t % idle_dur)
        ca.relax_fingers(tgt, local, ca.FINGER_CURL["idle"])
        apply_wave(tgt, local, t / WAVE_SECONDS)
        mats, off = ca.solve_frame(tgt, sampler, local)
        frames.append((k / ca.FPS, mats, off))
    return frames


## The game's texture budget per GLB (`test_asset_budget.gd`, MAX_GLB_TEXTURE): MPFB's skin and
## clothes come at 2048 px.
MAX_TEXTURE = 1024


def fit_textures():
    for img in bpy.data.images:
        w, h = img.size
        if max(w, h) > MAX_TEXTURE:
            k = MAX_TEXTURE / max(w, h)
            img.scale(max(1, int(w * k)), max(1, int(h * k)))
            print("texture %s %dx%d -> %dx%d" % (img.name, w, h, img.size[0], img.size[1]))


def export(rig, meshes, path):
    """As the cast's export (`characters.export`): skeleton, skinned meshes, one glTF animation per
    NLA track, no vertex colours (MPFB's black colour channel), no blend shapes."""
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    rig.select_set(True)
    for obj in meshes:
        obj.hide_set(False)
        obj.select_set(True)
        for attr in list(obj.data.color_attributes):
            obj.data.color_attributes.remove(attr)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_yup=True,
                              export_apply=False, export_skins=True, export_morph=False,
                              export_animations=True, export_animation_mode="NLA_TRACKS",
                              export_force_sampling=True, export_optimize_animation_size=True,
                              export_frame_range=False, export_vertex_color="NONE",
                              export_materials="EXPORT", export_image_format="WEBP",
                              export_texcoords=True, export_normals=True, export_extras=False)
    print("wrote", path)


def preview(rig, clips_baked, out_dir):
    """A still of each clip half-way through, from the blend's own InspectCam (Workbench)."""
    os.makedirs(out_dir, exist_ok=True)
    scene = bpy.context.scene
    scene.camera = bpy.data.objects.get("InspectCam")
    scene.render.engine = "BLENDER_WORKBENCH"
    scene.render.resolution_x = 480
    scene.render.resolution_y = 640
    for name in clips_baked:
        track = rig.animation_data.nla_tracks[name]
        for t in rig.animation_data.nla_tracks:
            t.mute = t != track
        strip = track.strips[0]
        scene.frame_set(int((strip.frame_start + strip.frame_end) / 2))
        scene.render.filepath = os.path.join(out_dir, name + ".png")
        bpy.ops.render.render(write_still=True)
    for t in rig.animation_data.nla_tracks:
        t.mute = False


def main():
    assert UAL and UAL2 and OUT, "usage: --ual <glb> --ual2 <glb> --out <glb>"
    rig = bpy.data.objects[RIG]
    meshes = [o for o in bpy.data.objects if o.type == "MESH" and o.parent == rig]
    soles = bpy.data.objects[SOLES]
    tgt = ca.TargetRig(rig)
    src = ca.SourceClips(UAL, ca.UAL_BONES, ca.UAL_CLIPS)
    clips = ca.make_clips(src, tgt, soles)
    jump_src = ca.SourceClips(UAL, ca.UAL_BONES, {"jump_start": ca.ACTIONS["jump_start"][1]})
    phone_src = ca.SourceClips(UAL2, ca.UAL2_BONES, {"phone": ca.ACTIONS["phone"][1]})
    clips.update(ca.make_action_clips({"jump_start": jump_src, "phone": phone_src}, tgt, soles))
    clips["wave"] = wave_clip(src, tgt, soles)
    named = {NAMES[k]: v for k, v in clips.items() if k in NAMES}
    order = tuple(NAMES[k] for k in ("idle", "walk", "run", "jump_start", "talk", "wave", "sit", "phone"))
    for nm in order:
        print("clip %-12s %3d frames, %.2f s" % (nm, len(named[nm]), named[nm][-1][0]))
    ca.bake_to_rig(rig, tgt, named, order)
    if PREVIEW:
        preview(rig, order, PREVIEW)
    fit_textures()
    export(rig, meshes, OUT)


main()
