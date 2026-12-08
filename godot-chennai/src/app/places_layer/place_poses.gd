class_name PlacePoses
extends RefCounted
## What the people of a place do with their hands (G-554): sipping tea from a glass, eating from a
## plate on the table, eating standing from a paper plate, a hand moving while talking seated.
## Applied on a figure's `PoseRig` after its clip (and after the seat pose), with the two-bone arm
## solver, so the hand really reaches the mouth and the plate. Every target is a point of the
## figure's frame, so a call that repeats on a held pose changes nothing (figures far away hold
## their pose between clip updates).

## Seconds of one sip (rest, lift, hold, lower) and one mouthful.
const SIP := 7.0
const BITE := 4.2


## 0 at rest to 1 at the mouth, for time `t` in a cycle of `cycle` seconds: most of the cycle at
## rest, a lift, a short hold, the hand down again.
static func lift(t: float, cycle: float) -> float:
	var u := fposmod(t, cycle) / cycle
	if u < 0.5:
		return 0.0
	if u < 0.66:
		return smoothstep(0.5, 0.66, u)
	if u < 0.82:
		return 1.0
	return 1.0 - smoothstep(0.82, 1.0, u)


## The mouth in the figure frame (in front of and a little above the head joint).
static func mouth(r: PoseRig) -> Vector3:
	return r.at(PoseRig.HEAD) + Vector3(0.0, 0.065, -0.115)


## The midpoint of the hip joints in the figure frame.
static func hips(r: PoseRig) -> Vector3:
	return (r.at(PoseRig.UPLEG[0]) + r.at(PoseRig.UPLEG[1])) * 0.5


## A glass in the right hand, held in front of the chest and lifted to the mouth.
static func drink(r: PoseRig, t: float) -> void:
	var rest := hips(r) + Vector3(0.19, 0.3, -0.26)
	var target := rest.lerp(mouth(r) + Vector3(0.035, -0.045, -0.035), lift(t, SIP))
	HandReach.place_palm(r, 1, target, Vector3(0.7, -0.5, 0.15), Vector3(-0.35, 0.75, -0.55))
	r.curl_fingers(1, 0.75)


## Eating at a table: the right hand between the plate and the mouth, the left on the table's edge.
static func eat(r: PoseRig, t: float) -> void:
	var h := hips(r)
	var plate := h + Vector3(0.1, 0.25, -0.37)
	var target := plate.lerp(mouth(r) + Vector3(0.02, -0.04, -0.02), lift(t, BITE))
	HandReach.place_palm(r, 1, target, Vector3(0.7, -0.4, 0.2), Vector3(-0.3, 0.45, -0.8))
	HandReach.place_palm(r, 0, h + Vector3(-0.2, 0.21, -0.3), Vector3(-0.7, -0.4, 0.2), Vector3(0.35, 0.1, -0.9))
	r.curl_fingers(1, 0.5)


## Eating on the feet: a paper plate on the left palm at the chest, the right hand to the mouth.
static func eat_standing(r: PoseRig, t: float) -> void:
	var h := hips(r)
	var plate := h + Vector3(-0.1, 0.28, -0.27)
	HandReach.place_palm(r, 0, plate, Vector3(-0.7, -0.5, 0.15), Vector3(0.55, 0.1, -0.8))
	var target := (plate + Vector3(0.14, 0.06, 0.0)).lerp(mouth(r) + Vector3(0.02, -0.04, -0.02), lift(t, BITE))
	HandReach.place_palm(r, 1, target, Vector3(0.7, -0.4, 0.2), Vector3(-0.35, 0.5, -0.75))
	r.curl_fingers(1, 0.5)


## Talking while seated: the right hand off the thigh, moving a little with the words.
static func gesture(r: PoseRig, t: float) -> void:
	var h := hips(r)
	var sway := sin(t * 2.3) * 0.04 + sin(t * 3.7 + 1.0) * 0.025
	HandReach.place_palm(r, 1, h + Vector3(0.2 + sway, 0.2 + absf(sway) * 1.5, -0.32), Vector3(0.7, -0.5, 0.1), Vector3(-0.2, 0.3, -0.9))


## Hands raised briefly (a carjacked driver who gives up, not fought for: Carjack's own design,
## "hands up, climbs out, backs away"): both palms up near the shoulders, rising over `t`'s first
## 0.3 s and held.
static func hands_up(r: PoseRig, t: float) -> void:
	var h := hips(r)
	var lift := clampf(t / 0.3, 0.0, 1.0)
	for side in 2:
		var out := 1.0 if side == 1 else -1.0
		var target := h + Vector3(out * 0.22, 0.08 + 0.55 * lift, -0.05)
		HandReach.place_palm(r, side, target, Vector3(out * 0.7, -0.3, 0.2), Vector3(-out * 0.3, 0.6, -0.4))
		r.curl_fingers(side, 0.15)
