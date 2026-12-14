## The bus route side job's rules (G-616, `BusRouteShift`): the bay, the doors only when stopped,
## the dwell with its boarding count, the timetable, skipped stops, speed near stops and in quiet
## zones, crashes, fares, pay and medal. A straight road running north (-z); poles on the left (west).
extends "res://tests/unit/rules/rules_test.gd"

const NORTH := Vector2(0, -1)
const DT := 1.0 / 30.0


## Three stops 300 m apart on a road north, poles 3 m to the west of the centre line.
func _shift(boarding: int = 2, alighting: int = 1) -> BusRouteShift:
	var stops: Array[BusRouteShift.Stop] = []
	var along := PackedFloat32Array([0.0, 300.0, 600.0])
	var dwells := PackedFloat32Array()
	for i in 3:
		dwells.append(BusRouteShift.dwell_for(alighting if i > 0 else 0, boarding if i < 2 else 0))
	var due := BusRouteShift.due_times(along, dwells)
	for i in 3:
		stops.append(BusRouteShift.Stop.make("Stop %d" % i, -3.0, -along[i], due[i], boarding if i < 2 else 0, alighting if i > 0 else 0, along[i]))
	return BusRouteShift.make("Test", stops, 600.0)


## Drives the front from `from` to `to` (z) at `speed` m/s, x fixed; returns the events.
func _drive(s: BusRouteShift, x: float, from: float, to: float, speed: float, zone: bool = false) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var z := from
	while z > to:
		z = maxf(to, z - speed * DT)
		out.append_array(s.step(DT, Vector2(x, z), NORTH, speed, zone))
	return out


## Stands still at `at` for `seconds`.
func _stand(s: BusRouteShift, at: Vector2, seconds: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in roundi(seconds / DT):
		out.append_array(s.step(DT, at, NORTH, 0.0))
	return out


func _types(events: Array[Dictionary]) -> Array[String]:
	var out: Array[String] = []
	for e in events:
		out.append(String(e["type"]))
	return out


## Serves stop `k` well: stand by its pole, doors open, wait the dwell, doors shut.
func _serve(s: BusRouteShift, k: int, gap: float = 1.0) -> Array[Dictionary]:
	var pole := s.stops[k].position()
	var at := pole + Vector2(gap, 0.0)
	var out: Array[Dictionary] = []
	out.append_array(s.step(DT, at, NORTH, 0.0))
	out.append_array(s.set_doors(true, 0.0))
	out.append_array(s.step(DT, at, NORTH, 0.0))
	out.append_array(_stand(s, at, BusRouteShift.dwell_for(s.stops[k].alighting, s.stops[k].boarding) + 2.0))
	out.append_array(s.set_doors(false, 0.0))
	return out


func test_kerb_side_and_bay_points() -> bool:
	ok(BusRouteShift.kerb_side(Vector2.ZERO, NORTH, Vector2(-2, 0)), "a pole to the west is on the left going north")
	no(BusRouteShift.kerb_side(Vector2.ZERO, NORTH, Vector2(2, 0)), "to the east is the wrong side")
	ok(BusRouteShift.kerb_side(Vector2.ZERO, Vector2(1, 0), Vector2(0, -2)), "going east, north is the left")
	ok(BusRouteShift.kerb_side(Vector2.ZERO, NORTH, Vector2(1.0, 0)), "a mark 1 m right of the door is still under the bus's left half (G-624)")
	no(BusRouteShift.kerb_side(Vector2.ZERO, NORTH, Vector2(BusRouteShift.KERB_SLACK + 0.1, 0)), "past the bus's middle: the wrong side")
	eq(BusRouteShift.bay_points(1.0, true), BusRouteShift.BAY_POINTS, "in the bay: all")
	eq(BusRouteShift.bay_points(BusRouteShift.BAY_GOOD, true), BusRouteShift.BAY_POINTS, "at the edge of the bay: all")
	ok(BusRouteShift.bay_points(10.0, true) > 0 and BusRouteShift.bay_points(10.0, true) < BusRouteShift.BAY_POINTS / 2 + 1, "further: fewer")
	eq(BusRouteShift.bay_points(BusRouteShift.BAY_FAR + 0.1, true), 0, "too far: none")
	eq(BusRouteShift.bay_points(1.0, false), 0, "wrong side: none")
	return true


func test_timetable_points_and_due_times() -> bool:
	eq(BusRouteShift.time_points(0.0), BusRouteShift.TIME_POINTS, "on time")
	eq(BusRouteShift.time_points(-BusRouteShift.EARLY_GRACE - 1.0), BusRouteShift.TIME_POINTS / 2, "a bit early: half")
	eq(BusRouteShift.time_points(BusRouteShift.LATE_GRACE * 3.0), 0, "very late: none")
	var due := BusRouteShift.due_times(PackedFloat32Array([0.0, 220.0, 440.0]), PackedFloat32Array([30.0, 6.0, 6.0]))
	eq(due[0], 0.0, "the first stop is the start")
	near(due[1], 220.0 / BusRouteShift.TIMETABLE_SPEED, 2, "the first stop's dwell is before the clock starts")
	near(due[2], 440.0 / BusRouteShift.TIMETABLE_SPEED + 6.0, 2, "later stops add the dwell between")
	return true


func test_a_good_stop_scores_everything_and_boards_people_for_their_fares() -> bool:
	var s := _shift(2, 0)
	var ev := _serve(s, 0)
	var t := _types(ev)
	ok(t.has("arrived") and t.has("served"), "arrived and served: %s" % [t])
	eq(t.count("boarded"), 2, "two passengers boarded")
	eq(s.aboard, 2, "aboard")
	eq(s.fares, 2 * TransitFare.ticket(600.0), "each paid the fare for the route")
	eq(s.score, BusRouteShift.STOP_POINTS, "a perfect stop: bay, time and dwell")
	eq(s.next, 1, "on to the next stop")
	return true


func test_doors_only_when_stopped_and_driving_off_open_costs() -> bool:
	var s := _shift()
	_drive(s, -1.0, 100.0, 80.0, 8.0)
	var ev := s.set_doors(true, 8.0)
	ok(_types(ev).has("doors_refused"), "opening while moving is refused")
	no(s.doors_open, "the doors stay shut")
	eq(s.score, -BusRouteShift.DOORS_MOVING_PENALTY, "and it costs")
	# At the first stop, doors open, then drive off before the dwell is done.
	_serve(s, 0)
	var before := s.score
	# Opening while standing between stops is allowed (no stop is served there).
	s.set_doors(true, 0.0)
	var off := s.step(DT, Vector2(-1.0, -100.0), NORTH, 5.0)
	ok(_types(off).has("doors"), "the doors shut when the bus drives off")
	no(s.doors_open, "shut")
	eq(s.score, before - BusRouteShift.MOVING_OPEN_PENALTY, "driving with the doors open costs")
	return true


func test_closing_early_leaves_people_behind_and_no_dwell_points() -> bool:
	var s := _shift(4, 0)
	var at := s.stops[0].position() + Vector2(1.0, 0.0)
	s.step(DT, at, NORTH, 0.0)
	s.set_doors(true, 0.0)
	_stand(s, at, 2.0)
	var ev := s.set_doors(false, 0.0)
	ok(_types(ev).has("served"), "the stop counts as served")
	eq(int(s.results[0]["dwell"]), 0, "no dwell points")
	ok(int(s.results[0]["left"]) > 0, "people left at the stop (%d)" % int(s.results[0]["left"]))
	ok(s.aboard < 4, "fewer aboard (%d)" % s.aboard)
	return true


func test_a_bad_bay_stop_scores_less() -> bool:
	var s := _shift(0, 0)
	_serve(s, 0, 11.0)
	var bay := int(s.results[0]["bay"])
	ok(bay < BusRouteShift.BAY_POINTS and bay > 0, "11 m away: part of the bay points (%d)" % bay)
	var s2 := _shift(0, 0)
	# The pole on the right: the bus is in the wrong lane.
	_serve(s2, 0, -6.0)
	eq(int(s2.results[0]["bay"]), 0, "the wrong side: no bay points")
	ok(not bool(s2.results[0]["kerb"]), "recorded as the wrong side")
	return true


func test_a_skipped_stop_costs_and_too_many_fail() -> bool:
	var s := _shift()
	_serve(s, 0)
	var before := s.score
	var ev := _drive(s, -1.0, 0.0, -340.0, 10.0)
	ok(_types(ev).has("skipped"), "driving past stop 1 skips it")
	eq(s.skips, 1, "one skipped")
	ok(s.score <= before - BusRouteShift.SKIP_PENALTY, "and it costs")
	eq(s.next, 2, "the next stop is the last")
	no(s.failed, "one skip does not fail")
	s.skips = BusRouteShift.MAX_SKIPS
	var ev2 := _drive(s, -1.0, -340.0, -700.0, 10.0)
	ok(_types(ev2).has("failed") and s.failed, "more than MAX_SKIPS fails the job")
	return true


func test_too_fast_near_a_stop_and_in_a_quiet_zone() -> bool:
	var s := _shift()
	_serve(s, 0)
	var before := s.score
	# 40 km/h through the last 60 m before stop 1.
	_drive(s, -1.0, -230.0, -295.0, 11.0)
	ok(s.score < before, "speeding near a stop costs (%d -> %d)" % [before, s.score])
	var s2 := _shift()
	_serve(s2, 0)
	var b2 := s2.score
	_drive(s2, -1.0, -70.0, -170.0, 9.0, true)
	ok(s2.score < b2, "over 25 km/h in a quiet zone costs")
	var s3 := _shift()
	_serve(s3, 0)
	var b3 := s3.score
	_drive(s3, -1.0, -70.0, -170.0, 9.0, false)
	eq(s3.score, b3, "the same speed between stops outside a zone is fine")
	return true


func test_timetable_early_and_late_at_a_stop() -> bool:
	var s := _shift(0, 0)
	_serve(s, 0)
	# Rush to stop 1 far too early.
	s.elapsed = 1.0
	_serve(s, 1)
	ok(int(s.results[1]["time"]) < BusRouteShift.TIME_POINTS, "early: fewer time points")
	var s2 := _shift(0, 0)
	_serve(s2, 0)
	s2.elapsed = s2.stops[1].due + BusRouteShift.LATE_GRACE * 3.0
	_serve(s2, 1)
	eq(int(s2.results[1]["time"]), 0, "very late: no time points")
	return true


func test_crashes_cost_and_the_end_pays_with_a_medal() -> bool:
	var s := _shift(2, 1)
	_serve(s, 0)
	s.crash("vehicle")
	s.crash("person")
	eq(s.crashes, 2, "two crashes counted")
	s.elapsed = s.stops[1].due
	_serve(s, 1)
	s.elapsed = s.stops[2].due
	var ev := _serve(s, 2)
	ok(_types(ev).has("completed") and s.done, "the last stop finishes the job")
	eq(s.aboard, 0, "everyone off at the end")
	var r := s.result()
	eq(int(r["max"]), 300, "100 a stop")
	eq(int(r["score"]), 300 - BusRouteShift.PERSON_PENALTY - BusRouteShift.VEHICLE_PENALTY, "all points but the crashes")
	eq(String(r["medal"]), Medals.SILVER, "230 of 300 is silver")
	eq(int(r["pay"]), s.fares + roundi(BusRouteShift.PAY_PER_STOP * 3 * s.share()), "fares plus the stops' pay")
	eq(BusRouteShift.medal_for(0.9), Medals.GOLD, "gold")
	eq(BusRouteShift.medal_for(0.5), Medals.BRONZE, "bronze")
	eq(BusRouteShift.medal_for(0.1), Medals.NONE, "none")
	return true


func test_hud_lines_explain_the_rules() -> bool:
	var s := _shift()
	var far := s.hud_lines(Vector2(0, 200))
	ok(far.size() >= 2, "lines")
	ok(far[0].contains("Stop 0") or far[0].contains("1/3"), "the stop and its number: %s" % far[0])
	var near_lines := s.hud_lines(s.stops[0].position() + Vector2(1, 10))
	ok("\n".join(near_lines).contains("kerb"), "near a stop: the bay rule: %s" % ["\n".join(near_lines)])
	s.step(DT, s.stops[0].position() + Vector2(1, 0), NORTH, 0.0)
	s.set_doors(true, 0.0)
	s.step(DT, s.stops[0].position() + Vector2(1, 0), NORTH, 0.0)
	ok("\n".join(s.hud_lines(s.stops[0].position())).contains("Boarding"), "serving: the boarding count")
	return true
