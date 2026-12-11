extends TestCase
## The flyable helicopter's body (G-1502) on flat ground with physics: parked it sits on its skids;
## with the engine on and UP held it lifts off after the spool-up, flies along the nose, lands
## softly with DOWN held, and a building met at speed is a crash (`crashed`), a slow touch only a
## bump. The pilot's seat moves with it. Game time only.


func _ground() -> StaticBody3D:
	var g := StaticBody3D.new()
	g.collision_layer = PhysicsLayers.WORLD
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(800.0, 2.0, 800.0)
	cs.shape = box
	cs.position = Vector3(0.0, -1.0, 0.0)
	g.add_child(cs)
	root.add_child(g)
	return g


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


func _heli() -> PlayerHeli:
	var h := PlayerHeli.create(1, HeliModel.WHITE_RED)
	root.add_child(h)
	h.park(Vector3(0.0, 0.0, 0.0), 0.0)
	return h


func test_parked_it_sits_on_its_skids() -> bool:
	_ground()
	var h := _heli()
	await wait_game_seconds(1.0)
	assert_near(h.global_position.y, 0.0, 0.08, "on the ground (%.3f)" % h.global_position.y)
	assert_true(h.flight.grounded, "grounded")
	h.lift = 1.0
	await wait_game_seconds(1.0)
	assert_near(h.global_position.y, 0.0, 0.08, "engine off: UP does nothing")
	return true


func test_take_off_fly_and_land_softly() -> bool:
	_ground()
	var h := _heli()
	var crashed := [false]
	h.crashed.connect(func(_a: Vector3, _s: float) -> void: crashed[0] = true)
	await wait_physics_frames(2)
	h.flight.engine_on = true
	h.lift = 1.0
	await wait_game_seconds(1.5)
	assert_true(h.global_position.y < 0.2, "still on the pad while the rotor spools up")
	await wait_game_seconds(4.0)
	assert_true(h.global_position.y > 8.0, "lifted off (%.1f m)" % h.global_position.y)
	assert_true(not h.flight.grounded, "flying")
	h.lift = 0.0
	h.stick = Vector2(0.0, 1.0)
	var z0 := h.global_position.z
	await wait_game_seconds(4.0)
	assert_true(h.global_position.z < z0 - 40.0, "flew north along the nose (%.1f m)" % (z0 - h.global_position.z))
	var seat := h.seat.global_position
	assert_true(seat.distance_to(h.global_position) < 2.5, "the pilot's seat travels with it")
	h.stick = Vector2.ZERO
	await wait_game_seconds(6.0)
	h.lift = -1.0
	var ok := await wait_until(func() -> bool: return h.flight.grounded, 60 * 40)
	assert_true(ok, "it came down")
	await wait_game_seconds(0.5)
	assert_true(not crashed[0], "a held DOWN lands it, no crash (last %s)" % [h.last_impact])
	assert_true(h.last_impact.is_empty() or StringName(h.last_impact["kind"]) != &"crash", "nothing worse than a bump")
	assert_near(h.global_position.y, 0.0, 0.1, "on the ground")
	return true


func test_a_building_at_speed_is_a_crash() -> bool:
	_ground()
	_wall(Vector3(0.0, 10.0, -140.0), Vector3(60.0, 20.0, 4.0))
	var h := _heli()
	var crash := [0.0]
	h.crashed.connect(func(_a: Vector3, s: float) -> void: crash[0] = s)
	h.flight.engine_on = true
	h.flight.power = 1.0
	h.lift = 1.0
	await wait_game_seconds(1.3)
	h.lift = 0.0
	h.stick = Vector2(0.0, 1.0)
	var ok := await wait_until(func() -> bool: return h.wrecked, 60 * 20)
	assert_true(ok, "flying into the building wrecked it")
	assert_true(crash[0] >= HeliFlight.CRASH_SPEED, "at speed (%.1f m/s)" % crash[0])
	return true


func test_a_slow_touch_is_only_a_bump() -> bool:
	_ground()
	_wall(Vector3(0.0, 10.0, -14.0), Vector3(60.0, 20.0, 4.0))
	var h := _heli()
	h.flight.engine_on = true
	h.flight.power = 1.0
	h.lift = 1.0
	await wait_game_seconds(0.8)
	h.lift = 0.0
	# A feather of stick: about 3 m/s at the 70 m/s top speed, below WALL_HARD.
	h.stick = Vector2(0.0, 0.16)
	await wait_game_seconds(6.0)
	assert_true(not h.wrecked, "a slow drift into a wall does not wreck it (%s)" % [h.last_impact])
	return true


func test_its_boxes_match_the_manifest() -> bool:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PlayerHeli.MANIFEST))
	var boxes: Array[Vector3] = []
	for c: Dictionary in data.get("collision", []):
		if str(c.get("shape", "")) == "box":
			var centre: Array = c["centre"]
			var half: Array = c["half_extents"]
			boxes.append(Vector3(float(centre[0]), float(centre[1]), float(centre[2])))
			boxes.append(Vector3(float(half[0]), float(half[1]), float(half[2])))
	assert_eq(boxes.size(), PlayerHeli.BOXES.size(), "as many boxes as the manifest")
	for i in mini(boxes.size(), PlayerHeli.BOXES.size()):
		check(boxes[i].is_equal_approx(PlayerHeli.BOXES[i]), "box value %d matches (%s, %s)" % [i, boxes[i], PlayerHeli.BOXES[i]])
	return true
