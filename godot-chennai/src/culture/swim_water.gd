class_name SwimWater
extends RefCounted
## Where the water is, for swimming (G-484, G-2450): the sea (coastline and outline of `WorldSea`),
## the rivers, canals and streams (`WorldWaterway`, centre line and width, as the map draws them),
## the map's water areas: ponds, lakes, temple tanks and reservoirs (`WorldArea` of kind "water" or
## "reservoir", the polygons `WaterMeshes` draws), mapped swimming pools (G-2456) and monsoon flood
## water deep enough to swim (G-2457). Asked about a world point it says what
## water is there, how deep inside its edge the point is, and the way to the shore. Pure logic; the
## waterways and the areas come from Callables so the wiring can read the city it has built.
##
## Depth is how far a point is from the nearest bank or shore: positive in the water, negative on
## land. Far from every shore (out at sea, in the middle of a big lake) it is a lower bound and the
## shore is unknown (`has_shore()` false). Nothing is ever deeper than a swimmer can float: the
## map's water is a thin sheet (G-152).

## Segments of the coast within this distance of the cache centre are kept, metres.
const COAST_WINDOW := 400.0
## The cache is rebuilt when the query moves this far from its centre.
const COAST_REFRESH := 120.0
## Beyond this distance from any swimmable water a query returns null.
const REACH := 40.0
## A clipped area edge this close to its chunk square's edge is the cut, not a shore, metres.
const CUT_EPS := 0.1
## Shore segments are bucketed in squares of this size for the look-up, metres.
const BUCKET := 16.0


## One answer.
class Sample:
	extends RefCounted
	## &"sea", a waterway kind (&"river", &"canal", &"stream"), an area kind (&"water", &"reservoir",
	## &"swimming_pool") or &"flood".
	var kind: StringName = &""
	## Metres inside the water from the nearest shore or bank; negative on land.
	var depth: float = 0.0
	## The nearest point of the shore or bank (world metres); Vector2.INF when it is out of reach.
	var shore: Vector2 = Vector2.INF
	## Unit vector from the shore into the water (zero when the shore is out of reach).
	var inward: Vector2 = Vector2.ZERO
	## The water surface's height.
	var surface: float = 0.0

	func in_water() -> bool:
		return depth > 0.0

	func has_shore() -> bool:
		return not is_inf(shore.x)


## The swimmable water areas of one chunk square, prepared once (G-2450): the area pieces clipped to
## the square and the shore segments among their edges (the cut along the square is left out: the
## neighbouring chunk's piece carries on there), bucketed for the look-up.
class Patch:
	extends RefCounted
	var kind: StringName = &""
	var surface: float = 0.0
	var polygons: Array[PackedVector2Array] = []
	## Shore segment k runs from `a[k]` to `b[k]` (world metres).
	var a: PackedVector2Array = PackedVector2Array()
	var b: PackedVector2Array = PackedVector2Array()
	## Every polygon and segment lies inside this box.
	var box: Rect2 = Rect2()
	## Bucket (floor(p / BUCKET)) -> the segments that touch it.
	var buckets: Dictionary[Vector2i, PackedInt32Array] = {}

	func inside(point: Vector2) -> bool:
		if not box.has_point(point):
			return false
		for poly in polygons:
			if Geometry2D.is_point_in_polygon(point, poly):
				return true
		return false


var rules: CultureData.Swim
var sea: WorldSea = null
## (point: Vector2, radius: float) -> Array[WorldWaterway] near the point.
var waterways: Callable = Callable()
## (point: Vector2, radius: float) -> Array[SwimWater.Patch] near the point (the wiring caches them
## per chunk; `patches_of` makes them).
var areas: Callable = Callable()
## (point: Vector2) -> float: the monsoon flood's street water depth there, metres (G-2457).
var flood: Callable = Callable()
## (point: Vector2, radius: float) -> Array[Road] near the point: a road at ground level over water is a
## causeway, not open water (`open_water`). Invalid: no road is.
var roads: Callable = Callable()
## The world's bounds (world metres); a swimmer is held `rules.edge_margin` inside. Empty: none.
var bounds: Rect2 = Rect2()

var _coast_centre: Vector2 = Vector2(INF, INF)
var _coast_a: PackedVector2Array = PackedVector2Array()
var _coast_b: PackedVector2Array = PackedVector2Array()


static func make(swim_rules: CultureData.Swim, world_sea: WorldSea, waterways_near: Callable, areas_near: Callable = Callable()) -> SwimWater:
	var w := SwimWater.new()
	w.rules = swim_rules
	w.sea = world_sea
	w.waterways = waterways_near
	w.areas = areas_near
	return w


## The swimmable water nearest to a point (the one the point is deepest in, else the closest), or
## null when none is within REACH. Kinds the rules do not list, tunnels, drains, ditches and water
## narrower than `min_width` are not water here.
func sample(point: Vector2) -> Sample:
	var best: Sample = null
	if rules.kinds.has(&"sea") and sea != null:
		best = _sea_sample(point)
	if waterways.is_valid():
		var found: Variant = waterways.call(point, REACH + 60.0)
		if found is Array:
			for item: Variant in found as Array:
				var w := item as WorldWaterway
				if w == null or w.tunnel or not rules.kinds.has(w.kind) or w.width < rules.min_width:
					continue
				var s := _river_sample(point, w)
				if s != null and (best == null or s.depth > best.depth):
					best = s
	if areas.is_valid():
		var got: Variant = areas.call(point, REACH)
		if got is Array:
			var s := area_sample(point, got as Array)
			if s != null and (best == null or s.depth > best.depth):
				best = s
	if flood.is_valid() and rules.kinds.has(&"flood"):
		var s := flood_sample(point, float(flood.call(point)))
		if s != null and (best == null or s.depth > best.depth):
			best = s
	if best == null or best.depth < -REACH:
		return null
	return best


## The flood's answer for water `metres` deep (null when dry): it has no edge line, so its "depth"
## is the water above `flood_swim_depth` times `flood_scale`; the shore is where the swimmer is
## (getting out is standing up in shallower water), the surface the water's top on the flat ground.
func flood_sample(point: Vector2, metres: float) -> Sample:
	if metres <= 0.0:
		return null
	var s := Sample.new()
	s.kind = &"flood"
	s.depth = (metres - rules.flood_swim_depth) * rules.flood_scale
	s.surface = metres
	s.shore = point
	s.inward = Vector2.ZERO
	return s


## The answer of the water areas alone, from patches near the point (null when none is near).
func area_sample(point: Vector2, patches: Array) -> Sample:
	var best_d2 := REACH * REACH
	var best_c := Vector2.INF
	var near_kind: StringName = &""
	var near_surface := 0.0
	var wet: Patch = null
	var any := false
	for item: Variant in patches:
		var p := item as Patch
		if p == null or not rules.kinds.has(p.kind):
			continue
		if not p.box.grow(REACH).has_point(point):
			continue
		any = true
		if wet == null and p.inside(point):
			wet = p
		var c := _nearest_in(p, point, best_d2)
		if not is_inf(c.x):
			best_d2 = point.distance_squared_to(c)
			best_c = c
			near_kind = p.kind
			near_surface = p.surface
	if not any or (wet == null and is_inf(best_c.x)):
		return null
	var s := Sample.new()
	if wet != null:
		s.kind = wet.kind
		s.surface = wet.surface
	else:
		s.kind = near_kind
		s.surface = near_surface
	if is_inf(best_c.x):
		# Far inside a big lake: deeper than the look-up reaches, no shore at hand.
		s.depth = REACH
		return s
	var dist := sqrt(best_d2)
	s.depth = dist if wet != null else -dist
	s.shore = best_c
	var toward := best_c - point
	if toward.length() < 0.001:
		toward = Vector2.RIGHT
	toward = toward.normalized()
	s.inward = -toward if wet != null else toward
	return s


## The nearest shore point of a patch to `point` closer than sqrt(limit2), else Vector2.INF. Looks
## at the buckets ring by ring and stops when the next ring cannot hold anything nearer.
func _nearest_in(p: Patch, point: Vector2, limit2: float) -> Vector2:
	var best2 := limit2
	var best := Vector2.INF
	var centre := Vector2i(floori(point.x / BUCKET), floori(point.y / BUCKET))
	var rings := ceili(sqrt(limit2) / BUCKET) + 1
	var seen: Dictionary[int, bool] = {}
	for r in rings + 1:
		# Anything in ring r is at least (r - 1) buckets away.
		var floor_d := maxf(0.0, (r - 1) * BUCKET)
		if floor_d * floor_d > best2:
			break
		for dx in range(-r, r + 1):
			for dz in range(-r, r + 1):
				if maxi(absi(dx), absi(dz)) != r:
					continue
				var key := centre + Vector2i(dx, dz)
				if not p.buckets.has(key):
					continue
				for k in p.buckets[key]:
					if seen.has(k):
						continue
					seen[k] = true
					var c := Geometry2D.get_closest_point_to_segment(point, p.a[k], p.b[k])
					var d2 := point.distance_squared_to(c)
					if d2 < best2:
						best2 = d2
						best = c
	return best


## The swimmable patches of a chunk square from its areas (worker or main thread; pure): every area
## of a kind the rules list (an area under `min_area` left out), clipped to the square; one patch per
## area. Edges along the square are the chunk cut, not a shore.
static func patches_of(area_list: Array[WorldArea], square: Rect2, swim_rules: CultureData.Swim) -> Array[Patch]:
	var out: Array[Patch] = []
	var box := PackedVector2Array([square.position, Vector2(square.end.x, square.position.y), square.end, Vector2(square.position.x, square.end.y)])
	for area in area_list:
		if not swim_rules.kinds.has(area.kind) or area.outline.size() < 3:
			continue
		# `min_area` is the whole pond's size: a big lake's thin piece along a chunk edge is still
		# water to swim in (19 Dec 2026: the strips along chunk edges were dry ground to a swimmer).
		if absf(_area(area.outline)) < swim_rules.min_area:
			continue
		var p := Patch.new()
		p.kind = area.kind
		p.surface = swim_rules.pool_surface if area.kind == &"swimming_pool" else swim_rules.area_surface
		for piece in Geometry2D.intersect_polygons(area.outline, box):
			if piece.size() < 3 or absf(_area(piece)) < 1.0:
				continue
			p.polygons.append(piece)
			for i in piece.size():
				var a := piece[i]
				var b := piece[(i + 1) % piece.size()]
				if a.distance_squared_to(b) < 0.0001 or _on_cut(a, b, square):
					continue
				p.a.append(a)
				p.b.append(b)
		if p.polygons.is_empty():
			continue
		var lo := Vector2(INF, INF)
		var hi := Vector2(-INF, -INF)
		for poly in p.polygons:
			for v in poly:
				lo = lo.min(v)
				hi = hi.max(v)
		p.box = Rect2(lo, hi - lo)
		for k in p.a.size():
			var s0 := p.a[k].min(p.b[k])
			var s1 := p.a[k].max(p.b[k])
			for bx in range(floori(s0.x / BUCKET), floori(s1.x / BUCKET) + 1):
				for bz in range(floori(s0.y / BUCKET), floori(s1.y / BUCKET) + 1):
					var key := Vector2i(bx, bz)
					if not p.buckets.has(key):
						p.buckets[key] = PackedInt32Array()
					p.buckets[key].append(k)
		out.append(p)
	return out


static func _on_cut(a: Vector2, b: Vector2, square: Rect2) -> bool:
	for v: float in [square.position.x, square.end.x]:
		if absf(a.x - v) < CUT_EPS and absf(b.x - v) < CUT_EPS:
			return true
	for v: float in [square.position.y, square.end.y]:
		if absf(a.y - v) < CUT_EPS and absf(b.y - v) < CUT_EPS:
			return true
	return false


static func _area(poly: PackedVector2Array) -> float:
	var s := 0.0
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		s += a.x * b.y - b.x * a.y
	return s / 2.0


func _river_sample(point: Vector2, w: WorldWaterway) -> Sample:
	var pts := w.points
	if pts.size() < 2:
		return null
	var best_d := INF
	var best_c := Vector2.ZERO
	for i in pts.size() - 1:
		var c := Geometry2D.get_closest_point_to_segment(point, pts[i], pts[i + 1])
		var d := point.distance_to(c)
		if d < best_d:
			best_d = d
			best_c = c
	var half := w.width * 0.5
	var s := Sample.new()
	s.kind = w.kind
	s.depth = half - best_d
	s.surface = rules.river_surface
	var out := (point - best_c)
	if out.length() < 0.001:
		# On the centre line: any bank will do.
		out = Vector2.RIGHT
	out = out.normalized()
	s.shore = best_c + out * half
	s.inward = -out
	return s


func _sea_sample(point: Vector2) -> Sample:
	if sea.outline.size() < 3 or sea.coast.size() < 2:
		return null
	_refresh_coast(point)
	var best_d := INF
	var best_c := Vector2.ZERO
	for i in _coast_a.size():
		var c := Geometry2D.get_closest_point_to_segment(point, _coast_a[i], _coast_b[i])
		var d := point.distance_squared_to(c)
		if d < best_d:
			best_d = d
			best_c = c
	var wet := Geometry2D.is_point_in_polygon(point, sea.outline)
	if is_inf(best_d):
		if not wet:
			return null
		# Far out at sea (G-2451): no coast within the window, deeper than it.
		var far := Sample.new()
		far.kind = &"sea"
		far.depth = COAST_WINDOW
		far.surface = rules.sea_surface
		return far
	var dist := sqrt(best_d)
	var s := Sample.new()
	s.kind = &"sea"
	s.depth = dist if wet else -dist
	s.surface = rules.sea_surface
	s.shore = best_c
	var toward_shore := (best_c - point)
	if toward_shore.length() < 0.001:
		toward_shore = Vector2.RIGHT
	# Inward runs from the shore into the sea: away from the shore when the point is wet.
	s.inward = (-toward_shore.normalized()) if wet else toward_shore.normalized()
	return s


func _refresh_coast(point: Vector2) -> void:
	if _coast_centre.distance_to(point) < COAST_REFRESH:
		return
	_coast_centre = point
	_coast_a = PackedVector2Array()
	_coast_b = PackedVector2Array()
	var coast := sea.coast
	var reach := COAST_WINDOW + COAST_REFRESH
	for i in coast.size() - 1:
		var a := coast[i]
		var b := coast[i + 1]
		var c := Geometry2D.get_closest_point_to_segment(point, a, b)
		if point.distance_to(c) <= reach:
			_coast_a.append(a)
			_coast_b.append(b)


## Open water at ground level (18 Dec 2026, G-2621): the map's water at `point` with something at height
## `y` (scene metres; the flat world's ground is 0) on it. The water's surface is drawn `surface` below
## the ground, but the physics ground is flat, so a body that got past a bank (a gap in the bund where a
## path meets the water, a car driven down a slipway) would stand or drive on nothing. The sample when:
## at least `inside` metres in from the bank, not the monsoon flood (wading, G-1431) nor a pool, the body
## at most OPEN_ABOVE over the ground (a bridge's deck or a ramp is higher; its traffic is not in the
## water), and not on a road at ground level (a causeway or a ford is a road). Else null.
const OPEN_ABOVE := 0.6
func open_water(point: Vector2, y: float, inside: float = 0.5) -> Sample:
	if y > OPEN_ABOVE:
		return null
	var s := sample(point)
	if s == null or s.depth < inside or s.kind == &"flood" or s.kind == &"swimming_pool":
		return null
	if on_ground_road(point):
		return null
	return s


## True on the carriageway of a road at ground level (not raised there, not a tunnel).
func on_ground_road(point: Vector2) -> bool:
	if not roads.is_valid():
		return false
	var got: Variant = roads.call(point, 30.0)
	if not got is Array:
		return false
	for item: Variant in got as Array:
		var r := item as Road
		if r == null or r.tunnel:
			continue
		var half := r.width * 0.5 + 0.5
		var pts := r.points
		for i in pts.size() - 1:
			var c := Geometry2D.get_closest_point_to_segment(point, pts[i], pts[i + 1])
			if c.distance_squared_to(point) > half * half:
				continue
			var len := pts[i].distance_to(pts[i + 1])
			var t := pts[i].distance_to(c) / len if len > 0.001 else 0.0
			if r.height_at(i, t) < OPEN_ABOVE:
				return true
	return false


## True when a no-swim circle of the rules holds the point.
func forbidden(point: Vector2) -> bool:
	for z in rules.no_swim:
		if point.distance_to(Vector2(z.x, z.y)) <= z.z:
			return true
	return false


## The point itself, or the nearest point inside the world's bounds less the edge margin (the
## streamed map ends at the bounds: nobody swims off it).
func inside_bounds(point: Vector2) -> Vector2:
	var inner := _inner()
	if inner.size.x <= 0.0:
		return point
	return point.clamp(inner.position, inner.end)


## True when `point` is within `within` metres of the inner edge `inside_bounds` keeps to.
func near_edge(point: Vector2, within: float) -> bool:
	var inner := _inner()
	if inner.size.x <= 0.0:
		return false
	return not inner.grow(-within).has_point(point)


func _inner() -> Rect2:
	if bounds.size.x <= 0.0 or bounds.size.y <= 0.0:
		return Rect2()
	var m := minf(rules.edge_margin, minf(bounds.size.x, bounds.size.y) * 0.25)
	return bounds.grow(-m)
