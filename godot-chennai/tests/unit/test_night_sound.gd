extends TestCase
## The night storm's background (owner, 8 Dec 2026, G-1802): no beds or sourceless one-shots that
## sound like voices or noise at night or in the rain; the rain itself stays, and by day the market
## and the tea stall are as before.


func test_a_night_thunderstorm_plays_rain_and_only_a_trace_of_the_city() -> bool:
	for street: StringName in [&"market", &"station", &"street", &"lane", &"temple", &"main_road"]:
		var l := SoundProfiles.ambience_levels(22.0, 1.0, INF, 0.8, street)
		assert_eq(float(l["market"]), 0.0, "no crowd murmur (%s)" % street)
		assert_eq(float(l["tea"]), 0.0, "no bubbling tea stall (%s)" % street)
		assert_eq(float(l["crickets"]), 0.0, "no crickets in the downpour")
		assert_eq(float(l["rain"]), 1.0, "the rain stays")
		assert_true(float(l["city"]) < 0.1, "the city's hum is nearly gone (%.3f)" % float(l["city"]))
	assert_false(SoundProfiles.far_horns(1.0), "no horns from nowhere in the storm")
	return true


func test_a_dry_night_has_no_people_beds() -> bool:
	for hour: float in [20.0, 23.0, 2.0, 5.0]:
		var l := SoundProfiles.ambience_levels(hour, 0.0, INF, 0.5, &"market")
		assert_eq(float(l["market"]) + float(l["tea"]), 0.0, "nobody murmurs at %.1f" % hour)
		assert_true(float(l["city"]) > 0.0, "a dry night still hums")
	return true


func test_the_day_keeps_its_market_and_horns() -> bool:
	var l := SoundProfiles.ambience_levels(11.0, 0.0, INF, 0.8, &"market")
	assert_eq(SoundProfiles.people_level(11.0, 0.0), 1.0, "full by day")
	assert_true(float(l["market"]) > 0.5 and float(l["tea"]) > 0.0, "market and tea by day")
	assert_true(SoundProfiles.far_horns(0.0), "a far horn on a dry day")
	return true
