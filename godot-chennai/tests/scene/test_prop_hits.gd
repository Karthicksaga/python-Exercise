extends YardTest
## Props that had no collider (G-1450, owner 7 Dec 2026: "If I drive cars and hit somewhere, any
## object, it should hit, it should react. Some places the car is just going inside, like all the
## props"). In the yard, a hatchback driven at each one: the street dressing's cones, bins, water
## drums and crowd rails (`DressingSolids`), a mapped waste basket and a bus stop's sign pole
## (`Knockables`) give way, fly or fall with the street's effects (`StreetKnocks`) and cost the car
## little; a bench stops it. Before G-1450 the car went through all of them. All in game time.

const ITEM_Z := -60.0
const RUN_IN := 6.0
const CELL := Vector2i(5, -3)

var knocks: StreetKnocks
var solids: DressingSolids
var downs: Array[Vector3i] = []
var hit_kmh: float = 0.0


func _knock_node() -> void:
	knocks = StreetKnocks.make(yard.driving, null, yard.wiring.effects)
	knocks.play_sound = func(_strength: float) -> void: pass
	yard.add_child(knocks)
	hit_kmh = 0.0
	yard.driving.knocked.connect(func(_v: Vehicle, _s: BreakableBody, _i: int, velocity: Vector3, _at: Vector3) -> void: hit_kmh = velocity.length() * 3.6)


## The near model of a dressing kind, as the layer draws it.
func _mesh_of(kind: StringName) -> Mesh:
	if kind == &"bench" or kind == &"bin":
		var mat := StandardMaterial3D.new()
		return DetailModels.create().models[&"bench" if kind == &"bench" else &"waste_basket"].commit(mat)
	var files: Array = StreetDressingLayer.FILES[kind]
	return RoadWorksLayer.mesh_of(load(String(files[0])) as PackedScene)


## One dressing item of `kind` in the middle of the road at ITEM_Z, its box from its model's bounds.
func _dressing(kind: StringName) -> void:
	_knock_node()
	solids = DressingSolids.make()
	downs.clear()
	solids.on_down = func(key: Vector3i) -> void: downs.append(key)
	yard.add_child(solids)
	var mesh := _mesh_of(kind)
	var aabb := mesh.get_aabb()
	var entry: Array = [Vector3i(CELL.x, CELL.y, 7), kind, Vector3(0, 0, ITEM_Z), 0.0, aabb.size / 2.0, Vector3(aabb.get_center().x, aabb.position.y, aabb.get_center().z), mesh, 0.0]
	solids.update(Vector3(0, 0, ITEM_Z), [entry])
	await wait_physics_frames(2)


## One chunk street item of `kind` (a `BreakableBody` like the chunk's), with its half size.
func _street(kind: StringName, half: Vector3) -> BreakableBody:
	_knock_node()
	var street := BreakableBody.new()
	street.name = "Street"
	street.add_item(kind, Vector3(0, 0, ITEM_Z), half, 0.0, float(Knockables.KINDS[kind]["mass"]), float(Knockables.KINDS[kind]["break_kmh"]))
	street.look = func(_item: int) -> Mesh: return null
	yard.add_child(street)
	await wait_physics_frames(2)
	return street


## Drives `variant` at `kmh` at the item (coasting) until `down` says it fell, or the car stops, or 4 s.
func _drive_at(kmh: float, down: Callable) -> Vehicle:
	var half := VehicleCatalog.variant(&"hatchback").type.spec.half_extents.z
	var v := await spawn(&"hatchback", Vector3(0, 0, ITEM_Z + RUN_IN + half))
	await board(v)
	v.set_speed(kmh / 3.6)
	await wait_until(func() -> bool: return bool(down.call()) or (v.global_position.z < ITEM_Z + half + 1.5 and v.linear_velocity.length() < 0.3), 60 * 4)
	return v


func test_light_street_dressing_is_knocked_aside() -> bool:
	var first := true
	for kind: StringName in [&"cone", &"bin", &"drum", &"rail"]:
		if not first:
			await _fresh_yard()
		first = false
		await _dressing(kind)
		var car := await _drive_at(30.0, func() -> bool: return solids.body != null and solids.body.is_down(0))
		if not assert_true(solids.body.is_down(0), "a %s gives way to a car at 30 km/h" % kind):
			continue
		var after := car.linear_velocity.length() * 3.6
		print("    %s hit at %.0f km/h, %.0f km/h after, health %.0f" % [kind, hit_kmh, after, car.body.health])
		assert_true(after > hit_kmh * 0.85, "the car hardly slows for a %s (%.0f of %.0f km/h)" % [kind, after, hit_kmh])
		assert_true(downs.size() == 1 and downs[0] == Vector3i(CELL.x, CELL.y, 7), "the layer is told the %s is down, so it stops drawing it (%s)" % [kind, downs])
		assert_eq(knocks.pieces(), 1, "a loose %s flies" % kind)
		assert_eq(int(knocks.stats["knocked"]), 1, "counted once")
		await wait_game_seconds(0.6)
		var piece := knocks.get_child(0) as RigidBody3D
		if assert_true(piece != null, "the %s piece is there" % kind):
			assert_true(piece.global_position.z < ITEM_Z - 0.5, "the %s went ahead of the car (z %.1f)" % [kind, piece.global_position.z])
	return true


## A new, empty yard in place of this one (several cases in one test).
func _fresh_yard() -> void:
	yard.queue_free()
	await wait_physics_frames(2)
	await before_each()


func test_a_bench_stops_the_car() -> bool:
	await _dressing(&"bench")
	var car := await _drive_at(25.0, func() -> bool: return solids.body.is_down(0))
	assert_false(solids.body.is_down(0), "a bench does not give way")
	await wait_game_seconds(1.0)
	var half := car.type.spec.half_extents.z
	assert_true(car.global_position.z - half > ITEM_Z, "the car stopped at the bench (nose %.2f m before it)" % (car.global_position.z - half - ITEM_Z))
	assert_true(car.body.health < VehicleHealth.MAX, "and is dented (health %.0f)" % car.body.health)
	return true


func test_a_bus_stop_pole_and_a_waste_basket_give_way() -> bool:
	var pole := await _street(&"stop_pole", DetailModels.HALF[&"stop_pole"])
	await _drive_at(30.0, func() -> bool: return pole.is_down(0))
	assert_true(pole.is_down(0), "the bus stop's pole falls to a car at 30 km/h")
	assert_eq(knocks.pieces(), 1, "a loose pole")
	await _fresh_yard()
	var basket := await _street(&"waste_basket", DetailModels.HALF[&"waste_basket"])
	await _drive_at(20.0, func() -> bool: return basket.is_down(0))
	assert_true(basket.is_down(0), "a mapped waste basket is knocked aside at 20 km/h")
	return true


func test_walking_into_dressing_stops_the_player() -> bool:
	await _dressing(&"bin")
	var player := PlayerController.new()
	yard.add_child(player)
	player.global_position = Vector3(0, 0.05, ITEM_Z + 2.0)
	await wait_physics_frames(5)
	for f in 150:
		player.input = PlayerInput.make(Vector2(0, 0.8), 0.0, false, false)
		await tree.physics_frame
	assert_true(player.global_position.z > ITEM_Z + 0.2, "a walker is stopped by a bin, not through it (z %.2f)" % (player.global_position.z - ITEM_Z))
	assert_false(solids.body.is_down(0), "and does not knock it over")
	return true
