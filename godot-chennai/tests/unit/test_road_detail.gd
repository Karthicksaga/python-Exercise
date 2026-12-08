extends TestCase
## Road detail by class (G-310 to G-313): paint on arterials, crossings on junction nodes, trees
## clear of the carriageway, deterministic plans, and the chunk cost (draw calls, triangles).

const SPAWN := Vector2i(6, 4)
const DENSE := Vector2i(35, 33)


func _road(kind: StringName, width: float, lanes: int, oneway: bool) -> Road:
	var r := Road.new()
	r.kind = kind
	r.width = width
	r.lanes = lanes
	r.oneway = oneway
	r.id = 4410
	r.points = PackedVector2Array([Vector2.ZERO, Vector2(100, 0)])
	return r


## Cells around the spawn that hold roads.
func _cells() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for dx in range(-2, 3):
		for dz in range(-2, 3):
			out.append(SPAWN + Vector2i(dx, dz))
	return out


func _plan(kit: ChunkBuilder.Kit, cell: Vector2i, extras: int = 2) -> RoadDetail.Plan:
	var layout := kit.layouts.layout_for(cell)
	var chunk := kit.source.read_chunk(cell)
	var size := layout.chunk_size
	var square := Rect2(kit.source.get_grid_origin() + Vector2(cell) * size, Vector2(size, size))
	var furniture := StreetFurniture.for_chunk(layout, chunk, cell)
	return RoadDetail.for_chunk(layout, chunk, cell, square, furniture, extras)


func test_road_classes() -> bool:
	assert_eq(RoadStyle.klass_of(_road(&"primary", 14.0, -1, false)), RoadStyle.ARTERIAL, "primary is an arterial")
	assert_eq(RoadStyle.klass_of(_road(&"tertiary", 7.0, -1, false)), RoadStyle.ARTERIAL, "tertiary is an arterial")
	assert_eq(RoadStyle.klass_of(_road(&"residential", 6.0, -1, false)), RoadStyle.RESIDENTIAL, "a 6 m residential street")
	assert_eq(RoadStyle.klass_of(_road(&"residential", 3.5, -1, false)), RoadStyle.LANE, "a 3.5 m street is a lane")
	assert_eq(RoadStyle.klass_of(_road(&"service", 6.0, -1, false)), RoadStyle.LANE, "service roads are lanes")
	assert_eq(RoadStyle.klass_of(_road(&"footway", 2.0, -1, false)), RoadStyle.PATH, "footways are paths")
	var flyover := _road(&"primary", 14.0, -1, false)
	flyover.heights = PackedFloat32Array([0.0, 6.0, 6.0])
	assert_eq(RoadStyle.klass_of(flyover), RoadStyle.FLYOVER, "a raised road is a flyover")
	var arterial := RoadStyle.of(_road(&"primary", 14.0, -1, false))
	assert_true(arterial.footpath > 2.0 and arterial.pole_pitch == 0.0, "arterials get footpaths and keep their own poles")
	var street := RoadStyle.of(_road(&"residential", 6.0, -1, false))
	assert_true(street.tree_pitch > 0.0 and street.pole_pitch > 0.0 and street.footpath == 0.0, "streets get trees and poles, no footpath")
	var weights := street.species
	assert_eq(RoadStyle.pick_species(weights, 0.0), &"neem", "first species at 0")
	assert_true(RoadStyle.pick_species(weights, 0.999) != &"", "last species at 1")
	return true


func test_markings_on_arterials() -> bool:
	# Edge lines on every two-way arterial of 6.5 m or more; primary keeps its five lines.
	assert_eq(GroundMeshes.lane_lines(_road(&"primary", 14.0, -1, false)).size(), 5, "primary: centre, lanes, edges")
	var sec := GroundMeshes.lane_lines(_road(&"secondary", 7.5, 2, false))
	var edges := 0
	for l in sec:
		if l.y == 0.0 and absf(l.x) > 3.0:
			edges += 1
	assert_eq(edges, 2, "a 7.5 m secondary road has two edge lines")
	assert_eq(GroundMeshes.lane_lines(_road(&"tertiary", 5.0, 2, false)).size(), 1, "a narrow tertiary road has a centre line only")
	assert_eq(GroundMeshes.lane_lines(_road(&"residential", 7.0, -1, false)).size(), 0, "no paint on residential streets")
	# A built chunk uses both fresh and faded paint, and carries stripes.
	var kit := CityTestKit.kit()
	var layout := kit.layouts.layout_for(SPAWN)
	var chunk := kit.source.read_chunk(SPAWN)
	var square := Rect2(kit.source.get_grid_origin() + Vector2(SPAWN) * 250.0, Vector2(250, 250))
	var f := StreetFurniture.for_chunk(layout, chunk, SPAWN)
	var plan := RoadDetail.for_chunk(layout, chunk, SPAWN, square, f)
	var g := GroundMeshes.new()
	g.origin = ChunkBuilder.centre_of(kit.source, SPAWN)
	g.build(layout.spans_in(SPAWN), chunk.areas, square, f.kerbs, [], f.medians, plan)
	assert_true(g.stripes > 10, "stripes painted on the arterials (%d)" % g.stripes)
	var layers := {}
	for i in range(0, g.mesh.indices.size(), 3):
		layers[floori(g.mesh.uvs[g.mesh.indices[i]].x / GroundMeshes.LAYER_U)] = true
	for l: int in [CityAtlas.GROUND_PAINT, CityAtlas.GROUND_PAINT_FADED, CityAtlas.GROUND_LATERITE, CityAtlas.GROUND_SLAB, CityAtlas.GROUND_KERB_BW]:
		assert_true(layers.has(l), "ground has road layer %d" % l)
	return true


func test_crossings_stand_on_junction_arms() -> bool:
	var kit := CityTestKit.kit()
	var found := 0
	for cell in _cells():
		var layout := kit.layouts.layout_for(cell)
		var plan := _plan(kit, cell)
		for c in plan.crossings:
			found += 1
			var node: CityLayout.RoadNode = layout.nodes.get(CityLayout.node_key(c.node))
			assert_true(node != null and node.degree >= 3, "crossing at a junction node")
			if node == null:
				continue
			# G-1903: a crossing may be stepped up to BOX_STEPS metres further out of the junction box.
			var reach := node.width / 2.0 + RoadDetail.CROSSING_GAP + float(RoadDetail.BOX_STEPS)
			var d := c.position.distance_to(c.node)
			assert_true(d <= reach + 0.01 and d >= node.width / 2.0, "crossing %.1f m from its node (arm %.1f)" % [d, reach])
			assert_near(absf(c.dir.length() - 1.0), 0.0, 0.001, "unit direction")
			assert_near(absf(c.travel.dot(c.dir)), 1.0, 0.001, "traffic runs along the road")
			assert_true(c.width >= RoadDetail.MIN_ARTERIAL_WIDTH, "only on roads of %.0f m or more" % RoadDetail.MIN_ARTERIAL_WIDTH)
	assert_true(found >= 3, "crossings found around the spawn (%d)" % found)
	return true


func test_planted_trees_stay_off_the_carriageway() -> bool:
	var kit := CityTestKit.kit()
	var planted := 0
	var poles := 0
	for cell in _cells():
		var layout := kit.layouts.layout_for(cell)
		var chunk := kit.source.read_chunk(cell)
		var plan := _plan(kit, cell)
		var boxes := StreetFurniture.building_boxes(chunk.buildings)
		for t in plan.trees:
			planted += 1
			assert_true(t.species != &"", "planted trees have a species")
			assert_false(StreetFurniture.in_building(chunk.buildings, boxes, t.position, 0.5), "tree not in a building")
			layout.segments_near(t.position, 12.0, func(ri: int, i: int) -> bool:
				var r := layout.roads[ri]
				if r.kind == &"footway":
					return false
				var q := Geometry2D.get_closest_point_to_segment(t.position, r.points[i], r.points[i + 1])
				assert_true(q.distance_to(t.position) > r.width / 2.0 + 1.2, "tree %.1f m from a road's centre (half width %.1f)" % [q.distance_to(t.position), r.width / 2.0])
				return false)
		for p in plan.poles:
			poles += 1
		for f in plan.footpaths:
			assert_true(f.inner.size() >= 2, "footpath runs have points")
	assert_true(planted > 0, "trees are planted along streets that had none (%d)" % planted)
	assert_true(poles > 0, "poles are planted along streets that had none (%d)" % poles)
	return true


func test_plans_are_deterministic() -> bool:
	var kit := CityTestKit.kit()
	var a := _plan(kit, SPAWN)
	var b := _plan(kit, SPAWN)
	assert_eq(a.crossings.size(), b.crossings.size(), "same crossings")
	assert_eq(a.decals.size(), b.decals.size(), "same marks")
	assert_eq(a.trees.size(), b.trees.size(), "same trees")
	for i in a.trees.size():
		assert_eq(a.trees[i].position, b.trees[i].position, "same tree %d" % i)
	return true


func test_chunk_cost_budget() -> bool:
	var kit := CityTestKit.kit()
	for cell: Vector2i in [SPAWN, DENSE]:
		kit.road_detail = false
		var before := ChunkBuilder.build(kit, cell)
		kit.road_detail = true
		var t0 := Time.get_ticks_usec()
		var after := ChunkBuilder.build(kit, cell)
		var ms := float(Time.get_ticks_usec() - t0) / 1000.0
		assert_true(after.surfaces <= 8, "%s: at most 8 draw calls (%d)" % [cell, after.surfaces])
		assert_true(after.surfaces <= before.surfaces + 2, "%s: road detail adds at most the two tree draws (%d to %d)" % [cell, before.surfaces, after.surfaces])
		var tb := before.total_triangles(true)
		var ta := after.total_triangles(true)
		assert_true(float(ta) <= float(tb) * 1.3 + 3000.0, "%s: triangles %d to %d" % [cell, tb, ta])
		assert_true(ms < 4000.0, "%s: builds on the worker in %.0f ms" % [cell, ms])
		assert_true(after.detail.get("crossings", 0) >= 0 and after.roads != null, "%s: road detail counted" % cell)
		CityTestKit.free_build(before)
		CityTestKit.free_build(after)
	kit.road_detail = true
	return true


func test_road_conditions_by_class() -> bool:
	var counts := {}
	var lane_counts := {}
	for id in range(1, 400):
		var arterial := _road(&"primary", 14.0, -1, false)
		arterial.id = id * 10
		var lane := _road(&"service", 4.0, -1, false)
		lane.id = id * 10
		var c := RoadStyle.condition(arterial)
		counts[c] = counts.get(c, 0) + 1
		var l := RoadStyle.condition(lane)
		lane_counts[l] = lane_counts.get(l, 0) + 1
		assert_eq(RoadStyle.condition(arterial), c, "a way keeps its condition")
	assert_false(counts.has(RoadStyle.UNPAVED), "arterials are never unpaved")
	assert_true(counts.get(RoadStyle.GOOD, 0) > counts.get(RoadStyle.DAMAGED, 0), "most arterials are good: %s" % counts)
	assert_true(lane_counts.get(RoadStyle.UNPAVED, 0) > 40, "a fifth or more of the lanes are unpaved: %s" % lane_counts)
	assert_true(lane_counts.get(RoadStyle.DAMAGED, 0) > 40, "many lanes are damaged: %s" % lane_counts)
	var mud := _road(&"service", 4.0, -1, false)
	for id in range(1, 400):
		mud.id = id * 10
		if RoadStyle.condition(mud) == RoadStyle.UNPAVED:
			assert_eq(RoadStyle.surface(mud), CityAtlas.GROUND_MUD, "unpaved roads are mud")
			break
	var flyover := _road(&"primary", 14.0, -1, false)
	flyover.heights = PackedFloat32Array([0.0, 6.0, 6.0])
	assert_eq(RoadStyle.condition(flyover), RoadStyle.GOOD, "flyovers are kept")
	# What the vehicles may read: worse surfaces are slower, bumpier and slipperier.
	var prev := 1.0
	for c: StringName in [RoadStyle.WORN, RoadStyle.DAMAGED, RoadStyle.UNPAVED]:
		var f := RoadStyle.feel(c)
		assert_true(float(f["top_speed"]) < prev and float(f["bump"]) > 0.0 and float(f["grip"]) < 1.0, "%s costs speed, bumps and grip" % c)
		prev = float(f["top_speed"])
	assert_eq(float(RoadStyle.feel(RoadStyle.GOOD)["top_speed"]), 1.0, "good roads cost nothing")
	return true


func test_damaged_and_unpaved_roads_get_their_marks() -> bool:
	var kit := CityTestKit.kit()
	var kinds := {}
	var ruts := 0
	var lips := 0
	for dx in range(-8, 9):
		for dz in range(-8, 9):
			var cell := SPAWN + Vector2i(dx, dz)
			if not kit.source.read_chunk(cell).ok():
				continue
			var plan := _plan(kit, cell)
			for m in plan.decals:
				kinds[m.kind] = true
				assert_true(m.length > 0.0 and m.width > 0.0, "marks have a size")
			ruts += plan.ruts.size()
			lips += plan.lips.size()
	for k: StringName in [&"manhole", &"pothole", &"stripped", &"rubble", &"puddle"]:
		assert_true(kinds.has(k), "marks include %s (%s)" % [k, kinds.keys()])
	assert_true(ruts > 0 and lips > 0, "ruts and soil lips on damaged roads (%d, %d)" % [ruts, lips])
	return true


func test_bends_get_the_outer_side() -> bool:
	var road := _road(&"primary", 7.0, -1, false)
	var pts := PackedVector2Array()
	for i in 13:
		var a := float(i) / 12.0 * PI / 2.0
		pts.append(Vector2(sin(a), 1.0 - cos(a)) * 60.0)
	road.points = pts
	var span := CityLayout.RoadSpan.new()
	span.road = road
	span.start = 0
	span.end = pts.size() - 1
	var bends := RoadDetail.bends_on(road, span)
	assert_eq(bends.size(), 1, "one bend")
	assert_true(float(bends[0]["angle"]) > RoadDetail.BEND_SHARP and float(bends[0]["angle"]) < 1.7, "a quarter turn: %.2f rad" % float(bends[0]["angle"]))
	# The road heads east then curves towards +Z (right-hand side when facing east is +Z), so the
	# outer side is the left one (-Z), i.e. +1 in the left-normal sense used by offset_runs.
	var d := pts[1] - pts[0]
	var left := Vector2(d.y, -d.x)
	assert_true(left.y < 0.0, "left normal of an eastward road points to -Z")
	assert_eq(float(bends[0]["side"]), 1.0, "outer side of a right-hand bend")
	var straight := _road(&"primary", 7.0, -1, false)
	straight.points = PackedVector2Array([Vector2.ZERO, Vector2(50, 0), Vector2(100, 0)])
	var s2 := CityLayout.RoadSpan.new()
	s2.road = straight
	s2.start = 0
	s2.end = 2
	assert_eq(RoadDetail.bends_on(straight, s2).size(), 0, "no bend on a straight road")
	return true


func test_lamp_kinds_by_road() -> bool:
	var kinds := {}
	var warm := 0
	# The v1 world around the spawn, and the regional world's divided road (cell 124, 251) for medians.
	var runs: Array = [[CityTestKit.kit(), SPAWN, 6], [CityTestKit.regional_kit(), Vector2i(124, 251), 3]]
	for run: Array in runs:
		var kit: ChunkBuilder.Kit = run[0]
		var centre: Vector2i = run[1]
		var reach: int = run[2]
		for dx in range(-reach, reach + 1):
			for dz in range(-reach, reach + 1):
				var cell := centre + Vector2i(dx, dz)
				if not kit.source.read_chunk(cell).ok():
					continue
				var built := ChunkBuilder.build(kit, cell)
				if built.roads == null:
					CityTestKit.free_build(built)
					continue
				var poles: Array[StreetFurniture.Pole] = []
				poles.append_array(built.furniture.poles)
				poles.append_array(built.roads.poles)
				for p in poles:
					kinds[p.kind] = true
					warm += 1 if p.warm else 0
					var heads := RoadLamps.heads(p)
					assert_eq(heads.size(), 2 if p.kind == &"twin" else 1, "%s carries %d lamp heads" % [p.kind, heads.size()])
					for h in heads:
						assert_true(h.y > 5.0 and h.y < 26.0, "head height %.1f" % h.y)
					if p.kind == &"mast":
						assert_near(heads[0].y, RoadLamps.MAST, 0.01, "a high mast carries its head 24.6 m up")
				assert_eq(built.lamp_points.size(), built.lamp_tints.size(), "a tint per lamp point")
				var expected := 0
				for p in poles:
					expected += RoadLamps.heads(p).size()
				assert_eq(built.lamp_points.size(), expected, "every pole's heads are lamp points")
				CityTestKit.free_build(built)
	for k: StringName in [&"arm", &"twin", &"mast", &"rural"]:
		assert_true(kinds.has(k), "lamp kind %s is placed (%s)" % [k, kinds.keys()])
	assert_true(warm > 0, "residential poles are warmer (%d)" % warm)
	# Main roads are sodium orange since 28 Nov 2026 (the art direction's Chennai night), so they are
	# the more orange of the two; residential lamps stay a warm white.
	assert_true(RoadLamps.COOL.b < RoadLamps.WARM.b and RoadLamps.COOL.g < RoadLamps.WARM.g, "main-road sodium is more orange than residential warm white")
	return true


func test_optional_detail_follows_the_quality_preset() -> bool:
	var kit := CityTestKit.regional_kit()
	var cell := Vector2i(124, 251)
	var counts := {}
	for level: int in [0, 1, 2]:
		kit.road_extras = level
		var b := ChunkBuilder.build(kit, cell)
		counts[level] = {"wires": b.detail.get("wires", 0), "shrubs": b.detail.get("median_shrubs", 0), "guards": b.detail.get("tree_guards", 0), "surfaces": b.surfaces, "tris": b.total_triangles(true), "lamps": b.lamp_points.size(), "crossings": b.detail.get("crossings", 0)}
		CityTestKit.free_build(b)
	kit.road_extras = 2
	assert_eq(counts[0]["wires"], 0, "Low draws no wires")
	assert_eq(counts[0]["shrubs"], 0, "Low draws no median shrubs")
	assert_eq(counts[0]["guards"], 0, "Low draws no tree guards")
	assert_true(counts[1]["wires"] > 0 and counts[1]["shrubs"] == 0 and counts[1]["guards"] == 0, "Medium keeps wires only: %s" % counts[1])
	assert_true(counts[2]["wires"] > 0 and counts[2]["shrubs"] > 0, "High keeps everything: %s" % counts[2])
	assert_true(int(counts[0]["tris"]) < int(counts[1]["tris"]) and int(counts[1]["tris"]) < int(counts[2]["tris"]), "each level is cheaper: %s" % counts)
	assert_eq(counts[0]["surfaces"], counts[2]["surfaces"], "the draw calls do not change")
	assert_true(int(counts[2]["lamps"]) > 0, "the chunk has lamps: %s" % counts[2])
	assert_eq(counts[0]["lamps"], counts[2]["lamps"], "Low keeps every lamp")
	assert_eq(counts[0]["crossings"], counts[2]["crossings"], "Low keeps every crossing")
	return true


## Low (G-317) drops rubble but keeps the crossings and stop lines, the other road marks, the
## footpaths and the lamp poles.
func test_low_drops_rubble_and_keeps_markings_and_lamps() -> bool:
	var kit := CityTestKit.kit()
	var rubble := {0: 0, 2: 0}
	var other := {0: 0, 2: 0}
	var crossings := {0: 0, 2: 0}
	var poles := {0: 0, 2: 0}
	var paths := {0: 0, 2: 0}
	for dx in range(-8, 9):
		for dz in range(-8, 9):
			var cell := SPAWN + Vector2i(dx, dz)
			if not kit.source.read_chunk(cell).ok():
				continue
			for level: int in [0, 2]:
				var plan := _plan(kit, cell, level)
				for m in plan.decals:
					if m.kind == &"rubble":
						rubble[level] += 1
					else:
						other[level] += 1
				crossings[level] += plan.crossings.size()
				poles[level] += plan.poles.size()
				paths[level] += plan.footpaths.size()
	assert_true(int(rubble[2]) > 0, "High has rubble (%d)" % rubble[2])
	assert_eq(rubble[0], 0, "Low has no rubble")
	assert_true(int(crossings[0]) > 0 and crossings[0] == crossings[2], "Low keeps the crossings (%s)" % crossings)
	assert_true(int(poles[0]) > 0 and poles[0] == poles[2], "Low keeps the lamp poles (%s)" % poles)
	assert_eq(paths[0], paths[2], "Low keeps the footpaths (%s)" % paths)
	assert_true(int(other[0]) > 0, "Low keeps the other road marks (%s)" % other)
	return true


## Median railings (G-641): a straight 30 m median of a railed road gets a post every 2.5 m and two
## rails, all of it between the median's top and 1.1 m; a road without one gets nothing; the choice
## is the road's (every chunk of it agrees); only High draws them, in the objects surface.
func test_median_railings() -> bool:
	var railed_id := -1
	var bare_id := -1
	for id in range(1, 400):
		var probe := StreetFurniture.KerbRun.new()
		probe.road_id = id
		if RoadObjects.railed(probe) and railed_id < 0:
			railed_id = id
		elif not RoadObjects.railed(probe) and bare_id < 0:
			bare_id = id
	assert_true(railed_id > 0 and bare_id > 0, "some roads are railed and some are not")
	var counts: Array[int] = []
	for id: int in [railed_id, bare_id]:
		var run := StreetFurniture.KerbRun.new()
		run.road_id = id
		for k in 7:
			run.inner.append(Vector2(-StreetFurniture.MEDIAN_HALF, -5.0 * k))
			run.outer.append(Vector2(StreetFurniture.MEDIAN_HALF, -5.0 * k))
			run.along.append(5.0 * k)
		var mb := MeshBuilder.new()
		var runs: Array[StreetFurniture.KerbRun] = [run]
		var posts := RoadObjects.railings(mb, runs, Vector2.ZERO)
		counts.append(posts)
		if id == bare_id:
			assert_eq(mb.triangle_count(), 0, "a road without a railing draws nothing")
			continue
		assert_eq(posts, 12, "a post every 2.5 m along 30 m")
		assert_true(mb.triangle_count() <= posts * 12 + 6 * 2 * 4, "posts and two-sided rails only (%d triangles)" % mb.triangle_count())
		var lo := INF
		var hi := -INF
		for p in mb.positions:
			lo = minf(lo, p.y)
			hi = maxf(hi, p.y)
			check(absf(p.x) <= 0.05, "the railing runs down the median's middle (x %.2f)" % p.x)
		assert_true(lo >= StreetFurniture.KERB_HEIGHT and hi <= RoadObjects.RAIL_POST_TOP + 0.001, "from the median's top to 1.1 m (%.2f to %.2f)" % [lo, hi])
	# In a chunk with a divided road: none on Low or Medium, and on High exactly the railed medians.
	var kit := CityTestKit.regional_kit()
	var cell := Vector2i(124, 251)
	var per_level: Array[int] = []
	var railed_runs := 0
	for level: int in [0, 1, 2]:
		kit.road_extras = level
		var b := ChunkBuilder.build(kit, cell)
		per_level.append(int(b.detail.get("median_railings", 0)))
		if level == 2:
			for run in b.furniture.medians:
				railed_runs += 1 if RoadObjects.railed(run) and run.road_id != 0 else 0
		CityTestKit.free_build(b)
	kit.road_extras = 2
	assert_eq(per_level[0], 0, "Low draws no railings")
	assert_eq(per_level[1], 0, "Medium draws no railings")
	assert_true((per_level[2] > 0) == (railed_runs > 0), "High draws the railed medians (%d posts, %d railed runs)" % [per_level[2], railed_runs])
	return true


## Rural crash barriers and chevron posts are solid (G-643): a wall along the barrier's line up to
## the beam's top and a box round each chevron post, in the chunk's Solids body.
func test_barriers_and_chevrons_are_solid() -> bool:
	var run := StreetFurniture.KerbRun.new()
	for k in 5:
		run.inner.append(Vector2(100.0 + 4.0 * k, 50.0))
		run.outer.append(Vector2(100.0 + 4.0 * k, 50.0))
	var post := RoadDetail.Post.new()
	post.position = Vector2(120.0, 52.0)
	post.yaw = 0.3
	var faces := PackedVector3Array()
	var runs: Array[StreetFurniture.KerbRun] = [run]
	var posts: Array[RoadDetail.Post] = [post]
	ChunkBuilder.barrier_solids(faces, runs, posts, Vector2(100, 50))
	assert_eq(faces.size(), 4 * 6 + 36, "four wall quads and one box")
	var top := -INF
	for k in 24:
		top = maxf(top, faces[k].y)
		check(absf(faces[k].z) < 0.001 and faces[k].x >= -0.001 and faces[k].x <= 16.001, "the wall stands on the barrier's line (%s)" % faces[k])
	assert_near(top, ChunkBuilder.BARRIER_TOP, 0.001, "up to the beam's top")
	var post_c := Vector3.ZERO
	for k in range(24, 60):
		post_c += faces[k] / 36.0
	assert_true(Vector2(post_c.x, post_c.z).distance_to(Vector2(20.0, 2.0)) < 0.05, "the post's box stands at the post (%s)" % post_c)
	# In the physics world a body there stops a ray across the barrier.
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	root.add_child(body)
	await wait_physics_frames(2)
	var space := body.get_world_3d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(6.0, 0.4, -2.0), Vector3(6.0, 0.4, 2.0)))
	assert_false(hit.is_empty(), "a ray across the barrier at knee height hits it")
	var over := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(6.0, 1.2, -2.0), Vector3(6.0, 1.2, 2.0)))
	assert_true(over.is_empty(), "and passes over it at 1.2 m")
	body.queue_free()
	return true
