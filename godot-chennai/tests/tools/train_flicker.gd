extends SceneTree
## Consecutive frames from the driver's seat of a train, for finding flicker (G-703). The real game
## is loaded, the player takes the cab of a train standing at a station of the Beach - Tambaram
## line, and every rendered frame of three runs is saved: standing at the platform, driving through
## the station, and at line speed. Run with `--fixed-fps 60` so each saved frame is exactly one
## sixtieth of a second of game time after the last, whatever the machine does:
##
##     godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 --audio-driver Dummy \
##       --resolution 915x412 --fixed-fps 60 --script res://tests/tools/train_flicker.gd -- --start=play \
##       --out=D:/tmp-build/obstructions/flicker_before [--station="Chennai Egmore"] [--frames=40] [--no-clear-ways]
##
## `tools/analysis/flicker_score.py` (scratch) reads the frames: a pixel that changes and changes
## back between consecutive frames, in a picture that otherwise moves little, is flicker.

const MAIN := "res://src/app/main.tscn"

var main: Node
var out_dir := "user://train_flicker"


func _initialize() -> void:
	_run.call_deferred()


func _arg(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name):
			return a.trim_prefix("--%s=" % name)
	return fallback


func _railway() -> Object:
	return main.get("railway")


func _run() -> void:
	out_dir = _arg("out", out_dir)
	var station := _arg("station", "Chennai Egmore")
	var frames := int(_arg("frames", "40"))
	DirAccess.make_dir_recursive_absolute(out_dir)
	await process_frame
	main = (load(MAIN) as PackedScene).instantiate()
	root.add_child(main)
	for i in 60 * 60 * 30:
		if main.get("state") == &"play":
			break
		if main.get("state") == &"title":
			main.call("play")
		if main.get("state") == &"failed":
			print("[train_flicker] loading failed")
			quit(1)
			return
		await physics_frame
	print("[train_flicker] play")
	var line: Object = (_railway().get("network") as Object).call("line", "beach-tambaram")
	var stops: Array = line.get("stops")
	var index := -1
	for i in stops.size():
		if (stops[i] as Object).get("name") == station:
			index = i
	if index < 0:
		print("[train_flicker] no stop named %s" % station)
		quit(1)
		return
	var stop: Object = stops[index]
	var path: Object = line.get("path")
	var s: float = stop.get("s")
	var side: int = stop.get("side")
	var offset: float = RailRules.PLATFORM_EDGE + float(stop.get("width")) * 0.5
	var at: Vector2 = path.call("beside", s + 41.0, float(side) * offset)
	var pose: Object = path.call("at", s + 41.0)
	var y: float = float(line.call("height_at", s)) + RailRules.PLATFORM_HEIGHT + 0.05
	var rig: Object = main.get("rig")
	var origin: Object = root.get_node("/root/WorldOrigin")
	origin.call("recentre", at.x, at.y)
	rig.call("place", origin.call("to_scene", at, y), float(pose.get("yaw")))
	var world: Object = main.get("world")
	await world.call("wait_ready_around", at, -1.0, 60 * 120)
	var stations: Object = _railway().get("stations_view")
	for i in 60 * 30:
		if int(stations.call("shown")) > 0:
			break
		await physics_frame
	rig.call("place", origin.call("to_scene", at, y), float(pose.get("yaw")))
	for i in 30:
		await physics_frame
	var rail := _railway()
	var wait: float = line.call("next_arrival", index, float(rail.get("clock")))
	if wait > 0.0:
		rail.call("advance", wait + 4.0)
	for i in 30:
		await physics_frame
	var ok: bool = rail.call("take_cab")
	print("[train_flicker] take_cab %s at %s" % [ok, station])
	if not ok:
		quit(1)
		return
	# --no-shadows: the sun casts none (is the flicker the shadows'?); --hour=H sets the clock.
	if OS.get_cmdline_user_args().has("--no-shadows"):
		for light in root.find_children("*", "DirectionalLight3D", true, false):
			(light as DirectionalLight3D).shadow_enabled = false
		print("[train_flicker] shadows off")
	if _arg("hour", "") != "":
		(root.get_node("/root/GameLoop").get("clock") as Object).set("hour", float(_arg("hour", "12")))
	var cab: Object = rail.get("cab")
	var handle: Object = (rail.get("hud") as Object).get("handle")
	for i in 60 * 6:
		await physics_frame
	await _burst("stand", frames)
	handle.call("press", true)
	cab.call("set_notch", 7)
	# Leaving the platform: the first seconds of the run, the station round the cab.
	for i in 60 * 5:
		await physics_frame
	print("[train_flicker] leaving: v %.1f m/s s %.0f" % [float(cab.get("v")), float(cab.get("s"))])
	await _burst("leave", frames)
	for i in 60 * 22:
		await physics_frame
	print("[train_flicker] line speed: v %.1f m/s s %.0f" % [float(cab.get("v")), float(cab.get("s"))])
	await _burst("speed", frames)
	# The same from outside the train (the chase view), where the track and the city pass.
	if rail.has_method("toggle_view"):
		rail.call("toggle_view")
		for i in 60 * 3:
			await physics_frame
		await _burst("outside", frames)
	print("[train_flicker] done: v %.1f m/s s %.0f" % [float(cab.get("v")), float(cab.get("s"))])
	quit(0)


## Saves `count` consecutive rendered frames as <name>_NN.png.
func _burst(name: String, count: int) -> void:
	var images: Array[Image] = []
	for i in count:
		await process_frame
		images.append(root.get_texture().get_image())
	for i in images.size():
		images[i].save_png(out_dir.path_join("%s_%02d.png" % [name, i]))
	print("[train_flicker] %s: %d frames, draws %d" % [name, count, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
