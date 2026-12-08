class_name PlacePlots
extends RefCounted
## Finds free ground for a place on the map (decision G-552), for the bake tool
## (`tools/places/bake_sites.gd`) and the test that checks the baked sites still stand free.
##
## A plot is free when no point of the place's footprint (sampled every `STEP` metres) is in a
## building (mapped or added by the fusion), on a road or footway or its footpath strip, in water,
## near a railway track, in a mapped sports pitch or playground, and no mapped wall, fence or
## barrier crosses it; it holds no mapped street object, no bus shelter, stands clear of raised
## roads and junction mouths and of every site taken before. Beach places must lie on mapped
## sand, parks inside a mapped park.
##
## Pure data over `WorldSource` and `CityLayouts` (it reads chunks and builds tile layouts, so it
## is slow: a tool, never the game).

const STEP := 1.5
## Clear of buildings by this much, metres.
const BUILDING_MARGIN := 0.7
## Clear of a railway track's centre line, metres.
const RAIL_CLEAR := 11.0
## The front edge stands this far behind the road's footpath strip, metres.
const FRONT_GAP := 0.5
const BARRIERS: Array[StringName] = [&"wall", &"fence", &"hedge", &"retaining_wall", &"jersey_barrier", &"guard_rail", &"platform", &"bus_platform", &"tree_row"]

var source: WorldSource
var layouts: CityLayouts
## Sites already placed (kept apart from new ones).
var taken: Array[PlaceCatalog.Site] = []
## Why the last `reason` call refused, counted (the tool prints them).
var refused: Dictionary[String, int] = {}

var _chunks: Dictionary[Vector2i, ChunkData] = {}
var _boxes: Dictionary[Vector2i, Array] = {}
var _rail: Dictionary[Vector2i, PackedVector2Array] = {}
var _landmarks: Array[Landmark] = []


static func create(world: WorldSource, city_layouts: CityLayouts, rail: RailNetwork = null) -> PlacePlots:
	var p := PlacePlots.new()
	p.source = world
	p.layouts = city_layouts
	p._landmarks = world.get_landmarks()
	if rail != null:
		for t in rail.tracks:
			for i in range(t.points.size() - 1):
				var a := t.points[i]
				var b := t.points[i + 1]
				var n := maxi(1, ceili(a.distance_to(b) / 6.0))
				for k in n + 1:
					var q := a.lerp(b, float(k) / float(n))
					var cell := Vector2i(floori(q.x / 64.0), floori(q.y / 64.0))
					if not p._rail.has(cell):
						p._rail[cell] = PackedVector2Array()
					p._rail[cell].append(q)
	return p


## The chunk at a cell with the fusion's added buildings (cached), or null when the map has none.
func chunk(cell: Vector2i) -> ChunkData:
	if _chunks.has(cell):
		return _chunks[cell]
	var c := source.read_chunk(cell)
	if c != null:
		source.apply_fusion(c)
		_boxes[cell] = StreetFurniture.building_boxes(c.buildings)
	_chunks[cell] = c
	if _chunks.size() > 600:
		# Old squares go: the tool walks the map tile by tile.
		var first: Vector2i = _chunks.keys()[0]
		_chunks.erase(first)
		_boxes.erase(first)
	return c


func _in_building(q: Vector2) -> bool:
	if clear_buildings:
		return false
	var cell := source.cell_at(q)
	# A building's outline may reach over from the neighbouring square: its own and the eight round it
	# only when the point is near an edge would be exact; buildings are stored whole in one square, so
	# the neighbours are asked too.
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var c := chunk(cell + Vector2i(dx, dz))
			if c == null or c.buildings.is_empty():
				continue
			var boxes: Array[Rect2] = []
			boxes.assign(_boxes[cell + Vector2i(dx, dz)])
			if StreetFurniture.in_building(c.buildings, boxes, q, BUILDING_MARGIN):
				return true
			# Within the margin of a wall counts too.
			for k in c.buildings.size():
				var r := boxes[k]
				if q.x < r.position.x - BUILDING_MARGIN or q.x > r.end.x + BUILDING_MARGIN or q.y < r.position.y - BUILDING_MARGIN or q.y > r.end.y + BUILDING_MARGIN:
					continue
				if _near_outline(q, c.buildings[k].outline, BUILDING_MARGIN):
					return true
	return false


static func _near_outline(q: Vector2, outline: PackedVector2Array, margin: float) -> bool:
	var j := outline.size() - 1
	for i in outline.size():
		if Geometry2D.get_closest_point_to_segment(q, outline[j], outline[i]).distance_squared_to(q) < margin * margin:
			return true
		j = i
	return false


## Whether a point is in an area of `kind` (&"park", &"water", &"beach") of its own square.
func in_area(q: Vector2, kind: StringName) -> bool:
	var c := chunk(source.cell_at(q))
	if c == null:
		return false
	for a in c.areas:
		if a.kind == kind and StreetFurniture.point_in_polygon(q, a.outline):
			return true
	return false


## Set by the bake for the big termini: mapped buildings in the footprint do not refuse the plot (the
## game cuts them away, `Clearway` pads), nor do service lanes and footways inside it.
var clear_buildings := false


## Whether the only ways at `q` are service lanes, tracks and footways (the terminus replaces them).
func _only_minor_roads(layout: CityLayout, q: Vector2, extra: float) -> bool:
	var major := [false]
	layout.segments_near(q, 40.0, func(ri: int, i: int) -> bool:
		var road := layout.roads[ri]
		if road.kind in [&"footway", &"service", &"track", &"path", &"pedestrian", &"cycleway", &"steps"]:
			return false
		var reach := road.width / 2.0 + extra + RoadStyle.of(road).verge
		var p := Geometry2D.get_closest_point_to_segment(q, road.points[i], road.points[i + 1])
		if p.distance_squared_to(q) < reach * reach:
			major[0] = true
		return major[0])
	return not major[0]


## Whether a point is on a road, a footway or the footpath strip beside a road (`extra` more metres).
func on_road(layout: CityLayout, q: Vector2, extra: float) -> bool:
	var found := [false]
	layout.segments_near(q, 40.0, func(ri: int, i: int) -> bool:
		var road := layout.roads[ri]
		var reach := road.width / 2.0 + extra
		if road.kind != &"footway":
			reach += RoadStyle.of(road).verge
		var p := Geometry2D.get_closest_point_to_segment(q, road.points[i], road.points[i + 1])
		if p.distance_squared_to(q) < reach * reach:
			found[0] = true
		return found[0])
	return found[0]


## A raised or covered road (flyover, bridge, tunnel) within `reach` metres.
func near_raised(layout: CityLayout, q: Vector2, reach: float) -> bool:
	var found := [false]
	layout.segments_near(q, reach + 20.0, func(ri: int, i: int) -> bool:
		var road := layout.roads[ri]
		if not (road.bridge or road.tunnel or road.is_raised()):
			return false
		var p := Geometry2D.get_closest_point_to_segment(q, road.points[i], road.points[i + 1])
		if p.distance_to(q) < reach + road.width / 2.0:
			found[0] = true
		return found[0])
	return found[0]


func _near_rail(q: Vector2) -> bool:
	if _rail.is_empty():
		return false
	var cell := Vector2i(floori(q.x / 64.0), floori(q.y / 64.0))
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var list: PackedVector2Array = _rail.get(cell + Vector2i(dx, dz), PackedVector2Array())
			for p in list:
				if p.distance_squared_to(q) < RAIL_CLEAR * RAIL_CLEAR:
					return true
	return false


func _in_water(layout: CityLayout, q: Vector2) -> bool:
	if in_area(q, &"water"):
		return true
	for w in layout.water_in(source.cell_at(q)):
		var reach := w.width / 2.0 + 2.5
		for i in range(w.points.size() - 1):
			if Geometry2D.get_closest_point_to_segment(q, w.points[i], w.points[i + 1]).distance_squared_to(q) < reach * reach:
				return true
	var sea := source.get_sea()
	if sea != null and sea.outline.size() >= 3 and StreetFurniture.point_in_polygon(q, sea.outline):
		return true
	return false


func _count(why: String) -> String:
	refused[why] = int(refused.get(why, 0)) + 1
	return why


## "" when the site's footprint is free, else why not (one word).
func reason(site: PlaceCatalog.Site, own_road_extra: float = 0.2) -> String:
	var kind := site.kind
	var centre := site.centre()
	var bounds := source.get_bounds()
	var corners := site.corners()
	for c in corners:
		if not bounds.has_point(c):
			return _count("edge")
	for t in taken:
		if t.centre().distance_to(centre) < t.radius() + site.radius() + 3.0:
			# Rough circles first; then the real rectangles (two long sheds may stand end to end).
			if _rects_meet(t, site, 3.0):
				return _count("taken")
	for l in _landmarks:
		if l.position.distance_to(centre) < maxf(l.radius, 30.0) + site.radius():
			return _count("landmark")
	var layout := layouts.layout_for(source.cell_at(centre))
	if layout == null:
		return _count("no_layout")
	if near_raised(layout, centre, site.radius() + 6.0):
		return _count("raised")
	# The sample points: the footprint every STEP metres, edges included.
	var r := kind.rect
	var nx := maxi(1, ceili(r.size.x / STEP))
	var nz := maxi(1, ceili(r.size.y / STEP))
	var want: StringName = &"beach" if kind.ground == &"sand" else (&"park" if kind.id == "park" else &"")
	# Corners and the middle first: most plots fail there.
	var order: Array[Vector2i] = [Vector2i(0, 0), Vector2i(nx, 0), Vector2i(0, nz), Vector2i(nx, nz), Vector2i(nx / 2, nz / 2)]
	for ix in nx + 1:
		for iz in nz + 1:
			order.append(Vector2i(ix, iz))
	for o in order:
		var q := site.to_world(Vector3(r.position.x + r.size.x * float(o.x) / float(nx), 0.0, -(r.position.y + r.size.y * float(o.y) / float(nz))))
		if want != &"" and not in_area(q, want):
			return _count("not_" + String(want))
		if _in_building(q):
			return _count("building")
		if on_road(layout, q, own_road_extra) and not (clear_buildings and _only_minor_roads(layout, q, own_road_extra)):
			return _count("road")
		if _near_rail(q):
			return _count("rail")
		if _in_water(layout, q):
			return _count("water")
		if want == &"" and in_area(q, &"beach"):
			return _count("sand")
	if clear_buildings:
		return ""
	return _detail_reason(site)


## Mapped walls, fences, pitches, street objects and bus shelters in the footprint.
func _detail_reason(site: PlaceCatalog.Site) -> String:
	var centre := site.centre()
	var reach := ceili(site.radius() / source.get_chunk_size()) + 0
	var cell := source.cell_at(centre)
	var seen_lines: Dictionary[int, bool] = {}
	for dx in range(-reach - 1, reach + 2):
		for dz in range(-reach - 1, reach + 2):
			var c := cell + Vector2i(dx, dz)
			var detail := source.detail_for(c)
			if detail != null and detail.ok():
				for line in detail.lines_in(c):
					var id := line.get_instance_id()
					if seen_lines.has(id) or not BARRIERS.has(line.kind):
						continue
					seen_lines[id] = true
					var n := line.points.size()
					for i in range(n - 1 if not line.closed else n):
						if _segment_in(site, line.points[i], line.points[(i + 1) % n]):
							return _count("barrier")
				for zone in detail.zones_in(c):
					if StreetFurniture.point_in_polygon(centre, zone.outline):
						return _count("zone")
					for q in zone.outline:
						if site.contains(q):
							return _count("zone")
				for obj in detail.objects_in(c):
					if site.contains(obj.position, 0.6):
						return _count("object")
			var layout := layouts.layout_for(c)
			if layout != null:
				for shelter: Variant in layout.shelters.get(c, []):
					var s := shelter as StreetFurniture.Shelter
					if s != null:
						for q in StreetFurniture.shelter_corners(s):
							if site.contains(q, 2.0):
								return _count("shelter")
	return ""


## Whether a segment (world metres) passes through the site's footprint.
static func _segment_in(site: PlaceCatalog.Site, a: Vector2, b: Vector2) -> bool:
	var n := maxi(1, ceili(a.distance_to(b) / 1.0))
	for k in n + 1:
		if site.contains(a.lerp(b, float(k) / float(n)), 0.3):
			return true
	return false


static func _rects_meet(a: PlaceCatalog.Site, b: PlaceCatalog.Site, gap: float) -> bool:
	for pair: Array in [[a, b], [b, a]]:
		var one := pair[0] as PlaceCatalog.Site
		var other := pair[1] as PlaceCatalog.Site
		var corners := other.corners()
		for i in corners.size():
			var p := corners[i]
			var q := corners[(i + 1) % corners.size()]
			for k in 9:
				if one.contains(p.lerp(q, float(k) / 8.0), gap):
					return true
		if one.contains(other.centre(), gap):
			return true
	return false


## A site of `kind` fronting the road nearest to `anchor`, slid along it up to `slide` metres either
## way, on either side (the anchor's side first); null when none is free. The site is not added to
## `taken`: the caller keeps it or not.
func beside_road(catalog_kind: PlaceCatalog.Kind, anchor: Vector2, slide: float, step: float = 4.0) -> PlaceCatalog.Site:
	var layout := layouts.layout_for(source.cell_at(anchor))
	if layout == null:
		return null
	var hit := layout.nearest_road_point(anchor)
	if hit.is_empty() or float(hit["distance"]) > 160.0:
		return null
	var q: Vector2 = hit["point"]
	var h := float(hit["heading"])
	var dir := Vector2(-sin(h), -cos(h))
	var left := Vector2(-dir.y, dir.x)
	var first_side := 1.0 if (anchor - q).dot(left) >= 0.0 else -1.0
	var steps := floori(slide / step)
	for k in range(0, 2 * steps + 1):
		var along := float((k + 1) / 2) * step * (1.0 if k % 2 == 1 else -1.0)
		var p := q + dir * along
		var at := layout.nearest_road_point(p)
		if at.is_empty() or float(at["distance"]) > 12.0:
			continue
		var road := layout.roads[int(at["road_index"])]
		if road.kind == &"footway" or road.bridge or road.tunnel or road.is_raised() or road.kind == &"motorway" or road.kind == &"trunk":
			continue
		var ah := float(at["heading"])
		var adir := Vector2(-sin(ah), -cos(ah))
		var aleft := Vector2(-adir.y, adir.x)
		var back := road.width / 2.0 + RoadStyle.of(road).verge + FRONT_GAP
		for side: float in [first_side, -first_side]:
			var n := aleft * side
			var site := fronting(catalog_kind, (at["point"] as Vector2) + n * back, n)
			# A junction mouth in front of the place: skip (its arms would cross the forecourt).
			if _junction_near(layout, at["point"] as Vector2, catalog_kind.rect.size.x / 2.0 + 7.0):
				_count("junction")
				continue
			if reason(site) == "":
				return site
	return null


## The site whose front edge is centred on `front`, with the place lying on the `inward` side.
static func fronting(kind: PlaceCatalog.Kind, front: Vector2, inward: Vector2) -> PlaceCatalog.Site:
	var az := -inward.normalized()
	var yaw := atan2(az.x, az.y)
	var ax := Vector2(cos(yaw), -sin(yaw))
	var s := PlaceCatalog.Site.new()
	s.kind = kind
	s.yaw = yaw
	s.origin = front - ax * kind.rect.get_center().x + az * kind.rect.position.y
	return s


## The site centred on `centre` whose front looks along `towards` (a direction to the street or the walk).
static func centred(kind: PlaceCatalog.Kind, centre: Vector2, towards: Vector2) -> PlaceCatalog.Site:
	var half := kind.rect.size.y / 2.0
	return fronting(kind, centre + towards.normalized() * half, -towards)


func _junction_near(layout: CityLayout, p: Vector2, reach: float) -> bool:
	var found := [false]
	layout.segments_near(p, reach + 10.0, func(ri: int, i: int) -> bool:
		var road := layout.roads[ri]
		if road.kind == &"footway":
			return false
		for end: Vector2 in [road.points[i], road.points[i + 1]]:
			if end.distance_to(p) > reach:
				continue
			var node: CityLayout.RoadNode = layout.nodes.get(CityLayout.node_key(end))
			if node != null and node.degree >= 3:
				found[0] = true
		return found[0])
	return found[0]


## A site of `kind` centred at `centre`, facing the nearest road (null when none is free there).
func facing_road(catalog_kind: PlaceCatalog.Kind, centre: Vector2, max_road: float) -> PlaceCatalog.Site:
	var layout := layouts.layout_for(source.cell_at(centre))
	if layout == null:
		return null
	var hit := layout.nearest_road_point(centre, false)
	if hit.is_empty() or float(hit["distance"]) > max_road:
		return null
	var to := (hit["point"] as Vector2) - centre
	if to.length() < 1.0:
		return null
	# Square to the road, not skewed towards the nearest point's exact bearing.
	var h := float(hit["heading"])
	var dir := Vector2(-sin(h), -cos(h))
	var n := Vector2(-dir.y, dir.x)
	if n.dot(to) < 0.0:
		n = -n
	var site := centred(catalog_kind, centre, n)
	return site if reason(site) == "" else null
