extends TestCase
## The bus job's failure card in the layer, without the city (CHECK-TRANSIT defects 1, 2 and 4):
## leaving the bus fails the job once (not every frame), SKIP only after three real failures, RETRY
## after a fail at the last stop has a stop to serve, and DOORS clear of the driving controls for
## every steering scheme, hand and button size at the phone sizes.

const NORTH := Vector2(0, -1)
const DT := 1.0 / 30.0
const SIZES: Array[Vector2] = [Vector2(915, 412), Vector2(915, 458), Vector2(1098, 412), Vector2(915, 686), Vector2(1280, 720)]


func _shift() -> BusRouteShift:
	var stops: Array[BusRouteShift.Stop] = []
	var along := PackedFloat32Array([0.0, 300.0, 600.0])
	var dwells := PackedFloat32Array([5.0, 5.0, 5.0])
	var due := BusRouteShift.due_times(along, dwells)
	for i in 3:
		stops.append(BusRouteShift.Stop.make("Stop %d" % i, -3.0, -along[i], due[i], 1 if i < 2 else 0, 1 if i > 0 else 0, along[i]))
	return BusRouteShift.make("Test", stops, 600.0)


func _layer() -> TransitJobsLayer:
	var layer := TransitJobsLayer.new()
	root.add_child(layer)
	return layer


func _buttons(layer: TransitJobsLayer) -> Array[Button]:
	var out: Array[Button] = []
	for n in layer.card.find_children("*", "Button", true, false):
		if not n.is_queued_for_deletion():
			out.append(n as Button)
	return out


## Out of the bus past LEFT_BUS: one failure, the card built once and left alone.
func _leave_bus(layer: TransitJobsLayer) -> void:
	layer.set(&"_out_of_bus", TransitJobsLayer.LEFT_BUS - 0.05)
	await wait_physics_frames(12)


func test_leaving_the_bus_fails_once_and_skip_needs_three_real_failures() -> bool:
	var layer := _layer()
	await wait_frames(1)
	layer.start_shift(_shift(), null, false)
	layer.shift.started = true
	var reasons: Array[String] = []
	layer.job_failed.connect(func(r: String) -> void: reasons.append(r))
	await _leave_bus(layer)
	assert_eq(layer.fails, 1, "one failure")
	assert_eq(reasons.size(), 1, "job_failed once")
	assert_true(layer.card.visible, "the card is up")
	var first := _buttons(layer)
	assert_eq(first.size(), 2, "QUIT and RETRY, no SKIP yet")
	await wait_physics_frames(60)
	assert_eq(layer.fails, 1, "still one failure after 60 more frames")
	assert_eq(reasons.size(), 1, "job_failed still once")
	var later := _buttons(layer)
	assert_true(later.size() == 2 and later[0] == first[0] and later[1] == first[1], "the card's buttons are not rebuilt")
	for k in 2:
		layer.retry()
		assert_false(layer.shift.failed, "retry %d: running again" % (k + 1))
		assert_false(layer.card.visible, "retry %d: card closed" % (k + 1))
		await _leave_bus(layer)
	assert_eq(layer.fails, 3, "three real failures")
	assert_eq(reasons.size(), 3, "job_failed three times")
	assert_eq(_buttons(layer).size(), 3, "SKIP after the third")
	layer.skip()
	assert_false(layer.running(), "SKIP ends the job")
	return true


func test_retry_after_failing_by_skips_at_the_last_stop_has_a_stop() -> bool:
	var layer := _layer()
	await wait_frames(1)
	var s := _shift()
	layer.start_shift(s, null, false)
	# Stop 0 served, then every stop driven past: the last skip fails the job.
	var at := s.stops[0].position() + Vector2(1.0, 0.0)
	s.step(DT, at, NORTH, 0.0)
	s.set_doors(true, 0.0)
	for i in 300:
		s.step(DT, at, NORTH, 0.0)
	s.set_doors(false, 0.0)
	s.skips = BusRouteShift.MAX_SKIPS - 1
	var events: Array[Dictionary] = []
	var z := 0.0
	while z > -700.0 and not s.failed:
		z -= 10.0 * DT
		events.append_array(s.step(DT, Vector2(-1.0, z), NORTH, 10.0))
	assert_true(s.failed and s.next == s.stops.size(), "failed by skips at the last stop")
	layer.call(&"_handle_bus", events, null)
	assert_true(layer.card.visible, "the fail card")
	layer.retry()
	assert_eq(layer.shift.next, 2, "the last stop is next again")
	assert_true(layer.shift.stop() != null, "a stop to serve")
	await wait_physics_frames(6)
	assert_false(layer.shift.failed, "running")
	assert_true(layer.panel.visible, "the job panel shows")
	var shown := 0
	for c in layer.lines_box.get_children():
		if (c as Label).visible and (c as Label).text != "":
			shown += 1
	assert_true(shown >= 2, "the HUD has lines (%d)" % shown)
	layer.quit()
	return true


func test_doors_clear_of_the_driving_controls() -> bool:
	var g := DrivingControls.GUTTER
	for size in SIZES:
		for scheme: StringName in ControlSettings.SCHEMES:
			for left: bool in [false, true]:
				for bsize: int in [ControlSettings.SIZE_SMALL, ControlSettings.SIZE_MEDIUM, ControlSettings.SIZE_LARGE]:
					var st := ControlSettings.new()
					st.scheme = scheme
					st.left_handed = left
					st.button_size = bsize
					var what := "%s %s %s size %d" % [size, scheme, "left" if left else "right", bsize]
					var r := TransitJobsLayer.doors_rect(size, st)
					check(Rect2(Vector2.ZERO, size).encloses(r), "%s: DOORS on screen %s" % [what, r])
					check(r.size.y >= 48.0, "%s: DOORS 48 tall" % what)
					var area := size - Vector2.ONE * g * 2.0
					var drive := ControlsLayout.driving(area, st)
					var others := ControlsLayout.buttons_of(drive)
					others[&"readout"] = drive[&"readout"]
					others[&"camera"] = ControlsLayout.camera(area, st)
					for key: Variant in others:
						var b := Rect2((others[key] as Rect2).position + Vector2.ONE * g, (others[key] as Rect2).size)
						check(not b.intersects(r), "%s: DOORS %s overlaps %s %s" % [what, r, key, b])
	return true
