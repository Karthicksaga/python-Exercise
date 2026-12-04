extends TestCase
## Platform passengers struck by the player (G-884): they reel away from the blow, never towards
## the track; knocked down they lie where they fell, get up and then run for an exit; the people
## round them scatter; someone struck cannot be struck again while reeling or down, nor scattered.

const DT := 1.0 / 60.0


func _spec() -> StationCrowd.Spec:
	var spec := StationCrowd.Spec.new()
	spec.half = 55.0
	var a := StationCrowd.Edge.new()
	a.w = 1.75
	a.inward = 1
	var b := StationCrowd.Edge.new()
	b.w = 14.0
	b.inward = -1
	spec.edges = [a, b]
	spec.exits = PackedFloat64Array([-54, 54, -16.7])
	spec.middle = 7.9
	spec.key = "test"
	return spec


## A filled crowd and one standing waiting passenger in it.
func _crowd() -> StationCrowd:
	var crowd := StationCrowd.new(_spec())
	crowd.step(DT, 20, [])
	return crowd


func _standing(crowd: StationCrowd) -> StationCrowd.Passenger:
	for p in crowd.people:
		if p.state == StationCrowd.WAITING and p.pose == StationCrowd.STAND:
			return p
	return null


func test_a_stagger_reels_away_from_the_blow_then_runs() -> bool:
	var crowd := _crowd()
	var p := _standing(crowd)
	if not assert_true(p != null, "someone stands waiting"):
		return true
	var start := Vector2(p.u, p.w)
	# Struck from 1 m along the platform, behind them.
	assert_true(crowd.hit_passenger(p.id, p.u - 1.0, p.w, NpcReactions.STAGGER_STEP, 0.0, NpcReactions.flee_seconds(NpcReactions.STAGGER)), "struck")
	assert_true(p.struck(), "reeling")
	for i in roundi(StationCrowd.REEL_TIME / DT) + 2:
		crowd.step(DT, 20, [])
	var moved := Vector2(p.u, p.w) - start
	assert_near(moved.length(), NpcReactions.STAGGER_STEP, 0.08, "reeled the stagger's step (%.2f m)" % moved.length())
	assert_true(moved.x > 0.5, "away from the blow (%.2f along)" % moved.x)
	assert_false(p.struck(), "steady again")
	assert_true(p.panic_for > 0.0 and p.state == StationCrowd.ALIGHTING, "running for an exit")
	var at := Vector2(p.u, p.w)
	for i in 30:
		crowd.step(DT, 20, [])
	assert_true(Vector2(p.u, p.w).distance_to(at) > 0.6, "and away (%.2f m in half a second)" % Vector2(p.u, p.w).distance_to(at))
	return true


func test_knocked_down_lies_where_they_fell_then_gets_up_and_runs() -> bool:
	var crowd := _crowd()
	var p := _standing(crowd)
	if not assert_true(p != null, "someone stands waiting"):
		return true
	var lie := NpcReactions.lie_seconds(NpcReactions.FALL)
	assert_true(crowd.hit_passenger(p.id, p.u + 1.0, p.w, 0.5, lie, NpcReactions.flee_seconds(NpcReactions.FALL)), "struck")
	var down_for := p.down_for
	assert_near(down_for, StationCrowd.FALL_TIME + lie + StationCrowd.GETUP_TIME, 0.01, "down for the fall, the lie and the get-up")
	crowd.step(DT, 20, [])
	for i in roundi(StationCrowd.REEL_TIME / DT) + 1:
		crowd.step(DT, 20, [])
	var lying := Vector2(p.u, p.w)
	for i in roundi(lie / DT):
		crowd.step(DT, 20, [])
	assert_true(p.struck(), "still on the ground")
	assert_near(Vector2(p.u, p.w).distance_to(lying), 0.0, 0.001, "lying still where they fell")
	assert_true(p.state != StationCrowd.BOARDING, "nobody down boards a train")
	for i in roundi((down_for - lie) / DT) + 2:
		crowd.step(DT, 20, [])
	assert_false(p.struck(), "up again")
	assert_true(p.panic_for > 0.0, "and running")
	return true


func test_nobody_is_struck_onto_the_track() -> bool:
	var crowd := _crowd()
	var p := _standing(crowd)
	if not assert_true(p != null, "someone stands waiting"):
		return true
	# Struck from the middle of the platform towards the edge at w = 1.75, as hard as anything.
	p.w = 2.4
	crowd.hit_passenger(p.id, p.u, p.w + 1.0, 3.0, 0.0, 3.0)
	for i in 60:
		crowd.step(DT, 20, [])
		assert_true(p.w >= 1.75 + StationCrowd.EDGE_CLEAR - 0.001, "kept off the edge (w %.2f)" % p.w)
	return true


func test_bystanders_scatter_and_the_struck_are_left_alone() -> bool:
	var crowd := _crowd()
	var p := _standing(crowd)
	if not assert_true(p != null, "someone stands waiting"):
		return true
	var near := 0
	for q in crowd.people:
		if q != p and q.delay <= 0.0 and Vector2(q.u - p.u, q.w - p.w).length() < 12.0:
			near += 1
	crowd.hit_passenger(p.id, p.u - 1.0, p.w, 0.5, NpcReactions.LIE, 6.0)
	var scared := 0
	for q in crowd.people:
		if q != p and q.panic_for > 0.0:
			scared += 1
	assert_eq(scared, near, "everyone within 12 m scatters")
	var down := p.down_for
	crowd.scare_near(p.u, p.w, 5.0)
	assert_eq(p.down_for, down, "a scare does not lift someone off the ground")
	assert_false(crowd.hit_passenger(-1, 0.0, 0.0, 0.5, 0.0, 3.0), "no such passenger")
	return true


## G-1016 (the same rules as the street): a passenger killed reels with the blow, lies where they
## fall and never gets up; the platform runs; the body is taken off the platform after its stay.
func test_a_passenger_killed_lies_still_never_gets_up_and_is_taken_away() -> bool:
	var crowd := _crowd()
	var p := _standing(crowd)
	if not assert_true(p != null, "someone stands waiting"):
		return true
	var gone_after := 6.0
	assert_true(crowd.kill_passenger(p.id, p.u - 1.0, p.w, 0.5, gone_after), "killed")
	assert_true(p.is_dead() and p.struck(), "dead: not walking, not boarding, not struck again")
	assert_false(crowd.hit_passenger(p.id, p.u - 1.0, p.w, 0.5, 1.0, 3.0), "a body is not struck again")
	assert_false(crowd.kill_passenger(p.id, p.u - 1.0, p.w, 0.5, gone_after), "nor killed twice")
	var scared := 0
	for q in crowd.people:
		if q != p and q.panic_for > 0.0:
			scared += 1
	assert_true(scared > 0, "the people round them run (%d)" % scared)
	for i in roundi(StationCrowd.REEL_TIME / DT) + 2:
		crowd.step(DT, 20, [])
	var lying := Vector2(p.u, p.w)
	for i in roundi((gone_after - 1.0) / DT):
		crowd.step(DT, 20, [])
		check(crowd.people.has(p), "still there")
		check(Vector2(p.u, p.w).distance_to(lying) < 0.001, "lying still where they fell")
		check(p.state != StationCrowd.BOARDING, "never boards")
	for i in roundi(2.0 / DT):
		crowd.step(DT, 20, [])
	assert_false(crowd.people.has(p), "taken off the platform after the body's stay")
	var q := _standing(crowd)
	if q != null:
		assert_true(crowd.remove_passenger(q.id), "one who stepped up to fight leaves the crowd at once")
		assert_false(crowd.people.has(q), "gone from the platform")
	return true
