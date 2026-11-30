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


## --- Pulled driver's reaction (Part A, decision 4/C1/J1/R1, "Madras 24/7 Night Pass") ---------
## Rolled once per pulled driver, weighted: gives up (hands up, climbs out, backs away, runs),
## holds the wheel (a tap contest: dragged out on success, shoved back and the driver drives off
## honking on failure), fights back (a punch contest with the existing combat clips: win takes
## the car), drives off (only when the vehicle really could floor it: a green light or slow
## traffic, never a vehicle that was already moving when TAKE OVER swapped it in; its share folds
## into gives-up otherwise). After the yank (Boarding's own "pull" phase, now the grab alone) and
## before the climb-in, `Carjacking` runs this as its own small state machine (paused Boarding).
const REACTION_GIVES_UP := &"gives_up"
const REACTION_HOLDS_WHEEL := &"holds_wheel"
const REACTION_FIGHTS_BACK := &"fights_back"
const REACTION_DRIVES_OFF := &"drives_off"
const REACTION_SHARE := {"gives_up": 0.45, "holds_wheel": 0.30, "fights_back": 0.15, "drives_off": 0.10}
## The struggle beat's tap/hold contests: how many HIT presses within how many seconds.
const WHEEL_TAPS := 3
const WHEEL_TIME := 1.5
const FIGHT_TAPS := 3
const FIGHT_TIME := 1.5
## Drives-off has no clinging mechanic to reuse (G-7xx note): approximated as a quick tap hold.
const CLING_TAPS := 2
const CLING_TIME := 1.0
## Gives-up's own struggle beat, seconds (hands up, climbs out, backs away): no taps needed.
const GIVES_UP_TIME := 1.0
## The out beat's "lying" pause before getting up, so the player can see the climb-in start while
## the driver is down.
const OUT_LIE_TIME := 0.4


## Rolls a reaction from `roll` (0..1, the top clamped in). `can_drive_off` false folds the
## drives-off share into gives-up (a vehicle already moving when TAKE OVER swapped it in cannot
## plausibly floor it further).
static func reaction_roll(roll: float, can_drive_off: bool = true) -> StringName:
	var r := clampf(roll, 0.0, 0.999999)
	var gives_up: float = REACTION_SHARE["gives_up"]
	var holds: float = REACTION_SHARE["holds_wheel"]
	var fights: float = REACTION_SHARE["fights_back"]
	if not can_drive_off:
		gives_up += REACTION_SHARE["drives_off"]
	if r < gives_up:
		return REACTION_GIVES_UP
	if r < gives_up + holds:
		return REACTION_HOLDS_WHEEL
	if r < gives_up + holds + fights:
		return REACTION_FIGHTS_BACK
	return REACTION_DRIVES_OFF


## A tap contest during the struggle beat: the player must land `taps_needed` presses of HIT
## within `time_limit` seconds of the beat starting. Pure, no scene node; `Carjacking` feeds it
## real taps and real dt so it is exactly unit-testable without the tree.
class Struggle:
	extends RefCounted
	var taps_needed: int
	var time_limit: float
	var taps := 0
	var time_left: float
	## &"" (still going), &"succeed" or &"fail".
	var resolved: StringName = &""

	func _init(needed: int, limit: float) -> void:
		taps_needed = needed
		time_limit = limit
		time_left = limit

	func tap() -> void:
		if resolved == &"":
			taps += 1

	func step(dt: float) -> StringName:
		if resolved != &"":
			return resolved
		if taps >= taps_needed:
			resolved = &"succeed"
			return resolved
		time_left -= dt
		if time_left <= 0.0:
			resolved = &"fail"
		return resolved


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
