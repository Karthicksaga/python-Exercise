class_name StreetDressing
extends RefCounted
## Street dressing (decision G-918): benches, waste bins, cone pairs, pedestrian guard rails at big
## junctions and blue 200-litre water drums, placed by rule along the roads of a chunk. OSM maps
## very few of these (85 benches and 62 bins in the whole world, `docs/osm-detail.md`), so this is
## invented, deterministic per road (`CityHash` of the way and the slot) so chunks agree.
##
## Rules by road class (`RoadStyle`):
## - arterial in town (not rural, not raised): a slot every ARTERIAL_PITCH metres on each side;
##   a bench at the back of footpaths of 2 m and more (BENCH_SHARE), a bin by the kerb (BIN_SHARE),
##   a pair of cones by the kerb (CONE_SHARE: kept spaces in front of shops). Primary, trunk and wide
##   secondary roads get RAILS guard rail sections along the kerb either side of every junction.
## - residential: a slot every RESIDENTIAL_PITCH metres on each side; a water drum at the back of
##   the verge (DRUM_SHARE), a bin (BIN_SHARE_RES).
## - lanes, flyovers, bridges and roads on another layer, footways, rural roads: nothing.
## Never: on any carriageway (with ROAD_MARGIN), within a junction's clearance or a road's end,
## inside a building, within BUS_CLEAR of a bus shelter, ZEBRA_CLEAR of a crossing or speed breaker,
## TREE_CLEAR of a tree. Plain data: runs on a worker thread.

const KINDS: Array[StringName] = [&"bench", &"bin", &"cone", &"rail", &"drum"]
const ARTERIAL_PITCH := 24.0
const RESIDENTIAL_PITCH := 30.0
const BENCH_SHARE := 0.15
const BIN_SHARE := 0.22
const CONE_SHARE := 0.04
const DRUM_SHARE := 0.07
const BIN_SHARE_RES := 0.10
## Guard rail sections either side of a junction, and the width of one (the RDF1 crowd rail).
const RAILS := 2
const RAIL_WIDTH := 1.846
const RAIL_MIN_WIDTH := 9.0
const ROAD_MARGIN := 0.25
const BUILDING_MARGIN := 0.35
const BUS_CLEAR := 12.0
const ZEBRA_CLEAR := 4.0
const TREE_CLEAR := 1.1
## No slot this close to a road's ends (where junctions of minor roads usually are), metres.
const END_CLEAR := 10.0
const SALT := 211


class Item:
	extends RefCounted
	var kind: StringName = &""
	var position: Vector2 = Vector2.ZERO
	## Godot yaw of the model: benches, bins and drums look with -Z at the road; cones and rails
	## run with +X along it.
	var yaw: float = 0.0

	static func make(k: StringName, p: Vector2, y: float) -> Item:
		var it := Item.new()
		it.kind = k
		it.position = p
		it.yaw = y
		return it


## What one chunk's roads carry. `buildings`/`boxes` the buildings round it, `trees` its trees,
## `rural` a chunk with few buildings (`RoadDetail.RURAL_BUILDINGS`).
static func for_chunk(layout: CityLayout, cell: Vector2i, buildings: Array[Building], boxes: Array[Rect2], trees: Array[WorldTree], rural: bool) -> Array[Item]:
	var out: Array[Item] = []
	if layout == null:
		return out
	var avoid := PackedVector3Array()
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var c := cell + Vector2i(dx, dz)
			for sh: StreetFurniture.Shelter in layout.shelters.get(c, []):
				avoid.append(Vector3(sh.position.x, sh.position.y, BUS_CLEAR))
			for sp: WorldSpot in layout.spots_in(c):
				avoid.append(Vector3(sp.position.x, sp.position.y, ZEBRA_CLEAR + sp.width / 2.0))
	for t in trees:
		avoid.append(Vector3(t.position.x, t.position.y, TREE_CLEAR))
	for span: CityLayout.RoadSpan in layout.spans_in(cell):
		var road := span.road
		if road.tunnel or road.bridge or road.layer != 0 or road.kind == &"footway" or road.is_raised() or not layout.along.has(span.index):
			continue
		var klass := RoadStyle.klass_of(road)
		if klass == RoadStyle.ARTERIAL and not rural:
			_arterial(out, layout, span, buildings, boxes, avoid)
		elif klass == RoadStyle.RESIDENTIAL and not rural:
			_residential(out, layout, span, buildings, boxes, avoid)
	return out


## Distances along the road where the span starts and ends.
static func _span_range(layout: CityLayout, span: CityLayout.RoadSpan) -> Vector2:
	var dist: PackedFloat64Array = layout.along[span.index]
	return Vector2(dist[span.start], dist[span.end])


static func _blocked(d: float, blocked: PackedVector2Array) -> bool:
	for b in blocked:
		if d > b.x and d < b.y:
			return true
	return false


static func _clear(p: Vector2, layout: CityLayout, buildings: Array[Building], boxes: Array[Rect2], avoid: PackedVector3Array) -> bool:
	if layout.on_carriageway(p, ROAD_MARGIN):
		return false
	if StreetFurniture.in_building(buildings, boxes, p, BUILDING_MARGIN):
		return false
	for a in avoid:
		if Vector2(a.x, a.y).distance_squared_to(p) < a.z * a.z:
			return false
	return true


## Point, direction and the left normal of the road at distance `d` along it.
static func _at(layout: CityLayout, span: CityLayout.RoadSpan, d: float) -> Array:
	var hit := CityLayout.point_along(span.road.points, layout.along[span.index], d)
	var p: Vector2 = hit["p"]
	var u: Vector2 = (hit["dir"] as Vector2).normalized()
	return [p, u, Vector2(-u.y, u.x)]


static func _face(towards: Vector2) -> float:
	return atan2(-towards.x, -towards.y)


static func _along_yaw(u: Vector2) -> float:
	return atan2(-u.y, u.x)


static func _arterial(out: Array[Item], layout: CityLayout, span: CityLayout.RoadSpan, buildings: Array[Building], boxes: Array[Rect2], avoid: PackedVector3Array) -> void:
	var road := span.road
	var style := RoadStyle.of(road)
	var r := _span_range(layout, span)
	var blocked := layout.blocked_stretches(span.index, true)
	var way := RoadStyle.way(road)
	var half := road.width / 2.0
	var k0 := ceili((r.x - ARTERIAL_PITCH / 2.0) / ARTERIAL_PITCH)
	var k := k0
	while k * ARTERIAL_PITCH + ARTERIAL_PITCH / 2.0 < r.y:
		var d := k * ARTERIAL_PITCH + ARTERIAL_PITCH / 2.0
		k += 1
		if d < r.x or d < END_CLEAR or d > span.total - END_CLEAR or _blocked(d, blocked):
			continue
		var at := _at(layout, span, d)
		var c: Vector2 = at[0]
		var u: Vector2 = at[1]
		var left: Vector2 = at[2]
		for side_i in 2:
			var side := 1.0 if side_i == 0 else -1.0
			var h := CityHash.unit(way * 31 + (k - 1) * 2 + side_i, SALT)
			var kind := &""
			var off := 0.0
			if h < BENCH_SHARE and style.footpath >= 2.0:
				kind = &"bench"
				off = half + style.footpath - 0.35
			elif h >= BENCH_SHARE and h < BENCH_SHARE + BIN_SHARE:
				kind = &"bin"
				off = half + StreetFurniture.KERB_WIDTH + 0.45
			elif h >= BENCH_SHARE + BIN_SHARE and h < BENCH_SHARE + BIN_SHARE + CONE_SHARE:
				kind = &"cone"
				off = half + StreetFurniture.KERB_WIDTH + 0.4
			if kind == &"":
				continue
			var p := c + left * side * off
			if kind == &"cone":
				for q: Vector2 in [p - u * 0.6, p + u * 0.6]:
					if _clear(q, layout, buildings, boxes, avoid):
						out.append(Item.make(&"cone", q, _along_yaw(u)))
				continue
			if _clear(p, layout, buildings, boxes, avoid):
				out.append(Item.make(kind, p, _face(-left * side)))
	if (road.kind == &"primary" or road.kind == &"trunk" or road.kind == &"secondary") and road.width >= RAIL_MIN_WIDTH:
		_rails(out, layout, span, buildings, boxes, avoid, r)


## Guard rails along the kerb on both sides of every junction node of the road, just past the
## junction's clearance, in this span's stretch.
static func _rails(out: Array[Item], layout: CityLayout, span: CityLayout.RoadSpan, buildings: Array[Building], boxes: Array[Rect2], avoid: PackedVector3Array, r: Vector2) -> void:
	var road := span.road
	var dist: PackedFloat64Array = layout.along[span.index]
	var off := road.width / 2.0 + StreetFurniture.KERB_WIDTH + 0.3
	var blocked := layout.blocked_stretches(span.index, true)
	for i in road.points.size():
		var node: CityLayout.RoadNode = layout.nodes.get(CityLayout.node_key(road.points[i]))
		if node == null or node.degree < 3:
			continue
		var clear := maxf(StreetFurniture.END_CLEAR, node.width / 2.0 + 3.0)
		for dir: float in [-1.0, 1.0]:
			for j in RAILS:
				var d := dist[i] + dir * (clear + 0.3 + (j + 0.5) * RAIL_WIDTH)
				if d < r.x or d >= r.y or d < 0.0 or d > span.total or _blocked(d, blocked):
					continue
				var at := _at(layout, span, d)
				var c: Vector2 = at[0]
				var u: Vector2 = at[1]
				var left: Vector2 = at[2]
				for side: float in [-1.0, 1.0]:
					var p := c + left * side * off
					if _clear(p, layout, buildings, boxes, avoid):
						out.append(Item.make(&"rail", p, _along_yaw(u)))


static func _residential(out: Array[Item], layout: CityLayout, span: CityLayout.RoadSpan, buildings: Array[Building], boxes: Array[Rect2], avoid: PackedVector3Array) -> void:
	var road := span.road
	var style := RoadStyle.of(road)
	var r := _span_range(layout, span)
	var way := RoadStyle.way(road)
	var half := road.width / 2.0
	var k := ceili((r.x - RESIDENTIAL_PITCH / 2.0) / RESIDENTIAL_PITCH)
	while k * RESIDENTIAL_PITCH + RESIDENTIAL_PITCH / 2.0 < r.y:
		var d := k * RESIDENTIAL_PITCH + RESIDENTIAL_PITCH / 2.0
		k += 1
		if d < r.x or d < END_CLEAR or d > span.total - END_CLEAR:
			continue
		var at := _at(layout, span, d)
		var c: Vector2 = at[0]
		var left: Vector2 = at[2]
		# A side street's mouth: the centre line is on another road (or close to it).
		if layout.on_other_road(c, road.id, 3.0):
			continue
		for side_i in 2:
			var side := 1.0 if side_i == 0 else -1.0
			var h := CityHash.unit(way * 37 + (k - 1) * 2 + side_i, SALT + 1)
			var kind := &""
			var off := 0.0
			if h < DRUM_SHARE:
				kind = &"drum"
				off = half + style.verge - 0.35
			elif h < DRUM_SHARE + BIN_SHARE_RES:
				kind = &"bin"
				off = half + 0.45
			if kind == &"":
				continue
			var p := c + left * side * off
			if _clear(p, layout, buildings, boxes, avoid):
				out.append(Item.make(kind, p, _face(-left * side)))


## Items by kind (tests and the HUD).
static func counts(items: Array[Item]) -> Dictionary[StringName, int]:
	var out: Dictionary[StringName, int] = {}
	for it in items:
		out[it.kind] = out.get(it.kind, 0) + 1
	return out
