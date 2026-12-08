## The bus and train side jobs from the real data (G-618, `TransitJobs`): the depots of the mission
## overlay's `work` list, the 21G route (OSM's mapped Tambaram to Broadway: the data has no route
## from Chennai Central to Tambaram, and 21G is the longest well-mapped trunk route through it, see
## G-618), the Beach to Tambaram line, merged stops, a seeded crowd, no fast travel during a job;
## stealing a bus (`Carjack`, G-615) and its crime (`Wanted` "busHijack").
extends "res://tests/unit/rules/rules_test.gd"

var _net: TransitNetwork = null
var _rail: RailNetwork = null


func net() -> TransitNetwork:
	if _net == null:
		_net = TransitNetwork.load_dir(TransitNetwork.DIR)
	return _net


func rail() -> RailNetwork:
	if _rail == null:
		_rail = RailNetwork.load_file()
	return _rail


func test_the_depots_load_from_the_overlay_with_their_text() -> bool:
	var list := TransitJobs.load_depots()
	gt(list.size(), 3, "bus and train depots")
	var kinds := {}
	for d in list:
		kinds[d.kind] = true
		ok(Tr.catalog("en").texts.has("work.%s.title" % d.id), "%s: an English title" % d.id)
		ok(Tr.catalog("en").texts.has("work.%s.brief" % d.id), "%s: an English brief" % d.id)
		ok(Tr.catalog("ta").texts.has("work.%s.title" % d.id), "%s: a Tamil title" % d.id)
		ok(d.radius > 0.0, "%s: a reach" % d.id)
	ok(kinds.has(TransitJobs.BUS_ROUTE) and kinds.has(TransitJobs.TRAIN_RUN), "both kinds")
	eq(TransitJobs.depots_from({}).size(), 0, "no work list: none")
	eq(TransitJobs.depots_from({"work": [{"id": "x", "kind": "boat", "place": {}}, 3]}).size(), 0, "damaged or unknown entries are skipped")
	return true


func test_21g_runs_from_tambaram_to_broadway_and_merges_its_stops() -> bool:
	var r := TransitJobs.find_route(net(), "21G")
	ok(r != null, "21G is in the data")
	if r == null:
		return true
	eq(net().stops[r.stops[0]].name, "Tambaram Bus Stand", "it starts at Tambaram's bus stand")
	gt(r.length(), 25000.0, "and is a long trunk route (%.1f km)" % (r.length() / 1000.0))
	var ks := TransitJobs.merged_stops(r, 0, r.stops.size() - 1)
	lt(ks.size(), r.stops.size(), "close stops merged (%d of %d)" % [ks.size(), r.stops.size()])
	for i in range(1, ks.size()):
		ge(r.stop_at[ks[i]] - r.stop_at[ks[i - 1]], TransitJobs.MERGE - 0.01 if i < ks.size() - 1 else 0.0, "kept stops %d and %d far enough apart" % [i - 1, i])
	eq(ks[ks.size() - 1], r.stops.size() - 1, "the last stop is kept")
	var d := TransitJobs.Depot.new()
	d.kind = TransitJobs.BUS_ROUTE
	d.route = "21G"
	d.from_stop = "Guindy"
	d.to_stop = "High Court"
	var s := TransitJobs.shift_for(net(), d)
	ok(s != null, "the Guindy half makes a shift")
	if s == null:
		return true
	eq(s.stops[0].name, "Guindy", "from Guindy")
	eq(s.stops[s.count() - 1].name, "High Court", "to the High Court stop")
	gt(s.count(), 8, "with stops on the way (%d)" % s.count())
	eq(s.stops[0].due, 0.0, "the timetable starts at the first stop")
	for i in range(1, s.count()):
		gt(s.stops[i].due, s.stops[i - 1].due, "due times in order (%d)" % i)
	return true


func test_the_crowd_is_seeded_and_fuller_at_the_rush() -> bool:
	var a := TransitJobs.crowd(12, 12.0, 7)
	var b := TransitJobs.crowd(12, 12.0, 7)
	eq(a, b, "the same job, the same crowd")
	eq(a[11].x, 0, "nobody boards at the last stop")
	eq(a[0].y, 0, "nobody alights at the first")
	var quiet := 0
	var rush := 0
	for seed_value in 20:
		for p in TransitJobs.crowd(10, 12.0, seed_value):
			quiet += p.x
		for p in TransitJobs.crowd(10, 9.0, seed_value):
			rush += p.x
	gt(rush, quiet, "more board at the rush (%d vs %d)" % [rush, quiet])
	return true


func test_the_beach_tambaram_line_reaches_tambaram_and_makes_the_train_jobs() -> bool:
	var line := rail().line("beach-tambaram")
	ok(line != null, "the line is in the rail data")
	if line == null:
		return true
	eq(line.stops[0].name, "Chennai Beach", "from Chennai Beach")
	eq(line.stops[line.stops.size() - 1].name, "Tambaram", "to Tambaram")
	for d in TransitJobs.load_depots():
		if d.kind != TransitJobs.TRAIN_RUN:
			continue
		var job := TransitJobs.train_job_for(rail(), d)
		ok(job != null, "%s makes a job" % d.id)
		if job != null:
			eq(job.line.stops[job.from].name, d.from_stop, "%s: from %s" % [d.id, d.from_stop])
			eq(job.line.stops[job.to].name, d.to_stop, "%s: to %s" % [d.id, d.to_stop])
			gt(job.count(), 2, "%s: several stops" % d.id)
	return true


func test_no_fast_travel_during_a_job() -> bool:
	ok(TransitJobs.allows_fast_travel(false), "allowed without a job")
	no(TransitJobs.allows_fast_travel(true), "never during one")
	return true


func test_a_bus_is_taken_only_standing_or_crawling() -> bool:
	ok(Carjack.bus_takeable("bus", 0.0), "a standing bus")
	ok(Carjack.bus_takeable("bus", Carjack.BUS_MAX_TAKE_SPEED - 0.1), "a crawling bus")
	no(Carjack.bus_takeable("bus", Carjack.BUS_MAX_TAKE_SPEED + 0.1), "not a moving one")
	no(Carjack.bus_takeable("ambulance", 0.0), "never an ambulance")
	no(Carjack.takeable("bus", 0.0), "buses only when asked for (the old rules unchanged)")
	ok(Carjack.takeable("bus", 0.0, Carjack.MAX_TAKE_SPEED, true), "asked for: yes")
	ok(Carjack.takeable("car", 5.0, Carjack.MAX_TAKE_SPEED, true), "cars as before")
	var bus := {"id": 3, "kind": "bus", "x": 0.0, "z": 0.0, "heading": 0.0, "speed": 0.5, "half_width": 1.3, "half_length": 5.5}
	eq(Carjack.pick(2.0, 0.0, [bus]), {}, "the old pick never takes a bus")
	eq(Carjack.pick(2.0, 0.0, [bus], Carjack.REACH, Carjack.MAX_TAKE_SPEED, true).get("id"), 3, "with buses it does")
	ok(Carjacking.on_driver_side(Vector2(2.0, 0.0), bus), "heading north, the east side is the driver's (right-hand drive)")
	no(Carjacking.on_driver_side(Vector2(-2.0, 0.0), bus), "the west is the kerb side (BOARD)")
	for h: float in [0.0, 9.0, 18.0]:
		var n := Carjack.bus_passengers(h, 0.5)
		ok(n >= 2 and n <= Carjack.BUS_PASSENGERS_MAX, "passengers at %d:00 (%d)" % [int(h), n])
	gt(Carjack.bus_passengers(9.0, 0.0), Carjack.bus_passengers(12.0, 0.0), "fuller at the rush")
	return true


func test_taking_a_bus_is_a_carjacking_and_a_little_more() -> bool:
	var w := Wanted.new()
	w.report("busHijack")
	eq(w.stars, 1, "one star")
	gt(float(Wanted.CRIMES["busHijack"]["points"]), float(Wanted.CRIMES["carjacking"]["points"]), "more heat than a car")
	var w2 := Wanted.new()
	w2.report("busHijack")
	w2.update(Wanted.RISE_GAP[1] + 0.1, true, false)
	w2.report("carjacking")
	eq(w2.stars, 2, "a bus then a car: two stars")
	return true


## Each depot stands where a player can walk up to it (as the contacts, G-595): off every
## carriageway, outside every building, a short walk from a road (regional world tiles).
func test_depots_stand_on_open_ground_beside_a_road() -> bool:
	var src := RegionalWorldSource.new()
	src.open_index()
	var lays := CityLayouts.create(src)
	for d in TransitJobs.load_depots():
		var p := d.position()
		var lay := lays.layout_for(src.cell_at(p))
		var hit := lay.nearest_road_point(p)
		ok(not hit.is_empty(), "%s: a road nearby" % d.id)
		if hit.is_empty():
			continue
		var road: Road = lay.roads[int(hit["road_index"])]
		var gap := (hit["point"] as Vector2).distance_to(p)
		gt(gap, road.width / 2.0 + 0.3, "%s: off the carriageway of %s (%.1f m)" % [d.id, road.name, gap])
		lt(gap, 30.0, "%s: a short walk from %s (%.1f m)" % [d.id, road.name, gap])
		no(lay.on_other_road(p, road.id, 0.3), "%s: on no other road" % d.id)
		var inside := false
		for b in src.read_chunk(src.cell_at(p)).buildings:
			inside = inside or StreetFurniture.point_in_polygon(p, b.outline)
		no(inside, "%s: outside every building" % d.id)
	return true


## The bay (G-624): each stop's mark moves from the mapped pole (anywhere from the middle of the
## road to 20 m beyond it, or across a divided road) to the left kerb of the road the route runs
## on, level with the pole; with no road found the pole stays.
func test_a_stops_mark_moves_from_the_pole_to_the_bay_at_the_kerb() -> bool:
	var r := TransitJobs.find_route(net(), "21G")
	if not check(r != null, "21G is in the data"):
		return true
	var s := TransitJobs.bus_shift(net(), r, 0, r.stops.size() - 1)
	var src := RegionalWorldSource.new()
	src.open_index()
	var lays := CityLayouts.create(src)
	var wrong_side := 0
	var on_kerb := 0
	for st in s.stops:
		gt(st.route_at, -0.01, "%s knows where it is along the route" % st.name)
		var f := r.direction_at(st.route_at)
		var left := Vector2(f.y, -f.x)
		if (st.pole - r.point_at(st.route_at)).dot(left) < 0.0:
			wrong_side += 1
		var p := r.point_at(st.route_at)
		var hit := lays.layout_for(src.cell_at(p)).nearest_road_point(p)
		if hit.is_empty() or (hit["point"] as Vector2).distance_to(p) > 8.0:
			continue
		var road: Road = lays.layout_for(src.cell_at(p)).roads[int(hit["road_index"])]
		var kerb := ((hit["point"] as Vector2) - p).dot(left) + road.width / 2.0
		TransitJobs.fit_bay(r, st, kerb)
		ok(st.bay_fitted, "%s fitted" % st.name)
		var bay := st.position()
		near((bay - p).dot(left), maxf(TransitJobs.BAY_MIN, kerb - TransitJobs.BAY_INSET), 2, "%s: the mark is just inside the left kerb" % st.name)
		near((bay - p).dot(f), 0.0, 2, "%s: level with the pole along the road" % st.name)
		# A bus in the left lane of that road (clear of its kerb, as the job places it): its front
		# door, on its left side 1.3 m from its middle, has the mark on its kerb side.
		var lane := clampf(kerb - 1.6, 0.0, 3.0)
		ok(BusRouteShift.kerb_side(p - f * 20.0 + left * (lane + 1.3), f, bay), "%s: on the kerb side of a bus in the left lane" % st.name)
		on_kerb += 1
	gt(wrong_side, 0, "the data has poles on the far side of the route's line (%d)" % wrong_side)
	gt(on_kerb, s.count() / 2, "most stops get a bay (%d of %d)" % [on_kerb, s.count()])
	var lone := BusRouteShift.Stop.make("x", 5.0, 6.0, 0.0, 0, 0)
	TransitJobs.fit_bay(r, lone, -1.0)
	eq(lone.position(), Vector2(5.0, 6.0), "no road: the pole stays")
	return true


## The side job's medal is kept with the missions' medals (the best one) and saved with them.
func test_a_side_job_medal_is_kept_and_saved() -> bool:
	var runner := MissionRunner.new([], {}, [], {})
	var key := TransitJobsLayer.medal_key("bus-21g-tambaram")
	eq(key, "work:bus-21g-tambaram", "a key of its own, never a mission id")
	runner.record_medal(key, Medals.SILVER)
	eq(runner.medal_of(key), Medals.SILVER, "kept")
	runner.record_medal(key, Medals.BRONZE)
	eq(runner.medal_of(key), Medals.SILVER, "the best one stays")
	runner.record_medal(key, Medals.NONE)
	eq(runner.medal_of(key), Medals.SILVER, "no medal changes nothing")
	runner.record_medal(key, Medals.GOLD)
	var again := MissionRunner.new([], {}, [], runner.extras_state())
	eq(again.medal_of(key), Medals.GOLD, "saved and loaded with the missions' medals")
	return true
