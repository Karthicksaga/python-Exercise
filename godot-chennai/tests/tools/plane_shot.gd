extends SceneTree
## The player's aeroplane on its stand at Chennai Airport (G-2310). Needs a display:
##
##     xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-method gl_compatibility \
##       --rendering-driver opengl3 --audio-driver Dummy --resolution 1280x720 \
##       --script res://tests/tools/plane_shot.gd -- --view=stand --out=/tmp/plane.png
## Views: stand (3/4 view, door open), air (the plane 60 m up over the runway, from behind).

const CITY_PATH := "res://src/game_world/city/city_world.tscn"


func _initialize() -> void:
	_run.call_deferred()


func _arg(name: String, fallback: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--%s=" % name):
			return arg.trim_prefix("--%s=" % name)
	return fallback


func _run() -> void:
	var view := _arg("view", "stand")
	var out := _arg("out", "user://plane.png")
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
	var gate := {}
	for g: Dictionary in a["gates"]:
		if str(g["ref"]) == "Bay 95":
			gate = g
	var h := deg_to_rad(float(gate["heading_deg"]))
	var fwd := Vector2(sin(h), -cos(h))
	var at := (gate["pos"] as Vector2) - fwd * (56.0 * 0.5)
	city.call("look_at_world", at, 0.0)
	await city.call("wait_ready_around", at, 150.0, 400)
	var layer: Node3D = city.get("airports") as Node3D
	layer.set("focus", at)
	layer.call("build_now", "MAA")
	var pm: GDScript = load("res://src/vehicles/aircraft/plane_model.gd")
	var err: String = await pm.call("load_scenes", self, &"light", 0)
	print("plane models: ", err)
	var pp: GDScript = load("res://src/vehicles/aircraft/player_plane.gd")
	var plane: Node3D = pp.call("create", &"light", Color(0.92, 0.92, 0.9), 0)
	city.add_child(plane)
	var origin := root.get_node("/root/WorldOrigin")
	var y: float = city.call("drawn_ground_y", origin.call("to_scene", at, 0.0))
	var heading := fposmod(float(gate["heading_deg"]) + 180.0, 360.0)
	var yaw := deg_to_rad(-heading)
	var cam := city.get("camera") as Camera3D
	cam.fov = 60.0
	cam.far = 3000.0
	var from: Vector3
	var to: Vector3
	if view == "stand":
		plane.call("park", origin.call("to_scene_xz", at.x, at.y, y), yaw)
		var door := float(_arg("door", "1"))
		plane.call("open_doors", door > 0.5)
		plane.process_mode = Node.PROCESS_MODE_DISABLED
		plane.set("door_amount", door)
		(plane.get("model") as Node).call("set_door", door)
		var side := deg_to_rad(float(_arg("side", "0")))
		var left := Vector3(-cos(yaw + side), 0.0, sin(yaw + side))
		var dist := float(_arg("dist", "9"))
		from = (origin.call("to_scene_xz", at.x, at.y, y) as Vector3) + left * dist + Vector3(0.0, dist * float(_arg("up", "0.33")), 0.0)
		to = (origin.call("to_scene_xz", at.x, at.y, y) as Vector3) + Vector3(0.0, 1.3, 0.0)
	else:
		var rw := (a["runways"] as Array[Dictionary])[0]
		var c: Vector2 = rw["center"]
		var p: Vector3 = (origin.call("to_scene_xz", c.x, c.y, y) as Vector3) + Vector3(0.0, 60.0, 0.0)
		plane.call("park", p, yaw)
		plane.process_mode = Node.PROCESS_MODE_DISABLED
		(plane.get("flight") as RefCounted).set("on_ground", false)
		from = p + Vector3(sin(yaw), 0.0, cos(yaw)) * 28.0 + Vector3(0.0, 7.0, 0.0)
		to = p
	cam.look_at_from_position(from, to)
	for i in 40:
		await process_frame
	root.get_texture().get_image().save_png(out)
	print("plane_shot ", view, " ", out)
	quit(0)
