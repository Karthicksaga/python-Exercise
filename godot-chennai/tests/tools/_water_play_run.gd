extends Node

const MAIN := "res://src/app/main.tscn"


func _arg(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name):
			return a.trim_prefix("--%s=" % name)
	return fallback


func _ready() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _shot(name: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var path := "%s_%s.png" % [_arg("out", "user://water"), name]
	var image := get_tree().root.get_texture().get_image()
	print("shot %s: %s" % [path, error_string(image.save_png(path))])


func _run() -> void:
	GameLoop.clock.hour = 14.0
	Weather.set_raining(false, true, false)
	var main: Main = (load(MAIN) as PackedScene).instantiate()
	get_tree().root.add_child(main)
	for i in 60 * 600:
		if main.state == &"title":
			break
		await get_tree().physics_frame
	main.play()
	await _frames(10)
	GameLoop.clock.hours_per_second = 0.0
	GameLoop.clock.hour = 14.0
	var p := main.start_at
	if is_inf(p.x):
		p = Vector2(6045, 1010)
	var water := main.culture.water
	var s := water.sample(p)
	print("sample at %s: %s depth=%.1f surface=%.2f shore=%s" % [p, s.kind if s != null else &"none", s.depth if s != null else 0.0, s.surface if s != null else 0.0, s.shore if s != null else Vector2.INF])
	main.world.focus_node = null
	main.world.focus = p
	await main.world.wait_ready_around(p, 150.0)
	main.world.focus_node = main.rig.body
	s = water.sample(p)
	print("loaded sample at %s: %s depth=%.1f surface=%.2f shore=%s" % [p, s.kind if s != null else &"none", s.depth if s != null else 0.0, s.surface if s != null else 0.0, s.shore if s != null else Vector2.INF])
	var mode := _arg("mode", "swim")
	if mode == "swim" and s != null and s.depth > 0.0:
		# On the bank, then SWIM, then out to the point.
		var bank := s.shore - s.inward * 2.0
		main.rig.place(WorldOrigin.to_scene(bank, 0.5), 0.0)
		await _frames(30)
		main.culture.start_swim()
		print("swimming: ", main.rig.body.swimming)
		main.rig.body.global_position = WorldOrigin.to_scene(p, s.surface)
	else:
		main.rig.place(WorldOrigin.to_scene(p, 0.5), 0.0)
	main.rig.body.yaw = float(_arg("yaw", "0"))
	main.rig.camera.yaw = main.rig.body.yaw
	main.rig.camera.snap()
	await _frames(60 * int(_arg("wait", "20")))
	_report(main)
	await _shot("a")
	main.rig.camera.yaw += PI
	main.rig.camera.snap()
	await _frames(20)
	await _shot("b")
	get_tree().quit(0)


func _report(main: Main) -> void:
	var water := main.culture.water
	var pop := main.life.population
	var wet := 0
	var total := 0
	for a in pop.walkers.agents:
		if not a.active:
			continue
		total += 1
		var s := water.sample(a.pos)
		if s != null and s.depth > 0.0:
			wet += 1
			print("  walker in water at %s y=%.2f kind=%s depth=%.1f" % [a.pos, a.y, s.kind, s.depth])
	print("walkers %d, in water %d" % [total, wet])
	wet = 0
	total = 0
	for c in pop.people:
		total += 1
		var s := water.sample(c.pos)
		if s != null and s.depth > 0.0:
			wet += 1
			print("  crowd in water at %s kind=%s pkind=%s depth=%.1f" % [c.pos, s.kind, c.kind, s.depth])
	print("crowd %d, in water %d" % [total, wet])
	wet = 0
	total = 0
	for a in pop.traffic.agents:
		if not a.active:
			continue
		total += 1
		var s := water.sample(a.pos)
		if s != null and s.depth > 0.0:
			wet += 1
			print("  vehicle in water at %s y=%.2f depth=%.1f" % [a.pos, a.y, s.depth])
	print("traffic %d, in water %d" % [total, wet])
	var b := main.rig.body
	print("player swimming=%s y=%.2f figure y=%.2f rot.x=%.2f" % [b.swimming, b.global_position.y, b.figure.position.y, b.figure.rotation.x])
