extends TestCase
## The police helicopter's rules (G-1500): only at five stars; it arrives, orbits and lights the
## player; it warns before every burst; cover stops its rounds and they hit only sometimes; it leaves
## when the level drops and `clear()` takes it away at once. Game time: stepped 1/30 s.

const STEP := 1.0 / 30.0
const ME := Vector3(100.0, 2.0, -50.0)


func _run(a: PoliceAir, seconds: float, stars: int, sight: Callable = Callable(), player: Vector3 = ME, speed: float = 0.0) -> Array[Dictionary]:
	var all: Array[Dictionary] = []
	for i in int(seconds / STEP):
		all.append_array(a.step(STEP, stars, player, speed, false, Vector2.INF, sight))
	return all


static func _count(events: Array[Dictionary], kind: String) -> int:
	var n := 0
	for e in events:
		if str(e["type"]) == kind:
			n += 1
	return n


func test_it_comes_only_at_five_stars() -> bool:
	var a := PoliceAir.new()
	for stars: int in [0, 1, 2, 3, 4]:
		_run(a, 5.0, stars)
		assert_true(not a.active(), "no helicopter at %d stars" % stars)
	_run(a, STEP, 5)
	assert_true(a.active(), "it comes at five")
	assert_true(Vector2(a.position.x - ME.x, a.position.z - ME.z).length() > 300.0, "it flies in from far off, not out of nowhere overhead")
	return true


func test_it_arrives_orbits_and_lights_the_player() -> bool:
	var a := PoliceAir.new()
	var ev := _run(a, 40.0, 5)
	assert_eq(_count(ev, "arrived"), 1, "one arrival")
	assert_eq(a.state, &"orbit", "orbiting")
	var flat := Vector2(a.position.x - ME.x, a.position.z - ME.z).length()
	assert_near(flat, PoliceAir.ORBIT_RADIUS, 12.0, "round the player at the orbit's radius")
	assert_near(a.position.y - ME.y, PoliceAir.ALTITUDE, 6.0, "at its height above the player's ground")
	assert_true(a.sees, "the searchlight is on the player in the open")
	assert_true(Vector2(a.light.x - ME.x, a.light.z - ME.z).length() < PoliceAir.SPOT_REACH, "the spot is on them")
	return true


func test_it_warns_before_every_burst() -> bool:
	var a := PoliceAir.new()
	var warned_at := -1.0
	var first_shot := -1.0
	var bursts := 0
	var warnings := 0
	var t := 0.0
	var last_shot := -100.0
	for i in int(90.0 / STEP):
		t += STEP
		for e in a.step(STEP, 5, ME, 0.0, false, Vector2.INF, Callable()):
			match str(e["type"]):
				"warn":
					warnings += 1
					if warned_at < 0.0:
						warned_at = t
				"shot":
					if first_shot < 0.0:
						first_shot = t
					if t - last_shot > 1.0:
						bursts += 1
					last_shot = t
	assert_true(warned_at > 0.0 and first_shot > 0.0, "it warned and fired (warn %.1f s, shot %.1f s)" % [warned_at, first_shot])
	assert_true(first_shot - warned_at >= PoliceAir.WARN - 0.05, "the first round comes a full warning after the warning (%.2f s)" % (first_shot - warned_at))
	assert_true(bursts >= 2, "more than one burst in 90 s (%d)" % bursts)
	assert_eq(warnings, bursts, "a warning before every burst")
	return true


func test_cover_stops_every_round() -> bool:
	var a := PoliceAir.new()
	# Seen for long enough to fire, then a roof between it and the player: nothing hits.
	var roof := func(_from: Vector3, _to: Vector3) -> bool: return false
	_run(a, 60.0, 5, roof)
	assert_true(not a.sees, "under a roof the searchlight does not see the player")
	assert_eq(a.hits, 0, "no round hits under cover")
	assert_eq(a.shots, 0, "it does not even fire at what it cannot see")
	# Seen, warned, then cover during the burst: the rounds strike the cover.
	var b := PoliceAir.new(9)
	# A lambda keeps a copy of a local bool: the flag lives in an array the lambda reads.
	var covered: Array[bool] = [false]
	var mid := func(_from: Vector3, _to: Vector3) -> bool: return not covered[0]
	var hits_in_cover := 0
	var shots_in_cover := 0
	for i in int(120.0 / STEP):
		if b.phase == &"burst":
			covered[0] = true
		for e in b.step(STEP, 5, ME, 0.0, false, Vector2.INF, mid):
			if str(e["type"]) == "shot" and covered[0]:
				shots_in_cover += 1
				if bool(e["hit"]):
					hits_in_cover += 1
		if covered[0] and b.phase == &"cool":
			break
	assert_true(shots_in_cover > 0, "the burst was fired as the player reached cover (%d rounds)" % shots_in_cover)
	assert_eq(hits_in_cover, 0, "a round fired as the player reaches cover hits the cover")
	return true


func test_accuracy_is_limited() -> bool:
	var a := PoliceAir.new(77)
	_run(a, 600.0, 5)
	assert_true(a.shots >= 100, "enough rounds to judge (%d)" % a.shots)
	var share := float(a.hits) / float(a.shots)
	assert_true(share < 0.3 and share > 0.08, "about one round in five hits a still player in the open (%.2f)" % share)
	assert_true(PoliceAir.hit_chance(20.0, true) < PoliceAir.hit_chance(0.0, false) * 0.35, "far less in a moving vehicle")
	var seconds := 600.0
	var dps := float(a.hits) * PoliceAir.DAMAGE / seconds
	assert_true(dps < 2.0, "it wears the player down slowly, not at once (%.2f hp/s)" % dps)
	return true


func test_a_fast_player_outruns_the_light() -> bool:
	var a := PoliceAir.new()
	_run(a, 40.0, 5)
	assert_true(a.sees, "seen standing")
	var p := ME
	var lost := false
	for i in int(20.0 / STEP):
		p += Vector3(35.0 * STEP, 0.0, 0.0)
		a.step(STEP, 5, p, 35.0, true, Vector2.INF, Callable())
		lost = lost or not a.sees
	assert_true(lost, "a car at 35 m/s on a straight outruns the searchlight")
	return true


func test_it_leaves_when_the_level_drops_and_clear_ends_it() -> bool:
	var a := PoliceAir.new()
	_run(a, 40.0, 5)
	_run(a, PoliceAir.LEAVE_AFTER - 0.5, 4)
	assert_true(a.state != &"leaving", "not at the first moment below five")
	var ev := _run(a, 40.0, 4)
	assert_eq(_count(ev, "left"), 1, "it flew off")
	assert_true(not a.active(), "gone")
	assert_eq(_count(ev, "shot"), 0, "no rounds while leaving")
	_run(a, 40.0, 5)
	assert_true(a.active(), "back at five")
	a.clear()
	assert_true(not a.active(), "clear() takes it away at once")
	assert_eq(_count(a.step(STEP, 0, ME, 0.0, false, Vector2.INF, Callable()), "shot"), 0, "nothing after a clear")
	return true


func test_misses_land_beside_the_player() -> bool:
	var a := PoliceAir.new(3)
	var misses := 0
	for e in _run(a, 120.0, 5):
		if str(e["type"]) == "shot" and not bool(e["hit"]):
			misses += 1
			var to: Vector3 = e["to"]
			var d := Vector2(to.x - ME.x, to.z - ME.z).length()
			check(d >= 1.1 and d <= 3.7 and absf(to.y - ME.y) < 0.01, "a miss strikes the ground 1.2-3.6 m away (%.2f m)" % d)
	assert_true(misses > 0, "some rounds missed")
	return true
