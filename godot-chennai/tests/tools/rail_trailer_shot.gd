extends SceneTree
## NEW trailer footage of the real railway (not part of `trailer_capture.gd`'s generic shot list:
## getting a train to actually be at a place needs the railway's own timetable, the way
## `rail_shots.gd` does it — a scripted wait to the next arrival, not luck). Real play, not the
## title tour. Three clips, written in `trailer_capture.gd`'s frame layout (`<out>/<name>/f00000.jpg`
## ...) so the same ffmpeg step encodes them:
##
##   emu_cab_departure   — the player takes the cab of a Beach-Tambaram EMU at Chennai Egmore and
##                          drives it out (real motion, real track).
##   metro_blue_platform — a Blue Line train standing at Guindy Metro, doors open, the crowd.
##   metro_green_platform — a Green Line train standing at Anna Nagar Tower.
##
##     godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 \
##       --audio-driver Dummy --resolution 1920x1080 --fixed-fps 30 \
##       --script res://tests/tools/rail_trailer_shot.gd -- --out=D:/tmp-build/trailer2/frames

const MAIN := "res://src/app/main.tscn"
const FPS := 30.0

var main: Node
var out_dir := "user://rail_trailer"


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
	print("[rail_trailer] playing")
	await _emu_cab_departure()
	_railway().call("leave_cab")
	for k in 10:
		await physics_frame
	await _metro_platform("metro-blue-north", "Guindy Metro", "metro_blue_platform")
	await _metro_platform("metro-green-north", "Anna Nagar Tower", "metro_green_platform")
	print("[rail_trailer] done")
	quit(0)


func _railway() -> Object:
	return main.get("railway")


func _network() -> Object:
	return _railway().get("network")


func _line(id: String) -> Object:
	return _network().call("line", id)


func _stop_index(line: Object, name: String) -> int:
	var stops: Array = line.get("stops")
	for i in stops.size():
		if (stops[i] as Object).get("name") == name:
			return i
	return -1


## Puts the player at a world point (feet height y), facing yaw; waits in game time for the
## ground and the platform (built on worker threads too).
func _teleport(p: Vector2, y: float, yaw: float) -> void:
	var rig: Object = main.get("rig")
	var origin: Object = root.get_node("/root/WorldOrigin")
	origin.call("recentre", p.x, p.y)
	var feet: Vector3 = origin.call("to_scene", p, y)
	rig.call("place", feet, yaw)
	var world: Object = main.get("world")
	await world.call("wait_ready_around", p, -1.0, 60 * 60)
	var stations: Object = _railway().get("stations_view")
	for i in 60 * 30:
		if int(stations.call("shown")) > 0:
			break
		await physics_frame
	for i in 10:
		await physics_frame
	rig.call("place", origin.call("to_scene", p, y), yaw)
	for i in 30:
		await physics_frame


func _platform_spot(line: Object, index: int, u: float) -> Array:
	var stops: Array = line.get("stops")
	var stop: Object = stops[index]
	var path: Object = line.get("path")
	var s: float = stop.get("s")
	var side: int = stop.get("side")
	var offset: float = RailRules.PLATFORM_EDGE + float(stop.get("width")) * 0.5
	var p: Vector2 = path.call("beside", s + u, float(side) * offset)
	var pose: Object = path.call("at", s + u)
	var base: float = line.call("height_at", s)
	return [p, base + RailRules.PLATFORM_HEIGHT + 0.05, float(pose.get("yaw"))]


## Advances the railway clock so a train of `line` stands at stop `index` `extra` seconds after
## arriving: the schedule, not luck, so a clip is never filmed empty.
func _train_standing(line: Object, index: int, extra: float) -> void:
	var rail := _railway()
	var clock: float = rail.get("clock")
	var wait: float = line.call("next_arrival", index, clock)
	if wait > 0.0:
		rail.call("advance", wait + extra)


func _hide_ui() -> void:
	for n in root.find_children("*", "CanvasLayer", true, false):
		(n as CanvasLayer).visible = false


func _save_frames(dir: String, seconds: float) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	var frames := int(seconds * FPS)
	for i in frames:
		_hide_ui()
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		img.save_jpg(dir.path_join("f%05d.jpg" % i), 0.93)
	print("[rail_trailer] %s %d frames" % [dir, frames])


## A real EMU driven out of Chennai Egmore (Beach-Tambaram line): the suburban line in motion.
func _emu_cab_departure() -> void:
	var line := _line("beach-tambaram")
	var i := _stop_index(line, "Chennai Egmore")
	if i < 0:
		printerr("[rail_trailer] no Chennai Egmore stop")
		return
	var front := 45.0
	var spot := _platform_spot(line, i, front - 4.0)
	await _teleport(spot[0], spot[1], float(spot[2]))
	_train_standing(line, i, 4.0)
	for k in 30:
		await physics_frame
	var ok: bool = _railway().call("take_cab")
	print("[rail_trailer] take_cab %s" % ok)
	if not ok:
		return
	var cab: Object = _railway().get("cab")
	var handle: Object = (_railway().get("hud") as Object).get("handle")
	for k in 60 * 8:
		await physics_frame
	handle.call("press", true)
	cab.call("set_notch", 7)
	await _save_frames(out_dir.path_join("emu_cab_departure"), 8.0)


## A Metro train standing at a platform, doors open: the automatic-operation Metro, Blue or Green.
func _metro_platform(line_id: String, stop_name: String, shot_name: String) -> void:
	var line := _line(line_id)
	if line == null:
		printerr("[rail_trailer] no line %s" % line_id)
		return
	var i := _stop_index(line, stop_name)
	if i < 0:
		printerr("[rail_trailer] no stop %s on %s" % [stop_name, line_id])
		return
	var spot := _platform_spot(line, i, 30.0)
	await _teleport(spot[0], spot[1], float(spot[2]) + PI)
	_train_standing(line, i, 4.0)
	for k in 90:
		await physics_frame
	var cam: Object = (main.get("rig") as Object).get("camera")
	cam.set("yaw", float(spot[2]) + PI - 0.4)
	cam.set("pitch", 0.1)
	await _save_frames(out_dir.path_join(shot_name), 5.0)
