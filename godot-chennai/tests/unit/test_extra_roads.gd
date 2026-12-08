extends TestCase
## The game's own roads and places on the maps and in the router (G-898): Kurinji Hill's ghat road
## from the junction on the mapped road to the view point, and the view point and the falls in the search.

var hill: HillData


func before_each() -> void:
	ExtraRoads.clear()
	hill = HillData.load_file()


func after_each() -> void:
	ExtraRoads.clear()


func test_the_ghat_road_runs_from_the_junction_to_the_view_point() -> bool:
	var road := hill.map_road("Ghat")
	assert_true(Road.MAIN_KINDS.has(road.kind), "drawn as a main road")
	var first := road.points[0]
	var last := road.points[road.points.size() - 1]
	assert_true(first.distance_to(hill.to_world(hill.junction)) < 0.5, "starts at the junction")
	assert_true(last.distance_to(hill.to_world(Vector2(hill.summit.x, hill.summit.z))) < hill.summit_radius + 5.0, "ends at the view point")
	var run := 0.0
	for i in road.points.size() - 1:
		var step := road.points[i].distance_to(road.points[i + 1])
		assert_true(step <= 20.5, "a point every 20 m or less")
		run += step
	assert_true(absf(run - hill.length()) < hill.length() * 0.03, "about the road's length (%.0f m)" % run)
	return true


func test_the_maps_and_the_search_find_the_hill() -> bool:
	var road := hill.map_road("Ghat")
	ExtraRoads.add_road(road)
	ExtraRoads.add_road(hill.map_road("Ghat"))
	assert_eq(ExtraRoads.roads.size(), 1, "one road of a name")
	assert_eq(ExtraRoads.near(road.points[40], 50.0).size(), 1, "near a point of it")
	assert_eq(ExtraRoads.near(road.points[0] + Vector2(5000, 0), 500.0).size(), 0, "not far off")
	assert_eq(ExtraRoads.in_rect(Rect2(road.points[10] - Vector2(10, 10), Vector2(20, 20))).size(), 1, "in a rect round it")
	var feed := MapRoadFeed.new()
	var lines := feed.nearby(road.points[60], 300.0)
	assert_true(lines.major.size() >= 20, "the minimap draws it as a main road (%d points)" % lines.major.size())
	ExtraRoads.add_place("Thendral Falls", "", "Waterfall", road.points[100])
	var geo := ChennaiGeoIndex.new()
	var found := geo.search("thendral", road.points[0])
	assert_true(not found.is_empty() and str(found[0]["name"]) == "Thendral Falls", "the search finds the falls")
	return true


func test_the_router_climbs_the_ghat_road_from_the_mapped_road() -> bool:
	var ghat := hill.map_road("Ghat")
	ExtraRoads.add_road(ghat, true)
	# A stand-in for the mapped road the foot road leaves: it passes 30 m from the junction.
	var main := Road.new()
	main.kind = &"primary"
	main.name = "Main"
	var j := ghat.points[0]
	# Its vertices are far apart (as mapped straights are): the link splits its edge.
	main.points = PackedVector2Array([j + Vector2(-600, 30), j + Vector2(600, 30)])
	var roads: Array[Road] = [main, ghat]
	var g := ChennaiRouter._build_graph(roads, "fastest")
	var from := g.nearest_node(j + Vector2(-600, 30))
	var to := g.nearest_node(ghat.points[ghat.points.size() - 1])
	var path := ChennaiRouter._astar(g, from, to, 1.0 / ChennaiRouter.MAX_SPEED_MPS)
	assert_true(not path.is_empty(), "a route from the main road to the view point")
	var on_ghat := 0
	for ei in path:
		if g.edge_name[ei] == "Ghat":
			on_ghat += 1
	assert_true(on_ghat > 100, "most of it on the ghat road (%d edges)" % on_ghat)
	# Unlinked, the two never meet.
	ExtraRoads.add_road(ghat, false)
	var g2 := ChennaiRouter._build_graph(roads, "fastest")
	var path2 := ChennaiRouter._astar(g2, g2.nearest_node(j + Vector2(-600, 30)), g2.nearest_node(ghat.points[ghat.points.size() - 1]), 1.0)
	assert_true(path2.is_empty(), "no link without linked ends")
	return true


## Merge of 7 Dec 2026 (phone gate): the game's wiring parses the hill's data on a worker thread after
## it joins the tree, not while the game loads; the maps get the road once it has.
func test_the_game_wiring_loads_the_hill_after_start_and_then_maps_it() -> bool:
	var holder := Node3D.new()
	root.add_child(holder)
	var body := Node3D.new()
	holder.add_child(body)
	var wiring := HillWiring.make(holder, body)
	assert_true(wiring.data == null, "nothing parsed while the game loads")
	wiring.register_on_maps()
	assert_eq(ExtraRoads.roads.size(), 0, "no road before the data")
	wiring.active = false
	holder.add_child(wiring)
	var loaded := await wait_until(func() -> bool: return wiring.data != null, 600)
	assert_true(loaded, "the data loads on a worker within 600 frames")
	await wait_frames(1)
	assert_eq(ExtraRoads.roads.size(), 1, "the ghat road is on the maps once loaded")
	assert_true(ExtraRoads.places.size() >= 1, "the view point is in the search")
	holder.queue_free()
	await wait_frames(1)
	return true
