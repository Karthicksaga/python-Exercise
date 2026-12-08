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


func _wheel(button: MouseButton) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.pressed = true
	return e


func _key_event(code: Key) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = true
	return e


## G-610: the wheel zooms and M / J act through `Main`'s own handlers; a phone build ignores them.
func test_wheel_zoom_and_the_m_and_j_keys_reach_the_game() -> bool:
	ControlActions.register()
	var main := Main.new()
	main.state = &"play"
	main.rig = PlayerRig.new()
	main.rig.camera = FollowCamera.new()
	var cam := main.rig.camera
	main.desktop_keys = false
	main._input(_wheel(MOUSE_BUTTON_WHEEL_UP))
	assert_near(cam.zoom, 1.0, 0.001, "a phone build ignores the wheel")
	main.desktop_keys = true
	main._input(_wheel(MOUSE_BUTTON_WHEEL_UP))
	assert_true(cam.zoom < 1.0, "wheel up pulls the camera in (%.2f)" % cam.zoom)
	main._input(_wheel(MOUSE_BUTTON_WHEEL_DOWN))
	main._input(_wheel(MOUSE_BUTTON_WHEEL_DOWN))
	assert_true(cam.zoom > 1.0, "wheel down pushes it out (%.2f)" % cam.zoom)
	var held := cam.zoom
	main.state = &"paused"
	main._input(_wheel(MOUSE_BUTTON_WHEEL_UP))
	assert_near(cam.zoom, held, 0.001, "not in the pause menu")
	main.state = &"play"
	var layer := MissionsLayer.new()
	layer.name = "MissionsLayer"
	main.add_child(layer)
	# The HUD builds its buttons in the tree; Main stays out of it (in the tree it boots the game).
	var hud := MissionHud.new()
	root.add_child(hud)
	await wait_frames(2)
	layer.hud = hud
	var jobs: Array[int] = [0]
	layer.hud.jobs_button.pressed.connect(func() -> void: jobs[0] += 1)
	layer.hud.jobs_button.visible = true
	assert_true(main._desktop_key(_key_event(KEY_J)), "J is taken in play")
	assert_eq(jobs[0], 1, "J opens the jobs")
	layer.full_map = FullMap.new()
	layer.add_child(layer.full_map)
	layer.full_map.visible = true
	assert_true(main._desktop_key(_key_event(KEY_M)), "M is taken with the map open")
	assert_false(layer.full_map.is_open(), "M closes the city map")
	assert_false(main._desktop_key(_key_event(KEY_K)), "other keys pass")
	main.rig.camera.free()
	main.rig.free()
	main.free()
	hud.queue_free()
	await wait_frames(1)
	return true


## The Windows test build opens at 1280x720; phones ignore the override (G-606).
func test_the_desktop_window_override() -> bool:
	assert_eq(int(ProjectSettings.get_setting("display/window/size/window_width_override")), 1280, "width")
	assert_eq(int(ProjectSettings.get_setting("display/window/size/window_height_override")), 720, "height")
	return true


func test_focus_loss_clears_held_touch_stick_and_mouse_look() -> bool:
	var c := TouchControls.new()
	var vp := SubViewport.new()
	vp.size = Vector2i(915, 412)
	root.add_child(vp)
	vp.add_child(c)
	await wait_frames(2)
	c.mouse_look.enabled = true
	c._input(_right(true))
	assert_true(c.mouse_look.held, "mouse look held before focus loss")
	var touch := InputEventScreenTouch.new()
	touch.index = 0
	touch.position = Vector2(120, 300)
	touch.pressed = true
	c._press(0, touch.position)
	c._steer(touch.position + Vector2(0, -40))
	assert_true(c.move.length() > 0.1, "stick moved before focus loss")
	c.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	assert_eq(c.move, Vector2.ZERO, "focus loss clears held stick move")
	assert_false(c.mouse_look.held, "focus loss releases mouse look")
	vp.queue_free()
	await wait_frames(1)
	return true
