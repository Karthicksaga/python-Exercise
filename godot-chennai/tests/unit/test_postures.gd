extends TestCase
## The posture rules without a model (G-960…G-964): the idle variants' timing in game time, the gait
## personalities and how they are chosen, and the strafing angles.

const DT := 1.0 / 60.0


## Steps a scheduler standing still for `seconds`; returns the variants started, in order, with the
## time each started, its length and the plain idle before it.
func _run_idle(v: IdleVariants, seconds: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var t := 0.0
	var last_end := 0.0
	var playing := IdleVariants.NONE
	for i in roundi(seconds / DT):
		v.step(DT, true)
		t += DT
		var a := v.amount()
		check(a >= 0.0 and a <= 1.0, "amount within 0..1 (%.3f)" % a)
		if v.variant != playing:
			if playing != IdleVariants.NONE:
				last_end = t
			if v.variant != IdleVariants.NONE:
				out.append({"kind": v.variant, "at": t, "length": v.length, "gap": t - last_end, "standing": v.standing})
			playing = v.variant
	return out


func test_idle_variants_cycle_through_every_kind_with_random_timing() -> bool:
	var v := IdleVariants.new(42)
	var runs := _run_idle(v, 400.0)
	check(runs.size() >= 20, "many variants in 400 s standing (%d)" % runs.size())
	var first: Dictionary = runs[0]
	check(float(first["at"]) >= IdleVariants.FIRST_AFTER.x - DT and float(first["at"]) <= IdleVariants.FIRST_AFTER.y + DT, "the first comes after %.1f-%.1f s standing (%.2f)" % [IdleVariants.FIRST_AFTER.x, IdleVariants.FIRST_AFTER.y, first["at"]])
	var seen: Dictionary = {}
	var gaps := PackedFloat32Array()
	var last := IdleVariants.NONE
	for i in runs.size():
		var r: Dictionary = runs[i]
		var kind: StringName = r["kind"]
		seen[kind] = true
		check(kind != last, "never the same variant twice running (%s at %.1f s)" % [kind, r["at"]])
		last = kind
		var span: Vector2 = IdleVariants.LENGTH[kind]
		check(float(r["length"]) >= span.x and float(r["length"]) <= span.y, "%s lasts %.1f-%.1f s (%.2f)" % [kind, span.x, span.y, r["length"]])
		if kind == IdleVariants.PHONE:
			check(float(r["standing"]) >= IdleVariants.PHONE_AFTER, "the phone only after a long wait (%.1f s)" % r["standing"])
		if i > 0:
			gaps.append(float(r["gap"]))
			check(float(r["gap"]) >= IdleVariants.BETWEEN.x - DT and float(r["gap"]) <= IdleVariants.BETWEEN.y + DT, "plain idle between variants %.1f-%.1f s (%.2f)" % [IdleVariants.BETWEEN.x, IdleVariants.BETWEEN.y, r["gap"]])
	for kind in IdleVariants.ALL:
		check(seen.has(kind), "%s comes up" % kind)
	# Random timing: the gaps are not all alike.
	var lo := INF
	var hi := -INF
	for g in gaps:
		lo = minf(lo, g)
		hi = maxf(hi, g)
	check(hi - lo > 1.5, "the gaps vary (%.2f-%.2f s)" % [lo, hi])
	return true


func test_idle_variants_are_the_same_for_the_same_seed() -> bool:
	var a := _run_idle(IdleVariants.new(9), 120.0)
	var b := _run_idle(IdleVariants.new(9), 120.0)
	var c := _run_idle(IdleVariants.new(10), 120.0)
	assert_eq(a.size(), b.size(), "same seed, same count")
	var same := true
	for i in mini(a.size(), b.size()):
		same = same and a[i]["kind"] == b[i]["kind"] and is_equal_approx(float(a[i]["at"]), float(b[i]["at"]))
	check(same, "same seed, same sequence")
	var differs := a.size() != c.size()
	for i in mini(a.size(), c.size()):
		differs = differs or not is_equal_approx(float(a[i]["at"]), float(c[i]["at"]))
	check(differs, "another seed, another sequence")
	return true


func test_moving_cuts_a_variant_and_waits_again() -> bool:
	var v := IdleVariants.new(3)
	var guard := 0
	while v.variant == IdleVariants.NONE and guard < 2000:
		v.step(DT, true)
		guard += 1
	check(v.variant != IdleVariants.NONE, "a variant started")
	for i in 30:
		v.step(DT, true)
	for i in roundi((IdleVariants.CUT_FADE + 0.05) / DT):
		v.step(DT, false)
	assert_eq(v.variant, IdleVariants.NONE, "walking off ends it within its short fade")
	assert_eq(v.amount(), 0.0, "and nothing shows")
	var waited := 0.0
	while v.variant == IdleVariants.NONE and waited < 30.0:
		v.step(DT, true)
		waited += DT
	check(waited >= IdleVariants.FIRST_AFTER.x - DT, "a new stop waits before fidgeting (%.2f s)" % waited)
	var no_phone := IdleVariants.new(5)
	no_phone.phone_allowed = false
	for r: Dictionary in _run_idle(no_phone, 300.0):
		check(r["kind"] != IdleVariants.PHONE, "no phone when it is not allowed")
	return true


func test_gait_styles_are_chosen_from_the_cast() -> bool:
	assert_eq(GaitStyle.pick({"age": "elderly", "roles": ["pedestrian"]}, 17), GaitStyle.ELDERLY, "old people walk as the elderly")
	var counts: Dictionary = {}
	for key in 2000:
		var s := GaitStyle.pick({"age": "middle", "roles": ["pedestrian"]}, key - 1000)
		counts[s] = int(counts.get(s, 0)) + 1
		assert_eq(GaitStyle.pick({"age": "middle", "roles": ["pedestrian"]}, key - 1000), s, "the same key keeps its style")
	for s: StringName in [GaitStyle.RELAXED, GaitStyle.SLOW, GaitStyle.BRISK, GaitStyle.HURRIED]:
		check(int(counts.get(s, 0)) > 40, "%s walkers in the street (%d of 2000)" % [s, int(counts.get(s, 0))])
	check(int(counts[GaitStyle.RELAXED]) > int(counts[GaitStyle.BRISK]) and int(counts[GaitStyle.RELAXED]) > int(counts[GaitStyle.SLOW]), "most walk relaxed (%s)" % [counts])
	check(not counts.has(GaitStyle.ELDERLY), "only the old walk as the elderly")
	var hurried := 0
	for key in 400:
		var d := GaitStyle.pick({"age": "young", "roles": ["delivery", "pedestrian"]}, key)
		check(d == GaitStyle.HURRIED or d == GaitStyle.BRISK, "a delivery rider hurries or walks briskly (%s)" % d)
		if d == GaitStyle.HURRIED:
			hurried += 1
		var c := GaitStyle.pick({"age": "child", "roles": ["school"]}, key)
		check(c == GaitStyle.BRISK or c == GaitStyle.RELAXED, "a child walks briskly or relaxed (%s)" % c)
	check(hurried > 100, "delivery riders hurry often (%d of 400)" % hurried)
	return true


func test_gait_style_numbers() -> bool:
	var relaxed := GaitStyle.profile(GaitStyle.RELAXED)
	check(relaxed.arm_gain == 1.0 and relaxed.stride == 1.0 and relaxed.stoop == 0.0 and relaxed.lean == 0.0, "relaxed is the walk as before")
	var old := GaitStyle.profile(GaitStyle.ELDERLY)
	check(old.stride < 0.85 and old.stoop > 0.1 and old.arm_gain < 0.6, "the elderly: short steps, a stoop, little arm swing")
	var hurried := GaitStyle.profile(GaitStyle.HURRIED)
	check(hurried.arm_gain > 1.2 and hurried.lean > 0.05 and hurried.stride > 1.0, "hurried: big swing, leaning in, long strides")
	var slow := GaitStyle.profile(GaitStyle.SLOW)
	check(slow.arm_gain < 1.0 and slow.stride < 1.0, "slow: small swing, short steps")
	var brisk := GaitStyle.profile(GaitStyle.BRISK)
	check(brisk.arm_gain > 1.0 and brisk.elbow > 0.0, "brisk: bigger swing, bent elbows")
	assert_eq(GaitStyle.profile(&"nonsense").name, GaitStyle.RELAXED, "an unknown style walks relaxed")
	check(GaitStyle.profile(GaitStyle.BRISK) == brisk, "profiles are shared, not made per call")
	return true


func test_strafe_angles() -> bool:
	# Facing north (yaw 0, -Z): moving east (+X) is to the right, -PI/2.
	assert_near(PlayerController.travel_angle(2.0, 0.0, 0.0), -PI / 2.0, 0.001, "east of north is right")
	assert_near(PlayerController.travel_angle(-2.0, 0.0, 0.0), PI / 2.0, 0.001, "west is left")
	assert_near(absf(PlayerController.travel_angle(0.0, 2.0, 0.0)), PI, 0.001, "south is behind")
	assert_near(PlayerController.travel_angle(0.0, -2.0, 0.0), 0.0, 0.001, "north is ahead")
	assert_near(PlayerController.travel_angle(-2.0, 0.0, PI / 2.0), 0.0, 0.001, "facing west, moving west: ahead")
	assert_eq(PlayerController.travel_angle(0.05, 0.05, 0.0), 0.0, "barely moving: no angle")
	var side := HumanFigure.strafe_hips(PI / 2.0)
	assert_near(side.x, minf(PI / 2.0 * HumanFigure.STRAFE_HIPS_SHARE, HumanFigure.STRAFE_HIPS_MAX), 0.001, "stepping left, the hips turn left")
	assert_eq(side.y, 0.0, "sideways is not backwards")
	check(HumanFigure.strafe_hips(-PI / 2.0).x < 0.0, "stepping right, the hips turn right")
	var back := HumanFigure.strafe_hips(PI)
	assert_eq(back.y, 1.0, "straight back walks backwards")
	assert_near(back.x, 0.0, 0.001, "with the hips square")
	var back_left := HumanFigure.strafe_hips(PI * 0.8)
	check(back_left.y == 1.0 and back_left.x < 0.0, "back and to the left: backwards, hips turned to the right of the reverse")
	return true
