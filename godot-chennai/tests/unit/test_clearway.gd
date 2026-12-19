extends TestCase
## The clear-way rule on made-up streets and tracks (G-700, G-701): footprints are cut back from
## carriageways and running lines, left alone within the tolerance, under decks that clear them,
## over tunnels and sidings; street objects in any road's carriageway are left out.

const SIZE := 250.0


func _road(id: int, kind: StringName, width: float, points: PackedVector2Array) -> Road:
	var r := Road.new()
	r.id = id
	r.kind = kind
	r.width = width
	r.points = points
	return r


func _layout(roads: Array[Road]) -> CityLayout:
	var net := RoadNetwork.new()
	net.roads = roads
	return CityLayout.build(net, Rect2(-500, -500, 1000, 1000), SIZE)


func _box(x0: float, z0: float, x1: float, z1: float, height: float = 7.0) -> Building:
	var b := Building.new()
	b.id = 77
	b.outline = PackedVector2Array([Vector2(x0, z0), Vector2(x1, z0), Vector2(x1, z1), Vector2(x0, z1)])
	b.height = height
	return b


func _rails(tracks: Array) -> Clearway:
	return Clearway.create(RailNetwork.from_data({"tracks": tracks, "lines": [], "stations": [], "crossings": []}), Vector2(-500, -500), SIZE)


func _clear(c: Clearway, layout: CityLayout, buildings: Array[Building], report: Clearway.Report = null) -> Array[Building]:
	return c.clear_chunk(buildings, layout, Rect2(0, 0, SIZE, SIZE), report)


func _worst_road(layout: CityLayout, buildings: Array[Building]) -> float:
	var worst := 0.0
	for b in buildings:
		worst = maxf(worst, float(Clearway.worst(b, Clearway.road_strips(layout, Clearway.box_of(b.outline)))[0]))
	return worst


func test_a_building_across_a_road_is_cut_in_two() -> bool:
	# An 8 m road along x at z = 100; a block 30 m deep lies right across it.
	var layout := _layout([_road(1, &"residential", 8.0, PackedVector2Array([Vector2(0, 100), Vector2(200, 100)]))])
	var c := _rails([])
	var before: Array[Building] = [_box(60, 85, 80, 115)]
	assert_true(_worst_road(layout, before) > 3.0, "the block stands on the centre line before")
	var report := Clearway.Report.new()
	var after := _clear(c, layout, [_box(60, 85, 80, 115)], report)
	assert_eq(after.size(), 2, "two pieces are left, one each side of the road")
	assert_near(_worst_road(layout, after), 0.0, 0.001, "no piece reaches into the carriageway")
	for b in after:
		var box := Clearway.box_of(b.outline)
		assert_true(box.end.y <= 100.0 - 4.2 or box.position.y >= 100.0 + 4.2, "the piece stands behind the kerb line (%s)" % box)
		assert_near(b.height, 7.0, 0.001, "a piece keeps the building's height")
		assert_eq(b.id, 77, "a piece keeps the building's id")
		assert_true(Clearway.signed_area(b.outline) * Clearway.signed_area(_box(0, 0, 1, 1).outline) > 0.0, "a piece keeps the winding")
	assert_eq(report.trimmed, 1, "one building was cut")
	assert_eq(report.dropped, 0, "none was dropped")
	# The given building is never written (G-706: fusion's are a tile's cached, shared objects).
	var given := _box(60, 85, 80, 115)
	var outline := given.outline.duplicate()
	var cut := _clear(c, layout, [given])
	assert_eq(given.outline, outline, "the given building keeps its outline")
	for b in cut:
		assert_true(b != given, "every piece is a new object")
	return true


func test_within_the_tolerance_nothing_is_cut() -> bool:
	var layout := _layout([_road(1, &"residential", 8.0, PackedVector2Array([Vector2(0, 100), Vector2(200, 100)]))])
	# The wall stands 0.4 m inside the kerb line (the carriageway's edge is at z = 104).
	var house := _box(60, 103.6, 80, 115)
	var after := _clear(_rails([]), layout, [house])
	assert_eq(after.size(), 1, "the house is kept")
	assert_eq(after[0].outline.size(), 4, "its outline is untouched")
	assert_near(Clearway.box_of(after[0].outline).position.y, 103.6, 0.001, "its wall did not move")
	return true


## On a narrow street the tolerance stops where a car in its lane would meet the wall (12 Dec 2026:
## on 3.5 m streets traffic drives 0.875 m out of the middle, and walls 0.1 to 0.5 m in were left).
func test_a_narrow_street_keeps_its_lanes_clear() -> bool:
	var layout := _layout([_road(1, &"residential", 3.5, PackedVector2Array([Vector2(0, 100), Vector2(200, 100)]))])
	assert_near(Clearway.outer_lane(layout.roads[0]), 0.875, 0.001, "the lanes run a quarter of the way across")
	# The wall stands 0.3 m inside the kerb line (the carriageway's edge is at z = 101.75).
	var after := _clear(_rails([]), layout, [_box(60, 101.45, 80, 115)])
	assert_eq(after.size(), 1, "the house is kept")
	var front := Clearway.box_of(after[0].outline).position.y
	assert_true(front >= 100.0 + 0.875 + Clearway.CAR_HALF, "a car in its lane clears the wall (front at %.2f)" % front)
	assert_true(front <= 101.75 + Clearway.ROAD_SETBACK + 0.01, "cut back only to the kerb line's setback (front at %.2f)" % front)
	return true


func test_a_building_mostly_on_the_road_leaves_no_sliver() -> bool:
	var layout := _layout([_road(1, &"primary", 20.0, PackedVector2Array([Vector2(0, 100), Vector2(200, 100)]))])
	# 9 m deep, all but its last 0.6 m on the carriageway (whose edge is at z = 110).
	var report := Clearway.Report.new()
	var after := _clear(_rails([]), layout, [_box(60, 101.6, 80, 110.6)], report)
	assert_eq(after.size(), 0, "a strip 0.35 m deep is not a building")
	assert_eq(report.dropped, 1, "it counts as dropped")
	return true


func test_a_road_that_ends_at_a_wall_is_not_blocked_by_it() -> bool:
	# A driveway runs up to the wall of a building and stops there.
	var layout := _layout([_road(1, &"service", 4.0, PackedVector2Array([Vector2(0, 100), Vector2(60, 100)]))])
	var after := _clear(_rails([]), layout, [_box(60, 80, 90, 120)])
	assert_eq(after.size(), 1, "the building is kept")
	assert_eq(after[0].outline.size(), 4, "and is not cut")
	return true


func test_decks_tunnels_and_raised_parts() -> bool:
	var flyover := _road(1, &"primary", 12.0, PackedVector2Array([Vector2(0, 100), Vector2(200, 100)]))
	flyover.bridge = true
	flyover.set_heights(PackedFloat32Array([8.0, 8.0, 8.0, 8.0, 8.0, 8.0, 8.0, 8.0, 8.0, 8.0, 8.0, 8.0, 8.0, 8.0, 8.0, 8.0, 8.0, 8.0, 8.0, 8.0, 8.0, 8.0, 8.0, 8.0, 8.0, 8.0, 8.0, 8.0, 8.0, 8.0, 8.0, 8.0, 8.0, 8.0, 8.0, 8.0, 8.0, 8.0, 8.0, 8.0, 8.0]), 5.0)
	var layout := _layout([flyover])
	var c := _rails([])
	assert_eq(_clear(c, layout, [_box(60, 90, 80, 110, 4.0)])[0].outline.size(), 4, "a low shed under an 8 m deck is left alone")
	var tall := _clear(c, layout, [_box(60, 85, 80, 115, 12.0)])
	assert_eq(tall.size(), 2, "a 12 m block through the deck is cut")
	var tunnel := _road(2, &"primary", 12.0, PackedVector2Array([Vector2(0, 100), Vector2(200, 100)]))
	tunnel.tunnel = true
	assert_eq(_clear(c, _layout([tunnel]), [_box(60, 85, 80, 115)])[0].outline.size(), 4, "a building over a tunnel is left alone")
	var street := _layout([_road(3, &"residential", 8.0, PackedVector2Array([Vector2(0, 100), Vector2(200, 100)]))])
	var skywalk := _box(60, 85, 80, 115, 9.0)
	skywalk.min_height = 5.0
	assert_eq(_clear(c, street, [skywalk])[0].outline.size(), 4, "a part that starts 5 m up bridges the street")
	return true


func test_a_footway_through_a_footprint_is_opened_to_its_own_width() -> bool:
	# A 3 m footway (a station's passage, a market aisle) mapped through a block: people walk its line.
	var footway := _layout([_road(4, &"footway", 3.0, PackedVector2Array([Vector2(0, 100), Vector2(200, 100)]))])
	var after := _clear(_rails([]), footway, [_box(60, 85, 80, 115)])
	assert_eq(after.size(), 2, "the block is opened along the footway")
	for b in after:
		var box := Clearway.box_of(b.outline)
		assert_true(box.end.y <= 100.0 - 1.59 or box.position.y >= 100.0 + 1.59, "the passage is the footway's width (%s)" % box)
		assert_true(box.end.y <= 100.0 - 1.5 and box.end.y >= 98.0 or box.position.y <= 102.0, "and no wider (%s)" % box)
	# A wall 0.3 m inside a footway's edge is left alone (less is cut for a footway than for a road).
	var beside := _clear(_rails([]), footway, [_box(60, 101.2, 80, 115)])
	assert_eq(beside[0].outline.size(), 4, "a wall just inside the footway's edge stays")
	return true


func test_the_corner_of_a_junction_is_round() -> bool:
	# Two 8 m roads meet at (100, 100) and end there; a kiosk stands in the corner of the junction,
	# beyond the square end of each road but within the carriageway's half width of the node.
	var a := _road(1, &"residential", 8.0, PackedVector2Array([Vector2(0, 100), Vector2(100, 100)]))
	var b := _road(2, &"residential", 8.0, PackedVector2Array([Vector2(100, 100), Vector2(100, 0)]))
	var layout := _layout([a, b])
	var kiosk := _box(100.5, 100.5, 108, 108)
	assert_true(_worst_road(layout, [kiosk]) > 2.0, "the corner counts as carriageway where two roads meet")
	var after := _clear(_rails([]), layout, [_box(100.5, 100.5, 108, 108)])
	assert_near(_worst_road(layout, after), 0.0, 0.001, "and is cleared")
	# The same kiosk beyond the end of a road that simply stops is left alone.
	var alone := _layout([_road(1, &"residential", 8.0, PackedVector2Array([Vector2(0, 100), Vector2(100, 100)]))])
	assert_eq(_clear(_rails([]), alone, [_box(100.5, 100.5, 108, 108)])[0].outline.size(), 4, "a dead end's far side is not carriageway")
	return true


func test_a_station_roof_over_the_tracks_is_opened() -> bool:
	# Two running lines 5 m apart along x, a siding beside them; one roof over all of it.
	var c := _rails([
		{"id": 1, "kind": "main", "points": [0, 100, 200, 100]},
		{"id": 2, "kind": "main", "points": [0, 105, 200, 105]},
		{"id": 3, "kind": "service", "points": [0, 140, 200, 140]},
	])
	var layout := _layout([])
	var report := Clearway.Report.new()
	var station_shed := _box(40, 80, 160, 150)
	station_shed.use = &"shed"
	var after := _clear(c, layout, [station_shed], report)
	assert_true(after.size() >= 2, "the roof is opened into pieces (%d)" % after.size())
	for b in after:
		var hit := Clearway.worst(b, c.rail_in(Clearway.box_of(b.outline)))
		assert_near(float(hit[0]), 0.0, 0.001, "no piece is within %.1f m of a running line" % Clearway.RAIL_HARD)
		var box := Clearway.box_of(b.outline)
		assert_true(box.end.y <= 100.0 - Clearway.RAIL_CLEAR + 0.01 or box.position.y >= 105.0 + Clearway.RAIL_CLEAR - 0.01, "the piece is outside both tracks' clearance (%s)" % box)
	assert_eq(report.rail_cuts, 1, "counted as cut for the railway")
	var kept_over_siding := false
	for b in after:
		kept_over_siding = kept_over_siding or Clearway.box_of(b.outline).has_point(Vector2(100, 140))
	assert_true(kept_over_siding, "a mapped shed over a siding stays (trains do not run there)")
	# Non-shed buildings (regular OSM houses or Google/Overture/Microsoft fusion polygons) ARE cleared off sidings.
	var house_on_siding := _box(60, 130, 90, 150)
	var google_on_siding := _box(110, 130, 140, 150)
	google_on_siding.fusion_source = &"google"
	google_on_siding.use = &"shed"
	var cleared_sidings := _clear(c, layout, [house_on_siding, google_on_siding])
	for b in cleared_sidings:
		assert_near(float(Clearway.worst(b, c.rail_in(Clearway.box_of(b.outline)))[0]), 0.0, 0.001, "ordinary and fusion buildings are cleared off service tracks")
	return true


func test_a_siding_where_a_train_stands_is_cleared() -> bool:
	# A siding along x at z = 140 with a shed over it; a rail car stands on it at x = 100 (facing +x).
	var c := _rails([{"id": 3, "kind": "service", "points": [0, 140, 200, 140]}])
	var stands: Array[Array] = [[Vector2(100, 140), -90.0]]
	c.add_stands(stands)
	var shed := _box(60, 120, 160, 160)
	shed.use = &"shed"
	var after := _clear(c, _layout([]), [shed])
	assert_true(after.size() >= 2, "the shed is opened where the car stands (%d pieces)" % after.size())
	for b in after:
		assert_false(Clearway.box_of(b.outline).has_point(Vector2(100, 140)), "nothing is left over the standing car")
	var far_shed := _box(150, 130, 190, 150)
	far_shed.use = &"shed"
	var far := _clear(c, _layout([]), [far_shed])
	assert_eq(far.size(), 1, "the shed beyond the car's length stays whole")
	assert_true(Clearway.box_of(far[0].outline).has_point(Vector2(170, 140)), "and still covers the siding there")
	# The real spots: the stabled scenery train's three cars north of Anna Nagar.
	assert_eq(Clearway.read_stands(Clearway.STANDS_PATH).size(), 3, "three standing rail cars in the transport spots")
	return true


func test_elevated_platforms_cut_tall_buildings_but_spare_low_ones() -> bool:
	var c := _rails([])
	var deck := PackedVector2Array([Vector2(60, 95), Vector2(140, 95), Vector2(140, 105), Vector2(60, 105)])
	c._add_pad(deck, true, 7.5)
	var layout := _layout([])
	var low_under := _box(80, 90, 120, 110, 4.0)
	var kept_low := _clear(c, layout, [low_under])
	assert_eq(kept_low.size(), 1, "low building under elevated platform stays")
	assert_eq(kept_low[0].outline.size(), 4, "and is untouched")
	var tall_through := _box(80, 80, 120, 120, 12.0)
	var cut_tall := _clear(c, layout, [tall_through])
	assert_eq(cut_tall.size(), 2, "tall building reaching an elevated platform is cut")
	return true


func test_points_and_street_objects() -> bool:
	# A 20 m arterial along x with a footway mapped along its edge, and a lane crossing it.
	var arterial := _road(1, &"primary", 20.0, PackedVector2Array([Vector2(0, 100), Vector2(200, 100)]))
	var footway := _road(2, &"footway", 2.0, PackedVector2Array([Vector2(0, 108.5), Vector2(200, 108.5)]))
	var lane := _road(3, &"residential", 6.0, PackedVector2Array([Vector2(100, 0), Vector2(100, 200)]))
	var layout := _layout([arterial, footway, lane])
	var p := Vector2(50, 107.5)
	var nearest: Dictionary = layout.nearest_road_point(p, false)
	assert_eq(layout.roads[int(nearest["road_index"])].id, 2, "the nearest centre line is the footway's")
	assert_true(layout.on_carriageway(p), "yet the point is on the arterial's carriageway")
	assert_false(layout.on_carriageway(Vector2(50, 111)), "beside the arterial it is not")
	assert_true(layout.on_carriageway(Vector2(50, 110.1), 0.2), "within the margin outside the edge it counts")
	assert_false(layout.on_carriageway(Vector2(50, 100), 0.0, 1), "its own road can be left out")
	var c := _rails([{"id": 9, "kind": "main", "points": [0, 160, 200, 160]}])
	var furniture := StreetFurniture.Result.new()
	for at: Vector2 in [Vector2(50, 110.75), Vector2(101.5, 110.75), Vector2(60, 161.0)]:
		var pole := StreetFurniture.Pole.new()
		pole.position = at
		pole.road_id = 1
		furniture.poles.append(pole)
	var plan := RoadDetail.Plan.new()
	var mast := StreetFurniture.Pole.new()
	mast.kind = &"mast"
	mast.road_id = 1
	mast.position = Vector2(40, 100)
	plan.poles.append(mast)
	var crossing_mast := StreetFurniture.Pole.new()
	crossing_mast.kind = &"mast"
	crossing_mast.road_id = 1
	crossing_mast.position = Vector2(100, 100)
	plan.poles.append(crossing_mast)
	var report := Clearway.StreetReport.new()
	c.clear_street(layout, furniture, [], plan, report)
	assert_eq(furniture.poles.size(), 1, "the pole in the crossing lane and the one on the track are left out")
	assert_vec_near(furniture.poles[0].position, Vector2(50, 110.75), 0.001, "the pole beside the arterial stays")
	assert_eq(plan.poles.size(), 1, "the median's mast stays, the one in the crossing lane goes")
	assert_eq(report.poles, 3, "three poles counted")
	var spots: Array[TreeSpot] = []
	for z: float in [157.0, 164.0]:
		var s := TreeSpot.new()
		s.position = Vector2(80, z)
		spots.append(s)
	assert_eq(c.clear_plants(spots).size(), 1, "a plant 3 m from the track is left out, one 4 m away stays")
	return true


func test_roads_inside_a_footprint_and_courtyards() -> bool:
	# A lane runs into a big shed and ends inside it: first a stretch wholly inside, then the way in.
	var lane := _road(1, &"service", 4.0, PackedVector2Array([Vector2(150, 100), Vector2(100, 100), Vector2(20, 100)]))
	var layout := _layout([lane])
	var c := _rails([])
	var shed := _box(60, 40, 200, 160)
	var after := _clear(c, layout, [shed])
	assert_eq(after.size(), 1, "the shed stays one building")
	assert_near(_worst_road(layout, after), 0.0, 0.001, "the lane is open inside it")
	assert_false(Geometry2D.is_point_in_polygon(Vector2(120, 100), after[0].outline) and after[0].holes.is_empty(), "the lane's ground is not under the roof")
	# A block with a courtyard and a road through the courtyard only: nothing to cut.
	var block := _box(60, 40, 200, 160)
	var yard := PackedVector2Array([Vector2(90, 70), Vector2(90, 130), Vector2(170, 130), Vector2(170, 70)])
	block.holes = [yard]
	var inner := _layout([_road(2, &"service", 4.0, PackedVector2Array([Vector2(100, 100), Vector2(160, 100)]))])
	var kept := _clear(c, inner, [block])
	assert_eq(kept.size(), 1, "the block is kept")
	assert_eq(kept[0].outline.size(), 4, "a road in its courtyard cuts nothing")
	assert_eq(kept[0].holes.size(), 1, "the courtyard stays")
	return true


func test_a_block_from_other_map_data_between_two_tracks_is_left_out() -> bool:
	# Two running lines 20 m apart; the 14 m strip between them is a station island, not a street.
	var c := _rails([
		{"id": 1, "kind": "main", "points": [0, 100, 200, 100]},
		{"id": 2, "kind": "main", "points": [0, 120, 200, 120]},
	])
	var layout := _layout([])
	var traced := _box(40, 107, 60, 113)
	traced.fusion_source = &"google"
	var report := Clearway.Report.new()
	assert_eq(_clear(c, layout, [traced], report).size(), 0, "a traced block standing between two tracks is left out")
	assert_eq(report.dropped, 1, "and counted as left out")
	var mapped := _box(40, 107, 60, 113)
	mapped.fusion_source = &"osm"
	assert_eq(_clear(c, layout, [mapped]).size(), 1, "a mapped building there stays (a station office or signal box)")
	var beside := _box(40, 130, 60, 136)
	beside.fusion_source = &"overture"
	assert_eq(_clear(c, layout, [beside]).size(), 1, "a traced block beside the outer track stays")
	# The same with the second track drawn the other way (Egmore's west platforms, 19 Dec 2026).
	var opposite := _rails([
		{"id": 1, "kind": "main", "points": [0, 100, 200, 100]},
		{"id": 2, "kind": "main", "points": [200, 120, 0, 120]},
	])
	var traced_again := _box(40, 107, 60, 113)
	traced_again.fusion_source = &"overture"
	assert_eq(_clear(opposite, layout, [traced_again]).size(), 0, "and between two tracks drawn opposite ways")
	return true
