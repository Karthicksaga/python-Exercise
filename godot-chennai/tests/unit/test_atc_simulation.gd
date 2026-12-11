extends TestCase
## Twenty simulated minutes at the airfield (G-2201…G-2206): up to six AI aircraft from the
## scheduler, flown by the toy mover by their clearances, and a scripted player who now and then
## blunders onto the runway while it is in use. Checks, every step: never two AI aircraft on the
## runway together, no AI aircraft rolls onto the runway while the player is on it, never more than
## the cap. At the end: every arrival landed or went around (and those with time to spare landed),
## every departure that taxied out left, each blunder was warned. Game time, 0.1 s steps.

const Fx := preload("res://tests/support/atc_fixture.gd")
const Sim := preload("res://tests/support/atc_sim.gd")
const DT := 0.1
const MINUTES := 20.0
const CAP := 6
## The player waits by the runway here (x, z) and blunders onto it at these times, once the
## runway is being used for a landing or a take-off.
const PLAYER_WAIT := Vector2(-1000.0, 50.0)
const BLUNDERS: Array[float] = [240.0, 600.0, 960.0]
const PLAYER_SPEED := 10.0
const STAY := 20.0


func test_twenty_minutes_of_traffic_with_a_blundering_player() -> bool:
	var sim := Sim.new(2026, CAP)
	var me := AtcAircraft.make(&"me", "VT-MDS", &"player", Vector3(PLAYER_WAIT.x, 0.0, PLAYER_WAIT.y), 0.0, 0.0, true)
	var extra: Array[AtcAircraft] = [me]
	var blunder := 0
	var player_mode := &"wait"
	var mode_t := 0.0
	var entered_at: Array[float] = []
	var left_at: Array[float] = []
	var both_ai := 0
	var ai_entered_on_player := 0
	var most := 0
	var on_before: Dictionary[StringName, bool] = {}
	var me_on := false
	var steps := int(MINUTES * 60.0 / DT)
	for i in steps:
		var t := sim.tower.time
		# The scripted player.
		match player_mode:
			&"wait":
				if blunder < BLUNDERS.size() and t >= BLUNDERS[blunder] and sim.tower.lock_id != &"" and sim.tower.lock_kind in [&"land", &"takeoff"]:
					player_mode = &"enter"
			&"enter":
				me.heading_deg = 0.0
				me.speed = PLAYER_SPEED
				me.pos.z = maxf(0.0, me.pos.z - PLAYER_SPEED * DT)
				if me.pos.z <= 0.0:
					player_mode = &"stay"
					mode_t = t
			&"stay":
				me.speed = 0.0
				if t - mode_t >= STAY:
					player_mode = &"leave"
			&"leave":
				me.heading_deg = 180.0
				me.speed = PLAYER_SPEED
				me.pos.z = minf(PLAYER_WAIT.y, me.pos.z + PLAYER_SPEED * DT)
				if me.pos.z >= PLAYER_WAIT.y:
					me.speed = 0.0
					player_mode = &"wait"
					blunder += 1
		sim.step(DT, extra)
		# Runway checks after everyone moved.
		var now_me := me.on_ground and sim.tower.active.contains(me.flat())
		if now_me and not me_on:
			entered_at.append(sim.tower.time)
		if me_on and not now_me:
			left_at.append(sim.tower.time)
		var ai_on := 0
		for id in sim.toys:
			var a := sim.toys[id].a
			var on := a.on_ground and sim.tower.active.contains(a.flat())
			if on:
				ai_on += 1
				if not on_before.get(id, false) and now_me:
					ai_entered_on_player += 1
			on_before[id] = on
		if ai_on > 1:
			both_ai += 1
		me_on = now_me
		most = maxi(most, sim.traffic.active_count())
	assert_eq(both_ai, 0, "never two AI aircraft on the runway together (steps with two: %d)" % both_ai)
	assert_eq(ai_entered_on_player, 0, "no AI aircraft rolled onto the runway while the player was on it")
	assert_true(most <= CAP, "at most %d aircraft (saw %d)" % [CAP, most])
	# Arrivals.
	var arrivals := 0
	var landed := 0
	var with_time := 0
	for id in sim.spawned_as:
		if sim.spawned_as[id] != &"inbound":
			continue
		var age := sim.tower.time - sim.spawned_at[id]
		if age < 180.0:
			continue  # still on its first approach when the clock stops
		arrivals += 1
		var ok := sim.landed.has(id) or sim.went_around.has(id)
		assert_true(ok, "arrival %s landed or went around" % id)
		if sim.landed.has(id):
			landed += 1
		if age > 420.0:
			with_time += 1
			assert_true(sim.landed.has(id), "arrival %s, with %.0f s, landed in the end" % [id, age])
	assert_true(arrivals >= 4, "a busy sky: %d arrivals" % arrivals)
	# Departures.
	var departures := 0
	for id in sim.taxied_at:
		if sim.tower.time - sim.taxied_at[id] < 360.0:
			continue
		departures += 1
		assert_true(sim.despawned_at.has(id) or sim.tower.state_of(id) in [&"departed", &"gone"], "departure %s left (%s)" % [id, sim.tower.state_of(id)])
	assert_true(departures >= 4, "a busy field: %d departures" % departures)
	# The blunders.
	assert_eq(blunder, BLUNDERS.size(), "the player blundered %d times" % BLUNDERS.size())
	assert_eq(entered_at.size(), BLUNDERS.size(), "entering the runway each time")
	assert_eq(left_at.size(), BLUNDERS.size(), "and leaving it again")
	for k in entered_at.size():
		var warned := _warned(sim, entered_at[k])
		assert_true(warned, "blunder %d at %.0f s was warned at once" % [k + 1, entered_at[k]])
	assert_true(int(sim.tower.stats["incursions"]) >= BLUNDERS.size(), "incursions counted (%d)" % int(sim.tower.stats["incursions"]))
	print("    [atc sim] arrivals %d (landed %d), departures %d, landings %d, take-offs %d, go-arounds %d, aborts %d, incursions %d, radio lines %d" % [
		arrivals, landed, departures, int(sim.tower.stats["landings"]), int(sim.tower.stats["departures"]), int(sim.tower.stats["go_arounds"]),
		int(sim.tower.stats["aborts"]), int(sim.tower.stats["incursions"]), sim.radio.size()])
	return true


## Whether the player heard an incursion warning within a few steps of entering the runway (the
## sim stamps each logged line with the tower's time).
static func _warned(sim: Sim, entered: float) -> bool:
	for m in sim.radio:
		if m["to"] == &"me" and str(m["key"]) == "atc.incursion" and absf(float(m["t"]) - entered) <= 0.25:
			return true
	return false
