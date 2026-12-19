extends TestCase
## The leftovers of the owner's Marina controls prototype (G-605..G-608) and the desktop fixes
## from the Windows test build (G-606, G-609, G-610): the driving camera views and the CAMERA
## button, the wheel and arrow steering schemes and the other Controls-tab settings, the pause menu
## as plates with a tabbed settings page that never scrolls (since G-1209 a long tab is pages that
## each fit), the minimap's rounded
## plate and turn strip, the full map's chips, N and SET ROUTE, and the next-turn maths.

const UI_SIZES: Array[Vector2i] = [Vector2i(915, 412), Vector2i(915, 457), Vector2i(1098, 412)]
const SAVE := "user://test-controls-marina.json"
const MAP_SAVE := "user://test-controls-marina-map.json"


func _clean() -> void:
	for p: String in [SAVE, SAVE + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


func _settings() -> ControlSettings:
	_clean()
	var s := ControlSettings.new()
	s.path = SAVE
	return s


func _viewport(size: Vector2i) -> SubViewport:
	var vp := SubViewport.new()
	vp.size = size
	vp.gui_disable_input = false
	root.add_child(vp)
	return vp


# --- camera views -------------------------------------------------------------------------------

func test_camera_views_cycle_per_vehicle_and_are_remembered_per_kind() -> bool:
	# G-1100 (owner, 4 Dec 2026): the driver's view joins the cycle after the chase view on every vehicle.
	assert_eq(FollowCamera.views_for(false), [&"chase", &"driver", &"bonnet", &"top"] as Array[StringName], "a car: chase, driver's view, bonnet, top-down")
	assert_eq(FollowCamera.views_for(true), [&"chase", &"driver", &"bonnet", &"helmet", &"top"] as Array[StringName], "a two-wheeler adds the helmet view")
	var cam := FollowCamera.new()
	assert_eq(cam.cycle_view(), &"driver", "CAMERA: chase to the driver's view")
	assert_eq(cam.cycle_view(), &"bonnet", "driver's view to bonnet")
	assert_eq(cam.cycle_view(), &"top", "bonnet to top-down on a car")
	assert_eq(cam.cycle_view(), &"chase", "and round to chase")
	cam.set_view(&"helmet")
	assert_eq(cam.view, &"chase", "no helmet view in a car")
	cam.two_wheeler = true
	cam.set_view(&"bonnet")
	assert_eq(cam.cycle_view(), &"helmet", "on a bike bonnet goes to helmet")
	cam.free()
	var s := _settings()
	assert_eq(s.camera_view(&"bike"), &"chase", "chase until chosen")
	s.set_camera_view(&"bike", &"helmet")
	s.set_camera_view(&"car", &"top")
	var again := ControlSettings.new()
	again.path = SAVE
	again.load_saved()
	assert_eq(again.camera_view(&"bike"), &"helmet", "the bike's view is saved")
	assert_eq(again.camera_view(&"car"), &"top", "and the car's, separately")
	assert_eq(again.camera_view(&"bus"), &"chase", "others stay chase")
	_clean()
	return true


func test_eye_and_top_views_and_the_rear_view_when_reversing() -> bool:
	var target := Node3D.new()
	root.add_child(target)
	target.global_position = Vector3(10, 0, 20)
	var cam := FollowCamera.new()
	root.add_child(cam)
	cam.target = target
	cam.driver_seat = Vector3(0.0, 0.5, 0.2)
	cam.set_view(&"bonnet")
	var forward := Vector3(0, 0, -1)
	for i in 5:
		cam.chase(Vector3(0, 0, -5), 0.0, 5.0, 20.0, 1.0 / 60.0)
		cam.update(1.0 / 60.0)
	var look := -cam.global_basis.z
	assert_true(look.dot(forward) > 0.9, "bonnet looks ahead (%s)" % look)
	assert_true(cam.global_position.distance_to(target.global_position) < 3.0, "from on the vehicle (%s)" % cam.global_position)
	assert_true(cam.global_position.z < target.global_position.z, "forward of the driver")
	for i in 5:
		cam.chase(Vector3(0, 0, 2), 0.0, -2.0, 20.0, 1.0 / 60.0)
		cam.update(1.0 / 60.0)
	assert_true(cam.rear, "reversing turns the view round")
	assert_true((-cam.global_basis.z).dot(forward) < -0.9, "bonnet looks back while reversing")
	for i in 3:
		cam.chase(Vector3(0, 0, -3), 0.0, 3.0, 20.0, 1.0 / 60.0)
		cam.update(1.0 / 60.0)
	assert_false(cam.rear, "and back when moving off")
	cam.set_view(&"top")
	for i in 3:
		cam.chase(Vector3.ZERO, 0.0, 0.0, 20.0, 1.0 / 60.0)
		cam.update(1.0 / 60.0)
	assert_true(cam.global_position.y > target.global_position.y + FollowCamera.TOP_HEIGHT * 0.9, "top-down is high above (%s)" % cam.global_position)
	assert_true((-cam.global_basis.z).dot(Vector3.DOWN) > 0.9, "looking down")
	# Chase: reversing no longer swings the orbit round (owner, 28 Nov 2026: only the LOOK BACK
	# hold does); it stays behind the vehicle (see the test after this one for the rise).
	cam.set_view(&"chase")
	cam.yaw = 0.0
	for i in 240:
		cam.chase(Vector3(0, 0, 3), 0.0, -3.0, 20.0, 1.0 / 60.0)
	assert_true(absf(wrapf(cam.yaw, -PI, PI)) < 0.05, "the chase camera does not swing round on its own (%.2f)" % cam.yaw)
	# The wheel zoom (desktop) scales the follow distance, within limits.
	cam.zoom_by(20.0)
	assert_near(cam.zoom, FollowCamera.ZOOM_MIN, 0.001, "zoomed in to the limit")
	cam.zoom_by(-40.0)
	assert_near(cam.zoom, FollowCamera.ZOOM_MAX, 0.001, "out to the limit")
	cam.queue_free()
	target.queue_free()
	await wait_frames(1)
	return true


# --- driving controls ---------------------------------------------------------------------------

func _driving(size: Vector2i, s: ControlSettings) -> DrivingControls:
	var vp := _viewport(size)
	var c := DrivingControls.new()
	c.settings = s
	vp.add_child(c)
	c.set_mode(&"driving")
	return c


## Reversing in the chase view (owner, 28 Nov 2026): no automatic 180-degree swing (only the LOOK
## BACK hold turns it); the camera stays behind the vehicle, rises and looks at the ground behind it,
## and comes back down when driving forwards again.
func test_reversing_in_the_chase_view_rises_and_looks_behind_without_swinging() -> bool:
	var target := Node3D.new()
	root.add_child(target)
	target.global_position = Vector3(10, 0, 20)
	var cam := FollowCamera.new()
	root.add_child(cam)
	cam.target = target
	cam.set_view(&"chase")
	cam.yaw = 0.0
	cam.reverse_gear = 1
	for i in 120:
		cam.chase(Vector3(0, 0, -6), 0.0, 6.0, 20.0, 1.0 / 60.0)
		cam.update(1.0 / 60.0)
	var ahead_y := cam.global_position.y - target.global_position.y
	var ahead_look := -cam.global_basis.z
	for i in 180:
		cam.chase(Vector3(0, 0, 3), 0.0, -3.0, 20.0, 1.0 / 60.0)
		cam.update(1.0 / 60.0)
	assert_true(cam.rear, "reversing is seen")
	assert_near(absf(wrapf(cam.yaw, -PI, PI)), 0.0, 0.05, "the chase view did not swing round (yaw %.2f)" % cam.yaw)
	assert_true(cam.global_position.z > target.global_position.z, "still behind the vehicle (+Z is its back)")
	var up := cam.global_position.y - target.global_position.y
	assert_true(up > ahead_y + 1.0, "it rose (%.2f m, was %.2f)" % [up, ahead_y])
	var look := -cam.global_basis.z
	assert_true(look.y < ahead_look.y - 0.15, "it looks further down (%.2f, was %.2f)" % [look.y, ahead_look.y])
	# The aim is the ground just behind the vehicle: the ray from the eye meets the ground there.
	var t := -cam.global_position.y / look.y
	var ground := cam.global_position + look * t
	assert_true(ground.z > target.global_position.z + 1.0, "it looks at the ground behind the vehicle (z %.1f)" % ground.z)
	for i in 180:
		cam.chase(Vector3(0, 0, -6), 0.0, 6.0, 20.0, 1.0 / 60.0)
		cam.update(1.0 / 60.0)
	assert_false(cam.rear, "forwards again")
	assert_near(cam.global_position.y - target.global_position.y, ahead_y, 0.2, "back down")
	cam.queue_free()
	target.queue_free()
	await wait_frames(1)
	return true


## CAMERA (G-605) in the top-right corner cluster (G-1270, the owner's 6 Dec report: PAUSE takes
## the very corner now, so CAMERA is no longer "under GET OUT at the edge"): where
## `ControlsLayout.camera` puts it, in the top-right quarter, 8 clear of PAUSE and every button.
func test_the_camera_button_sits_in_the_corner_cluster_and_asks_for_the_next_view() -> bool:
	for size in UI_SIZES:
		for left: bool in [false, true]:
			var s := _settings()
			s.left_handed = left
			var c := _driving(size, s)
			await wait_frames(3)
			var screen := Rect2(Vector2.ZERO, Vector2(size))
			var cam := c.camera_button.get_global_rect()
			var what := "%s left=%s" % [size, left]
			check(c.camera_button.is_visible_in_tree(), "%s: CAMERA shows while driving" % what)
			check(screen.encloses(cam), "%s: on screen %s" % [what, cam])
			check(cam.size.x >= 48.0 and cam.size.y >= 48.0, "%s: a 48 target" % what)
			var at := Vector2.ONE * DrivingControls.GUTTER
			var want := ControlsLayout.camera(Vector2(size) - at * 2.0, s)
			check(cam.is_equal_approx(Rect2(want.position + at, want.size)), "%s: where the corner cluster puts it (%s, %s)" % [what, cam, want])
			check(cam.position.x > size.x * 0.5 and cam.end.y <= size.y * 0.5, "%s: in the top-right quarter (%s)" % [what, cam])
			var pause := Rect2(size.x - at.x - 48.0, at.y, 48.0, 48.0)
			check(not cam.grow(4.0).intersects(pause.grow(4.0)), "%s: 8 clear of PAUSE" % what)
			for b: Control in [c.gas, c.brake, c.horn, c.handbrake, c.gear_pill, c.exit_button]:
				check(not cam.grow(4.0).intersects(b.get_global_rect().grow(4.0)), "%s: 8 clear of %s" % [what, b.name])
			var asked := [0]
			c.camera_pressed.connect(func() -> void: asked[0] += 1)
			c.camera_button.set_held(true)
			c.camera_button.set_held(false)
			check(asked[0] == 1, "%s: a press asks once (%d)" % [what, asked[0]])
			c.set_mode(&"foot")
			check(not c.camera_button.is_visible_in_tree(), "%s: hidden on foot" % what)
			c.get_parent().queue_free()
			await wait_frames(1)
	_clean()
	return true


func test_wheel_and_arrow_steering_and_the_controls_tab_options() -> bool:
	var s := _settings()
	var c := _driving(UI_SIZES[0], s)
	await wait_frames(3)
	# Arrows: two buttons on the steering side; the slide zone takes no touches.
	s.set_scheme(ControlSettings.SCHEME_ARROWS)
	await wait_frames(2)
	assert_true(c.steer_left.is_visible_in_tree() and c.steer_right.is_visible_in_tree(), "the arrows show")
	assert_eq(c.steer_pad.mouse_filter, Control.MOUSE_FILTER_IGNORE, "the slide zone is off")
	var l := c.steer_left.get_global_rect()
	var r := c.steer_right.get_global_rect()
	assert_true(l.end.x <= r.position.x and l.get_center().x < 915.0 / 2.0, "LEFT left of RIGHT, on the steering side")
	assert_true(l.size.x >= 48.0 and l.size.y >= 48.0, "big targets")
	for b: Control in [c.gas, c.brake, c.handbrake, c.horn, c.gear_pill]:
		assert_false(r.grow(4.0).intersects(b.get_global_rect().grow(4.0)), "RIGHT clear of %s" % b.name)
	c.steer_right.set_held(true)
	await wait_physics_frames(20)
	assert_true(c.steer_value() > 0.9, "holding RIGHT steers right (%.2f)" % c.steer_value())
	c.steer_right.set_held(false)
	c.steer_left.set_held(true)
	await wait_physics_frames(30)
	assert_true(c.steer_value() < -0.9, "holding LEFT steers left (%.2f)" % c.steer_value())
	c.steer_left.set_held(false)
	await wait_physics_frames(60)
	assert_true(absf(c.steer_value()) < 0.05, "let go: back to centre")
	# The steering wheel: turning round the hub steers; a quarter turn clockwise is right.
	s.set_scheme(ControlSettings.SCHEME_STEERING_WHEEL)
	await wait_frames(2)
	assert_false(c.steer_left.is_visible_in_tree(), "the arrows hide again")
	var pad := c.steer_pad
	var hub := pad.rest.get_center()
	pad._begin(0, hub + Vector2(0, -60))
	for i in 10:
		var a := -PI / 2.0 + (PI / 2.0) * float(i + 1) / 10.0
		pad._drag(hub + Vector2.from_angle(a) * 60.0)
	await wait_physics_frames(20)
	assert_true(pad.value > 0.6, "a clockwise quarter turn steers right (%.2f)" % pad.value)
	pad._end()
	# Sensitivity: High needs less slide for the same lock (the ring).
	s.set_scheme(ControlSettings.SCHEME_RING)
	s.set_steer_sensitivity(ControlSettings.STEER_SENSITIVITIES[2])
	await wait_frames(1)
	pad.state.begin(100.0)
	pad.state.drag(100.0 + SteerState.FULL_LOCK * 0.5)
	assert_near(pad.state.raw, 0.5 * ControlSettings.STEER_SENSITIVITIES[2], 0.01, "high sensitivity: more lock for the same slide")
	pad.state.end()
	# Handbrake button off: hidden and never held; reverse "hold brake only" hides the D/R pill.
	s.set_handbrake_button(false)
	s.set_reverse_mode(ControlSettings.REVERSE_HOLD)
	await wait_frames(1)
	assert_false(c.handbrake.is_visible_in_tree(), "no handbrake button")
	c.handbrake.set_held(true)
	assert_false(c.handbrake_held(), "and no handbrake")
	c.handbrake.set_held(false)
	assert_false(c.gear_pill.is_visible_in_tree(), "no D/R pill with hold-brake-only")
	s.set_reverse_mode(ControlSettings.REVERSE_PILL)
	await wait_frames(1)
	assert_true(c.gear_pill.is_visible_in_tree(), "the pill with D/R only")
	var hold := ReverseHold.new()
	hold.enabled = false
	for i in 60:
		hold.step(1.0 / 60.0, true, false, 0.0)
	assert_false(hold.reversing, "D/R only: holding BRAKE never reverses")
	c.get_parent().queue_free()
	await wait_frames(1)
	_clean()
	return true


# --- pause menu and settings ----------------------------------------------------------------------

func _full_menu(vp: SubViewport, s: ControlSettings) -> PauseMenu:
	var menu := PauseMenu.new()
	vp.add_child(menu)
	for pair: Array in [[&"Time", "Time: Evening (17:45)"], [&"Weather", "Weather: Clear"], [&"Sound", "Sound: On"], [&"Language", "Language: English"], [&"MinimapMode", "Minimap: turns with you"],
			[&"Quality", "Graphics: Auto (High)\nfull resolution, long shadows, full traffic"], [&"PerfOverlay", "Performance overlay: Off"], [&"MotionBlur", "Motion blur: Off"],
			[&"PerfSummary", "Perf: 29 fps · worst 71 ms · GPU-bound · High (tap: copy log)"], [&"Benchmark", "Run benchmark (7 min)"]]:
		var text: String = pair[1]
		menu.add_setting(pair[0] as StringName, func() -> String: return text, func() -> void: pass)
	ControlSettingsRows.add_to(menu, s)
	return menu


func test_the_pause_menu_is_equal_plates_and_settings_tabs_that_never_scroll() -> bool:
	for size in UI_SIZES:
		var vp := _viewport(size)
		var s := _settings()
		var menu := _full_menu(vp, s)
		await wait_frames(2)
		menu.open()
		await wait_frames(4)
		var screen := Rect2(Vector2.ZERO, Vector2(size))
		var big: Array[Control] = []
		for n: String in ["Resume", "Map", "Settings", "QuitToTitle"]:
			big.append(menu.find_child(n, true, false) as Control)
		var w := big[0].size.x
		for b in big:
			check(b.is_visible_in_tree() and screen.encloses(b.get_global_rect()), "%s: %s on screen" % [size, b.name])
			check(absf(b.size.x - w) < 1.0 and absf(b.size.y - big[0].size.y) < 1.0, "%s: %s the same size as RESUME (%s, %s)" % [size, b.name, b.size, big[0].size])
			check(b.size.y >= 90.0, "%s: %s a big plate (%s)" % [size, b.name, b.size])
		for n: String in ["Phone", "Journal"]:
			var b := menu.find_child(n, true, false) as Control
			check(b.is_visible_in_tree() and b.size.y >= UiTheme.MIN_TARGET and screen.encloses(b.get_global_rect()), "%s: %s still reachable" % [size, n])
		check(menu.setting_button(&"Weather").is_visible_in_tree() == false, "%s: the settings are on their own page" % size)
		(menu.find_child("Settings", true, false) as Button).pressed.emit()
		await wait_frames(3)
		check(menu.settings_open(), "%s: SETTINGS opens the page" % size)
		check(menu.tab_of(&"Weather") == PauseMenu.TAB_GAME and menu.tab_of(&"Quality") == PauseMenu.TAB_GRAPHICS and menu.tab_of(&"Steering") == PauseMenu.TAB_CONTROLS, "%s: rows sorted into tabs" % size)
		for t: StringName in PauseMenu.TABS:
			menu.show_tab(t)
			await wait_frames(3)
			var sc := menu.find_child("Scroll", true, false) as TouchScroll
			# G-1209 (owner): nothing scrolls; a tab taller than the screen is pages that each fit.
			var ids: Array[StringName] = [&"Time", &"Weather", &"Sound", &"Language", &"MinimapMode", &"Quality", &"PerfOverlay", &"MotionBlur", &"PerfSummary", &"Benchmark", &"LeftHanded", &"LookSpeed", &"InvertY", &"ButtonSize", &"ButtonOpacity", &"Haptics", &"RunMode", &"Steering", &"HandbrakeButton", &"ReverseMode", &"SteerSensitivity"]
			var seen: Dictionary[StringName, bool] = {}
			for pg in menu.settings_panel.page_count():
				menu.settings_panel.show_page(pg)
				await wait_frames(3)
				check(sc.max_scroll() <= 0.5, "%s %s page %d: nothing scrolls (%.0f)" % [size, t, pg + 1, sc.max_scroll()])
				var rows: Array[Control] = []
				for id: StringName in ids:
					var b := menu.setting_button(id)
					if menu.tab_of(id) != t:
						check(not b.is_visible_in_tree(), "%s %s: %s is on another tab" % [size, t, id])
					elif b.is_visible_in_tree():
						rows.append(b)
						seen[id] = true
				for i in rows.size():
					var a := rows[i].get_global_rect()
					check(screen.encloses(a) and sc.get_global_rect().grow(0.5).encloses(a), "%s %s: %s in view %s" % [size, t, rows[i].name, a])
					check(a.size.y >= UiTheme.MIN_TARGET, "%s %s: %s a 48 row" % [size, t, rows[i].name])
					var row := rows[i] as SettingRow
					if row.chip.visible:
						check(a.encloses(row.chip.get_global_rect()), "%s %s: %s keeps its chip inside" % [size, t, row.name])
					for j in range(i + 1, rows.size()):
						check(not a.intersects(rows[j].get_global_rect()), "%s %s: %s and %s apart" % [size, t, rows[i].name, rows[j].name])
			for id: StringName in ids:
				if menu.tab_of(id) == t:
					check(seen.has(id), "%s %s: %s is on one of the tab's pages" % [size, t, id])
		# Every row is one plate: the name, the value as a chip.
		var weather := menu.setting_button(&"Weather") as SettingRow
		check(weather.key_label.text == "Weather" and weather.chip.text == "Clear" and weather.text == "Weather: Clear", "%s: Weather | Clear (%s | %s)" % [size, weather.key_label.text, weather.chip.text])
		var quality := menu.setting_button(&"Quality") as SettingRow
		check(quality.chip.text == "Auto (High)" and quality.small_label.text.begins_with("full resolution"), "%s: the second line is the small text" % size)
		# Back: the plates again, then the menu stays open.
		check(menu.close_settings() and not menu.settings_open() and menu.is_open(), "%s: BACK to the plates" % size)
		check(not menu.close_settings(), "%s: nothing more to close" % size)
		vp.queue_free()
		await wait_frames(1)
	_clean()
	return true


func test_the_controls_tab_rows_edit_the_settings() -> bool:
	var vp := _viewport(UI_SIZES[0])
	var s := _settings()
	var menu := _full_menu(vp, s)
	await wait_frames(2)
	assert_eq(menu.setting_button(&"Steering").text, "Steering: Ring", "the ring by default")
	menu.setting_button(&"Steering").pressed.emit()
	assert_eq(s.scheme, ControlSettings.SCHEME_STEERING_WHEEL, "next: the wheel")
	assert_eq(menu.setting_button(&"Steering").text, "Steering: Wheel", "relabelled")
	menu.setting_button(&"Steering").pressed.emit()
	assert_eq(menu.setting_button(&"Steering").text, "Steering: Arrows", "then the arrows")
	menu.setting_button(&"HandbrakeButton").pressed.emit()
	assert_false(s.handbrake_button, "the handbrake button off")
	menu.setting_button(&"ReverseMode").pressed.emit()
	assert_eq(menu.setting_button(&"ReverseMode").text, "Reverse: D/R only", "reverse: D/R only")
	menu.setting_button(&"SteerSensitivity").pressed.emit()
	assert_eq(menu.setting_button(&"SteerSensitivity").text, "Steering sensitivity: High", "medium to high")
	var again := ControlSettings.new()
	again.path = SAVE
	again.load_saved()
	assert_true(again.scheme == ControlSettings.SCHEME_ARROWS and not again.handbrake_button and again.reverse_mode == ControlSettings.REVERSE_PILL and again.steer_sensitivity > 1.0, "all saved")
	vp.queue_free()
	await wait_frames(1)
	_clean()
	return true


func test_escape_and_the_pad_reach_back_as_a_desktop_needs() -> bool:
	# The decision main.gd makes for ui_cancel (G-606), with each kind of event.
	var key := InputEventKey.new()
	key.keycode = KEY_ESCAPE
	key.pressed = true
	var pad := InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_B
	pad.pressed = true
	assert_eq(Main.cancel_kind(&"play", pad, true), &"ignore", "pad B in play is HIT or GET OUT, not Back")
	assert_eq(Main.cancel_kind(&"play", key, true), &"back", "Esc in play pauses (one level up)")
	assert_eq(Main.cancel_kind(&"paused", key, true), &"resume", "a second Esc on a desktop resumes")
	assert_eq(Main.cancel_kind(&"paused", key, false), &"back", "on a phone build Back goes up to the title")
	# G-722 (owner's controller request, 28 Nov 2026): pad B in the pause menu closes it (resumes); it was
	# `back`, which left the game for the title from one B press. The settings page still closes first.
	assert_eq(Main.cancel_kind(&"paused", pad, true), &"resume", "pad B in the menu closes the menu")
	assert_eq(Main.cancel_kind(&"paused", pad, false), &"resume", "on any build")
	assert_eq(Main.cancel_kind(&"failed", pad, true), &"ignore", "pad B never quits")
	assert_eq(Main.cancel_kind(&"title", key, true), &"back", "the title keeps its own Back")
	# The desktop keys exist: M, J, C (and the pad's View for CAMERA).
	ControlActions.register()
	for pair: Array in [[&"open_map", KEY_M], [&"open_phone", KEY_J], [&"camera_view", KEY_C]]:
		var e := InputEventKey.new()
		e.physical_keycode = pair[1] as Key
		assert_true(InputMap.action_has_event(pair[0] as StringName, e), "%s is bound" % pair[0])
	return true


# --- minimap and full map -----------------------------------------------------------------------

func test_next_turn_from_the_router_steps() -> bool:
	# An L-shaped route: 200 m north, then 150 m east (a right turn) to the end.
	var poly := PackedVector2Array([Vector2(0, 0), Vector2(0, -200), Vector2(150, -200)])
	var steps: Array = [
		{"maneuver": "HEAD", "road": "First Street", "distance": 200.0, "cum_distance": 200.0, "pos": Vector2(0, -200)},
		{"maneuver": "TURN RIGHT", "road": "Second Avenue", "distance": 150.0, "cum_distance": 350.0, "pos": Vector2(150, -200)},
		{"maneuver": "ARRIVE", "road": "Home", "distance": 0.0, "cum_distance": 350.0, "pos": Vector2(150, -200)},
	]
	var t := NextTurn.find(steps, poly, Vector2(2, -80))
	assert_eq(str(t["maneuver"]), "TURN RIGHT", "the turn ahead")
	assert_eq(str(t["road"]), "Second Avenue", "onto the next street")
	assert_near(float(t["distance"]), 120.0, 1.0, "120 m along the route")
	var after := NextTurn.find(steps, poly, Vector2(80, -199))
	assert_eq(str(after["maneuver"]), "ARRIVE", "past the turn: the destination next")
	assert_near(float(after["distance"]), 70.0, 1.0, "70 m to go")
	assert_eq(Minimap.arrow_for("TURN RIGHT"), &"right", "a right arrow")
	assert_eq(Minimap.arrow_for("U-TURN"), &"uturn", "a U-turn arrow")
	assert_eq(NextTurn.tamil_first("Second Avenue", "இரண்டாவது அவென்யூ"), "இரண்டாவது அவென்யூ · Second Avenue", "Tamil first")
	assert_eq(NextTurn.tamil_first("Beach Road", ""), "Beach Road", "English alone when no Tamil")
	# The strip's street line: both names when they fit, else the Tamil whole, else an ellipsis.
	var font := ThemeDB.fallback_font
	var both := "இரண்டாவது அவென்யூ · Second Avenue"
	assert_eq(Minimap.fit_street(both, font, 11, 1000.0), both, "room for both")
	var tamil_w := font.get_string_size("இரண்டாவது அவென்யூ", HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
	assert_eq(Minimap.fit_street(both, font, 11, tamil_w + 2.0), "இரண்டாவது அவென்யூ", "the Tamil name alone")
	var cut := Minimap.fit_street(both, font, 11, 40.0)
	assert_true(cut.ends_with("…") and font.get_string_size(cut, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x <= 40.0, "cut with an ellipsis (%s)" % cut)
	return true


func test_the_minimap_is_a_rounded_square_with_a_turn_strip_and_moves_up_while_driving() -> bool:
	for size in UI_SIZES:
		var vp := _viewport(size)
		var hud := MissionHud.new()
		vp.add_child(hud)
		var pause := PauseMenu.new()
		vp.add_child(pause)
		pause.show_pause_button(true)
		await wait_frames(3)
		var m := hud.minimap
		var shape := m.shape()
		var corner_gap := shape[0].distance_to(Vector2.ZERO)
		check(shape.size() > 8 and corner_gap > 4.0, "%s: rounded corners (%d points)" % [size, shape.size()])
		check(not m.turn_strip.visible, "%s: no strip without a route" % size)
		m.set_turn(&"right", "120 m", "இரண்டாவது அவென்யூ · Second Avenue")
		await wait_frames(1)
		check(m.turn_strip.visible and m.strip_text().begins_with("120 m"), "%s: the strip shows the turn" % size)
		var strip := m.turn_strip.get_global_rect()
		var map_r := m.get_global_rect()
		var map_r_foot := map_r
		check(strip.position.y >= map_r.end.y and absf(strip.size.x - map_r.size.x) < 1.0, "%s: under the plate, as wide" % size)
		var s := ControlSettings.shared()
		# The HUD's area (16 gutter) and the walking controls' own (12 gutter).
		var g := MissionHud.GUTTER
		var area := Vector2(size) - Vector2.ONE * g * 2.0
		var tg := ControlsLayout.TOUCH_GUTTER
		var foot := ControlsLayout.foot(Vector2(size) - Vector2.ONE * tg * 2.0, s)
		var pause_r := pause.pause_button.get_global_rect()
		for key: Variant in ControlsLayout.buttons_of(foot):
			var fr: Rect2 = foot[key]
			check(not map_r.merge(strip).intersects(Rect2(fr.position + Vector2.ONE * tg, fr.size)), "%s: plate and strip clear of %s on foot" % [size, key])
		# G-1270 (owner, 6 Dec 2026: "the MAP is in the middle"): on foot the plate is in the top
		# row right next to PAUSE, which has the very corner.
		check(map_r.position.y <= g + 0.5 and absf(map_r.end.x - (pause_r.position.x - 8.0)) < 0.6, "%s: on foot the plate is next to PAUSE in the top row (%s, PAUSE %s)" % [size, map_r, pause_r])
		check(absf(pause_r.end.x - (size.x - g)) < 0.6 and absf(pause_r.position.y - g) < 0.6, "%s: PAUSE in the top-right corner (%s)" % [size, pause_r])
		check(not map_r.merge(strip).intersects(hud.jobs_button.get_global_rect()), "%s: clear of JOBS on foot" % size)
		# Driving: still in the top row, in the corner cluster; clear of every driving button and CAMERA.
		hud.set_driving(true)
		await wait_frames(2)
		map_r = m.get_global_rect()
		strip = m.turn_strip.get_global_rect()
		var both := map_r.merge(strip)
		check(m.visible and map_r.position.y <= MissionHud.GUTTER + 0.5, "%s: the plate is in the top row while driving %s" % [size, map_r])
		check(map_r.get_center().x > size.x * 0.7, "%s: in the top-right corner, not the middle (%s)" % [size, map_r])
		check(not both.intersects(hud.jobs_button.get_global_rect()), "%s: clear of JOBS" % size)
		check(not both.intersects(pause.pause_button.get_global_rect()), "%s: clear of PAUSE" % size)
		var drive := ControlsLayout.driving(area, s)
		var at := Vector2.ONE * g
		for key: Variant in ControlsLayout.buttons_of(drive):
			var dr: Rect2 = drive[key]
			check(not both.intersects(Rect2(dr.position + at, dr.size)), "%s: plate and strip clear of %s" % [size, key])
		for cr: Rect2 in [ControlsLayout.camera(area, s), ControlsLayout.look(area, s)]:
			check(not both.intersects(Rect2(cr.position + at, cr.size)), "%s: and of CAMERA and LOOK" % size)
		check(not both.intersects(hud.street_banner.get_global_rect()), "%s: the street banner moves under it" % size)
		# Owner 19 Dec 2026: the locality banner stood in the middle of the screen while driving.
		hud.show_street_banner("ENTERING LOCALITY", "ANNA NAGAR · அண்ணா நகர்", "", 2.0)
		await wait_frames(1)
		var banner := hud.street_banner.get_global_rect()
		# In the top row, or right under the driving mirror where the mirror takes the top row.
		var roof := (hud.mirror_rect.end.y + 4.0) if hud.mirror_rect.has_area() else MissionHud.GUTTER
		check(banner.position.y <= roof + 1.0, "%s: the street banner stays in the top of the screen while driving %s (mirror %s)" % [size, banner, hud.mirror_rect])
		check(banner.size.y <= 44.0, "%s: and is one small plate %s" % [size, banner])
		check(not both.intersects(banner), "%s: clear of the plate and strip %s" % [size, banner])
		for key: Variant in ControlsLayout.buttons_of(drive):
			var dr2: Rect2 = drive[key]
			check(not banner.intersects(Rect2(dr2.position + at, dr2.size)), "%s: banner clear of %s" % [size, key])
		# The mirror off (a phone's default): the banner takes the top row itself.
		var was_on := ControlSettings.shared().mirror_on
		ControlSettings.shared().mirror_on = false
		hud.show_street_banner("ENTERING LOCALITY", "ANNA NAGAR · அண்ணா நகர்", "", 2.0)
		await wait_frames(1)
		banner = hud.street_banner.get_global_rect()
		check(banner.position.y <= MissionHud.GUTTER + 1.0, "%s: with the mirror off the banner is in the top row %s" % [size, banner])
		check(not both.intersects(banner), "%s: and clear of the plate and strip %s" % [size, banner])
		ControlSettings.shared().mirror_on = was_on
		m.clear_turn()
		hud.set_driving(false)
		await wait_frames(2)
		check(m.get_global_rect().is_equal_approx(map_r_foot), "%s: back to its place on foot (%s)" % [size, m.get_global_rect()])
		vp.queue_free()
		await wait_frames(1)
	return true


func test_the_full_map_has_chips_north_and_a_place_card_with_set_route() -> bool:
	for size in UI_SIZES:
		var vp := _viewport(size)
		var map := FullMap.new()
		map.settings = MapSettings.new(MAP_SAVE)
		vp.add_child(map)
		var points: Array[Dictionary] = [
			{"x": 30.0, "z": -40.0, "kind": &"contact", "label": "Work", "primary": false},
			{"x": -30.0, "z": 40.0, "kind": &"place", "label": "Gym", "primary": false},
			{"x": 60.0, "z": 60.0, "kind": &"mission", "label": "Mission", "primary": true},
			{"x": -80.0, "z": -60.0, "kind": MarkerKind.HOME, "label": "Home for sale", "primary": false},
			{"x": 90.0, "z": -20.0, "kind": MarkerKind.JAM, "label": "Traffic jam", "primary": false},
		]
		map.open(Vector2.ZERO, 0.7, MapRoads.new(), MapRoads.new(), points)
		await wait_frames(3)
		var screen := Rect2(Vector2.ZERO, Vector2(size))
		check(map.search_bar.is_visible_in_tree() and map.search_bar.get_global_rect().position.y < 80.0, "%s: the search bar is at the top" % size)
		var controls: Array[Control] = [map.search_bar, map.route_button, map.zoom_in_button, map.zoom_out_button, map.recentre_button, map.north_button, map.close_button, map.rail_button]
		for id: StringName in FullMap.CHIP_LAYERS:
			var chip := map.chips[id]
			controls.append(chip)
			check(chip.get_global_rect().position.y > size.y * 0.5, "%s: the %s chip is along the bottom" % [size, id])
		for i in controls.size():
			var a := controls[i]
			if not a.is_visible_in_tree():
				continue
			check(screen.encloses(a.get_global_rect()), "%s: %s on screen" % [size, a.name])
			check(a.size.y >= UiTheme.MIN_TARGET - 0.5, "%s: %s a 48 target" % [size, a.name])
			for j in range(i + 1, controls.size()):
				if controls[j].is_visible_in_tree():
					check(not a.get_global_rect().intersects(controls[j].get_global_rect()), "%s: %s and %s apart" % [size, a.name, controls[j].name])
		# Chips: Jobs hides the work markers, Places the places; the mission's marker always shows.
		check(map.marker_shown(points[0]) and map.marker_shown(points[1]), "%s: all shown at first" % size)
		map.chips[&"jobs"].button_pressed = false
		map.chips[&"places"].button_pressed = false
		check(not map.marker_shown(points[0]) and not map.marker_shown(points[1]), "%s: the chips hide them" % size)
		check(map.marker_shown(points[2]), "%s: never the mission" % size)
		map.chips[&"roads"].button_pressed = false
		check(not bool(map.layers[&"roads"]), "%s: Roads off" % size)
		# G-611: all six chips; Homes for sale and Jams hide their markers; Rail & Metro is the
		# saved railway option (hidden with RAIL when there is no railway, as here).
		check(map.chips.size() == 6, "%s: six chips" % size)
		check(map.marker_shown(points[3]) and map.marker_shown(points[4]), "%s: homes and jams shown" % size)
		map.chips[&"homes"].button_pressed = false
		map.chips[&"jams"].button_pressed = false
		check(not map.marker_shown(points[3]) and not map.marker_shown(points[4]), "%s: their chips hide them" % size)
		check(not map.chips[&"rail"].visible, "%s: no Rail chip without a railway" % size)
		map.set_map_layer(&"rail", false)
		check(not map.settings.rail_shown and not map.chips[&"rail"].button_pressed and not map.rail_button.button_pressed, "%s: Rail & Metro off is the saved option" % size)
		map.set_map_layer(&"rail", true)
		check(map.settings.rail_shown and map.chips[&"rail"].button_pressed, "%s: and on again" % size)
		# N: heading up turns the map so the way the player faces is up.
		check(map.north_up and not map.projection.rotate_with_heading, "%s: north up first" % size)
		map.north_button.pressed.emit()
		check(not map.north_up and map.projection.rotate_with_heading, "%s: N turns it heading up" % size)
		var ahead := Vector2(-sin(0.7), -cos(0.7)) * 100.0
		check(map.projection.offset_of(ahead).normalized().dot(Vector2.UP) > 0.99, "%s: ahead is up" % size)
		# The place card: Tamil first, SET ROUTE an amber 48 plate clear of the chips and RAIL.
		map._select_place({"name": "Beach Station", "name_ta": "கடற்கரை நிலையம்", "category": "Station", "locality": "George Town", "pos": Vector2(100, -100), "distance": 141.0})
		await wait_frames(2)
		check(map.selected_place().size() > 0 and map.set_route_button.is_visible_in_tree(), "%s: the card shows with SET ROUTE" % size)
		var card := (map.find_child("PlaceCard", true, false) as Control).get_global_rect()
		check(screen.encloses(card), "%s: the card on screen %s" % [size, card])
		check(map.set_route_button.size.y >= UiTheme.MIN_TARGET - 0.5, "%s: SET ROUTE a 48 target" % size)
		for c: Control in [map.rail_button, map.chips[&"places"], map.close_button]:
			if c.is_visible_in_tree():
				check(not card.intersects(c.get_global_rect()), "%s: the card clear of %s" % [size, c.name])
		vp.queue_free()
		await wait_frames(1)
	for p: String in [MAP_SAVE, MAP_SAVE + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	return true


func test_homes_for_sale_and_jams_markers() -> bool:
	# Jams: three vehicles standing long in one 50 m cell; two elsewhere are not a jam.
	var standing := PackedVector2Array([Vector2(10, 10), Vector2(14, 12), Vector2(20, 18), Vector2(400, 400), Vector2(405, 402)])
	var jams := MapLayerMarkers.jams(standing)
	assert_eq(jams.size(), 1, "one jam")
	assert_eq(StringName(str(jams[0]["kind"])), MarkerKind.JAM, "a jam marker")
	assert_near(float(jams[0]["x"]), 44.0 / 3.0, 0.01, "at the middle of the queue")
	assert_eq(int(jams[0]["count"]), 3, "of three vehicles")
	# Standing vehicles from the traffic: only active vehicles still for JAM_STILL or more.
	var car := AgentPresets.Kind.new()
	car.group = &"car"
	var person := AgentPresets.Kind.new()
	person.group = &"person"
	var kinds: Array[AgentPresets.Kind] = [car, person]
	var agents: Array[AgentSystem.Agent] = []
	for spec: Array in [[0, 30.0, true], [0, 5.0, true], [1, 60.0, true], [0, 60.0, false]]:
		var a := AgentSystem.Agent.new()
		a.kind = int(spec[0])
		a.still = float(spec[1])
		a.active = bool(spec[2])
		agents.append(a)
	assert_eq(MapLayerMarkers.standing_of(agents, kinds).size(), 1, "one car standing long (not the walker, not the brief stop, not one put away)")
	# Homes: the ones for sale, not the player's own.
	var layer := HomesLayer.new()
	layer.data = HomeData.load_all()
	var all := layer.data.listings.listings.size()
	assert_true(all > 0, "homes are listed")
	assert_eq(MapLayerMarkers.homes_for_sale(layer).size(), all, "every home is for sale at first")
	var owned := OwnedHome.new()
	layer.state.owned[layer.data.listings.listings[0].id] = owned
	assert_eq(MapLayerMarkers.homes_for_sale(layer).size(), all - 1, "an owned one is off the market")
	assert_eq(StringName(str(MapLayerMarkers.homes_for_sale(layer)[0]["kind"])), MarkerKind.HOME, "home markers")
	layer.free()
	return true


# --- the checker's defects (controls fix round) ---------------------------------------------------

func test_the_helmet_view_hides_the_rider_and_leans_into_the_turn() -> bool:
	var target := Node3D.new()
	root.add_child(target)
	var figure := Node3D.new()
	root.add_child(figure)
	var cam := FollowCamera.new()
	root.add_child(cam)
	cam.target = target
	cam.rider_figure = figure
	cam.two_wheeler = true
	cam.driver_seat = Vector3(0.0, 0.5, 0.2)
	cam.set_view(&"helmet")
	var heading := 0.0
	# Turning left (the heading grows).
	for i in 40:
		heading += 0.02
		cam.chase(Vector3(-sin(heading), 0.0, -cos(heading)) * 6.0, heading, 6.0, 20.0, 1.0 / 60.0)
		cam.update(1.0 / 60.0)
	assert_false(figure.visible, "the rider's figure is not drawn round the helmet eye")
	var left := Vector3(-cos(heading), 0.0, sin(heading))
	assert_true(cam.camera.global_basis.y.dot(left) > 0.01, "the view leans into the left turn (%.3f)" % cam.camera.global_basis.y.dot(left))
	cam.cycle_view()
	assert_true(figure.visible, "the next view shows the rider again")
	cam.set_view(&"helmet")
	cam.chase(Vector3.ZERO, heading, 0.0, 20.0, 1.0 / 60.0)
	cam.update(1.0 / 60.0)
	assert_false(figure.visible, "hidden again in the helmet view")
	cam.update(1.0 / 60.0)
	assert_true(figure.visible, "and back as soon as nothing is driven (thrown, got out)")
	cam.chase(Vector3.ZERO, heading, 0.0, 20.0, 1.0 / 60.0)
	cam.update(1.0 / 60.0)
	cam.follow(target)
	assert_true(figure.visible, "and when the camera follows something else")
	cam.queue_free()
	target.queue_free()
	figure.queue_free()
	await wait_frames(1)
	return true


func test_heading_up_turns_the_arrow_and_north_and_drags_follow_the_finger() -> bool:
	var vp := _viewport(UI_SIZES[0])
	var map := FullMap.new()
	map.settings = MapSettings.new(MAP_SAVE)
	vp.add_child(map)
	# Facing west.
	var none: Array[Dictionary] = []
	map.open(Vector2.ZERO, PI / 2.0, MapRoads.new(), MapRoads.new(), none)
	await wait_frames(3)
	assert_true(map.player_arrow().dot(Vector2.LEFT) > 0.99, "north-up: the arrow points west")
	assert_true(map.north_direction().dot(Vector2.UP) > 0.99, "north is up")
	map.north_button.pressed.emit()
	assert_true(map.player_arrow().dot(Vector2.UP) > 0.99, "heading-up: the arrow points up (%s)" % map.player_arrow())
	assert_true(map.north_direction().dot(Vector2.RIGHT) > 0.99, "and north is to the right (%s)" % map.north_direction())
	for touch: bool in [true, false]:
		# The ground under the finger must travel with it.
		var ground := map.projection.world_at(Vector2.ZERO)
		if touch:
			var drag := InputEventScreenDrag.new()
			drag.relative = Vector2(100, 0)
			map._on_input(drag)
		else:
			var down := InputEventMouseButton.new()
			down.button_index = MOUSE_BUTTON_LEFT
			down.pressed = true
			map._on_input(down)
			var motion := InputEventMouseMotion.new()
			motion.relative = Vector2(100, 0)
			map._on_input(motion)
		var moved := map.projection.offset_of(ground)
		assert_true(moved.distance_to(Vector2(100, 0)) < 0.5, "%s: a drag right moves the map right (%s)" % ["touch" if touch else "mouse", moved])
	vp.queue_free()
	await wait_frames(1)
	for p: String in [MAP_SAVE, MAP_SAVE + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	return true


func test_sensitivity_works_on_the_wheel_and_the_arrows() -> bool:
	var raws: Array[float] = []
	var reached: Array[float] = []
	for sensitivity: float in ControlSettings.STEER_SENSITIVITIES:
		var pad := SteerZone.new()
		pad.size = Vector2(400, 400)
		pad.scheme = ControlSettings.SCHEME_STEERING_WHEEL
		pad.state.sensitivity = sensitivity
		var hub := Vector2(200, 200)
		pad._begin(0, hub + Vector2(0, -60))
		pad._drag(hub + Vector2.from_angle(-PI / 2.0 + deg_to_rad(55.0)) * 60.0)
		raws.append(pad.state.raw)
		pad._drag(hub + Vector2.from_angle(-PI / 2.0 + deg_to_rad(150.0)) * 60.0)
		assert_near(pad.state.raw, 1.0, 0.001, "%s: a big turn still reaches full lock" % sensitivity)
		pad._end()
		pad.state.value = 0.0
		pad.scheme = ControlSettings.SCHEME_ARROWS
		pad.arrows = 1.0
		for i in 3:
			pad._physics_process(1.0 / 60.0)
		reached.append(pad.state.value)
		pad.free()
	assert_true(raws[0] < raws[1] - 0.05 and raws[1] < raws[2] - 0.05, "wheel: more lock for the same turn at higher sensitivity %s" % [raws])
	assert_near(raws[1], 0.5, 0.02, "medium: half of 110 degrees is half lock")
	assert_true(reached[0] < reached[1] and reached[1] < reached[2], "arrows: faster to the lock at higher sensitivity %s" % [reached])
	return true


func test_the_reverse_hint_only_where_holding_brake_reverses() -> bool:
	var s := _settings()
	var c := _driving(UI_SIZES[0], s)
	await wait_frames(2)
	assert_true(c.brake_hint.visible, "the hint by default")
	s.set_reverse_mode(ControlSettings.REVERSE_PILL)
	await wait_frames(1)
	assert_false(c.brake_hint.visible, "no 'hold to reverse' with D/R only")
	c.set_reversing(true)
	c.set_reversing(false)
	assert_false(c.brake_hint.visible, "nor after reversing")
	s.set_reverse_mode(ControlSettings.REVERSE_HOLD)
	await wait_frames(1)
	assert_true(c.brake_hint.visible, "back with hold BRAKE only")
	c.get_parent().queue_free()
	await wait_frames(1)
	_clean()
	return true


## LOOK (the owner's bug report, 1 Dec 2026: no touch way to hold LOOK BACK): a round button in the
## corner cluster (G-1270; it was "directly under CAMERA", but PAUSE takes the corner and HORN the
## room under CAMERA), clear of every other control, that reports held while pressed.
func test_the_look_button_sits_in_the_corner_cluster_and_holds_look_back() -> bool:
	for size in UI_SIZES:
		for left: bool in [false, true]:
			var s := _settings()
			s.left_handed = left
			var c := _driving(size, s)
			await wait_frames(3)
			var screen := Rect2(Vector2.ZERO, Vector2(size))
			var look := c.look_button.get_global_rect()
			var cam := c.camera_button.get_global_rect()
			var what := "%s left=%s" % [size, left]
			check(c.look_button.is_visible_in_tree(), "%s: LOOK shows while driving" % what)
			check(screen.encloses(look), "%s: on screen %s" % [what, look])
			check(look.size.x >= 48.0 and look.size.y >= 48.0, "%s: a 48 target" % what)
			var at := Vector2.ONE * DrivingControls.GUTTER
			var want := ControlsLayout.look(Vector2(size) - at * 2.0, s)
			check(look.is_equal_approx(Rect2(want.position + at, want.size)), "%s: where the corner cluster puts it (%s, %s)" % [what, look, want])
			check(look.position.x > size.x * 0.5 and look.end.y <= size.y * 0.5, "%s: in the top-right quarter (%s, CAMERA %s)" % [what, look, cam])
			for b: Control in [c.gas, c.brake, c.horn, c.handbrake, c.gear_pill, c.exit_button, c.camera_button]:
				check(not look.grow(4.0).intersects(b.get_global_rect().grow(4.0)), "%s: LOOK clear of %s" % [what, b.name])
			check(not c.look_held(), "%s: not held at first" % what)
			c.look_button.set_held(true)
			check(c.look_held(), "%s: held while pressed" % what)
			c.look_button.set_held(false)
			check(not c.look_held(), "%s: released" % what)
			c.set_mode(&"foot")
			check(not c.look_button.is_visible_in_tree(), "%s: hidden on foot" % what)
			c.get_parent().queue_free()
			await wait_frames(1)
	_clean()
	return true


func test_camera_stays_clear_of_the_buttons_at_every_button_size() -> bool:
	var sizes: Array[Vector2i] = [Vector2i(915, 412), Vector2i(915, 457), Vector2i(1098, 412), Vector2i(915, 686)]
	for size in sizes:
		for scale_i: int in [ControlSettings.SIZE_SMALL, ControlSettings.SIZE_MEDIUM, ControlSettings.SIZE_LARGE]:
			for left: bool in [false, true]:
				var s := _settings()
				s.button_size = scale_i
				s.left_handed = left
				var c := _driving(size, s)
				await wait_frames(3)
				var what := "%s size %d left=%s" % [size, scale_i, left]
				var cam := c.camera_button.get_global_rect()
				check(Rect2(Vector2.ZERO, Vector2(size)).encloses(cam), "%s: CAMERA on screen %s" % [what, cam])
				for b: Control in [c.gas, c.brake, c.horn, c.handbrake, c.gear_pill, c.exit_button]:
					check(not cam.grow(3.9).intersects(b.get_global_rect().grow(3.9)), "%s: CAMERA 8 clear of %s (%s, %s)" % [what, b.name, cam, b.get_global_rect()])
				c.get_parent().queue_free()
				await wait_frames(1)
	_clean()
	return true


func test_every_driving_press_ticks_unless_vibration_is_off() -> bool:
	var s := _settings()
	var c := _driving(UI_SIZES[0], s)
	await wait_frames(2)
	var ticks := [0]
	c.pressed_tick.connect(func() -> void: ticks[0] += 1)
	var all: Array[HoldButton] = [c.gas, c.brake, c.handbrake, c.horn, c.exit_button, c.camera_button, c.look_button, c.steer_left, c.steer_right]
	for b in all:
		var before: int = ticks[0]
		b.set_held(true)
		b.set_held(false)
		check(ticks[0] == before + 1, "%s ticks once a press" % b.name)
	var n: int = ticks[0]
	c.gear_pill.gear_requested.emit("R")
	assert_eq(ticks[0], n + 1, "the D/R pill ticks")
	s.set_haptics(false)
	for b in all:
		b.set_held(true)
		b.set_held(false)
	assert_eq(ticks[0], n + 1, "no tick with vibration off")
	c.get_parent().queue_free()
	await wait_frames(1)
	_clean()
	return true


## The driving mirror (owner, 28 Nov 2026) stands in the top row while driving: on screen, right of
## the mission column, clear of the minimap and its strip, every driving button and CAMERA, with
## the street banner below it; on foot it has no place. Every phone size has room for one.
func test_the_driving_mirror_has_a_place_clear_of_everything() -> bool:
	for size in UI_SIZES:
		for scale_i: int in [ControlSettings.SIZE_SMALL, ControlSettings.SIZE_MEDIUM, ControlSettings.SIZE_LARGE]:
			for left: bool in [false, true]:
				ControlSettings.reset_shared()
				var s := ControlSettings.shared()
				s.path = SAVE
				s.button_size = scale_i
				s.left_handed = left
				var vp := _viewport(size)
				var hud := MissionHud.new()
				vp.add_child(hud)
				await wait_frames(2)
				var what := "%s size %d left=%s" % [size, scale_i, left]
				check(not hud.mirror_rect.has_area(), "%s: no mirror on foot" % what)
				hud.set_driving(true)
				hud.minimap.set_turn(&"right", "120 m", "Second Avenue")
				await wait_frames(4)
				var m := hud.mirror_rect
				check(m.size.x >= MissionHud.MIRROR_MIN, "%s: the mirror has a place (%s)" % [what, m])
				check(Rect2(Vector2.ZERO, Vector2(size)).encloses(m), "%s: on screen %s" % [what, m])
				check(m.position.x >= MissionHud.COLUMN_WIDTH + MissionHud.GUTTER, "%s: right of the mission column (%s)" % [what, m])
				if hud.minimap.visible:
					var map_r := hud.minimap.get_global_rect().merge(hud.minimap.turn_strip.get_global_rect())
					check(not m.intersects(map_r), "%s: clear of the minimap and strip (%s, %s)" % [what, m, map_r])
				var area := Vector2(size) - Vector2.ONE * MissionHud.GUTTER * 2.0
				var drive := ControlsLayout.driving(area, s)
				var at := Vector2.ONE * MissionHud.GUTTER
				for key: Variant in ControlsLayout.buttons_of(drive):
					var r: Rect2 = drive[key]
					check(not m.intersects(Rect2(r.position + at, r.size)), "%s: clear of %s (%s)" % [what, key, m])
				var cam := ControlsLayout.camera(area, s)
				check(not m.intersects(Rect2(cam.position + at, cam.size)), "%s: clear of CAMERA (%s)" % [what, m])
				check(hud.street_banner.offset_top >= m.end.y, "%s: the street banner below it" % what)
				check(hud.rear_mirror.position == m.position and hud.rear_mirror.size == m.size, "%s: the mirror node stands there" % what)
				hud.set_driving(false)
				await wait_frames(2)
				check(not hud.mirror_rect.has_area() and not hud.rear_mirror.visible, "%s: gone on foot again" % what)
				vp.queue_free()
				await wait_frames(1)
	ControlSettings.reset_shared()
	_clean()
	return true


func test_hud_toasts_never_cover_the_minimap_or_the_buttons_while_driving() -> bool:
	for size in UI_SIZES:
		for scale_i: int in [ControlSettings.SIZE_SMALL, ControlSettings.SIZE_MEDIUM, ControlSettings.SIZE_LARGE]:
			for left: bool in [false, true]:
				ControlSettings.reset_shared()
				var s := ControlSettings.shared()
				s.path = SAVE
				s.button_size = scale_i
				s.left_handed = left
				var vp := _viewport(size)
				var hud := MissionHud.new()
				vp.add_child(hud)
				await wait_frames(2)
				# A toast already up when the player gets in moves out of the way too.
				hud.toast("Graphics lowered to Medium", "The game was running at 22 frames a second.", 6.0)
				hud.set_driving(true)
				hud.minimap.set_turn(&"right", "120 m", "Second Avenue")
				await wait_frames(6)
				var what := "%s size %d left=%s" % [size, scale_i, left]
				var toast := hud.toast_panel.get_global_rect()
				var map_r := hud.minimap.get_global_rect().merge(hud.minimap.turn_strip.get_global_rect())
				check(Rect2(Vector2.ZERO, Vector2(size)).encloses(toast), "%s: the toast on screen %s" % [what, toast])
				check(not toast.intersects(map_r), "%s: clear of the minimap and strip (%s, %s)" % [what, toast, map_r])
				var area := Vector2(size) - Vector2.ONE * MissionHud.GUTTER * 2.0
				var drive := ControlsLayout.driving(area, s)
				var at := Vector2.ONE * MissionHud.GUTTER
				for key: Variant in ControlsLayout.buttons_of(drive):
					var r: Rect2 = drive[key]
					check(not toast.intersects(Rect2(r.position + at, r.size)), "%s: clear of %s (%s)" % [what, key, toast])
				var cam := ControlsLayout.camera(area, s)
				check(not toast.intersects(Rect2(cam.position + at, cam.size)), "%s: clear of CAMERA (%s)" % [what, toast])
				vp.queue_free()
				await wait_frames(1)
	ControlSettings.reset_shared()
	_clean()
	return true
