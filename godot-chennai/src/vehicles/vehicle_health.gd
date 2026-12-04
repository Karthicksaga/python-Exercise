class_name VehicleHealth
extends RefCounted
## How much a vehicle's body has left (decision G-990, the owner's playtest of 4 Dec 2026: "the car
## should absorb 5-10 hits depending on the vehicle, then smoke, flames from the bonnet, burn and
## explode or burn out"). Pure rules, no nodes: `Vehicle` and `TrafficVehicleView` each own one,
## `DrivingWiring` steps the burning ones and draws what the stage shows.
##
## **One hit** is judged by its severity (`CrashRules.severity`, km/h: the change of velocity the
## body felt, shared by mass against kinematic traffic and against street furniture that gives
## way). Damage grows with the hit's energy, not its speed: a hit of `REFERENCE_KMH` (a wall at
## 35 km/h) costs `(MAX - FLAMES_BELOW) / durability.hits`, a hit of s km/h costs that times (energy, not speed)
## `(s / REFERENCE_KMH) ^ EXPONENT`. Below `FELT_FROM` the body takes nothing (parking bumps).
## So a hatchback (`hits` 7) is dented by its first real hit, smokes from the fifth and its bonnet
## is in flames on the seventh; a motorbike burns after five, a truck or a bus after ten.
##
## **Stages** by health: clean, dented (below `DENTED_BELOW`), smoking (below `SMOKING_BELOW`),
## burning (at or below `FLAMES_BELOW`: flames from the bonnet; health then drains to 0 over
## `durability.burn_seconds`, hits drain it faster), wreck (0: it exploded or burned out; it
## smoulders, stays `WRECK_STAY` s and then fades away in `FADE_TIME`).

enum Stage { CLEAN, DENTED, SMOKING, BURNING, WRECK }

const MAX := 100.0
const FELT_FROM := 8.0
const REFERENCE_KMH := 35.0
const EXPONENT := 2.0
const DENTED_BELOW := 95.0
const SMOKING_BELOW := 55.0
const FLAMES_BELOW := 25.0
## A single hit leaves a body that was not yet burning at least this share of `FLAMES_BELOW`.
const ONE_HIT_FLOOR := 0.6
## Seconds a burned-out wreck stands, then the seconds it takes to fade away.
const WRECK_STAY := 40.0
const FADE_TIME := 2.5
## Seconds a wreck keeps smouldering after the fire.
const SMOULDER := 14.0
## A burning vehicle's driver still in the seat loses this much health per second; the
## explosion costs a driver still inside this much (G-990: "if the player stays inside, damage them").
const DRIVER_BURN := 6.0
const EXPLOSION_DRIVER := 70.0
## Someone on foot this close (metres) to an explosion is hurt, up to `EXPLOSION_NEAR` at the car.
const EXPLOSION_REACH := 7.0
const EXPLOSION_NEAR := 45.0
## Nodes with health past clean join this group (`DrivingWiring` steps and draws them).
const GROUP := &"damaged_vehicles"

var durability: VehicleType.Durability
var health: float = MAX
## Seconds in the wreck stage (smoulder, stay, fade).
var wreck_age: float = 0.0
## True when the fire ended in an explosion (false: burned out); only in the wreck stage.
var exploded: bool = false
## Events since the last `consume_events`: &"dented", &"smoking", &"ignited", &"exploded",
## &"burned_out", &"faded".
var _events: Array[StringName] = []
var _stage: Stage = Stage.CLEAN
var _burn_rate: float = 0.0


func _init(d: VehicleType.Durability = null) -> void:
	durability = d if d != null else VehicleType.Durability.new()
	_burn_rate = FLAMES_BELOW / durability.burn_seconds


## Health lost to a hit of `severity_kmh` (km/h) for this durability.
static func damage_for(d: VehicleType.Durability, severity_kmh: float) -> float:
	if severity_kmh < FELT_FROM:
		return 0.0
	var per_hit := (MAX - FLAMES_BELOW) / maxf(1.0, d.hits)
	return minf(MAX, per_hit * pow(severity_kmh / REFERENCE_KMH, EXPONENT))


## Takes a hit; returns the health lost. A wreck takes nothing more.
func hit(severity_kmh: float) -> float:
	if _stage == Stage.WRECK:
		return 0.0
	var lost := minf(health, damage_for(durability, severity_kmh))
	if lost <= 0.0:
		return 0.0
	if health > FLAMES_BELOW:
		# One hit, however hard, only sets a sound body alight: the driver always gets the fire's
		# time to jump out (never an explosion out of nowhere).
		lost = minf(lost, health - FLAMES_BELOW * ONE_HIT_FLOOR)
	health -= lost
	_update_stage()
	return lost


## Advances the fire and the wreck by `dt` game seconds. Cheap when clean.
func step(dt: float) -> void:
	match _stage:
		Stage.BURNING:
			health = maxf(0.0, health - _burn_rate * dt)
			_update_stage()
		Stage.WRECK:
			var before := wreck_age
			wreck_age += dt
			if before < WRECK_STAY + FADE_TIME and wreck_age >= WRECK_STAY + FADE_TIME:
				_events.append(&"faded")


func stage() -> Stage:
	return _stage


## 0..1 of the health left (the HUD bar).
func share() -> float:
	return health / MAX


## 0 while the wreck stands, rising to 1 as it fades away.
func fade() -> float:
	if _stage != Stage.WRECK:
		return 0.0
	return clampf((wreck_age - WRECK_STAY) / FADE_TIME, 0.0, 1.0)


func smouldering() -> bool:
	return _stage == Stage.WRECK and wreck_age < SMOULDER


## The engine runs (a wreck's does not).
func drivable() -> bool:
	return _stage != Stage.WRECK


## The model's look: 0 clean, 1 dented, 2 battered (smoking and burning), 3 charred (the wreck).
func look() -> int:
	match _stage:
		Stage.CLEAN:
			return 0
		Stage.DENTED:
			return 1
		Stage.WRECK:
			return 3
	return 2


func consume_events() -> Array[StringName]:
	var out := _events
	_events = []
	return out


## Back to new (a garage, a respawn).
func repair() -> void:
	health = MAX
	wreck_age = 0.0
	exploded = false
	_events.clear()
	_stage = Stage.CLEAN


## Stage for a health value (tests).
static func stage_of(h: float) -> Stage:
	if h <= 0.0:
		return Stage.WRECK
	if h <= FLAMES_BELOW + 1e-4:
		return Stage.BURNING
	if h < SMOKING_BELOW:
		return Stage.SMOKING
	if h < DENTED_BELOW:
		return Stage.DENTED
	return Stage.CLEAN


func _update_stage() -> void:
	var next := stage_of(health)
	if next == _stage:
		return
	# Never back down the stages without `repair` (a wreck stays a wreck).
	if next < _stage:
		return
	for s in range(int(_stage) + 1, int(next) + 1):
		match s:
			Stage.DENTED:
				_events.append(&"dented")
			Stage.SMOKING:
				_events.append(&"smoking")
			Stage.BURNING:
				_events.append(&"ignited")
			Stage.WRECK:
				exploded = durability.explodes
				_events.append(&"exploded" if exploded else &"burned_out")
	_stage = next
