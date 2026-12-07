extends TestCase
## Save slots (G-1163): the old single save copied into slot 1 once without touching it, atomic
## writes with a backup a damaged file falls back to, a damaged slot that never touches the others,
## LOAD replacing the game but keeping the settings, DELETE, the autosave off the main thread (its
## main-thread cost and its thumbnail within budget), what a slot describes (stage, money, play time),
## the title's CONTINUE line, and the settings list kept in step with the owners' constants.

const LIVE := "user://test-slots-live.json"
const DIR := "user://test-slots"


func before_each() -> void:
	_clean()
	SaveSlots.live_state = Callable()
	SaveSlots.capture = Callable()


func _clean() -> void:
	SaveSlots.wait_idle()
	for p: String in [LIVE, LIVE + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	var d := DirAccess.open(DIR)
	if d != null:
		for f in d.get_files():
			DirAccess.remove_absolute("%s/%s" % [DIR, f])


func _slots() -> SaveSlots:
	return SaveSlots.new(LIVE, SaveBackend.new(DIR))


func _write_live(data: Dictionary) -> void:
	var f := FileAccess.open(LIVE, FileAccess.WRITE)
	f.store_string(JSON.stringify(data))
	f.close()


func _game(money: int, done: Array = ["morning-walk"]) -> Dictionary:
	return {
		"chennai-save-version": 3,
		"cow-progress-v1": {"completed": done, "money": money, "medals": {}, "flags": {}, "extrasDone": []},
		"cow-jobs-v1": {"reputation": 61, "done": 2, "failed": 0, "best": {}},
		"chennai-heritage-v1": {"order": ["ripon-building"], "count": 1, "done": []},
		"madras-play-v1": {"seconds": 3725.0},
		"cow-sound-v1": "off",
		"chennai-language-v1": {"mode": "ta"},
		"madras-player-v1": {"id": "nurse"},
	}


func test_the_old_single_save_goes_into_slot_1_once_and_stays_as_it_was() -> bool:
	_write_live(_game(4321))
	var before := FileAccess.get_file_as_string(LIVE)
	var s := _slots()
	assert_true(s.migrate(), "the old save is copied")
	assert_eq(FileAccess.get_file_as_string(LIVE), before, "the live file is not touched")
	var i := s.info(1)
	assert_eq(str(i["state"]), "ok", "slot 1 holds it")
	var meta: Dictionary = i["meta"]
	assert_eq(int(meta["money"]), 4321, "its money")
	assert_eq(str(meta["reason"]), "migrated", "marked as migrated")
	assert_near(float(meta["play_seconds"]), 3725.0, 0.01, "its play time")
	var doc := s.read_slot(1)
	var sections: Dictionary = doc["sections"]
	assert_true(sections.has("cow-progress-v1") and sections.has("chennai-heritage-v1") and sections.has("madras-play-v1"), "the game's sections are in the slot")
	for k: String in ["cow-sound-v1", "chennai-language-v1", "madras-player-v1", "chennai-save-version"]:
		assert_false(sections.has(k), "%s is a setting, not in the slot" % k)
	assert_eq(s.current(), 1, "the live game counts as slot 1")
	assert_false(s.migrate(), "only once")
	s.delete(1)
	assert_false(s.migrate(), "a deleted slot 1 does not come back")
	assert_eq(str(s.info(1)["state"]), "empty", "slot 1 stays empty")
	# A first launch (no game in the live file) migrates nothing.
	_clean()
	_write_live({"cow-sound-v1": "on"})
	assert_false(_slots().migrate(), "nothing to migrate without a game")
	assert_eq(str(_slots().info(1)["state"]), "empty", "no slot made")
	return true


func test_writes_are_atomic_and_a_damaged_file_falls_back_to_its_backup() -> bool:
	var s := _slots()
	_write_live(_game(100))
	assert_eq(s.save_to(2), OK, "first save")
	_write_live(_game(250))
	assert_eq(s.save_to(2), OK, "second save")
	var b := s.backend
	assert_true(b.has_backup("slot_2.json"), "the previous version is kept as .bak")
	assert_false(FileAccess.file_exists(b.path_of("slot_2.json") + ".tmp"), "no temporary file left")
	assert_eq(int(s.info(2)["meta"]["money"]), 250, "the new one is read")
	# A crash mid-write: half a file under the name (or none), the old one in .bak.
	var f := FileAccess.open(b.path_of("slot_2.json"), FileAccess.WRITE)
	f.store_string("{\"format\": \"madras-save-slot\", \"meta\": {\"mon")
	f.close()
	var i := s.info(2)
	assert_eq(str(i["state"]), "ok", "the backup is read")
	assert_true(bool(i["from_backup"]), "and says so")
	assert_eq(int(i["meta"]["money"]), 100, "the backup's money")
	DirAccess.remove_absolute(b.path_of("slot_2.json"))
	assert_eq(str(s.info(2)["state"]), "ok", "the name missing, only .bak: still readable")
	assert_eq(s.load_into_live(2), OK, "and loadable")
	return true


func test_a_damaged_slot_never_touches_the_others_or_the_live_file() -> bool:
	var s := _slots()
	_write_live(_game(500))
	s.save_to(1)
	s.save_to(3)
	var f := FileAccess.open(s.backend.path_of("slot_2.json"), FileAccess.WRITE)
	f.store_string("not json at all")
	f.close()
	var live_before := FileAccess.get_file_as_string(LIVE)
	assert_eq(str(s.info(2)["state"]), "damaged", "slot 2 shows as damaged")
	assert_eq(str(s.info(1)["state"]), "ok", "slot 1 fine")
	assert_eq(str(s.info(3)["state"]), "ok", "slot 3 fine")
	assert_eq(s.load_into_live(2), ERR_FILE_CORRUPT, "loading it refuses")
	assert_eq(FileAccess.get_file_as_string(LIVE), live_before, "the live file unchanged")
	assert_eq(s.list().size(), 4, "four cards")
	# A slot from a newer game: shown, not loaded.
	var newer := {"format": SaveSlots.FORMAT, "version": SaveSlots.FORMAT_VERSION + 1, "meta": {"money": 1}, "sections": {}}
	s.backend.write_atomic("slot_3.json", JSON.stringify(newer).to_utf8_buffer())
	assert_eq(str(s.info(3)["state"]), "too_new", "a newer slot is marked")
	assert_eq(s.load_into_live(3), ERR_INVALID_DATA, "and not loaded")
	# Overwriting the damaged slot repairs it.
	assert_eq(s.save_to(2), OK, "save over the damaged one")
	assert_eq(str(s.info(2)["state"]), "ok", "repaired")
	return true


func test_load_replaces_the_game_and_keeps_the_settings() -> bool:
	var s := _slots()
	_write_live(_game(900, ["morning-walk", "borrowed-wheels"]))
	s.save_to(1)
	# Play on: different money, a new homes section, other settings.
	var later := _game(5, ["morning-walk"])
	later["chennai-homes-v1"] = {"owned": ["flat"]}
	later["cow-sound-v1"] = "on"
	later["chennai-controls-v1"] = {"left_handed": true}
	(later["chennai-heritage-v1"] as Dictionary)["count"] = 7
	_write_live(later)
	assert_eq(s.load_into_live(1), OK, "loaded")
	var back := SaveStore.new(LIVE).read()
	assert_eq(back.progress()["completed"], ["morning-walk", "borrowed-wheels"], "the slot's stages")
	assert_eq(int(back.progress()["money"]), 900, "the slot's money (JSON numbers come back as floats)")
	assert_eq(int((back.section(SaveStore.HERITAGE) as Dictionary)["count"]), 1, "the slot's heritage journal")
	assert_eq(back.section("chennai-homes-v1"), null, "a section the slot never had is gone")
	assert_eq(str(back.section("cow-sound-v1")), "on", "the sound setting stays")
	assert_eq(back.section("chennai-controls-v1"), {"left_handed": true}, "the controls stay")
	assert_eq(int(back.data[SaveStore.VERSION_KEY]), SaveStore.VERSION, "versioned")
	assert_eq(s.current(), 1, "slot 1 is current")
	var session := MissionSession.open(LIVE)
	assert_eq(session.runner.balance(), 900, "a session reads the loaded game")
	assert_near(session.play_seconds, 3725.0, 0.01, "with its play time")
	assert_eq(_slots().load_into_live(2), ERR_FILE_NOT_FOUND, "an empty slot does not load")
	return true


func test_delete_removes_the_slot_its_backup_and_thumbnail() -> bool:
	var s := _slots()
	_write_live(_game(10))
	var img := Image.create(915, 412, false, Image.FORMAT_RGB8)
	img.fill(Color(0.4, 0.5, 0.6))
	var jpg := SaveSlots.encode_thumbnail(img)
	s.save_to(3, {}, {}, jpg)
	s.save_to(3, {}, {}, jpg)
	assert_true(s.backend.exists("slot_3.jpg") and s.backend.has_backup("slot_3.json"), "files there")
	assert_eq(s.delete(3), OK, "deleted")
	for n: String in ["slot_3.json", "slot_3.jpg"]:
		assert_false(s.backend.exists(n) or s.backend.has_backup(n), "%s and its backup gone" % n)
	assert_eq(str(s.info(3)["state"]), "empty", "empty now")
	assert_eq(s.current(), 0, "no current slot")
	return true


func test_thumbnails_are_small_jpegs_of_the_frame() -> bool:
	var noise := Image.create(1830, 824, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for y in range(0, 824, 2):
		for x in range(0, 1830, 2):
			noise.set_pixel(x, y, Color(rng.randf(), rng.randf(), rng.randf()))
	var bytes := SaveSlots.encode_thumbnail(noise)
	assert_true(bytes.size() > 0 and bytes.size() <= SaveSlots.THUMB_MAX_BYTES, "a noisy frame fits in 40 KB (%d bytes)" % bytes.size())
	var back := Image.new()
	assert_eq(back.load_jpg_from_buffer(bytes), OK, "a JPEG")
	assert_eq(back.get_size(), SaveSlots.THUMB_SIZE, "320x144")
	assert_true(SaveSlots.encode_thumbnail(null).is_empty() and SaveSlots.encode_thumbnail(Image.new()).is_empty(), "no frame, no thumbnail")
	return true


func test_autosave_runs_off_the_main_thread_within_budget() -> bool:
	_write_live(_game(777))
	var written: Array = []
	var on_written := func(slot: int, error: int) -> void: written.append(slot if error == OK else -1)
	SaveSlots.bus().written.connect(on_written)
	# The game's providers: the session's own sections from memory, and a captured frame.
	var frame := Image.create(1830, 824, false, Image.FORMAT_RGBA8)
	frame.fill(Color(0.9, 0.6, 0.3))
	SaveSlots.live_state = func() -> Dictionary:
		return {"own": {"cow-progress-v1": {"completed": ["morning-walk"], "money": 778}}, "place": "Egmore"}
	SaveSlots.capture = func(done: Callable) -> void: done.call(frame)
	var before := SaveSlots.finished
	assert_true(SaveSlots.write_async(SaveSlots.AUTOSAVE, "job", LIVE, DIR), "started")
	assert_true(SaveSlots.is_busy(), "running in the background")
	var ok := await wait_until(func() -> bool: return SaveSlots.finished > before and not SaveSlots.is_busy(), 600)
	assert_true(ok, "finished within 600 frames")
	assert_eq(written, [0], "the autosave slot was written")
	var i := _slots().info(0)
	var meta: Dictionary = i["meta"]
	assert_eq(int(meta["money"]), 778, "the money from memory, newer than the file")
	assert_eq(str(meta["place"]), "Egmore", "the place")
	assert_eq(str(meta["reason"]), "job", "why")
	assert_true(int(meta["thumb_bytes"]) > 0 and int(meta["thumb_bytes"]) <= SaveSlots.THUMB_MAX_BYTES, "a thumbnail within 40 KB")
	assert_true(_slots().thumbnail(0) != null, "it decodes")
	assert_true(SaveSlots.last_main_ms < 5.0, "main thread %.2f ms (< 5)" % SaveSlots.last_main_ms)
	print("[saves] autosave main thread %.3f ms (collect + frame hand-off; no GPU read here)" % SaveSlots.last_main_ms)
	# Two asked while one runs: one more write, the last one wins.
	SaveSlots.write_async(SaveSlots.AUTOSAVE, "vehicle", LIVE, DIR)
	SaveSlots.write_async(SaveSlots.AUTOSAVE, "respawn", LIVE, DIR)
	SaveSlots.write_async(SaveSlots.AUTOSAVE, "respawn2", LIVE, DIR)
	ok = await wait_until(func() -> bool: return not SaveSlots.is_busy(), 600)
	assert_true(ok, "the queue drained")
	assert_eq(written.size(), 3, "the first, then only the last queued one")
	assert_eq(str(_slots().info(0)["meta"]["reason"]), "respawn2", "the last reason")
	assert_eq(_slots().current(), 0, "an autosave does not change the current slot")
	SaveSlots.bus().written.disconnect(on_written)
	# SaveStore.autosave is the game's entry point (default paths): with no game it writes nothing.
	assert_false(SaveSlots.write_async(7, "x", LIVE, DIR), "a bad slot is refused")
	return true


func test_autosave_without_the_game_reads_the_live_file() -> bool:
	_write_live(_game(31))
	SaveSlots.write_async(SaveSlots.AUTOSAVE, "respawn", LIVE, DIR)
	SaveSlots.wait_idle()
	assert_false(SaveSlots.is_busy(), "wait_idle finishes it")
	assert_eq(int(_slots().info(0)["meta"]["money"]), 31, "from the file")
	assert_eq(str(_slots().info(0)["meta"]["thumb"]), "", "no capture, no thumbnail")
	# No live file at all: nothing is written and the error comes back.
	_clean()
	var errors: Array = []
	var on_written := func(_slot: int, error: int) -> void: errors.append(error)
	SaveSlots.bus().written.connect(on_written)
	SaveSlots.write_async(SaveSlots.AUTOSAVE, "respawn", LIVE, DIR)
	SaveSlots.wait_idle()
	SaveSlots.bus().written.disconnect(on_written)
	assert_eq(errors, [ERR_FILE_NOT_FOUND], "no game, no autosave")
	assert_eq(str(_slots().info(0)["state"]), "empty", "nothing written")
	return true


func test_a_slot_describes_stage_money_and_play_time_like_the_session() -> bool:
	var c := SaveSlots.content()
	assert_eq(c.error, "", "content loads")
	var data := _game(1500, ["morning-walk", "borrowed-wheels"])
	_write_live(data)
	var session := MissionSession.open(LIVE)
	var d := SaveSlots.describe(SaveSlots.game_sections(data), c)
	var m := session.runner.mission()
	assert_eq(int(d["stage"]), m.stage if m != null else 0, "the stage the session plays")
	assert_eq(str(d["mission_id"]), m.id if m != null else "", "the mission")
	assert_eq(int(d["money"]), session.runner.balance(), "money")
	assert_eq(int(d["stages_done"]), session.runner.stages_done(), "stages done")
	assert_eq(int(d["stage_count"]), session.runner.stage_count(), "stage count")
	assert_near(float(d["play_seconds"]), 3725.0, 0.01, "play time")
	return true


func test_the_session_counts_play_time_and_saves_it() -> bool:
	_write_live(_game(0, []))
	var s := MissionSession.open(LIVE)
	assert_near(s.play_seconds, 3725.0, 0.01, "read from the save")
	var p := MissionData.PlayerStatus.make(0, 0)
	for i in 120:
		s.step(1.0 / 60.0, p)
	assert_near(s.play_seconds, 3727.0, 0.05, "two seconds of steps")
	s.save()
	assert_near(float((SaveStore.new(LIVE).read().section(SaveStore.PLAY) as Dictionary)["seconds"]), 3727.0, 0.11, "saved")
	var composed := s.compose()
	assert_true(composed.has(SaveStore.PLAY), "compose puts it in the store without writing")
	assert_true(s.store.own_sections().has(SaveStore.PROGRESS), "the store's own sections")
	assert_false(s.store.own_sections().has("cow-sound-v1"), "not another system's")
	s.new_game()
	assert_eq(s.play_seconds, 0.0, "NEW GAME starts the clock again")
	return true


func test_continue_shows_the_live_game_or_the_latest_slot() -> bool:
	var empty := SaveStore.continue_summary(null, LIVE, DIR)
	assert_false(bool(empty["has_save"]), "nothing saved: no CONTINUE")
	_write_live(_game(2400, ["morning-walk"]))
	var s := _slots()
	s.save_to(2)
	var live := SaveStore.continue_summary(null, LIVE, DIR)
	assert_true(bool(live["has_save"]), "CONTINUE")
	assert_eq(int(live["money"]), 2400, "the real money")
	assert_eq(int(live["load_slot"]), -1, "plays the live file")
	assert_eq(int(live["slot"]), 2, "which was last saved to slot 2")
	assert_contains(str(live["continue_line"]), "2,400", "the line shows the money")
	# The live file lost (or damaged): the latest slot, which CONTINUE loads first.
	_write_live({"cow-sound-v1": "on"})
	var lost := SaveStore.continue_summary(null, LIVE, DIR)
	assert_true(bool(lost["has_save"]), "still CONTINUE")
	assert_eq(int(lost["load_slot"]), 2, "from slot 2")
	assert_eq(int(lost["money"]), 2400, "its money")
	return true


func test_the_settings_list_matches_the_owners_constants() -> bool:
	var keys: Array[String] = [QualitySettings.SECTION, QualitySettings.OLD_SECTION, LanguageSettings.SECTION,
		ControlSettings.SECTION, DebugSettings.SECTION, CheatState.SECTION, CharacterWiring.SECTION]
	# By file, not class name: these owners' scripts may be mid-edit by other agents, and a parse error
	# there must not hide this check.
	for path: String in ["res://src/audio/sound.gd:SOUND_KEY", "res://src/audio/audio_settings.gd:SECTION",
			"res://src/player/camera_settings.gd:SECTION", "res://src/ui/ui_prefs.gd:SECTION",
			"res://src/game_engine/graphics_choices/graphics_choices.gd:SECTION", "res://src/input_remap/input_remap.gd:SECTION"]:
		var parts := path.rsplit(":", true, 1)
		var text := FileAccess.get_file_as_string(parts[0])
		var found := RegEx.create_from_string("const %s := \"([^\"]+)\"" % parts[1]).search(text)
		check(found != null, "%s declares %s" % [parts[0], parts[1]])
		if found != null:
			keys.append(found.get_string(1))
	for k in keys:
		assert_true(SaveSlots.SETTINGS_KEYS.has(k), "%s is a setting" % k)
	for k: String in SaveStore.PROGRESS_KEYS:
		assert_false(SaveSlots.SETTINGS_KEYS.has(k), "%s is game state" % k)
	for k: String in [SaveStore.HERITAGE, PlaceShop.SECTION, HomeState.SAVE_KEY]:
		assert_false(SaveSlots.SETTINGS_KEYS.has(k), "%s is game state" % k)
	return true


## The asynchronous capture hands raw RGBA bytes (the phone's renderer): the worker builds the image.
func test_a_raw_frame_from_the_gpu_becomes_the_thumbnail_on_the_worker() -> bool:
	_write_live(_game(64))
	var img := Image.create(640, 288, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.2, 0.7, 0.6))
	var raw := {"rgba": img.get_data(), "w": 640, "h": 288}
	SaveSlots.capture = func(done: Callable) -> void: done.call(raw)
	SaveSlots.write_async(SaveSlots.AUTOSAVE, "vehicle", LIVE, DIR)
	SaveSlots.wait_idle()
	var thumb := _slots().thumbnail(0)
	assert_true(thumb != null, "a thumbnail from raw bytes")
	if thumb != null:
		var c := thumb.get_pixel(160, 72)
		assert_near(c.g, 0.7, 0.06, "the frame's colour")
	assert_true(SaveSlots.last_main_ms < 5.0, "main thread %.2f ms" % SaveSlots.last_main_ms)
	return true
