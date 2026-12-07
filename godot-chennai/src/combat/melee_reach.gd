## Who a blow can reach, with a little forgiveness that stays fair (decision G-1300, 7 Dec 2026).
##
## - **The strike** (`in_reach`): someone is hit when their centre is within the weapon's range and
##   within its aim cone (`aim_assist`), the rule from before (TD-27). The blow's **aimed** target (the
##   one the player was turned to when the swing began) keeps `TRACK_GRACE` metres and `TRACK_ARC`
##   radians more, because they moved during the wind-up (a jab's 0.12 s at a walk is 0.17 m) and
##   the fist went where they were. Nobody behind a wall or a vehicle is ever hit (`blocked`).
## - **The soft lock** (`soft_target`): when a swing begins, the nearest person in a small cone in
##   front (`SOFT_CONE`) and a little beyond reach (`SOFT_EXTRA`) is the aim: the player turns to them
##   (at most `SOFT_CONE`) and steps in, so the fist meets the body instead of the air beside it.
##   Fight enemies keep their own, wider lock (`Melee.choose_lock`, G-951).
## Pure logic; positions are world metres (x, z), headings radians with 0 towards -Z (TD-2).
## Children are never candidates: the wiring passes only `FightSafety.adults_only` people.
class_name MeleeReach
extends RefCounted

## Extra metres and radians the aimed target keeps (it moved during the wind-up).
const TRACK_GRACE := 0.3
const TRACK_ARC := 0.25
## The soft lock's cone (half-angle, radians: about 40°) and its reach beyond the weapon's.
const SOFT_CONE := 0.7
const SOFT_EXTRA := 0.9
## A person's half-width: a wall or vehicle closer than their front (centre minus this) stops a blow.
const BODY_RADIUS := 0.35
## How far in front of the body a blow meets its target once stepped in (metres, centre to centre):
## the step-in stops here so the fist lands on the chest, not through it.
const CONTACT := 1.0


## The distance to (x, z) when a blow from `p_x, p_z` facing `heading` reaches it: within `reach`
## and `cone` radians of the facing, plus the grace when `aimed`. -1 when it does not reach.
static func in_reach(px: float, pz: float, heading: float, x: float, z: float, reach: float, cone: float, aimed: bool = false) -> float:
	var distance := RulesMath.hypot(x - px, z - pz)
	var within := reach + (TRACK_GRACE if aimed else 0.0)
	var arc := cone + (TRACK_ARC if aimed else 0.0)
	if distance >= within:
		return -1.0
	if distance < 0.05:
		return distance
	var bearing := atan2(-(x - px), -(z - pz))
	return distance if RulesMath.angle_between(bearing, heading) < arc else -1.0


## Whether something solid stands between the striker and a target `distance` metres away along
## the unit (dx, dz): `solid` is the first building, tree or vehicle along it (null: none), as
## `CombatWorld.solid_distance` answers. Solid behind the target's front does not count.
static func blocked(solid: Variant, distance: float) -> bool:
	if solid == null:
		return false
	return float(solid) < distance - BODY_RADIUS


## The soft lock when a swing begins: the index in `candidates` ([{x, z}, ...]) of the person to
## turn to, or -1. Within `reach + SOFT_EXTRA` and `SOFT_CONE` of the facing; the one nearest the
## facing line wins (distance plus the turn it needs, weighted), so the player is not swung round to
## someone at their side when someone stands in front. `clear`: Callable(index) -> bool, false when a
## wall or vehicle is in the way (optional).
static func soft_target(px: float, pz: float, heading: float, candidates: Array, reach: float, clear: Callable = Callable()) -> int:
	var best := -1
	var best_score := INF
	for i in candidates.size():
		var c: Dictionary = candidates[i]
		var dx := float(c["x"]) - px
		var dz := float(c["z"]) - pz
		var distance := sqrt(dx * dx + dz * dz)
		if distance > reach + SOFT_EXTRA or distance < 0.2:
			continue
		var off := RulesMath.angle_between(atan2(-dx, -dz), heading)
		if off > SOFT_CONE:
			continue
		var score := distance + off * 2.0
		if score < best_score and (not clear.is_valid() or bool(clear.call(i))):
			best = i
			best_score = score
	return best


## The heading that faces (x, z) from (px, pz).
static func facing(px: float, pz: float, x: float, z: float) -> float:
	return atan2(-(x - px), -(z - pz))


## The step-in speed (m/s, for the body's `knock`) toward a target `distance` metres away so the
## blow lands at about `CONTACT`: none when already that close, at most `max_speed` (0.32 m). The
## body's knock fades at its response rate (`PlayerController.RESPONSE`, 10/s), so a knock of v m/s
## carries it about v / 10 m: a nudge, not a teleport.
static func step_in_speed(distance: float, max_speed: float = 3.2) -> float:
	if distance <= CONTACT + 0.05:
		return 0.0
	return minf(max_speed, (distance - CONTACT) * 10.0)
