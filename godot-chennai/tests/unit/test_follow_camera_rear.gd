extends TestCase
## The non-flipping reverse camera (decision 4/C1/J1/R1, "Madras 24/7 Night Pass"): reversing (or
## the LOOK button) tilts and raises the existing chase camera instead of swinging it round to the
## far side of the vehicle (the bug: the vehicle's own body then hid the ground behind it). See
## `src/player/follow_camera.gd`.

const STEP := 1.0 / 60.0


func _cam() -> FollowCamera:
	var c := FollowCamera.new()
	var target := Node3D.new()
	root.add_child(target)
	root.add_child(c)
	c.set_physics_process(false)
	c.follow(target)
	c.update(STEP)
	return c


## Driving dead ahead (heading 0, facing -Z), then reversing: the camera's yaw never swings to
## the far side (it would move past PI/2 from the forward heading if it had).
func test_reversing_never_swings_the_camera_to_the_far_side() -> bool:
	var c := _cam()
	# A few steps forwards first to settle the yaw behind the vehicle, as normal driving does.
	for i in 30:
		c.chase(Vector3(0, 0, -8.0), 0.0, 8.0, 20.0, STEP)
		c.update(STEP)
	var yaw_driving := c.yaw
	for i in 90:
		c.chase(Vector3(0, 0, 3.0), 0.0, -3.0, 20.0, STEP)
		c.update(STEP)
	assert_true(absf(wrapf(c.yaw - yaw_driving, -PI, PI)) < 0.3, "yaw stays on the same side reversing (was %.2f, now %.2f)" % [yaw_driving, c.yaw])
	assert_true(c.rear, "rear is true while reversing past REAR_ON")
	c.free()
	return true


## The camera tilts down (more pitch) and sits a little further back while reversing, instead of
## moving to the vehicle's far side.
func test_reversing_tilts_and_lifts_instead_of_flipping() -> bool:
	var c := _cam()
	c.pitch = 0.3
	for i in 30:
		c.chase(Vector3(0, 0, -8.0), 0.0, 8.0, 20.0, STEP)
		c.update(STEP)
	var dir_driving := (c.global_position - c.focus()).normalized()
	var distance_driving := c.distance
	for i in 90:
		c.chase(Vector3(0, 0, 3.0), 0.0, -3.0, 20.0, STEP)
		c.update(STEP)
	var dir_reversing := (c.global_position - c.focus()).normalized()
	# More pitch (tilted down over the boot), not a different side (dir.y grows, x/z keep sign).
	assert_true(dir_reversing.y > dir_driving.y + 0.05, "more pitch while reversing (%.2f vs %.2f)" % [dir_reversing.y, dir_driving.y])
	assert_true(sign(dir_reversing.z) == sign(dir_driving.z), "camera stays behind, not swapped to the nose side")
	assert_true(c.distance > distance_driving, "a little further back/up while reversing")
	c.free()
	return true


## Letting off the brake (forwards again) eases the tilt back out; it does not stay stuck rear.
func test_rear_tilt_eases_back_out_moving_forward_again() -> bool:
	var c := _cam()
	for i in 90:
		c.chase(Vector3(0, 0, 3.0), 0.0, -3.0, 20.0, STEP)
		c.update(STEP)
	assert_true(c.rear, "reversing")
	for i in 90:
		c.chase(Vector3(0, 0, -8.0), 0.0, 8.0, 20.0, STEP)
		c.update(STEP)
	assert_false(c.rear, "driving forward past REAR_OFF turns rear off again")
	c.free()
	return true


## LOOK (hold the CAMERA button): looks back at any speed, forwards or not, without the camera
## swinging to the vehicle's far side either.
func test_look_button_looks_back_while_driving_forward() -> bool:
	var c := _cam()
	for i in 30:
		c.chase(Vector3(0, 0, -8.0), 0.0, 8.0, 20.0, STEP)
		c.update(STEP)
	var yaw_driving := c.yaw
	assert_false(c.rear, "not looking back yet")
	c.looking_back = true
	for i in 60:
		c.chase(Vector3(0, 0, -8.0), 0.0, 8.0, 20.0, STEP)
		c.update(STEP)
	assert_true(c.rear, "LOOK forces rear on, even driving forwards")
	assert_true(absf(wrapf(c.yaw - yaw_driving, -PI, PI)) < 0.3, "still the same side, just tilted")
	assert_true((c.global_position - c.focus()).normalized().y > 0.3, "tilted down to look back")
	c.looking_back = false
	for i in 60:
		c.chase(Vector3(0, 0, -8.0), 0.0, 8.0, 20.0, STEP)
		c.update(STEP)
	assert_false(c.rear, "letting go of LOOK turns rear off when driving forwards")
	c.free()
	return true


## Driver's-eyes views look back over the shoulder (not straight back over the bonnet), eased.
func test_bonnet_view_looks_back_over_the_shoulder_when_reversing() -> bool:
	var c := _cam()
	c.set_view(FollowCamera.VIEW_BONNET)
	var forward := Vector3(0.0, 0.0, -1.0)
	for i in 90:
		c.chase(Vector3(0, 0, 3.0), 0.0, -3.0, 20.0, STEP)
		c.update(STEP)
	# The camera's own -Z basis is its look direction after look_at().
	var look_dir := -c.global_transform.basis.z
	assert_true(look_dir.dot(forward) < -0.3, "looking mostly backward")
	assert_true(absf(look_dir.x) > 0.05, "off to one side (the shoulder), not dead astern")
	c.free()
	return true


## `mirror_kind_for` (the HUD inset is not built yet; this is the gate it will use): a bike never
## gets one, a bus gets the side pair, a car the rear one, and Low turns every one off.
func test_mirror_kind_for_gates_by_vehicle_and_quality() -> bool:
	assert_eq(FollowCamera.mirror_kind_for(&"car", QualitySettings.HIGH), &"rear", "car: rear mirror")
	assert_eq(FollowCamera.mirror_kind_for(&"auto", QualitySettings.MEDIUM), &"rear", "auto: rear mirror")
	assert_eq(FollowCamera.mirror_kind_for(&"bus", QualitySettings.HIGH), &"side", "bus: side mirrors")
	assert_eq(FollowCamera.mirror_kind_for(&"bike", QualitySettings.HIGH), &"none", "bike: no mirror")
	assert_eq(FollowCamera.mirror_kind_for(&"car", QualitySettings.LOW), &"none", "Low: off even for a car")
	assert_eq(FollowCamera.mirror_kind_for(&"bus", QualitySettings.LOW), &"none", "Low: off even for a bus")
	return true
