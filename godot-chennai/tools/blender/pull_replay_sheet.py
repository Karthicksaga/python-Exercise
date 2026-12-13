"""Contact sheet of the replayed pulls (pull_replay_run --sheet): per vehicle one row, the worst counted
frame of the driver and of the carjacker (first steal), each from the door side and from above. The vehicle
is its drawn triangles as the game measured them (door leaves in that step's pose); the driver's bones are
red, the carjacker's blue, the bone that counted yellow. Rows top to bottom in the order of the REPLAY lines.
"""
import os

import numpy as np
from mathutils import Matrix, Vector

import pull_game_replay as pr


def _mesh(bpy, name, flat, mat, colour):
    v = np.array(flat, dtype=float).reshape(-1, 3)
    me = bpy.data.meshes.new(name)
    verts = [tuple(mat @ Vector(p)) for p in v]
    me.from_pydata(verts, [], [(i, i + 1, i + 2) for i in range(0, len(verts) - 2, 3)])
    o = bpy.data.objects.new(name, me)
    m = bpy.data.materials.new(name)
    m.diffuse_color = colour
    me.materials.append(m)
    bpy.context.scene.collection.objects.link(o)
    return o


def _sticks(bpy, name, J, colour, hot):
    import bmesh
    objs = []
    for i, (a, b) in enumerate(pr.LIMBS):
        pa, pb = J[a], J[b]
        d = pb - pa
        if d.length < 1e-4:
            continue
        bm = bmesh.new()
        bmesh.ops.create_cone(bm, cap_ends=True, segments=8, radius1=0.035, radius2=0.035, depth=d.length)
        me = bpy.data.meshes.new(name)
        bm.to_mesh(me)
        bm.free()
        o = bpy.data.objects.new(name, me)
        rot = Vector((0, 0, 1)).rotation_difference(d.normalized()).to_matrix().to_4x4()
        o.matrix_world = Matrix.Translation((pa + pb) / 2) @ rot
        m = bpy.data.materials.new(name)
        m.diffuse_color = (1, 0.9, 0.1, 1) if i in hot else colour
        me.materials.append(m)
        bpy.context.scene.collection.objects.link(o)
        objs.append(o)
    return objs


def sheet(rows, out_dir):
    import bpy
    scn = bpy.context.scene
    scn.render.engine = "BLENDER_WORKBENCH"
    scn.display.shading.light = "STUDIO"
    scn.display.shading.color_type = "MATERIAL"
    scn.render.resolution_x, scn.render.resolution_y = 420, 420
    cd = bpy.data.cameras.new("rc")
    cd.type = "ORTHO"
    cam = bpy.data.objects.new("rc", cd)
    scn.collection.objects.link(cam)
    scn.camera = cam
    # Y-up game frame to Blender's Z-up.
    up = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
    lines = []
    tiles = []
    for vid, r in rows.items():
        rep = r["steals"][0]
        st, res, frames = rep["steal"], rep["res"], rep["frames"]
        s = pr.Steal(st)
        row = []
        for who in ("driver", "player"):
            worst = res[who]["worst"]
            if worst is None:
                # nothing counted: the middle of the drag
                cand = [f for f in frames if f[0] == who and abs(float(f[2]["t"]) - 2.3) < 0.02] or [f for f in frames if f[0] == who]
                t = float(cand[0][2]["t"]) if cand else 2.3
            else:
                t = worst[0]
            pick = {}
            for w, J, rw in frames:
                if abs(float(rw["t"]) - t) < 1e-4 and w not in pick:
                    pick[w] = (J, rw)
            if who not in pick:
                continue
            objs = [_mesh(bpy, "shell", st["shell"], up, (0.62, 0.62, 0.6, 1))]
            leaf_x = pick[who][1]["leaf_x"]
            for i, flat in enumerate(st["leaves"]):
                if i < len(leaf_x):
                    objs.append(_mesh(bpy, "leaf", flat, up @ pr.xf(leaf_x[i]), (0.45, 0.55, 0.7, 1)))
            for w, (J, rw) in pick.items():
                hot = set()
                if w == who:
                    hot = {i for i, (a, b) in enumerate(pr.LIMBS) if s.depth(J[a], J[b], rw["leaf_x"]) > pr.THROUGH}
                objs += _sticks(bpy, "b", [up @ p for p in J], (0.85, 0.15, 0.1, 1) if w == "driver" else (0.1, 0.3, 0.9, 1), hot)
            Jw = [up @ p for p in pick[who][0]]
            centre = Jw[0]
            side = 1.0 if centre.x > 0 else -1.0
            for view in ("side", "top"):
                if view == "side":
                    cd.ortho_scale = 2.6
                    cam.location = centre + Vector((side * 6, 0, 0.1))
                    cam.rotation_euler = Vector((-side, 0, 0)).to_track_quat("-Z", "Y").to_euler()
                else:
                    cd.ortho_scale = 2.6
                    cam.location = centre + Vector((0, 0, 6))
                    cam.rotation_euler = Vector((0, 0.0001, -1)).to_track_quat("-Z", "Y").to_euler()
                path = os.path.join(out_dir, "_rtile.png")
                scn.render.filepath = path
                bpy.ops.render.render(write_still=True)
                img = bpy.data.images.load(path)
                row.append(np.array(img.pixels[:]).reshape(img.size[1], img.size[0], 4))
                bpy.data.images.remove(img)
            for o in objs:
                bpy.data.objects.remove(o, do_unlink=True)
            lines.append("%s %s t=%.2f %s %d frames" % (vid, who, t, res[who]["what"], res[who]["frames"]))
        while len(row) < 4:
            row.append(np.ones((420, 420, 4)))
        tiles.append(np.concatenate(row, axis=1))
    out = []
    for k in range(0, len(tiles), 7):
        part = tiles[k:k + 7]
        img = np.concatenate(part[::-1], axis=0)
        im = bpy.data.images.new("replay", img.shape[1], img.shape[0])
        im.pixels = img.ravel()
        im.filepath_raw = os.path.join(out_dir, "replay_sheet_%d.png" % (k // 7))
        im.file_format = "PNG"
        im.save()
        out.append(im.filepath_raw)
    for ln in lines:
        print("SHEETROW", ln)
    for p in out:
        print("SHEET", p)
