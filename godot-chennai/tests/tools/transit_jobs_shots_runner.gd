extends Node
## The work of `transit_jobs_shots.gd`, loaded once the autoloads exist (a SceneTree script is
## compiled before them). Drives with `TransitJobDriver` like the scene test. Not a test.

const MAIN := "res://src/app/main.tscn"

var main: Main


func _shot(path: String) -> void:
	for i in 8:
		await get_tree().process_frame
	var image := get_tree().root.get_texture().get_image()
	print("screenshot %s (%dx%d): %s" % [path, image.get_width(), image.get_height(), error_string(image.save_png(path))])


func _wait(frames: int) -> void:
	for i in frames:
		await get_tree().physics_frame


func _until(condition: Callable, frames: int) -> bool:
	for i in frames:
		if bool(condition.call()):
			return true
		await get_tree().physics_frame
	return bool(condition.call())


func run(out: String) -> void:
	_out = out
	DirAccess.make_dir_recursive_absolute(out.get_base_dir())
	GameLoop.clock.hour = 10.5
	Weather.set_raining(false, true, false)
	await get_tree().process_frame
	main = (load(MAIN) as PackedScene).instantiate()
	get_tree().root.add_child(main)
	await _until(func() -> bool: return main.state == &"title" or main.state == &"failed", 60 * 240)
	main.play()
	await _wait(60)
	var jobs := main.transit_jobs
	var depot: TransitJobs.Depot = null
	for d in jobs.depots:
		if d.id == "bus-21g-guindy":
			depot = d
	# 1. The depot's card.
	var at := depot.position()
	WorldOrigin.recentre(at.x, at.y)
	main.rig.place(WorldOrigin.to_scene(at + Vector2(0, 3), 0.3), 0.0)
	await _until(func() -> bool: return main.world.world_ready_around(at), 60 * 60)
	await _wait(120)
	await _shot(out + "_ring.png")
	jobs.open_offer(depot)
	await _shot(out + "_card.png")
	jobs.close_card()
	# 2. A three-stop stretch on Anna Salai: the bay, the doors, people boarding.
	var net := main.transit.network
	var route := TransitJobs.find_route(net, "21G")
	# On Anna Salai (Thousand Lights, TVS, Spencer Plaza): level street, stops 230-450 m apart.
	var first := TransitJobs.stop_number_named(net, route, "Thousand Lights")
	var last := first + 2
	while TransitJobs.merged_stops(route, first, last).size() < 3 and last < route.stops.size() - 1:
		last += 1
	jobs.start_shift(TransitJobs.bus_shift(net, route, first, last, 10.5), route)
	await _wait(30)
	jobs._place_job_bus(0)
	await _wait(30)
	var bus := jobs.job_bus
	var side := bus.global_basis.x * (-1.0 if bus.type.entry.point.x < 0.0 else 1.0)
	main.rig.place(WorldOrigin.to_scene(TransitJobsLayer.front_door(bus), bus.global_position.y + 0.3) + side * 1.2, bus.yaw())
	await _wait(10)
	var d := main.play_wiring.driving
	d.reverse_on_hold = false
	d.enter(bus)
	await _until(func() -> bool: return d.mode() == &"driving", 60 * 20)
	var drv := TransitJobDriver.new(main)
	await drv.drive_to_stop(0)
	jobs.press_doors()
	await _wait(150)
	await _shot(out + "_bus_stop.png")
	await _until(func() -> bool: return jobs.shift.results.size() > 0 and bool(jobs.shift.results[0].get("ready", false)), 60 * 40)
	jobs.press_doors()
	d.handbrake = false
	# On to the next two stops; a picture part way, and one whenever the driver is stuck.
	for k: int in [1, 2]:
		var ok := await drv.drive_to_stop(k, 0.0, 60 * 90)
		if not ok:
			await _shot(out + "_bus_stuck_%d.png" % k)
			break
		await drv.serve(k, k == 2)
		if k == 1:
			await _shot(out + "_bus_stop2.png")
	await _wait(30)
	await _shot(out + "_bus_done.png")
	d.handbrake = false
	jobs.quit()
	d.exit()
	await _until(func() -> bool: return d.mode() == &"foot", 60 * 10)
	print("[transit-jobs shots] bus notes %s" % [drv.notes])
	# 3. Steal a bus: the nearest bus in traffic stops for the player; TAKE OVER from its right.
	await _steal()
	# 4. The train job from Egmore: at the first platform, from the cab.
	await _train(out)
	await _wait(10)


var _out := ""


func _steal() -> void:
	var life := main.life
	var jack := main.carjacking
	var traffic := life.population.traffic
	# Lambdas capture locals by value: the pick goes through an array.
	var pick: Array[AgentSystem.Agent] = []
	var found := await _until(func() -> bool:
		var focus := life.focus_world()
		var best := 300.0
		pick.clear()
		for a in traffic.agents:
			if a.active and traffic.kinds[a.kind].group == &"bus" and a.speed > 2.0 and a.pos.distance_to(focus) < best:
				best = a.pos.distance_to(focus)
				pick.clear()
				pick.append(a)
		return not pick.is_empty(), 60 * 60)
	if not found:
		print("[transit-jobs shots] no bus in traffic near: no steal shot")
		return
	var bus := pick[0]
	var f := Vector2(-sin(bus.heading), -cos(bus.heading))
	main.rig.place(WorldOrigin.to_scene(bus.pos + f * 18.0, bus.y + 0.1), bus.heading + PI)
	if not await _until(func() -> bool: return bus.speed < 0.5, 60 * 15):
		print("[transit-jobs shots] the bus did not stop")
		return
	var k := traffic.kinds[bus.kind]
	var ctx := main.rig.controls.action_context
	var offered := await _until(func() -> bool:
		var right := Vector2(cos(bus.heading), -sin(bus.heading))
		main.rig.place(WorldOrigin.to_scene(bus.pos + right * (k.half_width + 0.9), bus.y + 0.1), bus.heading)
		return ctx.label() == Tr.t("act.take_over"), 60 * 4)
	if not offered:
		print("[transit-jobs shots] TAKE OVER not offered (%s)" % ctx.label())
		return
	# A standing bus is swapped in as soon as the player is beside it; ACTION then gets in (and
	# pulls the driver out). A moving one would be asked for by its id.
	if jack.vehicle != null and jack.vehicle.type.kind == &"bus":
		ctx.trigger()
	else:
		jack.request(bus.id)
	await _until(func() -> bool: return int(jack.stats["buses"]) > 0, 60 * 20)
	await _wait(40)
	await _shot(_out + "_steal.png")
	print("[transit-jobs shots] stolen: %s" % [jack.stats])
	await _until(func() -> bool: return main.play_wiring.driving.mode() == &"driving", 60 * 20)
	await _wait(60)
	await _shot(_out + "_steal_drive.png")
	main.play_wiring.driving.exit()
	await _until(func() -> bool: return main.play_wiring.driving.mode() == &"foot", 60 * 10)


func _train(out: String) -> void:
	var jobs := main.transit_jobs
	var rail := main.railway
	var line := rail.network.line("beach-tambaram")
	var egmore := TransitJobs.line_stop(line, "Chennai Egmore")
	jobs.start_train(TrainRunJob.make(line, egmore, egmore + 2))
	var half := rail.models.train_length(line.train_type) / 2.0
	var stop := line.stops[egmore]
	var p := line.path.beside(stop.s + half - 4.0, stop.side * RailRules.platform_offset(stop))
	WorldOrigin.recentre(p.x, p.y)
	main.rig.place(WorldOrigin.to_scene(p, line.height_at(stop.s) + RailRules.PLATFORM_HEIGHT + 0.1), line.path.at(stop.s).yaw)
	await _until(func() -> bool: return main.world.world_ready_around(p), 60 * 60)
	await _until(func() -> bool: return rail.stations_view.shown() > 0, 60 * 30)
	await _wait(30)
	for tr in line.trains(rail.clock):
		if tr.state.stopped_at == egmore and tr.state.dwell_left < 12.0:
			rail.advance(tr.state.dwell_left + 1.0)
	var wait := line.next_arrival(egmore, rail.clock)
	if wait > 4.0:
		rail.advance(wait - 4.0)
	await _until(func() -> bool:
		for tr in line.trains(rail.clock):
			if tr.state.stopped_at == egmore:
				return true
		return false, 60 * 30)
	await _wait(30)
	await _shot(out + "_train_platform.png")
	if not rail.take_cab():
		print("[transit-jobs shots] no cab")
		return
	var drv := TransitJobDriver.new(main)
	await _wait(60)
	await _shot(out + "_train_start.png")
	await drv.drive_cab_to_next()
	await _wait(30)
	await _shot(out + "_train.png")
	print("[transit-jobs shots] train notes %s, job %s" % [drv.notes, jobs.train.result() if jobs.train != null else {}])
