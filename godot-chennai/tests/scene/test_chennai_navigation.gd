extends TestCase
## Integration tests for the main-game Chennai navigation system:
## ChennaiGeoIndex, ChennaiRouter, StreetNameService, MissionHud banners/guidance,
## FullMap offline search/routing, and Minimap route overlay.


func test_geo_index_street_service_and_router_integration() -> bool:
	var geo := ChennaiGeoIndex.new()
	var err := geo.open()
	assert_eq(err, "", "ChennaiGeoIndex opens read-only OSM world cleanly")
	assert_true(geo.loaded and geo.all_pois.size() > 1000, "POIs indexed")
	assert_true(geo.metro_tracks.size() > 100 and geo.metro_stations.size() > 20, "Chennai Metro tracks & stations loaded from OSM")
	assert_true(geo.road_tags.size() > 500, "Tamil/alt road tags loaded from OSM (%d roads)" % geo.road_tags.size())

	var hits := geo.search("Egmore", Vector2(40.0, 60.0), 5)
	assert_true(not hits.is_empty(), "Egmore found offline")

	var gps_hits := geo.search("13.0850, 80.2101", Vector2.ZERO, 3)
	assert_true(not gps_hits.is_empty() and str(gps_hits[0]["category"]) == "GPS Coordinate", "GPS coordinate search works")

	var svc := StreetNameService.new()
	svc.geo = geo
	var streets: Array[String] = []
	var locs: Array[String] = []
	svc.on_street_entered.connect(func(s: String, _l: String, _ta: String) -> void: streets.append(s))
	svc.on_locality_entered.connect(func(l: String, _ta: String) -> void: locs.append(l))

	svc.update_player(0.3, Vector2(40.0, 60.0), false)
	assert_true(not locs.is_empty() and locs[0] == "Anna Nagar", "locality entered signal emitted")
	assert_true(not streets.is_empty(), "street entered signal emitted: %s" % (streets[0] if not streets.is_empty() else ""))

	var stops: Array[Dictionary] = [
		{"role": "start", "name": "Anna Nagar", "pos": Vector2(40.0, 60.0)},
		{"role": "dest", "name": "Egmore", "pos": Vector2(5279.0, 782.0)},
	]
	var route := ChennaiRouter.compute_route(geo, stops, "fastest")
	assert_true(bool(route.get("ok", false)), "ChennaiRouter A* succeeded")
	assert_true((route["polyline"] as PackedVector2Array).size() > 10, "route polyline populated")
	return true


func test_full_map_hud_and_minimap_navigation_wiring() -> bool:
	var geo := ChennaiGeoIndex.new()
	assert_eq(geo.open(), "", "geo index ready")
	var svc := StreetNameService.new()
	svc.geo = geo

	var hud := MissionHud.new()
	root.add_child(hud)
	await wait_frames(2)

	hud.show_street_banner("ENTERING STREET", "ANNA NAGAR 2ND AVENUE", "Anna Nagar, Chennai", 2.0)
	assert_true(hud.street_banner.visible, "MissionHud street banner shown")

	# The centre route card is gone (owner, 28 Nov 2026): the minimap's turn strip carries the route.
	assert_true(hud.find_child("NavGuidance", true, false) == null, "no route card in the middle of the screen")
	hud.minimap.set_turn(&"left", "250 m", "Poonamallee High Road", "2.1 km left · 4 min")
	assert_true(hud.minimap.turn_strip.visible and hud.minimap.strip_text().ends_with("2.1 km left · 4 min"), "the turn strip carries the distance left")

	var map := FullMap.new()
	map.geo_index = geo
	map.street_service = svc
	root.add_child(map)
	map.open(Vector2(40.0, 60.0), 0.0, MapRoads.new(), MapRoads.new(), [] as Array[Dictionary])
	await wait_frames(2)

	var emitted := []
	map.route_requested.connect(func(r: Dictionary) -> void: emitted.append(r))
	map._dest_stop = {"role": "dest", "name": "Egmore Station", "pos": Vector2(5279.0, 782.0)}
	map._recompute_route()
	assert_true(not emitted.is_empty() and bool((emitted[0] as Dictionary).get("ok", false)), "FullMap emits computed route")

	hud.minimap.route_polyline = (emitted[0] as Dictionary)["polyline"]
	hud.minimap.queue_redraw()
	await wait_frames(1)
	assert_true(hud.minimap.route_polyline.size() > 10, "Minimap receives active route polyline")

	map.queue_free()
	hud.queue_free()
	await wait_frames(1)
	return true


## Decision 1A (the Madras 24/7 proposal, 29 Nov 2026): the turn strip is the only nav widget,
## so it must carry the street and status text through `Tr` (Tamil works), and pulse once in
## amber the moment a turn comes under `Minimap.PULSE_DISTANCE`, never before and never twice.
func test_turn_strip_pulses_once_under_60m_and_text_is_translated() -> bool:
	var saved_mode := Tr.mode
	Tr.set_mode(Tr.Mode.ENGLISH)
	var hud := MissionHud.new()
	root.add_child(hud)
	await wait_frames(2)
	var map := hud.minimap

	# Far from the turn: no pulse. (`pulses` is an Array so the connected lambda, which GDScript
	# captures by value, still mutates the one the test reads: a reference type.)
	var pulses: Array[int] = [0]
	map.pulsed.connect(func() -> void: pulses[0] += 1)
	map.set_turn(&"left", "250 m", "Anna Arch Road", "5.9 km left · 14 min", 250.0)
	assert_eq(pulses[0], 0, "no pulse 250 m from the turn")
	assert_eq(map.pulse_count, 0, "pulse_count agrees")

	# Still the same turn, now under 60 m: pulses exactly once.
	map.set_turn(&"left", "45 m", "Anna Arch Road", "5.6 km left · 13 min", 45.0)
	assert_eq(pulses[0], 1, "pulses once when the turn comes under 60 m")
	assert_eq(map.pulse_count, 1, "pulse_count agrees")

	# The distance keeps falling, same turn: it does not pulse again.
	map.set_turn(&"left", "20 m", "Anna Arch Road", "5.6 km left · 13 min", 20.0)
	assert_eq(pulses[0], 1, "the same turn does not pulse twice")

	# A new turn, already under 60 m: pulses again.
	map.set_turn(&"right", "55 m", "8th Street", "5.4 km left · 13 min", 55.0)
	assert_eq(pulses[0], 2, "the next turn gets its own pulse")

	# Status text goes through Tr: English, then Tamil.
	assert_eq(Tr.t("nav.arrived_tag"), "ARRIVED", "English arrival tag")
	Tr.set_mode(Tr.Mode.TAMIL)
	assert_true(Tr.t("nav.arrived_tag") != "ARRIVED", "Tamil arrival tag differs from English")
	assert_true(Tr.t("nav.left", [MapProjection.distance_text(500.0), 2]) != "", "Tamil nav.left resolves")
	Tr.set_mode(saved_mode)

	hud.queue_free()
	await wait_frames(1)
	return true


func test_curved_turns_minimap_trimming_and_car_pickup_reroute() -> bool:
	var geo := ChennaiGeoIndex.new()
	assert_eq(geo.open(), "", "geo index ready")
	# Curved multi-segment junction must still emit a crisp TURN RIGHT / TURN LEFT rather than only CONTINUE
	var segs: Array[Dictionary] = [
		{"from": Vector2(0, 0), "to": Vector2(0, -40), "len": 40.0, "name": "Anna Nagar 2nd Ave", "kind": &"primary"},
		{"from": Vector2(0, -40), "to": Vector2(6, -50), "len": 11.6, "name": "Anna Nagar 2nd Ave", "kind": &"primary"},
		{"from": Vector2(6, -50), "to": Vector2(16, -55), "len": 11.2, "name": "Egmore High Rd", "kind": &"primary"},
		{"from": Vector2(16, -55), "to": Vector2(60, -55), "len": 44.0, "name": "Egmore High Rd", "kind": &"primary"},
	]
	var stops: Array[Dictionary] = [
		{"role": "start", "name": "Anna Nagar", "pos": Vector2(0, 0)},
		{"role": "dest", "name": "Egmore", "pos": Vector2(60, -55)},
	]
	var steps := ChennaiRouter._build_turn_steps(segs, stops)
	var has_right := false
	for st: Dictionary in steps:
		if str(st.get("maneuver", "")) in ["TURN RIGHT", "SLIGHT RIGHT"]:
			has_right = true
	assert_true(has_right, "gradual curved intersection generates right turn step (%s)" % str(steps))

	# Full route Anna Nagar -> Egmore (~7 km): verify valid route, destination pin, and Minimap trail trimming
	var anna := Vector2(40.0, 60.0)
	var egmore := Vector2(5279.0, 782.0)
	var route := ChennaiRouter.compute_route(geo, [
		{"role": "start", "name": "Anna Nagar", "pos": anna},
		{"role": "dest", "name": "Egmore", "pos": egmore},
	], "fastest")
	assert_true(bool(route.get("ok", false)), "Anna Nagar to Egmore route succeeds")
	var poly: PackedVector2Array = route["polyline"]
	var half_pt := NextTurn.point_along(poly, float(route["total_distance"]) * 0.5)
	var half_prog := NextTurn.progress_along(poly, half_pt, 0.0)
	var trimmed := NextTurn.remaining_polyline(poly, half_pt, half_prog)
	assert_true(trimmed.size() >= 2 and trimmed.size() < poly.size(), "traveled portion removed from polyline (%d -> %d pts)" % [poly.size(), trimmed.size()])
	assert_true(trimmed[0].distance_to(half_pt) < 5.0, "trimmed line begins at current position")
	assert_true(trimmed[trimmed.size() - 1].distance_to(poly[poly.size() - 1]) < 0.5, "trimmed line ends at destination")

	# Failed route update must NEVER erase an existing active route on Minimap or MissionsLayer
	var layer := MissionsLayer.new()
	var hud := MissionHud.new()
	root.add_child(hud)
	layer.hud = hud
	await wait_frames(2)
	layer._on_full_map_route(route)
	assert_true(hud.minimap.route_polyline.size() == poly.size(), "initial route loaded onto minimap")
	layer._on_full_map_route({"ok": false, "reason": "transient gap"})
	assert_true(bool(layer._player_route.get("ok", false)) and hud.minimap.route_polyline.size() == poly.size(), "transient failed reroute never erases direction")
	layer._on_full_map_route({})
	assert_true(hud.minimap.route_polyline.is_empty(), "explicit clear removes route on arrival")

	hud.queue_free()
	layer.queue_free()
	await wait_frames(1)
	return true
