extends TestCase
## The Controller screen (G-1234) at the phone sizes (915x412, 1830x824 and the worst case
## 640x320), on every page, mode and binding page, in English and Tamil: nothing scrolls (no
## ScrollContainer at all, the owner's word of 7 Dec 2026), every visible control inside the screen,
## every button at least 48 tall, no two buttons overlapping, no binding name cut short; every row is
## on some binding page; PREV/NEXT and LB/RB turn them; focus starts on the BUTTONS tab;
## press-to-rebind takes the next pad button or key, swaps, and Start or Esc cancels; presets, curve
## and sliders change the profile and the InputMap at once; Back closes.

const SIZES: Array[Vector2i] = [Vector2i(915, 412), Vector2i(1830, 824), Vector2i(640, 320)]
const SAVE := "user://test-controller-tuning.json"

var _mode: Tr.Mode = Tr.Mode.ENGLISH


func before_each() -> void:
	_mode = Tr.mode


func _done() -> bool:
	Tr.set_mode(_mode)
	InputRemap.shared().apply()
	return true


func _viewport(size: Vector2i) -> SubViewport:
	var vp := SubViewport.new()
	vp.size = size
	vp.gui_disable_input = false
	root.add_child(vp)
	return vp


func _profile() -> InputRemap:
	var r := InputRemap.new()
	r.path = SAVE
	return r


func _screen(vp: SubViewport, profile: InputRemap) -> ControllerTuningScreen:
	return ControllerTuningScreen.open_over(vp, profile)


func _check_fit(vp: SubViewport, what: String) -> void:
	var screen := Rect2(Vector2.ZERO, Vector2(vp.size))
	assert_eq(vp.find_children("*", "ScrollContainer", true, false).size(), 0, "%s at %s: nothing scrolls" % [what, vp.size])
	var buttons: Array[Control] = []
	for node in vp.find_children("*", "Control", true, false):
		var c := node as Control
		if not c.is_visible_in_tree() or c.size == Vector2.ZERO:
			continue
		var rect := c.get_global_rect()
		check(screen.grow(0.5).encloses(rect), "%s at %s: %s off-screen %s" % [what, vp.size, c.name, rect])
		if c is HSlider:
			check(rect.size.y >= UiTheme.MIN_TARGET - 8.5, "%s at %s: %s is %d tall" % [what, vp.size, c.name, rect.size.y])
		if c is Button:
			check(rect.size.y >= UiTheme.MIN_TARGET - 0.5, "%s at %s: button %s is %d tall" % [what, vp.size, c.name, rect.size.y])
			buttons.append(c)
		if c is Label and c.name == "Name":
			var l := c as Label
			check(l.get_line_count() <= l.max_lines_visible, "%s at %s: '%s' is cut short (%d lines)" % [what, vp.size, l.text, l.get_line_count()])
	for i in buttons.size():
		for j in range(i + 1, buttons.size()):
			check(not buttons[i].get_global_rect().intersects(buttons[j].get_global_rect()), "%s at %s: %s overlaps %s" % [what, vp.size, buttons[i].name, buttons[j].name])


func test_every_page_fits_every_size_and_language_without_scrolling() -> bool:
	for lang: Tr.Mode in [Tr.Mode.ENGLISH, Tr.Mode.TAMIL]:
		Tr.set_mode(lang)
		for size in SIZES:
			var vp := _viewport(size)
			var s := _screen(vp, _profile())
			await wait_frames(3)
			for m: StringName in InputRemap.MODES:
				s.mode_buttons[m].pressed.emit()
				await wait_frames(2)
				var seen: Array[StringName] = []
				for bp in s.binding_pages():
					await wait_frames(2)
					_check_fit(vp, "buttons %s page %d %s" % [m, bp + 1, lang])
					seen.append_array(s.row_buttons.keys())
					check(s.row_buttons.size() <= 2 * ControllerTuningScreen.MAX_ROWS, "at most 6 rows a column")
					if s.binding_pages() > 1:
						s.next_button.pressed.emit()
				assert_eq(seen.size(), InputRemap.rows_of(m).size(), "%s at %s: every row on a page (%d pages)" % [m, size, s.binding_pages()])
			# Listening: the capture bar takes the mode bar's place.
			(s.row_buttons.values()[0] as Button).pressed.emit()
			await wait_frames(2)
			assert_true(s.capture_bar.visible, "the capture bar shows")
			_check_fit(vp, "capture %s" % lang)
			s.cancel_button.pressed.emit()
			for p: StringName in [&"sticks", &"setup"]:
				s.page_buttons[p].pressed.emit()
				await wait_frames(2)
				_check_fit(vp, "%s %s" % [p, lang])
			s.close()
			vp.queue_free()
			await wait_frames(1)
	return _done()


func test_binding_pages_turn_with_the_arrows_and_shoulders() -> bool:
	var vp := _viewport(Vector2i(640, 320))
	var s := _screen(vp, _profile())
	await wait_frames(3)
	assert_eq(s.binding_pages(), 3, "on foot at 640x320: 16 rows, 6 a page")
	assert_true(s.row_buttons.has(&"foot_move"), "page 1 starts with Move")
	s.row_buttons[&"foot_move"].grab_focus()
	var rb := InputEventJoypadButton.new()
	rb.button_index = JOY_BUTTON_RIGHT_SHOULDER
	rb.pressed = true
	vp.push_input(rb)
	await wait_frames(2)
	assert_eq(s.binding_page, 1, "RB: the next page")
	assert_false(s.row_buttons.has(&"foot_move"), "Move is on page 1 only")
	assert_true(s.row_buttons.values().has(vp.gui_get_focus_owner()), "the focus follows onto the new page")
	var lb := InputEventJoypadButton.new()
	lb.button_index = JOY_BUTTON_LEFT_SHOULDER
	lb.pressed = true
	vp.push_input(lb)
	vp.push_input(lb)
	await wait_frames(2)
	assert_eq(s.binding_page, 2, "LB twice from page 2 wraps to the last")
	s.prev_button.pressed.emit()
	assert_eq(s.binding_page, 1, "PREV")
	# Rebinding a row on another page turns to it.
	s.page_buttons[&"buttons"].grab_focus()
	s.show_row(&"foot_phone")
	assert_true(s.row_buttons.has(&"foot_phone"), "PHONE's page")
	vp.size = Vector2i(915, 412)
	await wait_frames(3)
	assert_eq(s.binding_pages(), 2, "8 a page at 915x412")
	s.close()
	vp.queue_free()
	return _done()


func test_open_focuses_a_mode_and_back_closes() -> bool:
	var vp := _viewport(Vector2i(915, 412))
	var s := _screen(vp, _profile())
	var closed: Array[int] = []
	s.closed.connect(func() -> void: closed.append(1))
	await wait_frames(3)
	# Focus starts on the BUTTONS tab (it was the On foot chip before the pages, G-1234).
	assert_eq(vp.gui_get_focus_owner(), s.page_buttons[&"buttons"], "focus on the BUTTONS tab")
	assert_true(s.is_open(), "open")
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.physical_keycode = KEY_ESCAPE
	esc.pressed = true
	vp.push_input(esc)
	await wait_frames(2)
	assert_eq(closed.size(), 1, "Esc goes back")
	assert_false(is_instance_valid(s) and s.is_inside_tree(), "freed after closing")
	vp.queue_free()
	return _done()


func _pad(button: JoyButton) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.button_index = button
	e.pressed = true
	return e


func test_press_to_rebind_swaps_and_cancels() -> bool:
	var vp := _viewport(Vector2i(915, 412))
	var profile := _profile()
	var s := _screen(vp, profile)
	await wait_frames(3)
	s.row_buttons[&"foot_jump"].pressed.emit()
	assert_eq(s.capturing, &"foot_jump", "JUMP listens")
	assert_true(s.capture_event(_pad(JOY_BUTTON_Y)), "the Y press is taken")
	assert_eq(profile.pad_of(&"foot_jump"), "pad:y", "JUMP is Y")
	assert_eq(profile.pad_of(&"foot_weapon"), "pad:x", "WEAPON took X")
	assert_eq(s.capturing, &"", "listening ended")
	assert_contains(s.status.text, Tr.t("remap.weapon"), "the status names the swap")
	assert_true(_has_button(&"player_jump", JOY_BUTTON_Y), "already in the InputMap")
	# Start cancels and changes nothing.
	s.row_buttons[&"foot_hit"].pressed.emit()
	assert_true(s.capture_event(_pad(JOY_BUTTON_START)), "Start taken")
	assert_eq(s.capturing, &"", "cancelled")
	assert_eq(profile.pad_of(&"foot_hit"), "pad:b", "HIT unchanged")
	# A key.
	s.row_buttons[&"foot_hit"].pressed.emit()
	var k := InputEventKey.new()
	k.physical_keycode = KEY_G
	k.pressed = true
	s.capture_event(k)
	assert_eq(profile.key_of(&"foot_hit"), InputIds.key_id(KEY_G), "HIT on G")
	# Esc cancels a key capture.
	s.row_buttons[&"foot_fire"].pressed.emit()
	var esc := InputEventKey.new()
	esc.physical_keycode = KEY_ESCAPE
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	assert_true(s.capture_event(esc), "Esc taken")
	assert_eq(profile.key_of(&"foot_fire"), InputIds.key_id(KEY_R), "FIRE unchanged")
	assert_true(s.is_open(), "Esc while listening does not close the screen")
	# A stick row takes a stick push; a resting stick and buttons do not bind it.
	s.row_buttons[&"foot_move"].pressed.emit()
	var rest := InputEventJoypadMotion.new()
	rest.axis = JOY_AXIS_RIGHT_X
	rest.axis_value = 0.1
	s.capture_event(rest)
	assert_eq(s.capturing, &"foot_move", "still listening at rest")
	var push := InputEventJoypadMotion.new()
	push.axis = JOY_AXIS_RIGHT_X
	push.axis_value = 0.9
	s.capture_event(push)
	assert_eq(profile.pad_of(&"foot_move"), "pad:rs", "walking on the right stick")
	assert_eq(profile.pad_of(&"foot_look"), "pad:ls", "looking on the left")
	# Reserved: the status says why and the row keeps listening.
	s.row_buttons[&"foot_jump"].pressed.emit()
	var w := InputEventKey.new()
	w.physical_keycode = KEY_W
	w.pressed = true
	s.capture_event(w)
	assert_eq(s.capturing, &"foot_jump", "W refused: still listening")
	assert_contains(s.status.text, "W", "the status names the key")
	s.close()
	vp.queue_free()
	return _done()


func _has_button(action: StringName, button: JoyButton) -> bool:
	for e in InputMap.action_get_events(action):
		if e is InputEventJoypadButton and (e as InputEventJoypadButton).button_index == button:
			return true
	return false


func test_presets_curve_and_sliders_change_the_profile_live() -> bool:
	var vp := _viewport(Vector2i(915, 412))
	var profile := _profile()
	var s := _screen(vp, profile)
	await wait_frames(3)
	s.preset_buttons[InputRemap.PRESET_PRECISION].pressed.emit()
	await wait_frames(1)
	assert_eq(profile.preset, InputRemap.PRESET_PRECISION, "Precision chosen")
	assert_near(s.sliders[&"left_dead"].value, 8.0, 0.01, "the slider shows 8 %")
	assert_true(s.curve_buttons[2].button_pressed, "Precise lit")
	s.sliders[&"trigger"].value = 40.0
	assert_near(profile.stick.trigger_threshold, 0.4, 0.001, "trigger 40 %")
	assert_near(InputMap.action_get_deadzone(&"drive_gas"), 0.4, 0.001, "in the InputMap at once")
	assert_eq(profile.preset, InputRemap.PRESET_CUSTOM, "a slider makes it custom")
	assert_false(s.preset_buttons[InputRemap.PRESET_PRECISION].button_pressed, "no preset lit")
	s.curve_buttons[1].pressed.emit()
	assert_eq(profile.stick.curve, StickResponse.CurveKind.DYNAMIC, "Dynamic")
	s.sliders[&"left_dead"].value = 30.0
	var pts := s.curve_view.points()
	assert_near(pts[4].y, pts[0].y, 0.01, "the curve is flat inside a 30 % dead zone")
	s.tester.set_raw(Vector2(0.2, 0.0), false)
	assert_contains(s.test_label.text, "20", "the tester reports the push")
	s.tester.set_raw(Vector2(0.9, 0.0), false)
	assert_contains(s.test_label.text, "90", "and outside the dead zone")
	s.hint_buttons[&"playstation"].pressed.emit()
	assert_eq(profile.hints, &"playstation", "PlayStation hints")
	var badge := s.row_buttons[&"foot_action"].find_child("Pad", true, false) as GlyphBadge
	assert_eq(badge.family, InputIds.Family.PLAYSTATION, "the rows draw PlayStation shapes")
	s.close()
	await wait_frames(1)
	var again := _profile()
	again.load_saved()
	assert_near(again.stick.trigger_threshold, 0.4, 0.001, "saved on close")
	vp.queue_free()
	return _done()


func test_the_title_guide_reads_the_live_layout() -> bool:
	var shared := InputRemap.shared()
	var saved := shared.to_dict()
	shared.assign(&"drive_horn", "pad:lb")
	var drive: Array = []
	for g: Dictionary in ControlsGuide.groups(DeviceTracker.Device.PAD):
		if String(g["title"]) == Tr.t("guide.group.driving"):
			drive = g["rows"] as Array
	assert_true(drive.any(func(r: Array) -> bool: return r[0] == "LB" and r[1] == Tr.t("guide.horn_pad")), "the guide's horn is LB after rebinding")
	assert_true(drive.any(func(r: Array) -> bool: return r[0] == "Y" and r[1] == Tr.t("guide.look_back")), "and look back took Y")
	var titles: Array[String] = []
	for g: Dictionary in ControlsGuide.groups(DeviceTracker.Device.PAD):
		titles.append(String(g["title"]))
	assert_true(titles.has(Tr.t("guide.group.train")), "a train cab group for the pad")
	var touch_titles: Array[String] = []
	for g: Dictionary in ControlsGuide.groups(DeviceTracker.Device.TOUCH):
		touch_titles.append(String(g["title"]))
	assert_false(touch_titles.has(Tr.t("guide.group.train")), "not on touch")
	shared.from_dict(saved)
	return _done()
