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
	var freed := await wait_until(_free, int(FREE_WITHIN * 60.0))
	var held := float(Engine.get_physics_frames() - t0) / 60.0
	var ok := freed
	var why := "" if freed else "held: %s, mode %s, duel %s" % [_beat(), _yard.driving.mode(), jack.in_fight()]
	# Left behind (driven, cancelled or given back): a new TAKE OVER works.
	var next_ok := not await _finish(taken)
	if not next_ok:
		why += " the taken vehicle still blocks the next take over"
	ok = ok and next_ok
	_rows.append("%s %s %s@%s: %.1f s%s" % [id, reaction, interrupt, at, held, "" if ok else " FAIL " + why])
	check(ok, "%s %s %s@%s: control back within %.0f s, next take over works (%s)" % [id, reaction, interrupt, at, FREE_WITHIN, why])
	return held if freed else INF


## Gets out if driving, walks well away, lets the street settle, clears the stage. True when the
## taken vehicle was still held by the carjacking after all that (no new TAKE OVER would be offered).
func _finish(taken: Vehicle) -> bool:
	var d := _yard.driving
	await wait_until(func() -> bool: return d.boarding == null, 60 * 10)
	if d.mode() == &"driving":
		d.exit()
		await wait_until(func() -> bool: return d.mode() == &"foot" and d.boarding == null, 60 * 10)
	_yard.rider.place(_home + Vector3(60, 0.02, 0), 0.0)
	await wait_until(func() -> bool: return _stage.jack._reaction_phase == &"" or _stage.jack._reaction_phase == &"chase", 60 * 15)
	await wait_physics_frames(10)
	var stale := _stage.jack.vehicle == taken and taken != null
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
	for id: StringName in [&"auto_rickshaw", &"commuter_bike", &"bus_lowfloor", &"police"]:
		await _run(id, Carjack.REACTION_FIGHT, "none", &"")
		await _run(id, Carjack.REACTION_FIGHT, "cancel", &"pull")
	await _done()
	return true
