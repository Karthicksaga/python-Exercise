class_name StickResponse
extends RefCounted
## How the sticks and triggers answer (decision G-1231): a radial dead zone per stick, a response
## curve (Linear, Dynamic, Precise), look speeds across and up/down, the trigger threshold and the
## rumble strength. One place for numbers that used to be scattered (0.12 walking, 0.2 drift and map
## pan, 0.15 look and gas, 0.5 triggers as buttons). The defaults reproduce those numbers, so a player
## who never opens the Controller screen feels no change. Pure logic, no nodes.
##
##     var out := stick.move(raw)          # walking: dead zone, rescale, curve
##     var steer := stick.steer(raw.x)     # driving: the same on one axis
##     var look := stick.look(raw_right)   # look: right dead zone, curve, speeds

enum CurveKind { LINEAR, DYNAMIC, PRECISE }

const CURVE_IDS: Array[StringName] = [&"linear", &"dynamic", &"precise"]
## Slider ranges (the prototype's): dead zones 0-40 %, look 25-200 %, trigger 5-60 %, rumble 0-100 %.
const DEAD_MAX := 0.4
const LOOK_MIN := 0.25
const LOOK_MAX := 2.0
const TRIGGER_MIN := 0.05
const TRIGGER_MAX := 0.6
## Today's numbers, kept as the defaults.
const LEFT_DEAD := 0.12
const RIGHT_DEAD := 0.15
const TRIGGER := 0.15
## How far past its dead zone the left stick must be before it takes over from the keys and pans
## the map (a resting pad drifts; 0.12 + 0.08 = the old 0.2 gate).
const DRIFT_MARGIN := 0.08
## A trigger used as a button (the train lever's notches, or any button rebound to a trigger)
## presses at half travel, or at the threshold when that is set higher.
const BUTTON_PRESS := 0.5

var left_dead: float = LEFT_DEAD
var right_dead: float = RIGHT_DEAD
var look_h: float = 1.0
var look_v: float = 1.0
var curve: CurveKind = CurveKind.LINEAR
var trigger_threshold: float = TRIGGER
## 0..1, scales the pad's rumble (0 turns it off).
var rumble: float = 1.0


## `t` (0..1, past the dead zone and rescaled) through `which` curve.
static func shape(t: float, which: CurveKind) -> float:
	var x := clampf(t, 0.0, 1.0)
	match which:
		CurveKind.PRECISE:
			return x * x
		CurveKind.DYNAMIC:
			return x * 0.6 if x < 0.5 else 0.3 + (x - 0.5) * 1.4
	return x


## A stick travel `m` (0..1) through a dead zone `dead` and this curve: 0 inside, 0..1 outside.
func respond(m: float, dead: float) -> float:
	var a := minf(absf(m), 1.0)
	if a <= dead:
		return 0.0
	return shape((a - dead) / maxf(0.0001, 1.0 - dead), curve)


## The left stick for walking: the direction kept, the length through the radial dead zone and
## the curve (0..1).
func move(raw: Vector2) -> Vector2:
	var m := raw.length()
	var out := respond(m, left_dead)
	return Vector2.ZERO if out <= 0.0 else raw / m * out


## `move` re-expressed in `MoveState`'s input space (its own 0.12 dead zone and run hysteresis on
## raw travel): MoveState gives back exactly `move(raw)`'s length, and with the default dead zone and
## the linear curve this is `raw` itself.
func move_for_walk(raw: Vector2) -> Vector2:
	var out := move(raw)
	if out == Vector2.ZERO:
		return Vector2.ZERO
	var travel := out.length()
	return out / travel * (MoveState.DEAD_ZONE + travel * (1.0 - MoveState.DEAD_ZONE))


## The left stick moves past resting drift (it then wins over the keys; the map pans).
func left_gate() -> float:
	return left_dead + DRIFT_MARGIN


func takes_over(raw: Vector2) -> bool:
	return raw.length() > left_gate()


## One axis of the steering stick through the same dead zone and curve (-1..1).
func steer(x: float) -> float:
	return signf(x) * respond(x, left_dead)


## The right stick for looking: radial dead zone, curve, then the speeds across and up/down.
func look(raw: Vector2) -> Vector2:
	var m := raw.length()
	var out := respond(m, right_dead)
	if out <= 0.0:
		return Vector2.ZERO
	var v := raw / m * out
	return Vector2(v.x * look_h, v.y * look_v)


## Where a trigger used as a button presses.
func trigger_press() -> float:
	return maxf(BUTTON_PRESS, trigger_threshold)


## A rumble plan (`HapticsPlan`) scaled by the strength: {} when rumble is off.
func scale_rumble(plan: Dictionary) -> Dictionary:
	if rumble <= 0.0 or plan.is_empty():
		return {}
	var out := plan.duplicate()
	out["weak"] = clampf(float(plan.get("weak", 0.0)) * rumble, 0.0, 1.0)
	out["strong"] = clampf(float(plan.get("strong", 0.0)) * rumble, 0.0, 1.0)
	return out


func reset() -> void:
	left_dead = LEFT_DEAD
	right_dead = RIGHT_DEAD
	look_h = 1.0
	look_v = 1.0
	curve = CurveKind.LINEAR
	trigger_threshold = TRIGGER
	rumble = 1.0


func copy_from(other: StickResponse) -> void:
	from_dict(other.to_dict())


func to_dict() -> Dictionary:
	return {
		"leftDead": left_dead,
		"rightDead": right_dead,
		"lookH": look_h,
		"lookV": look_v,
		"curve": String(CURVE_IDS[curve]),
		"trigger": trigger_threshold,
		"rumble": rumble,
	}


## Reads a saved dictionary; a missing or wrong-typed value keeps its default, out of range is clamped.
func from_dict(d: Dictionary) -> void:
	left_dead = clampf(_num(d, "leftDead", LEFT_DEAD), 0.0, DEAD_MAX)
	right_dead = clampf(_num(d, "rightDead", RIGHT_DEAD), 0.0, DEAD_MAX)
	look_h = clampf(_num(d, "lookH", 1.0), LOOK_MIN, LOOK_MAX)
	look_v = clampf(_num(d, "lookV", 1.0), LOOK_MIN, LOOK_MAX)
	var c := CURVE_IDS.find(StringName(str(d.get("curve", "linear"))))
	curve = (c if c >= 0 else 0) as CurveKind
	trigger_threshold = clampf(_num(d, "trigger", TRIGGER), TRIGGER_MIN, TRIGGER_MAX)
	rumble = clampf(_num(d, "rumble", 1.0), 0.0, 1.0)


static func _num(d: Dictionary, key: String, fallback: float) -> float:
	var v: Variant = d.get(key, fallback)
	return float(v) if (v is float or v is int) else fallback
