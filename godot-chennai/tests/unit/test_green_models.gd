extends TestCase
## The approved green models in the game (G-670…G-672): they load from the shipped folder, the
## planting picks them within its caps, a chunk draws them by their manifests, the scripted plant
## stands in when they are missing, and their triangles and draw calls stay within budget.

const ExportFilters := preload("res://tests/support/export_filters.gd")
const DENSE := Vector2i(35, 33)
## Besant Nagar, by the sea (world metres).
const COAST := Vector2(6295.5, 9486.0)
## budgets.json: LOD 0 / 1 / 2 triangles by kind.
const BUDGET: Dictionary[String, Array] = {
	"tree": [6000, 1200, 150], "plant": [2000, 500, 60], "coast": [10000, 2500, 500], "street_furniture": [1500, 400, 80],
}
## Triangles the models may add to one chunk if every one of its capped picks stood at LOD 0.
const CHUNK_MODEL_TRIANGLES := 55_000
## Extra draw calls the models may add to the chunk the camera stands in.
const CHUNK_MODEL_DRAWS := 20

static var _trees: TreeKit


func before_each() -> void:
	TreeQuality.reset()
	RealPlants.enabled = true
	if _trees == null:
		_trees = TreeKit.commit(TreeKit.build_models(), TreeKit.make_material())


func test_every_model_loads_ships_and_meets_its_budget() -> bool:
	assert_eq(RealPlants.load_all(), RealPlants.NAMES.size(), "all thirteen approved models load")
	for id in RealPlants.NAMES:
		var m := RealPlants.find(id)
		if not check(m != null, "%s loads" % id):
			continue
		var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(RealPlants.DIR + String(id) + ".json"))
		assert_eq(str(doc.get("source_id", "")) != "FES1", true, "%s is not the pongal set" % id)
		var budget: Array = BUDGET[str(doc["kind"])]
		for lod in 3:
			var tris := 0
			for s in m.meshes[lod].get_surface_count():
				var arrays := m.meshes[lod].surface_get_arrays(s)
				tris += (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
			assert_eq(tris, m.triangles[lod], "%s LOD %d: the mesh has the manifest's triangles" % [id, lod])
			assert_true(tris <= int(budget[lod]), "%s LOD %d: %d triangles, budget %d" % [id, lod, tris, int(budget[lod])])
			var file := "assets/green/%s%s.glb" % [id, "" if lod == 0 else "_lod%d" % lod]
			assert_true(ExportFilters.ships_everywhere(file), "%s ships in every preset" % file)
		assert_true(ExportFilters.ships_everywhere("assets/green/%s.json" % id), "%s.json ships" % id)
	assert_true(ExportFilters.ships_nowhere("assets/real/home/index.json"), "assets/real stays out of every export")
	return true


func _spot(species: StringName, model: StringName, at: Vector2) -> TreeSpot:
	var s := TreeSpot.new()
	s.position = at
	s.species = species
	s.real = model
	s.yaw = 1.1
	s.lean = 0.1
	s.lean_dir = Vector2(1.0, 0.0)
	s.rank = 0.1
	return s


func test_a_batch_draws_the_model_by_its_trunk_and_distances() -> bool:
	var spots: Array[TreeSpot] = [_spot(&"coconut", RealPlants.COCONUT, Vector2(10, 5)), _spot(&"coconut", &"", Vector2(-10, 5))]
	var batch := TreeBatch.build(_trees, spots, Vector2.ZERO)
	assert_eq(batch.groups.size(), 2, "the kit's palm and the model are two groups")
	assert_eq(batch.species_counts(), {&"coconut": 2} as Dictionary[StringName, int], "both are coconut palms")
	assert_eq(batch.model_counts(), {RealPlants.COCONUT: 1} as Dictionary[StringName, int], "one wears the model")
	var m := RealPlants.find(RealPlants.COCONUT)
	var g := batch.groups[0]
	assert_true(g.nodes[0].multimesh.mesh == m.meshes[0], "the model's own mesh is drawn")
	# The trunk the model is placed by lands on the planned spot, whatever the yaw.
	var basis := Basis(Vector3(g.rows[0], g.rows[4], g.rows[8]), Vector3(g.rows[1], g.rows[5], g.rows[9]), Vector3(g.rows[2], g.rows[6], g.rows[10]))
	var trunk := basis * Vector3(m.trunk.x, 0.0, m.trunk.y) + Vector3(g.rows[3], g.rows[7], g.rows[11])
	assert_near(trunk.x, 10.0, 0.01, "trunk x")
	assert_near(trunk.z, 5.0, 0.01, "trunk z")
	assert_near(basis.y.normalized().y, 1.0, 0.001, "a model stands upright")
	for pair: Array in [[10.0, 0], [60.0, 1], [200.0, 2], [500.0, -1]]:
		batch.refresh(Vector3(10.0 + float(pair[0]), 2.0, 5.0))
		assert_eq(batch.groups[0].lod[0], int(pair[1]), "at %.0f m the model shows LOD %d" % [pair[0], pair[1]])
	batch.refresh(Vector3(12.0, 2.0, 5.0))
	assert_eq(batch.groups[0].shown[0] * m.triangles[0] + batch.groups[1].shown[0] * _trees.triangles[&"coconut"][0] + batch.groups[1].shown[1] * _trees.triangles[&"coconut"][1], batch.triangles_now(), "triangles count the model's mesh")
	assert_true(batch.max_draws_per_species() <= 2, "at most two meshes a group")
	batch.free()
	# Switched off (or a file missing): the kit's palm stands in.
	RealPlants.enabled = false
	var plain := TreeBatch.build(_trees, spots, Vector2.ZERO)
	assert_eq(plain.groups.size(), 1, "one group of the kit's palms")
	assert_true(plain.groups[0].real == null and plain.groups[0].nodes[0].multimesh.mesh == _trees.mesh_of(&"coconut", 0), "the scripted palm is drawn")
	plain.free()
	RealPlants.enabled = true
	assert_true(RealPlants.load_model(&"coconut_palms_twin", "res://assets/nowhere/") == null, "a missing model loads as null")
	return true


func test_chunks_pick_models_within_caps_and_budgets() -> bool:
	var kit := CityTestKit.regional_kit()
	kit.trees = _trees
	var found: Dictionary[StringName, int] = {}
	for point: Vector2 in [COAST, Vector2(2543.0, 5160.0), Vector2(7800.0, 4200.0)]:
		var middle := kit.source.cell_at(point)
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				var b := ChunkBuilder.build(kit, middle + Vector2i(dx, dz))
				if b.tree_batch == null:
					CityTestKit.free_build(b)
					continue
				var batch := b.tree_batch
				var models := batch.model_counts()
				var extra_tris := 0
				for id: StringName in models:
					found[id] = int(found.get(id, 0)) + models[id]
					if TreePlan.REAL_CAPS.has(id):
						assert_true(models[id] <= TreePlan.REAL_CAPS[id], "%s: %d in a chunk, cap %d" % [id, models[id], TreePlan.REAL_CAPS[id]])
						extra_tris += models[id] * RealPlants.find(id).triangles[0]
				assert_true(extra_tris <= CHUNK_MODEL_TRIANGLES, "capped models at LOD 0: %d triangles" % extra_tris)
				batch.refresh(Vector3(0.0, 2.0, 0.0))
				var with_models := batch.surface_draws()
				assert_true(batch.max_draws_per_species() <= 2, "at most two meshes a group")
				CityTestKit.free_build(b)
				RealPlants.enabled = false
				var p := ChunkBuilder.build(kit, middle + Vector2i(dx, dz))
				p.tree_batch.refresh(Vector3(0.0, 2.0, 0.0))
				assert_true(with_models - p.tree_batch.surface_draws() <= CHUNK_MODEL_DRAWS, "models add %d draw calls to the chunk" % (with_models - p.tree_batch.surface_draws()))
				CityTestKit.free_build(p)
				RealPlants.enabled = true
	print("    models planted: %s" % found)
	for id: StringName in [RealPlants.COCONUT, RealPlants.PEEPAL, RealPlants.BANANA, RealPlants.HIBISCUS]:
		assert_true(int(found.get(id, 0)) > 0, "%s is planted somewhere" % id)
	assert_eq(int(found.get(RealPlants.BOUGAINVILLEA, 0)) > 0, TreePlan.WALL_MODEL, "the card bougainvillea is planted only when switched on")
	return true


func test_places_wear_their_greenery() -> bool:
	RealPlants.load_all()
	var catalog := PlaceCatalog.load_files()
	var seen: Dictionary[String, bool] = {}
	var garlands := 0
	for site in catalog.sites:
		var kind := site.kind.id
		if seen.has(kind) and kind != "tea_kadai":
			continue
		var view := Node3D.new()
		PlaceGreenery.dress(view, site)
		var names := PackedStringArray()
		var always := 0
		for node in view.find_children("*", "MultiMeshInstance3D", true, false):
			var mi := node as MultiMeshInstance3D
			names.append(mi.name)
			if mi.visibility_range_begin <= 5.0 and mi.visibility_range_end > 5.0:
				always += 1
		if PlaceGreenery.PARASOLS.has(kind):
			assert_true(",".join(names).contains("parasol_"), "%s has parasols (%s)" % [kind, names])
		if PlaceGreenery.BEDS.has(kind):
			assert_true(",".join(names).contains("hibiscus_clump_0") and ",".join(names).contains("tulsi_plant_0"), "%s has beds (%s)" % [kind, names])
		if kind == "tea_kadai" and not names.is_empty():
			garlands += 1
		assert_true(always <= 3, "%s: at most three extra draw calls at one distance (%d)" % [kind, always])
		seen[kind] = true
		view.free()
	for kind: String in PlaceGreenery.PARASOLS:
		var rect := catalog.kinds[kind].rect
		for spot: Array in PlaceGreenery.PARASOLS[kind]:
			assert_true(rect.has_point(Vector2(float(spot[0]), float(spot[1]))), "%s: parasol %s stands on the place's own plot" % [kind, spot])
	assert_true(seen.has("beach_stalls") and seen.has("park") and seen.has("shore_shrine"), "the kinds are in the data")
	assert_true(garlands > 50, "every third tea kadai hangs a garland (%d)" % garlands)
	# The game's own place view carries the greenery.
	var park: PlaceCatalog.Site = null
	for site in catalog.sites:
		if site.kind.id == "park":
			park = site
			break
	var kit_models := PlaceModels.new()
	kit_models.load_now(park.kind)
	var made := PlaceView.make(park, catalog, kit_models, 0.0)
	assert_true(made.find_child("Greenery", false, false) != null, "a made park view has its beds")
	made.free()
	return true


## Per arm: both rows fill the arm exactly, both ends are closed, and every rock vertex a person can
## reach that stands above SOLID_ABOVE is inside the collider.
func _check_arms(node: Node3D) -> void:
	var half := (Breakwaters.INLAND + Breakwaters.OUT) * 0.5
	for k in mini(4, node.get_child_count()):
		var arm := node.get_child(k) as Node3D
		var body := arm.find_child("Solid", false, false) as StaticBody3D
		if not check(body != null, "the reachable part is solid"):
			return
		var cs := body.get_child(0) as CollisionShape3D
		var size := (cs.shape as BoxShape3D).size
		var fill := arm.find_child("Fill", false, false) as MeshInstance3D
		var out := fill.transform.basis.z
		var into_box := cs.transform.affine_inverse()
		var models: Array[RealPlants.Model] = [RealPlants.find(RealPlants.ROCKS[k % 4]), RealPlants.find(RealPlants.ROCKS[(k + 1) % 4])]
		var shape := Breakwaters._shape(models)
		var outside := 0
		var tested := 0
		for row in 2:
			var low := INF
			var high := -INF
			for xf: Transform3D in shape.rows[row]:
				var world := Transform3D(fill.transform.basis, Vector3.ZERO) * xf
				for v in models[row].points:
					var p := world * v
					var s := p.dot(out)
					low = minf(low, s)
					high = maxf(high, s)
					if p.y > Breakwaters.SOLID_ABOVE and s <= -half + Breakwaters.INLAND + Breakwaters.REACHABLE:
						tested += 1
						var q := into_box * p
						if absf(q.x) > size.x * 0.5 + 0.02 or absf(q.y) > size.y * 0.5 + 0.02 or absf(q.z) > size.z * 0.5 + 0.02:
							outside += 1
			assert_near(low, -half, 0.05, "arm %d row %d starts at the land end" % [k, row])
			assert_near(high, half, 0.05, "arm %d row %d ends OUT metres out" % [k, row])
		assert_true(tested > 200, "rock in reach was measured (%d vertices)" % tested)
		assert_eq(outside, 0, "arm %d: no solid rock outside the collider" % k)
		var bounds := fill.mesh.get_aabb()
		assert_true(bounds.position.z < -half and bounds.end.z > half, "arm %d: boulders cover both open ends" % k)


func test_breakwaters_stand_on_the_north_shore() -> bool:
	RealPlants.load_all()
	var source := CityTestKit.regional_kit().source
	var coast := source.get_sea().coast
	var spots := Breakwaters.places(coast)
	assert_true(spots.size() >= 8 and spots.size() <= 40, "a handful of groynes on the north shore (%d)" % spots.size())
	for s in spots:
		var at: Vector2 = s[0]
		var out: Vector2 = s[1]
		assert_true(at.y >= Breakwaters.NORTH_Z and at.y <= Breakwaters.SOUTH_Z, "in the stretch")
		assert_true(out.x > 0.5, "they reach east, into the sea (%s)" % out)
	var node := Breakwaters.make(coast, Vector2.ZERO)
	if not check(node != null, "the arms are built"):
		return true
	assert_eq(node.get_child_count(), spots.size(), "one node an arm")
	var arm := node.get_child(0)
	var near := 0
	for n in arm.find_children("*", "MultiMeshInstance3D", false, false):
		var mi := n as MultiMeshInstance3D
		assert_true(mi.visibility_range_end <= Breakwaters.VIEW_END, "arms end at %d m" % int(Breakwaters.VIEW_END))
		if mi.visibility_range_begin <= 150.0 and mi.visibility_range_end > 150.0:
			near += 1
	assert_eq(near, 2, "an arm's tiles are two draw calls at any distance")
	assert_eq(arm.find_children("*", "MeshInstance3D", false, false).size(), 1, "and one fill mesh")
	var fill := arm.find_child("Fill", false, false) as MeshInstance3D
	assert_true(fill != null and fill.visibility_range_end <= Breakwaters.FILL_END, "the fill ends sooner")
	_check_arms(node)
	node.free()
	# The game's own sea node carries the arms.
	var city := CityWorld.new()
	city.source = source
	var sea_node := city._sea(source.get_sea())
	var hooked := sea_node.find_child("Breakwaters", false, false)
	assert_true(hooked != null and hooked.get_child_count() == spots.size(), "the city's sea node has the arms")
	sea_node.free()
	city.free()
	RealPlants.enabled = false
	assert_true(Breakwaters.make(coast, Vector2.ZERO) == null, "no models, no arms")
	RealPlants.enabled = true
	return true
