## Street fights with the street's hard cases and their props (G-1600, G-1601; the owner, 8 Dec 2026:
## "make street fights rugged and engaging"): funny, blunt props that each feel like themselves (the
## pan floors, the broom sweeps, a stool cracks, a chappal is thrown and can be dodged), and hard
## cases who square up, guard, surround instead of queueing, are knocked out rather than killed by
## blows, give up and run, and drop a little cash (less than a job pays). No child is ever one.
## Pure rules, game time.
extends "res://tests/unit/rules/combat_helpers.gd"

const DT := 1.0 / 60.0


## A fight with one enemy at (x, z), made a hard case of `profile` (prop "" fists, "?" the profile's).
func _tough(profile: String, x: float, z: float, prop: String = "", random: Variant = null) -> Combat:
	var c := Combat.new(open(), random if random != null else always(0.99))
	c.spawn_group("row", [spot(x, z, false)])
	c.apply_profile(c.enemies[0], profile, prop)
	c.enemies[0].taunt = 0.0
	return c


## The heading from the enemy towards the player at the origin.
func _facing_origin(e: Combat.Enemy) -> float:
	return atan2(e.x, e.z)


func test_every_prop_is_blunt_original_and_complete() -> bool:
	for id in FightProps.IDS:
		ok(Weapons.is_weapon(id), "%s is a weapon" % id)
		var w := Weapons.spec(id)
		eq(str(w["kind"]), "melee", "%s is swung" % id)
		eq(str(w["id"]), id, "%s spec id" % id)
		ok(WeaponModels.IDS.has(StringName(id)), "%s has a model" % id)
		ok(WeaponModels.hold_kind(StringName(id)) != &"", "%s has a hold" % id)
		ok(PropSounds.MATERIALS.has(FightProps.sound(id)), "%s has a hit sound (%s)" % [id, FightProps.sound(id)])
		eq(FightProps.feel(id).keys().size(), (MeleeFeel.BLOWS["jab"] as Dictionary).keys().size(), "%s has a whole feel" % id)
		for k: String in (MeleeFeel.BLOWS["jab"] as Dictionary):
			ok(FightProps.feel(id).has(k), "%s feel has %s" % [id, k])
		ok(float(w["damage"]) > 0.0 and float(w["damage"]) <= 50.0, "%s hits no harder than the bat (%.0f)" % [id, float(w["damage"])])
		eq(Strikes.strike_kind(id), "bat", "%s is swung like the bat" % id)
		ok(Strikes.windup(id) > 0.0 and Strikes.recover(id) > 0.0, "%s has its own timing" % id)
		for banned: String in ["knife", "sickle", "blade", "machete", "bottle", "glass", "sword", "axe", "spear", "stump", "aruval"]:
			no(id.contains(banned), "%s is nothing sharp" % id)
			no(str(w["name"]).to_lower().contains(banned), "%s's name is nothing sharp" % id)
	no(Weapons.is_weapon("bottle"), "the broken bottle is gone")
	return true


func test_no_two_props_feel_the_same() -> bool:
	var seen := {}
	for id in FightProps.IDS:
		var w := Weapons.spec(id)
		var key := "%.0f/%.2f/%.2f/%s/%s" % [float(w["damage"]), FightProps.windup(id), float(w["stun"]), FightProps.sound(id), str(FightProps.feel(id))]
		no(seen.has(key), "%s differs from %s" % [id, str(seen.get(key, ""))])
		seen[key] = id
	ok(FightProps.windup("pan") > FightProps.windup("chappal") * 3.0, "the pan is a big slow swing, the chappal a slap")
	ok(FightProps.enemy_windup("pan") > FightProps.enemy_windup("ladle"), "a fighter's pan is the longer tell")
	return true


func test_the_pan_floors_a_standing_fighter_and_the_ladle_does_not() -> bool:
	for prop: String in ["pan", "ladle"]:
		var c := Combat.new(open(), always(0.99))
		c.spawn_group("g", [spot(0.0, -1.2, false, 300.0)])
		c.arsenal.give(prop)
		var events: Array[Dictionary] = []
		var got: Variant = c.punch(player(), events)
		ok(got is Combat.Enemy, "%s lands" % prop)
		var hit := find(events, "enemyHit")
		eq(str(hit.get("move", "")), prop, "the blow is the %s's own" % prop)
		eq(str(hit.get("weapon", "")), prop, "struck with the %s" % prop)
		if prop == "pan":
			ok(c.enemies[0].floored > 0.0, "the pan takes them off their feet")
		else:
			eq(c.enemies[0].floored, 0.0, "the ladle only rocks them")
	return true


func test_the_broom_sweeps_everyone_in_front_and_fists_hit_one() -> bool:
	for prop: String in ["broom", ""]:
		var c := Combat.new(open(), always(0.99))
		c.spawn_group("g", [spot(-0.45, -1.5, false, 300.0), spot(0.45, -1.5, false, 300.0)])
		if prop != "":
			c.arsenal.give(prop)
		var events: Array[Dictionary] = []
		c.punch(player(), events)
		eq(count_type(events, "enemyHit"), 2 if prop == "broom" else 1, "%s hits %s" % [prop if prop != "" else "fists", "both" if prop == "broom" else "one"])
	return true


func test_a_tiffin_box_bursts_after_four_hits_and_the_hand_is_empty() -> bool:
	var c := Combat.new(open(), always(0.99))
	c.spawn_group("g", [spot(0.0, -1.2, false, 900.0)])
	c.enemies[0].cooldown = 999.0
	eq(c.arsenal.give("tiffin"), 0, "a prop has no rounds")
	eq(c.arsenal.prop, "tiffin", "in hand")
	var broke := 0
	for i in FightProps.uses("tiffin"):
		var events: Array[Dictionary] = []
		ok(c.punch(player(), events) is Combat.Enemy, "hit %d lands" % (i + 1))
		broke += count_type(events, "propBroke")
		c.arsenal.tick(2.0)
		c.enemies[0].stun = 0.0
	eq(broke, 1, "it broke once, on the last hit")
	eq(c.arsenal.prop, "", "the hand is empty")
	eq(str(c.arsenal.melee()["id"]), "fists", "fists again")
	return true


func test_props_are_held_not_owned_and_never_saved() -> bool:
	var a := Arsenal.new()
	a.give("stool")
	no(a.has("stool"), "a prop is not owned")
	eq(str(a.melee()["id"]), "stool", "but it is swung")
	ok(not a.save().has("stool") and not str(a.save()).contains("stool"), "and not saved")
	eq(a.take_prop("ladle"), "stool", "taking another lets the first go")
	eq(a.drop_prop(), "ladle", "dropped")
	eq(str(a.melee()["id"]), "fists", "hands free")
	return true


func test_a_chappal_is_thrown_at_a_fighter_out_of_reach_and_hits() -> bool:
	var c := Combat.new(open(), always(0.99))
	c.spawn_group("g", [spot(0.0, -6.0, false, 300.0)])
	c.enemies[0].cooldown = 999.0
	c.arsenal.give("chappal")
	var events: Array[Dictionary] = []
	var got: Variant = c.punch(player(), events, [], "", {"enemy": c.enemies[0].id})
	eq(got, null, "no blow in reach")
	ok(has_type(events, "propThrown"), "thrown")
	eq(c.projectiles.size(), 1, "in the air")
	eq(c.arsenal.prop, "", "out of the hand")
	var after := step(c, 1.0)
	var hit := find(after, "enemyHit")
	eq(str(hit.get("weapon", "")), "chappal", "it hits them")
	var landed := find(after, "propLanded")
	ok(not landed.is_empty() and str(landed["prop"]) == "chappal", "and lies where it fell, to be picked up")
	eq(c.projectiles.size(), 0, "nothing left in the air")
	return true


## An auto driver throws his chappal from out of reach: the wind-up is the tell, a dodge lets it fly
## past, standing still takes it, a block softens it.
func test_a_thrown_chappal_is_telegraphed_and_can_be_dodged_or_blocked() -> bool:
	for answer: String in ["dodge", "take", "block"]:
		var c := _tough("auto_driver", 0.0, -7.0, "chappal")
		var e := c.enemies[0]
		e.alerted = true
		eq(e.throws, 1, "one chappal to throw")
		var p := player({"blocking": answer == "block"})
		var events: Array = []
		var tell := {}
		for i in 120:
			var evs := c.update(DT, p)
			events.append_array(evs)
			tell = find(evs, "enemyWindup")
			if not tell.is_empty():
				break
		eq(str(tell.get("move", "")), "throw", "%s: the throw is wound up first" % answer)
		ok(float(tell.get("windup", 0.0)) >= 0.6, "%s: a readable tell (%.2f s)" % [answer, float(tell.get("windup", 0.0))])
		no(has_type(events, "propHitPlayer"), "%s: nothing flies during the tell" % answer)
		var thrown := false
		for i in 60:
			if has_type(c.update(DT, p), "enemyThrow"):
				thrown = true
				break
		ok(thrown, "%s: thrown" % answer)
		# Wait until it is close, then answer.
		for i in 60:
			if c.projectiles.is_empty():
				break
			var pr: Dictionary = c.projectiles[0]
			if Vector2(float(pr["x"]), float(pr["z"])).length() < 1.6:
				break
			c.update(DT, p)
		var before := c.health
		if answer == "dodge":
			ok(c.dodge(), "dodged")
		var out := step(c, 0.5, p)
		if answer == "dodge":
			ok(has_type(out, "dodged"), "it flies past")
			no(has_type(out, "propHitPlayer"), "and does not hit")
			eq(c.health, before, "no harm")
		else:
			ok(has_type(out, "propHitPlayer"), "%s: it hits" % answer)
			var hurt := before - c.health
			if answer == "block":
				ok(has_type(out, "blocked") and hurt < FightProps.THROW_DAMAGE * 0.5, "blocked: softened (%.1f)" % hurt)
			else:
				ok(absf(hurt - FightProps.THROW_DAMAGE * 0.5) < 0.01, "taken: a sting (%.1f)" % hurt)
		eq(e.weapon, "fists", "%s: his hand is empty after" % answer)
	return true


func test_a_hard_case_guards_light_blows_from_the_front_but_not_three_in_a_row() -> bool:
	var c := _tough("rowdy", 0.0, -1.2, "", always(0.0))
	var e := c.enemies[0]
	e.heading = _facing_origin(e)
	e.health = 300.0
	e.max_health = 300.0
	var kinds: Array[String] = []
	var after_two := 0.0
	for i in 3:
		e.cooldown = 999.0
		e.stun = 0.0
		var events: Array[Dictionary] = []
		c.punch(player(), events, [], "jab")
		kinds.append("blocked" if has_type(events, "enemyBlocked") else ("hit" if has_type(events, "enemyHit") else "miss"))
		c.arsenal.tick(2.0)
		if i == 1:
			after_two = e.health
	eq(kinds, ["blocked", "blocked", "hit"] as Array[String], "two blocked, then the guard drops")
	var jab := float(Weapons.spec("fists")["damage"])
	ok(300.0 - after_two <= jab * 2.0 * StreetToughs.GUARD_SHARE + 0.01, "two blocked blows did a quarter each (%.1f)" % (300.0 - after_two))
	ok(after_two - e.health > jab * 0.9, "the third went through (%.1f)" % (after_two - e.health))
	# From behind, never guarded.
	var c2 := _tough("rowdy", 0.0, -1.2, "", always(0.0))
	var e2 := c2.enemies[0]
	e2.heading = _facing_origin(e2) + PI
	var ev2: Array[Dictionary] = []
	c2.punch(player(), ev2, [], "jab")
	no(has_type(ev2, "enemyBlocked"), "a blow from behind goes through")
	# A kick goes through a guard.
	var c3 := _tough("rowdy", 0.0, -1.2, "", always(0.0))
	c3.enemies[0].heading = _facing_origin(c3.enemies[0])
	var ev3: Array[Dictionary] = []
	c3.kick(player(), "front_kick", ev3)
	no(has_type(ev3, "enemyBlocked"), "a kick breaks the guard")
	# A plain street thug (no profile) never guards: the old fights are unchanged.
	var c4 := Combat.new(open(), always(0.0))
	c4.spawn_group("g", [spot(0.0, -1.2, false)])
	c4.enemies[0].heading = _facing_origin(c4.enemies[0])
	var ev4: Array[Dictionary] = []
	c4.punch(player(), ev4, [], "jab")
	no(has_type(ev4, "enemyBlocked"), "an ordinary thug does not guard")
	return true


func test_a_hard_case_is_knocked_out_by_blows_not_killed_then_gets_up_and_runs() -> bool:
	var c := _tough("rowdy", 0.0, -1.2, "stool")
	var e := c.enemies[0]
	e.health = 10.0
	var events: Array[Dictionary] = []
	c.punch(player(), events, [], "jab")
	no(has_type(events, "enemyDown"), "not killed")
	ok(has_type(events, "enemyKnockedOut"), "knocked out")
	ok(e.health > 0.0 and e.floored > 0.0, "down a while")
	var dropped := find(events, "enemyDropped")
	eq(str(dropped.get("weapon", "")), "stool", "the stool falls from his hand")
	eq(e.weapon, "fists", "his hand is empty")
	var cash := find(events, "cashDropped")
	ok(int(cash.get("amount", 0)) >= 10, "some cash falls (%d)" % int(cash.get("amount", 0)))
	var later := step(c, StreetToughs.KO_FOR + 0.2)
	ok(has_type(later, "enemyGaveUp"), "up again, he gives up")
	ok(e.fleeing >= 0.0 and not e.alerted, "and runs")
	var gone := step(c, StreetToughs.FLEE_FOR + 0.5)
	ok(has_type(gone, "enemyFled"), "gone")
	eq(c.enemies.size(), 0, "off the field")
	# A gun still kills.
	var g := _tough("rowdy", 0.0, -4.0)
	g.enemies[0].health = 5.0
	g.arsenal.give("pistol")
	var shot: Array[Dictionary] = []
	g.shoot(player(), shot, [], g.enemies[0])
	ok(has_type(shot, "enemyDown"), "shot, he dies like anyone")
	return true


func test_cash_falls_once_and_a_whole_group_drops_less_than_a_job_pays() -> bool:
	var c := _tough("rowdy", 0.0, -1.2)
	var e := c.enemies[0]
	e.health = 300.0
	e.max_health = 300.0
	e.floors_to_quit = 9
	e.give_up_below = 0.0
	e.morale = 0.0
	var drops := 0
	for i in 3:
		e.cooldown = 999.0
		c.arsenal.give("pan")
		var events: Array[Dictionary] = []
		c.punch(player(), events)
		drops += count_type(events, "cashDropped")
		e.floored = 0.0
		e.stun = 0.0
		c.arsenal.tick(2.0)
	eq(e.knockdowns, 3, "floored three times")
	eq(drops, 1, "the cash fell once")
	eq(e.cash, 0, "nothing left to drop")
	# The vendor drops nothing (defending a stall is not a mugging).
	for k in 50:
		eq(StreetToughs.cash_of("vendor", k), 0, "a vendor has no cash to drop")
	var content := GameContent.load_file()
	var least := 1 << 30
	for j in content.jobs:
		least = mini(least, j.payout)
	ok(content.jobs.size() > 0, "jobs read")
	ok(StreetToughs.most_cash_per_group() < least, "a whole group's cash (%d) is less than the least a job pays (%d)" % [StreetToughs.most_cash_per_group(), least])
	for k in 200:
		for profile: String in StreetToughs.PROFILES:
			ok(StreetToughs.cash_of(profile, k) * StreetToughs.GROUP_MAX < least, "%s %d" % [profile, k])
	ok(Wanted.CRIMES.has("looting"), "picking it up is a crime when seen")
	return true


func test_a_rowdy_squares_up_first_and_the_first_blow_starts_it() -> bool:
	var c := Combat.new(open(), always(0.99))
	c.spawn_group("row", [spot(0.0, -8.0, false), spot(1.0, -8.5, false)])
	for e in c.enemies:
		c.apply_profile(e, "rowdy", "")
		e.alerted = true
	var p := player()
	var events := step(c, 2.0, p)
	eq(count_type(events, "enemyTaunt"), 2, "each shouts once")
	no(has_type(events, "enemyWindup"), "no blow while squaring up")
	var near := Vector2(c.enemies[0].x, c.enemies[0].z).length()
	ok(near < 4.0, "he walks up into the player's face (%.1f m)" % near)
	ok(near >= StreetToughs.TAUNT_DISTANCE - 0.3, "and stands there")
	# The first blow ends it for the whole group (the player steps up to him).
	var hit: Array[Dictionary] = []
	var him := Vector2(c.enemies[0].x, c.enemies[0].z)
	var mine := him.normalized() * (him.length() - 1.2)
	p.x = mine.x
	p.z = mine.y
	p.heading = atan2(-(him.x - p.x), -(him.y - p.z))
	c.punch(p, hit, [], "jab", {"enemy": c.enemies[0].id})
	eq(count_type(hit, "enemyTauntOver"), 2, "the first blow starts the fight for both")
	for e in c.enemies:
		eq(e.taunt, 0.0, "no more squaring up")
	# Left alone, the squaring up runs out and the fight starts by itself.
	var c2 := Combat.new(open(), always(0.99))
	c2.spawn_group("row", [spot(0.0, -3.0, false)])
	c2.apply_profile(c2.enemies[0], "rowdy", "")
	c2.enemies[0].alerted = true
	var later := step(c2, float(StreetToughs.PROFILES["rowdy"]["taunt"]) + 2.5)
	ok(has_type(later, "enemyTauntOver") and has_type(later, "enemyWindup"), "then he swings")
	return true


func test_hurt_past_his_nerve_he_gives_up_and_runs_and_stops_fighting() -> bool:
	var c := _tough("rowdy", 0.0, -1.2)
	var e := c.enemies[0]
	e.health = 30.0
	c.arsenal.give("ladle")
	var events: Array[Dictionary] = []
	c.punch(player(), events)
	ok(e.health > 0.0, "still standing")
	ok(has_type(events, "enemyGaveUp"), "under his nerve he gives up")
	var ran := step(c, 2.0)
	no(has_type(ran, "enemyWindup"), "a man running throws no blows")
	ok(Vector2(e.x, e.z).length() > 5.0, "he runs off (%.1f m)" % Vector2(e.x, e.z).length())
	return true


func test_with_half_the_group_down_the_hurt_ones_run() -> bool:
	var c := Combat.new(open(), always(0.99))
	c.spawn_group("row", [spot(-1.0, -5.0, false), spot(1.0, -5.0, false), spot(0.0, -6.0, false)])
	for e in c.enemies:
		c.apply_profile(e, "rowdy", "")
		e.taunt = 0.0
	c.enemies[0].health = 1.0
	c.enemies[1].health = 1.0
	c.enemies[2].health = 50.0
	c.arsenal.give("pistol")
	var events: Array[Dictionary] = []
	c.shoot(player(), events, [], c.enemies[0])
	no(has_type(events, "enemyGaveUp"), "one down is not enough")
	c.arsenal.tick(2.0)
	c.shoot(player(), events, [], c.enemies[1])
	ok(has_type(events, "enemyGaveUp"), "two of three down: the hurt one runs")
	ok(c.enemies[2].fleeing >= 0.0, "the third is running")
	return true


## Four hard cases: two attack at once, the others take places round the player instead of queueing.
func test_hard_cases_surround_and_only_two_attack_at_once() -> bool:
	var c := Combat.new(open(), always(0.5))
	c.invulnerable = true
	c.spawn_group("row", [spot(0.0, -9.0, false), spot(0.6, -9.5, false), spot(-0.6, -9.5, false), spot(0.0, -10.0, false)])
	for e in c.enemies:
		c.apply_profile(e, "rowdy", "")
		e.taunt = 0.0
		e.alerted = true
		e.guard = 0.0
	var p := player()
	var most := 0
	for i in roundi(8.0 / DT):
		c.update(DT, p)
		var winding := 0
		for e in c.enemies:
			if e.windup >= 0.0:
				winding += 1
		most = maxi(most, winding)
	ok(most <= 2, "never more than two winding up at once (%d)" % most)
	var waiting: Array[float] = []
	var all_bearings: Array[float] = []
	for e in c.enemies:
		var b := atan2(-(e.x - p.x), -(e.z - p.z))
		all_bearings.append(b)
		if c._slots.has(e.id):
			waiting.append(b)
			var r := Vector2(e.x, e.z).length()
			ok(absf(r - float(Melee.COMBAT_FEEL["circle_at"])) < 1.6, "a waiting one holds the ring (%.1f m)" % r)
	eq(waiting.size(), 2, "two wait")
	var spread := INF
	for i in all_bearings.size():
		for j in range(i + 1, all_bearings.size()):
			spread = minf(spread, absf(wrapf(all_bearings[i] - all_bearings[j], -PI, PI)))
	var w_gap := absf(wrapf(waiting[0] - waiting[1], -PI, PI)) if waiting.size() == 2 else 0.0
	ok(w_gap > 1.2, "the waiting ones stand apart round the player (%.2f rad)" % w_gap)
	# They came from one side; after surrounding, someone stands behind the player.
	var behind := false
	for b in all_bearings:
		if absf(wrapf(b - (p.heading + PI), -PI, PI)) < PI / 2.0:
			behind = true
	ok(behind, "someone works round behind (min spread %.2f rad)" % spread)
	return true


## No child is ever a hard case or a trouble-maker: the trouble cast is grown men, and a child has
## no courage (`NpcRules.courage_of`) to be lent at all.
func test_no_child_is_ever_in_trouble() -> bool:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/people/people.json"))
	var list: Array = data if data is Array else ((data as Dictionary).get("people", []) as Array)
	var by_id := {}
	for e: Variant in list:
		if e is Dictionary:
			by_id[str((e as Dictionary).get("id", ""))] = e
	for who in StreetToughs.TROUBLE_CAST:
		if by_id.has(who):
			no(CastPicker.is_minor(by_id[who] as Dictionary), "%s is grown" % who)
	for who: String in StreetToughs.PROFILE_BY_PERSON:
		if by_id.has(who):
			no(CastPicker.is_minor(by_id[who] as Dictionary), "%s is grown" % who)
	var minors := 0
	for id: String in by_id:
		var e: Dictionary = by_id[id]
		if CastPicker.is_minor(e):
			minors += 1
			no(StreetToughs.TROUBLE_CAST.has(id), "%s never starts trouble" % id)
			eq(NpcRules.courage_of(id, e), 0.0, "%s has no courage to be lent" % id)
	ok(minors >= 6, "the cast's children checked (%d)" % minors)
	return true


## `FightSafety.protected` keeps every minor and every student (whatever age the cast gives) and
## anyone unknown out of every fight: no courage to fight or be lent, never a trouble-maker or a
## hard case, so never a target or a source of cash.
func test_minors_and_students_are_protected_from_every_fight() -> bool:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/people/people.json"))
	var list: Array = data if data is Array else ((data as Dictionary).get("people", []) as Array)
	var protected := 0
	for v: Variant in list:
		if not (v is Dictionary):
			continue
		var e: Dictionary = v
		var id := str(e.get("id", ""))
		var must := CastPicker.is_minor(e) or id.contains("student") or id.contains("school")
		eq(FightSafety.protected(id, e), must, "%s protected: %s" % [id, must])
		if must:
			protected += 1
			eq(NpcRules.courage_of(id, e), 0.0, "%s never fights or is lent" % id)
			no(StreetToughs.TROUBLE_CAST.has(id), "%s never starts trouble" % id)
			no(StreetToughs.PROFILE_BY_PERSON.has(id), "%s is never a hard case" % id)
			for key in 50:
				no(NpcRules.fights_back(key, id, e, false), "%s never fights back" % id)
	ok(protected >= 10, "children, teens and students checked (%d)" % protected)
	ok(FightSafety.protected("", {}), "nobody known: protected")
	ok(FightSafety.protected("young-man", {}), "no cast entry: protected")
	return true


## No student or minor drives traffic, so none is ever carjacked, robbed of a vehicle or knocked off
## one; and the AI's student rule is the combat rule's (G-1604).
func test_no_student_or_minor_drives() -> bool:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/people/people.json"))
	var list: Array = data if data is Array else ((data as Dictionary).get("people", []) as Array)
	var people: Array[Dictionary] = []
	for v: Variant in list:
		if v is Dictionary:
			people.append(v as Dictionary)
	var cast := CastPicker.create(people)
	for e in people:
		var id := str(e.get("id", ""))
		eq(CastPicker.is_minor(e) or CastPicker.is_student(e), FightSafety.protected(id, e), "%s: one rule" % id)
	var kinds: Array[StringName] = []
	kinds.assign(CastPicker.DRIVER_ROLES.keys())
	var drivers := cast.drivers_of(kinds)
	ok(drivers.size() > 0, "there are drivers")
	for id in drivers:
		no(FightSafety.protected(id, cast.entry(id)), "%s drives: an adult, not a student" % id)
	return true


## Nothing sharp is ever a weapon (the owner, 8 Dec 2026: "no knives or sharp weapons"): the whole
## weapon list, the street props, what bystanders grab and every model a hand can hold.
func test_nothing_anyone_holds_is_sharp() -> bool:
	var held: Array[String] = []
	held.append_array(Weapons.IDS)
	held.append_array(FightProps.IDS)
	for w: Variant in NpcRules.FIGHT_WEAPON.values():
		held.append(str(w))
	for id in WeaponModels.IDS:
		held.append(String(id))
	for id in held:
		ok(id == "fists" or Weapons.is_weapon(id) or WeaponModels.IDS.has(StringName(id)), "%s is a known weapon" % id)
		for banned: String in ["knife", "knives", "sickle", "blade", "machete", "aruval", "dagger", "sword", "axe", "spike", "bottle", "glass", "razor", "cutter"]:
			no(id.contains(banned), "%s is not sharp" % id)
	return true


## Every fighter of the trouble cast is a male cast member who exists (no typo that would make a
## profile fall back on someone unexpected).
func test_the_trouble_cast_exists() -> bool:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/people/people.json"))
	var list: Array = data if data is Array else ((data as Dictionary).get("people", []) as Array)
	var ids := {}
	for e: Variant in list:
		if e is Dictionary:
			ids[str((e as Dictionary).get("id", ""))] = true
	for who in StreetToughs.TROUBLE_CAST:
		ok(ids.has(who), "%s is in the cast" % who)
	return true


func find(events: Array, t: String) -> Dictionary:
	for ev: Variant in events:
		if ev is Dictionary and str((ev as Dictionary).get("type", "")) == t:
			return ev
	return {}
