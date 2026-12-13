extends TestCase
## The helicopters' rotors and crash with their models, on flat ground with physics (owner, 13 Dec
## 2026: "the wings seem static, I need to see them rotate"; "when the helicopter hits any obstacle
## or building I expect a proper crash with fire, burn it"):
## - the main rotor turns every drawn frame in each state (spinning up on the pad, flying, spinning
##   down after the engine stops, the police helicopter), never more than the no-strobe share of a
##   blade gap, and stands still parked; the blur disc shows only at speed;
## - flown into a building wall at speed the player's helicopter crashes: the main rotor is off, it
##   falls and comes down, the pilot is hurt (a knock-out) and out, it explodes and burns (fire in
##   the crash effects) and lies there a soot-dark wreck; back on its pad later as new;
## - a gentle touchdown does not crash; a drop with the engine off from high up does;
## - the police helicopter that meets a building at speed crashes, falls and burns.
## Game time only.

## The pad, clear of the yard's houses (they stand along the road at x = ±15 m).
const PAD := Vector3(70.0, 0.0, 12.0)


func before_each() -> void:
	var err: String = await HeliModel.load_scenes(tree, 1)
	check(err == "", "the helicopter's scenes load (%s)" % err)


func _ground() -> void:
	var g := StaticBody3D.new()
	g.collision_layer = PhysicsLayers.WORLD
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(800.0, 2.0, 800.0)
	cs.shape = box
	cs.position = Vector3(0.0, -1.0, 0.0)
	g.add_child(cs)
	root.add_child(g)


func _wall(at: Vector3, size: Vector3) -> void:
	var w := StaticBody3D.new()
	w.collision_layer = PhysicsLayers.WORLD
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	w.add_child(cs)
	w.position = at
	root.add_child(w)


func _heli() -> PlayerHeli:
	var h := PlayerHeli.create(1, HeliModel.WHITE_RED)
	root.add_child(h)
	h.park(Vector3.ZERO, 0.0)
	return h


## The main rotor's turn over `frames` drawn frames, and the largest single frame's share of a blade gap.
func _turn_over(m: HeliModel, frames: int) -> Array:
	var before := m.main_turned
	var most := 0.0
	var turning_frames := 0
	for i in frames:
		await tree.process_frame
		most = maxf(most, m.main_step / (TAU / HeliModel.MAIN_BLADES))
		if m.main_step > 0.0:
			turning_frames += 1
	return [m.main_turned - before, most, turning_frames]


func test_the_rotor_turns_in_every_state_and_never_strobes() -> bool:
	_ground()
	var h := _heli()
	check(h.model != null, "the model is there")
	if h.model == null:
		return true
	await wait_physics_frames(3)
	var parked: Array = await _turn_over(h.model, 20)
	assert_eq(float(parked[0]), 0.0, "parked, engine off: still")
	assert_false((h.model.find_child("RotorDisc", true, false) as Node3D).visible, "no blur parked")
	h.flight.engine_on = true
	await wait_game_seconds(0.6)
	var spinning_up: Array = await _turn_over(h.model, 20)
	assert_true(float(spinning_up[0]) > 0.0 and int(spinning_up[2]) >= 18, "spinning up on the pad it turns every frame (%s)" % [spinning_up])
	h.lift = 1.0
	await wait_game_seconds(5.0)
	assert_true(not h.flight.grounded, "flying")
	var flying: Array = await _turn_over(h.model, 30)
	assert_true(int(flying[2]) >= 29, "flying it turns every frame (%s)" % [flying])
	assert_true(float(flying[1]) <= HeliModel.MAX_FRAME_SHARE + 0.001, "never more than %.2f of a blade gap a frame (%.3f)" % [HeliModel.MAX_FRAME_SHARE, float(flying[1])])
	assert_true((h.model.find_child("RotorDisc", true, false) as Node3D).visible, "the blur disc shows at speed")
	assert_true(float(spinning_up[0]) / 20.0 < float(flying[0]) / 30.0, "slower while spinning up than at speed")
	h.lift = -1.0
	await wait_until(func() -> bool: return h.flight.grounded, 60 * 30)
	h.flight.engine_on = false
	await wait_game_seconds(1.0)
	var down: Array = await _turn_over(h.model, 20)
	assert_true(float(down[0]) > 0.0, "the engine off, it still turns as it spins down (%s)" % [down])
	await wait_game_seconds(HeliFlight.SPOOL_DOWN + 1.0)
	var stopped: Array = await _turn_over(h.model, 10)
	assert_eq(float(stopped[0]), 0.0, "and stops")
	# The police helicopter's model: full power, turning every frame.
	var police := HeliModel.make(1, HeliModel.POLICE_BLUE)
	root.add_child(police)
	police.position = Vector3(0.0, 40.0, -60.0)
	var orbit: Array = await _turn_over(police, 20)
	assert_true(int(orbit[2]) >= 19 and float(orbit[1]) <= HeliModel.MAX_FRAME_SHARE + 0.001, "the police helicopter's rotor turns every frame, no strobing (%s)" % [orbit])
	return true


## The vehicle yard with the flight wiring, its models, the crash effects and a building wall 120 m
## north of the pad, as tall as a four-storey block.
func _yard() -> Array:
	var yard := VehicleYard.new()
	root.add_child(yard)
	await wait_physics_frames(2)
	var f := FlightWiring.make(null, yard.rig, yard.driving)
	yard.add_child(f)
	var err: String = await f.prepare(yard.controls.get_parent())
	check(err == "", "prepared (%s)" % err)
	f.use_effects(yard.wiring)
	var hurt: Array[float] = [0.0]
	f.hurt_player = func(d: float) -> void: hurt[0] += d
	f.set_pad(PAD, 0.0)
	f.active = true
	_wall(PAD + Vector3(0.0, 8.0, -120.0), Vector3(60.0, 16.0, 6.0))
	await wait_physics_frames(5)
	return [yard, f, hurt]


func test_flown_into_a_building_it_crashes_burns_and_is_back_later() -> bool:
	var s: Array = await _yard()
	var yard: VehicleYard = s[0]
	var f: FlightWiring = s[1]
	var hurt: Array[float] = s[2]
	yard.rig.place(PAD + Vector3(3.2, 0.05, -1.0), 0.0)
	await wait_physics_frames(5)
	check(f.board(), "boards")
	f.controls.up_button.set_held(true)
	var up := await wait_until(func() -> bool: return f.heli.global_position.y > 9.0, 60 * 12)
	f.controls.up_button.set_held(false)
	check(up, "up to 9 m")
	var downs: Array[Vector3] = []
	f.heli.wreck_down.connect(func(at: Vector3) -> void: downs.append(at))
	f.controls.stick.value = Vector2(0.0, 1.0)
	var hit := await wait_until(func() -> bool: return f.heli.wrecked, 60 * 20)
	f.controls.stick.value = Vector2.ZERO
	assert_true(hit, "flying into the wall wrecked it (last impact %s)" % [f.heli.last_impact])
	assert_true(float(f.heli.last_impact.get("into", 0.0)) >= HeliFlight.WALL_CRASH, "at speed (%s)" % [f.heli.last_impact])
	assert_true(f.heli.model.rotor_broken, "the main rotor is off")
	assert_false((f.heli.model.find_child("rotor_main", true, false) as Node3D).visible, "its blades are gone from the body")
	assert_true(f.heli.model.thrown_at() != Vector3.INF, "thrown off")
	assert_eq(f.heli.flight.power, 0.0, "the rotors stop")
	var came_down := await wait_until(func() -> bool: return not downs.is_empty(), 60 * 8)
	assert_true(came_down, "it fell and came down")
	assert_true(f.heli.global_position.y < 0.5, "on the ground (%.2f; down after %.2f s of fall, hit %s)" % [f.heli.global_position.y, f.heli.fall.time, f.heli.last_impact])
	assert_true(f.heli.global_position.z > PAD.z - 120.0 + 3.0, "on this side of the wall, bounced off it (%.1f)" % f.heli.global_position.z)
	assert_true(hurt[0] >= FlightWiring.CRASH_HURT, "the pilot is hurt badly: a knock-out (%.0f)" % hurt[0])
	assert_true(yard.driving.mode() == &"foot" and not f.flying(), "and out of it")
	await wait_physics_frames(2)
	var fx := yard.wiring.effects
	assert_true(fx.burning() >= 1, "it burns (%d fires)" % fx.burning())
	assert_true(f.heli in fx.attached(), "the fire is on the wreck")
	assert_true(yard.wiring.explosions.active() >= 1, "it exploded")
	assert_true(f.heli.model.charred, "a soot-dark wreck")
	assert_true(f.heli.visible, "the wreck stays")
	await wait_game_seconds(10.0)
	assert_true(f.heli in fx.attached(), "still burning 10 s on (not put out by the vehicles' clean-up)")
	assert_true(f.heli.model.thrown_landed(), "the thrown rotor lies on the ground")
	await wait_game_seconds(FlightWiring.BACK_AFTER)
	assert_false(f.heli.wrecked, "back on its pad later")
	assert_true(f.heli.global_position.distance_to(PAD) < 0.3, "on the pad")
	assert_false(f.heli.model.charred or f.heli.model.rotor_broken, "as new")
	assert_false(f.heli in fx.attached(), "its fire out")
	return true


func test_a_gentle_touchdown_does_not_crash_but_a_drop_does() -> bool:
	_ground()
	var h := _heli()
	var crashes: Array[int] = [0]
	h.crashed.connect(func(_a: Vector3, _s: float) -> void: crashes[0] += 1)
	h.flight.engine_on = true
	h.flight.power = 1.0
	h.lift = 1.0
	await wait_until(func() -> bool: return h.global_position.y > 6.0, 60 * 10)
	h.lift = -1.0
	var landed := await wait_until(func() -> bool: return h.flight.grounded, 60 * 20)
	await wait_game_seconds(1.0)
	assert_true(landed and not h.wrecked and crashes[0] == 0, "a held DOWN sets it down gently (last %s)" % [h.last_impact])
	assert_false(h.model.rotor_broken, "rotor on")
	# Up high, then the engine stops: it drops and hits the ground hard.
	h.lift = 1.0
	await wait_until(func() -> bool: return h.global_position.y > 40.0, 60 * 20)
	h.lift = 0.0
	h.flight.engine_on = false
	h.flight.power = 0.0
	var wrecked := await wait_until(func() -> bool: return h.wrecked, 60 * 10)
	assert_true(wrecked and crashes[0] == 1, "a drop from 40 m is a crash (%s)" % [h.last_impact])
	assert_true(h.fall.down(), "it is down at once")
	return true


func test_the_police_helicopter_crashes_into_a_building_and_burns() -> bool:
	var w := PoliceAirWiring.make()
	w.load_models = false
	root.add_child(w)
	await w.prepare()
	# A tower wall across x = 150 m (world), 120 m tall, there once the helicopter has come.
	var wall: Array[bool] = [false]
	w.sight = func(a: Vector3, b: Vector3) -> bool:
		var crosses := (a.x - 150.0) * (b.x - 150.0) <= 0.0
		return not (wall[0] and crosses and minf(a.y, b.y) < 120.0)
	var burns: Array[float] = [0.0]
	var blasts: Array[int] = [0]
	w.crash_blast = func(_n: Node3D, _at: Vector3) -> void: blasts[0] += 1
	w.crash_burn = func(_n: Node3D, _l: Vector3, seconds: float) -> void: burns[0] = seconds
	var me := Vector3.ZERO
	for i in 60 * 30:
		w.step(1.0 / 60.0, 5, me, 0.0, false, Vector2.INF)
	assert_true(w.air.active(), "it came")
	# Sent at the tower faster than it can climb away.
	wall[0] = true
	w.air.position = Vector3(120.0, 40.0, 0.0)
	w.air.velocity = Vector3(28.0, 0.0, 0.0)
	w.air.avoid = 0.0
	for i in 60 * 3:
		w.step(1.0 / 60.0, 5, me, 0.0, false, Vector2.INF)
		if w.air.downed():
			break
		w.air.velocity = Vector3(28.0, 0.0, 0.0)
	assert_true(w.air.downed() and w.wrecked(), "it hit the tower and is down")
	assert_true(w.wreck_world.x < 150.0, "on this side of the wall (%.1f)" % w.wreck_world.x)
	var down := await wait_until(func() -> bool: return blasts[0] == 1, 60 * 8)
	assert_true(down, "it fell and blew up where it came down")
	assert_near(w.wreck_world.y, 0.0, 0.05, "on the ground")
	assert_eq(burns[0], PoliceAirWiring.BURN_SECONDS, "and burns")
	assert_false(w.sees_player(), "a wreck sees nobody")
	return true
