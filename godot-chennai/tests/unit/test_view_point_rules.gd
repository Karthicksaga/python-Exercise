extends TestCase
## Kurinji Hill's view (G-895): the haze opens as the road climbs.


func test_the_view_opens_with_height_on_the_hill() -> bool:
	assert_eq(ViewPointRules.reach(0.0, 5000.0, 337.0), 1.0, "streets keep the usual haze")
	var foot := ViewPointRules.reach(0.0, -10.0, 337.0)
	assert_true(absf(foot - ViewPointRules.NEAR) < 0.001, "a little clearer at the foot")
	var half := ViewPointRules.reach(170.0, -10.0, 337.0)
	var top := ViewPointRules.reach(337.0, -10.0, 337.0)
	assert_true(foot < half and half < top, "opens as the road climbs")
	assert_true(absf(top - ViewPointRules.TOP) < 0.001, "widest at the view point")
	assert_eq(ViewPointRules.reach(900.0, -10.0, 337.0), top, "no further above the top")
	return true


func test_the_reach_fades_off_the_hill() -> bool:
	var edge := ViewPointRules.reach(0.0, 0.0, 337.0)
	var mid := ViewPointRules.reach(0.0, ViewPointRules.FADE * 0.5, 337.0)
	assert_true(edge > mid and mid > 1.0, "fades smoothly")
	assert_eq(ViewPointRules.reach(0.0, -1.0, 0.0), ViewPointRules.NEAR, "flat data is safe")
	return true
