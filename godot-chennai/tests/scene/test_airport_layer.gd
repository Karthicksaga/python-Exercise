extends TestCase
## The airport layer (part B): flat runway colliders on the WORLD layer, nothing of the city on the
## pavement, built only near the player, the parked aircraft on stands and not on runways.

var layer: AirportLayer
var data: AirportData


func before_each() -> void:
	data = AirportData.load_default()
	layer = AirportLayer.make(null, data)
	# The player stands on the apron: the layer keeps the airfield while the game runs.
	layer.focus = Vector2(-4500.0, 11000.0)
	root.add_child(layer)


## The height of the first WORLD-layer collider under a scene point, or NAN.
func _ground_y(p: Vector3) -> float:
	var space := layer.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, 40, 0), p + Vector3(0, -5, 0), PhysicsLayers.WORLD)
	var hit := space.intersect_ray(q)
	return NAN if hit.is_empty() else (hit["position"] as Vector3).y


func test_the_airfield_is_built_with_every_part() -> bool:
	check(layer.build_now("MAA"), "MAA builds")
	check(layer.is_built("MAA"), "all steps taken")
	var node := layer.views["MAA"]
	for part: String in ["Surface", "Paint", "Lights", "Buildings", "Runways", "Pavement0", "Structures0"]:
		check(node.has_node(part), "%s is in the scene" % part)
	var stats: Dictionary = node.get_meta(&"stats") as Dictionary
	check(int(stats["lights"]) > 300, "lights (%d)" % int(stats["lights"]))
	check(int(stats["paint_tris"]) > 1000, "paint (%d triangles)" % int(stats["paint_tris"]))
	check(int(stats["slabs"]) == 2, "a slab per runway")
	assert_eq(int(stats["fallbacks"]), 0, "every pavement polygon triangulated")
	var surface := node.get_node("Surface") as MeshInstance3D
	assert_eq(surface.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "pavement casts no shadow")
	# The bodies are on the WORLD layer and only that.
	for child in node.get_children():
		if child is StaticBody3D:
			assert_eq((child as StaticBody3D).collision_layer, PhysicsLayers.WORLD, "%s is on the world layer" % child.name)
	return true


func test_each_runway_is_flat_within_two_centimetres() -> bool:
	layer.build_now("MAA")
	await wait_physics_frames(3)
	var maa := data.airport("MAA")
	for r: Dictionary in maa["runways"]:
		var ca := r["center_a"] as Vector2
		var dir := r["dir"] as Vector2
		var side := Vector2(-dir.y, dir.x)
		var lo := INF
		var hi := -INF
		var hits := 0
		var length := float(r["length"])
		var width := float(r["width"])
		for i in 41:
			for lat: float in [-width / 2.0 + 1.0, 0.0, width / 2.0 - 1.0]:
				var w := ca + dir * (1.0 + (length - 2.0) * i / 40.0) + side * lat
				var y := _ground_y(WorldOrigin.to_scene(w, 0.0))
				if is_nan(y):
					continue
				hits += 1
				lo = minf(lo, y)
				hi = maxf(hi, y)
		assert_eq(hits, 41 * 3, "runway %s: a collider under every sample" % r["ref"])
		check(hi - lo <= 0.02, "runway %s is flat: %.4f m between %.4f and %.4f" % [r["ref"], hi - lo, lo, hi])
		assert_near(hi, AirportBuild.Y_RUNWAY, 0.02, "runway %s height" % r["ref"])
	return true


func test_taxiways_aprons_and_stands_are_solid_at_their_height() -> bool:
	layer.build_now("MAA")
	await wait_physics_frames(3)
	var maa := data.airport("MAA")
	var gates := maa["gates"] as Array[Dictionary]
	var checked := 0
	for k: int in [0, 20, 60, 100]:
		var g := gates[k]
		var h := deg_to_rad(float(g["heading_deg"]))
		var p := (g["pos"] as Vector2) - Vector2(sin(h), -cos(h)) * 25.0
		var y := _ground_y(WorldOrigin.to_scene(p, 0.0))
		assert_near(y, AirportBuild.Y_APRON, 0.02, "stand of gate %s" % g["ref"])
		checked += 1
	var t := (maa["taxiways"] as Array[Dictionary])[10]
	var pts := t["points"] as Array[Vector2]
	var mid := pts[pts.size() / 2]
	var yt := _ground_y(WorldOrigin.to_scene(mid, 0.0))
	check(not is_nan(yt) and yt >= AirportBuild.Y_APRON - 0.01 and yt <= AirportBuild.Y_RUNWAY + 0.01, "taxiway %s is solid (%.3f)" % [t["name"], yt])
	# Off the airfield nothing of the layer is there.
	check(is_nan(_ground_y(WorldOrigin.to_scene(Vector2(-7500.0, 11000.0), 0.0))), "no collider off the pavement")
	return checked == 4


func test_the_tower_and_terminals_are_solid() -> bool:
	layer.build_now("MAA")
	await wait_physics_frames(3)
	var maa := data.airport("MAA")
	var tower := (maa["tower"] as Dictionary)["pos"] as Vector2
	var space := layer.get_world_3d().direct_space_state
	var from := WorldOrigin.to_scene(tower + Vector2(-30, 0), 20.0)
	var to := WorldOrigin.to_scene(tower, 20.0)
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, PhysicsLayers.WORLD))
	check(not hit.is_empty(), "a ray at the tower's shaft hits it")
	return true


func test_an_airfield_is_built_near_the_player_and_dropped_far_away() -> bool:
	layer.focus = Vector2.ZERO
	layer.refresh(layer.focus)
	assert_eq(layer.views.size(), 0, "nothing near the city's centre")
	layer.focus = Vector2(-4500.0, 11000.0)
	layer.refresh(layer.focus)
	# 3 km from Chennai's bounds: only that airfield (the others are 8 km and more away).
	var ok := await wait_until(func() -> bool: return layer.is_built("MAA"), 600)
	check(ok, "MAA is built in game time without anybody calling build_now")
	assert_eq(layer.views.keys(), ["MAA"], "only Chennai")
	layer.focus = Vector2.ZERO
	layer.refresh(layer.focus)
	assert_eq(layer.views.size(), 0, "dropped when far")
	await wait_physics_frames(2)
	return true


func test_each_frame_adds_one_step_only() -> bool:
	layer.refresh(layer.focus)
	await wait_until(func() -> bool: return layer.views.has("MAA"), 600)
	var steps := int((layer.views["MAA"].get_meta(&"stats") as Dictionary)["steps"])
	check(steps >= 8, "the airfield comes in many steps (%d)" % steps)
	var frames := 0
	while not layer.is_built("MAA") and frames < 600:
		var before := layer.views["MAA"].get_child_count()
		await tree.process_frame
		frames += 1
		check(layer.views["MAA"].get_child_count() - before <= 1, "at most one node per frame")
	check(layer.is_built("MAA"), "finished")
	return true


## Which footprints (margin 0) a polygon overlaps by more than `limit` m2.
func _overlaps(poly: PackedVector2Array, prints: Array[Dictionary], limit: float) -> Array[String]:
	var out: Array[String] = []
	for p in prints:
		if Clearway.overlap_area(poly, p["poly"] as PackedVector2Array) > limit:
			out.append(str(p["kind"]))
	return out


func test_no_building_tree_or_pole_stands_on_the_pavement() -> bool:
	var base := CityTestKit.regional_kit()
	var src := base.source as RegionalWorldSource
	var clear := Clearway.load_default(src.get_grid_origin(), src.get_chunk_size())
	check(clear.air_polygons > 100, "the airfields are in the clearway (%d polygons)" % clear.air_polygons)
	var maa := data.airport("MAA")
	var prints := AirportData.footprints(maa, 0.0)
	var bounds := (maa["bounds"] as Rect2).grow(60.0)
	var cells: Dictionary[Vector2i, bool] = {}
	for x in range(int(bounds.position.x), int(bounds.end.x), 100):
		for z in range(int(bounds.position.y), int(bounds.end.y), 100):
			cells[src.cell_at(Vector2(x, z))] = true
	var left := 0
	var bad: PackedStringArray = []
	var drops: Dictionary[int, bool] = {}
	for key: String in ["terminals", "hangars"]:
		for t: Dictionary in maa[key]:
			drops[int(t["osm_id"])] = true
	for cell: Vector2i in cells:
		var chunk := src.read_chunk(cell)
		src.apply_fusion(chunk)
		var layout := base.layouts.layout_for(cell)
		var size := layout.chunk_size
		var square := Rect2(src.get_grid_origin() + Vector2(cell) * size, Vector2(size, size))
		for b in clear.clear_chunk(chunk.buildings, layout, square):
			left += 1
			if drops.has(b.id):
				bad.append("terminal or hangar %d is still a chunk building" % b.id)
			var hit := _overlaps(b.outline, prints, 0.05)
			if not hit.is_empty():
				bad.append("building %d overlaps %s" % [b.id, hit])
	check(left > 1000, "buildings were checked (%d)" % left)
	assert_eq(", ".join(bad), "", "no building on the pavement")
	# Points: the middle of each runway, a taxiway point and a stand.
	var probes: Array[Vector2] = []
	for r: Dictionary in maa["runways"]:
		probes.append(r["center"] as Vector2)
	var tw := (maa["taxiways"] as Array[Dictionary])[5]["points"] as Array[Vector2]
	probes.append(tw[tw.size() / 2])
	probes.append((maa["gates"] as Array[Dictionary])[3]["pos"] as Vector2 - Vector2(0, 10))
	var spots: Array[TreeSpot] = []
	for p in probes:
		var s := TreeSpot.new()
		s.position = p
		spots.append(s)
		check(clear.on_air(p) or clear.on_deck(p), "%s is kept clear of poles and props" % p)
	var far := TreeSpot.new()
	far.position = Vector2(-7500.0, 11000.0)
	spots.append(far)
	assert_eq(clear.clear_plants(spots).size(), 1, "trees on the pavement are left out, others stay")
	return true


func test_traffic_keeps_off_runways() -> bool:
	var rw := data.runway("07")
	var mid := rw["center"] as Vector2
	var dir := rw["dir"] as Vector2
	var over := PackedVector2Array([mid - dir * 200.0, mid + dir * 200.0])
	check(data.line_on_runway(over), "a road along the runway is on it")
	check(not data.line_on_runway(PackedVector2Array([Vector2(0, 0), Vector2(100, 0)])), "a road in the city is not")
	return true


func test_the_parked_aircraft_stand_on_stands_clear_of_runways_and_taxiways() -> bool:
	var maa := data.airport("MAA")
	# A narrow-body's wing tip is 18 m from its middle: nothing of it may reach a runway or taxiway.
	var wide := AirportData.footprints(maa, 20.0)
	var stands := AirportData.footprints(maa, 0.0)
	var seen := 0
	for s in TransportScenery.load_spots():
		if s.model != "airliner_narrowbody" and s.model != "helicopter_utility":
			continue
		seen += 1
		var reach := 20.0 if s.model == "airliner_narrowbody" else 8.0
		for fp in AirportData.footprints(maa, reach):
			if fp["kind"] == &"apron":
				continue
			check(not Geometry2D.is_point_in_polygon(s.at, fp["poly"] as PackedVector2Array), "%s at %s is %.0f m clear of %s" % [s.model, s.at, reach, fp["kind"]])
		var on_apron := false
		for fp in stands:
			if fp["kind"] == &"apron" and Geometry2D.is_point_in_polygon(s.at, fp["poly"] as PackedVector2Array):
				on_apron = true
		check(on_apron, "%s at %s stands on an apron or a gate's stand" % [s.model, s.at])
	assert_eq(seen, 3, "two airliners and a helicopter")
	check(wide.size() > 100, "footprints exist")
	return true
