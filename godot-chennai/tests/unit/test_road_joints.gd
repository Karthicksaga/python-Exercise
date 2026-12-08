extends TestCase
## Road joints and ends by rule (G-1901 to G-1904), on small hand-made networks: wedge fills close the
## gap where two carriageways meet at an angle, short ends are carried on, dead ends get an apron and a
## barricade, lane lines run across a join, zebras only at junctions of two main roads, roundabouts
## get an island, and trees keep their foliage off the carriageway below 5.5 m.

const BOUNDS := Rect2(-500.0, -500.0, 1000.0, 1000.0)
const CHUNK := 250.0


func _road(id: int, kind: StringName, width: float, pts: Array[Vector2], road_name: String = "") -> Road:
	var r := Road.new()
	r.id = id
	r.kind = kind
	r.width = width
	r.name = road_name
	r.points = PackedVector2Array(pts)
	return r


func _layout(roads: Array[Road]) -> CityLayout:
	var net := RoadNetwork.new()
	net.roads = roads
	return CityLayout.build(net, BOUNDS, CHUNK)


## The carriageway triangles a chunk's ground draws (no road plan: all asphalt).
func _carriage(layout: CityLayout, cell: Vector2i) -> MeshProbe.Grid:
	var g := GroundMeshes.new()
	var square := Rect2(BOUNDS.position + Vector2(cell) * CHUNK, Vector2(CHUNK, CHUNK))
	g.origin = square.get_center()
	g.layout = layout
	g.build(layout.spans_in(cell), [] as Array[WorldArea], square, [] as Array[StreetFurniture.KerbRun])
	var keep := PackedVector3Array()
	var off := Vector3(g.origin.x, 0.0, g.origin.y)
	for t in range(0, g.mesh.indices.size(), 3):
		var layer := floori(g.mesh.uvs[g.mesh.indices[t]].x / GroundMeshes.LAYER_U)
		if layer in RoadAuditProbe.CARRIAGE:
			for k in 3:
				keep.append(g.mesh.positions[g.mesh.indices[t + k]] + off)
	return MeshProbe.Grid.from_triangles(keep)


## Two residential ways joined end to end at a 40 degree bend, inside one chunk.
func _bend() -> CityLayout:
	var a := _road(1, &"residential", 8.0, [Vector2(-80, 10), Vector2(-20, 10)])
	var turn := Vector2.from_angle(deg_to_rad(40.0)) * 60.0
	var b := _road(2, &"residential", 8.0, [Vector2(-20, 10), Vector2(-20, 10) + turn])
	return _layout([a, b])


func test_wedge_at_a_join_is_filled() -> bool:
	var layout := _bend()
	var cell := layout.cell_at(Vector2(-20, 10))
	var square := Rect2(BOUNDS.position + Vector2(cell) * CHUNK, Vector2(CHUNK, CHUNK))
	var j := RoadJoints.for_square(layout, square)
	assert_eq(j.fills.size(), 1, "one wedge at the bend between two ways")
	# The outer side of a left turn (+40 degrees, z down) is towards -z.
	var probe := Vector2(-20, 10) + Vector2(1.0, -3.0).normalized() * 2.5
	GroundMeshes.joint_rules = false
	var before := _carriage(layout, cell).top_at(probe, -1.0, 1.0)
	GroundMeshes.joint_rules = true
	var after := _carriage(layout, cell).top_at(probe, -1.0, 1.0)
	assert_eq(before, -INF, "without the rule the wedge is bare")
	assert_true(after > 0.05, "with the rule the wedge is asphalt (%.3f)" % after)
	return true


func test_wedge_on_a_chunk_edge_is_filled_once() -> bool:
	# One road bending on the line between two chunks (x = 0): no ribbon disc there.
	var r := _road(3, &"secondary", 10.0, [Vector2(-60, 60), Vector2(0.0, 60), Vector2(50, 100)])
	var layout := _layout([r])
	var fills := 0
	for cell: Vector2i in [Vector2i(1, 2), Vector2i(2, 2)]:
		var square := Rect2(BOUNDS.position + Vector2(cell) * CHUNK, Vector2(CHUNK, CHUNK))
		fills += RoadJoints.for_square(layout, square).fills.size()
	assert_eq(fills, 1, "the bend on the chunk edge is filled by exactly one chunk")
	return true


func test_short_and_dead_ends() -> bool:
	var main := _road(10, &"primary", 12.0, [Vector2(-200, 0), Vector2(200, 0)], "Main")
	# A street stopping 2 m short of the main road's edge (6 m from its centre line).
	var short := _road(11, &"residential", 6.0, [Vector2(30, 60), Vector2(30, 8)])
	# A 60 m street ending on nothing.
	var dead := _road(12, &"residential", 6.0, [Vector2(-60, -100), Vector2(-60, -160)])
	var layout := _layout([main, short, dead])
	var square := Rect2(BOUNDS.position + Vector2(2, 1) * CHUNK, Vector2(CHUNK, CHUNK))
	var all: Array[RoadJoints.End] = []
	for cell: Vector2i in [Vector2i(1, 1), Vector2i(2, 1), Vector2i(1, 2), Vector2i(2, 2)]:
		square = Rect2(BOUNDS.position + Vector2(cell) * CHUNK, Vector2(CHUNK, CHUNK))
		all.append_array(RoadJoints.for_square(layout, square).ends)
	var kinds: Dictionary[int, RoadJoints.End] = {}
	for e in all:
		# A street has two ends: keep the short one where there is one.
		if not kinds.has(e.road.id) or e.kind == &"short":
			kinds[e.road.id] = e
	assert_true(kinds.has(11) and kinds[11].kind == &"short", "the street 2 m short is carried on")
	assert_true(kinds.has(11) and absf(kinds[11].reach - 2.6) < 0.4, "to 0.6 m inside the main road (%.2f)" % (kinds[11].reach if kinds.has(11) else -1.0))
	assert_true(kinds.has(12) and kinds[12].kind == &"dead" and kinds[12].barricade, "the street ending on nothing is a dead end with a barricade")
	return true


func test_lane_lines_run_across_a_join() -> bool:
	var a := _road(20, &"primary", 12.0, [Vector2(-200, 30), Vector2(0, 30)], "Long Road")
	var b := _road(21, &"primary", 12.0, [Vector2(0, 30), Vector2(200, 34)], "Long Road")
	var layout := _layout([a, b])
	assert_true(RoadJoints.continuation(layout, a, false) == b, "the next way goes on from the first")
	assert_true(RoadJoints.continuation(layout, b, true) == a, "and the first comes into the next")
	# A second main road at the node makes it a junction: the lines stop there.
	var c := _road(22, &"secondary", 9.0, [Vector2(0, 30), Vector2(0, 200)], "Cross Road")
	var layout2 := _layout([a, b, c])
	assert_true(RoadJoints.continuation(layout2, a, false) == null, "no continuation at a junction of main roads")
	assert_eq(RoadJoints.main_roads_at(layout2, Vector2(0, 30)), 2, "two different main roads meet there")
	assert_eq(RoadJoints.main_roads_at(layout, Vector2(0, 30)), 1, "a join of one road's ways is one main road")
	# The paint of `a` reaches the join now (it stopped 8 m short before).
	var span: CityLayout.RoadSpan = null
	for s: CityLayout.RoadSpan in layout.spans_in(layout.cell_at(Vector2(-2, 30))):
		if s.road == a:
			span = s
	var g := GroundMeshes.new()
	g.origin = Vector2(-125, 125)
	g.layout = layout
	g.add_stripes(span)
	var reach := -INF
	for p in g.mesh.positions:
		reach = maxf(reach, p.x + g.origin.x)
	assert_true(reach > -2.0, "the solid edge lines run to the join (to x = %.1f)" % reach)
	GroundMeshes.paint_rules = false
	var old := GroundMeshes.new()
	old.origin = g.origin
	old.layout = layout
	old.add_stripes(span)
	GroundMeshes.paint_rules = true
	var old_reach := -INF
	for p in old.mesh.positions:
		old_reach = maxf(old_reach, p.x + old.origin.x)
	assert_true(old_reach < -7.0, "without the rule they stopped short (x = %.1f)" % old_reach)
	return true


## The lane paint of the spans of `cell` (only those of `only` when given), as a probe grid; with the
## paint rules on or off.
func _paint(layout: CityLayout, cell: Vector2i, rules: bool, only: Road = null) -> MeshProbe.Grid:
	GroundMeshes.paint_rules = rules
	var g := GroundMeshes.new()
	g.origin = BOUNDS.position + (Vector2(cell) + Vector2(0.5, 0.5)) * CHUNK
	g.layout = layout
	for s: CityLayout.RoadSpan in layout.spans_in(cell):
		if only == null or s.road == only:
			g.add_stripes(s)
	GroundMeshes.paint_rules = true
	var tris := PackedVector3Array()
	var off := Vector3(g.origin.x, 0.0, g.origin.y)
	for t in g.mesh.indices:
		tris.append(g.mesh.positions[t] + off)
	return MeshProbe.Grid.from_triangles(tris)


## Painted sample points along z = z0 between x0 and x1 (every 0.25 m).
func _painted(grid: MeshProbe.Grid, z0: float, x0: float, x1: float) -> int:
	var n := 0
	var x := x0
	while x <= x1:
		if grid.top_at(Vector2(x, z0), -1.0, 10.0) != -INF:
			n += 1
		x += 0.25
	return n


func test_edge_lines_break_at_side_streets() -> bool:
	# G-1906: a main road's solid edge line stops across the mouth of a side street (IRC 35); the
	# other lines and the far side's edge line run on.
	var main := _road(40, &"primary", 12.0, [Vector2(-100, 60), Vector2(60, 60), Vector2(150, 60), Vector2(220, 60)], "Main")
	var lane_a := _road(41, &"residential", 5.0, [Vector2(60, 60), Vector2(60, 200)])
	var lane_b := _road(42, &"residential", 5.0, [Vector2(150, 60), Vector2(150, 200)])
	var layout := _layout([main, lane_a, lane_b])
	var cell := layout.cell_at(Vector2(100, 60))
	var on := _paint(layout, cell, true, main)
	var off := _paint(layout, cell, false, main)
	var near_z := 60.0 + 6.0 - 0.35
	var far_z := 60.0 - 6.0 + 0.35
	var before := 0
	for x: float in [60.0, 150.0]:
		# The mouth: the lane's half width (2.5 m) less a margin for the stripe's ends.
		assert_eq(_painted(on, near_z, x - 2.0, x + 2.0), 0, "no edge line across the side street at x = %.0f" % x)
		before += _painted(off, near_z, x - 2.0, x + 2.0)
		assert_eq(_painted(on, far_z, x - 6.0, x + 6.0), _painted(off, far_z, x - 6.0, x + 6.0), "the far side's edge line is unchanged at x = %.0f" % x)
		assert_eq(_painted(on, 60.0, x - 6.0, x + 6.0), _painted(off, 60.0, x - 6.0, x + 6.0), "the centre line is unchanged at x = %.0f" % x)
	assert_true(before > 0, "without the rule the edge line ran across a mouth (%d samples)" % before)
	# Away from the mouths the edge line is as before.
	assert_eq(_painted(on, near_z, 85.0, 125.0), _painted(off, near_z, 85.0, 125.0), "the edge line between the side streets is unchanged")
	return true


func test_paint_keeps_off_a_ramp_foot_not_a_deck_overhead() -> bool:
	# G-1906: a flyover's ramp that leaves a ground road is a carriageway the ground road's paint keeps
	# off while it is still down near the ground (under RAMP_LOW); a deck 6 m overhead is not.
	var ground := _road(50, &"primary", 12.0, [Vector2(-100, 150), Vector2(60, 150), Vector2(200, 150)], "Ground Road")
	var ramp := _road(51, &"primary", 10.0, [Vector2(60, 150), Vector2(60, 250)], "Ramp Flyover")
	var samples := PackedFloat32Array()
	for k in 21:
		samples.append(0.06 * k * 5.0)
	ramp.set_heights(samples, 5.0)
	var deck := _road(52, &"primary", 10.0, [Vector2(120, 40), Vector2(120, 240)], "High Deck")
	var flat := PackedFloat32Array()
	for k in 41:
		flat.append(6.0)
	deck.set_heights(flat, 5.0)
	var layout := _layout([ground, ramp, deck])
	var span: CityLayout.RoadSpan = null
	for s: CityLayout.RoadSpan in layout.spans_in(layout.cell_at(Vector2(100, 150))):
		if s.road == ground:
			span = s
	var others := GroundMeshes.other_carriageways(layout, span)
	var ramp_in := false
	var deck_in := false
	for k in range(0, others.size(), 3):
		var mid := (Vector2(others[k].x, others[k].y) + Vector2(others[k + 1].x, others[k + 1].y)) / 2.0
		ramp_in = ramp_in or absf(mid.x - 60.0) < 0.1
		deck_in = deck_in or absf(mid.x - 120.0) < 0.1
	assert_true(ramp_in, "the ramp's foot is a carriageway the paint keeps off")
	assert_false(deck_in, "the deck 6 m overhead is not")
	GroundMeshes.paint_rules = false
	var old := GroundMeshes.other_carriageways(layout, span)
	GroundMeshes.paint_rules = true
	assert_eq(old.size(), 0, "with the rules off no raised road counted (as before)")
	var cell := layout.cell_at(Vector2(100, 150))
	var on := _paint(layout, cell, true, ground)
	var off := _paint(layout, cell, false, ground)
	# On the ramp's side, within its first metres (height under 0.5 m): no ground paint.
	assert_eq(_painted(on, 150.0 + 5.65, 57.0, 63.0), 0, "no ground road paint on the ramp's foot")
	# Under the deck the lines run on as before.
	for z: float in [150.0, 150.0 + 5.65, 150.0 - 5.65]:
		assert_eq(_painted(on, z, 112.0, 128.0), _painted(off, z, 112.0, 128.0), "paint under the high deck unchanged (z = %.2f)" % z)
	return true


func test_lines_run_onto_a_ramp_across_a_join() -> bool:
	# G-1906: a road that becomes a flyover keeps its lines across the join, on the ramp's side too
	# (the ramp's lines started 8 m in before).
	var ground := _road(60, &"primary", 12.0, [Vector2(-100, 60), Vector2(60, 60)], "Long Road")
	var ramp := _road(61, &"primary", 12.0, [Vector2(60, 60), Vector2(200, 60)], "Long Road Flyover")
	var samples := PackedFloat32Array()
	for k in 29:
		samples.append(minf(6.0, 0.05 * k * 5.0))
	ramp.set_heights(samples, 5.0)
	var layout := _layout([ground, ramp])
	assert_true(RoadJoints.continuation(layout, ramp, true) == ground, "the ramp goes on from the ground road")
	var cell := layout.cell_at(Vector2(100, 60))
	var lowest := {}
	for rules: bool in [true, false]:
		GroundMeshes.paint_rules = rules
		var g := GroundMeshes.new()
		g.origin = BOUNDS.position + (Vector2(cell) + Vector2(0.5, 0.5)) * CHUNK
		g.layout = layout
		for s: CityLayout.RoadSpan in layout.spans_in(cell):
			if s.road == ramp:
				g.add_stripes(s)
		var lo := INF
		for p in g.mesh.positions:
			lo = minf(lo, p.x + g.origin.x)
		lowest[rules] = lo
	GroundMeshes.paint_rules = true
	assert_true(float(lowest[true]) < 62.0, "the ramp's edge lines start at the join (x = %.1f)" % float(lowest[true]))
	assert_true(float(lowest[false]) > 67.0, "without the rule they started 8 m in (x = %.1f)" % float(lowest[false]))
	return true


func test_zebras_only_at_main_junctions() -> bool:
	var main := _road(30, &"primary", 12.0, [Vector2(-200, 0), Vector2(0, 0), Vector2(200, 0)], "Main")
	var lane := _road(31, &"residential", 5.0, [Vector2(0, 0), Vector2(0, 120)])
	var layout := _layout([main, lane])
	var square := Rect2(BOUNDS.position + Vector2(2, 2) * CHUNK, Vector2(CHUNK, CHUNK))
	var count := 0
	for span: CityLayout.RoadSpan in layout.spans_in(Vector2i(2, 2)):
		if span.road == main:
			count += RoadDetail.crossings_on(layout, span, square, []).size()
	assert_eq(count, 0, "no zebra where a side street meets a main road")
	var cross := _road(32, &"secondary", 10.0, [Vector2(0, 0), Vector2(0, 160)], "Cross")
	var layout2 := _layout([main, cross])
	var z: Array[RoadDetail.Crossing] = []
	for span: CityLayout.RoadSpan in layout2.spans_in(Vector2i(2, 2)):
		z.append_array(RoadDetail.crossings_on(layout2, span, square, []))
	assert_true(z.size() >= 3, "zebras on the arms of a junction of two main roads (%d)" % z.size())
	for c in z:
		var on_other := false
		for s: float in [-1.5, 1.5]:
			on_other = on_other or layout2.on_carriageway(c.position + c.dir * s, -0.3, c.road_id)
		assert_false(on_other, "zebra at %s keeps out of the junction box" % c.position)
	return true


func test_roundabout_gets_an_island() -> bool:
	var ring: Array[Road] = []
	var c := Vector2(60, 60)
	var pts: Array[Vector2] = []
	for k in 25:
		pts.append(c + Vector2.from_angle(TAU * (k % 24) / 24.0) * 20.0)
	var r := _road(40, &"secondary", 8.0, pts, "Circle")
	r.roundabout = true
	r.oneway = true
	ring.append(r)
	var layout := _layout(ring)
	var isl := RoadJoints.islands(layout, Rect2(BOUNDS.position + Vector2(2, 2) * CHUNK, Vector2(CHUNK, CHUNK)))
	assert_eq(isl.size(), 1, "one island in the ring")
	assert_true(isl.size() == 1 and absf(isl[0].radius - 15.7) < 0.5, "clear of the carriageway (r = %.1f)" % (isl[0].radius if isl.size() == 1 else -1.0))
	return true


func test_trees_clear_the_carriageway() -> bool:
	TreeSpecies.measure_reach(TreeKit.build_models())
	# The measured reach grows with height and a rain tree's crown is high.
	assert_true(TreeSpecies.low_reach(TreeSpecies.MANGO, 1.0, 5.5) > 3.0, "a mango spreads low (%.1f m)" % TreeSpecies.low_reach(TreeSpecies.MANGO, 1.0, 5.5))
	assert_true(TreeSpecies.low_reach(TreeSpecies.COCONUT, 1.0, 5.5) < 1.5, "a coconut palm's fronds are high (%.1f m)" % TreeSpecies.low_reach(TreeSpecies.COCONUT, 1.0, 5.5))
	var main := _road(50, &"primary", 12.0, [Vector2(-200, 0), Vector2(200, 0)], "Main")
	var layout := _layout([main])
	var ctx := TreePlan.Context.new()
	ctx.layout = layout
	ctx.square = Rect2(BOUNDS.position + Vector2(2, 2) * CHUNK, Vector2(CHUNK, CHUNK))
	var t := WorldTree.new()
	t.position = Vector2(10, 8.0)
	t.species = TreeSpecies.MANGO
	t.scale = 1.0
	var spots := TreePlan.for_chunk(ctx, [t] as Array[WorldTree])
	var mango: TreeSpot = null
	for s in spots:
		if s.from_data:
			mango = s
	if mango != null:
		var edge := TreePlan.edge_of(layout, mango.position, 20.0).x
		assert_true(TreeSpecies.low_reach(mango.species, mango.scale, TreePlan.CLEAR_HEIGHT) <= edge + 0.01, "the mango was moved back or dropped (reach %.1f, edge %.1f)" % [TreeSpecies.low_reach(mango.species, mango.scale, TreePlan.CLEAR_HEIGHT), edge])
	var t2 := WorldTree.new()
	t2.position = Vector2(-30, 6.5)
	var close := TreePlan.for_chunk(ctx, [t2] as Array[WorldTree])
	for s in close:
		if s.from_data:
			assert_true(TreePlan.edge_of(layout, s.position, 20.0).x >= TreePlan.TRUNK_MARGIN, "no trunk within 0.75 m of the edge")
	return true


func test_direction_and_area_boards() -> bool:
	var a := _road(60, &"primary", 14.0, [Vector2(-300, 60), Vector2(60, 60)], "Long Road")
	var b := _road(61, &"primary", 14.0, [Vector2(60, 60), Vector2(400, 60)], "Long Road")
	var f := _road(62, &"primary", 9.0, [Vector2(60, 60), Vector2(160, 62), Vector2(300, 62)], "Test Flyover")
	var samples := PackedFloat32Array()
	for k in 13:
		samples.append(minf(6.0, k * 1.2))
	f.set_heights(samples, 20.0)
	f.oneway = true
	var layout := _layout([a, b, f])
	var ctx := SignagePlan.Context.new()
	ctx.layout = layout
	ctx.square = Rect2(BOUNDS.position + Vector2(2, 2) * CHUNK, Vector2(CHUNK, CHUNK))
	ctx.spans = layout.spans_in(Vector2i(2, 2))
	ctx.flyover_en = "Flyover"
	ctx.catalog = SignageCatalog.shared()
	var town := Place.new()
	town.name = "Testpet"
	town.position = Vector2(100, 140)
	ctx.districts.append(town)
	var plan := SignagePlan.for_chunk(ctx)
	var direction: SignagePlan.Board = null
	var area: SignagePlan.Board = null
	for board in plan.boards:
		if board.kind == &"direction":
			direction = board
		elif board.kind == &"area":
			area = board
	assert_true(direction != null, "a direction board before the flyover's ramp")
	if direction != null:
		assert_eq(direction.text_en, "Test Flyover", "it names the flyover")
		assert_true(direction.arrows & SignagePlan.ARROW_AHEAD != 0, "the ramp goes ahead")
		assert_true(absf(direction.at.x - 5.0) < 1.0, "55 m before the ramp (x = %.1f)" % direction.at.x)
		assert_true(direction.normal.dot(Vector2(-1, 0)) > 0.99, "facing the oncoming traffic")
	assert_true(area != null and area.text_en == "Testpet", "an area board at the junction nearest the area")
	return true


## The tops (kerb stones, footpath slabs) a chunk draws for kerb and footpath runs, as a grid: every
## triangle lying 0.11 m or more above the ground (carriageways and paint lie under 0.1 m).
func _tops(layout: CityLayout, cell: Vector2i, rules: bool) -> MeshProbe.Grid:
	var square := Rect2(BOUNDS.position + Vector2(cell) * CHUNK, Vector2(CHUNK, CHUNK))
	var runs := RoadAuditProbe.street_runs(layout, cell, square, false)
	var kerbs: Array[StreetFurniture.KerbRun] = []
	kerbs.assign(runs["kerb"])
	var plan := RoadDetail.Plan.new()
	plan.footpaths.assign(runs["footpath"])
	var g := GroundMeshes.new()
	g.origin = square.get_center()
	g.layout = layout
	GroundMeshes.kerb_rules = rules
	g.build(layout.spans_in(cell), [] as Array[WorldArea], square, kerbs, [] as Array[PackedVector2Array], [] as Array[StreetFurniture.KerbRun], plan)
	GroundMeshes.kerb_rules = true
	var keep := PackedVector3Array()
	var off := Vector3(g.origin.x, 0.0, g.origin.y)
	for t in range(0, g.mesh.indices.size(), 3):
		var up := true
		for k in 3:
			up = up and g.mesh.positions[g.mesh.indices[t + k]].y >= 0.11
		if up:
			for k in 3:
				keep.append(g.mesh.positions[g.mesh.indices[t + k]] + off)
	return MeshProbe.Grid.from_triangles(keep)


func test_kerbs_and_footpaths_keep_off_other_carriageways() -> bool:
	# A primary road (12 m: kerbs 6-6.25 m, footpath to 8.65 m from its centre line), a street crossing
	# it with no mapped node (as where OSM ways cross unjoined) and a lane lying beside it, its
	# estimated width over the footpath.
	var main := _road(70, &"primary", 12.0, [Vector2(-200, 60), Vector2(200, 60)], "Main")
	var cross := _road(71, &"residential", 6.0, [Vector2(30, 0), Vector2(30, 120)])
	var beside := _road(72, &"service", 5.0, [Vector2(100, 70), Vector2(180, 70)])
	var layout := _layout([main, cross, beside])
	var cell := layout.cell_at(Vector2(30, 60))
	var before := _tops(layout, cell, false)
	var after := _tops(layout, cell, true)
	# Over the crossing street: kerb (z = 66.1) and footpath (z = 67.5) on both sides of the main road.
	for z: float in [66.1, 67.5, 53.9, 52.5]:
		assert_true(before.top_at(Vector2(30, z), -1.0, 1.0) > 0.1, "without the rule the run crosses the street at z = %.1f" % z)
		assert_eq(after.top_at(Vector2(30, z), -1.0, 1.0), -INF, "with the rule nothing is drawn over the street at z = %.1f" % z)
	# Over the lane beside it (from z = 67.6): the footpath's back half there, both edges of it.
	assert_true(before.top_at(Vector2(140, 68.3), -1.0, 1.0) > 0.1, "without the rule the footpath lies on the lane")
	assert_eq(after.top_at(Vector2(140, 68.3), -1.0, 1.0), -INF, "with the rule the footpath keeps off the lane")
	# The runs go on where nothing crosses them, right up to the street's edge.
	for p: Vector2 in [Vector2(-60, 66.1), Vector2(-60, 67.5), Vector2(60, 67.5), Vector2(60, 52.5), Vector2(26.0, 67.5), Vector2(34.0, 66.1), Vector2(140, 66.1)]:
		assert_true(after.top_at(p, -1.0, 1.0) > 0.1, "the run is still drawn at %s" % p)
	return true


func test_junction_trees_keep_their_crowns_off_the_box() -> bool:
	TreeSpecies.measure_reach(TreeKit.build_models())
	# Two 12 m main roads crossing at a mapped node (60, 60): the box reaches 7 m from it.
	var a := _road(80, &"secondary", 12.0, [Vector2(-200, 60), Vector2(60, 60), Vector2(200, 60)], "East Road")
	var b := _road(81, &"secondary", 12.0, [Vector2(60, -100), Vector2(60, 60), Vector2(60, 200)], "North Road")
	var layout := _layout([a, b])
	var ctx := TreePlan.Context.new()
	ctx.layout = layout
	ctx.square = Rect2(BOUNDS.position + Vector2(2, 2) * CHUNK, Vector2(CHUNK, CHUNK))
	var corner := Vector2(69.5, 69.5)
	var room := corner.distance_to(Vector2(60, 60)) - 7.0
	var planted := WorldTree.new()
	planted.position = corner
	planted.species = TreeSpecies.RAIN
	planted.source = &"road"
	planted.scale = 1.0
	TreePlan.junction_rules = false
	var old := _data_spot(TreePlan.for_chunk(ctx, [planted] as Array[WorldTree]))
	TreePlan.junction_rules = true
	ctx.junctions_ready = false
	var spot := _data_spot(TreePlan.for_chunk(ctx, [planted] as Array[WorldTree]))
	assert_true(old != null and old.species == TreeSpecies.RAIN, "without the rule the avenue's rain tree stands at the corner")
	assert_true(old != null and TreeSpecies.number(old.species, "width") / 2.0 * old.scale > room, "and its crown covers the box (room %.1f m)" % room)
	assert_true(spot != null, "the tree is kept")
	if spot != null:
		var crown := TreeSpecies.number(spot.species, "width") / 2.0 * spot.scale
		assert_true(TreeSpecies.kind_of(spot.species) == TreeSpecies.PALM or crown <= room + 0.01, "a palm or a crown clear of the box (%s, %.1f m, room %.1f m)" % [spot.species, crown, room])
		assert_true(spot.species != TreeSpecies.RAIN or crown <= room + 0.01, "no rain tree over the junction")
		var edge := TreePlan.edge_of(layout, spot.position, 20.0).x
		assert_true(TreeSpecies.low_reach(spot.species, spot.scale, TreePlan.CLEAR_HEIGHT) <= edge + 0.01, "its foliage still clears the carriageway below 5.5 m")
	# A tree OSM maps with its species keeps it.
	var mapped := WorldTree.new()
	mapped.position = corner
	mapped.species = TreeSpecies.RAIN
	mapped.source = &"osm"
	ctx.junctions_ready = false
	var kept := _data_spot(TreePlan.for_chunk(ctx, [mapped] as Array[WorldTree]))
	assert_true(kept != null and kept.species == TreeSpecies.RAIN, "a mapped rain tree stays a rain tree")
	# Far from any junction the rule changes nothing.
	var far := WorldTree.new()
	far.position = Vector2(-120, 72)
	far.species = TreeSpecies.RAIN
	far.source = &"road"
	far.scale = 1.0
	TreePlan.junction_rules = false
	var far_old := _data_spot(TreePlan.for_chunk(ctx, [far] as Array[WorldTree]))
	TreePlan.junction_rules = true
	var far_spot := _data_spot(TreePlan.for_chunk(ctx, [far] as Array[WorldTree]))
	assert_true(far_spot != null and far_old != null and far_spot.species == far_old.species and is_equal_approx(far_spot.scale, far_old.scale) and far_spot.position == far_old.position, "a tree away from junctions is unchanged")
	return true


func _data_spot(spots: Array[TreeSpot]) -> TreeSpot:
	for s in spots:
		if s.from_data:
			return s
	return null


func test_kerbs_keep_off_a_ramp_only_at_its_foot() -> bool:
	# One long segment of a ramp coming down 0.25 m every 10 m from 1.2 m: under 0.5 m from 28 m on.
	var ramp := _road(90, &"primary", 15.0, [Vector2(0, 0), Vector2(100, 0)], "Ramp")
	var samples := PackedFloat32Array([1.2, 0.95, 0.7, 0.45, 0.2, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0])
	ramp.set_heights(samples, 10.0)
	var parts := GroundMeshes.low_parts(ramp, 0)
	assert_eq(parts.size(), 1, "one low part")
	if parts.size() == 1:
		assert_true(absf(parts[0].x - 0.28) < 0.02 and is_equal_approx(parts[0].y, 1.0), "from 28 m to the end (%s)" % parts[0])
	return true


func test_kerb_runs_cut_round_a_wedge_fill_and_a_bend() -> bool:
	# A quarter fan of radius 6 round (0, 0) (a wedge fill of road 1) and a bend disc of road 3; a straight
	# kerb run of road 2 along z = 2 crosses the fan from x = 0 to about 5.6 m and the disc round (40, 2).
	var keep := GroundMeshes.Carriage.new()
	var fan := PackedVector2Array([Vector2.ZERO])
	for s in 9:
		fan.append(Vector2.from_angle(PI / 2.0 * s / 8.0) * 6.0)
	keep.add_fill(fan, 1)
	keep.add(Vector2(40, 2), Vector2(40, 2), 3.0, 3, true)
	var run := StreetFurniture.KerbRun.new()
	run.road_id = 2
	for x: float in [-20.0, 60.0]:
		run.inner.append(Vector2(x, 2.0))
		run.outer.append(Vector2(x, 2.25))
		run.along.append(x + 20.0)
	var out := GroundMeshes.clear_runs([run] as Array[StreetFurniture.KerbRun], keep)
	assert_eq(out.size(), 3, "the run is cut in three pieces")
	if out.size() == 3:
		assert_true(absf(out[0].inner[1].x - 0.0) < 0.05, "the first stops at the fan's edge (x = %.2f)" % out[0].inner[1].x)
		var fan_end := sqrt(5.9 * 5.9 - 2.0 * 2.0)
		assert_true(absf(out[1].inner[0].x - fan_end) < 0.05, "the second starts beyond the fan (x = %.2f, %.2f)" % [out[1].inner[0].x, fan_end])
		assert_true(absf(out[1].inner[1].x - 37.0) < 0.1 and absf(out[2].inner[0].x - 43.0) < 0.1, "and the disc is cut out (%.2f to %.2f)" % [out[1].inner[1].x, out[2].inner[0].x])
	# Its own road's pieces never cut it.
	run.road_id = 1
	var own := GroundMeshes.clear_runs([run] as Array[StreetFurniture.KerbRun], keep)
	assert_eq(own.size(), 2, "a run is not cut by its own road's fill (only by the disc)")
	return true
