extends SceneTree
## What the 22 realistic animals cost to hold (G-677): load time on worker threads, static memory,
## and texture and video memory once each is drawn. Needs a display:
##
##   godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 --audio-driver Dummy \
##     --resolution 640x360 --script res://tests/tools/animals_cost_probe.gd


func _initialize() -> void:
	_run.call_deferred()


func _mem() -> String:
	return "static %.1f MB, textures %.1f MB, video %.1f MB" % [
		Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576.0,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0]


func _run() -> void:
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.position = Vector3(0.0, 2.0, 14.0)
	var light := DirectionalLight3D.new()
	root.add_child(light)
	for i in 30:
		await process_frame
	print("[cost] before: %s" % _mem())
	var from := Time.get_ticks_msec()
	await AnimalModels.preload_all(self)
	print("[cost] loaded 22 in %d ms: %s" % [Time.get_ticks_msec() - from, _mem()])
	var ids := AnimalModels.ids()
	for i in ids.size():
		var model := AnimalModels.instance(ids[i])
		if model == null:
			continue
		model.position = Vector3(float(i % 6) * 2.2 - 5.5, 0.0, -float(i / 6) * 2.5)
		root.add_child(model)
	for i in 60:
		await process_frame
	print("[cost] all drawn: %s" % _mem())
	quit(0)
