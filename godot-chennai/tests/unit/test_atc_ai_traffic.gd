extends TestCase
## The AI traffic scheduler (G-2205): caps by quality, deterministic for a seed, commands in the
## contract's shape, arrivals on the extended centreline with a gate, departures at a free gate,
## turnaround at the gate, despawn when the tower says gone. Game time: stepped 0.1 s by hand.

const Fx := preload("res://tests/support/atc_fixture.gd")
const Sim := preload("res://tests/support/atc_sim.gd")
const DT := 0.1


func test_caps_by_quality_and_platform() -> bool:
	assert_eq(AiTraffic.cap_for(&"low"), 3, "Low: 3")
	assert_eq(AiTraffic.cap_for(&"medium"), 4, "Medium: 4")
	assert_eq(AiTraffic.cap_for(&"high"), 6, "High: 6")
	assert_eq(AiTraffic.cap_for(&"high", true), 3, "a phone: 3 whatever the preset")
	return true


func test_spawn_commands_have_the_contract_shape() -> bool:
	var sim := Sim.new(11, 6)
	for i in int(400.0 / DT):
		sim.step(DT)
	var arrivals := 0
	var departures := 0
	for cmd in sim.commands:
		if cmd["op"] != &"spawn":
			continue
		for key: String in ["id", "type", "route", "phase"]:
			assert_true(cmd.has(key), "a spawn has %s" % key)
		assert_true(cmd["type"] in [&"light", &"airliner"], "a known type")
		assert_true(str(cmd["callsign"]) != "", "a callsign")
		var route: Array = cmd["route"]
		if cmd["phase"] == &"inbound":
			arrivals += 1
			assert_eq(route.size(), 4, "entry, final fix, threshold, far threshold")
			var entry := route[0] as Vector3
			assert_near(entry.z, 0.0, 0.5, "on the extended centreline")
			assert_true(entry.x < -4000.0, "out to the west, landing towards the east on 09 (x %.0f)" % entry.x)
			assert_near(entry.y, absf(entry.x - Fx.THR_09.x) * tan(deg_to_rad(AiTraffic.GLIDE_DEG)), 1.0, "on the glide path")
			assert_vec_near(Vector2((route[2] as Vector3).x, (route[2] as Vector3).z), Fx.THR_09, 0.5, "to the threshold")
		else:
			departures += 1
			assert_eq(cmd["phase"], &"parked", "a departure starts parked")
			var p := route[0] as Vector3
			var at_gate := false
			for x in Fx.GATE_X:
				at_gate = at_gate or Vector2(p.x, p.z).distance_to(Vector2(x, 400.0)) < 0.5
			assert_true(at_gate, "at a gate")
	assert_true(arrivals >= 1 and departures >= 1, "both kinds appear (%d arrivals, %d departures)" % [arrivals, departures])
	return true


func test_never_more_than_the_cap_and_gates_are_not_shared() -> bool:
	for cap: int in [3, 6]:
		var sim := Sim.new(5, cap)
		var most := 0
		for i in int(900.0 / DT):
			sim.step(DT)
			most = maxi(most, sim.traffic.active_count())
			var gates: Dictionary[Vector2, StringName] = {}
			for id in sim.toys:
				var t := sim.toys[id]
				if t.a.on_ground and t.a.speed < 0.1 and sim.tower.state_of(id) == &"parked":
					var g := t.a.flat().snapped(Vector2(1.0, 1.0))
					if gates.has(g):
						check(false, "%s and %s share a gate at %s" % [gates[g], id, g])
					gates[g] = id
		assert_true(most <= cap, "at most %d at once (saw %d)" % [cap, most])
		assert_eq(most, cap, "and the cap is reached (busy field)")
	return true


func test_deterministic_for_a_seed() -> bool:
	var a := Sim.new(42, 6)
	var b := Sim.new(42, 6)
	var c := Sim.new(43, 6)
	for i in int(300.0 / DT):
		a.step(DT)
		b.step(DT)
		c.step(DT)
	var ta := PackedStringArray()
	var tb := PackedStringArray()
	var tc := PackedStringArray()
	for m in a.radio:
		ta.append(str(m["text"]))
	for m in b.radio:
		tb.append(str(m["text"]))
	for m in c.radio:
		tc.append(str(m["text"]))
	assert_true(ta.size() > 10, "the radio is busy (%d lines)" % ta.size())
	assert_eq("\n".join(ta), "\n".join(tb), "the same seed gives the same radio")
	assert_true("\n".join(ta) != "\n".join(tc), "another seed gives other traffic")
	return true


func test_arrivals_turn_round_at_the_gate_and_leave() -> bool:
	var sim := Sim.new(3, 6)
	for i in int(1100.0 / DT):
		sim.step(DT)
	assert_true(int(sim.traffic.stats["turnarounds"]) >= 1, "an arrival turned round (%d)" % int(sim.traffic.stats["turnarounds"]))
	var turned_and_left := 0
	for id in sim.spawned_as:
		if sim.spawned_as[id] == &"inbound" and sim.taxied_at.has(id):
			turned_and_left += 1
			assert_true(sim.landed.has(id), "%s landed before taxiing out" % id)
			assert_true(sim.taxied_at[id] - sim.spawned_at[id] > AiTraffic.TURNAROUND_MIN, "%s stayed at the gate for its turnaround" % id)
	assert_true(turned_and_left >= 1, "and taxied out again (%d)" % turned_and_left)
	assert_true(int(sim.traffic.stats["despawned"]) >= 1, "departures that left were taken away")
	for id in sim.despawned_at:
		if sim.despawned_at[id] > sim.tower.time - 0.05:
			continue  # the tower forgets it on its next update
		assert_true(sim.tower.state_of(id) == &"", "%s is forgotten by the tower once gone" % id)
	return true
