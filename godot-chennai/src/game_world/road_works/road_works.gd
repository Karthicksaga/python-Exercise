class_name RoadWorks
extends RefCounted
## Construction works on the streets (G-635): roadwork sites placed on real roads from the map,
## the same every time a chunk loads. **Invented**: OpenStreetMap maps no works; where they stand
## comes from a hash of the chunk, the district and the road.
##
## - A district is DISTRICT_CHUNKS x DISTRICT_CHUNKS chunks; it has 1 to MAX_PER_DISTRICT sites,
##   at most one per chunk, in chunks chosen by the district's hash (`chunk_chosen`).
## - In a chosen chunk the roads are tried in hash order, each at a few points of the part the
##   chunk draws, until one fits (`for_chunk`): a straight stretch long enough for the site and its
##   lead-in, clear of junctions and side-street mouths (any other road's carriageway), crossings
##   and speed breakers, bus shelters, water, peace zones (`keep_out`) and buildings; never on a
##   bridge, flyover, ramp or in a tunnel.
## - Two kinds: `lane` closes the kerb lane of one direction on a road with two or more lanes that
##   way (traffic merges into the next lane, `RoadClosures`); `pavement` closes the footpath or verge
##   of one side on a smaller street (walkers take the other side or the road's edge).
##
## Pure data: no nodes. The layer (`RoadWorksLayer`) builds the views and gives the closures to the AI.

const DISTRICT_CHUNKS := 3
const MAX_PER_DISTRICT := 3
## Site lengths (the closed stretch, without the lead-in), metres.
const LANE_LENGTH := Vector2(26.0, 34.0)
const PAVEMENT_LENGTH := Vector2(14.0, 20.0)
## Cones angle traffic out of the closed lane over this stretch before the site, metres.
const TAPER := 14.0
## Nothing of a site within this of another road's carriageway (junctions, side-street mouths).
const JUNCTION_CLEAR := 10.0
const SPOT_CLEAR := 10.0
const SHELTER_CLEAR := 14.0
## Narrowest street that gets a pavement site; widest lane closed.
const PAVEMENT_MIN_WIDTH := 5.0
const MAX_LANE := 3.5
## Width of the footpath or verge a pavement site closes, from the kerb out, metres; and how far it
## reaches into the carriageway (the barrier line stands on the kerb's road side).
const PAVEMENT_BAND := 2.9
const PAVEMENT_INTO_ROAD := 0.3
## Cos of the most a site's stretch may turn: the site is one straight box.
const STRAIGHT := 0.985
## Kinds of road that never get works (no walkers and no closures on them).
const SKIP_KINDS: Array[StringName] = [&"footway", &"service", &"path", &"track", &"steps"]
## A site's middle stays this far inside its chunk's square (metres).
const INSET := 30.0
## Positions tried along a road's part in the chunk (fractions of it).
const TRIES: PackedFloat32Array = [0.5, 0.3, 0.7, 0.15, 0.85]


## One site: a straight box beside a road's centre line.
class Site:
	extends RefCounted
	## Stable id (road id and position).
	var id: int = 0
	var road_id: int = 0
	var road_kind: StringName = &""
	## &"lane" or &"pavement".
	var kind: StringName = &"lane"
	## World metres of the site's middle, on the road's centre line.
	var centre: Vector2 = Vector2.ZERO
	## Unit direction of the road's points at the site.
	var dir: Vector2 = Vector2(0, -1)
	## 1: the side left of `dir`; -1: the right side.
	var side: float = 1.0
	var length: float = 30.0
	var half_width: float = 5.0
	## Closed band across the road: metres from the centre line on `side`, inner and outer edge.
	var band: Vector2 = Vector2.ZERO
	## End of the site traffic in the closed lane comes from: -1 the -dir end, 1 the +dir end.
	var upstream: float = -1.0
	var oneway: bool = false
	var lanes: int = 2
	## The chunk that placed it.
	var cell: Vector2i = Vector2i.ZERO
	## Hash for the site's details (machine, hut side, heaps).
	var seed: int = 0

	## Left of `dir` (the AI's lane side, `RoadGraph.point_on`).
	func normal() -> Vector2:
		return Vector2(dir.y, -dir.x)

	## World point `x` metres along the road from the centre and `u` metres out on the site's side.
	func point(x: float, u: float) -> Vector2:
		return centre + dir * x + normal() * side * u

	## Heading (radians, 0 = towards -Z) of the road's direction.
	func yaw() -> float:
		return atan2(-dir.x, -dir.y)

	## Site coordinates (x along, u out on the site's side) of a world point.
	func local(p: Vector2) -> Vector2:
		var r := p - centre
		return Vector2(r.dot(dir), r.dot(normal()) * side)

	## Whether a world point is inside the closed box (plus `margin`), lead-in excluded.
	func contains(p: Vector2, margin: float = 0.0) -> bool:
		var l := local(p)
		return absf(l.x) <= length / 2.0 + margin and l.y >= band.x - margin and l.y <= band.y + margin

	## Corners of the closed box (world), for drawing and the tests.
	func corners() -> PackedVector2Array:
		var h := length / 2.0
		return PackedVector2Array([point(-h, band.x), point(h, band.x), point(h, band.y), point(-h, band.y)])

	## Whether a vehicle's footprint (world centre, heading `yaw` with 0 towards -Z, half width x and
	## half length y) overlaps the closed band over the site's extent with its lead-in (plus
	## `margin`): a parked vehicle there would stand in the barriers.
	func overlaps(at: Vector2, heading: float, half: Vector2, margin: float = 0.3) -> bool:
		var ext := extent()
		var lo := Vector2(ext.x - margin, band.x - margin)
		var hi := Vector2(ext.y + margin, band.y + margin)
		var n := normal() * side
		var fwd := Vector2(-sin(heading), -cos(heading))
		var right := Vector2(cos(heading), -sin(heading))
		var c := local(at)
		var f := Vector2(fwd.dot(dir), fwd.dot(n)) * half.y
		var r := Vector2(right.dot(dir), right.dot(n)) * half.x
		# Separating axes: the site's two, then the vehicle's two.
		var reach := Vector2(absf(f.x) + absf(r.x), absf(f.y) + absf(r.y))
		if c.x + reach.x < lo.x or c.x - reach.x > hi.x or c.y + reach.y < lo.y or c.y - reach.y > hi.y:
			return false
		for axis: Vector2 in [f.normalized(), r.normalized()]:
			var own := absf(f.dot(axis)) + absf(r.dot(axis))
			var mid := c.dot(axis)
			var s0 := INF
			var s1 := -INF
			for corner: Vector2 in [lo, Vector2(hi.x, lo.y), hi, Vector2(lo.x, hi.y)]:
				var d := corner.dot(axis)
				s0 = minf(s0, d)
				s1 = maxf(s1, d)
			if mid + own < s0 or mid - own > s1:
				return false
		return true

	## Along-road extent including the cones' lead-in (lane sites), as Vector2(from, to) in x.
	func extent() -> Vector2:
		var h := length / 2.0
		if kind != &"lane":
			return Vector2(-h - 2.0, h + 2.0)
		return Vector2(-h - TAPER - 1.0, h + 2.0) if upstream < 0.0 else Vector2(-h - 2.0, h + TAPER + 1.0)


static func _cell_hash(cell: Vector2i, salt: int) -> float:
	return CityHash.unit(CityHash.u32(cell.x * 73856093) ^ CityHash.u32(cell.y * 19349663), salt)


## The district holding a chunk cell.
static func district_of(cell: Vector2i) -> Vector2i:
	return Vector2i(floori(float(cell.x) / DISTRICT_CHUNKS), floori(float(cell.y) / DISTRICT_CHUNKS))


## How many of a district's chunks get a site (1 to MAX_PER_DISTRICT).
static func district_count(district: Vector2i) -> int:
	return 1 + mini(MAX_PER_DISTRICT - 1, floori(_cell_hash(district, 7001) * MAX_PER_DISTRICT))


## Whether a chunk is one of its district's chosen chunks (a shuffle of the district's chunks by
## its hash; the first `district_count` are chosen).
static func chunk_chosen(cell: Vector2i) -> bool:
	var d := district_of(cell)
	var n := DISTRICT_CHUNKS * DISTRICT_CHUNKS
	var order: Array[int] = []
	for i in n:
		order.append(i)
	for i in range(n - 1, 0, -1):
		var j := floori(_cell_hash(d, 7100 + i) * (i + 1))
		var t := order[i]
		order[i] = order[j]
		order[j] = t
	var mine := (cell.x - d.x * DISTRICT_CHUNKS) + (cell.y - d.y * DISTRICT_CHUNKS) * DISTRICT_CHUNKS
	for k in district_count(d):
		if order[k] == mine:
			return true
	return false


## Kind of site a road could take, or &"" for none.
static func kind_for(road: Road) -> StringName:
	if SKIP_KINDS.has(road.kind) or road.bridge or road.tunnel or road.is_raised() or road.layer != 0:
		return &""
	var lanes := CityLayout.lane_count(road)
	var each_way := lanes if road.oneway else lanes / 2
	var room := road.width if road.oneway else road.width / 2.0
	if each_way >= 2 and road.width >= 9.5 and room / each_way >= 3.0:
		return &"lane"
	if road.kind == &"motorway" or road.kind == &"trunk":
		return &""
	if road.width >= PAVEMENT_MIN_WIDTH:
		return &"pavement"
	return &""


## The site of one chunk, or none ([]). `square`: the chunk's ground (world metres; the site's
## middle stands at least INSET inside it, so the sites of two chunks never meet); `keep_out`:
## Vector3(x, z, radius) circles with no works (peace zones); `solid(Vector2) -> bool`: inside a
## building (optional).
static func for_chunk(layout: CityLayout, cell: Vector2i, square: Rect2, keep_out: PackedVector3Array = PackedVector3Array(), solid: Callable = Callable()) -> Array[Site]:
	var out: Array[Site] = []
	if not chunk_chosen(cell):
		return out
	var inner := square.grow(-INSET)
	var spans := layout.spans_in(cell).duplicate()
	var keyed: Array[Array] = []
	for span: CityLayout.RoadSpan in spans:
		if kind_for(span.road) == &"" or not layout.along.has(span.index):
			continue
		# Lane sites first (the big roads' works are the ones seen), then by hash.
		var pref := 0.0 if kind_for(span.road) == &"lane" else 1.0
		keyed.append([pref + CityHash.unit(span.road.id, 7200 + cell.x * 31 + cell.y), span])
	keyed.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	for entry in keyed:
		var span := entry[1] as CityLayout.RoadSpan
		var dist: PackedFloat64Array = layout.along[span.index]
		var d0 := dist[span.start]
		var d1 := dist[span.end]
		for t in TRIES:
			var site := try_at(layout, span.index, d0 + (d1 - d0) * t, cell, keep_out, solid)
			if site != null and inner.has_point(site.centre):
				out.append(site)
				return out
	return out


## A site on road `ri` centred `d` metres along it (layout distances), or null where it does not fit.
static func try_at(layout: CityLayout, ri: int, d: float, cell: Vector2i, keep_out: PackedVector3Array = PackedVector3Array(), solid: Callable = Callable()) -> Site:
	var road := layout.roads[ri]
	var kind := kind_for(road)
	if kind == &"":
		return null
	var dist: PackedFloat64Array = layout.along[ri]
	var salt := floori(d)
	var s := Site.new()
	s.road_id = road.id
	s.road_kind = road.kind
	s.kind = kind
	s.cell = cell
	s.oneway = road.oneway
	s.lanes = CityLayout.lane_count(road)
	s.half_width = road.width / 2.0
	s.seed = int(CityHash.unit(road.id, 7300 + salt) * 1000000.0)
	s.id = int(CityHash.u32(road.id * 2654435761) ^ CityHash.u32(salt * 40503))
	var range_ := LANE_LENGTH if kind == &"lane" else PAVEMENT_LENGTH
	s.length = lerpf(range_.x, range_.y, CityHash.unit(road.id, 7400 + salt))
	s.side = 1.0 if CityHash.unit(road.id, 7500 + salt) < 0.5 else -1.0
	if kind == &"lane" and road.oneway:
		# A one-way's works close its left kerb lane (the signs say keep right).
		s.side = 1.0
	if kind == &"lane":
		var each := s.lanes if road.oneway else maxi(1, s.lanes / 2)
		var room := road.width if road.oneway else road.width / 2.0
		var lane_w := minf(MAX_LANE, room / each)
		s.band = Vector2(s.half_width - lane_w, s.half_width + 0.2)
	else:
		s.band = Vector2(s.half_width - PAVEMENT_INTO_ROAD, s.half_width + PAVEMENT_BAND)
	# India drives on the left: the left side's traffic goes along the road's points; a one-way's
	# traffic always does.
	s.upstream = -1.0 if (road.oneway or s.side > 0.0) else 1.0
	var at := CityLayout.point_along(road.points, dist, d)
	s.dir = at["dir"] as Vector2
	s.dir = s.dir.normalized()
	s.centre = at["p"] as Vector2
	var ext := s.extent()
	var lo := d + ext.x
	var hi := d + ext.y
	if lo < dist[0] + 1.0 or hi > dist[dist.size() - 1] - 1.0:
		return null
	for st in layout.blocked_stretches(ri, false):
		if hi > st.x and lo < st.y:
			return null
	# Straight over its whole extent.
	var step := 4.0
	var x := ext.x
	while x <= ext.y + 0.01:
		var q := CityLayout.point_along(road.points, dist, d + x)
		if (q["dir"] as Vector2).normalized().dot(s.dir) < STRAIGHT:
			return null
		x += step
	# Clear of every other road, crossings, shelters, water, peace zones and buildings.
	x = ext.x - JUNCTION_CLEAR
	while x <= ext.y + JUNCTION_CLEAR + 0.01:
		var c := s.point(x, 0.0)
		if layout.on_other_road(c, road.id, 2.0):
			return null
		if absf(x) <= s.length / 2.0 + 1.0 or (x >= ext.x and x <= ext.y):
			var outer := s.point(x, s.band.y + 1.0)
			if layout.on_other_road(outer, road.id, 1.0) or layout.on_other_road(s.point(x, s.half_width), road.id, 3.0):
				return null
			for p: Vector2 in [c, outer]:
				for o in keep_out:
					if p.distance_to(Vector2(o.x, o.y)) < o.z:
						return null
			if solid.is_valid() and kind == &"pavement" and absf(x) <= s.length / 2.0 and solid.call(s.point(x, s.band.y - 0.3)) == true:
				return null
		x += step
	# Peace zones over the whole extent, ends included (the steps above can miss the last metres).
	for o in keep_out:
		var zc := Vector2(o.x, o.y)
		for u: float in [0.0, s.band.y + 1.0]:
			var q0 := s.point(ext.x, u)
			var q1 := s.point(ext.y, u)
			if Geometry2D.get_closest_point_to_segment(zc, q0, q1).distance_to(zc) < o.z:
				return null
	var mid := s.centre
	var reach := s.length / 2.0 + TAPER + SPOT_CLEAR
	var c0 := layout.cell_at(mid - Vector2(reach, reach))
	var c1 := layout.cell_at(mid + Vector2(reach, reach))
	for cx in range(c0.x, c1.x + 1):
		for cz in range(c0.y, c1.y + 1):
			var k := Vector2i(cx, cz)
			for sp: WorldSpot in layout.spots.get(k, []):
				var l := s.local(sp.position)
				if l.x > ext.x - SPOT_CLEAR and l.x < ext.y + SPOT_CLEAR and absf(l.y) < s.band.y + 6.0:
					return null
			for sh: StreetFurniture.Shelter in layout.shelters.get(k, []):
				var l2 := s.local(sh.position)
				if l2.x > ext.x - SHELTER_CLEAR and l2.x < ext.y + SHELTER_CLEAR and absf(l2.y) < s.band.y + 6.0:
					return null
			for wi: int in layout.water_cells.get(k, PackedInt32Array()):
				var w := layout.waterways[wi]
				for i in w.points.size() - 1:
					for xx: float in [ext.x, 0.0, ext.y]:
						var q2 := s.point(xx, s.band.y * 0.5)
						if Geometry2D.get_closest_point_to_segment(q2, w.points[i], w.points[i + 1]).distance_to(q2) < w.width / 2.0 + s.band.y + 4.0:
							return null
	return s
