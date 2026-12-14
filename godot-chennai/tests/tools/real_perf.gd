extends SceneTree
## Frame-time check for built GLBs: N copies in a grid in front of the camera, then 600 frames
## measured. Not a test (numbers depend on the PC); prints one line "REAL_PERF {json}".
##
##   APPDATA=$(mktemp -d -p D:/tmp-build) timeout 300 godot --path . --rendering-method gl_compatibility \
##     --rendering-driver opengl3 --audio-driver Dummy --resolution 1280x720 \
##     --script res://tests/tools/real_perf.gd -- \
##     --glbs=D:/tmp-build/real/L1/goods_mini.glb,res://assets/animals/real/street_dog.glb --count=100
##
## --glbs     comma-separated GLB paths (absolute or res://), loaded at run time with GLTFDocument (no
##            import, no import lock). With several, copies cycle through them (a mixed set).
## --count    total copies (default 100). --frames (default 600), --warmup (default 60 frames, not counted).
## --spacing  metres between grid cells (default: the largest model's footprint + 1 m).
## Copies share their meshes and materials (duplicate()), as instanced scenes do in the game.
## VSync is turned off so the frame time is the real cost. The camera looks down the grid from
## behind and above, so near copies show LOD0 and far ones fill the view.
## JSON: mean_ms, p95_ms, max_ms, fps_mean, draw_calls / objects / primitives in the last frame
## (RenderingServer info), renderer, gpu, copies, triangles_per_copy.


func _initialize() -> void:
	_run.call_deferred()


func _arg(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name):
			return a.trim_prefix("--%s=" % name)
	return fallback


func _abs(path: String) -> String:
	return ProjectSettings.globalize_path(path) if path.begins_with("res://") else path


func _run() -> void:
	await process_frame
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var paths := _arg("glbs", "res://assets/animals/real/street_dog.glb").split(",", false)
	var count := int(_arg("count", "100"))
	var frames := int(_arg("frames", "600"))
	var warmup := int(_arg("warmup", "60"))
	var scene := Node3D.new()
	root.add_child(scene)
	_environment(scene)
	var protos: Array[Node3D] = []
	var tris: Array[int] = []
	var footprint := 1.0
	for p in paths:
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		if doc.append_from_file(_abs(p), state) != OK:
			push_error("cannot load " + p)
			quit(1)
			return
		var proto := doc.generate_scene(state) as Node3D
		protos.append(proto)
		var info := _measure(proto)
		tris.append(int(info["triangles"]))
		footprint = maxf(footprint, float(info["footprint"]))
	var spacing := float(_arg("spacing", str(footprint + 1.0)))
	var side := ceili(sqrt(float(count)))
	for i in count:
		var copy := protos[i % protos.size()].duplicate() as Node3D
		copy.position = Vector3((float(i % side) - float(side - 1) * 0.5) * spacing, 0.0, -float(floori(i / float(side))) * spacing)
		copy.rotation.y = float(i * 37 % 360) * PI / 180.0
		scene.add_child(copy)
	var cam := Camera3D.new()
	cam.fov = 60.0
	cam.far = 4000.0
	scene.add_child(cam)
	var depth := float(side) * spacing
	cam.look_at_from_position(Vector3(0.0, maxf(4.0, depth * 0.35), spacing * 1.5), Vector3(0.0, 0.0, -depth * 0.45), Vector3.UP)
	cam.current = true
	for f in warmup:
		await process_frame
	var times: Array[float] = []
	var last := Time.get_ticks_usec()
	for f in frames:
		await process_frame
		var now := Time.get_ticks_usec()
		times.append(float(now - last) / 1000.0)
		last = now
	var sorted_times := times.duplicate()
	sorted_times.sort()
	var total := 0.0
	for t in times:
		total += t
	var mean := total / float(times.size())
	var p95: float = sorted_times[mini(sorted_times.size() - 1, floori(sorted_times.size() * 0.95))]
	var tri_sum := 0
	for i in count:
		tri_sum += tris[i % tris.size()]
	print("REAL_PERF ", JSON.stringify({
		"glbs": paths, "copies": count, "triangles_per_copy": tris, "triangles_total": tri_sum,
		"frames": frames, "mean_ms": snappedf(mean, 0.01), "p95_ms": snappedf(p95, 0.01),
		"max_ms": snappedf(float(sorted_times[sorted_times.size() - 1]), 0.01), "fps_mean": snappedf(1000.0 / mean, 0.1),
		"draw_calls": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		"objects": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
		"primitives": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
		"renderer": RenderingServer.get_current_rendering_method(), "driver": RenderingServer.get_current_rendering_driver_name(),
		"gpu": RenderingServer.get_video_adapter_name(), "resolution": [root.get_viewport().get_visible_rect().size.x, root.get_viewport().get_visible_rect().size.y],
	}))
	for proto in protos:
		proto.free()
	scene.queue_free()
	await process_frame
	quit(0)


func _measure(node: Node) -> Dictionary:
	var triangles := 0
	var box := AABB()
	var first := true
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var arrays := mi.mesh.surface_get_arrays(s)
			var idx := arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
			var verts := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
			triangles += floori(idx.size() / 3.0) if idx.size() > 0 else floori(verts.size() / 3.0)
		var b := mi.transform * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return {"triangles": triangles, "footprint": minf(maxf(box.size.x, box.size.z), 60.0)}


func _environment(scene: Node3D) -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35.0, -140.0, 0.0)
	sun.light_color = Color(1.0, 0.9, 0.76)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 80.0
	scene.add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(2000, 2000)
	ground.mesh = pm
	scene.add_child(ground)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.6, 0.72, 0.85)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.72, 0.75)
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	var we := WorldEnvironment.new()
	we.environment = env
	scene.add_child(we)
