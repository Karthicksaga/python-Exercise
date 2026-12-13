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
## Guns are data (13 Dec 2026): the hold class (`GunStats.hold`: &"sidearm", &"long", &"compact"),
## the kick and the fore-end come from each gun's `GunStats`, so a new gun needs no code here. The
## left palm goes to the gun's own fore-end point (`WeaponModels.FOREGRIP`) read off the right hand
## once it is placed, so it sits on the model whatever its length. A gun coming out is drawn from
## its holster (the hip, or over the right shoulder off the back) over `DRAW_TIME`; put away
## (`stowing`) the same path backwards; `start_reload` dips the gun and brings the left hand to the
## magazine and back.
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
## Share of that turn kept while a long gun is only held: without it the left arm is too short to
## reach the fore-end across the body.
const LONG_GUN_READY := 0.55
## Seconds to bring a gun out of its holster (and to put it back).
const DRAW_TIME := 0.32
## Per weapon: the hands' kick back (metres) and the muzzle's climb (radians), from `GunStats`.
static var KICK: Dictionary[StringName, Vector2] = _kicks()
## Each gun's hold class (`GunStats.hold`).
static var HOLDS: Dictionary[StringName, StringName] = _holds()
static var GUNS: Array[StringName] = WeaponModels.GUNS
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

## 0 in the holster .. 1 out (ramps over DRAW_TIME); the gun it belongs to.
var draw: float = 1.0
var _drawn_for: StringName = &""
## Seconds left of the reload's hands, and its length.
var reload_left: float = 0.0
var _reload_time: float = 1.0
## The left palm's last distance from the gun's fore-end (m; 0 when it has none or is not on it).
var fore_miss: float = 0.0

var _clip: Array[Quaternion] = []
var _touch: PackedInt32Array = PackedInt32Array()
var _axes: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array()]
## Per entry of `_touch`: 1 when the bone belongs to the left arm or hand.
var _left: PackedByteArray = PackedByteArray()
var _bound: PoseRig = null


static func _kicks() -> Dictionary[StringName, Vector2]:
	var out: Dictionary[StringName, Vector2] = {}
	for id in Weapons.guns():
		var g := Weapons.stats(id)
		out[StringName(id)] = Vector2(g.hand_kick, g.muzzle_climb)
	return out


static func _holds() -> Dictionary[StringName, StringName]:
	var out: Dictionary[StringName, StringName] = {}
	for id in Weapons.guns():
		out[StringName(id)] = Weapons.stats(id).hold
	return out


## The hold class of gun `id` (&"" for anything else).
static func hold_of(id: StringName) -> StringName:
	return HOLDS.get(id, &"")


## Hands-on reload for `seconds` (the clip-less guns: the left hand to the magazine and back).
func start_reload(seconds: float) -> void:
	_reload_time = maxf(0.2, seconds)
	reload_left = _reload_time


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
	# Out of the holster: a gun new in the hand starts there; put away (`stowing`) it goes back.
	var stowing := host is CombatFigure and (host as CombatFigure).held_node != null and (host as CombatFigure).held_node.has_meta(&"stowing")
	if holding != _drawn_for:
		_drawn_for = holding
		draw = 0.0 if GUNS.has(holding) and amount <= 0.0 and not clip_hold else 1.0
		reload_left = 0.0
	draw = move_toward(draw, 0.0 if stowing else 1.0, dt / DRAW_TIME)
	reload_left = maxf(0.0, reload_left - dt)
	if stowing:
		want = poses(holding)
	amount = move_toward(amount, 1.0 if want else 0.0, dt / RAMP)
	aim_left = maxf(0.0, aim_left - dt)
	var aiming := aim_left > 0.0 and GUNS.has(weapon) and want and not stowing and reload_left <= 0.0
	raise = move_toward(raise, 1.0 if aiming else 0.0, dt / RAISE)
	kick = maxf(0.0, kick - dt / KICK_TIME)
	if amount <= 0.0 or not poses(weapon):
		return
	_bind(r)
	r.capture(_clip)
	var w := smoothstep(0.0, 1.0, amount)
	fore_miss = 0.0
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
	var is_long := hold_of(weapon) == &"long"
	if up_k > 0.0 or is_long:
		# A long gun is held and fired bladed: the chest turned right brings the left hand out to the fore-end.
		var spine := turn * SPINE_TURN * up_k + (LONG_GUN_STANCE * lerpf(LONG_GUN_READY, 1.0, up_k) if is_long else 0.0)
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
		var reload_k := 0.0
		if reload_left > 0.0:
			# The reload: the muzzle dips and turns in, the left hand goes to the magazine and back.
			reload_k = sin(PI * clampf(1.0 - reload_left / _reload_time, 0.0, 1.0))
			dir = dir.slerp(Vector3(-0.35, -0.55, -0.76).normalized(), reload_k * 0.6).normalized()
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
		var is_sidearm := hold_of(weapon) == &"sidearm"
		var is_long_gun := hold_of(weapon) == &"long"
		if draw < 1.0:
			# From the holster: the hand comes from the right hip (one-handed guns) or from behind the
			# right shoulder (slung on the back), the barrel turning from down or up to the ready.
			var e := draw * draw * (3.0 - 2.0 * draw)
			var on_back := Weapons.stats(str(weapon)) != null and Weapons.stats(str(weapon)).holster == &"back"
			var from_p := sh_r + (Vector3(0.02 * scale_k, 0.1 * scale_k, 0.16 * scale_k) if on_back else Vector3(0.1 * scale_k, -0.5 * scale_k, 0.04 * scale_k))
			var from_d := Vector3(-0.3, 0.9, 0.3).normalized() if on_back else Vector3(0.0, -1.0, 0.05).normalized()
			palm_r = from_p.lerp(palm_r, e)
			dir = from_d.slerp(dir, e).normalized()
			right = dir.cross(Vector3.UP).normalized() if absf(dir.y) < 0.98 else Vector3.RIGHT
			up = right.cross(dir).normalized()
			aim_fig = dir
		anchors[1] = palm_r
		var pole_r := sh_r + (Vector3(0.5, -0.3, 0.2) if is_long_gun else Vector3(0.5, -0.6, 0.15))
		miss = HandReach.place_axis(r, 1, palm_r, pole_r, _axes[1][0], dir)
		# The palm towards the body's left: thumb, and so the sights, up.
		HandReach.roll_palm(r, 1, _axes[1], -right)
		left_weight = (raise if is_sidearm else 1.0) * smoothstep(0.6, 1.0, draw)
		if left_weight > 0.0:
			var palm_l: Vector3
			var fingers_l: Vector3
			var face_l: Vector3
			var scale_l := clampf(r.arm_length / 0.56, 0.78, 1.15)
			match hold_of(weapon):
				&"sidearm":
					# Cupping the right hand from the left and below.
					palm_l = palm_r - right * 0.05 - up * 0.03 + dir * 0.01
					fingers_l = (dir + right * 0.45 - up * 0.2).normalized()
					face_l = (right * 0.8 + up * 0.35).normalized()
				_:
					# Under the fore-end: the gun's own point, read off the placed right hand.
					var fg := _foregrip_fig(r, weapon)
					if fg == Vector3.INF:
						fg = palm_r + dir * (0.3 * scale_l if is_long_gun else 0.17 * scale_l) - up * (0.02 * scale_l)
					palm_l = fg
					fingers_l = (dir + right * (0.6 if is_long_gun else 0.5)).normalized()
					face_l = (up * 0.8 + right * 0.4).normalized()
					if reload_k > 0.0:
						# Off the fore-end to the magazine under the gun, and back.
						palm_l = palm_l.lerp(palm_r + dir * (0.1 * scale_l) - up * (0.16 * scale_l), reload_k)
			anchors[0] = palm_l
			var pole_l := sh_l + (Vector3(-0.45, -0.6, 0.1) if is_sidearm else Vector3(-0.2, -0.8, -0.1))
			miss = maxf(miss, HandReach.place_palm(r, 0, palm_l, pole_l, fingers_l))
			HandReach.roll_palm(r, 0, _axes[0], face_l)
			r.curl_fingers(0, 1.05)
			if not is_sidearm and reload_k <= 0.0:
				var fg_now := _foregrip_fig(r, weapon)
				fore_miss = r.palm(0).distance_to(fg_now) if fg_now != Vector3.INF else 0.0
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
	match hold_of(id):
		&"sidearm":
			aimed = mid + Vector3(0.0, 0.02, 0.0) + right * (0.04 * scale_k) + dir * (0.45 * scale_k)
			lowered = Vector3(maxf(sh_r.x + 0.01 * scale_k, mid.x + 0.15 * scale_k), sh_r.y - 0.39 * scale_k, front_z - 0.21 * scale_k)
		&"long":
			var pocket := sh_r + Vector3(-0.03 * scale_k, -0.025 * scale_k, 0.0)
			aimed = pocket + dir * (0.29 * scale_k) - up * (0.055 * scale_k)
			# Lowered ready keeps the stock tucked in front of the chest/shoulder pocket so it never pierces the right arm.
			var low_pocket := Vector3(sh_r.x - 0.07 * scale_k, sh_r.y - 0.05 * scale_k, minf(sh_r.z, front_z - 0.02 * scale_k))
			lowered = low_pocket + dir * (0.29 * scale_k)
		_:
			aimed = mid + Vector3(0.1 * scale_k, -0.08 * scale_k, 0.0) + dir * (0.31 * scale_k)
			lowered = Vector3(mid.x + 0.12 * scale_k, mid.y - 0.26 * scale_k, front_z - 0.14 * scale_k) + dir * (0.24 * scale_k)
	return lowered.lerp(aimed, raise_k)


## The barrel's direction when only held, figure frame: down in front (pistol), down and forward
## clear of the right forearm (shotgun, carbine, SMG).
static func _ready_dir(id: StringName) -> Vector3:
	match hold_of(id):
		&"sidearm":
			return Vector3(0.0, -0.62, -0.78).normalized()
		&"long":
			return Vector3(-0.5, -0.38, -0.78).normalized()
	return Vector3(-0.2, -0.5, -0.84).normalized()


## The gun's fore-end point (`WeaponModels.FOREGRIP`) in the figure frame, read off the right hand's
## pose now; INF when the gun has none.
func _foregrip_fig(r: PoseRig, id: StringName) -> Vector3:
	var f: Vector3 = WeaponModels.FOREGRIP.get(id, Vector3.ZERO)
	if f == Vector3.ZERO:
		return Vector3.INF
	return r.to_fig * (r.pose(PoseRig.HAND[1]) * (WeaponModels.grip_transform(r, id) * f))
