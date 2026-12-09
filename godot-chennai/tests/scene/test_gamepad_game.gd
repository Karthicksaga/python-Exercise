extends TestCase
## The owner's controller in the real game (`main.tscn`, 28 Nov 2026, G-721…G-727): synthetic pad
## events through `Input`, as a pad's arrive. The title's A, Start pausing and resuming, B never
## pausing in play and closing the pause menu, the D-pad opening the map (stick pans, X picks, B
## closes), the phone (its tab focused, B closes) and the job board, and B never quitting at the
## title. Waits are in frames of game time.

const MAIN := preload("res://src/app/main.tscn")
const LOAD_FRAMES := 60 * 180
const PAD := 0


func before_each() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveStore.DEFAULT_PATH))


func _press(button: JoyButton) -> void:
	for down: bool in [true, false]:
		var e := InputEventJoypadButton.new()
		e.device = PAD
		e.button_index = button
		e.pressed = down
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		await wait_frames(2)


func _axis(axis: JoyAxis, value: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.device = PAD
	e.axis = axis
	e.axis_value = value
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func _focus() -> Control:
	return tree.root.gui_get_focus_owner()


func test_the_game_end_to_end_on_the_pad() -> bool:
	var main: Main = MAIN.instantiate()
	root.add_child(main)
	var loaded := await wait_until(func() -> bool: return main.state in [&"title", &"failed"], LOAD_FRAMES)
	if not assert_true(loaded and main.state == &"title", "the game loaded (state %s)" % main.state):
		main.queue_free()
		return true
	var tracker := DeviceTracker.shared()
	var before := tracker.current
	await _press(JOY_BUTTON_DPAD_DOWN)
	await _press(JOY_BUTTON_DPAD_UP)
	assert_eq(tracker.current, DeviceTracker.Device.PAD, "the pad is the device used last")
	var f := _focus()
	assert_true(f != null and main.title.is_ancestor_of(f), "a title row has the focus (%s)" % (f.name if f != null else "none"))
	# A on the focused first row opens character pick (G-1080) or starts the game directly; A on START starts play.
	main.title.show_menu()
	await wait_frames(2)
	await _press(JOY_BUTTON_A)
	if main.character != null:
		var opened := await wait_until(func() -> bool: return main.character.screen != null and main.character.screen.is_open(), 60 * 10)
		if assert_true(opened, "A on NEW GAME opens the character screen"):
			main.character.screen.confirm_button().grab_focus()
			await wait_frames(2)
			await _press(JOY_BUTTON_A)
	var playing := await wait_until(func() -> bool: return main.state == &"play", 60 * 30)
	if not playing:
		check(false, "A starts the game (state %s)" % main.state)
		main.play()
		await wait_until(func() -> bool: return main.state == &"play", 60 * 30)
	await wait_physics_frames(30)
	# B in play is HIT / GET OUT, never a pause; Start pauses and resumes; B closes the pause menu.
	await _press(JOY_BUTTON_B)
	assert_eq(main.state, &"play", "B in play does not pause")
	await _press(JOY_BUTTON_START)
	assert_eq(main.state, &"paused", "Start pauses")
	await wait_frames(2)
	f = _focus()
	assert_true(f != null and main.pause_menu.is_ancestor_of(f), "the pause menu has a focused plate (%s)" % (f.name if f != null else "none"))
	await _press(JOY_BUTTON_DPAD_DOWN)
	assert_true(_focus() != f, "the D-pad moves the focus")
	await _press(JOY_BUTTON_B)
	assert_eq(main.state, &"play", "B closes the pause menu (back to play, not the title)")
	assert_false(tree.paused, "the world runs again")
	await _press(JOY_BUTTON_START)
	await _press(JOY_BUTTON_START)
	assert_eq(main.state, &"play", "Start again resumes")
	# The map: D-pad up opens it; the stick pans; X picks; B closes.
	var layer := main.find_child("MissionsLayer", false, false) as MissionsLayer
	await _press(JOY_BUTTON_DPAD_UP)
	var map := layer.full_map
	if assert_true(map != null and map.is_open(), "D-pad up opens the city map"):
		await wait_frames(3)
		var c0 := map.centre()
		_axis(JOY_AXIS_LEFT_X, 1.0)
		await wait_frames(30)
		_axis(JOY_AXIS_LEFT_X, 0.0)
		await wait_frames(1)
		assert_true(map.centre().distance_to(c0) > 20.0, "the left stick pans the map (%.0f m)" % map.centre().distance_to(c0))
		var cross := map.find_child("PadCrosshair", false, false) as Control
		assert_true(cross != null and cross.visible, "a crosshair shows while the pad is in use")
		var z0 := map.zoom
		await _press(JOY_BUTTON_LEFT_SHOULDER)
		assert_true(map.zoom != z0 or z0 == FullMap.ZOOMS.size() - 1, "LB zooms out")
		await _press(JOY_BUTTON_RIGHT_SHOULDER)
		assert_eq(map.zoom, z0, "RB zooms in")
		if await wait_until(func() -> bool: return map.geo_index != null and map.geo_index.loaded, 60 * 60):
			await _press(JOY_BUTTON_X)
			assert_true(map.set_route_button.is_visible_in_tree(), "X picks the place under the crosshair (its card shows)")
			assert_true(_focus() == map.set_route_button, "and SET ROUTE has the focus, for A")
		else:
			check(false, "the map's place index loaded")
		await _press(JOY_BUTTON_B)
		assert_false(map.is_open(), "B closes the map")
		assert_eq(main.state, &"play", "back in play")
		assert_false(tree.paused, "the world runs again")
	# The phone: D-pad right; a tab has the focus; B closes it.
	await _press(JOY_BUTTON_DPAD_RIGHT)
	if assert_true(layer.phone != null and layer.phone.is_open(), "D-pad right opens the phone"):
		await wait_frames(3)
		f = _focus()
		assert_true(f != null and layer.phone.is_ancestor_of(f), "a phone tab has the focus (%s)" % (f.name if f != null else "none"))
		await _press(JOY_BUTTON_B)
		assert_false(layer.phone.is_open(), "B closes the phone")
		assert_eq(main.state, &"play", "still playing")
	# The job board: D-pad down presses JOBS when it shows; B closes the board.
	if layer.hud.jobs_button.is_visible_in_tree():
		await _press(JOY_BUTTON_DPAD_DOWN)
		assert_true(layer.hud.dialog_open(), "D-pad down opens the job board")
		await wait_frames(3)
		await _press(JOY_BUTTON_B)
		assert_false(layer.hud.dialog_open(), "B closes it")
	await wait_frames(2)
	assert_true(_focus() == null, "in play nothing keeps the focus (A stays ACTION)")
	# The title: B at its top never quits the game.
	main.show_title()
	await wait_frames(5)
	await _press(JOY_BUTTON_B)
	assert_eq(main.state, &"title", "B at the title's top does nothing (no quit)")
	tracker.use(before)
	main.queue_free()
	tree.paused = false
	Sound.suspend()
	await wait_frames(2)
	return true
