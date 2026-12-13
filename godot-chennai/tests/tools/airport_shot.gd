extends SceneTree
## Screenshots of the airfields (decision G-2102): the runway from its threshold, the terminal's
## stands with the parked aircraft, the tower, an overview, by day and by night. Needs a display:
##
##     xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-method gl_compatibility \
##       --rendering-driver opengl3 --audio-driver Dummy --resolution 1280x720 \
##       --script res://tests/tools/airport_shot.gd -- --view=runway --out=/tmp/shots/runway.png
##
## Views: runway (from the 07 threshold, 4 m up), runway_far (from 800 m before it, 25 m up: the
## approach lights), apron (Terminal 1's stands with the parked aircraft), tower (the control tower
## and the terminal from the apron), overview (700 m up, looking down on the airfield), taxiways
## (a junction low). `--night` turns the night up and the sun down. `--ident=NN` picks the runway end
## for `runway`/`runway_far` (default 07), `--airport=ID` another airfield (MAA, TBM, CHV),
## `--low` builds the phone's cheap level. Prints one line with the draw calls and triangles.

const CITY_PATH := "res://src/game_world/city/city_world.tscn"


func _initialize() -> void:
	_run.call_deferred()


func _arg(name: String, fallback: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--%s=" % name):
			return arg.trim_prefix("--%s=" % name)
	return fallback


func _run() -> void:
	var view := _arg("view", "runway")
	var out := _arg("out", "user://airport.png")
	var airport_id := _arg("airport", "MAA")
	var ident := _arg("ident", "07")
	var night := OS.get_cmdline_user_args().has("--night")
	if OS.get_cmdline_user_args().has("--low"):
		QualitySettings.shared().preset = QualitySettings.LOW
	await process_frame
	var source := RegionalWorldSource.new()
	var err := source.open()
	if err != "":
		printerr(err)
		quit(1)
		return
	var city: Node3D = (load(CITY_PATH) as PackedScene).instantiate() as Node3D
	root.add_child(city)
	print("shot: setup")
	err = await city.call("setup", source)
	print("shot: setup done ", err)
	var data := AirportRegistry.data()
	var a := data.airport(airport_id)
	var rw := data.runway(ident, airport_id)
	var cam_world := Vector2.ZERO
	var cam_y := 4.0
	var look_world := Vector2.ZERO
	var look_y := 2.0
	var fov := 70.0
	var focus := (a["bounds"] as Rect2).get_center()
	match view:
		"runway":
			var th := (rw["end"] as Dictionary)["threshold"] as Vector2
			var din := (rw["dir"] as Vector2) * (1.0 if (rw["ends"] as Array[Dictionary])[0] == rw["end"] else -1.0)
			cam_world = th + din * 4.0
			look_world = th + din * 400.0
			focus = th
		"runway_far":
			var th := (rw["end"] as Dictionary)["threshold"] as Vector2
			var din := (rw["dir"] as Vector2) * (1.0 if (rw["ends"] as Array[Dictionary])[0] == rw["end"] else -1.0)
			cam_world = th - din * 420.0
			cam_y = 40.0
			look_world = th + din * 250.0
			look_y = 0.0
			focus = th
		"apron":
			var g := (a["gates"] as Array[Dictionary])[0]
			for gate: Dictionary in a["gates"]:
				if gate["ref"] == "103A":
					g = gate
			var gp := g["pos"] as Vector2
			var h := deg_to_rad(float(g["heading_deg"]))
			var fwd := Vector2(sin(h), -cos(h))
			cam_world = gp - fwd * 110.0 + Vector2(-fwd.y, fwd.x) * 60.0
			cam_y = 9.0
			look_world = gp - fwd * 20.0
			look_y = 4.0
			focus = gp
		"tower":
			var tp := (a["tower"] as Dictionary)["pos"] as Vector2
			# From the runway side, 130 m out, so the terminal does not stand in the way.
			var nearest := (a["runways"] as Array[Dictionary])[0]["center"] as Vector2
			cam_world = tp + (nearest - tp).normalized() * 130.0
			cam_y = 14.0
			look_world = tp
			look_y = 20.0
			focus = tp
		"overview":
			var c := (a["bounds"] as Rect2).get_center()
			cam_world = c + Vector2(0, 1700)
			cam_y = 1500.0
			look_world = c
			look_y = 0.0
			fov = 55.0
			focus = c
		"taxiways":
			var t := (a["taxiways"] as Array[Dictionary])[10]
			var pts := t["points"] as Array[Vector2]
			cam_world = pts[0] + Vector2(-20, 20)
			cam_y = 3.0
			look_world = pts[pts.size() / 2]
			look_y = 0.0
			focus = pts[0]
	city.call("look_at_world", focus, 0.0)
	print("shot: waiting for chunks")
	await city.call("wait_ready_around", focus, 150.0, 400)
	print("shot: chunks ready")
	var layer: Node3D = city.get("airports") as Node3D
	layer.set("focus", focus)
	layer.call("build_now", airport_id)
	var scenery: Node3D = (load("res://src/game_engine/transport_scenery/transport_scenery.gd") as GDScript).call("make", city) as Node3D
	city.add_child(scenery)
	scenery.set("focus", focus)
	if night:
		RenderingServer.global_shader_parameter_set(&"city_night", 1.0)
		for n: Node in root.find_children("*", "DirectionalLight3D", true, false):
			(n as DirectionalLight3D).light_energy *= 0.04
		for n: Node in root.find_children("*", "WorldEnvironment", true, false):
			var env := (n as WorldEnvironment).environment
			if env != null:
				env.ambient_light_energy *= 0.08
				env.background_energy_multiplier *= 0.05
	var cam := city.get("camera") as Camera3D
	cam.fov = fov
	cam.far = 6000.0
	var origin := root.get_node("/root/WorldOrigin")
	var from: Vector3 = origin.call("to_scene", cam_world, cam_y)
	var to: Vector3 = origin.call("to_scene", look_world, look_y)
	cam.look_at_from_position(from, to)
	for i in 30:
		await process_frame
	var draws := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var prims := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	root.get_texture().get_image().save_png(out)
	var stats := ((layer.get("views") as Dictionary)[airport_id] as Node3D).get_meta(&"stats") as Dictionary
	print("airport_shot %s %s night=%s draw_calls=%d primitives=%d stats=%s %s" % [airport_id, view, night, draws, prims, stats, out])
	quit(0)
