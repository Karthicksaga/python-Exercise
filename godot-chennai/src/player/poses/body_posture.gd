class_name BodyPosture
extends RefCounted
## The standing and walking postures laid on after the clips (decisions G-960…G-964): idle variants
## (look round, weight shift, stretch), crouching, setting off and stopping, turning on the spot,
## strafing, a tired stoop and an old person's stoop. Shared by `HumanFigure` (all of it) and
## `PersonView` (the stoop of a gait style).
##
## Anything that moves the hips keeps the feet where the clip put them: `hold_feet` notes the ankles
## and the feet's orientation, the hips and spine move, then `plant_feet` bends the legs back onto
## them (`PoseRig.reach`, knees on the side they already bend), so the soles never slide or sink.
## One object per figure holds the buffers: nothing is allocated per step.

var _feet: PackedVector3Array = PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
var _foot_basis: Array[Basis] = [Basis.IDENTITY, Basis.IDENTITY]
var _held: bool = false


## Notes where both ankles are (figure frame) and how the feet are turned (skeleton space).
func hold_feet(r: PoseRig) -> void:
	for side in 2:
		_feet[side] = r.at(PoseRig.FOOT[side])
		_foot_basis[side] = r.pose(PoseRig.FOOT[side]).basis.orthonormalized()
	_held = true


## Bends each leg so its ankle is back where `hold_feet` found it (raised by `lift_left` and
## `lift_right` metres: a shuffling step), the foot turned as it was. Knees bend the way they
## already bend (forwards for a straight leg).
func plant_feet(r: PoseRig, lift_left: float = 0.0, lift_right: float = 0.0, flatten: float = 0.0) -> void:
	if not _held:
		return
	_held = false
	if flatten > 0.0:
		# A crouched walk keeps the swinging foot low (`flatten` of its lift taken away): with the
		# hips down, the walk's own step raised the knee like a march.
		var base := minf(_feet[0].y, _feet[1].y)
		for side in 2:
			_feet[side].y = base + (_feet[side].y - base) * (1.0 - flatten)
	# Knees bend the way the hips face (up × hips' left-to-right is forwards), whatever the hips'
	# turn: the legs' own small outward bend splayed the knees sideways in a crouch.
	var across := r.at(PoseRig.UPLEG[1]) - r.at(PoseRig.UPLEG[0])
	across.y = 0.0
	var ahead := Vector3.UP.cross(across).normalized() if across.length_squared() > 1e-6 else Vector3.FORWARD
	for side in 2:
		var knee := r.at(PoseRig.LEG[side])
		var target := _feet[side] + Vector3(0.0, lift_left if side == 0 else lift_right, 0.0)
		r.reach(PoseRig.UPLEG[side], PoseRig.LEG[side], PoseRig.FOOT[side], target, knee + ahead * 0.5)
		r.set_global_basis(PoseRig.FOOT[side], _foot_basis[side])


## Moves the hips by `offset` (figure frame, metres). Call between `hold_feet` and `plant_feet`.
static func shift_hips(r: PoseRig, offset: Vector3) -> void:
	if offset.length_squared() < 1e-8:
		return
	var mid := (r.at(PoseRig.UPLEG[0]) + r.at(PoseRig.UPLEG[1])) * 0.5
	r.place_hips(mid + offset)


## Upper back rounded forwards by `stoop` radians and the head held `head_down` radians down,
## the neck taking back most of the stoop so the gaze stays ahead (an old person, a tired one).
static func stoop(r: PoseRig, amount: float, head_down: float) -> void:
	if absf(amount) < 0.001 and absf(head_down) < 0.001:
		return
	# A negative turn about the body's right axis tips the top of the body forwards.
	r.bend(PoseRig.SPINE1, Vector3.RIGHT, -amount * 0.45)
	r.bend(PoseRig.SPINE2, Vector3.RIGHT, -amount * 0.55)
	r.bend(PoseRig.NECK, Vector3.RIGHT, amount * 0.7 - head_down * 0.5)
	r.bend(PoseRig.HEAD, Vector3.RIGHT, -head_down * 0.5)


## Lean of the whole trunk forwards (+) or back (-), radians, from low in the spine.
static func lean(r: PoseRig, amount: float) -> void:
	if absf(amount) < 0.0005:
		return
	r.bend(PoseRig.SPINE, Vector3.RIGHT, -amount * 0.6)
	r.bend(PoseRig.SPINE1, Vector3.RIGHT, -amount * 0.4)
	r.bend(PoseRig.NECK, Vector3.RIGHT, amount * 0.5)


## Turns the hips (and with them the legs) by `yaw` radians about up and the chest back by
## `chest_back` of it, so the chest still faces ahead (strafing, a turn on the spot).
static func turn_hips(r: PoseRig, yaw: float, chest_back: float) -> void:
	if absf(yaw) < 0.0005:
		return
	r.bend(PoseRig.HIPS, Vector3.UP, yaw)
	r.bend(PoseRig.SPINE1, Vector3.UP, -yaw * chest_back * 0.45)
	r.bend(PoseRig.SPINE2, Vector3.UP, -yaw * chest_back * 0.35)
	r.bend(PoseRig.NECK, Vector3.UP, -yaw * chest_back * 0.2)


## Looking round: `progress` 0..1 through the look (left, then right, then back), `amount` its fade.
static func look_around(r: PoseRig, progress: float, amount: float) -> void:
	var yaw := 0.75 * sin(TAU * progress) * amount
	var pitch := 0.06 * absf(sin(TAU * progress)) * amount
	r.bend(PoseRig.SPINE2, Vector3.UP, yaw * 0.15)
	r.bend(PoseRig.NECK, Vector3.UP, yaw * 0.35)
	r.bend(PoseRig.HEAD, Vector3.UP, yaw * 0.5)
	r.bend(PoseRig.HEAD, Vector3.RIGHT, -pitch)


## Weight onto one leg (`side` -1 left, +1 right): the hips slide over it and drop on the other
## side, the chest stays upright. Between `hold_feet` and `plant_feet`.
static func weight_shift(r: PoseRig, side: float, amount: float) -> void:
	shift_hips(r, Vector3(0.045 * side * amount, -0.012 * amount, 0.0))
	# The free side's hip drops (a turn about forwards by + tips the top right).
	r.bend(PoseRig.HIPS, Vector3.FORWARD, 0.06 * side * amount)
	r.bend(PoseRig.SPINE1, Vector3.FORWARD, -0.05 * side * amount)
	r.bend(PoseRig.SPINE2, Vector3.FORWARD, -0.035 * side * amount)
	r.bend(PoseRig.NECK, Vector3.FORWARD, -0.02 * side * amount)


## Both arms up overhead and the back arched (a long stretch after standing): `progress` through
## it, `amount` its fade. The hands go most of the way up in the middle of the stretch.
static func stretch(r: PoseRig, progress: float, amount: float) -> void:
	var up := sin(PI * clampf(progress, 0.0, 1.0)) * amount
	if up < 0.001:
		return
	# An arch of the back: a positive turn about right tips the top backwards.
	r.bend(PoseRig.SPINE1, Vector3.RIGHT, 0.10 * up)
	r.bend(PoseRig.SPINE2, Vector3.RIGHT, 0.06 * up)
	r.bend(PoseRig.HEAD, Vector3.RIGHT, 0.12 * up)
	for side in 2:
		var s := -1.0 if side == 0 else 1.0
		var shoulder := r.at(PoseRig.ARM[side])
		var hand := r.at(PoseRig.HAND[side])
		# Hands together above the head (fingers laced), elbows out to the sides.
		var mid := (r.at(PoseRig.ARM[0]) + r.at(PoseRig.ARM[1])) * 0.5
		var high := Vector3(mid.x + s * 0.04, shoulder.y + r.arm_length * 0.85, mid.z + 0.04)
		var pole := shoulder + Vector3(s * 0.6, 0.2, 0.15)
		r.reach(PoseRig.ARM[side], PoseRig.FOREARM[side], PoseRig.HAND[side], hand.lerp(high, up), pole)


## Crouching, `amount` 0..1: hips down and back, trunk forwards, head level. Between `hold_feet`
## and `plant_feet` (the legs fold back onto the feet).
static func crouch(r: PoseRig, amount: float) -> void:
	if amount < 0.001:
		return
	shift_hips(r, Vector3(0.0, -0.34 * r.hip_height * amount, 0.08 * amount))
	r.bend(PoseRig.HIPS, Vector3.RIGHT, -0.32 * amount)
	r.bend(PoseRig.SPINE1, Vector3.RIGHT, 0.12 * amount)
	r.bend(PoseRig.NECK, Vector3.RIGHT, 0.14 * amount)


## A tired or hurt person standing (`amount` 0..1): stooped, breathing hard (`time` game seconds).
static func tired(r: PoseRig, amount: float, time: float) -> void:
	if amount < 0.001:
		return
	stoop(r, 0.24 * amount, 0.08 * amount)
	var breath := 0.5 + 0.5 * sin(TAU * 0.55 * time)
	r.bend(PoseRig.SPINE2, Vector3.RIGHT, 0.035 * amount * breath)
	# The shoulders rise with each breath (a turn about forwards lifts the left one when positive).
	for side in 2:
		r.bend(PoseRig.SHOULDER[side], Vector3.FORWARD, (0.04 if side == 0 else -0.04) * amount * breath)
