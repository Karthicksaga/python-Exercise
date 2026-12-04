extends Node
## (Loaded by `hill_shot.gd` once the autoloads are up.) Screenshots of Kurinji Hill: see there.

const CITY_PATH := "res://src/game_world/city/city_world.tscn"


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var view := "aerial"
	var out := "user://hill.png"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--view="):
			view = arg.trim_prefix("--view=")
		elif arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
	await get_tree().process_frame
	var source := RegionalWorldSource.new()
	var err := source.open()
	if err != "":
		printerr(err)
		get_tree().quit(1)
		return
	var hill := HillData.load_file()
	var city: Node = (load(CITY_PATH) as PackedScene).instantiate()
	get_tree().root.add_child(city)
	err = await city.call("setup", source)
	# Camera place (local hill metres) and where it looks.
	var eye := Vector3.ZERO
	var look := Vector3.ZERO
	match view:
		"aerial":
			eye = Vector3(520, 260, 980)
			look = Vector3(-20, 140, 120)
		"bends":
			var c: Vector2 = hill.hairpins[6]["centre"]
			eye = Vector3(c.x - 150, float(hill.hairpins[6]["y"]) + 95, c.y + 150)
			look = Vector3(c.x + 20, float(hill.hairpins[6]["y"]) - 5, c.y - 20)
		"road":
			var s := 2050.0
			var p := hill.lane_point(s, 1)
			var h := hill.heading_at(s)
			eye = p + Vector3(-h.x * 16.0, 4.0, -h.y * 16.0)
			look = p + Vector3(h.x * 30.0, 1.5, h.y * 30.0)
		"foot":
			var j := hill.point_at(40.0)
			eye = j + Vector3(40, 3.0, 60)
			look = Vector3(0, 150, 50)
		"top":
			# From the view point down over the upper bends to the plain.
			var c12: Vector2 = hill.hairpins[11]["centre"]
			eye = hill.summit + Vector3(0, 3.0, 0)
			look = Vector3(c12.x, float(hill.hairpins[11]["y"]) - 20.0, c12.y + 60.0)
		"falls":
			# From the bench by the pool, looking at the falls.
			var lip := hill.falls_lip
			eye = Vector3(hill.falls_relax.x - 6.0, hill.falls_relax.y + 1.7, hill.falls_relax.z + 9.0)
			look = Vector3(lip.x, hill.falls_water_y + hill.falls_drop * 0.45, lip.z)
		"falls_bay":
			# Driving in: from the hairpin over the bay to the pool and the falls.
			var lp := hill.falls_lip
			eye = Vector3(hill.falls_board.x - 26.0, hill.falls_floor_y + 3.5, hill.falls_board.z + 2.0)
			look = Vector3(lp.x, hill.falls_water_y + 6.0, lp.z + 6.0)
		"upper":
			# Close over an upper hairpin (the far legs' road and paint up close).
			var c11: Vector2 = hill.hairpins[10]["centre"]
			eye = Vector3(c11.x - 45, float(hill.hairpins[10]["y"]) + 30, c11.y + 45)
			look = Vector3(c11.x, float(hill.hairpins[10]["y"]), c11.y)
	var world_eye := hill.to_world(Vector2(eye.x, eye.z))
	city.call("look_at_world", world_eye, 0.0, 9.0, 3.0)
	var streamer: Node = city.get("streamer")
	print("hill_shot: streaming")
	streamer.call("fill_now")
	var ready: bool = await city.call("wait_ready_around", world_eye)
	print("hill_shot: city ready=%s" % ready)
	# The hill and its traffic, as the game wires them, following a stand-in body at the eye.
	var body := Node3D.new()
	city.add_child(body)
	var wo := get_tree().root.get_node("/root/WorldOrigin")
	body.global_position = wo.call("to_scene", world_eye, eye.y)
	var wiring := HillWiring.make(city, body, hill)
	city.add_child(wiring)
	for i in 600:
		await get_tree().physics_frame
		if wiring.view != null and wiring.view.is_solid() and wiring.view.is_planted() and i > 240:
			break
	print("hill_shot: hill solid=%s" % (wiring.view != null and wiring.view.is_solid()))
	# --clear: thin the city's haze for the far views (the game keeps it).
	if OS.get_cmdline_user_args().has("--clear"):
		for n in get_tree().root.find_children("*", "WorldEnvironment", true, false):
			var env := (n as WorldEnvironment).environment
			if env != null:
				env.fog_density *= 0.08
				env.fog_aerial_perspective = 0.0
				env.volumetric_fog_enabled = false
	var cam := get_tree().root.get_viewport().get_camera_3d()
	var origin: Vector3 = wo.call("to_scene", hill.origin, 0.0)
	cam.far = 6000.0
	cam.global_position = origin + eye
	cam.look_at(origin + look, Vector3.UP)
	cam.set_process(false)
	cam.set_physics_process(false)
	for i in 30:
		await get_tree().process_frame
		cam.global_position = origin + eye
		cam.look_at(origin + look, Vector3.UP)
	var draws := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var prims := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	get_tree().root.get_texture().get_image().save_png(out)
	print("hill_shot %s solid=%s draw_calls=%d primitives=%d %s" % [view, wiring.view != null and wiring.view.is_solid(), draws, prims, out])
	get_tree().quit(0)
