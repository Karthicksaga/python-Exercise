class_name GroundSurface
extends RefCounted
## The height of the ground as it is DRAWN, anywhere in the streamed city (decision G-530): the
## one answer for everything that stands on the street without a physics body of its own
## (walkers, crowd people, drivers' feet, the NPCs' and the player's visible figure).
##
## Physics keeps the world flat (`WorldBoundaryShape3D` at y = 0, G-55) and only decks and
## platforms have colliders, while `GroundMeshes` draws every layer a little above the earth:
## verges at 3.5 cm, carriageways at 6 to 10 cm by class and surface (`road_y`), footpath slabs
## at 12 cm, kerbs at 15 cm, bus platforms at 18 cm, flyover decks at their height plus the
## carriageway's. A figure placed at the physics height or by one rule of thumb (the old
## `RoadHeights.footpath_height_at`: "12 cm beside any main road") floated where the slab is cut
## (junction approaches, bus stops, road ends, Low quality without road detail) and sank into
## carriageways and platforms. The owner's screenshots of 27 Nov showed both.
##
## Two sources, both exact by construction:
## - **Patches** the chunk builders hand over when a chunk is shown: the top faces of every kerb
##   run and footpath slab (`GroundMeshes.kerbs`), park and sand covers, and every platform slab
##   (`DetailMeshes._slab`), as world polygons with their height. Kept in 16 m buckets.
## - **The layout's roads** for the flat ribbons, with the same rules `GroundMeshes.build` draws
##   them by: carriageway height by kind and surface, the verge width by `RoadStyle`, footways,
##   and raised roads at their own height (`Road.height_at`) plus the carriageway.
## The highest surface under the point that a body at `near_y` could stand on wins (a figure
## under a flyover stays on the ground, one on the deck stays on the deck, as `RoadHeights`).
##
## Main-thread object: chunks are added and removed from the streamer's signals and queries come
## from the frame; the AI thread never reads it (an agent's own `y` is the deck height only).

## Side of a bucket, metres.
const BUCKET := 16.0
## Roads this far from a point can still cover it (the widest carriageway plus its verge).
const ROAD_REACH := 22.0
## Margin past a raised carriageway's edge that still counts as the deck (parapet), metres.
const DECK_EDGE := 0.6

var layouts: CityLayouts
## True when the chunks were built with road detail (footpath slabs, dust verges); false draws
## the Three.js-style paving beside main roads instead (`GroundMeshes.build` without a plan).
var road_detail: bool = true
var _polys: Dictionary[int, PackedVector2Array] = {}
var _ys: Dictionary[int, float] = {}
var _buckets: Dictionary[Vector2i, PackedInt32Array] = {}
var _by_chunk: Dictionary[Vector2i, PackedInt32Array] = {}
var _rural: Dictionary[Vector2i, bool] = {}
var _next_id: int = 0
## Patches in all, for tests and the HUD.
var patch_count: int = 0


static func create(with_layouts: CityLayouts, with_road_detail: bool = true) -> GroundSurface:
	var s := GroundSurface.new()
	s.layouts = with_layouts
	s.road_detail = with_road_detail
	return s


## Takes a shown chunk's raised top faces (world polygons and their heights) and whether the
## chunk is open country (no kerbs, a narrower verge, G-314).
func add_chunk(cell: Vector2i, tops: Array[PackedVector2Array], ys: PackedFloat32Array, rural: bool) -> void:
	if _by_chunk.has(cell):
		remove_chunk(cell)
	var ids := PackedInt32Array()
	for i in mini(tops.size(), ys.size()):
		var poly := tops[i]
		if poly.size() < 3 or ys[i] <= 0.0:
			continue
		var id := _next_id
		_next_id += 1
		_polys[id] = poly
		_ys[id] = ys[i]
		ids.append(id)
		var lo := poly[0]
		var hi := poly[0]
		for p in poly:
			lo = lo.min(p)
			hi = hi.max(p)
		for bx in range(floori(lo.x / BUCKET), floori(hi.x / BUCKET) + 1):
			for bz in range(floori(lo.y / BUCKET), floori(hi.y / BUCKET) + 1):
				var key := Vector2i(bx, bz)
				if not _buckets.has(key):
					_buckets[key] = PackedInt32Array()
				_buckets[key].append(id)
	_by_chunk[cell] = ids
	_rural[cell] = rural
	patch_count += ids.size()


func remove_chunk(cell: Vector2i) -> void:
	var ids: PackedInt32Array = _by_chunk.get(cell, PackedInt32Array())
	if ids.is_empty():
		_by_chunk.erase(cell)
		_rural.erase(cell)
		return
	var gone: Dictionary[int, bool] = {}
	for id in ids:
		gone[id] = true
		_polys.erase(id)
		_ys.erase(id)
	for key: Vector2i in _buckets.keys():
		var list: PackedInt32Array = _buckets[key]
		var kept := PackedInt32Array()
		for id in list:
			if not gone.has(id):
				kept.append(id)
		if kept.is_empty():
			_buckets.erase(key)
		elif kept.size() != list.size():
			_buckets[key] = kept
	patch_count -= ids.size()
	_by_chunk.erase(cell)
	_rural.erase(cell)


func has_chunk(cell: Vector2i) -> bool:
	return _by_chunk.has(cell)


## Height of the drawn ground at world point p for something standing at about `near_y`: the
## highest surface not more than `step_up` above it (0 where nothing is drawn: bare earth).
func height_at(p: Vector2, near_y: float = 0.0, step_up: float = 1.0) -> float:
	var ceiling := near_y + step_up
	var best := _ribbons_at(p, ceiling)
	var key := Vector2i(floori(p.x / BUCKET), floori(p.y / BUCKET))
	for id: int in _buckets.get(key, PackedInt32Array()):
		var y: float = _ys[id]
		if y <= best or y > ceiling:
			continue
		if Geometry2D.is_point_in_polygon(p, _polys[id]):
			best = y
	return best


## The flat road layers under p by the layout's roads (`GroundMeshes.build` rules), or 0.
func _ribbons_at(p: Vector2, ceiling: float) -> float:
	if layouts == null:
		return 0.0
	var cell := layouts.source.cell_at(p)
	var layout := layouts.layout_for(cell)
	var rural: bool = _rural.get(cell, false)
	var found: Array[float] = [0.0]
	var detail := road_detail
	layout.segments_near(p, ROAD_REACH, func(ri: int, i: int) -> bool:
		var road := layout.roads[ri]
		if road.tunnel:
			return false
		var a := road.points[i]
		var b := road.points[i + 1]
		var ab := b - a
		var len2 := ab.length_squared()
		var t := 0.0 if len2 < 1e-9 else clampf((p - a).dot(ab) / len2, 0.0, 1.0)
		var d := (a + ab * t).distance_to(p)
		var half := road.width / 2.0
		var y := 0.0
		if road.is_raised():
			var h := road.height_at(i, t)
			if d > half + (DECK_EDGE if h > 0.02 else 0.0):
				return false
			y = h + (GroundMeshes.Y_FOOTWAY if road.kind == &"footway" else GroundMeshes.Y_ROAD)
		elif road.kind == &"footway":
			if d >= half:
				return false
			y = GroundMeshes.Y_FOOTWAY
		elif d < half:
			var surface := RoadStyle.surface(road, rural) if detail else CityAtlas.GROUND_ASPHALT
			y = GroundMeshes.road_y(road.kind, road.is_main(), surface)
		else:
			var verge := 0.0
			if detail:
				var style := RoadStyle.of(road)
				verge = RoadStyle.rural(road).verge if (rural and style.klass == RoadStyle.ARTERIAL) else style.verge
			elif road.is_main():
				verge = 2.5
			if d >= half + verge:
				return false
			y = GroundMeshes.Y_VERGE
		if y > found[0] and y <= ceiling:
			found[0] = y
		return false)
	return found[0]
