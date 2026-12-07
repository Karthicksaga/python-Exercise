extends TestCase
## Thendral Falls' rules (G-894): the seasonal flow and resting by the pool.


func test_the_falls_run_full_with_the_north_east_monsoon() -> bool:
	for m: int in [11, 12, 1]:
		assert_eq(FallsRules.flow_for_month(m), 1.0, "full in month %d" % m)
	assert_true(FallsRules.flow_for_month(2) < 1.0 and FallsRules.flow_for_month(10) < 1.0, "lighter either side")
	for m: int in range(3, 10):
		var f := FallsRules.flow_for_month(m)
		assert_true(f > 0.0 and FallsRules.is_trickle(f), "a thin flow, never dry, in month %d (%.2f)" % [m, f])
	assert_false(FallsRules.is_trickle(1.0), "full is not a trickle")
	return true


func test_resting_on_foot_by_the_pool_builds_calm() -> bool:
	var r := FallsRules.new()
	assert_eq(r.step(0.1, true, 30.0, 0.0), &"", "far away: nothing")
	assert_eq(r.step(0.1, true, 5.0, 0.0), &"start", "arriving on foot")
	var rested := false
	var t := 0.0
	while t < FallsRules.REST_SECONDS + 1.0:
		if r.step(0.1, true, 5.0, 0.0) == &"rested":
			rested = true
			break
		t += 0.1
	assert_true(rested, "calm reaches full standing still")
	assert_true(absf(t - FallsRules.REST_SECONDS) < 0.5, "in about %.0f s (%.1f)" % [FallsRules.REST_SECONDS, t])
	assert_eq(r.step(0.1, true, 30.0, 0.0), &"left", "walking off ends it")
	assert_eq(r.calm, 0.0, "and calm starts again next time")
	return true


func test_walking_about_holds_calm_and_a_vehicle_does_not_rest() -> bool:
	var r := FallsRules.new()
	r.step(0.1, true, 5.0, 0.0)
	for i: int in 50:
		r.step(0.1, true, 5.0, 0.0)
	var held := r.calm
	for i: int in 50:
		r.step(0.1, true, 5.0, 2.0)
	assert_eq(r.calm, held, "walking about the pool holds calm")
	var v := FallsRules.new()
	assert_eq(v.step(0.1, false, 3.0, 0.0), &"", "in a vehicle: no rest")
	assert_eq(v.state, &"away", "stays away")
	return true
