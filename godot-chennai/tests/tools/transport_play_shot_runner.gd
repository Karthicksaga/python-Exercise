extends Node
## The work of `transport_play_shot.gd` (see there), run once the autoloads exist.

const MAIN := "res://src/app/main.tscn"
const SAMPLES := 240

var _main: Node = null
var _camera: Camera3D = null


func _ready() -> void:
	_run.call_deferred()


func _arg(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name):
			return a.trim_prefix("--%s=" % name)
	return fallback


func _run() -> void:
	# Frames keep coming while the tree is paused.
	process_mode = Node.PROCESS_MODE_ALWAYS
	var out := _arg("out", "user://transport")
	var wanted := _arg("views", "yard,express,bus,boats,airport,helicopter").split(",")
	DirAccess.make_dir_recursive_absolute(out)
	await get_tree().process_frame
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	_main = (load(MAIN) as PackedScene).instantiate()
	get_tree().root.add_child(_main)
	for i in 60 * 600:
		var state: StringName = _main.get("state")
		if state == &"title":
			break
		await get_tree().physics_frame
	_main.call("play")
	for i in 60 * 600:
		var state: StringName = _main.get("state")
		if state == &"play":
			break
		await get_tree().physics_frame
	print("transport_shot: playing")
	var clock: Object = get_tree().root.get_node("GameLoop").get("clock")
	clock.set("hours_per_second", 0.0)
	clock.set("hour", float(_arg("hour", "10")))
	var railway: Node = _main.get("railway")
	var scenery: Node = _main.find_child("TransportScenery", true, false)
	if railway == null or scenery == null:
		printerr("transport_shot: no railway or scenery")
		get_tree().quit(1)
		return
	_camera = Camera3D.new()
	_camera.far = 3000.0
	_camera.fov = 60.0
	get_tree().root.add_child(_camera)
	for view: String in wanted:
		await _view(view, out, railway, scenery)
	get_tree().quit(0)


## [player's world point, camera world point, camera height, target world point, target height].
func _plan(view: String, scenery: Node) -> Array:
	match view:
		"yard":
			return [Vector2(-384, -1468), Vector2(-345, -1462), 6.0, Vector2(-380, -1489), 2.0]
		"yardclose":
			return [Vector2(-384, -1468), Vector2(-338, -1476), 3.0, Vector2(-366, -1488), 2.0]
		"crossing":
			# The level crossing nearest the yard, seen from 16 m along and off the line.
			var net: RailNetwork = (_main.get("railway") as Railway).network
			var best := Vector2.INF
			for c in net.crossings:
				var at := Vector2(c.x, c.z)
				if at.distance_to(Vector2(-380, -1490)) < best.distance_to(Vector2(-380, -1490)):
					best = at
			return [best + Vector2(14, 14), best + Vector2(1.5, 4), 22.0, best, 0.0]
		"express":
			return [Vector2(7016, 107), Vector2.ZERO, 5.0, Vector2.ZERO, 2.0]
		"airport":
			return [Vector2(-4700, 11120), Vector2(-4690, 11100), 11.0, Vector2(-4674, 11151), 4.0]
		"helicopter":
			return [Vector2(-4380, 10120), Vector2(-4372, 10112), 5.0, Vector2(-4368, 10098), 2.0]
		"bus":
			return _beside(scenery, "bus_suburban", Vector2(-501, 2129), Vector3(-12, 4.0, 5))
		"boats":
			return _beside(scenery, "boat_fishing", Vector2(7908, 4044), Vector3(-7, 3.2, -8))
	return []


func _beside(scenery: Node, model: String, near: Vector2, offset: Vector3) -> Array:
	var best: TransportScenery.Spot = null
	for s: TransportScenery.Spot in (scenery as TransportScenery).spots:
		if s.model == model and (best == null or s.at.distance_to(near) < best.at.distance_to(near)):
			best = s
	var turned := Basis(Vector3.UP, best.yaw) * offset
	return [best.at + Vector2(turned.x, turned.z) * 1.4, best.at + Vector2(turned.x, turned.z), offset.y, best.at, 1.2]


func _view(view: String, out: String, railway: Node, scenery: Node) -> void:
	var rail := railway as Railway
	var plan := _plan(view, scenery)
	if plan.is_empty():
		return
	rail.process_mode = Node.PROCESS_MODE_INHERIT
	var origin: Node = get_tree().root.get_node("WorldOrigin")
	var rig: PlayerRig = _main.get("rig")
	var world: CityWorld = _main.get("world")
	get_tree().paused = false
	var stand: Vector2 = plan[0]
	rig.body.global_position = origin.call("to_scene", stand, 2.0)
	rig.body.reset_physics_interpolation()
	for i in 60 * 90:
		await get_tree().physics_frame
		if i > 60 * 6 and world.world_ready_around(stand, 120.0):
			break
		if i % 30 == 0:
			var at: Vector3 = origin.call("to_scene", stand, 2.0)
			if rig.body.global_position.y < -1.0 or Vector2(rig.body.global_position.x - at.x, rig.body.global_position.z - at.z).length() > 40.0:
				rig.body.global_position = at
	for i in 60 * 6:
		await get_tree().physics_frame
	get_tree().paused = true
	# The railway would draw its own timetable over the frozen view.
	rail.process_mode = Node.PROCESS_MODE_DISABLED
	var draws: Array[TrainsView.Draw] = []
	var eye: Vector3
	var target: Vector3
	if view == "express":
		var line: RailLine = null
		var stop_s := 0.0
		var side := 1
		var best := INF
		for l in rail.network.lines:
			if l.train_type != "express":
				continue
			for stop in l.stops:
				var d := l.path.at(stop.s).point().distance_to(stand)
				if d < best:
					best = d
					line = l
					stop_s = stop.s
					side = stop.side
		# At a terminus the stop is at the line's end: stand the whole train on the line.
		stop_s = maxf(stop_s, 130.0)
		var draw := TrainsView.Draw.new()
		draw.id = "shot"
		draw.line = line
		draw.s = stop_s
		# Doors open on the platform side, to show the cut-out leaf sliding.
		draw.side = side
		draw.open = float(_arg("open", "0.6"))
		draws.append(draw)
		var coach := rail.trains_view.car_transform(line, stop_s, 1)
		# From over the track beside the platform (stop.side +1: the platform is on the car's +X
		# for this turned-the-other-way frame), looking back along the coach.
		eye = coach * Vector3(6.5 * float(_arg_side(side)), 2.8, -3.0)
		target = coach * Vector3(0.0, 2.0, -11.0)
		print("transport_shot express: coach at %s, length %.1f, stop s %.1f" % [str(coach.origin), line.path.length(), stop_s])
		print("transport_shot express: %s at %s, eye %s" % [line.id, str(line.path.at(stop_s).point()), str(eye)])
	else:
		eye = origin.call("to_scene", plan[1], float(plan[2]))
		target = origin.call("to_scene", plan[3], float(plan[4]))
	_camera.look_at_from_position(eye, target)
	_camera.make_current()
	var results: Array[String] = []
	for with_models: bool in [false, true, false, true]:
		(scenery as TransportScenery).focus = stand
		(scenery as TransportScenery).refresh()
		(scenery as Node3D).visible = with_models
		var track: RealTrack = RealTrack.load_track() if with_models else null
		rail.tracks_view.set_real(track)
		rail.tracks_view.focus = stand
		for i in 240:
			rail.tracks_view.step()
			await get_tree().process_frame
		_swap_coach(rail, with_models)
		if view == "express":
			rail.trains_view.update(draws, _camera.global_position, target)
			print("transport_shot express: %d trains, %d cars drawn" % [rail.trains_view.drawn_trains, rail.trains_view.drawn_cars])
			print("transport_shot express: trains_view at %s, origin %s, camera %s" % [str(rail.trains_view.global_position), str(Vector2(origin.get("origin_x"), origin.get("origin_z"))), str(_camera.global_position)])
		for i in 20:
			await get_tree().process_frame
		var view_rid := get_tree().root.get_viewport_rid()
		RenderingServer.viewport_set_measure_render_time(view_rid, true)
		var cpu := 0.0
		var gpu := 0.0
		var usec := Time.get_ticks_usec()
		for i in SAMPLES:
			await get_tree().process_frame
			cpu += RenderingServer.viewport_get_measured_render_time_cpu(view_rid)
			gpu += RenderingServer.viewport_get_measured_render_time_gpu(view_rid)
		var ms := (Time.get_ticks_usec() - usec) / 1000.0 / SAMPLES
		var calls := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		var tris := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		var label := "after" if with_models else "before"
		var extra := ""
		if with_models:
			extra = " scenery drawn %d (%d calls, %d tris), track pieces %s (%d tris)" % [(scenery as TransportScenery).drawn, (scenery as TransportScenery).draw_calls(), (scenery as TransportScenery).drawn_triangles, str(rail.tracks_view.real.shown), rail.tracks_view.real.triangles]
		results.append("COST %s %s: %.2f ms/frame (render %.2f cpu, %.2f gpu), %d draw calls, %d primitives, %d track cells%s" % [view, label, ms, cpu / SAMPLES, gpu / SAMPLES, calls, tris, rail.tracks_view.shown_cells(), extra])
		var path := "%s/%s_%s.png" % [out, view, label]
		print("transport_shot %s: %s" % [path, error_string(get_tree().root.get_texture().get_image().save_png(path))])
	for line_text in results:
		print(line_text)


## Draws the express coach with the real shell or the scripted one (and its door leaves off:
## the scripted leaves are left out of "before" too, two draw calls in its favour).
func _swap_coach(rail: Railway, real: bool) -> void:
	var t: TrainModels.CarType = rail.models.types.get("lhb_coach", null)
	if t == null or t.real_id == "":
		return
	for lod in t.lods.size():
		var mmi := rail.trains_view.get_node_or_null("lhb_coach_%d" % lod) as MultiMeshInstance3D
		if mmi != null:
			mmi.multimesh.mesh = t.lods[lod] if real else t.scripted_lods[lod]


func _arg_side(platform_side: int) -> int:
	return int(_arg("side", str(platform_side)))
