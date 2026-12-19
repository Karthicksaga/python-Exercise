extends TestCase
## The flyable helicopter in play (G-1502), on the vehicle yard (flat ground, the player, `Driving`,
## the follow camera, the driving controls): FLY is offered only beside it on foot; aboard, the mode
## is &"flying", the walking and driving controls hide, the flight controls show and the camera
## follows the helicopter; GET OUT is refused in the air and works once landed; a teleport or respawn
## (`Driving.cancel_boarding`) takes the pilot out and puts the helicopter back on its pad, as the
## title does. No models; game time only.

const PAD := Vector3(20.0, 0.0, 12.0)


func _setup() -> Array:
	var yard := VehicleYard.new()
	root.add_child(yard)
	await wait_physics_frames(2)
	var f := FlightWiring.make(null, yard.rig, yard.driving)
	f.load_models = false
	yard.add_child(f)
	var err: String = await f.prepare(yard.controls.get_parent())
	check(err == "", "prepared (%s)" % err)
	f.set_pad(PAD, 0.0)
	f.active = true
	await wait_physics_frames(5)
	return [yard, f]


func test_the_haze_opens_with_height() -> bool:
	assert_eq(FlightWiring.haze_reach(0.0), 1.0, "the streets' own on the ground (G-1961)")
	check(FlightWiring.haze_reach(40.0) > 1.2, "opening at 40 m (%.2f)" % FlightWiring.haze_reach(40.0))
	assert_near(FlightWiring.haze_reach(160.0), FlightWiring.HAZE_REACH, 0.001, "open high up")
	assert_eq(FlightWiring.air_view(0.0), 1.0, "on the ground the streets load as far as the preset says")
	assert_near(FlightWiring.air_view(160.0), FlightWiring.AIR_VIEW, 0.001, "high up they load further")
	return true


func test_fly_is_offered_only_beside_it_on_foot() -> bool:
	var s: Array = await _setup()
	var yard: VehicleYard = s[0]
	var f: FlightWiring = s[1]
	check(f.offer() == null, "nothing offered 8 m off")
	yard.rig.place(PAD + Vector3(3.2, 0.05, -1.0), 0.0)
	await wait_physics_frames(5)
	var c := f.offer() as ActionCandidate
	check(c != null and c.label == Tr.t("act.fly"), "FLY beside it")
	f.active = false
	check(f.offer() == null, "nothing on a menu")
	return true


func test_board_fly_land_and_get_out() -> bool:
	var s: Array = await _setup()
	var yard: VehicleYard = s[0]
	var f: FlightWiring = s[1]
	yard.rig.place(PAD + Vector3(3.2, 0.05, -1.0), 0.0)
	await wait_physics_frames(5)
	check(f.board(), "boards")
	await wait_physics_frames(2)
	check(yard.driving.mode() == FlightWiring.MODE, "the mode is flying")
	check(yard.driving.camera_target() == f.heli, "the camera follows the helicopter")
	check(yard.rig.body.vehicle == f.heli, "the player rides it")
	check(f.controls.visible and not yard.rig.controls.visible and not yard.controls.gas.visible, "the flight controls instead of walking or driving")
	f.controls.up_button.set_held(true)
	await wait_game_seconds(6.0)
	f.controls.up_button.set_held(false)
	check(f.heli.global_position.y > 8.0, "it flew up (%.1f m)" % f.heli.global_position.y)
	var ground_far: float = f._ground_view.get("far", -1.0)
	var cam := yard.rig.camera.camera
	check(ground_far > 0.0 and cam.far >= ground_far, "the air view is on, the camera no shorter (%.0f m, %.0f on the ground)" % [cam.far, ground_far])
	cam.far = ground_far + 300.0
	check(yard.rig.body.global_position.y > 8.0, "with the pilot")
	check(not f.get_out(), "no getting out in the air")
	check(not f.controls.exit_button.visible, "no GET OUT in the air")
	f.controls.down_button.set_held(true)
	var landed := await wait_until(func() -> bool: return f.heli.flight.grounded, 60 * 30)
	f.controls.down_button.set_held(false)
	check(landed, "landed")
	await wait_physics_frames(2)
	check(f._ground_view.is_empty() and is_equal_approx(cam.far, ground_far), "landed: the camera's own reach again (%.0f m)" % cam.far)
	await wait_game_seconds(0.5)
	check(f.controls.exit_button.visible, "GET OUT once landed")
	check(f.get_out(), "gets out")
	await wait_physics_frames(3)
	check(yard.driving.mode() == &"foot", "on foot")
	check(yard.rig.body.vehicle == null and yard.rig.body.is_solid(), "off the seat and solid again")
	check(yard.rig.body.global_position.distance_to(f.heli.global_transform * PlayerHeli.EXIT_POINT) < 1.0, "by the right door")
	check(not f.controls.visible and yard.rig.controls.visible, "walking controls back")
	check(not f.heli.wrecked, "not wrecked")
	return true


func test_a_teleport_or_the_title_puts_it_back_on_its_pad() -> bool:
	var s: Array = await _setup()
	var yard: VehicleYard = s[0]
	var f: FlightWiring = s[1]
	yard.rig.place(PAD + Vector3(3.2, 0.05, -1.0), 0.0)
	await wait_physics_frames(5)
	f.board()
	f.controls.up_button.set_held(true)
	await wait_game_seconds(6.0)
	f.controls.up_button.set_held(false)
	yard.driving.cancel_boarding()
	await wait_physics_frames(3)
	check(yard.driving.mode() == &"foot", "a teleport takes the pilot out")
	check(f.heli.global_position.distance_to(PAD) < 0.2, "and the helicopter is back on its pad (%s)" % f.heli.global_position)
	check(not f.heli.flight.engine_on, "engine off")
	f.board()
	await wait_physics_frames(2)
	f.put_back()
	check(yard.driving.mode() == &"foot" and not f.flying(), "the title (put_back) ends the flight")
	return true


func test_the_rotor_is_heard_from_the_one_flown_and_a_parked_one_is_solid() -> bool:
	var s: Array = await _setup()
	var yard: VehicleYard = s[0]
	var f: FlightWiring = s[1]
	var first := f.heli
	var other := f._new_heli()
	other.park(PAD + Vector3(60.0, 0.0, 0.0), 0.0)
	f._extra.append([WorldOrigin.to_world(other.global_position), 0.0, 0.0, null, other])
	await wait_physics_frames(3)
	var q := PhysicsPointQueryParameters3D.new()
	q.collision_mask = PhysicsLayers.VEHICLES
	q.position = other.global_transform * PlayerHeli.BOXES[0]
	assert_false(f.get_world_3d().direct_space_state.intersect_point(q).is_empty(), "parked with its processing off, still solid (G-1966)")
	yard.rig.place(other.global_position + Vector3(3.2, 0.05, -1.0), 0.0)
	await wait_physics_frames(3)
	check(f.offer() != null and f.heli == other and f.heli != first, "the second one is the one to fly")
	check(f.board(), "boards it")
	await wait_game_seconds(1.5)
	var rotor := f.get_node("Rotor") as AudioStreamPlayer3D
	assert_true(rotor.global_position.distance_to(other.global_position) < 0.5, "the rotor is heard from it (G-1966)")
	assert_true(rotor.playing, "and it plays")
	f.put_back()
	return true
