extends TestCase
## `Main.open_saves()` (G-1163): the KNOCKED OUT panel's LOAD SAVE opens the SAVES screen for loading;
## LOAD starts the game again from the live save; Back closes the screen first.


func test_open_saves_opens_for_loading_and_load_reloads_and_back_closes() -> bool:
	var main := Main.new()
	var reloads: Array[int] = [0]
	main.reload_game = func() -> void: reloads[0] += 1
	main.open_saves()
	assert_true(main.saves != null and main.saves.is_open(), "the SAVES screen is open")
	assert_eq(main.saves.mode, SavesScreen.MODE_TITLE, "opened for loading (LOAD on every card, no OVERWRITE)")
	main.saves.game_loaded.emit(1)
	assert_eq(reloads[0], 1, "LOAD starts the game again from the live save")
	assert_false(main.saves.is_open(), "and the screen closes")
	main.open_saves()
	assert_true(main.saves.is_open(), "it opens again (the same screen)")
	main.go_back()
	assert_false(main.saves.is_open(), "Back closes it")
	assert_eq(reloads[0], 1, "Back loads nothing")
	main.free()
	return true
