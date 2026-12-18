extends TestCase
## The police in play without the city (`PoliceWiring`, G-418, G-419), fed the player's state
## directly (no traffic, no randomness that matters: the spawn ring is fixed in open ground):
## a roadblock across the road ahead of a fast driver from four stars (never below), and the
## arrest of a player keeping still beside an officer.

const STEP := 1.0 / 60.0


func _police() -> PoliceWiring:
	var p := PoliceWiring.make(Combat.new(CombatWorld.new()))
	p.load_models = false
	root.add_child(p)
	return p


func _driving(x: float, z: float, vx: float) -> Dictionary:
	return {"x": x, "z": z, "speed": absf(vx), "vx": vx, "vz": 0.0, "on_foot": false, "vehicle_id": "car-start", "vehicle_kind": "car", "half_length": 2.0, "impact": 0.0, "allowed_kinds": []}


## Drive east at 15 m/s for `seconds`; returns the cars seen as roadblocks.
func _drive(p: PoliceWiring, seconds: float) -> int:
	var x := 0.0
	var blocks := 0
	for i in int(seconds / STEP):
		x += 15.0 * STEP
		p.step(STEP, _driving(x, 0.0, 15.0))
		for c in p.cars():
			if bool(c["roadblock"]):
				blocks += 1
				var ahead := float(c["x"]) - x
				check(ahead > 0.0, "the roadblock is ahead of the driver (%.0f m)" % ahead)
				return blocks
	return blocks


func test_a_roadblock_ahead_of_a_fast_driver_from_four_stars() -> bool:
	var p := _police()
	p.set_stars(4)
	assert_true(_drive(p, 40.0) > 0, "a car parks across the road ahead at four stars")
	p.queue_free()
	var q := _police()
	q.set_stars(3)
	assert_eq(_drive(q, 40.0), 0, "no roadblock at three stars")
	q.queue_free()
	return true


func test_keeping_still_beside_an_officer_is_an_arrest_with_the_fine() -> bool:
	var p := _police()
	p.stations = PackedVector2Array([Vector2(300, 0)])
	p.set_stars(1)
	var busts: Array[int] = []
	p.busted.connect(func(fine: int, _s: int, _at: Vector2, _y: float) -> void: busts.append(fine))
	var me := {"x": 0.0, "z": 0.0, "speed": 0.0, "vx": 0.0, "vz": 0.0, "on_foot": true, "vehicle_id": "", "vehicle_kind": "", "half_length": 0.0, "impact": 0.0, "allowed_kinds": []}
	for i in 60 * 60:
		p.step(STEP, me)
		p.combat.update(STEP, Combat.PlayerState.make(0.0, 0.0, 0.0))
		if not busts.is_empty():
			break
	assert_eq(busts.size(), 1, "busted")
	if not busts.is_empty():
		assert_eq(busts[0], Wanted.BUST_FINE[1], "the one-star fine")
	assert_eq(p.wanted.stars, 0, "not wanted after")
	assert_eq(p.cars().size(), 0, "no cars after")
	assert_near(float(p.last_bust.get("x", 0.0)), 300.0, 0.01, "released at the station")
	p.queue_free()
	return true


## G-720 (owner, 28 Nov 2026): stealing a vehicle does not bring the police at once. `_run` steps
## the police `seconds` of game time with the player moving at `vx` m/s east from `x0`.
func _run(p: PoliceWiring, seconds: float, x0: float = 0.0, vx: float = 0.0, vehicle: String = "car-start") -> void:
	var x := x0
	for i in int(seconds / STEP):
		x += vx * STEP
		var me := _driving(x, 0.0, vx)
		me["vehicle_id"] = vehicle
		p.step(STEP, me)


func _officer_at(p: PoliceWiring, x: float, z: float) -> void:
	var e := Combat.Enemy.new()
	e.id = 900
	e.group = Wanted.POLICE_GROUP + "test"
	e.x = x
	e.z = z
	p.combat.enemies.append(e)


func test_a_parked_car_taken_with_no_police_near_is_no_star_after_a_minute() -> bool:
	var p := _police()
	p.bystanders_see = func(_at: Vector2) -> bool: return true
	_run(p, 1.0)
	_run(p, 60.0, 0.0, 0.0, "car-1")
	assert_eq(p.last_crime, "vehicleTheft", "the theft was noticed by the rules")
	assert_eq(p.wanted.stars, 0, "no star even with a bystander near (owner's default)")
	assert_eq(p.cars().size(), 0, "no police car came")
	p.queue_free()
	return true


func test_a_carjacking_a_police_unit_sees_is_one_star_at_once() -> bool:
	var p := _police()
	_run(p, 0.5)
	_officer_at(p, 10.0, 0.0)
	assert_eq(p.report_theft("carjacking", Vector2.ZERO), &"now", "counted at once")
	assert_eq(p.wanted.stars, 1, "one star at once")
	p.queue_free()
	return true


func test_a_carjacking_a_witness_saw_is_a_star_after_the_delay_when_the_player_stays() -> bool:
	var p := _police()
	p.bystanders_see = func(_at: Vector2) -> bool: return true
	var shouts: Array[float] = []
	p.witness_shouted.connect(func(_c: String, _at: Vector2, s: float) -> void: shouts.append(s))
	_run(p, 0.5)
	assert_eq(p.report_theft("carjacking", Vector2.ZERO), &"later", "a witness report on its way")
	assert_true(shouts.size() == 1 and shouts[0] == Wanted.WITNESS_REPORT_AFTER, "the witness shouted once")
	_run(p, Wanted.WITNESS_REPORT_AFTER - 1.0, 0.0, 2.0)
	assert_eq(p.wanted.stars, 0, "no star before the delay")
	assert_eq(p.cars().size(), 0, "and no police car")
	_run(p, 2.0, (Wanted.WITNESS_REPORT_AFTER - 1.0) * 2.0, 2.0)
	assert_eq(p.wanted.stars, 1, "one star once the witness has called")
	assert_true(Wanted.WITNESS_REPORT_AFTER >= 15.0 and Wanted.WITNESS_REPORT_AFTER <= 25.0, "the delay is 15-25 s")
	p.queue_free()
	return true


func test_a_carjacking_a_witness_saw_is_no_star_when_the_player_drives_away() -> bool:
	var p := _police()
	p.bystanders_see = func(_at: Vector2) -> bool: return true
	_run(p, 0.5)
	p.report_theft("carjacking", Vector2.ZERO)
	_run(p, Wanted.WITNESS_REPORT_AFTER + 10.0, 0.0, 12.0)
	assert_true(12.0 * Wanted.WITNESS_REPORT_AFTER > Wanted.WITNESS_ESCAPE, "the player was past the escape distance in time")
	assert_eq(p.wanted.stars, 0, "got away before the call: no star")
	assert_eq(p.witness_reports.size(), 0, "the report is dropped")
	assert_eq(p.cars().size(), 0, "no police car")
	p.queue_free()
	return true


func test_an_unseen_carjacking_with_nobody_near_is_nothing_and_a_bus_counts_its_passengers() -> bool:
	var p := _police()
	_run(p, 0.5)
	assert_eq(p.report_theft("carjacking", Vector2.ZERO), &"none", "nobody saw it")
	_run(p, 40.0)
	assert_eq(p.wanted.stars, 0, "no star")
	assert_eq(p.cars().size(), 0, "police never spawn at 0 stars")
	assert_eq(p.report_theft("busHijack", Vector2.ZERO, 0), &"none", "an empty bus, nobody near")
	assert_eq(p.report_theft("busHijack", Vector2.ZERO, 3), &"later", "the passengers who ran are witnesses")
	_run(p, Wanted.WITNESS_REPORT_AFTER + 1.0)
	assert_eq(p.wanted.stars, 1, "the bus hijack is a star after the delay")
	p.queue_free()
	return true


func test_already_wanted_a_carjacking_counts_at_once_as_before() -> bool:
	var p := _police()
	_run(p, 0.5)
	p.set_stars(1)
	var before := p.wanted.points
	assert_eq(p.report_theft("carjacking", Vector2.ZERO), &"now", "already wanted: at once")
	assert_near(p.wanted.points - before, float(Wanted.CRIMES["carjacking"]["points"]), 0.001, "its heat counts as before")
	assert_eq(p.report_theft("carjacking", Vector2.ZERO), &"now", "again")
	assert_eq(p.wanted.stars, 2, "two carjackings while wanted make two stars (as before)")
	p.queue_free()
	return true


func test_street_police_cruisers_can_be_taken_and_officers_face_movement() -> bool:
	var p := _police()
	p.set_stars(3)
	var me := _driving(0.0, 0.0, 0.0)
	me["on_foot"] = true
	for i in 60 * 15:
		p.step(STEP, me)
		if not p.takeable_cars().is_empty() and p.officers().size() > 0:
			break
	var takeable := p.takeable_cars()
	assert_true(not takeable.is_empty(), "street police cruiser is takeable via Carjacking")
	if not takeable.is_empty():
		var info := p.take_car(int(takeable[0]["police_id"]))
		assert_true(not info.is_empty(), "take_car hands off the cruiser cleanly")
		assert_eq(p.takeable_cars().size(), takeable.size() - 1, "taken cruiser leaves PoliceWiring active pool")
	if p.officers().size() > 0:
		var o := p.officers()[0]
		var prev := Vector2(o.x, o.z)
		var ps := Combat.PlayerState.new()
		ps.x = 0.0
		ps.z = 0.0
		p.combat.update(0.1, ps)
		var delta := Vector2(o.x - prev.x, o.z - prev.y)
		if delta.length() > 0.05:
			var move_yaw := atan2(-delta.x, -delta.y)
			assert_true(absf(angle_difference(o.heading, move_yaw)) < 0.8, "moving officer faces walk direction")
		elif o.speed > 0.01:
			assert_true(delta.length() > 0.001, "non-zero gait speed matches actual position delta")
	p.queue_free()
	return true


func test_unarmed_police_actually_fight_and_dont_bust_mid_fight() -> bool:
	var p := _police()
	p.set_stars(1)
	_officer_at(p, 0.0, -1.2)
	var o := p.officers()[0]
	o.alerted = true
	var busts := 0
	p.busted.connect(func(_f: int, _s: int, _at: Vector2, _y: float) -> void: busts += 1)
	var strikes := 0
	var ps := Combat.PlayerState.make(0.0, 0.0, 0.0)
	var me := {"x": 0.0, "z": 0.0, "speed": 0.0, "vx": 0.0, "vz": 0.0, "on_foot": true, "fighting": true, "vehicle_id": "", "vehicle_kind": "", "half_length": 0.0, "impact": 0.0, "allowed_kinds": []}
	for i in 60 * 5:
		p.step(STEP, me)
		var evs := p.combat.update(STEP, ps)
		for ev: Dictionary in evs:
			if str(ev.get("type", "")) in ["enemyWindup", "enemyPunch"]:
				strikes += 1
	assert_true(strikes > 0, "1-star officer fights and throws blows (%d)" % strikes)
	assert_eq(busts, 0, "officer fights instead of busting mid-fight")
	p.queue_free()
	return true


func test_two_pursuing_police_cars_do_not_collapse_into_each_other() -> bool:
	var p := _police()
	p.set_stars(3)
	var me := _driving(0.0, 0.0, 0.0)
	me["on_foot"] = true
	for i in 60 * 12:
		p.step(STEP, me)
		if p.cars().size() >= 2:
			break
	assert_true(p.cars().size() >= 2, "two police cars dispatched at three stars")
	for i in 60 * 10:
		p.step(STEP, me)
		var list := p.cars()
		if list.size() >= 2:
			var a := Vector2(float(list[0]["x"]), float(list[0]["z"]))
			var b := Vector2(float(list[1]["x"]), float(list[1]["z"]))
			var gap := a.distance_to(b)
			assert_true(gap > 1.8, "the two police cars keep clear of each other (%.2f m)" % gap)
	p.queue_free()
	return true


## Owner's bug list, 18 Dec 2026: "cars drive on it" (a police car on the river under a bridge).
## A river east of x = 20 and the player swimming in it: no car is sent from the water and the
## cars cutting straight at the player stop at its edge.
func test_police_cars_stop_at_the_water_and_never_start_in_it() -> bool:
	var p := _police()
	p.in_water = func(at: Vector2) -> bool: return at.x > 20.0
	p.set_stars(2)
	var me := _driving(40.0, 0.0, 0.0)
	me["on_foot"] = true
	var furthest := -INF
	var seen := 0
	for i in 60 * 25:
		p.step(STEP, me)
		for c in p.cars():
			seen += 1
			furthest = maxf(furthest, float(c["x"]))
	assert_true(seen > 0, "police cars came for the swimmer")
	assert_true(furthest <= 20.0, "no police car is on the water (furthest east %.1f m)" % furthest)
	p.queue_free()
	return true


## A car whose ground is raised (a bridge deck over the river) is drawn at the deck's height and
## may cross the water there.
func test_a_police_car_on_a_deck_rides_at_its_height() -> bool:
	var p := _police()
	p.in_water = func(at: Vector2) -> bool: return at.x > 20.0
	p.ground_y = func(_at: Vector2, _near: float) -> float: return 6.0
	p.set_stars(2)
	var me := _driving(40.0, 0.0, 0.0)
	me["on_foot"] = true
	var furthest := -INF
	var lowest := INF
	for i in 60 * 25:
		p.step(STEP, me)
		for c in p.cars():
			furthest = maxf(furthest, float(c["x"]))
			lowest = minf(lowest, float(c["y"]))
	assert_true(furthest > 20.0, "a car on a deck crosses above the water (furthest east %.1f m)" % furthest)
	assert_true(is_equal_approx(lowest, 6.0), "the car is drawn on the deck, not the water under it (%.1f m)" % lowest)
	p.queue_free()
	return true
