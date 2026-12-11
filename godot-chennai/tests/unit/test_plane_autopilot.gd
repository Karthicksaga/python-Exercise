extends TestCase
## The AI pilot (G-2003) flying the same `PlaneFlight` physics as the player: taxis a path and stops
## at its end; takes off from a 1,500 m strip, flies the circuit and lands on it, stopped on the
## runway; goes around when told and lands from the next circuit; an airliner departs and lands
## straight in on a long runway. Game time: fixed steps over flat ground at y = 0.

const STRIP := 1500.0


class Run:
	var pos := Vector3.ZERO
	var phases: Array[StringName] = []
	var events: Array[StringName] = []
	var max_height := 0.0
	var max_ground_speed := 0.0
	var seconds := 0.0


## Steps `ap` for at most `seconds` at `dt`, until `done` returns true (or it stops or crashes).
func _fly(ap: PlaneAutopilot, run: Run, seconds: float, dt: float, done: Callable) -> void:
	for i in int(seconds / dt):
		var v := ap.step(dt, run.pos, run.pos.y)
		run.pos += v * dt
		if run.pos.y < 0.0:
			run.pos.y = 0.0
		run.seconds += dt
		run.max_height = maxf(run.max_height, run.pos.y)
		if ap.flight.on_ground:
			run.max_ground_speed = maxf(run.max_ground_speed, ap.flight.ground_speed())
		if run.phases.is_empty() or run.phases[-1] != ap.phase:
			run.phases.append(ap.phase)
		if ap.flight.last_event != &"":
			run.events.append(ap.flight.last_event)
		if done.call() == true or ap.phase == &"crashed":
			return


func _circuit_and_land(t: StringName, length: float, heading: float, dt: float) -> void:
	var f := PlaneFlight.for_type(t)
	var ap := PlaneAutopilot.new(f)
	var thr := Vector3(120.0, 0.0, -40.0)
	ap.set_runway(thr, heading, length)
	f.yaw = PlaneFlight.yaw_for_heading(heading)
	var run := Run.new()
	run.pos = ap.world_point(Vector3(5.0, 0.0, 0.0))
	ap.take_off()
	_fly(ap, run, 1200.0, dt, func() -> bool: return ap.phase == &"stopped")
	var label := "%s at 1/%d s" % [t, roundi(1.0 / dt)]
	assert_eq(ap.phase, &"stopped", "%s: ended stopped (phases %s, events %s)" % [label, run.phases, run.events])
	for p: StringName in [&"takeoff_roll", &"climb", &"circuit", &"final", &"flare", &"rollout"]:
		check(run.phases.has(p), "%s: flew the %s" % [label, p])
	assert_true(run.events.has(&"takeoff") and run.events.has(&"touchdown"), "%s: took off and touched down softly (%s)" % [label, run.events])
	assert_false(run.events.has(&"crash") or run.events.has(&"hard_landing") or run.events.has(&"stall"), "%s: no crash, hard landing or stall" % label)
	assert_near(run.max_height, ap.circuit_height, ap.circuit_height * 0.15, "%s: the circuit at its height" % label)
	var r := ap.runway_frame(run.pos)
	assert_true(r.x > 0.0 and r.x < length, "%s: stopped on the runway (%.0f m from the threshold of %.0f)" % [label, r.x, length])
	assert_true(absf(r.z) < 8.0, "%s: on the centreline (%.1f m off)" % [label, r.z])
	assert_true(f.ground_speed() < 0.3, "%s: stopped" % label)


func test_light_takes_off_from_a_1500_m_strip_and_lands_on_it_from_a_circuit() -> bool:
	_circuit_and_land(&"light", STRIP, 0.0, 1.0 / 30.0)
	return true


func test_the_same_at_60_steps_a_second_on_another_heading() -> bool:
	_circuit_and_land(&"light", STRIP, 250.0, 1.0 / 60.0)
	return true


func test_an_airliner_flies_a_circuit_on_a_long_runway() -> bool:
	_circuit_and_land(&"airliner", 3600.0, 70.0, 1.0 / 30.0)
	return true


func test_it_taxis_a_path_within_its_speed_and_stops_at_the_end() -> bool:
	var f := PlaneFlight.for_type(&"light")
	var ap := PlaneAutopilot.new(f)
	var path: Array[Vector3] = [Vector3(0.0, 0.0, -10.0), Vector3(0.0, 0.0, -120.0), Vector3(80.0, 0.0, -120.0), Vector3(80.0, 0.0, -60.0)]
	ap.taxi(path)
	var run := Run.new()
	_fly(ap, run, 180.0, 1.0 / 30.0, func() -> bool: return ap.phase == &"stopped")
	assert_eq(ap.phase, &"stopped", "reached the end (%s after %.0f s)" % [run.pos, run.seconds])
	assert_true(run.pos.distance_to(path[-1]) < 3.0, "within 3 m of the end (%.1f m)" % run.pos.distance_to(path[-1]))
	assert_true(run.max_ground_speed <= ap.taxi_speed + 1.0, "within the taxi speed (%.1f m/s)" % run.max_ground_speed)
	assert_true(f.on_ground and run.max_height < 0.01, "on the ground all along")
	assert_true(f.heading_deg() > 150.0 and f.heading_deg() < 210.0, "facing the last leg's way, south (%.0f)" % f.heading_deg())
	return true


func test_go_around_on_command_then_lands_from_the_next_circuit() -> bool:
	var f := PlaneFlight.for_type(&"light")
	var ap := PlaneAutopilot.new(f)
	ap.set_runway(Vector3.ZERO, 0.0, STRIP)
	var run := Run.new()
	ap.take_off()
	_fly(ap, run, 600.0, 1.0 / 30.0, func() -> bool: return ap.phase == &"final" and run.pos.y < 40.0)
	assert_eq(ap.phase, &"final", "on final")
	ap.go_around()
	assert_eq(ap.phase, &"go_around", "going around")
	var low := run.pos.y
	_fly(ap, run, 60.0, 1.0 / 30.0, func() -> bool: return run.pos.y > low + 60.0)
	assert_true(run.pos.y > low + 60.0, "climbing away (%.0f m)" % run.pos.y)
	assert_false(run.events.has(&"touchdown"), "without touching down")
	_fly(ap, run, 900.0, 1.0 / 30.0, func() -> bool: return ap.phase == &"stopped")
	assert_eq(ap.phase, &"stopped", "landed from the next circuit (%s)" % [run.phases])
	var r := ap.runway_frame(run.pos)
	assert_true(r.x > 0.0 and r.x < STRIP and absf(r.z) < 8.0, "on the runway (%.0f, %.1f)" % [r.x, r.z])
	assert_false(run.events.has(&"crash") or run.events.has(&"hard_landing"), "softly (%s)" % [run.events])
	return true


func test_an_airliner_departs_then_another_lands_straight_in() -> bool:
	var f := PlaneFlight.for_type(&"airliner")
	var ap := PlaneAutopilot.new(f)
	var runway := {"length": 3600.0, "ends": [
		{"ident": "07", "threshold": Vector2(0.0, 0.0), "heading_deg": 70.0},
		{"ident": "25", "threshold": Vector2(3600.0 * sin(deg_to_rad(70.0)), -3600.0 * cos(deg_to_rad(70.0))), "heading_deg": 250.0},
	]}
	assert_true(ap.set_runway_end(runway, "25", 0.0), "reads an AirportData runway end")
	assert_false(ap.set_runway_end(runway, "99", 0.0), "no such end")
	f.yaw = PlaneFlight.yaw_for_heading(250.0)
	var run := Run.new()
	run.pos = ap.world_point(Vector3(5.0, 0.0, 0.0))
	ap.take_off(&"depart")
	_fly(ap, run, 300.0, 1.0 / 30.0, func() -> bool: return ap.phase == &"cruise")
	assert_eq(ap.phase, &"cruise", "departed and levelled off (%s)" % [run.phases])
	assert_near(run.pos.y, ap.cruise_height, 60.0, "at its cruise height")
	assert_near(f.heading_deg(), 250.0, 5.0, "on the runway heading")
	assert_true(f.gear_position < 0.05 and f.flaps == 0, "gear and flaps up")
	# An arrival: 12 km out on the extended centreline of 07, 600 m up, cleaned up.
	var g := PlaneFlight.for_type(&"airliner")
	var arr := PlaneAutopilot.new(g)
	assert_true(arr.set_runway_end(runway, "07", 0.0), "07")
	var start := arr.world_point(Vector3(-12000.0, 600.0, 300.0))
	g.on_ground = false
	g.engine_on = true
	g.gear_down = false
	g.gear_position = 0.0
	g.yaw = PlaneFlight.yaw_for_heading(70.0)
	g.velocity = Vector3(sin(deg_to_rad(70.0)), 0.0, -cos(deg_to_rad(70.0))) * 100.0
	g.pitch = g.alpha_for_level(100.0, 0.0)
	g.throttle = 0.5
	g.thrust_level = 0.5
	var run2 := Run.new()
	run2.pos = start
	arr.land(start, true)
	_fly(arr, run2, 900.0, 1.0 / 30.0, func() -> bool: return arr.phase == &"stopped")
	assert_eq(arr.phase, &"stopped", "landed straight in (%s, %s)" % [run2.phases, run2.events])
	var r := arr.runway_frame(run2.pos)
	assert_true(r.x > 0.0 and r.x < 3600.0 and absf(r.z) < 10.0, "on the runway (%.0f, %.1f)" % [r.x, r.z])
	assert_false(run2.events.has(&"crash") or run2.events.has(&"hard_landing"), "softly (%s)" % [run2.events])
	return true
