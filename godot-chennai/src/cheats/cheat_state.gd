class_name CheatState
extends RefCounted
## Cheat settings and the "cheats used" mark, saved in the save file's own section
## `chennai-cheats-v1` (additive, like `DebugSettings`): the master switch (default ON) and
## whether this save has ever used a cheat, with how many times and which. Stats that should
## not count cheated play (medals, a leaderboard later) read `counts_for_stats()`.
## Pure data and persistence, no nodes.

signal changed

const SECTION := "chennai-cheats-v1"
const VERSION := 1

## The master switch in Settings: off, every code is refused.
var enabled: bool = true
## Show the cheat hints (the list of numbers) in the dialer: off unless the player turns it on.
var hints: bool = false
var used: bool = false
var count: int = 0
var ids: Array[String] = []
var path: String = SaveStore.DEFAULT_PATH

static var _shared: CheatState = null


static func shared() -> CheatState:
	if _shared == null:
		_shared = CheatState.new()
		_shared.load_saved()
	return _shared


static func reset_shared() -> void:
	_shared = null


## True while no cheat has been used in this save: only then should achievements and
## leaderboard-style stats count.
func counts_for_stats() -> bool:
	return not used


func to_dict() -> Dictionary:
	return {"version": VERSION, "enabled": enabled, "hints": hints, "used": used, "count": count, "ids": ids.duplicate()}


func from_dict(d: Dictionary) -> void:
	var e: Variant = d.get("enabled", true)
	enabled = e if e is bool else true
	var h: Variant = d.get("hints", false)
	hints = h if h is bool else false
	var u: Variant = d.get("used", false)
	used = u if u is bool else false
	var c: Variant = d.get("count", 0)
	count = maxi(0, int(c)) if (c is int or c is float) else 0
	ids.clear()
	var list: Variant = d.get("ids", [])
	if list is Array:
		for v: Variant in list as Array:
			ids.append(str(v))
	changed.emit()


func load_saved() -> void:
	var v: Variant = SaveStore.new(path).read().section(SECTION)
	if v is Dictionary:
		from_dict(v as Dictionary)


func save() -> void:
	var store := SaveStore.new(path).read()
	store.set_section(SECTION, to_dict())
	store.write()


func set_enabled(on: bool) -> void:
	if enabled == on:
		return
	enabled = on
	save()
	changed.emit()


func set_hints(on: bool) -> void:
	if hints == on:
		return
	hints = on
	save()
	changed.emit()


## A cheat ran: the save is marked.
func mark_used(cheat_id: String) -> void:
	used = true
	count += 1
	if not ids.has(cheat_id):
		ids.append(cheat_id)
	save()
	changed.emit()


## For a NEW GAME: the new save starts clean (the master switch stays).
func clear_used() -> void:
	used = false
	count = 0
	ids.clear()
	save()
	changed.emit()
