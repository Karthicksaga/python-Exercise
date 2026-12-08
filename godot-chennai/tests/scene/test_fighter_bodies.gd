extends TestCase
## Dead fighters stay dead (G-1011; the owner's playtest of 4 Dec 2026: "police come, I kill them,
## they just sleep on the ground and move"). The cause was a pooled figure handed back still lying:
## the next officer was drawn on the ground, sliding as it walked. Now an officer killed falls and
## lies still where they fell as a body, does not move or get up when the rules take the fighter off
## the field, stays while the camera is near (G-1160: it used to fade after 45 s with the player
## standing by) and fades once the camera is further than `NpcRules.BODY_GONE_BEYOND`, and the figure
## handed on afterwards stands. The rules and the figures are stepped here frame by frame in game
## time (no city).

const STEP := 1.0 / 60.0

var combat: Combat
var fighters: Fighters
var player: Combat.PlayerState
var _cam: Camera3D


func _setup() -> String:
	combat = Combat.new(CombatWorld.new())
	fighters = Fighters.make(combat, null)
	var cam := Camera3D.new()
	_cam = cam
	root.add_child(cam)
	cam.global_position = Vector3(0.0, 6.0, 12.0)
	cam.current = true
	root.add_child(fighters)
	player = Combat.PlayerState.make(0.0, 30.0, 0.0)
	return await fighters.prepare()


## One fixed step of the rules and the figures, then a frame drawn.
func _tick(frames: int = 1) -> void:
	for i in frames:
		combat.update(STEP, player)
		fighters.after_step(STEP)
		await wait_physics_frames(1)


func _officer(x: float, z: float) -> Combat.Enemy:
	var group := "police:t%d" % combat.enemies.size()
	combat.spawn_group(group, [EnemySpot.make(x, z, false, PoliceResponse.OFFICER_HEALTH)])
	var e := combat.enemies[combat.enemies.size() - 1]
	e.calm = true
	return e


func test_an_officer_killed_lies_still_as_a_body_until_the_player_is_far_and_the_figure_stands_again() -> bool:
	var err := await _setup()
	if not assert_eq(err, "", "the fighters' cast loads"):
		return true
	var e := _officer(0.0, 0.0)
	await _tick(10)
	var v: PersonView = fighters._views.get(e.id)
	if not assert_true(v != null and v.visible, "the officer is drawn"):
		return true
	assert_false(v.is_lying(), "standing before the blow")
	var events: Array[Dictionary] = []
	combat._damage_enemy(e, 1000.0, events)
	assert_true(events.any(func(ev: Dictionary) -> bool: return str(ev["type"]) == "enemyDown"), "killed")
	# Past the rules' DOWN_TIME the fighter is off the field: the body stays.
	var steps := roundi((Combat.DOWN_TIME + 1.5) / STEP)
	await _tick(steps)
	assert_false(combat.enemies.has(e), "the rules took the fighter off the field")
	var bodies := fighters.bodies()
	if not assert_eq(bodies.size(), 1, "one body lies there"):
		return true
	assert_true(bool(bodies[0]["lying"]), "lying on the ground")
	var at := v.global_position
	# Another officer comes and walks past: the body does not move, get up or turn into them.
	var other := _officer(3.0, 2.0)
	other.calm = false
	other.alerted = true
	await _tick(roundi(4.0 / STEP))
	assert_true(v.global_position.distance_to(at) < 0.01, "the body has not moved (%.3f m)" % v.global_position.distance_to(at))
	assert_true(v.is_lying(), "and never got up (%s)" % v.knockdown_state())
	var ov: PersonView = fighters._views.get(other.id)
	if assert_true(ov != null, "the new officer is drawn"):
		assert_true(ov != v, "with a figure of their own")
		assert_false(ov.is_lying(), "standing, not drawn lying and sliding (the old bug)")
	combat.remove_group(other.group)
	# Changed on purpose (G-1160): with the camera near, the body is still there long after the old
	# 45 s stay; it fades only once the camera is far away.
	var stay := roundi((NpcRules.BODY_STAY + NpcRules.BODY_FADE + 5.0) / STEP)
	await _tick(stay)
	assert_eq(fighters.bodies().size(), 1, "still lying there with the camera near")
	assert_true(v.is_lying(), "and still lying")
	var cam := _cam
	cam.global_position = Vector3(NpcRules.BODY_GONE_BEYOND + 30.0, 6.0, 12.0)
	await _tick(roundi((NpcRules.BODY_FADE + 0.5) / STEP))
	assert_eq(fighters.bodies().size(), 0, "faded and taken away once the camera is far")
	cam.global_position = Vector3(0.0, 6.0, 12.0)
	# The figure handed on after the body: standing and solid.
	var next := _officer(1.0, 0.0)
	await _tick(10)
	var nv: PersonView = fighters._views.get(next.id)
	if assert_true(nv != null, "the next officer is drawn"):
		assert_false(nv.is_lying(), "a reused figure stands")
		assert_eq(nv.knockdown_state(), &"", "no fall left over")
	return true
