extends TestCase
## The aeroplane's touch controls (G-2301) at the phone sizes, the worst case 640 x 320 included:
## everything inside the screen, buttons at least 48 x 48 (the read-out aside) and not overlapping, the
## stick on the left, the throttle under the right thumb, GET OUT only once it stands still on the
## ground, the left-handed mirror. The stick maps pull-back to nose up, the throttle stays where it
## was left, FLAPS and GEAR are taps.

const SIZES: Array[Vector2i] = [Vector2i(915, 412), Vector2i(1830, 824), Vector2i(640, 320), Vector2i(915, 686)]


func _controls(size: Vector2i, settings: ControlSettings = null) -> PlaneControls:
	var vp := SubViewport.new()
	vp.size = size
	root.add_child(vp)
	var c := PlaneControls.new()
	if settings != null:
		c.settings = settings
	vp.add_child(c)
	c.visible = true
	return c


func _rects(c: PlaneControls) -> Dictionary:
	var out := {}
	for n: Control in [c.throttle_up, c.throttle_down, c.flaps_button, c.gear_button, c.brake_button, c.exit_button, c.readout]:
		if n.is_visible_in_tree():
			out[n.name] = n.get_global_rect()
	return out


func test_plane_set_fits_every_size() -> bool:
	for size in SIZES:
		var c := _controls(size)
		c.set_can_exit(true)
		c.set_readout(Tr.t("plane.readout", [144, 118, 65]))
		await wait_frames(3)
		var screen := Rect2(Vector2.ZERO, Vector2(size))
		var rects := _rects(c)
		check(rects.size() == 7, "%s: every control shows (%s)" % [size, rects.keys()])
		var names: Array = rects.keys()
		for i in names.size():
			var a: Rect2 = rects[names[i]]
			check(screen.encloses(a), "%s: %s inside the screen %s" % [size, names[i], a])
			if names[i] != &"Readout":
				check(a.size.x >= UiTheme.MIN_TARGET and a.size.y >= UiTheme.MIN_TARGET, "%s: %s at least 48x48 (%s)" % [size, names[i], a.size])
			for j in range(i + 1, names.size()):
				var b: Rect2 = rects[names[j]]
				check(not a.intersects(b), "%s: %s and %s do not overlap" % [size, names[i], names[j]])
		var zone := c.stick.get_global_rect()
		check(zone.get_center().x < Vector2(size).x / 2.0, "%s: the stick zone is the left side" % size)
		for n: StringName in [&"ThrottleUp", &"ThrottleDown"]:
			var r: Rect2 = rects[n]
			check(r.get_center().x > Vector2(size).x / 2.0 and r.get_center().y > Vector2(size).y / 2.0, "%s: %s bottom-right" % [size, n])
			check(not zone.intersects(r), "%s: %s clear of the stick" % [size, n])
		c.get_parent().queue_free()
		await wait_frames(1)
	return true


func test_throttle_stays_where_it_was_left() -> bool:
	var c := _controls(Vector2i(915, 412))
	await wait_frames(2)
	c.throttle_up.set_held(true)
	for i in 120:
		c.update_throttle(1.0 / 60.0)
	c.throttle_up.set_held(false)
	var set_at := c.throttle
	check(set_at > 0.6 and set_at < 0.8, "two seconds up reads about 0.7 (%s)" % set_at)
	for i in 60:
		c.update_throttle(1.0 / 60.0)
	check(is_equal_approx(c.throttle, set_at), "released, it stays")
	c.throttle_down.set_held(true)
	for i in 600:
		c.update_throttle(1.0 / 60.0)
	check(c.throttle == 0.0, "held down it stops at idle")
	c.throttle_down.set_held(false)
	c.throttle_up.set_held(true)
	for i in 600:
		c.update_throttle(1.0 / 60.0)
	check(c.throttle == 1.0, "held up it stops at full")
	return true


func test_stick_flaps_gear_and_exit() -> bool:
	var c := _controls(Vector2i(915, 412))
	await wait_frames(2)
	var at := c.stick.get_global_rect().get_center() - c.stick.get_global_rect().position
	var down := InputEventScreenTouch.new()
	down.index = 0
	down.pressed = true
	down.position = at
	c.stick._gui_input(down)
	var drag := InputEventScreenDrag.new()
	drag.index = 0
	drag.position = at + Vector2(0.0, 200.0)
	c.stick._gui_input(drag)
	check(c.pitch_value() > 0.9, "the stick pulled down pulls the nose up (%s)" % c.pitch_value())
	var up := InputEventScreenTouch.new()
	up.index = 0
	up.pressed = false
	c.stick._gui_input(up)
	check(c.pitch_value() == 0.0 and c.roll_value() == 0.0, "let go, it centres")
	var n := [0, 0, 0]
	c.flaps_pressed.connect(func() -> void: n[0] += 1)
	c.gear_pressed.connect(func() -> void: n[1] += 1)
	c.exit_pressed.connect(func() -> void: n[2] += 1)
	check(not c.exit_button.is_visible_in_tree(), "flying: no GET OUT")
	c.set_can_exit(true)
	await wait_frames(1)
	for b: HoldButton in [c.flaps_button, c.gear_button, c.exit_button]:
		check(b.is_visible_in_tree(), "%s shows" % b.name)
		b.set_held(true)
		b.set_held(false)
	check(n == [1, 1, 1], "each tap fires once %s" % [n])
	check(c.brake_value() == 0.0, "no wheel brake held")
	c.brake_button.set_held(true)
	check(c.brake_value() == 1.0, "wheel brake held")
	c.set_flaps_label(2)
	c.set_gear_down(true)
	check(c.flaps_button.text.contains("2"), "the flap notch is shown (%s)" % c.flaps_button.text)
	return true


func test_left_handed_mirror() -> bool:
	var s := ControlSettings.new()
	s.left_handed = true
	var c := _controls(Vector2i(915, 412), s)
	await wait_frames(3)
	var half := 915.0 / 2.0
	check(c.throttle_up.get_global_rect().get_center().x < half, "left-handed: throttle on the left")
	check(c.stick.get_global_rect().get_center().x > half, "left-handed: the stick on the right")
	return true
