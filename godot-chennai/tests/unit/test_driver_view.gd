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


## The phone's landscape frame (915 x 412) for the frame checks below.
const ASPECT := 915.0 / 412.0


## G-1145: at the resting view (straight ahead, `tilt` down) both palms on the wheel or bars are
## inside the frame, and so is the road ahead (the ground 15 m ahead below the centre's top half,
## the horizon under the top edge). Measured with each model's own grips. Before: the hatchback's
## palms were 2° below a 70° frame, the motorbike's 24°.
func test_both_palms_and_the_road_ahead_are_in_the_resting_frame() -> bool:
	for id in VehicleCatalog.variant_ids():
		var variant := VehicleCatalog.variant(id)
		var t := variant.type
		var m := VehicleModel.build(t, variant)
		DriverView.clear_cache()
		var v := DriverView.of(t)
		var half_v := deg_to_rad(v.fov) * 0.5
		var tan_h := tan(half_v) * ASPECT
		var view := Basis.from_euler(Vector3(-v.tilt, 0.0, 0.0))
		for p in DriverView.palms(t):
			var c := view.inverse() * (p - v.eye)
			if not check(c.z < -0.01, "%s: the palm %s is ahead of the eyes %s" % [id, p, v.eye]):
				continue
			var down := atan2(-c.y, -c.z)
			assert_true(down < half_v * 0.92, "%s: a palm %.0f° under the centre of a %.0f° frame" % [id, rad_to_deg(down), v.fov])
			assert_true(absf(c.x / -c.z) < tan_h * 0.95, "%s: a palm off the side of the frame" % id)
		assert_true(v.tilt < half_v * 0.8, "%s: the horizon (%.0f° up) is in the frame" % [id, rad_to_deg(v.tilt)])
		var ground := VehicleModel.settled_ground(t.spec)
		var road := view.inverse() * (Vector3(v.eye.x, ground, v.eye.z - 15.0) - v.eye)
		assert_true(atan2(-road.y, -road.z) < half_v * 0.9, "%s: the road 15 m ahead is in the frame" % id)
		m.free()
	DriverView.clear_cache()
	return true


func test_views_cycle_includes_the_driver_view() -> bool:
	assert_true(FollowCamera.views_for(false).has(FollowCamera.VIEW_DRIVER), "four wheels offer the driver's view")
	assert_true(FollowCamera.views_for(true).has(FollowCamera.VIEW_DRIVER), "two wheels offer it too")
	assert_eq(FollowCamera.views_for(false)[1], FollowCamera.VIEW_DRIVER, "right after the chase view")
	return true


## G-1145, screenshot-free: from the eyes of every closed vehicle the driver can take, with the
## glass cut on, sight lines straight ahead and a little down and to either side (within 0.2 rad; out at 0.4
## the A-pillar may be in the way) meet nothing of
## the vehicle's own body within its length (the road ahead is seen), and the eyes keep
## `roof_clear` under the roof liner measured on the model. Without the cut the hatchback's sight
## ahead hit its windscreen 0.22 m away and the city bus's its cabin wall 0.79 m away; its eyes
## were 0.08 m under the liner.
func test_the_road_ahead_is_seen_through_every_closed_body() -> bool:
	CabinCut.clear_cache()
	for id in VehicleCatalog.variant_ids():
		var variant := VehicleCatalog.variant(id)
		var t := variant.type
		if not DriverView.closed(t):
			continue
		var m := VehicleModel.build(t, variant)
		t.cabin_roof = 0.0
		DriverView.clear_cache()
		var v := DriverView.of(t)
		var cut := await CabinCut.build(m, t, v.eye - m.position, v.belt, INF, v.inside_width)
		DriverView.fit_to_cabin(t, cut, m.position.y)
		DriverView.clear_cache()
		v = DriverView.of(t)
		var eye := v.eye - m.position
		var tris := await CabinCut.body_triangles(m)
		cut.mark(m, tris)
		var reach := t.spec.extent().size.z
		var blocked: Array[String] = []
		for pitch: float in [0.0, -0.1]:
			for yaw: float in [-0.4, -0.2, 0.0, 0.2, 0.4]:
				var dir := Basis.from_euler(Vector3(pitch, yaw, 0.0)) * Vector3.FORWARD
				var d := CabinCut.first_hit(tris, eye, dir, reach)
				# Out at 0.4 rad a right-hand driver may look at the A-pillar: allowed.
				if d >= 0.0 and absf(yaw) < 0.3:
					blocked.append("%.1f/%.1f at %.2f m" % [yaw, pitch, d])
		assert_true(blocked.is_empty(), "%s (%s): the sight ahead is blocked by its own body: %s" % [id, t.model, blocked])
		if cut.liner < INF:
			var room := CabinCut.first_hit(tris, eye, Vector3.UP, 5.0)
			var clear := float(DriverView.settings(t.kind, t.model).get("roof_clear", 0.14))
			assert_true(room < 0.0 or room >= clear - 0.01, "%s: the eyes %.2f m under the roof (want %.2f)" % [id, room, clear])
		t.cabin_roof = 0.0
		m.free()
	DriverView.clear_cache()
	CabinCut.clear_cache()
	return true


## 6 Dec 2026 bug list item 1: the stolen flatbed's (truck_a) estimated seat put the driver on the flat
## bed 2.1 m behind the cab (hips 0.1 m under the bed's top), and truck_b was built facing backwards
## (its seat in the cargo box, 0.36 m under the load floor). For every closed vehicle, with the glass
## cut as the driver's view draws it (a scan's interior blobs gone): the line from the driver's hips up
## to the eyes (where the torso and head are) meets nothing of the body; there is a roof over the eyes
## within 1.2 m (glass the view opens counts: the coupes' rear window starts over the driver; an open
## bed has none); a seat or floor is under the hips within 0.8 m (the owner's cars have their seats
## deleted: the floor is 0.5-0.66 m down); the steering wheel's hub is 0.2-0.7 m ahead of the hips.
func test_the_driver_sits_in_the_cab_under_its_roof() -> bool:
	CabinCut.clear_cache()
	var rooms: Array[String] = []
	for id in VehicleCatalog.variant_ids():
		var variant := VehicleCatalog.variant(id)
		var t := variant.type
		if not DriverView.closed(t):
			continue
		var m := VehicleModel.build(t, variant)
		t.cabin_roof = 0.0
		DriverView.clear_cache()
		var v := DriverView.of(t)
		var cut := await CabinCut.build(m, t, v.eye - m.position, v.belt, INF, v.inside_width)
		DriverView.fit_to_cabin(t, cut, m.position.y)
		v = DriverView.of(t)
		var tris := await CabinCut.body_triangles(m)
		cut.mark(m, tris)
		var hip := t.driver - m.position
		var eye := v.eye - m.position
		var torso := CabinCut.first_hit(tris, hip, (eye - hip).normalized(), (eye - hip).length())
		assert_true(torso < 0.0, "%s (%s): the body between the driver's hips %s and eyes %s, %.2f m up" % [id, t.model, hip, eye, torso])
		var roof := CabinCut.first_hit(tris, eye, Vector3.UP, 3.0)
		if roof < 0.0:
			roof = CabinCut.first_hit(await CabinCut.body_triangles(m), eye, Vector3.UP, 3.0)
		assert_true(roof >= 0.0 and roof < 1.2, "%s (%s): a roof over the eyes (hit at %.2f m)" % [id, t.model, roof])
		var down := CabinCut.first_hit(tris, hip, Vector3.DOWN, 3.0)
		assert_true(down >= 0.0 and down < 0.8, "%s (%s): a seat under the hips (hit at %.2f m)" % [id, t.model, down])
		assert_true(-t.pose.hub.z > 0.2 and -t.pose.hub.z < 0.7, "%s (%s): the wheel's hub %.2f m ahead of the hips" % [id, t.model, -t.pose.hub.z])
		rooms.append("%s %.2f/%.2f" % [t.model, roof, down])
		t.cabin_roof = 0.0
		m.free()
	print("    roof over the eyes / seat under the hips: %s" % [rooms])
	DriverView.clear_cache()
	CabinCut.clear_cache()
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
