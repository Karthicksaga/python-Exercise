extends TestCase
## The aeroplane's body (G-2002) on flat ground with physics: parked it stands on its gear; with
## full throttle it rolls, rotates and flies (`lifted_off`), the propeller turning and the model
## pitched; a wall met at speed is a crash (`crashed`), a slow nudge only a stop; a hard landing is
## felt (`bumped`) but not a crash; the doors swing open on the ground (`door_changed`) and not in
## flight; its shapes match the manifests and the GLBs' moving parts are found. Game time only.


func _ground() -> void:
	var g := StaticBody3D.new()
	g.collision_layer = PhysicsLayers.WORLD
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4000.0, 2.0, 4000.0)
	cs.shape = box
	cs.position = Vector3(0.0, -1.0, 0.0)
	g.add_child(cs)
	root.add_child(g)


func _wall(at: Vector3, size: Vector3) -> void:
	var w := StaticBody3D.new()
	w.collision_layer = PhysicsLayers.WORLD
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	w.add_child(cs)
	w.position = at
	root.add_child(w)


func _plane(t: StringName = &"light", with_model: bool = false) -> PlayerPlane:
	if with_model:
		var err := await PlaneModel.load_scenes(tree, t, 0)
		assert_eq(err, "", "the %s's GLBs load" % t)
	var p := PlayerPlane.create(t, Color(0.9063, 0.9063, 0.8962), 0)
	root.add_child(p)
	p.park(Vector3.ZERO, 0.0)
	return p


func test_parked_it_stands_on_its_gear() -> bool:
	_ground()
	for t: StringName in [&"light", &"airliner"]:
		var p := await _plane(t)
		p.park(Vector3(0.0 if t == &"light" else 200.0, 0.0, 0.0), 0.0)
		await wait_game_seconds(1.0)
		assert_near(p.global_position.y, 0.0, 0.08, "%s on the ground (%.3f)" % [t, p.global_position.y])
		assert_true(p.flight.on_ground, "%s on its wheels" % t)
		assert_true(p.speed() < 0.5, "%s stays put with the brake on" % t)
		p.queue_free()
	return true


func test_it_rolls_rotates_and_flies() -> bool:
	_ground()
	var p := await _plane(&"light", true)
	assert_true(p.model != null, "drawn with its model")
	var lifted := [false]
	p.lifted_off.connect(func() -> void: lifted[0] = true)
	var prop := p.model.find_child("propeller", true, false) as Node3D
	var prop_basis := prop.basis
	p.flight.engine_on = true
	p.flight.throttle = 1.0
	p.flight.brakes = 0.0
	p.flight.flaps = 1
	await wait_game_seconds(5.0)
	assert_true(p.global_position.z < -20.0, "rolling north along the nose (%.0f m)" % -p.global_position.z)
	assert_true(not prop.basis.is_equal_approx(prop_basis), "the propeller turns")
	var ok := await wait_until(func() -> bool:
		p.stick = Vector2(0.0, 0.7) if p.flight.airspeed >= PlaneFlight.v_rotate(&"light") else Vector2.ZERO
		return p.global_position.y > 20.0, 60 * 60)
	assert_true(ok, "flying (%.1f m up)" % p.global_position.y)
	assert_true(lifted[0], "lifted_off was sent")
	assert_true(-p.global_position.z < 1500.0, "off within 1,500 m (%.0f m)" % -p.global_position.z)
	assert_true(p.model.rotation.x > 0.03, "the model shows the nose up (%.2f)" % p.model.rotation.x)
	assert_true(p.seat.global_position.distance_to(p.global_position) < 2.5, "the pilot's seat travels with it")
	assert_false(p.wrecked, "not wrecked")
	return true


func test_a_wall_at_speed_is_a_crash() -> bool:
	_ground()
	_wall(Vector3(0.0, 5.0, -160.0), Vector3(60.0, 10.0, 4.0))
	var p := await _plane()
	var crash := [0.0]
	p.crashed.connect(func(_a: Vector3, s: float) -> void: crash[0] = s)
	p.flight.engine_on = true
	p.flight.throttle = 1.0
	p.flight.brakes = 0.0
	var ok := await wait_until(func() -> bool: return p.wrecked, 60 * 30)
	assert_true(ok, "running into the wall wrecked it")
	assert_true(crash[0] >= PlayerPlane.WALL_CRASH, "at speed (%.1f m/s)" % crash[0])
	assert_true(p.flight.crashed and not p.flight.engine_on, "engine stopped")
	return true


func test_a_slow_nudge_is_not_a_crash() -> bool:
	_ground()
	_wall(Vector3(0.0, 5.0, -12.0), Vector3(60.0, 10.0, 4.0))
	var p := await _plane()
	p.flight.engine_on = true
	p.flight.throttle = 0.25
	p.flight.brakes = 0.0
	await wait_game_seconds(8.0)
	assert_false(p.wrecked, "a taxiing nudge does not wreck it (%s)" % [p.last_impact])
	assert_true(p.global_position.z > -12.0, "held by the wall")
	return true


func test_a_hard_landing_is_felt_not_a_crash() -> bool:
	_ground()
	var p := await _plane()
	var bumps := [0]
	var landings := [0]
	p.bumped.connect(func(_s: float) -> void: bumps[0] += 1)
	p.landed.connect(func() -> void: landings[0] += 1)
	p.global_position = Vector3(0.0, 4.0, 0.0)
	p.flight.on_ground = false
	p.flight.engine_on = true
	p.flight.velocity = Vector3(0.0, -4.0, -30.0)
	p.flight.pitch = 0.05
	p.flight.brakes = 0.0
	var ok := await wait_until(func() -> bool:
		p.flight.velocity.y = minf(p.flight.velocity.y, -4.0) if not p.flight.on_ground else p.flight.velocity.y
		return p.flight.on_ground or p.wrecked, 60 * 5)
	assert_true(ok, "it came down")
	await wait_physics_frames(2)
	assert_false(p.wrecked, "4 m/s down is not a crash")
	assert_eq(bumps[0], 1, "but it is felt")
	assert_eq(landings[0], 1, "and counts as a landing")
	assert_eq(StringName(p.last_impact.get("kind", &"")), &"hard", "judged hard")
	return true


func test_doors_open_on_the_ground_and_not_in_flight() -> bool:
	_ground()
	var p := await _plane(&"light", true)
	assert_true(p.model.has_doors(), "LOD 0 has the door nodes")
	var seen: Array[bool] = []
	p.door_changed.connect(func(o: bool) -> void: seen.append(o))
	assert_true(p.open_doors(true), "opens when stopped")
	await wait_game_seconds(2.0)
	assert_eq(seen, [true] as Array[bool], "door_changed(true)")
	assert_near(p.door_amount, 1.0, 0.001, "fully open")
	assert_near(p.model.part_angle(&"door"), 75.0, 1.0, "the door swung 75 degrees on its hinge")
	assert_true(p.open_doors(false), "shuts")
	await wait_game_seconds(2.0)
	assert_near(p.model.part_angle(&"door"), 0.0, 1.0, "shut again")
	p.flight.on_ground = false
	assert_false(p.open_doors(true), "never in the air")
	assert_eq(seen.size(), 2, "one signal per change")
	return true


func test_its_shapes_match_the_manifests() -> bool:
	for pair: Array in [[PlayerPlane.LIGHT_MANIFEST, PlayerPlane.LIGHT_BOXES], [PlayerPlane.AIRLINER_MANIFEST, PlayerPlane.AIRLINER_BOXES]]:
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(String(pair[0])))
		var want: Array[Vector3] = []
		for c: Dictionary in data.get("collision", []):
			var centre: Array = c["centre"]
			var at := Vector3(float(centre[0]), float(centre[1]), float(centre[2]))
			if str(c.get("shape", "")) == "box":
				var half: Array = c["half_extents"]
				want.append(at)
				want.append(Vector3(float(half[0]), float(half[1]), float(half[2])))
			elif str(c.get("shape", "")) == "capsule":
				check(at.is_equal_approx(PlayerPlane.AIRLINER_CAPSULE[0]), "capsule centre matches")
				check(is_equal_approx(float(c["radius"]), PlayerPlane.AIRLINER_CAPSULE[1].x), "capsule radius matches")
				check(is_equal_approx(float(c["height"]), PlayerPlane.AIRLINER_CAPSULE[1].y), "capsule length matches")
		var have: Array[Vector3] = pair[1]
		assert_eq(want.size(), have.size(), "%s: as many boxes" % pair[0])
		for i in mini(want.size(), have.size()):
			check(want[i].is_equal_approx(have[i]), "%s: box value %d matches (%s, %s)" % [pair[0], i, want[i], have[i]])
	return true


func test_the_moving_parts_are_found_and_match_the_manifests() -> bool:
	for t: StringName in [&"light", &"airliner"]:
		var err := await PlaneModel.load_scenes(tree, t, 0)
		assert_eq(err, "", "%s loads" % t)
		var m := PlaneModel.make(t, 0, Color.WHITE)
		var path := PlayerPlane.AIRLINER_MANIFEST if t == &"airliner" else PlayerPlane.LIGHT_MANIFEST
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
		var pivots: Dictionary = {}
		for pv: Dictionary in data.get("pivots", []):
			pivots[str(pv["node"])] = pv
		for d: Dictionary in data.get("doors", []):
			pivots[str(d["node"])] = d
		for entry: Array in PlaneModel.parts(t):
			var node_name := String(entry[0])
			check(m.find_child(node_name, true, false) != null, "%s: the GLB has %s" % [t, node_name])
			check(pivots.has(node_name), "%s: the manifest lists %s" % [t, node_name])
			if not pivots.has(node_name):
				continue
			var pv: Dictionary = pivots[node_name]
			var ax: Array = pv["axis"]
			check((entry[2] as Vector3).is_equal_approx(Vector3(float(ax[0]), float(ax[1]), float(ax[2]))), "%s: %s axis matches" % [t, node_name])
			if pv.has("range_deg"):
				var rg: Array = pv["range_deg"]
				check(is_equal_approx(float(entry[3]), float(rg[0])) and is_equal_approx(float(entry[4]), float(rg[1])), "%s: %s range matches" % [t, node_name])
			else:
				check(is_equal_approx(float(entry[4]), float(pv["open_deg"])), "%s: %s opening matches" % [t, node_name])
		assert_true(m.spinner_count() >= 1, "%s: propeller or fans found" % t)
		assert_true(m.part_count(&"flap") >= 2, "%s: flaps found" % t)
		# Full flaps move them to the manifest's end; gear up folds the airliner's legs.
		var f := PlaneFlight.for_type(t)
		f.flap_position = 1.0
		f.gear_position = 0.0
		m.animate(1.0 / 30.0, f, Vector2.ZERO, 0.0)
		assert_near(m.part_angle(&"flap"), 35.0 if t == &"airliner" else 30.0, 0.5, "%s: flaps at full" % t)
		if t == &"airliner":
			assert_near(m.part_angle(&"gear"), 95.0, 0.5, "airliner: nose gear folded")
		m.free()
	return true
