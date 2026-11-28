class_name RoadNamesTa
extends RefCounted
## Tamil names of roads, bridges and flyovers as OpenStreetMap maps them (`name:ta` of the way whose
## `name` is the key), from `data/geo/road_tags_ta.json` (committed with the world, © OpenStreetMap
## contributors). `roads.bin` keeps only `name`; this is where a bridge's name board finds its Tamil
## line (G-570). A name with no entry has no Tamil line: nothing is translated or invented here.

const PATH := "res://data/geo/road_tags_ta.json"

var by_name: Dictionary[String, String] = {}
var error: String = ""

static var _shared: RoadNamesTa = null
static var _lock := Mutex.new()


## The one shared table (loaded on first use, safe from worker threads).
static func shared() -> RoadNamesTa:
	_lock.lock()
	if _shared == null:
		_shared = load_file()
	var out := _shared
	_lock.unlock()
	return out


static func load_file(path: String = PATH) -> RoadNamesTa:
	var out := RoadNamesTa.new()
	var json := JSON.new()
	if not FileAccess.file_exists(path) or json.parse(FileAccess.get_file_as_string(path)) != OK or typeof(json.data) != TYPE_DICTIONARY:
		out.error = "%s could not be read." % path
		return out
	var roads: Variant = (json.data as Dictionary).get("roads", {})
	if typeof(roads) != TYPE_DICTIONARY:
		return out
	var table := roads as Dictionary
	for key: Variant in table:
		var entry: Variant = table[key]
		if typeof(entry) == TYPE_DICTIONARY:
			var ta := str((entry as Dictionary).get("ta", "")).strip_edges()
			if ta != "":
				out.by_name[str(key)] = ta
	return out


## The mapped Tamil name of a road named `name`, or "".
func tamil_of(name: String) -> String:
	return by_name.get(name, "")
