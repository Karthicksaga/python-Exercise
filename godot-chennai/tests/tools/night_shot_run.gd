extends Node
## The body of `night_shot.gd` (a Node, loaded once the autoloads exist).

const MAIN := "res://src/app/main.tscn"

## id: focus (world x, z), heading yaw (0 looks north, +left), camera back, up; the place.
const SPOTS: Dictionary = {
	"arterial": [Vector2(6596.8, 455.5), 2.05, 8.0, 3.2, "EVR Periyar Salai (lit arterial)"],
	"lane": [Vector2(1993.6, 5378.0), -1.86, 7.0, 2.8, "Natesan Street, T. Nagar (street with no poles)"],
	"narrow": [Vector2(1913.3, 5488.8), 2.91, 6.0, 2.6, "Thukkaram 1st Street (3.5 m lane)"],
	"shop": [Vector2(2212.2, 5357.7), 1.28, 6.0, 2.6, "Ranganathan Street, T. Nagar (shop street, densest)"],
	"shop0": [Vector2(2242.0, 5366.8), 1.28, 7.0, 2.8, "Ranganathan Street, the benchmark's market camera"],
	"golden": [Vector2(2212.2, 5357.7), 1.28, 6.0, 2.6, "Ranganathan Street at golden hour"],
	"dusk": [Vector2(2212.2, 5357.7), 1.28, 6.0, 2.6, "Ranganathan Street at 19:15 (the tone-map switch)"],
}


func _ready() -> void:
	_run.call_deferred()


func _arg(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name):
			return a.trim_prefix("--%s=" % name)
	return fallback


func _run() -> void:
	var out := _arg("out", "user://night")
	var ids := _arg("spots", "arterial,lane,narrow,shop").split(",", false)
	var frames := int(_arg("frames", "600"))
	var settle := int(_arg("settle", "240"))
	var hour := float(_arg("hour", "21"))
	var rain := not OS.get_cmdline_user_args().has("--dry")
	await get_tree().process_frame
	var main: Main = (load(MAIN) as PackedScene).instantiate() as Main
	get_tree().root.add_child(main)
	for i in 60 * 900:
		if main.state == &"title":
			break
		await get_tree().physics_frame
	main.call("play")
	for i in 60 * 900:
		if main.state == &"play" and not main.loading.visible:
			break
		await get_tree().physics_frame
	print("night_shot: playing")
	var preset_arg := _arg("preset", "")
	if preset_arg != "" and main.perf != null:
		var p: int = {"low": QualitySettings.LOW, "medium": QualitySettings.MEDIUM, "high": QualitySettings.HIGH}.get(preset_arg, QualitySettings.HIGH)
		main.perf.settings.hold_preset(p)
	var env := _environment(main)
	var clock := GameLoop.clock
	var weather := Weather
	clock.hours_per_second = 0.0
	weather.set_raining(rain, true, false)
	main.call(&"_set_controls", false)
	main.rig.process_mode = Node.PROCESS_MODE_DISABLED
	var camera := Camera3D.new()
	camera.name = "NightShotCamera"
	main.world.add_child(camera)
	var source := main.rig.camera.camera
	camera.far = source.far
	camera.near = source.near
	camera.fov = source.fov
	camera.make_current()
	var vp := get_tree().root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	for id in ids:
		var spot: Array = SPOTS[id]
		var focus: Vector2 = spot[0]
		var yaw: float = spot[1]
		var dir := Vector2(-sin(yaw), -cos(yaw))
		clock.hour = 17.75 if id == "golden" else (19.25 if id == "dusk" else hour)
		weather.set_raining(rain and id != "golden" and id != "dusk", true, false)
		WorldOrigin.recentre(focus.x, focus.y)
		main.rig.body.respawn(WorldOrigin.to_scene(focus, 0.05), yaw)
		var eye := focus - dir * float(spot[2])
		camera.global_position = WorldOrigin.to_scene(eye, float(spot[3]))
		camera.look_at(WorldOrigin.to_scene(focus + dir * 8.0, 1.4), Vector3.UP)
		await main.world.wait_ready_around(focus, -1.0, 60 * 120)
		var tone := _arg("tonemap", "")
		for i in settle:
			await get_tree().physics_frame
			if tone != "" and env != null:
				env.environment.tonemap_mode = Environment.TONE_MAPPER_AGX if tone == "agx" else Environment.TONE_MAPPER_ACES
		var gain := _arg("gain", "")
		if gain != "":
			main.world.materials.ground.set_shader_parameter(&"lamp_gain", float(gain))
			main.world.materials.walls.set_shader_parameter(&"lamp_gain", float(gain))
		await get_tree().process_frame
		await get_tree().process_frame
		var b := main.world.streamer.build_of(main.world.source.cell_at(focus))
		if b != null:
			print("NIGHT_CELL %s lamps %d fill %s baked ground %s walls %s shops %d pack %s" % [id, b.lamp_points.size(), str(b.detail.get("lamp_fill", "-")), str(b.detail.get("lamp_baked_ground", "-")), str(b.detail.get("lamp_baked_walls", "-")), b.shop_lights.size(), str(b.detail.get("pack100_replaced", 0))])
		var path := "%s_%s.png" % [out, id]
		var image := get_tree().root.get_texture().get_image()
		image.save_png(path)
		# Measure: no vsync, no cap.
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		var cap := Engine.max_fps
		Engine.max_fps = 0
		await get_tree().process_frame
		var times := PackedFloat32Array()
		var gpu := 0.0
		var cpu := 0.0
		var last := Time.get_ticks_usec()
		for i in frames:
			await get_tree().process_frame
			var now := Time.get_ticks_usec()
			times.append((now - last) / 1000.0)
			last = now
			gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
			cpu += RenderingServer.viewport_get_measured_render_time_cpu(vp)
		Engine.max_fps = cap
		var sorted := times.duplicate()
		sorted.sort()
		var mean := 0.0
		for t in times:
			mean += t
		mean /= maxf(1.0, times.size())
		var lights := env.street_lights if env != null else null
		var row := {
			"spot": id, "place": spot[4], "hour": clock.hour, "rain": weather.rain_level(),
			"preset": main.perf.settings.preset_name() if main.perf != null else "?",
			"frames": frames, "mean_ms": snappedf(mean, 0.01), "p95_ms": snappedf(sorted[int(sorted.size() * 0.95)], 0.01),
			"gpu_ms": snappedf(gpu / frames, 0.01), "render_cpu_ms": snappedf(cpu / frames, 0.01),
			"draws": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			"primitives": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
			"lamps": lights.lamps.size() if lights != null else -1, "lit": lights.lit_lights() if lights != null else -1,
			"tonemap": env.environment.tonemap_mode if env != null else -1,
			"shot": path, "gpu_name": RenderingServer.get_video_adapter_name(),
		}
		print("NIGHT_SHOT " + JSON.stringify(row))
	get_tree().quit(0)


func _environment(main: Main) -> CityEnvironment:
	for n in main.world.find_children("CityEnvironment", "", true, false):
		return n as CityEnvironment
	return null
