extends SceneTree
## NEW trailer footage inside a furnished, owned home (not part of `trailer_capture.gd`'s generic
## shot list because entering a home needs the real `HomesLayer` flow: buy, walk to the door,
## walk in). Writes frames in the same layout as `trailer_capture.gd`
## (`<out>/<name>/f00000.jpg`...) so the same ffmpeg step encodes them.
##
##     godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 \
##       --audio-driver Dummy --resolution 1920x1080 --fixed-fps 30 \
##       --script res://tests/tools/home_trailer_shot.gd -- --out=D:/tmp-build/trailer2/frames
##
## Buys the Besant Nagar cottage (`besant-nagar-1`, free: the balance is set directly, not earned
## by missions), furnishes it with the approved real pieces (cot, fan, sofa, tv unit, dining
## table, a wall piece) and turns its kolam on, then has the player's own figure walk in through
## the real door. Two shots: `home_interior_daynight` (the room's own camera, the clock swept from
## morning to night so the lamps and window glow come on) and `home_kolam` (a second camera low at
## the doorstep for the kolam at the threshold, evening light).

const MAIN := "res://src/app/main.tscn"
const LISTING := "besant-nagar-1"
const FPS := 30.0

var main: Node
var out_dir := "user://home_trailer"


func _initialize() -> void:
	_run.call_deferred()


func _arg(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name):
			return a.trim_prefix("--%s=" % name)
	return fallback


func _run() -> void:
	out_dir = _arg("out", out_dir)
	await process_frame
	main = (load(MAIN) as PackedScene).instantiate()
	root.add_child(main)
	for i in 60 * 600:
		if main.get("state") == &"title":
			main.call("play")
		if main.get("state") == &"play":
			break
		await physics_frame
	print("[home_trailer] playing")
	var homes: Object = main.get("homes")
	for i in 60 * 60:
		if bool(homes.get("ready_to_use")):
			break
		await physics_frame
	var site: Object = await homes.call("resolve_now", LISTING)
	if site == null:
		printerr("[home_trailer] %s not found in the world data" % LISTING)
		quit(1)
		return
	var data: Object = homes.get("data")
	var state: Object = homes.get("state")
	var r: Object = state.call("buy", site.get("listing"), 999999999, data)
	print("[home_trailer] buy ok=%s" % r.get("ok"))
	state.call("set_kolam", LISTING, true)
	_furnish(state, data)
	await _go_to_door(site)
	homes.call("enter", site)
	for i in 60 * 30:
		if String(homes.get("phase")) == "inside" and homes.get("interior") != null:
			break
		await physics_frame
	if String(homes.get("phase")) != "inside" or homes.get("interior") == null:
		printerr("[home_trailer] never got inside (phase=%s)" % homes.get("phase"))
		quit(1)
		return
	print("[home_trailer] inside")
	var interior: Object = homes.get("interior")
	for i in 60:
		await physics_frame
	_hide_ui()
	await _daynight(interior)
	await _kolam_shot(interior)
	print("[home_trailer] done")
	quit(0)


func _furnish(state: Object, data: Object) -> void:
	var editor: Object = state.call("editor", LISTING, data)
	# Cells inside a cottage room (width/depth come from the type; these fit the smallest room and
	# are clamped by `HomeEditor.place` if the room is bigger).
	var placements: Array[Array] = [
		["cot", Vector2i(0, 0)],
		["fan", Vector2i(2, 2)],
		["sofa", Vector2i(3, 0)],
		["tvunit", Vector2i(3, 3)],
		["dtable", Vector2i(0, 3)],
		["tanjore", Vector2i(1, 0)],
		["plant", Vector2i(4, 1)],
	]
	for p: Array in placements:
		var res: Object = editor.call("place", p[0], p[1], 999999999)
		print("[home_trailer] place %s -> %s" % [p[0], res.get("ok")])


func _go_to_door(site: Object) -> void:
	var world: Object = main.get("world")
	var rig: Object = main.get("rig")
	var origin: Object = root.get_node("/root/WorldOrigin")
	var stand: Vector2 = site.get("stand")
	await world.call("wait_ready_around", stand, -1.0, 60 * 120)
	var feet: Vector3 = origin.call("to_scene", stand, float(site.get("ground_y")) + 0.1)
	rig.call("place", feet, float(site.get("yaw_in")))
	for i in 20:
		await physics_frame


func _hide_ui() -> void:
	for n in root.find_children("*", "CanvasLayer", true, false):
		(n as CanvasLayer).visible = false


func _save_frame(dir: String, i: int) -> void:
	var img := root.get_texture().get_image()
	img.save_jpg(dir.path_join("f%05d.jpg" % i), 0.93)


## The room's own camera (already current), the clock swept from mid-morning to night so the
## lamps, the window glow and the kolam's colours all show.
func _daynight(interior: Object) -> void:
	var dir := out_dir.path_join("home_interior_daynight")
	DirAccess.make_dir_recursive_absolute(dir)
	var clock: Object = root.get_node("/root/GameLoop").get("clock")
	clock.set("hours_per_second", 0.0)
	var secs := 16.0
	var frames := int(secs * FPS)
	var walked := false
	for i in frames:
		_hide_ui()
		var u := float(i) / maxf(1.0, float(frames - 1))
		var hour := lerpf(9.0, 21.5, u)
		# `interior._process` re-reads `GameLoop.clock.hour` every 0.5 s on its own, so both are
		# set to keep the sweep smooth instead of snapping back.
		clock.set("hour", hour)
		interior.call("set_hour", hour)
		if not walked and u > 0.08:
			walked = true
			interior.call("walk_to", Vector2(2.0, 2.0))
		await RenderingServer.frame_post_draw
		_save_frame(dir, i)
	print("[home_trailer] home_interior_daynight %d frames" % frames)


## A second, hand-placed camera low at the threshold, looking at the kolam and the open door, a
## warm evening hour (the interior's own lamp is lit by then).
func _kolam_shot(interior: Object) -> void:
	var clock: Object = root.get_node("/root/GameLoop").get("clock")
	clock.set("hour", 19.0)
	interior.call("set_hour", 19.0)
	var room: Object = interior.get("room")
	var w := float(room.get("width"))
	# 1.3 m: HomeRoom.DOOR_FROM_FRONT (the doorway's distance in from the front wall); the kolam
	# sits at the same point home_interior.gd paints it (see `_build_kolam`).
	var d := float(room.get("depth")) - 1.3
	var cam := Camera3D.new()
	cam.fov = 48.0
	cam.near = 0.05
	(interior as Node3D).add_child(cam)
	# home_interior.gd's own camera treats room width/depth as global metres directly (the room
	# sits at the world origin, decoupled from the city); this camera does the same.
	cam.global_position = Vector3(w + 0.4, 1.1, d + 1.6)
	cam.look_at(Vector3(w + 1.7, 0.1, d), Vector3.UP)
	cam.current = true
	var dir := out_dir.path_join("home_kolam")
	DirAccess.make_dir_recursive_absolute(dir)
	var frames := int(6.0 * FPS)
	for i in frames:
		_hide_ui()
		await RenderingServer.frame_post_draw
		_save_frame(dir, i)
	print("[home_trailer] home_kolam %d frames" % frames)
