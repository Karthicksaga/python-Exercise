extends YardTest
## The driver's view (G-1100, G-1101) and ridden two-wheelers (G-1102), on the real player model:
## the palms on the grips of every kind (within 3 cm) and following the wheel as it turns, the
## driver's view in a car and on a bike (the eyes inside the body, the head hidden, the body drawn,
## the near plane in, the generic cockpit on a model with no wheel of its own, the look stick within
## reach), and a ridden motorbike with its side stand up, banking into a turn and a foot down at a
## stop; traffic two-wheelers with the stand up and banking too.

## Palms may be this far from their grips (the owner's acceptance, 4 Dec 2026), metres.
const GRIP_TOLERANCE := 0.03
## One variant of every kind and body the player can drive.
const EVERY_KIND: Array[StringName] = [&"hatchback", &"taxi", &"sedan", &"hatch_a", &"sedan_b", &"police", &"electric_suv", &"saloon", &"suv", &"coupe", &"sport_coupe", &"super_gt", &"race_car", &"ambulance", &"goods_carrier", &"truck_a", &"auto", &"share_auto", &"auto_chennai", &"motorbike", &"sport_bike", &"cruiser_bike", &"bus", &"bus_lowfloor", &"bus_mofussil"]

var figure: HumanFigure = null


func _figure() -> HumanFigure:
	if figure == null:
		figure = HumanFigure.new()
		yard.add_child(figure)
		var error := await figure.load_model(PeopleManifest.DEFAULT_PLAYER, PlayerController.HEIGHT)
		check(error == "", "player model loads: %s" % error)
	return figure


func before_each() -> void:
	VehicleModel.split_headless = false
	figure = null
	await super.before_each()


## The worst palm miss of `seat` on the figure, metres.
func _palm_miss(fig: HumanFigure, seat: SeatPose) -> float:
	fig.set_seat(seat)
	for i in 2:
		fig.advance(1.0 / 60.0, 0.0, true)
	var miss := 0.0
	for side in 2:
		miss = maxf(miss, fig.poser.palm(side).distance_to(seat.palm_target(side)))
	return miss


func test_palms_on_the_grips_of_every_kind_and_following_the_wheel() -> bool:
	var fig := await _figure()
	if not fig.is_ready():
		return false
	for id in EVERY_KIND:
		var variant := VehicleCatalog.variant(id)
		var t := variant.type
		var m := VehicleModel.build(t, variant)
		var seat := RidePoses.driver(t, PlayerRiderLink.HIP_HEIGHT)
		var miss := _palm_miss(fig, seat)
		assert_true(miss < GRIP_TOLERANCE, "%s: palms %.3f m from the grips" % [id, miss])
		# The grips the pose aims at are the model's own (a grip node, else the manifest's position).
		var hip_model := t.driver - m.position
		var right_grip := seat.palm_target(1) - seat.hip + hip_model
		var node := m.find_child("grip_steer_r", true, false) as Node3D
		if node == null:
			node = m.find_child("grip_r", true, false) as Node3D
		if node != null:
			var at := VehicleModel._in(m, node)
			assert_true(at.distance_to(right_grip) < 0.01, "%s: the pose's right grip %s is the model's %s" % [id, right_grip, at])
		# Turned: the palms follow the wheel (or the bar) round its hub.
		if t.pose.steer_ratio > 0.0:
			var angle := 0.25
			seat.set_steer(angle)
			var turned := _palm_miss(fig, seat)
			assert_true(turned < GRIP_TOLERANCE, "%s: palms %.3f m from the turned grips" % [id, turned])
			var dv := DriverView.of(t)
			if dv.cockpit != "":
				var prop := CockpitProp.build(t, dv, m.position, dv.cockpit)
				prop.set_steer(angle * t.pose.steer_ratio)
				var on_rim := prop.rim_point(0.0)
				var palm_model := seat.palm_target(1) - seat.hip + hip_model
				assert_true(on_rim.distance_to(palm_model) < 0.01, "%s: the drawn wheel's 3 o'clock %s carries the right palm's target %s" % [id, on_rim, palm_model])
				prop.free()
		m.free()
	return true


func test_driver_view_in_a_car_without_a_wheel_of_its_own() -> bool:
	await yard.load_player()
	var car := await spawn(&"hatch_a", Vector3(0, 0, 0))
	assert_true(await board(car), "seated")
	await wait_physics_frames(5)
	var cam := yard.camera()
	yard.wiring.toggle_driver_view()
	await wait_physics_frames(10)
	assert_eq(cam.view, FollowCamera.VIEW_DRIVER, "the driver's view is on")
	assert_true(cam.in_driver_view(), "and drawn")
	var fig := yard.rig.body.figure
	assert_true(fig.visible, "the player's body is drawn")
	assert_true(fig.head_hidden(), "the head is hidden (the camera is inside it)")
	assert_true(cam.camera.near <= 0.08, "the near plane comes in (%.2f)" % cam.camera.near)
	var local := car.global_transform.affine_inverse() * cam.camera.global_position
	var box := car.type.spec.extent()
	assert_true(box.grow(-0.03).has_point(local), "the eyes %s are inside the body %s..%s" % [local, box.position, box.end])
	var ahead := car.global_transform.basis.inverse() * -cam.camera.global_basis.z
	assert_true(ahead.z < -0.9, "looking ahead along the car (%s)" % ahead)
	var prop := car.model.cockpit() as CockpitProp
	assert_true(prop != null, "a model with no wheel of its own gets the generic cockpit")
	# The wheel turns with the steering, and the palms with it.
	yard.driving.steer = 1.0
	await wait_physics_frames(20)
	if prop != null:
		assert_near(prop.steer, car.steering() * car.type.pose.steer_ratio, 0.02, "the drawn wheel follows the steering (%.3f)" % prop.steer)
		assert_true(absf(prop.steer) > 0.2, "and visibly turns (%.2f rad)" % prop.steer)
	var seat := fig.seat
	assert_near(seat.steer, car.steering(), 0.01, "the seat pose's steering follows the front wheels")
	yard.driving.steer = 0.0
	# The look stick turns the head within its reach, the chase heading stays.
	var yaw_before := cam.yaw
	cam.look(-5000.0, 0.0)
	assert_near(cam.driver_look.x, cam.driver_yaw_limit, 0.001, "the head turns at most its reach")
	assert_near(cam.yaw, yaw_before, 0.0001, "the chase view's heading is left alone")
	# Leaving the view: the head and the usual near plane back, the prop gone.
	yard.wiring.toggle_driver_view()
	await wait_physics_frames(3)
	assert_eq(cam.view, FollowCamera.VIEW_CHASE, "back to the chase view")
	assert_false(fig.head_hidden(), "the head is drawn again")
	assert_near(cam.camera.near, FollowCamera.BASE_NEAR, 0.001, "the near plane is back")
	assert_true(car.model.cockpit() == null, "the cockpit is only there in the driver's view")
	return true


func test_driver_view_in_a_bus_and_on_a_bike() -> bool:
	await yard.load_player()
	for id: StringName in [&"bus", &"motorbike", &"auto"]:
		var v := await spawn(id, Vector3(0, 0, 0))
		assert_true(await board(v), "%s: seated" % id)
		await wait_physics_frames(5)
		var cam := yard.camera()
		if cam.view != FollowCamera.VIEW_DRIVER:
			yard.wiring.toggle_driver_view()
		await wait_physics_frames(10)
		assert_true(cam.in_driver_view(), "%s: the driver's view is drawn" % id)
		var local := v.global_transform.affine_inverse() * cam.camera.global_position
		var box := v.type.spec.extent()
		var over := local.x > box.position.x and local.x < box.end.x and local.z > box.position.z and local.z < box.end.z
		assert_true(over, "%s: the eyes %s are over the vehicle" % [id, local])
		if DriverView.closed(v.type):
			assert_true(local.y < box.end.y, "%s: and under its roof" % id)
		assert_true(v.model.cockpit() == null, "%s draws its own wheel or bars: no generic cockpit" % id)
		assert_true(yard.rig.body.figure.head_hidden(), "%s: the head is hidden" % id)
		yard.wiring.toggle_driver_view()
		yard.driving.exit()
		await wait_until(func() -> bool: return yard.driving.mode() == &"foot" and yard.driving.boarding == null, 60 * 6)
		v.queue_free()
		await wait_physics_frames(3)
	return true


func test_a_ridden_motorbike_has_its_stand_up_banks_and_puts_a_foot_down() -> bool:
	VehicleModel.split_headless = true
	var bike := await spawn(&"motorbike", Vector3(0, 0, 0))
	assert_true(bike.model.has_stand(), "the ported motorbike's side stand is its own piece")
	assert_true(bike.model.stand_down(), "parked, it stands on it")
	assert_true(await board(bike), "seated")
	await wait_physics_frames(2)
	assert_false(bike.model.stand_down(), "ridden, the stand is up")
	assert_true(bike.model.handlebar_freed(), "and the handlebar turns on its own")
	yard.driving.gas = true
	await wait_game_seconds(2.0)
	yard.driving.steer = 0.6
	await wait_game_seconds(1.2)
	var yaw_rate := bike.angular_velocity.y
	var lean := bike.lean()
	assert_true(absf(lean) > 0.08, "banked into the turn (%.2f rad at %.1f m/s)" % [lean, bike.forward_speed()])
	assert_true(signf(lean) == signf(yaw_rate), "towards the inside of the turn (lean %.2f, yaw rate %.2f)" % [lean, yaw_rate])
	assert_near(bike.model.rotation.z, lean, 0.03, "the drawn bike shows it")
	yard.driving.gas = false
	yard.driving.steer = 0.0
	yard.driving.brake = true
	await wait_until(func() -> bool: return absf(bike.forward_speed()) < 0.2, 60 * 8)
	await wait_game_seconds(1.0)
	yard.driving.brake = false
	assert_true(bike.foot_down() > 0.8, "stopped: a foot down (%.2f)" % bike.foot_down())
	assert_near(bike.lean(), Vehicle.REST_LEAN, 0.02, "resting a little onto it")
	assert_false(bike.model.stand_down(), "the stand stays up while ridden")
	yard.driving.exit()
	await wait_until(func() -> bool: return yard.driving.mode() == &"foot" and yard.driving.boarding == null, 60 * 6)
	assert_true(bike.model.stand_down(), "left parked: on its stand again")
	VehicleModel.split_headless = false
	return true


func test_traffic_two_wheelers_ride_with_the_stand_up_and_bank() -> bool:
	VehicleModel.split_headless = true
	var view := TrafficVehicleView.make(&"motorbike", 0.4)
	yard.add_child(view)
	assert_true(view.model.has_stand(), "the traffic bike's stand is its own piece")
	assert_false(view.model.stand_down(), "traffic always has a rider: the stand is up")
	var heading := 0.0
	var at := Vector3(0, 0, 30)
	for i in 60:
		heading += 0.02
		at += Vector3(-sin(heading), 0.0, -cos(heading)) * 8.0 / 60.0
		view.set_pose(at, heading, 8.0, 1.0 / 60.0, 5.0)
		await wait_physics_frames(1)
	assert_true(view.model.rotation.z > 0.08, "banked into the left turn (%.2f rad)" % view.model.rotation.z)
	var seat := view.driver_transform()
	assert_true(seat.basis.y.dot(view.global_basis.x) < -0.05, "the rider's seat leans with the bike")
	assert_false(view.stopped_foot(), "moving: feet on the pegs")
	for i in 60:
		view.set_pose(at, heading, 0.0, 1.0 / 60.0, 5.0)
		await wait_physics_frames(1)
	assert_true(view.stopped_foot(), "stopped: a foot down")
	assert_near(view.model.rotation.z, 0.0, 0.02, "and upright")
	view.queue_free()
	await wait_physics_frames(1)
	VehicleModel.split_headless = false
	return true
