## The death rules and the police response (G-1010 to G-1016; the owner's playtest of 4 Dec 2026):
## adults die through blows, bullets and vehicles with their own health; children never come to
## harm and never fight; some adults fight back (shopkeepers and guards more often, with a bat);
## five stars bring five cars and ten officers with pistols, shotguns and carbines; armed officers
## move, take cover when hit and fire only in turn.
extends "res://tests/unit/rules/combat_helpers.gd"


func _people() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/people/people.json"))
	var list: Array = data if data is Array else ((data as Dictionary).get("people", []) as Array)
	for e: Variant in list:
		if e is Dictionary:
			out.append(e as Dictionary)
	return out


func test_a_civilian_dies_by_a_gun_a_beating_or_a_fast_vehicle() -> bool:
	var r := NpcReactions.new()
	var shot := float(Weapons.spec("pistol")["damage"])
	var band := r.strike(1, shot, "pistol")
	# G-1160: a round that does not kill makes them reel (it was a knockout); only the dead fall.
	while band == NpcReactions.STAGGER:
		band = r.strike(1, shot, "pistol")
	eq(band, NpcReactions.DEAD, "shot until it is empty: dead")
	ok(NpcReactions.knocked_down(band) and NpcReactions.is_dead(band), "down for good")
	eq(NpcReactions.lie_seconds(band), INF, "never gets up")
	# Run down at city speed and caught again: the second hit kills.
	eq(r.vehicle_hit(2, 10.0, StreetHits.STAGGER_FROM, StreetHits.FALL_FROM), NpcReactions.FALL, "32 km/h knocks them down")
	var again := r.vehicle_hit(2, 10.0, StreetHits.STAGGER_FROM, StreetHits.FALL_FROM)
	while again == NpcReactions.FALL:
		again = r.vehicle_hit(2, 10.0, StreetHits.STAGGER_FROM, StreetHits.FALL_FROM)
	eq(again, NpcReactions.DEAD, "run down again: dead")
	eq(r.vehicle_hit(3, NpcReactions.VEHICLE_KILL_FROM + 1.0, StreetHits.STAGGER_FROM, StreetHits.FALL_FROM), NpcReactions.DEAD, "hit at 54 km/h: dead at once")
	# G-1283: from 50 km/h a fresh adult dies at once (a knockout got up after 6 s and read as the dead
	# coming back); just under it they are knocked out and get up, as before.
	eq(r.vehicle_hit(5, 50.0 / 3.6, StreetHits.STAGGER_FROM, StreetHits.FALL_FROM), NpcReactions.DEAD, "hit at 50 km/h: dead at once")
	eq(r.vehicle_hit(6, 47.0 / 3.6, StreetHits.STAGGER_FROM, StreetHits.FALL_FROM), NpcReactions.KO, "hit at 47 km/h: knocked out, not killed")
	eq(r.vehicle_hit(4, 0.5, StreetHits.STAGGER_FROM, StreetHits.FALL_FROM), &"", "a nudge does nothing")
	return true


func test_each_person_has_their_own_health() -> bool:
	var guard := NpcRules.health_of("security-guard", {"sex": "male", "age": "middle"})
	var gran := NpcRules.health_of("elderly-woman", {"sex": "female", "age": "elderly"})
	ok(guard > NpcRules.HEALTH and gran < NpcRules.HEALTH, "a guard takes more than most, an old woman less (%.0f, %.0f)" % [guard, gran])
	var r := NpcReactions.new()
	var jab := float(Weapons.spec("fists")["damage"])
	var blows_guard := 0
	var b := &""
	while b != NpcReactions.FALL and blows_guard < 50:
		b = r.strike(10, jab, "fists", "jab", guard)
		blows_guard += 1
	var blows_gran := 0
	b = &""
	while b != NpcReactions.FALL and blows_gran < 50:
		b = r.strike(11, jab, "fists", "jab", gran)
		blows_gran += 1
	ok(blows_guard > blows_gran, "the guard takes more blows to go down (%d, %d)" % [blows_guard, blows_gran])
	return true


func test_children_never_fight_and_unknown_people_never_do() -> bool:
	var minors := 0
	for e in _people():
		var id := str(e.get("id", ""))
		if not CastPicker.is_minor(e):
			continue
		minors += 1
		eq(NpcRules.courage_of(id, e), 0.0, "%s has no courage to fight" % id)
		for key in 200:
			no(NpcRules.fights_back(key, id, e, false), "%s never fights back" % id)
			no(NpcRules.intervenes(key, id, e, false), "%s never steps in" % id)
	ok(minors >= 6, "the cast's children and teens were checked (%d)" % minors)
	eq(NpcRules.courage_of("security-guard", {}), 0.0, "without cast data (age unknown): never lent to a fight")
	eq(NpcRules.courage_of("", {"sex": "male", "age": "middle"}), 0.0, "nobody: no courage")
	return true


func test_some_adults_fight_back_shopkeepers_more_often_and_fewer_against_a_gun() -> bool:
	var man := {"sex": "male", "age": "middle"}
	var woman := {"sex": "female", "age": "middle"}
	var counts := {"man": 0, "shop": 0, "woman": 0, "man_gun": 0}
	var n := 2000
	for key in n:
		counts["man"] = int(counts["man"]) + int(NpcRules.fights_back(key, "it-professional-m", man, false))
		counts["shop"] = int(counts["shop"]) + int(NpcRules.fights_back(key, "shopkeeper-m", man, false))
		counts["woman"] = int(counts["woman"]) + int(NpcRules.fights_back(key, "homemaker", woman, false))
		counts["man_gun"] = int(counts["man_gun"]) + int(NpcRules.fights_back(key, "it-professional-m", man, true))
	var share_man := float(counts["man"]) / n
	near(share_man, float(NpcRules.COURAGE_BY_SEX["male"]), 0.04, "a share of grown men fight back (%.2f)" % share_man)
	ok(int(counts["shop"]) > int(counts["man"]) * 2, "a shopkeeper defends far more often (%d, %d)" % [counts["shop"], counts["man"]])
	ok(int(counts["woman"]) < int(counts["man"]), "fewer women square up (%d, %d)" % [counts["woman"], counts["man"]])
	ok(int(counts["man_gun"]) < int(counts["man"]) / 2, "few step up to a gun (%d, %d)" % [counts["man_gun"], counts["man"]])
	eq(NpcRules.fights_back(17, "it-professional-m", man, false), NpcRules.fights_back(17, "it-professional-m", man, false), "the same person decides the same way")
	# G-1600: what is at hand at the shop, a blunt street prop (the stick was the bat before).
	eq(NpcRules.weapon_of("shopkeeper-m"), "broom", "a shopkeeper grabs the broom")
	ok(FightProps.is_prop(NpcRules.weapon_of("shopkeeper-m")), "a blunt prop, nothing sharp")
	eq(NpcRules.weapon_of("it-professional-m"), "fists", "an office worker uses his fists")
	no(NpcRules.intervenes(3, "it-professional-m", man, false), "only the brave step in for others")
	return true


func test_five_stars_bring_many_police_with_guns_within_the_phone_caps() -> bool:
	eq(PoliceResponse.cars(5), 5, "five cars at five stars")
	eq(PoliceResponse.officers(5), 10, "ten officers on foot")
	ok(PoliceResponse.shooters(5) >= 5, "five fire at once")
	ok(PoliceResponse.wave_every(5) > 0.0 and PoliceResponse.wave_size(5) > 0, "reinforcement waves")
	for s in Wanted.MAX_STARS:
		ok(PoliceResponse.officers(s + 1) >= PoliceResponse.officers(s), "more officers with each star (%d)" % (s + 1))
		ok(PoliceResponse.cars(s + 1) >= PoliceResponse.cars(s), "more cars with each star (%d)" % (s + 1))
	eq(PoliceResponse.weapon_for(2, 0), "fists", "below three stars nobody draws")
	eq(PoliceResponse.weapon_for(3, 1), "pistol", "pistols at three")
	var five: Dictionary[String, bool] = {}
	for slot in 10:
		var w := PoliceResponse.weapon_for(5, slot)
		ok(Combat.ENEMY_GUNS.has(w), "%s is a gun an officer can fire" % w)
		five[w] = true
	ok(five.has("smg") and five.has("shotgun") and five.has("pistol"), "pistols, shotguns and carbines at five (%s)" % [five.keys()])
	# Capped by the phone presets.
	var low := int((QualitySettings.TABLE[0] as Dictionary)["police_foot"])
	eq(PoliceResponse.foot_target(5, low), low, "the Low preset's cap holds")
	ok(low < 10, "and Low is below the full ten")
	for g: String in ["pistol", "shotgun", "smg"]:
		ok(PoliceResponse.drop_ammo(g) > 0, "a dropped %s holds rounds" % g)
	return true


func _officers(combat: Combat, n: int, weapon: String = "pistol") -> void:
	var spots: Array = []
	for i in n:
		var a := TAU * i / n
		spots.append(spot(sin(a) * 9.0, -cos(a) * 9.0, true, PoliceResponse.OFFICER_HEALTH, weapon))
	combat.spawn_group("police:t", spots)
	for e in combat.enemies:
		e.alerted = true
		e.cooldown = 0.0


func test_armed_officers_keep_moving_and_fire_only_in_turn() -> bool:
	var combat := Combat.new(open(), always(0.3))
	combat.police_shooters = 0
	_officers(combat, 4)
	var p := player()
	# "Never stand still": the ground each officer covers every second (strafing at their slot goes
	# back and forth, so it is the way walked, not where they end up).
	var last: Array[Vector2] = []
	for e in combat.enemies:
		last.append(Vector2(e.x, e.z))
	var shots := 0
	for second in 5:
		var walked: Array[float] = []
		walked.resize(combat.enemies.size())
		walked.fill(0.0)
		for frame in 60:
			shots += count_type(combat.update(1.0 / 60.0, p), "enemyShot")
			for i in combat.enemies.size():
				var now := Vector2(combat.enemies[i].x, combat.enemies[i].z)
				walked[i] += now.distance_to(last[i])
				last[i] = now
		for i in walked.size():
			ok(walked[i] > 0.5, "officer %d kept moving in second %d (%.2f m walked)" % [i, second, walked[i]])
	eq(shots, 0, "nobody fires when it is nobody's turn")
	combat.police_shooters = 2
	var events2 := step(combat, 6.0, p)
	ok(count_type(events2, "enemyShot") > 0, "the officers whose turn it is fire")
	return true


func test_an_officer_hit_runs_for_cover_the_player_cannot_see() -> bool:
	# Everything east of x = 2.5 is behind a wall from the player at the origin.
	var los := func(ax: float, _az: float, bx: float, _bz: float) -> bool: return ax < 2.5 and bx < 2.5
	var combat := Combat.new(CombatWorld.make(los), always(0.3))
	combat.spawn_group("police:t", [spot(0.0, -8.0, true, PoliceResponse.OFFICER_HEALTH, "pistol")])
	var e := combat.enemies[0]
	e.alerted = true
	step(combat, 0.3)
	e.since_hit = 0.0
	e.health = 60.0
	e.tactic_in = 0.0
	step(combat, 1.0 / 60.0)
	ok(e.cover_for > 0.0, "into cover after the hit")
	ok(e.cover_x >= 2.5, "where the player cannot see (x %.1f)" % e.cover_x)
	step(combat, 1.2)
	ok(e.x > 1.5, "and running there (x %.1f)" % e.x)
	return true
