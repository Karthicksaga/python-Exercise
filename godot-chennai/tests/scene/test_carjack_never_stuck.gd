extends TestCase
## The owner's play test of 17 Dec 2026: "when I touched the car, I was hung ... the NPC is hitting
## someone, the entire thing is stuck". A carjack is a chain of beats on its own timers (the grab, the
## pull, the driver lying, getting up, his reaction: running, a duel that holds the climb-in, a chase)
## while `Driving` holds the player in "boarding". This drives every reaction on a real `Carjacking`
## (`TheftStage` in a `VehicleYard`) and breaks into it at every beat the way the game can: the
## boarding cancelled from outside (a knock-out, an arrest, a teleport, NEW GAME), the pulled driver's
## figure gone, the player holding BLOCK through the whole duel or pressing nothing. Whatever happens,
## the player must have control again within `FREE_WITHIN` game seconds (on foot or driving, no duel
## buttons, no duel), and the next TAKE OVER must work. Waits are game time.

## Game seconds a carjack may hold the player at most, whatever happens in it.
const FREE_WITHIN := 30.0
const PHASE_WAIT := 20.0
## Game seconds from pushing the stick at the door to being on foot again (the walk-away, 18 Dec 2026).
const WALK_WITHIN := 1.5

var _yard: VehicleYard
var _stage: TheftStage
var _home := Vector3(0, 0, 40)
## One line per run: kind, reaction, interruption, where, seconds held, result.
var _rows: PackedStringArray = []


func _prepare() -> bool:
	# CARJACK_GUARDS=0 measures the carjack as it was before the guards of 18 Dec 2026 (expected to fail).
	Carjacking.guards = OS.get_environment("CARJACK_GUARDS") != "0"
	VehicleModel.split_headless = true
	_yard = VehicleYard.new()
	root.add_child(_yard)
	_stage = TheftStage.new()
	_yard.add_child(_stage)
	var error: String = await _stage.prepare(_yard)
	return assert_eq(error, "", "the theft stage")


func _done() -> void:
	for r in _rows:
		print("[stuck] ", r)
	_rows.clear()
	if _yard != null:
		_yard.queue_free()
	_yard = null
	_stage = null
	VehicleModel.split_headless = false
	Carjacking.guards = true
	await wait_physics_frames(2)


## The player is free: on foot or driving, nothing of the carjack holds them.
func _free() -> bool:
	var d := _yard.driving
	var jack := _stage.jack
	return (d.mode() == &"foot" or d.mode() == &"driving") and d.boarding == null and not jack.in_fight()


## Starts taking `id` with `reaction`; true once the boarding (with the pull) is under way.
func _begin(id: StringName, reaction: StringName) -> bool:
	var t := VehicleCatalog.variant(id).type
	var jack := _stage.jack
	jack.set_forced_reaction(reaction)
	var request := _stage.put(id, _home, 0.0)
	var side := 1 if t.kind == &"bus" else t.entry.side
	_yard.rider.place(_home + Vector3(float(side) * (t.spec.half_extents.x + 1.0), 0.02, t.driver.z if t.kind == &"bus" else t.entry.point.y + 0.4), 0.0)
	var swaps := int(jack.stats["swapped"])
	await wait_until(func() -> bool: return int(jack.stats["swapped"]) > swaps, 30)
	if jack.vehicle == null:
		jack.request(request)
		await wait_until(func() -> bool: return int(jack.stats["swapped"]) > swaps, 30)
	if jack.vehicle == null:
		return false
	if _yard.driving.boarding == null:
		_yard.driving.enter(jack.vehicle)
	return _yard.driving.boarding != null


## The beat now: the driver's reaction phase, else the boarding's phase.
func _beat() -> StringName:
	var jack := _stage.jack
	if jack._reaction_phase != &"":
		return jack._reaction_phase
	var b := _yard.driving.boarding
	return StringName("board_" + String(b.phase())) if b != null else &""


## One carjack: `interrupt` ("none", "cancel", "lose_driver", "hold_block", "idle") at the first
## frame of beat `at`. Returns the game seconds the player was held (INF: never freed).
func _run(id: StringName, reaction: StringName, interrupt: String, at: StringName) -> float:
	var jack := _stage.jack
	jack.is_blocking = Callable()
	jack.wants_to_walk = Callable()
	if not await _begin(id, reaction):
		_rows.append("%s %s %s@%s: never started FAIL (%s, last beat %s)" % [id, reaction, interrupt, at, _yard.driving.mode(), _beat()])
		check(false, "%s %s %s@%s: the take over starts (a carjack left behind may hold the next one)" % [id, reaction, interrupt, at])
		return -1.0
	var taken := jack.vehicle
	var t0 := Engine.get_physics_frames()
	if interrupt == "hold_block":
		jack.is_blocking = func() -> bool: return true
	var reached := at == &""
	if not reached:
		reached = await wait_until(func() -> bool: return _beat() == at or _free(), int(PHASE_WAIT * 60.0))
		reached = reached and _beat() == at
	if not reached:
		var _stale := await _finish(taken)
		_rows.append("%s %s %s@%s: beat not reached" % [id, reaction, interrupt, at])
		return -1.0
	match interrupt:
		"cancel":
			# A knock-out, an arrest or a teleport: the boarding is cancelled and the player moved away.
			_yard.driving.cancel_boarding()
			_yard.rider.place(_home + Vector3(60, 0.02, 0), 0.0)
		"lose_driver":
			var drv := jack._driver
			if drv != null and is_instance_valid(drv):
				drv.queue_free()
		"walk":
			# The stick let go, then pushed and held (the player walks away from the door).
			jack.wants_to_walk = func() -> bool: return false
			await wait_physics_frames(2)
			jack.wants_to_walk = func() -> bool: return true
			t0 = Engine.get_physics_frames()
	var freed := await wait_until(_free, int((WALK_WITHIN if interrupt == "walk" else FREE_WITHIN) * 60.0))
	var held := float(Engine.get_physics_frames() - t0) / 60.0
	var ok := freed
	var why := "" if freed else "held: %s, mode %s, duel %s" % [_beat(), _yard.driving.mode(), jack.in_fight()]
	if interrupt == "walk":
		jack.wants_to_walk = Callable()
		if freed and _yard.driving.mode() != &"foot":
			ok = false
			why = "walked away but %s" % _yard.driving.mode()
	# Left behind (driven, cancelled or given back): a new TAKE OVER works.
	var next_ok := not await _finish(taken)
	if not next_ok:
		why += " the taken vehicle still blocks the next take over"
	ok = ok and next_ok
	_rows.append("%s %s %s@%s: %.1f s%s" % [id, reaction, interrupt, at, held, "" if ok else " FAIL " + why])
	check(ok, "%s %s %s@%s: control back within %.1f s, next take over works (%s)" % [id, reaction, interrupt, at, WALK_WITHIN if interrupt == "walk" else FREE_WITHIN, why])
	return held if freed else INF


## Gets out if driving, walks well away, lets the street settle, clears the stage. True when the
## taken vehicle was still held by the carjacking after all that (no new TAKE OVER would be offered).
## `taken` may be freed already (a walk-away or a lost duel gives the car back to the traffic).
func _finish(taken: Variant) -> bool:
	var d := _yard.driving
	await wait_until(func() -> bool: return d.boarding == null, 60 * 10)
	if d.mode() == &"driving":
		d.exit()
		await wait_until(func() -> bool: return d.mode() == &"foot" and d.boarding == null, 60 * 10)
	_yard.rider.place(_home + Vector3(60, 0.02, 0), 0.0)
	await wait_until(func() -> bool: return _stage.jack._reaction_phase == &"" or _stage.jack._reaction_phase == &"chase", 60 * 15)
	await wait_physics_frames(10)
	var stale: bool = is_instance_valid(taken) and _stage.jack.vehicle == taken
	for v in _stage.life.views:
		v.set_shown(false)
	for a in _stage.life.population.traffic.agents:
		a.active = false
	_stage.jack.stolen.clear()
	_stage.jack.vehicle = null
	_stage.jack.set_forced_reaction(&"")
	for c in _stage.life.world.get_children():
		if c is Vehicle:
			c.queue_free()
	_stage._police = {}
	await wait_physics_frames(5)
	return stale


func test_a_driver_who_fights_back_never_holds_the_player() -> bool:
	if not await _prepare():
		await _done()
		return true
	var car := &"hatchback"
	# The duel, then broken into at every beat it has.
	for at: StringName in [&"", &"board_open", &"wait_clip", &"pull", &"down", &"rising", &"out", &"fight"]:
		await _run(car, Carjack.REACTION_FIGHT, "cancel", at)
	for at: StringName in [&"wait_clip", &"pull", &"down", &"rising", &"out", &"fight"]:
		await _run(car, Carjack.REACTION_FIGHT, "lose_driver", at)
	await _done()
	return true


func test_the_duel_ends_whatever_the_player_presses() -> bool:
	if not await _prepare():
		await _done()
		return true
	var idle := await _run(&"hatchback", Carjack.REACTION_FIGHT, "idle", &"")
	var block := await _run(&"hatchback", Carjack.REACTION_FIGHT, "hold_block", &"")
	print("[stuck] the duel held the player %.1f s pressing nothing, %.1f s holding BLOCK" % [idle, block])
	await _done()
	return true


func test_runners_and_chasers_never_hold_the_player() -> bool:
	if not await _prepare():
		await _done()
		return true
	for reaction: StringName in [Carjack.REACTION_RUN, Carjack.REACTION_CHASE]:
		await _run(&"hatchback", reaction, "none", &"")
		for at: StringName in [&"wait_clip", &"pull", &"down", &"rising", &"out", &"chase"]:
			await _run(&"hatchback", reaction, "cancel", at)
			await _run(&"hatchback", reaction, "lose_driver", at)
	await _done()
	return true


func test_every_kind_can_be_taken_and_let_go() -> bool:
	if not await _prepare():
		await _done()
		return true
	for id: StringName in [&"auto", &"commuter_bike", &"bus_lowfloor", &"police"]:
		await _run(id, Carjack.REACTION_FIGHT, "none", &"")
		await _run(id, Carjack.REACTION_FIGHT, "cancel", &"pull")
	await _done()
	return true


## The owner's "stuck" of 17 Dec 2026: the driver held them at the door, hitting, and nothing they
## pressed let them go. Pushing the stick at any beat that holds them walks away at once: on foot, no
## duel, the car back to its driver (and the next TAKE OVER works).
func test_pushing_the_stick_walks_away_at_every_held_beat() -> bool:
	if not await _prepare():
		await _done()
		return true
	var jack := _stage.jack
	var before := int(jack.rescues["walked_away"])
	var reached := 0
	for at: StringName in [&"down", &"rising", &"out", &"fight"]:
		if await _run(&"hatchback", Carjack.REACTION_FIGHT, "walk", at) >= 0.0:
			reached += 1
	assert_true(reached >= 2, "the walk-away was tried at the held beats (%d reached)" % reached)
	assert_eq(int(jack.rescues["walked_away"]) - before, reached, "every push walked away")
	# A brush of the stick shorter than the hold, or a stick still held from the walk up, is no walk-away.
	jack.wants_to_walk = func() -> bool: return true
	if await _begin(&"hatchback", Carjack.REACTION_FIGHT):
		var taken := jack.vehicle
		await wait_until(func() -> bool: return _beat() == &"fight" or _free(), int(PHASE_WAIT * 60.0))
		assert_eq(int(jack.rescues["walked_away"]) - before, reached, "a stick held from before the door does not walk away")
		# Let go and pushed again: now it walks away.
		jack.wants_to_walk = func() -> bool: return false
		await wait_physics_frames(2)
		jack.wants_to_walk = func() -> bool: return true
		assert_true(await wait_until(_free, int(WALK_WITHIN * 60.0)), "let go and pushed again, it walks away")
		jack.wants_to_walk = Callable()
		await _finish(taken)
	await _done()
	return true


## The owner's play test of 19 Dec 2026, stealing a bike: "the driver NPC is hitting, I'm not even
## doing any response, the entire game is hung". Pressing nothing in the duel gives it up within
## `Carjacking.DUEL_IDLE_LIMIT` (the rider keeps the bike, the player is on foot), on a bike and a car;
## pressing PUNCH keeps the duel going past it.
func test_pressing_nothing_in_the_duel_lets_the_player_go_soon() -> bool:
	if not await _prepare():
		await _done()
		return true
	var jack := _stage.jack
	var tried := 0
	for id: StringName in [&"commuter_bike", &"hatchback"]:
		var before := int(jack.rescues["duel_idle"])
		if not await _begin(id, Carjack.REACTION_FIGHT):
			continue
		var taken := jack.vehicle
		await wait_until(func() -> bool: return _beat() == &"fight" or _free(), int(PHASE_WAIT * 60.0))
		if _beat() != &"fight":
			await _finish(taken)
			continue
		tried += 1
		var t0 := Engine.get_physics_frames()
		var freed := await wait_until(_free, int(FREE_WITHIN * 60.0))
		var held := float(Engine.get_physics_frames() - t0) / 60.0
		_rows.append("%s fight, pressing nothing from the duel's start: %.1f s" % [id, held])
		check(freed and held <= Carjacking.DUEL_IDLE_LIMIT + 1.0, "%s: pressing nothing in the duel, free in %.1f s" % [id, held])
		check(int(jack.rescues["duel_idle"]) == before + 1, "%s: it was the idle give-up that let go" % id)
		check(_yard.driving.mode() == &"foot", "%s: on foot after giving up" % id)
		await _finish(taken)
	assert_true(tried >= 1, "a duel was reached (%d)" % tried)
	# Fighting back: the duel goes on past the idle limit.
	jack.consume_hit = func() -> bool: return Engine.get_physics_frames() % 30 == 0
	if await _begin(&"hatchback", Carjack.REACTION_FIGHT):
		var taken := jack.vehicle
		await wait_until(func() -> bool: return _beat() == &"fight" or _free(), int(PHASE_WAIT * 60.0))
		if _beat() == &"fight":
			var idle_before := int(jack.rescues["duel_idle"])
			await wait_until(func() -> bool: return _free(), int((Carjacking.DUEL_IDLE_LIMIT + 1.0) * 60.0))
			check(int(jack.rescues["duel_idle"]) == idle_before, "punching, the duel is not given up for being idle")
		jack.consume_hit = Callable()
		await _finish(taken)
	await _done()
	return true
