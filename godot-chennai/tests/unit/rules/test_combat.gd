## Ports of `combat/src/Combat.test.ts` (9 cases on `agent/combat-redesign`, plus the `hurt` case
## from `agent/crash-ejection`, TD-29).
extends "res://tests/unit/rules/combat_helpers.gd"


func test_punches_hit_only_close_and_in_front_with_a_recovery() -> bool:
	var combat := Combat.new(open())
	combat.spawn_group("a", [spot(0, -1.2, false), spot(0, 1.2, false)])
	var events: Array[Dictionary] = []
	var hit: Combat.Enemy = combat.punch(player(), events)
	eq(hit.z, -1.2)
	eq(hit.health, 66)
	eq(combat.punch(player(), events), false)
	combat.update(0.5, player({"x": 500.0}))
	is_nil(combat.punch(player({"heading": PI / 2}), events))
	return true


func test_three_punches_knock_an_enemy_down_and_clear_the_group() -> bool:
	var combat := Combat.new(open())
	combat.spawn_group("a", [spot(0, -1.2, false)])
	var events: Array[Dictionary] = []
	for i in 3:
		combat.punch(player(), events)
		combat.update(0.5, player())
	eq(types(events), ["enemyHit", "enemyHit", "enemyHit", "enemyDown", "groupCleared"])
	eq(combat.remaining("a"), 0)
	combat.update(6, player())
	eq(combat.enemies.size(), 0)
	return true


func test_shooting_uses_ammo_is_pulled_onto_an_enemy_and_stopped_by_walls() -> bool:
	var combat := Combat.new(open())
	combat.spawn_group("a", [spot(3, -20, false)])
	var events: Array[Dictionary] = []
	eq(combat.shoot(player(), events)["fired"], false)
	combat.ammo = 2
	var shot := combat.shoot(player(), events)
	eq((shot["hit"] as Combat.Enemy).health, 66)
	eq(combat.ammo, 1)
	eq(combat.shoot(player(), events)["fired"], false)
	combat.update(0.4, player({"x": 500.0}))
	var miss := combat.shoot(player({"heading": PI}), events)
	match_obj(miss, {"fired": true, "hit": null})
	near(miss["to_z"], 45, 0)
	var blocked := Combat.new(walled())
	blocked.spawn_group("a", [spot(0, -20, false)])
	blocked.ammo = 1
	var stopped := blocked.shoot(player(), [] as Array[Dictionary])
	is_nil(stopped["hit"])
	near(stopped["to_z"], -6, 5)
	return true


func test_unarmed_enemies_notice_run_up_and_punch() -> bool:
	var combat := Combat.new(open(), always(0))
	combat.spawn_group("a", [spot(0, -15, false)])
	var events := run(combat, 6, player())
	lt(RulesMath.hypot(combat.enemies[0].x, combat.enemies[0].z), 1.8)
	ok(has_type(events, "enemyPunch"))
	lt(combat.health, Combat.PLAYER_MAX_HEALTH)
	return true


func test_enemies_ignore_a_player_they_cannot_see() -> bool:
	var combat := Combat.new(walled(), always(0))
	combat.spawn_group("a", [spot(0, -15, true)])
	eq(run(combat, 5, player()), [])
	eq(combat.enemies[0].z, -15)
	return true


func test_armed_enemies_shoot_from_a_distance_and_can_kill() -> bool:
	var combat := Combat.new(open(), always(0))
	combat.spawn_group("a", [spot(0, -12, true), spot(4, -12, true)])
	var events := run(combat, 20, player())
	gt(count_type(events, "enemyShot"), 10)
	eq(events.back()["type"], "playerDied")
	eq(combat.health, 0)
	gt(absf(combat.enemies[0].z), 5)
	combat.revive()
	eq(combat.health, Combat.PLAYER_MAX_HEALTH)
	return true


func test_health_comes_back_after_a_few_seconds() -> bool:
	var combat := Combat.new(open(), always(0))
	combat.spawn_group("a", [spot(0, -1, false)])
	run(combat, 2, player())
	var hurt := combat.health
	lt(hurt, Combat.PLAYER_MAX_HEALTH)
	combat.keep_only([])
	run(combat, 5, player())
	eq(combat.health, hurt)
	run(combat, 20, player())
	eq(combat.health, Combat.PLAYER_MAX_HEALTH)
	return true


func test_a_fast_vehicle_knocks_enemies_down_and_its_driver_cannot_attack() -> bool:
	var combat := Combat.new(open(), always(1))
	combat.spawn_group("a", [spot(0, -1, false)])
	combat.ammo = 5
	var driver := player({"in_vehicle": true, "speed": 10.0})
	eq(combat.punch(driver, [] as Array[Dictionary]), false)
	eq(combat.shoot(driver, [] as Array[Dictionary])["fired"], false)
	ok(has_type(run(combat, 0.2, driver), "enemyDown"))
	return true


func test_spawning_a_group_twice_does_not_double_it() -> bool:
	var combat := Combat.new(open())
	combat.spawn_group("a", [spot(0, 0, false)])
	combat.spawn_group("a", [spot(0, 0, false)])
	eq(combat.enemies.size(), 1)
	return true


## A hit on a police officer (an ordinary `Combat.Enemy` in a "police:" group, G-418) staggers and
## knocks them back like any other enemy: the rules hold no special case that drops the reaction
## for police (`agent/combat-feel`).
func test_a_punch_on_a_police_officer_staggers_and_knocks_them_back() -> bool:
	var combat := Combat.new(open())
	combat.spawn_group(Wanted.POLICE_GROUP + "1", [spot(0, -1.2, false)])
	var officer := combat.enemies[0]
	eq(officer.stun, 0.0, "not stunned before any hit")
	eq(officer.knock_x, 0.0, "no knock-back before any hit")
	var events: Array[Dictionary] = []
	# jab, then cross: light hits (0.5 s apart keeps the combo going, as the three-punch test does).
	combat.punch(player(), events)
	gt(officer.stun, 0.0, "the jab staggers the officer, not just a health drop")
	ok(officer.knock_x != 0.0 or officer.knock_z != 0.0, "the jab pushes the officer back")
	var light_stun := officer.stun
	var light_knock := RulesMath.hypot(officer.knock_x, officer.knock_z)
	near(light_stun, float(Melee.COMBAT_FEEL["light"]["stun"]), 3, "light stun matches Melee's numbers")
	combat.update(0.5, player())
	combat.punch(player(), events)
	# Third in the combo is a hook: a heavy hit, stronger stagger and push than the jab's.
	combat.update(0.5, player())
	combat.punch(player(), events)
	eq(count_type(events, "enemyHit"), 3, "three hits land")
	for ev: Dictionary in events:
		if str(ev["type"]) == "enemyHit":
			eq(ev["enemy"], officer, "every hit names the same officer")
	ok(bool(events[2]["heavy"]), "the hook (the combo's third blow) is reported as a heavy hit")
	var heavy_stun := officer.stun
	var heavy_knock := RulesMath.hypot(officer.knock_x, officer.knock_z)
	gt(heavy_stun, 0.0, "the officer is staggered after the heavy hit")
	gt(heavy_knock, 0.0, "the officer is pushed back after the heavy hit")
	gt(heavy_stun, light_stun, "the heavy hit staggers harder than the jab")
	gt(heavy_knock, light_knock, "the heavy hit pushes harder than the jab")
	near(heavy_stun, float(Melee.COMBAT_FEEL["heavy"]["stun"]), 3, "heavy stun matches Melee's numbers")
	# While stunned the officer holds still: a stagger, not a frozen health bar with no reaction.
	var before := Vector2(officer.x, officer.z)
	combat.update(1.0 / 60.0, player({"x": -5.0}))
	lt(before.distance_to(Vector2(officer.x, officer.z)), 0.3, "the officer does not resume fighting mid-stagger")
	lt(officer.health, officer.max_health, "and the officer took damage too, not just a shove")
	return true


func test_hurt_a_crash_ignores_the_dodge_and_reports_a_knockout() -> bool:
	var combat := Combat.new(open())
	eq(combat.dodge(), true)
	eq(combat.hurt(30), [{"type": "playerHurt", "amount": 30}])
	eq(combat.health, Combat.PLAYER_MAX_HEALTH - 30)
	eq(types(combat.hurt(500)), ["playerHurt", "playerDied"])
	eq(combat.health, 0)
	eq(combat.hurt(10), [])
	return true


func test_kicks_and_block_or_dodge_counter_window() -> bool:
	var combat := Combat.new(open())
	combat.spawn_group("a", [spot(0, -2.0, false)])
	var enemy := combat.enemies[0]
	var events: Array[Dictionary] = []
	# Front kick reaches 2.15 m (beyond fists 1.9 m) and hits heavy.
	var kicked: Variant = combat.kick(player(), "front_kick", events)
	eq(kicked, enemy)
	ok(enemy.heavy_hit)
	gt(enemy.hit_dx * enemy.hit_dx + enemy.hit_dz * enemy.hit_dz, 0.9)
	combat.update(0.5, player())
	# Counter window opened after dodging boosts the next strike.
	eq(combat.dodge(), true)
	combat._hurt_player(10.0, events, true, false)
	eq(types(events).back(), "dodged")
	var hp_before := enemy.health
	combat.kick(player({"z": enemy.z + 1.2}), "low_kick", events)
	gt(hp_before - enemy.health, float(Weapons.spec("fists")["damage"]))
	return true
