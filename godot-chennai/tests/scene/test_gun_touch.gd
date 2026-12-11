extends TestCase
## The gun under thumbs (G-1385, the owner's phone, 8 Dec 2026: "gun firing is good but sometimes it
## does not aim or fire properly"): real screen touches on the controls, on the fight's flat ground,
## in game time. A quick tap fires; FIRE works with the move stick held and its own thumb turns the
## view; close targets are hit; a wall between stops the shot; ammo picked up for the drawn gun or
## for another one leaves the gun in the hand.

const SAVE := "user://test-gun-touch.json"
const WEAPONS := "user://test-gun-touch-weapons.json"
const MOVE_FINGER := 1
const FIRE_FINGER := 2
## The test's own enemies: a police crew's group name, which the fight keeps whatever the stage asks
## for (other groups are swept away each step).
const GROUP := "police:touch"

var g: CombatGround


func before_each() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	g = CombatGround.make_fight(SAVE, WEAPONS)
	root.add_child(g)
	await wait_physics_frames(2)
	var err := await g.ready_fight()
	check(err == "", "the fight's loading: %s" % err)
	# The ground drives the player itself by default; here the touches do.
	g.rig.reads_devices = true
	g.put(500.0, 500.0)
	_cw().combat.arsenal.give("pistol", 24)
	_cw().arms.take_out("pistol")
	check(await wait_until(func() -> bool: return g.rig.controls.fight_button(&"fire").visible, 120), "FIRE is on screen")
	await wait_physics_frames(3)


func _cw() -> CombatWiring:
	# These tests are about the focused aim (a lock, the camera over the shoulder); the loose shot has its own.
	g.combat.force_focus = true
	return g.combat


func _ammo() -> int:
	return _cw().combat.arsenal.ammo_of("pistol")


func _touch(finger: int, at: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = finger
	e.position = at
	e.pressed = down
	g.rig.controls._input(e)


func _drag(finger: int, at: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = finger
	e.position = at
	g.rig.controls._input(e)


func _fire_at() -> Vector2:
	return g.rig.controls.fight_button(&"fire").get_global_rect().get_center()


func _thug(dx: float, dz: float) -> Combat.Enemy:
	var at := Vector2(g.rig.body.global_position.x, g.rig.body.global_position.z)
	_cw().combat.spawn_group(GROUP, [EnemySpot.make(at.x + dx, at.y + dz, false, 1000.0)])
	return _cw().combat.enemies[_cw().combat.enemies.size() - 1]


func test_a_quick_tap_fires_once() -> bool:
	for frames: int in [0, 2, 5]:
		var before := _ammo()
		_touch(FIRE_FINGER, _fire_at(), true)
		await wait_physics_frames(frames)
		_touch(FIRE_FINGER, _fire_at(), false)
		await wait_game_seconds(1.5)
		assert_eq(before - _ammo(), 1, "a tap of %d steps fires one round" % frames)
	return true


func test_fire_with_the_stick_held_hits_while_moving() -> bool:
	var e := _thug(0.0, -9.0)
	var stick := g.rig.controls.zone(&"move_zone").get_center()
	_touch(MOVE_FINGER, stick, true)
	_drag(MOVE_FINGER, stick + Vector2(30.0, -30.0))
	_touch(FIRE_FINGER, _fire_at(), true)
	await wait_physics_frames(1)
	assert_true(_cw().combat.enemies.has(e), "the target is there")
	var health := e.health
	var from := g.rig.body.global_position
	await wait_game_seconds(1.5)
	_touch(FIRE_FINGER, _fire_at(), false)
	_touch(MOVE_FINGER, stick, false)
	assert_true(g.rig.body.global_position.distance_to(from) > 0.5, "moved while firing")
	assert_true(_ammo() <= 20, "kept firing (%d left)" % _ammo())
	assert_true(health - e.health >= 34.0 * 3, "and kept hitting (%.0f damage)" % (health - e.health))
	return true


func test_the_fire_thumb_turns_the_view() -> bool:
	_touch(FIRE_FINGER, _fire_at(), true)
	await wait_physics_frames(10)
	var yaw := g.rig.camera.yaw
	var at := _fire_at()
	for i in 10:
		_drag(FIRE_FINGER, at + Vector2(-12.0 * (i + 1), 0.0))
		await wait_physics_frames(2)
	assert_true(RulesMath.angle_between(yaw, g.rig.camera.yaw) > 0.15, "dragging on FIRE turned the view (%.2f rad)" % RulesMath.angle_between(yaw, g.rig.camera.yaw))
	_touch(FIRE_FINGER, at, false)
	return true


func test_close_targets_are_hit() -> bool:
	for off: Vector2 in [Vector2(0.0, -0.8), Vector2(0.45, -0.9), Vector2(-0.45, -1.2)]:
		_cw().combat.keep_only([])
		_cw().combat.health = Combat.PLAYER_MAX_HEALTH
		g.put(500.0, 500.0)
		await wait_game_seconds(1.5)
		var e := _thug(off.x, off.y)
		var health := e.health
		_touch(FIRE_FINGER, _fire_at(), true)
		await wait_game_seconds(0.5)
		_touch(FIRE_FINGER, _fire_at(), false)
		assert_true(e.health < health, "a target %s from the player is hit" % off)
	return true


func test_a_wall_between_stops_the_shot() -> bool:
	var wall := StaticBody3D.new()
	wall.collision_layer = PhysicsLayers.WORLD
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(8.0, 3.0, 0.4)
	cs.shape = box
	wall.add_child(cs)
	g.add_child(wall)
	var at := g.rig.body.global_position
	wall.global_position = Vector3(at.x, 1.5, at.z - 4.0)
	await wait_physics_frames(3)
	var e := _thug(0.0, -8.0)
	var health := e.health
	_touch(FIRE_FINGER, _fire_at(), true)
	await wait_game_seconds(1.0)
	_touch(FIRE_FINGER, _fire_at(), false)
	assert_true(_ammo() < 24, "the shots leave")
	assert_eq(e.health, health, "and stop at the wall")
	return true


func test_picking_up_ammo_leaves_the_gun_in_the_hand() -> bool:
	for weapon: String in ["pistol", "shotgun"]:
		var at := g.rig.body.global_position
		_cw().arms.content.pickups.append({"id": "touch-%s" % weapon, "weapon": weapon, "ammo": 5, "x": at.x, "z": at.z, "y": 0.0})
		assert_true(await wait_until(func() -> bool: return _cw().combat.arsenal.ammo_of(weapon) >= 5, 120), "%s picked up" % weapon)
		await wait_physics_frames(3)
		assert_true(_cw().arms.gun_drawn(), "after %s ammo the gun is still in the hand" % weapon)
		assert_true(g.rig.controls.fight_button(&"fire").visible, "and FIRE is there")
	var before := _ammo()
	_touch(FIRE_FINGER, _fire_at(), true)
	await wait_game_seconds(0.5)
	_touch(FIRE_FINGER, _fire_at(), false)
	assert_true(_ammo() < before, "it fires")
	return true
