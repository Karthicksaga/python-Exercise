class_name GaitSwing
extends RefCounted
## Natural arms and torso on top of the walk and run clips (decision G-263). The CC0 walk holds
## its arms nearly still and the jog runs upright; people swing each arm with the opposite leg,
## turn the shoulders against the hips, nod a little at each footfall, lean into a run and run
## with bent elbows.
##
## The swing is read from the legs themselves (the thighs' angle in the hips' frame), so it is in
## step with whatever the clip, its playback rate or a blend of two clips does, with no phase to
## keep. It only reads and writes local bone rotations (no skeleton-wide pose update) and uses
## value types only: no allocation per frame, cheap enough for every walker on a phone.

## Upper-arm swing per radian of leg split (half the angle between the thighs), walk and run.
const ARM_GAIN_WALK := 0.65
const ARM_GAIN_RUN := 0.0
## Shoulders turned against the hips per radian of leg split.
const TORSO_GAIN_WALK := 0.3
const TORSO_GAIN_RUN := 0.0
## Elbows: bent this much at rest in the stride, radians, plus more as the arm swings forward.
const ELBOW_WALK := 0.3
const ELBOW_WALK_FORWARD := 0.2
const ELBOW_RUN := 1.5
## Over the motion-capture gaits (G-1372): no least bend walking (the clips bend their own elbows),
## and a smaller one running than the CC0 clips' (86 degrees put the sprint's wrists 14 degrees
## further forwards; the recorded sprint alone averages 67).
const ELBOW_RUN_OVER_CLIP := 1.26
## Forward lean of the spine, radians.
const LEAN_WALK := 0.03
const LEAN_RUN := 0.12
## Head nod at a footfall, radians.
const NOD_WALK := 0.045
const NOD_RUN := 0.06
## Leg split at a full walking stride, radians (normalises the nod).
const FULL_SPLIT := 0.38


## Applies the swing to `r` after the clip: `walk` and `run` are the weights of the two gaits
## (0..1 each; idle is neither). Returns the leg split it used (radians, + left leg forwards).
## `leaning`: the weight of the run's lean, when not all of `run` (the player's sprint clip leans into
## the stride by itself, G-632). `bank`: cornering roll into turns (radians, clamped to +-0.14).
static func apply(r: PoseRig, walk: float, run: float, leaning: float = -1.0, bank: float = 0.0) -> float:
	return _apply(r, walk, run, leaning, bank, 1.0, 1.0, 1.0, 0.0, 0.0, 1.0, 0.0)


## Over gait clips that swing the arms, turn the shoulders, nod and lean by themselves (the
## motion-capture gaits, G-1370): only the cornering bank and the walk's small lean are laid on, so
## nothing is swung twice. The clips bend their own elbows: walking no least bend is laid on, running
## `ELBOW_RUN_OVER_CLIP` (G-1372). Returns the leg split as `apply`.
static func apply_over_clip(r: PoseRig, walk: float, run: float, bank: float = 0.0) -> float:
	return _apply(r, walk, run, 0.0, bank, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, ELBOW_RUN_OVER_CLIP)


## Both thighs' swing about straight down scaled by `k` (above 1: a longer stride, G-1370): a gait
## played faster than its own speed covers the extra ground with longer steps first, as people do,
## instead of a scurrying cadence. Local rotations only, like the swing.
static func lengthen_stride(r: PoseRig, k: float) -> void:
	if absf(k - 1.0) < 0.001:
		return
	var sk := r.skeleton
	var idx := r.index
	var inv_hips := sk.get_bone_pose_rotation(idx[PoseRig.HIPS]).inverse()
	var f_h := inv_hips * r.axis(Vector3.FORWARD)
	var u_h := inv_hips * r.axis(Vector3.UP)
	var lat_h := inv_hips * r.axis(Vector3.RIGHT)
	for side in 2:
		var q := sk.get_bone_pose_rotation(idx[PoseRig.UPLEG[side]])
		var d := q * Vector3.UP
		var a := atan2(d.dot(f_h), -d.dot(u_h))
		# A positive turn about the body's right axis swings a hanging limb forwards (as `_apply`).
		sk.set_bone_pose_rotation(idx[PoseRig.UPLEG[side]], Quaternion(lat_h, -a * (1.0 - k)) * q)


## As `apply_styled` over gait clips that swing by themselves (G-1370): the style's stride, stoop
## lean, stiffer elbows (the style's own bend only, G-1372) and the limp, but no second arm swing,
## shoulder turn or nod. The style's arm swing scales the clip's own (G-1910), fore and aft only, so
## the arms stay at the sides.
static func apply_styled_over_clip(r: PoseRig, walk: float, run: float, style: GaitStyle.Profile, limp: float = 0.0, bank: float = 0.0) -> float:
	return _apply(r, walk, run, 0.0, bank, 0.0, 0.0, 0.0, style.elbow + 0.2 * limp, style.lean + 0.05 * limp, style.stride, limp, 0.0, ELBOW_RUN_OVER_CLIP, style.arm_gain * (1.0 - 0.45 * limp))


## As `apply`, in a gait personality (`GaitStyle`, G-962) and with a limp (`limp` 0..1, the right
## leg hurt, G-963): the arms, shoulders, nod, elbows and lean scaled by the style; the thighs'
## swing scaled by its stride share (the caller plays the clip that much faster, so the feet keep
## up); a limp shortens the hurt leg's step forwards and drops the trunk over it while it bears the
## weight, and stiffens the arms.
static func apply_styled(r: PoseRig, walk: float, run: float, style: GaitStyle.Profile, limp: float = 0.0, leaning: float = -1.0, bank: float = 0.0) -> float:
	return _apply(r, walk, run, leaning, bank, style.arm_gain * (1.0 - 0.45 * limp), style.torso_gain, style.nod_gain, style.elbow + 0.2 * limp, style.lean + 0.05 * limp, style.stride, limp)


## The upper back rounded forwards by `amount` radians and the head `head_down` down, the neck
## taking back most of the stoop (an old or hurt person, G-962): local rotations only, like the
## swing, cheap enough for every walker (`BodyPosture.stoop` does the same through the poser).
static func stoop(r: PoseRig, amount: float, head_down: float) -> void:
	if absf(amount) < 0.001 and absf(head_down) < 0.001:
		return
	var sk := r.skeleton
	var idx := r.index
	var lat := r.axis(Vector3.RIGHT)
	var g := sk.get_bone_pose_rotation(idx[PoseRig.HIPS]) * sk.get_bone_pose_rotation(idx[PoseRig.SPINE])
	# A negative turn about the body's right axis tips the top forwards.
	var q1 := Quaternion(g.inverse() * lat, -amount * 0.45) * sk.get_bone_pose_rotation(idx[PoseRig.SPINE1])
	sk.set_bone_pose_rotation(idx[PoseRig.SPINE1], q1)
	g = g * q1
	var q2 := Quaternion(g.inverse() * lat, -amount * 0.55) * sk.get_bone_pose_rotation(idx[PoseRig.SPINE2])
	sk.set_bone_pose_rotation(idx[PoseRig.SPINE2], q2)
	g = g * q2
	var qn := Quaternion(g.inverse() * lat, amount * 0.7 - head_down * 0.5) * sk.get_bone_pose_rotation(idx[PoseRig.NECK])
	sk.set_bone_pose_rotation(idx[PoseRig.NECK], qn)
	g = g * qn
	sk.set_bone_pose_rotation(idx[PoseRig.HEAD], Quaternion(g.inverse() * lat, -head_down * 0.5) * sk.get_bone_pose_rotation(idx[PoseRig.HEAD]))


## `elbow_k`: share of the CC0 clips' least walking elbow bend laid on (0 over clips that bend their
## own); `run_elbow`: the least running bend, radians; `clip_arm`: the clip's own fore-and-aft arm
## swing times this (1: as recorded).
static func _apply(r: PoseRig, walk: float, run: float, leaning: float, bank: float, arm_k: float, torso_k: float, nod_k: float, elbow_add: float, lean_add: float, stride: float, limp: float, elbow_k: float = 1.0, run_elbow: float = ELBOW_RUN, clip_arm: float = 1.0) -> float:
	var w := walk + run
	if w < 0.01:
		return 0.0
	var sk := r.skeleton
	var idx := r.index
	var up := r.axis(Vector3.UP)
	var fwd := r.axis(Vector3.FORWARD)
	var lat := r.axis(Vector3.RIGHT)
	var q_hips := sk.get_bone_pose_rotation(idx[PoseRig.HIPS])
	# The split: each thigh's angle forwards of straight down, in the hips' frame.
	var inv_hips := q_hips.inverse()
	var f_h := inv_hips * fwd
	var u_h := inv_hips * up
	var dl := sk.get_bone_pose_rotation(idx[PoseRig.UPLEG[0]]) * Vector3.UP
	var dr := sk.get_bone_pose_rotation(idx[PoseRig.UPLEG[1]]) * Vector3.UP
	var a_l := atan2(dl.dot(f_h), -dl.dot(u_h))
	var a_r := atan2(dr.dot(f_h), -dr.dot(u_h))
	var lurch := 0.0
	if absf(stride - 1.0) > 0.001 or limp > 0.001:
		# A shorter (or longer) stride: each thigh's swing about straight down scaled (a positive
		# turn about the body's right axis swings a hanging limb forwards). The hurt right leg
		# steps forwards less.
		var lat_h := inv_hips * lat
		var walk_share := walk / w
		var s_l := lerpf(1.0, stride, walk_share)
		var s_r := s_l * ((1.0 - 0.35 * limp) if a_r > 0.0 else 1.0)
		sk.set_bone_pose_rotation(idx[PoseRig.UPLEG[0]], Quaternion(lat_h, -a_l * (1.0 - s_l)) * sk.get_bone_pose_rotation(idx[PoseRig.UPLEG[0]]))
		sk.set_bone_pose_rotation(idx[PoseRig.UPLEG[1]], Quaternion(lat_h, -a_r * (1.0 - s_r)) * sk.get_bone_pose_rotation(idx[PoseRig.UPLEG[1]]))
		a_l *= s_l
		a_r *= s_r
		# The hurt leg bears the weight while it is behind: the trunk drops over it.
		lurch = limp * clampf(-a_r / 0.3, 0.0, 1.0) * w
	var split := (a_l - a_r) * 0.5
	var share_run := run / w
	var bank_rad := clampf(bank, -0.14, 0.14) * w
	# Lean into the stride (low in the spine), shoulders turned against the hips.
	var lean := (LEAN_WALK * walk + LEAN_RUN * (run if leaning < 0.0 else leaning)) + lean_add * w
	var q_spine := sk.get_bone_pose_rotation(idx[PoseRig.SPINE])
	q_spine = Quaternion(inv_hips * lat, -lean) * q_spine
	if absf(bank_rad) > 0.001:
		q_spine = Quaternion(f_h, bank_rad * 0.65) * q_spine
	if lurch > 0.001:
		# The top of the trunk over the hurt right leg (a positive turn about forwards tips the top
		# to the right), as people lean over a painful hip to unload it.
		q_spine = Quaternion(f_h, 0.12 * lurch) * q_spine
	sk.set_bone_pose_rotation(idx[PoseRig.SPINE], q_spine)
	var g_spine := q_hips * q_spine
	var g_spine1 := g_spine * sk.get_bone_pose_rotation(idx[PoseRig.SPINE1])
	var twist := split * lerpf(TORSO_GAIN_WALK, TORSO_GAIN_RUN, share_run) * w * torso_k
	var q_spine2 := Quaternion(g_spine1.inverse() * up, twist) * sk.get_bone_pose_rotation(idx[PoseRig.SPINE2])
	if absf(bank_rad) > 0.001:
		q_spine2 = Quaternion(g_spine1.inverse() * fwd, bank_rad * 0.45) * q_spine2
	sk.set_bone_pose_rotation(idx[PoseRig.SPINE2], q_spine2)
	var g_spine2 := g_spine1 * q_spine2
	# Head: steady gaze (undo the twist, bank and most of the lean), a small nod at each footfall.
	var q_neck := Quaternion(g_spine2.inverse() * up, -twist * 0.85) * sk.get_bone_pose_rotation(idx[PoseRig.NECK])
	q_neck = Quaternion(g_spine2.inverse() * lat, lean * 0.6) * q_neck
	if absf(bank_rad) > 0.001:
		q_neck = Quaternion(g_spine2.inverse() * fwd, -bank_rad * 0.6) * q_neck
	sk.set_bone_pose_rotation(idx[PoseRig.NECK], q_neck)
	var g_neck := g_spine2 * q_neck
	var beat := clampf(split * split / (FULL_SPLIT * FULL_SPLIT), 0.0, 1.0)
	var nod := lerpf(NOD_WALK, NOD_RUN, share_run) * beat * w * nod_k
	sk.set_bone_pose_rotation(idx[PoseRig.HEAD], Quaternion(g_neck.inverse() * lat, -nod) * sk.get_bone_pose_rotation(idx[PoseRig.HEAD]))
	# Arms: each with the opposite leg, in the chest's own fore-and-aft plane (the chest leans and
	# turns); elbows bend more forwards and much more in a run.
	var chest := g_spine2 * r.chest_rest_inv
	var chest_lat := chest * lat
	var gain := lerpf(ARM_GAIN_WALK, ARM_GAIN_RUN, share_run) * w * arm_k
	for side in 2:
		var side_sign := 1.0 if side == 1 else -1.0
		var swing := split * gain * side_sign
		var q_sh := sk.get_bone_pose_rotation(idx[PoseRig.SHOULDER[side]])
		var g_sh := g_spine2 * q_sh
		var q_arm := sk.get_bone_pose_rotation(idx[PoseRig.ARM[side]])
		if absf(clip_arm - 1.0) > 0.001:
			# The upper arm's angle forwards of hanging, in the chest's own frame.
			var d := g_sh * q_arm * Vector3.UP
			swing += atan2(d.dot(chest * fwd), -d.dot(chest * up)) * (clip_arm - 1.0) * w
		q_arm = Quaternion(g_sh.inverse() * chest_lat, swing) * q_arm
		sk.set_bone_pose_rotation(idx[PoseRig.ARM[side]], q_arm)
		var g_arm := g_sh * q_arm
		var q_fore := sk.get_bone_pose_rotation(idx[PoseRig.FOREARM[side]])
		var bent := (g_arm * Vector3.UP).angle_to(g_arm * q_fore * Vector3.UP)
		var forward_share := clampf(swing / 0.35, 0.0, 1.0)
		var want := lerpf((ELBOW_WALK + ELBOW_WALK_FORWARD * forward_share) * elbow_k, run_elbow, share_run) + elbow_add * (1.0 - share_run)
		var add := maxf(0.0, want - bent) * w
		if add > 0.001:
			sk.set_bone_pose_rotation(idx[PoseRig.FOREARM[side]], Quaternion(g_arm.inverse() * chest_lat, add) * q_fore)
	return split
