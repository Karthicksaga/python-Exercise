extends TestCase
## The turn strip's route readout (G-608, and its distance-left line since the centre route card
## went, owner 28 Nov 2026): how far is left along the route, not in a straight line.

const L_ROUTE := [Vector2(0, 0), Vector2(100, 0), Vector2(100, 300)]


func test_remaining_is_measured_along_the_route() -> bool:
	var poly := PackedVector2Array(L_ROUTE)
	assert_true(absf(NextTurn.remaining(poly, Vector2(0, 0)) - 400.0) < 0.01, "the whole route from its start")
	assert_true(absf(NextTurn.remaining(poly, Vector2(50, 3)) - 350.0) < 0.01, "halfway down the first leg, beside the line")
	# Straight-line distance from here to the end is about 304 m; along the route it is 350 m.
	assert_true(NextTurn.remaining(poly, Vector2(50, 0)) > Vector2(50, 0).distance_to(Vector2(100, 300)) + 40.0, "longer than the straight line round a corner")
	return true


func test_remaining_is_zero_at_and_past_the_end() -> bool:
	var poly := PackedVector2Array(L_ROUTE)
	assert_true(NextTurn.remaining(poly, Vector2(100, 300)) < 0.01, "nothing left at the end")
	assert_true(NextTurn.remaining(poly, Vector2(100, 340)) < 0.01, "never negative past the end")
	return true
