extends Node
## The work of `brawl_shots.gd`, loaded once the autoloads exist. Not a test.

const MAIN := "res://src/app/main.tscn"


func _shot(path: String) -> void:
	for i in 4:
		await get_tree().process_frame
	var image := get_tree().root.get_texture().get_image()
	print("screenshot %s (%dx%d): %s" % [path, image.get_width(), image.get_height(), error_string(image.save_png(path))])


func _wait(frames: int) -> void:
	for i in frames:
		await get_tree().physics_frame


func _stats(cw: CombatWiring, label: String, frames: int) -> void:
	cw.reset_cost()
	var frame_total := 0
	var frame_max := 0
	var draw_total := 0
	for i in frames:
		var t := Time.get_ticks_usec()
		await get_tree().physics_frame
		var spent := Time.get_ticks_usec() - t
		frame_total += spent
		frame_max = maxi(frame_max, spent)
		var d := Time.get_ticks_usec()
		cw.brawls.draw(0.0, WorldOrigin.to_world(cw.rig.body.global_position))
		draw_total += Time.get_ticks_usec() - d
	var c := cw.cost_summary()
	print("combat %s: step median %d us, p95 %d us, max %d us; brawl draw mean %.1f us; whole physics frame mean %.2f ms, max %.2f ms; %d enemies, %d figures shown" % [label, c["median"], c["p95"], c["max"], float(draw_total) / frames, frame_total / 1000.0 / frames, frame_max / 1000.0, cw.combat.enemies.size(), cw.fighters.shown()])


## Faces the player and the camera at world point `to`.
func _look(main: Main, to: Vector2, offset: float = 0.0) -> void:
	var me := WorldOrigin.to_world(main.rig.body.global_position)
	var d := to - me
	main.rig.body.yaw = atan2(-d.x, -d.y)
	main.rig.camera.yaw = atan2(-d.x, -d.y) + offset


func run(out: String) -> void:
	DirAccess.make_dir_recursive_absolute(out.get_base_dir())
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveStore.DEFAULT_PATH))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ArmsWiring.DEFAULT_SAVE))
	await get_tree().process_frame
	var main: Main = (load(MAIN) as PackedScene).instantiate()
	get_tree().root.add_child(main)
	for i in 60 * 240:
		if main.state == &"title":
			break
		await get_tree().physics_frame
	main.play()
	await _wait(120)
	# On foot, a few metres from the opening's motorbike.
	var drive := main.play_wiring.driving
	print("mode at start: %s" % drive.mode())
	if drive.vehicle != null:
		drive.exit()
		for i in 60 * 10:
			if drive.mode() == &"walking" or drive.vehicle == null:
				break
			await get_tree().physics_frame
	var here := WorldOrigin.to_world(main.rig.body.global_position)
	var away := Vector2(-sin(main.rig.body.yaw), -cos(main.rig.body.yaw)) * 4.0
	main.rig.place(WorldOrigin.to_scene_xz(here.x + away.x, here.y + away.y, float(main.combat.fighters.ground_y.call(here.x + away.x, here.y + away.y)) + 0.05), main.rig.body.yaw)
	await _wait(60)
	print("mode now: %s" % drive.mode())
	var cw := main.combat
	cw.combat.invulnerable = true
	var me := WorldOrigin.to_world(main.rig.body.global_position)
	var heading := main.rig.body.yaw
	var fwd := Vector2(-sin(heading), -cos(heading))
	var side := Vector2(fwd.y, -fwd.x)
	var ground := float(cw.fighters.ground_y.call(me.x, me.y))
	await _stats(cw, "idle", 300)
	# Two plain street fighters (fists, no profile) for the comparison.
	for k in 2:
		var at := me + fwd * 5.0 + side * (float(k) - 0.5) * 1.5
		cw.defenders.lend(&"rail", -1, "young-man", at, ground, heading + PI, 100.0, "")
	await _wait(60)
	await _stats(cw, "two plain fighters", 300)
	for g in cw.defenders.groups():
		cw.combat.remove_group(g)
	await _wait(30)
	# Three rowdies with props, squaring up from 7 m in front.
	var group := cw.defenders.new_trouble_group()
	var people: Array[String] = ["young-man", "construction-worker", "auto-driver"]
	var props: Array[String] = ["stool", "umbrella", "tiffin"]
	for k in 3:
		var at := me + fwd * 7.0 + side * (float(k) - 1.0) * 1.6
		if cw.defenders.join_trouble(group, "rowdy", &"rail", -1, people[k], at, ground, heading + PI):
			var e := cw.combat.enemies[cw.combat.enemies.size() - 1]
			e.weapon = props[k]
	print("trouble group %s: %d out" % [group, cw.defenders.trouble_out()])
	_look(main, me + fwd * 6.0, 0.3)
	await _wait(80)
	await _shot(out + "_taunt.png")
	await _stats(cw, "three hard cases squaring up", 120)
	# The first blow starts it: a jab at the nearest; then catch a tell.
	main.rig.controls.press_hit()
	var caught := false
	for i in 60 * 12:
		await get_tree().physics_frame
		for e in cw.combat.enemies:
			if e.windup >= 0.0 and e.windup_total > 0.0 and e.windup < e.windup_total * 0.55 and FightProps.is_prop(e.weapon):
				caught = true
		if caught:
			break
	var c_at := Vector2.ZERO
	for e in cw.combat.enemies:
		c_at += Vector2(e.x, e.z) / maxf(1.0, cw.combat.enemies.size())
	_look(main, c_at, 0.35)
	print("tell caught: %s, tells shown %d" % [caught, cw.brawls.tells_shown()])
	await _shot(out + "_tell.png")
	await _stats(cw, "three hard cases fighting", 300)
	# The player with a frying pan, mid-swing.
	cw.combat.arsenal.give("pan")
	cw.arms.take_out("pan")
	await _wait(20)
	var target: Combat.Enemy = null
	for e in cw.combat.enemies:
		if e.health > 0.0 and (target == null or Vector2(e.x, e.z).distance_to(me) < Vector2(target.x, target.z).distance_to(me)):
			target = e
	if target != null:
		_look(main, Vector2(target.x, target.z), 0.5)
	main.rig.controls.press_hit()
	await _wait(9)
	await _shot(out + "_swing.png")
	# Knock one out: his cash and his prop fall.
	await _wait(60)
	for e in cw.combat.enemies:
		if e.health > 0.0 and e.floored <= 0.0:
			e.health = 2.0
	cw.combat.arsenal.tick(5.0)
	main.rig.controls.press_hit()
	for i in 90:
		await get_tree().physics_frame
		if not cw.brawls.cash.is_empty():
			break
	await _wait(30)
	if not cw.brawls.cash.is_empty():
		var c: Dictionary = cw.brawls.cash[0]
		_look(main, Vector2(float(c["x"]), float(c["z"])), 0.6)
	await _wait(10)
	print("cash lying %d, shown %d; drops %d; stats %s" % [cw.brawls.cash.size(), cw.brawls.cash_shown(), cw.dropped.drops.size(), cw.brawls.stats])
	await _shot(out + "_down.png")
	get_tree().quit(0)
