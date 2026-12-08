extends TestCase
## The phone dialer (G-941) and the pause menu's cheat rows at the sizes the game runs at: 915x412
## (a phone) and 1830x824 (twice that), hints off and on, in English and in Tamil. Every visible
## control inside the screen, every button at least 48 tall, no two buttons overlapping, and
## the keypad reachable (twelve digit keys, CALL, DEL, HOME, HANG UP), and the HOME page (G-1453) fits too.

const SIZES: Array[Vector2i] = [Vector2i(915, 412), Vector2i(1830, 824), Vector2i(915, 458), Vector2i(1098, 412)]
const SAVE := "user://test-cheats-layout.json"

var _mode: Tr.Mode = Tr.Mode.ENGLISH


func before_each() -> void:
	_mode = Tr.mode


func _done() -> bool:
	Tr.set_mode(_mode)
	return true


func _viewport(size: Vector2i) -> SubViewport:
	var vp := SubViewport.new()
	vp.size = size
	vp.gui_disable_input = false
	root.add_child(vp)
	return vp


func _check_fit(vp: SubViewport, what: String) -> void:
	var screen := Rect2(Vector2.ZERO, Vector2(vp.size))
	var buttons: Array[Control] = []
	for node in vp.find_children("*", "Control", true, false):
		var c := node as Control
		if not c.is_visible_in_tree():
			continue
		var full := c.get_global_rect()
		var rect := full
		var p := c.get_parent()
		while p != null and not (p is ScrollContainer):
			p = p.get_parent()
		if p != null:
			rect = rect.intersection((p as ScrollContainer).get_global_rect())
			if not rect.has_area():
				continue
		check(screen.encloses(rect), "%s at %s: %s off-screen %s" % [what, vp.size, c.name, rect])
		if c is Button:
			check(full.size.y >= UiTheme.MIN_TARGET - 0.5, "%s at %s: %s is %d tall" % [what, vp.size, c.name, full.size.y])
			if p == null:
				buttons.append(c)
	for i in buttons.size():
		for j in range(i + 1, buttons.size()):
			check(not buttons[i].get_global_rect().intersects(buttons[j].get_global_rect()), "%s at %s: %s overlaps %s" % [what, vp.size, buttons[i].name, buttons[j].name])


func _dialer(vp: SubViewport, hints: bool) -> PhoneDialer:
	var st := CheatState.new()
	st.path = SAVE
	st.hints = hints
	var d := PhoneDialer.new()
	d.setup(CheatRunner.new(null, st))
	vp.add_child(d)
	return d


func test_the_dialer_fits_every_size() -> bool:
	for mode: Tr.Mode in [Tr.Mode.ENGLISH, Tr.Mode.TAMIL]:
		Tr.set_mode(mode)
		for size in SIZES:
			for hints: bool in [false, true]:
				var vp := _viewport(size)
				var d := _dialer(vp, hints)
				d.open()
				await wait_frames(3)
				_check_fit(vp, "dialer hints=%s %s" % [hints, mode])
				d.set_dialed("1-555-0100")
				await wait_frames(2)
				_check_fit(vp, "dialer dialled hints=%s %s" % [hints, mode])
				assert_eq(d.hints_visible(), hints, "hints show only when switched on")
				for k: String in ["1", "5", "0", "Star", "Hash", "9"]:
					check(vp.find_child("Key" + k, true, false) != null, "key %s exists" % k)
				for n: String in ["Call", "Delete", "HangUp", "Home"]:
					check(vp.find_child(n, true, false) != null, "%s exists" % n)
				# The home screen (G-1453) in the keypad's place, with a long money line.
				d.show_home()
				d.set_info(Tr.line("phone.money", ["1,23,45,678"]), "%s · %s" % ["23:59", Tr.line("phone.weather_rain")])
				await wait_frames(3)
				_check_fit(vp, "dialer home hints=%s %s" % [hints, mode])
				check(d.is_home() and not d.hints_visible(), "the home screen hides the hints")
				for id: String in d.apps:
					check(d.apps[id].is_visible_in_tree(), "app %s is shown" % id)
				vp.queue_free()
				await wait_frames(1)
	return _done()


func test_the_pause_menu_rows_for_cheats_fit() -> bool:
	for size in SIZES:
		var vp := _viewport(size)
		var menu := PauseMenu.new()
		vp.add_child(menu)
		var st := CheatState.new()
		st.path = SAVE
		var master := func() -> String: return Tr.t("cheat.toggle", [Tr.t("cheat.on" if st.enabled else "cheat.off")])
		menu.add_setting(&"PhoneDialer", func() -> String: return Tr.t("cheat.row", [Tr.t("cheat.row_open")]), func() -> void: pass)
		menu.add_setting(&"CheatsEnabled", master, func() -> void: pass)
		menu.add_setting(&"CheatHints", func() -> String: return Tr.t("cheat.hints", [Tr.t("cheat.off")]), func() -> void: pass)
		menu.open()
		menu.show_settings()
		await wait_frames(3)
		_check_fit(vp, "pause settings")
		for id: StringName in [&"PhoneDialer", &"CheatsEnabled", &"CheatHints"]:
			var b := menu.setting_button(id)
			check(b != null and b.is_visible_in_tree(), "%s row is on the Game tab" % id)
		vp.queue_free()
		await wait_frames(1)
	return _done()
