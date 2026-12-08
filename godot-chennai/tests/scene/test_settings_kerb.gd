extends TestCase
## The Kerb Stripe SETTINGS screen (G-1202…G-1209), on the pause menu and the title, at the phone
## sizes (915x412 and the 640x320 worst case) and 1830x824: every tab shows; nothing scrolls (a long
## tab is pages); every button and slider of every page is inside the screen, at least 48 tall, and
## none overlaps another; the title's rows and the pause plates need no scrolling either; sliders
## and chips change the real settings at once; RESET THIS TAB puts a tab back; BACK goes up a
## level; the gamepad lands on the first row and can reach its chips; LB/RB turn the pages.

const SIZES: Array[Vector2i] = [Vector2i(915, 412), Vector2i(1830, 824), Vector2i(640, 320)]
const TITLE := preload("res://src/ui/title_menu/title_menu.tscn")
const SAVE := "user://test-settings-kerb.json"

var _st: Dictionary = {}


func _clean() -> void:
	for p: String in [SAVE, SAVE + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


## Settings objects of the test's own (own save file), shared where the rows read a shared one.
func _make_settings() -> void:
	_clean()
	var s := ControlSettings.new()
	s.path = SAVE
	var q := QualitySettings.new()
	q.path = SAVE
	q.preset = QualitySettings.HIGH
	var cam := CameraSettings.new()
	cam.path = SAVE
	var audio := AudioSettings.new()
	audio.path = SAVE
	AudioSettings.use_shared(audio)
	var prefs := UiPrefs.new()
	prefs.path = SAVE
	UiPrefs.use_shared(prefs)
	var g := GraphicsChoices.new()
	g.path = SAVE
	GraphicsChoices.use_shared(g)
	_st = {"controls": s, "quality": q, "camera": cam, "audio": audio, "prefs": prefs, "graphics": g}


func _restore() -> void:
	AudioSettings.use_shared(null)
	UiPrefs.use_shared(null)
	GraphicsChoices.use_shared(null)
	AudioSettings.shared().apply()
	_clean()


## The rows the game adds: the old plates first (as `Main` does), then the real options.
func _fill(p: SettingsPanel) -> void:
	for pair: Array in [[&"Time", "Time: Evening (17:45)"], [&"Weather", "Weather: Clear"], [&"Sound", "Sound: On"], [&"Language", "Language: English"],
			[&"PerfOverlay", "Performance overlay: Off"]]:
		var text: String = pair[1]
		p.add_setting(pair[0] as StringName, func() -> String: return text, func() -> void: pass)
	ControlSettingsRows.add_rows(p, _st["controls"] as ControlSettings)
	SettingsWiring.add_game_rows(p, null)
	SettingsWiring.add_audio_rows(p)
	SettingsWiring.add_graphics_rows(p, _st["quality"] as QualitySettings, _st["graphics"] as GraphicsChoices)
	SettingsWiring.add_camera_rows(p, _st["camera"] as CameraSettings)
	SettingsWiring.add_access_rows(p, null)


func _viewport(size: Vector2i) -> SubViewport:
	var vp := SubViewport.new()
	vp.size = size
	vp.gui_disable_input = false
	root.add_child(vp)
	return vp


static func _scroll_box(c: Control) -> ScrollContainer:
	var p := c.get_parent()
	while p != null:
		if p is ScrollContainer:
			return p as ScrollContainer
		p = p.get_parent()
	return null


## Every visible target (buttons, sliders) inside the screen (clipped to its scroll window), 48 tall,
## none overlapping another.
func _check_targets(vp: SubViewport, what: String) -> int:
	var screen := Rect2(Vector2.ZERO, Vector2(vp.size))
	var targets: Array[Control] = []
	for node in vp.find_children("*", "Control", true, false):
		var c := node as Control
		if not c.is_visible_in_tree() or not (c is BaseButton or c is Range) or c is ScrollBar:
			continue
		var rect := c.get_global_rect()
		var box := _scroll_box(c)
		if box != null:
			rect = rect.intersection(box.get_global_rect())
			if not rect.has_area():
				continue
		check(screen.grow(0.5).encloses(rect), "%s: %s off-screen %s" % [what, c.name, rect])
		check(c.size.y >= UiTheme.MIN_TARGET - 0.01, "%s: %s is %.0f tall" % [what, c.name, c.size.y])
		targets.append(c)
	for i in targets.size():
		for j in range(i + 1, targets.size()):
			var a := targets[i].get_global_rect().grow(-0.5)
			check(not a.intersects(targets[j].get_global_rect().grow(-0.5)), "%s: %s overlaps %s" % [what, targets[i].name, targets[j].name])
	return targets.size()


## G-1209 (owner, 7 Dec 2026): nothing scrolls. Every tab is split into pages that each fit: on
## every page of every tab the list needs no scrolling, every target is on screen, 48 tall and
## apart, and every row of the tab is on exactly one page.
func _check_panel(vp: SubViewport, p: SettingsPanel, what: String) -> void:
	for t: StringName in SettingsPanel.TABS:
		check(p.tab_button(t).is_visible_in_tree(), "%s: the %s tab shows" % [what, t])
	var sc := p.scroll()
	check(sc is TouchScroll, "%s: the rows are in a TouchScroll (the fallback)" % what)
	var screen := Rect2(Vector2.ZERO, Vector2(vp.size))
	for t: StringName in SettingsPanel.TABS:
		p.tab_button(t).pressed.emit()
		await wait_frames(4)
		var seen: Dictionary[StringName, int] = {}
		for i in p.page_count():
			p.show_page(i)
			await wait_frames(3)
			var where := "%s %s page %d/%d" % [what, t, i + 1, p.page_count()]
			check(sc.max_scroll() <= 0.5, "%s: nothing scrolls (%.0f)" % [where, sc.max_scroll()])
			var content := (sc.get_child(0) as Control).get_combined_minimum_size().y
			check(content <= sc.size.y + 0.5, "%s: the page fits its panel (%.0f <= %.0f)" % [where, content, sc.size.y])
			_check_targets(vp, where)
			var on := p.rows_on_page()
			check(not on.is_empty() or p.controller_button().is_visible_in_tree(), "%s: a page has rows (or OPEN CONTROLLER TUNING)" % where)
			for row in on:
				seen[row.id] = int(seen.get(row.id, 0)) + 1
				check(row.is_visible_in_tree() and screen.encloses(row.get_global_rect()), "%s: %s shows on screen" % [where, row.name])
				var cell := row.get_parent() as Control
				check(sc.get_global_rect().grow(0.5).encloses(cell.get_global_rect()), "%s: %s and its chips or slider inside the panel" % [where, row.name])
			if p.page_count() > 1:
				check(p.next_button.is_visible_in_tree() and p.prev_button.is_visible_in_tree(), "%s: the page arrows show" % where)
		for row in p.rows_of(t):
			if row.visible:
				check(int(seen.get(row.id, 0)) == 1, "%s %s: %s is on one page (%d)" % [what, t, row.name, int(seen.get(row.id, 0))])


func test_pause_settings_fit_every_size() -> bool:
	_make_settings()
	for size in SIZES:
		var vp := _viewport(size)
		var menu := PauseMenu.new()
		vp.add_child(menu)
		menu.add_setting(&"ViewGuide", func() -> String: return "HOW TO PLAY", func() -> void: pass, PauseMenu.TAB_CONTROLLER)
		_fill(menu.settings_panel)
		await wait_frames(2)
		menu.open()
		await wait_frames(3)
		_check_targets(vp, "%s pause plates" % size)
		for sc: Node in menu.find_children("*", "ScrollContainer", true, false):
			if (sc as Control).is_visible_in_tree():
				check(false, "%s: nothing on the plates page scrolls (%s)" % [size, sc.name])
		menu.show_settings()
		await wait_frames(4)
		check(menu.settings_open(), "%s: SETTINGS opens" % size)
		await _check_panel(vp, menu.settings_panel, "%s pause" % size)
		vp.queue_free()
		await wait_frames(1)
	_restore()
	return true


func test_title_settings_fit_every_size() -> bool:
	_make_settings()
	for size in SIZES:
		var vp := _viewport(size)
		var title: TitleMenu = TITLE.instantiate()
		title.reduced_motion = true
		vp.add_child(title)
		title.settings_panel.controller_available = true
		_fill(title.settings_panel)
		title.set_place("Marina Beach", "Evening · 17:45 · Clear")
		title.set_save({"has_save": true, "continue_line": "Stage 3 · ₹2,400 · 2 of 21 stages"})
		title.show_menu()
		await wait_frames(3)
		var rows_scroll := title.find_child("Scroll", true, false) as TouchScroll
		check(rows_scroll.max_scroll() <= 0.5, "%s: the title's rows need no scrolling (%.0f)" % [size, rows_scroll.max_scroll()])
		_check_targets(vp, "%s title menu" % size)
		var chip := title.find_child("Chip", true, false) as Control
		for r in title.rows():
			check(not r.get_global_rect().intersects(chip.get_global_rect()), "%s: %s clear of the place chip" % [size, r.name])
		title.show_settings()
		await wait_frames(4)
		check(title.page == TitleMenu.PAGE_SETTINGS, "%s: SETTINGS page" % size)
		check(not (title.find_child("Chip", true, false) as Control).visible, "%s: the place chip steps aside" % size)
		await _check_panel(vp, title.settings_panel, "%s title" % size)
		title.settings_panel.back_button.pressed.emit()
		await wait_frames(2)
		check(title.page == TitleMenu.PAGE_MENU, "%s: BACK goes up to the menu" % size)
		vp.queue_free()
		await wait_frames(1)
	_restore()
	return true


func test_sliders_and_chips_change_the_real_settings_at_once() -> bool:
	_make_settings()
	var vp := _viewport(SIZES[0])
	var menu := PauseMenu.new()
	vp.add_child(menu)
	_fill(menu.settings_panel)
	await wait_frames(2)
	menu.open()
	menu.show_settings()
	menu.show_tab(PauseMenu.TAB_AUDIO)
	await wait_frames(3)
	var audio := _st["audio"] as AudioSettings
	var music := menu.setting_button(&"VolumeMusic") as SliderRow
	check(music != null and music.slider.value == 100.0, "Music starts at 100 % (the tuned mix)")
	var bus := AudioServer.get_bus_index(&"Music")
	check(bus >= 0, "the Music bus exists")
	var base := AudioServer.get_bus_volume_db(bus)
	music.slider.value = 50.0
	await wait_frames(1)
	assert_near(audio.level(&"music"), 0.5, 0.001, "the slider sets the music level")
	assert_near(AudioServer.get_bus_volume_db(bus), base + linear_to_db(0.5), 0.05, "and the bus at once")
	assert_eq(music.text, "Music: 50%", "the row shows the number")
	assert_eq(music.value_label.text, "50%", "and the amber number beside the slider")
	music.slider.value = 0.0
	await wait_frames(1)
	assert_near(AudioServer.get_bus_volume_db(bus), AudioSettings.SILENT_DB, 0.01, "0 % is silent")
	menu.settings_panel.reset_tab()
	assert_near(audio.level(&"music"), 1.0, 0.001, "RESET THIS TAB: back to 100 %")
	assert_near(AudioServer.get_bus_volume_db(bus), base, 0.05, "the bus back at its tuned level")
	# Camera: a chip and a slider.
	var cam := _st["camera"] as CameraSettings
	menu.show_tab(PauseMenu.TAB_CAMERA)
	await wait_frames(3)
	var shake := menu.setting_button(&"ScreenShake") as ChoiceRow
	check(shake.chips.size() == 3 and shake.chips[2].button_pressed, "Screen shake: Off | Low | Full, Full chosen")
	shake.chips[0].pressed.emit()
	await wait_frames(1)
	check(cam.shake == 0 and cam.shake_k() == 0.0, "Off picked at once")
	check(shake.chips[0].button_pressed and not shake.chips[2].button_pressed, "the chosen chip is the amber one")
	assert_eq(shake.text, "Screen shake: Off", "relabelled")
	(menu.setting_button(&"FieldOfView") as SliderRow).slider.value = 80.0
	assert_near(cam.fov, 80.0, 0.01, "field of view")
	menu.setting_button(&"ScreenShake").pressed.emit()
	check(cam.shake == 1, "pressing the plate steps to the next value")
	menu.settings_panel.reset_button.pressed.emit()
	check(cam.shake == CameraSettings.SHAKE_FULL and is_equal_approx(cam.fov, CameraSettings.FOV_DEFAULT), "RESET THIS TAB puts the camera back")
	# Graphics: the frame cap and traffic go into what the level applies.
	var q := _st["quality"] as QualitySettings
	(menu.setting_button(&"FrameCap") as ChoiceRow).chips[1].pressed.emit()
	assert_eq(int(q.current()["max_fps"]), 30, "a 30 fps cap")
	(menu.setting_button(&"TrafficDensity") as SliderRow).slider.value = 50.0
	assert_eq(int(q.current()["traffic"]), roundi(float(QualitySettings.values(QualitySettings.HIGH)["traffic"]) * 0.5), "half the traffic")
	vp.queue_free()
	_restore()
	return true


func test_focus_starts_on_the_first_row_and_reaches_its_chips() -> bool:
	_make_settings()
	var vp := _viewport(SIZES[0])
	var menu := PauseMenu.new()
	vp.add_child(menu)
	_fill(menu.settings_panel)
	await wait_frames(2)
	menu.open()
	menu.show_settings()
	menu.show_tab(PauseMenu.TAB_CAMERA)
	await wait_frames(3)
	var first := menu.settings_panel.first_row(PauseMenu.TAB_CAMERA)
	check(vp.gui_get_focus_owner() == first, "the tab's first row has the focus (%s)" % vp.gui_get_focus_owner())
	var right := first.find_valid_focus_neighbor(SIDE_RIGHT)
	check(right != null and first.get_parent().is_ancestor_of(right), "right of a name: its slider or chips (%s)" % right)
	var down := first.find_valid_focus_neighbor(SIDE_BOTTOM)
	check(down != null and down != first and down.get_parent() != first.get_parent(), "down: the next row (%s)" % down)
	var tab := menu.settings_panel.tab_button(PauseMenu.TAB_CAMERA)
	check(tab.focus_mode == Control.FOCUS_ALL and menu.settings_panel.back_button.focus_mode == Control.FOCUS_ALL, "tabs and BACK take the focus")
	check(menu.close_settings() and not menu.settings_open(), "Back closes the settings first")
	vp.queue_free()
	_restore()
	return true


func test_pages_turn_with_the_arrows_and_lb_rb() -> bool:
	_make_settings()
	var vp := _viewport(Vector2i(640, 320))
	var menu := PauseMenu.new()
	vp.add_child(menu)
	_fill(menu.settings_panel)
	await wait_frames(2)
	menu.open()
	menu.show_settings()
	menu.show_tab(PauseMenu.TAB_GRAPHICS)
	await wait_frames(4)
	var p := menu.settings_panel
	check(p.page_count() > 1, "Graphics at 640x320 is more than one page (%d)" % p.page_count())
	var first := p.rows_on_page()[0]
	p.next_button.pressed.emit()
	await wait_frames(2)
	check(p.page == 1 and not p.rows_on_page().has(first), "the arrow turns to page 2")
	var rb := InputEventJoypadButton.new()
	rb.button_index = JOY_BUTTON_LEFT_SHOULDER
	rb.pressed = true
	vp.push_input(rb)
	await wait_frames(2)
	check(p.page == 0 and p.rows_on_page().has(first), "LB turns back")
	p.show_page(p.page_count() - 1)
	var rb2 := InputEventJoypadButton.new()
	rb2.button_index = JOY_BUTTON_RIGHT_SHOULDER
	rb2.pressed = true
	vp.push_input(rb2)
	await wait_frames(2)
	check(p.tab == PauseMenu.TAB_CAMERA and p.page == 0, "RB past the last page opens the next tab (%s)" % p.tab)
	vp.queue_free()
	_restore()
	return true


## Owner, 7 Dec 2026 (G-1210): the title's rows fit without scrolling at every size, in English and
## in Tamil, with and without a save; the name sits top right, clear of the rows; CONTINUE is the
## big row; the pause plates never scroll either.
func test_title_and_pause_fit_without_scrolling_in_english_and_tamil() -> bool:
	var was := Tr.mode
	for mode: Tr.Mode in [Tr.Mode.ENGLISH, Tr.Mode.TAMIL]:
		Tr.set_mode(mode)
		for size in SIZES:
			var vp := _viewport(size)
			var title: TitleMenu = TITLE.instantiate()
			title.reduced_motion = true
			vp.add_child(title)
			title.set_credits("© OpenStreetMap contributors", "2026-11-15T00:16:27Z")
			title.set_place("Marina Beach", "Evening · 17:45 · Clear")
			for save: Dictionary in [{"has_save": true, "continue_line": "Stage 3 · ₹2,400 · 2 of 21 stages"}, {"has_save": false, "new_game_line": "Begin in Chennai: Stage 1, Morning walk"}]:
				title.set_save(save)
				title.show_menu()
				await wait_frames(4)
				var what := "%s %s save %s" % [size, mode, save["has_save"]]
				var sc := title.find_child("Scroll", true, false) as TouchScroll
				check(sc.max_scroll() <= 0.5, "%s: the rows need no scrolling (%.0f)" % [what, sc.max_scroll()])
				_check_targets(vp, "%s title" % what)
				var name_rect := (title.find_child("Brand", true, false) as Control).get_global_rect()
				check(name_rect.get_center().x > float(size.x) * 0.5 and name_rect.position.y < float(size.y) * 0.25, "%s: the name is top right %s" % [what, name_rect])
				var credit := (title.find_child("Credit", true, false) as Control).get_global_rect()
				var chip := (title.find_child("Chip", true, false) as Control).get_global_rect()
				for r in title.rows():
					check(not r.get_global_rect().intersects(name_rect), "%s: %s clear of the name" % [what, r.name])
					check(not r.get_global_rect().intersects(credit) and not r.get_global_rect().intersects(chip), "%s: %s clear of the credit and the chip" % [what, r.name])
				var big := title.primary_row()
				for r in title.rows():
					if r != big:
						check(big.size.y >= r.size.y, "%s: the first row is the big one" % what)
			title.queue_free()
			var menu := PauseMenu.new()
			vp.add_child(menu)
			await wait_frames(2)
			menu.open()
			await wait_frames(3)
			_check_targets(vp, "%s %s pause plates" % [size, mode])
			vp.queue_free()
			await wait_frames(1)
	Tr.set_mode(was)
	return true
