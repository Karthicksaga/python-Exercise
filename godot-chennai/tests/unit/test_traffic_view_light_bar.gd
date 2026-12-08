extends TestCase
## Ambient traffic's light bar (detail-audit `FINDINGS.md` item 4): `TrafficVehicleView.make` left
## a background police car or ambulance's beacon material at `VehicleModel.BEACON_OFF` forever,
## since nothing outside `PoliceWiring`'s own pursuit path (`police_wiring.gd:552`) or the
## player's own siren toggle (`vehicle.gd`) ever called `flash_beacons` on it. Ambient traffic now
## flashes its own light bar continuously (no "responding" vs. "patrol" flag exists yet to gate
## it on; `_process` is called directly here, in game time, never the wall clock).

const STEP := 1.0 / 60.0


func test_ambient_police_and_ambulance_traffic_flash_their_own_light_bar() -> bool:
	for look: StringName in [&"police", &"ambulance"]:
		var v := TrafficVehicleView.make(look, 0.0)
		root.add_child(v)
		assert_true(v.model.has_light_bar(), "%s has a light bar to flash" % look)
		assert_true(v.auto_flash_beacons, "%s's view flashes on its own by default" % look)
		var seen_red := false
		var seen_blue := false
		for i in 60:
			v._process(STEP * 6.0)
			assert_true(v.model.beacons_lit(), "%s's light bar is always lit (one colour or the other)" % look)
			match v.model.lit_colour():
				0:
					seen_red = true
				1:
					seen_blue = true
		assert_true(seen_red and seen_blue, "%s's light bar strobes between red and blue" % look)
		v.queue_free()
	return true


func test_a_view_police_wiring_drives_itself_does_not_also_self_flash() -> bool:
	# `PoliceWiring` keeps sole control of its own fleet's light bars (chase, parked, and off once
	# abandoned, item 2's fix): a view it builds (`_new_view`) must not also flash on its own, or
	# the two drivers would fight over the same beacon material.
	var v := TrafficVehicleView.make(&"police", 0.0, false, true)
	v.auto_flash_beacons = false
	root.add_child(v)
	assert_true(v.model.has_light_bar(), "a police car has a light bar")
	for i in 30:
		v._process(STEP * 6.0)
		assert_false(v.model.beacons_lit(), "no self-driven flash while something else owns the beacons")
	v.queue_free()
	return true


func test_an_ordinary_car_has_no_light_bar_to_flash() -> bool:
	var v := TrafficVehicleView.make(&"hatchback", 0.0)
	root.add_child(v)
	assert_false(v.model.has_light_bar(), "an ordinary car has no beacon material")
	for i in 10:
		v._process(STEP * 6.0)
		assert_false(v.model.beacons_lit(), "nothing to light")
	v.queue_free()
	return true
