class_name FloodGround
extends RefCounted
## How high the city sits above the monsoon flood's datum (decision G-1430): pure logic, read-only
## after `add_places`, so it is safe on worker threads. The world is drawn flat, so the flood's
## low and high ground is a "lift" in metres per named area (`assets/flood/flood_zones.json`,
## estimated game tuning: river banks and the low south flood first, Anna Nagar and Guindy stay
## dry), blended between the nearest areas so the water's edge runs smoothly across the city.
## Water stands `level - lift` deep where that is positive (`FloodCycle.level`).

const ZONES_PATH := "res://assets/flood/flood_zones.json"
const DEFAULT_LIFT := 1.4
## The nearest areas blended at a point, and how far they count (metres).
const NEAREST := 4
const REACH := 3000.0
const CELL := 1000.0

var default_lift: float = DEFAULT_LIFT
## Area name → lift (metres).
var lifts: Dictionary[String, float] = {}
var _cells: Dictionary[Vector2i, PackedVector3Array] = {}
var _seen: Dictionary[String, bool] = {}
var _count: int = 0
## The listed areas added so far: {name, position, lift} (rescue sites and relief camps, G-1432).
var areas: Array[Dictionary] = []


## The zones file as {default_lift, lifts}; empty lifts when it is missing.
static func load_zones(path: String = ZONES_PATH) -> Dictionary:
	var text := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text) if text != "" else null
	return parsed if parsed is Dictionary else {}


func _init(zones: Dictionary = {}) -> void:
	default_lift = float(zones.get("default_lift", DEFAULT_LIFT))
	var table: Variant = zones.get("lifts", {})
	if table is Dictionary:
		for key: Variant in table:
			lifts[str(key)] = float(table[key])


## Adds the named areas that the zones list (`Place`s with a name and a position); one already
## added is skipped, and unlisted ones are left out (most of the map's 800-odd areas are small
## neighbourhoods: they would drown the listed ones; the default fills the gaps instead). Call it on
## the main thread or before handing the ground to workers.
func add_places(places: Array) -> int:
	var added := 0
	for p: Variant in places:
		var place := p as Place
		if place == null or not lifts.has(place.name):
			continue
		var key := "%s@%d,%d" % [place.name, roundi(place.position.x), roundi(place.position.y)]
		if _seen.has(key):
			continue
		_seen[key] = true
		add_point(place.position, lifts[place.name])
		areas.append({"name": place.name, "position": place.position, "lift": lifts[place.name]})
		added += 1
	return added


## One point of known lift (tests and places).
func add_point(at: Vector2, lift: float) -> void:
	var cell := Vector2i(floori(at.x / CELL), floori(at.y / CELL))
	var list: PackedVector3Array = _cells.get(cell, PackedVector3Array())
	list.append(Vector3(at.x, at.y, lift))
	_cells[cell] = list
	_count += 1


func point_count() -> int:
	return _count


## The lift at a world point: the nearest areas blended by inverse squared distance; the default
## where none is within REACH.
func lift_at(at: Vector2) -> float:
	var near: Array[Vector2] = []  # (distance², lift), kept sorted, at most NEAREST
	var span := ceili(REACH / CELL)
	var cx := floori(at.x / CELL)
	var cz := floori(at.y / CELL)
	var reach2 := REACH * REACH
	for i in range(-span, span + 1):
		for k in range(-span, span + 1):
			var list: PackedVector3Array = _cells.get(Vector2i(cx + i, cz + k), PackedVector3Array())
			for p in list:
				var d2 := Vector2(p.x, p.y).distance_squared_to(at)
				if d2 > reach2:
					continue
				if d2 < 1.0:
					return p.z
				if near.size() < NEAREST or d2 < near[near.size() - 1].x:
					var j := near.size()
					while j > 0 and near[j - 1].x > d2:
						j -= 1
					near.insert(j, Vector2(d2, p.z))
					if near.size() > NEAREST:
						near.resize(NEAREST)
	if near.is_empty():
		return default_lift
	var sum := 0.0
	var weight := 0.0
	for n in near:
		# Fades to the default towards REACH, so a lone far area does not set a whole region.
		var fade := 1.0 - n.x / reach2
		var w := fade / n.x
		sum += w * n.y
		weight += w
	var edge := 1.0 / reach2
	return (sum + edge * default_lift) / (weight + edge)


## Water depth at a world point for a flood datum, metres (0 where dry).
func depth_at(at: Vector2, level: float) -> float:
	return maxf(level - lift_at(at), 0.0)


## Share of walking and running speed left wading this deep (G-1431): knee-deep slows to 0.6,
## waist-deep to 0.3, chest-deep and over to 0.15.
static func walk_scale(depth: float) -> float:
	if depth < 0.1:
		return 1.0
	if depth < 0.5:
		return lerpf(1.0, 0.6, (depth - 0.1) / 0.4)
	if depth < 1.0:
		return lerpf(0.6, 0.3, (depth - 0.5) / 0.5)
	if depth < 1.3:
		return lerpf(0.3, 0.15, (depth - 1.0) / 0.3)
	return 0.15
