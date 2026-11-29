extends SceneTree
## Renders the merged lens mesh of a signal model three times, lit red, amber and green, to see
## the lens shader work (G-770). Self-contained: no autoloads. Not a test.
##
##   godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 --audio-driver Dummy \
##     --resolution 915x412 --script res://tests/tools/signals_lens_probe.gd -- --model=sig5_kerb_sinowatcher [--y=3.2 --d=5] --out=D:/tmp-build/scr/lens.png


func _arg(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name):
			return a.trim_prefix("--%s=" % name)
	return fallback


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var scene := load("res://assets/vehicles/signals/%s.glb" % _arg("model", "sig5_kerb_sinowatcher")) as PackedScene
	if scene == null:
		scene = load("res://assets/real/signals/%s.glb" % _arg("model", "sig5_kerb_sinowatcher")) as PackedScene
	var model := scene.instantiate() as Node3D
	var body := model.find_child("Body", true, false) as MeshInstance3D
	for si in body.mesh.get_surface_count():
		var bmat := body.mesh.surface_get_material(si) as BaseMaterial3D
		if bmat != null and body.mesh.surface_get_arrays(si)[Mesh.ARRAY_COLOR] != null:
			bmat.vertex_color_use_as_albedo = true
	var lens: Array[Mesh] = []
	for k: String in ["LensR", "LensA", "LensG"]:
		lens.append((model.find_child(k, true, false) as MeshInstance3D).mesh)
	var src := FileAccess.get_file_as_string("res://src/vehicles/traffic/signal_heads.gd")
	var code := src.get_slice('LENS_SHADER := """', 1).get_slice('"""', 0)
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for k in 3:
		var arrays := lens[k].surface_get_arrays(0)
		var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var base := verts.size()
		verts.append_array(v)
		for _i in v.size():
			uvs.append(Vector2(float(k), 0.0))
		for i: int in arrays[Mesh.ARRAY_INDEX] as PackedInt32Array:
			indices.append(base + i)
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_INDEX] = indices
	var merged := ArrayMesh.new()
	merged.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var shader := Shader.new()
	shader.code = code
	if _arg("debug", "") == "color":
		shader.code = "shader_type spatial;
render_mode unshaded, cull_disabled;
varying flat vec3 tint;
void vertex() { tint = vec3(COLOR.r, INSTANCE_CUSTOM.x * 0.5, 0.0); }
void fragment() { ALBEDO = tint; }
"
	var mat := ShaderMaterial.new()
	mat.shader = shader
	merged.surface_set_material(0, mat)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = merged
	mm.instance_count = 3
	var bm := MultiMesh.new()
	bm.transform_format = MultiMesh.TRANSFORM_3D
	bm.mesh = body.mesh
	bm.instance_count = 3
	for i in 3:
		var t := Transform3D(Basis.IDENTITY, Vector3(i * 1.2, 0, 0))
		mm.set_instance_transform(i, t)
		mm.set_instance_custom_data(i, Color(float(i), 0, 0, 0))
		bm.set_instance_transform(i, t)
	var a := MultiMeshInstance3D.new()
	a.multimesh = mm
	var b := MultiMeshInstance3D.new()
	b.multimesh = bm
	root.add_child(a)
	root.add_child(b)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 30, 0)
	root.add_child(sun)
	var cam := Camera3D.new()
	root.add_child(cam)
	var hy := float(_arg("y", "3.2"))
	cam.look_at_from_position(Vector3(1.2, hy, float(_arg("d", "5.0"))), Vector3(1.2, hy - 0.1, 0.0))
	cam.make_current()
	for i in 10:
		await process_frame
	await RenderingServer.frame_post_draw
	print("probe ", error_string(root.get_viewport().get_texture().get_image().save_png(_arg("out", "user://lens.png"))))
	quit(0)
