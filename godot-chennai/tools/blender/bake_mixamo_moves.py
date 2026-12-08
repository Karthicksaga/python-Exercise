"""Retargets the owner's locomotion, jump and vehicle clips (7 Dec 2026, owner: "jumping, running,
walking action is not good; use Mixamo") onto the MPFB clip rig: assets/animations/mixamo_moves.glb.

Same pipeline as `bake_mixamo_combat.py` (cast_animation's frame alignment, arm settling, relaxed
fingers, planted soles), with the raws kept OUTSIDE the repository (the service's terms: ship only
the baked game GLB):

    blender -b --python tools/blender/mixamo_raw/convert_fbx.py -- <raw dir> idle walk run sprint \
        jump car_enter car_exit pulled_from_seat
    MIXAMO_MOVES_DIR=<raw dir> blender -b --python tools/blender/bake_mixamo_moves.py

Clips written (decision G-1370):
- gaits `idle`, `walk`, `run`, `sprint` (loops; `LocomotionClips` prefers them to locomotion.glb);
- the jump cut out of one standing jump: `jump_start` (the push), `jump_air` (rise, tuck and reach
  for the ground, played forwards and back so a long fall loops without a jump), `jump_land` (touch
  down, absorb, stand up);
- `car_enter_r`, `car_exit_r` (getting into and out of a car through a door on its right, the
  Indian driver's door) and `car_pulled_r` (a driver dragged out of the seat and thrown down, for
  carjacks), and the same through a door on the left (`_l`).

It also prints each vehicle clip's hips path (sideways, forwards, share of the way) so the game can
move the body along the clip's own timing (`VehicleClips` in src/player/vehicle_clips.gd).
"""
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Quaternion

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
sys.path.insert(0, HERE)
import cast_animation  # noqa: E402

RAW_DIR = os.environ.get("MIXAMO_MOVES_DIR", "D:/tmp-build/mixamo-moves-glb")
BASE_CHAR = os.path.join(ROOT, "assets", "people", "auto_driver.glb")
OUT = os.path.join(ROOT, "assets", "animations", "mixamo_moves.glb")

# ours: (raw file, its clip, loops, window start s, window end s, ping-pong). A window of None takes
# the whole clip. Times are seconds from the clip's first frame (measured from the raw clips'
# foot and hips heights, 7 Dec 2026: the jump crouches 0.27-0.60 s, leaves the ground at 0.80 s,
# is highest at 1.10-1.17 s, touches down at 1.47 s, is lowest at 1.70 s and stands at 2.13 s).
CLIPS = {
    # The raw idle shifts its weight from foot to foot (the hips sway about 18 cm sideways over
    # 10 s); the retarget keeps the hips over the same spot, so its feet would slide instead. Its
    # first 1.3 s barely sway (1.5 cm): played forwards and back as a calm 2.6 s breathing loop.
    "idle": ("idle.glb", "idle", True, 0.0, 1.3, True),
    "walk": ("walk.glb", "walk", True, None, None, False),
    "run": ("run.glb", "run", True, None, None, False),
    "sprint": ("sprint.glb", "sprint", True, None, None, False),
    "jump_start": ("jump.glb", "jump", False, 0.50, 0.90, False),
    "jump_air": ("jump.glb", "jump", True, 0.90, 1.38, True),
    "jump_land": ("jump.glb", "jump", False, 1.40, 2.20, False),
    # The raw vehicle clips use a door on the car's LEFT (a left-hand-drive driver: the person
    # stands facing the car with its front on their left, sits turning left; gets out to the left).
    # Indian cars are right-hand drive: the driver's door is on the right, so the `_r` clips are the
    # raws mirrored left to right (cast_animation.MIRRORED) and the `_l` clips the raws as they are
    # (the front passenger door, or a carjack from the left).
    "car_enter_r": ("car_enter.glb", "car_enter", False, None, None, False),
    "car_exit_r": ("car_exit.glb", "car_exit", False, None, None, False),
    "car_pulled_r": ("pulled_from_seat.glb", "pulled_from_seat", False, None, None, False),
    "car_enter_l": ("car_enter.glb", "car_enter", False, None, None, False),
    "car_exit_l": ("car_exit.glb", "car_exit", False, None, None, False),
    "car_pulled_l": ("pulled_from_seat.glb", "pulled_from_seat", False, None, None, False),
}
MIRROR = {"car_enter_r", "car_exit_r", "car_pulled_r"}
# Clips whose posture is the clip's own (sitting, ducking under a roof, falling): no straightening.
KEEP = {"car_enter_r", "car_exit_r", "car_pulled_r", "car_enter_l", "car_exit_l", "car_pulled_l",
        "jump_start", "jump_air", "jump_land"}
VEHICLE = ("car_enter_l", "car_exit_l", "car_pulled_l")


def _load_window(path, name, file_clip, t0, t1, pingpong):
    """SourceClips for `name` cut to [t0, t1] of the file's clip (zero-based: the FBX's first
    frame is 0 s), optionally played forwards then backwards (a seamless loop)."""
    src = cast_animation.SourceClips(path, clips={name: file_clip})
    anim = src.clips[name]
    t_min = min(float(src.accessor(s["input"]).min()) for s in anim["samplers"])
    full = max(0.01, src.duration(name) - t_min)
    a = 0.0 if t0 is None else t0
    b = full if t1 is None else min(full, t1)
    span = max(0.01, b - a)
    total = span * 2.0 if pingpong else span
    orig_local = src.local_rotations

    def duration(_c):
        return total

    def local(c, t):
        u = max(0.0, min(total, t))
        if pingpong and u > span:
            u = total - u
        ts = t_min + a + u
        out = {}
        for ch in anim["channels"]:
            if ch["target"]["path"] != "rotation":
                continue
            s = anim["samplers"][ch["sampler"]]
            times = src.accessor(s["input"])
            values = src.accessor(s["output"])
            k = int(np.searchsorted(times, ts, side="right")) - 1
            k = max(0, min(k, len(times) - 1))
            if k >= len(times) - 1:
                q = values[-1]
                out[ch["target"]["node"]] = Quaternion((q[3], q[0], q[1], q[2]))
                continue
            f = max(0.0, min(1.0, float((ts - times[k]) / max(1e-6, times[k + 1] - times[k]))))
            qa = Quaternion((values[k][3], values[k][0], values[k][1], values[k][2]))
            qb = Quaternion((values[k + 1][3], values[k + 1][0], values[k + 1][1], values[k + 1][2]))
            out[ch["target"]["node"]] = qa.slerp(qb, f)
        return out

    src.duration = duration
    src.local_rotations = local
    src._t_min = t_min
    return src


def _hips_path(path, file_clip, tgt):
    """The raw clip's hips over time in Blender axes (x right of the body, -y forwards), scaled to
    the clip rig by hip height: [(t, x, y, z)] at 10 samples a second."""
    src = cast_animation.SourceClips(path, clips={file_clip: file_clip})
    anim = src.clips[file_clip]
    hips = src.index.get("Hips")
    chan = None
    for ch in anim["channels"]:
        if ch["target"]["node"] == hips and ch["target"]["path"] == "translation":
            chan = ch
    if chan is None:
        return []
    s = anim["samplers"][chan["sampler"]]
    times = src.accessor(s["input"])
    values = src.accessor(s["output"])
    t_min = float(times.min())
    # The standing hips height of the raw rig (its rest; car_exit starts seated).
    rest_h = float(src.rest_t[hips][1]) if src.rest_t[hips][1] > 1e-3 else float(values[0][1])
    scale = tgt.head["Hips"].z / max(1e-6, rest_h)
    out = []
    t_end = float(times.max())
    t = t_min
    while t <= t_end + 1e-6:
        k = int(np.searchsorted(times, t, side="right")) - 1
        k = max(0, min(k, len(times) - 1))
        v = values[k]
        # glTF (x, y, z) -> Blender (x, -z, y).
        out.append((t - t_min, float(v[0]) * scale, -float(v[2]) * scale, float(v[1]) * scale))
        t += 0.1
    return out


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=BASE_CHAR)
    rig = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    body = next(o for o in bpy.data.objects if o.type == "MESH" and o.name == "Body")
    extra_meshes = [o for o in bpy.data.objects if o.type == "MESH" and o != body]
    if rig.animation_data:
        for t in list(rig.animation_data.nla_tracks):
            rig.animation_data.nla_tracks.remove(t)
        rig.animation_data.action = None

    tgt = cast_animation.TargetRig(rig)
    # No arm settling in the bake (ARM_IN_SCALE 0, as the player's CC0 clip rig): these clips hold
    # the upper arms close already, and the cast's 7-12 degrees in put them into the body (the
    # player's own settling, HumanFigure.ARM_SETTLE, stops at ARM_MIN_OUT). The jog and sprint swing
    # the arms across the chest: kept at least 6 degrees out, so the hands pass in front of the hips
    # rather than through them (test_human_figure's 3.5 degrees, measured on the player).
    cast_animation.ARM_IN_SCALE = 0.0
    cast_animation.ARM_OUT_MIN.update({"idle": 6.0, "walk": 6.0, "run": 6.0, "sprint": 6.0})
    # These clips stand and walk upright already: take less of their lean out than the CC0 ones.
    cast_animation.SPINE_UPRIGHT.update({"idle": 0.5, "walk": 0.3, "run": 0.2, "sprint": 0.1})
    # The idle stands naturally (the CC0 idle's crouched "ready" stance needed 75 % taken back).
    cast_animation.LEGS_TO_REST.update({"idle": 0.0, "run": 0.1, "sprint": 0.05})
    cast_animation.LEGS_IN_DEG["idle"] = 2.0
    # The idle's hands half way back to the forearm's line (as the CC0 idle; standing hands bent
    # 21 degrees read as claws), the sprint's 40 % (49 degrees at full swing, the jog's 32).
    cast_animation.WRIST_TO_REST.update({"idle": 0.5, "sprint": 0.4})
    # The arms at the sides (owner, 8 Dec 2026: "the hands/arms are held out in front"; G-1372).
    # Retargeted, the idle held both arms 20 degrees forward with 30-degree elbows (wrists 15-18 cm
    # ahead of the hips); the walk swung them to 37 degrees forward around a 15-degree mean on one
    # side; the sprint reached 94. Each gait's mean forward angle is set (shoulder to wrist, side
    # view), the walk's swing narrowed, and the idle's and walk's elbows let down towards straight.
    # The sprint leans further into the stride than the CC0 one and swings wider: a lower mean and a
    # smaller swing keep its wrists as far ahead as the CC0 sprint's (0.21-0.24 m, farthest 0.49 m).
    # The walk keeps a stroll's swing (test_poses: the hands 0.3-0.5 m fore and aft). The idle's arms
    # barely sway (they moved the hands 3 cm in 0.7 s; a blow's arms must come back to where they hung).
    cast_animation.ARM_FORWARD_MEAN.update({"idle": 3.0, "walk": 3.0, "run": 10.0, "sprint": 2.0})
    cast_animation.ARM_SWING_SCALE.update({"idle": 0.4, "walk": 0.72, "sprint": 0.75})
    # The recorded idle tips the pelvis 2.2 degrees further forwards than the CC0 idle; blows play
    # over the idle's hips, so a jab came out 2.6 cm lower than at shoulder height.
    cast_animation.HIPS_BACK_DEG.update({"idle": 2.5})
    cast_animation.ELBOW_TO_REST.update({"idle": 0.5, "walk": 0.25})
    cast_animation.CLIP_FPS.update({"run": 60, "sprint": 60, "jump_start": 60, "jump_air": 60, "jump_land": 60})
    for n in ("jump_start", "jump_air", "jump_land"):
        cast_animation.FINGER_CURL[n] = (18, 26, 16)
    for n in KEEP:
        if n.startswith("car_"):
            cast_animation.FINGER_CURL[n] = (16, 24, 14)

    sources = {}
    for ours, (fname, file_clip, loops, t0, t1, pingpong) in CLIPS.items():
        path = os.path.join(RAW_DIR, fname)
        if not os.path.exists(path):
            raise SystemExit("MISSING %s (convert the raw FBX first, see the docstring)" % path)
        sources[ours] = _load_window(path, ours, file_clip, t0, t1, pingpong)
        cast_animation.ACTIONS[ours] = (0, file_clip, loops)
        if ours in KEEP:
            cast_animation.KEEP_POSTURE.add(ours)
        if ours in MIRROR:
            cast_animation.MIRRORED.add(ours)
        print("CLIP %-10s %.3f s" % (ours, sources[ours].duration(ours)))

    clips = cast_animation.make_action_clips(sources, tgt, body)
    cast_animation.bake_to_rig(rig, tgt, clips, tuple(CLIPS.keys()))

    for ours in VEHICLE:
        fname, file_clip = CLIPS[ours][0], CLIPS[ours][1]
        path = os.path.join(RAW_DIR, fname)
        rows = _hips_path(path, file_clip, tgt)
        print("HIPS %s %s" % (ours, " ".join("%.1f:%.3f,%.3f,%.3f" % r for r in rows)))
    for g in ("walk", "run", "sprint"):
        print("GROUND %s %.3f m/s (clip rig)" % (g, cast_animation.ground_speed(clips, g)))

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
