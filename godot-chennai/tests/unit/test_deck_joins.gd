extends TestCase
## Where raised carriageways meet, the surface a vehicle drives on has no step (12 Dec 2026): two
## decks joined at a node that fork apart lean from one's height to the other's where they overlap
## (`DeckMeshes.MERGE_SLOPE`), instead of each keeping its own estimated height.

const SIZE := 250.0


func _road(id: int, width: float, points: PackedVector2Array, h0: float, h1: float) -> Road:
	var r := Road.new()
	r.id = id
	r.kind = &"primary"
	r.width = width
	r.oneway = true
	r.points = points
	var run := points[0].distance_to(points[points.size() - 1])
	var n := ceili(run / 5.0)
	var samples := PackedFloat32Array()
	for k in n + 1:
		samples.append(lerpf(h0, h1, minf(1.0, k * 5.0 / run)))
	r.set_heights(samples, 5.0)
	return r


## The top surface over q: the highest of the decks whose carriageway q is on, as each builds it.
func _top(layout: CityLayout, q: Vector2) -> float:
	var top := -INF
	for road in layout.roads:
		var a := road.points[0]
		var b := road.points[1]
		var c := Geometry2D.get_closest_point_to_segment(q, a, b)
		var d := c.distance_to(q)
		if d > road.width / 2.0:
			continue
		var h := road.height_at(0, a.distance_to(c) / a.distance_to(b))
		top = maxf(top, DeckMeshes.edge_height(layout, road, q, h, d).x)
	return top


func test_decks_that_fork_from_one_node_meet_without_a_step() -> bool:
	# A flyover ramp (B) leaves a trunk road (A) at their shared node and climbs faster: 30 m on
	# they stand 1.0 m apart with their centre lines 6 m apart, both 16 m wide (Kathipara).
	var a := _road(1, 16.0, PackedVector2Array([Vector2(0, 100), Vector2(60, 100)]), 0.5, 3.5)
	var b := _road(2, 16.0, PackedVector2Array([Vector2(0, 100), Vector2(60, 112)]), 0.5, 5.5)
	var net := RoadNetwork.new()
	net.roads = [a, b] as Array[Road]
	var layout := CityLayout.build(net, Rect2(-500, -500, 1000, 1000), SIZE)
	assert_true(DeckMeshes.joined(a, b), "the two share a node")
	var worst := 0.0
	var where := Vector2.ZERO
	for x: float in [20.0, 30.0, 40.0]:
		var last := NAN
		# Across both carriageways, from A's far edge to B's far edge.
		var from := Vector2(x, 100.0 - 7.5)
		var to := Vector2(x, 100.0 + x * 0.2 + 7.5)
		var n := ceili(from.distance_to(to) / 0.25)
		for k in n + 1:
			var q := from.lerp(to, float(k) / n)
			var top := _top(layout, q)
			if not is_nan(last) and absf(top - last) > worst:
				worst = absf(top - last)
				where = q
			last = top
	assert_true(worst < 0.15, "no step across the two decks (worst %.2f m at %s)" % [worst, where])
	return true


func test_stacked_decks_that_do_not_join_keep_their_heights() -> bool:
	# A deck 1.0 m above another it does not join keeps its own height over it (no lean).
	var a := _road(1, 16.0, PackedVector2Array([Vector2(0, 100), Vector2(60, 100)]), 2.0, 2.0)
	var b := _road(2, 16.0, PackedVector2Array([Vector2(-10, 104), Vector2(70, 104)]), 3.0, 3.0)
	var net := RoadNetwork.new()
	net.roads = [a, b] as Array[Road]
	var layout := CityLayout.build(net, Rect2(-500, -500, 1000, 1000), SIZE)
	assert_true(not DeckMeshes.joined(a, b), "the two share no node")
	assert_near(DeckMeshes.edge_height(layout, b, Vector2(30, 100), 3.0, 4.0).x, 3.0, 0.001, "the upper deck keeps its height")
	assert_near(DeckMeshes.edge_height(layout, a, Vector2(30, 104), 2.0, 4.0).x, 2.0, 0.001, "the lower deck keeps its height")
	return true


## Collider faces and drawn road vertices more than `above` metres up whose corner lies on the
## street's side of z `line` (by default its kerb line, z 105; the street runs z 95 to 105) between x0 and x1.
func _in_lanes(faces: Array[PackedVector3Array], drawn: PackedVector3Array, above: float, x0: float, x1: float, line: float = 105.0) -> int:
	var found := 0
	for piece in faces:
		for v in piece:
			if v.z < line - 0.05 and v.z > 95.0 and v.x > x0 and v.x < x1 and v.y > above:
				found += 1
	for v in drawn:
		if v.z < line - 0.05 and v.z > 95.0 and v.x > x0 and v.x < x1 and v.y > above:
			found += 1
	return found


## The deck's colliders and its drawn road surface, built over a 10 m street along z = 100.
func _build_over_street(deck: Road) -> Array:
	var street := Road.new()
	street.id = 10
	street.kind = &"primary"
	street.width = 10.0
	street.points = PackedVector2Array([Vector2(-20, 100), Vector2(100, 100)])
	var net := RoadNetwork.new()
	net.roads = [street, deck] as Array[Road]
	var layout := CityLayout.build(net, Rect2(-500, -500, 1000, 1000), SIZE)
	var decks := DeckMeshes.new()
	decks.layout = layout
	var ground := GroundMeshes.new()
	ground.layout = layout
	for cell: Vector2i in layout.spans.keys():
		for span: CityLayout.RoadSpan in layout.spans_in(cell):
			decks.add_span(span)
			if span.road == deck:
				var prof := DeckMeshes.profile(span)
				var cross := DeckMeshes.cross_of(ground.deck_cross, layout, span, prof, DeckMeshes.normals(prof.points), deck.width / 2.0)
				ground.ribbon(prof.points, deck.width, GroundMeshes.Y_ROAD, 9.0, CityAtlas.GROUND_ASPHALT, prof.heights, cross)
	return [decks, ground.mesh.positions]


## OSM draws a slip road partly over the street it rises from: the ramp's wall and deck edge stood
## inside the street's lanes (12 Dec 2026, a car stopped dead at (-6073.6, 12498.3)). The deck, drawn
## and solid alike, is trimmed back towards the street's kerb line, and its wall stands there; but
## only its verge goes, never the ramp's own lanes (G-2019, 13 Dec 2026: cutting to the kerb line took
## the ramp's near lane and a car on it dropped through, 49 holes in tile 2_6). Here the ramp's lanes
## end clear of the street's, so the street's cars pass and the ramp's lanes stay whole.
func test_a_ramp_does_not_overhang_the_street_below() -> bool:
	# The ramp's centre 7 m off the street's: its near 2 m (z 103 to 105) lies over the street.
	var ramp := _road(20, 8.0, PackedVector2Array([Vector2(0, 107), Vector2(60, 107)]), 0.0, 4.5)
	var built := _build_over_street(ramp)
	var decks: DeckMeshes = built[0]
	var drawn: PackedVector3Array = built[1]
	assert_true(decks.decks_trimmed > 0, "the deck edge over the street was trimmed (%d stretches)" % decks.decks_trimmed)
	# Where the ramp's outermost car runs (its outer lane line plus a car's half width) and the
	# street's (the same from the street's centre line at z 100).
	var own := 107.0 - Clearway.outer_lane(ramp) - Clearway.CAR_HALF
	var street := Road.new()
	street.kind = &"primary"
	street.width = 10.0
	var street_cars := 100.0 + Clearway.outer_lane(street) + Clearway.CAR_HALF
	assert_true(own - DeckMeshes.PARAPET_WIDTH > street_cars, "the case has room between the two roads' cars (%.2f, %.2f)" % [own, street_cars])
	# Past the ramp's foot (under 0.6 m it meets the street's surface and is not trimmed) and below
	# DeckMeshes.CLEARANCE (2.4 m, reached at x = 32; higher a car drives under it).
	assert_eq(_in_lanes(decks.faces, drawn, 0.65, 10.0, 30.0, street_cars), 0, "nothing of the low ramp stands where the street's cars run")
	assert_eq(_in_lanes(decks.faces, drawn, 0.65, 10.0, 30.0, own - DeckMeshes.PARAPET_WIDTH), 0, "the ramp is cut back to its own lanes' edge, its wall outside it")
	assert_true(drawn.size() > 0, "the ramp's road surface is drawn")
	# No hole in the ramp's lanes: every point where its cars run has a solid surface under it at
	# the ramp's height.
	var holes := 0
	for x in range(10, 31):
		var h := ramp.height_at(0, float(x) / 60.0)
		for z: float in [own + 0.05, 105.0, 105.8, 107.0, 108.5, 110.5]:
			if not _solid_top(decks.faces, Vector2(x, z), h):
				holes += 1
	assert_eq(holes, 0, "no hole in the trimmed ramp's carriageway")
	return true


## Whether a solid face lies under p (XZ) within 0.3 m of height h.
func _solid_top(faces: Array[PackedVector3Array], p: Vector2, h: float) -> bool:
	for piece in faces:
		for k in range(0, piece.size(), 3):
			var tri := PackedVector2Array([Vector2(piece[k].x, piece[k].z), Vector2(piece[k + 1].x, piece[k + 1].z), Vector2(piece[k + 2].x, piece[k + 2].z)])
			if not Geometry2D.is_point_in_polygon(p, tri):
				continue
			var y := (piece[k].y + piece[k + 1].y + piece[k + 2].y) / 3.0
			if absf(y - h) < 0.3:
				return true
	return false


## A low bridge slab over the road beside it is trimmed the same way, its verge only (G-2019); a
## high one is left alone (a car drives under it).
func test_a_low_bridge_is_trimmed_off_the_road_beside_it_and_a_high_one_is_not() -> bool:
	var low := _road(20, 15.0, PackedVector2Array([Vector2(0, 110), Vector2(60, 110)]), 1.2, 1.2)
	low.bridge = true
	low.layer = 1
	var built := _build_over_street(low)
	var decks: DeckMeshes = built[0]
	assert_true(decks.decks_trimmed > 0, "the low slab over the street was trimmed")
	var own := 110.0 - Clearway.outer_lane(low) - Clearway.CAR_HALF
	assert_eq(_in_lanes(decks.faces, built[1] as PackedVector3Array, 0.65, 1.0, 59.0, own - DeckMeshes.PARAPET_WIDTH), 0, "the low bridge is cut back to its own lanes' edge, its wall outside it")
	var holes := 0
	for x in range(2, 59):
		for z: float in [own + 0.05, 105.0, 110.0, 116.0]:
			if not _solid_top(decks.faces, Vector2(x, z), 1.2):
				holes += 1
	assert_eq(holes, 0, "no hole in the low bridge's lanes")
	var high := _road(20, 15.0, PackedVector2Array([Vector2(0, 110), Vector2(60, 110)]), 6.0, 6.0)
	high.bridge = true
	high.layer = 1
	var high_built := _build_over_street(high)
	assert_eq((high_built[0] as DeckMeshes).decks_trimmed, 0, "a bridge 6 m up is not trimmed")
	return true


## The highest deck vertex with its x between lo and hi metres from x = centre and its z within reach of z0.
func _highest(decks: DeckMeshes, centre: float, lo: float, hi: float, z0: float, reach: float) -> float:
	var top := -INF
	for v in decks.mesh.positions:
		var off := absf(v.x + decks.origin.x - centre)
		if off >= lo and off <= hi and absf(v.z + decks.origin.y - z0) < reach:
			top = maxf(top, v.y)
	return top


func test_side_faces_stand_on_the_edge_where_it_meets_another_road() -> bool:
	# A raised street (A, 1.0 m) runs along x; a ramp (B, 1.4 m) crosses it at x = 60, both 10 m wide.
	# B's edges over A's lanes take A's height (within SNAP); its side faces stood at B's centre line
	# height there, 0.4 m above the junction (17 Dec 2026, St Andrews and Harris Bridges).
	var a := _road(1, 10.0, PackedVector2Array([Vector2(0, 100), Vector2(120, 100)]), 1.0, 1.0)
	var b := _road(2, 10.0, PackedVector2Array([Vector2(60, 40), Vector2(60, 160)]), 1.4, 1.4)
	var net := RoadNetwork.new()
	net.roads = [a, b] as Array[Road]
	var layout := CityLayout.build(net, Rect2(-500, -500, 1000, 1000), SIZE)
	assert_near(DeckMeshes.edge_height(layout, b, Vector2(65, 100), 1.4, 5.0).x, 1.0, 0.001, "B's edge over A's lanes meets A's surface")
	var tops := []
	for on_edge: bool in [false, true]:
		DeckMeshes.faces_on_edge = on_edge
		var decks := DeckMeshes.new()
		decks.layout = layout
		decks.origin = Vector2(60, 100)
		for span: CityLayout.RoadSpan in layout.spans_in(layout.cell_at(Vector2(60, 100))):
			decks.add_span(span)
		# B's side faces over the middle of A's lanes.
		tops.append(_highest(decks, 60.0, 4.9, 5.4, 100.0, 2.0))
	DeckMeshes.faces_on_edge = true
	var surface := 1.0 + GroundMeshes.Y_ROAD
	assert_true(float(tops[0]) > surface + 0.3, "drawn at the centre line's height they stood above it (%.2f m)" % float(tops[0]))
	assert_true(float(tops[1]) <= surface + 0.01, "B's side faces stand no higher than A's surface (%.2f m, surface %.2f m)" % [float(tops[1]), surface])
	return true
