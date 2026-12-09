extends TestCase
## Save slots in the real game (`main.tscn`, G-1163): the old single save is copied into slot 1 when
## the game starts, the game's live state and frame capture are registered, an autosave (as after a
## respawn, and after a job result) writes the rolling slot from the session in memory with the
## stage and money the session has, SAVE from the pause menu writes a slot, and leaving the game
## unregisters everything. Waits are in frames of game time.

const MAIN := preload("res://src/app/main.tscn")
const LOAD_FRAMES := 60 * 180


func _clean() -> void:
	SaveSlots.wait_idle()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveStore.DEFAULT_PATH))
	var d := DirAccess.open(SaveSlots.DEFAULT_DIR)
	if d != null:
		for f in d.get_files():
			DirAccess.remove_absolute("%s/%s" % [SaveSlots.DEFAULT_DIR, f])


func before_each() -> void:
	_clean()


func test_slots_and_autosaves_in_the_game() -> bool:
	# An old single save with two stages done: it must reach slot 1 untouched.
	var f := FileAccess.open(SaveStore.DEFAULT_PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify({"chennai-save-version": 3, "cow-progress-v1": {"completed": ["morning-walk", "borrowed-wheels"], "money": 640}}))
	f.close()
	var main: Main = MAIN.instantiate()
	root.add_child(main)
	var loaded := await wait_until(func() -> bool: return main.state in [&"title", &"failed"], LOAD_FRAMES)
	if not assert_true(loaded and main.state == &"title", "the game loaded (state %s)" % main.state):
		main.queue_free()
		return true
	var slots := SaveSlots.new()
	assert_eq(str(slots.info(1)["state"]), "ok", "the old save is in slot 1")
	assert_eq(int(slots.info(1)["meta"]["money"]), 640, "with its money")
	assert_true(SaveSlots.live_state.is_valid() and SaveSlots.capture.is_valid(), "the game registered its state and capture")
	var layer := main.find_child("MissionsLayer", false, false) as MissionsLayer
	assert_true(layer != null and layer.find_child("SaveWiring", false, false) != null, "SaveWiring is on the missions layer")
	main.play()
	var playing := await wait_until(func() -> bool: return main.state == &"play", 60 * 30)
	assert_true(playing, "playing")
	await wait_physics_frames(60)
	assert_true(layer.session.play_seconds > 0.5, "play time counts while playing (%.2f s)" % layer.session.play_seconds)
	# Where the main-thread time of collecting the state goes (printed for the report).
	var wiring := layer.find_child("SaveWiring", false, false) as SaveWiring
	for i in 3:
		var t0 := Time.get_ticks_usec()
		layer.session.compose(GameLoop.clock.hour)
		var t1 := Time.get_ticks_usec()
		var own := layer.session.store.own_sections().duplicate(true)
		var t2 := Time.get_ticks_usec()
		var place := wiring._place()
		var t3 := Time.get_ticks_usec()
		var text := FileAccess.get_file_as_string(SaveStore.DEFAULT_PATH)
		var t4 := Time.get_ticks_usec()
		print("[saves] in game, collect #%d: compose %.3f ms, copy %.3f ms (%d sections), place %.3f ms ('%s'), read live %.3f ms (%d bytes)" % [i, (t1 - t0) / 1000.0, (t2 - t1) / 1000.0, own.size(), (t3 - t2) / 1000.0, place, (t4 - t3) / 1000.0, text.length()])
	var tc := Time.get_ticks_usec()
	SaveSlots.capture.call(func(_frame: Variant) -> void: pass)
	var tw := Time.get_ticks_usec()
	var task := WorkerThreadPool.add_task(func() -> void: pass, false, "probe")
	var td := Time.get_ticks_usec()
	WorkerThreadPool.wait_for_task_completion(task)
	print("[saves] in game: capture %.3f ms (path %s, its own %.3f ms), add_task %.3f ms" % [(tw - tc) / 1000.0, SaveThumbnail.last_path, SaveThumbnail.last_ms, (td - tw) / 1000.0])
	# What UI-4's respawn calls.
	var before := SaveSlots.finished
	assert_true(SaveStore.autosave("respawn"), "autosave started")
	var done := await wait_until(func() -> bool: return SaveSlots.finished > before and not SaveSlots.is_busy(), 600)
	assert_true(done, "the autosave finished")
	var auto := slots.info(SaveSlots.AUTOSAVE)
	assert_eq(str(auto["state"]), "ok", "the autosave slot is written")
	var meta: Dictionary = auto["meta"]
	assert_eq(str(meta["reason"]), "respawn", "why")
	assert_eq(int(meta["money"]), layer.session.runner.balance(), "the session's money")
	assert_eq(int(meta["stages_done"]), layer.session.runner.stages_done(), "the session's stages")
	assert_true(float(meta["play_seconds"]) > 0.5, "the play time so far")
	assert_true(meta["place"] is String, "a place (from the map's names, may be empty far from them): '%s'" % meta["place"])
	print("[saves] in game: autosave main thread %.3f ms, place '%s', thumbnail %d bytes (headless: no frame)" % [SaveSlots.last_main_ms, meta["place"], int(meta["thumb_bytes"])])
	assert_true(SaveSlots.last_main_ms < 5.0, "main thread %.2f ms (< 5)" % SaveSlots.last_main_ms)
	# A job's result autosaves too.
	before = SaveSlots.finished
	layer.session.result.emit("Job complete", "", true)
	done = await wait_until(func() -> bool: return SaveSlots.finished > before and not SaveSlots.is_busy(), 600)
	assert_true(done, "the job autosave finished")
	assert_eq(str(slots.info(SaveSlots.AUTOSAVE)["meta"]["reason"]), "job", "after a job")
	layer.close_dialog()
	await wait_frames(2)
	# SAVE from the pause menu.
	main.pause()
	await wait_frames(3)
	assert_eq(main.state, &"paused", "paused")
	var screen := SavesScreen.new()
	main.add_child(screen)
	screen.open(SavesScreen.MODE_PAUSE)
	await wait_frames(2)
	var saved: Array = []
	screen.saved.connect(func(slot: int, error: int) -> void: saved.append(slot if error == OK else -1))
	screen.card_primary(2).pressed.emit()
	done = await wait_until(func() -> bool: return saved.size() == 1, 600)
	assert_true(done, "the pause-menu save finished")
	assert_eq(saved, [2], "slot 2 saved")
	assert_eq(int(slots.info(2)["meta"]["money"]), layer.session.runner.balance(), "slot 2 has the game's money")
	screen.close()
	screen.queue_free()
	main.queue_free()
	await wait_frames(3)
	assert_false(SaveSlots.live_state.is_valid(), "leaving the game unregisters its state")
	_clean()
	return true
