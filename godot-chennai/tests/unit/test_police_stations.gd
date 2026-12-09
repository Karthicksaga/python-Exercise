extends TestCase
## Police stations (G-915 to G-917): every police point of the world data gets a station, laid out
## by rule beside the nearest road (a walled compound on open ground, props along a mapped station
## building, props round the name board where nothing fits), within a phone budget, with a rack
## whose gun is a crime to take (two stars) and a police car parked at each. The place models
## (G-919: two station buildings, the guard booth, the check post) stand where the plan puts them,
## within their budgets, with their CC BY credits on the ABOUT page.

const Works := preload("res://tests/unit/test_road_works.gd")


func _building(id: int, lo: Vector2, hi: Vector2) -> Building:
	var b := Building.new()
	b.id = id
	b.outline = PackedVector2Array([lo, Vector2(hi.x, lo.y), hi, Vector2(lo.x, hi.y)])
	b.height = 9.0
	return b


func _plan(point: Vector2, buildings: Array[Building] = []) -> PoliceStations.Site:
	return PoliceStations.plan(point, Works.streets(), buildings, StreetFurniture.building_boxes(buildings))


func _none_on_a_carriageway(s: PoliceStations.Site, layout: CityLayout) -> bool:
	var ok := true
	for kind: StringName in s.props:
		for at: Vector3 in s.props[kind]:
			if layout.on_carriageway(s.to_world(at), 0.2):
				ok = false
	ok = ok and (not s.has_rack or not layout.on_carriageway(s.rack_world(), 0.0))
	return check(ok, "no prop, nor the rack, on a carriageway")


func test_every_police_point_of_the_world_data_is_a_station() -> bool:
	var source := RegionalWorldSource.new()
	if source.open_index() != "":
		return check(false, "the regional world opens")
	var raw := 0
	for key: Vector2i in source.tiles:
		for p in source.tiles[key].pois:
			if p.kind == &"police":
				raw += 1
	var pts := PoliceStations.points(source)
	check(pts.size() >= 50, "%d stations from %d police points (78 on 4 Dec 2026)" % [pts.size(), raw])
	check(pts.size() <= raw, "never more stations than points")
	var bounds := source.get_bounds()
	var close := 0
	for i in pts.size():
		check(bounds.has_point(pts[i]), "station %s inside the world" % pts[i])
		for j in range(i + 1, pts.size()):
			if pts[i].distance_to(pts[j]) < PoliceStations.DEDUPE:
				close += 1
	assert_eq(close, 0, "no two stations closer than %d m" % PoliceStations.DEDUPE)
	assert_eq(PoliceStations.points(source), pts, "the same list every time")
	return true


func test_open_ground_gets_a_walled_compound_facing_the_road() -> bool:
	var layout := Works.streets()
	# 20 m east of the four-lane primary road (x = 0, 14 m wide).
	var p := Vector2(20.0, 300.0)
	var s := PoliceStations.plan(p, layout, [], [])
	assert_eq(s.kind, PoliceStations.COMPOUND, "a compound")
	assert_vec_near(s.axis_z(), Vector2(-1, 0), 1e-3, "its front faces the road (west)")
	check(s.centre.x >= 7.0 + 2.4 + 0.4 - 0.01, "the front wall stands behind the footpath (x = %.2f)" % s.centre.x)
	assert_near(s.centre.x, p.x - PoliceStations.BOARD_INSIDE, 0.01, "the name board point is two metres inside the front wall")
	check(Geometry2D.is_point_in_polygon(p, s.outline()), "the name board stands in the yard")
	# The board is not in the gate, nor in the block.
	var local_x := (p - s.centre).dot(s.axis_x())
	check(absf(local_x - s.gate_x) > PoliceStations.GATE_WIDTH / 2.0 + 1.0, "the board (x %.1f) is clear of the gate (x %.1f)" % [local_x, s.gate_x])
	var local_z := (p - s.centre).dot(s.axis_z())
	check(local_z > -s.depth + PoliceStations.BLOCK_DEPTH + 0.6, "the board is in front of the block")
	check(local_z > -s.depth + s.block_depth + 0.6, "the board is in front of the station building (%.1f m deep)" % s.block_depth)
	for q in s.outline():
		check(not layout.on_carriageway(q, 0.0), "compound corner %s off every carriageway" % q)
	_none_on_a_carriageway(s, layout)
	check((s.props.get(&"cone", []) as Array).size() >= 3 and (s.props.get(&"sawhorse", []) as Array).size() == 1 and (s.props.get(&"bollard", []) as Array).size() == 2, "a checkpoint at the gate: cones, a sawhorse, bollards")
	assert_eq(PoliceStations.plan(p, layout, [], []).centre, s.centre, "the same plan every time")
	return true


func test_a_point_in_a_mapped_building_dresses_that_buildings_frontage() -> bool:
	var layout := Works.streets()
	var b := _building(77, Vector2(20, 294), Vector2(32, 306))
	var s := _plan(Vector2(26.0, 300.0), [b])
	assert_eq(s.kind, PoliceStations.FRONTAGE, "the mapped building is the station")
	assert_eq(s.building_id, 77, "that building")
	check(s.centre.x <= 20.0 and s.centre.x > 19.0, "the props line its wall facing the road (x = %.2f)" % s.centre.x)
	assert_eq(s.outline().size(), 0, "no second building")
	check(not StreetFurniture.point_in_polygon(s.rack_world(), b.outline), "the rack's pickup is outside the building")
	_none_on_a_carriageway(s, layout)
	return true


func test_no_compound_where_mapped_buildings_stand() -> bool:
	var layout := Works.streets()
	var b := _building(5, Vector2(24, 280), Vector2(44, 320))
	var s := _plan(Vector2(14.0, 300.0), [b])
	assert_eq(s.kind, PoliceStations.BOARD, "no compound fits: props round the board")
	_none_on_a_carriageway(s, layout)
	# Far from any road the point keeps its board and gets no compound either.
	var far := _plan(Vector2(160.0, 600.0))
	check(far.kind != PoliceStations.COMPOUND, "no compound %d m from the road" % 160)
	return true


func test_a_station_is_one_draw_call_within_the_budget() -> bool:
	var s := PoliceStations.plan(Vector2(20.0, 300.0), Works.streets(), [], [])
	var b := StationModels.build(s)
	var tris := b.body.triangle_count()
	check(tris > 300 and tris <= 2500, "the compound body has %d triangles (budget 2,500)" % tris)
	var mat := StandardMaterial3D.new()
	assert_eq(b.body.commit(mat).get_surface_count(), 1, "one surface: one draw call")
	check(b.solids.size() >= 8, "walls, posts, block and porch columns are solid (%d boxes)" % b.solids.size())
	assert_eq((b.props.get(&"cone", []) as Array).size(), 4, "four RDF1 cones")
	assert_eq((b.props.get(&"sawhorse", []) as Array).size(), 1, "one RDF1 sawhorse")
	# Near the camera: the body plus one level of each RDF1 kind (RoadWorksLayer.add_props).
	var node := Node3D.new()
	var mi := MeshInstance3D.new()
	mi.mesh = b.body.commit(mat)
	node.add_child(mi)
	var meshes: Dictionary[StringName, Array] = {}
	for kind: StringName in PoliceStationLayer.PROP_KINDS:
		var levels: Array = []
		for f: String in RoadWorksLayer.PROP_FILES[kind]:
			levels.append(RoadWorksLayer.mesh_of(load(RoadWorksLayer.PROP_DIR + f) as PackedScene))
		meshes[kind] = levels
	var wb := WorksModels.Built.new()
	wb.props = b.props
	RoadWorksLayer.add_props(node, wb, meshes)
	var near := RoadWorksLayer.draw_calls_of(node, 5.0)
	check(near <= 3, "%d draw calls near a station (body + cone + sawhorse)" % near)
	var all_tris := tris
	for kind: StringName in b.props:
		all_tris += b.props[kind].size() * StreetDressingLayer.mesh_triangles(meshes[kind][0] as Mesh)
	check(all_tris <= 5000, "%d triangles near a station with its props (budget 5,000)" % all_tris)
	# With its place models (G-919): the building and the booth add one draw call each near.
	var model_meshes: Dictionary[StringName, Array] = {}
	var ends: Dictionary[StringName, PackedFloat32Array] = {}
	for id: StringName in b.models:
		var levels: Array = []
		for path in PoliceStationLayer.model_files(id):
			levels.append(RoadWorksLayer.mesh_of(load(path) as PackedScene))
		model_meshes[id] = levels
		ends[id] = PoliceStationLayer.model_lod_ends(id)
		all_tris += b.models[id].size() * StreetDressingLayer.mesh_triangles(levels[0] as Mesh)
	PoliceStationLayer.add_models(node, b.models, model_meshes, ends)
	var near_models := RoadWorksLayer.draw_calls_of(node, 5.0)
	check(near_models <= near + 2, "%d draw calls near a station with its building and booth" % near_models)
	check(all_tris <= 8000, "%d triangles near a station with its props and place models (budget 8,000, G-919)" % all_tris)
	var far := RoadWorksLayer.draw_calls_of(node, 300.0)
	check(far <= 2, "%d draw calls 300 m away (the building's LOD2 and the body)" % far)
	node.free()
	# A frontage is only the props and the rack.
	var f := StationModels.build(_plan(Vector2(26.0, 300.0), [_building(77, Vector2(20, 294), Vector2(32, 306))]))
	check(f.body.triangle_count() < 300 and f.solids.size() == (f.models.get(&"guard_booth", []) as Array).size(), "a frontage draws only bollards and the rack (%d triangles), its only solid the guard booth" % f.body.triangle_count())
	return true


func test_the_pickups_are_data_and_the_rack_is_a_two_star_crime() -> bool:
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(GameContent.DEFAULT_PATH))
	check(raw is Dictionary and not (raw as Dictionary).has("pickups"), "content.json no longer holds the pickups")
	var c := GameContent.load_file()
	check(c.ok(), "the content loads (%s)" % c.error)
	var ids: Array[String] = []
	for p in c.pickups:
		ids.append(str(p["id"]))
	check(ids.size() >= 6, "at least the six original pickups loaded")
	assert_eq(ids.slice(0, 6), ["bat-anna-nagar", "pistol-anna-nagar", "shotgun-royapettah", "pistol-triplicane", "smg-egmore", "shotgun-egmore"], "the six original hand-placed pickups, ids kept")
	var rule := c.police_rack
	check(Weapons.is_gun(str(rule.get("weapon", ""))) and int(rule.get("ammo", 0)) > 0, "the rack holds a gun with rounds")
	var crime := str(rule.get("crime", ""))
	check(Wanted.CRIMES.has(crime), "the rack's crime %s is a Wanted crime" % crime)
	var s := PoliceStations.plan(Vector2(20.0, 300.0), Works.streets(), [], [])
	var spot := PoliceStationLayer.rack_spot(s, rule, 0.12)
	assert_eq(str(spot["id"]), "police-rack-%d" % s.id, "the rack's id follows the station")
	assert_eq(str(spot["crime"]), crime, "the spot carries the crime")
	assert_near(float(spot["y"]), 0.12, 1e-6, "and the ground height")
	assert_vec_near(Vector2(float(spot["x"]), float(spot["z"])), s.rack_world(), 1e-3, "in front of the rack")
	var w := Wanted.new()
	w.report(crime)
	# Owner, 8 Dec 2026: one incident raises one star at most (G-1383). The rack stays a two-star
	# crime: the second star follows with the next offence once the first has stood its time.
	assert_eq(w.stars, 1, "taking it gives one star at once")
	w.update(Wanted.RISE_GAP[1] + 0.1, true, false)
	w.report("gunfire")
	assert_eq(w.stars, 2, "the next offence after the gap makes two stars")
	return true


func test_taking_the_rack_gun_reports_the_crime_once() -> bool:
	var c := GameContent.load_file()
	var arms := ArmsWiring.make(Combat.new(), c, "user://test-police-rack-weapons.json")
	var crimes: Array[String] = []
	arms.crime_committed.connect(func(crime: String) -> void: crimes.append(crime))
	# Far from every gang corner: only the rack is in reach.
	var at := Vector2(90000.0, 90000.0)
	var spot := {"id": "police-rack-test", "weapon": "shotgun", "ammo": 6, "x": at.x, "z": at.y, "y": 0.0, "crime": "policeArmouryTheft"}
	check(arms.add_spot(spot), "the rack joins the pickups")
	check(not arms.add_spot(spot), "only once")
	arms.step(0.1, at + Vector2(0.5, 0.0), true, {})
	assert_eq(crimes, ["policeArmouryTheft"], "taking it is reported")
	check(arms.combat.arsenal.ammo_of("shotgun") >= 6, "and the gun is the player's")
	arms.step(0.1, at, true, {})
	assert_eq(crimes.size(), 1, "taken once: no second report while it is away")
	arms.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test-police-rack-weapons.json"))
	return true


func test_a_police_car_is_parked_at_every_station() -> bool:
	var pts := PackedVector2Array([Vector2(20, 300), Vector2(500, -200)])
	var spots := PoliceStationLayer.parking_spots(pts)
	assert_eq(spots.size(), 2, "one spot a station")
	for k in spots.size():
		assert_eq(spots[k].variant, &"police", "a police car")
		assert_eq(spots[k].near, pts[k], "at the station, resolved to the nearest kerb later")
	check(spots[0].id != spots[1].id, "ids differ")
	return true


func test_the_large_compound_stands_the_four_storey_building_and_a_booth_at_the_gate() -> bool:
	var layout := Works.streets()
	var s := PoliceStations.plan(Vector2(20.0, 300.0), layout, [], [])
	assert_eq(s.front, PoliceStations.SIZES[0].x, "open ground: the largest compound")
	assert_eq(s.model, &"police_station_b", "with the four-storey building")
	assert_eq(s.model_count(&"police_station_b"), 1, "one building")
	assert_eq(s.model_count(&"guard_booth"), 1, "a guard booth")
	_models_stand_clear(s, layout, [])
	for m: Array in s.models:
		var size: Vector3 = PoliceStations.MODEL_SIZE[m[0]]
		var at: Vector3 = m[1]
		var half := (Basis(Vector3.UP, float(m[2])) * Vector3(size.x, 0.0, size.z)).abs() / 2.0
		check(at.x - half.x >= -s.front / 2.0 + PoliceStations.WALL_THICK - 0.01 and at.x + half.x <= s.front / 2.0 - PoliceStations.WALL_THICK + 0.01, "%s inside the side walls" % m[0])
		check(at.z + half.z <= -PoliceStations.WALL_THICK and at.z - half.z >= -s.depth + PoliceStations.WALL_THICK - 0.01, "%s inside the front and back walls" % m[0])
		if m[0] == &"guard_booth":
			check(at.x - half.x >= s.gate_x + PoliceStations.GATE_WIDTH / 2.0, "the booth is clear of the gate opening")
			check(at.z + half.z <= -0.5, "and of the gate posts")
		else:
			check(at.z + half.z < -2.0 - 0.5, "the building stands behind the name board")
	check(s.has_rack and absf(s.rack.x) > 4.0, "the rack stands in the yard beside the porch (x %.1f)" % s.rack.x)
	return true


func test_a_smaller_compound_stands_the_low_building_and_the_smallest_the_scripted_block() -> bool:
	var layout := Works.streets()
	# A building 22 m behind the road blocks the 30 x 26 m compound but not the 22 x 18 m one.
	var s := _plan(Vector2(20.0, 300.0), [_building(9, Vector2(40, 290), Vector2(50, 310))])
	assert_eq(s.kind, PoliceStations.COMPOUND, "a compound")
	assert_eq(s.front, PoliceStations.SIZES[1].x, "the middle size")
	assert_eq(s.model, &"police_station_a", "with the low building")
	assert_eq(s.model_count(&"guard_booth"), 1, "and a booth")
	_models_stand_clear(s, layout, [_building(9, Vector2(40, 290), Vector2(50, 310))])
	var small := _plan(Vector2(20.0, 300.0), [_building(9, Vector2(35.0, 290), Vector2(50, 310))])
	assert_eq(small.front, PoliceStations.SIZES[2].x, "the smallest size")
	assert_eq(small.model, &"", "the scripted block")
	assert_eq(small.models.size(), 0, "no booth fits beside its gate")
	var b := StationModels.build(small)
	check(b.body.triangle_count() > 600, "the block is drawn (%d triangles)" % b.body.triangle_count())
	return true


func test_a_board_gets_the_check_post_and_a_frontage_the_booth() -> bool:
	var layout := Works.streets()
	var blocker := _building(5, Vector2(24, 280), Vector2(44, 320))
	var s := _plan(Vector2(14.0, 300.0), [blocker])
	assert_eq(s.kind, PoliceStations.BOARD, "a board")
	assert_eq(s.model_count(&"checkpoint_post"), 1, "a road-side check post behind the board")
	_models_stand_clear(s, layout, [blocker])
	var post: Array = s.models[0]
	var at: Vector3 = post[1]
	check(at.z < -PoliceStations.MODEL_SIZE[&"checkpoint_post"].z / 2.0, "behind the board, the door to the road")
	if s.has_rack:
		var r := s.rack
		check(absf(r.x - at.x) > PoliceStations.MODEL_SIZE[&"checkpoint_post"].x / 2.0 + 0.6 or r.z > at.z + PoliceStations.MODEL_SIZE[&"checkpoint_post"].z / 2.0, "the rack is not inside the post")
	var station := _building(77, Vector2(20, 294), Vector2(32, 306))
	var f := _plan(Vector2(26.0, 300.0), [station])
	assert_eq(f.kind, PoliceStations.FRONTAGE, "a frontage")
	assert_eq(f.model_count(&"guard_booth"), 1, "a booth beside the entrance")
	_models_stand_clear(f, layout, [station])
	# On a narrow verge between the road and the building nothing is forced in.
	var tight := _plan(Vector2(12.0, 300.0), [_building(78, Vector2(9.0, 290), Vector2(30, 310))])
	assert_eq(tight.model_count(&"guard_booth") + tight.model_count(&"checkpoint_post"), 0, "no booth or post where it does not fit")
	return true


func test_the_place_models_match_the_plan_and_their_budgets_and_are_credited() -> bool:
	var budgets: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tools/blender/real/budgets.json"))
	var kinds: Dictionary = budgets["kinds"]
	var credits := ModelCredits.lines(ModelCredits.OTHER_DIRS)
	var licences := FileAccess.get_file_as_string("res://assets/LICENSES.md")
	for id in PoliceStationLayer.MODEL_IDS:
		var man: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PoliceStationLayer.MODEL_DIR + "%s.json" % id))
		var size: Dictionary = man["size_m"]
		var listed := Vector3(float(size["width"]), float(size["height"]), float(size["length"]))
		check(listed.distance_to(PoliceStations.MODEL_SIZE[id]) < 0.01, "%s: the plan's footprint %s is the manifest's %s" % [id, PoliceStations.MODEL_SIZE[id], listed])
		var budget: Dictionary = kinds[str(man["kind"])]
		var lods: Array = man["lods"]
		assert_eq(lods.size(), PoliceStationLayer.MODEL_LODS, "%s: three LODs" % id)
		for i in lods.size():
			var tris := int((lods[i] as Dictionary)["triangles"])
			var cap: int = int(budget["lod%d" % i]) if budget["lod%d" % i] != null else int(budget["lod1"])
			check(tris <= cap * 1.1, "%s LOD%d: %d triangles (budget %d)" % [id, i, tris, cap])
		var files := PoliceStationLayer.model_files(id)
		for path in files:
			var mesh := RoadWorksLayer.mesh_of(load(path) as PackedScene)
			check(mesh != null and mesh.get_surface_count() == 1, "%s: one surface (one draw call)" % path.get_file())
			if mesh == null:
				continue
			var mat := mesh.surface_get_material(0) as BaseMaterial3D
			var tex := mat.albedo_texture if mat != null else null
			check(tex != null and maxi(tex.get_width(), tex.get_height()) <= int(budget["texture_px"]), "%s: textures at most %d px" % [path.get_file(), int(budget["texture_px"])])
		var credit: Dictionary = man["credit"]
		assert_eq(str(credit["licence"]), "CC BY 4.0", "%s: CC BY" % id)
		check(str(credit["url"]).begins_with("https://sketchfab.com/3d-models/"), "%s: its source page" % id)
		check(credits.has("\"%s\" (%s), CC BY 4.0, Sketchfab" % [str(credit["name"]), str(credit["artist"])]), "%s: credited on the ABOUT page" % id)
		check(licences.contains("**CC BY 4.0**, %s, %s" % [str(credit["artist"]), str(credit["url"])]), "%s: a LICENSES.md row" % id)
	return true


## Every place model of a plan stands off the carriageways and out of the mapped buildings.
func _models_stand_clear(s: PoliceStations.Site, layout: CityLayout, buildings: Array[Building]) -> bool:
	var ok := true
	for m: Array in s.models:
		var size: Vector3 = PoliceStations.MODEL_SIZE[m[0]]
		var basis := Basis(Vector3.UP, float(m[2]))
		for i in 3:
			for j in 3:
				var local: Vector3 = m[1] + basis * Vector3((i - 1) * size.x / 2.0, 0.0, (j - 1) * size.z / 2.0)
				var w := s.to_world(local)
				if layout.on_carriageway(w, 0.0):
					ok = false
				for b in buildings:
					if StreetFurniture.point_in_polygon(w, b.outline):
						ok = false
	return check(ok, "the place models stand off the carriageways and out of the buildings")
