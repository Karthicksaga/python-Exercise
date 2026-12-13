class_name PullDoorway
extends RefCounted
## The opening a driver is dragged out through (the pull of a carjack, `PullOut`), so nothing of him goes
## through the bodywork: the recording had no car around it, and its path took him out through the pillar
## behind the door, his shins through the dashboard and, from a high cab, his hips through the sill.
## Measured on the vehicle's own door leaf; in the seated driver's frame (x right, y up, z back).

## Standing room left inside the opening's outline, metres.
const FROM_FRONT := 0.3
const FROM_PILLAR := 0.45
const OVER_SILL := 0.24
const UNDER_ROOF := 0.35
## An auto has no leaf: its open side, about the driver's hips.
const AUTO_OPENING := AABB(Vector3(0.0, -0.35, -0.6), Vector3(0.0, 1.0, 0.95))

var side := 1.0
## The door plane, how far out from the middle (along `side`), and the opening's outline on it.
var plane := 0.8
var front := -0.8
var back := 0.3
var sill := 0.3
var top := 1.4
## Astride a two-wheeler: no opening, his far leg comes over the saddle. An auto's open side has no sill.
var astride := false
var open_side := false
## A bus: its floor and how far in from the door plane the entrance steps reach (NAN: no floor to mind).
var floor_y := NAN
const STEPS := 0.4
const STEPS_FALL := 0.6
## Where his hips were, seated.
var start := Vector3.ZERO
## Where his ankles rested as he sat.
var ankles: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]


## The opening of `v` on `pull_side` for the driver figure `driver` (seated still), or null when there is
## none to mind (a two-wheeler).
static func of(v: Vehicle, driver: Node3D, rig: PoseRig, pull_side: int) -> PullDoorway:
	if v.model == null:
		return null
	var d := PullDoorway.new()
	d.side = float(pull_side)
	d.astride = v.type.leans
	for s in 2:
		d.ankles[s] = rig.at(PoseRig.FOOT[s])
	var hips := (rig.at(PoseRig.UPLEG[0]) + rig.at(PoseRig.UPLEG[1])) * 0.5
	d.start = hips
	if d.astride:
		return d
	var box := v.model.door_box(0)
	if v.type.entry.door == "folding" and v.model.has_doors():
		# The two leaves of a bus's door are one opening.
		var other := v.model.door_box(1)
		if other.size != Vector3.ZERO and absf(other.get_center().z - box.get_center().z) < 1.2:
			box = box.merge(other)
	if box.size == Vector3.ZERO:
		if v.type.entry.door != "none":
			return null
		box = AABB(AUTO_OPENING.position + hips, AUTO_OPENING.size)
		var wide := v.type.spec.half_extents.x
		var middle := driver.global_transform.affine_inverse() * v.global_position
		d.plane = wide + d.side * middle.x
	else:
		var to_me := driver.global_transform.affine_inverse() * v.model.global_transform
		box = to_me * box
		d.plane = maxf(box.end.x * d.side, box.position.x * d.side)
	d.front = box.position.z
	d.back = box.end.z
	d.sill = box.position.y
	d.top = box.end.y
	d.open_side = v.type.entry.door == "none"
	if not v.type.entry.aisle.is_empty():
		var aisle := v.type.entry.aisle
		d.floor_y = (driver.global_transform.affine_inverse() * (v.global_transform * aisle[aisle.size() - 1])).y
	return d


## How far the hips are out past the door plane (negative: inside).
func out(hips: Vector3) -> float:
	return hips.x * side - plane


## The floor or step under a point `o` out past the door plane.
func ground_at(o: float) -> float:
	return floor_y - STEPS_FALL * clampf((o + STEPS) / STEPS, 0.0, 1.0)


## The hips at clip time `t` kept inside the opening's outline while they cross it (a rider astride:
## lifted off the saddle first), and let go for the throw.
func keep(hips: Vector3, t: float) -> Vector3:
	if astride:
		var gone := absf(hips.x - start.x)
		return hips + Vector3(0.0, OVER_SADDLE * smoothstep(0.02, 0.25, gone) * (1.0 - smoothstep(0.45, 0.85, gone)), 0.0)
	var o := out(hips)
	var near := smoothstep(minf(-0.3, out(start) * 0.9), -0.15, o) * (1.0 - smoothstep(0.25, 0.6, o)) * (1.0 - smoothstep(PullOut.THROW_AT, PullOut.LANDED_AT - 0.15, t))
	if near <= 0.0:
		return hips
	var mid := (front + back) * 0.5
	var z := clampf(hips.z, minf(front + FROM_FRONT, mid), maxf(back - FROM_PILLAR, mid))
	var low := sill + OVER_SILL
	var y := clampf(hips.y, low, maxf(low, top - UNDER_ROOF)) if not open_side else hips.y
	var held := hips.lerp(Vector3(hips.x, y, z), near)
	if not is_nan(floor_y):
		held.y += maxf(0.0, ground_at(o) + 0.55 - held.y) * (1.0 - smoothstep(-0.1, 0.35, o))
	return held


## His legs come out after him through the same opening, and the far arm is held in, until he is clear.
func tuck(rig: PoseRig, hips: Vector3, t: float) -> void:
	if t >= PullOut.LANDED_AT - 0.1:
		return
	if astride:
		var loose := smoothstep(0.35, 0.75, absf(hips.x - start.x))
		var lift := smoothstep(PullOut.ASTRIDE_FROM, PullOut.ASTRIDE_FROM + 0.2, t)
		for s in 2:
			var own := -1.0 if s == 0 else 1.0
			var up := hips + Vector3(own * 0.36, -0.14, 0.2)
			var to := ankles[s].lerp(up, lift).lerp(rig.at(PoseRig.FOOT[s]), loose)
			rig.reach(PoseRig.UPLEG[s], PoseRig.LEG[s], PoseRig.FOOT[s], to, rig.at(PoseRig.UPLEG[s]) + Vector3(own * 0.7, 0.4, -0.5))
		return
	var o := out(hips)
	if o > 0.75:
		return
	var leave := smoothstep(out(start), 0.05, o)
	var free := maxf(smoothstep(0.2, 0.75, o), smoothstep(PullOut.THROW_AT, PullOut.LANDED_AT - 0.1, t))
	var inside := Vector3(side * (plane - 0.3), sill + 0.16, clampf(hips.z - 0.15, front + 0.15, maxf(front + 0.15, back - 0.2)))
	for s in 2:
		var clip := rig.at(PoseRig.FOOT[s])
		var target := ankles[s].lerp(inside + Vector3(0.0, 0.0, 0.05 if s == 0 else -0.05), leave)
		# A long way to the door (a bus): carried along, not left behind.
		var off := target - hips
		if out(start) < -1.0:
			target = hips + (off if off.length() < 0.5 else off.normalized() * 0.5).lerp(Vector3(0.0, -0.42, -0.06), smoothstep(-1.6, -0.7, o))
		var to := target.lerp(clip, free)
		if not is_nan(floor_y) and out(to) < 0.05:
			to.y = maxf(to.y, ground_at(out(to)) + 0.13)
		rig.reach(PoseRig.UPLEG[s], PoseRig.LEG[s], PoseRig.FOOT[s], to, rig.at(PoseRig.UPLEG[s]) + Vector3(0.0, 0.7, -0.6))
	var far := 0 if side > 0.0 else 1
	var chest := rig.at(PoseRig.SPINE2)
	var hand := rig.at(PoseRig.HAND[far]).lerp(chest + Vector3(side * 0.12, -0.12, -0.22), 1.0 - smoothstep(0.1, 0.5, o))
	rig.reach(PoseRig.ARM[far], PoseRig.FOREARM[far], PoseRig.HAND[far], hand, chest + Vector3(-side * 0.2, -0.5, -0.2))


## A rider's hips come this much higher to clear the saddle, metres.
const OVER_SADDLE := 0.16
