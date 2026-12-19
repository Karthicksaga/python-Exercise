extends TestCase
## The monsoon flood, feature 1 (G-1430): the stages follow the rain and drain back, the water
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


# Feature 2 (G-1431): vehicles and walking in the water.

func test_water_slows_vehicles_more_the_deeper_it_is() -> bool:
	var w := VehicleWading.new()
	assert_near(w.top_speed(&"car", 0.0), 1.0, 0.0001, "dry road: full speed")
	var shallow := w.top_speed(&"car", 0.1)
	var deeper := w.top_speed(&"car", 0.35)
	assert_true(shallow < 1.0 and deeper < shallow, "slower the deeper (%.2f, %.2f)" % [shallow, deeper])
	assert_true(deeper >= VehicleWading.SLOW_AT_LIMIT, "never below the floor while running")
	assert_true(VehicleWading.grip(0.5) < VehicleWading.grip(0.1), "less grip in deep water")
	assert_true(VehicleWading.engine_depth(&"bus") > VehicleWading.engine_depth(&"car") and VehicleWading.engine_depth(&"car") > VehicleWading.engine_depth(&"bike"), "a bus wades deepest, a bike least")
	return true


func test_deep_water_floods_the_engine_until_the_water_goes() -> bool:
	var w := VehicleWading.new()
	assert_eq(w.step(&"car", 0.3, 0.1, true), VehicleWading.Event.NONE, "knee water: still running")
	assert_eq(w.step(&"car", 0.5, 0.1, true), VehicleWading.Event.FLOODED, "past the bumper: flooded")
	assert_near(w.top_speed(&"car", 0.5), 0.0, 0.0001, "a flooded engine does not drive")
	assert_eq(w.step(&"car", 0.2, 0.1, true), VehicleWading.Event.NONE, "shallower water: still flooded")
	assert_near(w.top_speed(&"car", 0.2), 0.0, 0.0001, "still no drive")
	assert_eq(w.step(&"car", 0.0, 0.1, true), VehicleWading.Event.RESTARTED, "dry: starts again")
	var bus := VehicleWading.new()
	assert_eq(bus.step(&"bus", 0.7, 0.1, true), VehicleWading.Event.NONE, "a bus drives through waist-deep water")
	assert_true(bus.top_speed(&"bus", 0.7) > 0.0, "and keeps moving")
	return true


func test_traffic_slows_in_water_and_stops_over_its_engine() -> bool:
	assert_near(FloodLayer.traffic_share(&"car", 0.0), 1.0, 0.0001, "dry: full speed")
	assert_near(FloodLayer.traffic_share(&"person", 1.5), 1.0, 0.0001, "people are not traffic vehicles")
	var knee := FloodLayer.traffic_share(&"car", 0.2)
	assert_true(knee < 1.0 and knee > 0.0, "a car in shallow water slows (%.2f)" % knee)
	assert_near(FloodLayer.traffic_share(&"car", VehicleWading.engine_depth(&"car")), 0.0, 0.0001, "over a car's engine: stopped")
	assert_near(FloodLayer.traffic_share(&"bike", 0.35), 0.0, 0.0001, "a bike stops in knee-deep water")
	assert_true(FloodLayer.traffic_share(&"bus", 0.6) > 0.0, "a bus keeps going in waist-deep water")
	return true


func test_bikes_stall_in_knee_deep_water_and_cars_do_not() -> bool:
	var bike := VehicleWading.new()
	bike.rng.seed = 7
	var stalled_after := -1.0
	var t := 0.0
	while t < 120.0 and stalled_after < 0.0:
		if bike.step(&"bike", 0.2, 0.1, true) == VehicleWading.Event.STALLED:
			stalled_after = t
		t += 0.1
	assert_true(stalled_after >= 0.0, "a bike stalls sooner or later in knee water")
	assert_near(bike.top_speed(&"bike", 0.2), VehicleWading.PUSH_TOP, 0.0001, "stalled: only pushed")
	assert_eq(bike.step(&"bike", 0.0, 0.1, true), VehicleWading.Event.RESTARTED, "dry ground: starts again")
	var parked := VehicleWading.new()
	for i in 2000:
		parked.step(&"bike", 0.2, 0.1, false)
	assert_eq(parked.state, VehicleWading.State.RUNNING, "standing still does not stall it")
	var car := VehicleWading.new()
	for i in 2000:
		car.step(&"car", 0.3, 0.1, true)
	assert_eq(car.state, VehicleWading.State.RUNNING, "a car does not stall short of flooding")
	return true


func test_wading_slows_walking() -> bool:
	assert_near(FloodGround.walk_scale(0.0), 1.0, 0.0001, "dry")
	assert_near(FloodGround.walk_scale(0.5), 0.6, 0.0001, "knee-deep")
	assert_near(FloodGround.walk_scale(1.0), 0.3, 0.0001, "waist-deep")
	assert_near(FloodGround.walk_scale(2.0), 0.15, 0.0001, "chest-deep and over")
	var prev := 2.0
	for i in 30:
		var s := FloodGround.walk_scale(i * 0.05)
		assert_true(s <= prev, "never faster deeper")
		prev = s
	var body := PlayerController.new()
	body.wade_scale = 0.3
	var input := PlayerInput.new()
	input.move = Vector2(0, -1)
	root.add_child(body)
	for i in 60:
		body.step(input, 1.0 / 60.0)
	assert_true(body.speed <= PlayerController.RUN_SPEED * 0.3 + 0.01, "the player runs at most a third as fast waist-deep (%.2f)" % body.speed)
	return true


func test_subway_water_counts_on_covered_roads_only() -> bool:
	var tunnel := Road.new()
	tunnel.kind = &"primary"
	tunnel.tunnel = true
	tunnel.width = 8.0
	tunnel.points = PackedVector2Array([Vector2(0, 0), Vector2(0, 100)])
	var water := FloodWater.new()
	water.tunnel_segments = FloodWater.tunnel_list([tunnel])
	assert_true(water.in_subway(Vector2(2, 50)), "inside the subway")
	assert_false(water.in_subway(Vector2(10, 50)), "beside it")
	water.free()
	return true


# Feature 3 (G-1432): rescue and the flood's phone messages.

func test_rescue_needs_a_high_vehicle_and_a_stop() -> bool:
	var r := FloodRescue.new()
	assert_true(r.add_site("Saidapet", Vector2(0, 0), 3), "a call opens")
	assert_false(r.add_site("Saidapet", Vector2(5, 0), 2), "the same call opens once")
	r.set_camps(PackedVector2Array([Vector2(1000, 0), Vector2(-3000, 0)]))
	assert_eq(FloodRescue.seats(&"car"), 0, "a car is too low to rescue")
	assert_eq(r.step(Vector2(2, 0), 0.0, FloodRescue.seats(&"car")), {}, "nothing in a car")
	assert_eq(r.step(Vector2(2, 0), 8.0, 4), {}, "nothing while driving past")
	assert_eq(r.step(Vector2(50, 0), 0.0, 4), {}, "nothing from too far")
	var t := r.target(Vector2(500, 0), 4)
	assert_eq(str(t["kind"]), "sos", "the marker leads to the call")
	var ev := r.step(Vector2(2, 0), 0.5, 4)
	assert_eq(str(ev.get("type", "")), "picked", "stopped beside it in a high vehicle: picked up")
	assert_eq(r.onboard, 3, "all three aboard")
	assert_eq(r.sites.size(), 0, "the call is answered")
	t = r.target(Vector2(0, 0), 4)
	assert_eq(str(t["kind"]), "camp", "then the marker leads to a camp")
	assert_eq(t["position"], Vector2(1000, 0), "the nearest camp")
	ev = r.step(Vector2(1005, 0), 0.0, 4)
	assert_eq(str(ev.get("type", "")), "saved", "dropped at the camp")
	assert_eq(int(ev["reward"]), 3 * FloodRescue.REWARD, "paid for each person")
	assert_eq(r.saved, 3, "three saved")
	assert_eq(r.target(Vector2.ZERO, 4), {}, "nothing left to do")
	return true


func test_rescue_seats_limit_each_trip() -> bool:
	var r := FloodRescue.new()
	r.add_site("A", Vector2.ZERO, 3)
	r.add_site("B", Vector2(5, 0), 3)
	r.set_camps(PackedVector2Array([Vector2(900, 0)]))
	r.step(Vector2.ZERO, 0.0, 4)
	r.step(Vector2(5, 0), 0.0, 4)
	assert_eq(r.onboard, 4, "an SUV takes four")
	assert_eq(r.waiting(), 2, "two still waiting")
	assert_eq(str(r.target(Vector2.ZERO, 4)["kind"]), "camp", "full: off to the camp first")
	r.close_sites()
	assert_eq(r.waiting(), 0, "the water went down: the calls end")
	assert_eq(str(r.target(Vector2.ZERO, 4)["kind"]), "camp", "people aboard still go to the camp")
	return true


func test_flood_layer_opens_calls_and_phone_messages() -> bool:
	var layer := FloodLayer.new()
	layer.settings_path = "user://test_flood_layer.cfg"
	root.add_child(layer)
	var low := Place.new()
	low.name = "Saidapet"
	low.position = Vector2(100, 0)
	var high := Place.new()
	high.name = "Guindy"
	high.position = Vector2(2000, 0)
	var middle := Place.new()
	middle.name = "Mylapore"
	middle.position = Vector2(0, 900)
	layer.ground.add_places([low, high, middle])
	assert_eq(layer.open_calls(Vector2.ZERO), 1, "one low area calls")
	assert_eq(layer.rescue.camps.size(), 1, "one camp on high ground")
	assert_eq(layer.phone_unread(), 1, "a phone message for the call")
	layer.cycle.stage_changed.emit(FloodCycle.Stage.KNEE, true)
	assert_eq(layer.phone_unread(), 2, "and one for a rising stage")
	assert_contains(str(layer.phone_rows()[0]["detail"]), Tr.t("flood.stage.3").split("\n")[0], "newest first")
	layer.mark_phone_read()
	assert_eq(layer.phone_unread(), 0, "read")
	layer.cycle.stage_changed.emit(FloodCycle.Stage.SUBWAYS, false)
	assert_eq(layer.rescue.sites.size(), 0, "calls end when the water drops below the rivers' stage")
	assert_eq(layer.phone_unread(), 0, "no message for a falling stage")
	return true


# Feature 4 (G-1433): the roads after the flood.

func test_the_calendar_starts_in_the_monsoon_and_counts_days() -> bool:
	var c := MonsoonCalendar.new()
	assert_eq([c.month(), c.day_of_month()], [11, 1], "a new game starts on 1 November")
	assert_true(c.in_season(), "November is the monsoon")
	c.follow(23.5)
	assert_false(c.follow(23.9), "no day passes before midnight")
	assert_true(c.follow(0.2), "midnight: a day passes")
	assert_eq(c.day_of_month(), 2, "2 November")
	c.days = 61
	assert_eq([c.month(), c.day_of_month()], [1, 1], "1 January")
	assert_false(c.in_season(), "the monsoon is over in January")
	return true


func test_damage_follows_the_deepest_water_and_mends_over_days() -> bool:
	var g := FloodGround.new({"default_lift": 1.4, "lifts": {}})
	g.add_point(Vector2.ZERO, 0.0)
	g.add_point(Vector2(5000, 0), 2.6)
	var d := RoadDamage.new()
	assert_false(d.follow(0.2, true, 0.0, true), "still flooding")
	assert_false(d.follow(1.1, true, 0.1, true), "the water peaks")
	assert_near(d.damage_at(Vector2.ZERO, g, 0.2), 0.0, 0.0001, "no damage while the water stands")
	assert_true(d.follow(-0.3, false, 0.5, true), "drained: the damage starts")
	assert_false(d.follow(-0.3, false, 0.6, true), "it starts once")
	assert_near(d.damage_at(Vector2.ZERO, g, 0.5), 1.0, 0.0001, "worst where it was deepest")
	assert_near(d.damage_at(Vector2(5000, 0), g, 0.5), 0.0, 0.0001, "none on high ground")
	assert_near(d.damage_at(Vector2.ZERO, g, 0.5 + RoadDamage.REPAIR_DAYS / 2.0), 0.5, 0.0001, "half mended halfway")
	assert_near(d.damage_at(Vector2.ZERO, g, 0.5 + RoadDamage.REPAIR_DAYS), 0.0, 0.0001, "mended in the monsoon's days")
	var off := RoadDamage.new()
	off.follow(1.1, true, 0.0, false)
	off.follow(-0.3, false, 0.0, false)
	assert_near(off.strength(RoadDamage.OFF_SEASON_DAYS), 0.0, 0.0001, "mended sooner out of the monsoon")
	var shallow := RoadDamage.new()
	shallow.follow(0.1, true, 0.0, true)
	shallow.follow(-0.3, false, 0.0, true)
	assert_near(shallow.damage_at(Vector2.ZERO, g, 0.0), 0.0, 0.0001, "ankle water does no damage")
	return true


func test_damaged_roads_slow_and_shake_vehicles_on_the_carriageway() -> bool:
	var base := {"top_speed": 1.0, "grip": 1.0, "bump": 0.0, "on_road": true}
	var f := RoadDamage.feel(base, 1.0)
	assert_true(float(f["top_speed"]) < 0.7 and float(f["grip"]) < 0.9 and float(f["bump"]) > 0.05, "full damage: slower, less grip, bumpy")
	assert_eq(RoadDamage.feel(base, 0.0), base, "no damage: the road as it is")
	var off := {"top_speed": 0.8, "on_road": false}
	assert_eq(RoadDamage.feel(off, 1.0), off, "off the carriageway: not touched")
	return true


func test_holes_follow_the_damage_and_stay_put() -> bool:
	var road := Road.new()
	road.id = 42
	road.kind = &"primary"
	road.width = 10.0
	road.points = PackedVector2Array([Vector2(0, 0), Vector2(0, 400)])
	var bridge := Road.new()
	bridge.kind = &"primary"
	bridge.bridge = true
	bridge.points = PackedVector2Array([Vector2(20, 0), Vector2(20, 400)])
	var full := func(_p: Vector2) -> float: return 1.0
	var half := func(_p: Vector2) -> float: return 0.4
	var none := func(_p: Vector2) -> float: return 0.0
	var a := RoadDamage.spots([road, bridge], full, Vector2(0, 200), 300.0)
	var b := RoadDamage.spots([road, bridge], full, Vector2(0, 200), 300.0)
	assert_true(a.size() > 20, "a badly damaged road gets many holes (%d)" % a.size())
	assert_eq(a, b, "the same holes every time")
	assert_true(RoadDamage.spots([road], half, Vector2(0, 200), 300.0).size() < a.size(), "fewer where the damage is lighter")
	assert_eq(RoadDamage.spots([road], none, Vector2(0, 200), 300.0).size(), 0, "none on a mended road")
	for s in a:
		assert_true(absf(s.x) <= 5.0, "on the carriageway, not the bridge")
	return true
