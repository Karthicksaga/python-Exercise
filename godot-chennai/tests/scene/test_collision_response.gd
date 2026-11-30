extends YardTest
## Collision response and the camera on close hits (G-750, the gameplay-video review: cars wedged
## against buses and barricades, the camera inside a bus or inside the player's own cabin while
## reversing). In the yard: a vehicle driven into a static wall backs out and drives on; one that
## meets the wall at a glancing angle slides along it instead of sticking; a traffic bus is as solid as its
## body, so a car rear-ending it stops at its bumper, not inside it; the bonnet eye stays inside the
## driver's own body and never inside the bus; reversing in the bonnet view looks back from behind
## the rear face, not through the cabin; a bounce back in a forward gear keeps the view ahead; and
## the chase camera is never inside geometry on a close hit. Waits in game time.

const AT := Vector3(40, 0, -60)


func _traffic(variant: StringName, at: Vector3, heading: float) -> TrafficVehicleView:
	var tv := TrafficVehicleView.make(variant, 0.0)
	yard.add_child(tv)
	tv.set_pose(at, heading, 0.0, 1.0 / 60.0, 5.0)
	await wait_physics_frames(3)
	return tv


## True when a sphere of `radius` at `p` overlaps a world, people or vehicle collider other than
## `skip` (the camera's near plane inside geometry).
func _inside_geometry(p: Vector3, radius: float, skip: CollisionObject3D) -> bool:
	var space := yard.get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var s := SphereShape3D.new()
	s.radius = radius
	q.shape = s
	q.transform = Transform3D(Basis.IDENTITY, p)
	q.collision_mask = FollowCamera.VIEW_MASK
	q.exclude = [skip.get_rid()] if skip != null else []
	return not space.intersect_shape(q, 1).is_empty()


## A point in `body`'s frame is inside the union of `spec`'s chassis boxes (grown by `grow`).
static func _in_body(body: Node3D, spec: VehicleSpec, p: Vector3, grow: float) -> bool:
	return spec.extent().grow(grow).has_point(body.global_transform.affine_inverse() * p)


func test_a_car_driven_into_a_wall_backs_out_and_drives_on() -> bool:
	var car := await spawn(&"hatchback", Vector3(0, 0, VehicleYard.WALL_Z + 12.0))
	await board(car)
	car.set_speed(40.0 / 3.6)
	await wait_until(func() -> bool: return yard.driving.last_hit != null, 60 * 3)
	assert_true(yard.driving.last_hit != null, "the wall was hit")
	# Pressing on into the wall for a second (a driver who did not see it), then reversing.
	await hold_gas(1.0)
	var at_wall := car.global_position
	yard.driving.select_gear("R")
	await wait_physics_frames(2)
	await hold_gas(2.0)
	var back := car.global_position.z - at_wall.z
	assert_true(back > 3.0, "backed %.1f m away from the wall in 2 s" % back)
	# Stop, then D (the gearbox changes direction only at a standstill).
	await hold_brake(1.0)
	yard.driving.select_gear("D")
	assert_true(await wait_until(func() -> bool: return yard.driving.gearbox.gear == "D", 60 * 2), "back in D")
	var before := car.global_position
	await hold_gas(1.5, 0.6)
	assert_true(car.global_position.distance_to(before) > 4.0, "drives off again (%.1f m)" % car.global_position.distance_to(before))
	assert_eq(yard.driving.mode(), &"driving", "still driving")
	return true


func test_a_glancing_hit_slides_along_the_wall() -> bool:
	# Into the wall 30 degrees off its face at 50 km/h, GAS held: the car turns along the wall and
	# carries on (it does not stick by its corner). Square on, it stops: that is a crash.
	var heading := deg_to_rad(60.0)
	var car := await spawn(&"hatchback", Vector3(6.0, 0, VehicleYard.WALL_Z + 10.0), heading)
	await board(car)
	car.set_speed(50.0 / 3.6)
	yard.driving.gas = true
	await wait_until(func() -> bool: return yard.driving.last_hit != null, 60 * 3)
	var hit_at := car.global_position
	var slowest := INF
	var through := 0
	for i in 120:
		await wait_physics_frames(1)
		if i > 30:
			slowest = minf(slowest, car.linear_velocity.length())
		# Along the wall (it is 30 m wide), the car's centre never gets past its face.
		if absf(car.global_position.x) < 14.0 and car.global_position.z < VehicleYard.WALL_Z + VehicleYard.WALL_THICKNESS / 2.0:
			through += 1
	yard.driving.gas = false
	var along := absf(car.global_position.x - hit_at.x)
	assert_true(yard.driving.last_hit != null, "the wall was hit")
	assert_true(along > 10.0, "moved %.1f m along the wall in 2 s" % along)
	assert_true(slowest > 3.0, "never stuck against it (slowest %.1f m/s)" % slowest)
	assert_eq(through, 0, "never through the wall")
	return true


func test_a_traffic_bus_is_as_solid_as_its_body() -> bool:
	var tv := await _traffic(&"bus", AT, 0.0)
	var spec := tv.variant.type.spec
	var shapes := tv.find_children("*", "CollisionShape3D", false, false)
	assert_eq(shapes.size(), spec.solid_boxes().size(), "one box per chassis box")
	var rear := -INF
	for n in shapes:
		var cs := n as CollisionShape3D
		rear = maxf(rear, cs.position.z + ((cs.shape as BoxShape3D).size.z * 0.5))
	assert_near(rear, spec.extent().end.z, 0.001, "the rear box reaches the body's rear (%.2f m)" % rear)
	# A car rear-ends it at 40 km/h: it stops at the bus's rear face, not inside the body.
	var car := await spawn(&"hatchback", AT + Vector3(0, 0, 14.0))
	await board(car)
	car.set_speed(40.0 / 3.6)
	await wait_until(func() -> bool: return yard.driving.last_hit != null, 60 * 3)
	await wait_physics_frames(20)
	var bus_rear := tv.global_position.z + spec.extent().end.z
	var car_front := car.global_position.z + car.type.spec.extent().position.z
	assert_true(car_front > bus_rear - 0.1, "the car's nose stops at the bus (%.2f m in)" % (bus_rear - car_front))
	return true


func test_the_bonnet_eye_stays_in_its_own_body_and_never_inside_a_bus() -> bool:
	var car := await spawn(&"auto", AT + Vector3(0, 0, 12.0))
	await board(car)
	var cam := yard.camera()
	cam.set_view(FollowCamera.VIEW_BONNET)
	var tv := await _traffic(&"bus", AT, 0.0)
	car.set_speed(25.0 / 3.6)
	var eye_out := 0
	var in_bus := 0
	var in_geometry := 0
	for i in 120:
		await wait_physics_frames(1)
		var local := car.global_transform.affine_inverse() * cam.global_position
		if local.z < car.type.spec.extent().position.z:
			eye_out += 1
		if _in_body(tv, tv.variant.type.spec, cam.global_position, 0.0):
			in_bus += 1
		if _inside_geometry(cam.global_position, cam.camera.near * 0.5, car):
			in_geometry += 1
	assert_true(yard.driving.last_hit != null, "the auto hit the bus")
	assert_eq(eye_out, 0, "the eye never ahead of the auto's nose")
	assert_eq(in_bus, 0, "never inside the bus")
	assert_eq(in_geometry, 0, "never inside any collider")
	return true


func test_reversing_in_the_bonnet_view_looks_back_from_behind_the_rear() -> bool:
	var car := await spawn(&"hatchback", AT + Vector3(0, 0, 12.0))
	await board(car)
	var cam := yard.camera()
	cam.set_view(FollowCamera.VIEW_BONNET)
	yard.driving.select_gear("R")
	await wait_physics_frames(2)
	await hold_gas(1.0)
	assert_true(cam.rear, "reversing turns the view round")
	var local := car.global_transform.affine_inverse() * cam.global_position
	var look := car.global_basis.inverse() * (-cam.global_basis.z)
	var spec := car.type.spec
	assert_true(local.z > spec.extent().end.z, "the eye is behind the rear face (%.2f, rear %.2f)" % [local.z, spec.extent().end.z])
	assert_true(look.z > 0.9, "looking back (%s)" % look)
	# Nothing of the car between the eye and what it looks at: a ray from the eye backwards does not
	# meet the car's own body.
	var space := yard.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(cam.global_position, cam.global_position + (-cam.global_basis.z) * 6.0, PhysicsLayers.VEHICLES)
	var hit := space.intersect_ray(q)
	assert_true(hit.is_empty() or hit["collider"] != car, "the view back is not through its own cabin")
	return true


## Reversing in R (owner, 28 Nov 2026): the driver turns round to look back, over the shoulder,
## and faces ahead again when driving forwards (the turn on the skeleton: `test_human_figure`).
func test_the_driver_looks_back_over_the_shoulder_while_reversing() -> bool:
	var car := await spawn(&"hatchback", AT + Vector3(0, 0, 12.0))
	await board(car)
	var seat := yard.rider.seat_for(car.type)
	await hold_gas(0.8)
	await wait_physics_frames(10)
	assert_near(yard.driving.look_back_amount, 0.0, 0.01, "driving forwards: eyes ahead")
	assert_near(seat.look_back, 0.0, 0.01, "the seated pose too")
	yard.driving.select_gear("R")
	await wait_physics_frames(2)
	yard.driving.gas = true
	await wait_until(func() -> bool: return car.forward_speed() < -1.0, 60 * 3)
	await wait_game_seconds(1.0)
	assert_true(car.forward_speed() < -0.3, "rolling back (%.2f m/s)" % car.forward_speed())
	assert_true(yard.driving.look_back_amount > 0.95, "looking back (%.2f)" % yard.driving.look_back_amount)
	assert_true(seat.look_back > 0.95, "the seated pose turns (%.2f)" % seat.look_back)
	assert_eq(seat.look_side, 1.0 if car.type.driver.x >= -0.05 else -1.0, "a car's driver turns back through the cabin")
	yard.driving.gas = false
	yard.driving.select_gear("D")
	await wait_until(func() -> bool: return yard.driving.gearbox.gear == "D", 60 * 2)
	await hold_gas(1.0)
	await wait_physics_frames(10)
	assert_true(yard.driving.look_back_amount < 0.05, "forwards again: eyes ahead (%.2f)" % yard.driving.look_back_amount)
	assert_true(seat.look_back < 0.05, "the seated pose too")
	return true


func test_bouncing_back_in_a_forward_gear_keeps_the_view_ahead() -> bool:
	var target := Node3D.new()
	root.add_child(target)
	var cam := FollowCamera.new()
	root.add_child(cam)
	cam.target = target
	cam.set_view(&"bonnet")
	cam.reverse_gear = 0
	for i in 10:
		cam.chase(Vector3(0, 0, 2), 0.0, -2.0, 20.0, 1.0 / 60.0)
		cam.update(1.0 / 60.0)
	assert_false(cam.rear, "rolling back off a barrier in D: still looking ahead")
	cam.reverse_gear = 1
	for i in 5:
		cam.chase(Vector3(0, 0, 2), 0.0, -2.0, 20.0, 1.0 / 60.0)
		cam.update(1.0 / 60.0)
	assert_true(cam.rear, "in R: looking back")
	cam.reverse_gear = 0
	cam.chase(Vector3.ZERO, 0.0, 0.0, 20.0, 1.0 / 60.0)
	cam.update(1.0 / 60.0)
	assert_false(cam.rear, "back in D: ahead again at once")
	cam.queue_free()
	target.queue_free()
	await wait_frames(1)
	return true


func test_the_chase_camera_is_never_inside_geometry_on_a_close_hit() -> bool:
	# Nose into a traffic bus beside the yard's houses, then reverse out; every frame the chase
	# camera's near plane is clear of colliders.
	var tv := await _traffic(&"bus", Vector3(-6.0, 0, -40.0), 0.0)
	var car := await spawn(&"hatchback", Vector3(-6.0, 0, -26.0))
	await board(car)
	var cam := yard.camera()
	cam.set_view(FollowCamera.VIEW_CHASE)
	car.set_speed(35.0 / 3.6)
	yard.driving.gas = true
	var inside := 0
	for i in 150:
		await wait_physics_frames(1)
		if _inside_geometry(cam.global_position, cam.camera.near * 0.5, car):
			inside += 1
	yard.driving.gas = false
	yard.driving.select_gear("R")
	yard.driving.gas = true
	for i in 90:
		await wait_physics_frames(1)
		if _inside_geometry(cam.global_position, cam.camera.near * 0.5, car):
			inside += 1
	yard.driving.gas = false
	assert_true(yard.driving.last_hit != null, "the bus was hit")
	assert_true(is_instance_valid(tv), "the bus is there")
	assert_eq(inside, 0, "the camera was never inside a collider")
	return true
