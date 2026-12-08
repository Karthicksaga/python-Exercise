## Carjacking rules (port of `ai/src/Carjack.ts`, TD-30 on `agent/carjacking`): which AI traffic
## vehicle the player on foot can take, and which of the few spare drivable vehicles stands in for
## it. The crime is `Wanted` "carjacking". Game-design estimates.
class_name Carjack
extends RefCounted

## Traffic kinds that can be taken (buses and ambulances cannot).
const KINDS: Array[String] = ["car", "auto", "bike"]
## Only slower than this, m/s (stopped at a light, in a jam, or braking for the player).
const MAX_SPEED := 1.2
## A moving traffic vehicle can be taken over (the TAKE OVER button) up to this speed, m/s
## (about 40 km/h: the owner's report, G-300). It is stopped dead when the driver is pulled off.
const MAX_TAKE_SPEED := 11.0
## Metres from the vehicle's body the player may stand.
const REACH := 2.6
## Spare drivable vehicles kept per kind.
const PER_KIND := 2
## A city or route bus can be taken over too (G-615, owner 27 Nov: "I steal the bus and drive it"),
## but only standing or crawling (at a stop, a light, in a jam): slower than this, m/s. Ambulances never.
const BUS_MAX_TAKE_SPEED := 3.0
## Passengers in a taken bus who get off and run (adults; more at the rush), at most.
const BUS_PASSENGERS_MAX := 8


static func carjackable(kind: String, speed: float, max_speed: float = MAX_SPEED) -> bool:
	return KINDS.has(kind) and absf(speed) < max_speed


## Why a vehicle ({kind, speed}) cannot be taken over, "" when it can: "kind" (buses and
## ambulances carry passengers or crews), "fast" (faster than `MAX_TAKE_SPEED`).
static func refusal(kind: String, speed: float) -> String:
	if not KINDS.has(kind):
		return "kind"
	if absf(speed) >= MAX_TAKE_SPEED:
		return "fast"
	return ""


## Distance from (px, pz) to a vehicle's rectangle ({x, z, heading, half_width, half_length}),
## 0 inside it.
static func distance_to_footprint(px: float, pz: float, v: Dictionary) -> float:
	var rx := px - float(v["x"])
	var rz := pz - float(v["z"])
	var h: float = v["heading"]
	var along := -(rx * sin(h) + rz * cos(h))
	var across := rx * cos(h) - rz * sin(h)
	var dz := maxf(0.0, absf(along) - float(v["half_length"]))
	var dx := maxf(0.0, absf(across) - float(v["half_width"]))
	return RulesMath.hypot(dx, dz)


## Whether a bus going `speed` m/s can be taken over (G-615): only standing or crawling.
static func bus_takeable(kind: String, speed: float) -> bool:
	return kind == "bus" and absf(speed) < BUS_MAX_TAKE_SPEED


## Cars, autos and bikes as `carjackable`; with `buses`, a bus as `bus_takeable` too.
static func takeable(kind: String, speed: float, max_speed: float = MAX_SPEED, buses: bool = false) -> bool:
	return carjackable(kind, speed, max_speed) or (buses and bus_takeable(kind, speed))


## How many passengers get off a taken bus at `hour` (the rush as `TransitLayer.full_at`), from a
## 0..1 `roll`: 2..5 off-peak, 5..8 at the rush.
static func bus_passengers(hour: float, roll: float) -> int:
	var rush := (hour >= 8.0 and hour < 10.5) or (hour >= 17.5 and hour < 20.5)
	var low := 5 if rush else 2
	return mini(BUS_PASSENGERS_MAX, low + floori(clampf(roll, 0.0, 0.999) * 4.0))


## --- Pulled driver's reaction ("Madras 24/7 Hijack & Reverse", decision J1; supersedes the
## Night Pass tap-contest model) ----------------------------------------------------------------
## Rolled once per pulled driver, weighted: runs away (about 55 %: shouts, gets up, runs off),
## fights back (about 30 %: gets up and starts a real fist fight, `CarjackFight` — win takes the
## car, lose and he gets back in and drives off), chases the car (about 15 %: runs after the
## vehicle on foot for a few seconds, bangs on the window if he catches it, gives up after a
## while). "Holding the wheel" is gone on purpose (the owner's note in the prototype: a real
## robbery's pull always works; the variety comes after the driver hits the ground), and so is a
## separate "drives off" share. After the yank (Boarding's own "pull" phase, now the grab alone)
## and before the climb-in, `Carjacking` runs this as its own small state machine (paused Boarding).
const REACTION_RUN := &"run"
const REACTION_FIGHT := &"fight"
const REACTION_CHASE := &"chase"
const REACTION_SHARE := {"run": 0.55, "fight": 0.30, "chase": 0.15}
## The out beat's "lying" pause before getting up, so the player can see the climb-in start while
## the driver is down (only reached today if a fight ends in a knockdown).
const OUT_LIE_TIME := 0.4
## The step-out beat before running, fighting or chasing: hands up for a moment (G-55x, the
## owner's "I want the real style": a civil step-out, no fall, no lying), seconds.
const OUT_CIVIL_TIME := 0.5


## After the throw (G-1460, the pull on the motion-capture clip): seconds he lies where he landed
## before getting up, by reaction (a fighter is up quickest, a runner a little dazed).
const LIE_TIME := {"run": 0.45, "fight": 0.25, "chase": 0.3}
## Of the drivers who run, this share first stands with his hands up ("take it": he gives up, the
## owner's "real style" of G-55x) for PLEAD_TIME seconds before running off.
const PLEAD_SHARE := 0.5
const PLEAD_TIME := 1.3


## Seconds a thrown driver lies before getting up, for `reaction`.
static func lie_time(reaction: StringName) -> float:
	return float(LIE_TIME.get(String(reaction), 0.4))


## Whether a driver who runs gives up first (hands up), from a 0..1 `roll`.
static func pleads(roll: float) -> bool:
	return clampf(roll, 0.0, 1.0) < PLEAD_SHARE


## Rolls a reaction from `roll` (0..1, the top clamped in).
static func reaction_roll(roll: float) -> StringName:
	var r := clampf(roll, 0.0, 0.999999)
	var run: float = REACTION_SHARE["run"]
	var fight: float = REACTION_SHARE["fight"]
	if r < run:
		return REACTION_RUN
	if r < run + fight:
		return REACTION_FIGHT
	return REACTION_CHASE


## The nearest takeable vehicle ({id, kind, x, z, heading, speed, half_width, half_length})
## within reach of (x, z), or {}. With `buses` a standing or crawling bus counts (G-615).
static func pick(x: float, z: float, vehicles: Array, reach: float = REACH, max_speed: float = MAX_SPEED, buses: bool = false) -> Dictionary:
	var best: Dictionary = {}
	var best_distance := reach
	for v: Dictionary in vehicles:
		if not takeable(v["kind"], v["speed"], max_speed, buses):
			continue
		var d := distance_to_footprint(x, z, v)
		if d <= best_distance:
			best = v
			best_distance = d
	return best


## Which spare stands in: a free one of the same kind and colour, else "new" while the kind has
## fewer than `per_kind`, else the free one of that kind handed out longest ago. Slots are
## {kind, color, free, used_at}. Returns the index, or -1 for "new".
static func choose_slot(slots: Array, kind: String, color: int, per_kind: int = PER_KIND) -> int:
	for i in slots.size():
		var s: Dictionary = slots[i]
		if s["free"] and s["kind"] == kind and int(s["color"]) == color:
			return i
	var of_kind := 0
	for s: Dictionary in slots:
		if s["kind"] == kind:
			of_kind += 1
	if of_kind < per_kind:
		return -1
	var oldest := -1
	for i in slots.size():
		var s: Dictionary = slots[i]
		if s["kind"] == kind and s["free"] and (oldest < 0 or float(s["used_at"]) < float(slots[oldest]["used_at"])):
			oldest = i
	return oldest
