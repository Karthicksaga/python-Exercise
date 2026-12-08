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
## `durability.burn_seconds` counted from the moment it caught fire, whatever health it caught
## fire at (G-1321: 8-12 s for the kinds that explode, time to get out); hits drain it faster),
## wreck (0). A wreck that **burned out** smoulders, stays `WRECK_STAY` s and then fades away in
## `FADE_TIME`; one that **exploded** is gone at once (G-1322, the owner's play test of 7 Dec 2026:
## "the car should blast and it should disappear"): `fade()` is 1 from the blast on, so its node is
## put away in the same step and `ExplosionFx` leaves the scorch mark and the debris instead.
## A blast near by sets a vehicle alight on a short fuse (`blast_fuse`, `BlastRules`, G-1320).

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
## Rounds into the body (G-1161, `shot`): a round of SHOT_REFERENCE points (a pistol's) costs
## 1/SHOTS_PER_HIT of a reference hit, so a police car (`hits` 8) smokes after about 18 pistol
## rounds and its bonnet is in flames after about 32. Game-design estimates.
const SHOT_REFERENCE := 34.0
const SHOTS_PER_HIT := 4.0
## Street furniture that gives way (G-991) shares the driver's jolt by its mass, but the body
## meets a steel pole head on: the body's hit is the approach speed times the item's mass over
## this (at most 1), so a lamp pole (900 kg) dents a car like a wall at the speed it was hit and a
## crate (25 kg) hardly at all (G-1321; game-design estimate).
const RIGID_MASS := 900.0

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
## Health when it caught fire (the burn's start, for `burn_progress`).
var _burn_from: float = FLAMES_BELOW


func _init(d: VehicleType.Durability = null) -> void:
	durability = d if d != null else VehicleType.Durability.new()
	_burn_rate = FLAMES_BELOW / durability.burn_seconds


## The hit (km/h) the body takes from a measured impact whose driver felt `severity_kmh`: the felt
## severity, or for street furniture that gave way the approach speed into it scaled by its mass
## (`RIGID_MASS`, G-1321).
static func body_kmh(i: CrashRules.Impact, severity_kmh: float) -> float:
	if i == null or not i.gives_way or not is_finite(i.other_mass):
		return severity_kmh
	var n := Vector2(i.normal.x, i.normal.z)
	var into := i.approach.length() if n.length_squared() < 1e-6 else absf(i.approach.dot(n.normalized()))
	return maxf(severity_kmh, into * 3.6 * minf(1.0, i.other_mass / RIGID_MASS))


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


## Takes a round (or a pellet) of `damage` points (the weapon table's, G-1161); returns the health
## lost. Rounds wear the body down step by step (no `ONE_HIT_FLOOR`: many small hits); a wreck takes
## nothing more.
func shot(damage: float) -> float:
	if _stage == Stage.WRECK or damage <= 0.0:
		return 0.0
	var per_hit := (MAX - FLAMES_BELOW) / maxf(1.0, durability.hits)
	var lost := minf(health, per_hit * damage / SHOT_REFERENCE / SHOTS_PER_HIT)
	health -= lost
	_update_stage()
	return lost


## A blast near by (G-1320, `BlastRules.chain_fuse`): set alight now and burned down in `seconds`
## (it then explodes or burns out like any fire). A wreck takes nothing; a fire already shorter
## than that is kept. Returns true when this set it alight or shortened its fire.
func blast_fuse(seconds: float) -> bool:
	if _stage == Stage.WRECK or seconds <= 0.0:
		return false
	if _stage == Stage.BURNING and health / maxf(_burn_rate, 1e-4) <= seconds:
		return false
	if health > FLAMES_BELOW:
		health = FLAMES_BELOW
		_update_stage()
	_burn_rate = maxf(health, 1e-3) / seconds
	return true


## 0 as the fire starts, 1 as it burns down (the flames grow, `CrashEffects`); 0 when not burning.
func burn_progress() -> float:
	if _stage != Stage.BURNING:
		return 0.0
	return clampf(1.0 - health / maxf(_burn_from, 1e-3), 0.0, 1.0)


## Seconds left before the fire ends it (INF when not burning; hits shorten it).
func burn_left() -> float:
	if _stage != Stage.BURNING:
		return INF
	return health / maxf(_burn_rate, 1e-4)


## It blew up: the vehicle is gone (its node is put away; G-1322).
func gone() -> bool:
	return _stage == Stage.WRECK and exploded


## Advances the fire and the wreck by `dt` game seconds. Cheap when clean.
func step(dt: float) -> void:
	match _stage:
		Stage.BURNING:
			health = maxf(0.0, health - _burn_rate * dt)
			_update_stage()
		Stage.WRECK:
			var before := wreck_age
			wreck_age += dt
			if not exploded and before < WRECK_STAY + FADE_TIME and wreck_age >= WRECK_STAY + FADE_TIME:
				_events.append(&"faded")


func stage() -> Stage:
	return _stage


## 0..1 of the health left (the HUD bar).
func share() -> float:
	return health / MAX


## 0 while the wreck stands, rising to 1 as it fades away; 1 at once after an explosion (G-1322).
func fade() -> float:
	if _stage != Stage.WRECK:
		return 0.0
	if exploded:
		return 1.0
	return clampf((wreck_age - WRECK_STAY) / FADE_TIME, 0.0, 1.0)


## A burned-out wreck smoulders a while (an exploded one is gone: its smoke is the blast's).
func smouldering() -> bool:
	return _stage == Stage.WRECK and not exploded and wreck_age < SMOULDER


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
	_burn_rate = FLAMES_BELOW / durability.burn_seconds
	_burn_from = FLAMES_BELOW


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
				# The fire lasts the kind's `burn_seconds` from now, whatever health it caught at (G-1321).
				_burn_from = maxf(health, 1e-3)
				_burn_rate = _burn_from / durability.burn_seconds
			Stage.WRECK:
				exploded = durability.explodes
				_events.append(&"exploded" if exploded else &"burned_out")
	_stage = next
