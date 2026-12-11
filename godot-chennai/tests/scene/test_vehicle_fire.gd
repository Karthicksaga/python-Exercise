extends YardTest
## A vehicle's body from first dent to burned-out wreck in the yard (G-990, the owner's playtest of
## 4 Dec 2026): hits at the reference severity dent it, make it smoke, then set its bonnet alight
## on the kind's own count; the driver is warned and burns while still in the seat; the fire ends
## in an explosion (a car) or burns out (a motorbike); a driver still in is thrown out hurt; the
## charred wreck stands and then fades away. The HUD bar follows. All in game time.

var exploded_nodes: Array[Node3D] = []


func _hit_to_flames(v: Vehicle) -> Array[int]:
	# Health after each hit (stages are read from the vehicle).
	var stages: Array[int] = []
	for n in roundi(v.type.durability.hits):
		v.add_damage(VehicleHealth.REFERENCE_KMH)
		await wait_physics_frames(2)
		stages.append(int(v.body.stage()))
	return stages


func test_a_hatchback_burns_on_its_seventh_hit_warns_and_explodes_after_the_driver_jumps_out() -> bool:
	var car := await spawn(&"hatchback", Vector3(0, 0, -20))
	await board(car)
	yard.wiring.exploded.connect(func(n: Node3D, _at: Vector3) -> void: exploded_nodes.append(n))
	var fx := yard.wiring.effects
	var stages := await _hit_to_flames(car)
	assert_eq(stages.size(), 7, "a hatchback takes seven hits")
	assert_eq(stages[0], VehicleHealth.Stage.DENTED, "dented by the first")
	assert_eq(stages[5], VehicleHealth.Stage.SMOKING, "smoking before the last")
	assert_eq(stages[6], VehicleHealth.Stage.BURNING, "the seventh sets the bonnet alight")
	assert_eq(car.model.damage_stage(), 2, "the model is battered")
	assert_eq(fx.burning(), 1, "flames from the bonnet")
	assert_true(fx.smoking() >= 1, "and smoke")
	assert_eq(yard.controls.toast_label.text, Tr.t("ctl.vehicle_fire"), "the driver is told to get out")
	var bar := yard.controls.health_bar
	assert_true(bar.share <= VehicleHealth.FLAMES_BELOW / VehicleHealth.MAX + 0.001, "the HUD bar is low (%.2f)" % bar.share)
	assert_eq(VehicleHealthBar.colour_of(bar.stage), VehicleHealthBar.FIRE, "and shows fire")
	var before := yard.rider.health
	await wait_game_seconds(2.0)
	var burned := before - yard.rider.health
	assert_near(burned, VehicleHealth.DRIVER_BURN * 2.0, 1.5, "the driver burns while still in the seat (%.1f)" % burned)
	yard.wiring.get_out()
	await wait_until(func() -> bool: return yard.driving.mode() == &"foot", 60 * 4)
	assert_eq(yard.driving.mode(), &"foot", "the driver jumps out")
	# Walk well clear before it goes up.
	yard.rider.place(car.global_position + Vector3(15, 0.05, 0), 0.0)
	var on_foot := yard.rider.health
	await wait_until(func() -> bool: return not exploded_nodes.is_empty(), 60 * 15)
	assert_eq(exploded_nodes.size(), 1, "the car explodes when the fire has burned down")
	assert_eq(car.body.stage(), VehicleHealth.Stage.WRECK, "a wreck")
	assert_eq(car.model.damage_stage(), 3, "charred")
	await wait_physics_frames(1)
	assert_false(car.visible, "blown up and gone at once (G-1322)")
	assert_eq(car.collision_layer, 0, "with its collision")
	assert_eq(yard.wiring.explosions.active(), 1, "the blast's fireball, debris and scorch instead")
	assert_eq(yard.rider.health, on_foot, "15 m away the blast does not hurt")
	assert_false(yard.driving.enter(car), "nobody gets into a wreck")
	await wait_game_seconds(VehicleHealth.WRECK_STAY + VehicleHealth.FADE_TIME + 1.0)
	assert_false(car.visible, "the wreck has faded away")
	assert_eq(car.collision_layer, 0, "and is out of the physics")
	return true


func test_a_motorbike_burns_out_and_throws_a_rider_who_stayed_on() -> bool:
	var bike := await spawn(&"motorbike", Vector3(0, 0, -20))
	await board(bike)
	yard.wiring.exploded.connect(func(n: Node3D, _at: Vector3) -> void: exploded_nodes.append(n))
	var stages := await _hit_to_flames(bike)
	assert_eq(stages.size(), 5, "a motorbike takes five hits")
	assert_eq(stages[4], VehicleHealth.Stage.BURNING, "the fifth sets it alight")
	var before := yard.rider.health
	await wait_until(func() -> bool: return yard.driving.mode() != &"driving", 60 * 12)
	assert_eq(bike.body.stage(), VehicleHealth.Stage.WRECK, "it burned out")
	assert_false(bike.body.exploded, "without an explosion")
	assert_true(exploded_nodes.is_empty(), "no blast")
	assert_true(yard.driving.mode() != &"driving", "the rider who stayed on is thrown off")
	await wait_until(func() -> bool: return yard.driving.mode() == &"foot", 60 * 8)
	var lost := before - yard.rider.health
	assert_true(lost > VehicleHealth.DRIVER_BURN * bike.type.durability.burn_seconds * 0.8, "burned all the while and hurt by the fall (%.0f)" % lost)
	return true


func test_a_burning_car_can_be_left_while_it_still_rolls() -> bool:
	# G-1956 (the 11 Dec video): "FIRE! Get out now", then "Stop the vehicle first" until it went up.
	var car := await spawn(&"hatchback", Vector3(0, 0, -20))
	await board(car)
	car.set_speed(9.0)
	await wait_physics_frames(4)
	assert_false(yard.driving.exit(), "a sound car at %.1f m/s is not left" % car.forward_speed())
	await _hit_to_flames(car)
	car.set_speed(9.0)
	await wait_physics_frames(4)
	assert_true(absf(car.forward_speed()) > Driving.EXIT_SPEED, "rolling at %.1f m/s" % car.forward_speed())
	var before := yard.rider.health
	assert_true(yard.driving.exit(), "a burning one is")
	assert_eq(yard.driving.mode(), &"thrown", "jumped out")
	await wait_until(func() -> bool: return yard.driving.mode() == &"foot", 60 * 8)
	assert_eq(yard.driving.mode(), &"foot", "and on their feet")
	var lost := before - yard.rider.health
	assert_true(lost > 0.0 and lost <= Driving.BAIL_HURT + 1.0, "a small knock (%.1f)" % lost)
	return true


func test_a_repair_makes_it_new() -> bool:
	var car := await spawn(&"hatchback", Vector3(0, 0, -20))
	await board(car)
	for n in 5:
		car.add_damage(VehicleHealth.REFERENCE_KMH)
	await wait_physics_frames(2)
	assert_eq(car.body.stage(), VehicleHealth.Stage.SMOKING, "smoking after five")
	assert_eq(yard.wiring.effects.smoking(), 1, "and its engine smokes")
	car.repair()
	await wait_physics_frames(2)
	assert_eq(car.body.stage(), VehicleHealth.Stage.CLEAN, "repaired")
	assert_eq(car.model.damage_stage(), 0, "the model is clean")
	assert_eq(yard.wiring.effects.smoking(), 0, "and the smoke stops")
	return true
