extends TestCase
## The monsoon flood, feature 1 (G-930): the stages follow the rain and drain back, the water
## rises slowly, the subways fill before any street, low areas flood before high ones, the zone
## names exist in the map, and the water meshes are built round the focus. Fixed steps (game time).

const DT := 1.0 / 30.0


func _run(cycle: FloodCycle, seconds: float, raining: bool) -> void:
	var steps := roundi(seconds / DT)
	for i in steps:
		cycle.advance(DT, raining)


func test_stages_follow_the_rain_and_drain_back() -> bool:
	var cycle := FloodCycle.new()
	var seen: Array[int] = []
	cycle.stage_changed.connect(func(s: int, _rising: bool) -> void: seen.append(s))
	_run(cycle, 10.0, false)
	assert_eq(cycle.stage, FloodCycle.Stage.NONE, "dry without rain")
	_run(cycle, 2.0, true)
	assert_eq(cycle.stage, FloodCycle.Stage.HEAVY_RAIN, "heavy rain first")
	_run(cycle, FloodCycle.STAGE_SECONDS * 5.0, true)
	assert_eq(cycle.stage, FloodCycle.Stage.CITY, "the city floods in the end")
	assert_eq(seen, [1, 2, 3, 4, 5], "every stage in order")
	_run(cycle, 60.0, true)
	assert_eq(cycle.stage, FloodCycle.Stage.CITY, "no stage past the city")
	_run(cycle, FloodCycle.STAGE_SECONDS * 5.0 / FloodCycle.DRAIN_RATE + 5.0, false)
	assert_eq(cycle.stage, FloodCycle.Stage.NONE, "drains when the rain stops")
	assert_eq(seen[seen.size() - 1], 0, "ends with the water going down")
	return true


func test_the_water_rises_slowly_and_reaches_the_stage_level() -> bool:
	var cycle := FloodCycle.new()
	cycle.mode = FloodCycle.Mode.PINNED
	cycle.pinned = FloodCycle.Stage.KNEE
	cycle.advance(DT, true)
	assert_true(cycle.level < FloodCycle.LEVELS[FloodCycle.Stage.KNEE] - 0.5, "not there at once")
	_run(cycle, 60.0, true)
	assert_near(cycle.level, FloodCycle.LEVELS[FloodCycle.Stage.KNEE], 0.001, "reaches the knee level")
	cycle.mode = FloodCycle.Mode.OFF
	_run(cycle, 120.0, true)
	assert_eq(cycle.stage, FloodCycle.Stage.NONE, "off: no flood even in rain")
	assert_false(cycle.wet(), "off: the water is gone")
	return true


func test_subways_fill_before_any_street() -> bool:
	var cycle := FloodCycle.new()
	var g := FloodGround.new({"default_lift": 1.4, "lifts": {}})
	g.add_point(Vector2.ZERO, 0.0)  # the lowest area there is
	cycle.mode = FloodCycle.Mode.PINNED
	cycle.pinned = FloodCycle.Stage.HEAVY_RAIN
	_run(cycle, 30.0, true)
	assert_near(cycle.subway_depth(), 0.0, 0.001, "heavy rain: subways still dry")
	cycle.pinned = FloodCycle.Stage.SUBWAYS
	_run(cycle, 30.0, true)
	assert_near(cycle.subway_depth(), FloodCycle.SUBWAY_FULL, 0.001, "subways full")
	assert_near(g.depth_at(Vector2.ZERO, cycle.level), 0.0, 0.001, "the lowest street is still dry")
	return true


func test_low_areas_flood_first_and_high_ground_stays_dry() -> bool:
	var g := FloodGround.new({"default_lift": 1.4, "lifts": {"Low": 0.0, "High": 2.6}})
	var low := Place.new()
	low.name = "Low"
	low.position = Vector2(0, 0)
	var high := Place.new()
	high.name = "High"
	high.position = Vector2(2000, 0)
	var other := Place.new()
	other.name = "Unlisted"
	other.position = Vector2(1000, 0)
	assert_eq(g.add_places([low, high, low, other]), 2, "listed places added once, unlisted left out")
	var city := FloodCycle.LEVELS[FloodCycle.Stage.CITY]
	var knee := FloodCycle.LEVELS[FloodCycle.Stage.KNEE]
	assert_near(g.depth_at(Vector2(0, 0), knee), knee, 0.001, "the low area is knee-deep at KNEE")
	assert_near(g.depth_at(Vector2(2000, 0), city), 0.0, 0.001, "high ground dry when the city floods")
	var prev := -1.0
	for x in range(0, 2001, 250):
		var lift := g.lift_at(Vector2(x, 0))
		assert_true(lift >= prev - 0.0001, "lift rises smoothly from low to high at %d m" % x)
		prev = lift
	assert_near(g.lift_at(Vector2(90000, 90000)), 1.4, 0.0001, "default far from any area")
	return true


func test_zone_names_are_areas_of_the_map() -> bool:
	var zones := FloodGround.load_zones()
	var lifts: Dictionary = zones.get("lifts", {})
	assert_true(lifts.size() >= 40, "the zones file has the areas")
	var names := {}
	for path: String in ["res://assets/world/index.json"]:
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if d is Dictionary:
			for s: Dictionary in (d as Dictionary).get("districts", []):
				names[str(s.get("name", ""))] = true
	var dir := DirAccess.open("res://world/tiles")
	if dir != null:
		for tile in dir.get_directories():
			var t: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://world/tiles/%s/tile.json" % tile))
			if t is Dictionary:
				for s: Dictionary in (t as Dictionary).get("districts", []):
					names[str(s.get("name", ""))] = true
	for key: Variant in lifts:
		assert_true(names.has(str(key)), "%s is an area of the map" % key)
	return true


func test_water_meshes_round_the_focus() -> bool:
	var g := FloodGround.new({"default_lift": 1.4, "lifts": {}})
	g.add_point(Vector2(100, 100), 0.0)
	var tunnel := Road.new()
	tunnel.kind = &"primary"
	tunnel.tunnel = true
	tunnel.width = 8.0
	tunnel.points = PackedVector2Array([Vector2(0, 0), Vector2(0, 100), Vector2(30, 160)])
	var footway := Road.new()
	footway.kind = &"footway"
	footway.tunnel = true
	footway.points = PackedVector2Array([Vector2(5, 0), Vector2(5, 50)])
	var open := Road.new()
	open.kind = &"primary"
	open.points = PackedVector2Array([Vector2(50, 0), Vector2(50, 50)])
	var source := func(_at: Vector2, _r: float) -> Array: return [tunnel, footway, open]
	var built := FloodWater.build_arrays(g, Vector2(100, 100), source)
	var n := FloodWater.HALF_CELLS * 2 + 1
	var street: Array = built["street"]
	assert_eq((street[Mesh.ARRAY_VERTEX] as PackedVector3Array).size(), n * n, "a square of vertices")
	assert_near(float(built["lowest"]), 0.0, 0.001, "lowest lift is the low point")
	var lifts: PackedVector2Array = street[Mesh.ARRAY_TEX_UV2]
	assert_near(lifts[(n * n) / 2].x, 0.0, 0.001, "centre vertex carries the low lift")
	var subways: Array = built["subways"]
	assert_eq((subways[Mesh.ARRAY_VERTEX] as PackedVector3Array).size(), 8, "two segments of the covered road only")
	assert_eq(FloodWater.subway_arrays([open, footway], Vector2.ZERO), [], "no subway water without covered roads")
	return true


func test_setting_cycles_and_saves_as_text() -> bool:
	var cycle := FloodCycle.new()
	assert_eq(cycle.setting(), "rain", "follows the rain by default")
	var order: Array[String] = []
	for i in 6:
		cycle.next_setting()
		order.append(cycle.setting())
	assert_eq(order, ["stage:2", "stage:3", "stage:4", "stage:5", "off", "rain"], "the pause menu's order")
	cycle.set_setting("stage:4")
	assert_eq(cycle.mode, FloodCycle.Mode.PINNED, "a held stage loads")
	assert_eq(cycle.pinned, FloodCycle.Stage.RIVERS, "stage 4")
	cycle.set_setting("nonsense")
	assert_eq(cycle.mode, FloodCycle.Mode.RAIN, "anything else follows the rain")
	for key: String in FloodCycle.NAME_KEYS + FloodCycle.DETAIL_KEYS + ["set.flood", "flood.alert", "flood.mode.off", "flood.mode.rain", "flood.mode.stage"]:
		assert_true(Tr.lang(key, "en") != key and Tr.lang(key, "ta") != key, "%s in both catalogs" % key)
	return true
