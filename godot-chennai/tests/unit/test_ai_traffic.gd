extends TestCase
## The AI's pure logic on hand-made streets (ports of `Agents.test.ts`, `Signals.test.ts`,
## `Density.test.ts` and the behaviours of `traffic.spec.ts`): the road graph, signals at main
## junctions with alternating phases, traffic that keeps moving, stops at red and goes again,
## brakes for the player, keeps its lane, gives way at junctions; walkers step round each other;
## nothing is put on ground that has not loaded. All in fixed 1/60 s steps (game time).

const DT := 1.0 / 60.0
const BOUNDS := Rect2(-2000, -2000, 4000, 4000)


static func road(id: int, kind: StringName, points: Array[Vector2], width: float = 9.0, lanes: int = -1, oneway: bool = false) -> Road:
	var r := Road.new()
	r.id = id
	r.kind = kind
	r.width = width
	r.lanes = lanes
	r.oneway = oneway
	r.points = PackedVector2Array(points)
	return r


## A grid of streets 200 m apart, `n` by `n` blocks, main roads through the middle.
static func grid(n: int = 3, spacing: float = 200.0) -> Array[Road]:
	var out: Array[Road] = []
	var id := 1
	var half := n * spacing / 2.0
	for i in n + 1:
		var c := -half + i * spacing
		var kind: StringName = &"primary" if i == n / 2 else &"residential"
		var w := 14.0 if kind == &"primary" else 7.0
		var pts_x: Array[Vector2] = []
		var pts_z: Array[Vector2] = []
		for k in n + 1:
			pts_x.append(Vector2(-half + k * spacing, c))
			pts_z.append(Vector2(c, -half + k * spacing))
		out.append(road(id, kind, pts_x, w))
		out.append(road(id + 1, kind, pts_z, w))
		id += 2
	return out


func _traffic(roads: Array[Road], count: int, with_signals: bool = true) -> AgentSystem:
	var g := RoadGraph.build(roads, AiArea.vehicle_road)
	var s := AgentSystem.new(g, BOUNDS, AgentPresets.traffic(count), 7)
	if with_signals:
		s.use_signals(TrafficSignals.build(g))
	s.populate(Vector2.ZERO)
	return s


func test_graph_joins_roads_at_shared_points_and_respects_one_ways() -> bool:
	var roads: Array[Road] = [
		road(1, &"primary", [Vector2(-100, 0), Vector2(0, 0), Vector2(100, 0)]),
		road(2, &"residential", [Vector2(0, -100), Vector2(0, 0)], 6.0, -1, true),
		road(3, &"footway", [Vector2(0, 0), Vector2(0, 100)], 2.0),
	]
	var g := RoadGraph.build(roads, AiArea.vehicle_road)
	assert_eq(g.node_count(), 4, "four nodes: the junction is shared")
	assert_eq(g.edge_count(), 5, "two ways on the main road, one way down the one-way, no footway")
	var j := g.node_at(Vector2.ZERO)
	assert_eq(g.node_out[j].size(), 2, "from the junction only along the main road (the one-way comes in)")
	var walk := RoadGraph.build(roads, AiArea.walking_road, false)
	assert_eq(walk.edge_count(), 8, "people walk both ways on every street, footway included")
	var lanes := RoadGraph.build([road(9, &"primary", [Vector2(0, 0), Vector2(0, -100)], 14.0, 4)], AiArea.vehicle_road)
	assert_eq(lanes.edge_lanes[0], 2, "four lanes in all are two each way")
	var one := RoadGraph.build([road(9, &"secondary", [Vector2(0, 0), Vector2(0, -100)], 10.0, 3, true)], AiArea.vehicle_road)
	assert_eq(one.edge_lanes[0], 3, "a one-way keeps every lane in its direction")
	return true


func test_lanes_keep_left_and_a_one_way_uses_the_whole_carriageway() -> bool:
	var s := AgentPresets.traffic(1)
	var g := RoadGraph.build([road(1, &"primary", [Vector2(0, 0), Vector2(0, -100)], 14.0, 4)], AiArea.vehicle_road)
	var offsets: Dictionary[float, bool] = {}
	for i in 20:
		var off := s.lane(g, 0, i / 20.0)
		assert_true(off > 0.0 and off < 7.0, "a two-way road is driven on its left half (%.2f m)" % off)
		offsets[snappedf(off, 0.01)] = true
	assert_eq(offsets.size(), 2, "two lanes each way are both used")
	var one := RoadGraph.build([road(2, &"secondary", [Vector2(0, 0), Vector2(0, -100)], 10.5, 3, true)], AiArea.vehicle_road)
	var right_half := false
	for i in 20:
		var off := s.lane(one, 0, i / 20.0)
		assert_true(absf(off) < 5.25, "inside the one-way's carriageway (%.2f m)" % off)
		right_half = right_half or off < 0.0
	assert_true(right_half, "a one-way street's traffic also uses its right-hand lanes")
	var walker := AgentPresets.pedestrians(1)
	assert_near(absf(walker.lane(g, 0, 0.2)), 7.0 + 1.4, 0.01, "people walk on the verge beside the carriageway")
	return true


func test_main_junctions_get_signals_whose_groups_take_turns() -> bool:
	var g := RoadGraph.build(grid(), AiArea.vehicle_road)
	var signals := TrafficSignals.build(g)
	# The main roads cross every street: their junctions are signalled, the others not.
	assert_true(signals.junctions.size() >= 7, "junctions on the main roads have signals (%d)" % signals.junctions.size())
	var mapped := TrafficSignals.build(RoadGraph.build(grid(), AiArea.vehicle_road), PackedVector2Array([Vector2(100, 300)]))
	assert_eq(mapped.junctions.size(), signals.junctions.size() + 1, "a mapped OSM signal signals a quiet junction too")
	var j := signals.junctions[0]
	assert_true(j.approaches.size() >= 3, "every arm coming in has a stop line")
	var seen_green := [false, false]
	var both_green := false
	for step in roundi(signals.cycle / DT) + 2:
		signals.update(DT, PackedVector2Array())
		var a := signals.light(j.id, 0)
		var b := signals.light(j.id, 1)
		seen_green[0] = seen_green[0] or a == TrafficSignals.GREEN
		seen_green[1] = seen_green[1] or b == TrafficSignals.GREEN
		both_green = both_green or (a != TrafficSignals.RED and b != TrafficSignals.RED)
	assert_true(seen_green[0] and seen_green[1], "each group gets its green in one cycle")
	assert_false(both_green, "the two groups never show green or amber together")
	for a in j.approaches:
		assert_true(a.stop_back > TrafficSignals.ZEBRA_DEPTH, "the stop line is before the zebra")
	# Someone on the zebra stops the traffic whatever the light.
	var ap := j.approaches[0]
	signals.update(DT, PackedVector2Array([ap.crossing]))
	assert_true(signals.crossing_busy(ap), "a person on the crossing is seen")
	assert_true(signals.must_stop(ap, 5.0, 20.0, 9.0), "traffic stops for them")
	return true


func test_the_main_road_gets_the_longer_green_and_the_countdown_runs_down() -> bool:
	# G-1440/G-1441: group 0 runs along the widest road and gets more green; `remaining` counts the
	# seconds of the current aspect down to the change (red counts down to the next green).
	var signals := TrafficSignals.build(RoadGraph.build(grid(), AiArea.vehicle_road))
	var j := signals.junctions[0]
	var green := [0.0, 0.0]
	var last_left := [-1.0, -1.0]
	var last_light := [-1, -1]
	var counted_down := true
	for step in roundi(signals.cycle / DT):
		signals.update(DT, PackedVector2Array())
		for group in 2:
			var l := signals.light(j.id, group)
			var left := signals.remaining(j.id, group)
			if l == TrafficSignals.GREEN:
				green[group] += DT
			if l == last_light[group] and left > float(last_left[group]) + 0.001:
				counted_down = false
			assert_true(left > 0.0 and left <= signals.cycle, "seconds left are in one cycle (%.2f)" % left)
			last_left[group] = left
			last_light[group] = l
	assert_near(float(green[0]), float(TrafficSignals.TIMING["green"]), 0.1, "the main road's green lasts its time")
	assert_near(float(green[1]), float(TrafficSignals.TIMING["green_side"]), 0.1, "the side road's green lasts its time")
	assert_true(float(green[0]) > float(green[1]), "the main road gets the longer green")
	assert_true(counted_down, "the seconds left only fall while the light holds")
	# At the moment red ends, its countdown reaches zero: the green arrives as `remaining` said.
	signals.time = 0.0
	var red_group := 0 if signals.light(j.id, 0) == TrafficSignals.RED else 1
	if signals.light(j.id, red_group) == TrafficSignals.RED:
		var wait := signals.remaining(j.id, red_group)
		signals.time += wait - 0.05
		assert_eq(signals.light(j.id, red_group), TrafficSignals.RED, "still red just before the countdown ends")
		signals.time += 0.1
		assert_eq(signals.light(j.id, red_group), TrafficSignals.GREEN, "green when the red countdown ends")
	return true


func test_traffic_keeps_moving_stops_at_red_and_goes_again() -> bool:
	var s := _traffic(grid(), 24)
	var moved := 0.0
	var waited := 0
	var ran_red := 0
	var went_again := false
	var waiting_ids: Dictionary[int, bool] = {}
	var start: Array[Vector2] = []
	for a in s.agents:
		start.append(a.pos)
	for step in 60 * 90:
		s.signals.update(DT, PackedVector2Array())
		s.update(DT, PackedVector3Array(), Vector2.ZERO)
		for a in s.agents:
			if not a.active:
				continue
			if a.at_signal:
				waited += 1
				waiting_ids[a.id] = true
			elif waiting_ids.has(a.id) and a.speed > 2.0:
				went_again = true
			# Nobody is inside a stop line's last metres on red at speed (ran the light).
			var ap := s.signals.approach_on(a.edge)
			if ap != null and s.signals.light_for(ap) == TrafficSignals.RED and a.speed > 6.0:
				var to_line := (ap.point - a.pos).dot(ap.dir) - s.kinds[a.kind].half_length
				if to_line > 0.0 and to_line < 1.0:
					ran_red += 1
	for i in s.agents.size():
		moved += s.agents[i].pos.distance_to(start[i])
	assert_true(waited > 0, "someone waited at a red light")
	assert_true(went_again, "and moved on again when it changed")
	assert_eq(ran_red, 0, "nobody ran a red light at speed")
	var moving := 0
	for a in s.agents:
		if a.active and a.speed > 2.0:
			moving += 1
	assert_true(moving >= 6, "traffic keeps moving after 90 s (%d of %d moving)" % [moving, s.agents.size()])
	assert_true(moved / s.agents.size() > 150.0, "vehicles travelled (%.0f m each on average)" % (moved / s.agents.size()))
	var kinds: Dictionary[StringName, bool] = {}
	for a in s.agents:
		kinds[s.kinds[a.kind].name] = true
	assert_true(kinds.size() >= 3, "a mix of vehicle kinds (%s)" % [kinds.keys()])
	return true


func test_traffic_brakes_for_the_player_and_can_then_be_taken() -> bool:
	var long: Array[Road] = [road(1, &"secondary", [Vector2(0, 400), Vector2(0, -400)], 10.0)]
	var g := RoadGraph.build(long, AiArea.vehicle_road)
	var settings := AgentPresets.traffic(1)
	settings.kinds = [AgentPresets.Kind.make(&"car", 1.0, 1.0, 16.0, 1.0, 0.82, 1.95, 1.8)]
	var s := AgentSystem.new(g, BOUNDS, settings, 3)
	s.populate(Vector2(0, 0))
	var car := s.agents[0]
	# Up to cruising speed, heading north (or south) along the road.
	for step in 60 * 4:
		s.update(DT, PackedVector3Array(), Vector2.ZERO)
	assert_true(car.speed > 5.0, "the car cruises (%.1f m/s)" % car.speed)
	# The player steps into its lane 25 m ahead.
	var f := Vector2(-sin(car.heading), -cos(car.heading))
	var player := car.pos + f * 25.0
	var obstacles := PackedVector3Array([Vector3(player.x, player.y, 0.5)])
	var closest := INF
	for step in 60 * 6:
		s.update(DT, obstacles, player)
		closest = minf(closest, car.pos.distance_to(player))
	assert_true(car.speed < 0.2, "it stopped for the player (%.2f m/s)" % car.speed)
	assert_true(car.blocked_by_obstacle, "because of the player")
	assert_true(closest > 0.5 + 1.95, "without touching them (%.2f m centre to centre)" % closest)
	var jack := Carjack.pick(player.x, player.y, [{"id": car.id, "kind": "car", "x": car.pos.x, "z": car.pos.y, "heading": car.heading, "speed": car.speed, "half_width": 0.82, "half_length": 1.95}])
	assert_eq(int(jack.get("id", -1)), car.id, "stopped in front of the player, it can be taken (TD-30)")
	# The player steps aside: it drives on.
	for step in 60 * 3:
		s.update(DT, PackedVector3Array(), player)
	assert_true(car.speed > 3.0, "and drives on once the way is clear")
	return true


func test_vehicles_take_turns_through_a_junction() -> bool:
	# Two quiet streets crossing (no signals): vehicles from crossing arms never share it.
	var roads: Array[Road] = [road(1, &"residential", [Vector2(-300, 0), Vector2(0, 0), Vector2(300, 0)], 7.0), road(2, &"residential", [Vector2(0, -300), Vector2(0, 0), Vector2(0, 300)], 7.0)]
	var s := _traffic(roads, 10, false)
	var radius := TrafficSignals.junction_radii(s.graph)[s.graph.node_at(Vector2.ZERO)]
	assert_true(radius > 0.0, "the crossing is a junction")
	var clash := 0
	var gave_way := 0
	for step in 60 * 60:
		s.update(DT, PackedVector3Array(), Vector2.ZERO)
		var inside: Array[Vector2] = []
		for a in s.agents:
			if a.active and a.pos.length() < radius - 1.0 and a.speed > 0.5:
				inside.append(Vector2(-sin(a.heading), -cos(a.heading)))
			if a.giving_way:
				gave_way += 1
		for i in inside.size():
			for k in range(i + 1, inside.size()):
				if absf(inside[i].dot(inside[k])) < 0.5:
					clash += 1
	assert_true(gave_way > 0, "someone waited for the junction")
	assert_eq(clash, 0, "crossing paths never moved through the junction together")
	return true


func test_walkers_pass_each_other_and_step_round_the_player() -> bool:
	var roads: Array[Road] = [road(1, &"residential", [Vector2(0, 200), Vector2(0, -200)], 6.0)]
	var g := RoadGraph.build(roads, AiArea.walking_road, false)
	var s := AgentSystem.new(g, BOUNDS, AgentPresets.pedestrians(12), 11)
	s.populate(Vector2.ZERO)
	var start: Array[Vector2] = []
	for a in s.agents:
		start.append(a.pos)
	var focus := Vector2(4.4, 0)
	for step in 60 * 30:
		s.update(DT, PackedVector3Array([Vector3(focus.x, focus.y, 0.5)]), focus)
	var travelled := 0
	for i in s.agents.size():
		if s.agents[i].pos.distance_to(start[i]) > 10.0 or s.agents[i].generation > 1:
			travelled += 1
	assert_true(travelled >= 9, "people meeting on the pavement pass each other (%d of 12 walked on)" % travelled)
	return true


func test_nothing_appears_on_ground_that_has_not_loaded() -> bool:
	var g := RoadGraph.build(grid(), AiArea.vehicle_road)
	var s := AgentSystem.new(g, BOUNDS, AgentPresets.traffic(12), 5)
	# Only the half of the map west of x = 0 has loaded.
	s.ground_ready = func(p: Vector2) -> bool: return p.x < 0.0
	s.populate(Vector2.ZERO)
	for step in 60 * 30:
		s.update(DT, PackedVector3Array(), Vector2.ZERO)
		for a in s.agents:
			if a.active and a.pos.x > 8.0:
				return assert_true(false, "agent %d is at x = %.1f, on unloaded ground" % [a.id, a.pos.x])
	assert_true(s.active_count() > 0, "the loaded half has traffic (%d)" % s.active_count())
	s.ground_ready = func(_p: Vector2) -> bool: return false
	for a in s.agents:
		s.let_go(a, true, Vector2.ZERO)
	assert_eq(s.active_count(), 0, "with nothing loaded nobody is placed")
	return true


func test_less_traffic_and_fewer_people_late_at_night() -> bool:
	assert_true(TrafficDensity.traffic(3.0) < TrafficDensity.traffic(18.0), "traffic at 03:00 below the evening rush")
	assert_true(TrafficDensity.pedestrians(3.0) < TrafficDensity.pedestrians(18.0), "people too")
	assert_near(TrafficDensity.traffic(24.0 + 18.0), TrafficDensity.traffic(18.0), 0.0001, "the curves wrap round midnight")
	var s := _traffic(grid(), 20)
	s.set_active_count(roundi(20 * TrafficDensity.traffic(3.0)), true)
	s.update(DT, PackedVector3Array(), Vector2.ZERO)
	# Thin and fast at 03:00 since G-1060 (the owner's curve: 10 % of the pool, was 25 %).
	assert_eq(s.active_count(), roundi(20 * TrafficHours.volume(3.0)), "put away at once on loading")
	s.set_active_count(20)
	for step in 3:
		s.update(DT, PackedVector3Array(), Vector2.ZERO)
	assert_eq(s.active_count(), 20, "and brought out again in the morning")
	var g := RoadGraph.build(grid(), AiArea.vehicle_road)
	var w := TrafficDensity.edge_busyness(g, PackedVector2Array([Vector2(-300, 10), Vector2(-290, 10), Vector2(-280, 10)]))
	var main := 0.0
	var lane := 0.0
	for e in g.edge_count():
		if g.kind(e) == &"primary":
			main = maxf(main, w[e])
		else:
			lane = maxf(lane, w[e]) if g.middle(e).distance_to(Vector2(-290, 10)) > 300.0 else lane
	assert_true(main > lane * 2.0, "main roads draw more traffic than quiet streets")
	return true


func test_a_jammed_vehicle_far_away_is_recycled_but_not_one_at_the_lights() -> bool:
	var s := _traffic(grid(), 8)
	var a := s.agents[0]
	var gen := a.generation
	s.hold(a)
	for step in 60:
		s.update(DT, PackedVector3Array(), Vector2.ZERO)
	assert_eq(a.generation, gen, "a held vehicle (being taken) stays where it is")
	s.let_go(a, true, Vector2.ZERO)
	assert_true(a.generation > gen, "let go with a respawn, it moves elsewhere out of sight")
	assert_true(a.pos.length() >= s.settings.spawn_min - 1.0, "out of sight (%.0f m)" % a.pos.length())
	return true


## Two ways of a dual carriageway 10 m apart (G-531): the verge between them is the other way's
## carriageway, so everyone walks on the outer sides; a building over the left verge of a street
## keeps everyone on the right.
func test_walkers_keep_off_a_neighbouring_carriageway_and_out_of_buildings() -> bool:
	var dual: Array[Road] = [
		road(1, &"secondary", [Vector2(0, 400), Vector2(0, -400)], 9.0, 2, true),
		road(2, &"secondary", [Vector2(10, -400), Vector2(10, 400)], 9.0, 2, true),
	]
	var g := RoadGraph.build(dual, AiArea.walking_road, false)
	var s := AgentSystem.new(g, BOUNDS, AgentPresets.pedestrians(16), 5)
	s.populate(Vector2(5, 0))
	var out := 0
	for a in s.agents:
		if not a.active:
			continue
		var outside := absf(a.pos.x + 5.9) < 0.6 or absf(a.pos.x - 15.9) < 0.6
		if outside:
			out += 1
		assert_true(outside, "walker %d is on an outer verge, not between the carriageways (x=%.1f)" % [a.id, a.pos.x])
	assert_true(out >= 8, "walkers were placed (%d)" % out)
	for step in 60 * 20:
		s.update(DT, PackedVector3Array(), Vector2(5, 0))
	for a in s.agents:
		if a.active:
			assert_true(absf(a.pos.x + 5.9) < 1.0 or absf(a.pos.x - 15.9) < 1.0, "walker %d stays on an outer verge while walking (x=%.1f)" % [a.id, a.pos.x])
	var street: Array[Road] = [road(3, &"residential", [Vector2(0, 400), Vector2(0, -400)], 7.0)]
	var g2 := RoadGraph.build(street, AiArea.walking_road, false)
	var s2 := AgentSystem.new(g2, BOUNDS, AgentPresets.pedestrians(10), 5)
	s2.solid = func(p: Vector2) -> bool: return p.x < -2.0
	s2.populate(Vector2.ZERO)
	for a in s2.agents:
		if a.active:
			assert_true(absf(a.pos.x - 4.9) < 0.6, "walker %d keeps out of the building on the left (x=%.1f)" % [a.id, a.pos.x])
	return true


## A parked car on the verge (its three circles of 0.97 m) stops a walker, who after a moment
## steps sideways out of its way and walks on past it, never through it (G-531).
func test_a_walker_blocked_by_a_parked_car_steps_round_it() -> bool:
	var street: Array[Road] = [road(1, &"residential", [Vector2(0, 400), Vector2(0, -400)], 7.0)]
	var g := RoadGraph.build(street, AiArea.walking_road, false)
	var s := AgentSystem.new(g, BOUNDS, AgentPresets.pedestrians(1), 2)
	var w := s.agents[0]
	s.put_on(w, 0, 100.0)
	w.next = 0
	var f := Vector2(-sin(w.heading), -cos(w.heading))
	var car := w.pos + f * 8.0
	var obstacles := PackedVector3Array()
	for t: float in [-1.0, 0.0, 1.0]:
		var p := car + f * t * 0.98
		obstacles.append(Vector3(p.x, p.y, 0.97))
	var nearest := INF
	var stopped := false
	for step in 60 * 16:
		s.update(DT, obstacles, w.pos)
		for o in obstacles:
			nearest = minf(nearest, Vector2(o.x, o.y).distance_to(w.pos) - o.z)
		if w.speed < 0.05 and (w.pos - car).dot(f) < 0.0:
			stopped = true
	assert_true(stopped, "the walker stopped behind the car first")
	assert_true((w.pos - car).dot(f) > 3.0, "and is past it after 16 s (%.1f m beyond)" % (w.pos - car).dot(f))
	assert_true(nearest > 0.2, "without walking through it (%.2f m from its side at the closest)" % nearest)
	return true


## Traffic held up by a parked car in its lane edges out and passes it, even when a stopped car
## faces it from the other side (the jam the audit found: everyone waiting for everyone); it
## never drives round a person standing in the road (the carjacking stand, G-128).
func test_traffic_passes_a_parked_car_but_never_a_person() -> bool:
	var street: Array[Road] = [road(1, &"secondary", [Vector2(0, 400), Vector2(0, -400)], 7.4)]
	var g := RoadGraph.build(street, AiArea.vehicle_road)
	var settings := AgentPresets.traffic(2)
	settings.kinds = [AgentPresets.Kind.make(&"car", 1.0, 1.0, 16.0, 1.0, 0.82, 1.95, 1.8)]
	var s := AgentSystem.new(g, BOUNDS, settings, 3)
	var car := s.agents[0]
	var facing := s.agents[1]
	s.put_on(car, 0, 100.0)
	car.next = 0
	s.put_on(facing, 1, g.edge_length[1] - 145.0)
	facing.next = 1
	s.hold(facing)
	var f := Vector2(-sin(car.heading), -cos(car.heading))
	var parked := car.pos + f * 12.0
	var obstacles := PackedVector3Array()
	for t: float in [-1.0, 0.0, 1.0]:
		var p := parked + f * t * 0.98
		obstacles.append(Vector3(p.x, p.y, 0.97))
	var nearest := INF
	for step in 60 * 45:
		s.update(DT, obstacles, car.pos)
		nearest = minf(nearest, car.pos.distance_to(facing.pos))
	assert_true((car.pos - parked).dot(f) > 4.0, "the car passed the parked one within 45 s, backing up to get round it (%.1f m beyond it)" % (car.pos - parked).dot(f))
	assert_true(nearest > 1.9, "without touching the car facing it (%.1f m centre to centre at the closest)" % nearest)
	s.let_go(facing)
	var again := AgentSystem.new(g, BOUNDS, settings, 3)
	var c2 := again.agents[0]
	again.put_on(c2, 0, 100.0)
	c2.next = 0
	var f2 := Vector2(-sin(c2.heading), -cos(c2.heading))
	var person := c2.pos + f2 * 12.0
	var people := PackedVector3Array([Vector3(person.x, person.y, 0.45)])
	for step in 60 * 20:
		again.update(DT, people, person)
	assert_true(c2.speed < 0.2 and (c2.pos - person).dot(f2) < 0.0, "a person in the lane is waited for, not passed (%.1f m/s, %.1f m)" % [c2.speed, (c2.pos - person).dot(f2)])
	return true


## A vehicle whose way out of a junction is blocked waits before it, not in it (the queue that
## stood across the start's zebra, 27 Nov).
func test_a_vehicle_does_not_enter_a_junction_it_cannot_leave() -> bool:
	var roads: Array[Road] = [
		road(1, &"secondary", [Vector2(0, 200), Vector2(0, 0), Vector2(0, -200)], 10.0),
		road(2, &"residential", [Vector2(-200, 0), Vector2(0, 0), Vector2(200, 0)], 7.0),
	]
	var g := RoadGraph.build(roads, AiArea.vehicle_road)
	var settings := AgentPresets.traffic(2)
	settings.kinds = [AgentPresets.Kind.make(&"car", 1.0, 1.0, 16.0, 1.0, 0.82, 1.95, 1.8)]
	var s := AgentSystem.new(g, BOUNDS, settings, 3)
	var into := g.edge_between(g.node_at(Vector2(0, 200)), g.node_at(Vector2(0, 0)))
	var out := g.edge_between(g.node_at(Vector2(0, 0)), g.node_at(Vector2(0, -200)))
	var car := s.agents[0]
	var blocker := s.agents[1]
	s.put_on(car, into, 140.0)
	car.next = out
	s.put_on(blocker, out, 2.5)
	blocker.next = out
	s.hold(blocker)
	for step in 60 * 15:
		s.update(DT, PackedVector3Array(), Vector2.ZERO)
	var radius := TrafficSignals.junction_radii(g)[g.node_at(Vector2(0, 0))]
	assert_true(car.speed < 0.3, "it waits (%.1f m/s)" % car.speed)
	assert_true(car.pos.y > radius + 1.0, "before the junction, not in it (%.1f m from the node, box %.1f m)" % [car.pos.y, radius])
	s.let_go(blocker)
	for step in 60 * 12:
		s.update(DT, PackedVector3Array(), Vector2.ZERO)
	assert_true(car.pos.y < 0.0, "and drives through once the way out is clear (y=%.1f)" % car.pos.y)
	return true


## A parking spot that lands in a junction slides along its road to a clear stretch (G-532).
func test_a_parking_spot_in_a_junction_slides_out_of_it() -> bool:
	var network := RoadNetwork.new()
	network.roads = [
		road(1, &"tertiary", [Vector2(0, 200), Vector2(0, 0), Vector2(0, -200)], 10.0),
		road(2, &"residential", [Vector2(-200, 0), Vector2(0, 0), Vector2(200, 0)], 7.0),
	]
	var layout := CityLayout.build(network, Rect2(-500, -500, 1000, 1000), 100.0)
	var hit := layout.nearest_road_point(Vector2(1.5, 3.5))
	assert_eq(int(hit["road_index"]), 0, "the spot is nearest the main road")
	var moved := ParkingSpots.clear_of_junctions(layout, hit, 3.5)
	var p: Vector2 = moved["point"]
	assert_true(absf(p.x) < 0.01, "still on that road's centre line (x=%.2f)" % p.x)
	assert_true(absf(p.y) > 3.5 + 3.5, "out of the cross street's carriageway (y=%.1f)" % p.y)
	assert_true(absf(p.y) < 40.0, "not far away (y=%.1f)" % p.y)
	var kerb := ParkingSpots.kerb(Vector2(1.5, 3.5), moved, 10.0)
	assert_true(absf(absf((kerb["point"] as Vector2).x) - 3.7) < 0.01, "at the kerb (x=%.2f)" % (kerb["point"] as Vector2).x)
	var clear := layout.nearest_road_point(Vector2(3.5, 60.0))
	var same := ParkingSpots.clear_of_junctions(layout, clear, 3.5)
	assert_vec_near(same["point"], clear["point"], 0.01, "a spot already clear stays where it is")
	return true


## Traffic keeps the share of its speed a road's surface leaves (G-642, `RoadStyle.feel`, as the
## player's vehicle since G-450): the same street driven faster when good than when damaged.
func test_traffic_slows_on_a_damaged_road() -> bool:
	var good_id := -1
	var bad_id := -1
	for id in range(100, 2000):
		var probe := road(id, &"residential", [Vector2(0, 600), Vector2(0, -600)], 7.0)
		var c := RoadStyle.condition(probe)
		if c == RoadStyle.GOOD and good_id < 0:
			good_id = id
		elif c == RoadStyle.DAMAGED and bad_id < 0:
			bad_id = id
	assert_true(good_id > 0 and bad_id > 0, "a good and a damaged street")
	var mean: Array[float] = []
	for id: int in [good_id, bad_id]:
		var street: Array[Road] = [road(id, &"residential", [Vector2(0, 600), Vector2(0, -600)], 7.0)]
		var g := RoadGraph.build(street, AiArea.vehicle_road)
		var s := AgentSystem.new(g, BOUNDS, AgentPresets.traffic(6), 7)
		s.populate(Vector2.ZERO)
		assert_near(s.settings.surface_share(g, 0), float(RoadStyle.feel(RoadStyle.condition(street[0]))["top_speed"]), 0.0001, "road %d: the surface's share" % id)
		var sum := 0.0
		var n := 0
		for step in 60 * 30:
			s.update(DT, PackedVector3Array(), Vector2.ZERO)
			if step < 60 * 10:
				continue
			for a in s.agents:
				if a.active and not a.at_signal and not a.blocked_by_obstacle:
					sum += a.speed
					n += 1
		mean.append(sum / maxi(1, n))
	assert_true(mean[1] < mean[0] * 0.93, "slower on the damaged street (%.2f against %.2f m/s)" % [mean[1], mean[0]])
	return true


## A burned-out wreck (a held agent marked `wreck`, fed in as an obstacle as `TrafficDamage` does)
## does not keep the traffic behind it: they pass it as they pass a parked car. Before, they queued
## behind it as behind traffic until it faded, about 55 s after the fire started (G-1380).
func test_traffic_passes_a_burned_out_wreck_in_its_lane() -> bool:
	var street: Array[Road] = [road(1, &"secondary", [Vector2(0, 400), Vector2(0, -400)], 7.4)]
	var g := RoadGraph.build(street, AiArea.vehicle_road)
	var settings := AgentPresets.traffic(2)
	settings.kinds = [AgentPresets.Kind.make(&"car", 1.0, 1.0, 16.0, 1.0, 0.82, 1.95, 1.8)]
	for burned: bool in [false, true]:
		var s := AgentSystem.new(g, BOUNDS, settings, 3)
		var car := s.agents[0]
		var wreck := s.agents[1]
		s.put_on(car, 0, 100.0)
		car.next = 0
		s.put_on(wreck, 0, 114.0)
		wreck.next = 0
		s.hold(wreck)
		wreck.wreck = burned
		var f := Vector2(-sin(car.heading), -cos(car.heading))
		var obstacles := PackedVector3Array()
		if burned:
			for t: float in [-1.0, 0.0, 1.0]:
				var p := wreck.pos + f * t * 0.98
				obstacles.append(Vector3(p.x, p.y, 0.97))
		for step in 60 * 30:
			s.update(DT, obstacles, car.pos)
		var beyond := (car.pos - wreck.pos).dot(f)
		if burned:
			assert_true(beyond > 4.0, "passed the burned-out wreck within 30 s (%.1f m beyond it)" % beyond)
			s.let_go(wreck)
			assert_false(wreck.wreck, "handed back, it is no wreck")
		else:
			assert_true(beyond < 0.0, "a vehicle only held (still burning) is queued behind (%.1f m)" % beyond)
	return true
