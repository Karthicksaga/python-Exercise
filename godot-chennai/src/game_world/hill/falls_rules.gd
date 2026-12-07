class_name FallsRules
extends RefCounted
## Thendral Falls' rules (G-894), pure: how much water falls in a month, and resting by the pool.
##
## The season: the falls run full with the north-east monsoon (November to January, the same months
## as the flooded roads), lighter either side of it, and a thin flow the rest of the year, never dry,
## so the place stays a quiet stop all year.
##
## Resting: on foot, within `REACH` metres of the bench by the pool and standing still, calm builds
## from 0 to 1 over `REST_SECONDS`; walking about inside the reach holds it, leaving the reach or
## getting into a vehicle ends the rest. The rest gives nothing but the moment (the owner has not
## asked for a reward; one can hang off the "rested" event later).

const REACH := 9.0
## Below this speed (m/s) the visitor counts as standing still.
const STILL := 0.6
const REST_SECONDS := 25.0

## Calm, 0..1.
var calm: float = 0.0
## &"away", &"resting", &"rested".
var state: StringName = &"away"


## The falls' flow in a month (1 January .. 12 December), 0..1.
static func flow_for_month(month: int) -> float:
	match month:
		11, 12, 1:
			return 1.0
		10, 2:
			return 0.6
		_:
			return 0.25


## Whether the flow is only a thin one (the board's words say so).
static func is_trickle(flow: float) -> bool:
	return flow < 0.4


## Advances the rest by `dt` seconds. Returns the event of this step: &"start" (came to the pool on
## foot), &"rested" (calm reached 1), &"left" (walked off or drove off after starting), or &"".
func step(dt: float, on_foot: bool, distance: float, speed: float) -> StringName:
	var near := on_foot and distance <= REACH
	if not near:
		var was := state
		state = &"away"
		calm = 0.0
		return &"left" if was != &"away" else &""
	if state == &"away":
		state = &"resting"
		return &"start"
	if state == &"resting" and speed < STILL:
		calm = minf(1.0, calm + dt / REST_SECONDS)
		if calm >= 1.0:
			state = &"rested"
			return &"rested"
	return &""
