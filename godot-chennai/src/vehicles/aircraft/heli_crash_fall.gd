class_name HeliCrashFall
extends RefCounted
## A helicopter's crash after the hit (owner, 13 Dec 2026: "when the helicopter hits any obstacle or
## building I expect a proper crash with fire"). Pure logic in scene metres (+Y up), used by the
## player's helicopter (`PlayerHeli`, which moves with `move_and_slide`) and the police one
## (`PoliceAirWiring`, which moves it itself):
## - **The hit** (`start`): off a wall it bounces back a little (`WALL_BOUNCE` of the speed into it)
##   and keeps `KEEP_ALONG` of the speed along it; the main rotor is gone, so nothing holds it up.
## - **The fall** (`step`): under gravity, the sideways speed dying slowly; with no tail rotor the
##   body spins round its mast (`SPIN` rad/s) and tips over to one side (drawn only: `yaw`,
##   `pitch`, `roll`; the body that collides stays upright, as in flight).
## - **Down** when it meets the ground (or after `MAX_FALL` s): it stops turning and settles on its side
##   (`REST_ROLL`), nose a little down: that is where it explodes and burns (the wiring's).
## A crash on the ground (a hard landing) starts down. Every number is a game-design estimate.

const GRAVITY := 9.81
const WALL_BOUNCE := 0.22
const KEEP_ALONG := 0.35
## Sideways speed lost a second while falling (air and debris), m/s².
const AIR_BRAKE := 3.0
const SPIN := 2.6
## How fast the drawn body tips while falling (rad/s), and the attitude it ends in (radians).
const TIP_RATE := 0.9
const REST_ROLL := 1.35
const REST_PITCH := 0.18
## Settling on the ground: the spin and tip ease out over this long.
const SETTLE := 0.6
const MAX_FALL := 6.0

## &"" (not crashed), &"falling", &"down".
var phase: StringName = &""
var velocity := Vector3.ZERO
## Drawn attitude relative to the body (radians): extra turn round the mast, nose down, roll.
var yaw := 0.0
var pitch := 0.0
var roll := 0.0
## Seconds since the hit.
var time := 0.0
var _side := 1.0
var _spin := 0.0
var _down_t := 0.0


func active() -> bool:
	return phase != &""


func down() -> bool:
	return phase == &"down"


## Down and done moving (the spin and tip have eased out).
func settled() -> bool:
	return phase == &"down" and _down_t >= SETTLE


## Not crashed (parked again).
func reset() -> void:
	phase = &""
	velocity = Vector3.ZERO
	yaw = 0.0
	pitch = 0.0
	roll = 0.0
	time = 0.0
	_just_down = false


## The hit: `before` the velocity it had, `normal` the surface's (out of it; zero: none known),
## `on_ground` a crash onto the ground. `side` +1 or -1: which way it rolls over.
func start(before: Vector3, normal: Vector3, on_ground: bool, side: float = 1.0) -> void:
	time = 0.0
	_down_t = 0.0
	yaw = 0.0
	pitch = 0.0
	roll = 0.0
	_side = 1.0 if side >= 0.0 else -1.0
	_spin = SPIN * _side
	var v := before
	if normal.length_squared() > 0.01:
		var n := normal.normalized()
		var into := v.dot(n)
		if into < 0.0:
			var along := v - n * into
			v = along * KEEP_ALONG - n * into * WALL_BOUNCE
	if on_ground:
		velocity = Vector3.ZERO
		phase = &"down"
	else:
		velocity = Vector3(v.x, minf(v.y, 2.0), v.z)
		phase = &"falling"


## One step of `dt` s; `grounded` it stands on something now. Returns the velocity to move with.
## True from `just_down` on the step it came down.
func step(dt: float, grounded: bool) -> Vector3:
	if phase == &"":
		return Vector3.ZERO
	time += dt
	if phase == &"falling":
		velocity.y -= GRAVITY * dt
		var flat := Vector2(velocity.x, velocity.z)
		var speed := maxf(0.0, flat.length() - AIR_BRAKE * dt)
		flat = flat.normalized() * speed if speed > 0.0 else Vector2.ZERO
		velocity.x = flat.x
		velocity.z = flat.y
		yaw += _spin * dt
		roll = move_toward(roll, REST_ROLL * _side, TIP_RATE * dt)
		pitch = move_toward(pitch, REST_PITCH, TIP_RATE * 0.3 * dt)
		if (grounded and time > 0.05) or time >= MAX_FALL:
			phase = &"down"
			_down_t = 0.0
			_just_down = true
			velocity = Vector3.ZERO
		return velocity
	# Down: the tip eases out where it lies (the turn round the mast stops at the ground).
	_down_t += dt
	var k := clampf(_down_t / SETTLE, 0.0, 1.0)
	roll = lerpf(roll, REST_ROLL * _side, k)
	pitch = lerpf(pitch, REST_PITCH, k)
	velocity = Vector3(0.0, -1.0, 0.0)
	return velocity


var _just_down := false


## The drawn attitude it ends in (as `Node3D.rotation`: nose down, the turn, rolled on its side).
func rest_rotation() -> Vector3:
	return Vector3(-REST_PITCH, yaw, -REST_ROLL * _side)


## True once, on the step it came down from a fall (a crash on the ground starts down: false).
func just_down() -> bool:
	var was := _just_down
	_just_down = false
	return was
