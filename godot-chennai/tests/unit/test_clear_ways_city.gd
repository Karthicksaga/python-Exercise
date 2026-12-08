extends TestCase
## Guards on the real world (G-704): along the whole playable Beach - Tambaram line no building
## stands in the trains' way, along bus route 21G (the bus job's route) none stands in a
## carriageway, and in whole built chunks (stations, junctions, an arterial) no pole, shelter,
## prop, post or plant stands in a carriageway or on the railway. Each guard first shows that the
## world on disk does have the fault without the rule, so it cannot pass by measuring nothing.

## Chunks checked as built, world metres: Egmore, Park and Guindy stations (rail, Metro and
## arterial), the start, Anna Salai, a George Town lane grid, Kathipara, Mambalam station.
const PLACES: Array[Vector2] = [
	Vector2(5540.7, 806.2), Vector2(6822.1, 472.2), Vector2(271.5, 8487.7), Vector2(40, 60),
	Vector2(6673.8, 1833.8), Vector2(8444.9, -2080.4), Vector2(-700, 8620), Vector2(1914.4, 5218.8),
]
## A pole's foot or a kerb stone may reach this far inside the kerb line, metres.
const INSIDE := 0.3

static var _kit: ChunkBuilder.Kit


## The shared test kit with the game's clear-way rule on (the game builds every chunk this way).
static func kit() -> ChunkBuilder.Kit:
	if _kit != null:
		return _kit
	var base := CityTestKit.regional_kit()
	var k := ChunkBuilder.Kit.new()
	k.source = base.source
	k.layouts = base.layouts
	k.models = base.models
	k.materials = base.materials
	k.trees = base.trees
	k.signs = base.signs
	k.palettes = base.palettes
	k.clearway = Clearway.load_default(base.source.get_grid_origin(), base.source.get_chunk_size())
	_kit = k
	return k


## The buildings of a chunk as the game builds them, with the rule or without it.
func _buildings(k: ChunkBuilder.Kit, cell: Vector2i, rule: bool) -> Array[Building]:
	var chunk := k.source.read_chunk(cell)
	if not chunk.ok():
		return []
	k.source.apply_fusion(chunk)
	ChunkBuilder.apply_detail(chunk, cell, k.source.detail_for(cell), k.palettes, k.signs)
	if rule:
		var size := k.source.get_chunk_size()
		return k.clearway.clear_chunk(chunk.buildings, k.layouts.layout_for(cell), Rect2(k.source.get_grid_origin() + Vector2(cell) * size, Vector2(size, size)))
	return chunk.buildings


## The chunk cells a polyline runs through, with the ring round each (a footprint is stored with
## the chunk of its middle and may reach into the next).
func _cells_along(k: ChunkBuilder.Kit, points: PackedVector2Array) -> Array[Vector2i]:
	var seen: Dictionary[Vector2i, bool] = {}
	for i in points.size() - 1:
		var n := maxi(1, ceili(points[i].distance_to(points[i + 1]) / 60.0))
		for j in n + 1:
			var c := (k.source as RegionalWorldSource).cell_at(points[i].lerp(points[i + 1], float(j) / n))
			for dx in range(-1, 2):
				for dz in range(-1, 2):
					seen[c + Vector2i(dx, dz)] = true
	var out: Array[Vector2i] = []
	out.assign(seen.keys())
	return out


func test_no_building_stands_on_the_beach_tambaram_line() -> bool:
	var k := kit()
	var net := RailNetwork.load_file()
	var line := net.line("beach-tambaram")
	assert_true(line != null and line.path.length() > 25000.0, "the line is in the rail file")
	# The line's own path as strips (what the trains follow).
	var path := Clearway.create(null, k.source.get_grid_origin(), k.source.get_chunk_size())
	path._add_line(line.path.points, PackedFloat32Array(), Clearway.RAIL, 0, line.id)
	var before := 0
	var after := 0
	var worst := ""
	var cells := _cells_along(k, line.path.points)
	for cell in cells:
		for rule: bool in [false, true]:
			for b in _buildings(k, cell, rule):
				if b.outline.size() < 3:
					continue
				var hit := Clearway.worst(b, path.rail_in(Clearway.box_of(b.outline)))
				if float(hit[0]) > 0.0:
					if rule:
						after += 1
						worst = "building %d at %s" % [b.id, Clearway.box_of(b.outline).get_center()]
					else:
						before += 1
	print("clear_ways_city: Beach - Tambaram line, %d chunks: footprints within %.1f m of the centre line %d without the rule, %d with it" % [cells.size(), Clearway.RAIL_HARD, before, after])
	assert_true(cells.size() > 300, "the whole line was walked (%d chunks)" % cells.size())
	assert_true(before > 20, "the world's footprints do stand on this line (%d without the rule)" % before)
	assert_eq(after, 0, "no building within %.1f m of the line's centre (%s)" % [Clearway.RAIL_HARD, worst])
	return true


func test_no_building_stands_in_the_carriageways_of_bus_route_21g() -> bool:
	var k := kit()
	var transit := TransitNetwork.load_dir()
	var points := PackedVector2Array()
	for r in transit.routes:
		if r.ref == "21G" and r.path.size() > points.size():
			points = r.path
	assert_true(points.size() > 100, "route 21G is in the transit data (%d points)" % points.size())
	var before := 0
	var after := 0
	var middle_before := 0
	var worst := ""
	var cells := _cells_along(k, points)
	for cell in cells:
		var layout := k.layouts.layout_for(cell)
		for rule: bool in [false, true]:
			for b in _buildings(k, cell, rule):
				if b.outline.size() < 3:
					continue
				var hit := Clearway.worst(b, Clearway.road_strips(layout, Clearway.box_of(b.outline)))
				var d := float(hit[0])
				if d <= 0.0:
					continue
				if rule:
					after += 1
					worst = "building %d at %s, %.1f m into %s" % [b.id, Clearway.box_of(b.outline).get_center(), d, (hit[1] as Clearway.Strip).name]
				else:
					before += 1
					if d >= (hit[1] as Clearway.Strip).hard - 0.01:
						middle_before += 1
	print("clear_ways_city: route 21G, %d chunks: footprints in a carriageway %d (%d on a centre line) without the rule, %d with it" % [cells.size(), before, middle_before, after])
	assert_true(cells.size() > 300, "the whole route was walked (%d chunks)" % cells.size())
	assert_true(before > 500, "footprints do stand in these carriageways without the rule (%d, %d on a centre line)" % [before, middle_before])
	assert_eq(after, 0, "no footprint reaches more than %.1f m into a carriageway (%s)" % [Clearway.ROAD_TOLERANCE, worst])
	return true


## Whether a point is more than INSIDE within a street-level carriageway, a raised median's strip
## (and a deck above the ground) apart.
func _in_carriageway(layout: CityLayout, p: Vector2) -> bool:
	for code in layout.segments_in(Rect2(p, Vector2.ZERO).grow(20.0)):
		var road := layout.roads[code >> 16]
		if road.kind == &"footway" or road.tunnel:
			continue
		var i := code & 0xffff
		var a := road.points[i]
		var ab := road.points[i + 1] - a
		if ab.length_squared() < 1e-9:
			continue
		var u := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		var d := (a + ab * u).distance_to(p)
		if d >= road.width / 2.0 - INSIDE:
			continue
		if road.is_raised() and road.height_at(i, u) >= Clearway.RAISED:
			continue
		if StreetFurniture.has_median(road) and d < StreetFurniture.MEDIAN_HALF + 0.45:
			continue
		return true
	return false


func test_nothing_built_stands_in_a_carriageway_or_on_the_railway() -> bool:
	var k := kit()
	var bad: Array[String] = []
	var counted := 0
	for place in PLACES:
		var cell := (k.source as RegionalWorldSource).cell_at(place)
		var b := ChunkBuilder.build(k, cell)
		assert_eq(b.error, "", "chunk %s builds" % cell)
		if b.error != "":
			continue
		var layout := k.layouts.layout_for(cell)
		var points: Dictionary[String, PackedVector2Array] = {"pole": PackedVector2Array(), "shelter": PackedVector2Array(), "prop": PackedVector2Array(), "post": PackedVector2Array(), "plant": PackedVector2Array()}
		for pole in b.furniture.poles:
			points["pole"].append(pole.position)
		for s in b.furniture.shelters:
			points["shelter"].append_array(StreetFurniture.shelter_corners(s))
		for p in b.props:
			points["prop"].append_array(StreetProps.corners(p))
		if b.roads != null:
			for pole in b.roads.poles:
				points["pole"].append(pole.position)
			for post in b.roads.chevrons:
				points["post"].append(post.position)
			for post in b.roads.stones:
				points["post"].append(post.position)
		if b.tree_batch != null:
			for g in b.tree_batch.groups:
				for i in g.count:
					points["plant"].append(Vector2(g.local[i].x + b.centre.x, g.local[i].z + b.centre.y))
		for kind: String in points:
			for p in points[kind]:
				counted += 1
				if _in_carriageway(layout, p):
					bad.append("%s in a carriageway at %s" % [kind, p])
				elif k.clearway.on_rail(p, Clearway.RAIL_HARD):
					bad.append("%s on the railway at %s" % [kind, p])
				elif k.clearway.on_deck(p):
					bad.append("%s on a platform deck at %s" % [kind, p])
		# A mapped platform is not drawn again where the station view draws its deck (G-703).
		for bld in b.chunk.buildings:
			if bld.outline.size() >= 3 and float(Clearway.worst(bld, k.clearway.rail_in(Clearway.box_of(bld.outline)))[0]) > 0.0:
				bad.append("building %d on the railway" % bld.id)
		CityTestKit.free_build(b)
	assert_true(counted > 500, "poles, props and plants were looked at (%d)" % counted)
	assert_eq(bad.size(), 0, "nothing stands where it must not: %s" % str(bad.slice(0, 8)))
	return true
