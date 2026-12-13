class_name PoliceResponse
extends RefCounted
## How hard the police come at each wanted level (decision G-1012; the owner's playtest of
## 4 Dec 2026: "after a police officer dies other police must keep arriving and use guns; at five
## stars many police must come and try to kill the player"). One table, by stars (index 0..5), read
## by `Wanted.police_units`, `PoliceFleet` and `PoliceWiring`:
## - **Cars** chasing at once (`Wanted.CARS`) and **officers on foot** standing at once
##   (`Wanted.OFFICERS`, the reinforcement target): dead officers stay dead and are struck off their
##   car's crew (TD-28); when fewer stand than the level wants, new ones come from out of sight, by
##   car (a new unit for an abandoned one) and, from three stars, on foot in waves (`WAVE_EVERY`,
##   `WAVE_SIZE`) so a phone preset with few cars still reaches its count.
## - **Weapons**: below three stars officers walk up to arrest (no blows, no guns); from three every
##   officer carries a gun: the mix by slot (`WEAPONS`): pistols at three, a shotgun among them at
##   four, carbines (the `smg` rules) and shotguns among the pistols at five. Officers already out
##   draw their gun when the level reaches three.
## - **Shooters**: at most `SHOOTERS` officers fire at the same time; the rest move to flank or into
##   cover (`PoliceTactics`), so nobody stands still and the player can survive a few seconds.
## - **Crew** per car and the **deploy range** (how near a car pulls up before its crew gets out).
## Phone budgets (documented in `QualitySettings`): the cars are capped by the preset's
## `police_cars` (Low 2, Medium 4, High 5) and the officers on foot by `police_foot` (Low 6,
## Medium 8, High 10); every figure is a pooled fighter (`Fighters.cap`). No helicopter or army:
## the game has no police aircraft or soldiers yet (optional in the brief, only if they existed).
## Every number is a game-design estimate.

const CARS: Array[int] = [0, 1, 2, 3, 4, 5]
const OFFICERS: Array[int] = [0, 2, 3, 5, 8, 10]
const CREW: Array[int] = [0, 2, 2, 2, 3, 3]
const SHOOTERS: Array[int] = [0, 0, 0, 3, 4, 5]
## Seconds between waves on foot, and how many come in one (0: none at that level).
const WAVE_EVERY: Array[float] = [0.0, 0.0, 0.0, 12.0, 9.0, 7.0]
const WAVE_SIZE: Array[int] = [0, 0, 0, 2, 3, 3]
## Metres from the player a wave on foot starts (round a corner, out of sight when it can be).
const WAVE_NEAR := 32.0
const WAVE_FAR := 55.0
## A stopped car lets its crew out this near the player (metres).
const DEPLOY_RANGE: Array[float] = [0.0, 16.0, 16.0, 28.0, 32.0, 36.0]
## Each officer's gun by slot (the slot cycles): from ARMED_FROM stars.
## At five stars the armed police bring their service rifles (13 Dec 2026: guns stay rare on the
## street and police-heavy).
const WEAPONS := {
	3: ["pistol"],
	4: ["pistol", "revolver", "shotgun", "pistol", "carbine"],
	5: ["pistol", "service_rifle", "shotgun", "carbine", "smg", "service_rifle", "revolver", "coach_gun"],
}
## An officer's health (the street's enemies have 100).
const OFFICER_HEALTH := 100.0
## Rounds an officer's gun drops with (picked up by the player, G-1014).
## From each gun's data (`GunStats.drop_ammo`).
static var DROP_AMMO: Dictionary = _drops()


static func _drops() -> Dictionary:
	var out := {}
	for id in Weapons.guns():
		out[id] = Weapons.stats(id).drop_ammo
	return out


static func _at(table: Array, stars: int) -> Variant:
	return table[clampi(stars, 0, table.size() - 1)]


static func cars(stars: int) -> int:
	return int(_at(CARS, stars))


static func officers(stars: int) -> int:
	return int(_at(OFFICERS, stars))


static func crew(stars: int) -> int:
	return int(_at(CREW, stars))


static func shooters(stars: int) -> int:
	return int(_at(SHOOTERS, stars))


static func wave_every(stars: int) -> float:
	return float(_at(WAVE_EVERY, stars))


static func wave_size(stars: int) -> int:
	return int(_at(WAVE_SIZE, stars))


static func deploy_range(stars: int) -> float:
	return float(_at(DEPLOY_RANGE, stars))


## The gun of the officer in `slot` at `stars` ("fists" below `Wanted.ARMED_FROM`).
static func weapon_for(stars: int, slot: int) -> String:
	var s := clampi(stars, 0, Wanted.MAX_STARS)
	if s < Wanted.ARMED_FROM:
		return "fists"
	var mix: Array = WEAPONS[s]
	return str(mix[posmod(slot, mix.size())])


## The officers on foot the level wants, within the preset's cap.
static func foot_target(stars: int, cap: int) -> int:
	return mini(officers(stars), maxi(0, cap))


## Rounds a dropped gun holds.
static func drop_ammo(weapon: String) -> int:
	return int(DROP_AMMO.get(weapon, 0))
