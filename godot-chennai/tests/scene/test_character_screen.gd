extends TestCase
## CHARACTER (G-1083) at the sizes the game runs at (chennai-game-design §3): 915x412 (a phone),
## 1830x824 (twice that), 640x320 (the worst case, drawn unscaled here) and 915x458 (a 640x320 screen
## scaled by the project's stretch), in English and in Tamil. Every visible control inside the
## screen, every button at least 48 tall, no two buttons overlapping outside the scrolling grid, the
## preview a real area, the confirm button and BACK reachable, something focused; then the screen's
## behaviour: picking, colours, locked in a vehicle, BACK, and the title's and pause menu's ways in.

const SIZES: Array[Vector2i] = [Vector2i(915, 412), Vector2i(1830, 824), Vector2i(640, 320), Vector2i(915, 458)]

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


func _items() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for c in PlayerCast.load_cast().choices:
		out.append({"id": c.id, "name_key": c.name_key, "role_key": c.role_key, "desc_key": c.desc_key, "years": c.years})
	return out


func _screen(vp: SubViewport) -> CharacterScreen:
	var s := CharacterScreen.new()
	s.reduced_motion = true
	vp.add_child(s)
	s.setup(_items(), PlayerCast.TINTS.size())
	return s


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
		check(screen.encloses(rect.grow(-0.5)), "%s at %s: %s off-screen %s" % [what, vp.size, c.name, rect])
		if c is Button:
			check(full.size.y >= UiTheme.MIN_TARGET - 0.5, "%s at %s: %s is %d tall" % [what, vp.size, c.name, full.size.y])
			if p == null:
				buttons.append(c)
	for i in buttons.size():
		for j in range(i + 1, buttons.size()):
			check(not buttons[i].get_global_rect().intersects(buttons[j].get_global_rect()), "%s at %s: %s overlaps %s" % [what, vp.size, buttons[i].name, buttons[j].name])


func test_the_screen_fits_every_size_in_english_and_tamil() -> bool:
	for mode: Tr.Mode in [Tr.Mode.ENGLISH, Tr.Mode.TAMIL]:
		Tr.set_mode(mode)
		for size in SIZES:
			var vp := _viewport(size)
			var s := _screen(vp)
			for lock: String in ["", "char.lock.vehicle"]:
				s.open("homemaker", 2, "char.start", lock)
				await wait_frames(3)
				var what := "character %s lock=%s" % [mode, lock]
				_check_fit(vp, what)
				var preview := s.find_child("Preview", true, false) as Control
				check(preview.size.x >= 110.0 and preview.size.y >= 70.0, "%s at %s: the preview has room %s" % [what, size, preview.size])
				var confirm := s.confirm_button()
				check(confirm.is_visible_in_tree() and Rect2(Vector2.ZERO, Vector2(size)).encloses(confirm.get_global_rect()), "%s at %s: the confirm button is on screen" % [what, size])
				check(vp.gui_get_focus_owner() != null, "%s at %s: something has the focus" % [what, size])
				check(s.card("homemaker").button_pressed, "%s at %s: the current character is picked" % [what, size])
				var tints := s.find_children("Tint*", "Button", true, false)
				assert_eq(tints.size(), PlayerCast.TINTS.size(), "a swatch per colour set")
				# Cards side by side do not overlap each other.
				var grid := s.find_child("Grid", true, false) as GridContainer
				check(grid.columns >= 1, "%s at %s: %d columns" % [what, size, grid.columns])
				var cards := grid.get_children()
				for k in mini(cards.size() - 1, 8):
					var a := (cards[k] as Control).get_global_rect()
					var b := (cards[k + 1] as Control).get_global_rect()
					check(not a.intersects(b.grow(-0.5)), "%s at %s: cards %d and %d overlap" % [what, size, k, k + 1])
					check(a.size.y >= UiTheme.MIN_TARGET, "%s at %s: a card is %d tall" % [what, size, a.size.y])
				s.hide_screen()
			vp.queue_free()
			await wait_frames(1)
	return _done()


func test_picking_colours_lock_and_back() -> bool:
	var vp := _viewport(Vector2i(915, 412))
	var s := _screen(vp)
	var log: Array[String] = []
	s.selected.connect(func(id: String) -> void: log.append("sel:" + id))
	s.tint_changed.connect(func(t: int) -> void: log.append("tint:%d" % t))
	s.chosen.connect(func(id: String, t: int) -> void: log.append("chose:%s:%d" % [id, t]))
	s.closed.connect(func() -> void: log.append("closed"))
	s.open(PlayerCast.HERO, 0, "char.choose")
	await wait_frames(2)
	check(vp.disable_3d, "the 3D view behind is off while the screen is open")
	check(vp.gui_get_focus_owner() == s.card(PlayerCast.HERO), "the current card has the focus")
	s.card("nurse").pressed.emit()
	check(vp.gui_get_focus_owner() == s.card("nurse"), "the focus frame follows the pick: one lit card")
	(s.find_child("Tint3", true, false) as Button).pressed.emit()
	s.confirm()
	assert_eq(log, ["sel:hero", "sel:nurse", "tint:3", "chose:nurse:3"], "pick, colour, choose")
	log.clear()
	s.open("nurse", 3, "char.choose", "char.lock.vehicle")
	await wait_frames(2)
	check(s.confirm_button().disabled, "locked: the confirm button is off")
	s.confirm()
	check(not log.has("chose:nurse:3"), "locked: nothing is chosen")
	var note := s.find_child("Note", true, false) as Label
	check(note.is_visible_in_tree() and note.text == Tr.t("char.lock.vehicle"), "locked: it says why")
	check(s.go_back(), "Back closes it")
	check(log.has("closed") and not s.is_open(), "closed without choosing")
	check(not vp.disable_3d, "the 3D view behind comes back")
	check(not s.go_back(), "Back when closed goes on up")
	vp.queue_free()
	return true


func test_the_title_new_game_goes_through_character_first() -> bool:
	var t: TitleMenu = (load("res://src/ui/title_menu/title_menu.tscn") as PackedScene).instantiate()
	t.reduced_motion = true
	root.add_child(t)
	t.set_save({"has_save": false})
	var log: Array[String] = []
	t.play_requested.connect(func() -> void: log.append("play"))
	t.new_game_requested.connect(func() -> void: log.append("new"))
	t.character_requested.connect(func() -> void: log.append("character"))
	t.row("NEW GAME").pressed.emit()
	assert_eq(log, ["new", "play"], "without the step NEW GAME starts at once")
	log.clear()
	t.pick_character_on_new_game = true
	t.row("NEW GAME").pressed.emit()
	assert_eq(log, ["character"], "with it, NEW GAME asks for CHARACTER and does not start yet")
	t.start_new_game()
	assert_eq(log, ["character", "new", "play"], "START: forget the save, then play")
	t.queue_free()
	return true


func test_the_pause_menu_has_a_character_plate() -> bool:
	for size: Vector2i in [Vector2i(915, 412), Vector2i(640, 320), Vector2i(1830, 824)]:
		var vp := _viewport(size)
		var menu := PauseMenu.new()
		vp.add_child(menu)
		var asked := [0]
		menu.character_requested.connect(func() -> void: asked[0] = int(asked[0]) + 1)
		menu.open()
		await wait_frames(3)
		var plate := menu.find_child("Character", true, false) as Button
		check(plate != null and plate.is_visible_in_tree(), "%s: the CHARACTER plate shows" % size)
		_check_fit(vp, "pause plates")
		plate.pressed.emit()
		assert_eq(int(asked[0]), 1, "%s: it asks for CHARACTER" % size)
		vp.queue_free()
		await wait_frames(1)
	return true
