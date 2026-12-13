class_name BoardTuck
extends RefCounted
## The rider sitting down into a vehicle: the blend from standing to the seated pose took the feet in
## a straight line through the sill, the floor or the saddle, and the arms through the pillar. The legs
## come up and over one after the other and the arms stay in front of the chest, then both go to their
## places.

const FOOT_UP := 0.18
const FOOT_BACK := 0.3
## Astride: the far leg goes over the saddle, behind the rider.
const OVER_UP := 0.55
const OVER_BACK := 0.4


## `u`: 0 standing to 1 seated; `side`: the side the rider gets in from (+1 right); `arms` 0 to 1: how
## far the arms are held in; `back`: the vehicle's way back, in the figure's frame.
static func apply(rig: PoseRig, u: float, side: int, astride: bool, arms: float, back: Vector3) -> void:
	if arms > 0.001 and not astride:
		_arms_in(rig, arms)
	if u <= 0.0 or u >= 1.0:
		return
	var far := 0 if side > 0 else 1
	for s in 2:
		var w := sin(PI * clampf(u * 1.25 if s == far else (u - 0.15) / 0.85, 0.0, 1.0))
		if w <= 0.001:
			continue
		var foot := rig.at(PoseRig.FOOT[s])
		var knee := rig.at(PoseRig.LEG[s])
		var lift := Vector3.UP * FOOT_UP + back * FOOT_BACK
		if astride:
			lift = Vector3.UP * OVER_UP + back * OVER_BACK if s == far else Vector3.ZERO
		rig.reach(PoseRig.UPLEG[s], PoseRig.LEG[s], PoseRig.FOOT[s], foot + lift * w, knee + Vector3(0.0, 0.4, -0.4))


static func _arms_in(rig: PoseRig, a: float) -> void:
	var chest := rig.at(PoseRig.SPINE2)
	for s in 2:
		var own := -1.0 if s == 0 else 1.0
		var hand := rig.at(PoseRig.HAND[s]).lerp(chest + Vector3(own * 0.12, -0.18, -0.3), a)
		rig.reach(PoseRig.ARM[s], PoseRig.FOREARM[s], PoseRig.HAND[s], hand, chest + Vector3(own * 0.3, -0.6, -0.1))
