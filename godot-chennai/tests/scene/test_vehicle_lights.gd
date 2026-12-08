extends TestCase
## Head, tail and brake lamps at night and in heavy rain (G-1801; owner, 8 Dec 2026): the player's
## car, bike and auto light the road ahead with one pool each and one real spot between them,
## traffic is lit without any light, everything is one MultiMesh draw, parked vehicles are dark.

var lights: VehicleLights


func before_each() -> void:
	lights = VehicleLights.new()
	root.add_child(lights)
	# Stepped by hand with a known night and rain, not from the running clock.
	lights.set_process(false)


func _driven(variant: StringName) -> Vehicle:
	var v := Vehicle.create(variant)
	root.add_child(v)
	v.take_controls()
	v.freeze = true
	return v


func test_lamps_come_on_at_night_and_in_heavy_rain_only() -> bool:
	assert_eq(VehicleLights.level_for(0.0, 0.0), 0.0, "off by day")
	assert_eq(VehicleLights.level_for(0.0, 0.3), 0.0, "off in a drizzle by day")
	assert_true(VehicleLights.level_for(0.0, 1.0) > 0.5, "on in heavy rain by day")
	assert_eq(VehicleLights.level_for(1.0, 0.0), 1.0, "full at night")
	return true


func test_the_players_car_bike_and_auto_light_the_road() -> bool:
	for variant: StringName in [&"hatch_a", &"motorbike", &"auto"]:
		var v := _driven(variant)
		lights.step(0.1, Vector3.ZERO, 1.0, 0.0)
		assert_eq(lights.lit_count(), 1, "%s is lit" % variant)
		var data := lights.instance_data(0)
		var shape := data[0]
		var extra := data[1]
		assert_true(extra.r >= 14.0, "%s throws a long pool ahead (%.1f m)" % [variant, extra.r])
		assert_true(shape.r < -0.6 and shape.g > 0.6, "%s: head lamps in front, tail behind" % variant)
		assert_true(lights.spot.visible, "%s has the one real headlight" % variant)
		var ahead := -lights.spot.global_basis.z
		assert_true(ahead.dot(-v.global_basis.z) > 0.95 and ahead.y < 0.0, "%s: aimed ahead and down (%s)" % [variant, ahead])
		root.remove_child(v)
		v.free()
	assert_true(VehicleLights.lamp_shape(VehicleCatalog.variant(&"motorbike").type).z == 0.0, "a bike has one lamp")
	assert_true(VehicleLights.lamp_shape(VehicleCatalog.variant(&"auto").type).z < -0.05, "an auto one head lamp, two tail lamps")
	assert_true(VehicleLights.lamp_shape(VehicleCatalog.variant(&"hatch_a").type).z > 0.4, "a car two of each")
	return true


func test_brake_lamps_follow_the_brake() -> bool:
	var v := _driven(&"hatch_a")
	v.set_controls(0.5, 0.0, 0.0)
	lights.step(0.1, Vector3.ZERO, 1.0, 0.0)
	assert_eq(lights.instance_data(0)[1].g, 0.0, "tail only while driving")
	v.set_controls(0.0, 0.0, 1.0)
	lights.step(0.1, Vector3.ZERO, 1.0, 0.0)
	assert_eq(lights.instance_data(0)[1].g, 1.0, "bright when braking")
	return true


func test_parked_vehicles_and_the_day_are_dark() -> bool:
	var v := _driven(&"hatch_a")
	lights.step(0.1, Vector3.ZERO, 0.0, 0.0)
	assert_eq(lights.lit_count(), 0, "nothing by day")
	assert_false(lights.spot.visible, "no real light by day")
	v.park()
	lights.step(0.1, Vector3.ZERO, 1.0, 0.0)
	assert_eq(lights.lit_count(), 0, "a parked vehicle is dark")
	assert_false(lights.spot.visible, "and has no headlight")
	return true


func test_traffic_is_lit_cheaply_near_the_camera_only() -> bool:
	var near := TrafficVehicleView.make(&"hatch_a", 0.5)
	var mid := TrafficVehicleView.make(&"hatch_a", 0.5)
	var far := TrafficVehicleView.make(&"hatch_a", 0.5)
	for t: Array in [[near, 10.0], [mid, 60.0], [far, 200.0]]:
		var view: TrafficVehicleView = t[0]
		root.add_child(view)
		view.set_pose(Vector3(0.0, 0.0, -float(t[1])), 0.0, 8.0, 0.1, float(t[1]))
	lights.step(0.1, Vector3.ZERO, 1.0, 0.0)
	assert_eq(lights.lit_count(), 2, "the far one is not drawn")
	var pools := 0
	for i in lights.lit_count():
		pools += 1 if lights.instance_data(i)[1].r > 0.0 else 0
	assert_eq(pools, 1, "only the near one casts a road pool")
	assert_false(lights.spot.visible, "traffic gets no real light")
	assert_eq(lights.get_child_count(), 2, "one MultiMesh draw and one light in all")
	# Slowing shows the brake lamps.
	near.set_pose(Vector3(0.0, 0.0, -10.0), 0.0, 4.0, 0.1, 10.0)
	lights.step(0.1, Vector3.ZERO, 1.0, 0.0)
	var braking := 0.0
	for i in lights.lit_count():
		braking += lights.instance_data(i)[1].g
	assert_eq(braking, 1.0, "the slowing car brakes")
	assert_eq(lights.spot.light_cull_mask & ChunkBuilder.RENDER_LAYER, 0, "the real headlight skips the chunk meshes (G-259)")
	return true
