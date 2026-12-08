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


## Owner, 7 Dec 2026: "the auto driver came outside and started fighting, but I'm just idling; he and
## I should fight at least a couple of seconds". With no button pressed the player's fighter fights on
## its own (AUTO_AFTER): it raises its guard against blows and throws its own, and the duel lasts.
func test_with_no_button_the_players_fighter_fights_back_on_its_own() -> bool:
	for seed_value: int in [11, 12, 13, 14, 15, 16, 17, 18]:
		var f := CarjackFight.new(seed_value)
		var mine: Array[int] = [0]
		var guards := 0
		var was_blocking := false
		var t := 0.0
		f.move_started.connect(func(who: String, _move: StringName) -> void:
			if who == "player":
				mine[0] += 1)
		while f.winner == "" and t < 60.0:
			f.player_block(false)  # the game's step reports BLOCK not held every step
			f.step(1.0 / 60.0)
			t += 1.0 / 60.0
			if f.player.blocking and not was_blocking:
				guards += 1
			was_blocking = f.player.blocking
			if t <= 5.0 and t + 1.0 / 60.0 > 5.0:
				ok(mine[0] >= 2, "seed %d: the player's fighter threw %d blows in its first 5 s" % [seed_value, mine[0]])
				ok(guards >= 1, "seed %d: and raised its guard %d times" % [seed_value, guards])
		print("carjack duel with no button, seed %d: %.1f s, won by %s (player %.0f, driver %.0f)" % [seed_value, t, f.winner, f.player.health, f.driver.health])
		ok(t >= 4.0, "seed %d: the duel lasts (%.1f s, won by %s)" % [seed_value, t, f.winner])
	return true


func test_a_press_takes_the_fighter_back_from_the_auto_defence() -> bool:
	var f := CarjackFight.new(21)
	for i in 60:
		f.player_block(false)
		f.step(1.0 / 60.0)
	ok(f.auto_active, "after a second without a press the fighter is on its own")
	f.player_punch()
	no(f.auto_active, "PUNCH hands control back")
	eq(f.player_idle, 0.0)
	return true


## Tapping PUNCH wins the duel in a few seconds, never in a blink (at least two seconds of trading).
func test_tapping_punch_wins_in_a_few_seconds() -> bool:
	var wins := 0
	for seed_value: int in range(31, 41):
		var f := CarjackFight.new(seed_value)
		var t := 0.0
		var next_tap := 0.0
		while f.winner == "" and t < 30.0:
			if t >= next_tap:
				f.player_punch()
				next_tap += 0.3
			f.player_block(false)
			f.step(1.0 / 60.0)
			t += 1.0 / 60.0
		print("carjack duel tapping PUNCH, seed %d: %.1f s, won by %s" % [seed_value, t, f.winner])
		ok(t >= 2.0, "seed %d: at least two seconds of fighting (%.1f s)" % [seed_value, t])
		if f.winner == "player":
			wins += 1
	ok(wins >= 8, "tapping PUNCH wins most duels (%d of 10)" % wins)
	return true


## A knocked-down fighter gets up again (before, `down` was never cleared: a knocked-down player
## could do nothing for the rest of the duel).
func test_a_knocked_down_fighter_gets_up() -> bool:
	var f := CarjackFight.new(41)
	f.ai_enabled = false
	f.player.down = true
	f.player.down_left = CarjackFight.DOWN_TIME
	f.step(CarjackFight.DOWN_TIME * 0.5)
	ok(f.player.down, "still down halfway")
	f.step(CarjackFight.DOWN_TIME * 0.5 + 0.05)
	no(f.player.down, "up again")
	f.step(0.25)
	eq(f.player_punch(), &"jab", "and punching")
	return true


## A tap while the last blow still runs is thrown as soon as the fists are free (a quick thumb is
## never ignored).
func test_a_tap_during_a_blow_is_thrown_next() -> bool:
	var f := CarjackFight.new(42)
	f.ai_enabled = false
	eq(f.player_punch(), &"jab")
	f.step(0.1)
	eq(f.player_punch(), &"", "busy: kept, not thrown yet")
	f.step(CarjackFight.TOTAL["jab"] - 0.1 + 0.02)
	f.step(1.0 / 60.0)
	eq(f.player.move, &"cross", "the kept tap is the cross")
	return true
