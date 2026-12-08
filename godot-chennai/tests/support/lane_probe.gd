class_name LaneProbe
extends RefCounted
## Measures of the road paint and the flat ground layers from the meshes the chunk builder makes
## (`GroundMeshes`), shared by `tests/tools/lane_audit.gd` (numbers across the city) and
## `tests/unit/test_lane_paint.gd` (thresholds). Slow and simple; not for the game.

const PAINTS: Array[int] = [CityAtlas.GROUND_PAINT, CityAtlas.GROUND_PAINT_YELLOW, CityAtlas.GROUND_PAINT_FADED]
## How far paint is drawn over the carriageway it lies on.
const PAINT_LIFT := GroundMeshes.Y_MARKING - GroundMeshes.Y_ROAD
## Gap bins, metres (upper bounds).
const BINS: Array[float] = [0.0005, 0.0015, 0.003, 0.01, 0.02, 0.05]


## Distance (m) beyond which two parallel flat surfaces `gap` apart start to shimmer, seen from
## `eye` metres above them with a fixed-point depth buffer of `bits` and the follow camera's near
## plane (0.35 m): the surfaces are gap * d / eye apart in depth at distance d, one step of the
## buffer is d^2 / (near * 2^bits); shimmer below two steps.
static func zfight_distance(gap: float, eye: float, bits: int, near: float = 0.35) -> float:
	return gap * near * pow(2.0, bits) / (2.0 * eye)


## Every measure of the chunks within `radius` cells of a place.
static func audit_place(kit: ChunkBuilder.Kit, at: Vector2, radius: int, layers: bool = true) -> Dictionary:
	var r := {"chunks": 0, "paint_m": 0.0, "paint_other_main_m": 0.0, "paint_other_road_m": 0.0, "paint_other_road_near_node_m": 0.0, "paint_off_tarmac_m": 0.0, "paint_buried_m": 0.0, "dash_off_line": 0, "stripes": 0}
	for b in BINS.size():
		r["gap_bin_%d" % b] = 0.0
	var pairs := {}
	var centre := kit.source.cell_at(at)
	for dx in range(-radius, radius + 1):
		for dz in range(-radius, radius + 1):
			var cell := centre + Vector2i(dx, dz)
			var mesh := ground_of(kit, cell)
			if mesh == null:
				continue
			r["chunks"] = int(r["chunks"]) + 1
			var origin := ChunkBuilder.centre_of(kit.source, cell)
			var under := _grid_without_paint(mesh, origin)
			paint_of_chunk(kit.layouts.layout_for(cell), cell, origin, under, r)
			if layers:
				separation(mesh, r, pairs)
	var worst := PackedStringArray()
	var keys := pairs.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return float(pairs[a]) > float(pairs[b]))
	for k: String in keys.slice(0, 6):
		worst.append("%s %.1fm2" % [k, float(pairs[k])])
	r["close_pairs"] = ", ".join(worst)
	return r


## One chunk's ground as `ChunkBuilder.build` makes it (layout set, no lamps, no clearway).
static func ground_of(kit: ChunkBuilder.Kit, cell: Vector2i) -> MeshBuilder:
	var chunk := kit.source.read_chunk(cell)
	if not chunk.ok():
		return null
	kit.source.apply_fusion(chunk)
	var layout := kit.layouts.layout_for(cell)
	var size := layout.chunk_size
	var square := Rect2(kit.source.get_grid_origin() + Vector2(cell) * size, Vector2(size, size))
	var furniture := StreetFurniture.for_chunk(layout, chunk, cell)
	var plan := RoadDetail.for_chunk(layout, chunk, cell, square, furniture, 2)
	if plan.rural:
		furniture.kerbs.clear()
	var ground := GroundMeshes.new()
	ground.origin = ChunkBuilder.centre_of(kit.source, cell)
	ground.layout = layout
	ground.build(layout.spans_in(cell), chunk.areas, square, furniture.kerbs, WaterMeshes.gather(chunk.areas, layout.water_in(cell), square), furniture.medians, plan)
	for spot: WorldSpot in layout.spots_in(cell):
		if spot.is_zebra():
			ground.zebra(spot, 0.0)
	return ground.mesh


## Flat triangles of everything but paint, world XZ.
static func _grid_without_paint(mesh: MeshBuilder, origin: Vector2) -> MeshProbe.Grid:
	var keep := PackedVector3Array()
	var off := Vector3(origin.x, 0.0, origin.y)
	for i in range(0, mesh.indices.size(), 3):
		var layer := floori(mesh.uvs[mesh.indices[i]].x / GroundMeshes.LAYER_U)
		if layer in PAINTS:
			continue
		keep.append(mesh.positions[mesh.indices[i]] + off)
		keep.append(mesh.positions[mesh.indices[i + 1]] + off)
		keep.append(mesh.positions[mesh.indices[i + 2]] + off)
	return MeshProbe.Grid.from_triangles(keep)


## The lane paint of every span of a chunk, built span by span, judged against the ground under it
## and against the other roads of the layout.
static func paint_of_chunk(layout: CityLayout, _cell: Vector2i, origin: Vector2, under: MeshProbe.Grid, r: Dictionary) -> void:
	for span: CityLayout.RoadSpan in layout.spans_in(_cell):
		var road := span.road
		if road.kind == &"footway" or road.tunnel:
			continue
		var g := GroundMeshes.new()
		g.origin = origin
		g.layout = layout
		if road.is_raised():
			# The heights across the deck are worked out once for the deck's own surface in a chunk
			# build (and shared with its paint): not part of the paint's cost.
			var prof := DeckMeshes.profile(span)
			DeckMeshes.cross_of(g.deck_cross, layout, span, prof, DeckMeshes.normals(prof.points), road.width / 2.0)
		var t0 := Time.get_ticks_usec()
		g.paint_span(span)
		r["paint_usec"] = int(r.get("paint_usec", 0)) + Time.get_ticks_usec() - t0
		# The same paint without the clearing and deck rules (no layout): the cost they add.
		var plain := GroundMeshes.new()
		plain.origin = origin
		t0 = Time.get_ticks_usec()
		plain.add_stripes(span)
		r["paint_usec_plain"] = int(r.get("paint_usec_plain", 0)) + Time.get_ticks_usec() - t0
		var m := g.mesh
		for q in range(0, m.positions.size(), 4):
			if q + 3 >= m.positions.size():
				break
			var p0 := m.positions[q] + Vector3(origin.x, 0.0, origin.y)
			var p1 := m.positions[q + 1] + Vector3(origin.x, 0.0, origin.y)
			var p2 := m.positions[q + 2] + Vector3(origin.x, 0.0, origin.y)
			var p3 := m.positions[q + 3] + Vector3(origin.x, 0.0, origin.y)
			var e0 := Vector2((p0.x + p3.x) / 2.0, (p0.z + p3.z) / 2.0)
			var e1 := Vector2((p1.x + p2.x) / 2.0, (p1.z + p2.z) / 2.0)
			var c := (e0 + e1) / 2.0
			var length := e0.distance_to(e1)
			var y := (p0.y + p1.y + p2.y + p3.y) / 4.0
			r["stripes"] = int(r["stripes"]) + 1
			r["paint_m"] = float(r["paint_m"]) + length
			if not road.is_raised() and on_other_carriageway(layout, c, road, GroundMeshes.PAINT_CLEAR + 0.2, true):
				r["paint_other_main_m"] = float(r.get("paint_other_main_m", 0.0)) + length
			if not road.is_raised() and on_other_carriageway(layout, c, road, 0.25):
				r["paint_other_road_m"] = float(r["paint_other_road_m"]) + length
				if near_junction_node(layout, road, c):
					r["paint_other_road_near_node_m"] = float(r["paint_other_road_near_node_m"]) + length
				elif verbose and randi() % 40 == 0:
					print("    other_road: %s %s w=%.1f lanes=%d oneway=%s at %s over %s" % [road.kind, road.name, road.width, road.lanes, road.oneway, c, _other_at(layout, c, road)])
			# Paint is meant to lie PAINT_LIFT over its carriageway: buried when under a surface,
			# off its tarmac when more than 2 cm higher than meant (over dust, earth, a footway or
			# nothing, or floating over a deck).
			var top := under.top_at(c, y - 1.5, y + 0.5)
			if top > y + 0.001:
				r["paint_buried_m"] = float(r["paint_buried_m"]) + length
			elif y - top > PAINT_LIFT + 0.02:
				r["paint_off_tarmac_m"] = float(r["paint_off_tarmac_m"]) + length
				if verbose and randi() % 20 == 0:
					print("    off_tarmac: %s %s raised=%s w=%.1f at %s paint_y=%.3f top=%.3f" % [road.kind, road.name, road.is_raised(), road.width, c, y, top])
			# A dash or piece leaving its line on a bend: its ends' distance from the centre line
			# differs from its middle's.
			var dc := _distance_to_road(road, c)
			var dev := maxf(absf(_distance_to_road(road, e0) - dc), absf(_distance_to_road(road, e1) - dc))
			if dev > 0.1:
				r["dash_off_line"] = int(r["dash_off_line"]) + 1


static var verbose := false


static func _other_at(layout: CityLayout, p: Vector2, road: Road) -> String:
	var out := PackedStringArray()
	layout.segments_near(p, 30.0, func(ri: int, i: int) -> bool:
		var other := layout.roads[ri]
		if other.id == road.id or other.kind == &"footway" or other.tunnel or other.is_raised():
			return false
		var d := Geometry2D.get_closest_point_to_segment(p, other.points[i], other.points[i + 1]).distance_to(p)
		if d < other.width / 2.0:
			out.append("%s %s w=%.1f oneway=%s d=%.1f" % [other.kind, other.name, other.width, other.oneway, d])
		return false)
	return "; ".join(out)


static func _distance_to_road(road: Road, p: Vector2) -> float:
	var best := INF
	for i in road.points.size() - 1:
		best = minf(best, Geometry2D.get_closest_point_to_segment(p, road.points[i], road.points[i + 1]).distance_to(p))
	return best


## Whether p lies on the carriageway of a ground-level drivable road other than `road`, at least
## `margin` inside its edge.
## With `wide_only`, only main roads and roads 6 m wide or more count (the roads paint keeps off).
static func on_other_carriageway(layout: CityLayout, p: Vector2, road: Road, margin: float, wide_only: bool = false) -> bool:
	var found := [false]
	layout.segments_near(p, 30.0, func(ri: int, i: int) -> bool:
		var other := layout.roads[ri]
		if other.id == road.id or other.kind == &"footway" or other.tunnel or other.is_raised():
			return false
		if wide_only and not other.is_main() and other.width < 6.0:
			return false
		var reach := other.width / 2.0 - margin
		if reach <= 0.0:
			return false
		if Geometry2D.get_closest_point_to_segment(p, other.points[i], other.points[i + 1]).distance_squared_to(p) < reach * reach:
			found[0] = true
		return found[0])
	return found[0]


## Whether p is within the widest road's half width plus 3 m of a junction (degree 3 or more) on
## `road`.
static func near_junction_node(layout: CityLayout, road: Road, p: Vector2) -> bool:
	for q in road.points:
		var node: CityLayout.RoadNode = layout.nodes.get(CityLayout.node_key(q))
		if node != null and node.degree >= 3 and q.distance_to(p) < node.width / 2.0 + 3.0:
			return true
	return false


## Overlapping flat triangles of different layers, binned by their vertical gap (paint over paint
## is left out, as in `test_ground_layers`).
static func separation(mesh: MeshBuilder, r: Dictionary, pairs: Dictionary) -> void:
	const CELL := 4.0
	var shapes: Array[PackedVector2Array] = []
	var heights := PackedFloat32Array()
	var layers := PackedInt32Array()
	var boxes: Array[Rect2] = []
	var bins: Dictionary[Vector2i, PackedInt32Array] = {}
	for i in range(0, mesh.indices.size(), 3):
		var a := mesh.positions[mesh.indices[i]]
		var b := mesh.positions[mesh.indices[i + 1]]
		var c := mesh.positions[mesh.indices[i + 2]]
		if absf(a.y - b.y) > 0.0005 or absf(a.y - c.y) > 0.0005:
			continue
		var shape := PackedVector2Array([Vector2(a.x, a.z), Vector2(b.x, b.z), Vector2(c.x, c.z)])
		var area := (shape[1] - shape[0]).cross(shape[2] - shape[0]) / 2.0
		if absf(area) < 0.01:
			continue
		if area < 0.0:
			shape.reverse()
		var box := Rect2(shape[0], Vector2.ZERO).expand(shape[1]).expand(shape[2])
		var id := shapes.size()
		shapes.append(shape)
		boxes.append(box)
		heights.append(a.y)
		layers.append(floori(mesh.uvs[mesh.indices[i]].x / GroundMeshes.LAYER_U))
		for bx in range(floori(box.position.x / CELL), floori(box.end.x / CELL) + 1):
			for bz in range(floori(box.position.y / CELL), floori(box.end.y / CELL) + 1):
				var key := Vector2i(bx, bz)
				if not bins.has(key):
					bins[key] = PackedInt32Array()
				bins[key].append(id)
	var seen: Dictionary[int, bool] = {}
	for key in bins:
		var list := bins[key]
		for i in list.size():
			for j in range(i + 1, list.size()):
				var t := list[i]
				var u := list[j]
				if layers[t] == layers[u]:
					continue
				if layers[t] in PAINTS and layers[u] in PAINTS:
					continue
				var gap := absf(heights[t] - heights[u])
				if gap >= BINS[BINS.size() - 1]:
					continue
				var pair := t * 1000003 + u
				if seen.has(pair) or not boxes[t].intersects(boxes[u]):
					continue
				seen[pair] = true
				var over := 0.0
				for piece in Geometry2D.intersect_polygons(shapes[t], shapes[u]):
					var s := 0.0
					for k in piece.size():
						s += piece[k].cross(piece[(k + 1) % piece.size()])
					over += absf(s) / 2.0
				if over < 0.01:
					continue
				for b in BINS.size():
					if gap < BINS[b]:
						r["gap_bin_%d" % b] = float(r["gap_bin_%d" % b]) + over
						break
				if gap < 0.003:
					var name := "%d/%d@%.1fmm" % [mini(layers[t], layers[u]), maxi(layers[t], layers[u]), gap * 1000.0]
					pairs[name] = float(pairs.get(name, 0.0)) + over


static func print_place(place: String, r: Dictionary) -> void:
	print("lane_audit %s on_other_main_road=%.0fm paint_build=%.1fms (without the clearing and deck rules %.1fms)" % [place, float(r.get("paint_other_main_m", 0.0)), float(r.get("paint_usec", 0)) / 1000.0, float(r.get("paint_usec_plain", 0)) / 1000.0])
	print("lane_audit %s chunks=%d stripes=%d paint=%.0fm on_other_road=%.0fm (near_node=%.0fm) off_tarmac=%.0fm buried=%.0fm dash_off_line=%d" % [place, int(r.get("chunks", 0)), int(r.get("stripes", 0)), float(r.get("paint_m", 0.0)), float(r.get("paint_other_road_m", 0.0)), float(r.get("paint_other_road_near_node_m", 0.0)), float(r.get("paint_off_tarmac_m", 0.0)), float(r.get("paint_buried_m", 0.0)), int(r.get("dash_off_line", 0))])
	var line := PackedStringArray()
	var lo := 0.0
	for b in BINS.size():
		line.append("%.1f-%.1fmm=%.0fm2" % [lo * 1000.0, BINS[b] * 1000.0, float(r.get("gap_bin_%d" % b, 0.0))])
		lo = BINS[b]
	print("lane_audit %s layer gaps: %s" % [place, " ".join(line)])
	if r.has("close_pairs"):
		print("lane_audit %s closest layer pairs (<3mm): %s" % [place, r["close_pairs"]])
