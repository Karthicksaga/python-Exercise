class_name AimPose
extends RefCounted
## Holding and aiming a weapon (decision G-1031, the owner's playtest: "the gun is not properly held
## in the hand"). Before this the weapon sat on the right hand bone but the arm kept the walk's
## swing, so the gun dangled and pointed wherever the swing put it. Now both arms are solved onto
## the weapon with the two-bone solver (`HandReach`), after the clip and the swing, like
## `CarryPose`:
##
## - **Pistol**: one-handed low ready while held, raised in `RAISE` seconds to a two-handed grip at
##   the eye line when aiming, the left hand cupping the right.
## - **Shotgun**: the stock in the right shoulder pocket, the left hand on the fore-end; lowered
##   across the body (port arms) while only held.
## - **SMG**: both hands, at the chest when aiming, lowered while held.
## - **Bat or stick**: resting on the right shoulder (the swing itself is `StrikePose`).
##
## While aiming, the spine takes part of the turn between the facing and the aim (the upper body
## aims at once, the legs follow) and the chest leans with the aim's pitch. A shot kicks the hands
## back and the muzzle up for `KICK_TIME` (per weapon). Gun axes come from `WeaponModels`: the
## barrel along the hand's finger axis, the sights towards the thumb.
##
## One instance per figure, made on first hold. `apply` allocates nothing.

## Seconds to take the hold on or off, and to raise from the ready hold to the aim.
const RAMP := 0.18
const RAISE := 0.12
## Seconds a shot's kick lasts.
const KICK_TIME := 0.11
## The aim is followed this far up or down (radians) and this far round from the facing.
const MAX_PITCH := 0.7
const MAX_TURN := 0.9
## Share of the turn between facing and aim the spine takes while aiming.
const SPINE_TURN := 0.75
## The chest's turn to the right behind a shouldered long gun, radians.
const LONG_GUN_STANCE := -0.4
## Per weapon: the hands' kick back (metres) and the muzzle's climb (radians).
const KICK: Dictionary[StringName, Vector2] = {
	&"pistol": Vector2(0.045, 0.16), &"revolver": Vector2(0.06, 0.24),
	&"shotgun": Vector2(0.07, 0.22), &"coach_gun": Vector2(0.085, 0.26),
	&"smg": Vector2(0.022, 0.07), &"carbine": Vector2(0.035, 0.10),
}
const GUNS: Array[StringName] = [&"pistol", &"revolver", &"shotgun", &"coach_gun", &"smg", &"carbine"]
const CLUBS: Array[StringName] = [&"bat", &"stick"]

## 0 not holding .. 1 holding (ramps).
var amount: float = 0.0
## 0 ready (lowered) .. 1 aimed (ramps).
var raise: float = 0.0
## The weapon posed now.
var weapon: StringName = &""
## Seconds the aim is still held (counts down; `aim`).
var aim_left: float = 0.0
## Where to aim, scene direction (unit); zero: straight ahead.
var aim_world: Vector3 = Vector3.ZERO
## 1 at a shot, down to 0 over KICK_TIME.
var kick: float = 0.0
## The last pose's palm targets (figure frame) and its aim direction there, and the worst miss (m).
var anchors: PackedVector3Array = PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
var aim_fig: Vector3 = Vector3.FORWARD
var last_miss: float = 0.0
var left_weight: float = 0.0

var _clip: Array[Quaternion] = []
var _touch: PackedInt32Array = PackedInt32Array()
var _axes: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array()]
## Per entry of `_touch`: 1 when the bone belongs to the left arm or hand.
var _left: PackedByteArray = PackedByteArray()
var _bound: PoseRig = null


static func poses(id: StringName) -> bool:
	return GUNS.has(id) or CLUBS.has(id) or WeaponModels.hold_kind(id) != &""


## Aim along `world_dir` (scene, any length) for `seconds`; called each step while aiming.
func aim(world_dir: Vector3, seconds: float) -> void:
	aim_world = world_dir.normalized() if world_dir.length_squared() > 1e-8 else Vector3.ZERO
	aim_left = maxf(aim_left, seconds)


## A shot: the kick starts again.
func shot() -> void:
	kick = 1.0


func active() -> bool:
	return amount > 0.0


func _bind(r: PoseRig) -> void:
	if _bound == r:
		return
	_bound = r
	_clip.resize(r.index.size())
	_touch = PackedInt32Array()
	for s in 2:
		_touch.append(PoseRig.ARM[s])
		_touch.append(PoseRig.FOREARM[s])
		_touch.append(PoseRig.HAND[s])
		_axes[s] = HandReach.axes(r, s)
	_touch.append(PoseRig.SPINE1)
	_touch.append(PoseRig.SPINE2)
	for k in range(PoseRig.BONES.size(), r.index.size()):
		_touch.append(k)
	_left.resize(_touch.size())
	for i in _touch.size():
		var k := _touch[i]
		var left := k == PoseRig.ARM[0] or k == PoseRig.FOREARM[0] or k == PoseRig.HAND[0]
		if k >= PoseRig.BONES.size():
			left = r.fingers[0].has(r.index[k])
		_left[i] = 1 if left else 0


## Lays the hold on `r` after the clip (and the walk's swing). `holding`: the weapon in hand (&""
## none); `blocked`: something else has the arms (a blow, the guard, a carry): the hold lets go.
## `host` is the figure node (its frame is the figure frame). `clip_hold` (7 Dec 2026, the owner's
## "when I hold the gun, that hand is not good"): the figure holds the weapon with a Mixamo clip
## (the pistol idle on its upper body), so the solved hold only comes in as the gun is raised to aim.
func apply(r: PoseRig, dt: float, host: Node3D, holding: StringName, blocked: bool, clip_hold: bool = false) -> void:
	var want := poses(holding) and not blocked
	if want:
		weapon = holding
	amount = move_toward(amount, 1.0 if want else 0.0, dt / RAMP)
	aim_left = maxf(0.0, aim_left - dt)
	var aiming := aim_left > 0.0 and GUNS.has(weapon) and want
	raise = move_toward(raise, 1.0 if aiming else 0.0, dt / RAISE)
	kick = maxf(0.0, kick - dt / KICK_TIME)
	if amount <= 0.0 or not poses(weapon):
		return
	_bind(r)
	r.capture(_clip)
	var w := smoothstep(0.0, 1.0, amount)
	if clip_hold:
		w *= smoothstep(0.0, 1.0, raise)
		if w <= 0.0:
			r.curl_fingers(0, 0.45)
			last_miss = 0.0
			return
	# The aim in the figure frame, as a turn from the facing and a pitch, kept within reach.
	var d := Vector3.FORWARD
	if aim_world != Vector3.ZERO and host != null:
		d = (host.global_basis.orthonormalized().inverse() * aim_world).normalized()
	var turn := clampf(atan2(-d.x, -d.z), -MAX_TURN, MAX_TURN)
	var pitch := clampf(asin(clampf(d.y, -1.0, 1.0)), -MAX_PITCH, MAX_PITCH)
	var up_k := raise if GUNS.has(weapon) else 0.0
	if up_k > 0.0:
		# A long gun is fired bladed: the chest turned right brings the left hand out to the fore-end.
		var is_long := weapon in [&"shotgun", &"coach_gun", &"carbine"]
		var spine := turn * SPINE_TURN * up_k + (LONG_GUN_STANCE * up_k if is_long else 0.0)
		r.bend(PoseRig.SPINE1, Vector3.UP, spine * 0.45)
		r.bend(PoseRig.SPINE2, Vector3.UP, spine * 0.55)
		r.bend(PoseRig.SPINE2, Vector3.RIGHT, pitch * 0.3 * up_k)
	var sh_r := r.at(PoseRig.ARM[1])
	var sh_l := r.at(PoseRig.ARM[0])
	var mid := (sh_r + sh_l) * 0.5
	var miss := 0.0
	left_weight = 0.0
	var hold := WeaponModels.hold_kind(weapon)
	if CLUBS.has(weapon) or hold == &"shoulder":
		# On the right shoulder: the hand outside the right chest, the club up and back clear of the head.
		anchors[1] = sh_r + Vector3(0.06, -0.24, -0.19)
		aim_fig = Vector3(0.10, 0.62, 0.78).normalized()
		miss = HandReach.place_axis(r, 1, anchors[1], sh_r + Vector3(0.48, -0.58, 0.16), _axes[1][1], aim_fig)
		HandReach.roll_around(r, 1, _axes[1], _axes[1][1], Vector3(-0.85, -0.5, 0.0).normalized())
	elif hold == &"low":
		# A street prop hanging from the right hand beside the thigh (G-1600): rolled so palm
		# faces inward and wide bodies extend outward away from the leg.
		anchors[1] = sh_r + Vector3(0.14, -0.49, -0.06)
		aim_fig = Vector3(0.16, -0.84, -0.52).normalized()
		miss = HandReach.place_axis(r, 1, anchors[1], sh_r + Vector3(0.48, -0.58, 0.16), _axes[1][1], aim_fig)
		HandReach.roll_around(r, 1, _axes[1], _axes[1][1], Vector3(-1.0, 0.0, 0.15).normalized())
	else:
		var aimed := Basis(Vector3.UP, turn) * Basis(Vector3.RIGHT, pitch) * Vector3.FORWARD
		var lowered := _ready_dir(weapon)
		var dir := lowered.slerp(aimed, raise).normalized()
		var kick_k := kick * kick * (3.0 - 2.0 * kick)
		var size: Vector2 = KICK.get(weapon, Vector2.ZERO)
		var right := dir.cross(Vector3.UP).normalized()
		if kick_k > 0.0:
			dir = Basis(right, size.y * kick_k) * dir
		var up := right.cross(dir).normalized()
		aim_fig = dir
		var scale_k := clampf(r.arm_length / 0.56, 0.78, 1.15)
		var torso_z := minf(sh_r.z, minf(mid.z, r.at(PoseRig.HIPS).z))
		var palm_r := _grip_point(weapon, raise, mid, sh_r, dir, right, up, scale_k, torso_z) - dir * size.x * kick_k
		anchors[1] = palm_r
		var is_sidearm := weapon in [&"pistol", &"revolver"]
		var is_long_gun := weapon in [&"shotgun", &"coach_gun", &"carbine"]
		var pole_r := sh_r + (Vector3(0.5, -0.3, 0.2) if is_long_gun else Vector3(0.5, -0.6, 0.15))
		miss = HandReach.place_axis(r, 1, palm_r, pole_r, _axes[1][0], dir)
		# The palm towards the body's left: thumb, and so the sights, up.
		HandReach.roll_palm(r, 1, _axes[1], -right)
		left_weight = raise if is_sidearm else 1.0
		if left_weight > 0.0:
			var palm_l: Vector3
			var fingers_l: Vector3
			var face_l: Vector3
			var scale_l := clampf(r.arm_length / 0.56, 0.78, 1.15)
			match weapon:
				&"pistol", &"revolver":
					# Cupping the right hand from the left and below.
					palm_l = palm_r - right * 0.05 - up * 0.03 + dir * 0.01
					fingers_l = (dir + right * 0.45 - up * 0.2).normalized()
					face_l = (right * 0.8 + up * 0.35).normalized()
				&"shotgun", &"coach_gun", &"carbine":
					# Under the fore-end, scaled to the figure's reach so the palm stays on the guard.
					palm_l = palm_r + dir * lerpf(0.28 * scale_l, 0.32 * scale_l, raise) - up * (0.015 * scale_l)
					fingers_l = (dir + right * 0.6).normalized()
					face_l = (up * 0.8 + right * 0.4).normalized()
				_:
					# Under the SMG's front.
					palm_l = palm_r + dir * (0.17 * scale_l) - up * (0.03 * scale_l)
					fingers_l = (dir + right * 0.5).normalized()
					face_l = (up * 0.8 + right * 0.3).normalized()
			anchors[0] = palm_l
			var pole_l := sh_l + (Vector3(-0.45, -0.6, 0.1) if is_sidearm else Vector3(-0.2, -0.8, -0.1))
			miss = maxf(miss, HandReach.place_palm(r, 0, palm_l, pole_l, fingers_l))
			HandReach.roll_palm(r, 0, _axes[0], face_l)
			r.curl_fingers(0, 1.05)
	last_miss = miss
	var w_left := w * left_weight
	var sk := r.skeleton
	for i in _touch.size():
		var k := _touch[i]
		var share := w_left if _left[i] == 1 else w
		if share >= 1.0:
			continue
		var b := r.index[k]
		sk.set_bone_pose_rotation(b, _clip[k].slerp(sk.get_bone_pose_rotation(b), share))


## The right palm's place for `id`: the eye line (pistol), the shoulder pocket (shotgun) or the
## chest (SMG) when aimed, lowered in front of the body when only held (`raise` between).
static func _grip_point(id: StringName, raise_k: float, mid: Vector3, sh_r: Vector3, dir: Vector3, right: Vector3, up: Vector3, scale_k: float = 1.0, torso_z: float = 0.0) -> Vector3:
	var aimed: Vector3
	var lowered: Vector3
	var front_z := minf(torso_z, minf(mid.z, sh_r.z))
	match id:
		&"pistol", &"revolver":
			aimed = mid + Vector3(0.0, 0.02, 0.0) + right * (0.04 * scale_k) + dir * (0.45 * scale_k)
			lowered = Vector3(maxf(sh_r.x + 0.01 * scale_k, mid.x + 0.15 * scale_k), sh_r.y - 0.39 * scale_k, front_z - 0.21 * scale_k)
		&"shotgun", &"coach_gun", &"carbine":
			var pocket := sh_r + Vector3(-0.03 * scale_k, -0.025 * scale_k, 0.0)
			aimed = pocket + dir * (0.29 * scale_k) - up * (0.055 * scale_k)
			# Lowered ready keeps the stock tucked in front of the chest/shoulder pocket so it never pierces the right arm.
			var low_pocket := Vector3(sh_r.x - 0.025 * scale_k, sh_r.y - 0.075 * scale_k, minf(sh_r.z, front_z - 0.02 * scale_k))
			lowered = low_pocket + dir * (0.29 * scale_k)
		_:
			aimed = mid + Vector3(0.1 * scale_k, -0.08 * scale_k, 0.0) + dir * (0.31 * scale_k)
			lowered = Vector3(mid.x + 0.12 * scale_k, mid.y - 0.26 * scale_k, front_z - 0.14 * scale_k) + dir * (0.24 * scale_k)
	return lowered.lerp(aimed, raise_k)


## The barrel's direction when only held, figure frame: down in front (pistol), down and forward
## clear of the right forearm (shotgun, carbine, SMG).
static func _ready_dir(id: StringName) -> Vector3:
	match id:
		&"pistol", &"revolver":
			return Vector3(0.0, -0.62, -0.78).normalized()
		&"shotgun", &"coach_gun", &"carbine":
			return Vector3(-0.22, -0.36, -0.91).normalized()
	return Vector3(-0.2, -0.5, -0.84).normalized()
