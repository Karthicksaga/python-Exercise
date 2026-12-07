class_name HillTraffic
extends RefCounted
## Traffic on the Kurinji Hill ghat road (G-891): cars, two-wheelers, autos, mofussil buses and goods
## carriers driving up and down, each in its own (left) lane. Pure logic on `HillData`; the wiring
## draws the agents with the usual traffic views.
##
## The rules are the prototype's, which the owner approved:
## - On a climb every vehicle loses speed by its weight class (`climb`): a bus or loaded goods
##   carrier crawls up an 8 % straight at about a third of its flat speed, a car keeps most of it.
## - Coming down they hold back (engine braking), heavy ones more.
## - Bends cap the speed at what the radius allows (`LATERAL` m/s²), and drivers brake for a bend
##   ahead in time (`BRAKE`).
## - Nobody overtakes on the ghat: a vehicle closes up behind a slower one (or the player) and
##   follows it.
## - At the foot (the junction with the mapped road) and at the view point a vehicle leaves the
##   road for a while and comes back the other way, out of the player's sight.

## Sideways acceleration a driver accepts in a bend, m/s² (buses less).
const LATERAL := 2.3
## Braking a driver plans with for a bend or the vehicle ahead, m/s².
const BRAKE := 2.2
## Following: gap kept behind the vehicle ahead (bumper to bumper) and how fast it closes, 1/s.
const GAP := 5.0
const CLOSE := 0.7
## How far ahead a driver looks for bends, metres.
const LOOK := 45.0
## Vehicles never reappear within this distance of the player, metres.
const HIDDEN_FROM := 70.0
## At either end, metres from the end of the road.
const END := 6.0


class Profile:
	extends RefCounted
	var variant: StringName
	var top: float  # flat-road cruising speed, m/s
	var climb: float  # speed lost per unit grade going up
	var length: float  # metres
	var lateral: float

	func _init(v: StringName, t: float, c: float, l: float, lat: float = LATERAL) -> void:
		variant = v
		top = t
		climb = c
		length = l
		lateral = lat


class Agent:
	extends RefCounted
	var id: int = 0
	var profile: Profile
	var s: float = 0.0
	## +1 climbing, -1 coming down.
	var dir: int = 1
	var speed: float = 0.0
	## While > 0 the agent is off the road (at the foot or the view point).
	var away: float = 0.0
	var variation: float = 0.0

	func shown() -> bool:
		return away <= 0.0


## The mix seen on a Tamil Nadu ghat road; picked in turn so every count gets buses and bikes.
static func profiles() -> Array[Profile]:
	return [
		Profile.new(&"hatchback", 12.5, 2.4, 4.0),
		Profile.new(&"motorbike", 12.0, 2.8, 2.0),
		Profile.new(&"bus_mofussil", 10.0, 7.5, 11.5, 1.7),
		Profile.new(&"sedan", 12.5, 2.2, 4.5),
		Profile.new(&"auto", 8.5, 5.5, 2.8),
		Profile.new(&"goods_carrier", 9.5, 6.8, 5.0),
		Profile.new(&"suv", 12.5, 2.3, 4.6),
		Profile.new(&"motorbike", 11.5, 3.0, 2.0),
	]


var data: HillData
var agents: Array[Agent] = []
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init(hill: HillData, count: int, seed_value: int = 891) -> void:
	data = hill
	_rng.seed = seed_value
	var mix := profiles()
	var total := hill.length()
	for i in count:
		var a := Agent.new()
		a.id = i
		a.profile = mix[i % mix.size()]
		a.dir = 1 if i % 2 == 0 else -1
		# Spread along the road, the two directions interleaved.
		a.s = lerpf(END * 4.0, total - END * 4.0, (float(i) + 0.5) / float(maxi(1, count)))
		a.variation = _rng.randf()
		a.speed = target_speed(a)
		agents.append(a)


## The speed the agent wants here ignoring other traffic: the climb or descent, then bends.
func target_speed(a: Agent) -> float:
	var p := a.profile
	var g := data.grade_at(a.s) * float(a.dir)
	var v := p.top
	if g > 0.0:
		v *= maxf(0.25, 1.0 - p.climb * g)
	else:
		v *= maxf(0.55, 1.0 - p.climb * 0.6 * -g)
	# Bends here and ahead: the speed the bend allows, plus what braking from here covers.
	var d := 0.0
	while d <= LOOK:
		var k := data.curvature_at(a.s + float(a.dir) * d)
		if k > 1e-4:
			var bend := sqrt(p.lateral / k)
			v = minf(v, sqrt(bend * bend + 2.0 * BRAKE * d))
		d += 5.0
	return v


## Advances every agent `dt` seconds. `player_s` / `player_dir` place the player's vehicle on the
## road (dir 0 when the player is not on it); `player_local` is the player's local (x, z) for the
## out-of-sight rule.
func step(dt: float, player_s: float = -1.0, player_dir: int = 0, player_local: Vector2 = Vector2(INF, INF)) -> void:
	var total := data.length()
	for a in agents:
		if not a.shown():
			a.away -= dt
			if a.away <= 0.0:
				var at := data.point_at(a.s)
				var clear := Vector2(at.x, at.z).distance_to(player_local) > HIDDEN_FROM and _clear_start(a)
				if not clear:
					a.away = 1.0
				else:
					a.speed = 0.0
			continue
		var want := target_speed(a)
		var ahead := _gap_ahead(a, player_s, player_dir)
		if ahead < INF:
			want = minf(want, maxf(0.0, (ahead - GAP) * CLOSE))
		var accel := 1.6 if a.profile.climb < 5.0 else 0.9
		a.speed = move_toward(a.speed, want, (accel if want > a.speed else BRAKE * 2.0) * dt)
		a.s += float(a.dir) * a.speed * dt
		if a.dir > 0 and a.s >= total - END:
			a.s = total - END
			a.dir = -1
			a.away = _rng.randf_range(20.0, 45.0)  # a stop at the view point
		elif a.dir < 0 and a.s <= END:
			a.s = END
			a.dir = 1
			a.away = _rng.randf_range(6.0, 25.0)


## Bumper-to-bumper distance to the nearest vehicle ahead in the same lane (INF if none within 80 m).
func _gap_ahead(a: Agent, player_s: float, player_dir: int) -> float:
	var best := INF
	for o in agents:
		if o == a or not o.shown() or o.dir != a.dir:
			continue
		var d := (o.s - a.s) * float(a.dir) - (o.profile.length + a.profile.length) * 0.5
		if d > -0.5 and d < best and d < 80.0:
			best = maxf(0.0, d)
	if player_dir == a.dir:
		var d := (player_s - a.s) * float(a.dir) - (4.5 + a.profile.length) * 0.5
		if d > -0.5 and d < best and d < 80.0:
			best = maxf(0.0, d)
	return best


## Nobody of the same direction close to an end where an agent comes back.
func _clear_start(a: Agent) -> bool:
	for o in agents:
		if o != a and o.shown() and o.dir == a.dir and absf(o.s - a.s) < 25.0:
			return false
	return true


## Where to draw the agent: local road point (the middle of its lane), yaw (Godot: forward -Z) and
## speed along its heading.
func pose(a: Agent) -> Array:
	var p := data.lane_point(a.s, a.dir, 0.4 if a.profile.length < 2.5 else 0.0)
	var h := data.heading_at(a.s) * float(a.dir)
	return [p, atan2(-h.x, -h.y), a.speed]
