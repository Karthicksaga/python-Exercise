class_name BuildingOverlap
extends RefCounted
## Building footprints that overlap one another (owner's bug list 6 Dec 2026, item 3: homes and
## buildings drawn inside each other, their walls crossing and their coplanar roofs flickering).
## Node-free: runs on the chunk builder's worker threads.
##
## `pairs` finds them; `drop_overlaps` resolves them on the footprints a chunk draws, after fusion
## (other datasets' footprints added where OSM has none, G-221, can still cross OSM's at the edges)
## and before the clearway (G-700):
## - an OSM footprint beats any other dataset's: the other is dropped (clipped where it shares only a
##   sliver, under `SLIVER`: 4,100 walls stood in each other by slivers in one 10 km square, G-1978);
## - a footprint mostly inside another (`DUPLICATE` of its area) is a duplicate: the smaller goes;
## - otherwise the smaller is clipped by the larger (the largest piece kept when it is still at
##   least `MIN_KEEP` m², else dropped). A footprint with courtyards is not clipped, only dropped
##   as a duplicate.
## Footprints whose height ranges do not meet (a part on stilts over another, `min_height`) do not
## overlap.

## Shared area (m²) and share of the smaller footprint from which two footprints overlap.
const MIN_AREA := 0.5
const MIN_SHARE := 0.005
## Another dataset's footprint sharing less than this with an OSM one is clipped, not dropped.
const SLIVER := 0.05
## A footprint this much inside another is a duplicate of it.
const DUPLICATE := 0.6
## A clipped footprint smaller than this (m²) is dropped.
const MIN_KEEP := 6.0
## Grid cell for finding candidate pairs, metres.
const CELL := 24.0


static func area(poly: PackedVector2Array) -> float:
	var a := 0.0
	var n := poly.size()
	for i in n:
		var p := poly[i]
		var q := poly[(i + 1) % n]
		a += p.x * q.y - q.x * p.y
	return absf(a) * 0.5


static func _box(poly: PackedVector2Array) -> Rect2:
	var r := Rect2(poly[0], Vector2.ZERO)
	for p in poly:
		r = r.expand(p)
	return r


## The shared area of two footprints (their outlines; courtyards ignored), m².
static func shared(a: PackedVector2Array, b: PackedVector2Array) -> float:
	var s := 0.0
	var outer := Geometry2D.is_polygon_clockwise(a)
	for part: PackedVector2Array in Geometry2D.intersect_polygons(a, b):
		# Pieces wound like the input are area, the others holes in them.
		if Geometry2D.is_polygon_clockwise(part) == outer:
			s += area(part)
		else:
			s -= area(part)
	return maxf(0.0, s)


static func _heights_meet(a: Building, b: Building) -> bool:
	var top_a := a.height if a.height > 0.0 else 1000.0
	var top_b := b.height if b.height > 0.0 else 1000.0
	return a.min_height < top_b and b.min_height < top_a


## Overlapping pairs of `buildings`: Vector3(i, j, shared m²) with i < j, where the shared area is at
## least `min_area` and `min_share` of the smaller footprint.
static func pairs(buildings: Array[Building], min_area: float = MIN_AREA, min_share: float = MIN_SHARE) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var boxes: Array[Rect2] = []
	var areas := PackedFloat32Array()
	var grid: Dictionary[Vector2i, PackedInt32Array] = {}
	for i in buildings.size():
		var o := buildings[i].outline
		if o.size() < 3:
			boxes.append(Rect2())
			areas.append(0.0)
			continue
		var r := _box(o)
		boxes.append(r)
		areas.append(area(o))
		for gx in range(floori(r.position.x / CELL), floori(r.end.x / CELL) + 1):
			for gz in range(floori(r.position.y / CELL), floori(r.end.y / CELL) + 1):
				var k := Vector2i(gx, gz)
				if not grid.has(k):
					grid[k] = PackedInt32Array()
				grid[k].append(i)
	var seen: Dictionary[Vector2i, bool] = {}
	for k: Vector2i in grid:
		var ids := grid[k]
		for ai in ids.size():
			for bi in range(ai + 1, ids.size()):
				var i := mini(ids[ai], ids[bi])
				var j := maxi(ids[ai], ids[bi])
				var key := Vector2i(i, j)
				if seen.has(key):
					continue
				seen[key] = true
				if not boxes[i].intersects(boxes[j]) or not _heights_meet(buildings[i], buildings[j]):
					continue
				var s := shared(buildings[i].outline, buildings[j].outline)
				if s >= min_area and s >= min_share * minf(areas[i], areas[j]):
					out.append(Vector3(i, j, s))
	return out


## `buildings` without overlaps (see the class notes). The list keeps its order; dropped footprints
## are left out and clipped ones get their new outline (the Building objects are changed in place).
static func drop_overlaps(buildings: Array[Building]) -> Array[Building]:
	var found := pairs(buildings)
	if found.is_empty():
		return buildings
	var dropped: Dictionary[int, bool] = {}
	# The biggest overlaps first: a duplicate goes before its slivers are looked at.
	found.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.z > b.z)
	for pr in found:
		var i := int(pr.x)
		var j := int(pr.y)
		if dropped.has(i) or dropped.has(j):
			continue
		var a := buildings[i]
		var b := buildings[j]
		# Outlines may have been clipped by an earlier pair: measure again.
		var s := shared(a.outline, b.outline)
		var area_a := area(a.outline)
		var area_b := area(b.outline)
		if s < MIN_AREA or s < MIN_SHARE * minf(area_a, area_b):
			continue
		var osm_a := a.fusion_source == &"osm"
		var osm_b := b.fusion_source == &"osm"
		var lose := j
		if osm_a != osm_b:
			lose = j if osm_a else i
			if s >= SLIVER * minf(area_a, area_b):
				dropped[lose] = true
				continue
		else:
			lose = j if area_a >= area_b else i
		var keep := i if lose == j else j
		var loser := buildings[lose]
		if s >= DUPLICATE * minf(area_a, area_b) or not loser.holes.is_empty():
			if s >= DUPLICATE * minf(area_a, area_b):
				dropped[lose] = true
			continue
		var best := PackedVector2Array()
		var best_area := 0.0
		for piece: PackedVector2Array in Geometry2D.clip_polygons(loser.outline, buildings[keep].outline):
			if Geometry2D.is_polygon_clockwise(piece) != Geometry2D.is_polygon_clockwise(loser.outline):
				continue
			var pa := area(piece)
			if pa > best_area:
				best_area = pa
				best = piece
		if best_area < MIN_KEEP:
			dropped[lose] = true
		else:
			loser.outline = best
	var out: Array[Building] = []
	for i in buildings.size():
		if not dropped.has(i):
			out.append(buildings[i])
	return out
