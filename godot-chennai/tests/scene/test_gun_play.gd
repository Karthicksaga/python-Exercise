extends TestCase
## Shooting in play (G-1031, the owner's playtest: "when I pick up a gun and shoot, the bullets come
## from I don't know where; there is no proper aim"): on the fight's flat ground with the real
## player model, in game time. A shot starts at the gun's muzzle in the hand and leaves along the
## barrel, goes to the locked enemy, and with nobody to lock on follows the camera's crosshair;
## aiming puts the camera over the right shoulder and shows the crosshair where the shot will go.

const SAVE := "user://test-gun-play.json"
const WEAPONS := "user://test-gun-play-weapons.json"
## Degrees the shot's line may stray from the barrel's.
const BARREL_TOLERANCE := 12.0

var g: CombatGround


func before_each() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	g = CombatGround.make_fight(SAVE, WEAPONS, true)
	root.add_child(g)
	await wait_physics_frames(2)
	var err := await g.ready_fight()
	check(err == "", "the fight's loading: %s" % err)
	err = await g.rig.load_figure()
	check(err == "", "the player's model: %s" % err)
	await wait_physics_frames(2)


func _cw() -> CombatWiring:
	# These tests are about the focused aim (a lock, the camera over the shoulder); the loose shot has its own.
	g.combat.force_focus = true
	return g.combat


func _feet() -> Vector3:
	return g.rig.body.global_position


## Holds FIRE until a shot leaves (at most `frames`); the shot or {}.
func _fire_once(frames: int = 90) -> Dictionary:
	_cw().gunplay.last_shot = {}
	g.rig.controls.fire_held = true
	var ok := await wait_until(func() -> bool: return not _cw().gunplay.last_shot.is_empty(), frames)
	g.rig.controls.fire_held = false
	return _cw().gunplay.last_shot if ok else {}


func _check_from_the_hand(shot: Dictionary) -> void:
	var fig := g.rig.body.figure
	var muzzle: Vector3 = shot["muzzle"]
	var palm := fig.to_global(fig.poser.palm(1))
	check(muzzle.distance_to(palm) < 0.4, "the shot starts at the gun in the right hand (%.2f m from the palm)" % muzzle.distance_to(palm))
	var up := muzzle.y - _feet().y
	check(up > 1.1 and up < 1.75, "at chest to eye height (%.2f m)" % up)
	var tr := _cw().gunplay.fx.last_tracer
	check(tr.size() == 2 and tr[0].distance_to(muzzle) < 0.001, "the tracer starts at the muzzle")
	check(_cw().gunplay.fx.last_flash.distance_to(muzzle) < 0.001, "the flash is at the muzzle")
	var ends: PackedVector3Array = shot["ends"]
	var barrel: Vector3 = shot["barrel"]
	var off := rad_to_deg((ends[0] - muzzle).normalized().angle_to(barrel))
	check(off < BARREL_TOLERANCE, "the shot leaves along the barrel (%.1f degrees off)" % off)


func test_a_shot_leaves_the_muzzle_along_the_barrel_and_hits_the_locked_thief() -> bool:
	g.to_stage("bike-thieves", 3400)
	await wait_physics_frames(3)
	var o := g.layer.session.objective()
	g.put(o.x, o.z)
	assert_true(await wait_until(func() -> bool: return _cw().combat.enemies.size() >= 3, 240), "three thieves")
	var e: Combat.Enemy = _cw().combat.enemies[0]
	# Seven metres south of the thief, the camera a little off to the side: the lock takes the shot.
	g.put(e.x + 1.0, e.z + 7.0, 0.25)
	# Hands are free until a weapon is drawn (G-1340): DRAW the issued pistol first.
	_cw().arms.take_out(str(_cw().combat.arsenal.gun()["id"]))
	_cw()._lock = e.id
	_cw()._manual_lock_for = 4.0
	await wait_physics_frames(20)
	var health := e.health
	var shot := await _fire_once()
	if not assert_false(shot.is_empty(), "a shot"):
		return true
	assert_eq(int(shot["target"]), e.id, "aimed at the locked thief")
	assert_true(e.health < health, "and hit (%.0f -> %.0f)" % [health, e.health])
	_check_from_the_hand(shot)
	var ends: PackedVector3Array = shot["ends"]
	var chest := Vector3(e.x, _feet().y + GunAim.CHEST, e.z)
	var v := _cw().fighters.view_of(e)
	if v != null:
		chest = v.global_position + Vector3(0.0, GunAim.CHEST, 0.0)
	check(ends[0].distance_to(chest) < 0.45, "the tracer ends on the thief's chest (%.2f m)" % ends[0].distance_to(chest))
	check(RulesMath.angle_between(g.rig.body.yaw, GunAim.yaw_to(_feet().x, _feet().z, e.x, e.z)) < 0.5, "the player faces the thief")
	return true


func test_with_nobody_to_lock_on_the_shot_follows_the_crosshair() -> bool:
	_cw().combat.arsenal.give("pistol", 20)
	_cw().combat.arsenal.select("pistol")
	# Hands are free until a weapon is drawn (owner, 7 Dec 2026, G-1340): DRAW it first.
	_cw().arms.take_out("pistol")
	g.put(0.0, 0.0, 0.0)
	g.rig.camera.yaw = 1.2
	await wait_physics_frames(20)
	var shot := await _fire_once()
	if not assert_false(shot.is_empty(), "a shot"):
		return true
	assert_eq(int(shot["target"]), -1, "nobody locked")
	check(RulesMath.angle_between(_cw().gunplay.aim_yaw, 1.2) < 0.08, "the aim is the camera's heading (%.3f)" % _cw().gunplay.aim_yaw)
	_check_from_the_hand(shot)
	var ends: PackedVector3Array = shot["ends"]
	var m: Vector3 = shot["muzzle"]
	var flat := Vector2(ends[0].x - m.x, ends[0].z - m.z)
	check(flat.length() > 5.0 and RulesMath.angle_between(atan2(-flat.x, -flat.y), 1.2) < 0.1, "the tracer runs out along the crosshair (%.1f m)" % flat.length())
	check(RulesMath.angle_between(g.rig.body.yaw, 1.2) < FACE_LIMIT, "the player turned to the aim (%.2f)" % g.rig.body.yaw)
	return true


const FACE_LIMIT := 0.5


func test_aiming_puts_the_camera_over_the_shoulder_and_shows_the_crosshair() -> bool:
	_cw().combat.arsenal.give("pistol", 20)
	_cw().combat.arsenal.select("pistol")
	# Hands are free until a weapon is drawn (owner, 7 Dec 2026, G-1340): DRAW it first.
	_cw().arms.take_out("pistol")
	g.put(0.0, 0.0, 0.0)
	await wait_physics_frames(30)
	var cam := g.rig.camera
	var right := Vector3(cos(cam.yaw), 0.0, -sin(cam.yaw))
	var side_before := (cam.camera.global_position - _feet()).dot(right)
	var dist_before := cam.distance
	check(not _cw().hud.crosshair.visible, "no crosshair before aiming")
	g.rig.controls.fire_held = true
	await wait_game_seconds(0.5)
	var side := (cam.camera.global_position - _feet()).dot(right)
	check(side > side_before + 0.35, "over the right shoulder (%.2f m right, was %.2f)" % [side, side_before])
	check(cam.distance < dist_before - 1.0, "closer (%.1f m, was %.1f)" % [cam.distance, dist_before])
	await wait_frames(2)
	var ch := _cw().hud.crosshair
	check(ch.visible, "the crosshair shows while aiming")
	var centre := ch.get_viewport_rect().size * 0.5
	check(ch.point.distance_to(centre) < 6.0, "at the screen's centre with nobody locked (%s, centre %s)" % [ch.point, centre])
	g.rig.controls.fire_held = false
	await wait_game_seconds(GunPlay.AIM_HOLD + 0.6)
	await wait_frames(2)
	check(not ch.visible, "gone after the aim is let go")
	var side_after := (cam.camera.global_position - _feet()).dot(right)
	check(absf(side_after - side_before) < 0.1, "the camera back behind (%.2f m)" % side_after)
	return true


## G-1342 (owner, 7 Dec 2026: "very hard to aim"): raising the gun with the thieves well off the
## crosshair (the nearest 0.35-0.8 rad off) snaps the camera onto the fighting thief nearest the
## crosshair within the snap, and the crosshair shows on target, where the shot goes.
func test_raising_the_gun_snaps_the_aim_onto_a_thief_near_the_crosshair() -> bool:
	g.to_stage("bike-thieves", 3400)
	await wait_physics_frames(3)
	var o := g.layer.session.objective()
	g.put(o.x, o.z)
	assert_true(await wait_until(func() -> bool: return _cw().combat.enemies.size() >= 3, 240), "three thieves")
	var e: Combat.Enemy = _cw().combat.enemies[0]
	for t in _cw().combat.enemies:
		t.calm = false
	g.put(e.x, e.z + 8.0, 0.0)
	_cw().arms.take_out(str(_cw().combat.arsenal.gun()["id"]))
	await wait_physics_frames(2)
	var me := _feet()
	# Turn the camera so the thief nearest the crosshair is 0.35-0.8 rad off it: outside the plain
	# plain aim cone's middle, inside the snap's wider one (`GunPlay.ACQUIRE_SCALE`).
	var base := GunAim.yaw_to(me.x, me.z, e.x, e.z)
	var turn := 0.7
	for k in 25:
		var cand := base + (0.3 + 0.05 * float(k / 2)) * (1.0 if k % 2 == 0 else -1.0)
		var nearest := INF
		for t in _cw().combat.enemies:
			nearest = minf(nearest, RulesMath.angle_between(cand, GunAim.yaw_to(me.x, me.z, t.x, t.z)))
		if nearest >= 0.35 and nearest <= 0.8:
			turn = cand - base
			break
	g.rig.camera.yaw = base + turn
	await wait_physics_frames(10)
	var cam_before := g.rig.camera.yaw
	g.rig.controls.fire_held = true
	await wait_game_seconds(GunPlay.SNAP_TIME + 0.15)
	var t: Combat.Enemy = _cw().gunplay.target
	if not check(t != null, "locked on a thief"):
		g.rig.controls.fire_held = false
		return true
	me = _feet()
	var to_t := GunAim.yaw_to(me.x, me.z, t.x, t.z)
	var was := RulesMath.angle_between(cam_before, to_t)
	var off := RulesMath.angle_between(g.rig.camera.yaw, to_t)
	print("    aim snap: thief %d was %.3f rad off the camera, %.3f rad after %.2f s" % [t.id, was, off, GunPlay.SNAP_TIME + 0.15])
	check(was > 0.3, "it was well off the crosshair (%.3f rad)" % was)
	check(off < 0.12, "the camera snapped onto it (%.3f rad off)" % off)
	await wait_frames(2)
	var ch := _cw().hud.crosshair
	var cross := _cw().gunplay.crosshair(ch.get_viewport_rect().size.y)
	check(bool(cross.get("on_enemy", false)), "the crosshair shows on target")
	g.rig.controls.fire_held = false
	return true
