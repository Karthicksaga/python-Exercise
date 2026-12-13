extends TestCase
## The aeroplane flight model (G-2001): stalls below the stall speed after a warning and recovers;
## takes off within the runway at full throttle; lands and stops; flaps lower the stall speed;
## touchdowns are judged by sink rate, gear and bank; auto-level, coordinated turns, nose-wheel
## steering and brakes; never a NaN under random inputs. Game time: stepped 1/30 s (the phones'
## physics rate) over flat ground at y = 0 (the gear's height is `agl`).

const STEP := 1.0 / 30.0


## One step over flat ground: moves `pos[0]` by the returned velocity.
func _step(f: PlaneFlight, stick: Vector2, rudder: float, pos: Array[Vector3]) -> void:
	var v := f.step(STEP, stick, rudder, pos[0].y)
	pos[0] += v * STEP
	if pos[0].y < 0.0:
		pos[0].y = 0.0


## In the air at `height` m flying north at `speed`, level, engine on.
func _flying(t: StringName, height: float, speed: float, pos: Array[Vector3]) -> PlaneFlight:
	var f := PlaneFlight.for_type(t)
	f.on_ground = false
	f.engine_on = true
	f.velocity = Vector3(0.0, 0.0, -speed)
	f.pitch = f.alpha_for_level(speed, 0.0)
	pos[0] = Vector3(0.0, height, 0.0)
	return f


## Stick that holds `height` (m) gently: the pilot trying to stay level as the speed bleeds away.
func _hold(f: PlaneFlight, height: float, pos: Array[Vector3]) -> Vector2:
	return Vector2(0.0, clampf((height - pos[0].y) * 0.04 - f.velocity.y * 0.25, -1.0, 1.0))


## Idle power, holding height: the speed bleeds off until the wing stalls. Returns
## [airspeed at the warning, airspeed at the stall] (-1 when it never happened).
func _bleed_to_stall(f: PlaneFlight, pos: Array[Vector3]) -> Array[float]:
	var h := pos[0].y
	f.throttle = 0.0
	f.thrust_level = 0.0
	var warned := -1.0
	var stall := -1.0
	for i in int(90.0 / STEP):
		_step(f, _hold(f, h, pos), 0.0, pos)
		if f.last_event == &"stall_warning" and warned < 0.0:
			warned = f.airspeed
		if f.last_event == &"stall":
			stall = f.airspeed
			break
	return [warned, stall]


func test_it_stalls_below_the_stall_speed_after_a_warning() -> bool:
	for t: StringName in [&"light", &"airliner"]:
		var pos: Array[Vector3] = [Vector3.ZERO]
		var f := _flying(t, 600.0, PlaneFlight.v_stall(t) * 1.6, pos)
		var got := _bleed_to_stall(f, pos)
		var vs := PlaneFlight.v_stall(t)
		assert_true(got[1] > 0.0, "%s: it stalled" % t)
		assert_true(got[1] <= vs * 1.03 and got[1] >= vs * 0.75, "%s: at about the stall speed (%.1f, v_stall %.0f)" % [t, got[1], vs])
		assert_true(got[0] > got[1], "%s: the warning came first, faster (%.1f)" % [t, got[0]])
		assert_true(f.stalled, "%s: stalled" % t)
	return true


func test_released_stick_and_power_recover_a_stall() -> bool:
	var pos: Array[Vector3] = [Vector3.ZERO]
	var f := _flying(&"light", 600.0, 40.0, pos)
	_bleed_to_stall(f, pos)
	assert_true(f.stalled, "stalled")
	var h0 := pos[0].y
	f.throttle = 1.0
	var recovered := -1.0
	for i in int(20.0 / STEP):
		_step(f, Vector2.ZERO, 0.0, pos)
		if not f.stalled and recovered < 0.0:
			recovered = float(i) * STEP
	assert_true(recovered >= 0.0 and recovered < 5.0, "the nose drops and the wing flies again (%.1f s)" % recovered)
	assert_true(h0 - pos[0].y < 80.0, "losing under 80 m (%.0f)" % (h0 - pos[0].y))
	assert_true(f.velocity.y > -1.5, "then flying level again (vy %.1f)" % f.velocity.y)
	assert_true(not f.stalled and not f.stall_warning, "no warning left")
	return true


func test_flaps_lower_the_stall_speed() -> bool:
	var f := PlaneFlight.for_type(&"light")
	assert_true(f.stall_speed(2) < f.stall_speed(1) and f.stall_speed(1) < f.stall_speed(0), "computed: %.1f, %.1f, %.1f" % [f.stall_speed(0), f.stall_speed(1), f.stall_speed(2)])
	assert_near(f.stall_speed(0), PlaneFlight.v_stall(&"light"), 0.01, "clean stall is the manifest's 24 m/s")
	# Flown: the same bleed with full flaps stalls clearly slower.
	var pos: Array[Vector3] = [Vector3.ZERO]
	var clean := _bleed_to_stall(_flying(&"light", 600.0, 38.0, pos), pos)
	var g := _flying(&"light", 600.0, 38.0, pos)
	g.flaps = 2
	g.flap_position = 1.0
	var full := _bleed_to_stall(g, pos)
	assert_true(full[1] > 0.0 and full[1] < clean[1] * 0.92, "full flaps stall slower (%.1f vs %.1f)" % [full[1], clean[1]])
	# And they cost speed: the same power flies slower with them down.
	var a := _flying(&"light", 600.0, 45.0, pos)
	var b := _flying(&"light", 600.0, 45.0, pos)
	b.flaps = 2
	b.flap_position = 1.0
	for f2: PlaneFlight in [a, b]:
		f2.throttle = 0.7
		f2.thrust_level = 0.7
		var p: Array[Vector3] = [Vector3(0.0, 600.0, 0.0)]
		for i in int(60.0 / STEP):
			_step(f2, Vector2.ZERO, 0.0, p)
	assert_true(b.airspeed < a.airspeed - 3.0, "flaps add drag (%.1f vs %.1f m/s)" % [b.airspeed, a.airspeed])
	return true


## Full throttle from a standstill, the nose raised at v_rotate. Returns the ground run to lift-off.
func _takeoff_run(t: StringName, pos: Array[Vector3]) -> float:
	var f := PlaneFlight.for_type(t)
	f.engine_on = true
	f.throttle = 1.0
	f.flaps = 1
	f.flap_position = 0.5
	pos[0] = Vector3.ZERO
	var run := -1.0
	for i in int(120.0 / STEP):
		var pull := 0.6 if f.airspeed >= PlaneFlight.v_rotate(t) else 0.0
		_step(f, Vector2(0.0, pull), 0.0, pos)
		if f.last_event == &"takeoff":
			run = -pos[0].z
		if run > 0.0 and pos[0].y > 15.0:
			break
	return run


func test_it_takes_off_within_the_runway_at_full_throttle() -> bool:
	var pos: Array[Vector3] = [Vector3.ZERO]
	var light := _takeoff_run(&"light", pos)
	assert_true(light > 50.0 and light < 1500.0, "light aircraft off within 1,500 m (%.0f m)" % light)
	assert_true(pos[0].y > 15.0, "and climbing")
	var big := _takeoff_run(&"airliner", pos)
	assert_true(big > 500.0 and big < 3000.0, "airliner off within 3,000 m (%.0f m; Chennai's long runway is 3.6 km)" % big)
	assert_true(big > light * 2.0, "the airliner needs a much longer run")
	return true


func test_no_lift_off_before_rotation_speed() -> bool:
	var f := PlaneFlight.for_type(&"light")
	f.engine_on = true
	f.throttle = 1.0
	var pos: Array[Vector3] = [Vector3.ZERO]
	var lifted_at := -1.0
	for i in int(25.0 / STEP):
		_step(f, Vector2(0.0, 1.0), 0.0, pos)
		if not f.on_ground and lifted_at < 0.0:
			lifted_at = f.airspeed
	assert_true(lifted_at >= PlaneFlight.v_rotate(&"light") * 0.85, "stick held back from the start: it lifts only near v_rotate (%.1f m/s)" % lifted_at)
	return true


## A hand-flown approach (3 degrees, 1.3 x the full-flap stall speed) from 40 m, a flare, brakes.
## Returns [distance from the threshold to the stop, touchdown sink, events seen].
func _land_light(pos: Array[Vector3]) -> Array:
	var f := PlaneFlight.for_type(&"light")
	var v_app := f.stall_speed(2) * 1.3
	f.on_ground = false
	f.engine_on = true
	f.flaps = 2
	f.flap_position = 1.0
	f.velocity = Vector3(0.0, -v_app * tan(0.05236), -v_app)
	f.pitch = f.alpha_for_level(v_app, 0.0) - 0.05
	f.throttle = 0.3
	f.thrust_level = 0.3
	var aim := 150.0
	pos[0] = Vector3(0.0, (aim + 40.0 / tan(0.05236)) * tan(0.05236), 40.0 / tan(0.05236))
	var events: Array[StringName] = []
	var sink := -1.0
	for i in int(200.0 / STEP):
		var stick := Vector2.ZERO
		var along := -pos[0].z
		if not f.on_ground:
			var glide := maxf(0.0, aim - along) * tan(0.05236)
			var want_vy := -f.ground_speed() * tan(0.05236) + (glide - pos[0].y) * 0.25
			if pos[0].y < 5.0:
				want_vy = -lerpf(0.5, 1.4, pos[0].y / 5.0)
				f.throttle = 0.0
			else:
				f.throttle = clampf(0.3 + (v_app - f.airspeed) * 0.1, 0.0, 1.0)
			var want_pitch := asin(clampf(want_vy / f.airspeed, -0.3, 0.3)) + f.alpha_for_level(f.airspeed, 0.0) + (want_vy - f.velocity.y) * 0.03
			stick.y = clampf((want_pitch - f.pitch) * 2.5, -1.0, 1.0)
		else:
			f.throttle = 0.0
			f.brakes = 0.7
		_step(f, stick, 0.0, pos)
		if f.last_event != &"":
			events.append(f.last_event)
			if f.last_event in [&"touchdown", &"hard_landing", &"crash"]:
				sink = f.last_sink
		if f.on_ground and f.ground_speed() < 0.1:
			break
	return [-pos[0].z, sink, events, f]


func test_light_lands_and_stops_within_1500_m() -> bool:
	var pos: Array[Vector3] = [Vector3.ZERO]
	var got := _land_light(pos)
	var events: Array[StringName] = got[2]
	var f: PlaneFlight = got[3]
	assert_true(events.has(&"touchdown"), "a soft touchdown (%s, sink %.2f m/s)" % [events, float(got[1])])
	assert_false(events.has(&"crash") or events.has(&"hard_landing"), "nothing hard")
	assert_true(f.on_ground and f.ground_speed() < 0.1, "stopped")
	assert_true(float(got[0]) > 0.0 and float(got[0]) < 1500.0, "within 1,500 m of the threshold (%.0f m)" % float(got[0]))
	return true


## Straight down onto the ground at `sink` m/s, flying at `speed`.
func _drop(sink: float, gear: bool, bank: float) -> StringName:
	var f := PlaneFlight.for_type(&"airliner")
	f.on_ground = false
	f.engine_on = true
	f.gear_down = gear
	f.gear_position = 1.0 if gear else 0.0
	f.velocity = Vector3(0.0, -sink, -70.0)
	f.pitch = 0.05
	f.roll = bank
	var pos: Array[Vector3] = [Vector3(0.0, sink * STEP * 3.0, 0.0)]
	for i in 10:
		f.roll = bank
		f.velocity.y = -sink
		_step(f, Vector2.ZERO, 0.0, pos)
		if f.last_event in [&"touchdown", &"hard_landing", &"crash"]:
			return f.last_event
	return &""


func test_touchdowns_are_judged_by_sink_gear_and_bank() -> bool:
	assert_eq(_drop(1.0, true, 0.0), &"touchdown", "1 m/s: a soft touchdown")
	assert_eq(_drop(4.0, true, 0.0), &"hard_landing", "4 m/s: a hard landing")
	assert_eq(_drop(7.0, true, 0.0), &"crash", "7 m/s: a crash")
	assert_eq(_drop(1.0, false, 0.0), &"hard_landing", "gear up, gently: a belly landing")
	assert_eq(_drop(3.0, false, 0.0), &"crash", "gear up, harder: a crash")
	assert_eq(_drop(1.0, true, 0.5), &"crash", "a wing in the ground: a crash")
	var f := PlaneFlight.for_type(&"airliner")
	f.on_ground = false
	f.gear_down = false
	var pos: Array[Vector3] = [Vector3(0.0, 200.0, 0.0)]
	f.velocity = Vector3(0.0, 0.0, -100.0)
	for i in int(10.0 / STEP):
		_step(f, Vector2.ZERO, 0.0, pos)
	assert_true(f.gear_position < 0.01, "the airliner's gear retracts in the air")
	var light := PlaneFlight.for_type(&"light")
	light.gear_down = false
	light.step(STEP, Vector2.ZERO, 0.0, 0.0)
	assert_true(light.gear_down, "the light aircraft's gear is fixed")
	return true


func test_auto_level_and_coordinated_turns() -> bool:
	var pos: Array[Vector3] = [Vector3.ZERO]
	var f := _flying(&"light", 300.0, 45.0, pos)
	f.throttle = 0.75
	f.thrust_level = 0.75
	for i in int(3.0 / STEP):
		_step(f, Vector2(1.0, 0.0), 0.0, pos)
	assert_true(f.roll > 0.5, "right stick banks right (%.2f)" % f.roll)
	var h0 := f.heading_deg()
	var max_slip := 0.0
	for i in int(4.0 / STEP):
		# Held at about 30 degrees of bank (released, it would roll level), a little back pressure.
		_step(f, Vector2(clampf((0.52 - f.roll) * 3.0, -1.0, 1.0), 0.15), 0.0, pos)
		max_slip = maxf(max_slip, absf(f.beta))
	var turned := wrapf(f.heading_deg() - h0, -180.0, 180.0)
	assert_true(turned > 20.0, "banked, it turns right (%.0f degrees)" % turned)
	assert_true(max_slip < 0.06, "coordinated: little sideslip (%.3f rad)" % max_slip)
	var h_before := pos[0].y
	for i in int(10.0 / STEP):
		_step(f, Vector2.ZERO, 0.0, pos)
	assert_true(absf(f.roll) < 0.05, "let go, the wings level (%.2f)" % f.roll)
	assert_true(absf(f.velocity.y) < 1.0, "and it holds its height (vy %.2f)" % f.velocity.y)
	assert_true(absf(pos[0].y - h_before) < 40.0, "near where it was (%.0f m)" % (pos[0].y - h_before))
	return true


func test_nose_wheel_steering_and_brakes() -> bool:
	var f := PlaneFlight.for_type(&"light")
	f.engine_on = true
	f.throttle = 0.35
	var pos: Array[Vector3] = [Vector3.ZERO]
	for i in int(5.0 / STEP):
		_step(f, Vector2.ZERO, 0.0, pos)
	assert_true(f.ground_speed() > 2.0, "taxiing (%.1f m/s)" % f.ground_speed())
	assert_near(f.yaw, 0.0, 0.001, "straight without rudder")
	for i in int(3.0 / STEP):
		_step(f, Vector2.ZERO, 1.0, pos)
	assert_true(f.heading_deg() > 30.0 and f.heading_deg() < 270.0, "right rudder steers right (%.0f degrees)" % f.heading_deg())
	assert_true(absf(f.velocity.dot(Vector3(cos(f.yaw), 0.0, -sin(f.yaw)))) < 0.01, "the wheels do not slide sideways")
	f.throttle = 0.0
	f.brakes = 1.0
	for i in int(4.0 / STEP):
		_step(f, Vector2.ZERO, 0.0, pos)
	assert_true(f.ground_speed() < 0.01, "brakes stop it")
	assert_true(f.on_ground, "still on the ground")
	return true


func test_no_nan_over_60_s_of_random_inputs() -> bool:
	for t: StringName in [&"light", &"airliner"]:
		var rng := RandomNumberGenerator.new()
		rng.seed = 2001
		var f := PlaneFlight.for_type(t)
		f.engine_on = true
		var pos: Array[Vector3] = [Vector3.ZERO]
		var stick := Vector2.ZERO
		var rud := 0.0
		var ok := true
		for i in int(60.0 / STEP):
			if i % 15 == 0:
				stick = Vector2(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0))
				rud = rng.randf_range(-1.0, 1.0)
				f.throttle = rng.randf()
				f.flaps = rng.randi_range(0, 2)
				f.gear_down = rng.randf() > 0.3
				f.brakes = rng.randf() if rng.randf() > 0.7 else 0.0
			if f.crashed:
				# Back on the ground and going again: the test is about numbers, not survival.
				f.crashed = false
				f.on_ground = true
				f.engine_on = true
				pos[0].y = 0.0
			_step(f, stick, rud, pos)
			var vals: Array[float] = [f.velocity.x, f.velocity.y, f.velocity.z, f.pitch, f.roll, f.yaw, f.airspeed, f.alpha, pos[0].x, pos[0].y, pos[0].z]
			for v in vals:
				if not is_finite(v):
					ok = false
			if f.airspeed > f.v_max * 2.0:
				ok = false
		assert_true(ok, "%s: every number finite and the speed sane for 60 s" % t)
	return true
