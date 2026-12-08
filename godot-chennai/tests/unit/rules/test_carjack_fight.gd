## CarjackFight (decision J1/4A, "Madras 24/7 Hijack & Reverse"): the carjack driver's own 1-on-1
## duel.
extends "res://tests/unit/rules/rules_test.gd"


func test_a_jab_lands_on_the_driver_at_its_hit_frame() -> bool:
	var f := CarjackFight.new(1)
	f.ai_enabled = false  # isolate the player's own moves from the driver's AI
	var hits: Array[Dictionary] = []
	f.event.connect(func(kind: StringName, data: Dictionary) -> void:
		if kind == &"hit":
			hits.append(data))
	f.player_punch()
	eq(f.player.move, &"jab")
	f.step(CarjackFight.WINDUP["jab"] - 0.01)
	eq(hits.size(), 0, "not landed before the wind-up ends")
	f.step(0.02)
	eq(hits.size(), 1, "landed right at the hit frame")
	near(f.driver.health, CarjackFight.MAX_HEALTH - CarjackFight.DAMAGE["jab"], 2)
	return true


func test_punch_throws_the_combo_in_order() -> bool:
	var f := CarjackFight.new(2)
	f.ai_enabled = false  # isolate the player's own moves from the driver's AI
	eq(f.player_punch(), &"jab")
	f.step(CarjackFight.TOTAL["jab"] + 0.01)
	eq(f.player_punch(), &"cross")
	f.step(CarjackFight.TOTAL["cross"] + 0.01)
	eq(f.player_punch(), &"hook")
	return true


func test_kick_alternates_front_and_low() -> bool:
	var f := CarjackFight.new(3)
	f.ai_enabled = false  # isolate the player's own moves from the driver's AI
	var first := f.player_kick()
	f.step(CarjackFight.TOTAL[String(first)] + 0.01)
	var second := f.player_kick()
	ok(first != second, "alternates (%s then %s)" % [first, second])
	return true


func test_blocking_cuts_damage_sharply() -> bool:
	var f := CarjackFight.new(4)
	f.ai_enabled = false  # isolate the player's own moves from the driver's AI
	f.driver.blocking = true
	f.player_punch()
	f.step(CarjackFight.WINDUP["jab"] + 0.01)
	near(f.driver.health, CarjackFight.MAX_HEALTH - CarjackFight.DAMAGE["jab"] * CarjackFight.BLOCK_SHARE, 2)
	return true


func test_a_low_kick_cannot_be_blocked_high() -> bool:
	var f := CarjackFight.new(5)
	f.ai_enabled = false  # isolate the player's own moves from the driver's AI
	f.driver.blocking = true
	f.player_attack(&"low_kick")
	f.step(CarjackFight.WINDUP["low_kick"] + 0.01)
	near(f.driver.health, CarjackFight.MAX_HEALTH - CarjackFight.DAMAGE["low_kick"], 2)
	return true


func test_dodging_avoids_the_blow_entirely() -> bool:
	var f := CarjackFight.new(6)
	f.ai_enabled = false  # isolate the player's own moves from the driver's AI
	ok(f.player_dodge(), "starts")
	f.driver.move = &"jab"
	f.driver.move_t = 0.0
	f.step(CarjackFight.WINDUP["jab"] + 0.01)
	eq(f.player.health, CarjackFight.MAX_HEALTH, "untouched")
	return true


func test_a_dodge_cannot_be_reused_before_its_cooldown() -> bool:
	var f := CarjackFight.new(7)
	ok(f.player_dodge())
	no(f.player_dodge(), "still cooling down")
	f.step(CarjackFight.DODGE_EVERY + 0.01)
	ok(f.player_dodge(), "ready again")
	return true


func test_landing_a_blow_mid_windup_is_a_counter() -> bool:
	var f := CarjackFight.new(8)
	f.ai_enabled = false  # isolate the player's own moves from the driver's AI
	# A long wind-up (the haymaker) so it does not also land within this same step.
	f.driver.move = &"haymaker"
	f.driver.move_t = 0.0
	var hits: Array[Dictionary] = []
	f.event.connect(func(kind: StringName, data: Dictionary) -> void:
		if kind == &"hit":
			hits.append(data))
	f.player_attack(&"cross")
	f.step(CarjackFight.WINDUP["cross"] + 0.01)
	eq(hits.size(), 1)
	ok(bool(hits[0]["counter"]), "flagged as a counter")
	near(float(hits[0]["damage"]), CarjackFight.DAMAGE["cross"] * CarjackFight.COUNTER_MULT, 2)
	return true


func test_the_fight_ends_when_a_fighters_health_reaches_zero() -> bool:
	var f := CarjackFight.new(9)
	f.ai_enabled = false  # isolate the player's own moves from the driver's AI
	var rounds := 0
	while f.winner == "" and rounds < 50:
		if not f.player.busy():
			f.player_punch()
		f.step(0.5)
		rounds += 1
	eq(f.winner, "player", "the player's punches win it")
	eq(f.driver.health, 0.0)
	return true


func test_a_move_cannot_be_thrown_while_another_is_still_going() -> bool:
	var f := CarjackFight.new(10)
	f.ai_enabled = false  # isolate the player's own moves from the driver's AI
	f.player_punch()
	var again := f.player_punch()
	eq(again, &"", "busy: no-op")
	return true
