extends TestCase
## The carjack duel in the real game (`main.tscn`; the owner's play test of 7 Dec 2026: "when I take
## the auto, the auto driver came outside and started fighting, but I'm just idling"). Before, the
## duel's KICK, DODGE and BLOCK were never wired, the touch controls were never handed to it (so on a
## phone no button showed while the player was "boarding"), and HIT was read and dropped by the fight's
## own step in the frames between the AI's steps, when the duel did not look. Now (G-1341): the buttons
## show with the duel's names, every press reaches the duel through the real input path
## (`TouchControls.press_hit`, as a tap), both fighters stand in their guard facing each other a
## stride apart, and with no button pressed the player's fighter fights back on its own (G-1343).

const MAIN := preload("res://src/app/main.tscn")
const LOAD_FRAMES := 60 * 180

var _old_origin: Vector2


func before_each() -> void:
	_old_origin = Vector2(WorldOrigin.origin_x, WorldOrigin.origin_z)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveStore.DEFAULT_PATH))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ArmsWiring.DEFAULT_SAVE))


func _restore() -> void:
	tree.paused = false
	WorldOrigin.recentre(_old_origin.x, _old_origin.y)
	Sound.suspend()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveStore.DEFAULT_PATH))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ArmsWiring.DEFAULT_SAVE))


## A moving traffic car with a straight stretch ahead (as `test_city_life._car_ahead`), or null.
func _car_ahead(life: CityLife) -> AgentSystem.Agent:
	var traffic := life.population.traffic
	var g := traffic.graph
	var focus := life.focus_world()
	for pass_i in 2:
		var best: AgentSystem.Agent = null
		var best_d := INF
		for a in traffic.agents:
			var k := traffic.kinds[a.kind]
			if not a.active or k.group != &"car" or a.speed < 2.0 or life.taken.has(a.id):
				continue
			var along := (a.pos - g.node_pos[g.edge_from[a.edge]]).dot(g.edge_dir[a.edge])
			if pass_i == 0 and g.edge_length[a.edge] - along < 20.0:
				continue
			var d := a.pos.distance_to(focus)
			if d < best_d:
				best_d = d
				best = a
		if best != null:
			return best
	return null


## Stops a traffic car by stepping into its lane, takes it (the driver forced to fight back), as
## `test_city_life.test_a_driver_who_fights_back_is_beaten_in_a_real_duel`; true once the duel is on.
func _start_duel(main: Main) -> bool:
	var life := main.life
	var jack := main.carjacking
	var d := main.play_wiring.driving
	var body := main.rig.body
	jack.set_forced_reaction(Carjack.REACTION_FIGHT)
	main.combat.police.clear()
	for attempt in 6:
		var pick: Array[AgentSystem.Agent] = []
		var found := await wait_until(func() -> bool:
			pick.clear()
			var a := _car_ahead(life)
			if a != null:
				pick.append(a)
			return a != null, 60 * 20)
		if not found:
			return false
		var car := pick[0]
		var f := Vector2(-sin(car.heading), -cos(car.heading))
		body.global_position = WorldOrigin.to_scene(car.pos + f * 14.0, car.y + 0.1)
		if not await wait_until(func() -> bool: return car.speed < 0.3, 60 * 12):
			continue
		body.global_position = WorldOrigin.to_scene(car.pos + f * (life.population.traffic.kinds[car.kind].half_length + 1.0), car.y + 0.1)
		if not await wait_until(func() -> bool: return jack.vehicle != null, 60 * 3):
			continue
		d.enter(d.nearest_vehicle())
		if await wait_until(func() -> bool: return jack.in_fight(), 60 * 10):
			return true
		body.global_position += Vector3(f.y, 0, -f.x) * 25.0
		await wait_until(func() -> bool: return jack.vehicle == null, 60 * 3)
	return false


func test_the_duel_shows_its_buttons_takes_every_tap_and_fights_back_on_its_own() -> bool:
	var main: Main = MAIN.instantiate()
	root.add_child(main)
	var loaded := await wait_until(func() -> bool: return main.state in [&"title", &"failed"], LOAD_FRAMES)
	if not assert_true(loaded and main.state == &"title", "the game loaded (state %s)" % main.state):
		main.queue_free()
		_restore()
		return true
	main.play()
	await wait_physics_frames(120)
	if not assert_true(await _start_duel(main), "a pulled driver fights back"):
		main.queue_free()
		_restore()
		return true
	var jack := main.carjacking
	var fight := jack.duel()
	var ctl := main.rig.controls
	var link := main.play_wiring.driving.rider as PlayerRiderLink
	var me := link.player
	var drv := jack._driver
	assert_true(ctl.visible, "the touch controls show during the duel")
	# G-1957: pausing hid them for the rest of the duel.
	main._set_controls(false)
	assert_false(ctl.visible, "hidden behind a menu")
	main._set_controls(true)
	assert_true(ctl.visible, "back after it, the duel still on")
	assert_true(ctl.in_duel(), "with the duel's names")
	assert_true(ctl.fight_button(&"hit").is_visible_in_tree() and ctl.fight_button(&"hit").text == Tr.t("ctl.punch"), "HIT shows as PUNCH")
	assert_true(ctl.fight_button(&"fire").is_visible_in_tree() and ctl.fight_button(&"fire").text == Tr.t("ctl.block"), "FIRE shows as BLOCK")
	assert_true(ctl.fight_button(&"weapon").is_visible_in_tree() and ctl.fight_button(&"weapon").text == Tr.t("ctl.kick"), "the weapon pill shows as KICK")
	if drv != null:
		var gap := Vector2(me.global_position.x - drv.global_position.x, me.global_position.z - drv.global_position.z).length()
		assert_true(absf(gap - Carjacking.DUEL_GAP) < 0.25, "they square up a stride apart (%.2f m)" % gap)
	# No button for two seconds: the player's fighter blocks and throws on its own.
	var mine: Array[int] = [0]
	fight.move_started.connect(func(who: String, _m: StringName) -> void:
		if who == "player":
			mine[0] += 1)
	var t0 := Engine.get_physics_frames()
	await wait_until(func() -> bool: return jack.duel() == null or Engine.get_physics_frames() - t0 > 60 * 3, 60 * 4)
	if jack.duel() != null:
		assert_true(fight.auto_active, "with no button pressed the fighter fights on its own")
	assert_true(mine[0] >= 1, "the player's fighter threw %d blows in 3 s without a press" % mine[0])
	# Taps through the real path (a press on PUNCH, read once by the fight's step).
	var before := mine[0]
	var taps := 0
	for i in 6:
		if jack.duel() == null:
			break
		ctl.press_hit()
		taps += 1
		await wait_physics_frames(24)
	assert_true(mine[0] - before >= mini(taps, 4), "the taps became punches (%d moves from %d taps)" % [mine[0] - before, taps])
	if jack.duel() != null:
		assert_false(fight.auto_active, "a tap took the fighter back")
	# Keep tapping until it is decided.
	await wait_until(func() -> bool:
		if jack.duel() != null and Engine.get_physics_frames() % 18 == 0:
			ctl.press_hit()
		return jack.duel() == null, 60 * 40)
	assert_true(jack.duel() == null, "the duel ends (%s)" % fight.winner)
	assert_false(ctl.in_duel(), "and the buttons get their own names back")
	main.queue_free()
	_restore()
	return true
