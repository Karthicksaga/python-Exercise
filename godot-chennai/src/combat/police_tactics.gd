class_name PoliceTactics
extends RefCounted
## How armed officers move in a gunfight (decision G-1013; the owner's playtest of 4 Dec 2026:
## "they take cover, flank, use fire and do not stand still"). Pure geometry; `Combat` asks it where
## to go and does the walking, the sight lines and the shooting:
## - **Flank**: each officer has a slot round the player, to the player's sides and back (by id:
##   left or right, 0.7, 1.25 or 1.8 rad from where the player faces), at its gun's preferred range
##   (`RANGE`). It moves there, strafes once there, and fires when it is one of the officers whose
##   turn it is (`PoliceResponse.SHOOTERS`).
## - **Cover**: an officer just hit (or badly hurt) looks for a spot a few metres off that the
##   player cannot see (`cover_candidates`, checked by `Combat` with the world's sight lines), runs
##   there and stays `COVER_FOR` s, then comes out again to its slot.
## - Out of sight or out of range it closes in towards the player, round walls.
## Every number is a game-design estimate.

## The distance an officer keeps with each gun, metres.
## From each gun's data (`GunStats.police_range`).
static var RANGE: Dictionary = _ranges()


static func _ranges() -> Dictionary:
	var out := {}
	for id in Weapons.guns():
		out[id] = Weapons.stats(id).police_range
	return out
## Seconds between decisions (plus up to TACTIC_JITTER at random), and in cover.
const TACTIC_EVERY := 1.4
const TACTIC_JITTER := 0.8
const COVER_FOR := 2.2
const COVER_JITTER := 1.2
## A hit this recent sends an officer to cover; below this share of health, half the time.
const COVER_AFTER_HIT := 1.2
const COVER_BELOW := 0.5
## Cover is looked for this far off (metres), in this many directions, never nearer the player than
## COVER_CLEAR.
const COVER_STEPS: Array[float] = [3.0, 5.5]
const COVER_DIRECTIONS := 8
const COVER_CLEAR := 4.0
## Running to a slot or to cover, m/s; within ARRIVED m of the slot an officer strafes instead.
const RUN_SPEED := 3.6
const ARRIVED := 1.2
## Seconds between an officer's sight checks (a ray each).
const LOOK_EVERY := 0.15


static func preferred_range(weapon: String) -> float:
	return float(RANGE.get(weapon, 10.0))


## The angle (radians, the game's heading convention) round the player where officer `id` stands.
static func slot_angle(player_heading: float, id: int) -> float:
	var side := 1.0 if id % 2 == 0 else -1.0
	var k := float((id / 2) % 3)
	return player_heading + side * (0.7 + 0.55 * k)


## Where officer `id` with `weapon` wants to stand round a player at (px, pz) facing `heading`.
static func flank_point(px: float, pz: float, heading: float, id: int, weapon: String) -> Vector2:
	var a := slot_angle(heading, id)
	return Vector2(px, pz) + Vector2(-sin(a), -cos(a)) * preferred_range(weapon)


## Places a few metres from (x, z) to try as cover, nearest first: [Vector2 point, Vector2 unit
## direction, float distance]. `Combat` keeps the first whose path is open, that the player cannot
## see and that is not too near them.
static func cover_candidates(x: float, z: float) -> Array[Array]:
	var out: Array[Array] = []
	for r in COVER_STEPS:
		for i in COVER_DIRECTIONS:
			var a := TAU * float(i) / float(COVER_DIRECTIONS)
			var d := Vector2(-sin(a), -cos(a))
			out.append([Vector2(x, z) + d * r, d, r])
	return out
