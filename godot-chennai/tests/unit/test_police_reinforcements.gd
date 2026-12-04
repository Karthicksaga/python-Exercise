extends TestCase
## The police keep coming (G-1012, G-1014; the owner's playtest of 4 Dec 2026: "after an officer
## dies more police must keep coming, carrying and using guns; at five stars many police try to kill
## the player"). `PoliceWiring` without the city, fed a player who keeps moving on foot in open
## ground: from three stars every officer out carries a gun; at five the officers on foot build up to
## the level's ten (within the preset's cap) and the cars to five; an officer killed stays dead and
## is replaced by a wave; below three stars nobody draws. Game time: the rules are stepped 1/60 s.

const STEP := 1.0 / 60.0


func _police(foot_cap: int = 10, car_cap: int = 5) -> PoliceWiring:
	var p := PoliceWiring.make(Combat.new(CombatWorld.new()))
	p.load_models = false
	p.foot_cap = foot_cap
	p.car_cap = car_cap
	root.add_child(p)
	return p


## The player walking a 4 m circle round the origin at 3 m/s (never still, so never arrested).
func _me(t: float) -> Dictionary:
	var a := t * 0.75
	return {"x": cos(a) * 4.0, "z": sin(a) * 4.0, "speed": 3.0, "vx": 0.0, "vz": 0.0, "on_foot": true, "vehicle_id": "", "vehicle_kind": "", "half_length": 0.0, "impact": 0.0, "allowed_kinds": []}


func _living(p: PoliceWiring) -> Array[Combat.Enemy]:
	var out: Array[Combat.Enemy] = []
	for o in p.officers():
		if o.health > 0.0:
			out.append(o)
	return out


## Run `seconds` at `stars` at least (a crime such as killing an officer may raise it; the level is
## never pulled back down); returns the most officers on foot seen at once. Every living officer is
## checked to carry a gun the rules can fire when `armed`, and the cars against the level in force.
func _run(p: PoliceWiring, stars: int, seconds: float, t0: float = 0.0, armed: bool = true) -> int:
	var most := 0
	var unarmed := 0
	for i in int(seconds / STEP):
		var t := t0 + i * STEP
		if p.wanted.stars < stars:
			p.set_stars(stars)
		var me := _me(t)
		p.step(STEP, me)
		var ps := Combat.PlayerState.make(float(me["x"]), float(me["z"]), 0.0)
		ps.speed = 3.0
		p.combat.update(STEP, ps)
		p.combat.health = Combat.PLAYER_MAX_HEALTH
		var living := _living(p)
		most = maxi(most, living.size())
		for o in living:
			if armed and not (o.armed and Combat.ENEMY_GUNS.has(o.weapon)):
				unarmed += 1
			elif not armed and o.armed:
				unarmed += 1
		check(p.cars().size() <= mini(p.car_cap, PoliceResponse.cars(p.wanted.stars)), "never more cars than the level brings (%d at %d stars)" % [p.cars().size(), p.wanted.stars])
	check(unarmed == 0, ("every officer out carries a gun" if armed else "nobody draws below three stars") + " (%d officer-steps wrong)" % unarmed)
	return most


func test_five_stars_bring_ten_armed_officers_and_five_cars() -> bool:
	var p := _police()
	p.set_stars(5)
	var most := _run(p, 5, 90.0)
	assert_true(most >= 8, "officers on foot build up towards ten (most at once %d)" % most)
	assert_true(most <= 10, "never more than the level's ten (%d)" % most)
	assert_true(p.waves_sent > 0, "reinforcements came on foot (%d waves)" % p.waves_sent)
	var weapons: Dictionary[String, bool] = {}
	for o in _living(p):
		weapons[o.weapon] = true
	assert_true(weapons.size() >= 2, "more than one kind of gun (%s)" % [weapons.keys()])
	p.queue_free()
	return true


func test_the_preset_cap_holds_on_a_low_phone() -> bool:
	var low := QualitySettings.TABLE[0] as Dictionary
	var cap := int(low["police_foot"])
	var p := _police(cap, int(low["police_cars"]))
	p.set_stars(5)
	var most := _run(p, 5, 60.0)
	assert_true(most <= cap, "within the Low preset's %d officers (%d)" % [cap, most])
	p.queue_free()
	return true


func test_an_officer_killed_stays_dead_and_more_come() -> bool:
	var p := _police()
	p.set_stars(3)
	_run(p, 3, 40.0)
	var living := _living(p)
	if not assert_true(living.size() > 0, "officers are out at three stars"):
		return true
	var victim := living[0]
	var at := Vector2(victim.x, victim.z)
	var waves := p.waves_sent
	var events: Array[Dictionary] = []
	p.combat._damage_enemy(victim, 1000.0, events)
	# Stays where they fell, never moves, never revives, until the rules take them off the field.
	var t := 40.0
	for i in int((Combat.DOWN_TIME - 0.2) / STEP):
		t += STEP
		var me := _me(t)
		p.step(STEP, me)
		p.combat.update(STEP, Combat.PlayerState.make(float(me["x"]), float(me["z"]), 0.0))
		p.combat.health = Combat.PLAYER_MAX_HEALTH
		check(victim.health <= 0.0, "never revives")
		check(Vector2(victim.x, victim.z).distance_to(at) < 0.001, "never moves")
	assert_true(p.combat.enemies.has(victim), "the body is still there just before the rules' DOWN_TIME")
	assert_true(p.wanted.stars >= 3, "killing an officer keeps the level up (%d)" % p.wanted.stars)
	_run(p, 3, 30.0, t)
	assert_false(p.combat.enemies.has(victim), "taken off the field (the figure stays as a body)")
	assert_true(p.waves_sent > waves or _living(p).size() >= living.size(), "replaced by more officers (waves %d -> %d)" % [waves, p.waves_sent])
	p.queue_free()
	return true


func test_below_three_stars_nobody_draws() -> bool:
	var p := _police()
	p.set_stars(2)
	_run(p, 2, 40.0, 0.0, false)
	assert_eq(p.waves_sent, 0, "no waves on foot below three stars")
	p.queue_free()
	return true


func test_a_dead_officers_gun_lies_there_to_be_picked_up() -> bool:
	var combat := Combat.new(CombatWorld.new())
	var drops := DroppedWeapons.make(combat)
	drops.load_models = false
	root.add_child(drops)
	var picked: Array[String] = []
	drops.picked.connect(func(w: String, _added: int) -> void: picked.append(w))
	drops.drop("fists", 0, 0.0, 0.0)
	assert_eq(drops.drops.size(), 0, "fists drop nothing")
	drops.drop("smg", PoliceResponse.drop_ammo("smg"), 5.0, 0.0)
	assert_false(combat.arsenal.has("smg"), "not carried before")
	drops.step(STEP, Vector2(0.0, 0.0), true)
	assert_eq(drops.drops.size(), 1, "out of reach: still lying there")
	drops.step(STEP, Vector2(5.0, 0.5), false)
	assert_eq(drops.drops.size(), 1, "not taken from a vehicle")
	var taken := drops.step(STEP, Vector2(5.0, 0.5), true)
	assert_eq(taken.size(), 1, "walked over on foot: taken")
	assert_true(combat.arsenal.has("smg"), "now carried")
	assert_eq(combat.arsenal.ammo_of("smg"), PoliceResponse.drop_ammo("smg"), "with the rounds it held")
	assert_eq(str(combat.arsenal.gun()["id"]), "smg", "and in hand")
	assert_eq(picked, ["smg"] as Array[String], "the wiring is told")
	for i in DroppedWeapons.MAX + 3:
		drops.drop("pistol", 12, 50.0 + i, 0.0)
	assert_eq(drops.drops.size(), DroppedWeapons.MAX, "at most MAX lie at once")
	for i in int((DroppedWeapons.STAY + 1.0) / 0.5):
		drops.step(0.5, Vector2(0.0, 0.0), true)
	assert_eq(drops.drops.size(), 0, "gone after their stay")
	drops.queue_free()
	return true
