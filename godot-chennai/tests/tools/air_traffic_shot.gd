extends SceneTree
## Screenshot of the AI air traffic (decision G-2301): an airliner (and a light aircraft) standing on
## runway 07 as the traffic puts them, from behind and above. Needs a display, as `airport_shot.gd`:
##
##     xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-method gl_compatibility \
##       --rendering-driver opengl3 --audio-driver Dummy --resolution 1280x720 \
##       --script res://tests/tools/air_traffic_shot.gd -- --out=/tmp/shots/air_traffic.png [--low]

const CITY_PATH := "res://src/game_world/city/city_world.tscn"


func _initialize() -> void:
	_run.call_deferred()


func _arg(name: String, fallback: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--%s=" % name):
			return arg.trim_prefix("--%s=" % name)
	return fallback


func _run() -> void:
	var out := _arg("out", "user://air_traffic.png")
	if OS.get_cmdline_user_args().has("--low"):
		QualitySettings.shared().preset = QualitySettings.LOW
	await process_frame
	var source := RegionalWorldSource.new()
	if source.open() != "":
		quit(1)
		return
	var city: Node3D = (load(CITY_PATH) as PackedScene).instantiate() as Node3D
	root.add_child(city)
	await city.call("setup", source)
	var data := AirportRegistry.data()
	var a := data.airport("MAA")
	var rw := data.runway("07", "MAA")
	var th := (rw["end"] as Dictionary)["threshold"] as Vector2
	var hd := float((rw["end"] as Dictionary)["heading_deg"])
	var fwd := AtcAircraft.heading_vector(hd)
	var focus := th + fwd * 300.0
	city.call("look_at_world", focus, 0.0)
	await city.call("wait_ready_around", focus, 150.0, 400)
	var layer: Node3D = city.get("airports") as Node3D
	layer.set("focus", focus)
	layer.call("build_now", "MAA")
	var near := 0 if QualitySettings.shared().preset >= QualitySettings.HIGH else 1
	for t: StringName in [&"airliner", &"light"]:
		var err := await PlaneModel.load_scenes(self, t, near)
		if err != "":
			printerr(err)
			quit(1)
			return
	var surface := AirportSurface.for_airport(a)
	var origin := root.get_node("/root/WorldOrigin")
	var specs: Array = [[&"airliner", 260.0, 0.0], [&"light", 120.0, 14.0]]
	for s: Array in specs:
		var t := s[0] as StringName
		var at := th + fwd * float(s[1]) + Vector2(-fwd.y, fwd.x) * float(s[2])
		var node := Node3D.new()
		node.add_child(PlaneModel.make(t, near, Color(0.86, 0.80, 0.30)))
		city.add_child(node)
		node.position = origin.call("to_scene", at, surface.height(at))
		node.rotation.y = -deg_to_rad(hd)
	var cam := city.get("camera") as Camera3D
	cam.fov = 60.0
	cam.far = 6000.0
	var from: Vector3 = origin.call("to_scene", th + fwd * 215.0 + Vector2(-fwd.y, fwd.x) * 7.0, 8.0)
	var to: Vector3 = origin.call("to_scene", th + fwd * 400.0 + Vector2(-fwd.y, fwd.x) * 3.0, 3.0)
	cam.look_at_from_position(from, to)
	for i in 30:
		await process_frame
	root.get_texture().get_image().save_png(out)
	print("air_traffic_shot %s" % out)
	quit(0)
