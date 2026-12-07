extends Node
## (Loaded by `hill_shot.gd` once the autoloads are up.) Screenshots of Kurinji Hill: see there.

const CITY_PATH := "res://src/game_world/city/city_world.tscn"


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var view := "aerial"
	var out := "user://hill.png"
	var hour := -1.0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--view="):
			view = arg.trim_prefix("--view=")
		elif arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
		elif arg.begins_with("--hour="):
			hour = float(arg.trim_prefix("--hour="))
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
	# The game's own day, night and lamps (the city scene alone has a stand-in sun and sky).
	var env_wiring := EnvironmentWiring.wire(city as CityWorld)
	city.add_child(env_wiring)
	if hour >= 0.0:
		# The time of day (the game starts at golden hour, 17:45), held there.
		var loop := get_tree().root.get_node("/root/GameLoop")
		(loop.get("clock") as GameClock).hour = hour
		loop.set("clock_running", false)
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
		"foot_road":
			# On the level foot road, looking up it towards the hill (G-899: the city's ground under it).
			var fp := hill.lane_point(60.0, 1)
			var fh := hill.heading_at(60.0)
			eye = fp + Vector3(-fh.x * 12.0, 3.0, -fh.y * 12.0)
			look = fp + Vector3(fh.x * 40.0, 0.5, fh.y * 40.0)
		"meadow", "glade", "goat_slope", "falls_bay_animals", "pad":
			# Close over a herd's zone (G-895).
			var zname := {"falls_bay_animals": "falls_bay", "pad": "view_point"}.get(view, view) as String
			for z in hill.zones:
				if z.name == zname:
					var c := z.centre
					var gy := z.height_at(c)
					eye = Vector3(c.x + 14.0, gy + 5.0, c.y + 16.0)
					look = Vector3(c.x - 2.0, gy + 0.5, c.y - 2.0)
		"viewpoint":
			# Standing at the view point's railing, looking out over the bends and the plain (G-895).
			var sm := hill.summit
			var out_dir := hill.view_dir()
			eye = sm + out_dir * (hill.summit_radius - 0.6) + Vector3(0, 1.7, 0)
			look = sm + out_dir * 420.0 + Vector3(0, -150.0, 0)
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
		if wiring.view != null and wiring.view.is_solid() and wiring.view.is_planted() and wiring.animals != null and wiring.animals.ready_now and i > 240:
			break
	for n in city.get_children():
		if n is CityEnvironment:
			print("hill_shot: view_reach=%.2f fog_density=%.5f" % [(n as CityEnvironment).view_reach, (n as CityEnvironment).environment.fog_density])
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
