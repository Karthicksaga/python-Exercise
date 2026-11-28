extends TestCase
## Desktop input: mouse look (`MouseLook`, wired in `TouchControls`; holding the right mouse button
## turns the camera like a drag, phones with enabled = false ignore the mouse as before) and the
## key and pad hints on the fight buttons.


func _motion(rel: Vector2) -> InputEventMouseMotion:
	var m := InputEventMouseMotion.new()
	m.relative = rel
	return m


func _right(pressed: bool) -> InputEventMouseButton:
	var b := InputEventMouseButton.new()
	b.button_index = MOUSE_BUTTON_RIGHT
	b.pressed = pressed
	return b


func test_mouse_look_turns_only_while_the_right_button_is_held() -> bool:
	var m := MouseLook.new()
	m.enabled = true
	assert_eq(m.observe(_motion(Vector2(10, 4))), Vector2.ZERO, "a bare move does not look")
	var seen: Array[bool] = []
	m.held_changed.connect(func(on: bool) -> void: seen.append(on))
	m.observe(_right(true))
	assert_true(m.held, "right button down holds")
	assert_eq(m.observe(_motion(Vector2(10, -4))), Vector2(10, -4), "the move while held is the look")
	m.observe(_right(false))
	assert_false(m.held, "released")
	assert_eq(m.observe(_motion(Vector2(3, 3))), Vector2.ZERO, "no look after release")
	m.observe(_right(true))
	m.release()
	assert_false(m.held, "release() lets go")
	assert_eq(seen, [true, false, true, false] as Array[bool], "held_changed on each change")
	return true


func test_mouse_look_is_off_when_disabled_as_on_a_phone() -> bool:
	var m := MouseLook.new()
	m.enabled = false
	m.observe(_right(true))
	assert_false(m.held, "disabled ignores the right button")
	assert_eq(m.observe(_motion(Vector2(10, 4))), Vector2.ZERO, "and the motion")
	if not OS.has_feature("pc"):
		assert_false(MouseLook.new().enabled, "off by default on a non-desktop build")
	return true


func test_touch_controls_feed_the_mouse_look_into_the_camera_look() -> bool:
	var c := TouchControls.new()
	var vp := SubViewport.new()
	vp.size = Vector2i(915, 412)
	root.add_child(vp)
	vp.add_child(c)
	await wait_frames(2)
	c.mouse_look.enabled = true
	c._input(_motion(Vector2(20, 0)))
	assert_eq(c.consume_look(), Vector2.ZERO, "no look without the right button")
	c._input(_right(true))
	c._input(_motion(Vector2(20, -6)))
	c._input(_motion(Vector2(5, 0)))
	assert_eq(c.consume_look(), Vector2(25, -6), "right-button moves add up as look")
	c.release_all()
	assert_false(c.mouse_look.held, "release_all (pause, getting in) lets go of the mouse")
	c._input(_motion(Vector2(9, 9)))
	assert_eq(c.consume_look(), Vector2.ZERO, "nothing after release")
	c.mouse_look.enabled = false
	c._input(_right(true))
	c._input(_motion(Vector2(20, 0)))
	assert_eq(c.consume_look(), Vector2.ZERO, "disabled (phone): the mouse never looks")
	vp.queue_free()
	await wait_frames(1)
	return true


func test_fight_buttons_name_their_keys_and_pad_buttons() -> bool:
	assert_eq(DeviceTracker.glyph(&"hit", DeviceTracker.Device.KEYBOARD), "F", "HIT is F")
	assert_eq(DeviceTracker.glyph(&"fire", DeviceTracker.Device.KEYBOARD), "R", "FIRE is R")
	assert_eq(DeviceTracker.glyph(&"weapon", DeviceTracker.Device.KEYBOARD), "Q", "GUN is Q")
	assert_eq(DeviceTracker.glyph(&"hit", DeviceTracker.Device.PAD), "B", "HIT is B on a pad")
	assert_eq(DeviceTracker.glyph(&"hit", DeviceTracker.Device.TOUCH), "", "no glyph on touch")
	# The glyphs match the keys and buttons ControlActions binds.
	assert_true((ControlActions.KEYS[&"player_hit"] as Array).has(KEY_F), "player_hit is bound to F")
	assert_true((ControlActions.BUTTONS[&"player_hit"] as Array).has(JOY_BUTTON_B), "and to B")
	var c := TouchControls.new()
	var vp := SubViewport.new()
	vp.size = Vector2i(915, 412)
	root.add_child(vp)
	vp.add_child(c)
	await wait_frames(2)
	var tracker := DeviceTracker.shared()
	var before := tracker.current
	var key := InputEventKey.new()
	key.pressed = true
	key.physical_keycode = KEY_W
	tracker.observe(key)
	await wait_frames(1)
	assert_eq(c.fight_button(&"hit").glyph, "F", "after a key press the HIT button shows F")
	var touch := InputEventScreenTouch.new()
	touch.pressed = true
	tracker.observe(touch)
	await wait_frames(1)
	assert_eq(c.fight_button(&"hit").glyph, "", "after a touch no glyph (phones unchanged)")
	if before == DeviceTracker.Device.PAD:
		var pad := InputEventJoypadButton.new()
		pad.pressed = true
		tracker.observe(pad)
	elif before == DeviceTracker.Device.KEYBOARD:
		tracker.observe(key)
	vp.queue_free()
	await wait_frames(1)
	return true
