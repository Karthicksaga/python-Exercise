extends TestCase
## People react to being hit (G-362, G-363; the owner's report on afed12f: "why is the NPC
## standing after hitting the bike?"), in the streamed city with live traffic and walkers: a
## walker struck fast falls, lies, gets up and walks on; struck slowly they stagger back; a traffic
## bike rider hit hard falls off and the bike lies over until they are back; bystanders turn and the
## crowd looks; no child is ever knocked down. Waits in game time.

const CITY := "res://src/game_world/city/city_world.tscn"
const MAX_FRAMES := 60 * 240

var world: CityWorld
var body: PlayerController
var life: CityLife
var driving: Driving
var reactions: StreetReactions
var events: Array[Array] = []


func before_each() -> void:
	(tree.root.get_node("/root/WorldOrigin") as Node).call("recentre", 0.0, 0.0)
	world = (load(CITY) as PackedScene).instantiate() as CityWorld
	root.add_child(world)
	events.clear()


## The city, life, driving and the reactions; `injector` runs between steps before the reactions.
func _start(injector: Callable = Callable()) -> bool:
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
	if injector.is_valid():
		life.between_steps.connect(injector)
	reactions = StreetReactions.make(life, driving)
	world.add_child(reactions)
	reactions.reacted.connect(func(band: StringName, who: StringName, at: Vector2) -> void: events.append([band, who, at]))
	return true


## A drivable vehicle of `variant` with the player at the controls, parked at the start.
func _ride(variant: StringName) -> Vehicle:
	var v := Vehicle.create(variant)
	world.add_child(v)
	var spawn := WorldOrigin.to_scene(world.spawn["point"] as Vector2, 0.0)
	v.place(spawn + Vector3(0, 0, 6), 0.0)
	await wait_physics_frames(20)
	driving.rider.place(v.ground_point(v.type.entry.point + Vector2(float(v.type.entry.side) * 0.4, 0.0)), v.yaw())
	await wait_physics_frames(1)
	check(driving.enter(v), "getting on the %s" % variant)
	check(await wait_until(func() -> bool: return driving.mode() == &"driving", 60 * 10), "driving the %s" % variant)
	return v


## The nearest active walker that is not held (and passes `keep`, (agent) -> bool, when given), or null.
func _walker(keep: Callable = Callable()) -> AgentSystem.Agent:
	var w := life.population.walkers
	var best: AgentSystem.Agent = null
	var best_d := INF
	for a in w.agents:
		# Never a student or a minor: nothing hits them (G-1604, `test_no_student_is_ever_hit`).
		if a.active and not w.is_held(a) and not life.downed.has(a.id) and not reactions.is_minor(life.cast.walker(a.id)) and (not keep.is_valid() or bool(keep.call(a))):
			var d := a.pos.distance_to(life.focus_world())
			if d < best_d:
				best = a
				best_d = d
	return best


## Drive `v` at `speed` m/s straight at walker `a` from 3 m away (re-aimed every frame, as a
## driver who did not brake), until a reaction or `frames` pass.
func _run_at(v: Vehicle, a: AgentSystem.Agent, speed: float, frames: int, gap: float = 3.0) -> bool:
	var h := v.type.spec.half_extents.z
	var at := WorldOrigin.to_scene(a.pos, a.y)
	var dir := Vector3(-sin(a.heading + PI / 2.0), 0, -cos(a.heading + PI / 2.0))
	var start := at - dir * (h + gap)
	v.place(Vector3(start.x, at.y, start.z), atan2(-dir.x, -dir.z))
	await wait_physics_frames(2)
	v.set_speed(speed)
	return await wait_until(func() -> bool:
		if events.is_empty():
			v.set_speed(speed)
		return not events.is_empty(), frames)


func test_a_walker_struck_fast_falls_lies_gets_up_and_walks_on() -> bool:
	if not await _start():
		return false
	var v := await _ride(&"hatchback")
	assert_true(await wait_until(func() -> bool: return _walker() != null, 60 * 20), "a walker is out")
	var a := _walker()
	var reacted := await _run_at(v, a, 9.0, 60 * 3)
	if not assert_true(reacted, "the walker reacted to the car"):
		return true
	assert_eq(events[0][0], &"fall", "struck at 32 km/h: a fall")
	assert_eq(events[0][1], &"walker", "a walker")
	var id := a.id
	v.set_speed(0.0)
	driving.brake = true
	await wait_physics_frames(2)
	assert_true(life.downed.has(id), "drawn by the reactions while down")
	assert_true(life.population.walkers.is_held(life.population.walkers.agents[id]), "the AI holds them")
	assert_eq(reactions.downed_count(), 1, "one person down")
	for person in reactions.downed_people():
		assert_false(reactions.is_minor(person), "%s is an adult" % person)
	var seen: Dictionary[StringName, bool] = {}
	var fig: PersonView = null
	for d in reactions._downs:
		fig = d.fig
	var up := await wait_until(func() -> bool:
		if fig != null and is_instance_valid(fig):
			seen[fig.knockdown_state()] = true
		return not life.downed.has(id), 60 * 10)
	assert_true(up, "up again and handed back to the AI")
	assert_true(seen.has(&"falling") and seen.has(&"down") and seen.has(&"rising"), "fell, lay and got up (%s)" % [seen.keys()])
	await wait_physics_frames(4)
	assert_false(life.population.walkers.is_held(life.population.walkers.agents[id]), "walking on")
	assert_eq(reactions.downed_count(), 0, "nobody down")
	assert_true(int(reactions.stats["fall"]) == 1, "counted (%s)" % [reactions.stats])
	assert_eq(int(life.stats.get("off_step_changes", 0)), 0, "no agent changed while the AI step may run (G-364)")
	print("    touch test: %d runs, %.1f us when nobody is touched, max %d us (with a knockdown)" % [int(reactions.stats["tests"]), reactions.quiet_test_usec(), int(reactions.stats["test_usec_max"])])
	return true


func test_a_walker_struck_slowly_staggers_back() -> bool:
	if not await _start():
		return false
	var v := await _ride(&"hatchback")
	assert_true(await wait_until(func() -> bool: return _walker() != null, 60 * 20), "a walker is out")
	var a := _walker()
	var reacted := await _run_at(v, a, 2.5, 60 * 4, 0.9)
	if not assert_true(reacted, "the walker reacted"):
		return true
	assert_eq(events[0][0], &"stagger", "struck at 9 km/h: a stagger")
	assert_true(life.stagger.has(a.id), "leaning back")
	assert_false(life.downed.has(a.id), "not knocked down")
	assert_true(life.population.walkers.is_scared(a), "stepping back or hurrying off")
	return true


func test_a_traffic_rider_hit_hard_falls_off_and_the_bike_waits() -> bool:
	# The bike is caught standing (held between steps), then hit side on at 45 km/h by a car.
	var state := {"id": -1, "want": false}
	var hold := func(_dt: float) -> void:
		if not bool(state["want"]) or int(state["id"]) >= 0:
			return
		var t := life.population.traffic
		for a in t.agents:
			if a.active and t.kinds[a.kind].group == &"bike" and not life.taken.has(a.id) and life.views[a.id].visible and a.pos.distance_to(life.focus_world()) < 60.0:
				t.hold(a)
				state["id"] = a.id
				return
	if not await _start(hold):
		return false
	var car := await _ride(&"hatchback")
	state["want"] = true
	if not assert_true(await wait_until(func() -> bool: return int(state["id"]) >= 0, 60 * 40), "a traffic bike comes near"):
		return true
	await wait_physics_frames(4)
	var id := int(state["id"])
	var view := life.views[id]
	var side := view.global_basis.x
	var start := view.global_position + side * (car.type.spec.half_extents.z + view.variant.type.spec.half_extents.x + 4.0)
	car.place(Vector3(start.x, view.global_position.y - view.ride_height(), start.z), atan2(side.x, side.z))
	await wait_physics_frames(2)
	car.set_speed(45.0 / 3.6)
	var fell := await wait_until(func() -> bool: return events.any(func(e: Array) -> bool: return e[1] == &"rider"), 60 * 3)
	assert_true(fell, "the rider fell off (last hit: %s)" % [driving.last_hit.impact_kmh if driving.last_hit != null else -1.0])
	if not fell:
		return true
	await wait_physics_frames(10)
	assert_true(life.taken.has(id), "the bike is stopped where it is")
	assert_true(absf(view.model.rotation.z) > 1.0, "the bike lies on its side (%.2f rad)" % view.model.rotation.z)
	for person in reactions.downed_people():
		assert_false(reactions.is_minor(person), "%s is an adult" % person)
	var back := await wait_until(func() -> bool: return not life.taken.has(id), 60 * 14)
	assert_true(back, "the rider got up, walked back and rides on")
	# Upright again, apart from the lean of its bent frame: since G-990 traffic keeps the dents of
	# the hit (`VehicleModel.DENT_LEAN` per damage stage, G-272), where before it was never damaged.
	var dent_lean := VehicleModel.DENT_LEAN * float(view.model.damage_stage())
	assert_true(view.model.damage_stage() >= 1, "the bike keeps a dent from a 45 km/h hit")
	assert_near(view.model.rotation.z, dent_lean, 0.01, "the bike is upright again (%.3f rad, its dent leans it %.3f)" % [view.model.rotation.z, dent_lean])
	assert_eq(int(life.stats.get("off_step_changes", 0)), 0, "no agent changed while the AI step may run (G-364)")
	return true


func test_no_child_is_ever_knocked_down() -> bool:
	# A child and an adult stand in the car's path (crowd spots, as at a station); the car goes
	# through at 30 km/h. The adult falls; the child is passed and never reacts.
	var path := {"on": false, "a": Vector2.ZERO, "b": Vector2.ZERO}
	var inject := func(_dt: float) -> void:
		if not bool(path["on"]):
			return
		for spot: Array in [[true, path["a"], 900001], [false, path["b"], 900002]]:
			var p := CrowdField.Person.new()
			p.child = spot[0]
			p.pos = spot[1]
			p.key = spot[2]
			p.look = 1
			life.population.people.append(p)
	if not await _start(inject):
		return false
	var car := await _ride(&"hatchback")
	var f3 := -car.global_basis.z
	var ahead := Vector2(f3.x, f3.z).normalized()
	var at := WorldOrigin.to_world(car.global_position)
	path["a"] = at + ahead * 6.0
	path["b"] = at + ahead * 9.0 + Vector2(ahead.y, -ahead.x) * 0.4
	path["on"] = true
	await wait_physics_frames(4)
	var fell := await wait_until(func() -> bool:
		car.set_speed(30.0 / 3.6)
		return events.any(func(e: Array) -> bool: return e[1] == &"crowd" and e[0] == &"fall"), 60 * 3)
	assert_true(fell, "the adult in the path was knocked down")
	assert_true(int(reactions.stats["children_passed"]) > 0, "the car passed the child (%s)" % [reactions.stats])
	assert_false(life.downed_crowd.has(900001), "the child is never down")
	for e in events:
		assert_true((e[2] as Vector2).distance_to(path["a"] as Vector2) > 0.5 or e[1] != &"crowd", "no reaction at the child's spot")
	for person in reactions.downed_people():
		assert_false(reactions.is_minor(person), "%s is an adult" % person)
	path["on"] = false
	return true


## True when `p` (scene x, z) lies more than `depth` metres inside `body`'s chassis footprint.
static func _inside_footprint(body: Node3D, spec: VehicleSpec, p: Vector2, depth: float) -> bool:
	var e := spec.extent()
	var c := body.global_transform * e.get_center()
	var f3 := -body.global_basis.z
	var f := Vector2(f3.x, f3.z).normalized()
	var r := p - Vector2(c.x, c.z)
	var along := absf(r.dot(f))
	var across := absf(r.dot(Vector2(-f.y, f.x)))
	return along < e.size.z * 0.5 - depth and across < e.size.x * 0.5 - depth


## G-750 (the video review, Ep07): a race car at 69 km/h into a traffic motorbike from behind was
## stopped dead by the kinematic bike and held at 0.9 km/h with the throttle open, the rider and
## the bike tangled at its nose. Now the momentum is shared: the car carries on, the bike slides
## off its line and lies there, the rider is thrown clear and never rides inside the car; the bike
## is solid again once clear, and the AI takes it on from where it came to rest.
func test_a_fast_car_into_a_traffic_bike_carries_on_and_the_bike_gives_way() -> bool:
	var state := {"id": -1, "want": false}
	var hold := func(_dt: float) -> void:
		if not bool(state["want"]) or int(state["id"]) >= 0:
			return
		var t := life.population.traffic
		for a in t.agents:
			if a.active and t.kinds[a.kind].group == &"bike" and not life.taken.has(a.id) and life.views[a.id].visible and a.pos.distance_to(life.focus_world()) < 60.0:
				t.hold(a)
				state["id"] = a.id
				return
	if not await _start(hold):
		return false
	var car := await _ride(&"race_car")
	state["want"] = true
	if not assert_true(await wait_until(func() -> bool: return int(state["id"]) >= 0, 60 * 40), "a traffic bike comes near"):
		return true
	await wait_physics_frames(4)
	var id := int(state["id"])
	var view := life.views[id]
	var back := view.global_basis.z
	var start := view.global_position + back * (car.type.spec.extent().size.z * 0.5 + view.variant.type.spec.half_extents.z + 5.0)
	car.place(Vector3(start.x, view.global_position.y - view.ride_height(), start.z), atan2(back.x, back.z))
	await wait_physics_frames(2)
	var approach := 69.0 / 3.6
	car.set_speed(approach)
	driving.gas = true
	var fell := await wait_until(func() -> bool: return events.any(func(e: Array) -> bool: return e[1] == &"rider"), 60 * 3)
	if not assert_true(fell, "the rider fell off (last hit: %s)" % [driving.last_hit.type if driving.last_hit != null else &"none"]):
		driving.gas = false
		return true
	var hit_at := car.global_position
	var fig: PersonView = null
	for d in reactions._downs:
		if d.who == &"rider":
			fig = d.fig
	await wait_physics_frames(15)
	var kept := car.forward_speed() * 3.6
	assert_true(kept > 69.0 * 0.6, "the car carries on after the bike (%.0f km/h of 69; it kept 0.9 before)" % kept)
	var inside_frames := 0
	var bike_overlap := 0
	for i in 60:
		await wait_physics_frames(1)
		if fig != null and is_instance_valid(fig) and fig.visible:
			if _inside_footprint(car, car.type.spec, Vector2(fig.global_position.x, fig.global_position.z), 0.15):
				inside_frames += 1
		if _inside_footprint(car, car.type.spec, Vector2(view.global_position.x, view.global_position.z), 0.15):
			bike_overlap += 1
	driving.gas = false
	var gone := Vector2(car.global_position.x - hit_at.x, car.global_position.z - hit_at.z).length()
	assert_true(gone > 10.0, "not pinned: %.1f m on in 1.25 s with GAS held" % gone)
	assert_eq(inside_frames, 0, "the rider is never inside the car")
	assert_eq(bike_overlap, 0, "the car never drives through the bike")
	assert_true(int(reactions.stats["gave_way"]) >= 1, "the bike gave way (%s)" % [reactions.stats])
	car.set_speed(0.0)
	driving.brake = true
	var up := await wait_until(func() -> bool: return not life.taken.has(id), 60 * 16)
	driving.brake = false
	assert_true(up, "the rider got up, walked back and rides on")
	if up:
		await wait_physics_frames(3)
		var a := life.population.traffic.agents[id]
		var at := WorldOrigin.to_world(view.global_position)
		assert_true(a.pos.distance_to(at) < 1.0, "the AI goes on from where the bike lay (%.2f m apart)" % a.pos.distance_to(at))
		assert_true(await wait_until(func() -> bool: return view.is_solid(), 60 * 3), "the bike is solid again")
	assert_eq(int(life.stats.get("off_step_changes", 0)), 0, "no agent changed while the AI step may run (G-364)")
	return true


## G-750: a walker struck at 48 km/h (was 54 until G-1283 made that lethal; 48 is the knockout band
## that still gets up) by a driver who does not brake is thrown clear and off the car's line; the body
## is never inside the car (it read as a body on the bonnet), and they get up beside, never inside,
## any vehicle.
func test_a_walker_struck_by_a_car_that_does_not_brake_is_thrown_clear() -> bool:
	if not await _start():
		return false
	var v := await _ride(&"hatchback")
	assert_true(await wait_until(func() -> bool: return _walker() != null, 60 * 20), "a walker is out")
	var a := _walker()
	var reacted := await _run_at(v, a, 13.3, 60 * 3)
	if not assert_true(reacted, "the walker reacted to the car"):
		return true
	# Set to 48 km/h, the car touches at a little less (the hatchback has not reached it): a fall or a
	# knockout, both get up; what this test is about is the throw and getting up clear (G-750).
	assert_true(NpcReactions.knocked_down(events[0][0] as StringName) and not NpcReactions.is_dead(events[0][0] as StringName), "struck at about 48 km/h: knocked down, not killed (%s)" % events[0][0])
	var fig: PersonView = null
	for d in reactions._downs:
		fig = d.fig
	if not assert_true(fig != null, "a figure is down"):
		return true
	var inside := 0
	for i in 90:
		v.set_speed(13.3 * 0.9)
		await wait_physics_frames(1)
		if i > 2 and _inside_footprint(v, v.type.spec, Vector2(fig.global_position.x, fig.global_position.z), 0.15):
			inside += 1
	v.set_speed(0.0)
	driving.brake = true
	assert_eq(inside, 0, "never inside the car while it drives on")
	# Lambdas capture locals by value: the findings go in a dictionary.
	var seen := {"stood": false, "clear": true}
	var up := await wait_until(func() -> bool:
		if fig.knockdown_state() == &"rising":
			seen["stood"] = true
			var p := Vector2(fig.global_position.x, fig.global_position.z)
			for node in tree.get_nodes_in_group(Vehicle.GROUP):
				var other := node as Vehicle
				if other != null and _inside_footprint(other, other.type.spec, p, 0.1):
					seen["clear"] = false
			for tv in life.views:
				if tv.visible and _inside_footprint(tv, tv.variant.type.spec, p, 0.1):
					seen["clear"] = false
		return not life.downed.has(a.id), 60 * 12)
	assert_true(up and bool(seen["stood"]), "up again")
	assert_true(bool(seen["clear"]), "standing up clear of every vehicle")
	return true


## G-1283: a walker struck at 54 km/h is killed and never gets up (a knockout band there lay 6 s and
## stood up, which the owner read as the dead coming back); the body stays while the player is near.
func test_a_walker_struck_at_54_kmh_dies_and_stays_down() -> bool:
	if not await _start():
		return false
	var v := await _ride(&"hatchback")
	assert_true(await wait_until(func() -> bool: return _walker() != null, 60 * 20), "a walker is out")
	var a := _walker()
	var reacted := await _run_at(v, a, 15.0, 60 * 3)
	if not assert_true(reacted, "the walker reacted to the car"):
		return true
	assert_eq(events[0][0], NpcReactions.DEAD, "struck at 54 km/h: dead")
	v.set_speed(0.0)
	driving.brake = true
	var fig: PersonView = null
	for d in reactions._downs:
		fig = d.fig
	if not assert_true(fig != null, "a body lies there"):
		return true
	var seen: Dictionary[StringName, bool] = {}
	# Twice the knockout's 6 s: a knockout would have stood up by then.
	for i in 60 * 12:
		if is_instance_valid(fig):
			seen[fig.knockdown_state()] = true
		await wait_physics_frames(1)
	assert_false(seen.has(&"rising"), "never got up (%s)" % [seen.keys()])
	assert_true(life.downed.has(a.id), "still down after 12 s")
	assert_true(life.population.walkers.is_held(life.population.walkers.agents[a.id]), "the AI still holds them")
	return true


## G-884: a blow on foot follows the game's one rule set (`NpcReactions`), as on a platform: a jab
## on a fresh walker makes them flinch and grunt, the next knocks them down (they lie, get up and
## walk on), every one struck is heard, pitched for who they are.
func test_a_walker_punched_flinches_then_is_knocked_down_and_is_heard() -> bool:
	if not await _start():
		return false
	var voices: Array[Array] = []
	reactions.npc_voice.connect(func(kind: String, _at: Vector3, pitch: float, speaker: int) -> void: voices.append([kind, pitch, speaker]))
	# Since G-1010 people have their own health (a labourer takes more, an old person less): the
	# jab-then-cross count below is for an adult of the default health, so the test picks one.
	var ordinary := func(w: AgentSystem.Agent) -> bool:
		var who := life.cast.walker(w.id)
		return NpcRules.health_of(who, life.cast.entry(who)) == NpcReactions.HEALTH
	assert_true(await wait_until(func() -> bool: return _walker(ordinary) != null, 60 * 20), "a walker is out")
	var a := _walker(ordinary)
	var from := a.pos + Vector2(1.0, 0.0)
	var jab := float(Weapons.spec("fists")["damage"])
	reactions.strike_person(a.id, from, false, jab, "fists", "jab")
	assert_true(await wait_until(func() -> bool: return not events.is_empty(), 60), "the walker reacted")
	assert_eq(events[0][0], NpcReactions.FLINCH, "a jab on a fresh adult: a flinch")
	assert_false(life.downed.has(a.id), "still on their feet")
	assert_true(voices.size() >= 1 and str(voices[0][0]) == NpcReactions.PAIN and int(voices[0][2]) == a.id, "a grunt from the walker (%s)" % [voices])
	var e := life.cast.entry(life.cast.walker(a.id))
	assert_near(float(voices[0][1]), NpcReactions.voice_pitch(str(e.get("sex", "")), str(e.get("age", "")), a.id), 0.0001, "pitched for who they are")
	events.clear()
	reactions.strike_person(a.id, a.pos + Vector2(1.0, 0.0), false, jab, "fists", "cross")
	assert_true(await wait_until(func() -> bool: return not events.is_empty(), 60), "the walker reacted again")
	assert_eq(events[0][0], &"fall", "the next blow knocks them down")
	assert_true(life.downed.has(a.id), "on the ground")
	var kinds: Array = voices.map(func(v: Array) -> String: return str(v[0]))
	assert_true(kinds.has(NpcReactions.PANIC), "a yelp going over (%s)" % [kinds])
	assert_true(await wait_until(func() -> bool: return not life.downed.has(a.id), 60 * 10), "up again and walking on")
	assert_eq(int(reactions.stats["flinch"]), 1, "counted (%s)" % [reactions.stats])
	assert_eq(int(reactions.stats["fall"]), 1, "counted")
	return true


## G-1010, G-1011 (the owner's playtest of 4 Dec 2026: "a pedestrian I hit gets up after a couple of
## minutes"): a walker shot dies, lies still where they fell (never gets up), everyone near runs, a
## bystander who saw it calls the police; the body stays while the player is near (G-1160: it used
## to fade after 45 s) and, once the player is far away, is cleared and the agent comes back far off
## as someone new.
func test_a_walker_shot_dies_lies_still_until_the_player_is_far_and_is_put_back() -> bool:
	if not await _start():
		return false
	var reports: Array[Array] = []
	reactions.report_seen = func(crime: String, seen: bool) -> void: reports.append([crime, seen])
	var killed: Array[int] = []
	reactions.killed.connect(func(_who: StringName, id: int, _at: Vector2) -> void: killed.append(id))
	assert_true(await wait_until(func() -> bool: return _walker() != null, 60 * 20), "a walker is out")
	var a := _walker()
	var id := a.id
	reactions.strike_person(id, a.pos + Vector2(2.0, 0.0), true, 500.0, "pistol", "")
	assert_true(await wait_until(func() -> bool: return not events.is_empty(), 60), "the walker reacted")
	assert_eq(events[0][0], NpcReactions.DEAD, "a round that empties them kills")
	assert_eq(killed, [id] as Array[int], "reported as killed")
	assert_eq(int(reactions.stats["dead"]), 1, "counted (%s)" % [reactions.stats])
	assert_true(reports.size() == 1 and str(reports[0][0]) == "pedestrianKilled", "the police are called (%s)" % [reports])
	var fig: PersonView = null
	for d in reactions._downs:
		if d.id == id:
			fig = d.fig
	if not assert_true(fig != null, "drawn as a body"):
		return true
	await wait_game_seconds(NpcRules.BODY_SETTLE + 1.0)
	var lying_at := fig.global_position
	assert_true(fig.is_lying(), "lying on the ground (%s)" % fig.knockdown_state())
	await wait_game_seconds(10.0)
	assert_true(life.downed.has(id), "still down after ten seconds more: never gets up")
	assert_true(fig.global_position.distance_to(lying_at) < 0.01, "lying still where they fell")
	assert_true(fig.is_lying(), "and not getting up")
	var stayed := not await wait_until(func() -> bool: return not life.downed.has(id), roundi(60 * (NpcRules.BODY_STAY + NpcRules.BODY_FADE + 5.0)))
	assert_true(stayed, "the body is still there past the old 45 s stay, the player near (G-1160)")
	var far := WorldOrigin.to_world(body.global_position) + Vector2(NpcRules.BODY_GONE_BEYOND + 60.0, 0.0)
	body.global_position = WorldOrigin.to_scene(far, 0.1)
	var gone := await wait_until(func() -> bool: return not life.downed.has(id), 60 * 20)
	assert_true(gone, "the body faded and was taken away once the player was far")
	await wait_physics_frames(4)
	var back := life.population.walkers.agents[id]
	assert_false(life.population.walkers.is_held(back), "the agent is walking again")
	assert_true(back.pos.distance_to(life.focus_world()) > 20.0, "far off, as someone new (%.0f m)" % back.pos.distance_to(life.focus_world()))
	return true


## G-1015: a grown walker struck who has the courage squares up (lent to the fight); held and hidden
## by the street meanwhile, given back where the fight left them. No child ever is.
func test_a_brave_adult_struck_squares_up_and_no_child_ever_does() -> bool:
	if not await _start():
		return false
	var lent: Array[Array] = []
	reactions.lend_to = func(who: StringName, pid: int, person: String, _at: Vector2, _y: float, _h: float, health: float, weapon: String) -> bool:
		lent.append([who, pid, person, health, weapon])
		return true
	var brave := func(w: AgentSystem.Agent) -> bool:
		var who := life.cast.walker(w.id)
		return NpcRules.fights_back(w.id, who, life.cast.entry(who), false)
	var found := await wait_until(func() -> bool: return _walker(brave) != null, 60 * 30)
	if not assert_true(found, "someone brave walks the street"):
		return true
	var a := _walker(brave)
	var jab := float(Weapons.spec("fists")["damage"]) * 0.5
	reactions.strike_person(a.id, a.pos + Vector2(1.0, 0.0), false, jab, "fists", "jab")
	assert_true(await wait_until(func() -> bool: return not lent.is_empty(), 60), "they square up")
	assert_eq(int(lent[0][1]), a.id, "the one struck")
	assert_false(CastPicker.is_minor(life.cast.entry(str(lent[0][2]))), "an adult")
	assert_true(float(lent[0][3]) > 0.0, "with the health they have left")
	assert_eq(str(lent[0][4]), NpcRules.weapon_of(str(lent[0][2])), "with their own weapon")
	assert_true(reactions.is_lent(a.id), "lent to the fight")
	assert_true(life.population.walkers.is_held(a) and life.downed.has(a.id), "held and hidden by the street meanwhile")
	var at := a.pos + Vector2(3.0, 0.0)
	reactions.give_back(a.id, at, 0.0)
	assert_true(await wait_until(func() -> bool: return not reactions.is_lent(a.id), 30), "given back")
	await wait_physics_frames(2)
	assert_false(life.population.walkers.is_held(a), "walking again")
	assert_false(life.downed.has(a.id), "drawn by the street again")
	# No child, whoever they are, is ever lent.
	for w in life.population.walkers.agents:
		var who := life.cast.walker(w.id)
		if who != "" and CastPicker.is_minor(life.cast.entry(who)):
			for key in 50:
				check(not NpcRules.fights_back(key, who, life.cast.entry(who), false), "%s never fights" % who)
	return true


## The owner's rule (8 Dec 2026, G-1604): no student, whatever age the cast gives, is ever hit. A
## car driven at one, a blow, a heavy blow and a blast leave them on their feet.
func test_no_student_is_ever_hit() -> bool:
	if not await _start():
		return false
	var v := await _ride(&"hatchback")
	var w := life.population.walkers
	var student := func(a: AgentSystem.Agent) -> bool:
		return CastPicker.is_student(life.cast.entry(life.cast.walker(a.id)))
	var found := func() -> AgentSystem.Agent:
		for a in w.agents:
			if a.active and not w.is_held(a) and student.call(a):
				return a
		return null
	if not assert_true(await wait_until(func() -> bool: return found.call() != null, 60 * 30), "a student is out walking"):
		return true
	var a: AgentSystem.Agent = found.call()
	var who := life.cast.walker(a.id)
	check(reactions.is_minor(who), "%s is protected" % who)
	await _run_at(v, a, 15.0, 60 * 2)
	v.set_speed(0.0)
	reactions.strike_person(a.id, a.pos + Vector2(1.0, 0.0), true)
	reactions.blast(a.pos, 6.0, 12.0)
	await wait_physics_frames(20)
	check(not life.downed.has(a.id), "%s is still on their feet" % who)
	for person in reactions.downed_people():
		check(not CastPicker.is_student(life.cast.entry(person)), "%s is not a student" % person)
	check(not reactions.lend_walker(a.id, func(..._args: Array) -> bool: return true), "%s is never lent to a fight" % who)
	return true
