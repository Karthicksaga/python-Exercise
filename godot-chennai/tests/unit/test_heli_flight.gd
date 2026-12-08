extends TestCase
## The player's helicopter flight model (G-1502): no lift until the rotor spools up; the collective
## climbs, sinks and holds height when let go; the stick flies along the nose and turns it; let go,
## it slows to a hover; the ceiling holds; landings and wall hits are judged by speed.
## Game time: stepped 1/30 s (the phones' physics rate).

const STEP := 1.0 / 30.0


## Runs `seconds`; `agl` is tracked as height above a flat ground at 0, the body taken at its
## velocity; the ground stops it.
func _fly(f: HeliFlight, seconds: float, stick: Vector2, lift: float, h: Array[float]) -> void:
	for i in int(seconds / STEP):
		var v := f.step(STEP, stick, lift, h[0])
		h[0] += v.y * STEP
		if h[0] <= 0.0:
			h[0] = 0.0
			f.grounded = true
		else:
			f.grounded = false
		f.velocity = Vector3(v.x, 0.0 if f.grounded and v.y < 0.0 else v.y, v.z)


func test_no_lift_until_the_rotor_spools_up() -> bool:
	var f := HeliFlight.new()
	var h: Array[float] = [0.0]
	_fly(f, 2.0, Vector2.ZERO, 1.0, h)
	assert_near(h[0], 0.0, 0.001, "engine off: UP does nothing")
	f.engine_on = true
	_fly(f, 1.0, Vector2.ZERO, 1.0, h)
	assert_near(h[0], 0.0, 0.001, "spooling: still on the skids after 1 s")
	_fly(f, 4.0, Vector2.ZERO, 1.0, h)
	assert_true(h[0] > 5.0, "spooled up, UP lifts it (%.1f m)" % h[0])
	return true


func test_collective_climbs_sinks_and_holds() -> bool:
	var f := HeliFlight.new()
	f.engine_on = true
	f.power = 1.0
	var h: Array[float] = [0.0]
	_fly(f, 5.0, Vector2.ZERO, 1.0, h)
	var after_climb := h[0]
	assert_true(after_climb > 25.0 and after_climb < 45.0, "about 8 m/s up (%.1f m in 5 s)" % after_climb)
	_fly(f, 3.0, Vector2.ZERO, 0.0, h)
	var held := h[0]
	_fly(f, 5.0, Vector2.ZERO, 0.0, h)
	assert_near(h[0], held, 0.5, "let go, it holds its height (auto-hover)")
	_fly(f, 2.0, Vector2.ZERO, -1.0, h)
	assert_true(h[0] < held - 5.0, "DOWN sinks it")
	return true


func test_stick_flies_along_the_nose_turns_and_settles_to_a_hover() -> bool:
	var f := HeliFlight.new()
	f.engine_on = true
	f.power = 1.0
	f.grounded = false
	var h: Array[float] = [30.0]
	_fly(f, 8.0, Vector2(0.0, 1.0), 0.0, h)
	assert_near(f.forward_speed(), HeliFlight.MAX_FORWARD, 2.0, "full stick reaches top speed")
	assert_true(f.velocity.z < -30.0, "flies along its nose (north at yaw 0)")
	assert_true(f.pitch > 0.1, "the nose tips down at speed (drawn)")
	var yaw0 := f.yaw
	_fly(f, 1.0, Vector2(1.0, 1.0), 0.0, h)
	assert_true(f.yaw < yaw0 - 0.2, "right turns the nose right (yaw falls)")
	assert_true(f.roll > 0.05, "banks into the turn")
	_fly(f, 8.0, Vector2.ZERO, 0.0, h)
	assert_true(Vector2(f.velocity.x, f.velocity.z).length() < 0.5, "let go, it slows to a hover")
	assert_near(h[0], 30.0, 1.0, "at the same height")
	return true


func test_back_is_slow_and_skids_hold_on_the_ground() -> bool:
	var f := HeliFlight.new()
	f.engine_on = true
	f.power = 1.0
	var h: Array[float] = [0.0]
	_fly(f, 3.0, Vector2(1.0, 1.0), 0.0, h)
	assert_true(Vector2(f.velocity.x, f.velocity.z).length() < 0.01, "on the ground the stick neither slides nor flies it")
	assert_near(f.yaw, 0.0, 0.001, "nor turns it")
	f.grounded = false
	h[0] = 20.0
	_fly(f, 8.0, Vector2(0.0, -1.0), 0.0, h)
	assert_near(-f.forward_speed(), HeliFlight.MAX_FORWARD * HeliFlight.BACK_SHARE, 1.5, "backwards a third of top speed")
	return true


func test_the_ceiling_holds() -> bool:
	var f := HeliFlight.new()
	f.engine_on = true
	f.power = 1.0
	f.ceiling = HeliFlight.ceiling_for(QualitySettings.LOW)
	var h: Array[float] = [0.0]
	_fly(f, 40.0, Vector2.ZERO, 1.0, h)
	assert_true(h[0] <= f.ceiling + 2.5, "UP held for 40 s stops at the Low ceiling (%.1f of %.0f m)" % [h[0], f.ceiling])
	assert_true(h[0] >= f.ceiling - 3.0, "and gets there")
	assert_true(HeliFlight.ceiling_for(QualitySettings.LOW) < HeliFlight.ceiling_for(QualitySettings.HIGH), "phones fly lower than desktops")
	return true


func test_engine_off_in_the_air_it_comes_down() -> bool:
	var f := HeliFlight.new()
	f.engine_on = true
	f.power = 1.0
	f.grounded = false
	var h: Array[float] = [40.0]
	f.engine_on = false
	_fly(f, 10.0, Vector2.ZERO, 0.0, h)
	assert_true(h[0] < 1.0, "no power: it falls (%.1f m)" % h[0])
	return true


func test_impacts_are_judged_by_speed() -> bool:
	assert_eq(HeliFlight.impact(2.0, true), &"none", "a soft landing")
	assert_eq(HeliFlight.impact(6.0, true), &"hard", "a hard landing is felt")
	assert_eq(HeliFlight.impact(10.0, true), &"crash", "falling onto the ground fast is a crash")
	assert_eq(HeliFlight.impact(5.0, false), &"hard", "a wall at 5 m/s is felt")
	assert_eq(HeliFlight.impact(HeliFlight.CRASH_SPEED + 1.0, false), &"crash", "a building fast is a crash")
	return true


func test_full_down_sets_it_down_softly() -> bool:
	var f := HeliFlight.new()
	f.engine_on = true
	f.power = 1.0
	f.grounded = false
	var h: Array[float] = [40.0]
	var touch := 0.0
	for i in int(30.0 / STEP):
		var v := f.step(STEP, Vector2.ZERO, -1.0, h[0])
		h[0] += v.y * STEP
		if h[0] <= 0.0:
			touch = -v.y
			break
		f.velocity = v
	assert_true(touch > 0.0, "it came down")
	assert_eq(HeliFlight.impact(touch, true), &"none", "the flare lands it softly (%.1f m/s)" % touch)
	return true
