extends TestCase
## People near a player who walks past, towards and round them (the owner, 11 Dec 2026: "when I move
## near some of the NPCs, the NPC position is moving, they are moving to different places, behind me,
## around me"): the real `CityLife` on the real streets, the drawn figures watched by `PeopleProbe`.

const CITY := "res://src/game_world/city/city_world.tscn"
const MAX_FRAMES := 60 * 240
## Where the player looks for people, metres from the start.
const PLACES: Array[Vector2] = [Vector2.ZERO, Vector2(90, 60), Vector2(-100, -60), Vector2(60, -110), Vector2(-60, 120)]

var world: CityWorld
var body: PlayerController
var life: CityLife
var cam: Camera3D
const Probe := preload("res://tests/support/people_probe.gd")
var probe: Probe


func before_each() -> void:
	(tree.root.get_node("/root/WorldOrigin") as Node).call("recentre", 0.0, 0.0)
	# One step a drawn frame, however slow the machine: with several, the figures are drawn once for all
	# of them, and what a player sees in a frame cannot be told from what the probe sees.
	var steps := Engine.max_physics_steps_per_frame
	Engine.max_physics_steps_per_frame = 1
	root.tree_exiting.connect(func() -> void: Engine.max_physics_steps_per_frame = steps)
	world = (load(CITY) as PackedScene).instantiate() as CityWorld
	root.add_child(world)


func _start() -> bool:
	if not check(await world.setup(CityTestKit.v1()) == "", "the city sets up"):
		return false
	var spawn: Vector2 = world.spawn["point"]
	body = PlayerController.new()
	body.input = PlayerInput.new()
	world.add_child(body)
	body.global_position = WorldOrigin.to_scene(spawn, 0.1)
	world.focus_node = body
	cam = Camera3D.new()
	world.add_child(cam)
	cam.make_current()
	if not check(await world.wait_ready_around(spawn, -1.0, MAX_FRAMES), "the start's streets load"):
		return false
	life = CityLife.make(world, body)
	life.hour_override = 18.0
	life.crowd_density = 2.0
	world.add_child(life)
	if not check(await life.prepare(spawn) == "", "traffic and people are made during loading"):
		return false
	await life.pool.gaits_ready(life.cast.used_ids())
	probe = Probe.new()
	probe.life = life
	probe.body = body
	return true


## Walks the player towards `to` for at most `frames`, the camera behind; true on arrival.
func _walk_to(to: Vector2, frames: int, run: bool = false) -> bool:
	for i in frames:
		var at := WorldOrigin.to_world(body.global_position)
		var d := to - at
		if d.length() < 0.4:
			return true
		var yaw := atan2(-d.x, -d.y)
		body.input = PlayerInput.make(Vector2(0, 0.7), yaw, false, run)
		await _tick(yaw)
	return false


func _tick(yaw: float) -> void:
	await tree.physics_frame
	var f := Vector2(-sin(yaw), -cos(yaw))
	cam.global_position = body.global_position + Vector3(-f.x * 4.0, 2.2, -f.y * 4.0)
	cam.look_at(body.global_position + Vector3(0, 1.3, 0))
	probe.look = f
	probe.sample()


## Presets as `QualitySettings` sets them: [name, figures drawn, walkers out, crowd density].
const LOW: Array = ["Low", 14, 16, 1.15]
const HIGH: Array = ["High", 44, 44, 1.7]
## How far someone standing may be drawn from where they stood as the player comes (metres).
const KEEPS := 0.05
## ... and someone walking from where they would have been with no player there.
const LINE := 0.35
## People come up to on each preset: standing, and walking (how those are drawn).
const STANDING := 16
const WALKING := 8
## Walkers judged on each preset against the same walker with no player there.
const TWINS := 20
const STEP := 1.0 / 30.0
## Nearer than this to where a walker with nobody there walked, the player is in their way.
const BESIDE_GAP := 0.55
const NOBODY := -1


func _preset(p: Array) -> void:
	life.figure_cap = int(p[1])
	life.walker_cap = int(p[2])
	life.crowd_density = float(p[3])
	life.refresh_caps()


## Somebody of `kind` (&"stand", &"walk") near the player, not `seen` yet: the pool key, or NOBODY.
func _somebody(kind: StringName, seen: Dictionary[int, bool]) -> int:
	var me := WorldOrigin.to_world(body.global_position)
	var best := 55.0
	var out := NOBODY
	if kind == &"stand":
		for p in life._people:
			if p.pose != CrowdField.WALK and not seen.has(p.key) and p.pos.distance_to(me) < best:
				best = p.pos.distance_to(me)
				out = p.key
		return out
	for a in life.population.walkers.agents:
		var key := CityLife.WALKER_KEY - a.id
		if not seen.has(key) and a.active and a.speed > 0.6 and absf(a.dodge) < 0.1 and a.pos.distance_to(me) < best:
			best = a.pos.distance_to(me)
			out = key
	return out


func _spot(key: int) -> Vector2:
	if key <= CityLife.WALKER_KEY:
		return life.population.walkers.agents[CityLife.WALKER_KEY - key].pos
	for p in life._people:
		if p.key == key:
			return p.pos
	return Vector2.INF


## Whether somebody other than `key` stands where the player would be put down.
func _crowded(at: Vector2, key: int) -> bool:
	for p in life._people:
		if p.key != key and p.pos.distance_to(at) < 1.2:
			return true
	for a in life.population.walkers.agents:
		if a.active and CityLife.WALKER_KEY - a.id != key and a.pos.distance_to(at) < 1.6:
			return true
	return false


## The player comes up to person `key` slowly from `side` (0 in front of them, PI behind them, else a
## side) and stands a moment beside them. What they did: `moved` metres, `walked` frames of `seen`.
func _come_up_to(key: int, side: float, standing: bool) -> Dictionary:
	var spot := _spot(key)
	if spot == Vector2.INF:
		return {}
	# Near enough to be drawn, then beside them.
	var by := spot + Vector2(0, 6)
	for turn in 8:
		if not _crowded(by, key):
			break
		by = spot + Vector2(0, 6).rotated((turn + 1) * TAU / 8.0)
	body.global_position = WorldOrigin.to_scene(by, 0.05)
	probe.moved_player()
	for i in 20:
		await _tick(0.0)
	var v := life.pool.view_for(key)
	if v == null:
		return {}
	var at := WorldOrigin.to_world(v.global_position)
	var f3 := -v.global_basis.z
	var yaw := atan2(-f3.x, -f3.z) + side
	var from := at + Vector2(-sin(yaw), -cos(yaw)) * 2.8
	if life._solid(from) or _crowded(from, key):
		return {}
	body.global_position = WorldOrigin.to_scene(from, 0.05)
	body.velocity = Vector3.ZERO
	probe.moved_player()
	var out := {"moved": 0.0, "walked": 0, "seen": 0, "gone": false}
	for i in (270 if standing else 180):
		v = life.pool.view_for(key)
		if v == null:
			out["gone"] = true
			break
		var now := WorldOrigin.to_world(v.global_position)
		var me := WorldOrigin.to_world(body.global_position)
		var d := now - me
		var look := atan2(-d.x, -d.y)
		# Up to arm's length, then standing there; a walker is followed at a stroll.
		var pace := 0.45 if standing else 0.75
		body.input = PlayerInput.make(Vector2(0, pace if d.length() > 0.8 else 0.0), look)
		await _tick(look)
		out["seen"] = int(out["seen"]) + 1
		out["moved"] = maxf(float(out["moved"]), now.distance_to(at))
		if v.clip == &"walk" or v.clip == &"run":
			out["walked"] = int(out["walked"]) + 1
	return out


## Slowly up to people standing and people walking, from in front, behind and either side, in several
## places, on Low and on High: nobody standing moves or starts to walk, and nobody is gone. (The
## walkers' lines are judged below, against the same walker with no player there.)
func test_nobody_moves_because_the_player_comes_near() -> bool:
	if not await _start():
		return false
	var sides: Array[float] = [0.0, PI, PI * 0.5, -PI * 0.5]
	var total := {&"stand": 0, &"walk": 0}
	var start := WorldOrigin.to_world(body.global_position)
	for preset: Array in [LOW, HIGH]:
		_preset(preset)
		var seen: Dictionary[int, bool] = {}
		for kind: StringName in [&"stand", &"walk"]:
			var quota := STANDING if kind == &"stand" else WALKING
			var tried := 0
			var bad := 0
			var gone := 0
			var worst := 0.0
			for place in PLACES.size():
				if tried >= quota:
					break
				body.global_position = WorldOrigin.to_scene(start + PLACES[place], 0.05)
				await world.wait_ready_around(start + PLACES[place], -1.0, 60 * 60)
				await wait_physics_frames(60)
				probe.moved_player()
				for n in 9:
					if tried >= quota:
						break
					var key := _somebody(kind, seen)
					if key == NOBODY:
						break
					seen[key] = true
					var side := sides[tried % 4]
					var r := await _come_up_to(key, side, kind == &"stand")
					if r.is_empty():
						continue
					tried += 1
					if bool(r["gone"]):
						gone += 1
					if kind == &"stand":
						worst = maxf(worst, float(r["moved"]))
						if float(r["moved"]) > KEEPS or int(r["walked"]) > 0:
							bad += 1
							print("    %s key %d from %.0f deg: moved %.2f m, walked %d of %d frames" % [preset[0], key, rad_to_deg(side), r["moved"], r["walked"], r["seen"]])
			total[kind] = int(total[kind]) + tried
			print("come near, %s, %s: %d people, %d moved (worst %.2f m), %d gone" % [preset[0], kind, tried, bad, worst, gone])
			assert_eq(bad, 0, "%s: nobody standing moved because the player came near" % preset[0])
			assert_eq(gone, 0, "%s: nobody vanished (%s)" % [preset[0], kind])
	print(probe.report())
	for e: String in probe.examples:
		print("    ", e)
	assert_true(int(total[&"stand"]) >= 30 and int(total[&"walk"]) >= 10, "enough people tried (%s)" % [total])
	_judge()
	# Last: it stops the game's own steps.
	return await _walkers_walk_the_same()


## Nobody near the player jumps, slides, walks on standing legs or comes and goes in sight.
func _judge() -> void:
	var pf := float(maxi(1, probe.person_frames))
	assert_eq(probe.jumps, 0, "nobody jumps")
	assert_true(probe.backs / pf < 0.002, "nobody trembles (%d of %d)" % [probe.backs, probe.person_frames])
	assert_true(probe.slides / pf < 0.002, "nobody slides (%d of %d)" % [probe.slides, probe.person_frames])
	assert_true(probe.idle_moves / pf < 0.002, "nobody moves on standing legs (%d)" % probe.idle_moves)
	assert_eq(probe.snaps, 0, "nobody spins round in a frame")
	assert_eq(probe.pops_in + probe.pops_out, 0, "nobody comes or goes in sight")


## Through the crowd at a walk and at a run, past and into people.
func test_people_keep_their_places_as_the_player_passes() -> bool:
	if not await _start():
		return false
	_preset(HIGH)
	for i in 120:
		await _tick(0.0)
	var seen: Dictionary[int, bool] = {}
	for leg in 12:
		var key := _somebody(&"stand" if leg % 2 == 0 else &"walk", seen)
		if key == NOBODY:
			continue
		seen[key] = true
		var to := WorldOrigin.to_world(life.pool.view_for(key).global_position)
		var me := WorldOrigin.to_world(body.global_position)
		await _walk_to(to + (to - me).normalized() * 2.0, 60 * 10, leg % 3 == 2)
	print(probe.report())
	for e: String in probe.examples:
		print("    ", e)
	_judge()
	return true


## A population of the game's own making, seeded as the game's, that this test steps itself.
func _population(focus: Vector2, preset: Array) -> AiPopulation:
	var own := life.population
	var p := AiPopulation.new(own.bounds, 1, 1, [], 17)
	p.traffic_settings = own.traffic_settings
	p.walker_settings = own.walker_settings
	p.ground_ready = own.ground_ready
	p.solid = own.solid
	p.walker_cap = int(preset[2])
	p.crowd_density = float(preset[3])
	p.adopt(AiArea.build(life._source, focus, life._stations), focus, PackedVector3Array(), 18.0)
	return p


func _apart(a: AiPopulation, b: AiPopulation, id: int) -> float:
	return a.walkers.agents[id].pos.distance_to(b.walkers.agents[id].pos)


## The same walkers, seed and time twice over: once with the player coming up behind and beside them,
## once with nobody there. Whatever line they take, for a wall, a corner or each other, it is the same
## one: the player near them changes nothing. Nobody is left out but those the first run's approaches
## have already changed (their twin is somewhere else). Called last in the test above: it shares the
## city's loading (a test of its own took 340 s more), and it stops the game's own steps.
func _walkers_walk_the_same() -> bool:
	life.set_physics_process(false)
	await wait_physics_frames(30)
	var focus := WorldOrigin.to_world(body.global_position)
	var sides: Array[float] = [PI, PI * 0.5, -PI * 0.5]
	var judged := 0
	var posts := life._street_obstacles(focus)
	var nobody := PackedVector3Array()
	for preset: Array in [LOW, HIGH]:
		var tried := 0
		var bad := 0
		var odd := 0
		var blocked := 0
		var worst := 0.0
		for round in 4:
			if tried >= TWINS:
				break
			var alone := _population(focus, preset)
			var met := _population(focus, preset)
			# Until it is settled, later each round; and a check on the test itself: with nobody there
			# the two are the same.
			for i in 300 + 240 * round:
				alone.step(STEP, focus, 18.0, nobody, null, posts)
				met.step(STEP, focus, 18.0, nobody, null, posts)
			var same := 0.0
			for a in alone.walkers.agents:
				same = maxf(same, _apart(alone, met, a.id))
			if not check(same < 0.001, "%s: two runs of the same streets are the same (%.3f m apart)" % [preset[0], same]):
				return false
			var seen: Dictionary[int, bool] = {}
			while tried < TWINS:
				var w: AgentSystem.Agent = null
				for a in met.walkers.agents:
					if a.active and not seen.has(a.id) and a.speed > 0.6 and _apart(alone, met, a.id) < 0.001:
						w = a
						break
				if w == null:
					break
				seen[w.id] = true
				var side := sides[tried % sides.size()]
				var twin := alone.walkers.agents[w.id]
				var made := w.generation
				var edge := w.edge
				var off := 0.0
				var strays := 0.0
				var line := _line(twin, alone)
				var in_way := 9.0
				var began := ""
				for i in 90:
					# From 2.8 m off at a walk to 0.8 m, then along with them.
					var yaw := w.heading + side
					var at := w.pos + Vector2(-sin(yaw), -cos(yaw)) * maxf(0.8, 2.8 - 1.4 * STEP * i)
					met.step(STEP, focus, 18.0, PackedVector3Array([Vector3(at.x, at.y, CityLife.PLAYER_RADIUS)]), null, posts)
					alone.step(STEP, focus, 18.0, nobody, null, posts)
					if w.generation != made and twin.generation != made:
						# Both came to the end of their way and were put somewhere else.
						break
					off = maxf(off, w.pos.distance_to(twin.pos))
					# Where the player stands is where the walker with nobody there walked: he is in
					# their way, not just near.
					in_way = minf(in_way, twin.pos.distance_to(at))
					if began == "" and absf(w.dodge - twin.dodge) > 0.1:
						var f := Vector2(-sin(w.heading), -cos(w.heading))
						var rel := at - w.pos
						var others := 9.0
						for o in met.walkers.agents:
							if o != w and o.active:
								others = minf(others, o.pos.distance_to(w.pos))
						began = "stepped at %.1f s, player %.2f ahead %.2f left, nearest walker %.1f m, blocked %.1f s" % [i * STEP, rel.dot(f), rel.x * f.y - rel.y * f.x, others, w.blocked_for]
					if twin.edge == edge and absf(twin.dodge) < 0.05:
						strays = maxf(strays, absf(_line(twin, alone) - line))
				if in_way < BESIDE_GAP:
					blocked += 1
					print("    %s walker %d: the player stood where they would have walked (%.2f m); %.2f m off. %s" % [preset[0], w.id, in_way, off, began])
					continue
				tried += 1
				worst = maxf(worst, off)
				# With no player at all, these left the line they started on by themselves.
				odd += 1 if strays > LINE else 0
				if off > LINE:
					bad += 1
					print("    %s walker %d, player at %.0f deg: %.2f m from where they would have been (dodge %.2f, with nobody %.2f; speed %.2f, %.2f). %s" % [preset[0], w.id, rad_to_deg(side), off, w.dodge, twin.dodge, w.speed, twin.speed, began])
		judged += tried
		print("walkers twice over, %s: %d judged, %d changed by the player (worst %.2f m); %d left their line with no player there; %d had the player in their way" % [preset[0], tried, bad, worst, odd, blocked])
		assert_eq(bad, 0, "%s: no walker goes another way because the player is near" % preset[0])
	assert_true(judged >= 30, "enough walkers judged (%d)" % judged)
	return true


## How far left of the middle of their stretch walker `a` of `p` is.
func _line(a: AgentSystem.Agent, p: AiPopulation) -> float:
	var g := p.walkers.graph
	var ed := g.edge_dir[a.edge]
	var r := a.pos - g.node_pos[g.edge_from[a.edge]]
	return r.x * ed.y - r.y * ed.x
