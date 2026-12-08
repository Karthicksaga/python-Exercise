extends Node
## (Loaded by `hill_phone_check.gd` once the autoloads are up.) See there.

const MAIN := "res://src/app/main.tscn"

var _main: Node


func _ready() -> void:
	_run.call_deferred()


func _arg(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name):
			return a.trim_prefix("--%s=" % name)
	return fallback


func _run() -> void:
	var out := _arg("out", "user://hill_phone")
	var frames := int(_arg("frames", "180"))
	await get_tree().process_frame
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	_main = (load(MAIN) as PackedScene).instantiate()
	get_tree().root.add_child(_main)
	var q: int = ["low", "medium", "high"].find(_arg("quality", "low"))
	if q >= 0:
		QualitySettings.shared().set_preset(q)
	for i in 60 * 900:
		if _main.get("state") == &"title":
			break
		await get_tree().physics_frame
	_main.call("play")
	for i in 60 * 600:
		if _main.get("state") == &"play":
			break
		await get_tree().physics_frame
	var clock: Object = get_tree().root.get_node("GameLoop").get("clock")
	clock.set("hours_per_second", 0.0)
	clock.set("hour", 10.0)
	for i in 600:
		await get_tree().physics_frame
	await _measure("city_spawn", frames, out)
	var hill := HillData.load_file()
	var spots: Array[Array] = [
		["hill_foot", hill.point_at(60.0)],
		["hill_bend_6", hill.lane_point(float(hill.hairpins[5]["s"]), 1)],
		["falls_bench", hill.falls_relax + Vector3(-2.0, 0.0, 2.0)],
		["view_point", hill.summit + hill.view_dir() * (hill.summit_radius - 3.0)],
	]
	for row in spots:
		await _go(hill, row[1] as Vector3)
		await _measure(String(row[0]), frames, out)
	get_tree().quit(0)


func _go(hill: HillData, local: Vector3) -> void:
	var rig := _main.get("rig") as PlayerRig
	var world := _main.get("world") as CityWorld
	var at := hill.to_world(Vector2(local.x, local.z))
	# Autoload names are not identifiers in a --script run: reach them through the tree.
	var wo := get_tree().root.get_node("/root/WorldOrigin")
	wo.call("recentre", at.x, at.y)
	rig.place(wo.call("to_scene", at, local.y + 1.0) as Vector3, 0.0)
	await world.wait_ready_around(at, -1.0, 60 * 90)
	var wiring := _main.get("hill") as HillWiring
	for i in 60 * 120:
		if wiring != null and wiring.view != null and wiring.view.is_solid() and wiring.view.is_planted() and wiring.animals != null and wiring.animals.ready_now:
			break
		rig.place(wo.call("to_scene", at, local.y + 1.0) as Vector3, 0.0)
		await get_tree().physics_frame
	rig.place(wo.call("to_scene", at, local.y + 1.0) as Vector3, 0.0)
	for i in 300:
		await get_tree().physics_frame


func _measure(spot: String, frames: int, out: String) -> void:
	var times := PackedFloat64Array()
	var last := Time.get_ticks_usec()
	for i in frames:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		times.append(float(now - last) / 1000.0)
		last = now
	var sorted := times.duplicate()
	sorted.sort()
	var total := 0.0
	for t in times:
		total += t
	var info := {
		"spot": spot,
		"quality": _arg("quality", "low"),
		"mean_ms": snappedf(total / float(times.size()), 0.1),
		"p95_ms": snappedf(sorted[int(sorted.size() * 0.95)], 0.1),
		"draw_calls": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		"primitives": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
		"objects": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
		"video_mb": snappedf(float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)) / 1048576.0, 1.0),
		"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
	}
	print("HILL_PHONE " + JSON.stringify(info))
	get_tree().root.get_viewport().get_texture().get_image().save_png("%s_%s.png" % [out, spot])
