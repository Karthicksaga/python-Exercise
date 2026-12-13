extends TestCase
## The theft pull with both bodies (12 Dec 2026, `tools/blender/author_carjack.py`): the hero on
## `player_pull_*` and a street person on `driver_pulled_*`, placed as `pull_paths.json` says. While the
## grip is full the hero's palms are on the driver's collar and upper arm (the game's grip on top of
## the clip), and none of his limbs but his arms goes into the driver (`PullPairCheck`). The bus pull
## through the driver's right-hand door and the bike pulls are not clean yet (elbows over the
## shoulder, the rider's forearm in the hero's hip): see the character matrix.

const PULLS: Array[String] = ["driver_pulled_l", "driver_pulled_r", "driver_pulled_bus_l"]


func test_the_hero_holds_the_driver_and_stays_out_of_him() -> bool:
	if not check(PullPairCheck.layout().has("pulls"), "the pull layout is there"):
		return true
	var cast := PlayerCast.load_cast()
	var hero := HumanFigure.new()
	root.add_child(hero)
	check(await hero.load_model(cast.choices[0].path, cast.choices[0].height) == "", "the hero loads")
	var driver := HumanFigure.new()
	root.add_child(driver)
	var id := "auto-driver"
	var path := ""
	var height := 0.0
	for c in cast.choices:
		if c.id == id:
			path = c.path
			height = c.height
	check(await driver.load_model(path, height) == "", "the driver loads")
	for k in 600:
		if hero.has_action(&"player_pull_l") and driver.has_action(&"car_enter_r"):
			break
		await wait_frames(1)
	await driver.load_moves(MoveClips.PULLED)
	for pull in PULLS:
		var out := PullPairCheck.run(hero, driver, pull)
		check(str(out["why"]) == "", "%s: %s" % [pull, out["why"]])
	hero.queue_free()
	driver.queue_free()
	return true
