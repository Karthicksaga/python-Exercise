extends TestCase
## Driving the Kurinji Hill ghat road (G-890, G-892): the hill's colliders from the Blender model,
## vehicles from the catalogue (the same ray-cast bodies the player drives) steered by a test driver
## along the left lane. A car and a bus climb the whole road through all 14 hairpins; a two-wheeler
## and an auto climb the steepest kilometre; a car and a bus come down it under control. The surface
## must carry them at the road's height the whole way. Waits in game time.

const DT := 1.0 / 60.0

var hill: HillData
var holder: Node3D
var view: HillView
var _steps: int = 8
var _ticks: int = 60


## The climbs are long (a car takes about 8 game minutes to the top): game time runs this many times
## faster than the clock. `Engine.time_scale` alone would stretch every step to 8/60 s (a coarser
## simulation, not the game's), so the tick rate rises by the same factor: each step stays 1/60 s.
const SPEED_UP := 8


func before_each() -> void:
	_steps = Engine.max_physics_steps_per_frame
	_ticks = Engine.physics_ticks_per_second
	Engine.time_scale = float(SPEED_UP)
	Engine.physics_ticks_per_second = _ticks * SPEED_UP
	Engine.max_physics_steps_per_frame = _steps * SPEED_UP
	hill = HillData.load_file()
	(tree.root.get_node("/root/WorldOrigin") as Node).call("recentre", hill.origin.x, hill.origin.y)
	holder = Node3D.new()
	root.add_child(holder)
	HandlingRig.ground(holder, 2500.0)
	view = HillView.make(hill)
	holder.add_child(view)


func _finish() -> bool:
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = _ticks
	Engine.max_physics_steps_per_frame = _steps
	holder.queue_free()
	(tree.root.get_node("/root/WorldOrigin") as Node).call("recentre", 0.0, 0.0)
	return true


func _ready_hill() -> bool:
	if not await wait_until(func() -> bool: return view.is_solid(), 60 * 120 * SPEED_UP):
		return false
	# Each step is 1/60 s of game time: say so, or a slip here would make every drive coarser.
	return check(is_equal_approx(view.get_physics_process_delta_time(), DT), "physics steps of 1/60 s")


func test_the_hill_loads_with_its_colliders_trees_and_plates() -> bool:
	assert_true(await _ready_hill(), "the model loads and every collider is added")
	assert_true(view.collider_count() > 20, "in pieces (%d)" % view.collider_count())
	assert_eq(view.plate_texts().size(), 17, "14 hairpin plates, the foot board, the falls' and the view point's")
	assert_true(view.plate_texts()[0].contains("1/14"), "the first plate says 1/14 (%s)" % view.plate_texts()[0])
	# The slopes are planted from the city's tree kit: many species, undergrowth, trees on the ground.
	assert_true(await wait_until(func() -> bool: return view.is_planted(), 60 * 60 * SPEED_UP), "the trees are planted")
	var kinds: Dictionary[StringName, int] = {}
	var under := 0
	for t in view.tree_spots:
		kinds[t.species] = kinds.get(t.species, 0) + 1
		if TreeSpecies.is_understory(t.species):
			under += 1
	assert_true(kinds.size() >= 10, "ten or more of the kit's species (%s)" % [kinds.keys()])
	assert_true(under > 1000, "undergrowth round the trees (%d)" % under)
	assert_true(view.find_children("Trees", "TreeBatch", true, false).size() > 20, "in tree batches by block")
	# The road is drawn with the city's ground material (asphalt, paint).
	var road := view.find_child("road", true, false) as MeshInstance3D
	assert_true(road != null and road.get_surface_override_material(0) is ShaderMaterial, "the road wears the city's ground")
	# The road surface stands where the data says, all the way up.
	var space := view.get_world_3d().direct_space_state
	var worst := 0.0
	var s := 50.0
	while s < hill.length():
		var p := view.global_transform * hill.point_at(s)
		var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, 6, 0), p - Vector3(0, 6, 0), PhysicsLayers.WORLD)
		var hit := space.intersect_ray(q)
		if check(not hit.is_empty(), "solid road at %.0f m" % s):
			worst = maxf(worst, absf((hit["position"] as Vector3).y - p.y))
		s += 25.0
	assert_true(worst < 0.25, "the solid road is at the data's height (worst %.2f m)" % worst)
	return _finish()


func test_thendral_falls_has_its_bay_pool_water_and_mist() -> bool:
	assert_true(await _ready_hill(), "the hill loads")
	assert_true(hill.has_falls, "the data file has the falls")
	var space := view.get_world_3d().direct_space_state
	# The bay is paved and solid at its height; the pool's floor is under the water.
	var bay := view.global_transform * Vector3(hill.falls_board.x - 4.0, hill.falls_floor_y, hill.falls_board.z - 6.0)
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(bay + Vector3(0, 5, 0), bay - Vector3(0, 5, 0), PhysicsLayers.WORLD))
	if check(not hit.is_empty(), "solid bay"):
		assert_true(absf((hit["position"] as Vector3).y - bay.y) < 0.3, "the bay at its paving (%.2f vs %.2f)" % [(hit["position"] as Vector3).y, bay.y])
	var pool := view.global_transform * Vector3(hill.falls_pool.x, hill.falls_water_y, hill.falls_pool.y)
	hit = space.intersect_ray(PhysicsRayQueryParameters3D.create(pool + Vector3(0, 5, 0), pool - Vector3(0, 5, 0), PhysicsLayers.WORLD))
	if check(not hit.is_empty(), "a pool floor"):
		assert_true((hit["position"] as Vector3).y < pool.y - 0.5, "the water is wadeable but deep enough to look like a pool")
	# The water: the pool wears the city's water shader, the falls their own moving water.
	var pool_mesh := view.find_child("falls_pool", true, false) as MeshInstance3D
	var sheet := view.find_child("falls_sheet", true, false) as MeshInstance3D
	assert_true(pool_mesh != null and (pool_mesh.get_surface_override_material(0) as ShaderMaterial).shader == HillView.WATER_SHADER, "the pool is the city's water")
	assert_true(sheet != null and (sheet.get_surface_override_material(0) as ShaderMaterial).shader == HillView.FALLS_SHADER, "the falls' water moves")
	assert_true(hill.falls_drop > 12.0, "a drop of %.1f m" % hill.falls_drop)
	# The flow follows the season.
	var mist := view.find_child("FallsMist", true, false) as CPUParticles3D
	view.set_flow(FallsRules.flow_for_month(6))
	assert_true(mist != null and mist.color.a < 0.6, "fainter mist in June")
	view.set_flow(FallsRules.flow_for_month(12))
	assert_eq(mist.color.a, 1.0, "full in December")
	return _finish()


func test_a_visitor_rests_at_the_falls() -> bool:
	view.queue_free()
	var body := Node3D.new()
	holder.add_child(body)
	var wiring := HillWiring.make(holder, body, hill)
	wiring.month = 12
	var said: Array[String] = []
	wiring.toast = func(_title: String, detail: String, _s: float) -> void: said.append(detail)
	holder.add_child(wiring)
	body.global_position = WorldOrigin.to_scene(hill.to_world(Vector2(hill.falls_relax.x, hill.falls_relax.z)), hill.falls_relax.y)
	assert_true(await wait_until(func() -> bool: return wiring.view != null and wiring.view.is_solid(), 60 * 120 * SPEED_UP), "the hill shows")
	await wait_game_seconds(FallsRules.REST_SECONDS + 3.0)
	assert_true(said.has(Tr.t("hill.falls.relax")), "greeted at the pool (%s)" % [said])
	assert_true(said.has(Tr.t("hill.falls.rested")), "calm after standing a while (%s)" % [said])
	assert_eq(wiring.view.flow, 1.0, "December: full")
	# G-897: the falls have their own sound, not the rain bed.
	var sound := root.get_node_or_null("/root/Sound") as SoundSystem
	if sound != null and sound.library != null:
		var player := wiring.view.find_child("FallsSound", false, false) as AudioStreamPlayer3D
		assert_true(player != null and player.stream == sound.library.stream(HillWiring.FALLS_SOUND), "the waterfall's own sound plays at the pool")
		# G-1918: and its far rumble, from the top of the drop.
		var far := wiring.view.find_child("FallsFarSound", false, false) as AudioStreamPlayer3D
		assert_true(far != null and far.stream == sound.library.stream(HillWiring.FALLS_FAR_SOUND), "the far rumble plays too")
		assert_true(far != null and far.max_distance > player.max_distance, "and carries further than the pool's roar")
	return _finish()


## G-895: the city's animals live on the hill, their feet on its ground, and the view opens up top.
func test_the_city_animals_live_on_the_hill() -> bool:
	view.queue_free()
	var body := Node3D.new()
	holder.add_child(body)
	var wiring := HillWiring.make(holder, body, hill)
	holder.add_child(wiring)
	var env := CityEnvironment.new(false)
	holder.add_child(env)
	var top := hill.summit + Vector3(0.0, 1.0, 0.0)
	body.global_position = WorldOrigin.to_scene(hill.to_world(Vector2(top.x, top.z)), top.y)
	assert_true(await wait_until(func() -> bool: return wiring.animals != null and wiring.animals.ready_now, 60 * 120 * SPEED_UP), "the animals arrive")
	var a := wiring.animals
	assert_eq(int(a.stats["herds"]), hill.zones.size(), "a herd in every zone")
	assert_true(a.beasts.size() >= 20, "%d animals about the hill" % a.beasts.size())
	assert_true(a.birds.size() >= 3 and int(a.stats["perched"]) >= 6, "crows wheel and perch")
	assert_eq(a.fish.size(), 3, "fish in the falls pool")
	await wait_game_seconds(6.0)
	for b in a.beasts:
		var p := Vector2(b.node.position.x, b.node.position.z)
		assert_true(absf(b.node.position.y - b.zone.height_at(p)) < 0.01, "%s stands on the ground" % b.id)
	assert_true(env.view_reach > 7.0, "the haze opens at the view point (%.1f)" % env.view_reach)
	assert_true(wiring.view.find_child("Plain", false, false) != null, "the plain lies round the hill")
	return _finish()


func test_a_car_climbs_all_fourteen_hairpins() -> bool:
	return await _drive(&"car", 160.0, hill.length() - 30.0, 1, 16.0)


func test_a_bus_climbs_all_fourteen_hairpins() -> bool:
	return await _drive(&"bus", 160.0, hill.length() - 30.0, 1, 12.0)


func test_a_two_wheeler_climbs_the_steepest_kilometre() -> bool:
	return await _drive(&"bike", 1800.0, 2900.0, 1, 14.0)


func test_an_auto_climbs_the_steepest_kilometre() -> bool:
	return await _drive(&"auto", 1800.0, 2900.0, 1, 10.0)


func test_a_car_comes_down_under_control() -> bool:
	return await _drive(&"car", 3600.0, 2300.0, -1, 13.0)


func test_a_bus_comes_down_under_control() -> bool:
	return await _drive(&"bus", 3600.0, 2300.0, -1, 10.0)


## Drives `kind` from `from` to `to` metres along the road (dir +1 up, -1 down) in its left lane at
## up to `top` m/s, slowing for bends like a driver; checks it stays on the surface and in its lane.
func _drive(kind: StringName, from: float, to: float, dir: int, top: float) -> bool:
	if not await _ready_hill():
		assert_true(false, "the hill loads")
		return _finish()
	var t := VehicleCatalog.type(kind)
	var car := RaycastVehicle.new()
	car.setup(t.spec)
	var start := view.global_transform * hill.lane_point(from, dir)
	var h := hill.heading_at(from) * float(dir)
	car.position = start + Vector3(0, t.ride_height + 0.4, 0)
	car.rotation.y = atan2(-h.x, -h.y)
	car.contact_monitor = OS.has_environment("HILL_DEBUG")
	car.max_contacts_reported = 8
	holder.add_child(car)
	await wait_physics_frames(30)
	var s := from
	var worst_gap := 0.0
	var worst_off := 0.0
	var fastest := 0.0
	var stalled := 0
	var frames := 0
	var limit := int(absf(to - from) / 2.0 / DT) + 60 * 60
	var lateral := 1.8 if kind == &"bus" else 2.6
	while frames < limit:
		frames += 1
		var here := car.global_position - view.global_position
		var n := hill.nearest(Vector2(here.x, here.z)) if frames % 30 == 1 else _near(Vector2(here.x, here.z), s)
		s = n.x
		if (dir > 0 and s >= to) or (dir < 0 and s <= to):
			break
		# A bus swings out to the middle of the road round a hairpin, as bus drivers do (its rear
		# wheels cut the corner); everyone else keeps to the middle of the left lane.
		var swing := 0.0
		if kind == &"bus" and (hill.bend_at(s) > 0 or hill.bend_at(s + float(dir) * 15.0) > 0):
			swing = -hill.lane_width * 0.5
		var target := hill.lane_point(s + float(dir) * 9.0, dir, swing)
		var want := atan2(-(target.x - here.x), -(target.z - here.z))
		var err := wrapf(want - car.yaw(), -PI, PI)
		# Speed: the bends here and ahead, braking 2 m/s² from them.
		var aim := top
		var d := 0.0
		while d <= 50.0:
			var k := hill.curvature_at(s + float(dir) * d)
			if k > 1e-3:
				aim = minf(aim, sqrt(lateral / k + 2.0 * 2.0 * d))
			d += 5.0
		var speed := car.forward_speed()
		var throttle := clampf((aim - speed) * 0.6, 0.0, 1.0)
		var brake := clampf((speed - aim) * 0.4, 0.0, 1.0)
		car.set_controls(throttle, clampf(-err * 2.2, -1.0, 1.0), brake)
		await tree.physics_frame
		var surface := hill.point_at(s).y
		var lane := hill.lane_point(s, dir)
		worst_gap = maxf(worst_gap, absf(car.global_position.y - view.global_position.y - t.ride_height - surface))
		worst_off = maxf(worst_off, Vector2(here.x - lane.x, here.z - lane.z).length())
		fastest = maxf(fastest, speed)
		if OS.has_environment("HILL_DEBUG") and (frames % 120 == 0 or (stalled > 0 and stalled % 60 == 0)):
			var hits: Array[String] = []
			for b in car.get_colliding_bodies():
				hits.append(String(b.name))
			if not hits.is_empty():
				var st := PhysicsServer3D.body_get_direct_state(car.get_rid())
				for c in st.get_contact_count():
					var lp := car.to_local(st.get_contact_collider_position(c))
					hits.append("at(%.1f,%.1f,%.1f) n(%.2f,%.2f,%.2f)" % [lp.x, lp.y, lp.z, st.get_contact_local_normal(c).x, st.get_contact_local_normal(c).y, st.get_contact_local_normal(c).z])
			print("%s f%d s=%.1f v=%.1f aim=%.1f off=%.1f/%.1f gap=%.2f err=%.2f hits=%s" % [kind, frames, s, speed, aim, n.y, worst_off, worst_gap, err, hits])
		stalled = stalled + 1 if absf(speed) < 0.5 else 0
		if stalled > 300:
			break
	car.set_controls(0.0, 0.0, 1.0)
	var done := (dir > 0 and s >= to) or (dir < 0 and s <= to)
	assert_true(done, "%s drove from %.0f to %.0f m (reached %.0f m, %d s)" % [kind, from, to, s, frames / 60])
	assert_true(worst_gap < 1.2, "%s stayed on the road surface (worst %.2f m)" % [kind, worst_gap])
	var hw := 5.5 if kind == &"bus" else 4.0
	assert_true(worst_off < hw, "%s kept to its lane (worst %.1f m off)" % [kind, worst_off])
	if dir < 0:
		assert_true(fastest < top + 3.0, "%s held its speed coming down (fastest %.1f m/s)" % [kind, fastest])
	car.queue_free()
	return _finish()


## Distance along and off the line near a known place (cheaper than a full search).
func _near(p: Vector2, around: float) -> Vector2:
	var best := INF
	var best_s := around
	var s := around - 15.0
	while s <= around + 15.0:
		var q := hill.point_at(s)
		var d := Vector2(q.x, q.z).distance_to(p)
		if d < best:
			best = d
			best_s = s
		s += 0.5
	return Vector2(best_s, best)
