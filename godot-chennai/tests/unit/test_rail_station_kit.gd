extends TestCase
## The stations in the prototype's look (G-560…G-565): the departure board's rows and journey times
## from the timetable, platform numbers per station, the foot-over-bridge and booking office solid
## where the layout puts them, benches and the waiting people's poses, and what a platform costs.


## The network of `test_rail_station.gd`: the down line has a side platform at Alpha and an island
## at Bravo shared with the up line (which has its own side platform at Alpha).
func _network() -> RailNetwork:
	return RailNetwork.from_data({
		"attribution": "© OpenStreetMap contributors",
		"tracks": [
			{"id": 1, "kind": "main", "points": [0, 0, 0, 3000]},
			{"id": 2, "kind": "main", "points": [-16, 0, -16, 3000]},
			{"id": 3, "kind": "main", "points": [10, 0, 10, 3000]},
		],
		"lines": [
			{"id": "down", "name": "Down", "points": [0, 0, 0, 3000],
				"stops": [
					{"id": "a", "name": "Alpha", "nameTa": "அ", "s": 1000, "side": 1, "width": 4},
					{"id": "b", "name": "Bravo", "nameTa": "ப", "s": 2000, "side": -1, "width": 12.5},
				],
				"from": {"name": "North", "beyond": true}, "to": {"name": "South", "beyond": true}, "headwayMinutes": 8, "offsetMinutes": 0},
			{"id": "up", "name": "Up", "points": [-16, 3000, -16, 0],
				"stops": [
					{"id": "b", "name": "Bravo", "nameTa": "ப", "s": 1000, "side": -1, "width": 12.5, "twin": true},
					{"id": "a", "name": "Alpha", "nameTa": "அ", "s": 2000, "side": 1, "width": 4},
				],
				"from": {"name": "South", "beyond": true}, "to": {"name": "North", "beyond": true}, "headwayMinutes": 8, "offsetMinutes": 3},
		],
		"stations": [
			{"id": "a", "name": "Alpha", "nameTa": "அ", "x": 4, "z": 1000},
			{"id": "b", "name": "Bravo", "nameTa": "ப", "x": -8, "z": 2000},
		],
	})


func _platform(all: Array[StationLayout.Platform], key: String) -> StationLayout.Platform:
	for p in all:
		if p.key == key:
			return p
	return null


func test_board_rows_give_the_terminus_and_the_journey_from_the_timetable() -> bool:
	var network := _network()
	var all := StationLayout.platforms(network)
	var alpha := _platform(all, "down:0")
	var down := network.line("down")
	var clock := 4.0 * 3600.0 + 17.0
	var rows := StationLayout.departure_rows(alpha, clock)
	assert_true(rows.size() >= 2, "two trains listed")
	var r := rows[0]
	assert_eq(r.terminus, "Bravo", "its run on the map ends at Bravo (the line goes on to South)")
	var journey := down.profile.arrivals[1] - down.profile.arrivals[0] - down.profile.spec.dwell
	assert_near(r.journey, journey, 1e-6, "run time from leaving Alpha to reaching Bravo")
	assert_near(r.to_terminus, r.wait + down.profile.arrivals[1] - down.profile.arrivals[0], 1e-6, "arrives at Bravo this long from now")
	assert_near(rows[1].to_terminus - r.to_terminus, down.headway, 1e-6, "the next train one headway later")
	var text := StationLayout.arrival_text(r, 17.0, "en")
	var at := StationLayout.clock_text(17.0 + r.to_terminus / 3600.0)
	assert_eq(text, "Bravo %s · %d min" % [at, ceili(journey / 60.0)], "terminus, arrival time and minutes")
	# The up line's last stop on the map is Alpha: no arrival to show there.
	var up_side := _platform(all, "up:1")
	var up_rows := StationLayout.departure_rows(up_side, clock)
	assert_true(not up_rows.is_empty() and up_rows[0].to_terminus < 0.0 and StationLayout.arrival_text(up_rows[0], 17.0, "en") == "", "no arrival from the last stop")
	return true


func test_the_board_says_station_clock_platforms_and_rows() -> bool:
	var network := _network()
	var all := StationLayout.platforms(network)
	var island := _platform(all, "down:1")
	var clock := 4.0 * 3600.0
	var board := StationLayout.board(island, clock, 17.5, StationLayout.platform_count(all, "b"), "en")
	assert_eq(board.header, "BRAVO   17:30   2 PLATFORMS", "header")
	assert_eq([board.pf[0], board.to[0], board.due[0], board.arrives[0]], ["PF", "TO", "DUE", "ARRIVES"], "column titles")
	assert_eq(board.pf.size(), 4, "three rows under the titles")
	var rows := StationLayout.departure_rows(island, clock)
	for k in rows.size():
		assert_eq(board.pf[k + 1], str(rows[k].platform), "row %d platform" % k)
		assert_eq(board.to[k + 1], rows[k].destination.to_upper(), "row %d destination" % k)
		assert_true(board.due[k + 1].ends_with("min") or board.due[k + 1] in ["Arriving", "Due", "On platform"], "row %d minutes (%s)" % [k, board.due[k + 1]])
	var ta := StationLayout.board(island, clock, 17.5, 2, "ta")
	assert_true(ta.header.begins_with("ப"), "Tamil board names the station in Tamil")
	return true


func test_platforms_are_numbered_per_station() -> bool:
	var all := StationLayout.platforms(_network())
	assert_eq(StationLayout.platform_count(all, "a"), 2, "Alpha: two side platforms")
	assert_eq(StationLayout.platform_count(all, "b"), 2, "Bravo: one island, two faces")
	assert_eq([_platform(all, "down:0").services[0].number, _platform(all, "up:1").services[0].number], [1, 2], "Alpha PF 1 and PF 2")
	return true


## Highest solid face over local point (x, z) between `below` and `above`, or -INF.
func _top(faces: PackedVector3Array, at: Vector3, below: float, above: float) -> float:
	var best := -INF
	var hit: Variant = null
	for t in range(0, faces.size(), 3):
		hit = Geometry3D.ray_intersects_triangle(Vector3(at.x, above, at.z), Vector3.DOWN, faces[t], faces[t + 1], faces[t + 2])
		if hit != null:
			var y := (hit as Vector3).y
			if y >= below and y > best:
				best = y
	return best


## True when a solid face crosses the segment a-b.
func _blocked(faces: PackedVector3Array, a: Vector3, b: Vector3) -> bool:
	for t in range(0, faces.size(), 3):
		if Geometry3D.segment_intersects_triangle(a, b, faces[t], faces[t + 1], faces[t + 2]) != null:
			return true
	return false


func test_the_fob_and_the_booking_office_are_solid_where_the_layout_says() -> bool:
	var all := StationLayout.platforms(_network())
	var p := _platform(all, "down:0")
	var kit := StationKit.new(p)
	kit.build_platform([45.0] as Array[float])
	var y_fob := p.base() + StationLayout.FOB_HEIGHT
	var top := p.base() + RailRules.PLATFORM_HEIGHT
	# The deck spans every track: over the other direction's track (w -16), this one (0) and the one behind (10).
	for w: float in [p.fob_from + 1.0, -16.0, 0.0, 10.0, p.fob_to - 1.0]:
		assert_near(_top(kit.faces, kit.at(p.fob_u, w, 0.0), 0.0, 20.0), y_fob, 0.01, "FOB deck at w %.1f" % w)
	# The stair down onto the platform: half way along its run, half way up.
	var run := p.stair_along()
	var across := p.stair_across()
	var mid_u := (run.x + run.y) / 2.0
	assert_near(_top(kit.faces, kit.at(mid_u, (across.x + across.y) / 2.0, 0.0), 0.0, 20.0), (y_fob + top) / 2.0, 0.05, "stair half way up")
	assert_true(across.x >= minf(p.near, p.far) and across.y <= maxf(p.near, p.far), "the stair lands on the deck")
	# Its foot meets the deck (no step up) and the ground stairs reach the ground at the landings.
	assert_near(_top(kit.faces, kit.at(run.y - 0.05, (across.x + across.y) / 2.0, 0.0), 0.0, 20.0), top, 0.05, "stair foot at deck height")
	var ground_run := StationLayout.FOB_HEIGHT / StationLayout.STAIR_SLOPE
	var end_u := p.fob_u + StationLayout.FOB_HALF_WIDTH + ground_run - 0.1
	assert_true(_top(kit.faces, kit.at(end_u, p.fob_to - 1.0, 0.0), -1.0, 20.0) < p.base() + 0.2, "outer stair reaches the ground")
	# Its sides stop a walker: across the deck's edge at waist height.
	var side_a := kit.at(p.fob_u - 1.0, 0.0, y_fob + 0.6)
	var side_b := kit.at(p.fob_u - 2.5, 0.0, y_fob + 0.6)
	assert_true(_blocked(kit.faces, side_a, side_b), "FOB mesh side is solid")
	# The booking office: a roof over its middle, walls round it, where the layout put it.
	var office := kit.at(p.office_u, p.office_w, 0.0)
	var roof := _top(kit.faces, office, 0.5, 20.0)
	assert_true(roof > p.base() + 3.1 and roof < p.base() + 3.9, "office roof (%.2f)" % roof)
	var front := p.office_w + p.office_facing * (StationLayout.OFFICE_HALF_DEPTH + 2.0)
	assert_true(_blocked(kit.faces, kit.at(p.office_u, front, 1.5), kit.at(p.office_u, p.office_w, 1.5)), "office front wall is solid")
	assert_true(absf(p.office_w) > absf(p.fob_to), "office beyond the FOB's landing")
	# The deck and the edges are still where they were.
	assert_near(_top(kit.faces, kit.at(10.0, (p.near + p.far) / 2.0, 0.0), 0.0, 3.0), top, 0.01, "deck at platform height")
	return true


func test_benches_are_under_the_shelter_and_clear_of_the_stair_and_the_lane() -> bool:
	var all := StationLayout.platforms(_network())
	var island := _platform(all, "down:1")
	var benches := StationLayout.benches(island)
	assert_true(benches.size() >= 8, "two rows on an island (%d)" % benches.size())
	var stair_u := island.stair_along()
	for b in benches:
		assert_true(b.u > StationLayout.SHED_FROM and b.u < StationLayout.SHED_TO, "under the shelter")
		assert_true(absf(b.back - island.middle()) >= 0.25, "the middle lane stays free")
		assert_true(signf(b.front() - island.middle()) == float(b.facing), "facing out, towards its edge")
		var hip := b.seat(1)
		assert_true(absf(hip.y - b.front()) < StationLayout.BENCH_DEPTH, "a sitter's hips over the seat")
	var side := _platform(all, "down:0")
	for b in StationLayout.benches(side):
		var edge := side.services[0]
		assert_eq(b.facing, -edge.inward, "a side platform's benches face the track")
		assert_false(b.u + 0.9 > stair_u.x and b.u - 0.9 < stair_u.y and absf(b.back - side.stair_across().y) < 2.0, "no bench under the stair")
	assert_true(StationLayout.waiting_depth(side) <= 3.0, "people stand in front of the benches")
	return true


func _crowd_spec(p: StationLayout.Platform) -> StationCrowd.Spec:
	var spec := StationCrowd.Spec.new()
	spec.half = RailRules.PLATFORM_LENGTH / 2.0
	for sv in p.services:
		var e := StationCrowd.Edge.new()
		e.w = sv.edge
		e.inward = sv.inward
		spec.edges.append(e)
	spec.exits = p.exits
	spec.middle = p.middle()
	spec.key = "kit"
	spec.depth = StationLayout.waiting_depth(p)
	for b in StationLayout.benches(p):
		spec.benches.append(Vector2(b.u - 1.2, b.u + 1.2))
		for k in StationLayout.BENCH_SEATS.size():
			var s := b.seat(k)
			spec.seats.append(Vector3(s.x, s.y, b.facing))
			spec.seat_fronts.append(b.front())
	return spec


func test_waiting_people_sit_on_benches_talk_in_pairs_or_face_the_track() -> bool:
	var island := _platform(StationLayout.platforms(_network()), "down:1")
	var spec := _crowd_spec(island)
	var crowd := StationCrowd.new(spec)
	crowd.step(1.0 / 60.0, 24, [])
	assert_eq(crowd.waiting(), 24, "filled")
	var sitting := 0
	var talking := 0
	var seats: Dictionary[int, bool] = {}
	for p in crowd.people:
		if p.pose == StationCrowd.SIT:
			sitting += 1
			assert_false(seats.has(p.seat), "one person per seat")
			seats[p.seat] = true
			var s := spec.seats[p.seat]
			assert_near(Vector2(p.u, p.w).distance_to(Vector2(s.x, s.y)), 0.0, 1e-4, "on the seat")
			assert_near(cos(p.heading), 0.0, 1e-4, "facing across")
			assert_near(sin(p.heading), s.z, 1e-4, "facing the bench's way")
		elif p.pose == StationCrowd.TALK:
			talking += 1
			var q: StationCrowd.Passenger = null
			for o in crowd.people:
				if o.id == p.partner:
					q = o
			assert_true(q != null and q.partner == p.id and q.pose == StationCrowd.TALK, "talks with a partner who talks back")
			if q != null:
				assert_near(Vector2(p.u, p.w).distance_to(Vector2(q.u, q.w)), StationCrowd.TALK_GAP, 1e-4, "a metre apart")
				assert_true(Vector2(cos(p.heading), sin(p.heading)).dot(Vector2(q.u - p.u, q.w - p.w).normalized()) > 0.99, "facing the partner")
		else:
			assert_near(cos(p.heading), 0.0, 1e-4, "standing people face the track")
	assert_true(sitting > 0 and talking >= 2 and talking % 2 == 0, "some sit (%d) and pairs talk (%d)" % [sitting, talking])
	# A train for the first edge: seated people among its passengers stand up and walk to the doors.
	var t := StationCrowd.CrowdTrain.new()
	t.id = "down#5"
	t.service = 0
	for u: float in [-30.0, -15.0, 0.0, 15.0, 30.0]:
		t.doors.append(Vector2(u, island.services[0].edge))
	t.open = 1.0
	t.dwell_left = 25.0
	t.load = 100
	crowd.step(1.0 / 60.0, 24, [t])
	for p in crowd.people:
		if p.state == StationCrowd.BOARDING:
			assert_eq(p.pose, StationCrowd.STAND, "boarders stand")
			assert_eq(p.seat, -1, "and leave the seat")
	for i in 25 * 60:
		t.dwell_left = 25.0 - i / 60.0
		crowd.step(1.0 / 60.0, 24, [t])
	var flow: StationCrowd.Flow = crowd.flows["down#5"]
	assert_eq(flow.boarded, flow.board, "everyone boarding reached a door")
	# Later arrivals walk to seats round the benches and sit.
	for i in 120 * 60:
		crowd.step(1.0 / 60.0, 24, [])
	var seated_after := 0
	for p in crowd.people:
		if p.pose == StationCrowd.SIT and p.state == StationCrowd.WAITING:
			seated_after += 1
			var s := spec.seats[p.seat]
			assert_near(Vector2(p.u, p.w).distance_to(Vector2(s.x, s.y)), 0.0, 0.16, "a newcomer sits on their seat")
	assert_true(seated_after > 0, "people sit again (%d)" % seated_after)
	return true


func test_the_hud_says_platforms_next_train_and_the_ride_s_next_stop_and_arrival() -> bool:
	var network := _network()
	var all := StationLayout.platforms(network)
	var alpha := _platform(all, "down:0")
	var down := network.line("down")
	var clock := 4.0 * 3600.0 + 17.0
	var row := StationLayout.departure_rows(alpha, clock, 1)[0]
	var text := Railway.station_details(alpha, clock, 9.0, StationLayout.platform_count(all, "a"))
	assert_true(text.begins_with("2 platforms · PF %d: " % row.platform), "platforms and the next train's platform (%s)" % text)
	assert_true(text.contains("Bravo") and text.ends_with("(%d min)" % StationLayout.minutes(row.journey)), "its arrival at the end of the run (%s)" % text)
	# Riding: standing at Alpha, then moving towards Bravo.
	var k := down.next_departure(0, clock)
	var standing := down.arrival_time(k, 0) + 5.0
	var at_stop := Railway.ride_details(down, k, standing, 9.0)
	assert_true(at_stop.begins_with("Leaves in %d s" % ceili(down.dwell_at(0) - 5.0)), "standing: when it leaves (%s)" % at_stop)
	var moving := down.arrival_time(k, 0) + down.dwell_at(0) + 2.0
	var ride := Railway.ride_details(down, k, moving, 9.0)
	var left := down.arrival_time(k, 1) - moving
	assert_true(ride.begins_with("Bravo: %d min" % StationLayout.minutes(left)), "moving: minutes to the next stop (%s)" % ride)
	return true


func test_a_platform_costs_a_few_thousand_triangles_in_two_surfaces() -> bool:
	var all := StationLayout.platforms(_network())
	var mats := RailMaterials.create()
	for key: String in ["down:0", "down:1"]:
		var built := StationView.build(_platform(all, key), 0, mats.station, mats.station_cut, [45.0, 45.0] as Array[float])
		assert_true(built.mesh != null and built.mesh.get_surface_count() == 2, "%s: opaque and cut surfaces" % key)
		assert_true(built.triangles < 9000, "%s: %d triangles" % [key, built.triangles])
		var kinds: Dictionary[StringName, int] = {}
		for s in built.signs:
			kinds[s.kind] = int(kinds.get(s.kind, 0)) + 1
		assert_eq(int(kinds.get(&"departure", 0)), 2, "%s: a departure board with two faces" % key)
		assert_eq(int(kinds.get(&"office", 0)), 1, "%s: the booking office's board" % key)
		assert_eq(int(kinds.get(&"pf", 0)), 4 * _platform(all, key).services.size(),"%s: two PF signs a face per edge" % key)
		print("    %s: %d triangles, %d solid triangles, %d signs" % [key, built.triangles, built.faces.size() / 3, built.signs.size()])
	return true
