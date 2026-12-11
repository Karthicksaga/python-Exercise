class_name HeliFlight
extends RefCounted
## The player's helicopter, flown arcade-realistic (decision G-1502; brief MIGRATION_PROMPT §11:
## "collective up/down, cyclic tilt, yaw, auto-hover when the stick is released, landing gear
## contact, crash when it hits buildings fast"). Pure logic, scene metres (+Y up, nose -Z):
## - **Rotor power** spools up over `SPOOL_UP` s once the pilot is aboard (no lift below
##   `LIFT_FROM`) and down over `SPOOL_DOWN` s after.
## - **Collective** (`lift` -1..1): climb at up to `CLIMB`, sink at up to `SINK`; released, it holds
##   its height (auto-hover).
## - **Cyclic and yaw from one stick** (phone thumbs): forward/back flies the nose's way at up to
##   `MAX_FORWARD` (backwards a third of it); left/right turns the nose (`YAW_RATE`, slower at speed)
##   with a banked, coordinated turn; released, it slows to a hover and side drift dies out.
## - **Ceiling** `ceiling` metres above the ground (the streets' loading reach and the haze set it:
##   the city beyond the loaded ring must not show), and `MAX_FORWARD` keeps streaming ahead of it.
## - **Flare**: holding DOWN, the sink eases off over the last `FLARE_FROM` metres.
## - **Ground**: on its skids it does not slide or turn; a landing harder than `HARD_LANDING` m/s is
##   felt, harder than `CRASH_SPEED` (or a wall met that fast, or the rotor touching anything at
##   speed) is a crash (`impact`).
## The tilt it shows (`pitch`, `roll`) is drawn only; the body stays upright. Every number is a
## game-design estimate (the manifest's flight block calls its own "proposed starting values").

const SPOOL_UP := 3.0
const SPOOL_DOWN := 4.5
const LIFT_FROM := 0.85
const CLIMB := 8.0
const SINK := 6.0
const V_ACCEL := 7.0
## The flare: below `FLARE_FROM` metres the sink eases to `FLARE_SINK` m/s at the ground.
const FLARE_FROM := 10.0
const FLARE_SINK := 1.5
const GRAVITY := 9.81
## 70 m/s is 250 km/h (owner, 10 Dec 2026: "the helicopter speed at least 250").
const MAX_FORWARD := 70.0
const BACK_SHARE := 0.33
const H_ACCEL := 14.0
const H_BRAKE := 14.0
const SIDE_DAMP := 2.5
const YAW_RATE := 1.3
const YAW_AT_SPEED := 0.6
const YAW_EASE := 4.0
const STICK_DEADZONE := 0.12
## Landing and crash thresholds (m/s into the surface).
const HARD_LANDING := 4.5
const CRASH_SPEED := 9.0
const WALL_HARD := 4.0
const WALL_CRASH := 6.0
## Ceiling above the ground by quality preset (Low, Medium, High), metres.
const CEILINGS: Array[float] = [80.0, 110.0, 150.0]

var velocity := Vector3.ZERO
var yaw := 0.0
var yaw_rate := 0.0
## 0..1 rotor power.
var power := 0.0
var engine_on := false
var grounded := true
var ceiling: float = CEILINGS[2]
## Drawn attitude (radians): nose down positive forward, right bank positive.
var pitch := 0.0
var roll := 0.0


static func ceiling_for(preset: int) -> float:
	return CEILINGS[clampi(preset, 0, CEILINGS.size() - 1)]


func forward() -> Vector3:
	return Vector3(-sin(yaw), 0.0, -cos(yaw))


func right() -> Vector3:
	return Vector3(cos(yaw), 0.0, -sin(yaw))


func forward_speed() -> float:
	return velocity.dot(forward())


## Lift enough to fly.
func can_lift() -> bool:
	return power >= LIFT_FROM


static func _dead(v: float) -> float:
	if absf(v) < STICK_DEADZONE:
		return 0.0
	return signf(v) * (absf(v) - STICK_DEADZONE) / (1.0 - STICK_DEADZONE)


## One step: `stick` x right / y forward (-1..1), `lift` -1..1, `agl` metres above the ground
## (INF unknown). Returns the velocity to move with.
func step(dt: float, stick: Vector2, lift: float, agl: float) -> Vector3:
	var sx := _dead(clampf(stick.x, -1.0, 1.0))
	var sy := _dead(clampf(stick.y, -1.0, 1.0))
	var up := _dead(clampf(lift, -1.0, 1.0))
	power = move_toward(power, 1.0 if engine_on else 0.0, dt / (SPOOL_UP if engine_on else SPOOL_DOWN))
	var fwd := forward()
	var side := right()
	var f_speed := velocity.dot(fwd)
	var s_speed := velocity.dot(side)
	var vy := velocity.y
	if grounded and (up <= 0.0 or not can_lift()):
		# On the skids: no sliding, no turning; pressed onto the ground so the body keeps its floor.
		yaw_rate = 0.0
		pitch = lerpf(pitch, 0.0, minf(1.0, dt * 4.0))
		roll = lerpf(roll, 0.0, minf(1.0, dt * 4.0))
		velocity = Vector3(0.0, -1.0, 0.0)
		return velocity
	# Vertical: the collective's climb or sink, holding height when released; no lift, it falls.
	var want_vy := (up * CLIMB if up > 0.0 else up * SINK)
	if not can_lift():
		want_vy = -GRAVITY * 2.0 * (1.0 - power / LIFT_FROM)
	if can_lift() and want_vy < 0.0 and agl != INF:
		# The flare: the sink eases off near the ground, so a held DOWN sets it down softly.
		want_vy = maxf(want_vy, -lerpf(FLARE_SINK, SINK, clampf(agl / FLARE_FROM, 0.0, 1.0)))
	if agl != INF and agl >= ceiling and want_vy > 0.0:
		want_vy = 0.0 if agl < ceiling + 2.0 else -2.0
	vy = move_toward(vy, want_vy, (V_ACCEL if can_lift() else GRAVITY) * dt)
	# Forward and back along the nose; side drift dies out.
	var want_f := sy * MAX_FORWARD if sy >= 0.0 else sy * MAX_FORWARD * BACK_SHARE
	var speeding_up := absf(want_f) > absf(f_speed) and (signf(want_f) == signf(f_speed) or f_speed == 0.0)
	var rate := H_ACCEL if speeding_up else H_BRAKE
	var before_f := f_speed
	f_speed = move_toward(f_speed, want_f, rate * dt)
	s_speed = move_toward(s_speed, 0.0, SIDE_DAMP * dt * maxf(1.0, absf(s_speed)))
	# Turning: the nose follows the stick, less briskly at speed.
	var turn := lerpf(YAW_RATE, YAW_AT_SPEED, clampf(absf(f_speed) / MAX_FORWARD, 0.0, 1.0))
	yaw_rate = move_toward(yaw_rate, -sx * turn, YAW_EASE * dt)
	yaw = wrapf(yaw + yaw_rate * dt, -PI, PI)
	velocity = forward() * f_speed + right() * s_speed + Vector3(0.0, vy, 0.0)
	# What it shows: nose down with forward speed and acceleration, banked into the turn.
	var accel := (f_speed - before_f) / maxf(dt, 0.0001)
	var want_pitch := clampf(f_speed / MAX_FORWARD * 0.22 + accel * 0.02, -0.25, 0.32)
	var want_roll := clampf(-yaw_rate * absf(f_speed) * 0.025, -0.45, 0.45)
	pitch = lerpf(pitch, want_pitch, minf(1.0, dt * 3.0))
	roll = lerpf(roll, want_roll, minf(1.0, dt * 3.0))
	return velocity


## What meeting a surface at `into` m/s (the speed along its normal) does: &"none", &"hard" (felt,
## a little damage) or &"crash". `floor`: it was the ground under the skids (a landing).
static func impact(into: float, floor: bool) -> StringName:
	var limit_hard := HARD_LANDING if floor else WALL_HARD
	# A building, wall or pole met this fast is a crash (owner, 10 Dec 2026: it should blast and burn).
	if into >= CRASH_SPEED or (not floor and into >= WALL_CRASH):
		return &"crash"
	if into >= limit_hard:
		return &"hard"
	return &"none"
