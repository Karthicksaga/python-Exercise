extends TestCase
## The railway HUD at the UI sizes phones give it (chennai-game-design §3, as test_ui_layout):
## in the station, ride and cab modes, every visible control inside the screen, every button at
## least 48 tall, no two buttons or the lever overlapping, and the timetable sheet inside.

const SIZES: Array[Vector2i] = [Vector2i(915, 412), Vector2i(915, 458), Vector2i(1098, 412), Vector2i(915, 686)]


func _hud(size: Vector2i) -> Array:
	var vp := SubViewport.new()
	vp.size = size
	root.add_child(vp)
	var hud := RailHud.new()
	vp.add_child(hud)
	return [vp, hud]


func _check(vp: SubViewport, hud: RailHud, what: String) -> void:
	var screen := Rect2(Vector2.ZERO, Vector2(vp.size))
	var solid: Array[Control] = []
	for node in hud.find_children("*", "Control", true, false):
		var c := node as Control
		if not c.is_visible_in_tree() or c == hud.look_area or c is SafeAreaMargin:
			continue
		var rect := c.get_global_rect()
		# Only hidden controls are skipped: everything shown must have a real size (an empty
		# container left visible would be a zero-height box nobody sees).
		if not check(rect.size.x >= 1.0 and rect.size.y >= 1.0, "%s at %s: %s is visible with size %s" % [what, vp.size, c.name, rect.size]):
			continue
		check(screen.encloses(rect.grow(-0.5)), "%s at %s: %s off-screen %s" % [what, vp.size, c.name, rect])
		if c is Button:
			check(rect.size.y >= RailHudStyle.MIN_TARGET, "%s at %s: %s is %d tall" % [what, vp.size, c.name, rect.size.y])
			solid.append(c)
		elif c is NotchLever or c is SpeedDial or c == hud.info:
			solid.append(c)
	for i in solid.size():
		for j in range(i + 1, solid.size()):
			check(not solid[i].get_global_rect().intersects(solid[j].get_global_rect()), "%s at %s: %s overlaps %s" % [what, vp.size, solid[i].name, solid[j].name])


func test_every_mode_fits_every_screen() -> bool:
	for size in SIZES:
		var made := _hud(size)
		var vp := made[0] as SubViewport
		var hud := made[1] as RailHud
		await wait_frames(2)
		hud.set_mode(RailHud.STATION)
		hud.set_info("Chennai Egmore station", "சென்னை எழும்பூர்", "Next train: Tambaram, 3 min")
		hud.set_offers(false, false, true)
		await wait_frames(2)
		_check(vp, hud, "station")
		hud.set_mode(RailHud.RIDE)
		hud.set_info("Train to Tambaram", "சேத்துப்பட்டு", "Next: Chetpet")
		hud.set_offers(true, false, false)
		await wait_frames(2)
		_check(vp, hud, "ride")
		hud.set_mode(RailHud.CAB)
		hud.set_info("Chetpet · to Tambaram", "சேத்துப்பட்டு", "820 m to the stop mark")
		hud.set_cab(54.0, 60.0, 6, false, "yellow", 160)
		hud.set_offers(false, true, false)
		await wait_frames(2)
		_check(vp, hud, "cab")
		hud.show_timetable("Timetable", PackedStringArray(["08:41   PF 1   Tambaram   3 min"]), [[PackedVector2Array([Vector2(0, 0), Vector2(1000, 2000)]), Color.ORANGE]] as Array[Array], [[Vector2(0, 0), "A"]] as Array[Array], Vector2(10, 10), "© OpenStreetMap contributors")
		await wait_frames(2)
		check(Rect2(Vector2.ZERO, Vector2(vp.size)).encloses(hud.sheet.get_global_rect()), "timetable inside at %s" % size)
		check(hud.close_sheet.get_global_rect().size.y >= RailHudStyle.MIN_TARGET, "CLOSE big enough")
		vp.queue_free()
	return true


## The toast (G-623) in every mode: right of the mission HUD's left column (16 + 330 wide), left of
## the corner map's place and the cab's score and signal lines (300 from the right edge), on screen.
func test_the_toast_keeps_between_the_mission_column_and_the_right_block() -> bool:
	for size in SIZES:
		var made := _hud(size)
		var vp := made[0] as SubViewport
		var hud := made[1] as RailHud
		await wait_frames(2)
		for mode: StringName in [RailHud.STATION, RailHud.RIDE, RailHud.CAB]:
			hud.set_mode(mode)
			if mode == RailHud.CAB:
				hud.set_cab(54.0, 40.0, 0, true, "red", 100)
			hud.show_toast("You are driving to Tambaram. Raise the lever when the doors close; stop at the red STOP board. Keep HOLD pressed while moving.", 5.0)
			await wait_frames(3)
			var rect := hud.toast.get_global_rect()
			check(rect.position.x >= 16.0 + 330.0, "%s at %s: the toast %s starts right of the mission column" % [mode, size, rect])
			check(rect.end.x <= float(size.x) - 300.0, "%s at %s: the toast %s ends left of the right block" % [mode, size, rect])
			check(Rect2(Vector2.ZERO, Vector2(vp.size)).encloses(rect), "%s at %s: the toast %s on screen" % [mode, size, rect])
			if mode == RailHud.CAB:
				check(not rect.intersects(hud.score.get_global_rect()) and not rect.intersects(hud.signal_chip.get_global_rect()), "cab at %s: the toast %s clear of the score %s and signal %s lines" % [size, rect, hud.score.get_global_rect(), hud.signal_chip.get_global_rect()])
				check(not rect.intersects(hud.dial.get_global_rect()), "cab at %s: the toast clear of the dial" % size)
		vp.queue_free()
	return true


## The detail line (G-563) at a station and riding: inside the screen, clear of every button, in
## English and in Both (two lines).
func test_the_detail_line_fits_with_the_buttons() -> bool:
	var station := "2 platforms · PF 1: 4 min · Tambaram 17:42 (38 min)"
	var riding := "Kodambakkam: 2 min · Tambaram 17:42 (31 min)"
	for size in SIZES:
		var made := _hud(size)
		var vp := made[0] as SubViewport
		var hud := made[1] as RailHud
		await wait_frames(2)
		hud.set_mode(RailHud.STATION)
		hud.set_info("Chennai Egmore station", "சென்னை எழும்பூர்", "Next train: Tambaram, 4 min")
		hud.set_details(station)
		hud.set_offers(false, false, true)
		await wait_frames(2)
		check(hud.info_more.is_visible_in_tree() and hud.info_more.text == station, "details shown at %s" % size)
		_check(vp, hud, "station details")
		hud.set_mode(RailHud.RIDE)
		hud.set_info("Train to Tambaram", "கோடம்பாக்கம்", "Next: Kodambakkam")
		# A fallback font's glyphs are wider than the shipped one's (CI's runner has other system fonts):
		# the details must wrap inside their room however long the line comes out.
		hud.set_details("%s\n%s" % ["கோடம்பாக்கம்: 2 நிமிடம் · தாம்பரம் 17:42 (31 நிமி) · " + "கோடம்பாக்கம் ".repeat(4), riding + " " + riding])
		hud.set_offers(true, false, false)
		# Wrapped text settles over a few frames (the label's minimum height follows its width), more
		# on a slow runner: the layout is what is checked, not how fast it gets there.
		await wait_frames(6)
		_check(vp, hud, "ride details")
		hud.set_details("")
		await wait_frames(1)
		check(not hud.info_more.visible, "no empty detail line at %s" % size)
		vp.queue_free()
	return true


## The map credit's plate sits bottom right over every HUD; the cab's buttons stand above it (G-455).
func test_the_cab_buttons_clear_the_map_credit() -> bool:
	for size in SIZES:
		var made := _hud(size)
		var vp := made[0] as SubViewport
		var hud := made[1] as RailHud
		var plate: DebugHud = preload("res://src/ui/debug_hud/debug_hud.tscn").instantiate()
		plate.settings = DebugSettings.new()
		plate.settings.path = "user://layout-test-debug.json"
		vp.add_child(plate)
		hud.set_mode(RailHud.CAB)
		hud.set_offers(false, true, false)
		await wait_frames(3)
		var credit := (plate.find_child("Credit", true, false) as Control).get_parent() as Control
		check(credit.is_visible_in_tree() and credit.get_global_rect().size.x > 20.0, "%s: the credit shows" % size)
		for b in hud.visible_buttons():
			check(not b.get_global_rect().intersects(credit.get_global_rect()), "%s: %s does not cover the map credit %s" % [size, b.name, credit.get_global_rect()])
		vp.queue_free()
		await wait_frames(1)
	return true


func test_the_lever_snaps_to_notches_by_touch() -> bool:
	var made := _hud(Vector2i(915, 412))
	var hud := made[1] as RailHud
	hud.set_mode(RailHud.CAB)
	await wait_frames(2)
	var got: Array[int] = []
	hud.notch_changed.connect(func(i: int) -> void: got.append(i))
	for target: int in [8, 0, 4, 6]:
		var e := InputEventScreenTouch.new()
		e.pressed = true
		e.position = hud.lever.notch_point(target)
		hud.lever._gui_input(e)
	assert_eq(got, [8, 0, 4, 6] as Array[int], "each tap picks its notch")
	assert_eq(hud.lever.labels[hud.lever.notch], "P2", "the knob shows P2")
	return true


func test_the_vigilance_handle_shows_in_the_cab_only_and_reports_a_hold() -> bool:
	var made := _hud(Vector2i(915, 412))
	var hud := made[1] as RailHud
	hud.set_mode(RailHud.STATION)
	await wait_frames(2)
	assert_false(hud.handle.is_visible_in_tree(), "no handle in the station")
	hud.set_mode(RailHud.CAB)
	await wait_frames(2)
	assert_true(hud.handle.is_visible_in_tree(), "the handle shows in the cab")
	assert_true(hud.handle.get_global_rect().size.y >= RailHudStyle.MIN_TARGET and hud.handle.get_global_rect().size.x >= RailHudStyle.MIN_TARGET * 2.0, "big enough to hold with a thumb")
	assert_false(hud.handle_held(), "not held at first")
	# A finger (index 1, while another one is on the lever) holds it.
	var down := InputEventScreenTouch.new()
	down.index = 1
	down.pressed = true
	down.position = hud.handle.size / 2.0
	hud.handle._gui_input(down)
	assert_true(hud.handle_held(), "held by a second finger")
	var up := InputEventScreenTouch.new()
	up.index = 1
	up.pressed = false
	hud.handle._gui_input(up)
	assert_false(hud.handle_held(), "let go")
	hud.set_vigilance(3.2, false, false)
	assert_eq(hud.handle.text, "HOLD 4", "the countdown shows in the last five seconds")
	hud.set_vigilance(0.0, true, false)
	assert_eq(hud.handle.text, "HOLD!", "the warning")
	hud.set_vigilance(0.0, false, true)
	assert_eq(hud.handle.text, "BRAKING", "the penalty brake")
	hud.set_vigilance(9.0, false, false)
	assert_eq(hud.handle.text, "HOLD", "calm again")
	return true
