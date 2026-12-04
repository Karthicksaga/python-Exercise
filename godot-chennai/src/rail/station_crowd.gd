class_name StationCrowd
extends RefCounted
## Passengers on a platform (port of `packages/rail/src/crowd.ts`): people wait along the edge for
## their line's train, walk to the nearest open door when it stops and get on; others get off and
## walk to the exits. Counts follow the time of day. All numbers are estimates for the look of
## the game, not passenger counts. Adults only (AGENTS.md: children never by the platform edge).
## Godot addition (G-564): while waiting, some sit on the shelter's benches, some stand in pairs
## talking, the rest face the track; walkers go round the benches by the middle lane.
##
## The crowd works in the platform's own frame: `u` metres along the owning line from the stop's
## centre, `w` metres to its left. The view turns that into world positions.

## Most people waiting on one platform, and on it at all (waiting plus walking).
const MAX_WAITING := 24
const MAX_ON_PLATFORM := 36
## Most people getting on, and off, one train at one stop.
const MAX_BOARDING := 12
const MAX_ALIGHTING := 10
## People already on a train when it comes into view: least and most (estimated).
const LOAD_MIN := 40
const LOAD_MAX := 160
## A 4-coach train's room, people (estimated; crush load is far more).
const TRAIN_CAPACITY := 400
## Walking pace, m/s: people waiting stroll, people with a train to catch hurry.
const STROLL := 1.1
const HURRY := 1.6
## A newcomer arrives every this many seconds while the platform is short of its count.
const ARRIVE_EVERY := 1.4
## A passenger struck (G-884): the reel lasts this long (seconds), a fall reaches the ground in
## FALL_TIME and getting up takes GETUP_TIME (as `Knockdown`'s), and nobody is pushed nearer a
## platform edge than EDGE_CLEAR metres (never onto the track).
const REEL_TIME := 0.45
const FALL_TIME := 0.5
const GETUP_TIME := 1.2
const EDGE_CLEAR := 0.9
## People step off one after another, this many seconds apart per door.
const ALIGHT_GAP := 0.6
const SHAPE: Array[float] = [0.08, 0.05, 0.04, 0.04, 0.1, 0.25, 0.45, 0.75, 1, 0.95, 0.7, 0.55, 0.5, 0.5, 0.5, 0.55, 0.7, 0.9, 1, 0.95, 0.7, 0.45, 0.25, 0.15]

const ARRIVING := 0
const WAITING := 1
const BOARDING := 2
const ALIGHTING := 3

## How someone waits (G-564): standing facing the track, seated on a bench, or talking to the
## person beside them (two people facing each other a metre apart).
const STAND := 0
const SIT := 1
const TALK := 2
## Of the people who come to wait, about this share sit when a seat is free, and this share come in
## pairs that talk (estimates for the look of a Chennai platform, not counts).
const SIT_SHARE := 0.35
const TALK_SHARE := 0.25
const TALK_GAP := 1.0


class Passenger:
	extends RefCounted
	var id: int = 0
	var u: float = 0.0
	var w: float = 0.0
	## Heading in the platform's frame: radians from +u towards +w.
	var heading: float = 0.0
	var state: int = WAITING
	## Which service (index into the platform's edges) they wait for.
	var service: int = 0
	var tu: float = 0.0
	var tw: float = 0.0
	## Metres walked (drives the walk cycle).
	var walked: float = 0.0
	## Look index 0..7 (which person of the cast, which shirt).
	var look: int = 0
	## The train being boarded (or got off), else "".
	var train: String = ""
	## Seconds before an alighting passenger steps out.
	var delay: float = 0.0
	## STAND, SIT or TALK while waiting (walking people stand).
	var pose: int = STAND
	## The seat taken or walked to (index into `Spec.seats`), else -1.
	var seat: int = -1
	## The id of the person they talk with, else -1.
	var partner: int = -1
	## Turns on the way (platform frame), walked before (tu, tw): round the benches, along the lane.
	var via: PackedVector2Array = PackedVector2Array()
	## Height above the deck, metres: on the stair (`Spec.stair`, G-882), else 0.
	var y: float = 0.0
	## Coming or going by the stair (only they ever stand on it).
	var by_stair: bool = false
	## Seconds remaining in panic flight after a fight, gunshot, or nearby explosion.
	var panic_for: float = 0.0
	## Struck (G-884): seconds left reeling back from a blow, and seconds left on the ground (the
	## fall, lying and getting up); they move only by `push` meanwhile, then run.
	var reel_for: float = 0.0
	var down_for: float = 0.0
	## The reel's or the fall's slide, platform metres per second (u, w).
	var push: Vector2 = Vector2.ZERO
	## Killed (G-1016): seconds since, -1 alive; the body is taken away after `gone_after` s.
	var dead_for: float = -1.0
	var gone_after: float = 0.0

	## On the ground or reeling from a blow (or dead): not walking, not boarding, not to be struck again.
	func struck() -> bool:
		return reel_for > 0.0 or down_for > 0.0 or dead_for >= 0.0

	func is_dead() -> bool:
		return dead_for >= 0.0


## A platform edge a service's trains stand at.
class Edge:
	extends RefCounted
	var w: float = 0.0
	var inward: int = 1


## A train standing at the platform now.
class CrowdTrain:
	extends RefCounted
	var id: String = ""
	var service: int = 0
	## Its doorways on the platform's side, in the platform frame (x = u along, y = w at the edge).
	var doors: PackedVector2Array
	## Doors open, 0 shut to 1 open.
	var open: float = 0.0
	var dwell_left: float = 0.0
	## People on board when it stopped.
	var load: int = 0


class Spec:
	extends RefCounted
	var half: float = 55.0
	var edges: Array[Edge] = []
	var exits: PackedFloat64Array
	var middle: float = 0.0
	var key: String = ""
	## Furthest in from the edge people wait, metres.
	var depth: float = 3.0
	## Stretches along the platform where nobody waits (under stairs, at a stall), as (u0, u1).
	var blocked: PackedVector2Array = PackedVector2Array()
	## Bench seats: (u, w) of the sitter's hip joints and the facing across (+1/-1) in z.
	var seats: PackedVector3Array = PackedVector3Array()
	## Each seat's bench front edge across (people step up to it, then sit back).
	var seat_fronts: PackedFloat32Array = PackedFloat32Array()
	## Stretches along the platform where a bench stands (u0, u1): nobody walks across there.
	var benches: PackedVector2Array = PackedVector2Array()
	## The stair off the platform (G-882) and which of `exits` is its foot (-1: none): people leaving
	## by it climb (or go down) it to its end, people arriving by it come the other way.
	var stair: Stair = null
	var stair_exit: int = -1
	## Where the lane (`middle`) would run through or brush the stair: walkers along the lane go round
	## it at this w over the stair's length (NAN: the lane is clear of it).
	var detour_w: float = NAN


## A stair off the platform people use to come and go (G-882): the FOB stair up from the deck, or
## the MRTS stair down to the street. In the platform frame: it leaves the deck at `from_u` (height
## 0, the deck's) and ends at `to_u` (height `rise`: up on the FOB's deck, or down at the street)
## across `w0`..`w1`; `steps` > 0 for one drawn as separate steps (heights then follow the treads).
## People step on at `on` (from the lane) and vanish (or appear) at `beyond`, past its end.
class Stair:
	extends RefCounted
	var from_u: float = 0.0
	var to_u: float = 0.0
	var w0: float = 0.0
	var w1: float = 0.0
	var rise: float = 0.0
	var steps: int = 0
	var on: Vector2 = Vector2.ZERO
	var beyond: Vector2 = Vector2.ZERO

	## The middle across.
	func w() -> float:
		return (w0 + w1) / 2.0

	## Height above the deck of someone at (u, w): along the stair as it rises or falls, the end's
	## height past its end (on the FOB's deck, in the street), the deck's elsewhere.
	func height(u: float, w_at: float) -> float:
		if w_at < w0 or w_at > w1:
			return 0.0
		var t := (u - from_u) / (to_u - from_u)
		# Past the end only as far as where people leave it (onto the FOB's deck, into the street).
		if t > 1.0 and absf(u - to_u) > absf(beyond.x - to_u) + 0.3:
			return 0.0
		t = clampf(t, 0.0, 1.0)
		if steps > 0:
			t = ceilf(t * steps - 1e-4) / float(steps)
		return rise * t


## What happened at one stop of one train: people on and off.
class Flow:
	extends RefCounted
	var board: int = 0
	var alight: int = 0
	var boarded: int = 0
	var alighted: int = 0


var people: Array[Passenger] = []
## Per train id standing here.
var flows: Dictionary[String, Flow] = {}
var spec: Spec
var _next_id: int = 0
var _since_arrival: float = 0.0
var _filled: bool = false
var _seq: int = 0


func _init(with_spec: Spec) -> void:
	spec = with_spec


## A deterministic 0..1 value for a key (same train, same stop, same answer): crowd.ts `hash01`.
static func hash01(key: String) -> float:
	var h := 2166136261
	var bytes := key.to_utf16_buffer()
	for i in range(0, bytes.size(), 2):
		var unit := bytes[i] | (bytes[i + 1] << 8)
		h = (h ^ unit) & 0xFFFFFFFF
		h = (h * 16777619) & 0xFFFFFFFF
	h = (h ^ (h >> 13)) & 0xFFFFFFFF
	h = (h * 0x5bd1e995) & 0xFFFFFFFF
	h = (h ^ (h >> 15)) & 0xFFFFFFFF
	return float(h) / 4294967296.0


## How many wait on a platform at this hour (0–24), for a station `busy` 0.5–1.
static func waiting_count(hour: float, busy: float = 1.0) -> int:
	var h := fposmod(hour, 24.0)
	var i := floori(h)
	var t := h - i
	var share := SHAPE[i] * (1.0 - t) + SHAPE[(i + 1) % 24] * t
	return maxi(1, mini(MAX_WAITING, roundi(MAX_WAITING * share * minf(1.0, maxf(0.3, busy)))))


## People on a train when it is first seen (stable per train id).
static func initial_load(train_id: String) -> int:
	return roundi(LOAD_MIN + (LOAD_MAX - LOAD_MIN) * hash01("load:%s" % train_id))


## How many get on and off a train at a stop (x = board, y = alight).
static func passenger_flow(waiting: int, load: int, train_id: String, stop: String, capacity: int = TRAIN_CAPACITY) -> Vector2i:
	var off := mini(maxi(0, load), roundi(2 + (MAX_ALIGHTING - 2) * hash01("off:%s:%s" % [train_id, stop])))
	var room := maxi(0, capacity - (load - off))
	var on := maxi(0, mini(mini(waiting, MAX_BOARDING), room))
	return Vector2i(on, off)


## People waiting (not walking to a door or away).
func waiting() -> int:
	var n := 0
	for p in people:
		if p.state == WAITING:
			n += 1
	return n


func count(state: int) -> int:
	var n := 0
	for p in people:
		if p.state == state:
			n += 1
	return n


func _random(tag: String) -> float:
	var v := hash01("%s:%s:%d" % [spec.key, tag, _seq])
	_seq += 1
	return v


## A spot to wait at for a service: along the platform, 1–3 m in from its edge.
func _spot(service: int) -> Vector2:
	var edge := spec.edges[service]
	var depth := maxf(1.2, spec.depth)
	var u := 0.0
	for tries in 8:
		u = (_random("u") * 2.0 - 1.0) * spec.half * 0.8
		var blocked := false
		for b in spec.blocked:
			if u > b.x and u < b.y:
				blocked = true
		if not blocked:
			break
	var w := edge.w + edge.inward * (1.1 + _random("w") * (depth - 1.1))
	return Vector2(u, w)


func _add(state: int, u: float, w: float, service: int, to: Vector2) -> Passenger:
	var p := Passenger.new()
	p.id = _next_id
	_next_id += 1
	p.u = u
	p.w = w
	p.state = state
	p.service = service
	p.tu = to.x
	p.tw = to.y
	p.look = floori(_random("look") * 8.0)
	people.append(p)
	return p


## One step: newcomers arrive while the platform is short of `target` waiting; when a train stands
## with its doors open, its share of the waiting walk to its doors and get on, and others get off
## and walk to the exits.
func step(dt: float, target: float, trains: Array[CrowdTrain]) -> void:
	var want := mini(MAX_WAITING, maxi(0, roundi(target)))
	if not _filled:
		# The first time the platform is seen, people are already waiting: some seated, some in
		# pairs talking, the rest standing facing the track.
		_filled = true
		var i := 0
		while i < want:
			var service := i % spec.edges.size()
			var r := _random("pose")
			var seat := _free_seat() if r < SIT_SHARE else -1
			if seat >= 0:
				var s := spec.seats[seat]
				var p := _add(WAITING, s.x, s.y, _service_facing(int(s.z), service), Vector2(s.x, s.y))
				_sit(p, seat)
			elif r < SIT_SHARE + TALK_SHARE and i + 1 < want:
				var at := _spot(service)
				var a := _add(WAITING, at.x, at.y, service, at)
				var b := _add(WAITING, at.x + TALK_GAP, at.y, service, Vector2(at.x + TALK_GAP, at.y))
				_pair(a, b)
				a.heading = 0.0
				b.heading = PI
				i += 1
			else:
				var at := _spot(service)
				var p := _add(WAITING, at.x, at.y, service, at)
				p.heading = atan2(-spec.edges[service].inward, 0.0)
			i += 1
	_since_arrival += dt
	var arriving := count(ARRIVING)
	if waiting() + arriving < want and people.size() < MAX_ON_PLATFORM and _since_arrival > ARRIVE_EVERY:
		_since_arrival = 0.0
		var service := floori(_random("svc") * spec.edges.size())
		# Newcomers come up the way nearest the place they make for (a ramp or the FOB stair).
		var r := _random("pose")
		var seat := _free_seat() if r < SIT_SHARE else -1
		if seat >= 0:
			var s := spec.seats[seat]
			var exit := _nearest_exit(s.x)
			var p := _add(ARRIVING, exit, spec.middle, _service_facing(int(s.z), service), Vector2(s.x, s.y))
			p.seat = seat
			p.via = _route_to_seat(exit, seat)
			_down_the_stair(p, exit)
			_detour(p)
		elif r < SIT_SHARE + TALK_SHARE and waiting() + arriving + 1 < want and people.size() + 1 < MAX_ON_PLATFORM:
			var at := _spot(service)
			var exit := _nearest_exit(at.x)
			var a := _add(ARRIVING, exit, spec.middle, service, at)
			var b := _add(ARRIVING, exit, spec.middle, service, Vector2(at.x + TALK_GAP, at.y))
			a.via = _route_across(at.x, at.y)
			b.via = _route_across(at.x + TALK_GAP, at.y)
			_down_the_stair(a, exit)
			_down_the_stair(b, exit)
			_detour(a)
			_detour(b)
			# One behind the other on the stair.
			b.delay = 0.8 if b.y != 0.0 else 0.0
			_pair(a, b)
		else:
			var at := _spot(service)
			var exit := _nearest_exit(at.x)
			var p := _add(ARRIVING, exit, spec.middle, service, at)
			p.via = _route_across(at.x, at.y)
			_down_the_stair(p, exit)
			_detour(p)

	# Trains at the platform: decide each stop's flow once, when the doors first open.
	var here: Dictionary[String, bool] = {}
	for train in trains:
		here[train.id] = true
		if train.open < 0.6 or train.doors.is_empty():
			continue
		if flows.has(train.id):
			continue
		var waiting_for: Array[Passenger] = []
		for p in people:
			if p.state == WAITING and p.service == train.service:
				waiting_for.append(p)
		var got := passenger_flow(waiting_for.size(), train.load, train.id, spec.key)
		var flow := Flow.new()
		flow.board = got.x
		flow.alight = got.y
		flows[train.id] = flow
		# Those nearest a door go first.
		waiting_for.sort_custom(func(a: Passenger, b: Passenger) -> bool: return _nearest_door(train.doors, a).z < _nearest_door(train.doors, b).z)
		for k in mini(flow.board, waiting_for.size()):
			var p := waiting_for[k]
			var door := _nearest_door(train.doors, p)
			# A seated person stands up and steps out in front of the bench first.
			p.via = PackedVector2Array()
			if p.pose == SIT and p.seat >= 0:
				p.via.append(Vector2(p.u, spec.seat_fronts[p.seat] + spec.seats[p.seat].z * 0.5))
			_stand(p)
			p.state = BOARDING
			p.train = train.id
			p.tu = door.x
			p.tw = door.y
		# People getting off appear in the doorways, one after another at each door.
		var space := MAX_ON_PLATFORM - people.size()
		var edge := spec.edges[train.service]
		for i in mini(flow.alight, maxi(0, space)):
			var door := train.doors[i % train.doors.size()]
			var exit := _nearest_exit(door.x)
			var p := _add(ALIGHTING, door.x, door.y + edge.inward * 0.2, train.service, Vector2(exit, spec.middle))
			p.train = train.id
			p.delay = floorf(float(i) / train.doors.size()) * ALIGHT_GAP
			var cross := _crossing(door.x)
			p.via = PackedVector2Array([Vector2(cross, door.y + edge.inward * 1.2), Vector2(cross, spec.middle)])
			_up_the_stair(p, exit)
			_detour(p)
	# A train that left takes no one else: anyone still walking to it waits for the next.
	for p in people:
		if p.state == BOARDING and p.train != "" and not here.has(p.train):
			p.state = WAITING
			p.train = ""
			p.via = PackedVector2Array()
			var at := _spot(p.service)
			p.tu = at.x
			p.tw = at.y
	for id: String in flows.keys():
		if not here.has(id):
			flows.erase(id)

	# Walk.
	for i in range(people.size() - 1, -1, -1):
		var p := people[i]
		if p.panic_for > 0.0:
			p.panic_for = maxf(0.0, p.panic_for - dt)
		if p.struck():
			_step_struck(p, dt)
			if p.is_dead() and p.dead_for >= p.gone_after:
				# The body is taken away (faded by the railway's figure first).
				_release(p)
				people.remove_at(i)
			continue
		if p.delay > 0.0:
			p.delay -= dt
			continue
		if p.state == WAITING and p.panic_for <= 0.0:
			_face(p, dt)
			continue
		var pace := (HURRY * 1.45) if p.panic_for > 0.0 else (HURRY if p.state == BOARDING else STROLL)
		var to := Vector2(p.tu, p.tw) if p.via.is_empty() else p.via[0]
		var du := to.x - p.u
		var dw := to.y - p.w
		var d := sqrt(du * du + dw * dw)
		var step_length := minf(d, pace * dt)
		if d > 1e-6:
			p.u += du / d * step_length
			p.w += dw / d * step_length
			p.walked += step_length
			p.heading = atan2(dw, du)
			if spec.stair != null and p.by_stair:
				p.y = spec.stair.height(p.u, p.w)
		if d - step_length > 0.15:
			continue
		if not p.via.is_empty():
			# Off the stair's foot: on the deck from here (under the FOB is the platform, not its deck).
			if spec.stair != null and p.via[0] == spec.stair.on:
				if p.by_stair and p.state == ARRIVING:
					p.by_stair = false
					p.y = 0.0
				elif p.state == ALIGHTING:
					# At the stair's foot: on it from here (before, crossing near it, they are on the deck).
					p.by_stair = true
			p.via.remove_at(0)
			continue
		if p.state == ARRIVING:
			p.state = WAITING
			if p.seat >= 0:
				p.u = p.tu
				p.w = p.tw
				_sit(p, p.seat)
			elif p.partner >= 0:
				p.pose = TALK
		elif p.state == BOARDING:
			if flows.has(p.train):
				flows[p.train].boarded += 1
			_release(p)
			people.remove_at(i)
		elif p.state == ALIGHTING:
			_release(p)
			people.remove_at(i)
	# Count people off once they are clear of the doorway.
	for p in people:
		if p.state != ALIGHTING or p.train == "" or p.delay > 0.0:
			continue
		if p.walked > 0.5:
			if flows.has(p.train):
				flows[p.train].alighted += 1
			p.train = ""


## True when the exit at `u` is the stair's foot (`Spec.stair_exit`).
func _by_stair(u: float) -> bool:
	return spec.stair != null and spec.stair_exit >= 0 and spec.stair_exit < spec.exits.size() and absf(spec.exits[spec.stair_exit] - u) < 1e-3


## Someone leaving by the exit at `u`: when it is the stair, on along the lane to its foot, up (or
## down) it and on to past its end, where they leave the platform (G-882).
func _up_the_stair(p: Passenger, u: float) -> void:
	if not _by_stair(u):
		return
	var s := spec.stair
	p.via.append(Vector2(u, spec.middle))
	p.via.append(s.on)
	p.via.append(Vector2(s.from_u, s.w()))
	p.via.append(Vector2(s.to_u, s.w()))
	p.tu = s.beyond.x
	p.tw = s.beyond.y


## Someone arriving by the exit at `u`: when it is the stair, they come from past its end, down (or
## up) it and off its foot onto the lane, then on their way (`via` already holds the rest).
func _down_the_stair(p: Passenger, u: float) -> void:
	if not _by_stair(u):
		return
	var s := spec.stair
	p.u = s.beyond.x
	p.w = s.beyond.y
	p.y = s.height(p.u, p.w)
	var lead := PackedVector2Array([Vector2(s.to_u, s.w()), Vector2(s.from_u, s.w()), s.on, Vector2(u, spec.middle)])
	lead.append_array(p.via)
	p.via = lead
	p.by_stair = true


## Round the stair: every stretch of `p`'s way that runs along the lane past the stair (both ends on
## the lane, its length overlapping the stair's) steps aside to `Spec.detour_w` for the stair's
## length and back, instead of walking through the stair or brushing its railing.
func _detour(p: Passenger) -> void:
	if spec.stair == null or is_nan(spec.detour_w):
		return
	var lo := minf(spec.stair.from_u, spec.stair.to_u) - 1.0
	var hi := maxf(spec.stair.from_u, spec.stair.to_u) + 1.0
	var pts := PackedVector2Array([Vector2(p.u, p.w)])
	pts.append_array(p.via)
	pts.append(Vector2(p.tu, p.tw))
	var out := PackedVector2Array()
	for k in range(1, pts.size()):
		var a := pts[k - 1]
		var b := pts[k]
		var along_lane := absf(a.y - spec.middle) < 0.3 and absf(b.y - spec.middle) < 0.3
		if along_lane and maxf(a.x, b.x) > lo and minf(a.x, b.x) < hi:
			var first := lo if b.x > a.x else hi
			var second := hi if b.x > a.x else lo
			if (first - a.x) * (b.x - a.x) > 0.0:
				out.append(Vector2(first, spec.middle))
			out.append(Vector2(clampf(first, minf(a.x, b.x), maxf(a.x, b.x)), spec.detour_w))
			out.append(Vector2(clampf(second, minf(a.x, b.x), maxf(a.x, b.x)), spec.detour_w))
			if (b.x - second) * (b.x - a.x) > 0.0:
				out.append(Vector2(second, spec.middle))
		if k < pts.size() - 1:
			out.append(b)
	p.via = out


## A seat nobody sits on or walks to (picked by the hash), or -1.
func _free_seat() -> int:
	if spec.seats.is_empty():
		return -1
	var taken: Dictionary[int, bool] = {}
	for p in people:
		if p.seat >= 0:
			taken[p.seat] = true
	if taken.size() >= spec.seats.size():
		return -1
	var start := floori(_random("seat") * spec.seats.size())
	for k in spec.seats.size():
		var s := (start + k) % spec.seats.size()
		if not taken.has(s):
			return s
	return -1


## The service whose edge a sitter facing `facing` across looks at (an edge's inward points back).
func _service_facing(facing: int, fallback: int) -> int:
	for k in spec.edges.size():
		if spec.edges[k].inward == -facing:
			return k
	return fallback


func _sit(p: Passenger, seat: int) -> void:
	p.seat = seat
	p.pose = SIT
	p.heading = atan2(spec.seats[seat].z, 0.0)


func _pair(a: Passenger, b: Passenger) -> void:
	a.partner = b.id
	b.partner = a.id
	if a.state == WAITING:
		a.pose = TALK
		b.pose = TALK


## Up from the seat or out of a conversation (the partner goes back to standing on their own).
func _stand(p: Passenger) -> void:
	p.pose = STAND
	p.seat = -1
	p.partner = -1


func _release(p: Passenger) -> void:
	p.seat = -1
	p.partner = -1


func _by_id(id: int) -> Passenger:
	for q in people:
		if q.id == id:
			return q
	return null


## Startles platform commuters within `radius` m of `(u, w)` so fights, gunfire, and crashes
## scatter them across the station just like street pedestrians.
func scare_near(u: float, w: float, radius: float, seconds: float = 5.5) -> int:
	var n := 0
	var r2 := radius * radius
	for p in people:
		if p.delay > 0.0 or p.by_stair or p.struck():
			continue
		var du := p.u - u
		var dw := p.w - w
		if du * du + dw * dw > r2:
			continue
		if _flee(p, u, w, seconds):
			n += 1
	return n


## A passenger struck by the player from (`from_u`, `from_w`) (G-884; the band's numbers come from
## the game's one rule set, `NpcReactions`): they reel `step_back` metres away from the blow, lie
## `lie` seconds when knocked down (0: they keep their feet), then run for an exit for `flee`
## seconds; the people round them scatter. False when nobody has that id (gone, or not hittable).
func hit_passenger(id: int, from_u: float, from_w: float, step_back: float, lie: float, flee: float) -> bool:
	var p := _by_id(id)
	# A body is never struck again (G-1016).
	if p == null or p.delay > 0.0 or p.by_stair or p.is_dead():
		return false
	var away := Vector2(p.u - from_u, p.w - from_w)
	away = away.normalized() if away.length() > 0.01 else Vector2(1.0, 0.0)
	_flee(p, from_u, from_w, flee)
	p.reel_for = REEL_TIME
	p.push = away * (step_back / REEL_TIME)
	if lie > 0.0:
		p.down_for = FALL_TIME + lie + GETUP_TIME
		p.panic_for = maxf(p.panic_for, p.down_for + flee)
	scare_near(p.u, p.w, 12.0, 5.0)
	return true


## A passenger killed by the player from (`from_u`, `from_w`) (G-1016, the same rules as the
## street): they reel `step_back` metres away and go down where they fall, never to get up; the body
## is taken off the platform `gone_after` s later (the railway fades it before). Everyone within
## `panic_radius` runs. False when nobody has that id.
func kill_passenger(id: int, from_u: float, from_w: float, step_back: float, gone_after: float, panic_radius: float = 20.0) -> bool:
	var p := _by_id(id)
	if p == null or p.delay > 0.0 or p.by_stair or p.is_dead():
		return false
	var away := Vector2(p.u - from_u, p.w - from_w)
	away = away.normalized() if away.length() > 0.01 else Vector2(1.0, 0.0)
	_stand(p)
	p.state = ALIGHTING
	p.train = ""
	p.via = PackedVector2Array()
	p.reel_for = REEL_TIME
	p.push = away * (step_back / REEL_TIME)
	p.down_for = 0.0
	p.panic_for = 0.0
	p.dead_for = 0.0
	p.gone_after = gone_after
	scare_near(p.u, p.w, panic_radius, 8.0)
	return true


## A passenger taken off the platform at once (one who stepped up to fight the player, G-1016: from
## then on they are the fight's). False when nobody has that id.
func remove_passenger(id: int) -> bool:
	for i in people.size():
		if people[i].id == id:
			_release(people[i])
			people.remove_at(i)
			return true
	return false


## Someone struck: they slide with the blow (never nearer an edge than EDGE_CLEAR), lie, get up.
func _step_struck(p: Passenger, dt: float) -> void:
	if p.reel_for > 0.0:
		var to := _inside(Vector2(p.u, p.w) + p.push * minf(dt, p.reel_for))
		p.u = to.x
		p.w = to.y
		p.reel_for = maxf(0.0, p.reel_for - dt)
		if p.reel_for <= 0.0:
			p.push = Vector2.ZERO
	if p.down_for > 0.0:
		p.down_for = maxf(0.0, p.down_for - dt)
	if p.dead_for >= 0.0:
		p.dead_for += dt


## A platform point kept on the platform: inside its length and EDGE_CLEAR in from every edge.
func _inside(at: Vector2) -> Vector2:
	var out := Vector2(clampf(at.x, -spec.half + 1.0, spec.half - 1.0), at.y)
	for e in spec.edges:
		# Inward of an edge is the platform; never closer to it than EDGE_CLEAR.
		if (out.y - e.w) * e.inward < EDGE_CLEAR:
			out.y = e.w + e.inward * EDGE_CLEAR
	return out


func _flee(p: Passenger, away_u: float, away_w: float, seconds: float) -> bool:
	_stand(p)
	p.state = ALIGHTING
	p.train = ""
	p.panic_for = maxf(p.panic_for, seconds)
	p.via = PackedVector2Array([Vector2(p.u, spec.middle)])
	var dir_u := -1.0 if p.u < away_u else 1.0
	if absf(p.u - away_u) < 0.1 and not spec.exits.is_empty():
		dir_u = -1.0 if p.u < spec.exits[0] else 1.0
	var exit := clampf(p.u + dir_u * 24.0, -spec.half + 2.0, spec.half - 2.0)
	if not spec.exits.is_empty():
		var best_e := spec.exits[0]
		var best_d := INF
		for ex in spec.exits:
			var prefer := ((ex - p.u) * dir_u) >= -2.0
			var score := absf(ex - p.u) + (0.0 if prefer else 35.0)
			if score < best_d:
				best_d = score
				best_e = ex
		exit = best_e
	p.tu = exit
	p.tw = spec.middle
	_up_the_stair(p, exit)
	_detour(p)
	return true


## A waiting person's facing: a sitter as the bench faces, a talker at their partner (alone again,
## they stand and face the track), everyone else turns to the track.
func _face(p: Passenger, dt: float) -> void:
	var face := atan2(-spec.edges[p.service].inward, 0.0)
	if p.pose == SIT and p.seat >= 0:
		p.heading = atan2(spec.seats[p.seat].z, 0.0)
		return
	if p.pose == TALK:
		var q := _by_id(p.partner) if p.partner >= 0 else null
		if q == null or (q.state != WAITING and q.state != ARRIVING) or q.partner != p.id:
			p.pose = STAND
			p.partner = -1
		else:
			face = atan2(q.w - p.w, q.u - p.u)
	p.heading += wrapf(face - p.heading, -PI, PI) * minf(1.0, dt * 2.0)


## Where someone crosses between the lane and an edge near `u`: never through a bench, nor across
## the FOB stair's stretch (G-882: they walked across its foot, under its tread).
func _crossing(u: float) -> float:
	for b in spec.benches:
		if u > b.x and u < b.y:
			return b.x - 0.3 if u - b.x < b.y - u else b.y + 0.3
	if spec.stair != null and spec.stair.rise > 0.0:
		var lo := minf(spec.stair.from_u, spec.stair.to_u) - 0.6
		var hi := maxf(spec.stair.from_u, spec.stair.to_u) + 0.6
		if u > lo and u < hi:
			var out := lo if u - lo < hi - u else hi
			# Not onto a bench at the stair's end either.
			for b in spec.benches:
				if out > b.x and out < b.y:
					out = b.x - 0.3 if out < lo + 0.01 else b.y + 0.3
			return out
	return u


## From the lane to a spot by the edge: along the lane to a clear crossing, across, then along.
func _route_across(u: float, w: float) -> PackedVector2Array:
	var cross := _crossing(u)
	return PackedVector2Array([Vector2(cross, spec.middle), Vector2(cross, w)])


## From the lane round the end of the bench to the front of seat `seat`; the last step sits back.
func _route_to_seat(from_u: float, seat: int) -> PackedVector2Array:
	var s := spec.seats[seat]
	var front := spec.seat_fronts[seat] + s.z * 0.5
	var cross := _crossing(s.x)
	if cross == s.x:
		cross = s.x - 1.5 if from_u < s.x else s.x + 1.5
	return PackedVector2Array([Vector2(cross, spec.middle), Vector2(cross, front), Vector2(s.x, front)])


## (u, w, distance) of the door nearest a passenger.
static func _nearest_door(doors: PackedVector2Array, p: Passenger) -> Vector3:
	var best := Vector3(doors[0].x, doors[0].y, INF)
	for door in doors:
		var d := Vector2(door.x - p.u, door.y - p.w).length()
		if d < best.z:
			best = Vector3(door.x, door.y, d)
	return best


func _nearest_exit(u: float) -> float:
	var best := spec.exits[0]
	for e in spec.exits:
		if absf(e - u) < absf(best - u):
			best = e
	return best
