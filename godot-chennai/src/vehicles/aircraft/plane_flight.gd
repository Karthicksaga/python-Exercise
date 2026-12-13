class_name PlaneFlight
extends RefCounted
## An aeroplane's flight model, real but arcade-friendly (decision G-2001; contract
## `docs/airport_contract.md` Part A). Pure logic, scene metres (+Y up, nose -Z), like `HeliFlight`:
## the body (`PlayerPlane`) or an AI view moves by the velocity `step` returns.
##
## - **Thrust** from `throttle` (0..1, the engine spooling after it over `spool_time`), fading with
##   speed (propeller more than jet); none when `engine_on` is false.
## - **Lift** = K * airspeed^2 * CL(alpha): CL rises with the angle of attack (`alpha`, the nose above
##   the flight path) up to `ALPHA_STALL`, then the wing **stalls**: lift drops to `STALL_CL_SHARE`
##   and the nose falls by itself (forgiving: no spin, it recovers once alpha is back under the
##   stall by `RECOVER_MARGIN`). `stall_warning` sounds `WARN_MARGIN` before. K is set so that the
##   clean wing holds 1 g at exactly `v_stall`; **flaps** add CL (lower stall speed) and drag.
## - **Drag**: parasite (computed so full throttle tops out at `v_max`), induced (CL^2), flaps, gear.
##   Ground effect: within half a wingspan of the ground lift +10 % and induced drag -40 %.
## - **Stick** (x roll right, y pitch: pull = nose up) commands roll and pitch rates; **released**,
##   the wings level and the nose eases to the attitude that holds height (capped short of a stall,
##   so a released stick never stalls it: at low speed it sinks instead). **Coordinated turns**:
##   banked lift turns the flight path and the nose weathervanes after it; a keel force kills
##   sideslip; the rudder adds a little yaw in the air.
## - **Ground**: wheels roll along the nose (no side slip), rolling friction, `brakes`, nose-wheel
##   steering by `rudder` (full at taxi speed, a tenth of it near rotation); the nose lifts only from
##   0.8 `v_rotate` (elevator authority) up to `tail_strike`. It leaves the ground when lift beats
##   weight (`takeoff`).
## - **Touchdown** (predicted one step ahead from `agl`): `touchdown`, `hard_landing` or `crash` by
##   sink rate, gear (belly landings), bank (wing strike) and a nose-down attitude.
## Events: `last_event` holds the strongest event of the last step (&"" when none).
## Attitude: `pitch` nose up +, `roll` right wing down +, `yaw` as `HeliFlight` (0 = north, -Z;
## heading in degrees clockwise = -yaw). Every number is a game-design estimate; the light
## aircraft's speeds are its manifest's `flight` block.

const GRAVITY := 9.81
const STICK_DEADZONE := 0.08
## Gear contact: closer than this to the ground (metres) is on it.
const CONTACT := 0.05
## Lift curve (per radian), the same for both types; flaps add `FLAP_CL` per notch.
const CL0 := 0.25
const CL_SLOPE := 4.8
const ALPHA_STALL := 0.2618
const WARN_MARGIN := 0.06
const RECOVER_MARGIN := 0.035
const STALL_CL_SHARE := 0.65
## Nose drop while stalled (rad/s) and the pull authority left (forgiving recovery).
const STALL_DROP := 0.35
const STALL_PULL := 0.5
const FLAP_CL: Array[float] = [0.0, 0.3, 0.6]
## Weathervane (nose to flight path, 1/s) and keel (sideslip decay, 1/s).
const WEATHERVANE := 4.0
const KEEL := 1.5
const AUTO_LEVEL_ROLL := 1.6
const AUTO_LEVEL_PITCH := 1.8
const PITCH_MIN := -0.6
const PITCH_MAX := 0.6
const EVENT_RANK: Dictionary[StringName, int] = {
	&"": 0, &"stall_warning": 1, &"stall": 2, &"takeoff": 3, &"touchdown": 4, &"hard_landing": 5, &"crash": 6,
}

var type: StringName = &"light"
var velocity := Vector3.ZERO
var yaw := 0.0
var pitch := 0.0
var roll := 0.0
## What the pilot sets (0..1), and what the engine gives (spools after it).
var throttle := 0.0
var thrust_level := 0.0
var engine_on := false
var on_ground := true
## Set by the pilot; the light aircraft's gear is fixed (always down); it never retracts on the ground.
var gear_down := true
## 0 up .. 1 down and locked (moves over `gear_time`).
var gear_position := 1.0
## Notches 0..2 and where the flaps are (0..1).
var flaps := 0
var flap_position := 0.0
var brakes := 0.0
var stalled := false
var stall_warning := false
var crashed := false
var airspeed := 0.0
## Angle of attack (rad) and sideslip of the last step.
var alpha := 0.0
var beta := 0.0
var last_event: StringName = &""
## The last touchdown's sink rate (m/s) and kind.
var last_sink := 0.0
## AI pilots set 0 (a stick of 0.02 means 0.02); people's thumbs get the deadzone.
var deadzone := STICK_DEADZONE

# Per-type numbers (for_type).
var v_stall_clean := 24.0
var v_rotate_speed := 28.0
var v_cruise := 58.0
var v_max := 64.0
var thrust0 := 2.9
var thrust_fade := 0.45
var spool_time := 1.0
var k_induced := 0.05
var flap_cd: Array[float] = [0.0, 0.02, 0.045]
var gear_cd := 0.0
var retractable := false
var gear_time := 1.0
var flap_time := 2.0
var pitch_rate := 0.6
var roll_rate := 1.2
var max_bank := 1.05
var brake_decel := 3.5
var roll_friction := 0.025
var wheelbase := 1.55
var max_steer := 0.52
var hard_sink := 3.0
var crash_sink := 6.0
var wing_strike := 0.45
var max_load := 4.0
var tail_strike := 0.2
var span := 11.1
## Lift factor K (1/m) and parasite drag CD0, derived.
var lift_k := 0.0
var cd0 := 0.03

var _pitch_rate_now := 0.0
var _roll_rate_now := 0.0


## A ready flight model for `type`: &"light" (the high-wing light aircraft) or &"airliner".
static func for_type(t: StringName) -> PlaneFlight:
	var f := PlaneFlight.new()
	f.type = t
	if t == &"airliner":
		f.v_stall_clean = 60.0
		f.v_rotate_speed = 75.0
		f.v_cruise = 220.0
		f.v_max = 240.0
		f.thrust0 = 3.0
		f.thrust_fade = 0.2
		f.spool_time = 4.0
		f.k_induced = 0.045
		f.flap_cd = [0.0, 0.02, 0.05]
		f.gear_cd = 0.015
		f.retractable = true
		f.gear_time = 8.0
		f.flap_time = 6.0
		f.pitch_rate = 0.25
		f.roll_rate = 0.5
		f.max_bank = 0.6
		f.brake_decel = 3.0
		f.wheelbase = 12.7
		f.max_steer = 0.78
		f.hard_sink = 3.0
		f.crash_sink = 5.5
		f.wing_strike = 0.3
		f.max_load = 2.5
		f.tail_strike = 0.2
		f.span = 34.6
	f._derive()
	return f


static func v_rotate(t: StringName) -> float:
	return 75.0 if t == &"airliner" else 28.0


## The clean (flaps up) stall speed in level flight.
static func v_stall(t: StringName) -> float:
	return 60.0 if t == &"airliner" else 24.0


## Heading (degrees clockwise from north) <-> yaw.
static func yaw_for_heading(heading_deg: float) -> float:
	return wrapf(-deg_to_rad(heading_deg), -PI, PI)


func heading_deg() -> float:
	return fposmod(-rad_to_deg(yaw), 360.0)


func _derive() -> void:
	lift_k = GRAVITY / (v_stall_clean * v_stall_clean * cl_max(0.0))
	var q := lift_k * v_max * v_max
	var cl := GRAVITY / q
	var thrust := thrust0 * maxf(0.0, 1.0 - thrust_fade)
	cd0 = maxf(0.005, thrust / q - k_induced * cl * cl)
	gear_position = 1.0
	gear_down = true


static func flap_extra(position: float) -> float:
	var x := clampf(position, 0.0, 1.0) * 2.0
	var i := mini(int(x), 1)
	return lerpf(FLAP_CL[i], FLAP_CL[i + 1], x - float(i))


func cl_max(position: float) -> float:
	return CL0 + flap_extra(position) + CL_SLOPE * ALPHA_STALL


## Level-flight stall speed with the flaps where they are now (or at `notch` 0..2).
func stall_speed(notch: int = -1) -> float:
	var pos := flap_position if notch < 0 else clampf(float(notch) / 2.0, 0.0, 1.0)
	return v_stall_clean * sqrt(cl_max(0.0) / cl_max(pos))


func forward() -> Vector3:
	return attitude().z * -1.0


func forward_flat() -> Vector3:
	return Vector3(-sin(yaw), 0.0, -cos(yaw))


func attitude() -> Basis:
	return Basis.from_euler(Vector3(pitch, yaw, -roll))


func ground_speed() -> float:
	return Vector2(velocity.x, velocity.z).length()


func _dead(v: float) -> float:
	var c := clampf(v, -1.0, 1.0)
	if absf(c) <= deadzone:
		return 0.0
	return signf(c) * (absf(c) - deadzone) / (1.0 - deadzone)


func _event(e: StringName) -> void:
	if EVENT_RANK[e] > EVENT_RANK[last_event]:
		last_event = e


func _cl(a: float) -> float:
	var c0 := CL0 + flap_extra(flap_position)
	var top := c0 + CL_SLOPE * ALPHA_STALL
	var cl := c0 + CL_SLOPE * a
	if stalled:
		return clampf(cl, -0.6 * top, top * STALL_CL_SHARE)
	return clampf(cl, -0.6 * top, top)


## Engine thrust (m/s^2) at `speed`.
func thrust_at(speed: float) -> float:
	if not engine_on:
		return 0.0
	return thrust0 * thrust_level * maxf(0.0, 1.0 - thrust_fade * speed / v_max)


## The angle of attack that holds height at `speed` and `bank`, capped short of the stall warning.
func alpha_for_level(speed: float, bank: float) -> float:
	if speed < 1.0:
		return ALPHA_STALL - WARN_MARGIN - 0.02
	var need := GRAVITY / (lift_k * speed * speed * maxf(cos(bank), 0.5))
	var a := (need - CL0 - flap_extra(flap_position)) / CL_SLOPE
	return clampf(a, -0.1, ALPHA_STALL - WARN_MARGIN - 0.02)


## One step. `stick` x roll right / y pitch (pull = +), `rudder` -1..1 (right +), `agl` metres from
## the gear to the ground (INF unknown). Returns the velocity to move with this step.
func step(dt: float, stick: Vector2, rudder: float, agl: float) -> Vector3:
	last_event = &""
	if crashed:
		velocity = Vector3.ZERO
		return velocity
	if dt <= 0.0:
		return velocity
	var sx := _dead(stick.x)
	var sy := _dead(stick.y)
	var rud := clampf(rudder, -1.0, 1.0)
	throttle = clampf(throttle, 0.0, 1.0)
	brakes = clampf(brakes, 0.0, 1.0)
	flaps = clampi(flaps, 0, 2)
	thrust_level = move_toward(thrust_level, throttle if engine_on else 0.0, dt / spool_time)
	flap_position = move_toward(flap_position, float(flaps) / 2.0, dt / flap_time)
	if not retractable or on_ground:
		gear_down = true
	gear_position = move_toward(gear_position, 1.0 if gear_down else 0.0, dt / gear_time)
	if on_ground:
		_step_ground(dt, sy, rud, agl)
	else:
		_step_air(dt, sx, sy, rud, agl)
	if not _finite():
		# Never hand the body a NaN: drop to a safe state (should not happen; the tests check it).
		velocity = Vector3.ZERO
		pitch = 0.0
		roll = 0.0
		_pitch_rate_now = 0.0
		_roll_rate_now = 0.0
	airspeed = velocity.length()
	return velocity


func _finite() -> bool:
	return is_finite(velocity.x) and is_finite(velocity.y) and is_finite(velocity.z) \
		and is_finite(pitch) and is_finite(roll) and is_finite(yaw)


func _step_ground(dt: float, sy: float, rud: float, agl: float) -> void:
	stalled = false
	stall_warning = false
	beta = 0.0
	var gs := maxf(0.0, velocity.dot(forward_flat()))
	# Pitch: the nose lifts about the main wheels only with elevator authority (from 0.8 v_rotate).
	var auth := clampf((gs - 0.8 * v_rotate_speed) / (0.2 * v_rotate_speed), 0.0, 1.0)
	var want_rate := 0.0
	if sy > 0.0 and auth > 0.0:
		want_rate = sy * pitch_rate * auth
	elif pitch > 0.0:
		want_rate = -0.15 if sy <= 0.0 else 0.0
	_pitch_rate_now = move_toward(_pitch_rate_now, want_rate, pitch_rate * 3.0 * dt)
	pitch = clampf(pitch + _pitch_rate_now * dt, 0.0, tail_strike)
	if pitch <= 0.0 or pitch >= tail_strike:
		_pitch_rate_now = 0.0
	roll = move_toward(roll, 0.0, dt * 1.5)
	_roll_rate_now = 0.0
	alpha = pitch
	var q := lift_k * gs * gs
	var cl := _cl(alpha)
	var lift := q * cl * _ground_effect_lift(0.0)
	var drag := q * (cd0 + k_induced * cl * cl * _ground_effect_induced(0.0) + _extra_cd())
	var weight_share := clampf(1.0 - lift / GRAVITY, 0.0, 1.0)
	var friction := roll_friction if gear_position > 0.99 else 0.5
	var resist := drag + (friction * GRAVITY + brakes * brake_decel * gear_position) * weight_share
	var push := thrust_at(gs) * cos(pitch)
	if gs <= 0.001 and push <= friction * GRAVITY * weight_share:
		gs = 0.0
	else:
		gs = maxf(0.0, gs + (push - resist) * dt)
	# Nose-wheel steering: full at taxi speed, a tenth of it near rotation.
	var steer := rud * max_steer * clampf(1.0 - gs / (0.6 * v_rotate_speed), 0.1, 1.0)
	yaw = wrapf(yaw - gs * tan(steer) / wheelbase * dt, -PI, PI)
	var lift_up := q * cl * _ground_effect_lift(0.0) * cos(roll)
	if lift_up > GRAVITY + 0.05 and gs > stall_speed() * 0.9:
		on_ground = false
		velocity = forward_flat() * gs + Vector3(0.0, (lift_up - GRAVITY) * dt, 0.0)
		_event(&"takeoff")
		return
	if agl != INF and agl > 1.0:
		# Rolled off an edge: it falls.
		on_ground = false
		velocity = forward_flat() * gs
		return
	var down := 0.3
	if agl != INF and agl > 0.0:
		down += minf(agl / dt, 5.0)
	velocity = forward_flat() * gs + Vector3(0.0, -down, 0.0)


func _extra_cd() -> float:
	var x := clampf(flap_position, 0.0, 1.0) * 2.0
	var i := mini(int(x), 1)
	return lerpf(flap_cd[i], flap_cd[i + 1], x - float(i)) + gear_cd * gear_position


func _ground_effect_lift(agl: float) -> float:
	return 1.0 + 0.1 * _ground_share(agl)


func _ground_effect_induced(agl: float) -> float:
	return 1.0 - 0.4 * _ground_share(agl)


func _ground_share(agl: float) -> float:
	if agl == INF:
		return 0.0
	return clampf(1.0 - agl / (span * 0.5), 0.0, 1.0)


func _step_air(dt: float, sx: float, sy: float, rud: float, agl: float) -> void:
	var speed := velocity.length()
	var gamma := asin(clampf(velocity.y / speed, -1.0, 1.0)) if speed > 0.5 else 0.0
	# Roll: the stick's rate, or back to wings level.
	var want_roll := sx * roll_rate if sx != 0.0 else clampf(-roll * AUTO_LEVEL_ROLL, -roll_rate, roll_rate)
	_roll_rate_now = move_toward(_roll_rate_now, want_roll, roll_rate * 4.0 * dt)
	roll = clampf(roll + _roll_rate_now * dt, -max_bank, max_bank)
	# Pitch: the stick's rate (less authority when slow or stalled), or the attitude that holds height.
	var auth := clampf(speed / (stall_speed() * 1.2), 0.25, 1.0)
	var want_pitch := 0.0
	if sy != 0.0:
		want_pitch = sy * pitch_rate * auth * (STALL_PULL if stalled and sy > 0.0 else 1.0)
	else:
		# Level attitude for this speed and bank; never more than the warning's alpha above the
		# flight path (out of a dive the nose comes up as the path does), nor a hard push over.
		var hold := alpha_for_level(speed, roll) + clampf(-velocity.y * 0.02, -0.05, 0.05)
		var target := clampf(hold, gamma - 0.1,gamma + ALPHA_STALL - WARN_MARGIN - 0.02)
		want_pitch = clampf((target - pitch) * AUTO_LEVEL_PITCH, -pitch_rate, pitch_rate)
	if stalled:
		want_pitch -= STALL_DROP
	_pitch_rate_now = move_toward(_pitch_rate_now, want_pitch, pitch_rate * 4.0 * dt)
	pitch = clampf(pitch + _pitch_rate_now * dt, PITCH_MIN, PITCH_MAX)
	var b := attitude()
	var fwd := -b.z
	var up := b.y
	var right := b.x
	var acc := Vector3(0.0, -GRAVITY, 0.0) + fwd * thrust_at(speed)
	if speed > 0.5:
		var vhat := velocity / speed
		var vf := velocity.dot(fwd)
		var vu := velocity.dot(up)
		var vr := velocity.dot(right)
		alpha = atan2(-vu, maxf(vf, 0.001))
		beta = atan2(vr, maxf(vf, 0.001))
		_update_stall()
		var q := lift_k * speed * speed
		var cl := _cl(alpha)
		var lift := clampf(q * cl * _ground_effect_lift(agl), -max_load * GRAVITY, max_load * GRAVITY)
		var drag := q * (cd0 + k_induced * cl * cl * _ground_effect_induced(agl) + _extra_cd())
		var lift_dir := up - vhat * up.dot(vhat)
		if lift_dir.length_squared() > 1e-6:
			acc += lift_dir.normalized() * lift
		acc -= vhat * minf(drag, speed / dt)
		acc -= right * vr * KEEL
		# The nose follows the flight path (weathervane); the rudder adds a little yaw.
		var yaw_rate := -beta * WEATHERVANE - rud * 0.15
		yaw = wrapf(yaw + yaw_rate * dt, -PI, PI)
	else:
		alpha = 0.0
		beta = 0.0
	velocity += acc * dt
	# Touchdown: the gear meets the ground within this step.
	if agl != INF and velocity.y <= 0.0 and agl + velocity.y * dt <= CONTACT:
		_touch_down(agl, dt)


func _update_stall() -> void:
	if stalled:
		if alpha < ALPHA_STALL - RECOVER_MARGIN:
			stalled = false
	elif alpha > ALPHA_STALL:
		stalled = true
		_event(&"stall")
	var warn := not stalled and alpha > ALPHA_STALL - WARN_MARGIN
	if warn and not stall_warning:
		_event(&"stall_warning")
	stall_warning = warn or stalled


## What a touchdown at `sink` m/s does now: &"touchdown", &"hard_landing" or &"crash".
func classify_touchdown(sink: float) -> StringName:
	if sink >= crash_sink or absf(roll) > wing_strike or pitch < -0.17:
		return &"crash"
	if gear_position < 0.99:
		# A belly landing: survivable only if gentle.
		return &"crash" if sink >= hard_sink * 0.5 else &"hard_landing"
	if sink >= hard_sink or pitch < -0.09:
		return &"hard_landing"
	return &"touchdown"


func _touch_down(agl: float, dt: float) -> void:
	var sink := -velocity.y
	last_sink = sink
	var kind := classify_touchdown(sink)
	_event(kind)
	if kind == &"crash":
		crashed = true
		engine_on = false
		thrust_level = 0.0
		velocity = Vector3.ZERO
		return
	on_ground = true
	stalled = false
	stall_warning = false
	_roll_rate_now = 0.0
	_pitch_rate_now = 0.0
	pitch = clampf(pitch, 0.0, tail_strike)
	var gs := maxf(0.0, velocity.dot(forward_flat()))
	velocity = forward_flat() * gs + Vector3(0.0, -maxf(agl, 0.0) / dt, 0.0)
