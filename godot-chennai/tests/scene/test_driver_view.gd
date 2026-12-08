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


## The worst palm miss of `seat` on the figure, metres: since G-1145 the palm holds the grip from
## its side, its centre `grip_radius + PALM_HALF` from the grip's centre (before: on the centre,
## the grip through the hand), so the miss is the distance from there.
func _palm_miss(fig: HumanFigure, seat: SeatPose) -> float:
	fig.set_seat(seat)
	for i in 2:
		fig.advance(1.0 / 60.0, 0.0, true)
	var miss := 0.0
	for side in 2:
		var d := fig.poser.palm(side).distance_to(seat.palm_target(side))
		miss = maxf(miss, absf(d - (seat.grip_radius + SeatPose.PALM_HALF)))
	return miss


## Models whose grip nodes stand off the drawn bar; the pose follows the drawn bar
## (`test_seating` holds the palms to the triangles). auto_chennai: the nodes are at 1.15 m,
## the bar's top at 1.056 m (measured 7 Dec 2026).
const GRIP_NODE_ABOVE_BAR: Dictionary[String, Vector3] = {"auto_chennai": Vector3(0.0, 0.09, 0.0)}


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
			var at: Vector3 = VehicleModel._in(m, node) - GRIP_NODE_ABOVE_BAR.get(variant.type.model, Vector3.ZERO)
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


## How far below the centre of the drawn frame `world_point` is, and how far off to the side,
## both as shares of the half frame (1: on the edge), at the phone's landscape aspect.
func _in_frame(cam: Camera3D, world_point: Vector3) -> Vector2:
	var c := cam.global_transform.affine_inverse() * world_point
	if c.z > -0.001:
		return Vector2(INF, INF)
	var half_v := tan(deg_to_rad(cam.fov) * 0.5)
	return Vector2(absf(c.x / -c.z) / (half_v * 915.0 / 412.0), (-c.y / -c.z) / half_v)


## G-1145, on the real player in the real vehicles: in the driver's view of a car, a bus, an auto
## and a motorbike the camera looks along the chassis with a level horizon, both palms (and so the
## arms) are inside the frame, the eyes are not out in front of the face, and a closed body's
## windows are open from inside while the view is drawn (its glass cut on, then off again).
## Before: the hatchback's palms were under the frame and its windscreen a dark wall 0.22 m ahead,
## the bus's front cabin wall 0.79 m ahead, the motorbike's eyes 0.17 m in front of the head.
func test_driver_view_shows_the_road_the_hands_and_a_level_horizon() -> bool:
	await yard.load_player()
	for id: StringName in [&"hatch_a", &"bus", &"auto", &"motorbike"]:
		var v := await spawn(id, Vector3(0, 0, 0))
		assert_true(await board(v), "%s: seated" % id)
		var cam := yard.camera()
		if cam.view != FollowCamera.VIEW_DRIVER:
			yard.wiring.toggle_driver_view()
		await wait_until(func() -> bool: return DriverView.closed(v.type) == (v.model.cabin_cut() != null), 60 * 3)
		await wait_physics_frames(20)
		var fig := yard.rig.body.figure
		var c := cam.camera
		var ahead := v.global_transform.basis.inverse() * -c.global_basis.z
		assert_true(ahead.z < -0.9 and absf(ahead.x) < 0.05, "%s: looking ahead along the chassis (%s)" % [id, ahead])
		assert_true(absf(c.global_basis.x.y) < 0.01, "%s: the horizon is level (right %s)" % [id, c.global_basis.x])
		for side in 2:
			var at := _in_frame(c, fig.global_transform * fig.poser.palm(side))
			assert_true(at.x < 0.95 and at.y < 0.95, "%s: palm %d in the frame (%.2f across, %.2f down)" % [id, side, at.x, at.y])
		var head := fig.global_transform * fig.poser.at(PoseRig.HEAD)
		var eye_ahead := -(v.global_basis.inverse() * (c.global_position - head)).z
		assert_true(eye_ahead < 0.14, "%s: the eyes %.2f m ahead of the head joint" % [id, eye_ahead])
		if DriverView.closed(v.type):
			var cut := v.model.cabin_cut()
			assert_true(cut != null and not cut.meshes.is_empty(), "%s: the windows are open from inside" % id)
			assert_true(v.type.cabin_roof > 0.0, "%s: the roof liner was measured" % id)
			var local := v.model.global_transform.affine_inverse() * c.global_position
			assert_true(local.y <= v.type.cabin_roof - v.model.position.y - 0.1, "%s: the eyes %.2f under the liner %.2f" % [id, local.y, v.type.cabin_roof - v.model.position.y])
		yard.wiring.toggle_driver_view()
		await wait_physics_frames(2)
		assert_true(v.model.cabin_cut() == null, "%s: out of the view the body is whole again" % id)
		await _leave(v)
		v.queue_free()
		await wait_physics_frames(3)
	return true


## Palms on the drawn wheel or bars (the owner, 6 Dec 2026: hands must hold them), metres.
const HOLD_TOLERANCE := 0.015


## How the player's hands hold the grips drawn on `v` now (metres, radians), the worst of both:
## x how far the palm is off the grip's surface (its centre `grip_radius + PALM_HALF` from the
## grip's line); y the angle between the knuckles' line and the grip's line; z how far the middle
## finger's last joint is from the grip (curled round it, not pointing away). `split` gets the two
## parts of the palm's miss: from the pose's own grip, and the pose's grip from the drawn one.
func _hold(v: Vehicle, split: Array[float] = []) -> Vector3:
	var fig := yard.rig.body.figure
	var seat := fig.seat
	var r := fig.poser
	var worst := Vector3.ZERO
	split.assign([0.0, 0.0])
	for side in 2:
		var grip := v.model.global_transform * v.model.drawn_grip(v.type, side, SeatPose.MAX_HAND_TURN)
		var own := fig.global_transform * seat.palm_target(side)
		var palm := fig.global_transform * r.palm(side)
		var line := (fig.global_basis * seat.grip_axis(side, seat.palm_target(side))).normalized()
		var off := palm - grip
		off -= line * off.dot(line)
		var surface := absf(off.length() - (seat.grip_radius + SeatPose.PALM_HALF))
		worst.x = maxf(worst.x, surface)
		split[0] = maxf(split[0], absf((palm - own).length() - (seat.grip_radius + SeatPose.PALM_HALF)))
		split[1] = maxf(split[1], own.distance_to(grip))
		var f := r.fingers[side]
		if f.size() >= 12:
			var index := fig.global_transform * (r.to_fig * r.skeleton.get_bone_global_pose(f[0]).origin)
			var pinky := fig.global_transform * (r.to_fig * r.skeleton.get_bone_global_pose(f[9]).origin)
			var across := (pinky - index).normalized()
			worst.y = maxf(worst.y, acos(clampf(absf(across.dot(line)), 0.0, 1.0)))
			var tip := fig.global_transform * (r.to_fig * r.skeleton.get_bone_global_pose(f[5]).origin)
			var to_tip := tip - grip
			to_tip -= line * to_tip.dot(line)
			worst.z = maxf(worst.z, to_tip.length())
	return worst


## G-1145 and the owner's grip rule (6 Dec 2026: the hands did not hold the wheel or the bars): for
## one variant of every kind, with the wheel or bars turned (0.6 of full lock; past
## `SeatPose.MAX_HAND_TURN` a wheel's rim slides through the hands, which stay on it), in the chase
## view and in the driver's view (where an auto's driver sits up), both hands hold the drawn grip:
## the palm on its surface within 1.5 cm, the knuckles along it within 35°, the curled middle finger
## within 4 cm of its line. Before: palms 1.0-9.1 cm off, the hands beside or on top of the grips.
func test_both_hands_hold_the_wheel_or_bars_turned_in_both_views() -> bool:
	await yard.load_player()
	VehicleModel.split_headless = true
	var report: Array[String] = []
	for id: StringName in [&"hatch_a", &"sedan_b", &"police", &"taxi", &"suv", &"ambulance", &"goods_carrier", &"truck_a", &"bus", &"bus_lowfloor", &"auto", &"share_auto", &"auto_chennai", &"motorbike", &"sport_bike", &"cruiser_bike"]:
		# Every variant spawns at the same spot: the player, left beside the last one's door, must not
		# stand where the next one appears. With truck_a's door at its cab (6 Dec 2026) the player got
		# out at (1.3, -2.35), inside the city bus spawned next, which the overlap pushed back at
		# 15 m/s while it was boarded (its steering then cut by speed: the hands 9 cm off the rim).
		yard.rider.place(Vector3(0, 0, 12), 0.0)
		await wait_physics_frames(2)
		var v := await spawn(id, Vector3(0, 0, 0))
		if not check(await board(v), "%s: seated" % id):
			continue
		var cam := yard.camera()
		if cam.view == FollowCamera.VIEW_DRIVER:
			yard.wiring.toggle_driver_view()
		yard.driving.steer = 0.6
		await wait_physics_frames(40)
		var parts: Array[float] = []
		var outside := _hold(v, parts)
		yard.wiring.toggle_driver_view()
		await wait_until(func() -> bool: return DriverView.closed(v.type) == (v.model.cabin_cut() != null), 60 * 3)
		await wait_physics_frames(20)
		var inside := _hold(v)
		report.append("%s palm %.1f/%.1f cm, knuckles %.0f/%.0f deg, finger %.1f/%.1f cm (outside: own %.1f, own-drawn %.1f)" % [id, outside.x * 100.0, inside.x * 100.0, rad_to_deg(outside.y), rad_to_deg(inside.y), outside.z * 100.0, inside.z * 100.0, parts[0] * 100.0, parts[1] * 100.0])
		assert_true(absf(v.steering()) > 0.1, "%s: the wheel is turned (%.2f)" % [id, v.steering()])
		for k in 2:
			var h := outside if k == 0 else inside
			var where := "outside" if k == 0 else "driver's view"
			assert_true(h.x < HOLD_TOLERANCE, "%s, %s: a palm %.1f cm off the turned grip's surface" % [id, where, h.x * 100.0])
			assert_true(h.y < deg_to_rad(35.0), "%s, %s: knuckles %.0f° off the grip's line" % [id, where, rad_to_deg(h.y)])
			assert_true(h.z < 0.04, "%s, %s: the middle finger %.1f cm from the grip (not round it)" % [id, where, h.z * 100.0])
		yard.driving.steer = 0.0
		yard.wiring.toggle_driver_view()
		await _leave(v)
		v.queue_free()
		await wait_physics_frames(3)
	print("    hands on the grips (outside/driver's view): %s" % [report])
	VehicleModel.split_headless = false
	return true


## Stops, gets out and waits until the player is on foot (a bus's driver walks down its steps).
func _leave(v: Vehicle) -> void:
	yard.driving.gas = false
	yard.driving.brake = true
	await wait_until(func() -> bool: return absf(v.forward_speed()) < 0.3, 60 * 8)
	yard.driving.brake = false
	yard.driving.exit()
	var out := await wait_until(func() -> bool: return yard.driving.mode() == &"foot" and yard.driving.boarding == null, 60 * 15)
	assert_true(out, "got out of the %s" % v.type.model)


## G-1145: moving, the eyes stay where the drawn model puts them (compared after the frame's
## physics, as drawn); a motorbike stopped on its foot keeps the horizon level while it leans.
func test_driver_view_rides_with_the_body_and_a_stopped_bike_stays_level() -> bool:
	await yard.load_player()
	var car := await spawn(&"hatch_a", Vector3(0, 0, 0))
	assert_true(await board(car), "seated")
	var cam := yard.camera()
	if cam.view != FollowCamera.VIEW_DRIVER:
		yard.wiring.toggle_driver_view()
	yard.driving.gas = true
	await wait_until(func() -> bool: return car.forward_speed() > 10.0, 60 * 6)
	await (Engine.get_main_loop() as SceneTree).process_frame
	var drawn := car.model.global_transform * cam.driver_eye
	assert_true(car.forward_speed() > 10.0, "moving (%.1f m/s)" % car.forward_speed())
	assert_true(cam.camera.global_position.distance_to(drawn) < 0.02, "the eyes ride with the model: %.3f m off at %.1f m/s" % [cam.camera.global_position.distance_to(drawn), car.forward_speed()])
	yard.wiring.toggle_driver_view()
	await _leave(car)
	car.queue_free()
	await wait_physics_frames(3)
	VehicleModel.split_headless = true
	var bike := await spawn(&"motorbike", Vector3(0, 0, 0))
	assert_true(await board(bike), "on the bike")
	if cam.view != FollowCamera.VIEW_DRIVER:
		yard.wiring.toggle_driver_view()
	await wait_game_seconds(1.5)
	assert_true(bike.foot_down() > 0.8, "stopped on a foot (%.2f)" % bike.foot_down())
	assert_true(absf(bike.model.rotation.z) > 0.04, "the bike leans onto it (%.3f)" % bike.model.rotation.z)
	assert_true(absf(cam.camera.global_basis.x.y) < 0.01, "the view stays level (right %s)" % cam.camera.global_basis.x)
	yard.wiring.toggle_driver_view()
	await _leave(bike)
	VehicleModel.split_headless = false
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
