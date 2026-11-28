extends TestCase
## `SandWalk` (G-556): the beach animals only go where the map has sand, and they wander, rest,
## and keep away from the player.


func test_the_marina_has_sand_points_and_none_are_in_the_sea() -> bool:
	var kit := CityTestKit.regional_kit()
	# The Marina's sand by Chepauk (a beach stall row stands there, data/places/sites.json).
	var points := SandWalk.sand_points(kit.source, Vector2(7975.0, 2590.0))
	var ok := assert_true(points.size() >= 40, "sand points on the Marina (%d)" % points.size())
	var sea := kit.source.get_sea()
	var wet := 0
	for p in points:
		if sea != null and StreetFurniture.point_in_polygon(p, sea.outline):
			wet += 1
	ok = assert_eq(wet, 0, "no point is in the sea") and ok
	# Far inland there is no sand.
	ok = assert_eq(SandWalk.sand_points(kit.source, Vector2(40.0, 60.0)).size(), 0, "no sand at Anna Nagar") and ok
	return ok


func test_a_dog_wanders_between_sand_points_rests_and_keeps_off_the_player() -> bool:
	var points := PackedVector2Array()
	for x in range(0, 41, 4):
		for z in range(0, 41, 4):
			points.append(Vector2(x, z))
	var dog := SandWalk.Wanderer.make(Vector2(20, 20), 7, 1.0, 2.8, 0.3)
	var player := Vector2(10, 10)
	var walked := 0.0
	var rested := 0
	var trotted := 0
	var worst := 0.0
	var last := dog.at
	for i in 60 * 120:
		dog.step(1.0 / 60.0, points, player, 3.0)
		walked += dog.at.distance_to(last)
		last = dog.at
		if dog.speed == 0.0:
			rested += 1
		if dog.speed > 2.0:
			trotted += 1
		var nearest := INF
		for p in points:
			nearest = minf(nearest, p.distance_to(dog.at))
		worst = maxf(worst, nearest)
		if dog.speed == 0.0 and dog.rest > 0.0:
			# Where it stands still, it is not on the player.
			if dog.at.distance_to(player) < 0.5:
				return assert_true(false, "the dog stopped on the player")
	var ok := assert_true(walked > 30.0, "the dog walks about (%.0f m in 2 minutes)" % walked)
	ok = assert_true(rested > 600 and rested < 60 * 110, "and rests between walks (%d of %d frames)" % [rested, 60 * 120]) and ok
	ok = assert_true(trotted > 0, "sometimes it trots") and ok
	ok = assert_true(worst < 3.0, "it stays among the sand points (%.2f m at most from one)" % worst) and ok
	return ok
