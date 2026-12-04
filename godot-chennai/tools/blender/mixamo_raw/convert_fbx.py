import bpy, os, glob

raw_dir = os.path.abspath("tools/blender/mixamo_raw")
for fbx in sorted(glob.glob(os.path.join(raw_dir, "*.fbx"))):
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
