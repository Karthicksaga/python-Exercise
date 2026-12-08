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


func test_remaining_polyline_trims_traveled_path_like_google_maps() -> bool:
	var poly := PackedVector2Array(L_ROUTE)
	var before := NextTurn.remaining_polyline(poly, Vector2(50, 0), 0.0)
	assert_eq(before.size(), 3, "starts at snapped mid-point and keeps remaining corners + end")
	assert_vec_near(before[0], Vector2(50, 0), 0.01, "traveled start (0,0) behind player is removed")
	assert_vec_near(before[before.size() - 1], Vector2(100, 300), 0.01, "destination preserved")

	# After rounding the right-angle corner: corner (0,0) and first leg are gone cleanly
	var after_turn := NextTurn.remaining_polyline(poly, Vector2(100, 120), 50.0)
	assert_eq(after_turn.size(), 2, "only final straight leg remains after turning")
	assert_vec_near(after_turn[0], Vector2(100, 120), 0.01, "starts at player progress along second leg")

	# Monotonic min_along prevents loop/parallel-road snap-back within 50 m
	var loop_poly := PackedVector2Array([Vector2(0, 0), Vector2(100, 0), Vector2(100, 20), Vector2(20, 20), Vector2(20, 100)])
	var prog := NextTurn.progress_along(loop_poly, Vector2(40, 20), 190.0)
	assert_true(prog >= 190.0, "monotonic progress stays on return leg (%.1f m >= 190 m)" % prog)
	return true
