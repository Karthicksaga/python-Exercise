extends TestCase
## The helicopters' rotor and crash rules, without scenes (owner, 13 Dec 2026: "the wings seem
## static, I need to see them rotate"; "when the helicopter hits a building I expect a proper crash
## with fire"):
## - a rotor never turns so far in one drawn frame that it strobes (still, flickering or backwards)
##   at 24, 30, 60 or 144 FPS, and still turns clearly at full power; the blur follows the power;
## - the crash's fall bounces off a wall, falls, tips over and comes down once; a crash on the
##   ground starts down;
## - the police helicopter's rules: `crash()` takes it down (no light, no fire) and no other comes
##   for `DOWN_FOR` s; something ahead makes it climb.

## The crash fall (by path: usable before the class cache knows `HeliCrashFall`).
const CrashFall := preload("res://src/vehicles/aircraft/heli_crash_fall.gd")


## The turn a frame as a share of the angle between two blades.
static func _share(rate: float, fps: float, blades: int) -> float:
	return HeliModel.frame_step(rate, 1.0, 1.0 / fps, blades) / (TAU / blades)


func test_the_rotors_never_strobe_and_still_turn() -> bool:
	for fps: float in [24.0, 30.0, 45.0, 60.0, 90.0, 144.0]:
		var main := _share(HeliModel.MAIN_SPIN, fps, HeliModel.MAIN_BLADES)
		var tail := _share(HeliModel.TAIL_SPIN, fps, HeliModel.TAIL_BLADES)
		# Below 0.3 of a blade gap a frame reads as forwards; at 0.5 it looks still, above it backwards.
		assert_true(main <= 0.3 and main >= 0.04, "main rotor at %d FPS turns %.2f of a blade gap a frame" % [fps, main])
		assert_true(tail <= 0.3 and tail >= 0.04, "tail rotor at %d FPS turns %.2f of a blade gap a frame" % [fps, tail])
	# The old fixed rate: at a phone's 30 FPS the main rotor turned 0.41 of a gap a frame, the tail 0.64.
	assert_true(HeliModel.MAIN_SPIN / 30.0 / (TAU / 3.0) > 0.4, "the bare rate was close to standing still at 30 FPS")
	assert_eq(HeliModel.frame_step(HeliModel.MAIN_SPIN, 0.0, 1.0 / 30.0, 3), 0.0, "no power, no turn")
	assert_true(HeliModel.frame_step(HeliModel.MAIN_SPIN, 0.2, 1.0 / 30.0, 3) > 0.0, "spinning up it turns slowly")
	assert_true(HeliModel.frame_step(HeliModel.MAIN_SPIN, 0.2, 1.0 / 30.0, 3) < HeliModel.frame_step(HeliModel.MAIN_SPIN, 1.0, 1.0 / 30.0, 3), "faster with power")
	return true


func test_the_blur_follows_the_power() -> bool:
	assert_eq(HeliModel.blur_for(0.0), 0.0, "none at rest")
	assert_eq(HeliModel.blur_for(0.3), 0.0, "none while it spins up slowly")
	assert_true(HeliModel.blur_for(0.7) > 0.1 and HeliModel.blur_for(0.7) < 0.9, "fading in")
	assert_eq(HeliModel.blur_for(1.0), 1.0, "full at speed")
	return true


func test_the_crash_bounces_off_a_wall_falls_and_comes_down_once() -> bool:
	var f := CrashFall.new()
	# Flying north (-Z) at 40 m/s into a wall facing south (+Z), 20 m up.
	f.start(Vector3(0.0, 0.0, -40.0), Vector3(0.0, 0.0, 1.0), false, 1.0)
	assert_eq(f.phase, &"falling", "falling")
	assert_true(f.velocity.z > 0.0 and f.velocity.z < 40.0 * CrashFall.WALL_BOUNCE + 0.01, "bounced back a little (%s)" % f.velocity)
	var y := 20.0
	var downs := 0
	var steps := 0
	while steps < 600 and not f.settled():
		var v := f.step(1.0 / 60.0, y <= 0.0)
		y = maxf(0.0, y + v.y / 60.0)
		if f.just_down():
			downs += 1
		steps += 1
	assert_eq(downs, 1, "came down once")
	assert_true(f.down() and f.settled(), "down and still")
	assert_true(f.time > 1.5 and f.time < 3.5, "a 20 m fall takes about two seconds (%.2f s)" % f.time)
	assert_near(f.roll, CrashFall.REST_ROLL, 0.05, "on its side")
	assert_true(absf(f.yaw) > 1.0, "it spun round as it fell (%.2f rad)" % f.yaw)
	var g := CrashFall.new()
	g.start(Vector3(0.0, -12.0, 0.0), Vector3.UP, true, -1.0)
	assert_true(g.down() and not g.just_down(), "a crash on the ground starts down")
	g.reset()
	assert_false(g.active(), "reset")
	return true


func test_the_police_helicopter_goes_down_and_is_not_replaced_at_once() -> bool:
	var a := PoliceAir.new()
	var me := Vector3(0.0, 0.0, 0.0)
	for i in 60 * 20:
		a.step(1.0 / 60.0, 5, me, 0.0, false, Vector2.INF, Callable())
	assert_true(a.active(), "it came at five stars")
	a.crash()
	assert_true(a.downed() and not a.active(), "down after the crash")
	assert_false(a.sees, "it sees nobody")
	var events: Array[Dictionary] = []
	for i in 60 * 30:
		events.append_array(a.step(1.0 / 60.0, 5, me, 0.0, false, Vector2.INF, Callable()))
	assert_true(a.downed() and events.is_empty(), "no other within 30 s, no shots from the wreck")
	for i in int(60 * PoliceAir.DOWN_FOR):
		a.step(1.0 / 60.0, 5, me, 0.0, false, Vector2.INF, Callable())
	assert_true(a.active(), "another comes after %d s at five stars" % int(PoliceAir.DOWN_FOR))
	a.clear()
	assert_false(a.downed() or a.active(), "standing down clears it")
	return true


func test_something_ahead_makes_the_police_helicopter_climb() -> bool:
	var a := PoliceAir.new()
	var b := PoliceAir.new()
	var me := Vector3.ZERO
	for i in 60 * 20:
		a.step(1.0 / 60.0, 5, me, 0.0, false, Vector2.INF, Callable())
		b.step(1.0 / 60.0, 5, me, 0.0, false, Vector2.INF, Callable())
	var y0 := b.position.y
	for i in 60 * 4:
		b.avoid = 1.0
		a.step(1.0 / 60.0, 5, me, 0.0, false, Vector2.INF, Callable())
		b.step(1.0 / 60.0, 5, me, 0.0, false, Vector2.INF, Callable())
	assert_true(b.position.y > a.position.y + 10.0 and b.position.y > y0 + 10.0, "it climbs over what is ahead (%.1f m against %.1f m)" % [b.position.y, a.position.y])
	return true
