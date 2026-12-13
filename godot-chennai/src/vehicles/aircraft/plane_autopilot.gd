class_name PlaneAutopilot
extends RefCounted
## An AI pilot for a `PlaneFlight` (decision G-2003; contract `docs/airport_contract.md` Part A).
## Pure logic: it reads the aeroplane's state and the position it is given, and sets only what a
## pilot would (stick, rudder, throttle, brakes, flaps, gear), so AI traffic obeys the same physics
## as the player. Call `step(dt, pos, agl)` each physics step (or `update` and then
## `flight.step(dt, stick, rudder, agl)` yourself).
##
## Phases (`phase`): &"idle" (parked, brakes on), &"taxi" (follows `taxi(path)` with a speed limit,
## slower in turns, stops at the end: &"stopped"), &"takeoff_roll" (full power along the runway's
## centreline, rotates at `PlaneFlight.v_rotate`), &"climb" (the climb-out, upwind leg), &"circuit"
## (a rectangular circuit: crosswind, downwind, base), &"final" (the 3 degree glide path to an aim
## point past the threshold), &"flare", &"rollout" (brakes, centreline, until stopped: &"stopped"),
## &"go_around" (power, climb, then a new circuit), &"cruise" (departed: holds the runway heading
## and `cruise_height`), &"crashed".
## Runways: `set_runway(threshold, heading_deg, length)` or `set_runway_end(runway, ident, y)` with
## an `AirportData` runway. Positions are scene metres; heights are above the threshold.
## Every number is a game-design estimate.

## The glide path (3 degrees).
const GLIDE := 0.05236

var flight: PlaneFlight
var phase: StringName = &"idle"
## Outputs for `flight.step`.
var stick := Vector2.ZERO
var rudder := 0.0
## &"circuit" (fly a circuit and land again) or &"depart" (climb away on the runway heading).
var after_takeoff: StringName = &"circuit"
## -1 left-hand circuit (the usual), +1 right-hand.
var circuit_side := -1.0

# Per-type numbers.
var taxi_speed := 7.0
var turn_speed := 3.0
var lookahead := 6.0
var v_climb := 32.0
var v_circuit := 33.0
var v_approach := 27.0
var v_depart := 50.0
var rotate_pitch := 0.14
var circuit_height := 150.0
var circuit_offset := 700.0
var upwind_extra := 400.0
var final_length := 1500.0
var flare_height := 5.0
var aim_distance := 150.0
var max_bank := 0.44
var cruise_height := 300.0
var brake_level := 0.7
## The sink rate the flare aims for at the ground (m/s).
var touchdown_sink := 0.6
var cross_gain := 0.008

# The runway.
var threshold := Vector3.ZERO
var runway_heading := 0.0
var runway_dir := Vector3(0.0, 0.0, -1.0)
var runway_right := Vector3(1.0, 0.0, 0.0)
var runway_length := 1500.0

var _path: Array[Vector3] = []
var _path_i := 0
## Legs in runway frame: x along the runway from the threshold, y height, z right of the centreline.
var _legs: Array[Vector3] = []
var _kinds: Array[StringName] = []
var _leg := 0
var _leg_start := Vector3.ZERO
var _thr_trim := 0.3
var _rollout_t := 0.0
## Where it is in runway frame (set by `update`).
var _here := Vector3.ZERO


func _init(f: PlaneFlight) -> void:
	flight = f
	flight.deadzone = 0.0
	if f.type == &"airliner":
		taxi_speed = 9.0
		turn_speed = 4.0
		lookahead = 18.0
		v_climb = 85.0
		v_circuit = 85.0
		v_approach = 68.0
		v_depart = 120.0
		rotate_pitch = 0.14
		circuit_height = 450.0
		circuit_offset = 3500.0
		upwind_extra = 1500.0
		final_length = 7000.0
		flare_height = 12.0
		aim_distance = 300.0
		max_bank = 0.5
		cruise_height = 900.0
		brake_level = 0.6
		touchdown_sink = 1.0
		cross_gain = 0.003


## The runway to use: its landing threshold (scene point on the ground), heading (degrees
## clockwise from north, the way aircraft land and take off) and length (metres).
func set_runway(at: Vector3, heading_deg: float, length: float) -> void:
	threshold = at
	runway_heading = deg_to_rad(heading_deg)
	runway_dir = Vector3(sin(runway_heading), 0.0, -cos(runway_heading))
	runway_right = Vector3(-runway_dir.z, 0.0, runway_dir.x)
	runway_length = length


## From an `AirportData` runway (`ends: [{ident, threshold: Vector2 (x, z), heading_deg}]`,
## `length`): the end called `ident`, its threshold at height `y`. False when there is no such end.
func set_runway_end(runway: Dictionary, ident: String, y: float) -> bool:
	for e: Dictionary in runway.get("ends", []):
		if str(e.get("ident", "")) != ident:
			continue
		var t: Variant = e.get("threshold", Vector2.ZERO)
		var p := Vector2.ZERO
		if t is Vector2:
			p = t as Vector2
		elif t is Array and (t as Array).size() >= 2:
			p = Vector2(float((t as Array)[0]), float((t as Array)[1]))
		set_runway(Vector3(p.x, y, p.y), float(e.get("heading_deg", 0.0)), float(runway.get("length", 1500.0)))
		return true
	return false


## Runway frame of a scene point: x along, y height above the threshold, z right of the centreline.
func runway_frame(p: Vector3) -> Vector3:
	var d := p - threshold
	return Vector3(d.dot(runway_dir), d.y, d.dot(runway_right))


func world_point(r: Vector3) -> Vector3:
	return threshold + runway_dir * r.x + runway_right * r.z + Vector3(0.0, r.y, 0.0)


## Taxi along `path` (scene points) and stop at its end.
func taxi(path: Array[Vector3]) -> void:
	_path = path.duplicate()
	_path_i = 0
	phase = &"taxi" if not _path.is_empty() else &"stopped"


## Take off from where it stands (lined up on the runway set), then `then` (&"circuit" or &"depart").
func take_off(then: StringName = &"circuit") -> void:
	after_takeoff = then
	flight.engine_on = true
	_thr_trim = 1.0
	phase = &"takeoff_roll"


## Land on the runway set from `at` (its scene position now): in the air it joins the circuit (or,
## `straight_in`, flies to a point on the extended centreline and down the glide path).
func land(at: Vector3, straight_in: bool = false) -> void:
	if flight.on_ground:
		return
	_here = runway_frame(at)
	_legs.clear()
	_kinds.clear()
	if straight_in:
		_add_leg(Vector3(-final_length, _glide_height(-final_length), 0.0), &"base")
	else:
		var s := circuit_side
		var on_downwind_side := _here.z * s > circuit_offset * 0.3 and _here.x > -final_length * 0.8
		if not on_downwind_side:
			_add_leg(Vector3(runway_length + upwind_extra, circuit_height, s * circuit_offset), &"crosswind")
		_add_leg(Vector3(-final_length, circuit_height, s * circuit_offset), &"downwind")
		_add_leg(Vector3(-final_length, _glide_height(-final_length), 0.0), &"base")
	_add_leg(Vector3.ZERO, &"final")
	_leg = 0
	_leg_start = _here
	phase = &"circuit"


## Abandon the approach: full power, climb straight ahead, then a new circuit and landing.
func go_around() -> void:
	if flight.on_ground or flight.crashed:
		return
	_legs.clear()
	_kinds.clear()
	var a := maxf(_here.x + 1000.0, runway_length + upwind_extra)
	_circuit_legs(a)
	_leg = 0
	_leg_start = _here
	_thr_trim = 1.0
	phase = &"go_around"


func stopped() -> bool:
	return phase == &"stopped" or phase == &"idle"


## Sets the controls for this step; `pos` the scene position, `agl` metres above the ground.
func update(dt: float, pos: Vector3, agl: float) -> void:
	_here = runway_frame(pos)
	stick = Vector2.ZERO
	rudder = 0.0
	if flight.crashed:
		phase = &"crashed"
	match phase:
		&"taxi":
			_taxi(dt, pos)
		&"takeoff_roll":
			_takeoff_roll(dt)
		&"climb", &"circuit", &"go_around", &"cruise":
			_follow_legs(dt, agl)
		&"final":
			_final(dt, agl)
		&"flare":
			_flare(dt, agl)
		&"rollout":
			_rollout(dt)
		_:
			flight.throttle = 0.0
			flight.brakes = 1.0 if flight.on_ground else 0.0


## `update`, then the flight model's step; returns the velocity to move with.
func step(dt: float, pos: Vector3, agl: float) -> Vector3:
	update(dt, pos, agl)
	return flight.step(dt, stick, rudder, agl)


func _glide_height(along: float) -> float:
	return maxf(0.0, aim_distance - along) * tan(GLIDE)


func _add_leg(r: Vector3, kind: StringName) -> void:
	_legs.append(r)
	_kinds.append(kind)


func _circuit_legs(upwind_end: float) -> void:
	var s := circuit_side
	_add_leg(Vector3(upwind_end, circuit_height, 0.0), &"upwind")
	_add_leg(Vector3(upwind_end, circuit_height, s * circuit_offset), &"crosswind")
	_add_leg(Vector3(-final_length, circuit_height, s * circuit_offset), &"downwind")
	_add_leg(Vector3(-final_length, _glide_height(-final_length), 0.0), &"base")
	_add_leg(Vector3.ZERO, &"final")


# --- ground ---


func _ground_speed_to(dt: float, want: float) -> void:
	var gs := flight.ground_speed()
	var err := want - gs
	_thr_trim = clampf(_thr_trim + err * 0.05 * dt, 0.0, 0.6)
	flight.throttle = clampf(_thr_trim + err * 0.15, 0.0, 1.0) if want > 0.0 else 0.0
	flight.brakes = clampf(-err * 0.4, 0.0, 1.0) if err < -0.4 or want <= 0.0 else 0.0
	if want <= 0.0:
		flight.brakes = 1.0


func _steer_to_heading(want: float) -> void:
	var err := wrapf(want - deg_to_rad(flight.heading_deg()), -PI, PI)
	rudder = clampf(err * 2.5, -1.0, 1.0)


func _taxi(dt: float, pos: Vector3) -> void:
	flight.engine_on = true
	flight.flaps = 0
	var here := Vector2(pos.x, pos.z)
	var last := _path.size() - 1
	while _path_i < last and here.distance_to(Vector2(_path[_path_i].x, _path[_path_i].z)) < lookahead:
		_path_i += 1
	var target := Vector2(_path[_path_i].x, _path[_path_i].z)
	var to := target - here
	var want_h := atan2(to.x, -to.y)
	var err := wrapf(want_h - deg_to_rad(flight.heading_deg()), -PI, PI)
	_steer_to_heading(want_h)
	var want_v := taxi_speed if absf(err) < 0.25 else turn_speed
	# Slow for the corner ahead.
	if _path_i < last:
		var nxt := Vector2(_path[_path_i + 1].x, _path[_path_i + 1].z)
		var turn := absf(wrapf(atan2((nxt - target).x, -(nxt - target).y) - want_h, -PI, PI))
		if turn > 0.5 and to.length() < lookahead * 2.0:
			want_v = minf(want_v, lerpf(taxi_speed, turn_speed, clampf((turn - 0.5) / 0.8, 0.0, 1.0)))
	else:
		want_v = minf(want_v, sqrt(2.0 * 0.6 * maxf(to.length() - 1.0, 0.0)))
		if to.length() < 1.5 or (to.length() < lookahead and absf(err) > 1.6):
			phase = &"stopped"
			want_v = 0.0
	_ground_speed_to(dt, want_v)


func _centreline_heading(gain: float, limit: float) -> float:
	return runway_heading - clampf(_here.z * gain, -limit, limit)


func _takeoff_roll(_dt: float) -> void:
	flight.engine_on = true
	flight.throttle = 1.0
	flight.brakes = 0.0
	flight.flaps = 1
	_steer_to_heading(_centreline_heading(0.05, 0.25))
	if flight.airspeed >= PlaneFlight.v_rotate(flight.type) or flight.pitch > 0.01:
		stick.y = clampf((rotate_pitch - flight.pitch) * 1.5 / flight.pitch_rate, -1.0, 1.0)
	if not flight.on_ground:
		_legs.clear()
		_kinds.clear()
		if after_takeoff == &"depart":
			_add_leg(Vector3(runway_length + 200000.0, cruise_height, 0.0), &"depart")
		else:
			_circuit_legs(runway_length + upwind_extra)
		_leg = 0
		_leg_start = _here
		phase = &"climb"


# --- air ---


func _speed_to(dt: float, want: float) -> void:
	var err := want - flight.airspeed
	var ki := 0.02 if flight.type == &"airliner" else 0.04
	var kp := 0.04 if flight.type == &"airliner" else 0.08
	_thr_trim = clampf(_thr_trim + err * ki * dt, 0.0, 1.0)
	flight.throttle = clampf(_thr_trim + err * kp, 0.0, 1.0)


## Pitch for a vertical speed `vy` (m/s, up +). The climb is traded for speed: full climb at `v_ref`,
## none at 1.2 x the stall speed, and below that it noses down.
func _pitch_for_vy(want_vy: float, v_ref: float) -> void:
	var sp := maxf(flight.airspeed, 1.0)
	var v_min := flight.stall_speed() * 1.2
	var vy := want_vy
	if vy > 0.0:
		vy *= clampf((sp - v_min) / maxf(v_ref - v_min, 1.0), 0.0, 1.0)
	if sp < v_min:
		vy = minf(vy, (sp - v_min) * 0.8)
	var gamma := asin(clampf(vy / sp, -0.3, 0.3))
	var want := gamma + flight.alpha_for_level(sp, flight.roll) + clampf((vy - flight.velocity.y) * 0.03, -0.12, 0.12)
	want = clampf(want, -0.25, 0.3)
	stick.y = clampf((want - flight.pitch) * 1.5 / flight.pitch_rate, -1.0, 1.0)


func _track_heading() -> float:
	var v := flight.velocity
	if Vector2(v.x, v.z).length() > 5.0:
		return atan2(v.x, -v.z)
	return deg_to_rad(flight.heading_deg())


func _bank_to(want_heading: float, bank_limit: float) -> void:
	var err := wrapf(want_heading - _track_heading(), -PI, PI)
	var bank := clampf(err * 1.5, -bank_limit, bank_limit)
	stick.x = clampf((bank - flight.roll) * 2.0 / flight.roll_rate, -1.0, 1.0)


func _turn_radius() -> float:
	var v := maxf(flight.airspeed, 10.0)
	return v * v / (PlaneFlight.GRAVITY * tan(max_bank))


func _follow_legs(dt: float, agl: float) -> void:
	if _leg >= _legs.size():
		phase = &"final"
		_final(dt, agl)
		return
	var to := _legs[_leg]
	var from := _legs[_leg - 1] if _leg > 0 else _leg_start
	var kind := _kinds[_leg]
	var d := Vector2(to.x - from.x, to.z - from.z)
	var leg_len := maxf(d.length(), 1.0)
	d /= leg_len
	var n := Vector2(-d.y, d.x)
	var rel := Vector2(_here.x - from.x, _here.z - from.z)
	var cross := rel.dot(n)
	var remaining := Vector2(to.x - _here.x, to.z - _here.z).dot(d)
	var world_d := runway_dir * d.x + runway_right * d.y
	var track := atan2(world_d.x, -world_d.z)
	_bank_to(track - clampf(cross * cross_gain, -0.7, 0.7), max_bank)
	# Height: climb to a higher target at once; a lower one is planned along the leg.
	var want_h := to.y
	if to.y < from.y:
		want_h = lerpf(from.y, to.y, clampf(1.0 - remaining / leg_len, 0.0, 1.0))
	var want_v := v_circuit
	match kind:
		&"upwind", &"crosswind":
			want_v = v_climb
			flight.flaps = 1 if agl < circuit_height * 0.5 else 0
			if agl > 15.0 and flight.velocity.y > 1.0:
				flight.gear_down = false
			if phase == &"climb" or phase == &"go_around":
				if _here.y > circuit_height * 0.5 or kind == &"crosswind":
					phase = &"circuit"
		&"downwind":
			flight.flaps = 1
			flight.gear_down = true
		&"base":
			want_v = v_approach + 4.0
			flight.flaps = 2
			flight.gear_down = true
		&"depart":
			want_v = v_depart
			flight.flaps = 1 if agl < 100.0 else 0
			if agl > 15.0 and flight.velocity.y > 1.0:
				flight.gear_down = false
			if _here.y > cruise_height - 20.0:
				phase = &"cruise"
	var climb := 6.0 if flight.type == &"light" else 12.0
	_pitch_for_vy(clampf((want_h - _here.y) * 0.2, -6.0, climb), want_v)
	if phase == &"go_around" or phase == &"climb":
		flight.throttle = 1.0
		_thr_trim = 1.0
	else:
		_speed_to(dt, want_v)
	# Next leg: begin the turn a turn's lead before the corner.
	var lead := 0.0
	if _leg + 1 < _legs.size():
		var nxt := _legs[_leg + 1]
		var d2 := Vector2(nxt.x - to.x, nxt.z - to.z).normalized()
		var turn := absf(d.angle_to(d2))
		lead = minf(_turn_radius() * tan(turn * 0.5), leg_len * 0.5)
	elif kind == &"base":
		lead = minf(_turn_radius(), leg_len * 0.5)
	if remaining < lead or remaining < 0.0:
		_leg += 1
		if _leg < _legs.size() and _kinds[_leg] == &"final":
			phase = &"final"


func _final(dt: float, agl: float) -> void:
	flight.flaps = 2
	flight.gear_down = true
	var glide_h := _glide_height(_here.x)
	var gs := flight.ground_speed()
	var want_vy := -gs * tan(GLIDE) + clampf((glide_h - _here.y) * 0.25, -3.0, 3.0)
	_pitch_for_vy(want_vy, v_approach)
	_speed_to(dt, v_approach)
	_bank_to(_centreline_heading(cross_gain * 3.0, 0.5), max_bank)
	if agl <= flare_height:
		phase = &"flare"
	elif agl < 60.0 and absf(_here.z) > 40.0:
		go_around()
	elif _here.x > runway_length * 0.4:
		go_around()


func _flare(_dt: float, agl: float) -> void:
	flight.throttle = 0.0
	_thr_trim = 0.0
	var gs := flight.ground_speed()
	var glide_sink := gs * tan(GLIDE)
	var a := clampf(agl / flare_height, 0.0, 1.0)
	_pitch_for_vy(-lerpf(touchdown_sink, glide_sink, a), v_approach)
	_bank_to(_centreline_heading(cross_gain * 3.0, 0.15), 0.08)
	if flight.on_ground:
		_rollout_t = 0.0
		phase = &"rollout"
	elif _here.x > runway_length * 0.6:
		go_around()


func _rollout(dt: float) -> void:
	_rollout_t += dt
	flight.throttle = 0.0
	_thr_trim = 0.0
	flight.brakes = clampf((_rollout_t - 1.0) * 0.5, 0.0, brake_level)
	_steer_to_heading(_centreline_heading(0.05, 0.2))
	if flight.ground_speed() < 0.3:
		flight.brakes = 1.0
		flight.flaps = 0
		phase = &"stopped"
