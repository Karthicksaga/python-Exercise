extends TestCase
## The flyable aeroplane in play (G-2310), on the vehicle yard (flat ground, the player, `Driving`, the
## follow camera): FLY is offered only beside it on foot; boarding opens the door, then shuts it, the
## mode is &"flying" and the plane controls show; the throttle rolls it, pulling the stick lifts it off,
## GET OUT is refused in the air and works once it is standing; a teleport or the title puts it back on
## its stand; the controller gets the player's aircraft record. No models; game time only.

const STAND := Vector3(0.0, 0.0, 0.0)


func _setup() -> Array:
	var yard := VehicleYard.new()
	root.add_child(yard)
	await wait_physics_frames(2)
	var f := PlaneWiring.make(null, yard.rig, yard.driving)
	f.load_models = false
	yard.add_child(f)
	var err: String = await f.prepare(yard.controls.get_parent())
	check(err == "", "prepared (%s)" % err)
	f.set_stand(STAND, 0.0)
	f.active = true
	await wait_physics_frames(5)
	return [yard, f]


func test_fly_is_offered_only_beside_it_on_foot() -> bool:
	var s: Array = await _setup()
	var yard: VehicleYard = s[0]
	var f: PlaneWiring = s[1]
	yard.rig.place(STAND + Vector3(14.0, 0.05, 0.0), 0.0)
	await wait_physics_frames(5)
	check(f.offer() == null, "nothing offered 14 m off")
	yard.rig.place(STAND + Vector3(-2.2, 0.05, -0.2), 0.0)
	await wait_physics_frames(5)
	var c := f.offer() as ActionCandidate
	check(c != null and c.label == Tr.t("act.fly"), "FLY beside it")
	f.active = false
	check(f.offer() == null, "nothing on a menu")
	return true


func test_board_roll_take_off_and_get_out() -> bool:
	var s: Array = await _setup()
	var yard: VehicleYard = s[0]
	var f: PlaneWiring = s[1]
	yard.rig.place(STAND + Vector3(-2.2, 0.05, -0.2), 0.0)
	await wait_physics_frames(5)
	check(f.board(), "boards")
	await wait_physics_frames(2)
	check(f.plane.doors_open, "the door opens as the pilot walks to it")
	check(f.is_boarding() and yard.rig.body.vehicle == null, "first the pilot walks to the door")
	check(yard.driving.mode() == PlaneWiring.MODE, "the mode is flying")
	check(not f.get_out(), "no getting out while walking to the door")
	var opened := await wait_until(func() -> bool: return f.plane.door_amount > 0.99, 60 * 3)
	check(opened, "the door swung fully open (%.2f)" % f.plane.door_amount)
	var seated := await wait_until(func() -> bool: return yard.rig.body.vehicle == f.plane, 60 * 4)
	check(seated and not f.is_boarding(), "then he sits in the seat: the player rides it")
	check(f.controls.visible and not yard.rig.controls.visible, "the plane controls instead of walking")
	check(f.plane.flight.engine_on, "the engine runs")
	await wait_game_seconds(PlaneWiring.DOOR_WAIT + 0.5)
	check(not f.plane.doors_open, "the door shuts once he is in")
	await wait_game_seconds(PlaneWiring.DOOR_WAIT)
	check(f.plane.door_amount < 0.01, "and swings shut (%.2f)" % f.plane.door_amount)
	f.controls.throttle_up.set_held(true)
	await wait_game_seconds(4.0)
	f.controls.throttle_up.set_held(false)
	check(f.controls.throttle > 0.9, "throttle up to full (%.2f)" % f.controls.throttle)
	await wait_game_seconds(8.0)
	check(f.plane.flight.ground_speed() > 15.0, "it rolls (%.1f m/s)" % f.plane.flight.ground_speed())
	f.controls.stick.value = Vector2(0.0, -1.0)
	var airborne := await wait_until(func() -> bool: return not f.plane.flight.on_ground, 60 * 40)
	check(airborne, "it takes off")
	# (The yard is small: the checks come at once, before the first wall.)
	f.controls.stick.value = Vector2.ZERO
	check(not f.get_out(), "no getting out in the air")
	check(not f.controls.exit_button.visible, "no GET OUT in the air")
	var rec := f.aircraft_record()
	check(rec.has("pos") and not bool(rec["on_ground"]) and str(rec["callsign"]) == f.callsign, "the controller gets the aircraft record %s" % [rec])
	return true


func test_get_out_on_the_ground_and_the_title_puts_it_back() -> bool:
	var s: Array = await _setup()
	var yard: VehicleYard = s[0]
	var f: PlaneWiring = s[1]
	yard.rig.place(STAND + Vector3(-2.2, 0.05, -0.2), 0.0)
	await wait_physics_frames(5)
	f.board()
	await wait_game_seconds(PlaneWiring.WALK_MAX + 1.5)
	check(f.controls.exit_button.visible, "GET OUT shows while it stands still")
	check(f.get_out(), "gets out")
	await wait_physics_frames(3)
	check(yard.driving.mode() == &"foot" and yard.rig.body.vehicle == null, "on foot again")
	check(not f.plane.flight.engine_on, "engine off")
	check(f.aircraft_record().is_empty(), "no record when not flying")
	f.board()
	await wait_physics_frames(2)
	f.put_back()
	check(yard.driving.mode() == &"foot" and not f.flying() and not f.is_boarding(), "the title (put_back) ends the flight, also mid-boarding")
	check(yard.rig.body.is_solid(), "the pilot is solid again")
	check(f.plane.global_position.distance_to(STAND) < 0.3, "back on its stand (%s)" % f.plane.global_position)
	return true


func test_the_stands_are_gates_of_the_airport_data_clear_of_the_scenery() -> bool:
	var a := AirportRegistry.data().airport(PlaneWiring.AIRPORT_ID)
	var spots := JSON.parse_string(FileAccess.get_file_as_string("res://src/game_engine/transport_scenery/transport_spots.json")) as Dictionary
	var centres: Array[Vector2] = []
	for spec in PlaneWiring.FLEET:
		var gate := {}
		for g: Dictionary in a["gates"]:
			if str(g["ref"]) == str(spec["gate"]):
				gate = g
		check(not gate.is_empty(), "%s is a gate of %s" % [spec["gate"], PlaneWiring.AIRPORT_ID])
		var h := deg_to_rad(float(gate["heading_deg"]))
		var fwd := Vector2(sin(h), -cos(h))
		var at := (gate["pos"] as Vector2) - fwd * (AirportData.STAND_LENGTH * 0.5)
		for c in centres:
			check(at.distance_to(c) > 50.0, "%s is at least 50 m from another flyable aircraft" % spec["gate"])
		centres.append(at)
		# The parked scenery airliners and the helicopter stand elsewhere: at least 40 m off.
		for sc: Variant in spots["fixed"]:
			var d := sc as Dictionary
			if String(d["model"]).begins_with("airliner") or String(d["model"]).begins_with("helicopter"):
				check(at.distance_to(Vector2(float(d["x"]), float(d["z"]))) > 40.0, "%s is clear of the parked %s" % [spec["gate"], d["model"]])
	return true


func test_every_aircraft_of_the_fleet_can_be_boarded_where_it_stands() -> bool:
	var s: Array = await _setup()
	var yard: VehicleYard = s[0]
	var f: PlaneWiring = s[1]
	check(f.planes.size() == PlaneWiring.FLEET.size() and f.planes.size() >= 3, "a light aircraft and airliners (%d)" % f.planes.size())
	check(f.planes[0].flight.type == &"light" and f.planes[1].flight.type == &"airliner", "types as listed")
	var at := Vector3(90.0, 0.0, 0.0)
	f.set_stand_of(1, at, 0.0)
	await wait_physics_frames(5)
	# On foot at the light aircraft's door: that one is offered; at the airliner's door: the airliner.
	yard.rig.place(STAND + Vector3(-1.5, 0.05, -0.4), 0.0)
	await wait_physics_frames(5)
	check(f.offer() != null and f.plane == f.planes[0], "the light aircraft is offered at its door")
	yard.rig.place(at + Vector3(-2.6, 0.05, -11.4), 0.0)
	await wait_physics_frames(5)
	check(f.offer() != null and f.plane == f.planes[1], "the airliner is offered at its door")
	check(f.board(), "boards the airliner")
	await wait_game_seconds(PlaneWiring.WALK_MAX + 0.3)
	check(yard.driving.hold_target == f.planes[1] and f.planes[1].flight.engine_on, "the airliner is the one flown")
	check(not f.planes[0].flight.engine_on, "the light aircraft stays off")
	check(is_equal_approx(yard.rig.camera.reach, float(PlaneWiring.FLEET[1]["camera"])), "the camera stands further back for the airliner")
	check(f.controls.gear_button.visible, "an airliner's wheels can be raised")
	f.controls.gear_pressed.emit()
	check(not f.planes[1].flight.gear_down, "GEAR raises them")
	f.controls.gear_pressed.emit()
	await wait_game_seconds(2.0)
	check(f.get_out(), "gets out of the airliner on the ground")
	await wait_physics_frames(3)
	check(yard.rig.body.global_position.distance_to(f.planes[1].global_transform * (PlaneWiring.FLEET[1]["exit"] as Vector3)) < 1.0, "by its left door")
	return true
