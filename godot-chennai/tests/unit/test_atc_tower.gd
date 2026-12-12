extends TestCase
## The tower (G-2201…G-2206): runway in use from the wind, the runway lock, landing priority,
## departure spacing, taxi to the holding point with hold short, line-up and wait, take-off and
## landing clearances, go-arounds, vacating, crossing a runway, taxi give-way, incursion warnings,
## handoff, the arrival sequence and the player's request panel. Game time: the tower and the toy
## aircraft are stepped by hand, 0.1 s a step.

const Fx := preload("res://tests/support/atc_fixture.gd")
const DT := 0.1


func _tower() -> Tower:
	var t := Tower.new(Fx.airport())
	t.set_wind(90.0, 5.0)
	return t


static func _list(toys: Array, extra: Array[AtcAircraft] = []) -> Array[AtcAircraft]:
	var out: Array[AtcAircraft] = []
	for t: Variant in toys:
		out.append((t as Fx.Toy).a)
	out.append_array(extra)
	return out


func _run(tower: Tower, toys: Array, seconds: float, extra: Array[AtcAircraft] = []) -> void:
	for i in int(roundf(seconds / DT)):
		tower.update(DT, _list(toys, extra))
		for t: Variant in toys:
			Fx.step(t as Fx.Toy, tower, DT)


## Runs until `cond` is true (at most `seconds`); returns whether it became true.
func _run_until(tower: Tower, toys: Array, seconds: float, cond: Callable, extra: Array[AtcAircraft] = []) -> bool:
	for i in int(roundf(seconds / DT)):
		if cond.call() == true:
			return true
		tower.update(DT, _list(toys, extra))
		for t: Variant in toys:
			Fx.step(t as Fx.Toy, tower, DT)
	return cond.call() == true


static func _at_gate(i: int, id: StringName, callsign: String, kind: StringName = &"ai") -> Fx.Toy:
	var a := AtcAircraft.make(id, callsign, kind, Vector3(Fx.GATE_X[i], 0.0, 400.0), 0.0, 0.0, true, &"parked")
	a.type = &"airliner"
	return Fx.toy(a)


static func _at_hold(id: StringName, callsign: String, kind: StringName = &"ai") -> Fx.Toy:
	var a := AtcAircraft.make(id, callsign, kind, Vector3(-1550.0, 0.0, 80.0), 150.0, 0.0, true, &"taxi")
	a.type = &"airliner"
	return Fx.toy(a)


static func _keys(msgs: Array[Dictionary], to: StringName) -> PackedStringArray:
	var out := PackedStringArray()
	for m in msgs:
		if m["to"] == to:
			out.append(str(m["key"]))
	return out


func test_runway_in_use_follows_the_wind() -> bool:
	var t := Tower.new(Fx.airport())
	t.set_wind(270.0, 6.0)
	assert_eq(t.active_runway, "27", "a west wind lands on 27")
	t.set_wind(80.0, 6.0)
	assert_eq(t.active_runway, "09", "an east wind turns it to 09")
	assert_true(_keys(t.take_messages(), &"").has("atc.runway_change"), "all stations hear the change")
	t.set_wind(260.0, 1.0)
	assert_eq(t.active_runway, "09", "calm keeps the runway")
	t.set_wind(0.0, 6.0)
	assert_eq(t.active_runway, "09", "a pure crosswind does not swing it (hysteresis)")
	# A change waits while someone holds the runway.
	var dep := _at_hold(&"d1", "Kili 101")
	_run(t, [dep], DT)
	t.request(&"d1", &"takeoff")
	assert_eq(t.lock_id, &"d1", "the departure holds the runway")
	t.set_wind(270.0, 8.0)
	assert_eq(t.active_runway, "09", "no runway change under a departure")
	_run(t, [dep], 60.0)
	assert_eq(t.lock_id, &"", "released once airborne")
	assert_eq(t.active_runway, "27", "the waiting change happens after it")
	return true


func test_taxi_clearance_goes_to_the_holding_point_and_holds_short() -> bool:
	var t := _tower()
	var d := _at_gate(0, &"d1", "Kili 214")
	_run(t, [d], DT)
	t.request(&"d1", &"taxi")
	var c := t.clearance_for(&"d1")
	assert_eq(c["kind"], &"taxi_via", "taxi clearance")
	assert_eq(c["hold_short"], "09", "hold short of the runway in use")
	var route: Array = c["route"]
	assert_true(route.size() >= 4, "a route along the taxiways (%d points)" % route.size())
	assert_vec_near(route[route.size() - 1] as Vector2, Vector2(-1550.0, 80.0), 1.0, "ends at the holding point")
	for p: Variant in route:
		assert_false(t.active.contains(p as Vector2), "the taxi route never touches the runway (%s)" % [p])
	var msgs := t.take_messages()
	assert_eq(str(msgs[0]["text"]), "Kili 214, taxi to holding point runway 09 and hold short.", "the instruction, callsign first")
	assert_eq(str(msgs[1]["from"]), "Kili 214", "the AI reads back")
	assert_eq(str(msgs[1]["kind"]), "readback", "as a readback")
	assert_true(_run_until(t, [d], 400.0, func() -> bool: return t.state_of(&"d1") != &"taxi_out"), "it gets to the end of its route")
	assert_true(t.state_of(&"d1") in [&"holding", &"lined_up", &"takeoff"], "then holds short or goes (%s)" % t.state_of(&"d1"))
	assert_false(t.active.contains(d.a.flat()) and t.state_of(&"d1") == &"holding", "holding off the runway")
	return true


func test_landing_has_priority_over_takeoff() -> bool:
	var t := _tower()
	var dep := _at_hold(&"d1", "Kili 101")
	var arr := Fx.on_approach(t, &"a1", "Mayil 300", 2800.0)  # 40 s out
	_run(t, [dep, arr], DT)
	t.request(&"a1", &"landing")
	t.request(&"d1", &"takeoff")
	assert_eq(t.state_of(&"d1"), &"holding", "the departure waits")
	assert_eq(t.clearance_for(&"d1")["kind"], &"hold_short", "hold short")
	assert_true(_keys(t.take_messages(), &"d1").has("atc.hold_short_landing"), "told why: landing traffic")
	assert_true(_run_until(t, [dep, arr], 120.0, func() -> bool: return t.state_of(&"d1") in [&"lined_up", &"takeoff"]), "it goes after the landing")
	assert_true(arr.touched, "the arrival landed first")
	assert_true(t.state_of(&"a1") in [&"taxi_in", &"parked"], "and was off the runway (%s)" % t.state_of(&"a1"))
	# An arrival far out does not stop a departure.
	var t2 := _tower()
	var dep2 := _at_hold(&"d2", "Kili 102")
	var far := Fx.on_approach(t2, &"a2", "Mayil 301", 9000.0)  # about 130 s out
	_run(t2, [dep2, far], DT)
	t2.request(&"a2", &"landing")
	t2.request(&"d2", &"takeoff")
	assert_eq(t2.clearance_for(&"d2")["kind"], &"cleared_takeoff", "cleared with the arrival well out")
	return true


func test_one_aircraft_on_the_runway_and_departure_spacing() -> bool:
	var t := _tower()
	var d1 := _at_hold(&"d1", "Kili 101")
	var d2 := _at_hold(&"d2", "Kili 102")
	d2.a.pos = Vector3(-1600.0, 0.0, 200.0)
	d2.a.heading_deg = 0.0
	_run(t, [d1, d2], DT)
	t.request(&"d1", &"takeoff")
	t.request(&"d2", &"taxi")
	_run(t, [d1, d2], 0.5)
	t.request(&"d2", &"takeoff")
	assert_eq(t.clearance_for(&"d1")["kind"], &"cleared_takeoff", "the first is cleared")
	assert_false(t.clearance_for(&"d2")["kind"] in [&"cleared_takeoff", &"line_up"], "the second is not, while the first holds the runway")
	var first_off := -1.0
	var second_cleared := -1.0
	var max_on := 0
	for i in int(240.0 / DT):
		_run(t, [d1, d2], DT)
		max_on = maxi(max_on, t.occupants().size())
		if first_off < 0.0 and t.state_of(&"d1") == &"departed":
			first_off = t.time
		if second_cleared < 0.0 and t.clearance_for(&"d2").get("kind", &"") == &"cleared_takeoff":
			second_cleared = t.time
	assert_eq(max_on, 1, "never two on the runway")
	assert_true(first_off > 0.0 and second_cleared > 0.0, "both went (%.1f, %.1f)" % [first_off, second_cleared])
	assert_true(second_cleared - first_off >= Tower.DEP_SPACING - 0.2, "departures %.1f s apart (spacing %.0f)" % [second_cleared - first_off, Tower.DEP_SPACING])
	assert_eq(int(t.stats["departures"]), 2, "two departures")
	return true


func test_line_up_and_wait_during_spacing() -> bool:
	var t := _tower()
	var d := _at_hold(&"d1", "Kili 101")
	_run(t, [d], DT)
	t.last_departure_t = t.time - 10.0  # someone left 10 s ago
	t.request(&"d1", &"takeoff")
	assert_eq(t.clearance_for(&"d1")["kind"], &"line_up", "line up and wait")
	assert_eq(t.lock_id, &"d1", "lining up takes the runway")
	assert_true(_run_until(t, [d], 60.0, func() -> bool: return t.clearance_for(&"d1")["kind"] == &"cleared_takeoff"), "then cleared")
	assert_true(t.time - (t.last_departure_t) >= Tower.DEP_SPACING - 0.2, "after the spacing")
	return true


func test_cleared_arrival_goes_around_when_the_runway_is_not_clear() -> bool:
	var t := _tower()
	var arr := Fx.on_approach(t, &"a1", "Mayil 300", 3000.0)
	_run(t, [arr], DT)
	t.request(&"a1", &"landing")
	_run(t, [arr], 1.0)
	assert_eq(t.clearance_for(&"a1")["kind"], &"cleared_land", "cleared to land")
	assert_eq(t.lock_id, &"a1", "the landing holds the runway")
	t.take_messages()
	var me := AtcAircraft.make(&"me", "VT-MDS", &"player", Vector3(-1000.0, 0.0, 0.0), 0.0, 5.0, true)
	_run(t, [arr], DT, [me])
	assert_eq(t.clearance_for(&"a1")["kind"], &"go_around", "the arrival is sent round")
	var msgs := t.take_messages()
	assert_true(_keys(msgs, &"me").has("atc.incursion"), "the player is warned")
	assert_true(_keys(msgs, &"a1").has("atc.go_around_occupied"), "the arrival hears why")
	assert_eq(t.lock_id, &"", "the go-around gives the runway back")
	_run(t, [arr], 60.0, [me])
	assert_false(arr.touched, "it never lands on the occupied runway")
	assert_true(arr.went_around, "it went round")
	# Without a landing clearance at the last moment: round as well.
	var t2 := _tower()
	var blocker := AtcAircraft.make(&"b", "Kili 9", &"ai", Vector3(0.0, 0.0, 0.0), 90.0, 0.0, true)
	var arr2 := Fx.on_approach(t2, &"a2", "Mayil 301", 3000.0)
	_run(t2, [arr2], DT, [blocker])
	t2.request(&"a2", &"landing")
	_run(t2, [arr2], 45.0, [blocker])
	assert_eq(t2.clearance_for(&"a2")["kind"], &"go_around", "no clearance at %d s out: go around" % int(Tower.GO_AROUND_ETA))
	assert_true(_keys(t2.take_messages(), &"a2").has("atc.go_around_no_clearance"), "told why")
	assert_true(t2.go_arounds_of(&"a2") == 1, "counted")
	# The go-around is sequenced again and lands when the runway is free.
	_run(t2, [arr2], 160.0)
	assert_true(arr2.touched, "it lands on the second approach")
	return true


func test_landing_vacates_and_taxis_to_the_gate() -> bool:
	var t := _tower()
	var arr := Fx.on_approach(t, &"a1", "Mayil 300", 2000.0)
	_run(t, [arr], DT)
	t.assign_gate(&"a1", Vector2(150.0, 400.0), "4")
	t.request(&"a1", &"landing")
	assert_true(_run_until(t, [arr], 90.0, func() -> bool: return t.state_of(&"a1") == &"vacating"), "told to vacate after the rollout")
	var c := t.clearance_for(&"a1")
	assert_eq(c["kind"], &"taxi_via", "with a taxi route")
	assert_eq(c["gate"], "4", "to its gate")
	assert_contains(str(c["text"]), "stand 4", "the radio names the stand")
	assert_eq(t.lock_id, &"a1", "still holds the runway until off it")
	assert_true(_run_until(t, [arr], 60.0, func() -> bool: return t.state_of(&"a1") == &"taxi_in"), "off the runway")
	assert_eq(t.lock_id, &"", "runway released")
	assert_eq(t.clearance_for(&"a1")["kind"], &"vacated", "vacated")
	assert_true(_run_until(t, [arr], 300.0, func() -> bool: return t.state_of(&"a1") == &"parked"), "parked at the gate")
	assert_vec_near(arr.a.flat(), Vector2(150.0, 400.0), 2.0, "at stand 4")
	assert_eq(int(t.stats["landings"]), 1, "one landing")
	return true


func test_handoff_and_gone() -> bool:
	var t := _tower()
	var d := _at_hold(&"d1", "Kili 101")
	_run(t, [d], DT)
	t.request(&"d1", &"takeoff")
	assert_true(_run_until(t, [d], 120.0, func() -> bool: return t.state_of(&"d1") == &"departed"), "departs")
	assert_eq(t.clearance_for(&"d1")["kind"], &"handoff", "handed off")
	assert_true(_keys(t.take_messages(), &"d1").has("atc.handoff"), "frequency change on the radio")
	assert_true(_run_until(t, [d], 200.0, func() -> bool: return t.state_of(&"d1") == &"gone"), "gone past the leave radius")
	return true


func test_arrival_sequence_spaces_landings() -> bool:
	var t := _tower()
	var a1 := Fx.on_approach(t, &"a1", "Mayil 300", 6000.0)
	var a2 := Fx.on_approach(t, &"a2", "Mayil 301", 6500.0)
	var a3 := Fx.on_approach(t, &"a3", "Kuyil 302", 7000.0)
	var toys := [a1, a2, a3]
	_run(t, toys, DT)
	t.request(&"a1", &"landing")
	t.request(&"a2", &"landing")
	t.request(&"a3", &"landing")
	assert_eq(t.clearance_for(&"a2")["sequence"], 2, "number two")
	assert_eq(t.clearance_for(&"a3")["sequence"], 3, "number three")
	assert_true(float(t.clearance_for(&"a2")["delay_s"]) >= Tower.ARR_SPACING - 10.0, "number two is delayed for spacing")
	assert_true(float(t.clearance_for(&"a3")["delay_s"]) > float(t.clearance_for(&"a2")["delay_s"]), "number three more")
	assert_true(_keys(t.take_messages(), &"a2").has("atc.extend"), "told to extend")
	var touch: Dictionary = {}
	var max_on := 0
	for i in int(500.0 / DT):
		_run(t, toys, DT)
		max_on = maxi(max_on, t.occupants().size())
		for x: Variant in toys:
			var toy := x as Fx.Toy
			if toy.touched and not touch.has(toy.a.id):
				touch[toy.a.id] = t.time
	assert_eq(touch.size(), 3, "all three landed")
	assert_eq(max_on, 1, "one on the runway at a time")
	assert_eq(int(t.stats["go_arounds"]), 0, "no go-arounds when the sequence is flown")
	var times: Array = touch.values()
	times.sort()
	assert_true(float(times[1]) - float(times[0]) >= Tower.ARR_SPACING - 15.0 and float(times[2]) - float(times[1]) >= Tower.ARR_SPACING - 15.0, "landings spaced: %s" % [times])
	return true


func test_crossing_a_runway_waits_for_a_clearance() -> bool:
	var t := Tower.new(Fx.airport_with_crossing())
	t.set_wind(90.0, 5.0)
	var me := _at_gate(1, &"x1", "Kili 400")
	_run(t, [me], DT)
	# A taxi from the gate to the north apron crosses runway 09.
	var parts := t._split_at_runway(t._route(me.a.flat(), Vector2(-500.0, -300.0)))
	assert_eq(parts.size(), 2, "the route is split at the runway")
	var before: Array[Vector2] = parts[0]
	var hold := before[before.size() - 1]
	assert_false(t.active.contains(hold), "the split stops short of the runway")
	assert_true(hold.distance_to(Vector2(-500.0, 0.0)) > 30.0, "with room to spare (%.0f m)" % hold.distance_to(Vector2(-500.0, 0.0)))
	t._flights[&"x1"].flow = &"dep"
	t._taxi(t._flights[&"x1"], me.a, t._route(me.a.flat(), Vector2(-500.0, -300.0)), &"gate")
	assert_eq(t.clearance_for(&"x1")["hold_short"], "09", "told to hold short")
	# An arrival on short final keeps it waiting.
	var arr := Fx.on_approach(t, &"a1", "Mayil 300", 3500.0)
	t.request(&"a1", &"landing")
	assert_true(_run_until(t, [me, arr], 200.0, func() -> bool: return t.state_of(&"x1") == &"cross_wait"), "holds short")
	var crossed_while_landing := false
	var max_on := 0
	for i in int(300.0 / DT):
		_run(t, [me, arr], DT)
		max_on = maxi(max_on, t.occupants().size())
		if t.state_of(&"x1") == &"crossing" and t.state_of(&"a1") in [&"cleared", &"rollout"]:
			crossed_while_landing = true
	assert_false(crossed_while_landing, "never crosses during a landing")
	assert_eq(max_on, 1, "one on the runway at a time")
	assert_true(arr.touched, "the arrival landed")
	assert_true(me.a.pos.z < -100.0, "it crossed afterwards (z %.0f)" % me.a.pos.z)
	assert_eq(t.lock_id, &"", "and gave the runway back")
	return true


func test_ai_gives_way_to_traffic_ahead() -> bool:
	var t := _tower()
	var lead := AtcAircraft.make(&"p", "VT-MDS", &"player", Vector3(-700.0, 0.0, 200.0), 270.0, 0.0, true)
	var d := _at_gate(0, &"d1", "Kili 101")
	_run(t, [d], DT, [lead])
	t.request(&"d1", &"taxi")
	var held := _run_until(t, [d], 200.0, func() -> bool: return t.clearance_for(&"d1")["kind"] == &"hold_position", [lead])
	assert_true(held, "it holds behind the stopped player")
	assert_true(d.a.flat().distance_to(lead.flat()) <= Tower.TAXI_SEP + 1.0, "close behind")
	assert_true(d.a.flat().distance_to(lead.flat()) > 20.0, "but not on top of it")
	assert_true(_keys(t.take_messages(), &"d1").has("atc.hold_traffic"), "hold position, traffic")
	lead.pos = Vector3(-700.0, 0.0, 300.0)  # the player moves off the taxiway
	assert_true(_run_until(t, [d], 10.0, func() -> bool: return t.clearance_for(&"d1")["kind"] == &"taxi_via", [lead]), "and continues once clear")
	return true


func test_incursion_stops_a_slow_takeoff_and_warns_the_intruder() -> bool:
	var t := _tower()
	var d := _at_hold(&"d1", "Kili 101")
	_run(t, [d], DT)
	t.request(&"d1", &"takeoff")
	assert_true(_run_until(t, [d], 60.0, func() -> bool: return d.rolling and d.a.speed > 10.0), "rolling")
	t.take_messages()
	var me := AtcAircraft.make(&"me", "VT-MDS", &"player", Vector3(0.0, 0.0, 0.0), 0.0, 5.0, true)
	_run(t, [d], DT, [me])
	var msgs := t.take_messages()
	assert_true(_keys(msgs, &"me").has("atc.incursion"), "the intruder is warned")
	assert_true(_keys(msgs, &"d1").has("atc.abort_takeoff"), "the slow take-off is stopped")
	assert_eq(t.clearance_for(&"d1")["kind"], &"hold_position", "hold position")
	assert_eq(int(t.stats["aborts"]), 1, "one abort")
	_run(t, [d], 12.0, [me])
	assert_true(_keys(t.take_messages(), &"me").has("atc.incursion"), "warned again while it stays")
	me.pos = Vector3(0.0, 0.0, 200.0)
	assert_true(_run_until(t, [d], 60.0, func() -> bool: return t.state_of(&"d1") == &"departed", [me]), "cleared again once clear, and goes")
	# Above V1 it continues and is only told.
	var t2 := _tower()
	var d2 := _at_hold(&"d2", "Kili 102")
	_run(t2, [d2], DT)
	t2.request(&"d2", &"takeoff")
	assert_true(_run_until(t2, [d2], 60.0, func() -> bool: return d2.a.speed > Tower.V_ABORT + 2.0), "fast")
	t2.take_messages()
	var me2 := AtcAircraft.make(&"me", "VT-MDS", &"player", Vector3(1400.0, 0.0, 0.0), 0.0, 5.0, true)
	_run(t2, [d2], DT, [me2])
	var m2 := t2.take_messages()
	assert_true(_keys(m2, &"d2").has("atc.traffic_alert"), "a traffic alert")
	assert_eq(t2.clearance_for(&"d2")["kind"], &"cleared_takeoff", "the take-off goes on")
	return true


func test_entering_an_empty_runway_without_clearance_is_warned() -> bool:
	var t := _tower()
	var me := AtcAircraft.make(&"me", "VT-MDS", &"player", Vector3(0.0, 0.0, 100.0), 180.0, 5.0, true)
	t.update(DT, [me])
	assert_eq(t.take_messages().size(), 0, "nothing said off the runway")
	me.pos = Vector3(0.0, 0.0, 10.0)
	t.update(DT, [me])
	var msgs := t.take_messages()
	assert_true(_keys(msgs, &"me").has("atc.runway_entered"), "warned")
	assert_eq(str(msgs[0]["kind"]), "warning", "as a warning")
	assert_eq(int(t.stats["runway_warnings"]), 1, "counted")
	# A departure is not cleared onto the runway while the player is on it.
	var d := _at_hold(&"d1", "Kili 101")
	_run(t, [d], DT, [me])
	t.request(&"d1", &"takeoff")
	assert_eq(t.clearance_for(&"d1")["kind"], &"hold_short", "held short while the runway is occupied")
	return true


func test_player_session_offers_requests_by_context() -> bool:
	var t := _tower()
	var me := _at_gate(2, &"me", "VT-MDS", &"player")
	var s := PlayerAtcSession.new(t, &"me", "VT-MDS")
	_run(t, [me], DT)
	var labels := PackedStringArray()
	for o in s.options(me.a):
		labels.append(str(o["label"]))
	assert_eq(", ".join(labels), "PUSHBACK, TAXI, SAY AGAIN", "at the gate")
	assert_eq(s.next_step(me.a)["step"], &"request_taxi", "next: ask for taxi")
	var r := s.choose(&"taxi", me.a)
	assert_eq(str(r["said"]), "Chennai Tower, VT-MDS, request taxi.", "what the player says")
	assert_eq(str(r["reply"]), "VT-MDS, taxi to holding point runway 09 and hold short.", "the tower's reply")
	assert_contains(str(r["next"]), "holding point", "the next step")
	assert_eq((r["clearance"] as Dictionary)["kind"], &"taxi_via", "with the clearance")
	var again := s.choose(&"say_again", me.a)
	assert_eq(str(again["reply"]), "VT-MDS, I say again: VT-MDS, taxi to holding point runway 09 and hold short.", "say again repeats it")
	assert_true(_run_until(t, [me], 400.0, func() -> bool: return t.state_of(&"me") == &"holding"), "taxies to the holding point")
	var opts: Array[StringName] = []
	for o in s.options(me.a):
		opts.append(o["request"] as StringName)
	assert_true(opts.has(&"takeoff"), "TAKEOFF at the holding point")
	assert_eq(s.next_step(me.a)["step"], &"request_takeoff", "next: ask for take-off")
	var tk := s.choose(&"takeoff", me.a)
	assert_contains(str(tk["reply"]), "cleared for takeoff", "cleared")
	assert_true(_run_until(t, [me], 120.0, func() -> bool: return not me.a.on_ground), "airborne")
	opts.clear()
	for o in s.options(me.a):
		opts.append(o["request"] as StringName)
	assert_eq(opts, [&"say_again"] as Array[StringName], "rolling and climbing: only SAY AGAIN")
	_run(t, [me], 30.0)
	opts.clear()
	for o in s.options(me.a):
		opts.append(o["request"] as StringName)
	assert_true(opts.has(&"landing"), "LAND once handed off (%s)" % [opts])
	var ld := s.choose(&"landing", me.a)
	assert_contains(str(ld["reply"]), "number 1", "sequenced")
	opts.clear()
	for o in s.options(me.a):
		opts.append(o["request"] as StringName)
	assert_true(opts.has(&"go_around"), "GO AROUND on the approach")
	var ga := s.choose(&"go_around", me.a)
	assert_contains(str(ga["reply"]), "sequenced again", "the tower acknowledges the go-around")
	assert_eq(s.next_step(me.a)["step"], &"go_around", "next: fly the go-around")
	# A request that makes no sense is refused politely.
	var nope := s.choose(&"vacate", me.a)
	assert_contains(str(nope["reply"]), "unable", "unable")
	return true
