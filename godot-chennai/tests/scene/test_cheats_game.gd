extends TestCase
## Cheat codes in the real game (G-940, G-941): `main.tscn` booted once, every cheat run through the
## wiring and its effect read off the real systems (combat, arsenal, police, clock, weather, city
## life, driving and vehicles, missions, the player), the phone dialer opened from play and from
## the pause menu, a right number, a wrong one, the master switch and the hints row, and the save
## mark. In game time only.

const MAIN := preload("res://src/app/main.tscn")
const LOAD_FRAMES := 60 * 240
const SAVE := "user://test-cheats-game.json"
const NOT_WIRED: Array[String] = ["armor", "storm", "backup", "riot", "lowgrav", "superpunch", "train", "kill_nearby"]

var _old_origin: Vector2
var _old_hour: float


func before_each() -> void:
	_old_origin = Vector2(WorldOrigin.origin_x, WorldOrigin.origin_z)
	_old_hour = GameLoop.clock.hour
	for p: String in [SAVE, SAVE + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	CheatState.reset_shared()
	CheatState.shared().path = SAVE


func _restore() -> void:
	Input.action_release(&"player_jump")
	Engine.time_scale = 1.0
	tree.paused = false
	WorldOrigin.recentre(_old_origin.x, _old_origin.y)
	GameLoop.clock.hour = _old_hour
	GameLoop.clock.hours_per_second = GameClock.DEFAULT_RATE
	Weather.set_raining(false, true, false)
	CheatState.reset_shared()
	Sound.suspend()


func _play() -> Main:
	var main: Main = MAIN.instantiate()
	root.add_child(main)
	var loaded := await wait_until(func() -> bool: return main.state in [&"title", &"failed"], LOAD_FRAMES)
	if not assert_true(loaded and main.state == &"title", "the game loaded (state %s)" % main.state):
		return null
	main.play()
	await wait_physics_frames(2)
	return main


func _run(main: Main, word: String) -> CheatResult:
	return main.cheats.runner.execute(word)


func test_every_cheat_on_the_real_game() -> bool:
	var main := await _play()
	if main == null:
		_restore()
		return true
	var w := main.cheats
	var runner := w.runner
	w.phone.ring_seconds = 0.0
	var c := main.combat.combat
	var police := main.combat.police
	var session := (main.find_child("MissionsLayer", false, false) as MissionsLayer).session
	var d := main.play_wiring.driving
	var st := CheatState.shared()

	# Wired: a cheat with a handler here; not wired: the table says so and does nothing.
	for e in runner.table.entries:
		check(runner.has_handler(e.id) != NOT_WIRED.has(e.id), "%s: wired exactly when it is not on the not-wired list" % e.id)
	for id in NOT_WIRED:
		var r := runner.run(runner.table.entry(id))
		assert_eq(r.status, CheatResult.Status.UNAVAILABLE, "%s says not available" % id)
	assert_false(st.used, "nothing used yet: unavailable and unknown cheats do not mark the save")

	# An unknown word and an unknown number change nothing.
	var money := session.runner.balance()
	var health := c.health
	assert_eq(_run(main, "NOSUCHCODE").status, CheatResult.Status.UNKNOWN, "unknown word")
	assert_eq(runner.dial("4155550000").status, CheatResult.Status.UNKNOWN, "unknown number")
	assert_true(session.runner.balance() == money and c.health == health and police.wanted.stars == 0 and not st.used, "nothing changed")

	# The player.
	c.hurt(50.0)
	assert_true(_run(main, "health").ok() and c.health == 100.0, "HEALTH")
	assert_true(_run(main, "GODMODE").ok() and w.godmode, "GODMODE on")
	c.hurt(90.0)
	assert_eq(c.health, 100.0, "nothing hurts with GODMODE")
	assert_true(_run(main, "godmode").ok() and not w.godmode, "GODMODE off")
	c.hurt(30.0)
	assert_near(c.health, 70.0, 0.01, "hurt again")
	_run(main, "HEALTH")
	assert_true(_run(main, "MONEY").ok() and session.runner.balance() == money + 10000, "MONEY adds Rs 10,000")
	assert_true(_run(main, "RICH").ok() and session.runner.balance() == money + 1010000, "RICH adds Rs 1,000,000")

	# The police.
	for n in range(1, 6):
		assert_true(_run(main, "WANTED%d" % n).ok() and police.wanted.stars == n, "WANTED%d" % n)
	assert_true(_run(main, "NOWANTED").ok() and police.wanted.stars == 0, "NOWANTED")
	assert_true(_run(main, "NOPOLICE").ok() and w.no_police, "NOPOLICE on")
	police.set_stars(3)
	await wait_physics_frames(3)
	assert_eq(police.wanted.stars, 0, "no police: the star goes at once")
	_run(main, "NOPOLICE")
	assert_false(w.no_police, "NOPOLICE off")

	# Weapons.
	c.arsenal.set_ammo("pistol", 0.0)
	assert_true(_run(main, "GUNS").ok() and c.arsenal.has("shotgun") and c.arsenal.has("smg") and c.arsenal.ammo_of("smg") == 360, "GUNS")
	c.arsenal.set_ammo("pistol", 0.0)
	assert_true(_run(main, "AMMO").ok() and c.arsenal.ammo_of("pistol") == 150, "AMMO")
	c.arsenal.set_ammo("pistol", 0.0)
	assert_true(_run(main, "FIREPOWER").ok() and w.endless_ammo, "FIREPOWER on")
	await wait_physics_frames(2)
	assert_eq(c.arsenal.ammo_of("pistol"), 150, "endless ammo")
	_run(main, "FIREPOWER")
	assert_true(_run(main, "UNLOCKALL").ok(), "UNLOCKALL")

	# Time and weather.
	for pair: Array in [["NIGHT", 22.0], ["DAY", 9.0], ["NOON", 12.5], ["DUSK", 18.25], ["DAWN", 5.75]]:
		assert_true(_run(main, str(pair[0])).ok() and absf(GameLoop.clock.hour - float(pair[1])) < 0.01, "%s sets the clock" % pair[0])
	_run(main, "TIMESTOP")
	assert_eq(GameLoop.clock.hours_per_second, 0.0, "TIMESTOP")
	_run(main, "TIMEFAST")
	assert_true(GameLoop.clock.hours_per_second > GameClock.DEFAULT_RATE * 10.0, "TIMEFAST")
	_run(main, "TIMENORMAL")
	assert_near(GameLoop.clock.hours_per_second, GameClock.DEFAULT_RATE, 0.00001, "TIMENORMAL")
	assert_true(_run(main, "RAIN").ok() and Weather.raining, "RAIN")
	assert_true(_run(main, "CLEAR").ok() and not Weather.raining, "CLEAR")

	# The streets.
	var life := main.life
	_run(main, "TRAFFICNONE")
	assert_eq(life.traffic_cap, 0, "TRAFFICNONE")
	_run(main, "TRAFFICLOW")
	assert_eq(life.traffic_cap, 4, "TRAFFICLOW")
	_run(main, "TRAFFICHIGH")
	assert_eq(life.traffic_cap, -1, "TRAFFICHIGH")
	_run(main, "PEDSNONE")
	assert_true(life.walker_cap == 0 and not life.crowds_on, "PEDSNONE")
	_run(main, "PEDSNORMAL")
	assert_true(life.walker_cap == -1 and life.crowds_on, "PEDSNORMAL")
	_run(main, "SLOWMO")
	assert_near(Engine.time_scale, 0.3, 0.001, "SLOWMO")
	_run(main, "SLOWMO")
	assert_near(Engine.time_scale, 1.0, 0.001, "SLOWMO off")

	# Fly: jump climbs; off puts the collision back.
	var body := main.rig.body
	var before_y := body.global_position.y
	assert_true(_run(main, "FLY").ok() and w.flying, "FLY on")
	assert_eq(body.collision_mask, 0, "no collision while flying")
	Input.action_press(&"player_jump")
	await wait_physics_frames(30)
	Input.action_release(&"player_jump")
	assert_true(body.global_position.y > before_y + 5.0, "flew up %.1f m" % (body.global_position.y - before_y))
	_run(main, "FLY")
	assert_true(not w.flying and body.collision_mask != 0, "FLY off: solid again")
	await wait_physics_frames(60)

	# Spawning: every vehicle, in front of the player.
	var spawned := 0
	for id in VehicleCatalog.variant_ids():
		var r := _run(main, "SPAWN" + (String(id).replace("_a", "1").replace("_b", "2") if String(id).ends_with("_a") or String(id).ends_with("_b") else String(id)).replace("_", ""))
		assert_true(r.ok(), "SPAWN %s" % id)
		var found: Vehicle = null
		for n in main.world.get_children():
			if n is Vehicle and String(n.name).begins_with("cheat_%s_" % id):
				found = n as Vehicle
		if assert_true(found != null, "a %s stands in the world" % id):
			spawned += 1
			assert_true(found.variant.id == id and found.global_position.distance_to(body.global_position) < 15.0, "%s is near the player" % id)
	assert_eq(spawned, VehicleCatalog.variant_ids().size(), "all vehicles spawned")
	await wait_physics_frames(3)
	var cheat_cars := 0
	for n in main.world.get_children():
		if n is Vehicle and String(n.name).begins_with("cheat_") and not n.is_queued_for_deletion():
			cheat_cars += 1
	assert_true(cheat_cars <= CheatsWiring.SPAWN_CAP, "at most %d spawned vehicles stay (%d)" % [CheatsWiring.SPAWN_CAP, cheat_cars])

	# On foot, the vehicle cheats refuse.
	assert_eq(_run(main, "NITRO").status, CheatResult.Status.FAILED, "NITRO needs a vehicle")

	# Driving: get into a spawned car.
	_run(main, "SPAWNHATCH1")
	var car: Vehicle = null
	for n in main.world.get_children():
		if n is Vehicle and String(n.name).begins_with("cheat_hatch_a_") and not n.is_queued_for_deletion():
			car = n as Vehicle
	if assert_true(car != null, "a car to drive"):
		d.rider.place(car.ground_point(car.type.entry.point + Vector2(float(car.type.entry.side) * 0.6, 0.0)), car.yaw())
		await wait_frames(3)
		d.enter(car)
		var in_car := await wait_until(func() -> bool: return d.mode() == &"driving", 60 * 20)
		assert_true(in_car, "got in")
		var base := car.type.spec.max_speed
		assert_true(_run(main, "FASTCAR").ok(), "FASTCAR on")
		await wait_physics_frames(3)
		assert_near(car.spec.max_speed, base * CheatEffects.FAST_SPEED, 0.01, "a higher top speed")
		assert_true(_run(main, "NITRO").ok(), "NITRO")
		assert_near(car.spec.max_speed, base * CheatEffects.NITRO_SPEED, 0.01, "nitro top speed")
		await wait_game_seconds(CheatEffects.NITRO_SECONDS + 0.5)
		assert_near(car.spec.max_speed, base * CheatEffects.FAST_SPEED, 0.01, "nitro ends, FASTCAR stays")
		_run(main, "FASTCAR")
		await wait_physics_frames(2)
		assert_near(car.spec.max_speed, base, 0.01, "FASTCAR off: the original speed")
		assert_true(car.type.spec.max_speed == base, "the kind's spec is untouched")
		car.add_damage(60.0)
		assert_true(car.body.health < VehicleHealth.MAX, "dented")
		assert_true(_run(main, "REPAIRCAR").ok() and car.body.health == VehicleHealth.MAX, "REPAIRCAR")
		_run(main, "UNBREAKABLE")
		car.add_damage(60.0)
		await wait_physics_frames(3)
		assert_eq(car.body.health, VehicleHealth.MAX, "UNBREAKABLE")
		_run(main, "UNBREAKABLE")
		car.rotation.z = 2.5
		assert_true(_run(main, "FLIPCAR").ok(), "FLIPCAR")
		await wait_physics_frames(3)
		assert_true(absf(car.global_transform.basis.y.dot(Vector3.UP)) > 0.9, "on its wheels")
		# BOOMALL hits other vehicles, never the one driven.
		_run(main, "SPAWNTAXI")
		assert_true(_run(main, "BOOMALL").ok() and not car.wrecked(), "BOOMALL spares the car you drive")
		var wrecked := 0
		for n in main.world.get_children():
			if n is Vehicle and (n as Vehicle).wrecked():
				wrecked += 1
		assert_true(wrecked >= 1, "BOOMALL wrecked %d vehicles" % wrecked)
		assert_true(_run(main, "EXPLODECAR").ok() and car.wrecked(), "EXPLODECAR destroys the car")
		await wait_physics_frames(5)

	# The phone: from play.
	st.set_hints(false)
	var count_before := st.count
	w.open_console()
	assert_true(w.phone.is_open() and tree.paused, "the phone opens and the game pauses")
	assert_false(w.phone.hints_visible(), "no hints unless switched on")
	for ch in "9268335":
		w.phone.press(ch)
	assert_eq(w.phone.typed(), "9268335", "the keypad dials")
	w.phone.call_number()
	assert_true(not w.phone.is_open() and not tree.paused, "WANTED5 on the keypad letters: answered, the phone hangs up, the game runs")
	assert_eq(police.wanted.stars, 5, "the cheat ran")
	assert_contains(w.toast_text(), Tr.t("cheat.activated"), "the activation toast")
	assert_eq(st.count, count_before + 1, "the save count")
	_run(main, "NOWANTED")
	# A wrong number: not in service, the phone stays up, nothing happens.
	w.open_console()
	w.phone.set_dialed("1-555-9999")
	w.phone.call_number()
	assert_true(w.phone.is_open() and police.wanted.stars == 0, "a wrong number does nothing")
	assert_eq(w.phone.status_text(), Tr.t("cheat.unknown"), "and says not in service")
	w.phone.close()
	assert_false(tree.paused, "closing the phone resumes")
	# From the pause menu; Back closes the phone first.
	main.pause()
	var row := main.pause_menu.setting_button(&"PhoneDialer")
	assert_true(row != null, "the pause menu has the Dialer row")
	row.pressed.emit()
	assert_true(w.phone.is_open(), "the Dialer row opens it")
	main.go_back()
	assert_true(not w.phone.is_open() and main.state == &"paused", "Back closes the phone, not the pause menu")
	row.pressed.emit()
	w.phone.set_dialed(runner.table.entry("rain").number)
	w.phone.call_number()
	assert_true(Weather.raining and main.state == &"play" and not tree.paused, "a call from the pause menu runs and resumes the game")
	# The master switch and the hints row.
	main.pause()
	main.pause_menu.setting_button(&"CheatsEnabled").pressed.emit()
	assert_false(st.enabled, "the switch is off")
	assert_eq(_run(main, "CLEAR").status, CheatResult.Status.DISABLED, "refused while off")
	assert_true(Weather.raining, "and nothing happened")
	main.pause_menu.setting_button(&"CheatsEnabled").pressed.emit()
	assert_true(st.enabled, "back on")
	main.pause_menu.setting_button(&"CheatHints").pressed.emit()
	assert_true(st.hints, "hints on")
	row = main.pause_menu.setting_button(&"PhoneDialer")
	row.pressed.emit()
	assert_true(w.phone.hints_visible(), "the hints show with the switch")
	w.phone.close()
	main.resume()
	# The save carries the mark.
	var saved := CheatState.new()
	saved.path = SAVE
	saved.load_saved()
	assert_true(saved.used and saved.count == st.count and saved.counts_for_stats() == false, "the save is marked: cheats used")

	# Skip a mission part and teleport last (they move things).
	var before := session.runner.objective_number()
	var stages := session.runner.stages_done()
	var skipped := _run(main, "SKIPMISSION")
	assert_true(skipped.ok() and (session.runner.objective_number() != before or session.runner.stages_done() != stages), "SKIPMISSION moved the mission on")
	assert_true(_run(main, "TPMARINA").ok(), "TPMARINA starts")
	assert_true(w.is_teleporting(), "frozen while the streets load")
	var arrived := await wait_until(func() -> bool: return not w.is_teleporting(), 60 * 240)
	assert_true(arrived, "arrived")
	var at := WorldOrigin.to_world(main.rig.body.global_position)
	assert_true(at.distance_to(Vector2(7540, 3820)) < 3.0, "at Marina (%s)" % at)
	assert_true(main.rig.body.global_position.y > -2.0 and main.rig.body.global_position.y < 60.0, "on the ground, y %.1f" % main.rig.body.global_position.y)
	_restore()
	return true
