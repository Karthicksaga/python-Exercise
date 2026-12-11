extends TestCase
## Walkers keep out of buildings and landmarks' halls (G-1914, the owner's report of 10 Dec 2026:
## people walked through the halls of the Kapaleeshwarar temple and between houses):
## - `LandmarkSolids`: a landmark's solid parts are its model's `COL_` boxes that stand on the
##   ground (not a lintel walked under, not a step walked on) and its spec's building parts (not a
##   gopuram people walk through, not an open roof); the temple's courtyards stay walkable;
## - `AgentSystem.walks_through_solid`: a stretch with a place where every line to walk is inside a
##   building is never where a walker is put down or the way on it chooses.
## Pure logic, fixed 1/30 s steps (game time).

const DT := 1.0 / 30.0
const BOUNDS := Rect2(-1000, -1000, 2000, 2000)
const TEMPLE := "res://assets/landmarks/kapaleeshwarar-temple/spec.json"
const EGMORE := "res://assets/landmarks/chennai-egmore/spec.json"
## The house the footway of `_town` runs into (world metres).
const HOUSE := Rect2(-12, 30, 24, 40)


static func _road(id: int, kind: StringName, points: Array[Vector2], width: float) -> Road:
	var r := Road.new()
	r.id = id
	r.kind = kind
	r.width = width
	r.lanes = -1
	r.points = PackedVector2Array(points)
	return r


## A block of four streets and, from the middle of the south street, a footway north that ends in a
## house (OSM's footways often end at a door, inside the outline): from its junction, the only way
## on but back is into the house.
static func _town() -> Array[Road]:
	return [
		_road(1, &"residential", [Vector2(-100, 0), Vector2(0, 0), Vector2(100, 0)], 7.0),
		_road(2, &"residential", [Vector2(-100, 0), Vector2(-100, 100)], 7.0),
		_road(3, &"residential", [Vector2(100, 0), Vector2(100, 100)], 7.0),
		_road(4, &"residential", [Vector2(-100, 100), Vector2(100, 100)], 7.0),
		_road(5, &"footway", [Vector2(0, 0), Vector2(0, 60)], 2.0),
	]


static func _centroid(spec: LandmarkSpec, part: String) -> Vector2:
	var parts: Dictionary = (spec.data["osm"] as Dictionary)["parts"]
	var c: Array = (parts[part] as Dictionary)["centroid"]
	return Vector2(float(c[0]), float(c[1]))


func test_landmark_boxes_on_the_ground_are_solid_lintels_and_steps_are_not() -> bool:
	var solids := LandmarkSolids.new()
	var origin := Vector2(100, 200)
	# A wall 10 m long, 0.6 m thick, 5.2 m high (the temple's hall walls).
	assert_true(solids.add_box(origin, Transform3D(Basis.IDENTITY, Vector3(0, 2.6, 0)), Vector3(10, 5.2, 0.6)), "a wall on the ground is solid")
	# A gopuram's lintel from 6.2 m up and a plinth step 0.3 m high.
	assert_false(solids.add_box(origin, Transform3D(Basis.IDENTITY, Vector3(30, 7.3, 0)), Vector3(3.6, 2.2, 11.3)), "a lintel overhead is walked under")
	assert_false(solids.add_box(origin, Transform3D(Basis.IDENTITY, Vector3(-30, 0.15, 0)), Vector3(16, 0.3, 16)), "a step is walked on")
	assert_eq(solids.size(), 1, "one footprint")
	assert_true(solids.has_point(origin), "the wall's middle")
	assert_true(solids.has_point(origin + Vector2(4.9, 0.5)), "half a body beside the thin wall counts (BODY)")
	assert_false(solids.has_point(origin + Vector2(0, 1.0)), "a metre off the wall is free")
	assert_false(solids.has_point(origin + Vector2(30, 0)), "under the lintel is free")
	# Turned a quarter: the footprint turns with it.
	var turned := LandmarkSolids.new()
	turned.add_box(origin, Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(0, 2.6, 0)), Vector3(10, 5.2, 0.6))
	assert_true(turned.has_point(origin + Vector2(0, 4.5)), "the turned wall runs north-south")
	assert_false(turned.has_point(origin + Vector2(4.5, 0)), "and no longer east-west")
	return true


func test_temple_halls_are_solid_gopurams_courtyards_and_tank_are_walkable() -> bool:
	var spec := LandmarkSpec.read(TEMPLE)
	assert_true(spec != null, "the temple's spec reads")
	var solids := LandmarkSolids.new()
	for ring in LandmarkSolids.spec_rings(spec):
		solids.add_ring(ring)
	for part: String in ["shrine_main", "shrine_second", "hall_1", "hall_3", "hall_6"]:
		assert_true(solids.has_point(_centroid(spec, part)), "%s is solid" % part)
	for part: String in ["east_gopuram", "west_gopuram"]:
		assert_true(LandmarkSolids.is_gateway(part), "%s is a gateway" % part)
		assert_false(solids.has_point(_centroid(spec, part)), "%s is walked through (its piers come from the model)" % part)
	assert_false(solids.has_point(_centroid(spec, "tank")), "the tank is not a building")
	# The compound has no building tag: its courtyards stay open. Sampled every 2 m inside it.
	var compound := spec.outline("compound")
	var box := Rect2(compound[0], Vector2.ZERO)
	for p in compound:
		box = box.expand(p)
	var inside := 0
	var solid := 0
	var x := box.position.x
	while x < box.end.x:
		var z := box.position.y
		while z < box.end.y:
			var q := Vector2(x, z)
			if Geometry2D.is_point_in_polygon(q, compound):
				inside += 1
				if solids.has_point(q):
					solid += 1
			z += 2.0
		x += 2.0
	var share := float(solid) / maxf(1.0, float(inside))
	assert_true(share > 0.15 and share < 0.7, "the halls cover part of the compound, not all of it (%.0f%%)" % (share * 100.0))
	return true


func test_open_roofs_are_not_solid() -> bool:
	var spec := LandmarkSpec.read(EGMORE)
	var solids := LandmarkSolids.new()
	for ring in LandmarkSolids.spec_rings(spec):
		solids.add_ring(ring)
	assert_true(solids.has_point(_centroid(spec, "building")), "the station building is solid")
	assert_false(solids.has_point(_centroid(spec, "shed")), "under the platform shed (building=roof) is free")
	return true


func test_walkers_never_take_a_way_through_a_building() -> bool:
	var g := RoadGraph.build(_town(), AiArea.walking_road, false)
	var settings := AgentPresets.pedestrians(24)
	settings.spawn_min = 5.0
	settings.spawn_max = 90.0
	var s := AgentSystem.new(g, BOUNDS, settings, 11)
	s.solid = func(p: Vector2) -> bool: return HOUSE.has_point(p)
	var shut := 0
	for e in g.edge_count():
		var into_house := g.road(e).id == 5
		assert_eq(s.walks_through_solid(e), into_house, "stretch %d (road %d) %s" % [e, g.road(e).id, "leads into the house" if into_house else "is clear"])
		if into_house:
			shut += 1
	assert_true(shut > 0, "the footway is in the graph")
	var focus := Vector2(0, 10)
	s.populate(focus)
	var on_shut := 0
	var inside := 0
	var bumped := 0
	var walker_seconds := 0.0
	for step in int(120.0 / DT):
		s.update(DT, PackedVector3Array(), focus)
		for a in s.agents:
			if not a.active:
				continue
			walker_seconds += DT
			if g.road(a.edge).id == 5 or (a.next >= 0 and g.road(a.next).id == 5):
				on_shut += 1
			if HOUSE.has_point(a.pos):
				inside += 1
			if a.bumped > 0.0:
				bumped += 1
	assert_true(walker_seconds > 600.0, "walkers were out (%.0f walker-seconds)" % walker_seconds)
	assert_eq(on_shut, 0, "no walker put on or heading for the footway into the house")
	assert_eq(inside, 0, "no walker inside the house")
	assert_eq(bumped, 0, "no walker walked into its wall")
	return true
