extends TestCase
## The player's model with the retargeted clips, measured on the real mesh (§7 lessons): soles on
## the ground through idle, walk, run and every blend between them; wrists that bend no more than
## the clips' own; upper arms brought in towards the body but clear of the hips.

## Soles may be this far off the ground at any step (acceptance: 1 cm), metres.
const SOLE_TOLERANCE := 0.01
## Standing, the hands hang almost in line with the forearms: at most this bent, degrees (the
## Three.js bug bent every wrist about 70° in). Walking and running, the clips' own wrists flex
## more (33° and 40°); the player's may bend at most WRIST_OVER_CLIP more than the clip's.
const WRIST_IDLE_MAX := 15.0
const WRIST_OVER_CLIP := 3.0
## Joint directions match the clip rig's at every sampled frame, degrees.
const DIRECTION_TOLERANCE := 2.0

var figure: HumanFigure


func before_each() -> void:
	figure = HumanFigure.new()
	root.add_child(figure)
	var error := await figure.load_model(PeopleManifest.DEFAULT_PLAYER, PlayerController.HEIGHT)
	check(error == "", "player model loads: %s" % error)


## Steps the figure at `speed` for `seconds` of game time; returns min/max sole height, max wrist
## bend and min/max upper-arm angle over the steps.
func _run(speed: float, seconds: float) -> Dictionary:
	var low := INF
	var high := -INF
	var wrist := 0.0
	var arm_low := INF
	var arm_high := -INF
	var steps := roundi(seconds * 60.0)
	for i in steps:
		figure.advance(1.0 / 60.0, speed, true)
		var h := figure.feet_height()
		low = minf(low, h)
		high = maxf(high, h)
		var p := figure.poses()
		for side: String in ["Left", "Right"]:
			wrist = maxf(wrist, figure.wrist_bend(side, p))
			var a := figure.arm_out(side, p)
			arm_low = minf(arm_low, a)
			arm_high = maxf(arm_high, a)
	return {"low": low, "high": high, "wrist": wrist, "arm_low": arm_low, "arm_high": arm_high}


func _report(what: String, r: Dictionary) -> void:
	print("    %s: soles %.4f..%.4f m, wrist <= %.1f°, upper arms %.1f..%.1f° out" % [what, r["low"], r["high"], r["wrist"], r["arm_low"], r["arm_high"]])


func test_soles_stay_on_the_ground_in_every_gait() -> bool:
	if not figure.is_ready():
		return false
	for case: Array in [["idle", 0.0], ["walk", 1.6], ["slow walk", 0.8], ["run", 6.2], ["jog", 3.6]]:
		var r := _run(float(case[1]), 2.5)
		_report(str(case[0]), r)
		assert_true(float(r["low"]) > -SOLE_TOLERANCE, "%s: sole sank %.4f m" % [case[0], r["low"]])
		assert_true(float(r["high"]) < SOLE_TOLERANCE, "%s: soles lifted %.4f m" % [case[0], r["high"]])
	return true


func test_soles_stay_on_the_ground_through_blends() -> bool:
	if not figure.is_ready():
		return false
	# Every change of gait, sampled through its 0.22 s blend (and a little after).
	var worst := 0.0
	for speed: float in [0.0, 1.6, 6.2, 1.6, 0.0, 6.2, 0.0, 2.4, 4.0, 2.4]:
		var r := _run(speed, 0.4)
		worst = maxf(worst, maxf(-float(r["low"]), float(r["high"])))
		assert_true(float(r["low"]) > -SOLE_TOLERANCE and float(r["high"]) < SOLE_TOLERANCE, "blend into %.1f m/s: soles %.4f..%.4f m" % [speed, r["low"], r["high"]])
	print("    blends: soles within %.4f m" % worst)
	return true


func test_wrists_and_arms_are_natural() -> bool:
	if not figure.is_ready():
		return false
	for case: Array in [["idle", 0.0], ["walk", 1.6], ["run", 6.2]]:
		var r := _run(float(case[1]), 2.5)
		_report(str(case[0]), r)
		if case[0] == "idle":
			assert_true(float(r["wrist"]) < WRIST_IDLE_MAX, "idle: a wrist bends %.1f°" % r["wrist"])
		# Upper arms settled in, but the hands clear the hips.
		assert_true(float(r["arm_low"]) >= HumanFigure.ARM_MIN_OUT - 0.5, "%s: an upper arm %.1f° out, into the body" % [case[0], r["arm_low"]])
	return true


## Unarmed, the hands hang and swing at the sides (owner, 8 Dec 2026: "the hands/arms are held out
## in front"; G-1372): how far each wrist is ahead of the hips (metres, the model's own forward),
## its mean over the steps and its farthest. The recorded gaits held them 15-18 cm ahead standing,
## 14 cm on average walking (35 cm at the swing's front) and 31 cm sprinting before the fix. A stroll
## swings the hands 0.3-0.5 m fore and aft (`test_poses`), the front one up to about 0.3 m ahead.
## The run is measured from the shoulders instead: a sprinter leans 20-26 degrees (`test_poses`), which
## alone carries the shoulders about 0.2 m ahead of the hips; the arms pump no further forward of the
## shoulders than the CC0 sprint's did (mean 0.09 m, farthest 0.36 m) plus about 10 %.
const WRIST_AHEAD := {
	"idle": Vector2(0.10, 0.12), "walk": Vector2(0.10, 0.30), "jog": Vector2(0.18, 0.42),
	"run": Vector2(0.10, 0.40), "stopped": Vector2(0.10, 0.12),
}
const FROM_SHOULDERS: Array[String] = ["run"]


## Steps at `speed` for `seconds`; returns per side ("Left"/"Right") Vector2(mean, max) of the wrist
## ahead of the hips (or of the shoulders' midpoint) over the steps.
func _wrists_ahead(speed: float, seconds: float, from_shoulders: bool = false) -> Dictionary:
	var rig := figure.rig
	var hips := rig.find("Hips")
	var p0 := figure.poses()
	var fwd := signf(p0[rig.find("LeftToeBase")].origin.z - p0[rig.find("LeftFoot")].origin.z)
	var sums := {"Left": 0.0, "Right": 0.0}
	var tops := {"Left": -INF, "Right": -INF}
	var steps := roundi(seconds * 60.0)
	for i in steps:
		figure.advance(1.0 / 60.0, speed, true)
		var p := figure.poses()
		var from := p[hips].origin.z
		if from_shoulders:
			from = (p[rig.find("LeftArm")].origin.z + p[rig.find("RightArm")].origin.z) * 0.5
		for side: String in ["Left", "Right"]:
			var ahead := (p[rig.find(side + "Hand")].origin.z - from) * fwd
			sums[side] = float(sums[side]) + ahead
			tops[side] = maxf(float(tops[side]), ahead)
	return {"Left": Vector2(float(sums["Left"]) / steps, float(tops["Left"])), "Right": Vector2(float(sums["Right"]) / steps, float(tops["Right"]))}


func test_unarmed_hands_hang_at_the_sides() -> bool:
	if not figure.is_ready():
		return false
	for case: Array in [["idle", 0.0], ["walk", PlayerController.WALK_SPEED], ["jog", 3.0], ["run", PlayerController.RUN_SPEED], ["stopped", 0.0]]:
		var n := str(case[0])
		_run(float(case[1]), 1.5)
		var shoulders := FROM_SHOULDERS.has(n)
		var r := _wrists_ahead(float(case[1]), 2.0, shoulders)
		var limit: Vector2 = WRIST_AHEAD[n]
		var of := "the shoulders" if shoulders else "the hips"
		print("    %s: wrists ahead of %s, left mean %.2f max %.2f m, right mean %.2f max %.2f m" % [n, of, r["Left"].x, r["Left"].y, r["Right"].x, r["Right"].y])
		for side: String in ["Left", "Right"]:
			var v: Vector2 = r[side]
			assert_true(v.x <= limit.x, "%s: the %s wrist is %.2f m ahead of %s on average (at most %.2f)" % [n, side.to_lower(), v.x, of, limit.x])
			assert_true(v.y <= limit.y, "%s: the %s wrist reaches %.2f m ahead of %s (at most %.2f)" % [n, side.to_lower(), v.y, of, limit.y])
	return true


func test_wrists_bend_like_the_clips() -> bool:
	if not figure.is_ready():
		return false
	# The source clips' own wrist bends (the clip rig of locomotion.glb): the retargeted hands bend about as much.
	var source := LocomotionClips.source()
	# The recordings this person plays (the men's own walk; flat out at 6.2 m/s the sprint's).
	var clips := LocomotionClips.gaits(LocomotionClips.walk_of_model(PeopleManifest.DEFAULT_PLAYER))
	var arm := {}
	for side: String in ["Left", "Right"]:
		arm[side] = [source.find(side + "ForeArm"), source.find(side + "Hand"), source.find(side + "HandMiddle1")]
	for n: String in ["idle", "walk", "run"]:
		var clip := clips[n]
		var source_max := 0.0
		for c: Animation in ([clip, clips["sprint"]] if n == "run" else [clip]):
			for k in 30:
				var p := Retarget.sample_source(source, c, c.length * k / 30.0)
				for side: String in ["Left", "Right"]:
					var b: Array = arm[side]
					var fore := p[int(b[1])].origin - p[int(b[0])].origin
					var hand := p[int(b[2])].origin - p[int(b[1])].origin
					source_max = maxf(source_max, rad_to_deg(fore.angle_to(hand)))
		var r := _run({"idle": 0.0, "walk": 1.6, "run": 6.2}[n] as float, clip.length * 2.0 + 0.3)
		print("    %s: clip wrists <= %.1f°, player's <= %.1f°" % [n, source_max, r["wrist"]])
		assert_true(float(r["wrist"]) < source_max + WRIST_OVER_CLIP, "%s: wrists bend %.1f°, the clip only %.1f°" % [n, r["wrist"], source_max])
	return true


func test_hands_and_fingers_point_as_in_the_clips() -> bool:
	if not figure.is_ready():
		return false
	# Pose the player's rig from the baked clips and the clip rig from the source clips at the
	# same moments: arms, hands (along the fingers and across the knuckles) and finger joints
	# point the same way. This is what keeps A-pose wrists from bending in (§7).
	var source := LocomotionClips.source()
	# Without the room made for this body's hips (`ArmRoom` turns the whole arm out, on purpose).
	ArmRoom.off = true
	var plain := HumanFigure.new()
	root.add_child(plain)
	var error := await plain.load_model(PeopleManifest.DEFAULT_PLAYER, PlayerController.HEIGHT)
	ArmRoom.off = false
	assert_eq(error, "", "the plain figure loads")
	var recorded := LocomotionClips.gaits(LocomotionClips.walk_of_model(PeopleManifest.DEFAULT_PLAYER))
	var rig := plain.rig
	var pairs: Array[PackedStringArray] = []
	for side: String in ["Left", "Right"]:
		pairs.append(PackedStringArray([side + "Arm", side + "ForeArm"]))
		pairs.append(PackedStringArray([side + "ForeArm", side + "Hand"]))
		pairs.append(PackedStringArray([side + "Hand", side + "HandMiddle1"]))
		pairs.append(PackedStringArray([side + "HandIndex1", side + "HandPinky1"]))
		pairs.append(PackedStringArray([side + "HandMiddle1", side + "HandMiddle2"]))
		pairs.append(PackedStringArray([side + "HandIndex1", side + "HandIndex2"]))
		pairs.append(PackedStringArray([side + "UpLeg", side + "Leg"]))
		pairs.append(PackedStringArray([side + "Leg", side + "Foot"]))
	var worst := 0.0
	for n: String in ["idle", "walk", "run"]:
		var clip: Animation = recorded[n]
		var baked: Animation = plain.baked.clips[n]
		for k in 12:
			var t := clip.length * k / 12.0
			var src := Retarget.sample_source(source, clip, t)
			var mine := _pose_baked(rig, baked, t)
			for pair in pairs:
				var a := (mine[rig.find(pair[1])].origin - mine[rig.find(pair[0])].origin).normalized()
				var b := (src[source.find(pair[1])].origin - src[source.find(pair[0])].origin).normalized()
				if pair[0].ends_with("Index1"):
					# Across the knuckles: the rigs' knuckle lines slant differently against the
					# middle finger, so compare the part square to it (the palm's facing).
					var hand := pair[0].trim_suffix("Index1")
					var along_a := (mine[rig.find(hand + "Middle1")].origin - mine[rig.find(hand)].origin).normalized()
					var along_b := (src[source.find(hand + "Middle1")].origin - src[source.find(hand)].origin).normalized()
					a = (a - along_a * a.dot(along_a)).normalized()
					b = (b - along_b * b.dot(along_b)).normalized()
				var angle := rad_to_deg(a.angle_to(b))
				worst = maxf(worst, angle)
				if angle > DIRECTION_TOLERANCE:
					check(false, "%s at %.2f s: %s to %s off by %.1f°" % [n, t, pair[0], pair[1], angle])
	print("    joint directions within %.2f° of the clips" % worst)
	return true


## The rig's model-space pose at `time` of a baked clip (rotation and hip position tracks).
func _pose_baked(rig: RigData, clip: Animation, time: float) -> Array[Transform3D]:
	var locals: Array[Quaternion] = []
	for t in rig.rest_local:
		locals.append(t.basis.get_rotation_quaternion())
	var positions := {}
	for tr in clip.get_track_count():
		var bone := rig.find(BoneNames.plain(clip.track_get_path(tr).get_concatenated_subnames()))
		if bone < 0:
			continue
		if clip.track_get_type(tr) == Animation.TYPE_ROTATION_3D:
			locals[bone] = clip.rotation_track_interpolate(tr, time)
		elif clip.track_get_type(tr) == Animation.TYPE_POSITION_3D:
			positions[bone] = clip.position_track_interpolate(tr, time)
	return rig.pose_model(locals, positions)


## The head bone's facing about the vertical in the figure's frame (radians, + to the left).
func _head_yaw() -> float:
	var sk := figure.skeleton
	var bone := -1
	for i in sk.get_bone_count():
		if sk.get_bone_name(i).ends_with("Head"):
			bone = i
			break
	if not check(bone >= 0, "the figure has a head bone"):
		return 0.0
	var head := (figure.global_transform.affine_inverse() * sk.global_transform * sk.get_bone_global_pose(bone)).basis
	return atan2(head.z.x, head.z.z)


## Reversing (owner, 28 Nov 2026): a seated driver looks back over the shoulder; the head turns
## well round towards the side asked, and back to ahead when the look ends.
func test_a_seated_driver_looks_back_over_the_shoulder() -> bool:
	var pose := SeatPose.driver(0.5, 0.05, Vector3(0.2, 0.25, -0.4), Vector3(0.12, -0.4, -0.5), 0.0)
	figure.set_seat(pose)
	for i in 3:
		figure.advance(1.0 / 60.0, 0.0, true)
	var ahead := _head_yaw()
	for side: float in [1.0, -1.0]:
		pose.set_look_back(1.0, side)
		for i in 3:
			figure.advance(1.0 / 60.0, 0.0, true)
		var turn := wrapf(_head_yaw() - ahead, -PI, PI)
		assert_true(absf(turn) > 1.2, "the head turns well round (%.2f rad)" % turn)
		assert_true(signf(turn) == side, "towards the side asked (%.2f, side %d)" % [turn, int(side)])
		pose.set_look_back(0.0, side)
		for i in 3:
			figure.advance(1.0 / 60.0, 0.0, true)
		assert_near(wrapf(_head_yaw() - ahead, -PI, PI), 0.0, 0.02, "and ahead again")
	return true

