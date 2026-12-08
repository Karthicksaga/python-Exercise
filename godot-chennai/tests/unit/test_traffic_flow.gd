extends TestCase
## Traffic keeps flowing (G-1281): the streets' AI (`AiPopulation`) is run at the evening peak for
## three game minutes at the places where jams were found (the start junction, the merge by the start
## and Mambalam by the station), at its own 30 Hz step with a fixed seed, and the audit's stuck rule
## is applied (`tests/tools/ai_audit.gd`: a vehicle not held by a light that has not moved for
## STUCK_AFTER seconds is stuck). Pure logic, no scene: the same run every time.

const DT := 1.0 / 30.0
const MINUTES := 3.0
const STUCK_AFTER := 20.0
## The start (12.9, 22.2 is its junction, 10, -59 the merge) and Mambalam (the 21G route's streets).
const PLACES: Array[Vector2] = [Vector2(40, 60), Vector2(10, -59), Vector2(1914.4, 5218.8)]
## At most this many vehicle-seconds stuck per place, and this many stuck at once. Measured 7 Dec
## 2026: 0 s and 0 at all three places; with the rules of G-1280/G-1281 off Mambalam had 191 s and 4
## at once (a turning car held by the player on the far kerb, everyone locked round it).
const STUCK_SECONDS_MAX := 30.0
const STUCK_AT_ONCE_MAX := 1

var _source: RegionalWorldSource
var _layouts: CityLayouts


func test_no_vehicle_stays_stuck_at_the_known_jams() -> bool:
	_source = CityTestKit.regional()
	_layouts = CityLayouts.create(_source)
	var stations := AiArea.read_stations()
	for near in PLACES:
		var layout := _layouts.layout_for(_source.cell_at(near))
		var hit := layout.nearest_road_point(near)
		var spawn: Vector2 = hit.get("point", near)
		# The player stands on the footpath, not in the lane (a person in the lane holds traffic for
		# good, `AgentSystem.PASSABLE_MIN`; G-1143).
		if not hit.is_empty():
			var heading := float(hit["heading"])
			var across := Vector2(-cos(heading), sin(heading))
			spawn += across * (layout.roads[int(hit["road_index"])].width / 2.0 + 1.2)
		var area := AiArea.build(_source, spawn, stations)
		var population := AiPopulation.new(_source.get_bounds(), 34 + AgentPresets.NIGHT_TAIL.size(), 44, AgentPresets.chennai_mix(), 17)
		population.traffic_settings.tail = AgentPresets.NIGHT_TAIL.duplicate()
		population.ground_ready = func(_p: Vector2) -> bool: return true
		var ts := population.traffic_settings
		ts.spawn_min = 50.0
		ts.spawn_max = 170.0
		ts.despawn = 220.0
		ts.retire_beyond = 60.0
		var ws := population.walker_settings
		ws.spawn_min = 18.0
		ws.spawn_max = 85.0
		ws.despawn = 110.0
		ws.retire_beyond = 70.0
		for k in ts.kinds:
			var t := VehicleCatalog.variant(k.name).type
			k.half_width = t.spec.half_extents.x
			k.half_length = t.spec.half_extents.z
		var obstacles := PackedVector3Array([Vector3(spawn.x, spawn.y, 0.45)])
		population.adopt(area, spawn, obstacles, 18.0)
		var still := PackedFloat32Array()
		still.resize(population.traffic.agents.size())
		var stuck_seconds := 0.0
		var stuck_most := 0
		var vehicle_seconds := 0.0
		var where := ""
		for step in int(MINUTES * 60.0 / DT):
			population.step(DT, spawn, 18.0, obstacles, null)
			var now := 0
			for a in population.traffic.agents:
				if not a.active:
					still[a.id] = 0.0
					continue
				vehicle_seconds += DT
				still[a.id] = still[a.id] + DT if a.speed < 0.2 and not a.at_signal else 0.0
				if still[a.id] > STUCK_AFTER:
					now += 1
					stuck_seconds += DT
					where = "%s at %s" % [population.traffic.kinds[a.kind].name, a.pos]
			stuck_most = maxi(stuck_most, now)
		print("traffic_flow %s: stuck %.0f vehicle-s of %.0f, at most %d at once (%s)" % [spawn, stuck_seconds, vehicle_seconds, stuck_most, where])
		assert_true(vehicle_seconds > 600.0, "traffic was out at %s (%.0f s)" % [spawn, vehicle_seconds])
		assert_true(stuck_seconds <= STUCK_SECONDS_MAX, "stuck vehicles at %s: %.1f vehicle-s (%s)" % [spawn, stuck_seconds, where])
		assert_true(stuck_most <= STUCK_AT_ONCE_MAX, "stuck at once at %s: %d" % [spawn, stuck_most])
	return true
