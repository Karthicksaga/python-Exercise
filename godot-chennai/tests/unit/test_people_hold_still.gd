extends TestCase
## The player coming near moves nobody, and a blow in the back does (the owner, 11 Dec 2026: "when I
## am near to the NPC, the NPC just moves the position and they are walking"; "punch from behind need
## to fix"). Pure logic at the AI's 30 Hz; the drawn figures are in `scene/test_people_near_player`.

const DT := 1.0 / 30.0
const BOUNDS := Rect2(-3000, -3000, 6000, 6000)
const Town := preload("res://tests/unit/test_ai_population.gd")


func _market(walkers: int = 0) -> AiPopulation:
	var p := AiPopulation.new(BOUNDS, 0, walkers)
	p.adopt(Town.town(), Vector2(-200, 0), PackedVector3Array(), 18.0)
	return p


func _step(p: AiPopulation, player: Vector2) -> void:
	p.step(DT, player, 18.0, PackedVector3Array([Vector3(player.x, player.y, CityLife.PLAYER_RADIUS)]))


func _person(p: AiPopulation, key: int) -> CrowdField.Person:
	for q in p.people:
		if q.key == key:
			return q
	return null


func test_nobody_standing_moves_as_the_player_walks_past_them() -> bool:
	var p := _market()
	for i in 30:
		_step(p, Vector2(-200, 0))
	var tried := 0
	for q: CrowdField.Person in p.people.duplicate():
		if q.pose == CrowdField.WALK or tried >= 30:
			continue
		tried += 1
		var spot := q.pos
		# Along the street 0.65 m from them: close, not through them.
		var worst := 0.0
		for i in 90:
			_step(p, Vector2(spot.x - 2.0 + i * DT * 1.4, spot.y + 0.65))
			var now := _person(p, q.key)
			if now != null:
				worst = maxf(worst, now.pos.distance_to(spot))
		assert_true(worst < 0.02, "someone standing stays put as the player passes (%.2f m)" % worst)
	assert_true(tried >= 8, "people stand in the market (%d)" % tried)
	return true


func test_nobody_is_swept_round_a_player_who_walks_into_them() -> bool:
	var p := _market()
	for i in 30:
		_step(p, Vector2(-200, 0))
	var tried := 0
	for q: CrowdField.Person in p.people.duplicate():
		if q.pose == CrowdField.WALK or tried >= 10:
			continue
		tried += 1
		var last := q.pos
		var quickest := 0.0
		for i in 90:
			_step(p, Vector2(q.pos.x - 2.0 + i * DT * 1.4, q.pos.y + 0.1))
			var now := _person(p, q.key)
			if now != null:
				quickest = maxf(quickest, now.pos.distance_to(last) / DT)
				last = now.pos
		assert_true(quickest < 1.3, "at most a step aside, at a walk (%.1f m/s)" % quickest)
	return true


func test_strollers_turn_round_and_stop_for_the_player() -> bool:
	var p := _market()
	for i in 30:
		_step(p, Vector2(-200, 0))
	var yaws: Dictionary[int, float] = {}
	var sharpest := 0.0
	for i in 30 * 20:
		_step(p, Vector2(-200, 0))
		for q in p.people:
			if yaws.has(q.key):
				sharpest = maxf(sharpest, absf(angle_difference(yaws[q.key], q.yaw)))
			yaws[q.key] = q.yaw
	assert_true(sharpest < 0.3, "they turn round, not in one step (%.2f rad)" % sharpest)
	# Stand right in a stroller's way.
	var who: CrowdField.Person = null
	for q in p.people:
		if q.pose == CrowdField.WALK and q.speed > 0.5:
			who = q
			break
	if not check(who != null, "someone strolls"):
		return false
	var stand := who.pos + Vector2(-sin(who.yaw), -cos(who.yaw)) * 1.0
	var near := 9.0
	for i in 60:
		_step(p, stand)
		var now := _person(p, who.key)
		near = minf(near, now.pos.distance_to(stand))
	assert_true(near > 0.75, "they stop short of the player (%.2f m)" % near)
	return true


func _walkers() -> AgentSystem:
	var r := Road.new()
	r.id = 1
	r.kind = &"residential"
	r.width = 7.0
	r.lanes = -1
	r.points = PackedVector2Array([Vector2(-200, 0), Vector2(200, 0)])
	var roads: Array[Road] = [r]
	var s := AgentSystem.new(RoadGraph.build(roads, AiArea.walking_road, false), Rect2(-500, -500, 1000, 1000), AgentPresets.pedestrians(1), 3)
	s.populate(Vector2(0, 0))
	s.set_active_count(1)
	return s


func test_a_walker_never_slides_round_the_player() -> bool:
	var s := _walkers()
	var a := s.agents[0]
	for i in 60:
		s.update(DT, PackedVector3Array(), a.pos)
	# Stood right in front of them: they go round on their feet, never sideways on the spot.
	var f := Vector2(-sin(a.heading), -cos(a.heading))
	var me := a.pos + f * 3.0
	var start := a.pos
	var slid := 0
	for i in 30 * 14:
		var was := a.pos
		s.update(DT, PackedVector3Array([Vector3(me.x, me.y, 0.45)]), me)
		s.part_people(DT, PackedVector3Array([Vector3(me.x, me.y, 0.32)]))
		var d := a.pos - was
		if d.length() > 0.015 and d.dot(Vector2(-sin(a.heading), -cos(a.heading))) < 0.7 * d.length():
			slid += 1
	assert_eq(slid, 0, "every step is the way they face")
	assert_true((a.pos - start).dot(f) > 4.0, "and they got past (%.1f m)" % (a.pos - start).dot(f))
	# Beside them, or behind: they keep their line.
	for offset: Vector2 in [Vector2(-f.y, f.x) * 0.7, -f * 0.8]:
		var line := a.pos
		for i in 45:
			var p := a.pos + offset
			s.update(DT, PackedVector3Array([Vector3(p.x, p.y, 0.45)]), p)
			s.part_people(DT, PackedVector3Array([Vector3(p.x, p.y, 0.32)]))
		var ff := Vector2(-sin(a.heading), -cos(a.heading))
		var off := absf((a.pos - line).x * ff.y - (a.pos - line).y * ff.x)
		assert_true(off < 0.1, "the player beside or behind does not move them off their line (%.2f m)" % off)
	return true


func test_a_walker_struck_from_behind_stumbles_turns_round_and_makes_off() -> bool:
	var s := _walkers()
	var a := s.agents[0]
	for i in 60:
		s.update(DT, PackedVector3Array(), a.pos)
	var f := Vector2(-sin(a.heading), -cos(a.heading))
	var from := a.pos - f * 1.0
	var at := a.pos
	s.struck(a, from, f * 0.7, 4.0)
	# The fight scares everyone near in the same moment: it does not put the blow off.
	s.scare(from, 18.0, 4.0)
	var turned := false
	for i in 45:
		s.update(DT, PackedVector3Array(), at)
		if not is_nan(a.face):
			turned = turned or absf(angle_difference(a.face, atan2(-(from - a.pos).x, -(from - a.pos).y))) < 0.1
	assert_true((a.pos - at).dot(f) > 0.6, "carried forward (%.2f m)" % (a.pos - at).dot(f))
	assert_true(turned, "they turn to whoever struck them")
	var then := a.pos.distance_to(from)
	for i in 60:
		s.update(DT, PackedVector3Array(), at)
	assert_true(is_nan(a.face) and a.pos.distance_to(from) > then + 1.0, "and make off")
	return true


func test_someone_of_the_crowd_struck_from_behind_stumbles_and_turns_round() -> bool:
	var p := _market()
	for i in 30:
		_step(p, Vector2(-200, 0))
	var q: CrowdField.Person = null
	for c in p.people:
		if c.pose == CrowdField.STAND and c.distance < 30.0:
			q = c
			break
	if not check(q != null, "somebody stands about"):
		return false
	var f := Vector2(-sin(q.yaw), -cos(q.yaw))
	var from := q.pos - f
	p.shove_crowd(q.key, f * 0.7, from)
	var now := q
	var quickest := 0.0
	for i in 75:
		var was := now.pos
		_step(p, from)
		now = _person(p, q.key)
		quickest = maxf(quickest, now.pos.distance_to(was))
	assert_true((now.pos - q.pos).dot(f) > 0.6, "carried on (%.2f m)" % (now.pos - q.pos).dot(f))
	assert_true(quickest < 0.2, "not put there at once (%.2f m in a step)" % quickest)
	var back := from - now.pos
	assert_true(absf(angle_difference(now.yaw, atan2(-back.x, -back.y))) < 0.4, "and turned round to whoever struck them")
	return true


func test_a_fighter_struck_from_behind_is_knocked_on_and_turns_after() -> bool:
	var c := Combat.new(CombatWorld.new())
	c.invulnerable = true
	var e := Combat.Enemy.new()
	e.id = 1
	e.group = "civ:1"
	e.z = -1.0
	e.alerted = true
	c.enemies.append(e)
	# Facing north, away from the player south of them.
	e.heading = 0.0
	var p := Combat.PlayerState.make(0.0, 0.0, 0.0)
	var events: Array[Dictionary] = []
	assert_true(c.punch(p, events, [], "jab") == e, "the blow reaches them")
	c.update(DT, p)
	assert_near(e.heading, 0.0, 0.01, "they do not spin round in the same moment")
	for i in 12:
		c.update(DT, p)
	assert_true(e.z < -1.25, "knocked forward (%.2f m)" % (-1.0 - e.z))
	for i in 30:
		c.update(DT, p)
	assert_true(absf(angle_difference(e.heading, PI)) < 0.2, "then turned round to the player")
	return true
