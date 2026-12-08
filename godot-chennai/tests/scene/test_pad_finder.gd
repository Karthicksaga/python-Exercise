extends TestCase
## The helipad's place (G-1502): `PadFinder.fits` accepts level open ground and refuses ground
## with a wall, a pole or a tree within the rotor's reach, a slope, or a roof (nothing under the
## pad but a deck); its result becomes a scene point on the ground (`FlightWiring.pad_point`: a
## first build parked the helicopter 60 m up by reading world z as the height). Rings run nearest
## first. Physics only, no city.


func _box(at: Vector3, size: Vector3, basis: Basis = Basis.IDENTITY) -> void:
	var b := StaticBody3D.new()
	b.collision_layer = PhysicsLayers.WORLD
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	b.add_child(cs)
	b.transform = Transform3D(basis, at)
	root.add_child(b)


func test_open_ground_fits_and_obstacles_do_not() -> bool:
	var o := WorldOrigin.to_scene_xz(0.0, 0.0, 0.0)
	_box(o + Vector3(0.0, -1.0, 0.0), Vector3(600.0, 2.0, 600.0))
	# A pole 5 m from (100, 0), a slope at (0, 100), a wall at (-100, 0).
	_box(o + Vector3(105.0, 4.0, 0.0), Vector3(0.3, 8.0, 0.3))
	_box(o + Vector3(0.0, 0.5, 100.0), Vector3(30.0, 0.4, 30.0), Basis(Vector3.RIGHT, 0.25))
	_box(o + Vector3(-96.0, 3.0, 0.0), Vector3(1.0, 6.0, 20.0))
	await wait_physics_frames(3)
	var space := root.get_viewport().get_world_3d().direct_space_state
	var f := PadFinder.new()
	f.start(null, Vector2.ZERO)
	var y := f.fits(space, Vector2(0.0, -100.0), false)
	assert_near(y, 0.0, 0.05, "open level ground fits (y %.2f)" % y)
	assert_true(is_nan(f.fits(space, Vector2(100.0, 0.0), false)), "a pole within the rotor's reach: no")
	assert_true(is_nan(f.fits(space, Vector2(0.0, 100.0), false)), "a slope: no")
	assert_true(is_nan(f.fits(space, Vector2(-100.0, 0.0), false)), "beside a wall: no")
	var at := FlightWiring.pad_point(PackedFloat32Array([0.0, y, -100.0, 0.5]))
	assert_near(at.y, y, 0.01, "the pad's scene point is on the ground")
	assert_near(WorldOrigin.to_world(at).y, -100.0, 0.01, "at the world point found")
	return true


func test_rings_run_nearest_first() -> bool:
	var r := PadFinder.rings(Vector2(10.0, 20.0))
	assert_true(r.size() > 200, "enough candidates (%d)" % r.size())
	var last := 0.0
	var ordered := true
	for p in r:
		var d := p.distance_to(Vector2(10.0, 20.0))
		ordered = ordered and d >= last - 0.01
		last = d
	assert_true(ordered, "nearest first")
	assert_near(r[0].distance_to(Vector2(10.0, 20.0)), PadFinder.RING_FIRST, 0.01, "from the first ring")
	return true
