extends TestCase
## The flood boat (owner, 19 Dec 2026: "can we drive the boat in the game"), on the vehicle yard
## (flat ground, the player, `Driving`, the driving controls) with water set by the test: no boat
## while dry; flooded, one is moored in deep water near the player and BOAT is offered beside it;
## aboard, the mode is &"boating", the driving controls steer it and it runs aground where the water
## is shallow; GET OUT once it is still puts the player beside it, back on foot. No models.

## 1.2 m of water west of x = 40, 0.2 m east of it (too shallow to float).
static func _depth(at: Vector3) -> float:
	return 1.2 if at.x < 40.0 else 0.2


func _setup(wet: bool) -> Array:
	var yard := VehicleYard.new()
	root.add_child(yard)
	await wait_physics_frames(2)
	var b := BoatWiring.make(null, yard.rig, yard.driving, null)
	b.controls = yard.controls
	b.depth_source = _depth
	b.wet_source = func() -> bool: return wet
	yard.add_child(b)
	b.build_boat(null)
	yard.controls.exit_pressed.connect(b.get_out)
	yard.rig.place(Vector3(0.0, 0.05, 0.0), 0.0)
	await wait_physics_frames(5)
	b._look_in = 0.0
	await wait_physics_frames(2)
	return [yard, b]


func test_no_boat_while_the_streets_are_dry() -> bool:
	var s: Array = await _setup(false)
	var b: BoatWiring = s[1]
	check(not b.boat.visible, "no boat without a flood")
	check(b.offer() == null, "nothing offered")
	return true


func test_moored_near_the_player_boarded_driven_and_left() -> bool:
	var s: Array = await _setup(true)
	var yard: VehicleYard = s[0]
	var b: BoatWiring = s[1]
	check(b.boat.visible, "a boat is moored in the flood")
	var me := yard.rig.body.global_position
	var gap := Vector2(b.boat.global_position.x - me.x, b.boat.global_position.z - me.z).length()
	check(gap >= BoatWiring.MOOR_FROM - 0.01 and gap <= BoatWiring.MOOR_TO, "near the player (%.1f m)" % gap)
	check(_depth(b.boat.global_position) >= BoatWiring.MOOR_DEPTH, "in deep water")
	check(b.offer() == null, "BOAT is not offered from %.0f m" % gap)
	# Beside it: BOAT.
	yard.rig.place(b.boat.global_position + Vector3(2.0, 0.0, 0.0) - Vector3(0.0, b.boat.global_position.y, 0.0) + Vector3(0.0, 0.05, 0.0), 0.0)
	await wait_physics_frames(3)
	var c := b.offer() as ActionCandidate
	check(c != null and c.label == Tr.t("act.boat"), "BOAT beside it")
	check(b.board(), "takes the helm")
	await wait_physics_frames(2)
	check(yard.driving.mode() == BoatWiring.MODE, "the mode is boating")
	check(yard.rig.body.vehicle == b.boat, "the player rides it")
	check(yard.controls.gas.visible and yard.controls.exit_button.visible and not yard.rig.controls.visible, "the driving controls steer it")
	# Ahead for two seconds: it moves and stays on the water.
	var start := b.boat.global_position
	yard.driving.reads_devices = false
	yard.driving.gas = true
	await wait_game_seconds(2.0)
	yard.driving.gas = false
	check(b.boat.global_position.distance_to(start) > 3.0, "it moved (%.1f m)" % b.boat.global_position.distance_to(start))
	check(not b.get_out(), "no getting out at speed")
	await wait_game_seconds(5.0)
	check(absf(b.speed) < BoatWiring.EXIT_SPEED, "it slowed to a stop (%.2f m/s)" % b.speed)
	# Towards the shallow side: it runs aground before x = 40.
	b.yaw = -PI * 0.5
	yard.driving.gas = true
	await wait_game_seconds(12.0)
	yard.driving.gas = false
	check(b.aground, "aground in shallow water")
	check(b.boat.global_position.x < 40.0, "it stopped before the shallows (x %.1f)" % b.boat.global_position.x)
	await wait_game_seconds(0.5)
	check(b.get_out(), "gets out once still")
	await wait_physics_frames(3)
	check(yard.driving.mode() == &"foot", "on foot again")
	check(yard.rig.body.vehicle == null, "off the boat")
	check(yard.rig.body.global_position.distance_to(b.boat.global_position) < BoatWiring.EXIT_SIDE + 1.0, "beside it")
	return true
