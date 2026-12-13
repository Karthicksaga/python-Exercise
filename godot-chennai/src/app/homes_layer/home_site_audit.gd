class_name HomeSiteAudit
extends RefCounted
## Numbers for one home for sale as the city draws it (G-2480; owner, 11 Dec 2026: "the building
## is present in the middle of the road"). Node-free; the unit test `test_home_site_audit.gd` and
## the tool `tests/tools/home_audit.gd` both use it.
##
## Measured on the footprints the chunk build draws (`ChunkBuilder.drawn_buildings`), not on the
## raw OSM outline: the clearway cuts footprints back from carriageways and drops overlaps, and a
## door placed on the raw outline then stood in the road.
## - `raw_into_road`, `drawn_into_road`: how far the footprint reaches inside any drivable road's
##   carriageway, metres (the road's centre line inside the footprint counts as half its width);
## - `door_off_wall`: the door's distance from the drawn wall, metres;
## - `stand_on_road`, `stand_in_building`, `stand_clear`: the standing spot on a carriageway, inside
##   a drawn footprint, and its distance from the nearest other footprint's wall, metres;
## - `path_blocked`: the straight walk from the standing spot to the door crosses another footprint;
## - `board_on_road`, `board_in_building`: a post of the FOR SALE board or the doorstep on a
##   carriageway or inside a footprint;
## - `faces_road`: the door's normal points at the nearest drivable road (`road_distance` metres off);
## - `pack_model`: the 100-pack would draw a sculpted model of another shape there instead.

## A footprint may reach this far into a carriageway (the clearway's own tolerance, 0.5 m) before
## the audit calls it "in the road", metres.
const ROAD_TOLERANCE := 0.5
## The standing spot keeps at least this far from a wall that is not its own (the walking body's
## radius and a step), metres.
const STAND_CLEAR := 0.35
## A door this far from the nearest drivable road's centre line no longer "faces the road", metres.
const ROAD_FAR := 30.0
## The board's posts and the doorstep, in the view's local frame (x along the wall, z out of it).
const BOARD_POINTS: Array[Vector2] = [Vector2(0.85, 1.0), Vector2(2.65, 1.0), Vector2(0.0, 0.8)]

var id: String = ""
var osm: int = 0
var resolved: bool = false
var raw_into_road: float = 0.0
var drawn_into_road: float = 0.0
var drawn: bool = false
var door_off_wall: float = INF
var stand_on_road: bool = false
var stand_in_building: bool = false
## The standing spot inside the home's own footprint (the kerb fallback put it behind the wall).
var stand_in_own: bool = false
var door: Vector2 = Vector2.ZERO
var stand: Vector2 = Vector2.ZERO
var stand_clear: float = INF
var path_blocked: bool = false
var board_on_road: bool = false
var board_in_building: bool = false
var faces_road: bool = false
var road_distance: float = INF
var pack_model: bool = false
var edge_length: float = 0.0


## Every problem, in words (empty: the home is fine).
func problems() -> PackedStringArray:
	var out := PackedStringArray()
	if not resolved:
		out.append("not resolved (building not drawn, or no wall fit for a door)")
		return out
	if not drawn:
		out.append("the building is not drawn")
	if raw_into_road > ROAD_TOLERANCE:
		out.append("the OSM footprint reaches %.1f m into a carriageway" % raw_into_road)
	if drawn_into_road > ROAD_TOLERANCE:
		out.append("the drawn footprint reaches %.1f m into a carriageway" % drawn_into_road)
	if door_off_wall > 0.25:
		out.append("the door is %.2f m off the drawn wall" % door_off_wall)
	if stand_on_road:
		out.append("the standing spot is on a carriageway")
	if stand_in_own:
		out.append("the standing spot is inside the home itself")
	if stand_in_building:
		out.append("the standing spot is inside another building")
	elif stand_clear < STAND_CLEAR:
		out.append("the standing spot is %.2f m from another wall" % stand_clear)
	if path_blocked:
		out.append("the walk to the door crosses another building")
	if board_on_road:
		out.append("the board or doorstep stands on a carriageway")
	if board_in_building:
		out.append("the board or doorstep stands inside a building")
	if not faces_road:
		out.append("the door does not face the road (%.0f m away)" % road_distance)
	if pack_model:
		out.append("the building pack draws another model there")
	return out


func row() -> String:
	return "%-16s door=(%.1f,%.1f) stand=(%.1f,%.1f) osm=%-10d raw_in=%.2f drawn_in=%.2f door_off=%.2f stand_clear=%.2f road=%.1f edge=%.1f faces=%s pack=%s | %s" % [id, door.x, door.y, stand.x, stand.y, osm, raw_into_road, drawn_into_road, door_off_wall, stand_clear, road_distance, edge_length, faces_road, pack_model, "; ".join(problems()) if not problems().is_empty() else "ok"]


## A kit for tools and tests that draws the footprints as the game does (no models, no meshes).
static func tool_kit(source: WorldSource, layouts: CityLayouts) -> ChunkBuilder.Kit:
	var kit := ChunkBuilder.Kit.new()
	kit.source = source
	kit.layouts = layouts
	kit.clearway = Clearway.load_default(source.get_grid_origin(), source.get_chunk_size())
	kit.landmarks = LandmarkSpec.load_all()
	kit.hospitals = HospitalSites.all()
	kit.palettes = AreaPalettes.load_file()
	kit.signs = SignCategories.shared()
	kit.own_footprint = HomeListings.osm_ids()
	if BuildingPack.available():
		var pack := BuildingPack.load_pack(false)
		if pack.error == "":
			kit.building_pack = pack
	return kit


## `on_drawn` false places the door as before G-2480 (on the raw OSM outline), for before and after.
static func audit(l: HomeListing, kit: ChunkBuilder.Kit, on_drawn: bool = true) -> HomeSiteAudit:
	var a := HomeSiteAudit.new()
	a.id = l.id
	a.osm = l.osm
	var raw := _raw_building(l, kit.source)
	var layout := kit.layouts.layout_for(kit.source.cell_at(l.at))
	if raw != null:
		a.raw_into_road = into_road(raw.outline, layout)
	var s := HomeSite.resolve(l, kit.source, kit.layouts, kit if on_drawn else null)
	if s == null:
		return a
	a.resolved = true
	a.edge_length = s.edge_length
	var others: Array[PackedVector2Array] = []
	var own: Array[PackedVector2Array] = []
	for cell in kit.source.chunks_near(s.centre, 60.0):
		for b in ChunkBuilder.drawn_buildings(kit, cell):
			if b.id == l.osm:
				own.append(b.outline)
			else:
				others.append(b.outline)
	a.drawn = not own.is_empty()
	for poly in own:
		a.drawn_into_road = maxf(a.drawn_into_road, into_road(poly, layout))
		a.door_off_wall = minf(a.door_off_wall, ring_distance(s.door, poly))
	a.stand_on_road = layout.on_carriageway(s.stand)
	a.door = s.door
	a.stand = s.stand
	for poly in own:
		if Geometry2D.is_point_in_polygon(s.stand, poly):
			a.stand_in_own = true
	for poly in others:
		if Geometry2D.is_point_in_polygon(s.stand, poly):
			a.stand_in_building = true
		a.stand_clear = minf(a.stand_clear, ring_distance(s.stand, poly))
		if _segment_crosses(s.stand, s.door, poly):
			a.path_blocked = true
	# The view's +x is UP x normal: in plan (x, z) that is (normal.y, -normal.x).
	var along := Vector2(s.normal.y, -s.normal.x)
	for q in BOARD_POINTS:
		var p := s.door + along * q.x + s.normal * q.y
		if layout.on_carriageway(p):
			a.board_on_road = true
		for poly in others + own:
			if Geometry2D.is_point_in_polygon(p, poly):
				a.board_in_building = true
	var hit := layout.nearest_road_point(s.door)
	if not hit.is_empty():
		a.road_distance = float(hit["distance"])
		var to: Vector2 = (hit["point"] as Vector2) - s.door
		a.faces_road = a.road_distance <= ROAD_FAR and s.normal.dot(to) > 0.0
	if kit.building_pack != null and not kit.own_footprint.has(l.osm):
		a.pack_model = kit.building_pack.asset_index_for(l.osm) >= 0
	return a


## How far a footprint reaches inside the carriageway of any drivable road (not a tunnel), metres:
## the road's half width minus the distance from its centre line to the footprint, at most.
static func into_road(poly: PackedVector2Array, layout: CityLayout) -> float:
	var worst := 0.0
	var box := Clearway.box_of(poly).grow(CityLayout.MAX_HALF_WIDTH + 1.0)
	for code in layout.segments_in(box):
		var road := layout.roads[code >> 16]
		if road.kind == &"footway" or road.tunnel:
			continue
		var i := code & 0xffff
		var d := Clearway.segment_polygon_distance(road.points[i], road.points[i + 1], poly)
		worst = maxf(worst, road.width / 2.0 - d)
	return worst


static func ring_distance(p: Vector2, poly: PackedVector2Array) -> float:
	var best := INF
	for i in poly.size():
		var q := Geometry2D.get_closest_point_to_segment(p, poly[i], poly[(i + 1) % poly.size()])
		best = minf(best, q.distance_to(p))
	return best


static func _segment_crosses(a: Vector2, b: Vector2, poly: PackedVector2Array) -> bool:
	if Geometry2D.is_point_in_polygon(a, poly) or Geometry2D.is_point_in_polygon(b, poly):
		return true
	for i in poly.size():
		if Geometry2D.segment_intersects_segment(a, b, poly[i], poly[(i + 1) % poly.size()]) != null:
			return true
	return false


static func _raw_building(l: HomeListing, source: WorldSource) -> Building:
	for cell in source.chunks_near(l.at, 30.0):
		for b in source.read_chunk(cell).buildings:
			if b.id == l.osm:
				return b
	return null
