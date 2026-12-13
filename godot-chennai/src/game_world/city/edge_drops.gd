class_name EdgeDrops
extends RefCounted
## Buildings left out because they stand in one of the next chunk's (G-1978). `BuildingOverlap` works
## within one chunk; a footprint reaching over the chunk's line into a neighbour's is only seen with
## both chunks read, so `tests/tools/world_collision_audit.gd --mode=edges` finds them over the whole
## map once and writes `data/places/edge_drops.json`: per dataset the source ids to leave out (never
## an OpenStreetMap building: another dataset's loses to it, else the smaller of two). One dictionary
## lookup a building at run time. Read once, any thread.

const PATH := "res://data/places/edge_drops.json"

## True while the audit looks for them.
static var off: bool = false
static var _ids: Dictionary[StringName, Dictionary] = {}
static var _read: bool = false
static var _lock := Mutex.new()


static func load_ids() -> Dictionary[StringName, Dictionary]:
	_lock.lock()
	if not _read:
		_read = true
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH)) if FileAccess.file_exists(PATH) else null
		if parsed is Dictionary and (parsed as Dictionary).get("delta") is Dictionary:
			var doc: Dictionary = (parsed as Dictionary)["delta"]
			for source: String in doc:
				var set_of: Dictionary[int, bool] = {}
				for id in decode(doc[source] as Array):
					set_of[id] = true
				_ids[StringName(source)] = set_of
	_lock.unlock()
	return _ids


## Sorted ids as the file keeps them: the first, then each one's step from the one before (the
## shipped file keeps to the data budget, `test_export_data`).
static func encode(ids: Array) -> Array[int]:
	var sorted: Array[int] = []
	for id: Variant in ids:
		sorted.append(int(id))
	sorted.sort()
	var out: Array[int] = []
	for i in sorted.size():
		out.append(sorted[i] - (sorted[i - 1] if i > 0 else 0))
	return out


static func decode(steps: Array) -> Array[int]:
	var out: Array[int] = []
	var at := 0
	for s: Variant in steps:
		at += int(s)
		out.append(at)
	return out


## The file's text for `doc` (per dataset, its ids).
static func to_text(doc: Dictionary) -> String:
	var packed: Dictionary = {}
	for key: String in doc:
		packed[key] = encode(doc[key] as Array)
	return JSON.stringify({"note": "Per dataset the source ids, each after the first as its step from the one before", "delta": packed}) + "\n"


## `buildings` without the ones that stand in a neighbouring chunk's.
static func apply(buildings: Array[Building]) -> Array[Building]:
	if off:
		return buildings
	var ids := load_ids()
	if ids.is_empty():
		return buildings
	var out: Array[Building] = []
	for b in buildings:
		if b.fusion_source != &"osm" and ids.has(b.fusion_source) and ids[b.fusion_source].has(b.source_id):
			continue
		out.append(b)
	return out
