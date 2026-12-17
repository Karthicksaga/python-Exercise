class_name StationSites
extends RefCounted
## Where the stations' invented parts stand clear of every track and carriageway (G-1976): read once
## from `data/places/station_sites.json`, which `tools/rail/bake_station_sites.gd` writes from the whole
## map. Per drawn platform (`Platform.key`): `flip` (1: it stands on the other side of its track than the
## rail file says, which put it over the neighbouring one) and `width` of its deck, `from`/`to` how much further the
## footbridge reaches at each end (-1: no street stair there), `office` how much further out the
## booking office stands (-1: none), `option`/`reach` of the viaduct's stair, `s`: the stop moved along its line, `drop` (1): no deck (G-2401).

const PATH := "res://data/places/station_sites.json"

## True while the baker measures the layout without them.
static var off: bool = false
static var _rows: Dictionary = {}
static var _read: bool = false
static var _lock := Mutex.new()


static func forget() -> void:
	_lock.lock()
	_read = false
	_rows = {}
	_lock.unlock()


static func value(key: String, what: String, fallback: float) -> float:
	if off:
		return fallback
	_lock.lock()
	if not _read:
		_read = true
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH)) if FileAccess.file_exists(PATH) else null
		_rows = parsed if parsed is Dictionary else {}
	var row: Dictionary = _rows.get(key, {})
	_lock.unlock()
	return float(row.get(what, fallback))
