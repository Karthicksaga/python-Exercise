extends TestCase
## The close-combat round on the real models (G-950…G-954), in game time: the hit reactions by
## band on the player, a street fighter's hook and kicks drawn by the combat file's clips and landing
## when the rules land them (not the player's 0.12 s), a feint breaking a blow off, and the chain's
## blows drawn with the clips.

const DT := 1.0 / 60.0

var figure: HumanFigure


func before_each() -> void:
	figure = HumanFigure.new()
	root.add_child(figure)
	var error := await figure.load_model(PeopleManifest.DEFAULT_PLAYER, PlayerController.HEIGHT)
	check(error == "", "player model loads: %s" % error)
	for i in 20:
		figure.advance(DT, 0.0, true)


func after_each() -> void:
	if is_instance_valid(figure):
		figure.queue_free()


## Steps the player figure until its action is over (or `limit` steps); the steps taken.
func _until_idle(limit: int = 240) -> int:
	var n := 0
	while figure.action != &"" and n < limit:
		figure.advance(DT, 0.0, true)
		n += 1
	return n


func test_hits_react_by_band_a_stagger_and_a_big_hit_last_longer() -> bool:
	var from := figure.global_position + Vector3(0, 1.2, -1.0)
	eq_band(ActionClips.reaction_band(1.0), &"flinch")
	eq_band(ActionClips.reaction_band(1.4), &"stagger")
	eq_band(ActionClips.reaction_band(1.6), &"big")
	var lasted: Array[int] = []
	for strength: float in [1.0, 1.4, 1.6]:
		figure.play_flinch(from, strength)
		# A stagger and a big hit play their own Mixamo clips when the figure has them (G-954, G-1344),
		# else the chest hit.
		if strength > 1.0:
			var own: StringName = &"hit_big" if strength >= ActionClips.BIG_FROM else &"hit_stagger"
			var want: StringName = own if figure.has_action(own) else &"hit_chest"
			check(figure.action == want, "the %.1f blow plays %s (%s)" % [strength, want, figure.action])
		else:
			check(figure.action == &"hit_head" or figure.action == &"hit_chest", "a flinch plays a hit clip (%s)" % figure.action)
		lasted.append(_until_idle())
		for i in 10:
			figure.advance(DT, 0.0, true)
	check(lasted[2] > lasted[1], "a big hit reels longer than a stagger (%s steps)" % [lasted])
	check(lasted[1] > lasted[0], "a stagger reels longer than a flinch (%s steps)" % [lasted])
	return true


func eq_band(got: StringName, want: StringName) -> void:
	check(got == want, "band %s (got %s)" % [want, got])


func test_the_chain_is_drawn_with_the_combat_clips() -> bool:
	for move: String in ["jab", "cross", "hook", "uppercut"]:
		var shown := CombatWiring._shown_move(move, figure)
		figure.play_strike(StringName(shown), 1 if shown in ["mix_cross", "mix_hook"] else 0)
		check(figure.is_striking(), "%s is thrown" % move)
		if move != "jab":
			check(figure.action == StringName(shown), "%s plays its clip %s (%s)" % [move, shown, figure.action])
		for i in 40:
			figure.advance(DT, 0.0, true)
	figure.play_kick(&"front_kick", 0)
	check(figure.action == &"mma_kick", "the finisher is the front kick's clip")
	return true


func test_a_street_fighter_hooks_and_kicks_on_clips_landing_with_the_rules() -> bool:
	var pool := PeoplePool.new()
	root.add_child(pool)
	var id := "young-man"
	check(await pool.prepare(PackedStringArray([id])) == "", "street person loads")
	var v := pool.make_view(id)
	root.add_child(v)
	v.play(&"idle")
	v.advance(DT, 3.0)
	v.load_actions()
	check(await wait_until(func() -> bool: return v.has_action(&"mix_hook") and v.has_action(&"mma_kick"), 600), "the fight clips reach the street person (hook, kicks)")
	var got: Array[float] = []
	var t := [0.0]
	# Where the wrist is above the shoulder joint, and off the chest's centre line, as the blow lands.
	var held: Array[Vector2] = []
	v.strike_hit.connect(func(_k: StringName, s: int) -> void:
		got.append(t[0])
		var hand := v.poser.at(PoseRig.HAND[s])
		held.append(Vector2(hand.y - v.poser.at(PoseRig.ARM[s]).y, absf(hand.x - v.poser.at(PoseRig.SPINE2).x))))
	var windup := float(Melee.COMBAT_FEEL["windup"]) + float(Melee.ENEMY_MOVES["hook"]["windup"])
	CombatFx.strike(v, &"hook", 1, windup)
	check(v.action == &"mix_hook", "the hook is the combat file's clip (%s)" % v.action)
	var n := 0
	while got.is_empty() and n < 90:
		v.advance(DT, 3.0)
		t[0] += DT
		n += 1
	check(got.size() == 1 and absf(got[0] - windup) <= DT + 0.001, "the fist lands with the rules' wind-up (%.3f s, wanted %.3f)" % [got[0] if not got.is_empty() else -1.0, windup])
	# The clip was recorded at a taller opponent: the fist is held at a same-height chin, in front.
	if check(held.size() == 1, "the landing was seen"):
		check(held[0].x <= CombatFigure.CLIP_FIST_ABOVE_SHOULDER + 0.07, "the hook lands at chin height, not over the head (wrist %.2f m above the shoulder)" % held[0].x)
		check(held[0].y <= CombatFigure.CLIP_FIST_HALF_WIDTH + 0.01, "and in front of the body (%.2f m off the centre line)" % held[0].y)
	for i in 40:
		v.advance(DT, 3.0)
	CombatFx.kick(v, &"low_kick", 1, 0.44)
	check(v.action == &"roundhouse_kick", "the low kick is the combat file's clip (%s)" % v.action)
	for i in 10:
		v.advance(DT, 3.0)
	CombatFx.feint(v)
	check(not v.is_kicking() and v.action == &"", "a feint breaks the kick off")
	CombatFx.strike(v, &"jab", 0, 0.4)
	for i in 8:
		v.advance(DT, 3.0)
	CombatFx.feint(v)
	check(not v.is_striking(), "and a punch")
	v.queue_free()
	pool.queue_free()
	return true
