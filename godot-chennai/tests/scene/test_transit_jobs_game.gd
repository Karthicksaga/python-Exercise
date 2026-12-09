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
	await _carjacked_route_bus_keeps_its_sign()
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
	# Again on the loaded ground (the player may have dropped while the streets were coming in).
	main.rig.place(WorldOrigin.to_scene(at, 0.3), 0.0)
	await wait_physics_frames(30)
	var ctx := main.rig.controls.action_context
	var state := func() -> String:
		var feet := WorldOrigin.to_world(main.rig.body.global_position)
		return "label '%s', on foot %s, %.1f m from the depot at height %.1f, ready %s, driving %s, rail %s, busy %s" % [ctx.label(), main.rig.body.is_on_foot(), feet.distance_to(at), main.rig.body.global_position.y, main.world.world_ready_around(at), main.play_wiring.driving.mode(), main.railway.state, jobs._busy_elsewhere()]
	assert_true(await wait_until(func() -> bool: return ctx.label() == Tr.t("tjob.act.bus"), 120), "ACTION reads BUS JOB at the depot (%s)" % state.call())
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
	# The drive is scripted, so the traffic is thinned: a queue at a junction ahead of the last stop (cars
	# giving way to each other, 0 m/s for 25 s) outlasted the drive's patience on a slow runner (CI, 30 Nov).
	main.life.traffic_cap = 14
	main.life.population.traffic_cap = 14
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
	# G-860: the job's bus gets the same destination board a traffic bus on this route shows (a
	# plain `Vehicle`, not a `TrafficVehicleView`, has no sign of its own otherwise).
	assert_true(bus.route_sign != null and bus.route_sign.visible, "the job's bus shows a destination board")
	assert_eq(bus.route_sign.ref_text(), route.ref, "the route's number on the board")
	var pages := bus.route_sign.pages()
	var dest_head := pages[0] if not pages.is_empty() else bus.route_sign.destination_text()
	assert_contains(dest_head, route.to_name, "and its destination")
	var drv := TransitJobDriver.new(main)
	# Stop 1 (Thousand Lights): in the bay, doors, dwell.
	assert_true(await drv.drive_to_stop(0), "drove to the first stop: %s" % [drv.notes])
	assert_true(await drv.serve(0), "served it: %s" % [drv.notes])
	var seated_at := await _boarders_sit(bus, drv)
	var seated_before := jobs.passengers.aboard()
	# Between stops: DOORS pressed while moving is refused and costs (the driver presses it once
	# the bus goes faster than 2 m/s).
	drv.press_doors_moving = true
	var reached := await drv.drive_to_stop(1)
	assert_true(drv.pressed_moving, "DOORS pressed while moving")
	assert_true(_types(jobs.events_seen, "doors_refused").size() == 1, "refused: the doors stay shut")
	var cost := _types(jobs.events_seen, "scored").filter(func(e: Dictionary) -> bool: return int(e["points"]) == -BusRouteShift.DOORS_MOVING_PENALTY)
	assert_eq(cost.size(), 1, "and it cost %d points, with the reason on the HUD" % BusRouteShift.DOORS_MOVING_PENALTY)
	assert_true(reached, "drove to the second stop: %s" % [drv.notes])
	_riders_keep_their_places(bus, seated_at)
	assert_true(await drv.serve(1), "served it: %s" % [drv.notes])
	await _alighters_leave(seated_before)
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
	var scored := _types(jobs.events_seen, "scored").map(func(e: Dictionary) -> String: return "%+d %s" % [int(e["points"]), String(e["why"])])
	if assert_eq(served.size(), 3, "three stops served"):
		assert_eq(int(served[0]["dwell"]), BusRouteShift.DWELL_POINTS, "the first dwell waited out (%s; %s)" % [scored, drv.notes])
		assert_eq(int(served[1]["dwell"]), BusRouteShift.DWELL_POINTS, "the second too (%s; %s)" % [scored, drv.notes])
		assert_eq(int(served[2]["dwell"]), 0, "doors shut early: no dwell points")
	assert_true(_types(jobs.events_seen, "boarded").size() > 0, "passengers boarded")
	assert_true(_types(jobs.events_seen, "skipped").is_empty(), "no stop skipped")
	if assert_eq(finished.size(), 1, "the job finished"):
		var r := finished[0]
		print("[transit-jobs test] bus result %s; scored %s; %s" % [r, scored, drv.notes])
		assert_true(int(r["score"]) > 0 and int(r["score"]) < int(r["max"]), "a score below the most (%d of %d)" % [int(r["score"]), int(r["max"])])
		assert_true(int(r["fares"]) > 0, "fares collected (₹%d)" % int(r["fares"]))
		assert_eq(money.session.runner.balance() - before, int(r["pay"]), "paid ₹%d" % int(r["pay"]))
		assert_true(jobs.card.visible, "the result card shows")
		assert_contains(jobs._card_title.text, "done", "with the result")
	assert_false(jobs.running(), "the job is over")
	assert_true(bus.route_sign == null or not bus.route_sign.visible, "the board goes blank once the job ends")
	if jobs.running():
		jobs.quit()
	jobs.close_card()
	d.handbrake = false
	assert_true(d.exit(), "out of the bus")
	await wait_until(func() -> bool: return d.mode() == &"foot", 60 * 10)


## G-790: the people who boarded at the first stop are drawn inside the bus, each on a seat of the
## bus's own manifest (hip height on the seat, none on another's seat), they ride with the bus, none
## stands in the floor, and the one who alights at the next stop leaves by the door.
func _boarders_sit(bus: Vehicle, drv: TransitJobDriver) -> Dictionary[int, Vector3]:
	var people := jobs.passengers
	var mark: Dictionary[int, Vector3] = {}
	if not assert_true(people != null and people.bus == bus, "the job draws its people on the player's bus"):
		return mark
	await wait_physics_frames(60 * 8)
	var t := bus.type
	var boarded := _types(jobs.events_seen, "boarded").size()
	assert_true(boarded > 0, "somebody boarded at the first stop (%s)" % [drv.notes])
	assert_eq(people.aboard(), boarded, "everybody who boarded is drawn aboard")
	assert_eq(people.seated(), people.aboard(), "all of them sit (the bus has %d seats)" % t.seats.size())
	var floor_y := BusBoarding.floor_of(t)
	var used: Dictionary[int, bool] = {}
	for r in people.riders:
		if not r.settled or r.leaving:
			continue
		assert_true(r.seat >= 0 and r.seat < t.seats.size(), "rider on a real seat (%d)" % r.seat)
		assert_false(used.has(r.seat), "one rider to a seat (%d)" % r.seat)
		used[r.seat] = true
		assert_true(r.view.seat != null, "in the seated pose")
		var seat := t.seats[r.seat]
		var local := bus.model.global_transform.affine_inverse() * r.view.global_position + bus.model.position
		assert_true(absf(local.x) < 1.6 and absf(local.z) < 5.7, "inside the body (%s)" % [local])
		assert_true(absf(local.x - seat.x) < 0.05 and absf(local.z - seat.z) < 0.05, "on its seat (%s vs %s)" % [local, seat])
		assert_true(absf(local.y + BusBoarding.SEAT_HIP - seat.y) < 0.03, "hips at seat height (%.2f vs %.2f)" % [local.y + BusBoarding.SEAT_HIP, seat.y])
		assert_true(seat.y - BusBoarding.SEAT_HIP + 0.05 >= floor_y - 0.45 and local.y >= floor_y - 0.45, "not through the floor (feet origin %.2f, floor %.2f)" % [local.y, floor_y])
		mark[r.seat] = r.view.global_position - bus.global_position
	return mark


## G-790: who alights at the second stop stands up and walks out by the door (gone once out),
## and the rest, new boarders included, sit.
func _alighters_leave(before: int) -> void:
	await wait_physics_frames(60 * 8)
	var out := _types(jobs.events_seen, "alighted").size()
	var board := _types(jobs.events_seen, "boarded").size()
	assert_true(out > 0, "somebody alighted at the second stop")
	assert_eq(jobs.passengers.aboard(), board - out, "the people drawn aboard are those counted (%d on, %d off, was %d)" % [board, out, before])
	assert_eq(jobs.passengers.seated(), jobs.passengers.aboard(), "and all of them sit")
	for r in jobs.passengers.riders:
		assert_false(r.leaving, "nobody is left half-way out the door")


## They move with the bus: the same offset from it after it has driven to the next stop.
func _riders_keep_their_places(bus: Vehicle, mark: Dictionary[int, Vector3]) -> void:
	var kept := 0
	for r in jobs.passengers.riders:
		if r.settled and not r.leaving and mark.has(r.seat):
			var off := r.view.global_position - bus.global_position
			assert_true(off.distance_to(mark[r.seat]) < 0.5, "rider %d kept its place in the bus (moved %.2f m)" % [r.seat, off.distance_to(mark[r.seat])])
			kept += 1
	assert_true(kept > 0 and kept == mark.size(), "all %d riders still in their seats (%d)" % [mark.size(), kept])


## A route bus taken over leaves its route: no doors, stops or sign follow it any more.
func _taken_route_bus_leaves_its_route() -> void:
	var t := main.transit
	# In the game a bus taken with TAKE OVER reaches the transit layer through this signal.
	assert_true(main.carjacking != null and main.carjacking.bus_taken.is_connected(t.on_bus_taken), "Carjacking.bus_taken ends the route in the transit layer")
	if t.buses == null or t.buses.follows.is_empty():
		assert_true(false, "route buses run")
		return
	var id: int = t.buses.follows.keys()[0]
	# As the carjack does: the agent is held from the swap until the player sits at its wheel, so the
	# traffic never re-places it meanwhile (an agent let go would be recycled onto a route again).
	var traffic := main.life.population.traffic
	var agent := traffic.agents[id]
	t._queue(func(system: AgentSystem) -> void: system.hold(agent))
	await wait_physics_frames(4)
	t.on_bus_taken(id, 3)
	assert_true(await wait_until(func() -> bool: return not t.buses.follows.has(id), 60 * 3), "the taken bus is off its route")
	await wait_physics_frames(60 * 2)
	assert_false(t.buses.follows.has(id), "and stays off it while it is the player's")
	t._queue(func(system: AgentSystem) -> void: system.let_go(agent, true, main.life.focus_world()))
	await wait_physics_frames(4)


## A bus taken by force (G-615) keeps the destination board it was showing (G-860): the swap only
## changes who drives, never what a waiting passenger would have seen on the board.
func _carjacked_route_bus_keeps_its_sign() -> void:
	var t := main.transit
	if t.buses == null or t.buses.follows.is_empty():
		assert_true(false, "route buses run")
		return
	var id: int = t.buses.follows.keys()[0]
	var view: TrafficVehicleView = main.life.views[id]
	if not assert_true(await wait_until(func() -> bool: return view.route_sign != null and view.route_sign.visible, 60 * 3), "the AI bus shows a destination board"):
		return
	var ref := view.route_sign.ref_text()
	var dest := view.route_sign.destination_text()
	main.carjacking.call(&"_swap", id)
	var taken: Vehicle = main.carjacking.vehicle
	if not assert_true(taken != null, "the bus was swapped in"):
		return
	assert_true(taken.route_sign != null and taken.route_sign.visible, "the taken bus keeps a destination board")
	assert_eq(taken.route_sign.ref_text(), ref, "the same route number")
	assert_eq(taken.route_sign.destination_text(), dest, "the same destination, Tamil above English")
	main.carjacking.call(&"_undo")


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
	var map_on_foot := money.hud.minimap.visible
	if not assert_true(rail.take_cab(), "DRIVE: into the cab"):
		return
	var drv := TransitJobDriver.new(main)
	await wait_physics_frames(4)
	assert_true(_types(jobs.events_seen, "started").size() == 1, "the job took the cab")
	# G-623: in the cab the corner map gives its place to the cab's score and signal lines, and the
	# railway's toast keeps between the job panel and those lines (it covered both).
	assert_false(money.hud.minimap.visible, "no corner map in the cab")
	rail.hud.show_toast("You are driving to Tambaram. Raise the lever when the doors close; stop at the red STOP board.", 1.0)
	await wait_frames(3)
	var toast := rail.hud.toast.get_global_rect()
	assert_false(toast.intersects(jobs.panel.get_global_rect()), "the cab's toast %s clear of the job panel %s" % [toast, jobs.panel.get_global_rect()])
	assert_false(toast.intersects(rail.hud.score.get_global_rect()), "and of the score line %s" % rail.hud.score.get_global_rect())
	assert_false(toast.intersects(rail.hud.signal_chip.get_global_rect()), "and of the signal line %s" % rail.hud.signal_chip.get_global_rect())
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
		await wait_physics_frames(4)
		assert_eq(money.hud.minimap.visible, map_on_foot, "the corner map is back out of the cab")
