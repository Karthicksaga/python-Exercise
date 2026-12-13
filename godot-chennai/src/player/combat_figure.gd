class_name CombatFigure
extends Node3D
## What a person who can fight, carry and hold a weapon has in common (decision G-430):
## `HumanFigure` (the player, fare passengers) and `PersonView` (walkers, crowds, gangsters) both
## extend it, so the combat code calls the same methods on everyone and `WeaponModels` takes
## either. The poses are procedural on the shared `PoseRig` (`StrikePose`, `CarryPose`), laid on
## after the clip and the walk's arm swing; the subclass calls `combat_after_clip(dt)` there.
##
## Nothing here costs anything while nobody fights: the pose objects are made on first use and
## `combat_after_clip` returns at once when nothing is going on.

## The blow reached its hit frame (fist fully out, bat across the front): apply the damage, the
## puff and the sound now. Emitted once per blow, on the step it is reached.
signal strike_hit(kind: StringName, side: int)

## The body for the procedural poses (null if the model lacks a core bone).
var poser: PoseRig = null
## The weapon held (set by `WeaponModels`): its id and the node in the hand.
var held_id: StringName = &""
var held_node: Node3D = null
var _strike: StrikePose = null
var _carry: CarryPose = null
## Hands holding on to points in the scene (G-1460: the carjacker's grip on the driver's wrist and
## upper arm while dragging him out): [left, right] palm targets in scene space (x NAN: that hand
## free) and how far the hands have gone to them, 0..1. `apply_grip()` poses it after the clip.
var grip_palms: PackedVector3Array = PackedVector3Array([Vector3(NAN, 0, 0), Vector3(NAN, 0, 0)])
var grip_weight: float = 0.0
## The hold and aim of the weapon in hand (G-1031), made on the first hold.
var _aim: AimPose = null
var _flinch_t: float = StrikePose.FLINCH_TIME
var _flinch_axis: Vector3 = Vector3.RIGHT
var _flinch_strength: float = 1.0
var _kick: KickPose = null
var _dodge_t: float = DODGE_TIME
var _dodge_side: float = 1.0
var _blocking: bool = false
## The blow under way is drawn by an action clip (G-628), not by `StrikePose`; its clock still
## runs there, so the damage lands on the rules' wind-up either way.
var _strike_by_clip: bool = false
var _hold_side := 1
var _hold_left := 0.0
var _kick_by_clip: bool = false
var _block_by_clip: bool = false
var _dodge_by_clip: bool = false
## Closing of the hand round a held weapon, radians per joint.
const GRIP := 0.9
## The combat file's punches (G-954) were recorded at a taller opponent's head: retargeted, the fist
## ends 0.3–0.4 m above a same-height opponent's chin and its hook wide of the body (measured on the
## street people). While one draws a blow its fist is held no higher than this above the shoulder
## joint and within `CLIP_FIST_HALF_WIDTH` of the chest's centre line, and closed (the clips' hands
## are open).
const CLIP_FIST_ABOVE_SHOULDER := 0.05
const CLIP_FIST_HALF_WIDTH := 0.3
## Seconds the hold lets go over once the blow is over, while the clip fades (no pop up).
const CLIP_FIST_RELEASE := 0.12
const DODGE_TIME := 0.38
## Second-order damped spring physics impulse for upper-body hit whip & rebound.
var _recoil_pos: Vector3 = Vector3.ZERO
var _recoil_vel: Vector3 = Vector3.ZERO
const RECOIL_STIFFNESS := 165.0
const RECOIL_DAMPING := 16.5


## Throw a blow: kind &"jab", &"cross", &"hook" or &"bat"; side 0 left hand, 1 right (the bat is
## swung from the right). Restarts a blow in progress. No-op without a body or for another kind.
## `windup` and `recover` (seconds, above zero) replace the standard 0.12 + 0.26 (punches) or
## 0.22 + 0.38 (bat), e.g. for an enemy's slower, telegraphed swing.
func play_strike(kind: StringName, side: int, windup: float = -1.0, recover: float = -1.0) -> void:
	if poser == null or not StrikePose.is_kind(kind):
		return
	if _kick != null:
		_kick.cancel()
	if _strike == null:
		_strike = StrikePose.new()
	_strike.start(kind, side, windup, recover)
	_strike_by_clip = _start_strike_clip(kind, side, _strike.windup, _strike.recover)


## Throw a front or low kick with `side`'s leg (0 left, 1 right).
func play_kick(kind: StringName, side: int, windup: float = 0.22, recover: float = 0.38) -> void:
	if poser == null or not KickPose.is_kind(kind):
		return
	if is_striking():
		cancel_strike()
	if _kick == null:
		_kick = KickPose.new()
	_kick.start(kind, side, windup, recover)
	_kick_by_clip = _start_kick_clip(kind, windup, recover)


## Begin a brief side slip (or back step when `back` is true). Positive leans right; negative leans left.
func play_dodge(side: float = 1.0, back: bool = false) -> void:
	_dodge_side = signf(side) if not is_zero_approx(side) else 1.0
	_dodge_t = 0.0
	_dodge_by_clip = _start_dodge_clip(_dodge_side, back)


## Hold a compact forearm guard while a fight's block is active.
func set_blocking(on: bool) -> void:
	if on == _blocking:
		return
	_blocking = on
	_block_by_clip = _set_block_clip(on)


## Flash an active parry/deflect animation while blocking an incoming strike.
func play_block_parry() -> void:
	_play_parry_clip()


func is_kicking() -> bool:
	return _kick != null and _kick.active


func is_striking() -> bool:
	return _strike != null and _strike.active


func cancel_strike() -> void:
	if _strike != null:
		_strike.cancel()
	if _strike_by_clip:
		if ActionClips.MIXAMO_STRIKES.has(_strike.kind):
			_hold_side = _strike.side
			_hold_left = CLIP_FIST_RELEASE
		_strike_by_clip = false
		_end_strike_clip()


## Drop a kick that has not finished (a feint, a dodge).
func cancel_kick() -> void:
	if _kick != null:
		_kick.cancel()
	if _kick_by_clip:
		_kick_by_clip = false
		_end_kick_clip()


## The blow being thrown: &"jab", &"cross", &"hook", &"bat", or &"".
func strike_kind() -> StringName:
	return _strike.kind if is_striking() else &""


## Seconds since the blow started (0 when none).
func strike_time() -> float:
	return _strike.t if is_striking() else 0.0


## Where the blow lands in the current pose, scene space: the fist, or the bat's blade.
func strike_point() -> Vector3:
	if _strike == null or poser == null:
		return global_position
	if _strike_by_clip:
		return to_global(_clip_fist(_strike.side))
	return to_global(_strike.point)


## Where the striking wrist was sent at the last posed step, scene space (tests, debugging).
func strike_wrist_target() -> Vector3:
	if _strike_by_clip and poser != null:
		return to_global(poser.at(PoseRig.HAND[_strike.side]))
	return to_global(_strike.wrist_target) if _strike != null else global_position


## Carry something in the hands (&"box", &"shoulder", &"bag", &"push") or put it down.
func carry(on: bool, kind: StringName = &"box") -> void:
	if poser == null:
		return
	if _carry == null:
		if not on:
			return
		_carry = CarryPose.new()
	if on and not CarryPose.is_kind(kind):
		return
	_carry.set_carry(on, kind, self)


## Where a gripping elbow bends towards, from the shoulder in the figure's frame: out to the arm's side,
## down, back (metres). 13 Dec 2026 (G-1982): was (0.7, 0.6, 0.2); at a car's door, out to the side put
## the carjacker's rear upper arm through the B-pillar and the closed rear door. Less out, more back
## from the door measured fewer frames through the bodywork over the 26 vehicles
## (tools/blender/pull_game_replay.py, then the theft matrix).
const GRIP_POLE := Vector3(0.3, 0.6, 0.5)


## Holds on (`grip_palms`, `grip_weight`) or lets go: call once per update after the clip and the
## carry pose. Each held palm moves from where the clip put it towards its target by the weight,
## the elbow out and down; a target out of reach leaves the arm stretched towards it.
func apply_grip() -> void:
	if poser == null or grip_weight <= 0.001:
		return
	var w := clampf(grip_weight, 0.0, 1.0)
	for side in 2:
		var p := grip_palms[side]
		if is_nan(p.x):
			continue
		var target := to_local(p)
		var now := poser.palm(side)
		var aim := now.lerp(target, w)
		var out := 1.0 if side == 1 else -1.0
		var shoulder := poser.at(PoseRig.ARM[side])
		var fingers := aim - shoulder
		if fingers.length() < 0.05:
			continue
		HandReach.place_palm(poser, side, aim, shoulder + Vector3(out * GRIP_POLE.x, -GRIP_POLE.y, GRIP_POLE.z), fingers.normalized())


## Lets go of whatever `apply_grip` held.
func release_grip() -> void:
	grip_weight = 0.0
	grip_palms[0] = Vector3(NAN, 0, 0)
	grip_palms[1] = Vector3(NAN, 0, 0)


## What is carried now (&"" when empty-handed or put down).
func carrying() -> StringName:
	return _carry.kind if _carry != null and _carry.on else &""


## Where `side`'s palm goes on the carried thing, scene space (tests, debugging).
func carry_anchor(side: int) -> Vector3:
	return to_global(_carry.anchors[side]) if _carry != null else global_position


## The carried box (null when none is drawn).
func carry_prop() -> Node3D:
	return _carry.prop if _carry != null else null


## Raise the gun in hand along `world_dir` (scene space) and keep it raised `seconds` more; called
## each step while aiming (G-1031). Without a gun in hand it only takes effect once one is held.
func aim_gun(world_dir: Vector3, seconds: float) -> void:
	if poser == null:
		return
	if _aim == null:
		_aim = AimPose.new()
	_aim.aim(world_dir, seconds)


## A shot from the gun in hand: the hands kick back and the muzzle climbs for a moment.
func gun_kick() -> void:
	if _aim != null:
		_aim.shot()
	_play_shot_clip()


## Fresh rounds into the gun in hand: the reload, drawn by a clip where the figure has one
## (G-1381), else the solved hold's hands (`AimPose.start_reload`, 13 Dec 2026: the rules have
## magazines now and `seconds` is the gun's reload time).
func play_reload(seconds: float = 1.2) -> void:
	if poser == null:
		return
	if _aim == null:
		_aim = AimPose.new()
	_aim.start_reload(seconds)


## A clip over the shot (the body's recoil; the solved aim keeps the hands on the target).
func _play_shot_clip() -> void:
	pass


## A clip is working the weapon (the reload): the solved hold lets the hands go meanwhile.
func _hands_on_clip() -> bool:
	return false


## The hold and aim (tests, debugging); null before the first hold.
func aim_pose() -> AimPose:
	return _aim


## Hit by something at `from` (scene space): the upper body bends away for a moment.
## `strength` 1 a punch, more for a bat.
func play_flinch(from: Vector3, strength: float = 1.0) -> void:
	var push := global_position - from
	push.y = 0.0
	if push.length_squared() < 0.0001:
		push = global_basis * Vector3.BACK
	push = global_basis.orthonormalized().inverse() * push.normalized()
	# Turning about up x push tips the top of the body along the push.
	_flinch_axis = Vector3.UP.cross(push).normalized()
	# Inject spring-damper recoil impulse even when a hit clip plays for weightier impact feel.
	_recoil_vel += _flinch_axis * (2.6 * clampf(strength, 0.4, 2.2))
	# From behind (pushed along the way they face) the body pitches forwards (G-1968): the clips rock
	# back on the heels, towards the fist, as if nothing had pushed.
	var from_behind := push.z < -0.45
	if from_behind:
		strength *= 1.7
	if not from_behind and _flinch_clip(strength):
		# A hit-reaction clip (G-628) plays over the procedural bend.
		_flinch_t = StrikePose.FLINCH_TIME
		return
	_flinch_strength = strength
	_flinch_t = 0.0


## For the subclass, once a step after the clip, the swing and the settling: lays carrying,
## the grip on a held weapon, a blow and a flinch on the skeleton. `show`: false only runs the
## clocks (a figure out of sight still lands its blows). Not called while seated or knocked down.
func combat_after_clip(dt: float, show: bool = true) -> void:
	if poser == null:
		return
	var fired := false
	if show:
		if _carry != null and _carry.active():
			_carry.apply(poser, dt)
		if (held_node != null and AimPose.poses(held_id)) or (_aim != null and _aim.active()):
			if _aim == null:
				_aim = AimPose.new()
			var busy := is_striking() or _blocking or (_kick != null and _kick.active) or (_carry != null and _carry.active()) or _hands_on_clip()
			_aim.apply(poser, dt, self, held_id if held_node != null else &"", busy, held_node != null and _holds_by_clip(held_id))
		if held_node != null and not is_striking():
			poser.curl_fingers(1, GRIP)
	if _strike != null and _strike.active:
		fired = _strike.step(poser, dt, show and not _strike_by_clip)
		if show and _strike_by_clip and _strike.active and ActionClips.MIXAMO_STRIKES.has(_strike.kind):
			_hold_clip_fist(_strike.side, 1.0)
		if _strike_by_clip and not _strike.active:
			if ActionClips.MIXAMO_STRIKES.has(_strike.kind):
				_hold_side = _strike.side
				_hold_left = CLIP_FIST_RELEASE
			_strike_by_clip = false
			_end_strike_clip()
	elif _hold_left > 0.0:
		_hold_left = maxf(0.0, _hold_left - dt)
		if show:
			_hold_clip_fist(_hold_side, _hold_left / CLIP_FIST_RELEASE)
	if _kick != null and _kick.active:
		_kick.step(poser, dt, show and not _kick_by_clip and not is_striking())
		if _kick_by_clip and not _kick.active:
			_kick_by_clip = false
			_end_kick_clip()
	if _dodge_t < DODGE_TIME:
		if show and not _dodge_by_clip:
			var amount := sin(PI * clampf(_dodge_t / DODGE_TIME, 0.0, 1.0)) * _dodge_side
			poser.bend(PoseRig.SPINE1, Vector3.FORWARD, 0.14 * amount)
			poser.bend(PoseRig.SPINE2, Vector3.FORWARD, 0.10 * amount)
		_dodge_t += dt
		if _dodge_t >= DODGE_TIME:
			_dodge_by_clip = false
	if show and _blocking and not _block_by_clip and not is_striking() and (_kick == null or not _kick.active):
		_apply_block_pose()
	if show and _flinch_t < StrikePose.FLINCH_TIME:
		_flinch_t += dt
		var bend := StrikePose.flinch_amount(_flinch_t) * _flinch_strength
		poser.bend(PoseRig.SPINE1, _flinch_axis, 0.10 * bend)
		poser.bend(PoseRig.SPINE2, _flinch_axis, 0.16 * bend)
		poser.bend(PoseRig.NECK, _flinch_axis, 0.08 * bend)
	if show and (_recoil_pos.length_squared() > 1e-6 or _recoil_vel.length_squared() > 1e-6):
		var step := minf(dt, 0.05)
		var acc := -RECOIL_STIFFNESS * _recoil_pos - RECOIL_DAMPING * _recoil_vel
		_recoil_vel += acc * step
		_recoil_pos += _recoil_vel * step
		var mag := clampf(_recoil_pos.length(), 0.0, 0.36)
		if mag > 0.001:
			var ax := _recoil_pos.normalized()
			poser.bend(PoseRig.SPINE1, ax, 0.32 * mag)
			poser.bend(PoseRig.SPINE2, ax, 0.45 * mag)
			poser.bend(PoseRig.NECK, ax, 0.25 * mag)
	# The weapon follows the hand posed this step at once (G-1031): a BoneAttachment3D otherwise
	# moves only at the skeleton's deferred update, so anything reading the gun's place in the same
	# step (a shot's muzzle, a test) saw last step's hand while the hold was moving.
	if show and held_node is BoneAttachment3D:
		(held_node as BoneAttachment3D).on_skeleton_update()
	if fired:
		strike_hit.emit(_strike.kind, _strike.side)


## Seated or knocked down: nothing is thrown or carried in hand poses any more.
func combat_interrupt() -> void:
	cancel_strike()
	if _kick != null:
		_kick.cancel()
	if _kick_by_clip:
		_kick_by_clip = false
		_end_kick_clip()
	_dodge_t = DODGE_TIME
	_dodge_by_clip = false
	if _block_by_clip:
		_set_block_clip(false)
	_block_by_clip = false
	_blocking = false
	_flinch_t = StrikePose.FLINCH_TIME
	_recoil_pos = Vector3.ZERO
	_recoil_vel = Vector3.ZERO
	if _carry != null and _carry.prop != null:
		_carry.prop.visible = false
	if _carry != null:
		_carry.amount = 0.0


## True while the combat poses have anything to do (a quick test for the caller).
func combat_busy() -> bool:
	return (_strike != null and _strike.active) or (_kick != null and _kick.active) or _dodge_t < DODGE_TIME or _blocking or (_carry != null and _carry.active()) or held_node != null or _flinch_t < StrikePose.FLINCH_TIME


## A combat-file punch's fist kept at a same-height opponent's chin and in front of the body, its
## hand closed (`CLIP_FIST_ABOVE_SHOULDER`); `amount` below 1 lets go as the clip fades.
func _hold_clip_fist(side: int, amount: float) -> void:
	var hand := poser.at(PoseRig.HAND[side])
	var shoulder := poser.at(PoseRig.ARM[side])
	var chest := poser.at(PoseRig.SPINE2)
	var target := hand
	var top := shoulder.y + CLIP_FIST_ABOVE_SHOULDER
	if target.y > top:
		target.y = top + (target.y - top) * 0.15
	target.x = clampf(target.x, chest.x - CLIP_FIST_HALF_WIDTH, chest.x + CLIP_FIST_HALF_WIDTH)
	target = hand.lerp(target, clampf(amount, 0.0, 1.0))
	if target.distance_squared_to(hand) > 1e-6:
		var sign := -1.0 if side == 0 else 1.0
		var pole := shoulder + Vector3(sign * 0.4, -0.2, 0.15)
		poser.reach(PoseRig.ARM[side], PoseRig.FOREARM[side], PoseRig.HAND[side], target, pole)
	# Closed for the blow and open again after it, as the posed blows do.
	if amount >= 1.0 and _strike != null:
		poser.curl_fingers(side, StrikePose.fist_amount(_strike.t, _strike.windup, _strike.recover))


func _apply_block_pose() -> void:
	var centre := poser.at(PoseRig.SPINE2) + Vector3(0.0, 0.02, -0.16)
	for side in 2:
		var sign := -1.0 if side == 0 else 1.0
		var target := centre + Vector3(sign * 0.14, 0.02, -0.04)
		var pole := poser.at(PoseRig.SPINE1) + Vector3(sign * 0.38, -0.08, -0.04)
		poser.reach(PoseRig.ARM[side], PoseRig.FOREARM[side], PoseRig.HAND[side], target, pole)


# ---- Hooks for a subclass with action clips (G-628; `HumanFigure`, `PersonView`) ----

## Whether a clip holds weapon `id` in the hands now (the Mixamo pistol idle), so the solved hold
## only aims (`AimPose.apply`'s `clip_hold`).
func _holds_by_clip(_id: StringName) -> bool:
	return false


## Whether action clip `name` is ready on this figure (false: everything is posed).
func has_action(_name: StringName) -> bool:
	return false


## Start drawing blow `kind` with `side`'s hand from a clip whose contact frame comes `windup`
## seconds from now; false (the default) draws it with `StrikePose`.
func _start_strike_clip(_kind: StringName, _side: int, _windup: float, _recover: float) -> bool:
	return false


## The clip-drawn blow is over or cancelled: fade the clip out.
func _end_strike_clip() -> void:
	pass


func _start_kick_clip(_kind: StringName, _windup: float, _recover: float) -> bool:
	return false


func _end_kick_clip() -> void:
	pass


func _set_block_clip(_on: bool) -> bool:
	return false


func _play_parry_clip() -> void:
	pass


func _start_dodge_clip(_side: float, _back: bool) -> bool:
	return false


## Play a hit-reaction clip for a blow of `strength`; false (the default) bends procedurally.
func _flinch_clip(_strength: float) -> bool:
	return false


## Where a clip-drawn fist lands, figure space: the knuckles, a little beyond the wrist.
func _clip_fist(side: int) -> Vector3:
	var wrist := poser.at(PoseRig.HAND[side])
	var along := wrist - poser.at(PoseRig.FOREARM[side])
	return wrist + along.normalized() * 0.08 if along.length_squared() > 1e-8 else wrist
