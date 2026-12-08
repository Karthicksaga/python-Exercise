extends TestCase
## Boarding sequences (G-77): the Three.js Boarding.test.ts behaviours, the carjacking pull phase
## (TD-30) and the approach path that never crosses the body. The walk to the door is paced by its
## length and the door is the nearer of the driver's and its mirror (the owner's report, 4 Dec 2026:
## the player walked round the car while people came at him).


func _entry(kind: StringName) -> VehicleType.Entry:
	return VehicleCatalog.type(kind).entry


func _phases(b: Boarding, dt: float = 1.0 / 60.0) -> Array[StringName]:
	var seen: Array[StringName] = []
	for i in 2000:
		if b.done():
			break
		if seen.is_empty() or seen[seen.size() - 1] != b.phase():
			seen.append(b.phase())
		b.step(dt)
	return seen


func test_car_in_walk_open_sit_close() -> bool:
	var b := Boarding.new("in", _entry(&"car"), 2.8)
	assert_eq(_phases(b), [&"approach", &"open", &"sit", &"close"] as Array[StringName], "phases in order")
	var c := Boarding.new("in", _entry(&"car"), 1.4)
	assert_near(c.duration(), 1.0 + 0.5 + 0.7 + 0.4, 0.001, "1 s walk + door + sit + close")
	assert_near(Boarding.new("in", _entry(&"car"), 50.0).duration_of(&"approach"), Boarding.APPROACH_LIMIT, 0.001, "a very long walk is still bounded")
	return true


## Changed on purpose (the owner's report, 4 Dec 2026): the walk used to be capped at 1.5 s whatever
## its length, so a way round the bonnet was covered at 3.5 m/s in the walk cycle (a skate). Now a
## short walk takes as long as walking it does, and only a long way round is hurried, to a jog.
func test_the_walk_to_the_door_is_paced_by_its_length() -> bool:
	var short := Boarding.new("in", _entry(&"car"), 2.8)
	assert_near(short.duration_of(&"approach"), 2.8 / Boarding.BOARD_WALK_SPEED, 0.001, "2.8 m at a walk: 2 s (the old cap made it 1.5 s)")
	assert_near(short.approach_pace, Boarding.BOARD_WALK_SPEED, 0.001, "walked")
	var round := Boarding.new("in", _entry(&"car"), 5.0)
	assert_true(round.approach_pace > Boarding.BOARD_WALK_SPEED and round.approach_pace <= Boarding.BOARD_JOG_SPEED, "a way round the bonnet is hurried, at most a jog (%.2f m/s)" % round.approach_pace)
	assert_near(round.duration_of(&"approach"), 5.0 / round.approach_pace, 0.001, "and takes as long as covering it at that pace")
	assert_near(Boarding.new("in", _entry(&"car"), 12.0).approach_pace, Boarding.BOARD_JOG_SPEED, 0.001, "never faster than a jog")
	assert_near(Boarding.new("out", _entry(&"car")).approach_pace, 0.0, 0.001, "no walk getting out")
	return true


func test_car_out_frees_the_player_before_the_door_shuts() -> bool:
	var b := Boarding.new("out", _entry(&"car"))
	var events: Array[StringName] = []
	var free_while_closing := false
	for i in 200:
		events.append_array(b.step(1.0 / 60.0))
		if b.phase() == &"close" and b.is_free():
			free_while_closing = true
	assert_true(events.has(&"door_opening") and events.has(&"free") and events.has(&"shut") and events.has(&"done"), "events %s" % [events])
	assert_true(events.find(&"free") < events.find(&"shut"), "free before the slam")
	assert_true(free_while_closing, "control back while the door closes")
	return true


func test_door_amount_eases_open_and_shut() -> bool:
	var b := Boarding.new("in", _entry(&"car"), 0.0)
	assert_eq(b.door(), 0.0, "shut at the start")
	b.step(0.25)
	assert_near(b.door(), 0.5, 0.01, "half open half way")
	b.step(0.3)
	assert_eq(b.door(), 1.0, "open while sitting")
	b.step(0.65 + 0.2)
	assert_near(b.door(), 0.5, 0.01, "half shut half way through closing")
	return true


func test_no_door_vehicles_skip_door_steps() -> bool:
	for kind: StringName in [&"auto", &"bike"]:
		var b := Boarding.new("in", _entry(kind), 1.4)
		var phases := _phases(b)
		assert_false(phases.has(&"open") or phases.has(&"close"), "%s: no door steps" % kind)
		var d := Boarding.new("in", _entry(kind), 0.0)
		for i in 100:
			d.step(1.0 / 60.0)
			check(d.door() == 0.0, "%s: door stays 0" % kind)
	assert_near(Boarding.new("in", _entry(&"bike")).duration_of(&"sit"), Boarding.SWING_TIME, 0.001, "a leg over the bike is slower")
	return true


func test_bus_climbs_the_aisle() -> bool:
	var b := Boarding.new("in", _entry(&"bus"), 1.0, 1.6)
	var phases := _phases(b)
	assert_eq(phases, [&"approach", &"open", &"climb", &"sit", &"close"] as Array[StringName], "bus phases")
	var c := Boarding.new("in", _entry(&"bus"), 0.0, 1.6)
	c.step(0.5 + 0.3)
	assert_true(c.aisle() > 0.0 and c.aisle() < 1.0, "part way along the aisle")
	return true


func test_carjacking_pull_phase() -> bool:
	var b := Boarding.new("in", _entry(&"car"), 1.0, 0.0, true)
	var events: Array[StringName] = []
	var phases: Array[StringName] = []
	for i in 400:
		if not phases.has(b.phase()):
			phases.append(b.phase())
		events.append_array(b.step(1.0 / 60.0))
	assert_true(phases.find(&"pull") > phases.find(&"open") and phases.find(&"pull") < phases.find(&"sit"), "pull between open and sit: %s" % [phases])
	assert_true(events.has(&"pulled"), "pulled event")
	return true


func test_approach_path_goes_round_never_through() -> bool:
	var e := _entry(&"car")
	var half := Vector2(0.82, 1.95)
	# From the far (left) side, beside the car: round an end to the right-hand door.
	var path := Boarding.approach_path(Vector2(-2.0, 0.0), e, half)
	assert_true(path.size() >= 3, "goes round a corner")
	for i in range(1, path.size()):
		for s in 11:
			var p := path[i - 1].lerp(path[i], s / 10.0)
			check(absf(p.x) > half.x or absf(p.y) > half.y, "path point %s outside the body" % p)
	assert_vec_near(path[path.size() - 1], e.point, 0.001, "ends at the door")
	var direct := Boarding.approach_path(Vector2(3.0, 0.5), e, half)
	assert_eq(direct.size(), 2, "already on the door side: straight there")
	var mid := Boarding.along_path(direct, 0.5)
	assert_vec_near(Vector2(mid.x, mid.y), direct[0].lerp(direct[1], 0.5), 0.001, "half way")
	return true


## Every point along `path` lies outside the body (half size `half`).
func _outside_body(path: PackedVector2Array, half: Vector2, label: String) -> void:
	for i in range(1, path.size()):
		for k in 21:
			var p := path[i - 1].lerp(path[i], k / 20.0)
			check(absf(p.x) > half.x or absf(p.y) > half.y, "%s: path point %s outside the body" % [label, p])


## The car's door as `Driving` walks to it: standing room outside the body.
func _car_door() -> VehicleType.Entry:
	return Boarding.with_room(_entry(&"car"), 0.82)


func test_approach_from_the_front_rounds_one_corner() -> bool:
	var e := _car_door()
	var half := Vector2(0.82, 1.95)
	var path := Boarding.approach_path(Vector2(0.0, -3.5), e, half)
	assert_eq(path.size(), 3, "from in front: round the near front corner, one turn (%s)" % [path])
	assert_true(path[1].x > half.x and path[1].y < -half.y, "the corner is the front corner on the door side %s" % path[1])
	_outside_body(path, half, "front")
	assert_vec_near(path[path.size() - 1], e.point, 0.001, "ends at the door")
	assert_true(Boarding.path_length(path) < 6.0, "no long detour (%.2f m)" % Boarding.path_length(path))
	return true


func test_approach_from_behind_rounds_one_corner() -> bool:
	var e := _car_door()
	var half := Vector2(0.82, 1.95)
	var path := Boarding.approach_path(Vector2(0.3, 3.6), e, half)
	assert_eq(path.size(), 3, "from behind: round the near rear corner (%s)" % [path])
	assert_true(path[1].x > half.x and path[1].y > half.y, "the rear corner on the door side %s" % path[1])
	_outside_body(path, half, "rear")
	return true


## The old rule went round an end whenever the player was not a step out on the door side: pressed
## against the driver's door (0.06 m off the body) he walked round the bonnet. Straight there now.
func test_approach_pressed_against_the_door_side_goes_straight() -> bool:
	var e := _car_door()
	var half := Vector2(0.82, 1.95)
	var path := Boarding.approach_path(Vector2(0.88, 0.0), e, half)
	assert_eq(path.size(), 2, "straight to the door (%s)" % [path])
	var wing := Boarding.approach_path(Vector2(1.3, -2.3), e, half)
	assert_eq(wing.size(), 2, "from the front wing on the door side: straight along the side (%s)" % [wing])
	_outside_body(wing, half, "wing")
	return true


## From the wrong side, a vehicle with no door there (a bus) is walked round, the shortest way;
## a car is got into by its other front door instead (the next test).
func test_approach_from_the_wrong_side_without_a_mirror_goes_round() -> bool:
	var bus := Boarding.with_room(_entry(&"bus"), 1.25)
	var half := Vector2(1.25, 5.0)
	var path := Boarding.approach_path(Vector2(2.6, -3.0), bus, half)
	assert_true(path.size() == 4, "from beside the far side: round the nearer end, two turns (%s)" % [path])
	check(path[1].y < 0.0 and path[2].y < 0.0, "round the front, where the door is, not the back (%s)" % [path])
	_outside_body(path, half, "bus")
	assert_vec_near(path[path.size() - 1], bus.point, 0.001, "ends at the door")
	assert_true(Boarding.nearer_entry(Vector2(2.6, -3.0), bus, null, half) == bus, "no mirror: its own door")
	return true


func test_the_nearer_door_is_chosen() -> bool:
	var own := _car_door()
	var other := Boarding.with_room(Boarding.mirrored(_entry(&"car")), 0.82)
	var half := Vector2(0.82, 1.95)
	assert_eq(other.side, -own.side, "the mirror is on the other side")
	assert_vec_near(other.point, Vector2(-own.point.x, own.point.y), 0.001, "level with the driver's door")
	assert_true(other.door == own.door and other.style == own.style, "the same kind of door")
	assert_true(Boarding.nearer_entry(Vector2(-2.0, 0.3), own, other, half) == other, "from the left side: the left front door")
	assert_true(Boarding.nearer_entry(Vector2(2.0, 0.3), own, other, half) == own, "from the right side: the driver's door")
	assert_true(Boarding.nearer_entry(Vector2(0.0, -4.0), own, other, half) == own, "dead ahead (a tie): the driver's own door")
	assert_true(Boarding.nearer_entry(Vector2(-0.6, -4.0), own, other, half) == other, "ahead and to the left: the left door")
	assert_true(Boarding.nearer_entry(Vector2(-0.1, 4.0), own, other, half) == own, "behind, barely left: the driver's door (it is preferred)")
	var chosen := Boarding.nearer_entry(Vector2(-2.0, 0.3), own, other, half)
	assert_eq(Boarding.approach_path(Vector2(-2.0, 0.3), chosen, half).size(), 2, "and the walk to it is straight")
	# A bike: the other side is as good (its seat is in the middle).
	var bike := Boarding.with_room(_entry(&"bike"), 0.32)
	var bike_r := Boarding.with_room(Boarding.mirrored(_entry(&"bike")), 0.32)
	assert_true(Boarding.nearer_entry(Vector2(1.5, 0.0), bike, bike_r, Vector2(0.32, 1.0)) == bike_r, "a bike from its right: got on from the right")
	return true


func test_doors_have_standing_room() -> bool:
	for kind: StringName in [&"car", &"auto", &"bike", &"bus", &"saloon", &"suv", &"coupe"]:
		var t := VehicleCatalog.type(kind)
		var e := Boarding.with_room(t.entry, t.spec.half_extents.x)
		check(absf(e.point.x) >= t.spec.half_extents.x + Boarding.DOOR_ROOM - 0.001, "%s: the door point stands %.2f m off the side" % [kind, absf(e.point.x) - t.spec.half_extents.x])
		check(signf(e.point.x) == float(t.entry.side), "%s: still on its own side" % kind)
		check(absf(e.point.x) >= absf(t.entry.point.x) - 0.001, "%s: never moved inwards" % kind)
	return true


## Getting into a car on the motion-capture clip (G-1371): the door opens while the hand pulls it,
## the rider sits as the clip sits, the door shuts before the end; the first time is the full clip,
## later ones the quick one (suggestion 2026-12-07, option A).
func test_car_in_on_the_clip() -> bool:
	var b := Boarding.new("in", _entry(&"car"), 1.4)
	b.use_clip(BoardClips.enter(1, true))
	assert_true(b.plan != null, "the clip is used")
	var c := Boarding.new("in", _entry(&"car"), 1.4)
	c.use_clip(BoardClips.enter(1, true))
	assert_eq(_phases(c), [&"approach", &"open", &"climb", &"sit", &"close"] as Array[StringName], "phases on the clip")
	var events: Array[StringName] = []
	var last_sit := 0.0
	var last_share := 0.0
	var max_door := 0.0
	var steady := true
	for i in 600:
		if b.done():
			break
		events.append_array(b.step(1.0 / 60.0))
		if b.done():
			break
		steady = steady and b.seated() >= last_sit - 1e-4 and b.seat_share() >= last_share - 1e-4
		last_sit = b.seated()
		last_share = b.seat_share()
		max_door = maxf(max_door, b.door())
	assert_true(steady, "sitting down and moving in never go back")
	assert_near(max_door, 1.0, 0.01, "the door opens fully")
	assert_true(events.find(&"door_opening") < events.find(&"seated") and events.find(&"seated") < events.find(&"shut") and events.has(&"done"), "events %s" % [events])
	var full := BoardClips.enter(1, true).duration()
	var quick := BoardClips.enter(1, false).duration()
	assert_true(quick < full * 0.6, "the quick clip is much shorter (%.2f s, full %.2f s)" % [quick, full])
	assert_true(quick <= 2.0, "quick within 2 s after the walk (%.2f s)" % quick)
	return true


func test_car_out_on_the_clip_frees_before_the_door_shuts() -> bool:
	var b := Boarding.new("out", _entry(&"car"))
	b.use_clip(BoardClips.exit(-1, false))
	assert_eq(b.plan.clip, &"car_exit_l", "a left door plays the left clip")
	var events: Array[StringName] = []
	var first := true
	var steady := true
	var last_sit := 1.0
	for i in 600:
		if b.done():
			break
		events.append_array(b.step(1.0 / 60.0))
		if first:
			assert_true(b.seated() > 0.95, "seated as it starts (%.2f)" % b.seated())
			first = false
		if b.on_clip():
			steady = steady and b.seated() <= last_sit + 1e-4
			last_sit = b.seated()
	assert_true(steady, "standing up never sits back down")
	assert_true(events.find(&"free") >= 0 and events.find(&"free") < events.find(&"shut"), "free before the slam %s" % [events])
	return true


func test_a_carjack_and_a_bus_keep_the_timed_poses() -> bool:
	var pull := Boarding.new("in", _entry(&"car"), 1.4, 0.0, true)
	pull.use_clip(BoardClips.enter(1, true))
	assert_true(pull.plan == null, "a carjack's pull keeps its own timers")
	assert_eq(BoardClips.clip_name(true, 1), &"car_enter_r", "a right door: the mirrored clip")
	assert_eq(BoardClips.clip_name(false, -1), &"car_exit_l", "a left door: the recorded clip")
	return true


## A model whose door cannot move (12 owner models have no door nodes) plays the shorter window
## without the door's part: no time spent on an invisible door, and nothing reports it open.
func test_a_car_without_door_nodes_plays_the_short_window() -> bool:
	var b := Boarding.new("in", _entry(&"car"), 0.0)
	b.use_clip(BoardClips.enter(1, true, false))
	assert_eq(_phases(b), [&"climb", &"sit", &"settle"] as Array[StringName], "no door phases")
	var c := Boarding.new("in", _entry(&"car"), 0.0)
	c.use_clip(BoardClips.enter(1, true, false))
	var opened := 0.0
	for i in 600:
		if c.done():
			break
		c.step(1.0 / 60.0)
		opened = maxf(opened, c.door())
	assert_near(opened, 0.0, 0.001, "the door is never reported open")
	assert_near(c.duration(), (BoardClips.ENTER_NO_DOOR.y - BoardClips.ENTER_NO_DOOR.x) / BoardClips.ENTER_NO_DOOR.z, 0.01, "the whole short window, nothing more")
	var out := Boarding.new("out", _entry(&"car"))
	out.use_clip(BoardClips.exit(1, false, false))
	assert_eq(_phases(out), [&"stand", &"out"] as Array[StringName], "getting out without the door's part")
	return true


## The full exit plays its seated stretch twice as fast (`EXIT_HURRY`): clip time never jumps or goes
## back, the phases add up to the warped window, and the stretch where nobody shows outside is halved.
func test_the_full_exit_hurries_through_the_seated_part() -> bool:
	var p := BoardClips.exit(1, true)
	var plain := BoardClips.exit(1, true)
	plain.hurry = Vector3(-1.0, -1.0, 1.0)
	var h := BoardClips.EXIT_HURRY
	var saved := (h.y - h.x) / p.rate * (1.0 - 1.0 / h.z)
	assert_near(plain.duration() - p.duration(), saved, 0.001, "saves half the seated stretch (%.2f s)" % saved)
	assert_true(p.duration() < plain.duration() - 0.5, "at least half a second shorter (%.2f s vs %.2f s)" % [p.duration(), plain.duration()])
	var last := p.start
	var smooth := true
	var round_trip := true
	for i in int(p.duration() * 60.0) + 2:
		var s := float(i) / 60.0
		var t := p.clip_at(s)
		smooth = smooth and t >= last - 1e-5 and t - last <= p.rate * h.z / 60.0 + 1e-4
		round_trip = round_trip and absf(p.seconds(p.start, t) - minf(s, p.duration())) < 1e-3
		last = t
	assert_true(smooth, "clip time goes forward without jumps")
	assert_true(round_trip, "seconds() and clip_at() agree")
	assert_near(p.clip_at(p.duration()), p.end, 1e-4, "ends at the window's end")
	var b := Boarding.new("out", _entry(&"car"))
	b.use_clip(p)
	assert_near(b.duration() - b.duration_of(&"close"), p.duration(), 0.01, "the phases follow the warped clip")
	assert_true(BoardClips.exit(1, false).hurry.x < 0.0, "the quick exit is already fast: no hurry")
	return true
