## Save slots (G-1163): three slots the player fills by hand and one rolling AUTOSAVE, beside the
## live save file (`SaveStore.DEFAULT_PATH`, which every system keeps reading and writing as before).
##
## The live file is the game being played: the settings (sound, language, quality, controls, the
## character...) and the game's state. A slot is a copy of the game's state only, with a little
## metadata for the Saves screen and a thumbnail:
##   saves/slot_<n>.json  {"format": FORMAT, "version": FORMAT_VERSION, "meta": {...}, "sections": {...}}
##   saves/slot_<n>.jpg   the thumbnail (<= THUMB_MAX_BYTES), slot 0 is "autosave"
##   saves/index.json     {"version", "migrated", "current"}: the slot the live game came from or was
##                        last saved to, and whether the old single save was copied into slot 1
## SAVE copies the live file's game sections into a slot; LOAD puts a slot's sections back into the
## live file (the settings stay) and the game reloads from it. Every file is written atomically with
## a `.bak` of the previous version (`SaveBackend`); a slot that cannot be read falls back to its
## backup, else shows as damaged; slots are separate files, so one damaged slot never touches another.
##
## `meta`: {slot, saved_at (unix seconds), reason ("manual", "job", "vehicle", "respawn", "migrated"),
## place, stage (0: free roam), mission_id, mission_title (content English, `Tr.src` it), stages_done,
## stage_count, money, play_seconds, save_version (SaveStore.VERSION), game_version, thumb (file name
## or ""), thumb_bytes}.
##
## Writes from the game (`write_async`: autosave and SAVE from the pause menu) do the costly part on a
## worker thread (parse, describe, JPEG encode, file writes); the main thread only collects the state
## and, if the game gave a capture function, grabs the frame (decision note in G-1163).
class_name SaveSlots
extends RefCounted

const FORMAT := "madras-save-slot"
const FORMAT_VERSION := 1
const DEFAULT_DIR := "user://saves"
const INDEX := "index.json"
const INDEX_VERSION := 1
## Slot 0 is the autosave; 1..3 are the player's.
const AUTOSAVE := 0
const SLOTS: Array[int] = [1, 2, 3]
const ALL: Array[int] = [0, 1, 2, 3]
## The thumbnail: 20:9 like a landscape phone, JPEG, at most this many bytes.
const THUMB_SIZE := Vector2i(320, 144)
const THUMB_MAX_BYTES := 40960
## Sections of the live file that are settings, not a game: they stay when a slot is loaded and are
## never copied into a slot. Everything else in the live file is the game's state (progress, jobs,
## weapons, world, heritage, places, homes, play time...), so a section added later is saved in
## slots without a change here. Kept in step with the owners' constants by `test_save_slots`.
const SETTINGS_KEYS: Array[String] = [
	"cow-sound-v1",          # Sound.SOUND_KEY
	"chennai-quality-v1",    # QualitySettings.OLD_SECTION
	"chennai-quality-v2",    # QualitySettings.SECTION
	"chennai-language-v1",   # LanguageSettings.SECTION
	"chennai-controls-v1",   # ControlSettings.SECTION
	"chennai-debug-v1",      # DebugSettings.SECTION
	"chennai-cheats-v1",     # CheatState.SECTION
	"madras-player-v1",      # CharacterWiring.SECTION (NEW GAME keeps the character too)
	"chennai-settings-v1",   # an older settings section some saves carry
	"chennai-audio-v1",      # AudioSettings.SECTION (UI-1)
	"chennai-camera-v1",     # CameraSettings.SECTION (UI-1)
	"chennai-ui-v1",         # UiPrefs.SECTION (UI-1)
	"chennai-graphics-v1",   # GraphicsChoices.SECTION (UI-1)
	"chennai-input-remap-v1",  # InputRemap.SECTION (UI-2)
]

## Set by the game (`SaveWiring`), unset in tests and tools:
## `live_state.call() -> Dictionary` {own: the live store's own sections, fresh (Dictionary),
##   place: String}. The game composes its session into the store first (no file write).
static var live_state: Callable = Callable()
## `capture.call(done: Callable)`: grab the last drawn game frame and call `done(frame)`, now or a
## frame later: an Image, a Dictionary {rgba: PackedByteArray, w, h} (8-bit RGBA, turned into an
## image on the worker) or null.
static var capture: Callable = Callable()

## Main-thread milliseconds of the last `write_async` (collect + capture + hand-off), for the budget
## test and the report; and how many writes finished.
static var last_main_ms := 0.0
static var finished := 0

static var _content: GameContent = null
static var _content_lock := Mutex.new()
static var _busy := false
static var _task := -1
static var _queued: Array[Dictionary] = []
static var _bus: Bus = null
static var _done_lock := Mutex.new()
static var _result: Dictionary = {}

var live_path: String
var backend: SaveBackend


## Emits on the main thread when a background write has finished.
class Bus:
	extends RefCounted
	signal written(slot: int, error: int)

	func _done(slot: int, error: int) -> void:
		written.emit(slot, error)


func _init(live_file: String = SaveStore.DEFAULT_PATH, store: SaveBackend = null) -> void:
	live_path = live_file
	backend = store if store != null else SaveBackend.new(DEFAULT_DIR)


static func bus() -> Bus:
	if _bus == null:
		_bus = Bus.new()
	return _bus


static func slot_file(slot: int) -> String:
	return "autosave.json" if slot == AUTOSAVE else "slot_%d.json" % slot


static func thumb_file(slot: int) -> String:
	return "autosave.jpg" if slot == AUTOSAVE else "slot_%d.jpg" % slot


static func is_slot(slot: int) -> bool:
	return ALL.has(slot)


# --- Reading ------------------------------------------------------------------------------------

## The slot's document {format, version, meta, sections}, or {} when it is missing or unreadable.
## `from_backup` in the result tells that the main file was damaged and its `.bak` was read.
func read_slot(slot: int) -> Dictionary:
	if not is_slot(slot):
		return {}
	var name := slot_file(slot)
	for backup: bool in [false, true]:
		if (backup and not backend.has_backup(name)) or (not backup and not backend.exists(name)):
			continue
		var doc := _parse_slot(backend.read_text(name, backup))
		if not doc.is_empty():
			doc["from_backup"] = backup
			return doc
	return {}


static func _parse_slot(text: String) -> Dictionary:
	if text.is_empty():
		return {}
	var json := JSON.new()
	if json.parse(text) != OK or not (json.data is Dictionary):
		return {}
	var doc: Dictionary = json.data
	if doc.get("format") != FORMAT or not (doc.get("sections") is Dictionary) or not (doc.get("meta") is Dictionary):
		return {}
	var v: Variant = doc.get("version", 0)
	if not (v is int or v is float) or int(v) < 1:
		return {}
	return doc


## One card of the Saves screen: {slot, state: "empty" | "ok" | "damaged" | "too_new", meta,
## from_backup}. "too_new": written by a newer game (shown, not loaded).
func info(slot: int) -> Dictionary:
	var out := {"slot": slot, "state": "empty", "meta": {}, "from_backup": false}
	var name := slot_file(slot)
	if not backend.exists(name) and not backend.has_backup(name):
		return out
	var doc := read_slot(slot)
	if doc.is_empty():
		out["state"] = "damaged"
		return out
	out["meta"] = doc["meta"]
	out["from_backup"] = bool(doc.get("from_backup", false))
	out["state"] = "too_new" if int(doc["version"]) > FORMAT_VERSION else "ok"
	return out


func list() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for s in ALL:
		out.append(info(s))
	return out


## The readable slot saved last ({} when there is none).
func latest() -> Dictionary:
	var best: Dictionary = {}
	for i in list():
		if str(i["state"]) != "ok":
			continue
		if best.is_empty() or float((i["meta"] as Dictionary).get("saved_at", 0)) > float((best["meta"] as Dictionary).get("saved_at", 0)):
			best = i
	return best


## The thumbnail as an image, or null.
func thumbnail(slot: int) -> Image:
	var bytes := backend.read_bytes(thumb_file(slot))
	if bytes.is_empty():
		return null
	var img := Image.new()
	return img if img.load_jpg_from_buffer(bytes) == OK else null


# --- The index ----------------------------------------------------------------------------------

func read_index() -> Dictionary:
	var out := {"version": INDEX_VERSION, "migrated": false, "current": 0}
	for backup: bool in [false, true]:
		var text := backend.read_text(INDEX, backup)
		if text.is_empty():
			continue
		var parsed: Variant = JSON.parse_string(text)
		if parsed is Dictionary:
			out.merge(parsed as Dictionary, true)
			return out
	return out


func _write_index(changes: Dictionary) -> Error:
	var idx := read_index()
	idx.merge(changes, true)
	idx["version"] = INDEX_VERSION
	return backend.write_atomic(INDEX, JSON.stringify(idx, " ").to_utf8_buffer())


## The slot the live game came from or was last saved to (0: none or the autosave).
func current() -> int:
	return int(read_index().get("current", 0))


# --- The live file's sections ---------------------------------------------------------------------

## The game's state out of a live file's data: every section that is not a setting (and not the
## version key). A deep copy.
static func game_sections(live: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for key: Variant in live:
		var k := str(key)
		if k == SaveStore.VERSION_KEY or SETTINGS_KEYS.has(k):
			continue
		var v: Variant = live[key]
		if v is Dictionary:
			out[k] = (v as Dictionary).duplicate(true)
		elif v is Array:
			out[k] = (v as Array).duplicate(true)
		else:
			out[k] = v
	return out


## The live file as it is on disk ({} when missing or damaged).
func read_live() -> Dictionary:
	if not FileAccess.file_exists(live_path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(live_path))
	return parsed if parsed is Dictionary else {}


static func merge_live(disk: Dictionary, own: Dictionary) -> Dictionary:
	var out := disk.duplicate(true)
	for k: Variant in own:
		out[k] = own[k]
	return out


# --- Writing --------------------------------------------------------------------------------------

## Copy a live file's game state into `slot` now (on this thread). `live`: the live data (read from
## disk when empty); `extra`: meta fields the caller knows (place, reason); `thumb`: an encoded JPEG
## (`encode_thumbnail`) or empty. Returns OK or the error.
func save_to(slot: int, live: Dictionary = {}, extra: Dictionary = {}, thumb: PackedByteArray = PackedByteArray()) -> Error:
	if not is_slot(slot):
		return ERR_INVALID_PARAMETER
	var data := live if not live.is_empty() else read_live()
	var sections := game_sections(data)
	var meta := describe(sections, content())
	meta.merge(extra, true)
	meta["slot"] = slot
	meta["saved_at"] = int(extra.get("saved_at", Time.get_unix_time_from_system()))
	meta["save_version"] = SaveStore.VERSION
	meta["game_version"] = str(ProjectSettings.get_setting("application/config/version", ""))
	meta["reason"] = str(extra.get("reason", "manual"))
	meta["place"] = str(extra.get("place", ""))
	meta["thumb"] = ""
	meta["thumb_bytes"] = 0
	if not thumb.is_empty() and thumb.size() <= THUMB_MAX_BYTES:
		var t := backend.write_atomic(thumb_file(slot), thumb)
		if t == OK:
			meta["thumb"] = thumb_file(slot)
			meta["thumb_bytes"] = thumb.size()
	elif backend.exists(thumb_file(slot)):
		# An older thumbnail would show the wrong moment.
		backend.remove(thumb_file(slot))
	var doc := {"format": FORMAT, "version": FORMAT_VERSION, "meta": meta, "sections": sections}
	var e := backend.write_atomic(slot_file(slot), JSON.stringify(doc, " ").to_utf8_buffer())
	if e == OK and slot != AUTOSAVE:
		_write_index({"current": slot})
	return e


## LOAD: replace the live file's game state with the slot's (the settings stay), then the game reads
## the live file again. Returns OK, or ERR_FILE_NOT_FOUND / ERR_FILE_CORRUPT / ERR_INVALID_DATA (a
## newer game's slot).
func load_into_live(slot: int) -> Error:
	if not is_slot(slot):
		return ERR_INVALID_PARAMETER
	var name := slot_file(slot)
	if not backend.exists(name) and not backend.has_backup(name):
		return ERR_FILE_NOT_FOUND
	var doc := read_slot(slot)
	if doc.is_empty():
		return ERR_FILE_CORRUPT
	if int(doc["version"]) > FORMAT_VERSION:
		return ERR_INVALID_DATA
	var sections: Dictionary = doc["sections"]
	var store := SaveStore.new(live_path).read()
	for key: Variant in store.data.keys():
		var k := str(key)
		if k != SaveStore.VERSION_KEY and not SETTINGS_KEYS.has(k) and not sections.has(k):
			store.remove_section(k)
	for key: Variant in sections:
		var k := str(key)
		if not SETTINGS_KEYS.has(k):
			store.set_section(k, sections[key])
	# The slot's own version: the store migrates it on the next read.
	var e := store.write()
	if e == OK:
		_write_index({"current": slot})
	return e


func delete(slot: int) -> Error:
	if not is_slot(slot):
		return ERR_INVALID_PARAMETER
	var e := backend.remove(slot_file(slot))
	var t := backend.remove(thumb_file(slot))
	if current() == slot:
		_write_index({"current": 0})
	return e if e != OK else t


## The single save of earlier versions goes into slot 1, once (the live file is not changed, so
## nothing is lost). Nothing happens when slots already exist or there is no game in the live file.
## Returns true when it copied.
func migrate() -> bool:
	var idx := read_index()
	if bool(idx.get("migrated", false)):
		return false
	for s in ALL:
		if backend.exists(slot_file(s)) or backend.has_backup(slot_file(s)):
			_write_index({"migrated": true})
			return false
	var live := read_live()
	if SaveStore.new(live_path).read().progress().is_empty():
		_write_index({"migrated": true})
		return false
	var e := save_to(1, live, {"reason": "migrated", "saved_at": _file_time(live_path)})
	if e != OK:
		return false
	_write_index({"migrated": true, "current": 1})
	return true


static func _file_time(p: String) -> int:
	var t := FileAccess.get_modified_time(p)
	return int(t) if t > 0 else int(Time.get_unix_time_from_system())


# --- What a save holds, in words the screen shows ------------------------------------------------

## The game's content, loaded once (any thread).
static func content() -> GameContent:
	_content_lock.lock()
	if _content == null:
		_content = GameContent.load_file()
	var c := _content
	_content_lock.unlock()
	return c


## {stage, mission_id, mission_title, stages_done, stage_count, money, play_seconds} of a save's
## sections, read the way `MissionSession.reload` reads them (no translation: the screen does that).
static func describe(sections: Dictionary, game: GameContent) -> Dictionary:
	var store := SaveStore.new("")
	store.data = sections.duplicate(true)
	var out := {"stage": 0, "mission_id": "", "mission_title": "", "stages_done": 0, "stage_count": 0, "money": 0, "play_seconds": 0.0}
	var play: Variant = sections.get(SaveStore.PLAY)
	if play is Dictionary:
		out["play_seconds"] = maxf(0.0, float((play as Dictionary).get("seconds", 0.0)))
	var progress := store.progress()
	var money: Variant = progress.get("money", 0)
	out["money"] = maxi(0, floori(float(money))) if (money is int or money is float) else 0
	if game == null or game.error != "":
		out["stages_done"] = (progress.get("completed", []) as Array).size()
		return out
	var runner := MissionRunner.new(game.missions, progress, game.extras, store.extras())
	if game.graph != null and game.graph.ok():
		runner.use_graph(game.graph)
	var m := runner.mission()
	if m != null:
		out["stage"] = m.stage
		out["mission_id"] = m.id
		out["mission_title"] = m.title
	out["stages_done"] = runner.stages_done()
	out["stage_count"] = runner.stage_count()
	out["money"] = runner.balance()
	return out


# --- Background writes (autosave, SAVE from the pause menu) ---------------------------------------

## Write `slot` from the live game without stalling a frame: the main thread collects the live state
## (`live_state`, else the live file's text) and the frame (`capture`), a worker does the rest.
## A write asked for while one runs waits for it (an autosave asked twice keeps only the last).
## `bus().written(slot, error)` fires on the main thread when it is done. Returns false for a bad slot.
static func write_async(slot: int, reason: String, live_file: String = SaveStore.DEFAULT_PATH, dir: String = DEFAULT_DIR) -> bool:
	if not is_slot(slot):
		return false
	var job := {"slot": slot, "reason": reason, "live": live_file, "dir": dir}
	if _busy:
		for i in range(_queued.size() - 1, -1, -1):
			if int(_queued[i]["slot"]) == slot:
				_queued.remove_at(i)
		_queued.append(job)
		return true
	_start(job)
	return true


static func is_busy() -> bool:
	return _busy


## Block until the running write and the queued ones are done (shutdown, tests). Main thread. A
## write still waiting for its frame (an asynchronous capture) cannot finish here and stays queued.
static func wait_idle() -> void:
	var guard := 0
	while _busy and guard < 64:
		guard += 1
		if _task >= 0:
			WorkerThreadPool.wait_for_task_completion(_task)
			_task = -1
		var r := _take_result()
		if not r.is_empty():
			_complete(r)
		elif _task < 0:
			return


static func _start(job: Dictionary) -> void:
	_busy = true
	var t0 := Time.get_ticks_usec()
	var own: Dictionary = {}
	if live_state.is_valid():
		var state: Variant = live_state.call()
		if state is Dictionary:
			var given: Variant = (state as Dictionary).get("own", {})
			if given is Dictionary:
				own = (given as Dictionary).duplicate(true)
			job["place"] = str((state as Dictionary).get("place", ""))
	# The file as it is now, read here: a worker reading it while a system renames over it could make
	# that system's save fail on Windows (a file open for reading cannot be replaced there).
	var text := ""
	if FileAccess.file_exists(str(job["live"])):
		text = FileAccess.get_file_as_string(str(job["live"]))
	job["own"] = own
	job["text"] = text
	var collect_ms := (Time.get_ticks_usec() - t0) / 1000.0
	if not capture.is_valid():
		var t1 := Time.get_ticks_usec()
		_dispatch(job)
		last_main_ms = collect_ms + (Time.get_ticks_usec() - t1) / 1000.0
		return
	# The capture may answer now (a synchronous read of the frame) or a frame later (an asynchronous
	# GPU read-back): either way the time on this thread is what it spent here and in the answer.
	var calling := [true]
	var answered := [false]
	var t2 := Time.get_ticks_usec()
	capture.call(func(frame: Variant) -> void:
		if answered[0]:
			return
		answered[0] = true
		var t3 := Time.get_ticks_usec()
		job["image"] = frame
		_dispatch(job)
		if calling[0]:
			last_main_ms = collect_ms + (Time.get_ticks_usec() - t2) / 1000.0
		else:
			last_main_ms = collect_ms + float(job.get("capture_call_ms", 0.0)) + (Time.get_ticks_usec() - t3) / 1000.0)
	calling[0] = false
	job["capture_call_ms"] = (Time.get_ticks_usec() - t2) / 1000.0


static func _dispatch(job: Dictionary) -> void:
	_task = WorkerThreadPool.add_task(_work.bind(job), false, "save slot %d" % int(job["slot"]))


## On the worker: parse, merge, describe, encode, write. Hands back with call_deferred.
static func _work(job: Dictionary) -> void:
	var disk: Dictionary = {}
	var text := str(job["text"])
	if not text.is_empty():
		var parsed: Variant = JSON.parse_string(text)
		if parsed is Dictionary:
			disk = parsed
	var live := merge_live(disk, job["own"] as Dictionary)
	var thumb := PackedByteArray()
	var frame: Variant = job.get("image")
	if frame is Dictionary:
		var raw: Dictionary = frame
		frame = Image.create_from_data(int(raw["w"]), int(raw["h"]), false, Image.FORMAT_RGBA8, raw["rgba"] as PackedByteArray)
	if frame is Image:
		thumb = encode_thumbnail(frame as Image)
	var slots := SaveSlots.new(str(job["live"]), SaveBackend.new(str(job["dir"])))
	var e := OK
	if game_sections(live).is_empty():
		e = ERR_FILE_NOT_FOUND
	else:
		e = slots.save_to(int(job["slot"]), live, {"reason": job["reason"], "place": job.get("place", "")}, thumb)
	_done_lock.lock()
	_result = {"slot": int(job["slot"]), "error": int(e)}
	_done_lock.unlock()
	_finish_deferred.call_deferred()


static func _take_result() -> Dictionary:
	_done_lock.lock()
	var r := _result
	_result = {}
	_done_lock.unlock()
	return r


static func _finish_deferred() -> void:
	var r := _take_result()
	if not r.is_empty():
		_complete(r)


static func _complete(r: Dictionary) -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	_busy = false
	finished += 1
	bus()._done(int(r["slot"]), int(r["error"]))
	if not _queued.is_empty():
		_start(_queued.pop_front())


## A frame as the slot's thumbnail: cropped to 20:9 round the centre, scaled to THUMB_SIZE, JPEG at
## the best quality that keeps it within THUMB_MAX_BYTES. Empty for an empty image. Any thread.
static func encode_thumbnail(frame: Image) -> PackedByteArray:
	if frame == null or frame.is_empty():
		return PackedByteArray()
	var img := frame.duplicate() as Image
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGB8)
	var want := float(THUMB_SIZE.x) / float(THUMB_SIZE.y)
	var w := img.get_width()
	var h := img.get_height()
	if float(w) / float(h) > want:
		var cw := roundi(h * want)
		img = img.get_region(Rect2i((w - cw) / 2, 0, cw, h))
	else:
		var ch := roundi(w / want)
		img = img.get_region(Rect2i(0, (h - ch) / 2, w, ch))
	img.resize(THUMB_SIZE.x, THUMB_SIZE.y, Image.INTERPOLATE_BILINEAR)
	var quality := 0.8
	var bytes := img.save_jpg_to_buffer(quality)
	while bytes.size() > THUMB_MAX_BYTES and quality > 0.25:
		quality -= 0.15
		bytes = img.save_jpg_to_buffer(quality)
	return bytes if bytes.size() <= THUMB_MAX_BYTES else PackedByteArray()
