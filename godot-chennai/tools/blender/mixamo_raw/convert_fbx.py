import bpy, os, glob, sys

# Optional: `-- <folder> [name ...]` converts the FBX files of another folder (raws kept outside the
# repository, 7 Dec 2026), only the names given when any.
args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
raw_dir = os.path.abspath(args[0] if args else "tools/blender/mixamo_raw")
only = set(args[1:])
for fbx in sorted(glob.glob(os.path.join(raw_dir, "*.fbx"))):
    if only and os.path.splitext(os.path.basename(fbx))[0] not in only:
        continue
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.fbx(filepath=fbx)
    arm = [o for o in bpy.data.objects if o.type == "ARMATURE"][0]
    act = arm.animation_data.action
    name = os.path.splitext(os.path.basename(fbx))[0]
    act.name = name
    t0, t1 = act.frame_range
    dur = (t1 - t0) / bpy.context.scene.render.fps
    out = os.path.join(raw_dir, name + ".glb")
    bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_yup=True)
    print(f"{name}: frames={t0:.0f}..{t1:.0f} fps={bpy.context.scene.render.fps} dur={dur:.3f}s")
