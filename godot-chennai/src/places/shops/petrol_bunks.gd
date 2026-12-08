class_name PetrolBunks
extends RefCounted
## Where the petrol bunks stand (G-1711): `data/shops/petrol_bunks.json`, written by
## `tools/shops/bake_shops.gd` from the map's fuel stations (OpenStreetMap `amenity=fuel`) that have
## room for a forecourt beside their road, plus one on the start streets. Each bunk: its forecourt
## centre (world metres), the yaw its front faces the road with (`atan2(n.x, n.y)`, as the shop
## fronts) and its size (&"full": forecourt, canopy, two islands, kiosk; &"compact": one island
## under the canopy). Pure data: worker-thread safe.

const PATH := "res://data/shops/petrol_bunks.json"
## Half sizes of the forecourt (x across the front, z deep) by size, metres.
const HALF: Dictionary[StringName, Vector2] = {&"full": Vector2(8.0, 7.0), &"compact": Vector2(6.0, 4.5)}
## The square size of the index, metres.
const GRID := 1000.0


class Bunk:
	extends RefCounted
	var id: int = 0
	var at: Vector2 = Vector2.ZERO
	var yaw: float = 0.0
	var size: StringName = &"full"
	## True for a mapped station (OpenStreetMap), false for the one added on the start streets.
	var mapped: bool = true

	func normal() -> Vector2:
		return Vector2(sin(yaw), cos(yaw))

	## A point of the bunk's frame (x right as seen from the road, z towards the road) in world metres.
	func to_world(x: float, z: float) -> Vector2:
		var n := normal()
		return at + Vector2(n.y, -n.x) * x + n * z

	## The point in the bunk's frame (inverse of `to_world`).
	func to_local(p: Vector2) -> Vector2:
		var n := normal()
		var d := p - at
		return Vector2(d.dot(Vector2(n.y, -n.x)), d.dot(n))

	## Whether a world point is on the forecourt (with a margin, metres).
	func contains(p: Vector2, margin: float = 0.0) -> bool:
		var l := to_local(p)
		var h: Vector2 = HALF.get(size, HALF[&"full"])
		return absf(l.x) <= h.x + margin and absf(l.y) <= h.y + margin

	## Where the pump islands stand (bunk frame x, z).
	func islands() -> Array[Vector2]:
		if size == &"compact":
			return [Vector2(0.0, 0.0)]
		return [Vector2(0.0, 1.45), Vector2(0.0, -1.45)]


var bunks: Array[Bunk] = []
var error: String = ""
var _grid: Dictionary[Vector2i, Array] = {}


static func load_file(path: String = PATH) -> PetrolBunks:
	var out := PetrolBunks.new()
	if not FileAccess.file_exists(path):
		out.error = "%s is missing." % path
		return out
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK or typeof(json.data) != TYPE_DICTIONARY:
		out.error = "%s could not be read." % path
		return out
	for row: Variant in (json.data as Dictionary).get("bunks", []):
		if row is Dictionary:
			var d: Dictionary = row
			out.add(Vector2(float(d.get("x", 0.0)), float(d.get("z", 0.0))), float(d.get("yaw", 0.0)), StringName(str(d.get("size", "full"))), bool(d.get("mapped", true)))
	return out


func add(at: Vector2, yaw: float, size: StringName = &"full", mapped: bool = true) -> Bunk:
	var b := Bunk.new()
	b.id = bunks.size()
	b.at = at
	b.yaw = yaw
	b.size = size if HALF.has(size) else &"full"
	b.mapped = mapped
	bunks.append(b)
	var key := Vector2i(floori(at.x / GRID), floori(at.y / GRID))
	if not _grid.has(key):
		_grid[key] = []
	(_grid[key] as Array).append(b)
	return b


## The bunks within `radius` metres of `p`.
func near(p: Vector2, radius: float) -> Array[Bunk]:
	var out: Array[Bunk] = []
	var lo := Vector2i(floori((p.x - radius) / GRID), floori((p.y - radius) / GRID))
	var hi := Vector2i(floori((p.x + radius) / GRID), floori((p.y + radius) / GRID))
	for gx in range(lo.x, hi.x + 1):
		for gz in range(lo.y, hi.y + 1):
			for b: Bunk in _grid.get(Vector2i(gx, gz), []):
				if b.at.distance_to(p) <= radius:
					out.append(b)
	return out


## The nearest bunk to `p` (null when there is none).
func nearest(p: Vector2) -> Bunk:
	var best: Bunk = null
	var best_d := INF
	for b in bunks:
		var d := b.at.distance_squared_to(p)
		if d < best_d:
			best_d = d
			best = b
	return best


## The bunk whose forecourt holds `p`, or null.
func at_point(p: Vector2, margin: float = 1.0) -> Bunk:
	for b in near(p, 20.0):
		if b.contains(p, margin):
			return b
	return null
