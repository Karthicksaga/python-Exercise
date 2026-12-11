extends TestCase
## The starts of a new game (owner, 10 Dec 2026): the original and up to nine more in the core.


func test_there_are_eight_to_ten_starts_the_original_first_all_apart() -> bool:
	var source := RegionalWorldSource.new()
	if source.open_index() != "":
		return check(false, "the regional world opens")
	var original := CityWorld.SPAWN_NEAR
	var list := StartPlaces.all(source, original)
	check(list.size() >= 8 and list.size() <= StartPlaces.MAX_STARTS, "8 to 10 starts (%d)" % list.size())
	assert_eq(list[0], original, "the original start is first")
	var bounds := source.get_bounds()
	for i in list.size():
		check(bounds.has_point(list[i]), "start %d is inside the world" % i)
		for j in range(i + 1, list.size()):
			check(list[i].distance_to(list[j]) > 1000.0, "starts %d and %d are apart" % [i, j])
	return true


func test_a_pick_is_one_of_the_starts_and_varies_with_the_seed() -> bool:
	var source := RegionalWorldSource.new()
	if source.open_index() != "":
		return check(false, "the regional world opens")
	var list := StartPlaces.all(source, CityWorld.SPAWN_NEAR)
	var seen: Dictionary[int, bool] = {}
	for seed_value in 40:
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_value
		var p := StartPlaces.choose(source, CityWorld.SPAWN_NEAR, rng)
		var at := list.find(p)
		check(at >= 0, "a pick is a start")
		seen[at] = true
	check(seen.size() >= 5, "40 seeds visit at least 5 starts (%d)" % seen.size())
	return true
