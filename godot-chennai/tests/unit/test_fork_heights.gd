extends TestCase
## Ramps start climbing where they leave the road they fork from (decision G-760): hand-made forks
## with the same numbers as the world (a 10 m road, a 7 m ramp leaving it at 10 degrees and
## climbing 1 in 20 to a 6 m deck), so the rule's bounds are checked exactly.

const ANGLE := 10.0


func _road(id: int, points: PackedVector2Array, width: float, heights: PackedFloat32Array = PackedFloat32Array()) -> Road:
	var r := Road.new()
	r.id = id
	r.kind = &"primary"
	r.width = width
	r.oneway = true
	r.points = points
	if not heights.is_empty():
		r.set_heights(heights, 5.0)
	return r


## A straight line of `length` m from `start` along `dir`, a point every 10 m.
func _line(start: Vector2, dir: Vector2, length: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := int(length / 10.0)
	for k in n + 1:
		out.append(start + dir * (length * k / n))
	return out


## Samples every 5 m of a climb at 1 in 20 from `from` m up to 6 m.
func _climb(length: float, from: float = 0.0) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var n := ceili(length / 5.0)
	for k in n + 1:
		out.append(minf(6.0, (from + minf(k * 5.0, length)) / 20.0))
	return out


func _ramp_dir() -> Vector2:
	return Vector2(sin(deg_to_rad(ANGLE)), -cos(deg_to_rad(ANGLE)))


func test_a_ramp_stays_level_with_the_road_while_they_overlap_then_climbs() -> bool:
	var ground := _road(1, _line(Vector2.ZERO, Vector2(0.0, -1.0), 200.0), 10.0)
	var ramp := _road(2, _line(Vector2.ZERO, _ramp_dir(), 200.0), 7.0, _climb(200.0))
	var roads: Array[Road] = [ground, ramp]
	var before := ForkHeights.pairs(roads)
	assert_eq(before.size(), 1, "one fork")
	if before.is_empty():
		return true
	assert_true(before[0].climber == ramp, "the ramp is the one that climbs")
	# Carriageways (5 + 3.5 m) and a parapet apart at 10 degrees: about 50 m.
	assert_near(before[0].overlap, 8.8 / sin(deg_to_rad(ANGLE)), 2.0, "overlap length")
	assert_true(before[0].gap > 2.0, "before: the ramp stood %.2f m over the road's lanes" % before[0].gap)
	assert_eq(ForkHeights.apply(roads), 1, "the ramp's heights changed")
	var after := ForkHeights.pairs(roads)
	# BAND at the height samples, at most BAND + 2.5 m * GRADE half-way between two of them.
	var bound := ForkHeights.BAND + 2.5 * ForkHeights.GRADE
	assert_true(after[0].gap <= bound + 0.01, "after: within %.2f m where they overlap (%.2f)" % [bound, after[0].gap])
	assert_true(after[0].gap < DeckMeshes.SNAP, "so the half-way split (G-741) joins them without a wall")
	var steepest := 0.0
	for k in ramp.heights.size() - 1:
		steepest = maxf(steepest, absf(ramp.heights[k + 1] - ramp.heights[k]) / 5.0)
	assert_true(steepest <= ForkHeights.GRADE + 1e-4, "climbs no steeper than 1 in 12 (%.3f)" % steepest)
	assert_near(ramp.height_along(0.0), 0.0, 1e-4, "starts on the road")
	assert_near(ramp.height_along(130.0), 6.0, 1e-4, "reaches the deck where it did")
	assert_near(ramp.height_along(200.0), 6.0, 1e-4, "the deck keeps its height")
	assert_true(ground.heights.is_empty(), "the ground road is not touched")
	return true


func test_a_ramp_split_over_two_ways_keeps_one_surface_at_the_joint() -> bool:
	var ground := _road(1, _line(Vector2.ZERO, Vector2(0.0, -1.0), 200.0), 10.0)
	var dir := _ramp_dir()
	var foot := _road(2, _line(Vector2.ZERO, dir, 30.0), 7.0, _climb(30.0))
	var rest := _road(3, _line(dir * 30.0, dir, 170.0), 7.0, _climb(170.0, 30.0))
	var roads: Array[Road] = [ground, foot, rest]
	ForkHeights.apply(roads)
	assert_near(foot.height_along(30.0), rest.height_along(0.0), 0.02, "the two ways meet at one height (%.2f, %.2f)" % [foot.height_along(30.0), rest.height_along(0.0)])
	assert_true(rest.height_along(15.0) < 0.6, "the second way is still held down inside the overlap (%.2f m)" % rest.height_along(15.0))
	assert_near(rest.height_along(170.0), 6.0, 1e-4, "and reaches the deck")
	return true


func test_a_deck_mapped_beside_a_road_for_long_is_left_alone() -> bool:
	# A flyover whose carriageway overlaps the ground road for more than MAX_RUN: two roads mapped
	# side by side, not a fork (the deck is over the road there).
	var ground := _road(1, _line(Vector2.ZERO, Vector2(0.0, -1.0), 300.0), 15.0)
	var bend := Vector2(sin(deg_to_rad(2.0)), -cos(deg_to_rad(2.0)))
	var deck := _road(2, _line(Vector2.ZERO, bend, 300.0), 15.0, _climb(300.0))
	var roads: Array[Road] = [ground, deck]
	var was := deck.heights.duplicate()
	assert_eq(ForkHeights.apply(roads), 0, "nothing changed")
	assert_eq(deck.heights, was, "the deck keeps its heights")
	return true


func test_off_leaves_the_heights_as_read() -> bool:
	var ground := _road(1, _line(Vector2.ZERO, Vector2(0.0, -1.0), 200.0), 10.0)
	var ramp := _road(2, _line(Vector2.ZERO, _ramp_dir(), 200.0), 7.0, _climb(200.0))
	var roads: Array[Road] = [ground, ramp]
	var was := ramp.heights.duplicate()
	ForkHeights.enabled = false
	var changed := ForkHeights.apply(roads)
	ForkHeights.enabled = true
	assert_eq(changed, 0, "off: nothing changed")
	assert_eq(ramp.heights, was, "off: heights as read")
	return true
