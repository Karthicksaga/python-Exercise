class_name BlastRules
extends RefCounted
## What a vehicle's explosion does to what is round it (decision G-1320, the owner's play test of
## 7 Dec 2026: "when the blast happens I expect the player to die and come back from the hospital;
## this is for all the blasts"). Pure rules, no nodes: `DrivingWiring` applies them to vehicles,
## `CombatWiring` to the player, the fighters and the police, `StreetReactions` to the street.
##
## - **People:** anyone inside the vehicle, or within `LETHAL_REACH` of the blast, takes
##   `LETHAL` (more than any health: the player is knocked out, a person or an officer dies).
##   Further out the damage falls from `LETHAL_EDGE` (a full health's worth: still lethal to a
##   healthy adult at 6 m) to `WOUND_EDGE` (a wound) at `WOUND_REACH`; beyond it nothing. Children
##   are never in reach of anything that can hurt (AGENTS.md), so no rule here needs them.
## - **Vehicles:** within `CHAIN_REACH` a vehicle is set alight on a short fuse (it explodes, or
##   burns out, `chain_fuse` seconds later, nearer sooner: a chain reaction with a delay); within
##   `DENT_REACH` it is dented as by a hit of `dent_kmh`. Props and trees are not touched.
## - Numbers are game-design estimates (a car's fuel tank and tyres going up), not measured.

const LETHAL_REACH := 6.0
const WOUND_REACH := 10.0
## Damage at `LETHAL_REACH` (just outside it) and at `WOUND_REACH`.
const LETHAL_EDGE := 100.0
const WOUND_EDGE := 15.0
## More than any health in the game (player 100, officers and fighters below that).
const LETHAL := 1000.0
## Vehicles this near catch fire on a fuse of `FUSE_NEAR` (at the blast) to `FUSE_FAR` (at the edge).
const CHAIN_REACH := 5.0
const FUSE_NEAR := 1.6
const FUSE_FAR := 3.2
## Vehicles this near are dented by a hit of `DENT_NEAR` km/h at the blast falling to 0 at the edge.
const DENT_REACH := 12.0
const DENT_NEAR := 60.0
## The camera shakes within this many metres (trauma falls with distance).
const SHAKE_REACH := 35.0


## Damage to a person `distance` metres from the blast (`inside`: in the vehicle that blew up).
static func person_damage(distance: float, inside: bool = false) -> float:
	if inside or distance <= LETHAL_REACH:
		return LETHAL
	if distance >= WOUND_REACH:
		return 0.0
	var k := (distance - LETHAL_REACH) / (WOUND_REACH - LETHAL_REACH)
	return lerpf(LETHAL_EDGE, WOUND_EDGE, k)


## True when the blast kills whoever is there (whatever their health).
static func lethal(distance: float, inside: bool = false) -> bool:
	return inside or distance <= LETHAL_REACH


## Seconds until a vehicle `distance` metres from the blast goes up too; -1: it does not catch fire.
static func chain_fuse(distance: float) -> float:
	if distance > CHAIN_REACH:
		return -1.0
	return lerpf(FUSE_NEAR, FUSE_FAR, clampf(distance / CHAIN_REACH, 0.0, 1.0))


## The hit (km/h, as `VehicleHealth.hit` takes it) a vehicle `distance` metres away feels.
static func dent_kmh(distance: float) -> float:
	if distance >= DENT_REACH:
		return 0.0
	return DENT_NEAR * (1.0 - distance / DENT_REACH)


## Camera trauma 0..1 at `distance` metres.
static func shake(distance: float) -> float:
	return clampf(1.0 - distance / SHAKE_REACH, 0.0, 1.0)


## The phone buzz and pad rumble (`HapticsPlan.play`'s plan) at `distance`: strong near, nothing
## beyond the shake's reach.
static func haptics(distance: float) -> Dictionary:
	var k := shake(distance)
	if k <= 0.0:
		return {}
	return {"ms": roundi(lerpf(120.0, 520.0, k)), "amp": lerpf(0.45, 1.0, k), "weak": lerpf(0.3, 1.0, k), "strong": lerpf(0.4, 1.0, k), "seconds": lerpf(0.25, 0.8, k)}
