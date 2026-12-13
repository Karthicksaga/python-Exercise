extends TestCase
## The Movement Lab's upgrade (G-625…G-630), measured on the real models in game time: the
## clips are there, every gait steps at a human cadence (counted from the feet, not read from a
## formula), the walk's planted foot keeps up with the body, the blows' fists arrive (within
## 3 % of their furthest reach) on the frame where the rules land the damage, the jump and the hits play their clips, sarees
## never sprint, and a street person's walk does not slide. G-632 (the fix round): blows and hits
## leave the feet where the gait puts them, standing or walking, a fall ends any clip, passengers
## retarget nothing, and street people's fight clips load without a mesh scan mid-fight. Fix round
## 2: getting up after a knockdown plays the CC0 get-up clip (G-628), on the player and on the street.

const DT := 1.0 / 60.0
## Steps a minute people take (adults: walking about 100-125, jogging 150-170, sprinting 170-200;
## the Movement Lab's player walk was 196, which read as hurried).
const WALK_CADENCE := Vector2(95.0, 130.0)
const JOG_CADENCE := Vector2(140.0, 180.0)
const SPRINT_CADENCE := Vector2(165.0, 200.0)
## A brisk walk's steps a minute at most (power walkers reach about 140).
const BRISK_WALK_CADENCE := 140.0
## The planted foot moves back under the body at the walking speed, within this share.
const SLIDE_SHARE := 0.15
## How far above its lowest an ankle still counts as planted, metres.
const PLANTED_BAND := 0.015
## A blow's fist is furthest out within this of the hit frame, seconds (two steps).
const CONTACT_TOLERANCE := 2.0 * DT + 0.001
const SAREE := "homemaker"
## A standing blow or hit may move a foot on the ground at most this far, metres (the clips' own
## fighting stance moved them 0.21-0.32 m).
const FEET_STILL := 0.03
const LOCOMOTION := ["idle", "walk", "run", "sprint"]

var figure: HumanFigure


func before_each() -> void:
	figure = HumanFigure.new()
	root.add_child(figure)
	var error := await figure.load_model(PeopleManifest.DEFAULT_PLAYER, PlayerController.HEIGHT)
	check(error == "", "player model loads: %s" % error)


## Steps at `speed` for `settle` s, then for `seconds` more while counting steps (the feet passing
## each other) and the planted foot's speed back under the body. Returns
## {"spm": counted steps a minute, "reported": `steps_per_minute`, "planted": m/s}.
static func _measure(f: Node3D, speed: float, settle: float, seconds: float, advance: Callable) -> Dictionary:
	for i in roundi(settle / DT):
		advance.call(speed)
	var poser := (f as CombatFigure).poser
	var last_sign := 0.0
	var crossings := 0
	var first_cross := -1.0
	var last_cross := -1.0
	var reported := 0.0
	var feet: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array()]
	var n := roundi(seconds / DT)
	for i in n:
		advance.call(speed)
		if f is HumanFigure:
			reported += (f as HumanFigure).steps_per_minute / float(n)
		var l := poser.at(PoseRig.FOOT[0])
		var r := poser.at(PoseRig.FOOT[1])
		feet[0].append(l)
		feet[1].append(r)
		var s := signf(l.z - r.z)
		if s != 0.0 and last_sign != 0.0 and s != last_sign:
			crossings += 1
			last_cross = i * DT
			if first_cross < 0.0:
				first_cross = last_cross
		if s != 0.0:
			last_sign = s
	# The planted foot: the ankle within PLANTED_BAND of its lowest and below the other ankle (the
	# flat-foot part of the stance; heel strike and toe-off turn the ankle about the heel or ball).
	var back := 0.0
	var back_time := 0.0
	for side in 2:
		var low := INF
		for p in feet[side]:
			low = minf(low, p.y)
		for i in range(1, n):
			var a := feet[side][i - 1]
			var b := feet[side][i]
			var other := feet[1 - side][i]
			if a.y < low + PLANTED_BAND and b.y < low + PLANTED_BAND and b.y < other.y:
				# Figures face -Z: a planted foot travels towards +Z under a body walking forwards.
				back += b.z - a.z
				back_time += DT
	var spm := 0.0
	if crossings >= 2 and last_cross > first_cross:
		spm = float(crossings - 1) / (last_cross - first_cross) * 60.0
	return {"spm": spm, "reported": reported, "planted": back / back_time if back_time > 0.0 else 0.0}


## (time, reach) of a blow's arrival: the first sample within `ActionClips.ARRIVED` of the
## furthest reach in `curve` (time, reach in front of the hips). The fist then holds out within
## a centimetre or so, so which sample is furthest is a matter of millimetres (G-632).
static func _arrival(curve: PackedVector2Array) -> Vector2:
	var most := -INF
	for p in curve:
		most = maxf(most, p.y)
	for p in curve:
		if p.y >= most * ActionClips.ARRIVED:
			return Vector2(p.x, most)
	return Vector2(-1.0, most)


func _step_player(speed: float) -> void:
	figure.advance(DT, speed, true)


func test_the_gaits_and_the_action_clips_are_there() -> bool:
	if not check(figure.is_ready(), "figure ready"):
		return true
	for n: String in LOCOMOTION:
		check(figure.baked.clips.has(n), "locomotion clip %s" % n)
	for n: String in ActionClips.NAMES:
		check(figure.has_action(StringName(n)), "action clip %s on the player" % n)
		check(ActionClips.clips()[n].length > 0.2, "%s lasts (%.2f s)" % [n, ActionClips.clips()[n].length])
	for n: String in ActionClips.LOOPS:
		check(figure.actions.clips[n].loop_mode == Animation.LOOP_LINEAR, "%s loops" % n)
	check(figure.actions.clips["jab"].loop_mode == Animation.LOOP_NONE, "a blow plays once")
	return true


func test_walk_jog_and_sprint_step_at_a_human_cadence() -> bool:
	var cases := [
		["walk", PlayerController.WALK_SPEED, WALK_CADENCE],
		["jog", 4.0, JOG_CADENCE],
		["sprint", PlayerController.RUN_SPEED, SPRINT_CADENCE],
	]
	for c: Array in cases:
		var m := _measure(figure, float(c[1]), 1.5, 3.0, _step_player)
		var want: Vector2 = c[2]
		print("    %s at %.1f m/s: %.0f steps/min counted, %.0f reported" % [c[0], c[1], m["spm"], m["reported"]])
		check(m["spm"] >= want.x and m["spm"] <= want.y, "%s: %.0f steps a minute (human %.0f-%.0f)" % [c[0], m["spm"], want.x, want.y])
		check(absf(float(m["spm"]) - float(m["reported"])) < 8.0, "%s: the counted cadence is the one played (%.0f vs %.0f)" % [c[0], m["spm"], m["reported"]])
	check(figure.weights["sprint"] > 0.95, "at %.1f m/s the sprint plays (%.2f)" % [PlayerController.RUN_SPEED, figure.weights["sprint"]])
	return true


func test_the_walk_keeps_its_planted_foot_under_the_body() -> bool:
	for speed: float in [PlayerController.WALK_SPEED, PlayerController.WALK_SPEED * 0.6]:
		var m := _measure(figure, speed, 1.0, 3.0, _step_player)
		var slide := absf(float(m["planted"]) - speed) / speed
		print("    walk at %.2f m/s: planted foot %.2f m/s" % [speed, m["planted"]])
		check(slide < SLIDE_SHARE, "walking %.2f m/s, the planted foot goes back at %.2f m/s (%.0f%% slide)" % [speed, m["planted"], slide * 100.0])
	return true


func test_each_blow_lands_as_its_fist_arrives() -> bool:
	if not check(figure.is_ready(), "figure ready"):
		return true
	for _i in 20:
		_step_player(0.0)
	# The player's straight punches (the jab leads with the left), at the rules' wind-up, and an
	# enemy's slow telegraphed swing (a wind-up longer than the clip's lead-in).
	var cases := [[&"jab", 0, -1.0], [&"cross", 1, -1.0], [&"jab", 0, 0.45]]
	for c: Array in cases:
		var kind: StringName = c[0]
		var side: int = c[1]
		var windup: float = c[2]
		var contact := ActionClips.contact(kind)
		check(contact > 0.05, "%s: the clip has a contact frame (%.3f s)" % [kind, contact])
		var hits: Array[float] = []
		var on_hit := func(_k: StringName, _s: int) -> void: hits.append(figure.strike_time())
		figure.strike_hit.connect(on_hit)
		figure.play_strike(kind, side, windup)
		check(figure.action == kind, "%s plays its clip (%s)" % [kind, figure.action])
		var curve := PackedVector2Array()
		var t := 0.0
		for i in 60:
			_step_player(0.0)
			t += DT
			var hips := figure.poser.at(PoseRig.HIPS)
			if figure.is_striking():
				curve.append(Vector2(t, hips.z - figure.to_local(figure.strike_point()).z))
			if not figure.is_striking() and figure.action == &"":
				break
		var arrival := _arrival(curve)
		var best := arrival.y
		var best_t := arrival.x
		figure.strike_hit.disconnect(on_hit)
		if not check(hits.size() == 1, "%s: one hit signal (%d)" % [kind, hits.size()]):
			continue
		var want := windup if windup > 0.0 else Strikes.windup("punch")
		print("    %s (wind-up %.2f): contact %.3f s into the clip, damage at %.3f s, fist arrives at %.3f s, reach %.2f m ahead" % [kind, want, contact, hits[0], best_t, best])
		check(absf(hits[0] - want) <= DT + 0.001, "%s: damage at the rules' wind-up (%.3f s, rules %.3f)" % [kind, hits[0], want])
		check(absf(best_t - hits[0]) <= CONTACT_TOLERANCE, "%s: fist arrives at %.3f s, hit at %.3f s" % [kind, best_t, hits[0]])
		check(best > figure.poser.arm_length * 0.6, "%s: the fist reaches out (%.2f m ahead of the hips)" % [kind, best])
		for i in 30:
			_step_player(0.0)
		check(figure.action == &"" and figure.action_weight == 0.0, "%s: back to the gaits" % kind)
	# The hook (its clip read as a lunge, G-628) and the bat have no clip: drawn by the pose.
	figure.play_strike(&"hook", 0)
	check(figure.action == &"" and figure.is_striking(), "the hook is posed")
	for i in 40:
		_step_player(0.0)
	figure.play_strike(&"bat", 1)
	check(figure.action == &"", "the bat is not a clip")
	return true


func test_hits_play_a_reaction_and_the_jump_its_three_parts() -> bool:
	for i in 10:
		_step_player(0.0)
	figure.play_flinch(figure.global_position + Vector3(0, 1.5, -1.0), 1.0)
	check(figure.action == &"hit_head" or figure.action == &"hit_chest", "a punch plays a hit clip (%s)" % figure.action)
	for i in 120:
		_step_player(0.0)
	check(figure.action == &"", "the reaction ends (%s)" % figure.action)
	figure.play_flinch(figure.global_position + Vector3(0, 1.0, -1.0), 2.0)
	# A big blow plays the Mixamo big hit when the figure has it (G-1344), else the chest hit.
	var big: StringName = &"hit_big" if figure.has_action(&"hit_big") else &"hit_chest"
	check(figure.action == big, "a bat's blow takes it in the chest (%s, want %s)" % [figure.action, big])
	for i in 120:
		_step_player(0.0)
	figure.play_jump()
	check(figure.action == &"jump_start", "the take-off (%s)" % figure.action)
	var saw_air := false
	for i in 36:
		figure.advance(DT, 2.0, false)
		saw_air = saw_air or figure.action == &"jump_air"
	check(saw_air and figure.action == &"jump_air", "in the air (%s)" % figure.action)
	figure.advance(DT, 2.0, true)
	check(figure.action == &"jump_land", "the landing (%s)" % figure.action)
	# The landing bends the knees but is not a squat (G-632: the clip's own crouch nearly was).
	var low_hips := INF
	for i in 90:
		figure.advance(DT, 2.0, true)
		low_hips = minf(low_hips, figure.poser.at(PoseRig.HIPS).y)
	check(figure.action == &"" and figure.action_weight == 0.0, "walking again (%s)" % figure.action)
	var walk_hips := figure.poser.at(PoseRig.HIPS).y
	print("    landing: hips down to %.2f m (walking %.2f m)" % [low_hips, walk_hips])
	check(low_hips > walk_hips * 0.75, "the landing crouch keeps the hips above 3/4 of their height (%.2f of %.2f m)" % [low_hips, walk_hips])
	# A short hop (stepping off a kerb) ends without the landing clip.
	figure.play_jump()
	for i in 6:
		figure.advance(DT, 2.0, false)
	figure.advance(DT, 2.0, true)
	check(figure.action != &"jump_land", "no landing after a short drop (%s)" % figure.action)
	return true


func test_a_saree_jogs_where_others_sprint() -> bool:
	var m := PeopleManifest.open("res://assets/people/people.json")
	check((m.entry(SAREE).get("clothing", []) as Array).has("saree"), "%s wears a saree" % SAREE)
	var woman := HumanFigure.new()
	root.add_child(woman)
	check(await woman.load_model(m.model_path(SAREE), PlayerController.HEIGHT) == "", "saree figure loads")
	woman.gentle_run = true
	# At her own top speed (13 Dec 2026: a long skirt runs short quick steps, `PlayerController.SKIRT_RUN_SPEED`;
	# before, she was measured at the shirt-and-trousers RUN_SPEED for a jog's cadence of at most 184).
	var r := _measure(woman, PlayerController.SKIRT_RUN_SPEED, 1.5, 3.0, func(s: float) -> void: woman.advance(DT, s, true))
	print("    saree at %.1f m/s: %.0f steps/min, sprint weight %.2f" % [PlayerController.SKIRT_RUN_SPEED, r["spm"], woman.weights["sprint"]])
	check(woman.weights["sprint"] == 0.0 and woman.weights["run"] > 0.95, "jogging, not sprinting")
	check(r["spm"] >= JOG_CADENCE.x and r["spm"] <= HumanFigure.SKIRT_RUN_CADENCE + 6.0, "a quick jog's cadence (%.0f)" % r["spm"])
	woman.queue_free()
	return true


## The owner's saree and veshti run (13 Dec 2026): in a long skirt the player runs short quick steps, the
## ankles parted at most SKIRT_ANKLES fore and aft (the aim: 0.6 m, so the cloth holds), the planted foot
## keeping pace with the ground, at a lower top speed than in trousers; a street person in one runs the
## same short steps. Measured 13 Dec 2026 at each person's own height: the saree 0.60-0.61 m, the lungi
## 0.67 m (a taller man; shorter steps hardly part them less: the run clip's knee lift and back-kick do,
## which only a skirt run of its own can change). The limits stop any step back.
const SKIRT_ANKLES: Dictionary[String, float] = {SAREE: 0.62, "elderly-man-lungi": 0.69}


func test_a_long_skirt_runs_short_quick_steps() -> bool:
	var m := PeopleManifest.open("res://assets/people/people.json")
	for id: String in SKIRT_ANKLES:
		check(GaitStyle.wears_long_skirt(m.entry(id)), "%s wears a long skirt" % id)
		var f := HumanFigure.new()
		root.add_child(f)
		# At the height the player is drawn at (`PlayerController.load_figure`).
		if not check(await f.load_model(m.model_path(id), PlayerCast.player_height(m.height(id))) == "", "%s loads" % id):
			continue
		f.gentle_run = true
		var speed := PlayerController.SKIRT_RUN_SPEED
		var r := _measure(f, speed, 1.5, 3.0, func(s: float) -> void: f.advance(DT, s, true))
		var apart := 0.0
		for k in 90:
			f.advance(DT, speed, true)
			apart = maxf(apart, absf(f.poser.at(PoseRig.FOOT[0]).z - f.poser.at(PoseRig.FOOT[1]).z))
		# (a run's planted foot on its toes, as `CharacterChecks` measures it)
		var slide := CharacterChecks.new(f)._slide(speed, 180)
		print("    %s at %.2f m/s: %.0f steps/min, ankles %.2f m apart, planted foot off by %.0f%%, run weight %.2f" % [id, speed, r["spm"], apart, slide * 100.0, f.weights["run"]])
		check(apart <= SKIRT_ANKLES[id], "%s: the ankles part %.2f m (at most %.2f)" % [id, apart, SKIRT_ANKLES[id]])
		check(r["spm"] >= 185.0 and r["spm"] <= HumanFigure.SKIRT_RUN_CADENCE + 6.0, "%s: short quick steps (%.0f a minute)" % [id, r["spm"]])
		check(f.weights["run"] > 0.95, "%s: running, not half walking (%.2f)" % [id, f.weights["run"]])
		check(slide <= SLIDE_SHARE, "%s: the planted foot keeps pace (off by %.0f%%)" % [id, slide * 100.0])
		f.queue_free()
	check(PlayerController.SKIRT_RUN_SPEED < PlayerController.RUN_SPEED - 1.0, "a lower top speed in a long skirt")
	var body := PlayerController.new()
	root.add_child(body)
	check(await body.load_figure("res://assets/people/people.json", SAREE) == "", "the player can be the homemaker")
	check(body.long_skirt and is_equal_approx(body.top_speed(), PlayerController.SKIRT_RUN_SPEED), "she runs at %.2f m/s at most (%.2f)" % [PlayerController.SKIRT_RUN_SPEED, body.top_speed()])
	check(await body.load_figure() == "", "and back to the hero")
	check(not body.long_skirt and is_equal_approx(body.top_speed(), PlayerController.RUN_SPEED), "who runs at %.1f m/s" % PlayerController.RUN_SPEED)
	body.queue_free()
	# A street person in a saree fleeing (`PersonView`): the same short steps.
	var pool := PeoplePool.new()
	root.add_child(pool)
	await pool.prepare(PackedStringArray([SAREE]))
	await pool.gaits_ready(PackedStringArray([SAREE]))
	var v := pool.make_view(SAREE)
	root.add_child(v)
	check(v.long_skirt, "the street homemaker knows her saree")
	v.play(&"run", 3.2)
	var widest := 0.0
	for k in 90:
		v.advance(DT, 1.0, true)
		if k >= 30:
			widest = maxf(widest, absf(v.poser.at(PoseRig.FOOT[0]).z - v.poser.at(PoseRig.FOOT[1]).z))
	print("    street homemaker fleeing at 3.2 m/s: ankles %.2f m apart" % widest)
	check(widest <= SKIRT_ANKLES[SAREE], "fleeing, her ankles part %.2f m (at most %.2f)" % [widest, SKIRT_ANKLES[SAREE]])
	v.queue_free()
	pool.queue_free()
	return true


func test_a_street_persons_walk_does_not_slide() -> bool:
	var pool := PeoplePool.new()
	root.add_child(pool)
	var m := PeopleManifest.open("res://assets/people/people.json")
	var entries: Array[Dictionary] = []
	entries.assign(m.entries)
	var cast := CastPicker.create(entries)
	# The AI's walkers, each at their own pace (G-633) over the whole cruising range it gives them.
	var settings := AgentPresets.pedestrians(1)
	settings.paces = cast.walker_paces()
	check(settings.paces.size() == cast.walkers.size() and not cast.walkers.is_empty(), "a pace per walker")
	# The quickest and the slowest walk clip among the walkers, and a saree if one walks.
	var quick := 0
	var slow := 0
	for i in cast.walkers.size():
		quick = i if settings.paces[i] > settings.paces[quick] else quick
		slow = i if settings.paces[i] < settings.paces[slow] else slow
	var picks: Array[int] = [quick, slow]
	var saree := cast.walkers.find(SAREE)
	if saree >= 0:
		picks.append(saree)
	var ids := PackedStringArray()
	for i in picks:
		ids.append(cast.walkers[i])
	check(await pool.prepare(ids) == "", "street people load")
	# The motion-capture gaits (G-1370) arrive from worker threads after loading: wait for them so
	# every view below walks on them.
	await pool.gaits_ready(ids)
	var top := float((m.entry(cast.walkers[quick])["clipSpeedsMps"] as Dictionary)["walk"])
	for i in picks:
		var id := cast.walkers[i]
		var v := pool.make_view(id)
		root.add_child(v)
		var manifest_speed := float((m.entry(id)["clipSpeedsMps"] as Dictionary)["walk"])
		# Changed on purpose (G-1370): with the motion-capture gaits the walk's speed is the one
		# measured on this person's retargeted clip, not the manifest's (that of their own clip).
		var gaits := pool.gaits_of(id)
		var clip_speed := float(gaits.speeds["walk"]) if gaits != null else manifest_speed
		if LocomotionClips.from_moves():
			check(gaits != null and v.gaits == gaits, "%s walks on the motion-capture gaits" % id)
		check(is_equal_approx(v.walk_clip_speed, clip_speed), "%s walks on its measured clip speed (%.3f)" % [id, v.walk_clip_speed])
		check(is_equal_approx(settings.pace(i), manifest_speed / top), "%s: pace %.2f from the clip" % [id, settings.pace(i)])
		for variation: float in [0.0, 1.0]:
			# Cruising (`AgentPresets.Settings.speed` does not read the road for walkers).
			var speed := settings.speed(null, 0, variation) * settings.pace(i)
			v.play(&"walk", speed)
			var r := _measure(v, speed, 0.5, 3.0, func(_s: float) -> void: v.advance(DT, 3.0))
			var slide := absf(float(r["planted"]) - speed) / speed
			print("    %s at %.2f m/s (clip %.2f, pace %.2f): planted foot %.2f m/s, %.0f steps/min" % [id, speed, clip_speed, settings.pace(i), r["planted"], r["spm"]])
			check(slide < SLIDE_SHARE, "%s at %.2f m/s: the planted foot keeps up (%.0f%% slide)" % [id, speed, slide * 100.0])
			check(r["spm"] >= 80.0 and r["spm"] <= WALK_CADENCE.y, "%s at %.2f m/s: a walking cadence (%.0f, at most %.0f)" % [id, speed, r["spm"], WALK_CADENCE.y])
		# Hurrying (a scared walker speeds up to FLEE_SPEED): the quickest walk before city life
		# switches to the run (`run_from`) still plants its feet at a brisk walk's cadence.
		var top_walk := v.run_from()
		check(top_walk >= settings.speed(null, 0, 1.0) * settings.pace(i), "%s cruises below its run (%.2f m/s)" % [id, top_walk])
		v.play(&"walk", top_walk)
		var h := _measure(v, top_walk, 0.5, 3.0, func(_s: float) -> void: v.advance(DT, 3.0))
		var h_slide := absf(float(h["planted"]) - top_walk) / top_walk
		print("    %s hurrying at %.2f m/s: planted foot %.2f m/s, %.0f steps/min" % [id, top_walk, h["planted"], h["spm"]])
		check(h_slide < SLIDE_SHARE, "%s hurrying: the planted foot keeps up (%.0f%% slide)" % [id, h_slide * 100.0])
		check(h["spm"] <= BRISK_WALK_CADENCE, "%s hurrying: a brisk walk, not a scurry (%.0f steps/min)" % [id, h["spm"]])
		v.queue_free()
	pool.queue_free()
	return true


## The gait clip's name is `gait_anim` (G-1370): the motion-capture gaits live in their own library
## once retargeted, so the name may be "mx/walk" rather than "walk".
func test_a_street_person_fights_with_the_clips_once_loaded() -> bool:
	var pool := PeoplePool.new()
	root.add_child(pool)
	var id := "it-professional-m"
	check(await pool.prepare(PackedStringArray([id])) == "", "street person loads")
	var v := pool.make_view(id)
	root.add_child(v)
	v.play(&"idle")
	v.advance(DT, 3.0)
	# Before the clips are ready the pose draws the blow, and asks for the clips.
	v.play_strike(&"jab", 1)
	check(v.action == &"" and v.is_striking(), "the first blow is posed while the clips load")
	var started := Time.get_ticks_msec()
	check(await wait_until(func() -> bool: return v.actions != null, 1200), "the fight clips are retargeted")
	print("    fight clips for %s ready in %d ms" % [id, Time.get_ticks_msec() - started])
	for n: String in ActionClips.FIGHT:
		check(v.has_action(StringName(n)), "%s has %s" % [id, n])
	for i in 40:
		v.advance(DT, 3.0)
	# An enemy's jab is right-handed: the cross clip draws it, its fist out on the hit frame.
	var hit_at: Array[float] = []
	var on_hit := func(_k: StringName, _s: int) -> void: hit_at.append(v.strike_time())
	v.strike_hit.connect(on_hit)
	v.play_strike(&"jab", 1)
	check(v.action == &"cross", "an enemy's right-handed jab plays the cross (%s)" % v.action)
	var curve := PackedVector2Array()
	var t := 0.0
	for i in 60:
		v.advance(DT, 3.0)
		t += DT
		if v.is_striking():
			curve.append(Vector2(t, v.poser.at(PoseRig.HIPS).z - v.to_local(v.strike_point()).z))
	var best_t := _arrival(curve).x
	v.strike_hit.disconnect(on_hit)
	check(hit_at.size() == 1, "one hit (%d)" % hit_at.size())
	if hit_at.size() == 1:
		check(absf(best_t - hit_at[0]) <= CONTACT_TOLERANCE, "fist arrives at %.3f s, hit at %.3f s" % [best_t, hit_at[0]])
	check(v.action == &"" and v.player.current_animation == String(v.gait_anim(&"idle")), "back to the idle clip (%s, %s)" % [v.action, v.player.current_animation])
	# Hit standing: a reaction clip; setting off during it, the walk takes over at its own pace
	# (G-632: the clips stand on the idle's legs, so a walking body must not glide on them).
	v.play_flinch(v.global_position + Vector3(0, 1.5, -1.0), 1.0)
	check(v.action == &"hit_head" or v.action == &"hit_chest", "a hit plays a reaction (%s)" % v.action)
	v.play(&"walk", 1.2)
	for i in 10:
		v.advance(DT, 3.0)
	check(v.action == &"" and v.player.current_animation == String(v.gait_anim(&"walk")), "setting off ends the reaction (%s, %s)" % [v.action, v.player.current_animation])
	# Changed on purpose (G-1370): a pace well under the motion-capture walk's own takes shorter
	# steps, so the rate times the stride (not the rate alone) carries the body at 1.2 m/s.
	check(is_equal_approx(v.player.speed_scale * v.stride_length() * v.walk_clip_speed, 1.2), "at the walk's own pace (rate %.2f, stride %.2f)" % [v.player.speed_scale, v.stride_length()])
	# Hit while walking, and a blow thrown walking: posed over the walk, no clip.
	v.play_flinch(v.global_position + Vector3(0, 1.5, -1.0), 1.0)
	check(v.action == &"" and v.player.current_animation == String(v.gait_anim(&"walk")), "a walker reels over the walk (%s)" % v.action)
	for i in 40:
		v.advance(DT, 3.0)
	v.play_strike(&"jab", 1)
	check(v.action == &"" and v.is_striking(), "a blow thrown walking is posed (%s)" % v.action)
	for i in 40:
		v.advance(DT, 3.0)
	v.play(&"idle")
	for i in 20:
		v.advance(DT, 3.0)
	check(v.action == &"" and v.player.current_animation == String(v.gait_anim(&"idle")), "standing again (%s)" % v.player.current_animation)
	check(is_equal_approx(v.player.speed_scale, 1.0), "at its own pace (%.2f)" % v.player.speed_scale)
	# Knocked down mid-reaction: the clip gives way to the fall.
	v.play_flinch(v.global_position + Vector3(0, 1.5, -1.0), 1.0)
	v.play_fall(Vector3(0, 1.0, 3.0))
	check(v.action == &"", "a fall ends the reaction")
	pool.queue_free()
	return true


func test_a_box_is_carried_on_the_carry_clip_in_step_with_the_legs() -> bool:
	figure.carry(true, &"box")
	for i in 30:
		_step_player(PlayerController.WALK_SPEED)
	check(figure.upper == &"carry", "carrying a box plays the carry clip (%s)" % figure.upper)
	for side in 2:
		var miss := figure.to_global(figure.poser.palm(side)).distance_to(figure.carry_anchor(side))
		check(miss < 0.05, "hand %d still on the box (%.3f m)" % [side, miss])
	figure.carry(false)
	for i in 30:
		_step_player(0.0)
	check(figure.upper == &"", "put down, the clip goes (%s)" % figure.upper)
	return true


## Ground-plane positions of both feet (figure space).
static func _feet(poser: PoseRig) -> Array[Vector2]:
	var l := poser.at(PoseRig.FOOT[0])
	var r := poser.at(PoseRig.FOOT[1])
	return [Vector2(l.x, l.z), Vector2(r.x, r.z)]


## The furthest either foot moves on the ground while `step` runs `n` times.
static func _feet_travel(poser: PoseRig, n: int, step: Callable) -> float:
	var start := _feet(poser)
	var most := 0.0
	for i in n:
		step.call()
		var now := _feet(poser)
		for side in 2:
			most = maxf(most, now[side].distance_to(start[side]))
	return most


func test_standing_blows_and_hits_keep_the_feet_still() -> bool:
	if not check(figure.is_ready(), "figure ready"):
		return true
	# The player: jab, cross, a punch's hit, a bat's hit.
	var cases := [[&"jab", 0, 0.0], [&"cross", 1, 0.0], [&"", 0, 1.0], [&"", 0, 1.4]]
	for c: Array in cases:
		for i in 60:
			_step_player(0.0)
		var kind: StringName = c[0]
		if kind != &"":
			figure.play_strike(kind, int(c[1]))
		else:
			figure.play_flinch(figure.global_position + Vector3(0, 1.5, -1.0), float(c[2]))
		var name := figure.action
		check(name != &"", "a clip plays (%s)" % name)
		check(HumanFigure.layer_of(name) == "blow", "%s plays over the gait's legs" % name)
		var moved := _feet_travel(figure.poser, 60, func() -> void: _step_player(0.0))
		print("    player %s: feet moved %.3f m" % [name, moved])
		check(moved < FEET_STILL, "player %s: the feet stay put (%.3f m)" % [name, moved])
	# A street person, standing.
	var pool := PeoplePool.new()
	root.add_child(pool)
	var id := "it-professional-m"
	check(await pool.prepare(PackedStringArray([id])) == "", "street person loads")
	var v := pool.make_view(id)
	root.add_child(v)
	v.play(&"idle")
	v.load_actions()
	check(await wait_until(func() -> bool: return v.actions != null, 1200), "the fight clips are retargeted")
	for blow: bool in [true, false]:
		for i in 40:
			v.advance(DT, 3.0)
		if blow:
			v.play_strike(&"jab", 1)
		else:
			v.play_flinch(v.global_position + Vector3(0, 1.5, -1.0), 1.0)
		var name := v.action
		check(name != &"", "a clip plays on %s (%s)" % [id, name])
		var moved := _feet_travel(v.poser, 60, func() -> void: v.advance(DT, 3.0))
		print("    %s %s: feet moved %.3f m" % [id, name, moved])
		check(moved < FEET_STILL, "%s %s: the feet stay put (%.3f m)" % [id, name, moved])
	pool.queue_free()
	return true


func test_a_blow_thrown_walking_keeps_the_legs_walking() -> bool:
	if not check(figure.is_ready(), "figure ready"):
		return true
	# A jab, a cross and a hit taken, one every 0.4 s, walking: the legs keep their cadence and
	# the planted foot keeps up with the body as without blows.
	var n: Array[int] = [0]
	var punching := func(speed: float) -> void:
		n[0] += 1
		if n[0] % 24 == 0:
			var k: int = (n[0] / 24) % 3
			if k == 2:
				figure.play_flinch(figure.global_position + Vector3(0, 1.5, -1.0), 1.0)
			else:
				figure.play_strike(&"jab" if k == 0 else &"cross", k)
		figure.advance(DT, speed, true)
	var m := _measure(figure, PlayerController.WALK_SPEED, 1.0, 3.0, punching)
	var slide := absf(float(m["planted"]) - PlayerController.WALK_SPEED) / PlayerController.WALK_SPEED
	print("    walking with blows: %.0f steps/min, planted foot %.2f m/s" % [m["spm"], m["planted"]])
	check(m["spm"] >= WALK_CADENCE.x and m["spm"] <= WALK_CADENCE.y, "the legs keep walking (%.0f steps a minute)" % m["spm"])
	check(slide < SLIDE_SHARE, "the planted foot keeps up while punching (%.0f%% slide)" % (slide * 100.0))
	return true


func test_a_fall_ends_any_clip_and_is_not_a_jump() -> bool:
	for i in 20:
		_step_player(0.0)
	figure.play_flinch(figure.global_position + Vector3(0, 1.5, -1.0), 1.0)
	_step_player(0.0)
	check(figure.action != &"", "a hit clip plays (%s)" % figure.action)
	figure.play_fall(Vector3(0.0, 2.0, 3.0))
	check(figure.action == &"" and figure.action_weight == 0.0 and figure.action_cover() == 0.0, "the fall ends it at once")
	var jumped := false
	for i in 30:
		figure.advance(DT, 0.0, false)
		jumped = jumped or figure.action != &""
	check(not jumped, "thrown through the air is not the jump's air clip")
	return true


func test_passengers_retarget_no_action_clips() -> bool:
	var f := HumanFigure.new()
	f.wants_actions = false
	root.add_child(f)
	check(await f.load_model(PeopleManifest.DEFAULT_PLAYER, PlayerController.HEIGHT) == "", "loads")
	check(f.actions == null and not f.has_action(&"jab"), "no action clips")
	check(not (f.tree.tree_root as AnimationNodeBlendTree).has_node("blow"), "no action layers")
	f.play_strike(&"jab", 0)
	check(f.is_striking() and f.action == &"", "a blow is still posed")
	f.queue_free()
	# The hook is not read or retargeted (its clip read as a lunge, G-628).
	check(not ActionClips.NAMES.has("hook") and not figure.has_action(&"hook"), "no hook clip")
	return true


func test_a_saree_outfit_runs_gently_from_the_manifest() -> bool:
	var m := PeopleManifest.open("res://assets/people/people.json")
	check(PlayerController.runs_gently(m, SAREE), "%s runs gently" % SAREE)
	check(not PlayerController.runs_gently(m, "it-professional-m"), "a shirt and trousers sprint")
	return true


func test_street_fight_clips_load_without_a_mesh_scan() -> bool:
	var pool := PeoplePool.new()
	root.add_child(pool)
	var id := "homemaker"
	check(await pool.prepare(PackedStringArray([id])) == "", "street person loads")
	var a := pool.make_view(id)
	root.add_child(a)
	check(a.fight_rig != null and a.fight_soles != null, "the pool hands over the measured rig and soles")
	var t := Time.get_ticks_usec()
	a.load_actions()
	var first := Time.get_ticks_usec() - t
	print("    %s: load_actions took %.1f ms on the main thread before the worker" % [id, first / 1000.0])
	check(first < 6000, "no mesh scan mid-fight (%.1f ms)" % (first / 1000.0))
	check(await wait_until(func() -> bool: return a.actions != null, 1500), "clips ready")
	var b := pool.make_view(id)
	root.add_child(b)
	t = Time.get_ticks_usec()
	b.load_actions()
	print("    a second %s: %.2f ms, ready at once: %s" % [id, (Time.get_ticks_usec() - t) / 1000.0, b.actions != null])
	check(b.actions != null, "a second view of the same person has the clips at once")
	if b.actions != null:
		check(a.actions != b.actions and a.actions.clips["jab"] == b.actions.clips["jab"], "shared clips, own result")
	pool.queue_free()
	return true


## The rotation track of `bone` (a PoseRig bone) in `clip`, or -1.
static func _rot_track(clip: Animation, poser: PoseRig, bone: int) -> int:
	var name := poser.skeleton.get_bone_name(poser.index[bone])
	for t in clip.get_track_count():
		if clip.track_get_type(t) == Animation.TYPE_ROTATION_3D and clip.track_get_path(t).get_concatenated_subnames() == name:
			return t
	return -1


func test_a_knocked_down_figure_gets_up_on_the_get_up_clip() -> bool:
	if not check(figure.is_ready() and figure.has_action(&"get_up"), "the player has the get-up clip"):
		return true
	var ups: Array[int] = [0]
	figure.got_up.connect(func() -> void: ups[0] += 1)
	for i in 10:
		_step_player(0.0)
	# A shove from the front: falls on the back, lies, gets up.
	figure.play_fall(figure.global_basis * Vector3(0, 0, 2.0))
	check(figure.gets_up_on_clip(), "the get-up will play the clip")
	for i in roundi((Knockdown.FALL_TIME + 1.0) / DT):
		_step_player(0.0)
	check(figure.knockdown_state() == &"down", "down (%s)" % figure.knockdown_state())
	var r := figure.poser
	var lying_hips := r.at(PoseRig.HIPS).y
	figure.play_getup()
	var clip: Animation = figure.actions.clips["get_up"]
	var bones: Array[int] = [PoseRig.SPINE1, PoseRig.UPLEG[0], PoseRig.LEG[1], PoseRig.ARM[0]]
	var last: Array[Vector3] = []
	var jump := 0.0
	var low := INF
	var n := roundi(Knockdown.GETUP_TIME / DT)
	# After the Mixamo fall (7 Dec 2026) the body first eases from the fall's own lying pose into the
	# clip's first pose (`Knockdown.RISE_FROM_CLIP`); the clip then plays as before.
	var ease := roundi(figure.getup_ease() / DT)
	var off := 0.0
	var mid_hips := 0.0
	for i in ease + n + 3:
		_step_player(0.0)
		var k := 0
		for b: int in [PoseRig.HEAD, PoseRig.HIPS, PoseRig.HAND[0], PoseRig.HAND[1], PoseRig.FOOT[0], PoseRig.FOOT[1]]:
			var p := r.at(b)
			if last.size() > k:
				jump = maxf(jump, p.distance_to(last[k]))
				last[k] = p
			else:
				last.append(p)
			k += 1
		if figure.knockdown_state() != &"":
			low = minf(low, r.lowest_joint())
		if i == ease + n / 2 - 1:
			# Halfway: the clip's own pose (the lying pose has blended in, the gait not yet).
			var ct := lerpf(Knockdown.CLIP_FROM, clip.length, float(i + 1 - ease) / float(n))
			for b in bones:
				var want := clip.rotation_track_interpolate(_rot_track(clip, r, b), ct)
				off = maxf(off, r.skeleton.get_bone_pose_rotation(r.index[b]).angle_to(want))
			mid_hips = r.at(PoseRig.HIPS).y
	print("    get-up on the clip: hips %.2f m lying, %.2f m halfway; largest joint step %.3f m, lowest joint %.3f m, off the clip halfway %.1f deg" % [lying_hips, mid_hips, jump, low, rad_to_deg(off)])
	check(off < deg_to_rad(3.0), "halfway up, the body is in the clip's pose (%.1f deg off)" % rad_to_deg(off))
	check(mid_hips > lying_hips + 0.15, "halfway up, the hips have risen (%.2f from %.2f m)" % [mid_hips, lying_hips])
	check(jump < 0.15, "no snaps (%.3f m a frame)" % jump)
	check(low > -0.005, "never through the ground (%.3f m)" % low)
	check(figure.knockdown_state() == &"" and ups[0] == 1, "up in GETUP_TIME, once (%s, %d)" % [figure.knockdown_state(), ups[0]])
	for i in 20:
		_step_player(0.0)
	check(r.at(PoseRig.HEAD).y > 1.4, "standing (head %.2f m)" % r.at(PoseRig.HEAD).y)
	check(figure.feet_height() > -0.01 and figure.feet_height() < 0.02, "soles on the ground (%.3f m)" % figure.feet_height())
	# Without action clips (a passenger) the key poses still get the figure up.
	var plain := HumanFigure.new()
	plain.wants_actions = false
	root.add_child(plain)
	check(await plain.load_model(PeopleManifest.DEFAULT_PLAYER, PlayerController.HEIGHT) == "", "loads")
	plain.advance(DT, 0.0, true)
	plain.play_fall(plain.global_basis * Vector3(0, 0, 2.0))
	check(not plain.gets_up_on_clip(), "no clip without action clips")
	for i in roundi((Knockdown.FALL_TIME + 0.5) / DT):
		plain.advance(DT, 0.0, true)
	plain.play_getup()
	for i in roundi(Knockdown.GETUP_TIME / DT) + 3:
		plain.advance(DT, 0.0, true)
	check(plain.knockdown_state() == &"", "up on the key poses")
	plain.queue_free()
	return true


func test_a_street_person_knocked_down_gets_up_on_the_clip() -> bool:
	var pool := PeoplePool.new()
	root.add_child(pool)
	var id := "homemaker"
	check(await pool.prepare(PackedStringArray([id])) == "", "street person loads")
	var v := pool.make_view(id)
	root.add_child(v)
	v.play(&"walk", 1.2)
	v.advance(DT, 3.0)
	# A fall asks for the clips, so they are there by the time the person gets up.
	v.play_fall(Vector3(0.0, 1.0, 3.0))
	check(await wait_until(func() -> bool: return v.actions != null, 1500), "the clips load while down")
	for i in 60:
		v.advance(DT, 3.0)
	check(v.knockdown_state() == &"down", "down (%s)" % v.knockdown_state())
	v.play_getup()
	check(v.gets_up_on_clip(), "the get-up plays the clip")
	var low := INF
	for i in roundi(Knockdown.GETUP_TIME / DT) + 3:
		v.advance(DT, 3.0)
		if v.knockdown_state() != &"":
			low = minf(low, v.poser.lowest_joint())
	check(v.knockdown_state() == &"", "up again (%s)" % v.knockdown_state())
	check(v.poser.at(PoseRig.HEAD).y > 1.3, "standing (head %.2f m)" % v.poser.at(PoseRig.HEAD).y)
	check(low > -0.005, "never through the ground (%.3f m)" % low)
	pool.queue_free()
	return true
