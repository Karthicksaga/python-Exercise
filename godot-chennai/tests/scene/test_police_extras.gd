extends TestCase
## The helicopter and the motorbikes in the police wiring (G-1500, G-1501), without the city or the
## models: the helicopter comes at five stars and sees for the police; bikes come at three, the first
## from ahead of a moving player, never more than the level and the phone's cap; the police standing
## down (title, pause to the title, knock-out, arrest, NEW GAME all call `PoliceWiring.clear`) takes
## both away at once. Game time: stepped 1/30 s.

const STEP := 1.0 / 30.0


func _setup(preset: int = QualitySettings.HIGH) -> PoliceExtras:
	var p := PoliceWiring.make(Combat.new(CombatWorld.new()))
	p.load_models = false
	root.add_child(p)
	var x := PoliceExtras.make(p.combat, p)
	root.add_child(x)
	var err: String = await x.prepare(root, null, false, null, null, null)
	check(err == "", "prepared (%s)" % err)
	x.bikes.preset = preset
	return x


## The player driving north at 15 m/s in open ground.
func _me(t: float) -> Dictionary:
	return {"x": 0.0, "z": -15.0 * t, "speed": 15.0, "vx": 0.0, "vz": -15.0, "on_foot": false, "vehicle_id": "car", "vehicle_kind": "car", "half_length": 2.0, "impact": 0.0, "allowed_kinds": []}


func _run(x: PoliceExtras, stars: int, seconds: float, t0: float = 0.0) -> float:
	var t := t0
	for i in int(seconds / STEP):
		t += STEP
		if x.police.wanted.stars < stars:
			x.police.set_stars(stars)
		var me := _me(t)
		x.police.step(STEP, me)
		x.step(STEP, me, Vector3(float(me["x"]), 0.0, float(me["z"])), null)
		x.police.combat.health = Combat.PLAYER_MAX_HEALTH
	return t


func test_helicopter_at_five_only_and_gone_when_the_police_stand_down() -> bool:
	var x: PoliceExtras = await _setup()
	_run(x, 4, 10.0)
	assert_true(not x.air.air.active(), "no helicopter at four stars")
	var t := _run(x, 5, 30.0, 10.0)
	assert_true(x.air.air.active(), "the helicopter comes at five")
	assert_true(x.usec_max < 4000, "the units' step is cheap (%d us at most)" % x.usec_max)
	x.police.clear()
	assert_true(not x.air.air.active(), "standing down takes the helicopter away at once")
	assert_eq(x.bikes.bikes().size(), 0, "and every bike")
	_run(x, 0, 2.0, t)
	assert_true(not x.air.air.active(), "it does not come back without five stars")
	return true


func test_the_helicopter_sees_for_the_police() -> bool:
	var x: PoliceExtras = await _setup()
	_run(x, 5, 45.0)
	assert_true(x.air.sees_player(), "the searchlight on the player in the open")
	assert_true(x.police.extra_sight.is_valid() and bool(x.police.extra_sight.call(Vector2(0.0, -15.0 * 45.0))), "the police see through it")
	return true


func test_bikes_from_three_stars_first_from_ahead_within_the_cap() -> bool:
	QualitySettings.shared().hold_preset(QualitySettings.HIGH)
	var x: PoliceExtras = await _setup(QualitySettings.HIGH)
	_run(x, 2, 10.0)
	assert_eq(x.bikes.dispatched, 0, "no bikes below three stars")
	var t := _run(x, 3, 2.0, 10.0)
	assert_eq(x.bikes.dispatched, 1, "a bike at three")
	assert_eq(x.bikes.dispatched_sectors[PoliceBikes.AHEAD], 1, "the first comes from ahead of the player")
	var most := 0
	for i in int(40.0 / STEP):
		t = _run(x, 5, STEP, t)
		most = maxi(most, x.bikes.bikes().size())
	assert_true(most >= 2 and most <= 3, "up to three at five stars on High (most %d)" % most)
	var behind_share := float(x.bikes.dispatched_sectors[PoliceBikes.BEHIND]) / float(maxi(1, x.bikes.dispatched))
	assert_true(behind_share < 0.5, "most bikes do not come from behind (%s)" % [x.bikes.dispatched_sectors])
	QualitySettings.shared().release_hold()
	return true


func test_a_low_phone_gets_one_bike() -> bool:
	# The bikes follow the game's quality level each step: held at Low for this test.
	QualitySettings.shared().hold_preset(QualitySettings.LOW)
	var x: PoliceExtras = await _setup(QualitySettings.LOW)
	var most := 0
	var t := 0.0
	for i in int(40.0 / STEP):
		t = _run(x, 5, STEP, t)
		most = maxi(most, x.bikes.bikes().size())
	QualitySettings.shared().release_hold()
	assert_eq(most, 1, "one bike at most on Low")
	return true


## A street north of the player: one-way away from them (back only round a 700 m loop) on the left,
## two-way to them on the right. Bikes start only where the road brings them (G-1501).
func test_no_bike_starts_down_a_long_one_way_detour() -> bool:
	var away := Road.new()
	away.id = 1
	away.kind = &"residential"
	away.width = 8.0
	away.oneway = true
	away.points = PackedVector2Array([Vector2(-10, -30), Vector2(-10, -100), Vector2(-10, -140), Vector2(-10, -400), Vector2(0, -400), Vector2(0, -30), Vector2(-10, -30)])
	var near := Road.new()
	near.id = 2
	near.kind = &"residential"
	near.width = 8.0
	near.points = PackedVector2Array([Vector2(0, -30), Vector2(0, 0), Vector2(100, 0), Vector2(130, 0)])
	var roads: Array[Road] = [away, near]
	var graph := RoadGraph.build(roads, AiArea.vehicle_road)
	var x: PoliceExtras = await _setup()
	x.bikes.graph_source = func() -> RoadGraph: return graph
	var me := {"x": 0.0, "z": 0.0, "speed": 0.0, "vx": 0.0, "vz": 0.0, "on_foot": true}
	for i in int(30.0 / STEP):
		x.bikes.step(STEP, 3, me, 8)
		if x.bikes.dispatched > 0:
			break
	assert_eq(x.bikes.dispatched, 1, "a bike comes")
	var bike := x.bikes.bikes()[0]
	assert_true(float(bike["x"]) > 50.0, "from the two-way street, not down the one-way (%s)" % [bike])
	var nearest := INF
	for i in int(20.0 / STEP):
		x.bikes.step(STEP, 3, me, 8)
		if not x.bikes.bikes().is_empty():
			var b := x.bikes.bikes()[0]
			nearest = minf(nearest, Vector2(float(b["x"]), float(b["z"])).length())
	assert_true(nearest < PoliceBikes.DISMOUNT_WITHIN, "and it reaches the player (%.1f m)" % nearest)
	return true


func test_bikes_stand_down_below_three_stars() -> bool:
	var x: PoliceExtras = await _setup()
	var t := _run(x, 5, 20.0)
	assert_true(x.bikes.bikes().size() > 0, "bikes out at five")
	x.police.wanted.clear()
	var went := false
	for i in int(30.0 / STEP):
		t = _run(x, 0, STEP, t)
		for b in x.bikes.bikes():
			check(StringName(b["state"]) == &"down", "every bike stands down")
		if x.bikes.bikes().is_empty():
			went = true
			break
	assert_true(went, "and goes")
	return true
