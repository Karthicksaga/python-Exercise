"""The swimmer's clips (18 Dec 2026, owner: "swimming is not even working"): a front crawl (`swim`)
and treading water (`tread`), authored here on the hero's own MPFB rig and written to
assets/animations/swim.glb (skeleton only, no skin; the game retargets them like the other clip files,
`SwimClips` in src/player/swim_clips.gd). Original work, no source clips.

    blender -b --python tools/blender/swim_clips.py                 # writes the glb
    blender -b --python tools/blender/swim_clips.py -- --preview <dir>   # also renders check sheets

How the poses are made: each bone gets a rotation in the upright body's frame (up, forward, right,
measured from the rig: the feet point forward), relative to its rest; the hips' rotation then lays the
whole body down (the crawl) or leans it (treading). A limb is aimed by the shortest turn from its rest
direction to the wanted one, in the body frame. The local pose of a bone is R_b^-1 D_parent^-1 D_b R_b
(R rest in armature space, D the body-frame turn), so a child keeps its own aim whatever its parent did.

Crawl, one cycle `SWIM_CYCLE` s: each arm reaches ahead, pulls down under the chest to the hip with the
elbow bent at about 90 degrees at mid-pull, and comes back over the water with a high elbow; the arms are
half a cycle apart. The body rolls 30 degrees to the pulling side; a six-beat flutter kick from the hips,
knees soft; the face down and forward, turning to breathe on the right every cycle.
Tread, `TREAD_CYCLE` s: upright with a 12-degree lean, forearms sculling in and out just under the
surface, legs cycling (a bicycle kick), the head up.
"""
import math
import os
import sys

import bpy
from mathutils import Matrix, Quaternion, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
SRC = os.path.join(ROOT, "assets", "people", "hero.glb")
OUT = os.path.join(ROOT, "assets", "animations", "swim.glb")
FPS = 30
SWIM_CYCLE = 1.4
TREAD_CYCLE = 1.6

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
PREVIEW = argv[argv.index("--preview") + 1] if "--preview" in argv else None


def clear():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def load():
    bpy.ops.import_scene.gltf(filepath=SRC)
    rig = next(o for o in bpy.context.scene.objects if o.type == "ARMATURE")
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    return rig, meshes


def short(name):
    """The bone's plain name (MPFB rigs may carry a prefix)."""
    return name.split(":")[-1]


class Rig:
    def __init__(self, rig):
        self.rig = rig
        self.bones = {short(b.name): b for b in rig.data.bones}
        self.rest = {n: b.matrix_local.to_quaternion() for n, b in self.bones.items()}
        self.head = {n: b.head_local.copy() for n, b in self.bones.items()}
        self.tail = {n: b.tail_local.copy() for n, b in self.bones.items()}
        self.parent = {n: (short(b.parent.name) if b.parent else None) for n, b in self.bones.items()}
        foot = (self.tail["LeftFoot"] - self.head["LeftFoot"])
        up = Vector((0, 0, 1))
        fwd = Vector((foot.x, foot.y, 0)).normalized()
        self.up = up
        self.fwd = fwd
        self.right = fwd.cross(up).normalized()
        # Which side is the character's right: the RightArm bone's head lies that way.
        if (self.head["RightArm"] - self.head["LeftArm"]).dot(self.right) < 0:
            self.right = -self.right
        self.order = []
        seen = set()

        def visit(n):
            if n in seen:
                return
            p = self.parent[n]
            if p is not None:
                visit(p)
            seen.add(n)
            self.order.append(n)

        for n in self.bones:
            visit(n)

    def dir(self, n):
        return (self.tail[n] - self.head[n]).normalized()

    def side(self, s):
        """+right for "Right", -right for "Left"."""
        return self.right if s == "Right" else -self.right


def axis_angle(axis, deg):
    return Quaternion(axis.normalized(), math.radians(deg))


def aim(rest_dir, want):
    return rest_dir.rotation_difference(want.normalized())


def lerp_dir(a, b, t):
    return (a * (1.0 - t) + b * t).normalized()


def crawl_arm(r, s, phase):
    """Upper-arm and forearm directions (upright frame) of side `s` at `phase` (0..1 of its own
    stroke; 0 = hand entering ahead). Pull 0..0.6 under the body, recovery 0.6..1 over the water."""
    up, fwd = r.up, r.fwd
    out = r.side(s)
    if phase < 0.6:
        t = phase / 0.6
        ang = math.radians(10 + 170 * t)        # from just past overhead to down by the hip
        arm = (up * math.cos(ang) + fwd * math.sin(ang) + out * 0.12).normalized()
        bend = math.sin(math.pi * t) * 95.0      # elbow bent most at mid-pull
        # The forearm hangs further "down" (towards the body's front, the pool floor once prone).
        fore = (axis_angle(out.cross(arm), -bend) @ arm) if bend > 1 else arm
        fore = lerp_dir(fore, fwd, 0.15 * math.sin(math.pi * t))
    else:
        t = (phase - 0.6) / 0.4
        # Over the water: the elbow leads, out to the side and behind the body line.
        ang = math.radians(180 - 175 * t)
        lateral = (out * 0.85 - fwd * 0.35).normalized()
        arm = (up * math.cos(ang) + lateral * math.sin(ang)).normalized()
        bend = 70.0 * math.sin(math.pi * t)
        fore = (axis_angle(lateral.cross(arm), bend) @ arm) if bend > 1 else arm
        fore = lerp_dir(fore, -up * 0.0 + fore, 1.0)
    return arm, fore


def swim_pose(r, t):
    """Body-frame turns (bone -> Quaternion) of the crawl at `t` seconds, plus the hips' turn."""
    c = (t / SWIM_CYCLE) % 1.0
    up, fwd, right = r.up, r.fwd, r.right
    D = {}
    # Roll towards the arm that is pulling (right pulls in the first half of the cycle).
    roll = 30.0 * math.sin(2 * math.pi * c + 0.6)
    lay = axis_angle(right, -82.0)  # head forward: lies prone, feet a little low
    hips = lay @ axis_angle(up, roll)
    D["Hips"] = Quaternion()
    for n in ("Spine", "Spine1", "Spine2"):
        if n in r.bones:
            D[n] = axis_angle(up, -roll * 0.12)
    # Face down and forward; a breath to the right once a cycle.
    breath = max(0.0, math.sin(2 * math.pi * (c - 0.05))) ** 2
    head_turn = axis_angle(up, -roll * 0.25 - 55.0 * breath) @ axis_angle(right, 22.0)
    for n in ("Neck", "Neck1", "Head"):
        if n in r.bones:
            D[n] = head_turn
    for s, offset in (("Right", 0.0), ("Left", 0.5)):
        arm, fore = crawl_arm(r, s, (c + offset) % 1.0)
        sh = s + "Shoulder"
        if sh in r.bones:
            D[sh] = aim(r.dir(sh), lerp_dir(r.dir(sh), arm, 0.25))
        D[s + "Arm"] = aim(r.dir(s + "Arm"), arm)
        D[s + "ForeArm"] = aim(r.dir(s + "ForeArm"), fore)
        D[s + "Hand"] = D[s + "ForeArm"]
        # Flutter kick: six beats a cycle, legs opposite, the knee soft on the down-beat.
        k = math.sin(2 * math.pi * (3 * c + (0.0 if s == "Right" else 0.5)))
        thigh_ang = 12.0 * k
        thigh = axis_angle(right, -thigh_ang) @ (-up)
        D[s + "UpLeg"] = aim(r.dir(s + "UpLeg"), thigh + right * 0.0)
        knee = 8.0 + 22.0 * max(0.0, -k)
        shin = axis_angle(right, knee) @ thigh
        D[s + "Leg"] = aim(r.dir(s + "Leg"), shin)
        # Toes pointed (the foot in line with the shin).
        D[s + "Foot"] = aim(r.dir(s + "Foot"), lerp_dir(shin, -fwd, 0.25))
    return hips, D


def tread_pose(r, t):
    c = (t / TREAD_CYCLE) % 1.0
    up, fwd, right = r.up, r.fwd, r.right
    D = {}
    hips = axis_angle(right, -12.0)  # a little lean forward
    D["Hips"] = Quaternion()
    for n in ("Spine", "Spine1", "Spine2"):
        if n in r.bones:
            D[n] = axis_angle(right, 3.0 * math.sin(2 * math.pi * c))
    for n in ("Neck", "Neck1", "Head"):
        if n in r.bones:
            D[n] = axis_angle(right, 8.0)  # chin up, out of the water
    scull = math.sin(2 * math.pi * c)
    for s in ("Right", "Left"):
        out = r.side(s)
        # Upper arms out and forward, a little below the shoulders; forearms sweep in and out.
        arm = (out * 0.75 + fwd * 0.45 - up * 0.45).normalized()
        sweep = axis_angle(up, (28.0 * scull) * (1 if s == "Right" else -1))
        fore = sweep @ (fwd * 0.8 + out * 0.35 - up * 0.15).normalized()
        sh = s + "Shoulder"
        if sh in r.bones:
            D[sh] = Quaternion()
        D[s + "Arm"] = aim(r.dir(s + "Arm"), arm)
        D[s + "ForeArm"] = aim(r.dir(s + "ForeArm"), fore)
        D[s + "Hand"] = D[s + "ForeArm"]
        # Bicycle legs: each thigh comes up and goes down, the knee bending as it rises.
        ph = 2 * math.pi * c + (0.0 if s == "Right" else math.pi)
        lift = 35.0 + 25.0 * math.sin(ph)
        thigh = (axis_angle(right, lift) @ (-up))
        thigh = (thigh + out * 0.12).normalized()
        D[s + "UpLeg"] = aim(r.dir(s + "UpLeg"), thigh)
        knee = 55.0 + 30.0 * math.sin(ph + 0.9)
        shin = axis_angle(right, -knee) @ thigh
        D[s + "Leg"] = aim(r.dir(s + "Leg"), shin)
        D[s + "Foot"] = aim(r.dir(s + "Foot"), lerp_dir(fwd, shin, 0.5))
    return hips, D


def apply_pose(r, hips, D):
    """Sets each pose bone's local rotation from the body-frame turns (see the docstring)."""
    pose = r.rig.pose.bones
    turn = {}
    for n in r.order:
        p = r.parent[n]
        # A bone the pose does not name keeps its rest relative to its parent.
        d = D.get(n, turn.get(p, Quaternion()) if p is not None else Quaternion())
        turn[n] = d
        g = hips @ d
        parent_g = (hips @ turn[p]) if p is not None else Quaternion()
        rest = r.rest[n]
        local = rest.inverted() @ parent_g.inverted() @ g @ rest
        pb = pose[r.bones[n].name]
        pb.rotation_mode = "QUATERNION"
        pb.rotation_quaternion = local


def bake(r, name, seconds, fn):
    rig = r.rig
    action = bpy.data.actions.new(name)
    rig.animation_data_create()
    rig.animation_data.action = action
    frames = int(round(seconds * FPS))
    prev = {}
    for f in range(frames + 1):
        hips, D = fn(r, f / FPS)
        apply_pose(r, hips, D)
        for n in r.order:
            pb = rig.pose.bones[r.bones[n].name]
            q = pb.rotation_quaternion.copy()
            if n in prev and prev[n].dot(q) < 0:
                q.negate()
                pb.rotation_quaternion = q
            prev[n] = q
            pb.keyframe_insert("rotation_quaternion", frame=f, group=n)
    track = rig.animation_data.nla_tracks.new()
    track.name = name
    strip = track.strips.new(name, 0, action)
    strip.name = name
    rig.animation_data.action = None
    return action


def preview(r, meshes, out_dir):
    os.makedirs(out_dir, exist_ok=True)
    scene = bpy.context.scene
    try:
        scene.render.engine = "BLENDER_WORKBENCH"
    except TypeError:
        pass
    scene.render.resolution_x = 480
    scene.render.resolution_y = 360
    scene.display.shading.light = "STUDIO"
    scene.display.shading.color_type = "TEXTURE"
    cam_data = bpy.data.cameras.new("cam")
    cam = bpy.data.objects.new("cam", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam
    # A water plane at the hips' height (the game puts the swimmer's hips at the surface).
    hips_z = r.head["Hips"].z
    bpy.ops.mesh.primitive_plane_add(size=6, location=(0, 0, hips_z))
    water = bpy.context.active_object
    mat = bpy.data.materials.new("water")
    mat.diffuse_color = (0.2, 0.45, 0.55, 0.45)
    water.data.materials.append(mat)
    scene.display.shading.show_xray = False
    views = {"side": (r.right * 4.2 + r.up * 0.6), "front": (r.fwd * 4.0 + r.up * 1.5), "above": (r.right * 2.2 + r.up * 3.6 - r.fwd * 0.5)}
    rig = r.rig
    for clip in ("swim", "tread"):
        track = rig.animation_data.nla_tracks[clip]
        for t in rig.animation_data.nla_tracks:
            t.mute = t != track
        seconds = SWIM_CYCLE if clip == "swim" else TREAD_CYCLE
        for vname, off in views.items():
            for k in range(4):
                frame = int(round(seconds * FPS * k / 4))
                scene.frame_set(frame)
                target = Vector((0, 0, hips_z)) + (r.up * -0.0)
                cam.location = target + off
                cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
                water.hide_render = vname == "front" and False
                scene.render.filepath = os.path.join(out_dir, "%s_%s_%d.png" % (clip, vname, k))
                bpy.ops.render.render(write_still=True)
    print("PREVIEW", out_dir)


def main():
    clear()
    rig, meshes = load()
    r = Rig(rig)
    print("BONES", len(r.bones), "up", tuple(round(v, 3) for v in r.up), "fwd", tuple(round(v, 3) for v in r.fwd), "right", tuple(round(v, 3) for v in r.right))
    print("HIPS z %.3f, HEAD z %.3f" % (r.head["Hips"].z, r.head.get("Head", Vector()).z))
    bpy.context.scene.render.fps = FPS
    bpy.context.scene.render.fps_base = 1.0
    bake(r, "swim", SWIM_CYCLE, swim_pose)
    bake(r, "tread", TREAD_CYCLE, tread_pose)
    if PREVIEW:
        preview(r, meshes, PREVIEW)
    for t in rig.animation_data.nla_tracks:
        t.mute = False
    for obj in meshes:
        bpy.data.objects.remove(obj, do_unlink=True)
    for obj in list(bpy.context.scene.objects):
        if obj != rig and obj.type != "ARMATURE":
            bpy.data.objects.remove(obj, do_unlink=True)
    rig.name = "Armature"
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
    print("WROTE", OUT, os.path.getsize(OUT))


main()
