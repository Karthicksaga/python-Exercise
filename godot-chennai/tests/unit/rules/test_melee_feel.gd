## The punch feel round (G-1300…G-1303, 7 Dec 2026): reach forgiveness that stays fair, the soft lock
## (never a child), the step-in, a chain that climbs (damage, knock-back, reaction), hit-stops within
## three frames, the impact sound's plan, and knockdowns that get up while the dead stay dead (G-1160).
## Pure rules, game time.
extends "res://tests/unit/rules/combat_helpers.gd"

const F := Melee.COMBAT_FEEL
const REACH := 1.9


## One punch from the origin facing north at an enemy placed at (x, z); `aimed` names it as the
## swing's target. Returns whether it was struck.
func _punch_at(x: float, z: float, aimed: bool, world: CombatWorld = null) -> bool:
	var combat := Combat.new(world if world != null else open())
	combat.spawn_group("a", [spot(x, z, false, 500)])
	var e := combat.enemies[0]
	var events: Array[Dictionary] = []
	var got: Variant = combat.punch(player(), events, [], "jab", {"enemy": e.id} if aimed else {})
	return got == e and has_type(events, "enemyHit")


func test_the_aimed_target_keeps_a_little_reach_and_arc_and_nobody_else_does() -> bool:
	eq(float(Weapons.spec("fists")["range"]), REACH, "the fists' reach this test assumes")
	ok(_punch_at(0.0, -1.85, false), "in reach: struck as before")
	no(_punch_at(0.0, -2.05, false), "just beyond reach, not the aim: missed as before")
	ok(_punch_at(0.0, -2.05, true), "the aimed target that moved 0.15 m during the wind-up is still struck")
	no(_punch_at(0.0, -2.25, true), "but never beyond reach + grace (2.2 m)")
	# Bearing 1.3 rad (75°): outside the 1.2 rad cone, inside it plus the aimed arc (1.45 rad).
	var bx := -sin(1.3) * 1.2
	var bz := -cos(1.3) * 1.2
	no(_punch_at(bx, bz, false), "outside the cone: missed")
	ok(_punch_at(bx, bz, true), "the aimed target a little outside the cone is struck")
	no(_punch_at(-sin(1.6) * 1.2, -cos(1.6) * 1.2, true), "never to the side or behind (1.6 rad)")
	return true


func test_no_blow_lands_through_a_wall_or_a_vehicle() -> bool:
	# A wall 0.6 m north of the player, between them and the enemy 1.5 m away.
	var wall := with_solid(func(x: float, z: float, _dx: float, dz: float, _m: float) -> Variant:
		return 0.6 if dz < -0.5 and absf(x) < 0.01 and absf(z) < 0.01 else null)
	no(_punch_at(0.0, -1.5, false, wall), "the wall stops the punch")
	no(_punch_at(0.0, -1.5, true, wall), "even the aimed target behind a wall is safe")
	# A wall behind the enemy (2.0 m away, past the front of their body) does not stop it.
	var behind := with_solid(func(x: float, z: float, _dx: float, dz: float, _m: float) -> Variant:
		return 2.0 if dz < -0.5 and absf(x) < 0.01 and absf(z) < 0.01 else null)
	ok(_punch_at(0.0, -1.5, true, behind), "a wall behind the target does not save them")
	# The same for a pedestrian.
	var combat := Combat.new(wall)
	var events: Array[Dictionary] = []
	is_nil(combat.punch(player(), events, [{"id": 7, "x": 0.0, "z": -1.3}], "jab", {"civilian": 7, "source": ""}))
	no(has_type(events, "civilianHit"), "no pedestrian is struck through a wall")
	var free := Combat.new(open())
	var hits: Array[Dictionary] = []
	free.punch(player(), hits, [{"id": 7, "x": 0.0, "z": -2.05}], "jab", {"civilian": 7, "source": ""})
	ok(has_type(hits, "civilianHit"), "the aimed pedestrian just beyond reach is struck")
	return true


func test_the_soft_lock_turns_to_the_nearest_in_front_never_a_child() -> bool:
	var people: Array[Dictionary] = [
		{"id": 1, "x": 0.0, "z": -1.3, "person": "boy"},
		{"id": 2, "x": 0.5, "z": -1.9, "person": "man"},
		{"id": 3, "x": -1.3, "z": 0.0, "person": "woman"},
		{"id": 4, "x": 0.0, "z": -2.2, "person": ""},
	]
	var adults := FightSafety.adults_only(people, {"boy": true})
	eq(adults.size(), 2, "the child and the unknown person are never candidates")
	var i := MeleeReach.soft_target(0.0, 0.0, 0.0, adults, REACH)
	ok(i >= 0 and int(adults[i]["id"]) == 2, "the adult in front, not the nearer child or the adult at the side (%d)" % i)
	var turn := RulesMath.angle_between(MeleeReach.facing(0.0, 0.0, 0.5, -1.9), 0.0)
	le(turn, MeleeReach.SOFT_CONE, "a slight turn, within the cone (%.2f rad)" % turn)
	eq(MeleeReach.soft_target(0.0, 0.0, 0.0, [{"x": -1.3, "z": 0.0}], REACH), -1, "nobody at the side")
	eq(MeleeReach.soft_target(0.0, 0.0, 0.0, [{"x": 0.0, "z": -3.0}], REACH), -1, "nobody beyond reach + 0.9 m")
	eq(MeleeReach.soft_target(0.0, 0.0, 0.0, [{"x": 0.0, "z": -1.5}], REACH, func(_k: int) -> bool: return false), -1, "nobody behind a wall")
	eq(MeleeReach.soft_target(0.0, 0.0, 0.0, [{"x": 0.6, "z": -1.2}, {"x": 0.0, "z": -1.6}], REACH), 1, "straight ahead beats a little nearer but off to the side")
	return true


func test_the_step_in_lands_the_blow_at_contact() -> bool:
	eq(MeleeReach.step_in_speed(1.0), 0.0, "already at contact: no step")
	near(MeleeReach.step_in_speed(1.2), 2.0, 3, "0.2 m short: a 2 m/s nudge (0.2 m at the body's 10/s response)")
	eq(MeleeReach.step_in_speed(2.4), 3.2, "never more than the old lunge (0.32 m)")
	return true


## The knock-back distance of blow `move` on an enemy 1.2 m in front, 0.3 s later (the knock is
## 95 % done; every blow's stun, at least 0.35 s, keeps them from stepping back in meanwhile).
## The enemy faces the player unless `heading` says otherwise: a blow in the back carries further.
func _pushed(move: String, kick: bool = false, heading: float = PI) -> float:
	var combat := Combat.new(open(), always(0.99))
	combat.spawn_group("a", [spot(0, -1.2, false, 5000)])
	combat.enemies[0].heading = heading
	var events: Array[Dictionary] = []
	if kick:
		combat.kick(player(), move, events)
	else:
		combat.punch(player(), events, [], move)
	step(combat, 0.3)
	return -1.2 - combat.enemies[0].z


func test_the_chain_climbs_in_damage_knock_back_and_reaction() -> bool:
	var combo: Dictionary = F["combo"]
	# Damage climbs from the hook (a harder cross makes a thug back off before it, G-1301).
	le(float(combo["jab"]), float(combo["cross"]), "the cross at least as hard as the jab")
	lt(float(combo["cross"]), float(combo["hook"]), "the hook harder than the cross")
	var jab := _pushed("jab")
	var cross := _pushed("cross")
	var hook := _pushed("hook")
	var low := _pushed("low_kick", true)
	var front := _pushed("front_kick", true)
	gt(jab, 0.05, "a jab rocks them back a little (%.2f m)" % jab)
	gt(cross, jab * 1.5, "a cross pushes a step (%.2f m vs %.2f)" % [cross, jab])
	gt(hook, cross * 1.5, "a hook pushes further (%.2f m)" % hook)
	gt(low, jab * 1.5, "a low kick shoves more than a jab (%.2f m)" % low)
	gt(front, hook, "a front kick the furthest (%.2f m)" % front)
	le(front, 1.2, "a step or two back, never a flight")
	var back := _pushed("cross", false, 0.0)
	gt(back, cross * 1.5, "a cross in the back carries further (%.2f m vs %.2f)" % [back, cross])
	eq(ActionClips.reaction_band(MeleeFeel.reaction_strength("jab", false, false)), &"flinch", "a jab flinches")
	eq(ActionClips.reaction_band(MeleeFeel.reaction_strength("cross", false, false)), &"stagger", "a cross staggers")
	eq(ActionClips.reaction_band(MeleeFeel.reaction_strength("hook", true, false)), &"stagger", "a hook staggers")
	eq(ActionClips.reaction_band(MeleeFeel.reaction_strength("front_kick", true, false)), &"big", "a front kick is a big hit")
	eq(ActionClips.reaction_band(MeleeFeel.reaction_strength("jab", false, false, true)), &"big", "the finisher is a big hit")
	eq(MeleeFeel.reaction_strength("", true, false), 1.4, "a shot keeps the old strength")
	return true


func test_hit_stops_stay_within_three_frames_and_shake_within_budget() -> bool:
	var moves: Array = MeleeFeel.BLOWS.keys()
	for move: String in moves:
		for fin: bool in [false, true]:
			for counter: bool in [false, true]:
				var f := MeleeFeel.blow(move, fin, counter)
				for fps: float in [30.0, 60.0, 90.0]:
					var frames := MeleeFeel.hit_stop_frames(float(f["hit_stop"]), fps)
					ok(frames >= 1 and frames <= 3, "%s fin %s counter %s at %d fps: %d frames" % [move, fin, counter, int(fps), frames])
				le(float(f["trauma"]), 0.5, "%s: shake in the medium tier at most" % move)
				le(float(f["hit_stop"]), 0.1, "%s: never more than 0.1 s" % move)
	lt(float(MeleeFeel.blow("jab")["hit_stop"]), float(MeleeFeel.blow("hook")["hit_stop"]), "a jab stops shorter than a hook")
	lt(float(MeleeFeel.blow("jab")["trauma"]), float(MeleeFeel.blow("cross")["trauma"]), "a jab shakes less than a cross")
	eq(MeleeFeel.hit_stop_frames(0.03, 30.0), 1, "a jab on a 30 fps phone holds one frame")
	eq(MeleeFeel.hit_stop_frames(0.1, 30.0), 3, "the finisher at 30 fps: three")
	eq(MeleeFeel.hit_stop_frames(0.0, 60.0), 0, "no stop, no frames")
	return true


func test_the_impact_sound_varies_and_weighs() -> bool:
	var light := MeleeSounds.plan(0.2, 0.5, 0.5)
	var heavy := MeleeSounds.plan(0.9, 0.5, 0.5)
	gt(float(light["pitch"]), float(heavy["pitch"]), "a heavy blow sounds lower")
	lt(float(light["gain"]), float(heavy["gain"]), "and louder")
	eq(int(light["thud"]), -1, "no body thud under a jab")
	ge(int(heavy["thud"]), 0, "a body thud under a heavy blow")
	ok(absf(float(MeleeSounds.plan(0.5, 0.0, 0.0)["pitch"]) - float(MeleeSounds.plan(0.5, 0.99, 0.0)["pitch"])) > 0.05, "repeats differ in pitch")
	var seen := {}
	for r: float in [0.0, 0.3, 0.6, 0.9]:
		seen[int(MeleeSounds.plan(0.9, 0.5, r)["thud"])] = true
	eq(seen.size(), MeleeSounds.THUD_VARIANTS, "every thud variation is used")
	for v in MeleeSounds.THUD_VARIANTS:
		var s := MeleeSounds.thud_samples(v)
		var peak := 0.0
		for x: float in s:
			peak = maxf(peak, absf(x))
		gt(s.size(), 1000, "thud %d has a body" % v)
		le(peak, 1.0, "thud %d never clips (%.2f)" % [v, peak])
		lt(absf(s[s.size() - 1]), 0.02, "thud %d ends without a click" % v)
		eq(MeleeSounds.thud_samples(v), s, "thud %d is the same every time" % v)
	return true


## G-1160 and the 6 s rule: a beating that empties a person knocks them down to get up (the first
## time), the knock-out lies 6 s; guns never knock down to get up; the dead never get up.
func test_punch_knockdowns_get_up_and_the_dead_stay_dead() -> bool:
	var r := NpcReactions.new()
	var jab := float(Weapons.spec("fists")["damage"])
	var cross := jab * float((F["combo"] as Dictionary)["cross"])
	eq(r.strike(1, jab, "fists", "jab"), NpcReactions.FLINCH, "a jab on a fresh adult: a flinch")
	var band := r.strike(1, cross, "fists", "cross")
	eq(band, NpcReactions.FALL, "the cross that empties them knocks them down")
	ok(NpcReactions.knocked_down(band) and not NpcReactions.is_dead(band), "down, not dead")
	ok(is_finite(NpcReactions.lie_seconds(band)) and NpcReactions.lie_seconds(band) > 0.0, "they lie a moment and get up")
	eq(NpcReactions.lie_seconds(NpcReactions.KO), 6.0, "a knock-out lies 6 s and gets up")
	r.advance(5.0)
	var again := r.strike(1, jab * 2.0, "fists", "hook")
	eq(again, NpcReactions.DEAD, "beaten down again while still hurt: dead")
	eq(NpcReactions.lie_seconds(again), INF, "the dead never get up")
	var g := NpcReactions.new()
	eq(g.strike(2, 7.0, "pistol"), NpcReactions.STAGGER, "a round that does not kill: they reel, never down to get up")
	eq(g.strike(3, 999.0, "pistol"), NpcReactions.DEAD, "a round that kills: dead")
	# A fight enemy floored by the finisher gets up and fights on; a knockout stays down.
	var combat := Combat.new(open(), always(0))
	combat.spawn_group("a", [spot(0, -1.6, false, 300)])
	var e := combat.enemies[0]
	var events: Array[Dictionary] = []
	combat.kick(player(), "front_kick", events, [], true, {"enemy": e.id})
	gt(e.floored, 0.0, "the finisher floors them")
	step(combat, float(F["floored_for"]) + 0.1, player({"z": 50.0}))
	eq(e.floored, 0.0, "and they get up")
	gt(e.health, 0.0, "alive")
	return true
