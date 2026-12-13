extends TestCase
## Traffic, walkers and crowds in the streamed city (G-120…G-128), on today's world (format 1):
## nothing before the ground is in, vehicles and people where the AI puts them, on shown chunks,
## drivers in their seats, signal heads drawn, and carjacking (TD-30) end to end: stand in front
## of a car, it stops, get in, the driver is pulled out, the crime is signalled, the car is the
## player's; walking away instead undoes the swap. Waits in game time.

const CITY := "res://src/game_world/city/city_world.tscn"
const MAX_FRAMES := 60 * 240

var world: CityWorld
var body: PlayerController
var life: CityLife
var driving: Driving


func before_each() -> void:
	(tree.root.get_node("/root/WorldOrigin") as Node).call("recentre", 0.0, 0.0)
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
	if not check(await world.wait_ready_around(spawn, -1.0, MAX_FRAMES), "the start's streets load"):
		return false
	life = CityLife.make(world, body)
	life.hour_override = 18.0
	world.add_child(life)
	if not check(await life.prepare(spawn) == "", "traffic and people are made during loading"):
		return false
	driving = Driving.new()
	driving.rider = PlayerRiderLink.make(body)
	world.add_child(driving)
	return true


func test_traffic_walkers_and_crowds_appear_on_loaded_ground() -> bool:
	if not await _start():
		return false
	await wait_physics_frames(60 * 8)
	var c := life.counts()
	assert_true(int(c["vehicles"]) >= 6, "traffic on the streets at 18:00 (%s)" % [c])
	assert_true(int(c["walkers"]) >= 4, "people walking (%s)" % [c])
	assert_true(int(c["figures"]) >= int(c["walkers"]), "everyone near is drawn (%s)" % [c])
	var shown: Dictionary[Vector2i, bool] = {}
	for cell in world.streamer.shown_cells():
		shown[cell] = true
	var traffic := life.population.traffic
	var drivers := 0
	for a in traffic.agents:
		if not a.active:
			continue
		assert_true(shown.has(world.source.cell_at(a.pos)), "vehicle %d is on a shown chunk" % a.id)
		var v := life.views[a.id]
		assert_true(v.visible, "vehicle %d is drawn" % a.id)
		# The view is a frame behind the agent at most (it shows the last finished step).
		var at := WorldOrigin.to_world(v.global_position)
		assert_true(at.distance_to(a.pos) < a.speed / 30.0 + 0.2, "vehicle %d's view is where it is (%.2f m)" % [a.id, at.distance_to(a.pos)])
		var road := world.nearest_road_point(a.pos)
		assert_true(float(road.get("distance", 99.0)) < 12.0, "vehicle %d is on a road (%.1f m from one)" % [a.id, float(road.get("distance", 99.0))])
	# Wait for a vehicle near the camera: its driver sits at the wheel.
	var cam := tree.root.get_viewport().get_camera_3d()
	var near := func() -> TrafficVehicleView:
		for v in life.views:
			if v.visible and v.global_position.distance_to(cam.global_position) < CityLife.DRIVER_REACH - 5.0:
				return v
		return null
	assert_true(await wait_until(func() -> bool: return near.call() != null, 60 * 40), "traffic comes near the player")
	await wait_physics_frames(2)
	var close: TrafficVehicleView = near.call()
	if close != null:
		var seat := close.driver_transform().origin
		for child in life.pool.get_children():
			var p := child as PersonView
			if p != null and p.visible and p.clip == &"sit" and p.global_position.distance_to(seat) < 1.5:
				drivers += 1
	assert_true(drivers == 1, "a driver sits in the vehicle near the player (%d)" % drivers)
	assert_true(int(life.stats["frames"]) > 400, "the AI stepped every physics frame (%d)" % int(life.stats["frames"]))
	return true


func test_the_ai_waits_for_the_ground() -> bool:
	if not check(await world.setup(CityTestKit.v1()) == "", "the city sets up"):
		return false
	var spawn: Vector2 = world.spawn["point"]
	var focus := Node3D.new()
	world.add_child(focus)
	focus.global_position = WorldOrigin.to_scene(spawn)
	world.focus_node = focus
	life = CityLife.make(world, focus)
	world.add_child(life)
	assert_true(await life.prepare(spawn) == "", "prepared")
	# Prepared before anything was shown: no one may be out yet.
	var out := 0
	var shown: Dictionary[Vector2i, bool] = {}
	for cell in world.streamer.shown_cells():
		shown[cell] = true
	for a in life.population.traffic.agents:
		if a.active and not shown.has(world.source.cell_at(a.pos)):
			out += 1
	assert_eq(out, 0, "nobody stands on ground that has not loaded")
	assert_true(await world.wait_ready_around(spawn, -1.0, MAX_FRAMES), "then the streets load")
	await wait_physics_frames(60 * 4)
	assert_true(life.population.traffic.active_count() > 0, "and the traffic comes out (%d)" % life.population.traffic.active_count())
	return true


## A car on the player's street, driving towards a point ahead of it in its lane.
func _car_ahead() -> AgentSystem.Agent:
	var traffic := life.population.traffic
	var g := traffic.graph
	var best: AgentSystem.Agent = null
	var best_d := INF
	var focus := life.focus_world()
	# The tests step into the car's lane 14 m ahead of it: a car about to turn at a junction never
	# comes there (since G-1060 who is out follows the hour's mix, so the nearest car is another one
	# than before). Cars with that much of their stretch still ahead come first.
	for pass_i in 2:
		var straight_only := pass_i == 0
		for a in traffic.agents:
			var k := traffic.kinds[a.kind]
			if not a.active or k.group != &"car" or a.speed < 2.0:
				continue
			var along := (a.pos - g.node_pos[g.edge_from[a.edge]]).dot(g.edge_dir[a.edge])
			if straight_only and g.edge_length[a.edge] - along < 20.0:
				continue
			var d := a.pos.distance_to(focus)
			if d < best_d:
				best_d = d
				best = a
		if best != null:
			return best
	return best


func test_carjacking_stop_a_car_pull_the_driver_out_and_drive_off() -> bool:
	if not await _start():
		return false
	var jack := Carjacking.make(life, driving)
	jack.set_forced_reaction(&"run")  # deterministic: the reaction roll has its own tests
	world.add_child(jack)
	var crimes: Array[StringName] = []
	jack.carjacked.connect(func(look: StringName, _at: Vector2) -> void: crimes.append(look))
	await wait_physics_frames(60 * 4)
	var car := _car_ahead()
	if not check(car != null, "a car is driving near the player"):
		return false
	# Step into its lane 14 m ahead of it.
	var f := Vector2(-sin(car.heading), -cos(car.heading))
	var stand := car.pos + f * 14.0
	body.global_position = WorldOrigin.to_scene(stand, 0.1)
	if not check(await wait_until(func() -> bool: return car.speed < 0.3, 60 * 12), "the car stops in front of the player (%.1f m/s)" % car.speed):
		return false
	# Walk up to its bonnet.
	var nose := car.pos + Vector2(-sin(car.heading), -cos(car.heading)) * (life.population.traffic.kinds[car.kind].half_length + 1.0)
	body.global_position = WorldOrigin.to_scene(nose, 0.1)
	var ok := await wait_until(func() -> bool: return jack.vehicle != null, 60 * 3)
	if not check(ok, "beside it, it can be taken"):
		return false
	var taken := jack.vehicle
	var paint := life.views[jack.agent_id].paint
	var id := jack.agent_id
	if jack._driver != null:
		assert_eq(jack._driver.clip, &"sit", "stopped vehicle driver keeps sitting clip")
		assert_true(jack._driver.seat != null, "stopped vehicle driver has SeatPose applied")
		assert_eq(taken.variant.id, life.views[id].variant.id, "the very car that was driving (G-1964), never another model")
		assert_true(jack.last_seat.distance_to(life.views[id].driver_seat) < 0.001, "seated where the traffic car's driver sat")
		assert_near(jack._driver.position.y, jack.last_seat.y - CityLife.SEAT_HIP, 0.02, "driver sits at SEAT_HIP offset inside cab")
		if jack._driver.poser != null:
			var hips_world := jack._driver.global_transform * jack._driver.poser.at(PoseRig.HIPS)
			var roof_y := taken.global_position.y + taken.model.position.y + taken.type.spec.half_extents.y * 2.0
			assert_true(hips_world.y < roof_y, "seated hips stay below vehicle height (hips %.2f, roof %.2f)" % [hips_world.y, roof_y])
	assert_true(driving.nearest_vehicle() == taken, "it is the vehicle the Get-in button offers")
	assert_true(driving.enter(driving.nearest_vehicle()), "getting in starts")
	assert_true(driving.boarding.phase() == &"approach" or driving.boarding.phase() == &"open", "walking to the door")
	ok = await wait_until(func() -> bool: return driving.mode() == &"driving", 60 * 15)
	assert_true(ok, "the player ends up at the wheel")
	await wait_physics_frames(6)  # the next AI step hands the vehicle over (as `_ride_off` waits)
	assert_eq(crimes.size(), 1, "pulling the driver out is a crime, once")
	assert_eq(int(jack.stats["taken"]), 1, "the car is taken")
	assert_true(driving.vehicle == taken, "the player drives the taken car")
	assert_true(taken.variant.paint.is_equal_approx(paint), "in the traffic car's paint")
	assert_false(life.taken.has(id), "its agent is back in the pool")
	await wait_physics_frames(30)
	var a := life.population.traffic.agents[id]
	if a.active:
		assert_true(a.pos.distance_to(WorldOrigin.to_world(taken.global_position)) > 20.0, "somewhere else, out of sight")
	return true


## G-1460 (the owner, 28 Nov: "open the door, pull the driver out, throw him down, get in"; brief of
## 8 Dec: the Mixamo pulled-from-seat clip). Changed on purpose from G-55x ("steps out calmly, no
## fall"), which the clip supersedes: the driver is dragged out of his door on the player's side and
## thrown down behind the player, lies a moment, gets up and runs, and the player is at the wheel
## while he is still down. Without the clip on him yet (the worker had not finished by the grab), the
## old calm step-out is the fallback, and then he never falls.
func test_a_driver_who_runs_is_thrown_down_gets_up_and_runs() -> bool:
	if not await _start():
		return false
	var jack := Carjacking.make(life, driving)
	jack.set_forced_reaction(&"run")
	world.add_child(jack)
	await wait_physics_frames(60 * 4)
	var car := _car_ahead()
	if not check(car != null, "a car is driving near the player"):
		return false
	var f := Vector2(-sin(car.heading), -cos(car.heading))
	var stand := car.pos + f * 14.0
	body.global_position = WorldOrigin.to_scene(stand, 0.1)
	if not check(await wait_until(func() -> bool: return car.speed < 0.3, 60 * 12), "the car stops in front of the player (%.1f m/s)" % car.speed):
		return false
	var nose := car.pos + Vector2(-sin(car.heading), -cos(car.heading)) * (life.population.traffic.kinds[car.kind].half_length + 1.0)
	body.global_position = WorldOrigin.to_scene(nose, 0.1)
	var ok := await wait_until(func() -> bool: return jack.vehicle != null, 60 * 3)
	if not check(ok, "beside it, it can be taken"):
		return false
	var taken := jack.vehicle
	var ground_y := taken.global_position.y + taken.model.position.y
	assert_true(driving.enter(driving.nearest_vehicle()), "getting in starts")
	var fell := [false]
	var lowest := [INF]
	var low_at := [""]
	ok = await wait_until(func() -> bool:
		if jack._driver != null and jack._driver.knockdown_state() != &"":
			fell[0] = true
		return driving.mode() == &"driving", 60 * 15)
	assert_true(ok, "the player ends up at the wheel")
	if jack.pull_log.has(&"no_clip"):
		# The fallback (the clip was not ready on him): the calm step-out of G-55x.
		assert_false(fell[0], "without the clip he steps out calmly and never falls")
		await wait_physics_frames(6)
		assert_eq(int(jack.stats["taken"]), 1, "the car is still taken")
		return true
	assert_true(jack.pull_log.has(&"clip"), "pulled out on the clip (%s)" % [jack.pull_log])
	assert_true(jack.last_pull_side > 0.0, "out on the player's side (%.2f)" % jack.last_pull_side)
	var up := await wait_until(func() -> bool:
		if jack._driver != null:
			if jack._driver.knockdown_state() != &"":
				fell[0] = true
			# The throw and lying where he landed (this decision's poses); the get-up is `Knockdown`'s
			# own, shared by every fall, with its own tests (it sits him 1.6-2 cm over the road).
			if jack._driver.poser != null and not jack.pull_log.has(&"rising"):
				# Against the road under him (the taxi's base, read before boarding, stood 16.5 cm over the
				# road where he landed on 13 Dec 2026: his hips were 14.6 cm over it but read as 1.9 cm under).
				var hips := jack._driver.global_transform * jack._driver.poser.at(PoseRig.HIPS)
				var hy := hips.y - _floor_under(hips, ground_y) + ground_y
				if hy < float(lowest[0]):
					lowest[0] = hy
					low_at[0] = "%s %s" % [jack.pull_log[jack.pull_log.size() - 1] if not jack.pull_log.is_empty() else &"", jack._driver.knockdown_state()]
		return jack.fleeing_count() >= 1, 60 * 10)
	assert_true(up, "he gets up and runs off (%s)" % [jack.pull_log])
	assert_true(fell[0], "thrown down: he was lying before he got up")
	for beat: StringName in [&"grab", &"clip", &"pulled", &"landed", &"down", &"rising", &"up"]:
		assert_true(jack.pull_log.has(beat), "went through %s (%s)" % [beat, jack.pull_log])
	assert_true(jack.pull_log.find(&"pulled") < jack.pull_log.find(&"down"), "the player was let in before he was down")
	assert_true(lowest[0] < ground_y + 0.3, "his hips came down to the ground (%.2f m above it)" % (lowest[0] - ground_y))
	assert_true(lowest[0] > ground_y + 0.02, "but not into it (%.3f m above it, at %s)" % [lowest[0] - ground_y, low_at[0]])
	await wait_physics_frames(6)
	assert_eq(int(jack.stats["taken"]), 1, "the car is still taken")
	assert_true(driving.vehicle == taken, "the player drives it")
	return true


## The driver's door node of `v`'s model (leaf 0), or null.
## The height of the ground (the world's collision) under `at`, `fallback` where there is none.
func _floor_under(at: Vector3, fallback: float) -> float:
	var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP, at + Vector3.DOWN * 2.0, PhysicsLayers.WORLD)
	var hit := world.get_world_3d().direct_space_state.intersect_ray(q)
	return (hit["position"] as Vector3).y if not hit.is_empty() else fallback


func _driver_door(v: Vehicle) -> Node3D:
	var m := VehicleCatalog.manifest_for(v.type)
	if m == null or v.model == null:
		return null
	for d: Dictionary in m.doors():
		if int(d["leaf"]) == 0:
			return v.model.find_child(String(d["node"]), true, false) as Node3D
	return null


## The owner's phone build of 8 Dec 9:19: "THE DOOR DOES NOT OPEN". The driver's door node must swing
## open before the hands reach the driver, stay open while he is dragged out and the player climbs
## in, and shut by the time the player drives; measured on the drawn door node's angle, not on
## `Boarding.door()` (which the unit tests already covered while no door moved on the phone). A car
## whose model has no door leaf is taken as a look with one (G-1461), so every car counts.
func test_a_carjack_swings_the_drivers_door_open_then_shut() -> bool:
	if not await _start():
		return false
	var jack := Carjacking.make(life, driving)
	jack.set_forced_reaction(&"run")
	world.add_child(jack)
	await wait_physics_frames(60 * 4)
	var traffic := life.population.traffic
	var car: AgentSystem.Agent = null
	for attempt in 6:
		car = _car_ahead()
		if car != null:
			break
		car = null
		await wait_physics_frames(60)
	if not check(car != null, "a car is driving near the player"):
		return false
	var f := Vector2(-sin(car.heading), -cos(car.heading))
	body.global_position = WorldOrigin.to_scene(car.pos + f * 14.0, 0.1)
	if not check(await wait_until(func() -> bool: return car.speed < 0.3, 60 * 12), "the car stops"):
		return false
	body.global_position = WorldOrigin.to_scene(car.pos + f * (traffic.kinds[car.kind].half_length + 1.0), 0.1)
	if not check(await wait_until(func() -> bool: return jack.vehicle != null, 60 * 3), "it can be taken"):
		return false
	var taken := jack.vehicle
	var door := _driver_door(taken)
	if not check(door != null, "the taken %s (from %s) has a driver's door that moves" % [taken.variant.id, traffic.kinds[car.kind].name]):
		return false
	var rest := door.basis
	var at_grab := [-1.0]
	var widest := [0.0]
	var open_when_pulled := [-1.0]
	driving.boarding_event.connect(func(v: Vehicle, e: StringName) -> void:
		if v != taken:
			return
		var deg := rad_to_deg(door.basis.get_rotation_quaternion().angle_to(rest.get_rotation_quaternion()))
		if e == &"grab":
			at_grab[0] = deg
		elif e == &"pulled":
			open_when_pulled[0] = deg)
	assert_true(driving.enter(driving.nearest_vehicle()), "getting in starts")
	var ok := await wait_until(func() -> bool:
		widest[0] = maxf(float(widest[0]), rad_to_deg(door.basis.get_rotation_quaternion().angle_to(rest.get_rotation_quaternion())))
		return driving.mode() == &"driving", 60 * 15)
	assert_true(ok, "the player ends up at the wheel")
	assert_true(float(widest[0]) > 45.0, "the door swung open (widest %.0f degrees)" % float(widest[0]))
	assert_true(float(at_grab[0]) > 45.0, "open before the hands reach him (%.0f degrees at the grab)" % float(at_grab[0]))
	assert_true(float(open_when_pulled[0]) > 45.0, "still open when he is out (%.0f degrees)" % float(open_when_pulled[0]))
	var shut := rad_to_deg(door.basis.get_rotation_quaternion().angle_to(rest.get_rotation_quaternion()))
	assert_true(shut < 3.0, "shut behind the player (%.1f degrees)" % shut)
	return true


## The pulled driver's reaction ("Madras 24/7 Hijack & Reverse", decision J1): a fight is a real
## duel (`CarjackFight`) -- the player punches (HIT) until the driver's health is gone, wins the
## car, and the driver runs off (the same beat `_finish_reaction` uses for a civil run reaction).
func test_a_driver_who_fights_back_is_beaten_in_a_real_duel() -> bool:
	if not await _start():
		return false
	var jack := Carjacking.make(life, driving)
	jack.set_forced_reaction(Carjack.REACTION_FIGHT)
	world.add_child(jack)
	var toasts: Array[String] = []
	driving.toast.connect(func(t: String) -> void: toasts.append(t))
	await wait_physics_frames(60 * 4)
	var car := _car_ahead()
	if not check(car != null, "a car is driving near the player"):
		return false
	var f := Vector2(-sin(car.heading), -cos(car.heading))
	body.global_position = WorldOrigin.to_scene(car.pos + f * 14.0, 0.1)
	if not check(await wait_until(func() -> bool: return car.speed < 0.3, 60 * 12), "the car stops"):
		return false
	body.global_position = WorldOrigin.to_scene(car.pos + f * (life.population.traffic.kinds[car.kind].half_length + 1.0), 0.1)
	if not check(await wait_until(func() -> bool: return jack.vehicle != null, 60 * 3), "it can be taken"):
		return false
	var taken := jack.vehicle
	assert_true(driving.enter(driving.nearest_vehicle()), "getting in starts")
	assert_true(await wait_until(func() -> bool: return jack.reaction() == Carjack.REACTION_FIGHT, 60 * 8), "he fights back")
	assert_true(await wait_until(func() -> bool: return driving.boarding != null and driving.boarding.paused, 60 * 8), "the boarding waits for the fight")
	# Keep throwing punches (HIT) every frame until the duel is won (player_punch() is a no-op
	# while the last one is still landing, so holding it down is safe).
	jack.consume_hit = func() -> bool: return true
	assert_true(await wait_until(func() -> bool: return driving.mode() == &"driving", 60 * 30), "punching the driver down wins the car")
	assert_true(driving.vehicle == taken, "in the car he fought over")
	return true


func test_walking_away_from_a_stopped_car_lets_it_drive_on() -> bool:
	if not await _start():
		return false
	var jack := Carjacking.make(life, driving)
	jack.set_forced_reaction(&"run")  # deterministic: the reaction roll has its own tests
	world.add_child(jack)
	await wait_physics_frames(60 * 4)
	var car := _car_ahead()
	if not check(car != null, "a car is driving near the player"):
		return false
	var f := Vector2(-sin(car.heading), -cos(car.heading))
	body.global_position = WorldOrigin.to_scene(car.pos + f * 14.0, 0.1)
	if not check(await wait_until(func() -> bool: return car.speed < 0.3, 60 * 12), "the car stops"):
		return false
	body.global_position = WorldOrigin.to_scene(car.pos + f * (life.population.traffic.kinds[car.kind].half_length + 1.0), 0.1)
	if not check(await wait_until(func() -> bool: return jack.vehicle != null, 60 * 3), "swapped while stopped"):
		return false
	var id := jack.agent_id
	# Off the road, 20 m to the side.
	body.global_position += Vector3(f.y, 0, -f.x) * 20.0
	assert_true(await wait_until(func() -> bool: return jack.vehicle == null, 60 * 3), "the swap is undone")
	assert_false(life.taken.has(id), "the traffic car is the AI's again")
	await wait_physics_frames(60 * 4)
	assert_true(life.views[id].visible, "and drawn again")
	assert_eq(int(jack.stats["undone"]), 1, "undone once")
	return true


## --- Taking over MOVING traffic with the ACTION button (G-300) -----------------------------

## The nearest active traffic agent of a group going faster than `min_speed`, or null.
func _moving(group: StringName, min_speed: float) -> AgentSystem.Agent:
	var traffic := life.population.traffic
	var best: AgentSystem.Agent = null
	var best_d := INF
	var focus := life.focus_world()
	for a in traffic.agents:
		if not a.active or traffic.kinds[a.kind].group != group or a.speed < min_speed:
			continue
		var d := a.pos.distance_to(focus)
		if d < best_d:
			best_d = d
			best = a
	return best


## Keep the player standing beside the vehicle of agent `id`, on its right (the driver's side;
## `side` -1: its left, the kerb side), until `done`.
func _walk_with(id: int, done: Callable, frames: int, side: float = 1.0) -> bool:
	var traffic := life.population.traffic
	var follow := func() -> bool:
		var a := traffic.agents[id]
		var k := traffic.kinds[a.kind]
		var right := Vector2(cos(a.heading), -sin(a.heading))
		var p := a.pos + right * side * (k.half_width + 0.9)
		body.global_position = WorldOrigin.to_scene(p, a.y + 0.1)
		return bool(done.call())
	return await wait_until(follow, frames)


## Take over a moving vehicle of `group` end to end through an ActionContext, the way the touch
## button does. Returns the taken Vehicle or null (a failed check).
func _take_over_moving(group: StringName, jack: Carjacking) -> Vehicle:
	var ctx := ActionContext.new()
	ctx.add_source(jack.offer)
	var found := await wait_until(func() -> bool: return _moving(group, 3.0) != null, 60 * 40)
	if not check(found, "a moving %s is on the streets" % group):
		return null
	var agent := _moving(group, 3.0)
	var id := agent.id
	var speed_at_offer := [0.0]
	var offered := await _walk_with(id, func() -> bool:
		speed_at_offer[0] = life.population.traffic.agents[id].speed
		return ctx.label() == "TAKE OVER", 60 * 6)
	if not check(offered, "TAKE OVER is offered beside the moving %s" % group):
		return null
	assert_true(float(speed_at_offer[0]) >= Carjack.MAX_SPEED, "it was moving (%.1f m/s)" % float(speed_at_offer[0]))
	assert_true(jack.vehicle == null, "nothing is swapped before the press")
	assert_true(ctx.trigger(), "the button runs it")
	if not check(await _walk_with(id, func() -> bool: return jack.vehicle != null, 60 * 2), "the vehicle is swapped in at the next step"):
		return null
	assert_eq(jack.agent_id, id, "the one that was offered")
	assert_eq(driving.mode(), &"boarding", "the boarding with the pull starts")
	assert_true(driving.boarding.phase() != &"done", "walking to the door")
	return jack.vehicle


func _ride_off(jack: Carjacking, taken: Vehicle, crimes: Array[StringName]) -> void:
	var id := jack.agent_id
	var ok := await wait_until(func() -> bool: return driving.mode() == &"driving", 60 * 15)
	assert_true(ok, "the player ends up at the wheel")
	await wait_physics_frames(6)  # the next AI step hands the vehicle over
	var crash := "" if driving.last_crash == null else "%s %.0f km/h" % [driving.last_crash.type, driving.last_crash.impact_kmh]
	assert_true(driving.last_crash == null, "no crash on the way in (%s)" % crash)
	assert_eq(crimes.size(), 1, "pulling the driver out is a crime, once")
	# G-1460 (changed on purpose): the player gets in while the thrown driver is still down; he runs
	# off once he is up (before, he had to stand up with his hands up before the climb-in went on).
	assert_true(jack.fleeing_count() == 1 or jack.reaction() != &"", "the driver is out of the vehicle (%s)" % [jack.pull_log])
	assert_true(await wait_until(func() -> bool: return jack.fleeing_count() == 1, 60 * 8), "and runs off once he is up (%s)" % [jack.pull_log])
	assert_true(jack.last_pull_side > 0.0, "pulled out on the player's side, not the far side (%.2f)" % jack.last_pull_side)
	assert_true(driving.vehicle == taken, "the player drives the taken vehicle")
	assert_true(taken.is_driven(), "driven")
	assert_eq(int(jack.stats["taken"]), 1, "taken")
	assert_false(life.taken.has(id), "its agent is back in the pool")
	assert_true(taken.is_in_group(Vehicle.GROUP), "an ordinary vehicle of the game")
	# Every change to the agents came between the AI's steps (G-364: the pull's scare did not).
	assert_eq(int(life.stats.get("off_step_changes", 0)), 0, "no agent changed while the AI step may run")


func test_take_over_a_moving_car_from_the_action_button() -> bool:
	if not await _start():
		return false
	var jack := Carjacking.make(life, driving)
	jack.set_forced_reaction(&"run")  # deterministic: the reaction roll has its own tests
	world.add_child(jack)
	var crimes: Array[StringName] = []
	jack.carjacked.connect(func(look: StringName, _at: Vector2) -> void: crimes.append(look))
	var taken := await _take_over_moving(&"car", jack)
	if taken == null:
		return false
	await _ride_off(jack, taken, crimes)
	# Bookkeeping: the traffic pool never reclaims the player's vehicle.
	await wait_physics_frames(60 * 20)
	assert_true(is_instance_valid(taken) and taken.is_inside_tree(), "still there after twenty seconds of traffic")
	assert_true(jack.stolen.has(taken), "listed as stolen")
	assert_false(life.taken.has(jack.agent_id), "not held by the swap any more")
	assert_true(driving.vehicle == taken, "still the player's")
	assert_true(jack.offer() == null, "no TAKE OVER while driving")
	return true


func test_take_over_a_moving_bike_from_the_action_button() -> bool:
	if not await _start():
		return false
	var jack := Carjacking.make(life, driving)
	jack.set_forced_reaction(&"run")  # deterministic: the reaction roll has its own tests
	world.add_child(jack)
	var crimes: Array[StringName] = []
	jack.carjacked.connect(func(look: StringName, _at: Vector2) -> void: crimes.append(look))
	var taken := await _take_over_moving(&"bike", jack)
	if taken == null:
		return false
	assert_true(taken.type.entry.door == "none", "a bike has no door to open")
	await _ride_off(jack, taken, crimes)
	_pulled_on_the_clip(jack, "the rider")
	return true


## G-1460: an auto's driver is dragged off his bench on the same clip, out of the side the player
## stands (an auto has no door), and the player takes the bench while he is down.
func test_take_over_a_moving_auto_pulls_the_driver_off_the_bench() -> bool:
	if not await _start():
		return false
	var jack := Carjacking.make(life, driving)
	jack.set_forced_reaction(&"run")
	world.add_child(jack)
	var crimes: Array[StringName] = []
	jack.carjacked.connect(func(look: StringName, _at: Vector2) -> void: crimes.append(look))
	var taken := await _take_over_moving(&"auto", jack)
	if taken == null:
		return false
	await _ride_off(jack, taken, crimes)
	_pulled_on_the_clip(jack, "the auto driver")
	return true


## The beats of a pull on the clip, or the fallback when the clip was not ready by the grab.
func _pulled_on_the_clip(jack: Carjacking, who: String) -> void:
	if jack.pull_log.has(&"no_clip"):
		return
	for beat: StringName in [&"grab", &"clip", &"landed", &"down", &"rising", &"up"]:
		assert_true(jack.pull_log.has(beat), "%s went through %s (%s)" % [who, beat, jack.pull_log])


func test_a_taken_vehicle_left_far_behind_is_freed() -> bool:
	if not await _start():
		return false
	var jack := Carjacking.make(life, driving)
	jack.set_forced_reaction(&"run")  # deterministic: the reaction roll has its own tests
	world.add_child(jack)
	var crimes: Array[StringName] = []
	jack.carjacked.connect(func(look: StringName, _at: Vector2) -> void: crimes.append(look))
	var taken := await _take_over_moving(&"car", jack)
	if taken == null:
		return false
	await _ride_off(jack, taken, crimes)
	assert_true(driving.exit(), "stopped, so the player gets out")
	assert_true(await wait_until(func() -> bool: return driving.mode() == &"foot", 60 * 10), "back on foot")
	await wait_physics_frames(60)
	assert_true(is_instance_valid(taken), "parked beside the player, kept")
	# The streets centre on a point far away (the world itself keeps streaming round the player).
	var far := Node3D.new()
	world.add_child(far)
	far.global_position = taken.global_position + Vector3(Carjacking.FORGET + 60.0, 0, 0)
	life.focus_node = far
	assert_true(await wait_until(func() -> bool: return not is_instance_valid(taken), 60 * 5), "left far behind, it is freed")
	assert_eq(jack.stolen.size(), 0, "and forgotten")
	return true


## G-615 changed this on purpose (the owner, 27 Nov: "Either I'm a passenger or I steal the bus and
## drive it"): a standing or crawling bus is offered from its driver's side (the next test). Never
## from the kerb side (that door is the passengers' BOARD) and never a bus going faster than
## `Carjack.BUS_MAX_TAKE_SPEED`.
func test_no_take_over_for_a_bus_or_a_vehicle_in_use() -> bool:
	if not await _start():
		return false
	var jack := Carjacking.make(life, driving)
	jack.set_forced_reaction(&"run")  # deterministic: the reaction roll has its own tests
	world.add_child(jack)
	var found := await wait_until(func() -> bool: return _moving(&"bus", 0.0) != null, 60 * 40)
	if not check(found, "a bus is on the streets"):
		return false
	var bus := _moving(&"bus", 0.0)
	var id := bus.id
	# Standing right beside a bus on its kerb side, even a stopped one: never offered, never swapped.
	var offered_kerb := [false]
	await _walk_with(id, func() -> bool:
		offered_kerb[0] = bool(offered_kerb[0]) or jack.offer() != null
		return false, 60 * 5, -1.0)
	assert_false(bool(offered_kerb[0]), "no TAKE OVER beside a bus on the kerb side")
	assert_true(jack.vehicle == null, "no swap for a bus")
	assert_false(life.taken.has(id), "the bus stays the AI's")
	# On the driver's side, only while it stands or crawls. A bus that stands there is swapped in
	# at once, as any standing vehicle in reach is (its TAKE OVER then just gets in), so the speed
	# gate is walked beside a bus that is moving (merge of 7 Dec 2026: with the main road's longer
	# green, G-1440, the nearest bus was often waiting at a red light, and was rightly swapped).
	var moving_found := await wait_until(func() -> bool: return _moving(&"bus", Carjack.BUS_MAX_TAKE_SPEED + 1.0) != null, 60 * 40)
	if not check(moving_found, "a moving bus is on the streets"):
		return false
	var moving_id := _moving(&"bus", Carjack.BUS_MAX_TAKE_SPEED + 1.0).id
	var fast_offer := [false]
	# The bus's speed on the last frame before a swap (a swap holds the agent, which then reads 0).
	var speed_before := [INF]
	var swapped_at := [-1.0]
	await _walk_with(moving_id, func() -> bool:
		var speed := life.population.traffic.agents[moving_id].speed
		if jack.vehicle != null:
			if float(swapped_at[0]) < 0.0:
				swapped_at[0] = float(speed_before[0])
		else:
			speed_before[0] = speed
			if speed >= Carjack.BUS_MAX_TAKE_SPEED + 0.5 and jack.offer() != null:
				fast_offer[0] = true
		return false, 60 * 5)
	assert_false(bool(fast_offer[0]), "no TAKE OVER beside a bus going faster than %.0f m/s" % Carjack.BUS_MAX_TAKE_SPEED)
	# Nothing is swapped without a press unless the bus came to a stand beside the player.
	assert_true(jack.vehicle == null or float(swapped_at[0]) < Carjack.MAX_SPEED + 0.5, "nothing swapped without a press while the bus moved (swapped at %.1f m/s)" % float(swapped_at[0]))
	return true


## Steal a bus (G-615): a bus stops in front of the player; from its driver's side ACTION reads
## TAKE OVER; the driver is pulled out, the passengers get off and run, it is a crime with more
## heat than a car, and the player drives the bus a few hundred metres along the streets.
func test_steal_a_standing_bus_passengers_run_and_drive_it_away() -> bool:
	if not await _start():
		return false
	var jack := Carjacking.make(life, driving)
	jack.set_forced_reaction(&"run")  # deterministic: the reaction roll has its own tests
	var wanted := Wanted.new()
	jack.wanted = wanted
	var crimes: Array[String] = []
	wanted.raised.connect(func(_stars: int, crime: String) -> void: crimes.append(crime))
	var taken_signal: Array[int] = []
	jack.bus_taken.connect(func(agent: int, ran: int) -> void: taken_signal.append_array([agent, ran]))
	# G-720 (owner, 28 Nov 2026): the theft goes to the police's rule as in the game; recorded here.
	var thefts: Array[Array] = []
	jack.report_theft = func(crime: String, at: Vector2, passengers: int) -> StringName:
		thefts.append([crime, at, passengers])
		return Wanted.theft_outcome(crime, wanted.stars, false, false, passengers)
	world.add_child(jack)
	var ctx := ActionContext.new()
	ctx.add_source(jack.offer)
	var found := await wait_until(func() -> bool: return _moving(&"bus", 2.0) != null, 60 * 60)
	if not check(found, "a bus is driving on the streets"):
		return false
	var bus := _moving(&"bus", 2.0)
	var id := bus.id
	# Step into its lane 18 m ahead: it stops for the player.
	var f := Vector2(-sin(bus.heading), -cos(bus.heading))
	body.global_position = WorldOrigin.to_scene(bus.pos + f * 18.0, 0.1)
	if not check(await wait_until(func() -> bool: return life.population.traffic.agents[id].speed < 0.5, 60 * 15), "the bus stops in front of the player (%.1f m/s)" % life.population.traffic.agents[id].speed):
		return false
	var offered := await _walk_with(id, func() -> bool: return ctx.label() == Tr.t("act.take_over"), 60 * 4)
	if not check(offered, "TAKE OVER is offered on the driver's side of the standing bus (%s)" % ctx.label()):
		return false
	assert_true(ctx.trigger(), "the button runs it")
	if not check(await _walk_with(id, func() -> bool: return jack.vehicle != null, 60 * 2), "the bus is swapped in at the next step"):
		return false
	var taken := jack.vehicle
	assert_eq(taken.type.kind, &"bus", "a drivable bus")
	# G-860: no `TransitLayer` runs here, so the AI bus never had a destination board up; the taken
	# bus still gets one (OUT OF SERVICE), never a blank board on the street.
	assert_true(taken.route_sign != null and taken.route_sign.visible, "the taken bus shows a board")
	assert_eq(taken.route_sign.destination_text(), RouteSign.compose(Tr.raw("transit.out_of_service", "en"), Tr.raw("transit.out_of_service", "ta")), "OUT OF SERVICE, Tamil above English")
	assert_eq(driving.mode(), &"boarding", "the boarding with the pull starts")
	var ok := await wait_until(func() -> bool: return driving.mode() == &"driving", 60 * 20)
	if not check(ok, "the player ends up at the bus's wheel (%s)" % driving.mode()):
		return false
	await wait_physics_frames(6)
	assert_eq(int(jack.stats["buses"]), 1, "a bus taken")
	assert_eq(taken_signal.size(), 2, "bus_taken told the transit layer once")
	var ran := int(jack.stats["passengers"])
	assert_true(ran >= 2 and ran <= Carjack.BUS_PASSENGERS_MAX, "passengers got off and ran (%d)" % ran)
	# The driver is dragged out through the door and thrown down (11 Dec 2026, as from a car): he gets
	# up and runs a few seconds after the player sits, the passengers at once.
	await wait_until(func() -> bool: return jack.fleeing_count() >= 1 + ran, 60 * 8)
	assert_true(jack.fleeing_count() >= 1 + ran, "the driver and the passengers are running off (%d)" % jack.fleeing_count())
	# G-720 changed this on purpose: it was "wanted at once"; now no police saw it, so the passengers who
	# ran are witnesses and the star waits for their report (PoliceWiring, test_police_wiring.gd).
	assert_eq(thefts.size(), 1, "the theft was reported once (%s)" % [thefts])
	if not thefts.is_empty():
		assert_eq(str(thefts[0][0]), "busHijack", "the crime is a bus hijack")
		assert_eq(int(thefts[0][2]), ran, "with the passengers who ran")
	assert_eq(Wanted.theft_outcome("busHijack", 0, false, false, ran), &"later", "they are witnesses: a report later")
	assert_true(crimes.is_empty() and wanted.stars == 0, "no star right after the takeover with no police in sight (%d)" % wanted.stars)
	assert_true(float(Wanted.CRIMES["busHijack"]["points"]) > float(Wanted.CRIMES["carjacking"]["points"]), "a little more than a carjacking")
	assert_true(driving.vehicle == taken and taken.is_driven(), "the player drives the bus")
	# Drive it away along the streets the traffic uses: a few hundred metres.
	var path := _road_path(WorldOrigin.to_world(taken.global_position), taken.yaw(), 420.0)
	if not check(path.size() > 10, "a street ahead to drive (%d points)" % path.size()):
		return false
	var start := WorldOrigin.to_world(taken.global_position)
	var progress := await _drive_path(taken, path, 320.0, 60 * 120)
	driving.gas = false
	driving.brake = true
	await wait_physics_frames(60 * 3)
	driving.brake = false
	var gone := WorldOrigin.to_world(taken.global_position).distance_to(start)
	assert_true(progress >= 300.0, "drove the bus %.0f m along the street (%.0f m from where it was taken)" % [progress, gone])
	assert_true(gone > 150.0, "and it is far from where it was taken (%.0f m)" % gone)
	assert_true(driving.vehicle == taken, "still at the wheel")
	return true


## Points every 5 m along the drive graph from `at` heading `yaw`: the edge under it that runs
## that way, then the straightest way on at each junction, `metres` long, on the left lane.
func _road_path(at: Vector2, yaw: float, metres: float) -> PackedVector2Array:
	var g := life.population.area.drive
	var forward := Vector2(-sin(yaw), -cos(yaw))
	var edge := -1
	var best := INF
	for e in g.edge_count():
		if g.edge_dir[e].dot(forward) < 0.7:
			continue
		var a := g.node_pos[g.edge_from[e]]
		var t := clampf((at - a).dot(g.edge_dir[e]), 0.0, g.edge_length[e])
		var d := (a + g.edge_dir[e] * t).distance_to(at)
		if d < best:
			best = d
			edge = e
	var out := PackedVector2Array()
	if edge < 0 or best > 8.0:
		return out
	var a0 := g.node_pos[g.edge_from[edge]]
	var along := clampf((at - a0).dot(g.edge_dir[edge]), 0.0, g.edge_length[edge])
	var run := 0.0
	var guard := 0
	while run < metres and guard < 200:
		guard += 1
		var lane := 0.0 if g.edge_oneway[edge] != 0 else minf(1.8, g.edge_width[edge] * 0.25)
		while along < g.edge_length[edge] and run < metres:
			out.append(g.point_on(edge, along, lane))
			along += 5.0
			run += 5.0
		along -= g.edge_length[edge]
		# The straightest way on (never back the way it came unless it is a dead end).
		var nxt := -1
		var turn := INF
		for e in g.node_out[g.edge_to[edge]]:
			if g.edge_to[e] == g.edge_from[edge]:
				continue
			var tt := absf(g.edge_dir[edge].angle_to(g.edge_dir[e]))
			if tt < turn:
				turn = tt
				nxt = e
		if nxt < 0:
			break
		edge = nxt
	return out


## Drives `v` (the player's, through Driving) along `path`, steering at a point 15 m ahead,
## about 25 km/h, slower in turns; until `metres` of the path are behind it or `frames` pass.
## Returns the metres of the path driven.
func _drive_path(v: Vehicle, path: PackedVector2Array, metres: float, frames: int) -> float:
	var done := 0.0
	for frame in frames:
		var here := WorldOrigin.to_world(v.global_position)
		var k := 0
		var bd := INF
		for i in path.size():
			var d := path[i].distance_squared_to(here)
			if d < bd:
				bd = d
				k = i
		done = maxf(done, float(k) * 5.0)
		if done >= metres or k >= path.size() - 3:
			break
		var target := path[mini(path.size() - 1, k + 3)]
		var want := atan2(-(target.x - here.x), -(target.y - here.y))
		var err := wrapf(want - v.yaw(), -PI, PI)
		var speed := v.forward_speed()
		var limit := 7.0 if absf(err) < 0.25 else 4.0
		driving.gas = speed < limit
		driving.brake = speed > limit + 2.0
		# Steer +1 is to the right (`RaycastVehicle`: wheel angle = -steer x lock).
		driving.steer = clampf(-err * 2.5, -1.0, 1.0)
		await tree.physics_frame
	driving.steer = 0.0
	return done


func test_take_over_is_refused_while_boarding_or_driving() -> bool:
	if not await _start():
		return false
	var jack := Carjacking.make(life, driving)
	jack.set_forced_reaction(&"run")  # deterministic: the reaction roll has its own tests
	world.add_child(jack)
	var taken := await _take_over_moving(&"car", jack)
	if taken == null:
		return false
	assert_true(jack.offer() == null or driving.mode() != &"foot", "no offer while boarding")
	assert_eq(driving.mode(), &"boarding", "boarding")
	jack.request(0)
	await wait_physics_frames(4)
	assert_eq(int(jack.stats["swapped"]), 1, "a second request during boarding swaps nothing")
	return true


func test_traffic_drivers_are_never_children() -> bool:
	if not await _start():
		return false
	var minors: Dictionary[String, bool] = {}
	for e: Dictionary in PeopleManifest.open(PeoplePool.MANIFEST).entries:
		minors[str(e["id"])] = CastPicker.is_minor(e)
	for kind: StringName in [&"car", &"auto", &"bike", &"bus"]:
		for id in range(life.traffic_pool):
			var who := life.cast.driver(kind, id)
			if who != "":
				assert_false(minors.get(who, true), "the %s driver %s is an adult" % [kind, who])
	return true


## A new AI area (the player moved 500 m or jumped) is adopted on the AI thread with the next step,
## not on the main thread (G-344): the frame that picks it up does almost no work, traffic keeps
## stepping and the signal heads follow the new area.
func test_a_new_area_is_adopted_off_the_main_thread() -> bool:
	if not await _start():
		return false
	await wait_physics_frames(60 * 2)
	var old_area := life.population.area
	var start: Vector2 = world.spawn["point"]
	var far := start + Vector2(AiArea.REBUILD + 150.0, 0.0)
	body.global_position = WorldOrigin.to_scene(far, 0.1)
	if not check(await world.wait_ready_around(far, -1.0, MAX_FRAMES), "the new streets load"):
		return false
	var worst_sync := 0
	var saw_adopting := [false]
	var adopted := func() -> bool:
		worst_sync = maxi(worst_sync, int(life.stats["sync"]))
		if life._adopting != null:
			saw_adopting[0] = true
		return life.population.area != old_area and life._adopting == null
	assert_true(await wait_until(adopted, 60 * 60), "the area round the new place is adopted")
	assert_true(saw_adopting[0], "by a step on the AI thread")
	assert_true(life.population.area.centre.distance_to(far) < AiArea.REBUILD, "centred near the player")
	assert_true(worst_sync < 30000, "no main-thread frame paid for it (worst sync %d µs)" % worst_sync)
	var steps := int(life.stats["steps"])
	await wait_physics_frames(30)
	assert_true(int(life.stats["steps"]) > steps, "the AI keeps stepping")
	return true


func test_pressing_take_over_on_something_out_of_reach_says_so() -> bool:
	if not await _start():
		return false
	var jack := Carjacking.make(life, driving)
	jack.set_forced_reaction(&"run")  # deterministic: the reaction roll has its own tests
	world.add_child(jack)
	var toasts: Array[String] = []
	driving.toast.connect(func(text: String) -> void: toasts.append(text))
	var found := await wait_until(func() -> bool: return _moving(&"bike", 3.0) != null, 60 * 40)
	if not check(found, "a moving bike is on the streets"):
		return false
	var id := _moving(&"bike", 3.0).id
	body.global_position = WorldOrigin.to_scene(life.population.traffic.agents[id].pos + Vector2(60, 0), 0.1)
	jack.request(id)
	await wait_physics_frames(6)
	assert_true(toasts.has("Too far to take over"), "told it is out of reach (%s)" % [toasts])
	assert_true(jack.vehicle == null, "nothing swapped in")
	return true


## --- Stealing from traffic through the police's theft rule (G-720) ------------------------
## Owner, 29 Nov 2026: "a police star appears at once every time I steal a car". The carjacking is
## wired to a real `PoliceWiring` the way `CombatWiring.prepare` does it (one `Wanted`,
## `report_theft`), and the police are stepped every physics frame with the player as the combat
## step does, so the whole path from the driver being pulled out to the star is the game's. The
## rule (G-720): a star at once only when a police unit sees it; a bystander's report after
## `Wanted.WITNESS_REPORT_AFTER` while the player stays near; nothing when nobody saw it. Bystanders
## are set (as in `test_combat_play`) so the test does not depend on who walks by.

## Steps the police each physics frame with the player's state; keeps `officer` (when set) in
## sight of the player, 6 m off (out of arrest reach).
class TheftPolice:
	extends Node
	var police: PoliceWiring
	var driving: Driving
	var officer: Combat.Enemy = null

	func _physics_process(dt: float) -> void:
		var v := driving.vehicle if driving.mode() == &"driving" else null
		var at := WorldOrigin.to_world(v.global_position if v != null else driving.rider.position())
		if officer != null:
			officer.x = at.x + 6.0
			officer.z = at.y
		police.step(dt, {"x": at.x, "z": at.y, "speed": 0.0, "vx": 0.0, "vz": 0.0, "on_foot": driving.mode() == &"foot",
			"vehicle_id": String(v.id) if v != null else "", "vehicle_kind": String(v.type.kind) if v != null else "",
			"half_length": v.type.spec.half_extents.z if v != null else 0.0, "impact": 0.0, "allowed_kinds": []})


## Take a moving car with the police watching as `seen_by` says ("police", "bystander" or ""), then
## stay at the scene WITNESS_REPORT_AFTER + 3 s. Returns {ok, stars_at_pull, raised: [seconds after
## the pull], crimes (what each rise was for), shouts, stars, pending} or {ok: false}.
func _carjack_watched(seen_by: String) -> Dictionary:
	if not await _start():
		return {"ok": false}
	var police := PoliceWiring.make(Combat.new(CombatWorld.new()))
	police.load_models = false
	world.add_child(police)
	police.bystanders_see = func(_at: Vector2) -> bool: return seen_by == "bystander"
	var jack := Carjacking.make(life, driving)
	jack.set_forced_reaction(&"run")  # deterministic: the reaction roll has its own tests
	jack.wanted = police.wanted
	jack.report_theft = police.report_theft
	world.add_child(jack)
	var stepper := TheftPolice.new()
	stepper.police = police
	stepper.driving = driving
	world.add_child(stepper)
	if seen_by == "police":
		var o := Combat.Enemy.new()
		o.id = 900
		o.group = Wanted.POLICE_GROUP + "test"
		police.combat.enemies.append(o)
		stepper.officer = o
	var frames := [0]
	var pulled_at := [-1]
	var stars_at_pull := [-1]
	var raised: Array[float] = []
	var crimes: Array = []
	var shouts: Array[float] = []
	var count := func() -> void: frames[0] = int(frames[0]) + 1
	tree.physics_frame.connect(count)
	# Connected after the carjacking's own handler: this sees the level just after the report.
	driving.boarding_event.connect(func(v: Vehicle, ev: StringName) -> void:
		if ev == &"pulled" and v == jack.vehicle:
			pulled_at[0] = frames[0]
			stars_at_pull[0] = police.wanted.stars)
	# Frame numbers (the carjacking's report runs before the pull handler above sees the pull).
	police.wanted.raised.connect(func(_s: int, c: String) -> void:
		raised.append(float(frames[0]))
		crimes.append(c))
	police.witness_shouted.connect(func(_c: String, _at: Vector2, s: float) -> void: shouts.append(s))
	var taken := await _take_over_moving(&"car", jack)
	if taken == null:
		tree.physics_frame.disconnect(count)
		return {"ok": false}
	if not check(await wait_until(func() -> bool: return driving.mode() == &"driving", 60 * 15), "the player ends up at the wheel"):
		tree.physics_frame.disconnect(count)
		return {"ok": false}
	driving.handbrake = true
	await wait_game_seconds(Wanted.WITNESS_REPORT_AFTER + 3.0)
	tree.physics_frame.disconnect(count)
	if not check(int(pulled_at[0]) >= 0, "the driver was pulled out"):
		return {"ok": false}
	# Seconds after the pull.
	var after: Array[float] = []
	for f in raised:
		after.append((f - float(pulled_at[0])) / 60.0)
	return {"ok": true, "stars_at_pull": stars_at_pull[0], "raised": after, "shouts": shouts, "stars": police.wanted.stars,
		"pending": police.witness_reports.size(), "crimes": crimes}


func test_a_carjacking_nobody_saw_is_no_star() -> bool:
	var r := await _carjack_watched("")
	if not bool(r["ok"]):
		return false
	assert_eq(int(r["stars_at_pull"]), 0, "no star when the driver is pulled out")
	assert_eq(int(r["stars"]), 0, "and none %.0f s later" % (Wanted.WITNESS_REPORT_AFTER + 3.0))
	assert_eq((r["raised"] as Array).size(), 0, "the level never rose (%s)" % [r["raised"]])
	assert_eq((r["shouts"] as Array).size(), 0, "nobody shouted")
	assert_eq(int(r["pending"]), 0, "no witness report on its way")
	return true


func test_a_carjacking_the_police_see_is_a_star_at_once() -> bool:
	var r := await _carjack_watched("police")
	if not bool(r["ok"]):
		return false
	assert_eq(int(r["stars_at_pull"]), 1, "one star the moment the driver is pulled out")
	var raised: Array = r["raised"]
	assert_true(not raised.is_empty() and absf(float(raised[0])) < 0.5 / 60.0, "raised in the pull's own step (%s s after)" % [raised])
	assert_eq(r["crimes"], ["carjacking"], "for the carjacking")
	assert_eq((r["shouts"] as Array).size(), 0, "no witness delay when the police saw it")
	return true


func test_a_carjacking_only_a_bystander_saw_is_a_star_after_the_witness_delay() -> bool:
	var r := await _carjack_watched("bystander")
	if not bool(r["ok"]):
		return false
	assert_eq(int(r["stars_at_pull"]), 0, "no star when the driver is pulled out")
	var shouts: Array = r["shouts"]
	assert_true(shouts.size() == 1 and float(shouts[0]) == Wanted.WITNESS_REPORT_AFTER, "the bystander shouted once (%s)" % [shouts])
	var raised: Array = r["raised"]
	assert_eq(raised.size(), 1, "one rise (%s)" % [raised])
	if not raised.is_empty():
		assert_near(float(raised[0]), Wanted.WITNESS_REPORT_AFTER, 0.1, "the star came with the witness's call, %.0f s after the pull" % Wanted.WITNESS_REPORT_AFTER)
	assert_eq(int(r["stars"]), 1, "one star, the player having stayed at the scene")
	assert_eq(r["crimes"], ["carjacking"], "for the carjacking")
	return true
