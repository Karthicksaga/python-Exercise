extends Node
## Photographs the traffic-signal heads in the real game, the box heads beside each artist model
## (G-770), at one signalled junction: day and night, red and green, from a driver's seat and
## close up; prints draw calls and primitives with the heads shown and hidden. Not a test.
##
##   godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 --audio-driver Dummy \
##     --resolution 915x412 --script res://tests/tools/signals_shot.gd -- --out=D:/tmp-build/fragments/signals/shots \
##     [--models=,mast_kunkun,kerb_ferreira,kerb_sinowatcher] [--hours=12,21.5]
##
## "" in --models is the box heads. Loading the game takes minutes; one load serves every shot.

const MAIN := "res://src/app/main.tscn"
## Where the head sits above the pole foot, per model (right-of-travel metres, up metres).
const HEAD_AT := {"": Vector2(0.0, 3.9), "mast_kunkun": Vector2(4.4, 4.8), "kerb_ferreira": Vector2(0.0, 3.1), "kerb_sinowatcher": Vector2(0.0, 3.2)}

var _main: Node
var _camera: Camera3D
var _out: String = ""


func shoot(main: Node, out: String, models: PackedStringArray, hours: PackedStringArray) -> void:
	_main = main
	_out = out
	var clock: Object = get_node("/root/GameLoop").get("clock")
	clock.set("hours_per_second", 0.0)
	_camera = Camera3D.new()
	_camera.fov = 60.0
	_camera.far = 800.0
	add_child(_camera)
	_camera.make_current()
	for layer: Node in _main.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = false
	var life := _main.get("life") as CityLife
	var start := WorldOrigin.to_world((_main.get("rig") as PlayerRig).body.global_position)
	var signals := life.heads.signals
	var a := _pick(signals, start)
	if a == null:
		print("signals_shot: no signalled approach near the start")
		return
	print("signals_shot: approach at ", a.point, " dir ", a.dir, " width ", a.width)
	var left := Vector2(a.dir.y, -a.dir.x)
	var eye_far := a.point - a.dir * 24.0 + left * (a.width / 4.0)
	await _teleport(eye_far - a.dir * 14.0)
	for model: String in models:
		var old := life.heads
		var blocked := old.blocked
		# The review-only candidates are not in the shipped list (not exported): registered here.
		SignalHeads.review_models = {"kerb_ferreira": "res://assets/real/signals/sig2_kerb_ferreira.glb", "mast_kunkun": "res://assets/real/signals/sig1_mast_kunkun.glb"}
		SignalHeads.model_id = model
		var heads := SignalHeads.new()
		heads.blocked = blocked
		old.queue_free()
		life.heads = heads
		life.add_child(heads)
		heads.use(signals)
		for h: String in hours:
			clock.set("hour", float(h))
			var tag := "night" if float(h) >= 19.0 or float(h) < 5.0 else "day"
			for state_name: String in ["red", "green"]:
				var state := TrafficSignals.RED if state_name == "red" else TrafficSignals.GREEN
				await _shots(heads, a, model, tag, state_name, state, eye_far)
			await _cost(heads, model, tag)


func _pick(signals: TrafficSignals, start: Vector2) -> TrafficSignals.Approach:
	var best: TrafficSignals.Approach = null
	for a: TrafficSignals.Approach in signals.approaches:
		if a.width < 9.0:
			continue
		if best == null or a.point.distance_to(start) < best.point.distance_to(start):
			best = a
	return best


func _teleport(at: Vector2) -> void:
	var rig := _main.get("rig") as PlayerRig
	var world := _main.get("world") as CityWorld
	WorldOrigin.recentre(at.x, at.y)
	rig.place(WorldOrigin.to_scene(at, 0.5), 0.0)
	print("signals_shot: waiting for ground")
	var ready := await world.wait_ready_around(at, -1.0, 60 * 25)
	print("signals_shot: ground ready ", ready)
	rig.place(WorldOrigin.to_scene(at, 0.5), 0.0)
	for i in 60:
		await get_tree().physics_frame


func _hold(signals: TrafficSignals, a: TrafficSignals.Approach, state: int) -> void:
	var t := 0.0
	while t < signals.cycle:
		signals.time = t
		if signals.light_for(a) == state:
			return
		t += 0.25


func _shots(heads: SignalHeads, a: TrafficSignals.Approach, model: String, tag: String, state_name: String, state: int, eye_far: Vector2) -> void:
	var left := Vector2(a.dir.y, -a.dir.x)
	var foot := SignalHeads.foot_of(a, heads.blocked)
	var head: Vector2 = HEAD_AT.get(model, Vector2(0.0, 3.5))
	var right := -left
	var head_w := foot + right * head.x
	var name := "%s_%s_%s" % [model if model != "" else "boxes", tag, state_name]
	# Driver's view from 24 m back, eyes 1.6 m up, looking at the head.
	_hold(heads.signals, a, state)
	_camera.fov = 60.0
	_camera.look_at_from_position(WorldOrigin.to_scene(eye_far, 1.6), WorldOrigin.to_scene(head_w, head.y))
	await _frames()
	_save(name + "_drive")
	# Walking-distance view, 9 m back at the kerb, a little to the road side.
	_hold(heads.signals, a, state)
	_camera.fov = 50.0
	var eye := head_w - a.dir * 9.0 + right * 1.5
	_camera.look_at_from_position(WorldOrigin.to_scene(eye, 1.8), WorldOrigin.to_scene(head_w, head.y - 0.3))
	await _frames()
	_save(name + "_mid")
	# Close-up: 4 m, from the road side.
	_hold(heads.signals, a, state)
	_camera.fov = 40.0
	var near := head_w - a.dir * 4.5 + right * 1.0
	_camera.look_at_from_position(WorldOrigin.to_scene(near, 2.2), WorldOrigin.to_scene(head_w, head.y - 0.2))
	await _frames()
	_save(name + "_close")


func _frames() -> void:
	for i in 12:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw


func _save(name: String) -> void:
	var path := _out.path_join(name + ".png")
	print("signals_shot: ", path, " ", error_string(get_viewport().get_texture().get_image().save_png(path)))


## Draw calls and primitives from the driver's view with the heads shown and hidden.
func _cost(heads: SignalHeads, model: String, tag: String) -> void:
	var counts: Array[int] = []
	var frame_ms: Array[float] = []
	for shown: bool in [true, false]:
		heads.visible = shown
		for i in 10:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		counts.append(int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)))
		counts.append(int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)))
		var t0 := Time.get_ticks_usec()
		for i in 30:
			await get_tree().process_frame
		frame_ms.append((Time.get_ticks_usec() - t0) / 30000.0)
	heads.visible = true
	print("signals_shot COST %s %s: heads draw calls %d, primitives %d, frame %.1f ms (shown) vs %d, %d, %.1f ms (hidden)" % [
		model if model != "" else "boxes", tag, counts[0] - counts[2], counts[1] - counts[3], frame_ms[0], counts[2], counts[3], frame_ms[1]])
