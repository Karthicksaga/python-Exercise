class_name PoliceAir
extends RefCounted
## The police helicopter's rules (decision G-1500; the owner's request of 8 Dec 2026: "a police
## helicopter at five stars, and only at high stars"). Pure logic in world metres (x east, y up,
## z south, TD-2), stepped by `PoliceAirWiring`, which draws it, plays it and asks the world
## whether a line is clear.
##
## - **Comes only at `FROM_STARS`** (five): it flies in from `ARRIVE_FROM` metres off at a height,
##   then orbits `ORBIT_RADIUS` round where the police think the player is (`focus`), `ALTITUDE`
##   above the player's ground.
## - **Searchlight.** The light's spot on the ground follows the player at most `TRACK_RATE` m/s
##   while it sees them (a car at full speed on a straight outruns it); unseen, it sweeps a growing
##   circle round the last place it saw them. It *sees* the player only when they stand within
##   `SPOT_REACH` of the spot and nothing solid is between the helicopter and their chest (`sight`):
##   buildings, flyovers and roofs hide the player, so it can be lost.
## - **Fire with fair warning and limited accuracy.** It aims only after seeing the player for
##   `AIM_AFTER` s, warns (`warn` event: the HUD says so and the spot turns red) for `WARN` s, then
##   fires a burst of `BURST` rounds `SHOT_EVERY` apart and rests `COOLDOWN` s. Each round hits with
##   `HIT_CHANCE` (less moving fast, less inside a vehicle) and only when the line to the chest is
##   clear at that moment: cover takes the round. Out of sight during the warning, the aim is lost.
##   Rounds that miss land on the ground beside the player and hurt nobody (children are never
##   targets nor hit; nobody else is either).
## - **Leaves** `LEAVE_AFTER` s after the level drops below five, climbing away, gone beyond
##   `GONE_BEYOND`; back at five while leaving, it turns round. `clear()` (title, pause to the title,
##   a knock-out, an arrest, NEW GAME) takes it away at once.
## - **Obstacles** (owner, 13 Dec 2026: a helicopter that hits a building crashes and burns): the
##   wiring looks ahead along its flight and sets `avoid` when something solid is there: it climbs
##   `AVOID_CLIMB` over it. If it meets something anyway, the wiring calls `crash()`: it is &"down"
##   (no light, no sight, no fire) and no other comes for `DOWN_FOR` s.
## Every number is a game-design estimate.

const FROM_STARS := 5
const ARRIVE_FROM := 360.0
const ARRIVE_ABOVE := 22.0
const ALTITUDE := 46.0
const ORBIT_RADIUS := 38.0
## Radians a second round the orbit (about 11 m/s along it).
const ORBIT_RATE := 0.28
const CRUISE := 30.0
const ACCEL := 7.0
const LEAVE_AFTER := 4.0
const GONE_BEYOND := 420.0
## The searchlight: the spot's speed over the ground, how near the spot the player must be to be
## seen, the search circle's growth and its largest radius, metres.
const TRACK_RATE := 22.0
const SPOT_REACH := 10.0
const SEARCH_GROW := 4.0
const SEARCH_RADIUS := 45.0
const SEARCH_TURN := 0.9
## Farther than this (3D, metres) it neither sees nor fires.
const SIGHT_RANGE := 130.0
## The marksman: seen this long before aiming, the warning, the burst, the rest (seconds).
const AIM_AFTER := 1.5
const WARN := 2.5
const BURST := 5
const SHOT_EVERY := 0.2
const COOLDOWN := 6.5
const HIT_CHANCE := 0.2
const MOVING_FROM := 4.0
const MOVING_SHARE := 0.55
const VEHICLE_SHARE := 0.5
const DAMAGE := 8.0
## The player's chest above their feet, and the gun under the helicopter's nose (metres).
const CHEST := 1.3
const MUZZLE := Vector3(0.0, -0.4, -1.6)

## A downed helicopter is not replaced for this long (seconds).
const DOWN_FOR := 90.0
## How much higher it flies while something solid is ahead (metres).
const AVOID_CLIMB := 24.0

## &"none", &"arriving", &"orbit", &"leaving", &"down" (crashed).
var state: StringName = &"none"
## Seconds left climbing over something ahead (the wiring's look-ahead sets it).
var avoid := 0.0
var _down_left := 0.0
## &"watch", &"warn", &"burst", &"cool" (the marksman).
var phase: StringName = &"watch"
var position := Vector3.ZERO
var velocity := Vector3.ZERO
var heading := 0.0
## Roll into its turn (radians, drawn only).
var bank := 0.0
## The searchlight's spot on the ground (world metres; y the ground height).
var light := Vector3.ZERO
var sees := false
var seen_for := 0.0
var since_seen := 99.0
## Where it looks for the player (world x, z).
var focus := Vector2.INF
## Rounds fired and rounds that hit (tests).
var shots := 0
var hits := 0
var _phase_t := 0.0
var _shot_in := 0.0
var _left_in_burst := 0
var _below_for := 0.0
var _orbit_a := 0.0
var _search_a := 0.0
## Seconds into the present search (the circle grows from 6 m with it).
var _search_t := 0.0
var _last_hint := Vector2.INF
var _rng := RandomNumberGenerator.new()


func _init(seed_value: int = 5150) -> void:
	_rng.seed = seed_value


func active() -> bool:
	return state != &"none" and state != &"down"


## It crashed (its wreck is the wiring's); no other comes for `DOWN_FOR` s.
func downed() -> bool:
	return state == &"down"


## It met a building or the ground: down, nothing more of its rules until `DOWN_FOR` has passed.
func crash() -> void:
	if not active():
		return
	state = &"down"
	phase = &"watch"
	sees = false
	seen_for = 0.0
	since_seen = 99.0
	avoid = 0.0
	_phase_t = 0.0
	_left_in_burst = 0
	_down_left = DOWN_FOR


## Gone at once, nothing left (title, respawn, arrest, NEW GAME).
func clear() -> void:
	state = &"none"
	phase = &"watch"
	sees = false
	seen_for = 0.0
	since_seen = 99.0
	focus = Vector2.INF
	velocity = Vector3.ZERO
	bank = 0.0
	avoid = 0.0
	_down_left = 0.0
	_phase_t = 0.0
	_left_in_burst = 0
	_below_for = 0.0
	_search_t = 0.0
	_last_hint = Vector2.INF


## The warning's progress, 0..1 (the spot turns red as it fills); 0 when not aiming.
func aiming() -> float:
	if phase == &"warn":
		return clampf(_phase_t / WARN, 0.0, 1.0)
	return 1.0 if phase == &"burst" else 0.0


## The chance one round hits now: `speed` m/s, `in_vehicle` the player sits in one.
static func hit_chance(speed: float, in_vehicle: bool) -> float:
	var c := HIT_CHANCE
	if speed > MOVING_FROM:
		c *= MOVING_SHARE
	if in_vehicle:
		c *= VEHICLE_SHARE
	return c


## One step. `player`: the feet (world x, height, z); `hint`: where the ground police last saw them
## (INF: nowhere); `sight(from: Vector3, to: Vector3) -> bool`: nothing solid between two world
## points (invalid: always clear). Returns the events: {type: "arrived"|"warn"|"left"} and
## {type: "shot", from: Vector3, to: Vector3, hit: bool}.
func step(dt: float, stars: int, player: Vector3, speed: float, in_vehicle: bool, hint: Vector2, sight: Callable) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	var at := Vector2(player.x, player.z)
	if state == &"down":
		_down_left -= dt
		if _down_left > 0.0:
			return events
		state = &"none"
	if stars >= FROM_STARS:
		_below_for = 0.0
		if state == &"none":
			_arrive(player)
		elif state == &"leaving":
			state = &"arriving"
	elif state != &"none":
		_below_for += dt
		if state != &"leaving" and _below_for >= LEAVE_AFTER:
			state = &"leaving"
			phase = &"watch"
			_phase_t = 0.0
	if state == &"none":
		return events
	if focus == Vector2.INF:
		focus = hint if hint != Vector2.INF else at
	if hint != Vector2.INF and hint != _last_hint and not sees:
		# The ground police saw the player somewhere new: look there.
		focus = hint
	_last_hint = hint
	_fly(dt, player)
	if state == &"leaving":
		sees = false
		if Vector2(position.x - at.x, position.z - at.y).length() > GONE_BEYOND:
			clear()
			events.append({"type": "left"})
		return events
	if state == &"arriving" and Vector2(position.x - focus.x, position.z - focus.y).length() < ORBIT_RADIUS * 1.6:
		state = &"orbit"
		events.append({"type": "arrived"})
	_light_step(dt, player, sight)
	if state == &"orbit":
		_marksman(dt, player, speed, in_vehicle, sight, events)
	return events


func _arrive(player: Vector3) -> void:
	var a := _rng.randf() * TAU
	position = Vector3(player.x + cos(a) * ARRIVE_FROM, player.y + ALTITUDE + ARRIVE_ABOVE, player.z + sin(a) * ARRIVE_FROM)
	velocity = Vector3.ZERO
	heading = atan2(-(player.x - position.x), -(player.z - position.z))
	light = Vector3(player.x, player.y, player.z) + Vector3(cos(a), 0.0, sin(a)) * 30.0
	_orbit_a = a
	_search_t = 0.0
	state = &"arriving"
	phase = &"watch"
	sees = false
	seen_for = 0.0
	since_seen = 99.0


## Toward its place on the orbit (or away, leaving), at most CRUISE, turning its nose the way it
## flies; a bank into the turn for the eye.
func _fly(dt: float, player: Vector3) -> void:
	var target := Vector3.ZERO
	if state == &"leaving":
		var away := Vector2(position.x - player.x, position.z - player.z)
		away = away.normalized() if away.length() > 1.0 else Vector2(1.0, 0.0)
		target = Vector3(position.x + away.x * 200.0, player.y + ALTITUDE + 40.0, position.z + away.y * 200.0)
	else:
		_orbit_a = fposmod(_orbit_a + ORBIT_RATE * dt, TAU)
		target = Vector3(focus.x + cos(_orbit_a) * ORBIT_RADIUS, player.y + ALTITUDE, focus.y + sin(_orbit_a) * ORBIT_RADIUS)
	if avoid > 0.0:
		avoid -= dt
		target.y = maxf(target.y, position.y) + AVOID_CLIMB
	var to := target - position
	var want := to * 0.6
	if want.length() > CRUISE:
		want = want.normalized() * CRUISE
	var before := velocity
	velocity = velocity.move_toward(want, ACCEL * dt)
	position += velocity * dt
	var flat := Vector2(velocity.x, velocity.z)
	var face := heading
	if flat.length() > 3.0:
		face = atan2(-flat.x, -flat.y)
	elif focus != Vector2.INF:
		face = atan2(-(focus.x - position.x), -(focus.y - position.z))
	var turn := wrapf(face - heading, -PI, PI)
	heading = wrapf(heading + clampf(turn, -1.2 * dt, 1.2 * dt), -PI, PI)
	# Bank from the sideways acceleration (right is +X of the heading).
	var acc := (velocity - before) / maxf(dt, 0.0001)
	var right := Vector3(cos(heading), 0.0, -sin(heading))
	var want_bank := clampf(-acc.dot(right) * 0.05, -0.35, 0.35)
	bank = lerpf(bank, want_bank, minf(1.0, dt * 2.0))


## The spot follows the player while seen, else sweeps round the last place; sight needs the spot
## on them, the range and a clear line.
func _light_step(dt: float, player: Vector3, sight: Callable) -> void:
	var at := Vector2(player.x, player.z)
	var goal := at
	if since_seen > 1.0:
		_search_t += dt
		_search_a = fposmod(_search_a + SEARCH_TURN * dt, TAU)
		var r := minf(SEARCH_RADIUS, 6.0 + SEARCH_GROW * _search_t)
		goal = focus + Vector2(cos(_search_a), sin(_search_a)) * r
	else:
		_search_t = 0.0
	var spot := Vector2(light.x, light.z)
	spot = spot.move_toward(goal, TRACK_RATE * dt)
	light = Vector3(spot.x, player.y, spot.y)
	var chest := player + Vector3(0.0, CHEST, 0.0)
	var in_range := position.distance_to(chest) <= SIGHT_RANGE
	if not in_range:
		# Too far to look yet (flying in): the search starts once it is near enough to see.
		_search_t = 0.0
	var near := spot.distance_to(at) <= SPOT_REACH and in_range
	sees = near and _clear(sight, muzzle(), chest)
	if sees:
		seen_for += dt
		since_seen = 0.0
		focus = at
	else:
		seen_for = 0.0
		since_seen += dt


func _marksman(dt: float, player: Vector3, speed: float, in_vehicle: bool, sight: Callable, events: Array[Dictionary]) -> void:
	_phase_t += dt
	match phase:
		&"watch":
			if seen_for >= AIM_AFTER:
				phase = &"warn"
				_phase_t = 0.0
				events.append({"type": "warn"})
		&"warn":
			if not sees:
				# Lost during the warning: the aim runs back down, then it watches again.
				_phase_t = maxf(0.0, _phase_t - dt * 3.0)
				if _phase_t <= 0.0:
					phase = &"watch"
			elif _phase_t >= WARN:
				phase = &"burst"
				_phase_t = 0.0
				_left_in_burst = BURST
				_shot_in = 0.0
		&"burst":
			_shot_in -= dt
			if _shot_in <= 0.0 and _left_in_burst > 0:
				_shot_in = SHOT_EVERY
				_left_in_burst -= 1
				events.append(_shoot(player, speed, in_vehicle, sight))
			if _left_in_burst <= 0:
				phase = &"cool"
				_phase_t = 0.0
		&"cool":
			if _phase_t >= COOLDOWN:
				phase = &"watch"
				_phase_t = 0.0


func _shoot(player: Vector3, speed: float, in_vehicle: bool, sight: Callable) -> Dictionary:
	shots += 1
	var from := muzzle()
	var chest := player + Vector3(0.0, CHEST, 0.0)
	var clear := _clear(sight, from, chest)
	var hit := clear and _rng.randf() < hit_chance(speed, in_vehicle)
	var to := chest
	if not hit:
		# A miss strikes the ground beside the player (or whatever covers them).
		var a := _rng.randf() * TAU
		var r := 1.2 + _rng.randf() * 2.4
		to = Vector3(player.x + cos(a) * r, player.y, player.z + sin(a) * r)
	else:
		hits += 1
	return {"type": "shot", "from": from, "to": to, "hit": hit, "covered": not clear}


## The gun under the nose, world metres.
func muzzle() -> Vector3:
	var b := Basis(Vector3.UP, heading)
	return position + b * MUZZLE


static func _clear(sight: Callable, a: Vector3, b: Vector3) -> bool:
	return not sight.is_valid() or bool(sight.call(a, b))
