extends TestCase
## The KNOCKED OUT and BUSTED panels and the wake-up's line (G-1170) at the sizes the game runs at:
## 915x412 (a phone), 1830x824 (twice that) and 640x320 (the worst case), in English and in Tamil.
## Every visible control inside the screen, every button at least 48 tall, no two buttons
## overlapping, and the title, the panel and the buttons apart from each other.

const SIZES: Array[Vector2i] = [Vector2i(915, 412), Vector2i(1830, 824), Vector2i(640, 320)]

var _mode: Tr.Mode = Tr.Mode.ENGLISH


func before_each() -> void:
	_mode = Tr.mode


func _done() -> bool:
	Tr.set_mode(_mode)
	return true


func _viewport(size: Vector2i) -> SubViewport:
	var vp := SubViewport.new()
	vp.size = size
	root.add_child(vp)
	return vp


func _check_fit(vp: SubViewport, what: String) -> void:
	var screen := Rect2(Vector2.ZERO, Vector2(vp.size))
	var buttons: Array[Control] = []
	for node in vp.find_children("*", "Control", true, false):
		var c := node as Control
		if not c.is_visible_in_tree() or c is VignetteRing or c.name == "Root" or c.name == "Backdrop":
			continue
		var rect := c.get_global_rect()
		# A plate's slant leans its drawn box a few units past the rect on purpose (UiTheme.fit_slant).
		check(screen.grow(0.5).encloses(rect), "%s at %s: %s off-screen %s" % [what, vp.size, c.name, rect])
		if c is Button:
			check(rect.size.y >= UiTheme.MIN_TARGET - 0.5, "%s at %s: %s is %d tall" % [what, vp.size, c.name, rect.size.y])
			buttons.append(c)
		if c is Label and (c as Label).text != "":
			var px := (c as Label).get_theme_font_size("font_size")
			check(px >= 12, "%s at %s: %s text %d px (at least 12)" % [what, vp.size, c.name, px])
	for i in buttons.size():
		for j in range(i + 1, buttons.size()):
			check(not buttons[i].get_global_rect().intersects(buttons[j].get_global_rect()), "%s at %s: %s overlaps %s" % [what, vp.size, buttons[i].name, buttons[j].name])


func _apart(a: Control, b: Control, what: String) -> void:
	check(not a.get_global_rect().intersects(b.get_global_rect()), "%s: %s clear of %s (%s, %s)" % [what, a.name, b.name, a.get_global_rect(), b.get_global_rect()])


func test_the_knocked_out_panel_fits_every_size() -> bool:
	# KNOCKED OUT and, for a drowning, DROWNED (G-2453): the longer Tamil title must fit too.
	for key: String in ["ko.title", "ko.title_drowned"]:
		for mode: Tr.Mode in [Tr.Mode.ENGLISH, Tr.Mode.TAMIL]:
			await _knocked_out_fits(key, mode)
	return _done()


func _knocked_out_fits(key: String, mode: Tr.Mode) -> void:
	Tr.set_mode(mode)
	for size in SIZES:
		var vp := _viewport(size)
		var s := KnockedOutScreen.new()
		vp.add_child(s)
		await wait_frames(1)
		s.set_title(key)
		s.fall()
		await wait_frames(2)
		s.show_panel(Tr.t("ko.hospital_at", ["Thousand Lights"]), Tr.t("ko.bill_amount", ["100"]), Tr.t("ko.keep_list"), true)
		# The buttons' pop has ended (they are measured at their resting size).
		await wait_until(func() -> bool: return s.load_button.scale.is_equal_approx(Vector2.ONE) and s.wake_button.scale.is_equal_approx(Vector2.ONE), 600)
		await wait_frames(2)
		var what := "%s %s" % [key, mode]
		_check_fit(vp, what)
		assert_true(s.wake_button.is_visible_in_tree() and s.load_button.is_visible_in_tree(), "%s at %s: both buttons" % [what, size])
		assert_true(s.wake_button.has_focus(), "%s at %s: WAKE UP has the focus (A / Enter)" % [what, size])
		_apart(s.subtitle, s.panel, "%s at %s" % [what, size])
		_apart(s.panel, s.wake_button, "%s at %s" % [what, size])
		s.set_waiting(true)
		await wait_frames(2)
		_check_fit(vp, what + " waiting")
		assert_true(s.wake_button.disabled, "waiting: WAKE UP waits")
		vp.queue_free()


func test_load_save_is_only_there_when_a_saves_screen_is() -> bool:
	var vp := _viewport(SIZES[0])
	var s := KnockedOutScreen.new()
	vp.add_child(s)
	await wait_frames(1)
	s.show_panel("x", "₹100", "y", false)
	await wait_frames(2)
	assert_false(s.load_button.is_visible_in_tree(), "no placeholder button (chennai-game-design §3)")
	assert_true(s.wake_button.is_visible_in_tree(), "WAKE UP")
	return true


func test_the_busted_panel_fits_every_size() -> bool:
	for mode: Tr.Mode in [Tr.Mode.ENGLISH, Tr.Mode.TAMIL]:
		Tr.set_mode(mode)
		for size in SIZES:
			var vp := _viewport(size)
			var s := BustedScreen.new()
			vp.add_child(s)
			await wait_frames(1)
			s.show_busted(5, Tr.t("ko.bill_amount", ["2,500"]), Tr.t("busted.station_at", ["Anna Nagar"]))
			# BUSTED has slammed in and WALK OUT popped (measured at rest).
			await wait_until(func() -> bool: return s.title.scale.is_equal_approx(Vector2.ONE) and s.walk_button.scale.is_equal_approx(Vector2.ONE), 600)
			await wait_frames(2)
			var what := "busted %s" % mode
			_check_fit(vp, what)
			assert_true(s.walk_button.has_focus(), "%s at %s: WALK OUT has the focus" % [what, size])
			_apart(s.subtitle, s.panel, "%s at %s" % [what, size])
			_apart(s.panel, s.release_label, "%s at %s" % [what, size])
			_apart(s.release_label, s.walk_button, "%s at %s" % [what, size])
			vp.queue_free()
	return _done()


func test_the_wake_up_line_fits() -> bool:
	for size in SIZES:
		var vp := _viewport(size)
		var w := WakeOverlay.new()
		vp.add_child(w)
		await wait_frames(1)
		w.hold_black(Tr.t("ko.waking"))
		await wait_frames(2)
		_check_fit(vp, "wake")
		assert_true(w.ring.is_closed(), "black while holding")
		vp.queue_free()
	return true


func test_reduced_motion_shows_everything_at_once() -> bool:
	var vp := _viewport(SIZES[0])
	var b := BustedScreen.new()
	b.reduced_motion = true
	vp.add_child(b)
	await wait_frames(1)
	b.show_busted(2, "₹1,000", "x")
	await wait_frames(1)
	assert_near(b.title.scale.x, 1.0, 0.001, "no slam")
	assert_near(b.backdrop.color.a, BustedScreen.BACKDROP_ALPHA, 0.001, "no white flash")
	for seg in b.bar_segments:
		assert_near(seg.modulate.a, 1.0, 0.001, "the light bar lit solid")
	var k := KnockedOutScreen.new()
	k.reduced_motion = true
	vp.add_child(k)
	await wait_frames(1)
	k.fall()
	await wait_frames(1)
	assert_near(k.title.get_parent_control().modulate.a, 1.0, 0.001, "the title is there at once")
	return true
