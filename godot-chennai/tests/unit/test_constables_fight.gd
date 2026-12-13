extends TestCase
## Three constables against the player, hand to hand and with their guns, as the game runs it
## (`Combat` at 60 steps a second, `Fighters` for the legs): they fight, nobody stands in anybody,
## nobody runs on the spot (the owner, 10 and 11 Dec 2026).

const DT := 1.0 / 60.0


## A bare-handed fight of `seconds`: what happened.
func _fight(armed: bool, moving: bool, seconds: int) -> Dictionary:
	var c := Combat.new(CombatWorld.new())
	c.invulnerable = true
	c.set(&"_random", func() -> float: return 0.5)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	c._random = func() -> float: return rng.randf()
	for i in 3:
		var e := Combat.Enemy.new()
		e.id = i + 1
		e.group = Wanted.POLICE_GROUP + "t"
		e.x = -2.0 + 2.0 * i
		e.z = -9.0
		e.alerted = true
		e.armed = armed
		e.weapon = "pistol" if armed else "fists"
		e.health = 100000.0
		e.max_health = 100000.0
		c.enemies.append(e)
	var f := Fighters.make(c, null)
	f.load_models = false
	root.add_child(f)
	var p := Combat.PlayerState.make(0.0, 0.0, 0.0)
	var out := {"blows": 0, "shots": 0, "inside": 0, "on_spot": 0, "slide": 0, "pace_wrong": 0, "steps": 0, "near": 9.0, "pair": 9.0, "gap": 0.0, "shake": 0}
	var last: Dictionary[int, Vector2] = {}
	var ways: Dictionary[int, Vector2] = {}
	var trails: Dictionary[int, PackedVector2Array] = {}
	var quiet := 0.0
	for i in 60 * seconds:
		if moving:
			p.x += sin(i * 0.01) * 1.4 * DT
			p.z += cos(i * 0.013) * 1.4 * DT
			p.speed = 1.4
		p.heading = sin(i * 0.004) * 3.0
		var events: Array[Dictionary] = []
		if i % 50 == 0:
			c.punch(p, events)
		for ev: Dictionary in c.update(DT, p):
			if str(ev["type"]) == "enemyPunch":
				out["blows"] += 1
				out["gap"] = maxf(float(out["gap"]), quiet)
				quiet = 0.0
			elif str(ev["type"]) == "enemyShot":
				out["shots"] += 1
		quiet += DT
		f.after_step(DT)
		if i < 60 * 4:
			for e in c.enemies:
				last[e.id] = Vector2(e.x, e.z)
			continue
		for e in c.enemies:
			out["steps"] += 1
			var at := Vector2(e.x, e.z)
			var d := at - last[e.id]
			var pace: float = f._pace.get(e.id, 0.0)
			# How fast the body goes over a quarter of a second, as an eye sees it: somebody keeping up
			# with a walking player steps on some frames and not on others.
			var trail: PackedVector2Array = trails.get(e.id, PackedVector2Array())
			trail.append(at)
			if trail.size() > 16:
				trail.remove_at(0)
			trails[e.id] = trail
			var gone := at - trail[0]
			var way := 0.0
			for k in range(1, trail.size()):
				way += trail[k].distance_to(trail[k - 1])
			var real := way / DT / maxf(1.0, trail.size() - 1.0)
			if trail.size() == 16:
				if pace > 0.6 and real < pace * 0.4:
					out["on_spot"] += 1
				if real > 0.6 and pace < 0.3 and e.stun <= 0.0:
					out["pace_wrong"] += 1
				var off := absf(angle_difference(atan2(-gone.x, -gone.y), f.drawn_heading(e)))
				if gone.length() > 0.9 * way and real > 0.5 and e.windup < 0.0 and e.stun <= 0.0 and off > 0.8 and off < Fighters.BACKING:
					out["slide"] += 1
			if d.length() > 0.004:
				if ways.has(e.id) and ways[e.id].dot(d) < 0.0:
					out["shake"] += 1
				ways[e.id] = d
			var gap := at.distance_to(Vector2(p.x, p.z))
			out["near"] = minf(float(out["near"]), gap)
			if gap < 0.6:
				out["inside"] += 1
			for o in c.enemies:
				if o.id > e.id:
					out["pair"] = minf(float(out["pair"]), at.distance_to(Vector2(o.x, o.z)))
			last[e.id] = at
	f.queue_free()
	print("constables armed %s, player moving %s: %s" % [armed, moving, out])
	return out


func test_three_constables_fight() -> bool:
	for armed: bool in [false, true]:
		for moving: bool in [false, true]:
			var r := _fight(armed, moving, 30)
			var steps := float(int(r["steps"]))
			var what := "armed %s, moving %s" % [armed, moving]
			assert_true(int(r["blows"]) + int(r["shots"]) >= 8, "%s: they fight (%d blows, %d shots)" % [what, r["blows"], r["shots"]])
			assert_eq(int(r["inside"]), 0, "%s: none inside the player" % what)
			assert_true(float(r["pair"]) > 0.6, "%s: none inside another (%.2f m)" % [what, r["pair"]])
			assert_true(int(r["on_spot"]) < steps * 0.02, "%s: none runs on the spot (%d of %d)" % [what, r["on_spot"], r["steps"]])
			assert_true(int(r["pace_wrong"]) < steps * 0.03, "%s: none glides on standing legs (%d of %d)" % [what, r["pace_wrong"], r["steps"]])
			assert_true(int(r["slide"]) < steps * 0.03, "%s: none walks sideways on a forward walk (%d of %d)" % [what, r["slide"], r["steps"]])
			assert_true(int(r["shake"]) < steps * 0.02, "%s: none jitters (%d of %d)" % [what, r["shake"], r["steps"]])
	return true
