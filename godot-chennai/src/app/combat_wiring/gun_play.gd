class_name GunPlay
extends RefCounted
## The player's guns in play (decision G-1031; the owner's playtest: "when I pick up a gun and
## shoot, the bullets come from I don't know where; there is no proper aim and the gun is not
## properly held in the hand"). Composition glue between the camera, the figure, the rules and the
## effects; the choice of target is `GunAim`, the damage `Combat.shoot`.
##
## - **Aim** is the crosshair: the camera's centre ray from beside the player onwards (GTA's
##   convergence point), to the first wall, vehicle or person it meets, else the gun's range.
##   FIRE held, and AIM_HOLD after the last shot, is aiming: the camera goes over the right shoulder
##   (`FollowCamera.aim_mode`), the player faces the aim and strafes, the figure raises the gun
##   (`AimPose`) and the HUD shows the crosshair.
## - **Lock-on**: `GunAim.pick` keeps the fight's lock within its cone, else takes the enemy
##   nearest the aim within the gun's assist cone. The shot, the raised gun and the crosshair go to
##   that enemy's chest, and while FIRE is held the camera eases towards them (the aim assist a
##   thumb needs) unless the player is dragging the view.
## - **The shot** waits until the gun is up and the body faces the aim (at most FACE_WAIT), so it
##   leaves along the barrel. It starts at the muzzle (`WeaponModels.muzzle`), its tracer runs to
##   where each pellet really ends (the enemy's chest, what the 3D ray meets, or the range), the
##   muzzle flashes, the hands kick, the view kicks up and shakes by weapon, and puffs show where
##   it really hit.

## - **Aim assist (G-1342, owner 7 Dec 2026: "very hard to aim, it is not properly aimed")**: when
##   aiming starts, the camera snaps (SNAP_RATE for SNAP_TIME) to the target nearest the crosshair
##   within ACQUIRE_SCALE times the gun's cone; while aiming it keeps easing onto the locked target
##   (magnetism, ASSIST_RATE) unless the player drags the view, and the look is slower while aiming
##   (`FollowCamera.AIM_LOOK_SCALE`). With no fighting enemy, an adult civilian within
##   CIVILIAN_CONE of the crosshair is the aim (never further: the assist never swings a shot onto a
##   bystander the player was not pointing at); the shot then goes to their chest. Children are never
##   in the list (`FightSafety.adults_only`).
## - **Drawn** (G-1340): the gun is held and aimed only once drawn (`drawn`, the DRAW button).

## Seconds the gun stays raised after the last shot (or after FIRE is let go).
const AIM_HOLD := 0.9
## A press of FIRE let go before the gun is up still fires its round within this (G-1385).
const TAP_HOLD := 0.6
## The body faces the aim within this (radians) before a shot leaves, or the shot goes anyway after
## FACE_WAIT seconds of aiming.
const FACE_TOLERANCE := 0.45
const FACE_WAIT := 0.3
## The camera eases towards a locked enemy at this rate (1/s) while FIRE is held.
const ASSIST_RATE := 4.0
## The snap when aiming starts: the camera turns to the acquired target at SNAP_RATE (1/s) for
## SNAP_TIME seconds; the acquire cone is the gun's own times ACQUIRE_SCALE.
const SNAP_RATE := 18.0
const SNAP_TIME := 0.25
const ACQUIRE_SCALE := 2.0
## A civilian is aimed at only within this of the crosshair, radians (about 7 degrees).
const CIVILIAN_CONE := 0.12
## Per weapon: the view's kick up (radians), its shake (trauma) and the flash's size, from each gun's
## `GunStats` (13 Dec 2026).
static var RECOIL: Dictionary = _feel(0)
static var TRAUMA: Dictionary = _feel(1)
static var FLASH: Dictionary = _feel(2)


static func _feel(which: int) -> Dictionary:
	var out := {}
	for id in Weapons.guns():
		var g := Weapons.stats(id)
		out[id] = g.recoil_view if which == 0 else (g.trauma if which == 1 else g.flash)
	return out


## Heights above the player's feet: the chest (the rules' rays) and the shoulders (the aim's start).
const CHEST := 1.2
const SHOULDER := 1.42
## A shot's 3D ray also meets the world and vehicles (not the player).
const SHOT_MASK := PhysicsLayers.WORLD | PhysicsLayers.VEHICLES
const AIM_MASK := PhysicsLayers.WORLD | PhysicsLayers.VEHICLES | PhysicsLayers.PEOPLE

var rig: PlayerRig
var combat: Combat
var fighters: Fighters
var puffs: HitPuffs = null
var fx: GunFx = null
## (a: Vector2, b: Vector2) -> bool: nothing solid between two world points at chest height.
var line_clear: Callable = Callable()
## Multiplies the gun's assist cone (1: the weapon table's).
var cone_scale: float = 1.0
## A loaded gun drawn (G-1340): false keeps the hands free and the gun away. True for a GunPlay on
## its own (tests); the game sets it from `ArmsWiring.gun_drawn` each step.
var drawn: bool = true
## The adult civilian the aim is on ({id, x, z, person, source}), or {} (G-1342).
var target_civilian: Dictionary = {}
## A loaded gun in hand on foot, and aiming it now.
var holding := false
## FOCUS held (owner, 10 Dec 2026): the gun is up, the camera closes in, the aim picks a target and
## the shot goes where it points. Not held: a quick shot, loose by HIP_SPREAD radians either way,
## at no one in particular.
var focus := false
const HIP_SPREAD := 0.14
const FOCUS_SPREAD := 0.01
var aiming := false
## The enemy the aim is locked on (null: none), where the aim meets (scene) and its heading.
var target: Combat.Enemy = null
var aim_point: Vector3 = Vector3.ZERO
var aim_yaw: float = 0.0
## The last shot (tests): {muzzle, barrel, ends, target, aim_point, weapon, origin}.
var last_shot: Dictionary = {}
var _aim_for := 0.0
var _since_fire := 99.0
## FIRE last step, and the seconds left for a press that has not fired yet.
var _fire_was := false
## The gun being reloaded at the last step (the hands' reload starts when a reload does).
var _reload_was := ""
var _press_left := 0.0


static func make(player: PlayerRig, rules: Combat, people: Fighters) -> GunPlay:
	var g := GunPlay.new()
	g.rig = player
	g.combat = rules
	g.fighters = people
	return g


## One fixed step, before the rules' update. `fire`: FIRE held; `state` the player's (its heading
## is set to the aim); `lock_id` the fight's lock (-1 none). Returns the rules' shot (`fired` false
## when nothing left the gun this step).
func step(dt: float, at: Vector2, on_foot: bool, fire: bool, state: Combat.PlayerState, events: Array[Dictionary], civilians: Array, lock_id: int) -> Dictionary:
	var gun := combat.arsenal.gun()
	var gid := str(gun["id"])
	holding = on_foot and drawn and Weapons.is_gun(gid) and combat.arsenal.ammo_of(gid) > 0
	_since_fire += dt
	var reloading := combat.arsenal.reloading()
	if reloading != _reload_was:
		_reload_was = reloading
		if reloading != "" and holding and rig.body.figure != null:
			rig.body.figure.play_reload(float(Weapons.spec(reloading).get("reload", 1.2)))
	if not holding:
		_drop_aim()
		_press_left = 0.0
		_fire_was = fire
		return {"fired": false}
	# A tap is shorter than raising the gun (0.12 s): the press is kept until its round has left
	# (owner's phone, 8 Dec 2026: "sometimes it does not fire").
	_press_left = TAP_HOLD if fire and not _fire_was else maxf(0.0, _press_left - dt)
	_fire_was = fire
	var trigger := fire or _press_left > 0.0
	aiming = trigger or focus or _since_fire < AIM_HOLD
	rig.camera.aim_mode = 1.0 if (aiming and focus) else 0.0
	if not aiming:
		_aim_for = 0.0
		target = null
		target_civilian = {}
		return {"fired": false}
	_aim_for += dt
	# The wider acquire cone lasts the snap, so a target found as the aim came up is held while the
	# camera turns onto it.
	_aim(at, gun, lock_id, civilians, ACQUIRE_SCALE if _aim_for <= SNAP_TIME else 1.0)
	if not focus:
		# From the hip: no lock, no magnetism; it goes where the camera points.
		target = null
		target_civilian = {}
	var fig := rig.body.figure
	if fig != null:
		fig.aim_gun(aim_point - (rig.body.global_position + Vector3(0.0, SHOULDER, 0.0)), 0.2)
	if target != null or not target_civilian.is_empty():
		# The snap as the aim comes up, then the magnetism while it stays up (G-1342).
		var me := rig.body.global_position
		var rate := SNAP_RATE if _aim_for <= SNAP_TIME else ASSIST_RATE
		rig.camera.assist_yaw(GunAim.yaw_to(me.x, me.z, aim_point.x, aim_point.z), rate, dt)
	if not trigger:
		return {"fired": false}
	var raised := _aim_for >= AimPose.RAISE or _since_fire < AIM_HOLD
	var facing := RulesMath.angle_between(rig.body.yaw, aim_yaw) < FACE_TOLERANCE or _aim_for >= FACE_WAIT
	if not raised or not facing:
		return {"fired": false}
	state.heading = aim_yaw + randf_range(-1.0, 1.0) * (FOCUS_SPREAD if focus else HIP_SPREAD)
	var shot := combat.shoot(state, events, civilians, target, false)
	if bool(shot["fired"]):
		_since_fire = 0.0
		_press_left = 0.0
		_show_shot(shot, gid)
	return shot


## After the fight's strafe and lock (`CombatWiring._strafe_and_injury`): while aiming, the player
## faces the aim and the locked enemy is marked.
func after_strafe() -> void:
	if not aiming:
		return
	rig.body.face_yaw = aim_yaw
	fighters.mark_lock(target.id if target != null else -1)


## Where the crosshair goes (UI units), or {} when it is not shown: {point, gap, on_enemy}.
func crosshair(view_height: float) -> Dictionary:
	if not aiming or not holding:
		return {}
	var cam := rig.camera.camera
	if cam == null or not cam.is_inside_tree() or cam.is_position_behind(aim_point):
		return {}
	var gun := combat.arsenal.gun()
	var half_fov := deg_to_rad(cam.fov) * 0.5
	var gap := 6.0 + float(gun.get("spread", 0.0)) / maxf(0.01, half_fov) * view_height * 0.5
	return {"point": cam.unproject_position(aim_point), "gap": gap, "on_enemy": target != null or not target_civilian.is_empty()}


func _drop_aim() -> void:
	if aiming or rig.camera.aim_mode != 0.0:
		rig.camera.aim_mode = 0.0
	aiming = false
	_aim_for = 0.0
	target = null
	target_civilian = {}


## The camera's aim this step: the convergence point and its heading, then the lock-on (an enemy
## within the gun's cone, `scale` times wider as the aim comes up), else an adult civilian within
## CIVILIAN_CONE.
func _aim(at: Vector2, gun: Dictionary, lock_id: int, civilians: Array = [], scale: float = 1.0) -> void:
	var reach := float(gun["range"])
	var chest := rig.body.global_position + Vector3(0.0, CHEST, 0.0)
	var cam := rig.camera.camera
	var o := cam.global_position
	var d := -cam.global_basis.z.normalized()
	# The ray from where it passes the player onwards: nothing between the camera and the player
	# (a pole, a passer-by) takes the aim.
	var start := o + d * maxf(0.0, (chest - o).dot(d))
	var end := start + d * reach
	var hit := _ray(start, end, AIM_MASK)
	aim_point = (hit["position"] as Vector3) if not hit.is_empty() else end
	var flat := Vector2(aim_point.x - chest.x, aim_point.z - chest.z)
	aim_yaw = atan2(-flat.x, -flat.y) if flat.length() > 1.0 else rig.camera.yaw
	var sees := func(x: float, z: float) -> bool: return not line_clear.is_valid() or bool(line_clear.call(at, Vector2(x, z)))
	target = GunAim.pick(at.x, at.y, aim_yaw, gun, combat.enemies, lock_id, sees, cone_scale * scale)
	target_civilian = {}
	if target != null:
		aim_point = _chest(target)
		aim_yaw = GunAim.yaw_to(at.x, at.y, target.x, target.z)
		return
	var c := GunAim.pick_civilian(at.x, at.y, aim_yaw, float(gun.get("range", 0.0)), civilians, CIVILIAN_CONE * maxf(1.0, scale * 0.75), sees)
	if not c.is_empty():
		target_civilian = c
		aim_point = WorldOrigin.to_scene_xz(float(c["x"]), float(c["z"]), rig.body.global_position.y + GunAim.CHEST)
		aim_yaw = GunAim.yaw_to(at.x, at.y, float(c["x"]), float(c["z"]))


## An enemy's chest in the scene: on their drawn figure when there is one.
func _chest(e: Combat.Enemy) -> Vector3:
	var v: PersonView = fighters.view_of(e) if fighters != null else null
	if v != null and v.visible:
		return v.global_position + Vector3(0.0, GunAim.CHEST * v.scale.y, 0.0)
	var y := rig.body.global_position.y
	if fighters != null and fighters.ground_y.is_valid():
		y = float(fighters.ground_y.call(e.x, e.z))
	return WorldOrigin.to_scene_xz(e.x, e.z, y + GunAim.CHEST)


## The muzzle: the held gun's barrel end, else (no model loaded) in front of the right shoulder.
func muzzle() -> Vector3:
	var fig := rig.body.figure
	var m := WeaponModels.muzzle(fig)
	if m != Vector3.INF:
		return m
	var yaw := rig.body.yaw
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))
	return rig.body.global_position + Vector3(0.0, SHOULDER - 0.05, 0.0) + fwd * 0.55 + right * 0.12


func _show_shot(shot: Dictionary, gid: String) -> void:
	var from := muzzle()
	var fig := rig.body.figure
	var barrel := WeaponModels.barrel(fig)
	if barrel == Vector3.ZERO:
		barrel = (aim_point - from).normalized()
	var ends := PackedVector3Array()
	# Vehicles the misses met, with each round's damage there (G-1161: a police car's body and crew).
	var vehicle_hits: Array[Array] = []
	var feet := rig.body.global_position.y
	# The aim's slope from the muzzle: misses fly along it.
	var to_aim := aim_point - from
	var flat_aim := Vector2(to_aim.x, to_aim.z).length()
	var slope := to_aim.y / maxf(0.5, flat_aim)
	for pl: Dictionary in shot["pellets"]:
		var hit_enemy: Combat.Enemy = pl["hit"] as Combat.Enemy if pl["hit"] is Combat.Enemy else null
		var end: Vector3
		var puff := false
		var strength := 0.45
		if hit_enemy != null:
			end = _chest(hit_enemy)
			puff = true
			strength = 0.6
		elif int(pl["civilian"]) != -1:
			end = WorldOrigin.to_scene_xz(float(pl["to_x"]), float(pl["to_z"]), feet + GunAim.CHEST)
			puff = true
			strength = 0.6
		else:
			var flat_end := WorldOrigin.to_scene_xz(float(pl["to_x"]), float(pl["to_z"]), 0.0)
			var run := Vector2(flat_end.x - from.x, flat_end.z - from.z).length()
			end = Vector3(flat_end.x, from.y + slope * run, flat_end.z)
		var dir := (end - from).normalized()
		var normal := -dir
		if puff:
			# The rules hit someone: the puff on the near side of their chest.
			end -= dir * 0.18
		else:
			# A miss: what the 3D line really meets first (a wall above a low one, the ground when
			# aimed down), else it flies on to the range.
			var ray := _ray(from, end + dir * 0.6, SHOT_MASK)
			if not ray.is_empty():
				end = ray["position"] as Vector3
				normal = ray["normal"] as Vector3
				puff = true
				var met: Object = ray.get("collider") as Object
				if met is TrafficVehicleView:
					var run := Vector2(end.x - from.x, end.z - from.z).length()
					vehicle_hits.append([met, float(Weapons.hit_damage(Weapons.spec(gid), run))])
		ends.append(end)
		if fx != null:
			fx.tracer(from, end)
		if puff:
			CombatFx.puff(puffs, end, normal, strength)
	if fx != null:
		fx.flash(from, barrel, float(FLASH.get(gid, 1.0)))
	if fig != null:
		fig.gun_kick()
	rig.camera.add_recoil(float(RECOIL.get(gid, 0.03)))
	rig.camera.add_trauma(float(TRAUMA.get(gid, 0.1)))
	shot["vehicles"] = vehicle_hits
	last_shot = {"muzzle": from, "barrel": barrel, "ends": ends, "target": target.id if target != null else -1,
		"aim_point": aim_point, "weapon": gid, "origin": rig.body.global_position, "vehicles": vehicle_hits.size()}


func _ray(a: Vector3, b: Vector3, mask: int) -> Dictionary:
	var space := rig.body.get_world_3d().direct_space_state if rig.body.is_inside_tree() else null
	if space == null or a.distance_squared_to(b) < 1e-6:
		return {}
	var ex: Array[RID] = [rig.body.get_rid()]
	var q := PhysicsRayQueryParameters3D.create(a, b, mask, ex)
	return space.intersect_ray(q)
