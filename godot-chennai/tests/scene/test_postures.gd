extends TestCase
## The postures on the real player model, in game time (G-960…G-964): idle variants change the pose
## while standing and stop when walking, setting off and stopping move the trunk and settle, a
## crouch lowers the hips with the soles planted, a limp makes the stride uneven, the gait styles
## change a street person's walk, and the player strafes facing a target.

const DT := 1.0 / 60.0
## Soles off the ground at any step, metres (as test_human_figure).
const SOLE_TOLERANCE := 0.01

var figure: HumanFigure


func before_each() -> void:
	figure = HumanFigure.new()
	root.add_child(figure)
	var error := await figure.load_model(PeopleManifest.DEFAULT_PLAYER, PlayerController.HEIGHT)
	check(error == "", "player model loads: %s" % error)


## Steps the figure `seconds` at `speed`; returns the soles' range and calls `each` (if valid) per step.
func _run(speed: float, seconds: float, each: Callable = Callable()) -> Vector2:
	var low := INF
	var high := -INF
	for i in roundi(seconds / DT):
		figure.advance(DT, speed, true)
		var h := figure.feet_height()
		low = minf(low, h)
		high = maxf(high, h)
		if each.is_valid():
			each.call()
	return Vector2(low, high)


func _soles_ok(r: Vector2, what: String) -> void:
	check(r.x > -SOLE_TOLERANCE and r.y < SOLE_TOLERANCE, "%s: soles %.4f..%.4f m" % [what, r.x, r.y])


## The head's and both hands' places relative to the feet (figure frame), one vector each.
func _marks() -> PackedVector3Array:
	var p := figure.poser
	return PackedVector3Array([p.at(PoseRig.HEAD), p.at(PoseRig.HAND[0]), p.at(PoseRig.HAND[1]), p.at(PoseRig.HIPS)])


func test_idle_variants_change_the_pose_and_stop_when_walking() -> bool:
	if not figure.is_ready():
		return false
	_run(0.0, 2.0)
	var calm := _marks()
	var moved := {"head": 0.0, "hands": 0.0, "hips": 0.0, "yaw": 0.0}
	var kinds: Dictionary = {}
	var head_fwd := figure.poser.pose(PoseRig.HEAD).basis.orthonormalized()
	var soles := _run(0.0, 60.0, func() -> void:
		var m := _marks()
		moved["head"] = maxf(float(moved["head"]), m[0].distance_to(calm[0]))
		moved["hands"] = maxf(float(moved["hands"]), maxf(m[1].distance_to(calm[1]), m[2].distance_to(calm[2])))
		moved["hips"] = maxf(float(moved["hips"]), Vector2(m[3].x, m[3].z).distance_to(Vector2(calm[3].x, calm[3].z)))
		var now := figure.poser.pose(PoseRig.HEAD).basis.orthonormalized()
		moved["yaw"] = maxf(float(moved["yaw"]), rad_to_deg((now * Vector3.FORWARD).angle_to(head_fwd * Vector3.FORWARD)))
		if figure.idle_variants.variant != IdleVariants.NONE:
			kinds[figure.idle_variants.variant] = true)
	print("    idle 60 s: %d variants %s; head moved %.3f m (turned %.0f°), hands %.3f m, hips %.3f m sideways; soles %.4f..%.4f m" % [figure.idle_variants.started, kinds.keys(), moved["head"], moved["yaw"], moved["hands"], moved["hips"], soles.x, soles.y])
	check(figure.idle_variants.started >= 4, "variants come and go in a minute standing (%d)" % figure.idle_variants.started)
	check(kinds.size() >= 3, "several kinds (%s)" % [kinds.keys()])
	check(float(moved["yaw"]) > 20.0, "looking round turns the head (%.0f°)" % moved["yaw"])
	if kinds.has(IdleVariants.STRETCH):
		check(float(moved["hands"]) > 0.35, "the stretch lifts the hands (%.2f m)" % moved["hands"])
	if kinds.has(IdleVariants.SHIFT):
		check(float(moved["hips"]) > 0.025, "the weight shift moves the hips (%.3f m)" % moved["hips"])
	_soles_ok(soles, "idle variants")
	# Walking off: whatever plays fades out at once, the phone goes away, nothing starts while walking.
	_soles_ok(_run(1.6, 2.0), "walking off")
	assert_eq(figure.idle_variants.variant, IdleVariants.NONE, "no variant while walking")
	assert_eq(figure.idle_variants.amount(), 0.0, "nothing of it shows")
	check(figure.upper != &"phone", "the phone is put away (%s)" % figure.upper)
	return true


func test_setting_off_and_stopping_move_the_trunk_then_settle() -> bool:
	if not figure.is_ready():
		return false
	figure.idle_variants_enabled = false
	_run(0.0, 1.0)
	var rest := figure.poser.at(PoseRig.HEAD).z - figure.poser.at(PoseRig.HIPS).z
	_run(4.0, 2.0)
	var lean := [0.0, 0.0]
	var soles := _run(0.0, HumanFigure.STOP_TIME, func() -> void:
		var d := figure.poser.at(PoseRig.HEAD).z - figure.poser.at(PoseRig.HIPS).z
		lean[0] = minf(float(lean[0]), d - rest)
		lean[1] = maxf(float(lean[1]), d - rest))
	_run(0.0, 0.5)
	var after := figure.poser.at(PoseRig.HEAD).z - figure.poser.at(PoseRig.HIPS).z
	print("    stop from 4 m/s: head %.3f m forward .. %.3f m back of its rest, settled at %.4f" % [-float(lean[0]), float(lean[1]), after - rest])
	# Forwards is -Z: the trunk pitches forwards with the stop's momentum, then back past upright.
	check(float(lean[0]) < -0.02, "the trunk pitches forwards as the walk stops (%.3f m)" % -float(lean[0]))
	check(float(lean[1]) > 0.005, "and rocks back before settling (%.3f m)" % lean[1])
	assert_near(after, rest, 0.01, "then stands as before")
	_soles_ok(soles, "stopping")
	_run(0.0, 1.0)
	var start := [0.0]
	var start_soles := _run(1.6, HumanFigure.START_TIME, func() -> void:
		start[0] = minf(float(start[0]), figure.poser.at(PoseRig.HEAD).z - figure.poser.at(PoseRig.HIPS).z - rest))
	check(float(start[0]) < -0.03, "setting off pushes the trunk forwards (%.3f m)" % -float(start[0]))
	_soles_ok(start_soles, "setting off")
	return true


func test_a_crouch_lowers_the_hips_with_the_soles_planted() -> bool:
	if not figure.is_ready():
		return false
	figure.idle_variants_enabled = false
	_run(0.0, 1.0)
	var standing := figure.poser.at(PoseRig.HIPS).y
	var head := figure.poser.at(PoseRig.HEAD).y
	figure.crouch_target = 1.0
	var soles := _run(0.0, 1.0)
	var low := figure.poser.at(PoseRig.HIPS).y
	var low_head := figure.poser.at(PoseRig.HEAD).y
	print("    crouch: hips %.2f -> %.2f m, head %.2f -> %.2f m; soles %.4f..%.4f m" % [standing, low, head, low_head, soles.x, soles.y])
	check(standing - low > 0.25, "the hips drop (%.2f m)" % (standing - low))
	check(head - low_head > 0.25, "the head comes down (%.2f m)" % (head - low_head))
	# Knees forwards, not splayed: each knee ahead of its hip, and no wider apart than the feet allow.
	for side in 2:
		check(figure.poser.at(PoseRig.LEG[side]).z < figure.poser.at(PoseRig.UPLEG[side]).z - 0.15, "the %s knee bends forwards" % ["left", "right"][side])
	var knees := absf(figure.poser.at(PoseRig.LEG[0]).x - figure.poser.at(PoseRig.LEG[1]).x)
	var feet := absf(figure.poser.at(PoseRig.FOOT[0]).x - figure.poser.at(PoseRig.FOOT[1]).x)
	check(knees < feet + 0.12, "knees not splayed (%.2f m apart, feet %.2f m)" % [knees, feet])
	_soles_ok(soles, "crouched")
	var walk := _run(PlayerController.CROUCH_SPEED, 3.0)
	_soles_ok(walk, "crouch walking")
	check(standing - figure.poser.at(PoseRig.HIPS).y > 0.2, "still low walking crouched")
	figure.crouch_target = 0.0
	_soles_ok(_run(0.0, 1.0), "standing up")
	assert_near(figure.poser.at(PoseRig.HIPS).y, standing, 0.01, "stood up again")
	return true


## Furthest each ankle reaches ahead of the hips over `seconds` of walking, metres.
func _reach(seconds: float) -> Vector2:
	# An array: a lambda captures a Vector2 by value.
	var far := [-INF, -INF]
	_run(1.4, seconds, func() -> void:
		var hips := figure.poser.at(PoseRig.HIPS).z
		far[0] = maxf(float(far[0]), hips - figure.poser.at(PoseRig.FOOT[0]).z)
		far[1] = maxf(float(far[1]), hips - figure.poser.at(PoseRig.FOOT[1]).z))
	return Vector2(float(far[0]), float(far[1]))


func test_a_limp_makes_the_stride_uneven() -> bool:
	if not figure.is_ready():
		return false
	_run(1.4, 1.0)
	var sound := _reach(3.0)
	figure.injury = 1.0
	_run(1.4, 1.0)
	var hurt := _reach(3.0)
	var even := absf(sound.x - sound.y) / maxf(sound.x, sound.y)
	var uneven := (hurt.x - hurt.y) / maxf(hurt.x, hurt.y)
	print("    stride reach left/right: sound %.3f / %.3f m, limping %.3f / %.3f m" % [sound.x, sound.y, hurt.x, hurt.y])
	check(even < 0.12, "a sound walk is even (%.0f %%)" % (even * 100.0))
	check(uneven > 0.2, "the hurt right leg steps forwards less (%.0f %% shorter)" % (uneven * 100.0))
	_soles_ok(_run(1.4, 2.0), "limping")
	figure.injury = 0.6
	_run(0.0, 2.0)
	var stoop := figure.poser.at(PoseRig.HEAD).z - figure.poser.at(PoseRig.HIPS).z
	figure.injury = 0.0
	_run(0.0, 2.0)
	var upright := figure.poser.at(PoseRig.HEAD).z - figure.poser.at(PoseRig.HIPS).z
	check(upright - stoop > 0.02, "a hurt person stands stooped (%.3f m)" % (upright - stoop))
	return true


func test_turning_on_the_spot_leads_with_the_chest() -> bool:
	if not figure.is_ready():
		return false
	figure.idle_variants_enabled = false
	_run(0.0, 1.0)
	# A quick quarter turn standing (as a lock-on turns the player): the legs trail, then catch up.
	var lag := 0.0
	for i in 8:
		figure.rotation.y += PI / 16.0
		figure.advance(DT, 0.0, true)
		lag = maxf(lag, absf(figure.turn_lag))
	var soles := _run(0.0, 1.0)
	print("    quarter turn standing: legs trail by up to %.2f rad, then %.3f" % [lag, figure.turn_lag])
	check(lag > 0.4, "the legs trail the turn (%.2f rad)" % lag)
	assert_near(figure.turn_lag, 0.0, 0.01, "and catch up in a second")
	check(soles.x > -SOLE_TOLERANCE, "no sole sinks while shuffling round (%.4f)" % soles.x)
	return true


func test_the_player_strafes_facing_a_target() -> bool:
	var ground := PlayerTestGround.new()
	root.add_child(ground)
	var rig := ground.rig
	var body := rig.body
	check(await rig.load_figure() == "", "figure loads")
	rig.reads_devices = false
	rig.place(Vector3(0, 0.1, 18), 0.0)
	await wait_physics_frames(20)
	body.face_yaw = 0.0
	var start := body.global_position
	var top := 0.0
	for i in 120:
		body.input = PlayerInput.make(Vector2(1.0, 0.0), 0.0, false, true)
		await tree.physics_frame
		top = maxf(top, body.speed)
	var moved := body.global_position - start
	print("    strafing right 2 s facing north: %.2f m east, yaw %.3f, top %.2f m/s, travel %.2f rad, hips share %.2f" % [moved.x, body.yaw, top, body.figure.travel_angle, body.figure.strafe])
	check(moved.x > 2.5, "moves right (%.2f m)" % moved.x)
	assert_near(body.yaw, 0.0, 0.02, "keeps facing the target")
	check(top <= PlayerController.STRAFE_SPEED + 0.05, "no faster than a jog (%.2f m/s)" % top)
	assert_near(body.figure.travel_angle, -PI / 2.0, 0.1, "the figure knows it steps right")
	check(body.figure.strafe > 0.9, "and strafes")
	for i in 90:
		body.input = PlayerInput.make(Vector2(0.0, -1.0), 0.0)
		await tree.physics_frame
	check(body.figure.backwards, "backing off walks backwards")
	assert_near(body.yaw, 0.0, 0.02, "still facing the target")
	body.face_yaw = NAN
	for i in 60:
		body.input = PlayerInput.make(Vector2(1.0, 0.0), 0.0)
		await tree.physics_frame
	check(absf(body.yaw + PI / 2.0) < 0.1, "free again, the player turns to the way of travel (%.2f)" % body.yaw)
	check(not body.figure.backwards, "and walks forwards")
	# Crouched: slow, no running.
	body.input = PlayerInput.new()
	await wait_physics_frames(20)
	var crouched_top := 0.0
	for i in 90:
		var inp := PlayerInput.make(Vector2(0.0, 1.0), 0.0, false, true)
		inp.crouch = true
		body.input = inp
		await tree.physics_frame
		crouched_top = maxf(crouched_top, body.speed)
	check(crouched_top <= PlayerController.CROUCH_SPEED + 0.05, "crouched, no running (%.2f m/s)" % crouched_top)
	check(body.figure.crouch > 0.9, "and the figure crouches (%.2f)" % body.figure.crouch)
	return true


## A street person's walk in each gait style: different arms, posture and cadence for the same speed,
## on the person's own clips and on the motion-capture gaits the game plays (G-1370).
func test_gait_styles_change_a_street_walk() -> bool:
	var id := "it-professional-m"
	for motion: bool in [false, true]:
		var pool := PeoplePool.new()
		pool.motion_gaits = motion
		root.add_child(pool)
		check(await pool.prepare(PackedStringArray([id])) == "", "loads")
		# Which gaits the view has must not depend on what an earlier test left in the cache.
		await pool.gaits_ready(PackedStringArray([id]))
		var v := pool.make_view(id)
		root.add_child(v)
		assert_eq(v.gaits != null, motion and LocomotionClips.from_moves(), "the gaits asked for")
		_check_gait_styles(v, "motion capture" if motion else "own clips")
		v.queue_free()
		pool.queue_free()
	return true


func _check_gait_styles(v: PersonView, what: String) -> void:
	var measured: Dictionary = {}
	for style: StringName in [GaitStyle.RELAXED, GaitStyle.ELDERLY, GaitStyle.HURRIED]:
		v.gait_style = style
		v.play(&"idle")
		v.advance(DT, 5.0)
		v.play(&"walk", 1.2)
		var swing := 0.0
		var head := 0.0
		for i in 120:
			v.advance(DT, 5.0)
			var p := v.poser
			swing = maxf(swing, absf(p.at(PoseRig.HAND[0]).z - p.at(PoseRig.HIPS).z))
			head += (p.at(PoseRig.HEAD).z - p.at(PoseRig.HIPS).z) / 120.0
		measured[style] = {"rate": v.player.speed_scale, "swing": swing, "head": head}
	print("    gait styles at 1.2 m/s, %s: %s" % [what, measured])
	var relaxed: Dictionary = measured[GaitStyle.RELAXED]
	var old: Dictionary = measured[GaitStyle.ELDERLY]
	var hurried: Dictionary = measured[GaitStyle.HURRIED]
	check(float(old["rate"]) > float(relaxed["rate"]) * 1.15, "%s: the elderly take quicker short steps (%.2f vs %.2f)" % [what, old["rate"], relaxed["rate"]])
	check(float(old["head"]) < float(relaxed["head"]) - 0.03, "%s: and stoop (head %.3f vs %.3f m ahead of the hips)" % [what, -float(old["head"]), -float(relaxed["head"])])
	check(float(hurried["swing"]) > float(relaxed["swing"]) + 0.02, "%s: hurried people swing their arms more (%.2f vs %.2f m)" % [what, hurried["swing"], relaxed["swing"]])
	check(float(old["swing"]) < float(relaxed["swing"]), "%s: the elderly less (%.2f)" % [what, old["swing"]])
