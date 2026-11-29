extends Node
## The work of `theft_star_probe.gd`, loaded once the autoloads exist. Not a test.

const MAIN := "res://src/app/main.tscn"
const WATCH_SECONDS := 30.0

var main: Main
var frames := 0
var raised_log: Array[String] = []
var shouted_log: Array[String] = []


func _wait(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _until(condition: Callable, n: int) -> bool:
	for i in n:
		if bool(condition.call()):
			return true
		await get_tree().physics_frame
	return bool(condition.call())


func _physics_process(_dt: float) -> void:
	frames += 1


func _t() -> String:
	return "%.2fs" % (float(frames) / 60.0)


func run() -> void:
	GameLoop.clock.hour = 10.5
	Weather.set_raining(false, true, false)
	await get_tree().process_frame
	main = (load(MAIN) as PackedScene).instantiate()
	get_tree().root.add_child(main)
	await _until(func() -> bool: return main.state == &"title" or main.state == &"failed", 60 * 300)
	print("[theft] state %s" % main.state)
	main.play()
	await _wait(120)
	var police := main.combat.police
	police.wanted.raised.connect(func(stars: int, crime: String) -> void:
		var line := "%s raised to %d for %s; stack: %s" % [_t(), stars, crime, str(get_stack())]
		raised_log.append(line)
		print("[theft] " + line))
	police.witness_shouted.connect(func(crime: String, _at: Vector2, seconds: float) -> void:
		var line := "%s witness shouted (%s, report in %.0f s)" % [_t(), crime, seconds]
		shouted_log.append(line)
		print("[theft] " + line))
	print("[theft] at start: stars %d points %.2f cars %d" % [police.wanted.stars, police.wanted.points, police.cars().size()])
	if not OS.get_cmdline_user_args().has("--carjack-only"):
		await _parked(police)
	police.clear()
	await _wait(30)
	await _carjack(police)
	print("[theft] done. raised: %s" % [raised_log])


func _seen_now(police: PoliceWiring, at: Vector2) -> String:
	var by := police.bystanders_see.is_valid() and bool(police.bystanders_see.call(at))
	return "police_sees=%s bystanders=%s cars=%d officers=%d; %s" % [police._look(at), by, police.cars().size(), police.officers().size(), _witness_dump(police, at)]


## Who counts as a witness of `at`: each within CombatWiring.WITNESS_REACH, its distance and whether
## the line between is clear of buildings (the bystander test itself does not look).
func _witness_dump(police: PoliceWiring, at: Vector2) -> String:
	var parts: Array[String] = []
	for w in main.combat._witnesses:
		var dist := w.distance_to(at)
		if dist < CombatWiring.WITNESS_REACH:
			var clear := not police.line_clear.is_valid() or bool(police.line_clear.call(w, at))
			parts.append("%.1fm%s" % [dist, "" if clear else "(behind a wall)"])
	return "witnesses %d: %s" % [parts.size(), ", ".join(parts)]


func _watch(police: PoliceWiring, label: String) -> void:
	var start := frames
	var first_star := -1.0
	while float(frames - start) / 60.0 < WATCH_SECONDS:
		if police.wanted.stars > 0 and first_star < 0.0:
			first_star = float(frames - start) / 60.0
		await get_tree().physics_frame
	print("[theft] %s: first star after %s s, stars at %.0f s: %d, last_crime %s, witness reports pending %d" % [label, "%.2f" % first_star if first_star >= 0.0 else "never", WATCH_SECONDS, police.wanted.stars, police.last_crime, police.witness_reports.size()])


func _parked(police: PoliceWiring) -> void:
	var d := main.play_wiring.driving
	var parked := main.play_wiring.parked
	var focus := main.life.focus_world()
	await _until(func() -> bool: return parked.vehicles.size() > 0, 60 * 60)
	# The nearest parked vehicles first; the first with nobody about.
	var list: Array[Vehicle] = []
	for k: StringName in parked.vehicles:
		list.append(parked.vehicles[k])
	list.sort_custom(func(a: Vehicle, b: Vehicle) -> bool: return WorldOrigin.to_world(a.global_position).distance_to(focus) < WorldOrigin.to_world(b.global_position).distance_to(focus))
	var tried := 0
	for car in list:
		if not is_instance_valid(car) or car.type.kind == &"bus":
			continue
		tried += 1
		if tried > 8:
			break
		d.rider.place(car.ground_point(car.type.entry.point + Vector2(float(car.type.entry.side) * 0.6, 0.0)), 0.0)
		await _wait(20)
		var at := WorldOrigin.to_world(car.global_position)
		var seen := _seen_now(police, at)
		print("[theft] parked %s (%s) at %s: %s" % [car.id, car.type.kind, at, seen])
		if police.bystanders_see.is_valid() and bool(police.bystanders_see.call(at)) and tried < 8:
			continue
		var before := police.wanted.stars
		var t0 := frames
		d.enter(car)
		var ok := await _until(func() -> bool: return d.mode() == &"driving", 60 * 10)
		print("[theft] parked: driving=%s after %.2f s, stars before %d, now %d, last_crime %s, %s" % [ok, float(frames - t0) / 60.0, before, police.wanted.stars, police.last_crime, _seen_now(police, at)])
		await _watch(police, "parked %s" % car.id)
		d.handbrake = true
		d.exit()
		await _until(func() -> bool: return d.mode() == &"foot", 60 * 10)
		d.handbrake = false
		return
	print("[theft] no parked vehicle to take")


func _carjack(police: PoliceWiring) -> void:
	var life := main.life
	var jack := main.carjacking
	var traffic := life.population.traffic
	var d := main.play_wiring.driving
	var done := 0
	for attempt in 12:
		var pick: Array[AgentSystem.Agent] = []
		var found := await _until(func() -> bool:
			var focus := life.focus_world()
			var best := 250.0
			pick.clear()
			for a in traffic.agents:
				var g := traffic.kinds[a.kind].group
				if a.active and not life.taken.has(a.id) and g in [&"car", &"auto"] and a.pos.distance_to(focus) < best:
					best = a.pos.distance_to(focus)
					pick.clear()
					pick.append(a)
			return not pick.is_empty(), 60 * 30)
		if not found:
			print("[theft] no traffic car near")
			return
		var car := pick[0]
		var f := Vector2(-sin(car.heading), -cos(car.heading))
		# Stand in its way so it stops, then take it over by its id (the TAKE OVER button).
		main.rig.place(WorldOrigin.to_scene(car.pos + f * 6.0, car.y + 0.1), car.heading + PI)
		await _until(func() -> bool: return car.speed < 0.5, 60 * 10)
		var pulled: Array[float] = []
		var on_pull := func(v: Vehicle, ev: StringName) -> void:
			if ev == &"pulled" and v == jack.vehicle:
				pulled.append(float(frames))
				var at := WorldOrigin.to_world(v.global_position)
				print("[theft] %s pulled at %s: stars %d, %s" % [_t(), at, police.wanted.stars, _seen_now(police, at)])
		d.boarding_event.connect(on_pull)
		var before := police.wanted.stars
		jack.request(car.id)
		await _until(func() -> bool: return jack.vehicle != null, 60 * 3)
		if jack.vehicle != null and d.boarding == null:
			# Swapped in standing (no boarding started): to its door and Get in, as the button does.
			var v := jack.vehicle
			d.rider.place(v.ground_point(v.type.entry.point + Vector2(float(v.type.entry.side) * 0.6, 0.0)), 0.0)
			await _wait(2)
			print("[theft] swapped %s standing; enter -> %s" % [v.id, d.enter(v)])
		await _until(func() -> bool: return not pulled.is_empty(), 60 * 15)
		d.boarding_event.disconnect(on_pull)
		if pulled.is_empty():
			print("[theft] carjack attempt %d: no pull (%s)" % [attempt, jack.stats])
			if jack.vehicle != null:
				main.rig.place(WorldOrigin.to_scene(car.pos + f * 40.0, car.y + 0.1), 0.0)
				await _wait(30)
			continue
		await _wait(1)
		print("[theft] carjack: stars before %d, one frame after the pull %d, last_crime %s" % [before, police.wanted.stars, police.last_crime])
		await _until(func() -> bool: return d.mode() == &"driving", 60 * 10)
		print("[theft] carjack: seated at %s, stars %d, last_crime %s" % [_t(), police.wanted.stars, police.last_crime])
		await _watch(police, "carjack %d" % car.id)
		done += 1
		if done >= 3:
			return
		# Out, everything stands down, on to the next one.
		d.handbrake = true
		d.exit()
		await _until(func() -> bool: return d.mode() == &"foot", 60 * 10)
		d.handbrake = false
		police.clear()
		await _wait(30)
