extends TestCase
## The bus and train side jobs in the real game (G-615…G-619), in game time, on one game load:
## - the Guindy depot of route 21G: ACTION reads BUS JOB, the plate card's START makes the whole
##   real Guindy → High Court shift with a bus waiting, no FAST TRAVEL during it, QUIT ends it;
## - a three-stop stretch of the 21G on Anna Salai (Thousand Lights → Spencer Plaza) driven by a
##   scripted driver through `Driving`: two stops served well (in the bay, doors only when
##   stopped, the dwell), one badly (12 m short of the pole, doors shut early), doors refused
##   while moving; pay, a medal and the result card;
## - a taken route bus leaves its route (`TransitLayer.on_bus_taken`);
## - the train job from Chennai Egmore on the Beach–Tambaram line: DRIVE the timetable's train,
##   stop on the marks at two platforms, timetable and score, pay.

const MAIN := preload("res://src/app/main.tscn")
const LOAD_FRAMES := 60 * 240
const LINE := "beach-tambaram"

var main: Main
var jobs: TransitJobsLayer
var _old_hour: float
var _old_origin: Vector2


func before_each() -> void:
	_old_hour = GameLoop.clock.hour
	_old_origin = Vector2(WorldOrigin.origin_x, WorldOrigin.origin_z)
	GameLoop.clock.hour = 11.0
	Weather.set_raining(false, true, false)


func _restore() -> void:
	tree.paused = false
	if main != null:
		main.queue_free()
	await wait_frames(2)
	WorldOrigin.recentre(_old_origin.x, _old_origin.y)
	GameLoop.clock.hour = _old_hour
	Sound.suspend()


func _types(events: Array[Dictionary], kind: String) -> Array[Dictionary]:
	return events.filter(func(e: Dictionary) -> bool: return String(e["type"]) == kind)


func _button(box: Node, text: String) -> Button:
	for b in box.get_children():
		if b is Button and (b as Button).text == text:
			return b as Button
	return null


func test_bus_route_and_train_side_jobs_in_the_game() -> bool:
	main = MAIN.instantiate()
	root.add_child(main)
	var loaded := await wait_until(func() -> bool: return main.state in [&"title", &"failed"], LOAD_FRAMES)
	if not check(loaded and main.state == &"title", "the game loaded (state %s)" % main.state):
		await _restore()
		return false
	main.play()
	await wait_physics_frames(2)
	jobs = main.transit_jobs
	if not check(jobs != null and main.transit != null and main.railway != null, "the side jobs layer is in the game"):
		await _restore()
		return false
	assert_eq(jobs.depots.size(), 4, "four depots on the map (two bus, two train)")
	await _depot_card_and_no_fast_travel()
	await _three_stop_route()
	await _taken_route_bus_leaves_its_route()
	await _train_two_platforms()
	await _restore()
	return true


## The Guindy depot: BUS JOB, the card, START, no fast travel, QUIT.
func _depot_card_and_no_fast_travel() -> void:
	var depot: TransitJobs.Depot = null
	for d in jobs.depots:
		if d.id == "bus-21g-guindy":
			depot = d
	if not assert_true(depot != null, "the Guindy depot of the 21G"):
		return
	var at := depot.position()
	WorldOrigin.recentre(at.x, at.y)
	main.rig.place(WorldOrigin.to_scene(at, 0.3), 0.0)
	await main.world.wait_ready_around(at, -1.0, 60 * 60)
	await wait_physics_frames(30)
	var ctx := main.rig.controls.action_context
	assert_true(await wait_until(func() -> bool: return ctx.label() == Tr.t("tjob.act.bus"), 120), "ACTION reads BUS JOB at the depot (%s)" % ctx.label())
	assert_eq(jobs.depot_markers(at, INF).size(), 4, "the depots are on the maps")
	assert_true(jobs.depot_entrances(at).size() >= 1, "its ring is drawn")
	assert_true(ctx.trigger(), "pressed")
	assert_true(jobs.card.visible, "the plate card opens")
	assert_contains(jobs._card_body.text, "bay", "with the rules")
	var start := _button(jobs._card_buttons, Tr.t("tjob.start"))
	if not assert_true(start != null, "START on the card"):
		return
	start.pressed.emit()
	if not assert_true(jobs.shift != null, "START makes the shift from the transit data"):
		return
	assert_eq(jobs.shift.stops[0].name, "Guindy", "from Guindy")
	assert_eq(jobs.shift.stops[jobs.shift.count() - 1].name, "High Court", "to the High Court stop")
	assert_true(jobs.job_bus != null and jobs.job_bus.is_inside_tree(), "a bus waits before the first stop")
	assert_true(jobs.job_bus.global_position.distance_to(WorldOrigin.to_scene(jobs.shift.stops[0].position(), 0.0)) < 60.0, "near it")
	assert_true(main.transit._job_on(), "the transit layer knows a job runs")
	assert_false(TransitJobs.allows_fast_travel(main.transit._job_on()), "no FAST TRAVEL during the job")
	assert_false(ctx.label() == Tr.t("tjob.act.bus"), "no second job offered while one runs")
	jobs.quit()
	await wait_physics_frames(4)
	assert_false(jobs.running(), "QUIT ends it")
	assert_false(main.transit._job_on(), "fast travel is allowed again")
	assert_false(jobs.panel.visible, "the job panel is gone")


## A three-stop stretch of the 21G on Anna Salai: two good stops, one bad.
func _three_stop_route() -> void:
	var net := main.transit.network
	var route := TransitJobs.find_route(net, "21G")
	if not assert_true(route != null, "the 21G is in the data"):
		return
	# On Anna Salai (Thousand Lights, TVS, Spencer Plaza): level street, stops 230-450 m apart.
	var first := TransitJobs.stop_number_named(net, route, "Thousand Lights")
	var last := first + 2
	while TransitJobs.merged_stops(route, first, last).size() < 3 and last < route.stops.size() - 1:
		last += 1
	var shift := TransitJobs.bus_shift(net, route, first, last, 11.0)
	if not assert_true(shift != null and shift.count() == 3, "a three-stop shift"):
		return
	var money := main.find_child("MissionsLayer", false, false) as MissionsLayer
	var before := money.session.runner.balance()
	var finished: Array[Dictionary] = []
	jobs.job_finished.connect(func(r: Dictionary) -> void: finished.append(r), CONNECT_ONE_SHOT)
	jobs.start_shift(shift, route)
	var spot: Vector2 = jobs.bus_spot(0)["position"]
	WorldOrigin.recentre(spot.x, spot.y)
	await main.world.wait_ready_around(spot, -1.0, 60 * 60)
	jobs._place_job_bus(0)
	await wait_physics_frames(30)
	# In at the door and to the wheel.
	var bus := jobs.job_bus
	var door := TransitJobsLayer.front_door(bus)
	var side := bus.global_basis.x * (-1.0 if bus.type.entry.point.x < 0.0 else 1.0)
	main.rig.place(WorldOrigin.to_scene(door, bus.global_position.y + 0.3) + side * 1.2, bus.yaw())
	await wait_physics_frames(10)
	var d := main.play_wiring.driving
	d.reverse_on_hold = false
	assert_true(d.enter(bus), "getting into the job's bus")
	if not assert_true(await wait_until(func() -> bool: return d.mode() == &"driving" and d.vehicle == bus, 60 * 20), "at the wheel (%s)" % d.mode()):
		return
	await wait_physics_frames(6)
	assert_true(jobs.panel.visible, "the job panel shows")
	assert_true(jobs.doors_button.visible, "the DOORS plate shows")
	var line0 := (jobs.lines_box.get_child(0) as Label).text
	assert_contains(line0, "Stop 1/3", "the HUD names the next stop: %s" % line0)
	var drv := TransitJobDriver.new(main)
	# Stop 1 (Thousand Lights): in the bay, doors, dwell.
	assert_true(await drv.drive_to_stop(0), "drove to the first stop: %s" % [drv.notes])
	assert_true(await drv.serve(0), "served it: %s" % [drv.notes])
	# Between stops: DOORS pressed while moving is refused and costs (the driver presses it once
	# the bus goes faster than 2 m/s).
	drv.press_doors_moving = true
	var reached := await drv.drive_to_stop(1)
	assert_true(drv.pressed_moving, "DOORS pressed while moving")
	assert_true(_types(jobs.events_seen, "doors_refused").size() == 1, "refused: the doors stay shut")
	var cost := _types(jobs.events_seen, "scored").filter(func(e: Dictionary) -> bool: return int(e["points"]) == -BusRouteShift.DOORS_MOVING_PENALTY)
	assert_eq(cost.size(), 1, "and it cost %d points, with the reason on the HUD" % BusRouteShift.DOORS_MOVING_PENALTY)
	assert_true(reached, "drove to the second stop: %s" % [drv.notes])
	assert_true(await drv.serve(1), "served it: %s" % [drv.notes])
	# Stop 3: badly, 12 m short of the pole and the doors shut after a second.
	assert_true(await drv.drive_to_stop(2, 12.0), "drove (short) to the last stop: %s" % [drv.notes])
	await drv.serve(2, true)
	await wait_physics_frames(4)
	var arrived := _types(jobs.events_seen, "arrived")
	if assert_eq(arrived.size(), 3, "arrived at three stops (%s)" % [drv.notes]):
		for i in 2:
			assert_eq(int(arrived[i]["bay"]), BusRouteShift.BAY_POINTS, "stop %d in the bay (%.1f m, kerb %s)" % [i + 1, float(arrived[i]["distance"]), arrived[i]["kerb"]])
			assert_true(bool(arrived[i]["kerb"]), "stop %d: the pole on the kerb side" % [i + 1])
		assert_true(int(arrived[2]["bay"]) < BusRouteShift.BAY_POINTS / 2, "the last stop scored less for the bay (%d, %.1f m)" % [int(arrived[2]["bay"]), float(arrived[2]["distance"])])
	var served := _types(jobs.events_seen, "served")
	if assert_eq(served.size(), 3, "three stops served"):
		assert_eq(int(served[0]["dwell"]), BusRouteShift.DWELL_POINTS, "the first dwell waited out")
		assert_eq(int(served[1]["dwell"]), BusRouteShift.DWELL_POINTS, "the second too")
		assert_eq(int(served[2]["dwell"]), 0, "doors shut early: no dwell points")
	assert_true(_types(jobs.events_seen, "boarded").size() > 0, "passengers boarded")
	assert_true(_types(jobs.events_seen, "skipped").is_empty(), "no stop skipped")
	if assert_eq(finished.size(), 1, "the job finished"):
		var r := finished[0]
		print("[transit-jobs test] bus result %s; %s" % [r, drv.notes])
		assert_true(int(r["score"]) > 0 and int(r["score"]) < int(r["max"]), "a score below the most (%d of %d)" % [int(r["score"]), int(r["max"])])
		assert_true(int(r["fares"]) > 0, "fares collected (₹%d)" % int(r["fares"]))
		assert_eq(money.session.runner.balance() - before, int(r["pay"]), "paid ₹%d" % int(r["pay"]))
		assert_true(jobs.card.visible, "the result card shows")
		assert_contains(jobs._card_title.text, "done", "with the result")
	assert_false(jobs.running(), "the job is over")
	if jobs.running():
		jobs.quit()
	jobs.close_card()
	d.handbrake = false
	assert_true(d.exit(), "out of the bus")
	await wait_until(func() -> bool: return d.mode() == &"foot", 60 * 10)


## A route bus taken over leaves its route: no doors, stops or sign follow it any more.
func _taken_route_bus_leaves_its_route() -> void:
	var t := main.transit
	if t.buses == null or t.buses.follows.is_empty():
		assert_true(false, "route buses run")
		return
	var id: int = t.buses.follows.keys()[0]
	t.on_bus_taken(id, 3)
	assert_true(await wait_until(func() -> bool: return not t.buses.follows.has(id), 60 * 3), "the taken bus is off its route")


## The train job from Chennai Egmore: two platforms.
func _train_two_platforms() -> void:
	var rail := main.railway
	var line := rail.network.line(LINE)
	if not assert_true(line != null, "the Beach–Tambaram line"):
		return
	var egmore := TransitJobs.line_stop(line, "Chennai Egmore")
	assert_eq(line.stops[line.stops.size() - 1].name, "Tambaram", "the line reaches Tambaram in the data")
	var job := TrainRunJob.make(line, egmore, egmore + 2)
	var money := main.find_child("MissionsLayer", false, false) as MissionsLayer
	var before := money.session.runner.balance()
	var finished: Array[Dictionary] = []
	jobs.job_finished.connect(func(r: Dictionary) -> void: finished.append(r), CONNECT_ONE_SHOT)
	jobs.start_train(job)
	await wait_physics_frames(4)
	assert_true(jobs.panel.visible, "the train job's panel shows")
	assert_contains((jobs.lines_box.get_child(0) as Label).text, "Chennai Egmore", "it says where to take the train")
	# Onto the platform by the front cab, the next train in, DRIVE.
	var half := rail.models.train_length(line.train_type) / 2.0
	var stop := line.stops[egmore]
	var p := line.path.beside(stop.s + half - 4.0, stop.side * RailRules.platform_offset(stop))
	WorldOrigin.recentre(p.x, p.y)
	main.rig.place(WorldOrigin.to_scene(p, line.height_at(stop.s) + RailRules.PLATFORM_HEIGHT + 0.1), line.path.at(stop.s).yaw)
	await main.world.wait_ready_around(p, -1.0, 60 * 60)
	await wait_until(func() -> bool: return rail.stations_view.shown() > 0, 60 * 30)
	await wait_physics_frames(30)
	for tr in line.trains(rail.clock):
		if tr.state.stopped_at == egmore and tr.state.dwell_left < 12.0:
			rail.advance(tr.state.dwell_left + 1.0)
	var wait := line.next_arrival(egmore, rail.clock)
	if wait > 4.0:
		rail.advance(wait - 4.0)
	assert_true(await wait_until(func() -> bool:
		for tr in line.trains(rail.clock):
			if tr.state.stopped_at == egmore:
				return true
		return false, 60 * 30), "a train stands at Egmore")
	await wait_physics_frames(30)
	if not assert_true(rail.take_cab(), "DRIVE: into the cab"):
		return
	var drv := TransitJobDriver.new(main)
	await wait_physics_frames(4)
	assert_true(_types(jobs.events_seen, "started").size() == 1, "the job took the cab")
	assert_true(await drv.drive_cab_to_next(), "to the first platform: %s" % [drv.notes])
	assert_eq(job.stops_made, 1, "one platform")
	assert_true(await drv.drive_cab_to_next(), "to the second platform: %s" % [drv.notes])
	await wait_physics_frames(4)
	if assert_eq(finished.size(), 1, "the train job finished at the second platform"):
		var r := finished[0]
		print("[transit-jobs test] train result %s; arrivals %s" % [r, job.arrivals])
		assert_eq(int(r["stops"]), 2, "two stops made")
		assert_true(float(r["share"]) > 0.5, "a good run (share %.2f)" % float(r["share"]))
		assert_true(int(r["pay"]) > 0, "paid")
		assert_eq(money.session.runner.balance() - before, int(r["pay"]), "paid ₹%d" % int(r["pay"]))
		assert_true(String(r["medal"]) != "", "a medal (%s)" % String(r["medal"]))
	assert_false(jobs.running(), "the job is over")
	jobs.close_card()
	if rail.can_leave_cab():
		rail.leave_cab()
