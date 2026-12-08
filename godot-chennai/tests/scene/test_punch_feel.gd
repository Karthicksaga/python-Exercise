extends TestCase
## The punch feel in play (G-1300…G-1303, 7 Dec 2026), on the fight ground with the real wiring:
## the hit-stop holds the picture at most three drawn frames and puts the engine's time scale back
## (also the SLOWMO cheat's scale, and a scale someone else set meanwhile), reduced motion lands a
## blow without any shake, a second tap during the recovery chains into the cross (and the third the
## hook), the aimed target is reached a little further and nobody is struck through a wall.
## Stage 7's thugs at Tower Park; one is kept and held in place (a pinned target, its own blows held
## back) so the distances are exact. Game time; the hit-stop is counted in drawn frames.

const SAVE := "user://test-punch-feel.json"
const WEAPONS := "user://test-punch-feel-weapons.json"

var g: CombatGround
var hits: Array[Dictionary] = []


func before_each() -> void:
	Engine.time_scale = 1.0
	UiPrefs.use_shared(null)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	hits.clear()
	g = CombatGround.make_fight(SAVE, WEAPONS)
	root.add_child(g)
	await wait_physics_frames(2)
	var err := await g.ready_fight()
	check(err == "", "the fight's loading: %s" % err)
	await wait_physics_frames(2)
	g.combat.combat.combat_event.connect(func(ev: Dictionary) -> void:
		if str(ev["type"]) == "enemyHit":
			hits.append(ev))


func _cw() -> CombatWiring:
	return g.combat


## Stage 7's fight with one thug kept, very tough; the player cannot be hurt. The thug.
func _one_thug() -> Combat.Enemy:
	g.to_stage("park-trouble", 2800)
	await wait_physics_frames(3)
	var o := g.layer.session.objective()
	g.put(o.x, o.z)
	var on := await wait_until(func() -> bool: return _cw().combat.enemies.size() > 0, 180)
	check(on, "the thugs are there")
	if not on:
		return null
	var e := _cw().combat.enemies[0]
	_cw().combat.enemies.assign([e])
	e.health = 5000.0
	e.max_health = 5000.0
	_cw().combat.invulnerable = true
	return e


## The thug held `distance` metres in front of the player (who faces north), turned to them, its own
## blows held back, for `frames` physics frames (none run during a hit-stop: those wait).
func _pin(e: Combat.Enemy, at: Vector2, distance: float, frames: int) -> void:
	for i in frames:
		e.x = at.x
		e.z = at.y - distance
		e.knock_x = 0.0
		e.knock_z = 0.0
		e.cooldown = 10.0
		e.windup = -1.0
		await tree.physics_frame


func _player_xz() -> Vector2:
	return Vector2(g.rig.body.global_position.x, g.rig.body.global_position.z)


## Press HIT and hold the thug `distance` in front until the blow lands or `frames` physics frames
## pass. Whether it struck (an enemyHit after the press). Watched frame by drawn frame (a drawn
## frame follows the physics steps of its loop): it returns in the drawn frame where the blow
## landed, while its hit-stop holds (no physics step runs then).
func _punch(e: Combat.Enemy, at: Vector2, distance: float, frames: int = 30) -> bool:
	var before := hits.size()
	g.rig.controls.press_hit()
	var start := Engine.get_physics_frames()
	while Engine.get_physics_frames() - start < frames:
		e.x = at.x
		e.z = at.y - distance
		e.knock_x = 0.0
		e.knock_z = 0.0
		e.cooldown = 10.0
		e.windup = -1.0
		await tree.process_frame
		if hits.size() > before:
			return true
	return false


## Drawn frames until the hit-stop lets go (at most `limit`).
func _frames_held(limit: int = 12) -> int:
	var n := 0
	while _cw().hit_stop.active() and n < limit:
		await tree.process_frame
		n += 1
	return n


func test_a_landed_jab_stops_the_picture_at_most_three_frames_and_puts_the_time_scale_back() -> bool:
	var e := await _one_thug()
	if e == null:
		return true
	var at := Vector2(e.x, e.z + 1.2)
	g.put(at.x, at.y, 0.0)
	await _pin(e, at, 1.2, 40)
	at = _player_xz()
	check(is_equal_approx(Engine.time_scale, 1.0), "the game runs at speed before the blow")
	check(await _punch(e, at, 1.2), "the jab lands on the thug 1.2 m in front")
	check(_cw().hit_stop.stops == 1, "one hit-stop for one blow (%d)" % _cw().hit_stop.stops)
	check(_cw().hit_stop.active() and Engine.time_scale < 0.1, "the picture holds (time scale %.3f)" % Engine.time_scale)
	var held := await _frames_held()
	check(held <= MeleeFeel.MAX_HIT_STOP_FRAMES + 1, "let go within three drawn frames after the one it began in (%d)" % held)
	check(_cw().hit_stop.last_frames >= 1 and _cw().hit_stop.last_frames <= MeleeFeel.MAX_HIT_STOP_FRAMES, "held %d frames" % _cw().hit_stop.last_frames)
	check(is_equal_approx(Engine.time_scale, 1.0), "the time scale is back to 1 (%.3f)" % Engine.time_scale)
	# The SLOWMO cheat's scale is what comes back, not a hard 1.
	Engine.time_scale = 0.3
	check(_cw().hit_stop.stop(0.05), "a stop under slow motion")
	check(is_equal_approx(Engine.time_scale, 0.3 * HitStop.SLOW), "slowed from the cheat's scale")
	await _frames_held()
	check(is_equal_approx(Engine.time_scale, 0.3), "the cheat's 0.3 comes back (%.3f)" % Engine.time_scale)
	# Someone else changing the scale during a stop (the knock-out's slow motion) keeps theirs.
	Engine.time_scale = 1.0
	_cw().hit_stop.stop(0.1)
	check(not _cw().hit_stop.stop(0.1), "one stop at a time")
	Engine.time_scale = 0.3
	await _frames_held()
	check(is_equal_approx(Engine.time_scale, 0.3), "another's scale set meanwhile is kept (%.3f)" % Engine.time_scale)
	# Leaving the tree mid-stop puts the scale back.
	Engine.time_scale = 1.0
	_cw().hit_stop.stop(0.1)
	var hs := _cw().hit_stop
	_cw().remove_child(hs)
	check(is_equal_approx(Engine.time_scale, 1.0), "taken out of the tree mid-stop: back to 1 (%.3f)" % Engine.time_scale)
	_cw().add_child(hs)
	Engine.time_scale = 1.0
	return true


func test_reduced_motion_lands_a_blow_without_any_shake() -> bool:
	var e := await _one_thug()
	if e == null:
		return true
	var calm := UiPrefs.new()
	calm.motion = UiPrefs.MOTION_ON
	UiPrefs.use_shared(calm)
	var at := Vector2(e.x, e.z + 1.2)
	g.put(at.x, at.y, 0.0)
	await _pin(e, at, 1.2, 40)
	at = _player_xz()
	var cam := g.rig.camera
	cam.trauma = 0.0
	check(await _punch(e, at, 1.2), "the blow lands with reduced motion")
	check(cam.trauma == 0.0, "no camera trauma (%.3f)" % cam.trauma)
	check(cam.shake_strength == 0.0, "the camera's shake is off")
	await _frames_held()
	await _pin(e, at, 1.2, 4)
	check(cam.shake_offset() == Vector2.ZERO, "the lens never moved (%s)" % cam.shake_offset())
	check(_cw().hit_stop.stops == 1, "the hit-stop still holds the moment (it moves nothing)")
	# Reduced motion off: the same blow shakes the camera a little.
	var lively := UiPrefs.new()
	lively.motion = UiPrefs.MOTION_OFF
	UiPrefs.use_shared(lively)
	await _pin(e, at, 1.2, 50)
	check(await _punch(e, at, 1.2), "the next blow lands")
	check(cam.trauma > 0.0 and cam.trauma <= 0.5, "a small shake without reduced motion (%.3f)" % cam.trauma)
	UiPrefs.use_shared(null)
	Engine.time_scale = 1.0
	return true


func test_a_second_tap_during_the_recovery_chains_into_the_cross_then_the_hook() -> bool:
	var e := await _one_thug()
	if e == null:
		return true
	var at := Vector2(e.x, e.z + 1.2)
	g.put(at.x, at.y, 0.0)
	await _pin(e, at, 1.2, 40)
	at = _player_xz()
	check(await _punch(e, at, 1.2), "the jab lands")
	await _frames_held()
	# Tapped again while the fists are still recovering: kept (`SwingClock` buffer) and thrown as soon
	# as they are ready.
	await _pin(e, at, 1.2, 3)
	var recovering := _cw().combat.arsenal.melee_ready_in() > Strikes.windup("punch") and _cw().swing.kind() == ""
	check(recovering, "the second tap comes during the recovery (ready in %.2f s)" % _cw().combat.arsenal.melee_ready_in())
	check(await _punch(e, at, 1.2, 60), "the buffered tap lands")
	await _frames_held()
	await _pin(e, at, 1.2, 3)
	check(await _punch(e, at, 1.2, 60), "the third lands")
	await _frames_held()
	var moves: Array[String] = []
	var damage: Array[float] = []
	for h in hits:
		moves.append(str(h["move"]))
		damage.append(float(h["damage"]))
	check(moves == (["jab", "cross", "hook"] as Array[String]), "the chain: jab, cross, hook (%s)" % [moves])
	if damage.size() == 3:
		check(damage[0] <= damage[1] and damage[1] < damage[2], "the hook the hardest (%s)" % [damage])
		check(not bool(hits[0]["heavy"]) and bool(hits[2]["heavy"]), "the hook is the heavy one")
	Engine.time_scale = 1.0
	return true


func test_the_aimed_thug_is_reached_a_little_further_but_never_through_a_wall() -> bool:
	var e := await _one_thug()
	if e == null:
		return true
	var at := Vector2(e.x, e.z + 2.1)
	g.put(at.x, at.y, 0.0)
	await _pin(e, at, 2.1, 40)
	at = _player_xz()
	var start := at
	check(await _punch(e, at, 2.1), "a thug 2.1 m away (beyond the fists' 1.9 m) is struck: the player steps in and the aim keeps its grace")
	var stepped := _player_xz().distance_to(start)
	check(stepped > 0.05 and stepped < 0.45, "a short step in, not a teleport (%.2f m)" % stepped)
	await _frames_held()
	# Too far even for the aim: a whiff.
	g.put(at.x, at.y, 0.0)
	await _pin(e, at, 3.0, 50)
	at = _player_xz()
	check(not await _punch(e, at, 3.0), "3 m away: missed")
	# A wall between: never struck.
	await _pin(e, at, 1.3, 50)
	var wall := StaticBody3D.new()
	wall.collision_layer = PhysicsLayers.WORLD
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3.0, 3.0, 0.15)
	cs.shape = box
	wall.add_child(cs)
	g.add_child(wall)
	wall.global_position = Vector3(at.x, 1.5, at.y - 0.7)
	await _pin(e, at, 1.3, 4)
	var health := e.health
	check(not await _punch(e, at, 1.3), "a thug behind a wall 0.7 m in front is not struck")
	check(e.health == health, "no damage through the wall")
	wall.queue_free()
	Engine.time_scale = 1.0
	return true
