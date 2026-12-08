class_name SeatPose
extends RefCounted
## Sitting on something (decision G-261): where the hip joints, palms and ankles go in the
## figure frame, the torso's lean, and the steering the hands follow. A driver's comes from the
## vehicle's ride pose (the seat, grips and footrests measured on its model, `assets/vehicles/
## <name>.json`); a passenger's from the seat and the person's own legs.
##
## `apply` puts it on a `PoseRig` after the clip: the core bones go to rest, the hips onto the
## seat, the spine leans, then the legs and arms are solved onto the footrests and grips
## (two-bone limbs, knees forwards, elbows down and out), feet laid on the footrest or pedal, the
## head brought level and turned a little with the steering. `amount` below 1 blends from the
## clip's standing pose (sitting down, standing up).

## Palms on grips (a driver), or resting on the thighs (a passenger).
var hands_on_grips: bool = true
## Hip joints' midpoint, figure frame.
var hip: Vector3 = Vector3(0, 0.92, 0)
## The pelvis is drawn this far under `hip`, in the cushion (G-1382); `hand`, `foot` and `hub` stay
## measured from `hip`.
var sink: float = 0.0
## Right palm and right ankle relative to `hip` (the left side mirrors them).
var hand: Vector3 = Vector3(0.2, 0.25, -0.4)
var foot: Vector3 = Vector3(0.12, -0.4, -0.5)
## Torso tipped forwards, radians (negative leans back).
var lean: float = 0.0
## Knee splay, 0 straight forwards to 1 about 45° out (astride a bike).
var knees: float = 0.0
## Steering pivot relative to `hip`, the axis it turns about (figure frame), how far the grips
## turn per radian of front-wheel angle (1 handlebar, more for a wheel), and the angle now.
var hub: Vector3 = Vector3(0, 0.25, -0.4)
var steer_axis: Vector3 = Vector3.UP
var steer_ratio: float = 1.0
var steer: float = 0.0
## Looking back over a shoulder while reversing (owner, 28 Nov 2026): 0 eyes ahead to 1 turned
## right round, and the side (+1 over the left shoulder, -1 the right).
var look_back: float = 0.0
var look_side: float = 1.0
## The turn about the vertical at full look-back, radians: upper spine, neck and head (about 100
## degrees in all, what a seated person manages without moving the hips).
const LOOK_SPINE := 0.3
const LOOK_NECK := 0.45
const LOOK_HEAD := 0.95
## Feet pointing up onto pedals (cars) instead of flat on a footboard.
var on_pedals: bool = false
## A two-wheeler stopped (G-1102): 0 the left foot on its peg to 1 down on the road at
## `ground_foot` (the left ankle relative to `hip`); Vector3.ZERO: no foot down for this seat.
var foot_down: float = 0.0
var ground_foot: Vector3 = Vector3.ZERO
## The right palm moved this far from the mirror of the left (a train driver's hand on the master
## controller as it moves through its notches, G-1103), figure frame.
var right_shift: Vector3 = Vector3.ZERO
## A short driver slides the seat forwards (G-1085): when the legs cannot reach the pedals the
## pelvis moves this far ahead of `hip` (figure frame, up to MAX_SLIDE); the grips and pedals stay.
var slide: float = 0.0
const MAX_SLIDE := 0.1
## Bumped when anything above changes (cached solves compare it).
var version: int = 0
## How far the last solve left each palm from its grip and each ankle from its rest, metres.
var last_miss: float = 0.0


## A driver's seat: `lean`, `hand` and `foot` as in the vehicle's ride pose (relative to the hip
## joints, right side), hip joints `hip_height` above the figure's origin.
static func driver(hip_height: float, lean_rad: float, right_hand: Vector3, right_foot: Vector3, knee_splay: float) -> SeatPose:
	var s := SeatPose.new()
	s.hip = Vector3(0, hip_height, 0)
	s.lean = lean_rad
	s.hand = right_hand
	s.foot = right_foot
	s.knees = knee_splay
	s.hub = Vector3(0, right_hand.y, right_hand.z)
	# Pedals sit well ahead of the hips in cars and buses; footboards and pegs are close below.
	s.on_pedals = right_foot.z < -0.45
	return s


## A passenger on a seat whose top is `seat_drop` metres below the hip joints' height standing
## (hip joints `hip_height` above the origin), feet on the floor `floor_drop` below the hips.
static func passenger(hip_height: float, floor_drop: float) -> SeatPose:
	var s := SeatPose.new()
	s.hands_on_grips = false
	s.hip = Vector3(0, hip_height, 0)
	s.lean = -0.06
	s.foot = Vector3(0.13, -floor_drop + 0.08, -0.42)
	s.hand = Vector3(0.17, 0.11, -0.3)
	return s


## The hands go round with a steering wheel this far (radians) either way; further, the rim slides
## through them (a driver shuffles the hands; following a bus's 2.4 rad turn put the far palm 9 cm
## off the rim, out of the arm's reach; the owner, 6 Dec 2026: hands must hold the wheel).
const MAX_HAND_TURN := 1.4
## The arm is solved again until the palm is this close to its grip (metres), at most ARM_PASSES.
const ARM_CLOSE := 0.003
## A held grip's radius (a wheel rim, a handlebar's rubber; the train's levers set their knob's),
## the palm's half thickness (its bones' line to its skin) and how far each finger joint closes
## round the grip, radians (G-1145).
var grip_radius: float = 0.016
const PALM_HALF := 0.015
const GRIP_CURL := 1.05
## The most the hand turns away from the forearm's line to hold a grip, radians.
const WRIST_MAX := 0.6
## The share of a handlebar's turn the rider's shoulders take.
const BAR_SHOULDERS := 0.4
const ARM_PASSES := 6


## Where the palm of `side` (0 left, 1 right) goes, figure frame, with the steering turned.
func palm_target(side: int) -> Vector3:
	var h := hand if side == 1 else Vector3(-hand.x, hand.y, hand.z)
	var p := hip + h + (right_shift if side == 1 else Vector3.ZERO)
	if hands_on_grips and absf(steer) > 0.0001:
		var pivot := hip + hub
		p = pivot + Basis(steer_axis.normalized(), clampf(steer * steer_ratio, -MAX_HAND_TURN, MAX_HAND_TURN)) * (p - pivot)
	return p


func ankle_target(side: int) -> Vector3:
	var a := hip + (foot if side == 1 else Vector3(-foot.x, foot.y, foot.z))
	if side == 0 and foot_down > 0.0 and ground_foot != Vector3.ZERO:
		a = a.lerp(hip + ground_foot, smoothstep(0.0, 1.0, foot_down))
	return a


func set_right_shift(shift: Vector3) -> void:
	if shift.distance_to(right_shift) > 0.001:
		right_shift = shift
		version += 1


func set_foot_down(amount: float) -> void:
	var a := clampf(amount, 0.0, 1.0) if ground_foot != Vector3.ZERO else 0.0
	if a < 0.01:
		a = 0.0
	if absf(a - foot_down) > 0.01 or (a == 0.0 and foot_down != 0.0):
		foot_down = a
		version += 1


func set_look_back(amount: float, side: float) -> void:
	var a := clampf(amount, 0.0, 1.0)
	var sd := 1.0 if side >= 0.0 else -1.0
	if absf(a - look_back) > 0.002 or sd != look_side:
		look_back = a
		look_side = sd
		version += 1


## Sets the torso's lean (radians; the driver's view sits an auto driver up, G-1145).
func set_lean(radians: float) -> void:
	if absf(radians - lean) > 0.0005:
		lean = radians
		version += 1


func set_steer(angle: float) -> void:
	if absf(angle - steer) > 0.0005:
		steer = angle
		version += 1


## Puts the seated pose on `r` (call after the clip). Returns the worst miss, metres.
func apply(r: PoseRig) -> float:
	r.reset_to_rest()
	var pelvis := hip + Vector3(0.0, -sink, 0.0)
	r.place_hips(pelvis)
	slide = _pedal_slide(r) if on_pedals and hands_on_grips else 0.0
	var seat_at := pelvis + Vector3(0.0, 0.0, -slide)
	if slide > 0.0:
		r.place_hips(seat_at)
	# Lean: a driver who cannot reach the grips leans further. Riders lean from the hips (the
	# pelvis tips forwards with the torso); someone sitting upright rolls the pelvis back a touch.
	var extra := 0.0
	if hands_on_grips:
		extra = _reach_lean(r)
	var l := lean + extra
	var upright := 1.0 - clampf(l / 0.2, 0.0, 1.0)
	r.bend(PoseRig.HIPS, Vector3.RIGHT, -l * 0.4 + 0.08 * upright)
	r.place_hips(seat_at)
	r.bend(PoseRig.SPINE, Vector3.RIGHT, -l * 0.3)
	r.bend(PoseRig.SPINE1, Vector3.RIGHT, -l * 0.2)
	r.bend(PoseRig.SPINE2, Vector3.RIGHT, -l * 0.1)
	# Eyes on the road: the neck takes back most of the lean, the head turns with the steering.
	r.bend(PoseRig.NECK, Vector3.RIGHT, l * 0.45)
	r.bend(PoseRig.HEAD, Vector3.RIGHT, l * 0.35)
	if hands_on_grips:
		# A rider's shoulders turn with the handlebar (G-1145: at 0.6 rad of bar the near grip came
		# back level with the share auto driver's shoulder, 3-11 cm out of the hand's reach).
		# The head keeps its own small turn into the bend (the shoulders' turn taken back off it).
		var shoulders := clampf(steer * steer_ratio * BAR_SHOULDERS, -0.3, 0.3) if steer_ratio <= 1.0 else 0.0
		if shoulders != 0.0:
			r.bend(PoseRig.SPINE2, Vector3.UP, shoulders)
		r.bend(PoseRig.HEAD, Vector3.UP, clampf(steer * 0.55, -0.35, 0.35) * (1.0 - look_back) - shoulders)
		if look_back > 0.0:
			r.bend(PoseRig.SPINE2, Vector3.UP, look_side * LOOK_SPINE * look_back)
			r.bend(PoseRig.NECK, Vector3.UP, look_side * LOOK_NECK * look_back)
			r.bend(PoseRig.HEAD, Vector3.UP, look_side * LOOK_HEAD * look_back)
	var miss := 0.0
	for side in 2:
		miss = maxf(miss, _leg(r, side))
	for side in 2:
		miss = maxf(miss, _arm(r, side))
	last_miss = miss
	return miss


## How far forwards (metres, at most MAX_SLIDE) the pelvis must go for the ankles to reach the
## pedals, as a short driver slides the seat; 0 when the legs reach (everyone 1.65 m and over).
func _pedal_slide(r: PoseRig) -> float:
	var can := r.leg_length * 0.99
	var need := 0.0
	for side in 2:
		var thigh := r.at(PoseRig.UPLEG[side])
		var to := ankle_target(side) - thigh
		if to.length() <= can:
			continue
		# Move the thigh along -Z by s until |to + (0, 0, s)| = can.
		var b := to.z
		var c := to.length_squared() - can * can
		var disc := b * b - c
		var s_need := MAX_SLIDE if disc < 0.0 else -b - sqrt(disc)
		need = maxf(need, s_need)
	return clampf(need, 0.0, MAX_SLIDE)


## Extra forward lean (radians) so both shoulders come within reach of their grips (both: with the
## wheel turned the far grip is the one out of reach, G-1145).
func _reach_lean(r: PoseRig) -> float:
	var shoulder_up := (r.at(PoseRig.ARM[1]) - r.at(PoseRig.UPLEG[1])).y + 0.05
	var can := r.arm_length * 0.97
	var extra := 0.0
	for side in 2:
		var out := 1.0 if side == 1 else -1.0
		var grip := palm_target(side) - hip + Vector3(0.0, sink, 0.0)
		var a := lean + extra
		var shoulder := Vector3(out * absf(hand.x) * 0.5, shoulder_up * cos(a), -shoulder_up * sin(a))
		# Tip forwards until the distance fits (a few steps of a cheap search).
		var k := 0
		while grip.distance_to(shoulder) > can and k < 12:
			extra += 0.04
			a = lean + extra
			shoulder = Vector3(out * absf(hand.x) * 0.5, shoulder_up * cos(a), -shoulder_up * sin(a))
			k += 1
	return extra


func _leg(r: PoseRig, side: int) -> float:
	var out := 1.0 if side == 1 else -1.0
	var thigh := r.at(PoseRig.UPLEG[side])
	var ankle := ankle_target(side)
	# Knees forwards and up, splayed out on a bike.
	var splay := knees * 0.75
	var pole := thigh + Vector3(out * (0.08 + sin(splay) * 0.6), 0.35, -0.6 * cos(splay))
	var miss := r.reach(PoseRig.UPLEG[side], PoseRig.LEG[side], PoseRig.FOOT[side], ankle, pole)
	# The sole on the footrest: toes forwards, flat, or tipped up onto a pedal.
	var toe_dir := Vector3(out * 0.12, 0.45 if on_pedals else -0.12, -1.0)
	r.aim(PoseRig.FOOT[side], PoseRig.TOE[side], toe_dir.normalized())
	return miss


## Reaches the wrist of `side` for `wrist` (figure frame), elbow towards `pole`; with `lay` the hand
## is laid along the forearm, fingers dipped (resting hands), or with `fingers` and `facing` given
## (figure frame) turned so the fingers point along `fingers` and the palm faces `facing` (holding
## a grip, G-1145). Returns the hand's direction.
func _place_arm(r: PoseRig, side: int, wrist: Vector3, pole: Vector3, lay: bool, fingers: Vector3 = Vector3.ZERO, facing: Vector3 = Vector3.ZERO) -> Vector3:
	r.reach(PoseRig.ARM[side], PoseRig.FOREARM[side], PoseRig.HAND[side], wrist, pole)
	var fore := (r.at(PoseRig.HAND[side]) - r.at(PoseRig.FOREARM[side])).normalized()
	var hand_dir := (fore + Vector3(0, -0.25 if hands_on_grips else -0.5, 0)).normalized()
	if fingers != Vector3.ZERO:
		hand_dir = fingers
	if not lay or r.knuckle[side] < 0:
		return hand_dir
	var kn := r.knuckle[side]
	var hb := r.pose(PoseRig.HAND[side])
	var from := (r.skeleton.get_bone_global_pose(kn).origin - hb.origin).normalized()
	var to := r.axis(hand_dir)
	if facing != Vector3.ZERO and r.fingers[side].size() > 3:
		# The palm's side: where the fingers curl to (curl axis x fingers), skeleton space.
		var curl := (r.skeleton.get_bone_global_pose(r.fingers[side][3]).basis * r.finger_axes[side][3]).normalized()
		var palm_now := curl.cross(from)
		r.set_global_basis(PoseRig.HAND[side], PoseRig._frame(from, palm_now, to, r.axis(facing)) * hb.basis.orthonormalized())
	elif from.dot(to) < 0.99999:
		r.set_global_basis(PoseRig.HAND[side], Basis(PoseRig._arc(from, to)) * hb.basis.orthonormalized())
	return hand_dir


## The line a held grip runs along at `grip` (figure frame): a wheel's rim tangent there, else
## (handlebars, levers) the line from the left grip to the right one.
func grip_axis(side: int, grip: Vector3) -> Vector3:
	if steer_ratio > 1.0:
		var pivot := hip + hub
		var turned := Basis(steer_axis.normalized(), clampf(steer * steer_ratio, -MAX_HAND_TURN, MAX_HAND_TURN)) * steer_axis.normalized()
		var radial := grip - pivot
		var tangent := turned.cross(radial)
		if tangent.length() > 0.001:
			return tangent.normalized()
	var across := palm_target(1) - palm_target(0)
	return across.normalized() if across.length() > 0.001 else Vector3.RIGHT


## How the hand of `side` holds `grip` with the forearm along `fore` (figure frame, wrist minus
## elbow): the knuckles run along the grip's line, the fingers carry on the forearm's way as far as
## that allows (a straight wrist; the first try aimed them across the grip and bent the wrists
## 57-112°), and the palm faces the grip from the side the arm comes from, so the curled fingers
## close round it. [facing, fingers].
func hold_frame(side: int, grip: Vector3, fore: Vector3) -> Array[Vector3]:
	var g := grip_axis(side, grip)
	var along := fore.normalized()
	var fingers := along - g * along.dot(g)
	if fingers.length() < 0.001:
		fingers = Vector3.FORWARD - g * Vector3.FORWARD.dot(g)
	fingers = fingers.normalized()
	# A wrist bends so far: past it (a bus's flat wheel, whose rim runs the way the forearm does) the
	# fingers stay nearer the forearm and the knuckles cross the rim at a slant.
	var bend := along.angle_to(fingers)
	if bend > WRIST_MAX:
		var turn_axis := along.cross(fingers).normalized()
		fingers = along.rotated(turn_axis, WRIST_MAX)
	var facing := fingers.cross(g)
	facing = (facing - fingers * facing.dot(fingers)).normalized()
	# The palm towards the grip: down onto a bar (the arm comes from above), in towards a wheel's
	# hub, never up from under it.
	var want := Vector3.DOWN
	if steer_ratio > 1.0:
		want = (hip + hub - grip).normalized() + Vector3.DOWN * 0.5
	if facing.dot(want) < 0.0:
		facing = -facing
	return [facing, fingers]


## Where the palm (between wrist and knuckles) sits holding `grip` with the forearm along `fore`:
## on the grip's near side, a palm's half thickness off its surface.
func palm_point(side: int, grip: Vector3, fore: Vector3) -> Vector3:
	return grip - hold_frame(side, grip, fore)[0] * (grip_radius + PALM_HALF)


func _arm(r: PoseRig, side: int) -> float:
	var out := 1.0 if side == 1 else -1.0
	var shoulder := r.at(PoseRig.ARM[side])
	var grip := palm_target(side) if hands_on_grips else hip + Vector3(out * hand.x, hand.y, hand.z)
	var facing := Vector3.ZERO
	var fingers := Vector3.ZERO
	var target := grip
	# Elbows down, a little out and back.
	var pole := shoulder + Vector3(out * 0.45, -0.6, 0.35)
	# The palm sits ahead of the wrist along the hand: aim the wrist short of the grip, then
	# turn the hand round the grip (or lay it along the forearm, resting).
	var palm_off := 0.0
	if r.knuckle[side] >= 0:
		palm_off = r.at(PoseRig.HAND[side]).distance_to(r.to_fig * r.skeleton.get_bone_global_pose(r.knuckle[side]).origin) * 0.6
	# Reach for the wrist, turn the hand, then move the wrist by what the palm still misses and
	# solve again, keeping the best (G-1145: two passes left the palms 1.6-3 cm off a turned wheel;
	# past the arm's reach the misses stop shrinking).
	var hand_dir := _place_arm(r, side, target, pole, false)
	if hands_on_grips:
		var frame := hold_frame(side, grip, r.at(PoseRig.HAND[side]) - r.at(PoseRig.FOREARM[side]))
		facing = frame[0]
		fingers = frame[1]
		target = grip - facing * (grip_radius + PALM_HALF)
		hand_dir = fingers
	var wrist := target - hand_dir * palm_off
	var best_wrist := wrist
	var best := INF
	for pass_i in ARM_PASSES:
		_place_arm(r, side, wrist, pole, true, fingers, facing)
		var miss := target - r.palm(side)
		if miss.length() < best:
			best = miss.length()
			best_wrist = wrist
		if miss.length() < ARM_CLOSE or not hands_on_grips:
			break
		wrist += miss
		# The forearm moved: the hold follows it (the wrist stays straight).
		var frame := hold_frame(side, grip, r.at(PoseRig.HAND[side]) - r.at(PoseRig.FOREARM[side]))
		var moved := grip - frame[0] * (grip_radius + PALM_HALF)
		wrist += moved - target
		target = moved
		facing = frame[0]
		fingers = frame[1]
	if best_wrist != wrist:
		_place_arm(r, side, best_wrist, pole, true, fingers, facing)
	# Fingers round the grip; resting on the thighs, only relaxed.
	r.curl_fingers(side, GRIP_CURL if hands_on_grips else 0.25)
	return r.palm(side).distance_to(target)
