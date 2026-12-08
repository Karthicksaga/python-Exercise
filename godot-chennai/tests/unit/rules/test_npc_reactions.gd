## The game's one rule set for people hurt (`NpcReactions`, G-884): blows wear a civilian down
## (flinch, stagger, fall, knockout, and since G-1010 death), vehicles by speed, fighters by the
## fight's flags, the voice of each band, how long they lie and run, who shouts, and a pitch for each
## person.
extends "res://tests/unit/rules/combat_helpers.gd"


func test_its_numbers_are_the_combat_rules_numbers() -> bool:
	eq(NpcReactions.HEALTH, float(Melee.COMBAT_FEEL["civilian_health"]), "a civilian's health")
	eq(NpcReactions.VEHICLE_KO_FROM, float(PedestrianHits.PEDESTRIAN_HIT["killed_from"]), "the worst vehicle band")
	eq(NpcReactions.LIE, StreetHits.LIE, "lying as long as a person a vehicle knocked down")
	eq(NpcReactions.BYSTANDER_REACH, StreetHits.BYSTANDER_REACH, "the street's bystanders")
	return true


func test_a_jab_flinches_a_fresh_adult_and_the_next_blow_drops_them() -> bool:
	var r := NpcReactions.new()
	var jab := float(Weapons.spec("fists")["damage"])
	eq(r.strike(7, jab, "fists", "jab"), NpcReactions.FLINCH, "a jab on a fresh adult")
	ok(r.health_of(7) < NpcReactions.HEALTH, "worn down")
	eq(r.strike(7, jab, "fists", "cross"), NpcReactions.FALL, "the cross that empties them knocks them down")
	# Changed on purpose (G-1010, the owner's playtest of 4 Dec 2026: "a pedestrian I hit gets up
	# after a couple of minutes"): someone knocked down no longer gets up as a fresh person but hurt,
	# with `NpcRules.DOWN_RECOVER_SHARE` of their health, so a beating can end a life.
	eq(r.health_of(7), NpcReactions.HEALTH * NpcRules.DOWN_RECOVER_SHARE, "down and up again, hurt")
	ok(r.was_down(7), "remembered as knocked down")
	var b := r.strike(7, jab, "fists", "jab")
	while b != NpcReactions.DEAD and b != NpcReactions.FALL:
		b = r.strike(7, jab, "fists", "jab")
	eq(b, NpcReactions.DEAD, "beaten again until it is empty: dead, not knocked down a second time")
	eq(r.health_of(7), NpcReactions.HEALTH, "the dead are forgotten (the id may be a new person later)")
	return true


func test_heavy_blows_stagger_and_the_bat_then_drops() -> bool:
	var r := NpcReactions.new()
	var fist := float(Weapons.spec("fists")["damage"])
	eq(r.strike(1, fist * float(Melee.COMBAT_FEEL["combo"]["hook"]), "fists", "hook"), NpcReactions.STAGGER, "a hook reels them back")
	eq(r.strike(2, fist * 1.15, "fists", "front_kick"), NpcReactions.STAGGER, "a front kick too")
	eq(r.strike(3, float(Weapons.spec("bat")["damage"]), "bat", "bat"), NpcReactions.STAGGER, "the bat's first swing")
	eq(r.strike(3, float(Weapons.spec("bat")["damage"]), "bat", "bat"), NpcReactions.FALL, "the second knocks them down")
	return true


func test_only_the_dead_fall_to_a_gun_and_people_heal_when_left_alone() -> bool:
	var r := NpcReactions.new()
	var shot := float(Weapons.spec("pistol")["damage"])
	# Changed on purpose twice. G-1010 (the owner: "adults must be able to die, health through hits,
	# guns and vehicles"): the round that empties a person kills. G-1160 (the owner's play test of
	# 6 Dec 2026: "they die, but after some time they are coming back"): a round that does not kill
	# no longer puts them down wounded to get up 6 s later (it read as the dead getting up); they
	# reel and run, hurt. Only the dead fall to a gun. Nothing graphic: they lie still.
	eq(r.strike(5, shot, "pistol"), NpcReactions.STAGGER, "a first round: hit, they reel and keep their feet")
	ok(not NpcReactions.knocked_down(NpcReactions.STAGGER), "not off their feet")
	ok(r.health_of(5) < NpcReactions.HEALTH, "and hurt")
	eq(r.strike(5, shot, "pistol"), NpcReactions.DEAD, "a second: dead, nothing graphic")
	eq(r.strike(6, 34.0, "fists", "jab"), NpcReactions.FLINCH, "someone else")
	r.advance(NpcReactions.HEAL_AFTER + 0.5)
	eq(r.strike(6, 34.0, "fists", "jab"), NpcReactions.FLINCH, "left alone, fresh again: a jab only flinches")
	return true


func test_it_remembers_a_street_fight_not_a_census() -> bool:
	var r := NpcReactions.new()
	for i in NpcReactions.REMEMBER + 20:
		r.advance(0.01)
		r.strike(i, 10.0, "fists", "jab")
	ok(r.health_of(0) == NpcReactions.HEALTH, "the oldest forgotten")
	ok(r.health_of(NpcReactions.REMEMBER + 19) < NpcReactions.HEALTH, "the latest remembered")
	return true


func test_vehicles_go_by_speed_and_fighters_by_the_fights_flags() -> bool:
	eq(NpcReactions.vehicle_band(0.5, StreetHits.STAGGER_FROM, StreetHits.FALL_FROM), &"", "too slow to count")
	eq(NpcReactions.vehicle_band(2.5, StreetHits.STAGGER_FROM, StreetHits.FALL_FROM), NpcReactions.STAGGER, "9 km/h")
	eq(NpcReactions.vehicle_band(9.0, StreetHits.STAGGER_FROM, StreetHits.FALL_FROM), NpcReactions.FALL, "32 km/h")
	# G-1283: 54 km/h kills (it was a knockout that got up after 6 s, read as the dead coming back);
	# 45-50 km/h is still a knockout.
	eq(NpcReactions.vehicle_band(13.0, StreetHits.STAGGER_FROM, StreetHits.FALL_FROM), NpcReactions.KO, "47 km/h")
	eq(NpcReactions.vehicle_band(15.0, StreetHits.STAGGER_FROM, StreetHits.FALL_FROM), NpcReactions.DEAD, "54 km/h")
	eq(NpcReactions.vehicle_band(NpcReactions.VEHICLE_KILL_FROM, StreetHits.STAGGER_FROM, StreetHits.FALL_FROM), NpcReactions.DEAD, "50 km/h and over kills (G-1010, G-1283)")
	eq(NpcReactions.vehicle_band(NpcReactions.VEHICLE_KILL_FROM - 0.05, StreetHits.STAGGER_FROM, StreetHits.FALL_FROM), NpcReactions.KO, "just under 50 km/h does not")
	eq(NpcReactions.enemy_band(false, false, false), NpcReactions.FLINCH, "a light blow on a fighter")
	eq(NpcReactions.enemy_band(true, false, false), NpcReactions.STAGGER, "a heavy one")
	eq(NpcReactions.enemy_band(false, true, false), NpcReactions.STAGGER, "a counter")
	eq(NpcReactions.enemy_band(false, false, true), NpcReactions.KO, "the last one")
	return true


func test_voices_lying_running_and_shouting_by_band() -> bool:
	eq(NpcReactions.voice(NpcReactions.FLINCH), NpcReactions.PAIN, "a flinch grunts")
	eq(NpcReactions.voice(NpcReactions.STAGGER), NpcReactions.PAIN, "a stagger grunts")
	eq(NpcReactions.voice(NpcReactions.STAGGER, true), NpcReactions.PANIC, "a vehicle's stagger yelps")
	eq(NpcReactions.voice(NpcReactions.FALL), NpcReactions.PANIC, "going over yelps")
	eq(NpcReactions.voice(NpcReactions.KO), NpcReactions.DOWN, "knocked out groans")
	eq(NpcReactions.lie_seconds(NpcReactions.DEAD), INF, "the dead never get up")
	for kind: String in [NpcReactions.PAIN, NpcReactions.PANIC, NpcReactions.SHOUT, NpcReactions.DOWN, NpcReactions.EFFORT]:
		ok(NpcReactions.VOICES.has(kind), "%s is a voice kind" % kind)
	eq(NpcReactions.lie_seconds(NpcReactions.STAGGER), 0.0, "a stagger keeps its feet")
	ok(NpcReactions.lie_seconds(NpcReactions.KO) > NpcReactions.lie_seconds(NpcReactions.FALL), "a knockout lies longer")
	var last := 0.0
	for band: StringName in NpcReactions.BANDS:
		ok(NpcReactions.flee_seconds(band) > last, "%s runs longer than the band before" % band)
		last = NpcReactions.flee_seconds(band)
	no(NpcReactions.witness_shouts(NpcReactions.FLINCH), "nobody shouts at a shove")
	ok(NpcReactions.witness_shouts(NpcReactions.STAGGER), "a bystander shouts at a real blow")
	no(NpcReactions.witness_shouts(NpcReactions.STAGGER, true), "a car's nudge: no shout")
	ok(NpcReactions.witness_shouts(NpcReactions.FALL, true), "a person knocked down by a car: a shout")
	return true


func test_each_person_has_a_voice_pitch_from_the_cast() -> bool:
	var man := NpcReactions.voice_pitch("male", "middle", 0)
	var woman := NpcReactions.voice_pitch("female", "middle", 0)
	var old := NpcReactions.voice_pitch("male", "elderly", 0)
	var young := NpcReactions.voice_pitch("male", "young", 0)
	ok(woman > man + 0.15, "a woman's voice higher (%.2f, %.2f)" % [woman, man])
	ok(old < man and young > man, "older lower, younger higher")
	var seen := {}
	for seed: int in 20:
		var p := NpcReactions.voice_pitch("male", "middle", seed)
		ok(p >= 0.8 and p <= 1.32, "in range (%.3f)" % p)
		seen[snappedf(p, 0.001)] = true
	ok(seen.size() > 5, "two men do not all sound the same (%d pitches)" % seen.size())
	eq(NpcReactions.voice_pitch("", "", 0), 1.0, "unknown: the recording's own pitch")
	return true


func test_a_civilian_hit_names_who_owns_the_person() -> bool:
	# The railway's passengers and the street's people share negative ids: the event says whose.
	var combat := Combat.new(open())
	var events: Array[Dictionary] = []
	combat.punch(player(), events, [{"id": -2_000_005, "x": 0.0, "z": -1.0, "source": "rail"}])
	ok(has_type(events, "civilianHit"), "the passenger is struck")
	for e: Dictionary in events:
		if str(e["type"]) == "civilianHit":
			eq(str(e["source"]), "rail", "the railway's")
			eq(int(e["id"]), -2_000_005, "by id")
	return true
