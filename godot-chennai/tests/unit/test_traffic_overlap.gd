extends TestCase
## Traffic vehicles never stand inside each other (G-992, the owner's playtest of 4 Dec 2026: "the
## auto crossed inside the police car"). Measured before and after: the same streets are run with
## the separation off (`AgentSystem.separation`, as the game was) and on, counting the steps in
## which any two vehicles' boxes overlap. All in fixed 1/60 s steps (game time).

const DT := 1.0 / 60.0
const BOUNDS := Rect2(-2000, -2000, 4000, 4000)
const Streets := preload("res://tests/unit/test_ai_traffic.gd")


func _car_settings(count: int) -> AgentPresets.Settings:
	var settings := AgentPresets.traffic(count)
	settings.kinds = [AgentPresets.Kind.make(&"car", 1.0, 1.0, 16.0, 1.0, 0.82, 1.95, 1.8)]
	return settings


## Steps (of `steps`) in which some pair of active vehicles overlaps, and the most at once.
static func _count_overlaps(s: AgentSystem, steps: int, focus: Vector2, obstacles: PackedVector3Array = PackedVector3Array()) -> Vector2i:
	var bad := 0
	var most := 0
	for step in steps:
		s.update(DT, obstacles, focus)
		var now := _overlapping_pairs(s)
		if now > 0:
			bad += 1
		most = maxi(most, now)
	return Vector2i(bad, most)


static func _overlapping_pairs(s: AgentSystem) -> int:
	var n := 0
	for i in s.agents.size():
		var a := s.agents[i]
		if not a.active:
			continue
		var ka := s.kinds[a.kind]
		for j in range(i + 1, s.agents.size()):
			var b := s.agents[j]
			if not b.active:
				continue
			var kb := s.kinds[b.kind]
			if AgentSystem.boxes_overlap(a.pos, a.heading, ka.half_length, ka.half_width, b.pos, b.heading, kb.half_length, kb.half_width):
				n += 1
	return n


func test_the_box_test_matches_simple_cases() -> bool:
	assert_true(AgentSystem.boxes_overlap(Vector2.ZERO, 0.0, 2.0, 1.0, Vector2(0, -3.9), 0.0, 2.0, 1.0), "nose to tail 0.1 m into each other")
	assert_false(AgentSystem.boxes_overlap(Vector2.ZERO, 0.0, 2.0, 1.0, Vector2(0, -4.1), 0.0, 2.0, 1.0), "0.1 m apart")
	assert_false(AgentSystem.boxes_overlap(Vector2.ZERO, 0.0, 2.0, 1.0, Vector2(2.1, 0), 0.0, 2.0, 1.0), "side by side in two lanes")
	assert_true(AgentSystem.boxes_overlap(Vector2.ZERO, 0.0, 2.0, 1.0, Vector2(2.5, -1.5), PI / 2.0, 2.0, 1.0), "a car across the other's nose")
	assert_false(AgentSystem.boxes_overlap(Vector2.ZERO, 0.0, 2.0, 1.0, Vector2(2.6, -2.6), PI / 4.0, 2.0, 1.0), "corner to corner at 45 degrees, clear (the test a box's own axes miss)")
	assert_true(AgentSystem.boxes_overlap(Vector2.ZERO, 0.0, 2.0, 1.0, Vector2(0, -4.1), 0.0, 2.0, 1.0, 0.15), "within the gap")
	return true


## Two one-way streets merging into one, crowded: the merge where vehicles drove into each other
## (suggestions 2026-11-27, open issue 5).
func test_a_crowded_merge_has_overlaps_without_the_separation_and_none_with_it() -> bool:
	var roads: Array[Road] = [
		Streets.road(1, &"secondary", [Vector2(-60, 300), Vector2(0, 0)], 7.0, 1, true),
		Streets.road(2, &"secondary", [Vector2(60, 300), Vector2(0, 0)], 7.0, 1, true),
		Streets.road(3, &"secondary", [Vector2(0, 0), Vector2(0, -400)], 7.0, 1, true),
		Streets.road(4, &"secondary", [Vector2(0, -400), Vector2(-60, 300)], 7.0, 1, true),
		Streets.road(5, &"secondary", [Vector2(0, -400), Vector2(60, 300)], 7.0, 1, true),
	]
	var g := RoadGraph.build(roads, AiArea.vehicle_road)
	var was := AgentSystem.separation
	AgentSystem.separation = false
	var before := AgentSystem.new(g, BOUNDS, AgentPresets.traffic(40), 11)
	before.populate(Vector2.ZERO)
	var off := _count_overlaps(before, 60 * 120, Vector2.ZERO)
	AgentSystem.separation = true
	var after := AgentSystem.new(g, BOUNDS, AgentPresets.traffic(40), 11)
	after.populate(Vector2.ZERO)
	var on := _count_overlaps(after, 60 * 120, Vector2.ZERO)
	AgentSystem.separation = was
	print("    overlap steps of 7200: before %d (most %d at once), after %d (most %d)" % [off.x, off.y, on.x, on.y])
	assert_true(off.x > 0, "the merge does make vehicles overlap without the separation (%d steps)" % off.x)
	assert_eq(on.x, 0, "and never with it")
	assert_true(after.active_count() >= 20, "the traffic still runs (%d vehicles)" % after.active_count())
	var moving := 0
	for a in after.agents:
		if a.active and a.speed > 1.0:
			moving += 1
	assert_true(moving > 0, "and moves (%d moving)" % moving)
	return true


## A vehicle put down inside another (a respawn, a carjack hand-back) is out of it after one step,
## and a vehicle held still (a burning wreck, G-990) is never the one moved.
func test_overlapping_vehicles_are_parted_and_a_held_one_stays_put() -> bool:
	var street: Array[Road] = [Streets.road(1, &"secondary", [Vector2(0, 400), Vector2(0, -400)], 7.4)]
	var g := RoadGraph.build(street, AiArea.vehicle_road)
	var s := AgentSystem.new(g, BOUNDS, _car_settings(2), 3)
	var front := s.agents[0]
	var back := s.agents[1]
	s.put_on(front, 0, 100.0)
	s.put_on(back, 0, 97.5)
	front.next = 0
	back.next = 0
	s.hold(front)
	var held_at := front.pos
	assert_eq(_overlapping_pairs(s), 1, "placed 1.4 m into each other")
	s.update(DT, PackedVector3Array(), Vector2.ZERO)
	assert_eq(_overlapping_pairs(s), 0, "apart after one step")
	assert_eq(front.pos, held_at, "the held one did not move")
	for step in 60 * 5:
		s.update(DT, PackedVector3Array(), Vector2.ZERO)
		assert_eq(_overlapping_pairs(s), 0, "and stays apart while it waits behind")
		if _overlapping_pairs(s) > 0:
			break
	return true


## Backing up to get round something (`PASS_BACK`) stops short of a vehicle queued behind.
func test_a_vehicle_backing_up_never_reverses_into_the_one_behind() -> bool:
	var street: Array[Road] = [Streets.road(1, &"secondary", [Vector2(0, 400), Vector2(0, -400)], 7.4)]
	var g := RoadGraph.build(street, AiArea.vehicle_road)
	var s := AgentSystem.new(g, BOUNDS, _car_settings(2), 3)
	var car := s.agents[0]
	var behind := s.agents[1]
	s.put_on(car, 0, 100.0)
	s.put_on(behind, 0, 95.5)
	car.next = 0
	behind.next = 0
	s.hold(behind)
	car.backing = AgentSystem.PASS_BACK
	car.speed = -AgentSystem.PASS_CREEP
	var gap_start := car.pos.distance_to(behind.pos)
	var nearest := gap_start
	for step in 60 * 3:
		s.update(DT, PackedVector3Array(), Vector2.ZERO)
		nearest = minf(nearest, car.pos.distance_to(behind.pos))
		assert_eq(_overlapping_pairs(s), 0, "never inside the one behind")
		if _overlapping_pairs(s) > 0:
			break
	# Within a metre of the one behind it does not start (the separation alone would only stop it
	# touching, 0.15 m apart).
	assert_true(nearest > gap_start - 0.1, "it did not back towards it (%.2f m centre to centre, %.2f at the start)" % [nearest, gap_start])
	return true


## A police car (given to traffic as circles along its length, `PoliceWiring.obstacles`) standing
## in the lane: traffic put down inside it is out within half a second, never by a jump.
func test_traffic_is_pushed_out_of_a_police_car_it_was_put_inside() -> bool:
	var street: Array[Road] = [Streets.road(1, &"secondary", [Vector2(0, 400), Vector2(0, -400)], 7.4)]
	var g := RoadGraph.build(street, AiArea.vehicle_road)
	var s := AgentSystem.new(g, BOUNDS, _car_settings(1), 3)
	var car := s.agents[0]
	s.put_on(car, 0, 100.0)
	car.next = 0
	var f := Vector2(-sin(car.heading), -cos(car.heading))
	var police := car.pos + f * 2.0
	var circles := PackedVector3Array()
	for t: float in [-1.0, 0.0, 1.0]:
		var p := police + f * t * 1.4
		circles.append(Vector3(p.x, p.y, 1.0))
	# Out within half a second (it is moved back at most `SEPARATION_BACK` m a step: no jump).
	for step in 30:
		s.update(DT, circles, Vector2.ZERO)
	var k := s.kinds[car.kind]
	f = Vector2(-sin(car.heading), -cos(car.heading))
	for c in circles:
		# The nearest point of the car's box to the circle's centre is outside the circle.
		var d := Vector2(c.x, c.y) - car.pos
		var local := Vector2(d.dot(f), d.x * f.y - d.y * f.x)
		var nearest := Vector2(clampf(local.x, -k.half_length, k.half_length), clampf(local.y, -k.half_width, k.half_width))
		assert_true(local.distance_to(nearest) >= c.z - 0.01, "out of the police car's circle at %s (%.2f m from it, radius %.2f)" % [Vector2(c.x, c.y), local.distance_to(nearest), c.z])
	return true


## Two vehicles nose to nose with a parked car right behind one of them (the stalemate the audit
## found at the merge: the pair pushed one back, the parked car pushed it forward again, and they
## stood inside each other for good): the free one gives way.
func test_a_vehicle_pinned_against_a_parked_car_is_not_the_one_pushed_back() -> bool:
	var street: Array[Road] = [Streets.road(1, &"secondary", [Vector2(0, 400), Vector2(0, -400)], 7.4)]
	var g := RoadGraph.build(street, AiArea.vehicle_road)
	var s := AgentSystem.new(g, BOUNDS, _car_settings(2), 3)
	var pinned := s.agents[0]
	var facing := s.agents[1]
	s.put_on(pinned, 0, 100.0)
	pinned.next = 0
	var f := Vector2(-sin(pinned.heading), -cos(pinned.heading))
	# The other comes the opposite way, 3.6 m nose to nose (0.3 m into it), in the same line.
	s.put_on(facing, 0, 103.6)
	facing.next = 0
	facing.heading = pinned.heading + PI
	facing.pos = pinned.pos + f * 3.6
	var parked := PackedVector3Array()
	for t: float in [0.0, 1.0, 2.0]:
		var p := pinned.pos - f * (1.95 + 0.98 + 0.05 + t * 0.98)
		parked.append(Vector3(p.x, p.y, 0.97))
	var held_at := pinned.pos
	for step in 30:
		s.update(DT, parked, held_at)
	assert_eq(_overlapping_pairs(s), 0, "apart")
	assert_true(pinned.pos.distance_to(held_at) < 0.05, "the pinned one stayed where it was (moved %.2f m)" % pinned.pos.distance_to(held_at))
	return true


## Two vehicles offset nose to nose, further apart (3.95 m) than their half lengths added (3.64 m)
## but with their corners inside each other: the case the audit found standing for minutes at the
## merge, when the quick distance test before the box test used the half lengths, not the diagonals.
func test_vehicles_overlapping_corner_to_corner_are_parted() -> bool:
	var street: Array[Road] = [Streets.road(1, &"secondary", [Vector2(-200, -112), Vector2(200, -112)], 7.0)]
	var g := RoadGraph.build(street, AiArea.vehicle_road)
	var settings := AgentPresets.traffic(2)
	settings.kinds = [AgentPresets.Kind.make(&"hatch_a", 1.0, 1.0, 16.0, 1.0, 0.92, 2.04, 1.8), AgentPresets.Kind.make(&"share_auto", 1.0, 1.0, 16.0, 1.0, 0.72, 1.60, 1.8)]
	var s := AgentSystem.new(g, BOUNDS, settings, 3)
	var a := s.agents[0]
	var b := s.agents[1]
	a.kind = 0
	b.kind = 1
	a.active = true
	b.active = true
	a.pos = Vector2(-59.69407, -111.6931)
	a.heading = 1.762
	b.pos = Vector2(-63.44713, -112.9257)
	b.heading = 4.700
	assert_eq(_overlapping_pairs(s), 1, "the corners overlap")
	s.separate(PackedVector3Array())
	assert_eq(_overlapping_pairs(s), 0, "parted in one separation")
	return true
