extends TestCase
## The airfields of the world (airport work, part B): runways fitted from the map, their idents and
## thresholds, the taxi graph and routes from a gate to a runway.


func _data() -> AirportData:
	var d := AirportData.load_default()
	assert_eq(d.error, "", "airports.json loads")
	return d


func test_three_airfields_with_the_main_one_first() -> bool:
	var d := _data()
	assert_eq(d.airports.size(), 3, "three airfields")
	var ids: Array[String] = []
	for a in d.airports:
		ids.append(str(a["id"]))
	assert_eq(ids[0], "MAA", "Chennai first")
	check(ids.has("TBM") and ids.has("CHV"), "Tambaram and Cholavaram are there")
	var maa := d.airport("MAA")
	assert_eq((maa["runways"] as Array).size(), 2, "two runways at Chennai")
	check((maa["gates"] as Array).size() >= 50, "many gates")
	check(bool((maa["tower"] as Dictionary)["invented"]), "the tower is marked invented")
	return true


func test_runway_ends_are_opposite_and_the_idents_match() -> bool:
	var d := _data()
	for a in d.airports:
		for r: Dictionary in a["runways"]:
			var ends := r["ends"] as Array[Dictionary]
			assert_eq(ends.size(), 2, "%s %s has two ends" % [a["id"], r["ref"]])
			var h0 := float(ends[0]["heading_deg"])
			var h1 := float(ends[1]["heading_deg"])
			var diff := absf(fposmod(h1 - h0, 360.0) - 180.0)
			check(diff < 0.2, "%s %s ends are 180 degrees apart (%.2f)" % [a["id"], r["ref"], diff])
			for e in ends:
				var n := int(round(float(e["heading_deg"]) / 10.0)) % 36
				if n == 0:
					n = 36
				# The mapped ref names the end; it may differ by one number from the fitted line's rounding.
				var off := absi(posmod(int(str(e["ident"])) - n + 18, 36) - 18)
				check(off <= 1, "%s %s ident %s follows the heading %.1f" % [a["id"], r["ref"], e["ident"], float(e["heading_deg"])])
			var ref_parts := str(r["ref"]).split("/")
			assert_eq(str(ends[0]["ident"]), ref_parts[0], "%s: first end is the ref's first number" % r["ref"])
			assert_eq(str(ends[1]["ident"]), ref_parts[1], "%s: second end is the ref's second number" % r["ref"])
			# Heading really is the direction of travel from the end towards the other one.
			var dir := ((ends[1]["threshold"] as Vector2) - (ends[0]["threshold"] as Vector2)).normalized()
			var expect := rad_to_deg(atan2(dir.x, -dir.y))
			assert_near(absf(fposmod(expect - h0 + 180.0, 360.0) - 180.0), 0.0, 0.2, "%s heading along the line" % r["ref"])
	return true


func test_thresholds_lie_on_the_fitted_centre_line() -> bool:
	var d := _data()
	var maa := d.airport("MAA")
	var r07 := d.runway("07")
	assert_eq(str(r07["airport_id"]), "MAA", "runway 07 is at Chennai")
	assert_near(float(r07["length"]), 3657.0, 5.0, "07/25 is about 3.66 km")
	assert_near(float(r07["width"]), 45.0, 0.1, "45 m wide")
	for r: Dictionary in maa["runways"]:
		var a := r["center_a"] as Vector2
		var b := r["center_b"] as Vector2
		for e: Dictionary in r["ends"]:
			var t := e["threshold"] as Vector2
			var q := Geometry2D.get_closest_point_to_segment(t, a, b)
			assert_near(q.distance_to(t), 0.0, 0.5, "threshold %s on the centre line" % e["ident"])
		assert_near(a.distance_to(b), float(r["length"]), 0.5, "length of %s" % r["ref"])
	check((d.runway("25")["end"] as Dictionary)["ident"] == "25", "runway(25) gives the 25 end")
	check(d.runway("99").is_empty(), "no runway 99")
	check(d.runway("12", "TBM")["airport_id"] == "TBM", "12 at Tambaram on request")
	return true


func test_runway_at_finds_the_pavement_and_nothing_beside_it() -> bool:
	var d := _data()
	var r := d.runway("07")
	var mid := r["center"] as Vector2
	check(not d.runway_at(mid).is_empty(), "the middle of the runway is a runway")
	var dir := r["dir"] as Vector2
	var side := Vector2(-dir.y, dir.x)
	check(d.runway_at(mid + side * 30.0, 0.0).is_empty(), "30 m off the centre line is not (45 m wide)")
	check(not d.runway_at(mid + side * 30.0, 10.0).is_empty(), "but within a 10 m margin")
	check(d.runway_at(Vector2.ZERO).is_empty(), "the city's centre is no runway")
	return true


func test_a_route_runs_from_a_gate_to_a_runway_threshold() -> bool:
	var d := _data()
	var maa := d.airport("MAA")
	var g := d.taxi_graph("MAA")
	var nodes := g["nodes"] as Array[Vector2]
	check(nodes.size() > 300, "a real graph (%d nodes)" % nodes.size())
	check((g["edges"] as Array).size() >= nodes.size() - 80, "mostly connected")
	var gates := maa["gates"] as Array[Dictionary]
	var gate := gates[0]["pos"] as Vector2
	for ident: String in ["07", "25", "12", "30"]:
		var rw := d.runway(ident, "MAA")
		var th := (rw["end"] as Dictionary)["threshold"] as Vector2
		var path := d.route(gate, th, "MAA")
		check(path.size() >= 4, "gate to %s: a path of %d points" % [ident, path.size()])
		assert_near(path[0].distance_to(gate), 0.0, 0.01, "starts at the gate")
		assert_near(path[path.size() - 1].distance_to(th), 0.0, 0.01, "ends at the threshold")
		var length := 0.0
		for i in path.size() - 1:
			length += path[i].distance_to(path[i + 1])
			check(path[i].distance_to(path[i + 1]) < 700.0, "no leap of 700 m between route points (%s)" % ident)
		check(length >= gate.distance_to(th) - 1.0 and length < gate.distance_to(th) * 3.0 + 600.0, "route to %s is a plausible length (%.0f m for %.0f straight)" % [ident, length, gate.distance_to(th)])
	# Every gate can reach runway 07 (no stand is cut off from the graph).
	var th07 := (d.runway("07", "MAA")["end"] as Dictionary)["threshold"] as Vector2
	var cut_off := 0
	for gt in gates:
		var p := d.route(gt["pos"] as Vector2, th07, "MAA")
		if p.size() < 3:
			cut_off += 1
	assert_eq(cut_off, 0, "no gate is cut off from runway 07")
	return true


func test_an_airstrip_without_taxiways_routes_along_its_runway() -> bool:
	var d := _data()
	check((d.airport("CHV")["taxiways"] as Array).is_empty(), "Cholavaram has no taxiways")
	var from := Vector2(-6000.0, -13000.0)
	var to := Vector2(-5800.0, -13500.0)
	var path := d.route(from, to, "CHV")
	check(path.size() >= 2, "a route of at least from and to")
	assert_near(path[0].distance_to(from), 0.0, 0.01, "starts at from")
	assert_near(path[path.size() - 1].distance_to(to), 0.0, 0.01, "ends at to")
	assert_eq(AirportData.new().route(from, to).size(), 2, "no airports at all: a straight line")
	return true


func test_footprints_cover_the_runways() -> bool:
	var d := _data()
	var maa := d.airport("MAA")
	var prints := AirportData.footprints(maa, 2.0)
	check(prints.size() > 100, "runways, taxiways and aprons (%d)" % prints.size())
	var mid := (d.runway("07")["center"] as Vector2)
	var hit := false
	for p in prints:
		if p["kind"] == &"runway" and Geometry2D.is_point_in_polygon(mid, p["poly"] as PackedVector2Array):
			hit = true
	check(hit, "the runway's middle is inside a runway footprint")
	return true
