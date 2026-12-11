extends TestCase
## Nobody stands inside anybody (the owner's report of 11 Dec 2026, G-1967…G-1969): fighters are
## eased apart and off the player; armed officers fight a bare-handed player hand to hand and walk
## the last steps; walkers are eased apart from each other and from people standing about. And a pad
## is never inside a hall whose walls it does not touch (G-1966). Pure logic.

const DT := 1.0 / 30.0


static func _officer(c: Combat, id: int, x: float, z: float, armed: bool) -> Combat.Enemy:
	var e := Combat.Enemy.new()
	e.id = id
	e.group = Wanted.POLICE_GROUP + "test"
	e.x = x
	e.z = z
	e.alerted = true
	e.armed = armed
	e.weapon = "pistol" if armed else "fists"
	c.enemies.append(e)
	return e


func test_fighters_do_not_stand_inside_each_other_or_the_player() -> bool:
	var c := Combat.new(CombatWorld.new())
	c.invulnerable = true
	for i in 4:
		_officer(c, i + 1, 0.05 * i, -0.2, false)
	var p := Combat.PlayerState.make(0.0, 0.0, 0.0)
	for i in 30 * 4:
		c.update(DT, p)
	for i in c.enemies.size():
		var a := c.enemies[i]
		assert_true(RulesMath.hypot(a.x, a.z) > 0.7, "off the player (%.2f m)" % RulesMath.hypot(a.x, a.z))
		for j in range(i + 1, c.enemies.size()):
			var b := c.enemies[j]
			assert_true(RulesMath.hypot(a.x - b.x, a.z - b.z) > 0.65, "apart (%.2f m)" % RulesMath.hypot(a.x - b.x, a.z - b.z))
	return true


func test_armed_officers_fight_a_bare_handed_player_hand_to_hand() -> bool:
	var c := Combat.new(CombatWorld.new())
	c.invulnerable = true
	for i in 4:
		_officer(c, i + 1, -3.0 + 2.0 * i, -4.0, true)
	var p := Combat.PlayerState.make(0.0, 0.0, 0.0)
	var blows := 0
	var most := 0
	var ran_close := false
	for i in 30 * 8:
		var events: Array[Dictionary] = []
		if i % 20 == 0:
			c.punch(p, events)
		for ev: Dictionary in c.update(DT, p):
			if str(ev["type"]) == "enemyPunch":
				blows += 1
		var hands := 0
		for e in c.enemies:
			hands += 1 if e.hand else 0
			ran_close = ran_close or (e.hand and e.retreat <= 0.0 and e.speed > 2.6 and RulesMath.hypot(e.x, e.z) < 2.5)
		most = maxi(most, hands)
	assert_true(blows >= 2, "they land blows (%d)" % blows)
	assert_true(most >= 1 and most <= Combat.HAND_MAX, "a few at a time (%d)" % most)
	assert_false(ran_close, "the last steps are walked, never run on the spot")
	return true


func test_walkers_ease_apart_and_round_people_standing() -> bool:
	var r := Road.new()
	r.id = 1
	r.kind = &"residential"
	r.width = 7.0
	r.lanes = -1
	r.points = PackedVector2Array([Vector2(-200, 0), Vector2(200, 0)])
	var roads: Array[Road] = [r]
	var s := AgentSystem.new(RoadGraph.build(roads, AiArea.walking_road, false), Rect2(-500, -500, 1000, 1000), AgentPresets.pedestrians(4), 3)
	for i in 4:
		s.agents[i].active = true
		s.agents[i].pos = Vector2(0.1 * i, 5.0)
	for i in 90:
		s.part_people(DT, PackedVector3Array([Vector3(0.2, 5.5, 0.3)]))
	for i in 4:
		assert_true(s.agents[i].pos.distance_to(Vector2(0.2, 5.5)) > 0.5, "off someone standing there")
		for j in range(i + 1, 4):
			assert_true(s.agents[i].pos.distance_to(s.agents[j].pos) > 0.5, "apart (%.2f m)" % s.agents[i].pos.distance_to(s.agents[j].pos))
	return true


func test_a_pad_is_never_inside_a_hollow_hall() -> bool:
	var b := Building.new()
	b.outline = PackedVector2Array([Vector2(-30, -30), Vector2(-30, 30), Vector2(30, 30), Vector2(30, -30)])
	var list: Array[Building] = [b]
	assert_true(PadFinder.in_building(list, Vector2.ZERO), "in the middle, far from every wall")
	assert_true(PadFinder.in_building(list, Vector2(34, 0)), "over its edge")
	assert_false(PadFinder.in_building(list, Vector2(40, 0)), "clear of it")
	return true
