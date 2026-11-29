extends TestCase
## The whole game on a gamepad (the owner's controller request, 28 Nov 2026, G-721…G-727), piece by
## piece without loading the city: the menus' A and B, the full map's stick, zoom and pick, the train
## cab, LOOK BACK, the rumble, a press a menu took, the pad unplugged, and the guide. Synthetic
## `InputEventJoypadButton` / `InputEventJoypadMotion` events go through `Input` as a real pad's do.
## `test_gamepad_game.gd` drives the same in the real game; `test_gamepad.gd` covers walking and driving.

const PAD := 0
const MAP_SAVE := "user://test-gamepad-map.json"


func _button(button: JoyButton, pressed: bool) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.device = PAD
	e.button_index = button
	e.pressed = pressed
	Input.parse_input_event(e)
	Input.flush_buffered_events()
	return e


func _axis(axis: JoyAxis, value: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.device = PAD
	e.axis = axis
	e.axis_value = value
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func _viewport(size: Vector2i) -> SubViewport:
	var vp := SubViewport.new()
	vp.size = size
	vp.gui_embed_subwindows = false
	root.add_child(vp)
	return vp


static func _has_button(action: StringName, button: JoyButton) -> bool:
	for e in InputMap.action_get_events(action):
		if e is InputEventJoypadButton and (e as InputEventJoypadButton).button_index == button:
			return true
	return false


func test_menus_take_a_and_b_and_every_new_action_has_its_pad_button() -> bool:
	ControlActions.register()
	assert_true(_has_button(&"ui_accept", JOY_BUTTON_A), "A accepts in menus")
	assert_true(_has_button(&"ui_cancel", JOY_BUTTON_B), "B goes back in menus")
	assert_true(_has_button(&"ui_up", JOY_BUTTON_DPAD_UP) and _has_button(&"ui_down", JOY_BUTTON_DPAD_DOWN), "the D-pad moves the focus (engine default)")
	for pair: Array in [[&"look_back", JOY_BUTTON_LEFT_SHOULDER], [&"look_back", JOY_BUTTON_RIGHT_STICK], [&"drive_doors", JOY_BUTTON_RIGHT_SHOULDER], [&"pad_map", JOY_BUTTON_DPAD_UP], [&"pad_jobs", JOY_BUTTON_DPAD_DOWN], [&"pad_phone", JOY_BUTTON_DPAD_RIGHT], [&"cab_horn", JOY_BUTTON_Y], [&"cab_handle", JOY_BUTTON_A], [&"cab_emergency", JOY_BUTTON_X], [&"cab_leave", JOY_BUTTON_B], [&"map_pick", JOY_BUTTON_X], [&"map_zoom_in", JOY_BUTTON_RIGHT_SHOULDER], [&"camera_view", JOY_BUTTON_BACK], [&"pad_pause", JOY_BUTTON_START]]:
		assert_true(_has_button(pair[0] as StringName, pair[1] as JoyButton), "%s on pad button %d" % pair)
	# The keyboard keeps a key for each new driving and cab action.
	for action: StringName in [&"look_back", &"drive_doors", &"cab_notch_up", &"cab_notch_down", &"cab_horn", &"cab_handle", &"cab_emergency", &"cab_leave"]:
		assert_true(InputMap.action_get_events(action).any(func(e: InputEvent) -> bool: return e is InputEventKey), "%s has a key" % action)
	# Back on the pad: in play B is HIT or GET OUT (Start pauses); in the pause menu it closes the menu;
	# it never quits (the failed screen ignores it; at the title's top `Main.pad_back` keeps the game).
	var b := InputEventJoypadButton.new()
	b.button_index = JOY_BUTTON_B
	b.pressed = true
	assert_eq(Main.cancel_kind(&"play", b, true), &"ignore", "B in play is not Back")
	assert_eq(Main.cancel_kind(&"paused", b, true), &"resume", "B in the pause menu resumes")
	assert_eq(Main.cancel_kind(&"failed", b, true), &"ignore", "B never quits")
	assert_eq(Main.cancel_kind(&"title", b, true), &"back", "B on the title goes up a page")
	return true


func test_the_full_map_pans_with_the_stick_zooms_with_the_shoulders_and_recentres_with_y() -> bool:
	var vp := _viewport(Vector2i(915, 412))
	var map := FullMap.new()
	map.settings = MapSettings.new(MAP_SAVE)
	vp.add_child(map)
	map.open(Vector2.ZERO, 0.0, MapRoads.new(), MapRoads.new(), [] as Array[Dictionary])
	await wait_frames(3)
	var z0 := map.zoom
	assert_true(GamepadWiring.map_button(_button(JOY_BUTTON_LEFT_SHOULDER, true), map), "LB is used on the map")
	_button(JOY_BUTTON_LEFT_SHOULDER, false)
	assert_eq(map.zoom, mini(z0 + 1, FullMap.ZOOMS.size() - 1), "LB zooms out")
	GamepadWiring.map_button(_button(JOY_BUTTON_RIGHT_SHOULDER, true), map)
	_button(JOY_BUTTON_RIGHT_SHOULDER, false)
	assert_eq(map.zoom, z0, "RB zooms back in")
	var c0 := map.centre()
	for i in 30:
		map.pad_pan(Vector2(1.0, 0.0), 1.0 / 60.0, GamepadWiring.MAP_PAN)
	var moved := map.centre() - c0
	assert_true(moved.x > map.view_metres() * 0.2, "the stick to the right moves the view east (%.0f m)" % moved.x)
	assert_true(absf(moved.y) < 1.0, "and only east (%.1f m)" % moved.y)
	for i in 30:
		map.pad_pan(Vector2(0.0, -1.0), 1.0 / 60.0, GamepadWiring.MAP_PAN)
	assert_true(map.centre().y < c0.y - map.view_metres() * 0.2, "the stick up moves the view north (-z)")
	GamepadWiring.map_button(_button(JOY_BUTTON_Y, true), map)
	_button(JOY_BUTTON_Y, false)
	assert_true(map.centre().distance_to(Vector2.ZERO) < 0.01, "Y recentres on the player")
	assert_false(GamepadWiring.map_button(_button(JOY_BUTTON_START, true), map), "Start is not the map's")
	_button(JOY_BUTTON_START, false)
	vp.queue_free()
	await wait_frames(1)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(MAP_SAVE))
	return true


func test_the_train_cab_lever_horn_handle_emg_and_leave_on_the_pad() -> bool:
	var vp := _viewport(Vector2i(915, 412))
	var hud := RailHud.new()
	vp.add_child(hud)
	hud.set_mode(RailHud.CAB)
	hud.set_offers(false, true, false)
	await wait_frames(2)
	var notches: Array[int] = []
	var horns: Array[bool] = []
	var log: Array[String] = []
	hud.notch_changed.connect(func(i: int) -> void: notches.append(i))
	hud.horn_changed.connect(func(on: bool) -> void: horns.append(on))
	hud.emergency_pressed.connect(func() -> void: log.append("emg"))
	hud.leave_cab_pressed.connect(func() -> void: log.append("leave"))
	var n0 := hud.lever.notch
	_button(JOY_BUTTON_DPAD_UP, true)
	GamepadWiring.cab_step(hud)
	_button(JOY_BUTTON_DPAD_UP, false)
	assert_eq(hud.lever.notch, n0 + 1, "D-pad up: one notch of power")
	await wait_frames(1)
	_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	GamepadWiring.cab_step(hud)
	await wait_frames(1)
	GamepadWiring.cab_step(hud)
	assert_eq(hud.lever.notch, n0 + 2, "RT pulled: one more notch, once (not every frame)")
	_axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	await wait_frames(1)
	_axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
	GamepadWiring.cab_step(hud)
	_axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
	assert_eq(hud.lever.notch, n0 + 1, "LT: a notch back")
	assert_eq(notches, [n0 + 1, n0 + 2, n0 + 1] as Array[int], "the railway hears each notch")
	await wait_frames(1)
	_button(JOY_BUTTON_Y, true)
	GamepadWiring.cab_step(hud)
	await wait_frames(1)
	_button(JOY_BUTTON_Y, false)
	GamepadWiring.cab_step(hud)
	assert_eq(horns, [true, false] as Array[bool], "Y holds the horn while held")
	await wait_frames(1)
	_button(JOY_BUTTON_A, true)
	GamepadWiring.cab_step(hud)
	assert_true(hud.handle_held(), "A held holds the vigilance handle")
	await wait_frames(1)
	_button(JOY_BUTTON_A, false)
	GamepadWiring.cab_step(hud)
	assert_false(hud.handle_held(), "let go")
	assert_true(GamepadWiring.cab_button(_button(JOY_BUTTON_X, true), hud), "X used")
	_button(JOY_BUTTON_X, false)
	assert_true(GamepadWiring.cab_button(_button(JOY_BUTTON_B, true), hud), "B used")
	_button(JOY_BUTTON_B, false)
	assert_eq(log, ["emg", "leave"] as Array[String], "X is EMG, B leaves the cab")
	vp.queue_free()
	await wait_frames(1)
	return true


func test_look_back_held_looks_behind_in_every_view_and_letting_go_looks_ahead() -> bool:
	var target := Node3D.new()
	root.add_child(target)
	var cam := FollowCamera.new()
	root.add_child(cam)
	cam.target = target
	cam.yaw = 0.0
	for view: StringName in [&"chase", &"bonnet"]:
		cam.set_view(view)
		cam.look_back = true
		cam.chase(Vector3(0, 0, -8), 0.0, 8.0, 20.0, 1.0 / 60.0)
		cam.update(1.0 / 60.0)
		assert_true(cam.rear, "%s: held, the view is behind" % view)
		assert_near(absf(wrapf(cam.yaw - PI, -PI, PI)), 0.0, 0.01, "%s: at once, not a slow swing" % view)
		cam.look_back = false
		cam.chase(Vector3(0, 0, -8), 0.0, 8.0, 20.0, 1.0 / 60.0)
		cam.update(1.0 / 60.0)
		assert_false(cam.rear, "%s: let go, ahead again" % view)
		assert_near(absf(wrapf(cam.yaw, -PI, PI)), 0.0, 0.01, "%s: at once" % view)
	# Reversing still turns the view round on its own afterwards.
	for i in 5:
		cam.chase(Vector3(0, 0, 2), 0.0, -2.0, 20.0, 1.0 / 60.0)
	assert_true(cam.rear, "the reversing view is untouched")
	cam.queue_free()
	target.queue_free()
	await wait_frames(1)
	return true


func test_rumble_goes_to_the_pad_used_last_and_only_with_vibration_on() -> bool:
	var tracker := DeviceTracker.shared()
	var before := tracker.current
	var e := InputEventJoypadButton.new()
	e.device = 2
	e.button_index = JOY_BUTTON_A
	e.pressed = true
	tracker.observe(e)
	assert_eq(tracker.pad_id, 2, "the pad used last")
	var s := ControlSettings.new()
	s.path = "user://test-gamepad-rumble.json"
	s.haptics = true
	HapticsPlan.last_pad_rumble = {}
	HapticsPlan.play(HapticsPlan.crash(&"bump", 0.0), s, DeviceTracker.Device.PAD)
	assert_eq(int(HapticsPlan.last_pad_rumble.get("device", -1)), 2, "rumbles that pad")
	assert_true(float(HapticsPlan.last_pad_rumble.get("seconds", 0.0)) > 0.0, "for a moment")
	HapticsPlan.last_pad_rumble = {}
	s.haptics = false
	HapticsPlan.play(HapticsPlan.crash(&"thrown", 30.0), s, DeviceTracker.Device.PAD)
	assert_true(HapticsPlan.last_pad_rumble.is_empty(), "vibration off: no rumble")
	tracker.pad_id = 0
	tracker.use(before)
	return true


func test_a_press_a_menu_took_does_not_also_act_in_the_game() -> bool:
	ControlActions.register()
	var e := _button(JOY_BUTTON_A, true)
	assert_true(Input.is_action_pressed(&"player_action") and Input.is_action_pressed(&"ui_accept"), "A is ACTION and accept")
	GamepadWiring.release_play_actions(e)
	assert_false(Input.is_action_pressed(&"player_action"), "the game does not see it")
	assert_true(Input.is_action_pressed(&"ui_accept"), "the menu still does")
	_button(JOY_BUTTON_A, false)
	return true


func test_unplugging_the_last_pad_hands_the_hints_to_the_keyboard_and_plugging_needs_nothing() -> bool:
	var tracker := DeviceTracker.shared()
	var before := tracker.current
	var g := GamepadWiring.make(null)
	root.add_child(g)
	tracker.use(DeviceTracker.Device.PAD)
	var seen: Array[int] = []
	var on_change := func(d: DeviceTracker.Device) -> void: seen.append(d)
	tracker.changed.connect(on_change)
	g._on_joy(0, true)
	assert_eq(tracker.current, DeviceTracker.Device.PAD, "a pad plugged in: nothing changes until it is used")
	if Input.get_connected_joypads().is_empty():
		g._on_joy(0, false)
		assert_eq(tracker.current, DeviceTracker.Device.KEYBOARD, "the last pad unplugged: the keys' hints")
		assert_eq(seen, [DeviceTracker.Device.KEYBOARD] as Array[int], "the controls hear it")
	tracker.changed.disconnect(on_change)
	_button(JOY_BUTTON_X, true)
	_button(JOY_BUTTON_X, false)
	assert_eq(tracker.current, DeviceTracker.Device.PAD, "the next pad press brings the pad's hints back")
	tracker.use(before)
	g.queue_free()
	await wait_frames(1)
	return true


func test_the_guide_lists_the_whole_pad() -> bool:
	var foot := ControlsGuide.rows(ControlsGuide.ON_FOOT, DeviceTracker.Device.PAD)
	var drive := ControlsGuide.rows(ControlsGuide.DRIVING, DeviceTracker.Device.PAD)
	var f: Array[String] = []
	for r in foot:
		f.append(r[0])
	var d: Array[String] = []
	for r in drive:
		d.append(r[0])
	for b: String in ["A", "X", "B", "RB", "Y", "L3", "Start"]:
		assert_true(f.has(b), "on foot: %s" % b)
	assert_true(f.any(func(s: String) -> bool: return s.begins_with("D-pad")), "on foot: the D-pad's map, jobs and phone")
	for b: String in ["RT", "LT", "Y", "B", "X", "View", "LB", "RB", "Start"]:
		assert_true(d.has(b), "driving: %s" % b)
	assert_eq(DeviceTracker.glyph(&"look_back", DeviceTracker.Device.PAD), "LB", "the look back glyph")
	return true
