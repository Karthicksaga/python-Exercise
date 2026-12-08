## The save file (G-43): one JSON file in `user://` whose top-level keys are the Three.js game's
## localStorage keys, each holding the same JSON it stored, so a save carries over 1:1:
##   "cow-progress-v1"  {completed: [stage ids], money, life: {...}}  (MissionRunner, Life)
##   "cow-jobs-v1"      {reputation, done, failed, best}               (JobRunner.record())
##   "cow-weapons-v1"   {owned, ammo, gun}                             (Arsenal.save())
##   "cow-districts-v1" [names]                                        (VisitedDistricts)
##   "cow-hour-v1"      game hour (number)                             (GameClock)
##   "cow-weather-v1"   "clear" | "rain"
##   "chennai-heritage-v1" {order, count, done}                        (HeritageJournal, G-482)
##   "madras-world-v1"  {trust, messages: {read}, street_declined}      (the open world, G-594)
##   "madras-play-v1"   {seconds}: time played (MissionSession, G-1163)
## Slots (three by hand and a rolling autosave, G-1163) are copies of this file's game sections:
## `SaveSlots`; `autosave(reason)` and `continue_summary()` below are their entry points for the game.
## Writes go to a temporary file first and are then renamed, so a crash mid-write keeps the old
## save. A missing or damaged file loads as a new game. The path is injected (tests use their own).
class_name SaveStore
extends RefCounted

const DEFAULT_PATH := "user://chennai-save-v1.json"
const PROGRESS := "cow-progress-v1"
const JOBS := "cow-jobs-v1"
const WEAPONS := "cow-weapons-v1"
const DISTRICTS := "cow-districts-v1"
const HOUR := "cow-hour-v1"
const WEATHER := "cow-weather-v1"
## The heritage journal's own section (culture, G-482): not a Three.js key.
const HERITAGE := "chennai-heritage-v1"
## The open-world section (G-594, mission redesign): contact trust, messages read, the Street
## strand declined. Mission completion stays in `cow-progress-v1` (ids unchanged).
const WORLD := "madras-world-v1"
## Time played in seconds (G-1163): counted by `MissionSession.step` while a game runs, shown on the
## Saves screen.
const PLAY := "madras-play-v1"
## The sections the game's progress owns (NEW GAME clears them). Any other section on disk (the
## settings, the journal) is kept when this store writes, even if it was read before they were saved.
const PROGRESS_KEYS: Array[String] = [PROGRESS, JOBS, WEAPONS, DISTRICTS, HOUR, WEATHER, WORLD, PLAY]
## The save format version (G-142). 1: the Three.js keys only. 2: adds `medals`, `flags` and
## `extrasDone` inside `cow-progress-v1` for the medals, choices and extra missions. A file without
## the key is version 1 and is migrated when read (nothing is lost; the old keys are untouched).
## 3 (G-594): adds the empty `madras-world-v1` section; completed stages and extras keep their ids,
## so the open-world graph reads an old save's progress 1:1 (nothing is moved).
const VERSION_KEY := "chennai-save-version"
const VERSION := 3

var path: String
var data: Dictionary = {}
## The version the file had when read (1 for a file from before the key, 0 for no file) and
## whether it was newer than this game knows (then it is left alone).
var read_version := 0
var too_new := false
## Sections this store set itself (`set_section`): they win over the file's copy when writing.
var _set_here: Dictionary[String, bool] = {}
## Sections this store removed (`remove_section`): they stay out of the file when writing.
var _removed: Dictionary[String, bool] = {}


func _init(file_path: String = DEFAULT_PATH) -> void:
	path = file_path


## Read the file; a missing or damaged one gives an empty save. Returns self.
func read() -> SaveStore:
	data = {}
	if FileAccess.file_exists(path):
		var json := JSON.new()
		if json.parse(FileAccess.get_file_as_string(path)) == OK and json.data is Dictionary:
			data = json.data
	_migrate()
	return self


## Bring an older file up to VERSION (in memory; the next write saves it).
func _migrate() -> void:
	if data.is_empty():
		read_version = 0
		return
	var found: Variant = data.get(VERSION_KEY, 1)
	read_version = int(found) if (found is int or found is float) else 1
	if read_version > VERSION:
		too_new = true
		return
	if read_version < 2:
		var p: Variant = data.get(PROGRESS)
		if p is Dictionary:
			var progress_dict: Dictionary = p
			if not progress_dict.has("medals"):
				progress_dict["medals"] = {}
			if not progress_dict.has("flags"):
				progress_dict["flags"] = {}
			if not progress_dict.has("extrasDone"):
				progress_dict["extrasDone"] = []
	if read_version < 3 and not (data.get(WORLD) is Dictionary):
		data[WORLD] = empty_world()


## A new game's open-world section.
static func empty_world() -> Dictionary:
	return {"trust": {}, "messages": {"read": []}, "street_declined": false}


## The open-world section, always with its fields.
func world() -> Dictionary:
	var w: Variant = data.get(WORLD)
	var out := empty_world()
	if w is Dictionary:
		out.merge(w as Dictionary, true)
	if not (out["messages"] is Dictionary):
		out["messages"] = {"read": []}
	if not ((out["messages"] as Dictionary).get("read") is Array):
		(out["messages"] as Dictionary)["read"] = []
	return out


func save_world(w: Dictionary) -> void:
	set_section(WORLD, w.duplicate(true))


## The medals, choices and extra missions finished, as `MissionRunner.extras_state()` has them.
func extras() -> Dictionary:
	var p: Variant = data.get(PROGRESS)
	if not (p is Dictionary):
		return {}
	var d: Dictionary = p
	return {"medals": d.get("medals", {}), "flags": d.get("flags", {}), "extrasDone": d.get("extrasDone", [])}


func save_extras(state: Dictionary) -> void:
	var rest: Variant = data.get(PROGRESS)
	var merged: Dictionary = (rest as Dictionary).duplicate(true) if rest is Dictionary else {}
	merged.merge(state, true)
	data[PROGRESS] = merged


## Write the file (temporary file, then rename). Returns OK or the error.
func write() -> Error:
	if not too_new:
		data[VERSION_KEY] = VERSION
	_keep_other_sections()
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(JSON.stringify(data, " "))
	f.close()
	return DirAccess.rename_absolute(tmp, path)


## Sections other systems saved in the file since this store read it (settings, the heritage journal)
## stay as they are on disk: a store that holds the stage progress would otherwise write over them
## from its older copy. A section this store set itself, and the progress sections, are its own.
func _keep_other_sections() -> void:
	if too_new or not FileAccess.file_exists(path):
		return
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK or not (json.data is Dictionary):
		return
	var on_disk: Dictionary = json.data
	for key: Variant in on_disk:
		var k := str(key)
		if k == VERSION_KEY or _set_here.has(k) or _removed.has(k) or PROGRESS_KEYS.has(k):
			continue
		data[k] = on_disk[key]


func section(key: String, fallback: Variant = null) -> Variant:
	return data.get(key, fallback)


func set_section(key: String, value: Variant) -> void:
	_set_here[key] = true
	_removed.erase(key)
	data[key] = value


## The sections this store owns and would write over the file's copy (the progress sections and
## those it set): what an autosave takes from memory, the rest it reads from the file (G-1163).
func own_sections() -> Dictionary:
	var out: Dictionary = {}
	for k: Variant in data:
		var key := str(k)
		if PROGRESS_KEYS.has(key) or _set_here.has(key):
			out[key] = data[k]
	return out


## Take a section out of the file at the next write (loading a slot that never had it, G-1163).
func remove_section(key: String) -> void:
	_removed[key] = true
	_set_here.erase(key)
	data.erase(key)


## Autosave (G-1163): copy the live game into the rolling AUTOSAVE slot, off the main thread
## (`SaveSlots.write_async`). The game calls it after every job, on leaving a vehicle and after a
## respawn; `reason` says which ("job", "vehicle", "respawn", ...) and is kept in the slot's meta.
## Returns false only when it could not be started.
static func autosave(reason: String) -> bool:
	return SaveSlots.write_async(SaveSlots.AUTOSAVE, reason)


## What the title's CONTINUE row says (G-1163): the game CONTINUE resumes, which is the live file
## (it is at least as new as any slot, since every slot is a copy of it); when the live file holds no
## game but a slot does (the file was lost or damaged), the latest slot, which CONTINUE must load
## first: `load_slot` is that slot (0 is the autosave), -1 when CONTINUE just plays the live file.
## {has_save, continue_line, stage, money, stages_done, stage_count, slot (the slot the live game came
## from or was last saved to, 0 none), load_slot (-1: nothing to load)}. `game`: the content when the
## caller has it (else it is loaded once). Main thread (it translates).
static func continue_summary(game: GameContent = null, live_file: String = DEFAULT_PATH, slots_dir: String = SaveSlots.DEFAULT_DIR) -> Dictionary:
	var slots := SaveSlots.new(live_file, SaveBackend.new(slots_dir))
	var out := {"has_save": false, "continue_line": "", "stage": 0, "money": 0, "stages_done": 0, "stage_count": 0, "slot": 0, "load_slot": -1}
	var c := game if game != null else SaveSlots.content()
	var live := SaveStore.new(live_file).read()
	var d: Dictionary = {}
	if not live.progress().is_empty():
		d = SaveSlots.describe(SaveSlots.game_sections(live.data), c)
		out["slot"] = slots.current()
	else:
		var latest := slots.latest()
		if latest.is_empty():
			return out
		d = latest["meta"]
		out["slot"] = int(latest["slot"])
		out["load_slot"] = int(latest["slot"])
	out["has_save"] = true
	for k: String in ["stage", "money", "stages_done", "stage_count"]:
		out[k] = int(d.get(k, 0))
	var where: Variant = Tr.ref("title.stage", [out["stage"]]) if int(out["stage"]) > 0 else Tr.ref("title.free_roam")
	out["continue_line"] = Tr.line("title.continue_line", [where, MissionSession.rupees(int(out["money"])), out["stages_done"], out["stage_count"]])
	return out


## The stage progress {completed, money} as MissionRunner takes it, or {} for a new game
## (the TS `loadProgress`: both fields must be there and of the right type).
func progress() -> Dictionary:
	var value: Variant = data.get(PROGRESS)
	if not (value is Dictionary):
		return {}
	var p: Dictionary = value
	var completed: Variant = p.get("completed")
	var money: Variant = p.get("money")
	if completed is Array and (money is float or money is int):
		var ids: Array = []
		for id: Variant in completed:
			ids.append(str(id))
		return {"completed": ids, "money": money}
	return {}


## Store MissionRunner.progress(), keeping the save's other fields (the `life` state).
func save_progress(progress_now: Dictionary) -> void:
	var rest: Variant = data.get(PROGRESS)
	var merged: Dictionary = (rest as Dictionary).duplicate(true) if rest is Dictionary else {}
	merged.merge(progress_now, true)
	data[PROGRESS] = merged
