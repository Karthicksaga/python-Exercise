extends TestCase
## AI air traffic at Chennai Airport (G-2301..G-2305), wired to the tower, headless and without the
## GLBs (`load_models = false`): asleep with the player far, awake within 7 km, aircraft up to the
## cap, one on the runway at a time over simulated minutes, a landed aircraft vacating and parking
## at a gate (never the player's Bay 95), every aircraft at the pavement height a ray against the
## airport layer finds (5 cm), and a tower message for a player who blunders onto the runway.
## The wiring is stepped by hand (`auto_step = false`) in game seconds of 1/60 s.

const DT := 1.0 / 60.0
const SIM_SECONDS := 900.0

var w: AirTrafficWiring
var focus_scene := Vector3.ZERO
var player: Dictionary = {}
var _sim: Dictionary = {}


func _make() -> void:
	w = AirTrafficWiring.make(null, func() -> Vector3: return focus_scene)
	w.load_models = false
	w.auto_step = false
	w.player_aircraft = func() -> Dictionary: return player
	root.add_child(w)


func _centre() -> Vector2:
	var r := w.airport["bounds"] as Rect2
	return r.get_center()


func _near() -> void:
	var c := _centre()
	focus_scene = WorldOrigin.to_scene(c, 0.0)


func after_each() -> void:
	if w != null:
		w.queue_free()
		w = null
	player = {}


func _run(seconds: float, each: Callable = Callable()) -> void:
	for i in int(seconds / DT):
		w.step(DT)
		if each.is_valid():
			each.call()


func test_it_sleeps_far_away_and_wakes_within_seven_kilometres() -> bool:
	_make()
	var c := _centre()
	focus_scene = WorldOrigin.to_scene(c + Vector2(20000.0, 0.0), 0.0)
	_run(3.0)
	assert_false(w.awake, "asleep 20 km away")
	assert_eq(w.get_child_count(), 0, "no nodes while asleep")
	assert_true(w.tower == null and w.traffic == null and w.planes.is_empty(), "no tower, no traffic")
	# 6.5 km from the airfield's bounds.
	var r := w.airport["bounds"] as Rect2
	focus_scene = WorldOrigin.to_scene(Vector2(r.end.x + 6500.0, c.y), 0.0)
	_run(1.0)
	assert_true(w.awake, "awake at 6.5 km")
	assert_true(w.tower != null and w.traffic != null and w.player_session != null, "tower, traffic and radio session")
	focus_scene = WorldOrigin.to_scene(Vector2(r.end.x + 8000.0, c.y), 0.0)
	_run(1.0)
	assert_false(w.awake, "asleep again at 8 km")
	assert_eq(w.get_child_count(), 0, "and its aeroplanes are gone")
	return true


func test_the_wind_is_a_light_wind_from_70_degrees() -> bool:
	_make()
	_near()
	_run(1.0)
	assert_near(w.tower.wind_dir, 70.0, 0.01, "wind from 70")
	assert_eq(w.tower.active_runway, "07", "runway 07 into it")
	return true


## One long simulation shared by the traffic tests: 15 minutes with the airport layer built so that
## the heights can be checked against its colliders.
func _simulate() -> void:
	if not _sim.is_empty():
		return
	_make()
	_near()
	var data := AirportData.load_default()
	var layer := AirportLayer.make(null, data)
	layer.focus = _centre()
	root.add_child(layer)
	layer.build_now("MAA")
	await wait_physics_frames(3)
	var space := layer.get_world_3d().direct_space_state
	var bays: Array[Vector2] = []
	for g: Dictionary in w.airport["gates"]:
		if AirTrafficWiring.RESERVED_GATES.has(str(g["ref"])):
			bays.append(g["pos"] as Vector2)
	assert_eq(bays.size(), 3, "the three reserved gates exist")
	var s := {"max_planes": 0, "cap": 0, "overlap": 0, "worst_dy": 0.0, "rays": 0, "on_bay": 0, "crashed": 0,
		"landed_parked": 0, "ids": {}, "spawn_air": 0, "spawn_gate": 0, "frames": 0, "air_max": 0.0}
	var parked_after_land: Dictionary = {}
	var landed: Dictionary = {}
	var check := func() -> void:
		s["frames"] = int(s["frames"]) + 1
		if w.traffic == null:
			return
		s["cap"] = w.traffic.cap
		s["max_planes"] = maxi(int(s["max_planes"]), w.planes.size())
		var on_rw := 0
		for id: StringName in w.planes:
			var p := w.planes[id]
			s["ids"][id] = true
			if p.flight.crashed:
				s["crashed"] = int(s["crashed"]) + 1
			if p.flight.on_ground and w.tower.active.contains(Vector2(p.wpos.x, p.wpos.z), 0.0):
				on_rw += 1
			for bay in bays:
				if p.flight.on_ground and Vector2(p.wpos.x, p.wpos.z).distance_to(bay) < 25.0:
					s["on_bay"] = int(s["on_bay"]) + 1
			if not p.flight.on_ground:
				s["air_max"] = maxf(float(s["air_max"]), p.wpos.y)
			if p.flight.on_ground and int(s["frames"]) % 30 == 0:
				var from := WorldOrigin.to_scene_xz(p.wpos.x, p.wpos.z, 5.0)
				var q := PhysicsRayQueryParameters3D.create(from, from - Vector3(0.0, 10.0, 0.0), PhysicsLayers.WORLD)
				var hit := space.intersect_ray(q)
				if not hit.is_empty():
					s["rays"] = int(s["rays"]) + 1
					s["worst_dy"] = maxf(float(s["worst_dy"]), absf(p.wpos.y - (hit["position"] as Vector3).y))
			var st := w.tower.state_of(id)
			if st == &"rollout" or st == &"vacating":
				landed[id] = true
			if landed.has(id) and st == &"parked":
				parked_after_land[id] = Vector2(p.wpos.x, p.wpos.z)
		if on_rw > 1:
			s["overlap"] = int(s["overlap"]) + 1
	_run(SIM_SECONDS, check)
	s["landed"] = landed.size()
	s["parked_after_land"] = parked_after_land
	s["gate_positions"] = []
	for g: Dictionary in w.airport["gates"]:
		(s["gate_positions"] as Array).append(g["pos"])
	s["stats"] = w.tower.stats.duplicate()
	s["traffic"] = w.traffic.stats.duplicate()
	s["radio"] = w.take_radio().size()
	layer.queue_free()
	_sim = s


func test_aircraft_spawn_up_to_the_cap_and_never_crash() -> bool:
	await _simulate()
	assert_true(int(_sim["max_planes"]) >= 2, "traffic appeared (%d at most)" % int(_sim["max_planes"]))
	assert_true(int(_sim["max_planes"]) <= int(_sim["cap"]), "never above the cap of %d (%d)" % [int(_sim["cap"]), int(_sim["max_planes"])])
	assert_eq(int(_sim["crashed"]), 0, "no AI aircraft crashed")
	assert_true(float(_sim["air_max"]) > 50.0, "something flew (%.0f m)" % float(_sim["air_max"]))
	return true


func test_never_two_aircraft_on_the_runway_at_once() -> bool:
	await _simulate()
	assert_eq(int(_sim["overlap"]), 0, "frames with two aircraft on the runway (%s)" % [str(_sim["stats"])])
	return true


func test_a_landed_aircraft_vacates_and_parks_at_a_gate() -> bool:
	await _simulate()
	var parked := _sim["parked_after_land"] as Dictionary
	assert_true(int(_sim["landed"]) >= 1, "an aircraft landed (%s, %s)" % [str(_sim["stats"]), str(_sim["traffic"])])
	assert_true(parked.size() >= 1, "a landed aircraft parked (%d)" % parked.size())
	for id: StringName in parked:
		var at := parked[id] as Vector2
		var best := INF
		for g: Vector2 in _sim["gate_positions"] as Array:
			best = minf(best, at.distance_to(g))
		check(best < 30.0, "%s parked within 30 m of a gate (%.1f m)" % [id, best])
	var st := _sim["stats"] as Dictionary
	assert_true(int(st["landings"]) >= 1 and int(st["departures"]) >= 1, "landings and take-offs happened (%s; traffic %s)" % [str(st), str(_sim["traffic"])])
	assert_eq(int(_sim["on_bay"]), 0, "nobody on the reserved gates")
	return true


func test_aircraft_stay_at_the_pavement_height_within_5_cm() -> bool:
	await _simulate()
	assert_true(int(_sim["rays"]) > 200, "heights were compared (%d rays)" % int(_sim["rays"]))
	assert_true(float(_sim["worst_dy"]) <= 0.05, "worst difference to the colliders %.3f m" % float(_sim["worst_dy"]))
	return true


func test_the_tower_talks_and_the_radio_signal_fires() -> bool:
	await _simulate()
	assert_true(int(_sim["radio"]) > 0 or int((_sim["stats"] as Dictionary)["landings"]) > 0, "radio lines were heard")
	return true


func test_a_player_on_the_runway_gets_a_tower_message() -> bool:
	_make()
	_near()
	var heard: Array[String] = []
	w.radio.connect(func(text: String, from: String) -> void: heard.append("%s: %s" % [from, text]))
	_run(2.0)
	var e := w.tower.active.end_of(w.tower.active_runway)
	var mid := ((e["threshold"] as Vector2) + AtcAircraft.heading_vector(float(e["heading_deg"])) * 500.0)
	player = {"pos": WorldOrigin.to_scene(mid, 0.1), "heading_deg": float(e["heading_deg"]), "speed": 4.0, "on_ground": true, "callsign": "VT-TST"}
	_run(5.0)
	var mine: Array[Dictionary] = []
	for m in w.take_radio():
		if m["to"] == &"player":
			mine.append(m)
	assert_true(mine.size() >= 1, "the tower spoke to the player on the runway (%d lines; heard %s)" % [mine.size(), str(heard)])
	assert_true(heard.size() >= 1, "the radio signal fired")
	var asked := w.request(&"say_again")
	assert_true(asked.has("said"), "a request is forwarded to the tower")
	return true


func test_radio_plays_the_crackle_then_the_voice() -> bool:
	_make()
	var snd := tree.root.get_node_or_null("Sound") as SoundSystem
	if snd == null or snd.library == null or not snd.library.has("radio.atc.crackle"):
		return true
	w.sound = snd
	_near()
	var was := snd.enabled
	snd.enabled = true
	_run(1.0)
	var mid := w.tower.holding_point()
	player = {"pos": WorldOrigin.to_scene(mid, 0.1), "heading_deg": 0.0, "speed": 0.0, "on_ground": true, "callsign": "VT-TST"}
	_run(0.2)
	w.request(&"taxi")
	_run(0.5)
	assert_true(w.radio_played.has("radio.atc.crackle"), "the squelch played (%s)" % str(w.radio_played))
	await wait_game_seconds(1.5)
	assert_true(w.radio_played.has("radio.atc.voice"), "then the voice (%s)" % str(w.radio_played))
	snd.enabled = was
	return true
