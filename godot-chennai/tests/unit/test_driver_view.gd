extends TestCase
## The driver's view as data (G-1100): for every vehicle variant the eyes sit inside the cabin (a
## closed body: inside its body box and under its roof; a two-wheeler or the open race car: over its
## footprint, above the seat), the lens and the head's reach are sane, a closed cabin leaves the
## driver's head room under the roof (`VehicleManifest.fit_headroom`), the generic cockpit prop is
## asked for exactly where the model draws no steering wheel, and the train cab's levers are where
## the driver's hands can reach them.

## The eye's near-plane sphere keeps this far inside the body box, metres.
const INSIDE := 0.04


func before_each() -> void:
	DriverView.clear_cache()


func test_the_eyes_are_inside_every_vehicle() -> bool:
	for id in VehicleCatalog.variant_ids():
		var t := VehicleCatalog.variant(id).type
		var v := DriverView.of(t)
		var box := t.spec.extent()
		var e := v.eye
		if not check(box.size != Vector3.ZERO, "%s has a body box" % id):
			continue
		var over_footprint := e.x > box.position.x + INSIDE and e.x < box.end.x - INSIDE and e.z > box.position.z + INSIDE and e.z < box.end.z - INSIDE
		assert_true(over_footprint, "%s: the eyes %s are over the body %s..%s" % [id, e, box.position, box.end])
		assert_true(e.y > t.driver.y + 0.4, "%s: the eyes are well above the hips (%.2f over %.2f)" % [id, e.y, t.driver.y])
		if DriverView.closed(t):
			# The body's top is the drawn roof when the manifest gives it (an auto's collision box
			# stops at the canopy's waist), else the body box's.
			if t.roof > 0.0:
				assert_true(e.y <= t.roof - 0.1 + 0.0001, "%s: the eyes (%.2f) keep clear of the roof (%.2f)" % [id, e.y, t.roof])
			else:
				assert_true(e.y < box.end.y - INSIDE, "%s: the eyes (%.2f) are under the body box's top (%.2f)" % [id, e.y, box.end.y])
			assert_true(e.y > box.position.y + 0.5, "%s: the eyes are not down in the floor" % id)
		# Ahead of the hips or over them (a reclined race driver's eyes are a little behind them).
		assert_true(e.z < t.driver.z + 0.35, "%s: the eyes are not behind the seat (%.2f vs hips %.2f)" % [id, e.z, t.driver.z])
	return true


func test_lens_and_reach_are_sane_for_every_kind() -> bool:
	for id in VehicleCatalog.variant_ids():
		var t := VehicleCatalog.variant(id).type
		var v := DriverView.of(t)
		assert_true(v.fov >= 60.0 and v.fov <= 80.0, "%s: field of view %.0f" % [id, v.fov])
		assert_true(v.yaw_limit > 0.8 and v.yaw_limit < PI / 2.0 + 0.1, "%s: the head turns %.2f rad either way" % [id, v.yaw_limit])
		assert_true(v.pitch_up > 0.1 and v.pitch_down > 0.2, "%s: looks up and down" % id)
		assert_true(v.near > 0.0 and v.near <= 0.08, "%s: the near plane %.2f lets the hands on the wheel draw" % [id, v.near])
		assert_true(v.roll_share >= 0.0 and v.roll_share <= 1.0, "%s: roll share" % id)
		if t.leans:
			assert_true(v.roll_share > 0.0, "%s: a two-wheeler's view banks with it" % id)
	return true


func test_closed_cabins_leave_head_room_under_the_roof() -> bool:
	var lowered: Array[String] = []
	for id in VehicleCatalog.variant_ids():
		var t := VehicleCatalog.variant(id).type
		if t.leans or t.open_seat or t.kind == &"race" or t.kind == &"auto" or t.roof <= 0.0:
			continue
		var room := t.roof - t.driver.y
		assert_true(room >= VehicleManifest.HEADROOM - 0.001 or is_equal_approx(t.pose.seat_drop, VehicleManifest.MAX_SEAT_DROP), "%s: %.2f m from the hips to the roof" % [id, room])
		if t.pose.seat_drop > 0.0:
			lowered.append("%s %.2f" % [id, t.pose.seat_drop])
	print("    seats lowered for head room: %s" % [lowered])
	return true


func test_views_cycle_includes_the_driver_view() -> bool:
	assert_true(FollowCamera.views_for(false).has(FollowCamera.VIEW_DRIVER), "four wheels offer the driver's view")
	assert_true(FollowCamera.views_for(true).has(FollowCamera.VIEW_DRIVER), "two wheels offer it too")
	assert_eq(FollowCamera.views_for(false)[1], FollowCamera.VIEW_DRIVER, "right after the chase view")
	return true


func test_the_cockpit_prop_only_where_no_wheel_is_drawn() -> bool:
	for id: StringName in [&"hatch_a", &"sedan_b", &"super_gt", &"police", &"truck_a", &"hatchback", &"bus", &"auto", &"motorbike"]:
		var variant := VehicleCatalog.variant(id)
		var m := VehicleModel.build(variant.type, variant)
		DriverView.clear_cache()
		var v := DriverView.of(variant.type)
		var wants := not variant.type.pose.wheel_drawn and not variant.type.leans and variant.type.kind != &"auto"
		assert_eq(v.cockpit != "", wants, "%s: cockpit prop '%s' (wheel drawn: %s)" % [id, v.cockpit, variant.type.pose.wheel_drawn])
		m.free()
	return true


func test_train_cab_levers_are_in_reach_and_the_eyes_over_the_hips() -> bool:
	var hips := Vector3(0.4, 1.9, -9.0)
	var e := CabDriver.eye(hips)
	assert_true(e.y > hips.y + 0.6 and e.y < hips.y + 0.75, "the eyes %.2f m over the hips" % (e.y - hips.y))
	assert_true(e.z < hips.z, "and a little ahead of them")
	for notch in CabDrive.NOTCHES.size():
		var k := CabDriver.knob(1.0, CabDriver.tilt_at(notch))
		assert_true(k.length() < 1.0, "notch %d: the controller's knob %.2f m from the hips" % [notch, k.length()])
		assert_true(k.z < -0.5 and k.y > 0.3, "notch %d: on the desk ahead (%s)" % [notch, k])
	assert_true(CabDriver.knob(1.0, CabDriver.tilt_at(8)).z < CabDriver.knob(1.0, CabDriver.tilt_at(0)).z, "full power is pushed forwards of EMG")
	return true
