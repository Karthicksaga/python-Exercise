extends SceneTree
## Real-game screenshots of the redesigned controls (G-575): the whole game (`main.tscn`), PLAY,
## then the on-foot HUD, GET IN offered beside a parked vehicle, and the driving HUD (gas held,
## steering ring dragged, once with the gear pill on R). Needs a display; loading takes minutes:
##
##     godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 \
##       --audio-driver Dummy --resolution 915x412 --script res://tests/tools/controls_play_shot.gd \
##       -- --out=C:/path/to/dir/real
##
## Saves <out>_foot, _near, _drive, _drive_r, _map, _map_route, _route_drive and _pause .png.

const MAIN := "res://src/app/main.tscn"


func _initialize() -> void:
	_run.call_deferred()


func _arg(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name):
			return a.trim_prefix("--%s=" % name)
	return fallback


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _shot(path: String) -> void:
	await process_frame
	await process_frame
	var image := root.get_texture().get_image()
	print("controls_play_shot %s (%dx%d): %s" % [path, image.get_width(), image.get_height(), error_string(image.save_png(path))])


func _run() -> void:
	var out := _arg("out", "user://controls_real")
	await process_frame
	var main: Node = (load(MAIN) as PackedScene).instantiate()
	root.add_child(main)
	for i in 60 * 900:
		if main.get("state") == &"title":
			break
		await physics_frame
	main.call("play")
	for i in 60 * 900:
		if main.get("state") == &"play":
			break
		await physics_frame
	print("controls_play_shot: playing")
	await _frames(60 * 6)
	await _shot(out + "_foot.png")
	# Untyped on purpose: under --script the autoloads are not known at compile time, so the game's
	# own classes cannot be named here (play_shot.gd does the same).
	var rig: Object = main.get("rig")
	var wiring: Object = main.get("play_wiring")
	var driving: Object = wiring.get("driving")
	var body: Node3D = rig.get("body")
	# Beside the nearest parked vehicle, to be offered GET IN.
	var best: Node3D = null
	var best_d := 1e9
	for node in get_nodes_in_group(&"vehicles"):
		var v := node as Node3D
		if v == null or not v.has_method("ground_point") or v.get("type") == null or bool(v.call("is_driven")):
			continue
		var d := v.global_position.distance_to(body.global_position)
		if d < best_d:
			best_d = d
			best = v
	if best == null:
		print("controls_play_shot: no parked vehicle found")
		quit(1)
		return
	var vtype: Object = best.get("type")
	var entry: Object = vtype.get("entry")
	var side: int = entry.get("side")
	var point: Vector2 = entry.get("point")
	var door: Vector3 = best.call("ground_point", point + Vector2(float(side) * 0.5, 0.0))
	rig.call("place", door, 0.0)
	await _frames(40)
	await _shot(out + "_near.png")
	if not bool(driving.call("enter", best)):
		print("controls_play_shot: could not enter")
		quit(1)
		return
	for i in 60 * 20:
		if driving.call("mode") == &"driving":
			break
		await physics_frame
	var controls: Control = wiring.get("controls")
	var gas: Object = controls.get("gas")
	var brake: Object = controls.get("brake")
	var handbrake: Object = controls.get("handbrake")
	var pad: Control = controls.get("steer_pad")
	gas.call("press", true)
	var land := InputEventScreenTouch.new()
	land.index = 2
	land.pressed = true
	land.position = Vector2(260, 290) - pad.global_position
	pad.call("_gui_input", land)
	var drag := InputEventScreenDrag.new()
	drag.index = 2
	drag.position = land.position + Vector2(40, 0)
	pad.call("_gui_input", drag)
	await _frames(60 * 3)
	await _shot(out + "_drive.png")
	gas.call("press", false)
	land.pressed = false
	pad.call("_gui_input", land)
	brake.call("press", true)
	await _frames(60 * 6)
	brake.call("press", false)
	# BRAKE held at a stop reversed (R lit); let go, back to D, then ask for R on the pill.
	await _frames(40)
	driving.call("select_gear", "R")
	await _frames(40)
	handbrake.call("press", true)
	await _frames(20)
	await _shot(out + "_drive_r.png")
	handbrake.call("press", false)
	# The full map over the real city, a route to a point 600 m away, then the turn strip on the
	# minimap while driving, and the pause plates (G-608).
	var layer: Node = main.find_child("MissionsLayer", false, false)
	layer.call("open_map")
	await _frames(60 * 6)
	var at: Object = layer.call("status")
	var here := Vector2(float(at.get("x")), float(at.get("z")))
	var full: Node = layer.get("full_map")
	full.call("_select_place", {"name": "Test point", "name_ta": "", "category": "Place", "locality": "", "pos": here + Vector2(420.0, -420.0), "distance": 594.0})
	await _frames(60)
	await _shot(out + "_map.png")
	full.call("set_route_to_selected")
	await _frames(60 * 4)
	await _shot(out + "_map_route.png")
	layer.call("close_map")
	await _frames(60 * 3)
	driving.call("select_gear", "D")
	await _frames(60)
	await _shot(out + "_route_drive.png")
	main.call("pause")
	await _frames(60)
	await _shot(out + "_pause.png")
	quit(0)
