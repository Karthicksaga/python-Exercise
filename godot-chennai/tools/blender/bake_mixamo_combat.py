"""Retargets curated Mixamo combat FBX/GLB clips onto the MPFB mixamo clip rig (assets/animations/mixamo_combat.glb)."""
import os
import sys

import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
sys.path.insert(0, HERE)
import cast_animation  # noqa: E402

RAW_DIR = os.path.join(HERE, "mixamo_raw")
BASE_CHAR = os.path.join(ROOT, "assets", "people", "auto_driver.glb")
OUT = os.path.join(ROOT, "assets", "animations", "mixamo_combat.glb")

CLIPS = {
    "mix_cross": ("cross_punch.glb", "cross_punch", False),
    "mix_hook": ("hook_punch.glb", "hook_punch", False),
    "uppercut": ("uppercut.glb", "uppercut", False),
    "mma_kick": ("mma_kick.glb", "mma_kick", False),
    "roundhouse_kick": ("roundhouse_kick.glb", "roundhouse_kick", False),
    "guard": ("guard_idle.glb", "guard_idle", True),
    "block": ("inward_block.glb", "inward_block", False),
    "dodge_left": ("dodge_left.glb", "dodge_left", False),
    "dodge_right": ("dodge_right.glb", "dodge_right", False),
    "dodge_back": ("dodge_back.glb", "dodge_back", False),
}
# 7 Dec 2026 (owner: real Mixamo clips for the gun, the hit reactions and deaths): downloaded raws are
# kept OUTSIDE the repository (Mixamo terms: ship only the baked game GLB). Convert them to GLB with
# `convert_fbx.py <dir>` and pass the folder in MIXAMO_EXTRA_DIR; without it these clips are left out
# of the bake (and the game falls back to its poses for them).
EXTRA_DIR = os.environ.get("MIXAMO_EXTRA_DIR", "")
EXTRA_CLIPS = {
    "pistol_idle": ("pistol_idle.glb", "pistol_idle", True),
    "pistol_draw": ("pistol_draw.glb", "pistol_draw", False),
    "pistol_lower": ("pistol_lower.glb", "pistol_lower", False),
    "pistol_shoot": ("pistol_shoot.glb", "pistol_shoot", False),
    "reload": ("reload.glb", "reload", False),
    "hit_stagger": ("hit_small_front.glb", "hit_small_front", False),
    "hit_big": ("hit_large_front.glb", "hit_large_front", False),
    "death_back": ("death_back.glb", "death_back", False),
    "death_forward": ("death_forward.glb", "death_forward", False),
}
# Clips whose posture is the clip's own (falls, kicks, dodges): no straightening of the spine.
LYING = {"death_back", "death_forward", "hit_big"}


def _load_zero_based(path, name):
    src = cast_animation.SourceClips(path, clips={name: os.path.splitext(os.path.basename(path))[0]})
    anim = src.clips[name]
    seen_inp = set()
    t_min = min(float(src.accessor(s["input"]).min()) for s in anim["samplers"])
    # Wrap duration & local_rotations so t is shifted by t_min and slerp factor is clamped [0, 1].
    orig_dur = src.duration
    orig_local = src.local_rotations

    def dur_shifted(c):
        return max(0.01, orig_dur(c) - t_min)

    def local_shifted(c, t):
        ts = t + t_min
        out = {}
        for ch in anim["channels"]:
            if ch["target"]["path"] != "rotation":
                continue
            s = anim["samplers"][ch["sampler"]]
            times = src.accessor(s["input"])
            values = src.accessor(s["output"])
            import numpy as np
            from mathutils import Quaternion
            k = int(np.searchsorted(times, ts, side="right")) - 1
            k = max(0, min(k, len(times) - 1))
            if k >= len(times) - 1:
                q = values[-1]
                out[ch["target"]["node"]] = Quaternion((q[3], q[0], q[1], q[2]))
                continue
            f = (ts - times[k]) / max(1e-6, times[k + 1] - times[k])
            f = max(0.0, min(1.0, float(f)))
            a, b = values[k], values[k + 1]
            qa = Quaternion((a[3], a[0], a[1], a[2]))
            qb = Quaternion((b[3], b[0], b[1], b[2]))
            out[ch["target"]["node"]] = qa.slerp(qb, f)
        return out

    src.duration = dur_shifted
    src.local_rotations = local_shifted
    return src


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=BASE_CHAR)
    rig = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    body = next(o for o in bpy.data.objects if o.type == "MESH" and o.name == "Body")
    extra_meshes = [o for o in bpy.data.objects if o.type == "MESH" and o != body]
    # Ensure armature sits at identity and has no pre-existing NLA tracks.
    if rig.animation_data:
        for t in list(rig.animation_data.nla_tracks):
            rig.animation_data.nla_tracks.remove(t)
        rig.animation_data.action = None

    tgt = cast_animation.TargetRig(rig)
    cast_animation.ARM_IN_SCALE = 0.0
    sources = {}
    clips_in = {k: (os.path.join(RAW_DIR, v[0]), v[1], v[2]) for k, v in CLIPS.items()}
    if EXTRA_DIR:
        for k, v in EXTRA_CLIPS.items():
            path = os.path.join(EXTRA_DIR, v[0])
            if os.path.exists(path):
                clips_in[k] = (path, v[1], v[2])
            else:
                print("MISSING", path)
    for ours, (path, src_clip, loops) in clips_in.items():
        src = _load_zero_based(path, ours)
        cast_animation.ACTIONS[ours] = (0, src_clip, loops)
        cast_animation.FINGER_CURL[ours] = (80, 95, 60)
        if ours.endswith("kick") or ours.startswith("dodge_") or ours in LYING:
            cast_animation.KEEP_POSTURE.add(ours)
        else:
            cast_animation.SPINE_UPRIGHT[ours] = 0.08
        sources[ours] = src

    clips = cast_animation.make_action_clips(sources, tgt, body)
    cast_animation.bake_to_rig(rig, tgt, clips, tuple(clips_in.keys()))

    for obj in [body] + extra_meshes:
        bpy.data.objects.remove(obj, do_unlink=True)
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    rig.select_set(True)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.export_scene.gltf(
        filepath=OUT,
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_skins=False,
        export_morph=False,
        export_animations=True,
        export_animation_mode="NLA_TRACKS",
        export_force_sampling=True,
        export_optimize_animation_size=True,
        export_frame_range=False,
        export_materials="NONE",
        export_extras=False,
    )
    print("WROTE", OUT, "bytes=", os.path.getsize(OUT))


if __name__ == "__main__":
    main()
