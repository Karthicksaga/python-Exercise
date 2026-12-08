class_name BusStopTable
extends RefCounted
## The bus stops of `world/transit/transit.json` (OpenStreetMap, written by `tools/geo cli transit`)
## as the street needs them (decision G-930): where each stop is, its English and Tamil names
## exactly as OSM maps them (`name`, `name:ta`), and the route numbers of the mapped route relations
## that call there. Plain data, read once and shared (safe from worker threads, like `RoadNamesTa`).
##
## Two uses: the stops a tile's index does not hold (OSM `public_transport=stop_position` and
## `platform` features, where the bus really stops) become shelters too (`places_in`), and every
## shelter finds its Tamil name and route numbers here (`lookup`). Nothing is translated or invented:
## a stop with no `name:ta` has no Tamil name, a stop no mapped route calls at has no numbers.

const PATH := "res://world/transit/transit.json"
## Stop kinds in the file (index 6 of a stop row).
const KINDS: Array[StringName] = [&"pole", &"platform", &"position", &"station"]
## Side of the lookup squares, metres.
const CELL := 100.0
## Most route numbers a stop keeps (the plate's width).
const MAX_ROUTES := 6


class Entry:
	extends RefCounted
	var position: Vector2 = Vector2.ZERO
	var name: String = ""
	var name_ta: String = ""
	var kind: StringName = &"pole"
	var routes: PackedStringArray = PackedStringArray()


var entries: Array[Entry] = []
var error: String = ""
var _cells: Dictionary[Vector2i, PackedInt32Array] = {}

static var _shared: BusStopTable = null
static var _lock := Mutex.new()


## The one shared table (read on first use).
static func shared() -> BusStopTable:
	_lock.lock()
	if _shared == null:
		_shared = load_file()
	var out := _shared
	_lock.unlock()
	return out


static func load_file(path: String = PATH) -> BusStopTable:
	var out := BusStopTable.new()
	if not FileAccess.file_exists(path):
		out.error = "%s is missing." % path
		return out
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary:
		out.error = "%s is not a JSON object." % path
		return out
	out._read(parsed as Dictionary)
	return out


## Builds the table from a parsed transit document (also used by tests with small documents).
static func from_doc(doc: Dictionary) -> BusStopTable:
	var out := BusStopTable.new()
	out._read(doc)
	return out


func _read(doc: Dictionary) -> void:
	for row: Variant in doc.get("stops", []):
		var r := row as Array
		if r == null or r.size() < 7:
			continue
		var e := Entry.new()
		e.position = Vector2(float(r[1]), float(r[2]))
		e.name = str(r[3]) if r[3] != null else ""
		e.name_ta = str(r[4]) if r[4] != null else ""
		e.kind = KINDS[clampi(int(r[6]), 0, KINDS.size() - 1)]
		entries.append(e)
	for item: Variant in doc.get("routes", []):
		var d := item as Dictionary
		if d == null:
			continue
		var ref := str(d.get("ref", "")).strip_edges()
		if ref == "":
			continue
		for i: Variant in d.get("stops", []):
			var k := int(i)
			if k >= 0 and k < entries.size():
				var e := entries[k]
				if not e.routes.has(ref) and e.routes.size() < MAX_ROUTES:
					e.routes.append(ref)
	for k in entries.size():
		var c := _cell(entries[k].position)
		if not _cells.has(c):
			_cells[c] = PackedInt32Array()
		_cells[c].append(k)


static func _cell(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / CELL), floori(p.y / CELL))


## The nearest stop (not a railway station) within `within` metres, or null.
func lookup(p: Vector2, within: float = 40.0) -> Entry:
	var best: Entry = null
	var best_d := within * within
	var c := _cell(p)
	var reach := ceili(within / CELL)
	for dx in range(-reach, reach + 1):
		for dz in range(-reach, reach + 1):
			for k: int in (_cells.get(c + Vector2i(dx, dz), PackedInt32Array()) as PackedInt32Array):
				var e := entries[k]
				if e.kind == &"station":
					continue
				var d := e.position.distance_squared_to(p)
				if d < best_d:
					best_d = d
					best = e
	return best


## Route numbers of the stops within `within` metres of `p` (the pole of one side of the road
## and the stop position in the lane are often mapped apart), each once, at most MAX_ROUTES.
func routes_near(p: Vector2, within: float = 40.0) -> PackedStringArray:
	var out := PackedStringArray()
	var c := _cell(p)
	var reach := ceili(within / CELL)
	for dx in range(-reach, reach + 1):
		for dz in range(-reach, reach + 1):
			for k: int in (_cells.get(c + Vector2i(dx, dz), PackedInt32Array()) as PackedInt32Array):
				var e := entries[k]
				if e.position.distance_to(p) > within:
					continue
				for r in e.routes:
					if not out.has(r) and out.size() < MAX_ROUTES:
						out.append(r)
	return out


## Stops in `rect` that `known` (the index's mapped stops) does not already have within
## `dedupe` metres: the stop positions and platforms, as Places of kind &"bus_stop".
func places_in(rect: Rect2, known: Array[Place], dedupe: float = 30.0) -> Array[Place]:
	var out: Array[Place] = []
	var near_known: Array[Vector2] = []
	for p in known:
		if rect.grow(dedupe).has_point(p.position):
			near_known.append(p.position)
	for e in entries:
		if e.kind == &"station" or e.kind == &"pole" or not rect.has_point(e.position):
			continue
		var twin := false
		for q in near_known:
			if q.distance_to(e.position) < dedupe:
				twin = true
				break
		if twin:
			continue
		var place := Place.new()
		place.position = e.position
		place.name = e.name
		place.kind = &"bus_stop"
		out.append(place)
		near_known.append(e.position)
	return out
