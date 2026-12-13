extends TestCase
## People and vehicles never overlap, walkers stay out of buildings and are put down out of the
## player's sight (G-1140..G-1144). Hand-made streets for each rule, then two real places (the start
## and Mambalam) run for game minutes at the AI's own 30 Hz step with the busiest preset and the
## evening peak, counting what the audit (`tests/tools/ai_audit.gd`) counts. Pure logic, no scene.

const DT := 1.0 / 30.0
const BOUNDS := Rect2(-2000, -2000, 4000, 4000)
## Real places, world metres: the start; Mambalam (the station's streets, T. Nagar's market).
const PLACES: Array[Vector2] = [Vector2(40, 60), Vector2(1914.4, 5218.8)]
const MINUTES := 1.5

var _source: RegionalWorldSource
var _layouts: CityLayouts
var _clear: Clearway
var _cells: Dictionary[Vector2i, Array] = {}


static func _road(id: int, kind: StringName, points: Array[Vector2], width: float) -> Road:
	var r := Road.new()
	r.id = id
	r.kind = kind
	r.width = width
	r.lanes = -1
	r.points = PackedVector2Array(points)
	return r


## A walker's centre inside a vehicle as the audit counts it: within its circles
## (`AiPopulation.vehicle_obstacles`) less 0.1 m.
static func _inside(p: Vector2, s: AgentSystem) -> AgentSystem.Agent:
	for a in s.agents:
		if not a.active:
			continue
		var k := s.kinds[a.kind]
		var f := Vector2(-sin(a.heading), -cos(a.heading))
		var r := maxf(k.half_width, 0.4) + 0.2
		var pieces := maxi(1, ceili(k.half_length / maxf(r, 0.5)))
		for i in pieces:
			var t := 0.0 if pieces == 1 else lerpf(-1.0, 1.0, float(i) / (pieces - 1))
			if (a.pos + f * (k.half_length - r) * t).distance_squared_to(p) < (r - 0.1) * (r - 0.1):
				return a
	return null


static func _circles(s: AgentSystem) -> PackedVector3Array:
	var out := PackedVector3Array()
	for a in s.agents:
		if not a.active:
			continue
		var k := s.kinds[a.kind]
		var f := Vector2(-sin(a.heading), -cos(a.heading))
		var r := maxf(k.half_width, 0.4) + 0.2
		var pieces := maxi(1, ceili(k.half_length / maxf(r, 0.5)))
		for i in pieces:
			var t := 0.0 if pieces == 1 else lerpf(-1.0, 1.0, float(i) / (pieces - 1))
			var q := a.pos + f * (k.half_length - r) * t
			out.append(Vector3(q.x, q.y, r))
	return out


## Someone standing in a car's lane as it comes: they step back out of its way, the car stops or
## passes clear, and they are never inside it.
func test_a_walker_in_the_road_steps_out_of_a_coming_car() -> bool:
	var street: Array[Road] = [_road(1, &"secondary", [Vector2(0, 400), Vector2(0, -400)], 7.4)]
	var cars := AgentSystem.new(RoadGraph.build(street, AiArea.vehicle_road), BOUNDS, AgentPresets.traffic(1), 3)
	var feet := AgentSystem.new(RoadGraph.build(street, AiArea.walking_road, false), BOUNDS, AgentPresets.pedestrians(1), 4)
	feet.traffic = cars
	var car := cars.agents[0]
	cars.put_on(car, 0, 100.0)
	car.next = 0
	car.speed = 8.0
	var w := feet.agents[0]
	feet.put_on(w, 0, 300.0)
	w.next = 0
	var f := Vector2(-sin(car.heading), -cos(car.heading))
	# In the middle of the car's lane, 16 m ahead of it.
	w.pos = car.pos + f * 16.0
	var inside := 0
	var stepped := false
	for step in 30 * 8:
		cars.update(DT, feet.circles(0.4, 0.2), w.pos)
		feet.update(DT, _circles(cars), w.pos)
		feet.part_from(cars)
		if _inside(w.pos, cars) != null:
			inside += 1
		if w.wary:
			stepped = true
	assert_true(stepped, "the walker saw the car coming and got out of its way")
	assert_eq(inside, 0, "and was never inside it")
	return true


## A walker inside a stopped car (pushed there, placed there) is parted from it within a few steps;
## with a wall on their side the car moves off them instead.
func test_a_walker_inside_a_vehicle_is_parted_from_it() -> bool:
	var street: Array[Road] = [_road(1, &"residential", [Vector2(0, 400), Vector2(0, -400)], 7.0)]
	var cars := AgentSystem.new(RoadGraph.build(street, AiArea.vehicle_road), BOUNDS, AgentPresets.traffic(1), 3)
	var feet := AgentSystem.new(RoadGraph.build(street, AiArea.walking_road, false), BOUNDS, AgentPresets.pedestrians(1), 4)
	var car := cars.agents[0]
	cars.put_on(car, 0, 100.0)
	var k := cars.kinds[car.kind]
	var side := Vector2(-cos(car.heading), sin(car.heading))
	var w := feet.agents[0]
	feet.put_on(w, 0, 300.0)
	w.pos = car.pos + side * (k.half_width - 0.3)
	for step in 8:
		feet.part_from(cars)
	assert_true(_inside(w.pos, cars) == null, "the walker is out of the car after 8 steps (%.2f m from its middle)" % w.pos.distance_to(car.pos))
	# A wall on the walker's side: the car is moved.
	var wall_at := car.pos + side * (k.half_width + 0.05)
	feet.solid = func(p: Vector2) -> bool: return (p - wall_at).dot(side) > 0.0
	w.pos = car.pos + side * (k.half_width - 0.2)
	var car_was := car.pos
	for step in 12:
		feet.part_from(cars)
	assert_true(_inside(w.pos, cars) == null, "against a wall the walker is still parted from the car")
	assert_true(car.pos.distance_to(car_was) > 0.1, "by the car moving off them (%.2f m)" % car.pos.distance_to(car_was))
	assert_true((w.pos - wall_at).dot(side) <= 0.0, "and the walker was not pushed into the wall")
	return true


## A walker is put down out of the camera's sight and never nearer the player than the spawn ring
## (the streets first filled at loading excepted).
func test_walkers_are_put_down_out_of_the_cameras_sight() -> bool:
	var roads: Array[Road] = []
	var id := 1
	for i in 9:
		var c := -200.0 + i * 50.0
		roads.append(_road(id, &"residential", [Vector2(-200, c), Vector2(200, c)], 7.0))
		roads.append(_road(id + 1, &"residential", [Vector2(c, -200), Vector2(c, 200)], 7.0))
		id += 2
	# The game's ring (18 m in, the preset's 120 m out); 30 walkers, so that the 12 m each keeps
	# from the others leaves room on this grid outside the camera's cone.
	var settings := AgentPresets.pedestrians(30)
	settings.spawn_min = 18.0
	var s := AgentSystem.new(RoadGraph.build(roads, AiArea.walking_road, false), BOUNDS, settings, 9)
	var focus := Vector2(3, 1)
	s.view_from = focus + Vector2(0, 4)
	s.view_dir = Vector2(0, -1)
	s.populate(focus)
	var seen := 0
	var near := 0
	var placed := 0
	for round_i in 5:
		for a in s.agents:
			s.let_go(a, true, focus)
			if not a.active:
				continue
			placed += 1
			if s.in_view(a.pos) and a.pos.distance_to(s.view_from) < AgentSystem.VIEW_FAR:
				seen += 1
			if a.pos.distance_to(focus) < settings.spawn_min - 0.5:
				near += 1
	assert_true(placed > 135, "walkers were put down (%d of 150)" % placed)
	assert_eq(seen, 0, "none within %.0f m in the camera's view" % AgentSystem.VIEW_FAR)
	assert_eq(near, 0, "none nearer the player than the spawn ring")
	return true


## A walker who turns round where they stand is the same person in the same place: no new
## generation, which says "put somewhere new" (views snap, and the check below counts it).
func test_a_walker_turning_back_is_not_put_down_again() -> bool:
	var street: Array[Road] = [_road(1, &"residential", [Vector2(0, 400), Vector2(0, -400)], 7.0)]
	var feet := AgentSystem.new(RoadGraph.build(street, AiArea.walking_road, false), BOUNDS, AgentPresets.pedestrians(1), 4)
	var w := feet.agents[0]
	feet.put_on(w, 0, 300.0)
	var at := w.pos
	var made := w.generation
	var edge := w.edge
	assert_true(feet._turn_back(w), "the street has a way back")
	assert_true(w.edge != edge, "they face the other way")
	assert_eq(w.pos, at, "where they stood")
	assert_eq(w.generation, made, "and are not counted as put down")
	return true


## A bus pulling in to its stop keeps its kerb side on the carriageway (it stood 1.3 m over the
## footpath, on the people at the shelter).
func test_a_bus_pulled_in_stays_on_the_carriageway() -> bool:
	var street: Array[Road] = [_road(1, &"secondary", [Vector2(0, 400), Vector2(0, -400)], 7.0)]
	var g := RoadGraph.build(street, AiArea.vehicle_road)
	var settings := AgentPresets.traffic(1)
	settings.kinds = [AgentPresets.Kind.make(&"bus", 1.0, 0.78, 11.0, 0.55, 1.28, 5.47, 2.5)]
	var s := AgentSystem.new(g, BOUNDS, settings, 3)
	var bus := s.agents[0]
	s.put_on(bus, 0, 100.0)
	bus.pull_over = 1.0
	var off := s.lane_offset(bus, 0)
	assert_true(off + 1.28 <= 3.5 + 0.001, "the bus's kerb side is %.2f m from the middle of a 7 m road" % (off + 1.28))
	assert_true(off > settings.lane(g, 0, bus.variation), "and it did pull in towards the kerb")
	return true


## The night's extra taxi and goods carriers sit at the end of the pool (G-1144).
func test_the_pool_ends_with_the_nights_taxi_and_goods_carriers() -> bool:
	var street: Array[Road] = [_road(1, &"secondary", [Vector2(0, 400), Vector2(0, -400)], 7.0)]
	var g := RoadGraph.build(street, AiArea.vehicle_road)
	var plain := AgentSystem.new(g, BOUNDS, AgentPresets.traffic(34, AgentPresets.chennai_mix()), 3)
	var settings := AgentPresets.traffic(34 + AgentPresets.NIGHT_TAIL.size(), AgentPresets.chennai_mix())
	settings.tail = AgentPresets.NIGHT_TAIL.duplicate()
	var s := AgentSystem.new(g, BOUNDS, settings, 3)
	for i in AgentPresets.NIGHT_TAIL.size():
		assert_eq(s.kinds[s.agents[34 + i].kind].name, AgentPresets.NIGHT_TAIL[i], "agent %d is the night's %s" % [34 + i, AgentPresets.NIGHT_TAIL[i]])
	for i in 34:
		assert_eq(s.agents[i].kind, plain.agents[i].kind, "the pool before them is as it was (agent %d)" % i)
	var night := func(sys: AgentSystem) -> int:
		var n := 0
		for a in sys.agents:
			var r := TrafficHours.role_of(sys.kinds[a.kind])
			if r == &"taxi" or r == &"goods":
				n += 1
		return n
	assert_true(int(night.call(s)) >= int(night.call(plain)) + 3, "three more taxis and goods carriers (%d, was %d)" % [night.call(s), night.call(plain)])
	return true


## Route buses follow the hour: none kept out in the small hours, more at the peaks than at midday.
func test_route_buses_follow_the_hour() -> bool:
	var counts := {}
	for h: float in [3.0, 8.5, 13.0, 18.5, 23.0]:
		var out := roundi(34 * TrafficHours.volume(h))
		counts[h] = RouteBuses.wanted_buses(out, h)
	assert_eq(int(counts[3.0]), 0, "no route bus is kept out at 03:00")
	assert_true(int(counts[8.5]) > int(counts[13.0]) and int(counts[18.5]) > int(counts[13.0]), "more at the peaks than at midday (%s)" % str(counts))
	assert_true(int(counts[13.0]) >= 1 and int(counts[23.0]) >= 1, "and some by day and late evening (%s)" % str(counts))
	return true


func _solid(p: Vector2) -> bool:
	var cell := _source.cell_at(p)
	if not _cells.has(cell):
		var buildings: Array[Building] = []
		var chunk := _source.read_chunk(cell)
		if chunk.ok():
			_source.apply_fusion(chunk)
			ChunkBuilder.apply_detail(chunk, cell, _source.detail_for(cell), null, SignCategories.shared())
			var size := _source.get_chunk_size()
			buildings = _clear.clear_chunk(chunk.buildings, _layouts.layout_for(cell), Rect2(_source.get_grid_origin() + Vector2(cell) * size, Vector2(size, size)))
		_cells[cell] = [buildings, StreetFurniture.building_boxes(buildings)]
	var entry: Array = _cells[cell]
	var b: Array[Building] = entry[0]
	var boxes: Array[Rect2] = entry[1]
	return StreetFurniture.in_building(b, boxes, p, 0.0)


## The real streets at the evening peak on High (pools 34 + the night's 3 and 44, crowds at 1.7,
## the bus shelters' people): no walker inside a vehicle in any step, no crowd person inside one,
## no walker put down in the camera's sight, and the crowd's people out of buildings.
func test_nobody_overlaps_a_vehicle_on_the_real_streets() -> bool:
	_source = CityTestKit.regional()
	_layouts = CityLayouts.create(_source)
	_clear = Clearway.load_default(_source.get_grid_origin(), _source.get_chunk_size())
	var stations := AiArea.read_stations()
	for near in PLACES:
		var layout := _layouts.layout_for(_source.cell_at(near))
		var hit := layout.nearest_road_point(near)
		var on_road: Vector2 = hit.get("point", near)
		var heading := float(hit.get("heading", 0.0))
		var across := Vector2(-cos(heading), sin(heading))
		# The player on the footpath beside the road (as the audit), the camera 4 m behind.
		var player := on_road
		for side: float in [1.0, -1.0]:
			var p := on_road + across * side * (layout.roads[int(hit.get("road_index", 0))].width / 2.0 + 1.2)
			if not _solid(p):
				player = p
				break
		var area := AiArea.build(_source, player, stations)
		var population := AiPopulation.new(_source.get_bounds(), 34 + AgentPresets.NIGHT_TAIL.size(), 44, AgentPresets.chennai_mix(), 17)
		population.traffic_settings.tail = AgentPresets.NIGHT_TAIL.duplicate()
		population.ground_ready = func(_p: Vector2) -> bool: return true
		population.solid = _solid
		population.crowd_density = 1.7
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
		var look := Vector2(-sin(heading), -cos(heading))
		population.set_view(player - look * 4.0, look)
		var shelters := PackedVector3Array()
		var c0 := _source.cell_at(player - Vector2(320, 320))
		var c1 := _source.cell_at(player + Vector2(320, 320))
		for cx in range(c0.x, c1.x + 1):
			for cz in range(c0.y, c1.y + 1):
				var cell := Vector2i(cx, cz)
				for sh: StreetFurniture.Shelter in _layouts.layout_for(cell).shelters.get(cell, []):
					if sh.position.distance_to(player) <= 320.0:
						shelters.append(Vector3(sh.position.x, sh.position.y, sh.yaw))
		population.set_stops(shelters)
		var obstacles := PackedVector3Array([Vector3(player.x, player.y, 0.45)])
		population.adopt(area, player, obstacles, 18.5)
		var walkers := population.walkers
		var traffic := population.traffic
		var generations := PackedInt32Array()
		for w in walkers.agents:
			generations.append(w.generation)
		var walker_in := 0
		var crowd_in := 0
		var in_view := 0
		var crowd_walls := 0
		var walker_seconds := 0.0
		var where := ""
		for step in int(MINUTES * 60.0 / DT):
			population.step(DT, player, 18.5, obstacles, null)
			var any := false
			for w in walkers.agents:
				if not w.active:
					continue
				walker_seconds += DT
				if w.generation != generations[w.id]:
					generations[w.id] = w.generation
					if walkers.in_view(w.pos) and w.pos.distance_to(walkers.view_from) < AgentSystem.VIEW_FAR:
						in_view += 1
				var v := _inside(w.pos, traffic)
				if v != null:
					any = true
					where = "walker %d at %s in %s at %s" % [w.id, w.pos, traffic.kinds[v.kind].name, v.pos]
			if any:
				walker_in += 1
			var crowd_any := false
			for person in population.people:
				if _inside(person.pos, traffic) != null:
					crowd_any = true
				if step % 30 == 0 and _solid(person.pos):
					crowd_walls += 1
			if crowd_any:
				crowd_in += 1
		print("pedestrian_safety %s: walker inside a vehicle %d steps (%s), crowd person inside one %d steps, walkers put down in view %d, crowd in buildings %d samples, %.0f walker-seconds" % [player, walker_in, where, crowd_in, in_view, crowd_walls, walker_seconds])
		assert_true(walker_seconds > 900.0, "people were out at %s (%.0f walker-seconds)" % [player, walker_seconds])
		assert_eq(walker_in, 0, "no walker inside a vehicle at %s (%s)" % [player, where])
		assert_eq(crowd_in, 0, "no crowd person inside a vehicle at %s" % player)
		assert_eq(in_view, 0, "no walker put down in the camera's view at %s" % player)
		assert_eq(crowd_walls, 0, "no crowd person inside a building at %s" % player)
	return true
