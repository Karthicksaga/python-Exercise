extends YardTest
## The handbrake (G-575, the HB button of the Marina controls prototype): held, it locks the rear
## wheels and brakes harder than coasting, with GAS refused to the rear wheels, and it lets go with
## the button. Pure effect on a real vehicle in the yard, in game time.


func test_handbrake_stops_a_rolling_car_faster_than_coasting() -> bool:
	var car := await spawn(&"hatchback", Vector3(0, 0, 0))
	assert_true(await board(car), "boarded")
	var d := yard.driving
	# With the handbrake: the speed lost in a second of rolling at about 15 m/s.
	await hold_gas(3.0)
	var v0 := car.forward_speed()
	d.handbrake = true
	await wait_game_seconds(1.0)
	var lost_held := v0 - car.forward_speed()
	assert_true(car.handbrake, "the vehicle knows it is on")
	d.handbrake = false
	await wait_game_seconds(2.0)
	# Without: the same from the same kind of speed.
	await hold_gas(3.0)
	var w0 := car.forward_speed()
	await wait_game_seconds(1.0)
	var lost_coast := w0 - car.forward_speed()
	assert_true(v0 > 8.0 and w0 > 8.0, "rolling both times (%.1f, %.1f m/s)" % [v0, w0])
	assert_true(lost_held > lost_coast * 2.0, "the handbrake lost %.1f m/s in a second, coasting %.1f" % [lost_held, lost_coast])
	assert_false(car.handbrake, "and it is off when let go")
	return true


func test_getting_out_lets_the_handbrake_go() -> bool:
	var car := await spawn(&"hatchback", Vector3(0, 0, 0))
	assert_true(await board(car), "boarded")
	yard.driving.handbrake = true
	await wait_physics_frames(3)
	assert_true(car.handbrake, "on")
	car.park()
	assert_false(car.handbrake, "parking releases it (the parked car's own brake holds it)")
	return true
