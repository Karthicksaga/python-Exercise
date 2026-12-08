extends TestCase
## The game flow (loading screen → title menu → play) through the real main scene, headless.

const MAIN := preload("res://src/app/main.tscn")
## Game-time bound for loading on a slow runner (the work is threaded; frames keep coming).
const LOAD_FRAMES := 60 * 120


func _start() -> Main:
	var main: Main = MAIN.instantiate()
	root.add_child(main)
	return main


func test_loads_then_title_then_play() -> bool:
	var main := _start()
	assert_eq(main.state, &"loading", "starts loading")
	assert_true(main.loading.visible, "loading screen shown")
	var reached := await wait_until(func() -> bool: return main.state != &"loading", LOAD_FRAMES)
	assert_true(reached, "loading finished")
	assert_eq(main.state, &"title", "title menu after loading (no --start=play)")
	assert_eq(main.loading.lit_segments(), Main.STEPS.size(), "every step's segment lit")
	assert_false(main.loading.visible, "loading screen removed")
	assert_true(main.world != null and main.world.ground_ready(), "test world with its ground collider")
	assert_true(main.title.visible and not main.hud.visible, "title shown, HUD hidden")
	await wait_frames(2)
	var primary: TitleRow = main.title.primary_row()
	assert_true(main.get_viewport().gui_get_focus_owner() == primary, "the primary row (CONTINUE with a save, else NEW GAME) has the focus")
	assert_eq(main.title.row("CONTINUE") != null, main.title_summary()["has_save"], "CONTINUE shows exactly when there is a save")
	main.title.show_about()
	assert_contains(main.title.about_text(), main.source.get_data_date().left(10), "ABOUT shows the extract date")
	assert_contains(main.title.credit_text(), main.source.get_data_date().left(10), "and so does the credit on the title")
	main.go_back()
	assert_true(main.get_viewport().gui_get_focus_owner() == primary, "Back from ABOUT returns to the menu")
	main.title.show_settings()
	main.go_back()
	assert_eq(main.state, &"title", "Back from SETTINGS stays on the title")
	assert_true(main.title.page == TitleMenu.PAGE_MENU, "and returns to the menu")
	primary.pressed.emit()
	# G-1083: with no save (each run has its own empty user folder) the primary row is NEW GAME, which
	# goes through CHARACTER first; its START plays (the same flow a player takes).
	if main.character != null and main.character.screen != null and main.character.screen.is_open():
		main.character.screen.confirm()
		await wait_until(func() -> bool: return main.state == &"play", 60 * 60)
	assert_eq(main.state, &"play", "PLAY starts play")
	# A new game opens with the wake-up, which holds the controls and the HUD (G-1170); skip it.
	await wait_frames(2)
	var wake := main.find_child("WakeOverlay", true, false) as WakeOverlay
	if wake != null and wake.playing():
		wake.finish()
	assert_true(main.hud.visible and not main.title.visible, "HUD shown")
	await wait_frames(2)
	assert_contains(main.hud.text(), "FPS", "HUD shows FPS")
	# The game reads the regional world (format 2, G-56) when it is installed: 41,188 squares in
	# the tile tables plus 2,697 that hold only buildings added by fusion (format 2.3, G-221),
	# and the road pieces of the tiles read so far.
	assert_contains(main.hud.text(), "%s chunks" % Main._thousands(main.source.chunk_count()), "HUD shows what the reader loaded")
	assert_true(main.source is RegionalWorldSource and main.source.chunk_count() == 41188 + 2697, "streams the regional world")
	assert_true(main.rig != null and main.rig.controls.visible and main.world.focus_node == main.rig.body, "the player is in the city and streaming follows them")
	var missions := main.find_child("MissionsLayer", false, false) as MissionsLayer
	assert_true(missions != null and missions.active and missions.hud.visible, "the missions run in play (G-130)")
	assert_contains(missions.hud.objective_label.text, "Walk to the marker", "stage 1 is asked of the player")
	# Back goes one level up (chennai-game-design §3): play → pause menu → title.
	main.go_back()
	assert_eq(main.state, &"paused", "Back during play pauses")
	main.go_back()
	assert_eq(main.state, &"title", "Back from the pause menu returns to the title")
	assert_false(missions.active or missions.hud.visible, "the mission HUD is hidden on the title")
	return true


## G-1020, G-1021: a start after one that never finished loading is a safe one (Low held, the title at
## the player, a still film, a note naming where the last start stopped), and its log names every
## stage with the time and memory, flushed to user://boot.log.
func test_after_an_unfinished_start_the_next_is_safe_and_logged() -> bool:
	var cfg := ConfigFile.new()
	cfg.set_value("boot", "state", "loading")
	cfg.set_value("boot", "unfinished", 0)
	cfg.save(BootGuard.STATE_PATH)
	var f := FileAccess.open(BootLog.PATH, FileAccess.WRITE)
	f.store_line("+40.000 s | avail 800 MB | game 500 MB | vram 300 MB | step 3/5 begins: Building the streets around you")
	f.close()
	var quality := QualitySettings.shared()
	var main: Main = MAIN.instantiate()
	main.boot_guard_enabled = true
	root.add_child(main)
	assert_true(main.boot.safe_start(), "the guard saw the unfinished start")
	assert_eq(main.boot.previous_stage, "step 3/5 begins: Building the streets around you", "and where it stopped")
	assert_contains(main.loading.note_text(), "Building the streets around you", "the loading screen says so")
	assert_false(main.title_tour, "the title stays at the player")
	assert_true(main.loading.reduced_motion, "the film holds still")
	assert_true(quality.preset == QualitySettings.LOW and quality.is_held(), "Low is held for this start")
	assert_false(main.boot.armed, "no renderer change on a desktop")
	var reached := await wait_until(func() -> bool: return main.state != &"loading", LOAD_FRAMES)
	assert_true(reached and main.state == &"title", "the safe start reaches the title")
	var written := FileAccess.get_file_as_string(BootLog.PATH)
	for stage: String in ["start: ", "guard: unfinished starts before this one 1", "safe start:", "step 1/5 done", "city scene loaded",
			"streets round the start built", "player ready", "traffic and people ready", "vehicles parked", "step 3/5 done",
			"step 5/5 done", "shader warm-up done", "title spot ready", "state title"]:
		assert_contains(written, stage, "the boot log names: " + stage)
	assert_contains(written, "avail ", "with the free memory")
	assert_contains(FileAccess.get_file_as_string(BootLog.PREV_PATH), "Building the streets", "the unfinished start's log is kept")
	var after := ConfigFile.new()
	after.load(BootGuard.STATE_PATH)
	assert_eq(String(after.get_value("boot", "state", "")), "ok", "this start is recorded as finished")
	assert_true(main.boot_seconds > 0.0, "the time to the title is known for the Settings row")
	assert_true(main.title.setting_button(&"BootLog") != null, "the title's SETTINGS has the start log row")
	assert_true(main.title.setting_button(&"Renderer") == null, "the renderer row only where it can change (Android)")
	quality.release_hold()
	return true


func test_failed_step_offers_try_again() -> bool:
	var main: Main = MAIN.instantiate()
	main.source = FileWorldSource.new("res://nowhere")
	root.add_child(main)
	var reached := await wait_until(func() -> bool: return main.state == &"failed", LOAD_FRAMES)
	assert_true(reached, "fails")
	assert_contains(main.loading.step_text(), "Reading the map of Chennai", "names the failed step")
	assert_eq(main.get_viewport().gui_get_focus_owner(), main.loading.find_child("Retry", true, false), "TRY AGAIN has the focus")
	main.source = FileWorldSource.new()
	(main.loading.find_child("Retry", true, false) as Button).pressed.emit()
	reached = await wait_until(func() -> bool: return main.state == &"title", LOAD_FRAMES)
	assert_true(reached, "TRY AGAIN with the files present reaches the title")
	return true
