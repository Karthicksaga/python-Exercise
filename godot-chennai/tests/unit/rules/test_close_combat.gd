## The close-combat round (G-950…G-954): the five-blow chain and its finisher, buffered presses,
## the directional dodge, the timed block, the lock switch, and street fighters that feint, flank,
## throw one-twos, telegraph longer from behind and call their friends. Pure rules, game time.
extends "res://tests/unit/rules/combat_helpers.gd"

const F := Melee.COMBAT_FEEL
const DT := 1.0 / 60.0


func test_the_chain_is_five_blows_ending_in_a_kick_and_restarts_after_a_pause() -> bool:
	var c := ComboChain.new()
	var moves: Array[String] = []
	var finishers: Array[bool] = []
	for i in 6:
		moves.append(c.next_hit())
		finishers.append(c.finisher)
		c.advance(0.4)
	eq(moves, ["jab", "cross", "hook", "uppercut", "front_kick", "jab"] as Array[String], "the chain, then round again")
	eq(finishers, [false, false, false, false, true, false] as Array[bool], "only the kick finishes")
	c.advance(float(F["combo_window"]) + 0.05)
	eq(c.next_hit(), "jab", "a pause starts again at the jab")
	c.advance(float(F["combo_window"]) + 0.05)
	eq(c.next_hit(true), "cross", "on the run the chain opens with the cross")
	return true


func test_a_counter_is_the_riposte_uppercut_and_a_kick_ends_the_chain() -> bool:
	var c := ComboChain.new()
	eq(c.next_hit(), "jab")
	c.advance(0.3)
	eq(c.next_hit(false, true), "uppercut", "the riposte")
	c.advance(0.3)
	eq(c.next_hit(), "cross", "the chain's count is kept through the riposte")
	c.advance(0.3)
	var k1 := c.next_kick()
	var k2 := c.next_kick()
	ok(k1 != k2 and [k1, k2].has("front_kick") and [k1, k2].has("low_kick"), "kicks alternate (%s, %s)" % [k1, k2])
	eq(c.next_hit(), "jab", "a kick ends the chain")
	return true


func test_a_press_during_a_swing_is_kept_then_forgotten() -> bool:
	var clock := SwingClock.new()
	ok(clock.begin("punch"))
	clock.press("hit")
	no(clock.begin("punch"), "still one swing at a time")
	eq(clock.pending(), "hit", "the press waits")
	clock.step(Strikes.windup("punch") + DT)
	eq(clock.kind(), "", "the first swing landed")
	eq(clock.pending(), "hit", "the press is still there to start the next")
	clock.press("kick")
	eq(clock.pending(), "kick", "the newest press wins")
	for i in roundi(SwingClock.BUFFER / DT) + 2:
		clock.step(DT)
	eq(clock.pending(), "", "an old press is forgotten")
	clock.press("hit")
	clock.cancel()
	eq(clock.pending(), "", "a dodge or block clears it")
	return true


## The wiring's loop in miniature: HIT pressed every 0.1 s (faster than the fists can go) lands
## the whole chain, one blow every weapon interval, nothing lost.
func test_rapid_presses_string_the_whole_chain_together() -> bool:
	var combat := Combat.new(open(), always(0.99))
	combat.spawn_group("a", [spot(0, -1.2, false, 5000)])
	var clock := SwingClock.new()
	var chain := ComboChain.new()
	var landed_moves: Array[String] = []
	var move := ""
	var fin := false
	var events: Array[Dictionary] = []
	for i in 180:
		if i % 6 == 0:
			clock.press("hit")
		chain.advance(DT)
		var landed := clock.step(DT)
		if landed != "":
			var p := player()
			if landed == "front_kick":
				combat.kick(p, landed, events, [], fin)
			else:
				combat.punch(p, events, [], move)
			landed_moves.append(combat.last_swing)
		if clock.pending() != "" and clock.kind() == "" and combat.arsenal.melee_ready_in() <= Strikes.windup("punch"):
			move = chain.next_hit()
			fin = chain.finisher
			clock.begin("front_kick" if move == "front_kick" else "punch")
			clock.consume()
		combat.enemies[0].z = -1.2
		combat.enemies[0].x = 0.0
		combat.update(DT, player())
	ge(landed_moves.size(), 5, "five blows in three seconds (%s)" % [landed_moves])
	eq(landed_moves.slice(0, 5), ["jab", "cross", "hook", "uppercut", "front_kick"], "in chain order")
	return true


func test_the_finisher_floors_an_enemy_who_lies_then_gets_up_and_fights_on() -> bool:
	var combat := Combat.new(open(), always(0))
	combat.spawn_group("a", [spot(0, -1.6, false, 300)])
	var e := combat.enemies[0]
	var events: Array[Dictionary] = []
	eq(combat.kick(player(), "front_kick", events, [], true), e)
	gt(e.floored, 0.0, "down")
	var hit := events.filter(func(ev: Dictionary) -> bool: return ev["type"] == "enemyHit")[0] as Dictionary
	eq(hit["band"], NpcReactions.FALL, "a knockdown, not a knockout")
	ok(bool(hit["finisher"]))
	near(300.0 - e.health, float(Weapons.spec("fists")["damage"]) * 1.15 * float(F["finisher_mult"]), 1, "the finisher hits harder")
	combat.update(0.5, player({"x": 500.0}))
	e.x = 0.0
	e.z = -1.2
	var more: Array[Dictionary] = []
	is_nil(combat.punch(player(), more), "nobody is struck on the ground")
	no(has_type(more, "enemyHit"))
	var lying := step(combat, float(F["floored_for"]) - 0.7)
	no(has_type(lying, "enemyWindup"), "no blow from the ground")
	var up := step(combat, 2.5)
	ok(has_type(up, "enemyWindup"), "up again and fighting")
	# The last blow still knocks out (a knockout band), never a fall.
	eq(NpcReactions.enemy_band(true, false, true, true), NpcReactions.KO)
	return true


func test_a_guard_raised_just_in_time_parries_and_opens_the_attacker() -> bool:
	for late: bool in [false, true]:
		var combat := Combat.new(open(), always(0))
		combat.spawn_group("a", [spot(0, -1.2, false)])
		var e := combat.enemies[0]
		var events: Array = []
		var raised := -1
		for i in 240:
			var now: Array[Dictionary] = []
			var p := player()
			if raised >= 0 and i >= raised:
				p.blocking = true
				p.block_for = (i - raised) * DT + (1.0 if late else 0.0)
			now = combat.update(DT, p)
			events.append_array(now)
			for ev in now:
				if ev["type"] == "enemyWindup" and raised < 0:
					# Raise the guard 0.1 s before the blow lands.
					raised = i + roundi((float(ev["windup"]) - 0.1) / DT)
			if has_type(now, "enemyPunch"):
				break
		if late:
			ok(has_type(events, "blocked"), "a guard held long only blocks")
			lt(combat.health, Combat.PLAYER_MAX_HEALTH, "and takes a fifth")
		else:
			ok(has_type(events, "parried"), "parried")
			eq(combat.health, Combat.PLAYER_MAX_HEALTH, "no damage")
			gt(e.stun, 0.5, "the attacker reels")
			# The parry opens a long counter window: the next blow is a counter.
			var hits: Array[Dictionary] = []
			e.x = 0.0
			e.z = -1.2
			combat.update(0.5, player({"x": 500.0}))
			e.x = 0.0
			e.z = -1.2
			combat.punch(player(), hits, [], "uppercut")
			var hit := hits.filter(func(ev: Dictionary) -> bool: return ev["type"] == "enemyHit")
			ok(not hit.is_empty() and bool((hit[0] as Dictionary)["counter"]), "the riposte is a counter")
	return true


func test_the_dodge_goes_where_the_stick_points() -> bool:
	eq(Melee.dodge_direction(Vector2(1, 0), -1.0)["kind"], "right")
	eq(Melee.dodge_direction(Vector2(-0.8, 0.3), 1.0)["kind"], "left")
	eq(Melee.dodge_direction(Vector2(0.2, -0.9), 1.0)["kind"], "back")
	var back: Vector2 = Melee.dodge_direction(Vector2(0, -1), 1.0)["dir"]
	ok(back.is_equal_approx(Vector2(0, -1)), "straight back")
	# Centred or forward: a slip to the other side from last time.
	eq(Melee.dodge_direction(Vector2.ZERO, 1.0)["kind"], "left")
	eq(Melee.dodge_direction(Vector2(0, 1), -1.0)["kind"], "right")
	var side: Vector2 = Melee.dodge_direction(Vector2(1, 0), 1.0)["dir"]
	ok(side.x > 0.8 and side.y < 0.0 and is_equal_approx(side.length(), 1.0), "out to the side and a little back (%s)" % side)
	return true


func test_the_lock_switches_round_the_player_and_skips_who_cannot_be_seen() -> bool:
	var sees := func(_c: Dictionary) -> bool: return true
	# North, west, south and east of the player (heading 0 = north, positive turns left = west).
	var ring := [{"id": 1, "x": 0.0, "z": -4.0}, {"id": 2, "x": -4.0, "z": 0.0}, {"id": 3, "x": 0.0, "z": 4.0}, {"id": 4, "x": 4.0, "z": 0.0}]
	var order: Array[int] = []
	var cur := 1
	for i in 4:
		cur = Melee.switch_lock(0, 0, ring, cur, 1, sees)
		order.append(cur)
	eq(order, [2, 3, 4, 1] as Array[int], "anticlockwise all round")
	eq(Melee.switch_lock(0, 0, ring, 1, -1, sees), 4, "the other way")
	eq(Melee.switch_lock(0, 0, ring, 1, 1, func(c: Dictionary) -> bool: return c["id"] != 2), 3, "an unseen one is skipped")
	eq(Melee.switch_lock(0, 0, ring, -1, 1, sees), 1, "no lock: the nearest (first of equals)")
	eq(Melee.switch_lock(0, 0, [{"id": 9, "x": 40.0, "z": 0.0}], -1, 1, sees), -1, "nobody in reach")
	eq(Melee.switch_lock(0, 0, [ring[0]], 1, 1, sees), 1, "alone: kept")
	return true


func test_a_feinter_breaks_off_a_blow_and_the_real_one_follows() -> bool:
	var combat := Combat.new(open(), always(0))
	combat.spawn_group("a", [spot(0, -1.2, false, 1000)])
	var e := combat.enemies[0]
	eq(e.style, "feinter", "id 1 feints")
	var events := step(combat, 12.0)
	var feint_at := -1
	var after := false
	var windup_seen := false
	for i in events.size():
		var ev: Dictionary = events[i]
		if ev["type"] == "enemyWindup" and bool(ev["feint"]):
			windup_seen = true
		if ev["type"] == "enemyFeint":
			feint_at = i
		elif feint_at >= 0 and ev["type"] == "enemyPunch":
			after = true
	ok(windup_seen, "a feint starts like any blow (telegraphed the same)")
	ge(feint_at, 0, "a feint")
	ok(after, "and a real blow after it")
	var punches := count_type(events, "enemyPunch")
	var feints := count_type(events, "enemyFeint")
	ok(feints >= 1 and punches >= feints * 2, "most blows are real (%d punches, %d feints)" % [punches, feints])
	return true


func test_a_brawler_throws_a_one_two() -> bool:
	var combat := Combat.new(open(), always(0))
	# Ids 1 and 2 are a feinter and a flanker far off; id 3 is the brawler.
	combat.spawn_group("far", [spot(200, 0, false), spot(-200, 0, false)])
	combat.spawn_group("a", [spot(0, -1.2, false, 1000)])
	var e := combat.enemies[2]
	eq(e.style, "brawler")
	var moves: Array[String] = []
	var at: Array[int] = []
	for i in 300:
		for ev in combat.update(DT, player()):
			if ev["type"] == "enemyWindup" and ev["enemy"] == e:
				moves.append(str(ev["move"]))
				at.append(i)
	ge(moves.size(), 3)
	eq(moves.slice(0, 2), ["jab", "cross"] as Array[String], "the jab, then the cross")
	lt((at[1] - at[0]) * DT, (at[2] - at[1]) * DT, "the cross follows quickly, then a pause")
	return true


func test_heavier_enemy_blows_hurt_more_and_are_telegraphed_longer() -> bool:
	var moves := Melee.ENEMY_MOVES
	gt(float(moves["hook"]["damage"]), float(moves["jab"]["damage"]))
	gt(float(moves["front_kick"]["windup"]), float(moves["jab"]["windup"]))
	var combat := Combat.new(open(), always(0.99))
	combat.spawn_group("far", [spot(200, 0, false), spot(-200, 0, false)])
	combat.spawn_group("a", [spot(0, -1.2, false, 1000)])
	var e := combat.enemies[2]
	var seen := {}
	for i in 600:
		for ev in combat.update(DT, player()):
			if ev["type"] == "enemyWindup" and ev["enemy"] == e:
				seen[str(ev["move"])] = float(ev["windup"])
	ok(seen.has("hook"), "a brawler throws its hook (%s)" % [seen])
	near(float(seen.get("hook", 0.0)), float(F["windup"]) + float(moves["hook"]["windup"]), 2, "the hook winds up longer")
	return true


func test_a_blow_from_behind_is_telegraphed_longer() -> bool:
	var combat := Combat.new(open(), always(0))
	combat.spawn_group("a", [spot(0, 1.2, false)])
	var windup := -1.0
	var behind := false
	for i in 180:
		for ev in combat.update(DT, player()):
			if ev["type"] == "enemyWindup" and windup < 0.0:
				windup = float(ev["windup"])
				behind = bool(ev["behind"])
	ok(behind, "seen as from behind")
	near(windup, float(F["windup"]) * float(F["behind_windup"]), 2, "longer wind-up")
	return true


func test_a_flanker_works_round_to_the_players_side_while_waiting() -> bool:
	var combat := Combat.new(open(), always(0.5))
	# Ids 1 and 3 attack from in front; id 2, a flanker, waits further off in front.
	combat.spawn_group("a", [spot(-0.6, -1.4, false, 10000), spot(0.3, -5.0, false, 10000), spot(0.6, -1.4, false, 10000)])
	var flanker := combat.enemies[1]
	eq(flanker.style, "flanker")
	for i in 480:
		combat.update(DT, player())
		combat.health = Combat.PLAYER_MAX_HEALTH
	var rel := absf(wrapf(atan2(-flanker.x, -flanker.z), -PI, PI))
	gt(rel, 1.6, "off to the side or behind (%.2f rad from where the player faces)" % rel)
	return true


func test_a_badly_hurt_enemy_calls_the_rest_of_the_group() -> bool:
	var combat := Combat.new(open(), always(0))
	combat.spawn_group("a", [spot(0, -1.5, false), spot(20, -20, false), spot(400, 0, false)])
	var near_friend := combat.enemies[1]
	var far_friend := combat.enemies[2]
	# The first is fighting; the second, within call of it, has not noticed the player (beyond
	# ENEMY_NOTICE); the third is too far to hear.
	near_friend.z = -29.5
	near_friend.x = 0.0
	combat.update(DT, player())
	ok(combat.enemies[0].alerted)
	no(near_friend.alerted, "the friend has not noticed the player")
	combat.enemies[0].health = 40.0
	var events := combat.update(DT, player())
	ok(has_type(events, "enemyCalls"), "a shout")
	ok(near_friend.alerted, "the friend within call comes")
	no(far_friend.alerted, "too far to hear")
	no(has_type(combat.update(DT, player()), "enemyCalls"), "once")
	return true


## Mashing HIT does not stun-lock (G-952): just over a stun, a light blow hurts but the enemy fights
## through and lands their own; a heavy blow still breaks it off.
func test_just_after_a_stun_a_jab_is_traded_and_a_hook_still_breaks_the_blow_off() -> bool:
	for heavy: bool in [false, true]:
		var combat := Combat.new(open(), always(0))
		combat.spawn_group("a", [spot(0, -1.2, false, 400.0)])
		var e := combat.enemies[0]
		var events: Array = []
		# Wait for the first blow to be wound up, then stun the enemy with a jab.
		for i in 240:
			var now := combat.update(DT, player())
			if has_type(now, "enemyWindup"):
				break
		var first: Array[Dictionary] = []
		e.x = 0.0
		e.z = -1.2
		combat.punch(player(), first, [], "jab")
		eq(e.windup, -1.0, "a fresh enemy's blow is broken off by a jab")
		gt(e.stun, 0.0, "and they reel")
		# Over the stun, the enemy winds up again at once (its cooldown is long gone)...
		var wound := false
		for i in 120:
			var now := combat.update(DT, player())
			events.append_array(now)
			if has_type(now, "enemyWindup"):
				wound = true
				break
		ok(wound, "the enemy winds up again after the stun")
		gt(e.poise, 0.0, "fighting through light blows for a moment")
		# ...and the next blow lands on them while they do.
		combat.arsenal.tick(5.0)
		var second: Array[Dictionary] = []
		e.x = 0.0
		e.z = -1.2
		combat.punch(player(), second, [], "hook" if heavy else "cross")
		var hit := second.filter(func(ev: Dictionary) -> bool: return ev["type"] == "enemyHit")
		ok(not hit.is_empty(), "the second blow lands")
		var before := combat.health
		for i in 90:
			events.append_array(combat.update(DT, player()))
		if heavy:
			ok(not bool((hit[0] as Dictionary)["trades"]), "a hook is never traded")
			eq(combat.health, before, "it breaks the blow off: no damage")
		else:
			ok(bool((hit[0] as Dictionary)["trades"]), "the cross is traded")
			lt(combat.health, before, "the enemy's blow lands through it")
	return true
