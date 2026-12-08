extends TestCase
## SAVES (G-1163) at the sizes the game runs at (chennai-game-design §3): 915x412, 1830x824, 640x320
## (drawn unscaled, the worst case) and 915x458 (a 640x320 screen under the project's stretch), in
## English and Tamil, from the title and from the pause menu, with an autosave, a used slot, a
## damaged slot and an empty one. Every visible control inside the screen (cards inside the
## scroll's view), every button at least 48 tall with its whole text (none clipped), no two buttons
## overlapping, LOAD across the card and OVERWRITE and DELETE half each, something focused. Then the
## behaviour: what each mode offers, DELETE asking twice, LOAD writing the live save and emitting
## `game_loaded`, NEW GAME, SAVE from the pause menu, toasts, Back.

const SIZES: Array[Vector2i] = [Vector2i(915, 412), Vector2i(1830, 824), Vector2i(640, 320), Vector2i(915, 458)]
const LIVE := "user://test-saves-screen-live.json"
const DIR := "user://test-saves-screen"

var _mode: Tr.Mode = Tr.Mode.ENGLISH


func before_each() -> void:
	_mode = Tr.mode
	SaveSlots.wait_idle()
	SaveSlots.live_state = Callable()
	SaveSlots.capture = Callable()
	for p: String in [LIVE, LIVE + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	var d := DirAccess.open(DIR)
	if d != null:
		for f in d.get_files():
			DirAccess.remove_absolute("%s/%s" % [DIR, f])


func _done() -> bool:
	Tr.set_mode(_mode)
	SaveSlots.wait_idle()
	return true


func _write_live(money: int, place_done: Array = ["morning-walk"]) -> void:
	var f := FileAccess.open(LIVE, FileAccess.WRITE)
	f.store_string(JSON.stringify({"cow-progress-v1": {"completed": place_done, "money": money}, "madras-play-v1": {"seconds": 11520.0}, "cow-sound-v1": "on"}))
	f.close()


## An autosave and slot 1 with thumbnails, slot 2 damaged, slot 3 empty.
func _fill() -> SaveSlots:
	var s := SaveSlots.new(LIVE, SaveBackend.new(DIR))
	_write_live(12450)
	var img := Image.create(915, 412, false, Image.FORMAT_RGB8)
	img.fill(Color(0.85, 0.55, 0.3))
	var jpg := SaveSlots.encode_thumbnail(img)
	s.save_to(0, {}, {"place": "Anna Nagar", "reason": "job"}, jpg)
	s.save_to(1, {}, {"place": "Marina Beach, a very long place name to test the ellipsis"}, jpg)
	var f := FileAccess.open(s.backend.path_of("slot_2.json"), FileAccess.WRITE)
	f.store_string("{broken")
	f.close()
	return s


func _viewport(size: Vector2i) -> SubViewport:
	var vp := SubViewport.new()
	vp.size = size
	vp.gui_disable_input = false
	root.add_child(vp)
	return vp


func _screen(vp: SubViewport, slots: SaveSlots) -> SavesScreen:
	var s := SavesScreen.new()
	s.slots = slots
	s.now_unix = Time.get_unix_time_from_system() + 120.0
	vp.add_child(s)
	return s


func _check_fit(vp: SubViewport, what: String) -> void:
	var screen := Rect2(Vector2.ZERO, Vector2(vp.size))
	var buttons: Array[Button] = []
	var view: Rect2 = Rect2()
	for node in vp.find_children("*", "Control", true, false):
		var c := node as Control
		if not c.is_visible_in_tree():
			continue
		var rect := c.get_global_rect()
		var p := c.get_parent()
		while p != null and not (p is ScrollContainer):
			p = p.get_parent()
		if p != null:
			view = (p as ScrollContainer).get_global_rect()
			rect = rect.intersection(view)
			if not rect.has_area():
				continue
		check(screen.encloses(rect.grow(-0.5)), "%s at %s: %s off-screen %s" % [what, vp.size, c.name, rect])
		# The stage, money, play time and "when" lines show whole (wrapped, never cut off by "…").
		if c is Label and (c.name == &"Line1" or c.name == &"Line2"):
			var l := c as Label
			check(l.get_line_count() <= l.max_lines_visible, "%s at %s: '%s' needs %d lines, shows %d" % [what, vp.size, l.text, l.get_line_count(), l.max_lines_visible])
		if c is Button:
			var b := c as Button
			check(b.size.y >= UiTheme.MIN_TARGET - 0.5, "%s at %s: %s is %d tall" % [what, vp.size, b.name, b.size.y])
			# The whole text shows: the button is at least as wide as its text needs.
			var need := b.get_theme_font(&"font").get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, b.get_theme_font_size(&"font_size")).x
			check(b.size.x + 0.5 >= need + 8.0, "%s at %s: %s text '%s' is clipped (%d < %d)" % [what, vp.size, b.name, b.text, b.size.x, need])
			buttons.append(b)
	for i in buttons.size():
		for j in range(i + 1, buttons.size()):
			check(not buttons[i].get_global_rect().intersects(buttons[j].get_global_rect()), "%s at %s: %s overlaps %s" % [what, vp.size, buttons[i].name, buttons[j].name])


func test_the_screen_fits_every_size_in_both_languages_and_modes() -> bool:
	var slots := _fill()
	for lang: Tr.Mode in [Tr.Mode.ENGLISH, Tr.Mode.TAMIL]:
		Tr.set_mode(lang)
		for size in SIZES:
			var vp := _viewport(size)
			var s := _screen(vp, slots)
			for how: StringName in [SavesScreen.MODE_TITLE, SavesScreen.MODE_PAUSE]:
				s.open(how)
				await wait_frames(3)
				var what := "saves %s %s" % [lang, how]
				_check_fit(vp, what)
				check(vp.gui_get_focus_owner() != null, "%s at %s: something has the focus" % [what, size])
				# LOAD across the card, OVERWRITE and DELETE half each, side by side.
				var ld := s.card_primary(1)
				var over := s.card_overwrite(1)
				var del := s.card_delete(1)
				var card := ld.get_parent().get_parent().get_parent().get_parent() as Control
				check(ld.size.x >= card.size.x - 2.0 * SavesScreen.PAD - 1.0, "%s at %s: LOAD spans the card (%d of %d)" % [what, size, ld.size.x, card.size.x])
				if how == SavesScreen.MODE_PAUSE:
					check(over.visible and del.visible, "%s: OVERWRITE and DELETE from the pause menu" % what)
					check(absf(over.size.x - del.size.x) <= 1.0, "%s at %s: OVERWRITE and DELETE the same width (%d, %d)" % [what, size, over.size.x, del.size.x])
					check(absf(over.global_position.y - del.global_position.y) < 0.5, "%s: side by side" % what)
				else:
					check(not over.visible and del.visible, "%s: no OVERWRITE from the title" % what)
				check(card.size.x >= SavesScreen.CARD_MIN_W - 0.5, "%s at %s: a card is %d wide" % [what, size, card.size.x])
				# The game never shows 640x320 unscaled (the stretch makes it 915x458): at every size the
				# game lays out, all four cards are on screen at once, nothing scrolls.
				if size != Vector2i(640, 320):
					var scroll := s.find_child("Scroll", true, false) as TouchScroll
					check(scroll.max_scroll() <= 0.5, "%s at %s: no scrolling (max %d)" % [what, size, scroll.max_scroll()])
					check((s.find_child("Grid", true, false) as GridContainer).columns == 4, "%s at %s: four cards in a row" % [what, size])
				s.close()
			vp.queue_free()
			await wait_frames(1)
	return _done()


func test_what_each_mode_offers_on_each_card() -> bool:
	var slots := _fill()
	var vp := _viewport(Vector2i(915, 412))
	var s := _screen(vp, slots)
	s.open(SavesScreen.MODE_TITLE)
	await wait_frames(2)
	assert_eq(s.card_primary(0).text, Tr.line("saves.load"), "autosave: LOAD")
	check(not s.card_overwrite(0).visible and not s.card_delete(0).visible, "the autosave is only loaded")
	assert_contains(s.card_text(0), "Anna Nagar", "its place")
	assert_contains(s.card_text(0), "12,450", "its money")
	assert_contains(s.card_text(0), Tr.line("saves.hours_minutes", [3, "12"]), "its play time")
	assert_contains(s.card_text(0), Tr.line("saves.minutes_ago", [2]), "when")
	check(not s.card_primary(2).visible, "damaged: nothing to load")
	assert_contains(s.card_text(2), Tr.line("saves.damaged"), "damaged says so")
	check(s.card_delete(2).visible, "a damaged slot can be deleted")
	assert_eq(s.card_primary(3).text, Tr.line("saves.new_game"), "empty from the title: NEW GAME")
	check(vp.gui_get_focus_owner() == s.card_primary(1) or vp.gui_get_focus_owner() == s.card_primary(0), "a LOAD has the focus")
	s.open(SavesScreen.MODE_PAUSE)
	await wait_frames(2)
	assert_eq(s.card_primary(3).text, Tr.line("saves.save_here"), "empty from the pause menu: SAVE HERE")
	check(s.card_overwrite(1).visible and s.card_overwrite(2).visible, "OVERWRITE on used and damaged slots")
	check(not s.card_overwrite(0).visible, "never over the autosave by hand")
	return _done()


func test_delete_asks_twice_and_back_disarms_first() -> bool:
	var slots := _fill()
	var vp := _viewport(Vector2i(915, 412))
	var s := _screen(vp, slots)
	var closed := [0]
	s.closed.connect(func() -> void: closed[0] += 1)
	s.open(SavesScreen.MODE_TITLE)
	await wait_frames(2)
	s.card_delete(1).pressed.emit()
	assert_eq(s.card_delete(1).text, Tr.line("saves.sure"), "first press: SURE?")
	assert_eq(str(slots.info(1)["state"]), "ok", "nothing deleted yet")
	check(s.go_back(), "Back is handled")
	assert_eq(s.card_delete(1).text, Tr.line("saves.delete"), "Back disarms")
	check(s.is_open(), "and keeps the screen open")
	assert_eq(closed[0], 0, "not closed")
	s.card_delete(1).pressed.emit()
	s.card_primary(0).pressed.emit()  # another button disarms as well (and loads the autosave)
	assert_eq(str(slots.info(1)["state"]), "ok", "a press elsewhere did not delete")
	s.card_delete(1).pressed.emit()
	s.card_delete(1).pressed.emit()
	assert_eq(str(slots.info(1)["state"]), "empty", "second press deletes")
	assert_eq(s.toast_text(), Tr.line("saves.toast_deleted", [1]), "a toast says so")
	assert_eq(s.card_primary(1).text, Tr.line("saves.new_game"), "the card is empty now")
	check(s.go_back(), "Back")
	check(not s.is_open(), "closes")
	assert_eq(closed[0], 1, "closed once")
	check(not s.go_back(), "Back when closed is not handled")
	return _done()


func test_load_and_new_game() -> bool:
	var slots := _fill()
	var vp := _viewport(Vector2i(915, 412))
	var s := _screen(vp, slots)
	var loaded: Array = []
	var fresh: Array = []
	s.game_loaded.connect(func(slot: int) -> void: loaded.append(slot))
	s.new_game_requested.connect(func(slot: int) -> void: fresh.append(slot))
	_write_live(5)  # play on after saving: less money now
	s.open(SavesScreen.MODE_TITLE)
	await wait_frames(2)
	s.card_primary(1).pressed.emit()
	assert_eq(loaded, [1], "game_loaded(1)")
	assert_eq(int(SaveStore.new(LIVE).read().progress()["money"]), 12450, "the live save holds slot 1's game")
	assert_eq(str(SaveStore.new(LIVE).read().section("cow-sound-v1")), "on", "settings kept")
	assert_eq(s.toast_text(), Tr.line("saves.toast_loaded", [1]), "toast")
	s.card_primary(3).pressed.emit()
	assert_eq(fresh, [3], "NEW GAME in slot 3")
	s.card_primary(2).pressed.emit()
	assert_eq(loaded, [1], "a damaged slot does not load")
	return _done()


func test_save_from_the_pause_menu() -> bool:
	var slots := _fill()
	var vp := _viewport(Vector2i(915, 412))
	var s := _screen(vp, slots)
	var saved: Array = []
	s.saved.connect(func(slot: int, error: int) -> void: saved.append(slot if error == OK else -1))
	_write_live(99999, ["morning-walk", "borrowed-wheels"])
	s.open(SavesScreen.MODE_PAUSE)
	await wait_frames(2)
	s.card_primary(3).pressed.emit()
	assert_eq(s.toast_text(), Tr.line("saves.toast_saving"), "saving…")
	check(s.card_primary(3).disabled, "no second press while it saves")
	var ok := await wait_until(func() -> bool: return saved.size() == 1, 600)
	check(ok, "the save finished")
	assert_eq(saved, [3], "slot 3 saved")
	assert_contains(s.card_text(3), "99,999", "the card shows the new game")
	assert_eq(s.toast_text(), Tr.line("saves.toast_saved", [3]), "toast")
	s.card_overwrite(1).pressed.emit()
	ok = await wait_until(func() -> bool: return saved.size() == 2, 600)
	check(ok, "overwrite finished")
	assert_contains(s.card_text(1), "99,999", "slot 1 overwritten")
	assert_eq(slots.current(), 1, "the last slot saved is current")
	return _done()
