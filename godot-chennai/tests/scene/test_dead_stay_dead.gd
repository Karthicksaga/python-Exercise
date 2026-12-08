extends TestCase
## The dead stay dead (the owner's play test of 6 Dec 2026: "when I shoot NPCs or police they die,
## but after some time they are coming back"). Civilians shot in the streamed city and officers
## killed in a three-star chase are watched for five game minutes with the player near: nobody who
## fell to a gun gets up again, every body lies where it fell, a dead crowd adult's spot stays empty
## and no dead officer stands up or is drawn again as a living one; reinforcements may come. Then
## the player goes far away and the bodies are cleared (the normal far-away clean-up), and the dead
## crowd adult does not come back to their spot. Waits in game time.

const CITY := "res://src/game_world/city/city_world.tscn"
const MAX_FRAMES := 60 * 240
## Game seconds watched with the player near.
const WATCH := 300.0
const STEP := 1.0 / 60.0

var world: CityWorld
var body: PlayerController
var life: CityLife
var driving: Driving
var reactions: StreetReactions
var events: Array[Array] = []


func _start_city() -> bool:
	(tree.root.get_node("/root/WorldOrigin") as Node).call("recentre", 0.0, 0.0)
	world = (load(CITY) as PackedScene).instantiate() as CityWorld
	root.add_child(world)
	events.clear()
	if not check(await world.setup(CityTestKit.v1()) == "", "the city sets up"):
		return false
	var spawn: Vector2 = world.spawn["point"]
	body = PlayerController.new()
	body.input = PlayerInput.new()
	world.add_child(body)
	body.global_position = WorldOrigin.to_scene(spawn, 0.1)
	world.focus_node = body
	if not check(await world.wait_ready_around(spawn, -1.0, MAX_FRAMES), "the start's streets load"):
		return false
	life = CityLife.make(world, body)
	life.hour_override = 18.0
	world.add_child(life)
	if not check(await life.prepare(spawn) == "", "traffic and people are made"):
		return false
	driving = Driving.new()
	driving.rider = PlayerRiderLink.make(body)
	world.add_child(driving)
	reactions = StreetReactions.make(life, driving)
	world.add_child(reactions)
	reactions.reacted.connect(func(band: StringName, who: StringName, at: Vector2) -> void: events.append([band, who, at]))
	return true


## Walkers near the player that are up and about (not held, not down), nearest first.
func _walkers_up(n: int, skip: Array[int]) -> Array[AgentSystem.Agent]:
	var w := life.population.walkers
	var list: Array[AgentSystem.Agent] = []
	for a in w.agents:
		if a.active and not w.is_held(a) and not life.downed.has(a.id) and not skip.has(a.id) and a.pos.distance_to(life.focus_world()) < 60.0:
			list.append(a)
	var me := life.focus_world()
	list.sort_custom(func(x: AgentSystem.Agent, y: AgentSystem.Agent) -> bool: return x.pos.distance_to(me) < y.pos.distance_to(me))
	return list.slice(0, n)


func test_civilians_shot_in_the_street_never_get_up_again() -> bool:
	if not await _start_city():
		return false
	var killed: Array[int] = []
	reactions.killed.connect(func(_who: StringName, id: int, _at: Vector2) -> void: killed.append(id))
	assert_true(await wait_until(func() -> bool: return _walkers_up(3, []).size() >= 3, 60 * 30), "three walkers are out")
	var shot_down: Array[int] = []
	var pistol := float(Weapons.spec("pistol")["damage"])
	# Each is shot with real pistol rounds, one at a time, until they are off their feet (at most 4).
	for a in _walkers_up(3, []):
		for round_i in 4:
			if life.downed.has(a.id) or life.population.walkers.is_held(a):
				break
			events.clear()
			reactions.strike_person(a.id, a.pos + Vector2(4.0, 0.0), false, pistol, "pistol", "")
			await wait_until(func() -> bool: return not events.is_empty(), 30)
			await wait_physics_frames(2)
		if life.downed.has(a.id):
			shot_down.append(a.id)
	assert_eq(shot_down.size(), 3, "all three went down to the gun (%s)" % [shot_down])
	# Two crowd adults killed where they stand, when the crowd has them here.
	var crowd_dead: Array[int] = []
	for p in life.population.people:
		if crowd_dead.size() >= 2:
			break
		if p.child or p.play or life.downed_crowd.has(p.key) or p.pos.distance_to(life.focus_world()) > 60.0:
			continue
		var who := life.cast.crowd_person(p.look, p.child, p.play)
		if who == "" or reactions.is_minor(who):
			continue
		events.clear()
		reactions.strike_person(-1 - p.key, p.pos + Vector2(4.0, 0.0), true, 500.0, "pistol", "")
		await wait_until(func() -> bool: return not events.is_empty(), 30)
		if life.downed_crowd.has(p.key):
			crowd_dead.append(p.key)
	if crowd_dead.is_empty():
		print("    dead stay dead: no crowd adult near the start at 18:00 (the crowd's part was not exercised)")
	# Five game minutes with the player standing near: nobody gets up, no body goes.
	var revived := {"walkers": 0, "crowd": 0, "moved": 0, "standing": 0}
	var figs: Dictionary[int, PersonView] = {}
	var lying_at: Dictionary[int, Vector3] = {}
	for d in reactions._downs:
		if d.fig != null:
			figs[d.id if d.who == &"walker" else -1 - d.id] = d.fig
	var t := 0.0
	while t < WATCH:
		await wait_game_seconds(1.0)
		t += 1.0
		for id in shot_down:
			if not life.downed.has(id) or not life.population.walkers.is_held(life.population.walkers.agents[id]):
				revived["walkers"] = int(revived["walkers"]) + 1
		for key in crowd_dead:
			if not life.downed_crowd.has(key):
				revived["crowd"] = int(revived["crowd"]) + 1
		for k: int in figs:
			var fig := figs[k]
			if not is_instance_valid(fig) or not fig.visible:
				continue
			if t > NpcRules.BODY_SETTLE + 1.0:
				if not lying_at.has(k):
					lying_at[k] = fig.global_position
				elif fig.global_position.distance_to(lying_at[k]) > 0.05:
					revived["moved"] = int(revived["moved"]) + 1
				if not fig.is_lying():
					revived["standing"] = int(revived["standing"]) + 1
	print("    dead stay dead (street): %d shot down (%d killed), %d crowd killed, after %.0f s: %s" % [shot_down.size(), killed.size(), crowd_dead.size(), WATCH, revived])
	assert_eq(int(revived["walkers"]), 0, "no walker shot down got up or was handed back to the AI while the player was near (seconds counted)")
	assert_eq(int(revived["crowd"]), 0, "no dead crowd adult came back to their spot")
	assert_eq(int(revived["standing"]), 0, "every body lies (seconds a body was seen standing)")
	assert_eq(int(revived["moved"]), 0, "every body lies where it fell")
	for id in shot_down:
		assert_true(killed.has(id), "walker %d fell to a gun and is dead, not wounded and back up later" % id)
	# The player goes far away: the bodies are cleared, the walkers come back far off as someone new,
	# the crowd spot stays empty.
	var far := WorldOrigin.to_world(body.global_position) + Vector2(NpcRules.BODY_GONE_BEYOND + 60.0, 0.0)
	body.global_position = WorldOrigin.to_scene(far, 0.1)
	var cleared := await wait_until(func() -> bool: return reactions.downed_count() == 0, 60 * 20)
	assert_true(cleared, "the bodies are cleared once the player is far away (%d left)" % reactions.downed_count())
	for id in shot_down:
		assert_false(life.downed.has(id), "walker %d is no longer drawn as a body" % id)
	for key in crowd_dead:
		assert_true(life.downed_crowd.has(key), "the dead crowd adult's spot stays empty")
	assert_eq(int(life.stats.get("off_step_changes", 0)), 0, "no agent changed while the AI step may run (G-364)")
	return true


# --- officers ---------------------------------------------------------------------------------

## The player walking a 4 m circle round the origin at 3 m/s (never still, so never arrested).
func _me(t: float) -> Dictionary:
	var a := t * 0.75
	return {"x": cos(a) * 4.0, "z": sin(a) * 4.0, "speed": 3.0, "vx": 0.0, "vz": 0.0, "on_foot": true, "vehicle_id": "", "vehicle_kind": "", "half_length": 0.0, "impact": 0.0, "allowed_kinds": []}


func test_officers_killed_stay_dead_while_more_come() -> bool:
	var combat := Combat.new(CombatWorld.new())
	var fighters := Fighters.make(combat, null)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.global_position = Vector3(0.0, 8.0, 14.0)
	cam.current = true
	root.add_child(fighters)
	if not assert_eq(await fighters.prepare(), "", "the fighters' cast loads"):
		return true
	var police := PoliceWiring.make(combat)
	police.load_models = false
	root.add_child(police)
	police.set_stars(3)
	var dead: Array[Combat.Enemy] = []
	var fell_at: Array[Vector2] = []
	var t := 0.0
	var revived := 0
	var drawn_again := 0
	var waves_before := -1
	var standing_seconds := 0
	while t < WATCH + 60.0:
		t += STEP
		if police.wanted.stars < 3:
			police.set_stars(3)
		var me := _me(t)
		police.step(STEP, me)
		var ps := Combat.PlayerState.make(float(me["x"]), float(me["z"]), 0.0)
		ps.speed = 3.0
		combat.update(STEP, ps)
		combat.health = Combat.PLAYER_MAX_HEALTH
		fighters.after_step(STEP)
		await wait_physics_frames(1)
		# The first three officers who come near are killed where they stand.
		if dead.size() < 3:
			for o in police.officers():
				if o.health > 0.0 and fighters.view_of(o) != null and fighters.view_of(o).visible and dead.size() < 3:
					var ev: Array[Dictionary] = []
					combat._damage_enemy(o, 1000.0, ev)
					dead.append(o)
					fell_at.append(Vector2(o.x, o.z))
			if dead.size() == 3:
				waves_before = police.waves_sent
		for e in dead:
			if e.health > 0.0:
				revived += 1
		# Once a second: no living officer is drawn with a body's figure, no body stands.
		if fmod(t, 1.0) < STEP:
			var body_views: Dictionary[PersonView, bool] = {}
			for b in fighters._bodies:
				body_views[b.view] = true
				if not b.view.is_lying() and b.t > NpcRules.BODY_SETTLE:
					standing_seconds += 1
			for o in police.officers():
				var v := fighters.view_of(o)
				if v != null and body_views.has(v):
					drawn_again += 1
	if not assert_eq(dead.size(), 3, "three officers came and were killed"):
		return true
	var bodies := fighters.bodies()
	print("    dead stay dead (officers): %d killed, %d bodies after %.0f s, waves %d -> %d, %d living out" % [dead.size(), bodies.size(), WATCH, waves_before, police.waves_sent, PoliceFleet.living_on_foot(combat)])
	assert_eq(revived, 0, "no dead officer's health came back")
	for e in dead:
		assert_false(combat.enemies.has(e) and e.health > 0.0, "officer %d is not back in the fight" % e.id)
	assert_eq(bodies.size(), 3, "the three bodies still lie there with the player near")
	for b in bodies:
		var at := Vector2(float(b["x"]), float(b["z"]))
		var nearest := INF
		for f in fell_at:
			nearest = minf(nearest, f.distance_to(at))
		assert_true(nearest < 0.5, "a body lies where an officer fell (%.2f m off)" % nearest)
		assert_true(bool(b["lying"]), "lying")
	assert_eq(standing_seconds, 0, "no body stood up")
	assert_eq(drawn_again, 0, "no living officer is drawn with a dead one's figure")
	assert_true(police.waves_sent > waves_before or PoliceFleet.living_on_foot(combat) > 0, "reinforcements came (waves %d -> %d)" % [waves_before, police.waves_sent])
	# Far away (the camera beyond the clean-up distance): the bodies are cleared.
	cam.global_position = Vector3(NpcRules.BODY_GONE_BEYOND + 80.0, 8.0, 14.0)
	police.clear()
	var gone := false
	for i in roundi(10.0 / STEP):
		combat.update(STEP, Combat.PlayerState.make(0.0, 0.0, 0.0))
		fighters.after_step(STEP)
		await wait_physics_frames(1)
		if fighters.bodies().is_empty():
			gone = true
			break
	assert_true(gone, "the bodies are cleared once the player is far away")
	police.queue_free()
	fighters.queue_free()
	cam.queue_free()
	return true
