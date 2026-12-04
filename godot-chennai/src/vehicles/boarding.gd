class_name Boarding
extends RefCounted
## Getting in and out of a vehicle as a timed sequence instead of a switch (decision G-77; a port
## of the Three.js `Boarding.ts`, with the carjacking `pull` phase of TD-30). Getting in: walk to
## the door, open it, (pull the driver out,) climb in and sit down, pull it shut. Getting out:
## open the door, stand up and step out; the player walks away while the door swings shut.
## Vehicles without a door (auto, motorbike) skip the door steps.
##
## Pure numbers, no scene: `Driving` turns `walk`, `aisle`, `seated` and `door` into the rider's
## place and pose and the door's angle. Durations are estimates, tuned by eye in the Three.js game.

const BOARD_WALK_SPEED := 1.4
## The walk to the door is walked, not skated: at `BOARD_WALK_SPEED` up to `BRISK_TIME` seconds,
## a longer way round hurried up to a jog (`BOARD_JOG_SPEED`), never longer than `APPROACH_LIMIT`
## (a guard; the reach of the Get-in button keeps real walks well under it). The old fixed 1.5 s cap
## sent a 5 m walk round the bonnet past at 3.5 m/s in the walk cycle (the owner's report, 4 Dec 2026).
const BOARD_JOG_SPEED := 3.0
const BRISK_TIME := 2.0
const APPROACH_LIMIT := 4.0
## A walk leg keeps this far off the body (metres) when it can; corners are `margin` out.
const PASS_PAD := 0.3
## The driver's own door wins unless the other one is this much (metres of walk) nearer.
const PREFER_OWN := 0.3
## Standing room outside the body at the door (metres beyond the half width): the capsule clear of
## the side when it turns solid again (G-361's one-step wait), and of the door when it walks in.
const DOOR_ROOM := 0.5
const DOOR_OPEN_TIME := 0.5
const SIT_TIME := 0.7
const SWING_TIME := 0.8
const DOOR_CLOSE_TIME := 0.4
## The door-grab and yank alone: `Carjacking` plays the driver's reaction (the struggle and the
## pull out towards the player) after it, with Boarding paused (below), not as a longer phase here.
const PULL_TIME := 0.5
const AISLE_LIMIT := 1.2

## "in" or "out".
var direction: String = "in"
var entry: VehicleType.Entry
## Time stands still while true (`Carjacking`'s struggle and out beats run between the yank and the
## climb-in, on their own timers).
var paused: bool = false
## The pace of the walk to the door, m/s (`approach_speed` of its length; 0 getting out).
var approach_pace: float = 0.0
var _phases: Array[StringName] = []
var _durations: PackedFloat32Array = []
var _total := 0.0
var _time := 0.0
var _index := 0
var _started := false


## @param approach length of the walk to the entry point, metres (getting in)
## @param aisle length of the walk along the floor inside, metres (0 when there is none)
## @param pull getting in: someone is at the wheel and is pulled out first
func _init(dir: String, vehicle_entry: VehicleType.Entry, approach: float = 0.0, aisle: float = 0.0, pull: bool = false) -> void:
	direction = dir
	entry = vehicle_entry
	var door := entry.door != "none"
	var sit := SWING_TIME if entry.style == "swing" else SIT_TIME
	var climb := minf(AISLE_LIMIT, aisle / BOARD_WALK_SPEED) if aisle > 0.0 else 0.0
	if dir == "in":
		var length := maxf(0.0, approach)
		approach_pace = approach_speed(length)
		_push(&"approach", minf(APPROACH_LIMIT, length / approach_pace))
		if door:
			_push(&"open", DOOR_OPEN_TIME)
		if pull:
			_push(&"pull", PULL_TIME)
		_push(&"climb", climb)
		_push(&"sit", sit)
		if door:
			_push(&"close", DOOR_CLOSE_TIME)
	else:
		if door:
			_push(&"open", DOOR_OPEN_TIME)
		_push(&"stand", sit)
		_push(&"out", climb)
		if door:
			_push(&"close", DOOR_CLOSE_TIME)
	for d in _durations:
		_total += d


func _push(phase: StringName, duration: float) -> void:
	if duration > 0.0:
		_phases.append(phase)
		_durations.append(duration)


## Seconds the whole sequence takes.
func duration() -> float:
	return _total


func duration_of(phase: StringName) -> float:
	var i := _phases.find(phase)
	return _durations[i] if i >= 0 else 0.0


func phase() -> StringName:
	return _phases[_index] if _index < _phases.size() else &"done"


func done() -> bool:
	return _index >= _phases.size()


## Share of the whole sequence gone, 0 to 1.
func progress() -> float:
	if _total <= 0.0:
		return 1.0
	var before := 0.0
	for i in mini(_index, _phases.size()):
		before += _durations[i]
	return minf(1.0, (before + _time) / _total)


## How far into the current phase, 0 to 1 (linear).
func phase_progress() -> float:
	if done():
		return 1.0
	return minf(1.0, _time / _durations[_index])


## Getting out: true once the rider stands outside with control back (the door may still close).
func is_free() -> bool:
	if direction == "in":
		return false
	var p := phase()
	return p == &"close" or p == &"done"


## How far the door is open, 0 shut to 1 fully open (eased); always 0 without a door.
func door() -> float:
	if entry.door == "none":
		return 0.0
	var p := phase_progress()
	match phase():
		&"approach", &"done":
			return 0.0
		&"open":
			return ease_in_out(p)
		&"close":
			return 1.0 - ease_in_out(p)
	return 1.0


## Share of the walk to the entry point done (1 once there; never walked getting out).
func walk() -> float:
	if direction == "out":
		return 1.0
	return phase_progress() if phase() == &"approach" else 1.0


## Share of the walk along the floor inside, from the door (0) to the last standing point (1).
func aisle() -> float:
	var p := phase()
	if direction == "in":
		if p in [&"approach", &"open", &"pull"]:
			return 0.0
		return phase_progress() if p == &"climb" else 1.0
	if p == &"open" or p == &"stand":
		return 1.0
	return 1.0 - phase_progress() if p == &"out" else 0.0


## From standing (0) to seated (1), linear.
func seated() -> float:
	var p := phase()
	if direction == "in":
		if p == &"sit":
			return phase_progress()
		return 1.0 if p == &"close" or p == &"done" else 0.0
	if p == &"open":
		return 1.0
	return 1.0 - phase_progress() if p == &"stand" else 0.0


## Advance by `dt` seconds; returns what happened, in order: &"door_opening", &"pulled",
## &"seated", &"shut", &"free", &"done".
func step(dt: float) -> Array[StringName]:
	var events: Array[StringName] = []
	if done() or paused:
		return events
	if not _started and phase() == &"open":
		events.append(&"door_opening")
	_started = true
	_time += maxf(0.0, dt)
	while not done() and _time >= _durations[_index]:
		var finished := _phases[_index]
		_time -= _durations[_index]
		_index += 1
		if finished == &"pull":
			events.append(&"pulled")
		if finished == &"sit":
			events.append(&"seated")
		if finished == &"close":
			events.append(&"shut")
		var next := phase()
		if next == &"open":
			events.append(&"door_opening")
		if direction == "out" and (finished == &"stand" or finished == &"out") and (next == &"close" or next == &"done"):
			events.append(&"free")
	if done():
		events.append(&"done")
	return events


## Smooth start and stop, 0 to 1.
static func ease_in_out(t: float) -> float:
	var x := clampf(t, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)


## The pace of a walk of `length` metres to the door, m/s: a walk, hurried towards a jog only
## when the way is long (round the bonnet or the boot).
static func approach_speed(length: float) -> float:
	return clampf(length / BRISK_TIME, BOARD_WALK_SPEED, BOARD_JOG_SPEED)


## The walk from `from` to the entry point in the chassis frame (x right, y = chassis z): straight
## there when the straight line keeps clear of the body, otherwise the shortest way round one corner
## (from in front or behind) or two (from right beside the far side), never through the body. The
## old rule went round a corner whenever the player was not already level with the door side, so
## a player at the front wing walked a detour round the car.
static func approach_path(from: Vector2, vehicle_entry: VehicleType.Entry, half: Vector2, margin: float = 0.55) -> PackedVector2Array:
	var to := vehicle_entry.point
	var start_out := _outside(from, half)
	if from.distance_to(to) <= 1e-6:
		return PackedVector2Array([from])
	# Started (or ending) inside the body's box: nothing better than the straight line.
	if start_out <= 0.0 or _outside(to, half) <= 0.0:
		return PackedVector2Array([from, to])
	# A leg may pass the body this close: PASS_PAD, less when the walk starts or ends nearer.
	var pad := minf(PASS_PAD, maxf(0.0, minf(start_out, _outside(to, half)) - 0.02))
	pad = minf(pad, margin - 0.05)
	var box := half + Vector2(pad, pad)
	if not _crosses(from, to, box):
		return PackedVector2Array([from, to])
	# The shortest way through the four corners (six points: from, to, the corners).
	var cx := half.x + margin
	var cz := half.y + margin
	var points: Array[Vector2] = [from, to, Vector2(cx, cz), Vector2(-cx, cz), Vector2(-cx, -cz), Vector2(cx, -cz)]
	var n := points.size()
	var dist := PackedFloat32Array()
	var prev := PackedInt32Array()
	var done := PackedByteArray()
	dist.resize(n)
	prev.resize(n)
	done.resize(n)
	for i in n:
		dist[i] = INF
		prev[i] = -1
	dist[0] = 0.0
	for _round in n:
		var u := -1
		for i in n:
			if done[i] == 0 and dist[i] < INF and (u < 0 or dist[i] < dist[u]):
				u = i
		if u < 0 or u == 1:
			break
		done[u] = 1
		for w in n:
			if done[w] == 1 or w == u or _crosses(points[u], points[w], box):
				continue
			var d := dist[u] + points[u].distance_to(points[w])
			if d < dist[w]:
				dist[w] = d
				prev[w] = u
	if prev[1] < 0:
		return PackedVector2Array([from, to])
	var order: Array[Vector2] = []
	var at := 1
	while at >= 0:
		order.push_front(points[at])
		at = prev[at]
	return PackedVector2Array(order)


## How far `p` lies outside the box of half size `half` round the origin (negative inside).
static func _outside(p: Vector2, half: Vector2) -> float:
	return maxf(absf(p.x) - half.x, absf(p.y) - half.y)


## Whether the segment from `a` to `b` passes through the inside of the box of half size `box`
## round the origin (touching its edge does not count).
static func _crosses(a: Vector2, b: Vector2, box: Vector2) -> bool:
	var t0 := 0.0
	var t1 := 1.0
	var d := b - a
	for axis in 2:
		var p: float = a[axis]
		var step: float = d[axis]
		var lo: float = -box[axis]
		var hi: float = box[axis]
		if absf(step) < 1e-9:
			if p <= lo or p >= hi:
				return false
			continue
		var ta := (lo - p) / step
		var tb := (hi - p) / step
		if ta > tb:
			var swap := ta
			ta = tb
			tb = swap
		t0 = maxf(t0, ta)
		t1 = minf(t1, tb)
		if t0 >= t1:
			return false
	return true


## The same way in on the other side of the vehicle: a car's front passenger door, the other side
## of a motorbike or an auto.
static func mirrored(e: VehicleType.Entry) -> VehicleType.Entry:
	var m := VehicleType.Entry.new()
	m.side = -e.side
	m.point = Vector2(-e.point.x, e.point.y)
	m.door = e.door
	m.style = e.style
	for a in e.aisle:
		m.aisle.append(Vector3(-a.x, a.y, a.z))
	return m


## A copy of `e` whose standing point is at least `DOOR_ROOM` outside a body of half width
## `half_x` (never moved inwards).
static func with_room(e: VehicleType.Entry, half_x: float) -> VehicleType.Entry:
	var m := VehicleType.Entry.new()
	m.side = e.side
	var x := maxf(absf(e.point.x), half_x + DOOR_ROOM)
	m.point = Vector2(x * (1.0 if e.side >= 0 else -1.0), e.point.y)
	m.door = e.door
	m.style = e.style
	m.aisle = e.aisle.duplicate()
	return m


## Which way in to walk to from `from`: the vehicle's own, unless `other` (its mirror, null when it
## has none) is a shorter walk by more than PREFER_OWN metres.
static func nearer_entry(from: Vector2, own: VehicleType.Entry, other: VehicleType.Entry, half: Vector2) -> VehicleType.Entry:
	if other == null:
		return own
	var mine := path_length(approach_path(from, own, half))
	var theirs := path_length(approach_path(from, other, half))
	return other if theirs + PREFER_OWN < mine else own


static func path_length(points: PackedVector2Array) -> float:
	var length := 0.0
	for i in range(1, points.size()):
		length += points[i].distance_to(points[i - 1])
	return length


## The point a share `f` of the way along a path, and the leg's heading (0 faces -Z): (x, z, heading).
static func along_path(points: PackedVector2Array, f: float) -> Vector3:
	if points.is_empty():
		return Vector3.ZERO
	var left := clampf(f, 0.0, 1.0) * path_length(points)
	for i in range(1, points.size()):
		var a := points[i - 1]
		var b := points[i]
		var leg := a.distance_to(b)
		var heading := atan2(-(b.x - a.x), -(b.y - a.y))
		if left <= leg or i == points.size() - 1:
			var t := minf(1.0, left / leg) if leg > 0.0 else 1.0
			var p := a.lerp(b, t)
			return Vector3(p.x, p.y, heading)
		left -= leg
	return Vector3(points[0].x, points[0].y, 0.0)
