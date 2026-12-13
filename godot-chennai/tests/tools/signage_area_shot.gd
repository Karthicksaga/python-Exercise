extends SceneTree
## Street-level screenshots of the signage at any world point (G-2401): where billboards stand and
## what they say. Needs a display:
##
##     xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-method gl_compatibility \
##       --rendering-driver opengl3 --audio-driver Dummy --resolution 1280x720 \
##       --script res://tests/tools/signage_area_shot.gd -- --x=-1448 --z=8782 --yaw=0 --out=/tmp/a.png
##
## `--yaw` is the compass heading the camera looks along (0 north, 90 east), `--up` its height (m).
## Prints the boards counted in the 4 chunks round the point.

const CITY_PATH := "res://src/game_world/city/city_world.tscn"


func _initialize() -> void:
	_run.call_deferred()


func _arg(name: String, fallback: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--%s=" % name):
			return arg.trim_prefix("--%s=" % name)
	return fallback


func _run() -> void:
	var at := Vector2(float(_arg("x", "-1448")), float(_arg("z", "8782")))
	var yaw := deg_to_rad(float(_arg("yaw", "0")))
	var up := float(_arg("up", "5"))
	var out := _arg("out", "user://signage.png")
	await process_frame
	var source := RegionalWorldSource.new()
	var err := source.open()
	if err != "":
		printerr(err)
		quit(1)
		return
	var city: Node3D = (load(CITY_PATH) as PackedScene).instantiate() as Node3D
	root.add_child(city)
	err = await city.call("setup", source)
	city.call("look_at_world", at, 0.0)
	await city.call("wait_ready_around", at, 200.0, 600)
	var cam := city.get("camera") as Camera3D
	cam.fov = 75.0
	cam.far = 800.0
	var origin := root.get_node("/root/WorldOrigin")
	var dir := Vector2(sin(yaw), -cos(yaw))
	var from: Vector3 = origin.call("to_scene", at, up)
	var to: Vector3 = origin.call("to_scene", at + dir * 60.0, up * 0.6)
	cam.look_at_from_position(from, to)
	for i in 30:
		await process_frame
	root.get_texture().get_image().save_png(out)
	print("signage_area_shot ", at, " yaw=", _arg("yaw", "0"), " ", out)
	quit(0)
