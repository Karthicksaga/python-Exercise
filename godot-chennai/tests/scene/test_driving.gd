extends YardTest
## Driving, the gear selector and getting in and out (G-74, G-77): the behaviours of the
## Three.js driving.spec.ts and boarding.spec.ts, in game time.


func test_get_in_the_car_walk_open_sit_shut() -> bool:
	var car := await spawn(&"hatchback", Vector3(0, 0, 0))
	var start := car.global_position
	yard.rider.place(car.ground_point(Vector2(2.0, 0.0)), 0.0)
	await wait_physics_frames(1)
	assert_true(yard.driving.nearest_vehicle() == car, "the car is offered")
	assert_true(yard.driving.enter(car), "getting in starts")
	assert_eq(yard.driving.mode(), &"boarding", "neither on foot nor driving part way")
	var phases: Array[StringName] = []
	var max_door := 0.0
	var driving_with_door_open := false
	for i in 60 * 6:
		if yard.driving.boarding != null and not phases.has(yard.driving.boarding.phase()):
			phases.append(yard.driving.boarding.phase())
		max_door = maxf(max_door, car.door())
		if car.door() > 0.8 and yard.driving.mode() == &"driving":
			driving_with_door_open = true
		if yard.driving.mode() == &"driving" and yard.driving.boarding == null:
			break
		await wait_physics_frames(1)
	assert_eq(yard.driving.mode(), &"driving", "seated and driving at the end")
	assert_true(phases.find(&"open") >= 0 and phases.find(&"open") < phases.find(&"sit") and phases.find(&"sit") < phases.find(&"close"), "open, sit, close in order: %s" % [phases])
	assert_true(max_door > 0.8, "the door opened wide")
	assert_false(driving_with_door_open, "not driving while the door is wide open")
	assert_eq(car.door(), 0.0, "door shut at the end")
	assert_true(car.global_position.distance_to(start) < 0.15, "the car did not move while the driver got in")
	assert_eq(yard.driving.gear_label(), "D", "getting in selects D")
	assert_true(yard.controls.gas.is_visible_in_tree(), "the driving controls show")
	return true


func test_drive_brake_exit_refused_while_moving_then_beside_the_car() -> bool:
	var car := await spawn(&"hatchback", Vector3(0, 0, 0))
	var ground_y := 0.0
	await board(car)
	var start := car.global_position
	await hold_gas(2.5)
	assert_true(car.forward_speed() > 5.0, "moving after 2.5 s of GAS (%.1f m/s)" % car.forward_speed())
	assert_true(car.global_position.distance_to(start) > 6.0, "moved more than 6 m")
	var toasts: Array[String] = []
	yard.driving.toast.connect(func(t: String) -> void: toasts.append(t))
	assert_false(yard.driving.exit(), "getting out refused while moving")
	assert_eq(yard.driving.mode(), &"driving", "still driving")
	assert_true(toasts.has("Stop the vehicle first"), "told to stop first")
	yard.driving.brake = true
	var stopped := await wait_until(func() -> bool: return absf(car.forward_speed()) < 1.0, 60 * 6)
	yard.driving.brake = false
	assert_true(stopped, "braked to a stop")
	var heading := car.yaw()
	assert_true(yard.driving.exit(), "getting out once stopped")
	var free_while_closing := false
	var max_door := 0.0
	for i in 60 * 4:
		max_door = maxf(max_door, car.door())
		if yard.driving.mode() == &"foot" and yard.driving.boarding != null and yard.driving.boarding.phase() == &"close":
			free_while_closing = true
		if yard.driving.mode() == &"foot" and yard.driving.boarding == null:
			break
		await wait_physics_frames(1)
	await wait_physics_frames(20)
	assert_eq(yard.driving.mode(), &"foot", "on foot")
	assert_true(max_door > 0.8, "the door opened to get out")
	assert_true(free_while_closing, "control back while the door swings shut")
	assert_eq(car.door(), 0.0, "door shut")
	var d := yard.rider.position() - car.global_position
	var right := d.x * cos(heading) - d.z * sin(heading)
	assert_true(right > 1.0 and right < 2.0, "standing beside the driver's (right) door: %.2f m right" % right)
	assert_true(Vector2(d.x, d.z).length() < 2.5, "close to the car")
	assert_near(yard.rider.position().y, ground_y, 0.3, "feet on the ground")
	assert_false(yard.controls.gas.is_visible_in_tree(), "driving controls hidden on foot")
	return true


func test_gear_selector_reverse_park_drive() -> bool:
	var car := await spawn(&"hatchback", Vector3(0, 0, 0))
	await board(car)
	var heading := car.yaw()
	yard.driving.select_gear("R")
	assert_eq(yard.driving.gear_label(), "R", "R engaged when stopped")
	var start := car.global_position
	await hold_gas(1.5)
	assert_true(YardTest.along(car, start, heading) < -1.5, "GAS in R goes backwards")
	await hold_brake(1.5)
	assert_true(await wait_until(func() -> bool: return absf(car.forward_speed()) < 0.5, 60 * 5), "stopped")
	yard.driving.select_gear("P")
	assert_eq(yard.driving.gear_label(), "P", "P")
	var parked := car.global_position
	await hold_gas(1.5)
	assert_true(car.global_position.distance_to(parked) < 0.2, "GAS in P does nothing")
	yard.driving.select_gear("D")
	var drive := car.global_position
	await hold_gas(1.5)
	assert_true(YardTest.along(car, drive, heading) > 2.0, "D drives forwards")
	assert_true(yard.driving.gear_label().length() == 2 and yard.driving.gear_label().begins_with("D"), "D with a gear number: %s" % yard.driving.gear_label())
	return true


func test_reverse_asked_while_moving_brakes_first() -> bool:
	var car := await spawn(&"hatchback", Vector3(0, 0, 0))
	await board(car)
	await hold_gas(2.0)
	assert_true(car.forward_speed() > 5.0, "moving")
	yard.driving.select_gear("R")
	assert_eq(yard.driving.gear_label(), "N", "N while the gearbox brakes")
	assert_true(await wait_until(func() -> bool: return yard.driving.gear_label() == "R", 60 * 6), "R once stopped")
	var heading := car.yaw()
	var stopped := car.global_position
	await hold_brake(0.8)
	assert_true(YardTest.along(car, stopped, heading) > -0.3, "BRAKE once stopped does not reverse")
	var before := car.global_position
	await hold_gas(1.2)
	assert_true(YardTest.along(car, before, heading) < -0.8, "GAS in R reverses")
	return true


func test_parked_in_p_stays_put() -> bool:
	var car := await spawn(&"hatchback", Vector3(0, 0, 0))
	await board(car)
	yard.driving.select_gear("P")
	assert_true(yard.driving.exit(), "out")
	await wait_until(func() -> bool: return yard.driving.mode() == &"foot" and yard.driving.boarding == null, 60 * 4)
	var at := car.global_position
	await wait_game_seconds(1.0)
	assert_true(car.global_position.distance_to(at) < 0.05, "the parked car stays where it was left")
	return true


func test_steering_right_turns_clockwise() -> bool:
	var car := await spawn(&"hatchback", Vector3(0, 0, 0))
	await board(car)
	var yaw := car.yaw()
	await hold_gas(2.6, 1.0)
	assert_true(wrapf(car.yaw() - yaw, -PI, PI) < -0.25, "turned clockwise (right)")
	return true


func test_bike_and_auto_ridden_no_door() -> bool:
	for variant: StringName in [&"motorbike", &"auto"]:
		var v := await spawn(variant, Vector3(6 if variant == &"auto" else -6, 0, 30))
		var door_moved := false
		yard.rider.place(v.ground_point(Vector2(2.0, 0.0)), 0.0)
		await wait_physics_frames(1)
		yard.driving.enter(v)
		var phases: Array[StringName] = []
		for i in 60 * 6:
			if yard.driving.boarding != null and not phases.has(yard.driving.boarding.phase()):
				phases.append(yard.driving.boarding.phase())
			door_moved = door_moved or v.door() != 0.0
			if yard.driving.mode() == &"driving":
				break
			await wait_physics_frames(1)
		check(yard.driving.mode() == &"driving", "%s: riding" % variant)
		check(phases.has(&"sit") and not phases.has(&"open"), "%s: straight onto the seat (%s)" % [variant, phases])
		check(not door_moved, "%s: no door" % variant)
		check(yard.rig.body.figure.visible, "%s: the rider can be seen" % variant)
		await hold_gas(2.0)
		check(v.forward_speed() > 3.0, "%s moves (%.1f m/s)" % [variant, v.forward_speed()])
		yard.driving.brake = true
		check(await wait_until(func() -> bool: return absf(v.forward_speed()) < 1.5, 60 * 5), "%s brakes" % variant)
		yard.driving.brake = false
		await wait_until(func() -> bool: return absf(v.forward_speed()) < 2.4, 60 * 3)
		check(yard.driving.exit(), "%s: get off" % variant)
		check(await wait_until(func() -> bool: return yard.driving.mode() == &"foot" and yard.driving.boarding == null, 60 * 4), "%s: on foot" % variant)
	return true


## G-55x (the owner: "I want the real style"): a vehicle marked `driver_aboard` (as `Carjacking`
## marks a swapped-in traffic vehicle, TD-30) makes the player's hands visibly reach in
## (`CarryPose &pull&`) during `Boarding`'s own `pull` phase, letting go once it is past.
func test_carjack_pull_pose_reaches_in_during_the_pull_phase() -> bool:
	await yard.load_player()
	var car := await spawn(&"hatchback", Vector3(0, 0, 0))
	car.set_meta(&"driver_aboard", true)
	yard.rider.place(car.ground_point(Vector2(2.0, 0.0)), 0.0)
	await wait_physics_frames(1)
	assert_true(yard.driving.enter(car), "getting in starts (carjack pull)")
	var phases: Array[StringName] = []
	var saw_pull := false
	for i in 60 * 6:
		if yard.driving.boarding != null and not phases.has(yard.driving.boarding.phase()):
			phases.append(yard.driving.boarding.phase())
		if yard.rig.body.figure.carrying() == &"pull":
			saw_pull = true
		if yard.driving.mode() == &"driving":
			break
		await wait_physics_frames(1)
	assert_eq(yard.driving.mode(), &"driving", "seated and driving at the end")
	assert_true(phases.has(&"pull"), "the pull phase happens: %s" % [phases])
	assert_true(saw_pull, "the player's hands reach in during the pull (CarryPose &pull&)")
	assert_eq(yard.rig.body.figure.carrying(), &"", "the pull pose lets go once boarding finishes")
	return true


func test_bus_front_door_and_aisle() -> bool:
	var bus := await spawn(&"bus", Vector3(0, 0, 0))
	yard.rider.place(bus.ground_point(Vector2(-3.0, -3.6)), 0.0)
	await wait_physics_frames(1)
	yard.driving.enter(bus)
	var phases: Array[StringName] = []
	var max_door := 0.0
	for i in 60 * 8:
		if yard.driving.boarding != null and not phases.has(yard.driving.boarding.phase()):
			phases.append(yard.driving.boarding.phase())
		max_door = maxf(max_door, bus.door())
		if yard.driving.mode() == &"driving":
			break
		await wait_physics_frames(1)
	assert_eq(yard.driving.mode(), &"driving", "driving the bus")
	for p: StringName in [&"open", &"climb", &"sit", &"close"]:
		check(phases.has(p), "bus phase %s (%s)" % [p, phases])
	assert_true(max_door > 0.8, "the folding door opened")
	assert_eq(bus.door(), 0.0, "and shut")
	return true


func test_ambulance_siren_and_controls() -> bool:
	var amb := await spawn(&"ambulance", Vector3(0, 0, 0))
	await board(amb)
	assert_eq(yard.controls.horn.text, "SIREN", "the horn button is the siren")
	yard.driving.press_horn()
	assert_true(amb.siren(), "siren on")
	yard.driving.press_horn()
	assert_false(amb.siren(), "and off")
	var car := await spawn(&"hatchback", Vector3(20, 0, 0))
	car.set_siren(true)
	assert_false(car.siren(), "no siren on a plain hatchback")
	return true


func test_chase_camera_settles_behind_and_never_jumps() -> bool:
	var car := await spawn(&"hatchback", Vector3(0, 0, 30))
	await board(car)
	var cam := yard.camera()
	await wait_physics_frames(2)
	assert_true(cam.target == car, "the follow camera chases the car")
	assert_eq(cam.reach, car.type.camera_distance, "at the hatchback's driving distance")
	await wait_physics_frames(30)
	# Down the street between the houses, then a hard turn towards them: the view gets pulled in
	# by walls, but never jumps (chennai-game-design §5). Frame-to-frame camera moves beyond the
	# car's own are measured every step.
	var max_jump := 0.0
	var last := cam.camera.global_position
	yard.driving.gas = true
	for i in 60 * 5:
		if i == 60 * 3 + 30:
			to_settle(cam, car)
			yard.driving.steer = 0.6
		await wait_physics_frames(1)
		var now := cam.camera.global_position
		max_jump = maxf(max_jump, now.distance_to(last) - car.linear_velocity.length() / 60.0)
		last = now
	yard.driving.gas = false
	yard.driving.steer = 0.0
	assert_true(max_jump < 0.6, "largest frame-to-frame camera jump beyond the car's motion %.2f m" % max_jump)
	assert_true(_settled, "the camera settled behind the direction of travel after 3.5 s (off by %.2f rad)" % _off)
	return true


var _settled := false
var _off := 0.0


func to_settle(cam: FollowCamera, car: Vehicle) -> void:
	var to_car := car.global_position - cam.camera.global_position
	var camera_yaw := atan2(-to_car.x, -to_car.z)
	var travel := atan2(-car.linear_velocity.x, -car.linear_velocity.z)
	_off = absf(wrapf(camera_yaw - travel, -PI, PI))
	_settled = car.forward_speed() > 8.0 and _off < 0.2


## The owner's report (4 Dec 2026): from the passenger side the player walked round the car while
## people came at him. Now the near (left front) door opens and the walk to it is short and
## straight (never round the car), the heading never spins, the player is shielded throughout and
## for `Driving.SHIELD_TIME` after getting out, and stands clear of the body when solid again.
func test_get_in_by_the_near_door_shielded_and_out_clear() -> bool:
	var car := await spawn(&"hatchback", Vector3(0, 0, 0))
	var d := yard.driving
	var leaf := car.mirror_door_leaf()
	if not assert_true(leaf > 0, "the hatchback has a left front door (leaf %d)" % leaf):
		return true
	var half := car.type.spec.half_extents
	yard.rider.place(car.ground_point(Vector2(-2.0, 0.2)), 0.0)
	await wait_physics_frames(1)
	assert_true(d.enter(car), "getting in from the left")
	var near_open := 0.0
	var driver_open := 0.0
	var crossed := false
	var shielded_all := true
	var spot_ok := true
	var max_turn := 0.0
	var last_yaw := yard.rider.body.global_rotation.y
	var frames := 0
	while d.mode() != &"driving" and frames < 60 * 8:
		await wait_physics_frames(1)
		frames += 1
		if d.mode() != &"boarding":
			continue
		near_open = maxf(near_open, car.passenger_door(leaf))
		driver_open = maxf(driver_open, car.door())
		shielded_all = shielded_all and d.shielded()
		var spots := d.keep_clear_spots()
		var door := WorldOrigin.to_world(car.ground_point(Vector2(-half.x - Boarding.DOOR_ROOM, 0.2)))
		spot_ok = spot_ok and spots.size() == 1 and Vector2(spots[0].x, spots[0].y).distance_to(door) < 1.0
		if d.boarding != null and d.boarding.phase() == &"approach":
			var local := car.global_transform.affine_inverse() * yard.rider.position()
			crossed = crossed or local.x > -half.x
			var yaw := yard.rider.body.global_rotation.y
			max_turn = maxf(max_turn, absf(wrapf(yaw - last_yaw, -PI, PI)))
			last_yaw = yaw
	assert_eq(d.mode(), &"driving", "seated and driving")
	assert_true(near_open > 0.8, "the left front door opened (%.2f)" % near_open)
	assert_true(driver_open < 0.01, "the driver's door stayed shut (%.2f)" % driver_open)
	assert_false(crossed, "the walk stayed on the left side, never round the car")
	assert_true(frames < 60 * 3, "in within 3 s from 1.2 m off the side (%.2f s)" % (frames / 60.0))
	assert_true(max_turn <= Driving.WALK_TURN_RATE / 60.0 + 0.01, "no spin on the walk (largest turn %.3f rad in a step)" % max_turn)
	assert_true(shielded_all, "shielded all the way in")
	assert_true(spot_ok, "people are kept off the door in use")
	assert_true(car.passenger_door(leaf) == 0.0, "and the door is shut again")
	# Out by the driver's own door, a body's width off the side, shielded for a moment.
	var at := car.global_position
	assert_true(d.exit(), "getting out")
	assert_true(await wait_until(func() -> bool: return d.mode() == &"foot", 60 * 4), "on foot")
	var local := car.global_transform.affine_inverse() * yard.rider.position()
	assert_true(local.x >= half.x + Boarding.DOOR_ROOM - 0.05, "stepped out clear of the body (%.2f m off the side)" % (local.x - half.x))
	assert_true(d.shielded(), "shielded right after getting out")
	assert_eq(d.keep_clear_spots().size(), 1, "people keep off the spot stepped out to")
	await wait_game_seconds(Driving.SHIELD_TIME + 0.2)
	assert_false(d.shielded(), "the shield is short (%.1f s)" % Driving.SHIELD_TIME)
	assert_true(d.keep_clear_spots().is_empty(), "and people walk there again")
	assert_true(car.global_position.distance_to(at) < 0.05, "the car was not shoved when the player turned solid (%.3f m)" % car.global_position.distance_to(at))
	return true
