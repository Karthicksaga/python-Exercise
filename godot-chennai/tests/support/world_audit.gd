extends RefCounted
## What stands in what, over the whole map (owner, 11 Dec 2026: "analyse all the places any collision
## is there"). Works on the footprints the chunk build really draws (`ChunkBuilder.plan_buildings` and
## `ChunkBuilder.plan_pack`), a 10 km tile at a time, with no meshes: a few milliseconds a chunk.
## Not a test: `tests/tools/world_collision_audit.gd` runs it over the map,
## `tests/unit/test_world_collisions.gd` over a fast set of places.
##
## Faults (each a Dictionary {type, a, b, x, z, m (how bad, m² or m), w (weight)}):
## - `building_building`: two footprints share more than SHARE m² (across chunk edges too);
## - `building_site`: a footprint reaches into a landmark, hospital, place, petrol bunk, station
##   stair or office, police station or standing vehicle;
## - `site_site`: two of those reach into each other;
## - `building_road` / `building_footway` / `building_rail` / `building_platform`: by Clearway's rule;
## - `site_road` / `site_rail`: a placed thing in a carriageway or on the railway;
## - `building_mapped_platform`: a footprint on a railway platform mapped in OSM (m² on it);
## - `building_between_tracks`: another dataset's footprint between two running lines (its m²).

const SHARE := 1.0
const PACK_SHARE := 1.0
const GRID := 100.0


## One placed thing: a landmark part, a place, a station building...
class Thing:
	extends RefCounted
	var kind: String = ""
	var id: String = ""
	var poly: PackedVector2Array = PackedVector2Array()
	var low: float = 0.0
	var high: float = 4.0
	var box: Rect2
	## Things of one group are one built thing (a station, a landmark): never compared.
	var group: String = ""
	## A thing that is only ground (a platform deck's own margin, a forecourt): not a solid in a road test.
	var flat: bool = false


var kit: ChunkBuilder.Kit
var source: RegionalWorldSource
var network: RailNetwork
var platforms: Array[StationLayout.Platform] = []
var things: Array[Thing] = []
var faults: Array[Dictionary] = []
var counts: Dictionary[String, int] = {}
var buildings_checked: int = 0
var cells_checked: int = 0
## Cell -> planned footprints (kept for the edges).
var _plans: Dictionary[Vector2i, Array] = {}
var _grid: Dictionary[Vector2i, Array] = {}
var _hot: PackedVector2Array = PackedVector2Array()


## The building kit the game uses (`CityWorld.setup`), without models or materials.
static func make_kit(src: RegionalWorldSource) -> ChunkBuilder.Kit:
	var k := ChunkBuilder.Kit.new()
	k.source = src
	k.layouts = CityLayouts.create(src)
	k.signs = SignCategories.shared()
	k.palettes = AreaPalettes.load_file()
	k.landmarks = LandmarkSpec.load_all()
	k.hospitals = HospitalSites.all()
	k.clearway = Clearway.load_default(src.get_grid_origin(), src.get_chunk_size())
	return k


## `full` false: only the buildings (the edge bake): no placed things, no clearway.
func _init(src: RegionalWorldSource = null, full: bool = true) -> void:
	source = src
	if source == null:
		source = RegionalWorldSource.new()
		source.open()
	kit = make_kit(source)
	if not full:
		kit.clearway = null
		return
	network = RailNetwork.load_file()
	platforms = StationLayout.platforms(network)
	_gather()


# --- the placed things ---------------------------------------------------------------------------

func _thing(kind: String, id: String, poly: PackedVector2Array, low: float, high: float, group: String = "", flat: bool = false) -> Thing:
	var t := Thing.new()
	t.kind = kind
	t.id = id
	t.poly = poly
	t.low = low
	t.high = high
	t.group = group if group != "" else "%s:%s" % [kind, id]
	t.flat = flat
	if poly.size() < 3:
		return t
	t.box = Clearway.box_of(poly)
	things.append(t)
	for gx in range(floori(t.box.position.x / GRID), floori(t.box.end.x / GRID) + 1):
		for gz in range(floori(t.box.position.y / GRID), floori(t.box.end.y / GRID) + 1):
			var key := Vector2i(gx, gz)
			if not _grid.has(key):
				_grid[key] = []
			_grid[key].append(t)
	return t


func things_near(box: Rect2) -> Array[Thing]:
	var out: Array[Thing] = []
	for gx in range(floori(box.position.x / GRID), floori(box.end.x / GRID) + 1):
		for gz in range(floori(box.position.y / GRID), floori(box.end.y / GRID) + 1):
			for t: Thing in _grid.get(Vector2i(gx, gz), []):
				if t.box.intersects(box) and not out.has(t):
					out.append(t)
	return out


static func _rect(p: StationLayout.Platform, u0: float, u1: float, w0: float, w1: float) -> PackedVector2Array:
	return PackedVector2Array([p.world(u0, w0), p.world(u1, w0), p.world(u1, w1), p.world(u0, w1)])


func _gather() -> void:
	for spec in kit.landmarks:
		for part: String in spec.footprints:
			var role: StringName = spec.roles.get(part, &"")
			if role == &"model" or role == &"model_rect":
				_thing("landmark", "%s/%s" % [spec.id, part], spec.outline(part), 0.0, maxf(spec.height, 6.0), "landmark:" + spec.id)
		_landmark_boxes(spec)
	for h in kit.hospitals:
		_thing("hospital", h.id, h.outline(), 0.0, 12.0)
	var catalog := PlaceCatalog.load_files()
	for s in catalog.sites:
		_thing("place", "%s/%d" % [s.kind.id, s.id], s.corners(), 0.0, 4.0, "", s.kind.id in ["park", "zoo", "bus_terminus", "bus_stand"])
	var bunks := PetrolBunks.load_file()
	for b in bunks.bunks:
		var h: Vector2 = PetrolBunks.HALF[b.size]
		_thing("bunk", str(b.id), PackedVector2Array([b.to_world(-h.x, -h.y), b.to_world(h.x, -h.y), b.to_world(h.x, h.y), b.to_world(-h.x, h.y)]), 0.0, 5.0, "", true)
	for p in platforms:
		var group := "station:%s" % p.station.name
		var half := RailRules.PLATFORM_LENGTH / 2.0
		var lo := minf(p.near, p.far)
		var hi := maxf(p.near, p.far)
		var base := p.base()
		for k in 11:
			var u0 := -half + k * 10.0
			_thing("platform", p.key, _rect(p, u0, u0 + 10.0, lo, hi), maxf(0.0, base - 1.6), base + 4.4, group, true)
		if p.elevated():
			var st := StationLayout.mrts_stair(p)
			_thing("station_stair", p.key, _rect(p, minf(st.landing_from, minf(st.top_u, st.foot_u)), maxf(st.landing_to, maxf(st.top_u, st.foot_u)), st.w0, st.w1), 0.0, st.top, group)
		else:
			for end: float in [-1.0, 1.0]:
				_thing("platform_ramp", p.key, _rect(p, half * end, (half + 6.0) * end, lo, hi), 0.0, 0.9, group)
			if not p.shares_fob:
				var u1 := p.fob_u + StationLayout.FOB_HALF_WIDTH
				var run := StationLayout.FOB_HEIGHT / StationLayout.STAIR_SLOPE
				if p.stair_from:
					_thing("station_stair", p.key, _rect(p, u1, u1 + run, p.fob_from, p.fob_from + StationLayout.STAIR_WIDTH), 0.0, 8.0, group)
				if p.stair_to:
					_thing("station_stair", p.key, _rect(p, u1, u1 + run, p.fob_to - StationLayout.STAIR_WIDTH, p.fob_to), 0.0, 8.0, group)
				_thing("fob", p.key, _rect(p, p.fob_u - StationLayout.FOB_HALF_WIDTH, u1, p.fob_from, p.fob_to), 6.4, 9.7, group)
				if p.has_office:
					_thing("station_office", p.key, _rect(p, p.office_u - StationLayout.OFFICE_HALF_LENGTH, p.office_u + StationLayout.OFFICE_HALF_LENGTH, p.office_w - StationLayout.OFFICE_HALF_DEPTH, p.office_w + StationLayout.OFFICE_HALF_DEPTH), 0.0, 3.8, group)
	for s in TransportScenery.load_spots():
		_thing("stand", s.model, _box(s.at, s.yaw, Vector2(1.5, 5.0)), 0.0, 3.0)



static func _box(at: Vector2, yaw: float, half: Vector2) -> PackedVector2Array:
	var x := Vector2(cos(yaw), -sin(yaw)) * half.x
	var z := Vector2(sin(yaw), cos(yaw)) * half.y
	return PackedVector2Array([at - x - z, at + x - z, at + x + z, at - x + z])


## The landmark model's `COL_` boxes that stand on the ground.
func _landmark_boxes(spec: LandmarkSpec) -> void:
	var scene_res := ResourceLoader.load(spec.glb_path(), "PackedScene") as PackedScene
	if scene_res == null:
		return
	var root := scene_res.instantiate() as Node3D
	var found: Array[MeshInstance3D] = []
	LandmarkModels._collect(root, found)
	for mi in found:
		if not mi.name.begins_with("COL_"):
			continue
		var box := LandmarkModels._global_in(root, mi) * mi.mesh.get_aabb()
		if box.position.y > 4.0 or box.end.y < 0.75:
			continue
		var o := spec.origin + Vector2(box.position.x, box.position.z)
		var e := spec.origin + Vector2(box.end.x, box.end.z)
		_thing("landmark_solid", "%s/%s" % [spec.id, mi.name], PackedVector2Array([o, Vector2(e.x, o.y), e, Vector2(o.x, e.y)]), box.position.y, box.end.y, "landmark:" + spec.id)
	root.free()


## The police station at `point` as the game plans it, as things.
func add_police(point: Vector2) -> void:
	var cell := source.cell_at(point)
	var all: Array[Building] = []
	var trees: Array[WorldTree] = []
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for b: Building in plan(cell + Vector2i(dx, dz)):
				all.append(b)
	var s := PoliceStations.plan(point, kit.layouts.layout_for(cell), all, StreetFurniture.building_boxes(all), trees)
	var id := str(s.id)
	if s.kind == PoliceStations.COMPOUND:
		_thing("police", id, s.outline(), 0.0, 6.0, "police:" + id)


# --- the chunks' buildings -----------------------------------------------------------------------

## The footprints a cell draws (kept until `forget`).
func plan(cell: Vector2i) -> Array:
	if _plans.has(cell):
		return _plans[cell]
	var out: Array[Building] = []
	if source.cells.has(cell):
		var chunk := source.read_chunk(cell)
		if chunk.ok():
			var layout := kit.layouts.layout_for(cell)
			var size := layout.chunk_size
			var square := Rect2(source.get_grid_origin() + Vector2(cell) * size, Vector2(size, size))
			ChunkBuilder.plan_buildings(kit, cell, chunk, layout, square, source.detail_for(cell))
			out = chunk.buildings
	_plans[cell] = out
	return out


## The other datasets' buildings to leave out because they stand in the next chunk's (`EdgeDrops`):
## dataset -> {source id: true}.
func edge_losers(cell: Vector2i, into: Dictionary[String, Dictionary]) -> void:
	var layout := kit.layouts.layout_for(cell)
	var size := layout.chunk_size
	var square := Rect2(source.get_grid_origin() + Vector2(cell) * size, Vector2(size, size))
	var own: Array[Building] = []
	for b: Building in plan(cell):
		if b.outline.size() >= 3 and not square.grow(-30.0).encloses(Clearway.box_of(b.outline)):
			own.append(b)
	if own.is_empty():
		return
	var all: Array[Building] = own.duplicate()
	var reach := square.grow(30.0)
	for d: Vector2i in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, -1)]:
		for b: Building in plan(cell + d):
			if b.outline.size() >= 3 and reach.intersects(Clearway.box_of(b.outline)):
				all.append(b)
	for pr in BuildingOverlap.pairs(all, SHARE, 0.02):
		var i := int(pr.x)
		var j := int(pr.y)
		if i >= own.size() or j < own.size():
			continue
		var a := all[i]
		var b := all[j]
		var lose := a if a.fusion_source != &"osm" else b
		if a.fusion_source != &"osm" and b.fusion_source != &"osm":
			lose = a if BuildingOverlap.area(a.outline) < BuildingOverlap.area(b.outline) else b
		if lose.fusion_source == &"osm" or lose.source_id <= 0:
			fault("building_building_edge", name_of(a), name_of(b), Clearway.box_of(lose.outline).get_center(), pr.z)
			continue
		var key := String(lose.fusion_source)
		if not into.has(key):
			into[key] = {}
		var row: Dictionary = into[key]
		row[lose.source_id] = true


func forget() -> void:
	_plans.clear()


## Forgets the plans of the columns before `cx`.
func forget_before(cx: int) -> void:
	for cell: Vector2i in _plans.keys():
		if cell.x < cx:
			_plans.erase(cell)


func fault(type: String, a: String, b: String, at: Vector2, bad: float) -> void:
	counts[type] = counts.get(type, 0) + 1
	faults.append({"type": type, "a": a, "b": b, "x": snappedf(at.x, 0.1), "z": snappedf(at.y, 0.1), "m": snappedf(bad, 0.01)})


static func name_of(b: Building) -> String:
	return "%s %d%s" % [b.fusion_source, b.source_id if b.source_id > 0 else b.id, " part" if b.is_part else ""]


static func heights_meet(b: Building, low: float, high: float) -> bool:
	return b.min_height < high and (b.height if b.height > 0.0 else 6.0) > low


## Everything wrong with one cell's buildings (its own, and where they meet the next cells').
func check_cell(cell: Vector2i) -> void:
	var own: Array[Building] = []
	own.assign(plan(cell))
	if own.is_empty():
		return
	cells_checked += 1
	buildings_checked += own.size()
	var layout := kit.layouts.layout_for(cell)
	var size := layout.chunk_size
	var square := Rect2(source.get_grid_origin() + Vector2(cell) * size, Vector2(size, size))
	# Its own, and the next cells' that reach over the line (or that its own reach).
	var reach := square
	for b in own:
		if b.outline.size() >= 3:
			reach = reach.merge(Clearway.box_of(b.outline))
	var all: Array[Building] = own.duplicate()
	for d: Vector2i in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, -1)]:
		for b: Building in plan(cell + d):
			if b.outline.size() >= 3 and reach.intersects(Clearway.box_of(b.outline)):
				all.append(b)
	for pr in BuildingOverlap.pairs(all, SHARE, 0.02):
		var i := int(pr.x)
		var j := int(pr.y)
		if i >= own.size():
			continue
		fault("building_building" if j < own.size() else "building_building_edge", name_of(all[i]), name_of(all[j]), Clearway.box_of(all[i].outline).intersection(Clearway.box_of(all[j].outline)).get_center(), pr.z)
	var strips := Clearway.road_strips_for(own, layout, square)
	var mapped := Clearway.mapped_platforms(source.detail_for(cell), reach)
	for b in own:
		if b.outline.size() < 3:
			continue
		var box := Clearway.box_of(b.outline)
		var close: Array[Clearway.Strip] = []
		for s in strips:
			if s.box.intersects(box):
				close.append(s)
		for kind: Array in [[Clearway.ROAD, "building_road"], [Clearway.FOOTWAY, "building_footway"]]:
			var hit := Clearway.worst(b, Clearway.of_kind(close, int(kind[0])))
			if float(hit[0]) > 0.05:
				fault(String(kind[1]), name_of(b), (hit[1] as Clearway.Strip).name, box.get_center(), float(hit[0]))
		var rail := Clearway.worst(b, kit.clearway.rail_in(box))
		if float(rail[0]) > 0.05:
			fault("building_rail", name_of(b), (rail[1] as Clearway.Strip).name, box.get_center(), float(rail[0]))
		for t in things_near(box):
			if not heights_meet(b, t.low, t.high):
				continue
			var s := Clearway.overlap_area(b.outline, t.poly)
			if s > SHARE:
				fault("building_site", name_of(b), "%s %s" % [t.kind, t.id], box.intersection(t.box).get_center(), s)
		if b.fusion_source != &"osm" and kit.clearway.between_tracks(Clearway.centroid(b.outline)):
			fault("building_between_tracks", name_of(b), "running lines", box.get_center(), absf(Clearway.signed_area(b.outline)))
		if b.min_height < Clearway.HEADROOM:
			var on := 0.0
			for pad in mapped:
				if box.intersects(Clearway.box_of(pad)):
					on += Clearway.overlap_area(b.outline, pad)
			if on > SHARE:
				fault("building_mapped_platform", name_of(b), "mapped platform", box.get_center(), on)


## The placed things against one another, the carriageways and the railway.
func check_things(within: Rect2 = Rect2()) -> void:
	for t in things:
		if within.size != Vector2.ZERO and not within.intersects(t.box):
			continue
		for o in things_near(t.box):
			# A bus standing in its own bus stand is meant to be there.
			if (o.kind == "stand" and t.id.begins_with("bus_")) or (t.kind == "stand" and o.id.begins_with("bus_")):
				continue
			if o.group == t.group or t.kind + t.id >= o.kind + o.id:
				continue
			if t.low >= o.high or o.low >= t.high:
				continue
			var s := Clearway.overlap_area(t.poly, o.poly)
			if s > 0.5:
				fault("site_site", "%s %s" % [t.kind, t.id], "%s %s" % [o.kind, o.id], t.box.intersection(o.box).get_center(), s)
		var probe := Building.new()
		probe.outline = t.poly
		probe.min_height = t.low
		probe.height = t.high
		var cell := source.cell_at(t.box.get_center())
		if not source.tiles.has(source.tile_of(cell)):
			continue
		var strips := Clearway.road_strips(kit.layouts.layout_for(cell), t.box.grow(20.0))
		var hit := Clearway.worst(probe, Clearway.of_kind(strips, Clearway.ROAD))
		if float(hit[0]) > 0.05:
			fault("site_road", "%s %s" % [t.kind, t.id], (hit[1] as Clearway.Strip).name, t.box.get_center(), float(hit[0]))
		if not t.kind.begins_with("platform") and t.kind != "stand":
			var rail := Clearway.worst(probe, kit.clearway.rail_in(t.box))
			if float(rail[0]) > 0.05:
				fault("site_rail", "%s %s" % [t.kind, t.id], (rail[1] as Clearway.Strip).name, t.box.get_center(), float(rail[0]))


## Platform decks another line's running track crosses, and decks inside other decks.
func check_platforms() -> void:
	for i in platforms.size():
		var p := platforms[i]
		var half := RailRules.PLATFORM_LENGTH / 2.0
		var lo := minf(p.near, p.far)
		var hi := maxf(p.near, p.far)
		var worst := 0.0
		for k in 23:
			var u := lerpf(-half, half, k / 22.0)
			for w: float in [lo + 0.2, (lo + hi) / 2.0, hi - 0.2]:
				var q := p.world(u, w)
				for s in kit.clearway.rail_in(Rect2(q, Vector2.ZERO).grow(3.0)):
					if absf(s.lift - (p.base() if p.elevated() else 0.0)) > 3.0:
						continue
					var d := Geometry2D.get_closest_point_to_segment(q, s.a, s.b).distance_to(q)
					worst = maxf(worst, 1.6 - d)
		if worst > 0.0:
			fault("platform_on_track", p.key, p.station.name, p.world(0.0, p.middle()), worst)
		for j in range(i + 1, platforms.size()):
			var o := platforms[j]
			if o.world(0, 0).distance_to(p.world(0, 0)) > 200.0 or absf(o.base() - p.base()) > 3.0:
				continue
			var s := Clearway.overlap_area(StationLayout._deck_outline(p, 0.0), StationLayout._deck_outline(o, 0.0))
			if s > 1.0:
				fault("platform_platform", p.key, "%s %s" % [o.key, p.station.name], p.world(0.0, p.middle()), s)


func summary() -> Dictionary:
	faults.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["m"]) > float(b["m"]))
	return {"cells": cells_checked, "buildings": buildings_checked, "counts": counts, "faults": faults}


# --- bridges ------------------------------------------------------------------------------------

## A car or bus under a deck needs this much between the two road surfaces (deck included), metres.
const HEADROOM := 4.6
## Less than this between two surfaces is a join, not a crossing.
const JOIN := 1.2

var _bridge_seen: Dictionary[Vector2i, bool] = {}


## The raised roads of one 10 km tile: `bridge_headroom` (a road runs under a deck too low for a
## bus) and `bridge_step` (a deck's end more than 0.4 m above everything it could lead on to).
func check_bridges(tile: Vector2i) -> void:
	var heights := RoadHeights.create(kit.layouts)
	var seen: Dictionary[int, bool] = {}
	var n := source.tile_chunks
	for cx in range(tile.x * n, (tile.x + 1) * n):
		for cz in range(tile.y * n, (tile.y + 1) * n):
			var cell := Vector2i(cx, cz)
			if not source.cells.has(cell):
				continue
			var layout := kit.layouts.layout_for(cell)
			if seen.has(layout.get_instance_id()):
				continue
			seen[layout.get_instance_id()] = true
			for ri in layout.roads.size():
				_check_bridge(layout, layout.roads[ri], heights, tile)


func _check_bridge(layout: CityLayout, road: Road, heights: RoadHeights, tile: Vector2i) -> void:
	if not road.is_raised() or road.kind == &"footway" or road.tunnel:
		return
	var last := road.points.size() - 1
	for i in last:
		var a := road.points[i]
		var b := road.points[i + 1]
		var steps := maxi(1, ceili(a.distance_to(b) / 10.0))
		for s in steps:
			var p := a.lerp(b, float(s) / steps)
			# One look every 10 m square: the twin carriageways of a flyover say the same.
			if source.tile_at(p) != tile or _bridge_seen.has(Vector2i((p / 10.0).floor())):
				continue
			var mine := road.height_at(i, float(s) / steps)
			var gap := _gap_under(layout, road, p, mine)
			if gap > JOIN and gap < HEADROOM:
				_bridge_seen[Vector2i((p / 10.0).floor())] = true
				fault("bridge_headroom", "%s %d" % [road.name, road.id], "road under at %.1f m" % (mine - gap), p, HEADROOM - gap)
	# A ring (the raised roundabouts of Padi, MIT and Perungalathur) has no ends.
	if road.points[0].distance_to(road.points[last]) < 0.5:
		return
	for e: int in [0, last]:
		var p := road.points[e]
		var h := road.height_at(0, 0.0) if e == 0 else road.height_at(last - 1, 1.0)
		if h < 0.4 or source.tile_at(p) != tile:
			continue
		var best := h
		var go_on := false
		for k in layout.roads.size():
			if go_on:
				break
			var o := layout.roads[k]
			if o == road or not _end_box(o).has_point(p):
				continue
			for i in o.points.size() - 1:
				var q := Geometry2D.get_closest_point_to_segment(p, o.points[i], o.points[i + 1])
				if q.distance_to(p) > 1.0:
					continue
				var run := o.points[i].distance_to(o.points[i + 1])
				best = minf(best, absf(o.height_at(i, o.points[i].distance_to(q) / maxf(run, 0.01)) - h))
				go_on = go_on or best <= 0.4
		if not go_on:
			fault("bridge_step", "%s %d" % [road.name, road.id], "end at %.1f m" % h, p, best)


func _end_box(o: Road) -> Rect2:
	return Clearway.box_of(o.points).grow(2.0)


## How far under `p` (on `road` at `mine`) the next road's middle 3 m is; INF when none is.
func _gap_under(layout: CityLayout, road: Road, p: Vector2, mine: float) -> float:
	var best: Array[float] = [INF]
	layout.segments_near(p, 12.0, func(ri: int, i: int) -> bool:
		var o := layout.roads[ri]
		if o.id == road.id or o.kind == &"footway" or o.tunnel:
			return false
		var q := Geometry2D.get_closest_point_to_segment(p, o.points[i], o.points[i + 1])
		if q.distance_to(p) > 1.5:
			return false
		var run := o.points[i].distance_to(o.points[i + 1])
		var h := o.height_at(i, o.points[i].distance_to(q) / maxf(run, 0.01))
		if mine - h > JOIN:
			best[0] = minf(best[0], mine - h)
		return false)
	return best[0]
