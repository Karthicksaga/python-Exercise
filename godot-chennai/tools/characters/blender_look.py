"""Front, side and back pictures of cast members in command-line Blender, standing and at the walk's and the
run's longest step (the clips in each GLB), to look at clothes before and after a mend (owner, 12 Dec 2026:
design and look in Blender).

    blender -b --factory-startup --python tools/characters/blender_look.py -- --out=<folder> --ids=homemaker,...
        [--files=a.glb,b.glb] [--tag=before]

Writes <out>/<id>_<tag>.png: rows standing, walking, running; columns front, left side, back. Workbench render,
textures shown. Changes nothing in the repository.
"""
import json
import math
import os
import sys

import bpy
from mathutils import Vector

HERE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "people")
SIZE = 360


def args():
    a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    return {k[2:]: v for k, _, v in (x.partition("=") for x in a)}


def clear():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    for coll in (bpy.data.meshes, bpy.data.armatures, bpy.data.actions, bpy.data.materials, bpy.data.images):
        for x in list(coll):
            if x.users == 0:
                coll.remove(x)


def setup():
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.display.shading.light = "STUDIO"
    sc.display.shading.color_type = "TEXTURE"
    sc.display.shading.show_backface_culling = True
    sc.render.resolution_x = SIZE
    sc.render.resolution_y = int(SIZE * 1.6)
    sc.render.film_transparent = False


def camera(yaw, centre, height):
    cam = bpy.data.objects.get("LookCam")
    if cam is None:
        cam = bpy.data.objects.new("LookCam", bpy.data.cameras.new("LookCam"))
        bpy.context.scene.collection.objects.link(cam)
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = height * 1.12
    # glTF -Z forward becomes Blender +Y: the person faces -Y in Blender.
    d = Vector((math.sin(yaw), -math.cos(yaw), 0.0))
    cam.location = centre + d * 6.0
    cam.rotation_euler = (math.pi / 2, 0.0, yaw)
    bpy.context.scene.camera = cam


def pose(arm, clip, share):
    if arm is None or arm.animation_data is None:
        return
    act = next((a for a in bpy.data.actions if a.name.split("|")[-1].split("_")[0] == clip or a.name == clip or a.name.endswith("|" + clip)), None)
    if act is None:
        act = next((a for a in bpy.data.actions if clip in a.name), None)
    if act is None:
        return
    arm.animation_data.action = act
    lo, hi = act.frame_range
    bpy.context.scene.frame_set(int(lo + (hi - lo) * share))


def main():
    a = args()
    out = a.get("out", "look")
    tag = a.get("tag", "now")
    os.makedirs(out, exist_ok=True)
    people = json.load(open(os.path.join(HERE, "people.json"), encoding="utf8"))["people"]
    files = {e["id"]: os.path.join(HERE, os.path.basename(e["file"])) for e in people}
    ids = a.get("ids", "").split(",")
    given = a.get("files", "").split(",") if a.get("files") else []
    setup()
    for n, pid in enumerate(ids):
        clear()
        path = given[n] if n < len(given) else files[pid]
        bpy.ops.import_scene.gltf(filepath=path)
        arm = next((o for o in bpy.data.objects if o.type == "ARMATURE"), None)
        for o in bpy.data.objects:
            if o.type == "MESH" and o.name.endswith("LOD1"):
                o.hide_render = True
        tiles = []
        for row, (clip, share) in enumerate((("idle", 0.0), ("walk", 0.25), ("run", 0.25))):
            pose(arm, clip, share)
            height = 1.9
            centre = Vector((0.0, 0.0, 0.92))
            for col, yaw in enumerate((0.0, math.pi / 2, math.pi)):
                camera(yaw, centre, height)
                f = os.path.join(out, "_tile_%d_%d.png" % (row, col))
                bpy.context.scene.render.filepath = f
                bpy.ops.render.render(write_still=True)
                tiles.append(f)
        # One picture: rows of three.
        imgs = [bpy.data.images.load(f) for f in tiles]
        w, h = imgs[0].size
        sheet = bpy.data.images.new("sheet", w * 3, h * 3)
        px = [0.0] * (w * 3 * h * 3 * 4)
        for i, im in enumerate(imgs):
            row, col = divmod(i, 3)
            src = list(im.pixels)
            for y in range(h):
                ty = (2 - row) * h + y
                o = (ty * w * 3 + col * w) * 4
                px[o:o + w * 4] = src[y * w * 4:(y + 1) * w * 4]
        sheet.pixels = px
        sheet.filepath_raw = os.path.join(out, "%s_%s.png" % (pid, tag))
        sheet.file_format = "PNG"
        sheet.save()
        for f in tiles:
            os.remove(f)
        print("look:", sheet.filepath_raw, flush=True)


main()
