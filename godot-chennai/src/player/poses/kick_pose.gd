class_name KickPose
extends RefCounted
## A front kick and a low kick (decision J1/4A, "Madras 24/7 Hijack & Reverse", the carjack
## street fight): the kicking leg reaches a target in front of the body with the same two-bone
## solver `StrikePose` uses for a punch (`PoseRig.reach` on the thigh/shin/foot), the body leans
## back for balance and turns a little into the kick, the standing leg stays planted. Procedural
## on the shared `PoseRig`, no new animation clips (CombatFigure.play_kick).
##
## Timing mirrors `CarjackFight`'s own `WINDUP`/`TOTAL` for the same move, so the rules' hit frame
## and the pose's leg-out frame agree.

const KEY_NAMES: Dictionary[StringName, Array] = {
	&"front_kick": [&"clip", &"chamber", &"out", &"out", &"clip"],
	&"low_kick": [&"clip", &"chamber", &"out", &"out", &"clip"],
}
## (share of wind-up, share of recovery) per key, as `StrikePose`.
const KEY_TIMES: Array = [Vector2(0, 0), Vector2(0.5, 0), Vector2(1, 0), Vector2(1, 0.3), Vector2(1, 1)]

## Chamber (knee raised) and the kick's reach, in leg lengths from the hip: forward, height, and
## how far out to the side (a hint, mostly zero). A front kick reaches further and higher than a
## low kick, which sweeps at shin height.
const KEY_PARAMS: Dictionary[StringName, Dictionary] = {
	&"front_kick": {"chamber": Vector3(0.25, -0.25, 0.1), "out": Vector3(0.78, 0.05, 0.05)},
	&"low_kick": {"chamber": Vector3(0.2, -0.35, 0.15), "out": Vector3(0.55, -0.35, 0.15)},
}
## The body leans back and turns away from the kicking leg by this much at full extension (radians).
const LEAN := 0.3
const TWIST := 0.2

var kind: StringName = &"front_kick"
## Which leg kicks: 0 left, 1 right.
var side: int = 1
var windup: float = 0.22
var recover: float = 0.38
var t: float = 0.0
var active: bool = false
var hit_fired: bool = false
var point: Vector3 = Vector3.ZERO

var _bound: PoseRig = null
var _clip: Array[Quaternion] = []
var _touch: PackedInt32Array = PackedInt32Array()


func start(new_kind: StringName, new_side: int, new_windup: float, new_recover: float) -> void:
	kind = new_kind if KEY_NAMES.has(new_kind) else &"front_kick"
	side = clampi(new_side, 0, 1)
	windup = new_windup
	recover = new_recover
	t = 0.0
	hit_fired = false
	active = true


func cancel() -> void:
	active = false


static func is_kind(k: StringName) -> bool:
	return KEY_NAMES.has(k)


func _bind(r: PoseRig) -> void:
	if _bound == r:
		return
	_bound = r
	_clip.resize(r.index.size())
	_touch = PackedInt32Array([PoseRig.SPINE, PoseRig.SPINE1, PoseRig.SPINE2])
	for s in 2:
		_touch.append(PoseRig.UPLEG[s])
		_touch.append(PoseRig.LEG[s])
		_touch.append(PoseRig.FOOT[s])


## Advances by `dt`; with `show` lays the pose on `r`. True on the step the hit frame is reached.
func step(r: PoseRig, dt: float, show: bool) -> bool:
	if not active:
		return false
	t += dt
	var fired := false
	if not hit_fired and t >= windup:
		hit_fired = true
		fired = true
	if t >= windup + recover:
		active = false
		return fired
	if show and r != null:
		_pose(r)
	return fired


static func _smooth(x: float) -> float:
	return x * x * (3.0 - 2.0 * x)


func _amount_and_keys(out_from: Array, out_to: Array) -> float:
	var names: Array = KEY_NAMES[kind]
	var n := names.size()
	var last: Vector2 = KEY_TIMES[n - 1]
	if t < 0.0 or t >= last.x * windup + last.y * recover:
		return -1.0
	for i in range(1, n):
		var a: Vector2 = KEY_TIMES[i - 1]
		var b: Vector2 = KEY_TIMES[i]
		var start := a.x * windup + a.y * recover
		var end := b.x * windup + b.y * recover
		if t >= end:
			continue
		var x := (t - start) / (end - start) if end > start else 1.0
		var striking := b.x == 1.0 and b.y == 0.0
		out_from[0] = names[i - 1]
		out_to[0] = names[i]
		return x * x if striking else _smooth(x)
	return -1.0


func _key_point(key: StringName) -> Vector3:
	if key == &"clip":
		return Vector3.ZERO
	var p: Dictionary = KEY_PARAMS[kind]
	return p.get(key, Vector3.ZERO)


func _pose(r: PoseRig) -> void:
	var from_key := [&"clip"]
	var to_key := [&"clip"]
	var amount := _amount_and_keys(from_key, to_key)
	if amount < 0.0:
		return
	_bind(r)
	var wa := 0.0 if from_key[0] == &"clip" else 1.0
	var wb := 0.0 if to_key[0] == &"clip" else 1.0
	var w := lerpf(wa, wb, amount)
	if w <= 0.0001:
		return
	var pa := _key_point(from_key[0])
	var pb := _key_point(to_key[0])
	var local := pa.lerp(pb, amount) if from_key[0] != &"clip" and to_key[0] != &"clip" else (pb if from_key[0] == &"clip" else pa)
	r.capture(_clip)
	var s := side
	var sgn := 1.0 if s == 1 else -1.0
	var big := r.leg_length
	var hip := r.at(PoseRig.UPLEG[s])
	# Forward is -Z in the figure frame; the leg reaches out and up from the hip.
	var target := hip + Vector3(-sgn * local.z * big, local.y * big, -local.x * big)
	var pole := hip + Vector3(sgn * 0.3, -0.2, -0.3)
	r.reach(PoseRig.UPLEG[s], PoseRig.LEG[s], PoseRig.FOOT[s], target, pole)
	point = r.at(PoseRig.FOOT[s])
	# The body leans back and twists away from the kicking leg; arms come up for balance/guard.
	var lean := -LEAN * w
	var twist := -TWIST * sgn * w
	r.bend(PoseRig.SPINE, Vector3.RIGHT, lean * 0.3)
	r.bend(PoseRig.SPINE1, Vector3.RIGHT, lean * 0.4)
	r.bend(PoseRig.SPINE2, Vector3.RIGHT, lean * 0.3)
	r.bend(PoseRig.SPINE1, Vector3.UP, twist)
	for k in _touch:
		var b := r.index[k]
		var sk := r.skeleton
		sk.set_bone_pose_rotation(b, _clip[k].slerp(sk.get_bone_pose_rotation(b), w))
