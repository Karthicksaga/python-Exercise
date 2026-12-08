extends TestCase
## The fuel wiring's pure parts (G-1710, G-1711): which vehicles burn petrol (cars, autos and
## two-wheelers; never a bus, an ambulance or a police car), an empty tank lets the vehicle only creep
## at walking pace, and the gauge's arrow points the right way round.


func _vehicle(variant_id: StringName) -> Vehicle:
	var v := Vehicle.new()
	v.variant = VehicleCatalog.variant(variant_id)
	v.type = v.variant.type
	v.id = variant_id
	return v


func test_which_vehicles_burn_petrol() -> bool:
	var ok := true
	var want := {&"car": &"car", &"bike": &"two_wheeler", &"auto": &"auto"}
	for id: StringName in VehicleCatalog.variant_ids():
		var v := _vehicle(id)
		var cls := FuelWiring.class_of(v)
		if v.variant.siren or v.type.siren:
			ok = assert_eq(cls, &"", "%s (a siren vehicle) has no tank" % id) and ok
		elif v.type.kind == &"bus" or v.type.kind == &"ambulance":
			ok = assert_eq(cls, &"", "%s has no tank" % id) and ok
		elif want.has(v.type.kind):
			ok = assert_eq(cls, want[v.type.kind], "%s burns as %s" % [id, want[v.type.kind]]) and ok
		v.free()
	if VehicleCatalog.variant_ids().has(&"police"):
		var p := _vehicle(&"police")
		ok = assert_eq(FuelWiring.class_of(p), &"", "the police car never runs dry") and ok
		p.free()
	return ok


func test_an_empty_tank_only_creeps() -> bool:
	var v := _vehicle(&"car" if VehicleCatalog.variant_ids().has(&"car") else VehicleCatalog.variant_ids()[0])
	v.throttle = 1.0
	FuelWiring.push_limit(v, 0.5)
	var ok := assert_near(v.throttle, 0.35, 0.001, "under walking pace a little throttle is left (pushing)")
	v.throttle = 1.0
	FuelWiring.push_limit(v, FuelTank.PUSH_SPEED + 0.1)
	ok = assert_eq(v.throttle, 0.0, "at walking pace no more") and ok
	v.throttle = -1.0
	FuelWiring.push_limit(v, 0.2)
	ok = assert_near(v.throttle, -0.35, 0.001, "and it can be pushed back too") and ok
	v.free()
	return ok


func test_the_arrow_points_to_the_bunk() -> bool:
	var n := Node3D.new()
	root.add_child(n)
	n.global_position = WorldOrigin.to_scene(Vector2(100, 100), 0.0)
	n.rotation.y = 0.0  # facing scene -Z, world -y
	var ok := assert_near(FuelWiring.bearing_to(n, Vector2(100, 0)), 0.0, 0.001, "straight ahead")
	ok = assert_near(FuelWiring.bearing_to(n, Vector2(200, 100)), PI / 2.0, 0.001, "to the right is clockwise") and ok
	ok = assert_near(FuelWiring.bearing_to(n, Vector2(0, 100)), -PI / 2.0, 0.001, "to the left") and ok
	ok = assert_near(absf(FuelWiring.bearing_to(n, Vector2(100, 200))), PI, 0.001, "behind") and ok
	n.free()
	return ok
