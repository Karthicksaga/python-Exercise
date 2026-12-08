class_name BoardClips
extends RefCounted
## Getting into and out of a car through its door on the owner's motion-capture clips (decision
## G-1370; `MoveClips` in the player module plays them): the clip windows as plain numbers for
## `Boarding`, so the door opens and shuts in time with the hand that pulls it, the body moves along
## the clip's own path from the door to the seat, and the seat pose takes over as the clip sits.
##
## Times are seconds of the clip (measured from the raw clips' hips and feet, `bake_mixamo_moves.py`
## prints the hips path, and judged frame by frame on the contact sheets of
## `tests/tools/move_clip_shots.gd`). The `_r` clips go in by a door on the vehicle's right (the
## Indian driver's door), the `_l` ones by a door on its left; their times are the same.
##
## Suggestion 2026-12-07 (enter/exit), option A: "quick by default, full the first time": the full
## version plays the clip from the hand on the handle, the quick one from the door already swinging,
## faster. A model whose doors cannot move (no door nodes) skips the door's part.

## The clip, the window of it played and its rate; the door's opening and closing windows (x < 0:
## none in the window); the sit window (getting in: standing to seated; getting out: seated to
## standing); the hips path as (clip seconds, share of the way from the door to the seat).
class Plan:
	extends RefCounted
	var clip: StringName = &""
	var start: float = 0.0
	var end: float = 0.0
	var rate: float = 1.0
	var door_open := Vector2(-1.0, -1.0)
	var door_close := Vector2(-1.0, -1.0)
	var sit := Vector2.ZERO
	var path := PackedVector2Array()
	## Getting in: the body turn at the start (radians, + left of the vehicle's heading) while the
	## node faces the seat: the clip turns from the door to the seat by itself.
	var turn: float = 0.0
	## A stretch of the clip played `hurry.z` times faster still (clip seconds `hurry.x`-`hurry.y`;
	## x < 0: none): getting out, the seated part where only the near leg moves, hidden by the door.
	var hurry := Vector3(-1.0, -1.0, 1.0)

	## Seconds the window takes at its rate.
	func duration() -> float:
		return seconds(start, end)

	## Game seconds the clip takes from clip time `a` to `b` (b >= a) at its rate and the hurry.
	func seconds(a: float, b: float) -> float:
		var r := maxf(0.05, rate)
		var span := maxf(0.0, b - a)
		if hurry.x < 0.0 or hurry.z <= 1.0:
			return span / r
		var fast := maxf(0.0, minf(b, hurry.y) - maxf(a, hurry.x))
		return (span - fast) / r + fast / (r * hurry.z)

	## Clip time after `s` game seconds from the start of the window (the inverse of `seconds`).
	func clip_at(s: float) -> float:
		var r := maxf(0.05, rate)
		var t := start
		var left := maxf(0.0, s)
		if hurry.x >= 0.0 and hurry.z > 1.0:
			if t < hurry.x:
				var before := minf(left, (hurry.x - t) / r)
				t += before * r
				left -= before
			if left > 0.0 and t >= hurry.x and t < hurry.y:
				var inside := minf(left, (hurry.y - t) / (r * hurry.z))
				t += inside * r * hurry.z
				left -= inside
		return minf(end, t + left * r)

	## Share of the way along the clip's hips path at clip time `t` (0 at the door, 1 at the seat).
	func share(t: float) -> float:
		if path.is_empty():
			return clampf(inverse_lerp(start, end, t), 0.0, 1.0)
		if t <= path[0].x:
			return path[0].y
		for i in range(1, path.size()):
			if t <= path[i].x:
				var a := path[i - 1]
				var b := path[i]
				return lerpf(a.y, b.y, (t - a.x) / maxf(1e-4, b.x - a.x))
		return path[path.size() - 1].y

	## How far the door is open at clip time `t`, 0 shut to 1 open (eased).
	func door(t: float) -> float:
		if door_open.x < 0.0 and door_close.x < 0.0:
			return 0.0
		var opened := 1.0
		if door_open.x >= 0.0:
			opened = Boarding.ease_in_out(inverse_lerp(door_open.x, door_open.y, t))
		if door_close.x >= 0.0 and t > door_close.x:
			opened = minf(opened, 1.0 - Boarding.ease_in_out(inverse_lerp(door_close.x, door_close.y, t)))
		return clampf(opened, 0.0, 1.0)

	## 0 standing to 1 seated at clip time `t` (getting out runs it backwards).
	func seated(t: float, getting_in: bool) -> float:
		var u := smoothstep(sit.x, sit.y, t)
		return u if getting_in else 1.0 - u


## Getting in (hips path of the raw clip, 7 Dec 2026: the body walks up to the door for its first
## 0.9 s, then steps in, sits by 3.2 s and draws the far leg in by 4.7 s).
const ENTER_PATH := [
	Vector2(0.9, 0.0), Vector2(1.33, 0.08), Vector2(1.6, 0.12), Vector2(1.87, 0.17),
	Vector2(2.13, 0.33), Vector2(2.4, 0.51), Vector2(2.67, 0.69), Vector2(2.8, 0.78),
	Vector2(3.2, 0.99), Vector2(3.5, 1.0),
]
const ENTER_DOOR_OPEN := Vector2(0.95, 1.6)
const ENTER_DOOR_CLOSE := Vector2(4.75, 5.25)
const ENTER_SIT := Vector2(2.35, 3.3)
const ENTER_FULL := Vector3(0.9, 5.35, 1.3)
const ENTER_QUICK := Vector3(1.25, 5.25, 2.3)
## No door that moves: from the step in to seated.
const ENTER_NO_DOOR := Vector3(1.7, 3.6, 1.6)

## Getting out (seated at 0 s; the near leg swings out from 0.4 s, the body stands outside the door
## by 2.8 s and has stepped clear by 3.4 s).
const EXIT_PATH := [
	Vector2(0.4, 0.0), Vector2(1.47, 0.05), Vector2(1.87, 0.1), Vector2(2.13, 0.2), Vector2(2.4, 0.38),
	Vector2(2.67, 0.62), Vector2(2.93, 0.86), Vector2(3.2, 1.0),
]
const EXIT_DOOR_OPEN := Vector2(0.3, 1.1)
const EXIT_SIT := Vector2(0.45, 2.75)
const EXIT_FULL := Vector3(0.15, 3.3, 1.3)
const EXIT_QUICK := Vector3(0.35, 3.25, 2.2)
const EXIT_NO_DOOR := Vector3(1.2, 3.25, 1.6)
## The full exit plays the seated part (the near leg swings out, the body moves less than a fifth of
## the way to the door, mostly behind the opening door) twice as fast: watched from outside, nobody
## was visible for 1.35 s after the door opened (contact sheet, 7 Dec).
const EXIT_HURRY := Vector3(0.45, 2.1, 2.0)


## The clip for getting in (`enter`) or out by a door on `side` (+1 right, -1 left).
static func clip_name(getting_in: bool, side: int) -> StringName:
	var base := "car_enter" if getting_in else "car_exit"
	return StringName(base + ("_r" if side >= 0 else "_l"))


## The plan for getting in by the door on `side`: `full` the first time, `doors` false for a model
## whose doors cannot move.
static func enter(side: int, full: bool, doors: bool = true) -> Plan:
	var p := Plan.new()
	p.clip = clip_name(true, side)
	var w: Vector3 = ENTER_NO_DOOR if not doors else (ENTER_FULL if full else ENTER_QUICK)
	p.start = w.x
	p.end = w.y
	p.rate = w.z
	if doors:
		p.door_open = ENTER_DOOR_OPEN
		p.door_close = ENTER_DOOR_CLOSE
	p.sit = ENTER_SIT
	for v: Vector2 in ENTER_PATH:
		p.path.append(v)
	# The clip faces the door at first and turns to the seat (left through a right door).
	p.turn = PI / 2.0 if side >= 0 else -PI / 2.0
	return p


## The plan for getting out by the door on `side`.
static func exit(side: int, full: bool, doors: bool = true) -> Plan:
	var p := Plan.new()
	p.clip = clip_name(false, side)
	var w: Vector3 = EXIT_NO_DOOR if not doors else (EXIT_FULL if full else EXIT_QUICK)
	p.start = w.x
	p.end = w.y
	p.rate = w.z
	if full:
		p.hurry = EXIT_HURRY
	if doors:
		p.door_open = EXIT_DOOR_OPEN
	p.sit = EXIT_SIT
	for v: Vector2 in EXIT_PATH:
		p.path.append(v)
	return p
