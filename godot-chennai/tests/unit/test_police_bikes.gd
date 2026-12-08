extends TestCase
## Police motorbikes' rules (G-1501): none below three stars and never past the phone's cap; new
## bikes come from the sectors least used, ahead and the sides before behind; a bike from ahead rides
## to meet the player; riders get off by a stopped player and back on when they drive away.


func test_how_many_by_stars_within_the_preset_cap() -> bool:
	for stars in 3:
		for preset in 3:
			assert_eq(PoliceBikes.wanted(stars, preset), 0, "no bikes at %d stars (preset %d)" % [stars, preset])
	assert_eq(PoliceBikes.wanted(3, QualitySettings.HIGH), 1, "one at three")
	assert_eq(PoliceBikes.wanted(5, QualitySettings.HIGH), 3, "three at five on High")
	assert_eq(PoliceBikes.wanted(5, QualitySettings.LOW), 1, "a Low phone never has more than one")
	assert_eq(PoliceBikes.wanted(4, QualitySettings.MEDIUM), 2, "two at four on Medium")
	return true


func test_a_start_needs_a_short_way_by_road() -> bool:
	assert_true(PoliceBikes.route_ok(187.0, 126.0), "a corner round a block")
	assert_true(PoliceBikes.route_ok(120.0, 60.0), "near: a block out of the way is fine")
	assert_true(not PoliceBikes.route_ok(459.0, 144.0), "a one-way detour three times as long is not (measured at the start)")
	assert_true(not PoliceBikes.route_ok(276.0, 103.0), "nor one nearly three times as long")
	return true


func test_sectors_round_the_way_of_travel() -> bool:
	var me := Vector2(10.0, 10.0)
	var north := Vector2(0.0, -1.0)
	assert_eq(PoliceBikes.sector(me, north, me + Vector2(0.0, -50.0)), PoliceBikes.AHEAD, "north of a player going north is ahead")
	assert_eq(PoliceBikes.sector(me, north, me + Vector2(0.0, 50.0)), PoliceBikes.BEHIND, "south is behind")
	assert_eq(PoliceBikes.sector(me, north, me + Vector2(50.0, 0.0)), PoliceBikes.RIGHT, "east is right")
	assert_eq(PoliceBikes.sector(me, north, me + Vector2(-50.0, 0.0)), PoliceBikes.LEFT, "west is left")
	var east := Vector2(1.0, 0.0)
	assert_eq(PoliceBikes.sector(me, east, me + Vector2(0.0, 50.0)), PoliceBikes.RIGHT, "going east, south is right")
	return true


func test_new_bikes_come_from_the_least_used_side_never_first_from_behind() -> bool:
	var used: Array[int] = [0, 0, 0, 0]
	assert_eq(PoliceBikes.pick_sector(used), PoliceBikes.AHEAD, "the first comes from ahead")
	# The chase so far: two cars behind; three bikes in turn.
	used = [0, 0, 2, 0]
	var order: Array[int] = []
	for i in 3:
		var k := PoliceBikes.pick_sector(used)
		order.append(k)
		used[k] += 1
	assert_true(not order.has(PoliceBikes.BEHIND), "with cars behind, no bike is sent from behind (%s)" % [order])
	assert_eq(order[0], PoliceBikes.AHEAD, "ahead first")
	assert_true(order.has(PoliceBikes.LEFT) and order.has(PoliceBikes.RIGHT), "then both sides (%s)" % [order])
	return true


func test_spawns_are_in_the_ring_in_the_sector_and_hidden() -> bool:
	var me := Vector2.ZERO
	var north := Vector2(0.0, -1.0)
	var cands := PackedVector2Array()
	for k in 72:
		var a := TAU * k / 72.0
		for r: float in [30.0, 100.0, 200.0]:
			cands.append(Vector2(cos(a), sin(a)) * r)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var seen_only_east := func(p: Vector2) -> bool: return p.x < 20.0
	for want: int in [PoliceBikes.AHEAD, PoliceBikes.LEFT, PoliceBikes.BEHIND]:
		var i := PoliceBikes.choose_spawn(cands, me, north, want, seen_only_east, rng)
		assert_true(i >= 0, "a spot for sector %d" % want)
		var d := cands[i].length()
		assert_true(d >= PoliceBikes.SPAWN_NEAR and d <= PoliceBikes.SPAWN_FAR, "in the ring (%.0f m)" % d)
		assert_eq(PoliceBikes.sector(me, north, cands[i]), want, "in the sector asked for")
		assert_true(cands[i].x < 20.0, "out of the player's sight")
	var none := PackedVector2Array([Vector2(10.0, 0.0), Vector2(400.0, 0.0)])
	assert_eq(PoliceBikes.choose_spawn(none, me, north, PoliceBikes.AHEAD, Callable(), rng), -1, "nowhere in the ring: none")
	return true


func test_a_bike_from_ahead_rides_to_meet_the_player() -> bool:
	var me := Vector2.ZERO
	var vel := Vector2(0.0, -15.0)
	var ahead := Vector2(0.0, -120.0)
	var g := PoliceBikes.goal(ahead, me, vel)
	assert_true(g.y < -10.0, "aims at a point ahead of the player (%s)" % g)
	assert_true(g.y > ahead.y, "never past the bike itself")
	assert_eq(PoliceBikes.goal(Vector2(0.0, 80.0), me, vel), me, "a bike behind rides at the player")
	assert_eq(PoliceBikes.goal(ahead, me, Vector2.ZERO), me, "a still player is ridden at")
	return true


func test_riders_get_off_and_back_on() -> bool:
	assert_true(PoliceBikes.should_dismount(10.0, true), "a stopped player near: off")
	assert_true(not PoliceBikes.should_dismount(10.0, false), "a moving player: stay on")
	assert_true(not PoliceBikes.should_dismount(40.0, true), "too far: stay on")
	assert_true(PoliceBikes.should_remount(120.0, true, 12.0), "the player drove off: back on")
	assert_true(not PoliceBikes.should_remount(120.0, false, 5.0), "a runner on foot is chased on foot")
	assert_true(not PoliceBikes.should_remount(40.0, true, 12.0), "still near: stays on foot")
	return true
