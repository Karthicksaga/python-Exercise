class_name RoadAuditProbe
extends RefCounted
## Measures how the roads are joined and ended, from the road data and from the ground meshes the
## chunk builder actually makes (`GroundMeshes.build`): gaps at joins and junctions (wedges where two
## carriageways meet at an angle and nothing is drawn), road ends (dead, short of another road, or
## touching one), height and width steps where pieces meet, roundabout rings, lane paint that stops
## at a join or runs into a junction box, and zebra crossings by source and fault (G-1900). Shared by
## `tests/tools/road_audit.gd` (numbers across the whole world) and the unit tests (thresholds).
## Slow and simple; not for the game.

## Ground layers that are a carriageway (drawn by `GroundMeshes`; with no road plan every road is
## asphalt, the fills of G-1901 take the surface of the road they belong to).
const CARRIAGE: Array[int] = [CityAtlas.GROUND_ASPHALT, CityAtlas.GROUND_ASPHALT_WORN, CityAtlas.GROUND_CONCRETE, CityAtlas.GROUND_MUD]
const PAINTS: Array[int] = [CityAtlas.GROUND_PAINT, CityAtlas.GROUND_PAINT_YELLOW, CityAtlas.GROUND_PAINT_FADED]
## A wedge narrower than this (radians beyond a straight line) is not looked at.
const WEDGE_MIN := 0.035
## Wedge gap counted as a visible gap, square metres.
const GAP_VISIBLE := 0.25
## Height difference where two pieces meet counted as a step, metres.
const STEP := 0.1
## Width difference at a join counted as a notch, metres.
const NOTCH := 0.6
## A road end this close to another carriageway's edge is "short of it" (a gap), metres.
const SHORT_REACH := 3.0
## Ends this close to the world's edge are cut by the data, not dead ends, metres.
const EDGE_REACH := 60.0


class Arm:
	extends RefCounted
	var road: Road
	var ri: int
	var i: int
	## Unit direction from the node along the arm.
	var dir: Vector2
	var half: float
	## True when the road ends at the node.
	var ends: bool
	## Height of the road surface at the node.
	var h: float
	var angle: float


class Node_:
	extends RefCounted
	var key: int
	var p: Vector2
	var arms: Array[Arm] = []
	## Interior vertex of a road where the chunk spans change (a chunk boundary).
	var chunk_joint: bool = false
	## Wedges (bisector angle, sector angle beyond straight, radius).
	var wedges: Array[Vector3] = []
	var gap: float = 0.0
	var roundabout: bool = false


## Per-tile and total counters, plus the worst places of each kind.
class Report:
	extends RefCounted
	var n: Dictionary[String, float] = {}
	var worst: Dictionary[String, Array] = {}

	func add(k: String, v: float = 1.0) -> void:
		n[k] = n.get(k, 0.0) + v

	func note(k: String, score: float, p: Vector2, what: String, keep: int = 12) -> void:
		if not worst.has(k):
			worst[k] = []
		var list: Array = worst[k]
		list.append([score, p, what])
		if list.size() > keep * 3:
			list.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) > float(b[0]))
			list.resize(keep)

	func merge(o: Report) -> void:
		for k in o.n:
			add(k, o.n[k])
		for k in o.worst:
			for e: Array in o.worst[k]:
				note(k, float(e[0]), e[1] as Vector2, String(e[2]))

	func top(k: String, count: int) -> Array:
		var list: Array = (worst.get(k, []) as Array).duplicate()
		list.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) > float(b[0]))
		return list.slice(0, count)


static func drivable(road: Road) -> bool:
	return road.kind != &"footway" and road.points.size() >= 2


## Height of a road's surface at its point i.
static func height_at_point(road: Road, i: int) -> float:
	if not road.is_raised():
		return 0.0
	return road.height_at(mini(i, road.points.size() - 2), 1.0 if i == road.points.size() - 1 else 0.0)


## Unit direction from point i towards point i + step, skipping repeated points; ZERO if none.
static func arm_dir(road: Road, i: int, step: int) -> Vector2:
	var p := road.points[i]
	var j := i + step
	while j >= 0 and j < road.points.size():
		var d := road.points[j] - p
		if d.length() > 0.05:
			return d.normalized()
		j += step
	return Vector2.ZERO


## Every node (shared quantised point) of the drivable roads of a layout whose point lies in `rect`.
static func nodes_of(layout: CityLayout, rect: Rect2) -> Array[Node_]:
	var by: Dictionary[int, PackedInt64Array] = {}
	var roads := layout.roads
	for ri in roads.size():
		var road := roads[ri]
		if not drivable(road):
			continue
		for i in road.points.size():
			var key := CityLayout.node_key(road.points[i])
			if not by.has(key):
				by[key] = PackedInt64Array()
			by[key].append(ri * 65536 + i)
	var out: Array[Node_] = []
	for key in by:
		var list := by[key]
		var first := roads[list[0] >> 16]
		var p := first.points[list[0] & 0xffff]
		if not rect.has_point(p):
			continue
		var nd := Node_.new()
		nd.key = key
		nd.p = p
		for code in list:
			var ri := code >> 16
			var i := code & 0xffff
			var road := roads[ri]
			var n := road.points.size()
			var h := height_at_point(road, i)
			nd.roundabout = nd.roundabout or road.roundabout
			for step: int in [-1, 1]:
				if (step < 0 and i == 0) or (step > 0 and i == n - 1):
					continue
				var d := arm_dir(road, i, step)
				if d == Vector2.ZERO:
					continue
				var a := Arm.new()
				a.road = road
				a.ri = ri
				a.i = i
				a.dir = d
				a.half = road.width / 2.0
				a.ends = i == 0 or i == n - 1
				a.h = h
				a.angle = atan2(d.y, d.x)
				nd.arms.append(a)
			if i > 0 and i < n - 1 and layout.cell_at((road.points[i - 1] + road.points[i]) * 0.5) != layout.cell_at((road.points[i] + road.points[i + 1]) * 0.5):
				nd.chunk_joint = true
		if nd.arms.is_empty():
			continue
		nd.arms.sort_custom(func(a: Arm, b: Arm) -> bool: return a.angle < b.angle)
		# Wedges: neighbouring arms more than a straight line apart leave a sector between their
		# end edges that neither carriageway covers (unless a disc or a fill does).
		if nd.arms.size() >= 2:
			for k in nd.arms.size():
				var a := nd.arms[k]
				var b := nd.arms[(k + 1) % nd.arms.size()]
				var theta := b.angle - a.angle
				if theta <= 0.0:
					theta += TAU
				if theta > PI + WEDGE_MIN:
					nd.wedges.append(Vector3(a.angle + theta / 2.0, theta - PI, minf(a.half, b.half)))
		out.append(nd)
	return out


## The flat triangles of one chunk's ground as `GroundMeshes.build` draws it with no road plan
## (every carriageway asphalt): carriageway and paint triangles, world XZ, appended to the lists.
static func chunk_ground(source: WorldSource, layout: CityLayout, cell: Vector2i, carriage: PackedVector3Array, paint: PackedVector3Array) -> void:
	var size := layout.chunk_size
	var square := Rect2(source.get_grid_origin() + Vector2(cell) * size, Vector2(size, size))
	var g := GroundMeshes.new()
	g.origin = ChunkBuilder.centre_of(source, cell)
	g.layout = layout
	g.build(layout.spans_in(cell), [] as Array[WorldArea], square, [] as Array[StreetFurniture.KerbRun])
	var m := g.mesh
	var off := Vector3(g.origin.x, 0.0, g.origin.y)
	for t in range(0, m.indices.size(), 3):
		var layer := floori(m.uvs[m.indices[t]].x / GroundMeshes.LAYER_U)
		var into: PackedVector3Array
		if layer in CARRIAGE:
			into = carriage
		elif layer in PAINTS:
			into = paint
		else:
			continue
		into.append(m.positions[m.indices[t]] + off)
		into.append(m.positions[m.indices[t + 1]] + off)
		into.append(m.positions[m.indices[t + 2]] + off)


## Area of a node's wedges not covered by any carriageway triangle (polar samples in each sector).
static func wedge_gap(nd: Node_, carriage: MeshProbe.Grid) -> float:
	var total := 0.0
	for w in nd.wedges:
		var r := w.z - 0.15
		if r <= 0.2:
			continue
		var miss := 0
		var count := 0
		var sector := w.y
		for ai in 5:
			var ang := w.x - sector / 2.0 + sector * (ai + 0.5) / 5.0
			var u := Vector2(cos(ang), sin(ang))
			for ri: float in [0.3, 0.55, 0.8, 0.95]:
				var q := nd.p + u * r * ri
				count += 1
				if carriage.top_at(q, -1.0, 40.0) == -INF:
					miss += 1
		total += 0.5 * r * r * sector * float(miss) / float(count)
	return total


## Whether p lies on a drivable carriageway (not a tunnel, not raised at p) other than road `except_id`,
## at least `margin` inside its edge.
static func on_ground_carriageway(layout: CityLayout, p: Vector2, except_id: int, margin: float) -> bool:
	var found := [false]
	layout.segments_near(p, 30.0, func(ri: int, i: int) -> bool:
		var other := layout.roads[ri]
		if other.id == except_id or not drivable(other) or other.tunnel:
			return false
		var reach := other.width / 2.0 - margin
		if reach <= 0.0:
			return false
		var a := other.points[i]
		var b := other.points[i + 1]
		var q := Geometry2D.get_closest_point_to_segment(p, a, b)
		if q.distance_squared_to(p) >= reach * reach:
			return false
		if other.is_raised():
			var t := 0.0 if a.distance_to(b) < 0.01 else a.distance_to(q) / a.distance_to(b)
			if other.height_at(i, t) > 0.5:
				return false
		found[0] = true
		return true)
	return found[0]


## Whether p lies on a carriageway as `GroundMeshes` draws it, other than road `except_id`, at least
## `margin` inside its edge (G-1907): each segment a rectangle (a road's ribbon ends square at its first
## and last point), each interior point a disc (its bend joint); tunnels and raised parts over 0.5 m
## left out. Independent of `GroundMeshes.Carriage` on purpose (the short ends carried on are not in it).
static func on_drawn_carriageway(layout: CityLayout, p: Vector2, except_id: int, margin: float) -> bool:
	var found := [false]
	layout.segments_near(p, 30.0, func(ri: int, i: int) -> bool:
		var other := layout.roads[ri]
		if other.id == except_id or not drivable(other) or other.tunnel:
			return false
		var reach := other.width / 2.0 - margin
		if reach <= 0.0:
			return false
		var a := other.points[i]
		var b := other.points[i + 1]
		var len2 := a.distance_squared_to(b)
		if len2 < 1e-6:
			return false
		var t := (p - a).dot(b - a) / len2
		if (t < 0.0 and i == 0) or (t > 1.0 and i + 1 == other.points.size() - 1):
			return false
		var q := a.lerp(b, clampf(t, 0.0, 1.0))
		if q.distance_squared_to(p) >= reach * reach:
			return false
		if other.is_raised() and other.height_at(i, clampf(t, 0.0, 1.0)) > 0.5:
			return false
		found[0] = true
		return true)
	return found[0]


## The kerb-like runs a chunk draws (G-1907), as `StreetFurniture.for_chunk` and `RoadDetail.for_chunk`
## make them (the same calls, without the poles, trees and props): "kerb" yellow-black kerbs of main
## roads (none in open country), "footpath" slabs along town arterials, "block" painted kerb blocks on
## country bends, "median" raised medians. `rural` as `RoadDetail` judges the chunk.
static func street_runs(layout: CityLayout, cell: Vector2i, square: Rect2, rural: bool) -> Dictionary[String, Array]:
	var out: Dictionary[String, Array] = {"kerb": [], "footpath": [], "block": [], "median": []}
	var plan := RoadDetail.Plan.new()
	for span: CityLayout.RoadSpan in layout.spans_in(cell):
		var road := span.road
		if road.is_main():
			if not rural:
				(out["kerb"] as Array).append_array(StreetFurniture.kerbs_along(layout, span.index, span.start, span.end, layout.blocked_stretches(span.index, false)))
			if StreetFurniture.has_median(road):
				(out["median"] as Array).append_array(StreetFurniture.median_along(layout, span.index, span.start, span.end, layout.blocked_stretches(span.index, false)))
		var style := RoadStyle.of(road)
		if style.klass != RoadStyle.ARTERIAL or road.tunnel:
			continue
		if rural:
			RoadDetail.rural_on(plan, layout, span, square)
		else:
			(out["footpath"] as Array).append_array(StreetFurniture.offset_runs(layout, span.index, span.start, span.end, layout.blocked_stretches(span.index, false), road.width / 2.0 + StreetFurniture.KERB_WIDTH, road.width / 2.0 + StreetFurniture.KERB_WIDTH + style.footpath, [1.0, -1.0]))
	(out["block"] as Array).append_array(plan.blocks)
	return out


## Square metres of a run's top over another road's drawn carriageway (`on_drawn_carriageway`, 0.1 m
## inside its edge): samples every 0.5 m along and at three places across. Also returns the point of the
## first sample over, as Vector3(area, x, z). `near` (`carriage_boxes`) limits the sampling to the run
## segments whose box meets another road's (only for speed: the verdict is `on_drawn_carriageway`'s).
static func run_over_carriageway(layout: CityLayout, run: StreetFurniture.KerbRun, near: Array = []) -> Vector3:
	var area := 0.0
	var at := Vector2(INF, INF)
	for i in run.inner.size() - 1:
		var a0 := run.inner[i]
		var a1 := run.inner[i + 1]
		var b0 := run.outer[i]
		var b1 := run.outer[i + 1]
		if not near.is_empty():
			var seg_box := Rect2(a0, Vector2.ZERO).expand(a1).expand(b0).expand(b1)
			var hit := false
			var boxes: Array = near[0]
			var ids: PackedInt64Array = near[1]
			for k in boxes.size():
				if ids[k] != run.road_id and (boxes[k] as Rect2).intersects(seg_box):
					hit = true
					break
			if not hit:
				continue
		var length := ((a0 + b0) * 0.5).distance_to((a1 + b1) * 0.5)
		var width := (a0.distance_to(b0) + a1.distance_to(b1)) * 0.5
		var steps := maxi(1, ceili(length / 0.5))
		for s in steps:
			var u := (s + 0.5) / steps
			var inner := a0.lerp(a1, u)
			var outer := b0.lerp(b1, u)
			for w: float in [0.17, 0.5, 0.83]:
				var q := inner.lerp(outer, w)
				if on_drawn_carriageway(layout, q, run.road_id, 0.1):
					area += length * width / (steps * 3.0)
					if at.x == INF:
						at = q
	return Vector3(area, at.x, at.y)


## Boxes of every drivable, not tunnelled road segment near `rect` grown by its half width, with
## their roads' ids: [Array of Rect2, PackedInt64Array] for `run_over_carriageway`.
static func carriage_boxes(layout: CityLayout, rect: Rect2) -> Array:
	var boxes: Array = []
	var ids := PackedInt64Array()
	for code in layout.segments_in(rect.grow(CityLayout.MAX_HALF_WIDTH)):
		var road := layout.roads[code >> 16]
		if not drivable(road) or road.tunnel:
			continue
		var i := code & 0xffff
		boxes.append(Rect2(road.points[i], Vector2.ZERO).expand(road.points[i + 1]).grow(road.width / 2.0))
		ids.append(road.id)
	return [boxes, ids]


## Distance from p to the nearest drivable carriageway edge of a road other than `except_id`
## (negative inside), or INF when none within 30 m.
static func edge_distance(layout: CityLayout, p: Vector2, except_id: int) -> float:
	var best := [INF]
	layout.segments_near(p, 30.0, func(ri: int, i: int) -> bool:
		var other := layout.roads[ri]
		if other.id == except_id or not drivable(other) or other.tunnel:
			return false
		var d := Geometry2D.get_closest_point_to_segment(p, other.points[i], other.points[i + 1]).distance_to(p) - other.width / 2.0
		best[0] = minf(float(best[0]), d)
		return false)
	return float(best[0])


## Point and forward unit direction at distance d from point i of a road, walking `step` (+1 or -1).
static func walk(road: Road, i: int, step: int, d: float) -> Array:
	var left := d
	var j := i
	while j + step >= 0 and j + step < road.points.size():
		var a := road.points[j]
		var b := road.points[j + step]
		var seg := a.distance_to(b)
		if seg >= left and seg > 0.001:
			var fwd := (b - a) / seg if step > 0 else (a - b) / seg
			return [a.lerp(b, left / seg), fwd]
		left -= seg
		j += step
	return []


## Lines of an arm's road with no paint between 1 and 9.5 m from the node (a gap of 16 m or more
## through the join when both sides miss it).
static func unpainted_lines(arm: Arm, paint: MeshProbe.Grid) -> int:
	var lines := GroundMeshes.lane_lines(arm.road)
	var step := 1 if arm.i == 0 else -1
	var missing := 0
	for line in lines:
		var seen := false
		var d := 1.0
		while d <= 9.5 and not seen:
			var w := walk(arm.road, arm.i, step, d)
			if w.is_empty():
				break
			var fwd: Vector2 = w[1]
			var q: Vector2 = (w[0] as Vector2) + Vector2(-fwd.y, fwd.x) * line.x
			seen = paint.top_at(q, -1.0, 40.0) != -INF
			d += 0.4
		if not seen:
			missing += 1
	return missing
