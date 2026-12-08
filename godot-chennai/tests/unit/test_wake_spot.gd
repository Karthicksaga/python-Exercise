extends TestCase
## `WakeSpot` (decision G-1351): a wake spot inside a footprint, or one with no way out, is refused.


func _house(x0: float, z0: float, x1: float, z1: float) -> Building:
	var b := Building.new()
	b.outline = PackedVector2Array([Vector2(x0, z0), Vector2(x1, z0), Vector2(x1, z1), Vector2(x0, z1)])
	b.height = 6.0
	return b


## A "road": everything at z >= 30.
func _arrived(p: Vector2) -> bool:
	return p.y >= 30.0


func _stands(_p: Vector2) -> bool:
	return true


func _free(_p: Vector2) -> bool:
	return false


func test_a_point_inside_a_building_is_moved_out_of_it() -> bool:
	var buildings: Array[Building] = [_house(-5.0, -5.0, 5.0, 5.0)]
	var boxes := StreetFurniture.building_boxes(buildings)
	assert_true(WakeSpot.in_building(buildings, boxes, Vector2.ZERO), "the point is in the house")
	var found := WakeSpot.find(Vector2.ZERO, buildings, _stands, _free, Vector2(0.0, 30.0), _arrived)
	assert_true(found.is_finite(), "a spot")
	assert_false(WakeSpot.in_building(buildings, boxes, found), "outside the house (%s)" % found)
	return true


func test_a_boxed_in_spot_is_refused() -> bool:
	# Four blocks round an empty courtyard, with no gap.
	var buildings: Array[Building] = [_house(-10.0, -10.0, 10.0, -6.0), _house(-10.0, 6.0, 10.0, 10.0), _house(-10.0, -6.0, -6.0, 6.0), _house(6.0, -6.0, 10.0, 6.0)]
	var boxes := StreetFurniture.building_boxes(buildings)
	assert_false(WakeSpot.in_building(buildings, boxes, Vector2.ZERO), "the courtyard is not a building")
	var walk := func(p: Vector2) -> bool: return WakeSpot.in_building(buildings, boxes, p)
	assert_false(WakeSpot.way_out(Vector2.ZERO, Vector2(0.0, 30.0), walk, _arrived), "no way out of it")
	var found := WakeSpot.find(Vector2.ZERO, buildings, _stands, _free, Vector2(0.0, 30.0), _arrived)
	assert_true(found.is_finite() and (absf(found.x) > 10.0 or absf(found.y) > 10.0), "put down outside the block (%s)" % found)
	return true


func test_a_gate_in_the_wall_is_a_way_out() -> bool:
	# The same courtyard with a gap in the side away from the road: the walk goes round.
	var buildings: Array[Building] = [_house(-10.0, -10.0, -2.0, -6.0), _house(2.0, -10.0, 10.0, -6.0), _house(-10.0, 6.0, 10.0, 10.0), _house(-10.0, -6.0, -6.0, 6.0), _house(6.0, -6.0, 10.0, 6.0)]
	var found := WakeSpot.find(Vector2.ZERO, buildings, _stands, _free, Vector2(0.0, 30.0), _arrived)
	assert_vec_near(found, Vector2.ZERO, 0.01, "the courtyard itself will do")
	return true


func test_a_part_high_overhead_encloses_nobody() -> bool:
	var canopy := _house(-5.0, -5.0, 5.0, 5.0)
	canopy.min_height = 4.0
	var all: Array[Building] = [canopy]
	assert_eq(WakeSpot.standing(all).size(), 0, "a canopy is not a footprint to stay out of")
	return true
