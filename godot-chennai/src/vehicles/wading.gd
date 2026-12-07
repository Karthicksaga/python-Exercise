class_name VehicleWading
extends RefCounted
## A vehicle in flood water (decision G-1431): pure rules and one vehicle's state, advanced by
## `Driving` from the water depth under it (the app's `water_source`). Water slows a vehicle more
## the deeper it is, down to SLOW_AT_LIMIT of its top speed just below the depth that floods its
## engine; deeper than that the engine floods and it stops until the water has gone. Two-wheelers
## and autos can also stall in water past half that depth: then they only crawl (pushed) until
## they reach dry ground, where the engine starts again.

enum State { RUNNING, STALLED, FLOODED }
enum Event { NONE, STALLED, FLOODED, RESTARTED }

## Water (metres) that floods each kind's engine (estimated from the intake heights: a scooter's
## at the knee, a car's at the bumper, a bus's at the wheel tops).
const ENGINE_DEPTH: Dictionary[StringName, float] = {
	&"bike": 0.3, &"auto": 0.35, &"car": 0.45, &"saloon": 0.45, &"coupe": 0.4, &"race": 0.3,
	&"race_car": 0.3, &"suv": 0.6, &"ambulance": 0.6, &"bus": 0.9, &"lorry": 0.9, &"truck": 0.9,
}
const DEFAULT_ENGINE_DEPTH := 0.45
## Below this the road is just wet.
const WET_FROM := 0.05
## Share of top speed left just below the engine depth.
const SLOW_AT_LIMIT := 0.25
## Kinds whose engines stall in water short of flooding.
const STALL_KINDS: Array[StringName] = [&"bike", &"auto"]
## Stalls can happen from this share of the engine depth, at this chance per game second moving.
const STALL_FROM := 0.5
const STALL_CHANCE := 0.12
## A stalled vehicle crawls at this share of its top speed (pushed to dry ground).
const PUSH_TOP := 0.08
## Grip lost in deep water (share at GRIP_DEPTH and below).
const GRIP_LOSS := 0.3
const GRIP_DEPTH := 0.6

var state: State = State.RUNNING
var rng := RandomNumberGenerator.new()


static func engine_depth(kind: StringName) -> float:
	return ENGINE_DEPTH.get(kind, DEFAULT_ENGINE_DEPTH)


## One look at the water (game seconds since the last); returns what changed.
func step(kind: StringName, depth: float, dt: float, moving: bool) -> Event:
	if depth < WET_FROM:
		if state != State.RUNNING:
			state = State.RUNNING
			return Event.RESTARTED
		return Event.NONE
	var limit := engine_depth(kind)
	if depth >= limit:
		if state != State.FLOODED:
			state = State.FLOODED
			return Event.FLOODED
		return Event.NONE
	if state == State.RUNNING and moving and STALL_KINDS.has(kind) and depth >= limit * STALL_FROM:
		if rng.randf() < STALL_CHANCE * dt:
			state = State.STALLED
			return Event.STALLED
	return Event.NONE


## Share of the top speed the engine can reach now.
func top_speed(kind: StringName, depth: float) -> float:
	match state:
		State.FLOODED:
			return 0.0
		State.STALLED:
			return PUSH_TOP
	if depth < WET_FROM:
		return 1.0
	return lerpf(1.0, SLOW_AT_LIMIT, clampf(depth / engine_depth(kind), 0.0, 1.0))


## Tyre grip multiplier in this water.
static func grip(depth: float) -> float:
	if depth < WET_FROM:
		return 1.0
	return 1.0 - GRIP_LOSS * clampf(depth / GRIP_DEPTH, 0.0, 1.0)
