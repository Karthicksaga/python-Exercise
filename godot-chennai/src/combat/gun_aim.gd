class_name GunAim
extends RefCounted
## Who a gun aimed along a heading locks on to (decision G-1031). Pure rules, no nodes: the wiring
## gives the aim (the camera's crosshair, as a heading on the ground) and the rules' enemies.
##
## - The **lock** (the LOCK SWITCH's choice, or the fight's lock) is kept while it stands within
##   `LOCK_CONE` of the aim, in range and in sight: aim roughly at a locked enemy and the shot goes
##   to them.
## - Otherwise the **aim assist**: the standing, fighting enemy nearest the aim within the gun's
##   own cone (`aim_assist` in the weapon table; touch players have no finer aim than the camera,
##   so the cone is the assist), scaled by `cone_scale`.
## - A **calm** person (a crew on its corner) is only taken when aimed at almost exactly
##   (`CALM_CONE`): the assist never turns a shot on someone who was not fighting.

## The lock is kept within this angle of the aim, radians (about 50 degrees).
const LOCK_CONE := 0.9
## A calm enemy is only aimed at within this, radians (about 3.5 degrees).
const CALM_CONE := 0.06
## Nobody closer than this is aimed at (the rules' own minimum), metres.
const NEAREST := 0.3
## Height of the chest the shots go to above a person's feet, metres.
const CHEST := 1.15


## Heading (yaw: 0 towards -Z, + to the left) from (px, pz) to (x, z).
static func yaw_to(px: float, pz: float, x: float, z: float) -> float:
	return atan2(-(x - px), -(z - pz))


## The enemy a shot aimed along `aim_yaw` from (px, pz) goes to, or null (the shot goes along the
## aim). `sees(x, z) -> bool`: nothing solid between the player and that point.
static func pick(px: float, pz: float, aim_yaw: float, gun: Dictionary, enemies: Array[Combat.Enemy], lock_id: int, sees: Callable, cone_scale: float = 1.0) -> Combat.Enemy:
	var reach := float(gun.get("range", 0.0))
	if lock_id >= 0:
		for e in enemies:
			if e.id != lock_id:
				continue
			if _standing(e) and not e.calm:
				var d := RulesMath.hypot(e.x - px, e.z - pz)
				if d > NEAREST and d <= reach and RulesMath.angle_between(yaw_to(px, pz, e.x, e.z), aim_yaw) <= LOCK_CONE and sees.call(e.x, e.z):
					return e
			break
	var cone := float(gun.get("aim_assist", 0.0)) * cone_scale
	var best: Combat.Enemy = null
	var best_angle := INF
	for e in enemies:
		if not _standing(e):
			continue
		var d := RulesMath.hypot(e.x - px, e.z - pz)
		if d <= NEAREST or d > reach:
			continue
		var off := RulesMath.angle_between(yaw_to(px, pz, e.x, e.z), aim_yaw)
		if off >= (CALM_CONE if e.calm else cone) or off >= best_angle:
			continue
		if sees.call(e.x, e.z):
			best = e
			best_angle = off
	return best


## The adult civilian (`civilians`: [{id, x, z, ...}], adults only, `FightSafety.adults_only`) a
## shot aimed along `aim_yaw` goes to: the one nearest the aim within `cone` radians and `reach`
## metres, in sight; {} none (G-1342).
static func pick_civilian(px: float, pz: float, aim_yaw: float, reach: float, civilians: Array, cone: float, sees: Callable) -> Dictionary:
	var best: Dictionary = {}
	var best_angle := INF
	for c: Dictionary in civilians:
		var x := float(c["x"])
		var z := float(c["z"])
		var d := RulesMath.hypot(x - px, z - pz)
		if d <= NEAREST or d > reach:
			continue
		var off := RulesMath.angle_between(yaw_to(px, pz, x, z), aim_yaw)
		if off >= cone or off >= best_angle:
			continue
		if sees.call(x, z):
			best = c
			best_angle = off
	return best


static func _standing(e: Combat.Enemy) -> bool:
	return e.health > 0.0 and e.floored <= 0.0
