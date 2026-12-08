extends TestCase
## The approved home, food, culture and game models in the game (G-680…G-684): they load from the
## shipped folder, meet their budgets and the manifests' switch and hide distances, the places and
## the home interior use them, the scripted stand-ins return when they are missing, and the draw
## calls they add stay small. The pongal pot set (FES1) never ships (owner, H1).

const ExportFilters := preload("res://tests/support/export_filters.gd")
## tools/blender/real/budgets.json: LOD 0 / 1 / 2 triangles by kind.
const BUDGET: Dictionary[String, Array] = {
	"house": [8000, 1500, 200], "furniture": [2500, 600], "small_prop": [800, 200], "food": [600, 150],
}
## Extra draw calls (surfaces) the models may add to a place seen from 5 m.
const PLACE_DRAWS := 4


func before_each() -> void:
	RealHomeProps.reset()


func test_every_model_loads_ships_and_meets_its_budget() -> bool:
	assert_eq(RealHomeProps.load_all(), RealHomeProps.NAMES.size(), "all nine approved models load")
	var bytes := 0
	for id in RealHomeProps.NAMES:
		var m := RealHomeProps.find(id)
		if not check(m != null, "%s loads" % id):
			continue
		var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(RealHomeProps.DIR + String(id) + ".json"))
		assert_true(str(doc.get("source_id", "")) != "FES1", "%s is not the pongal set" % id)
		assert_eq(str(doc.get("status", "")), "pass", "%s passed its review" % id)
		var budget: Array = BUDGET[str(doc["kind"])]
		assert_eq(m.meshes.size(), budget.size(), "%s has the LODs of its kind" % id)
		for lod in m.meshes.size():
			var tris := RealHomeProps.mesh_triangles(m.meshes[lod])
			assert_eq(tris, m.triangles[lod], "%s LOD %d: the mesh has the manifest's triangles" % [id, lod])
			assert_true(tris <= int(budget[lod]), "%s LOD %d: %d triangles, budget %d" % [id, lod, tris, int(budget[lod])])
			var file := "assets/home/%s%s.glb" % [id, "" if lod == 0 else "_lod%d" % lod]
			assert_true(ExportFilters.ships_everywhere(file), "%s ships in every preset" % file)
			bytes += FileAccess.get_file_as_bytes("res://" + file).size()
		assert_true(ExportFilters.ships_everywhere("assets/home/%s.json" % id), "%s.json ships" % id)
		assert_false(FileAccess.file_exists("res://assets/real/home/%s.glb" % id), "%s left the review folder" % id)
	# The old tiled house's plain block takes over at 80 m, not the house kind's 40 m (owner, H3).
	assert_eq(RealHomeProps.find(RealHomeProps.HOUSE).distances, PackedFloat32Array([80.0, 200.0, 800.0]), "the house's switch distances")
	assert_true(bytes < 2_300_000, "the nine models add %.2f MB of GLB" % (bytes / 1048576.0))
	assert_true(ExportFilters.ships_nowhere("assets/real/home/pongal_pot_set.glb"), "the pongal set stays out of every export")
	assert_false(FileAccess.file_exists("res://assets/home/pongal_pot_set.glb"), "the pongal set is not in the shipped folder")
	assert_true(RealHomeProps.load_model(RealHomeProps.COT, "res://assets/nowhere/") == null, "a missing model loads as null")
	return true


func _first_site(catalog: PlaceCatalog, kind: String) -> PlaceCatalog.Site:
	for site in catalog.sites:
		if site.kind.id == kind:
			return site
	return null


## Surfaces drawn at `distance` metres by the MultiMeshes under `node`.
static func _draws_at(node: Node, distance: float) -> int:
	var n := 0
	for child in node.find_children("*", "MultiMeshInstance3D", true, false):
		var mi := child as MultiMeshInstance3D
		if mi.visibility_range_begin <= distance and mi.visibility_range_end > distance:
			n += mi.multimesh.mesh.get_surface_count()
	return n


func test_places_wear_the_models() -> bool:
	var catalog := PlaceCatalog.load_files()
	var expect: Dictionary[String, Array] = {
		"tea_kadai": [RealHomeProps.CHAI, RealHomeProps.SAMOSA, RealHomeProps.HELMET],
		"coffee_mess": [RealHomeProps.IDLI],
		"shore_shrine": [RealHomeProps.HOUSE, RealHomeProps.LAMP],
		"beach_stalls": [RealHomeProps.BAT],
	}
	for kind: String in expect:
		var site := _first_site(catalog, kind)
		if not check(site != null, "%s is in the data" % kind):
			continue
		var view := Node3D.new()
		PlaceProps.dress(view, site)
		var holder := view.find_child("HomeProps", false, false)
		if not check(holder != null, "%s wears home props" % kind):
			view.free()
			continue
		for id: StringName in expect[kind]:
			var lod0 := holder.find_child("%s_0" % id, false, false) as MultiMeshInstance3D
			if not check(lod0 != null, "%s: %s is drawn" % [kind, id]):
				continue
			var m := RealHomeProps.find(id)
			assert_true(lod0.multimesh.mesh == m.meshes[0], "%s: %s draws the model's own mesh" % [kind, id])
			var last := holder.find_child("%s_%d" % [id, m.meshes.size() - 1], false, false) as MultiMeshInstance3D
			assert_true(last.visibility_range_end >= m.distances[m.distances.size() - 1], "%s: %s is hidden only past its manifest's distance" % [kind, id])
			assert_true(last.visibility_range_end <= m.distances[m.distances.size() - 1] + site.radius(), "%s: and not much later" % [kind])
			for i in lod0.multimesh.instance_count:
				var at := lod0.multimesh.get_instance_transform(i).origin
				assert_true(site.kind.rect.grow(0.01).has_point(Vector2(at.x, -at.z)), "%s: %s stands on the place's own plot (%s)" % [kind, id, at])
		assert_true(_draws_at(holder, 5.0) <= PLACE_DRAWS, "%s: the models add %d draw calls seen from 5 m" % [kind, _draws_at(holder, 5.0)])
		# The house's block is kept to its manifest's 800 m; everything else is gone well before.
		var gone := 801.0 + site.radius() if kind == "shore_shrine" else 61.0 + site.radius()
		assert_true(_draws_at(holder, gone) == 0, "%s: nothing is drawn from %.0f m" % [kind, gone])
		view.free()
	# The house: its block far version takes over at 80 m and it is solid.
	var shrine := _first_site(catalog, "shore_shrine")
	var view := Node3D.new()
	PlaceProps.dress(view, shrine)
	var house0 := view.find_child("old_tiled_house_0", true, false) as MultiMeshInstance3D
	assert_eq(house0.visibility_range_end, 80.0, "the house shows its scan to 80 m")
	assert_true(view.find_child("old_tiled_house_collision", true, false) is StaticBody3D, "the house is solid")
	view.free()
	# The coffee mess's idli tables: the leaf instead of the scripted plate, one per table.
	var mess := _first_site(catalog, "coffee_mess")
	var idli := 0
	for d in mess.kind.dishes:
		if str(d[0]) == "idli":
			idli += 1
	assert_true(idli > 0, "the coffee mess serves idli")
	assert_eq(PlaceProps.idli_spots(mess.kind).size(), idli, "a leaf on every idli table")
	var models := PlaceModels.new()
	models.load_now(mess.kind)
	var made := PlaceView.make(mess, catalog, models, 0.0)
	assert_true(made.find_child("HomeProps", false, false) != null, "the game's own place view carries the props")
	var plates := 0
	for child in made.get_children():
		if child is MeshInstance3D and (child as MeshInstance3D).visibility_range_end == 30.0:
			plates += 1
	assert_eq(plates, mess.kind.dishes.size() - idli, "the scripted idli plates are gone, the other dishes stay")
	made.free()
	return true


func test_scripted_stand_ins_return_when_models_are_missing() -> bool:
	RealHomeProps.enabled = false
	var catalog := PlaceCatalog.load_files()
	for kind: String in ["tea_kadai", "coffee_mess", "shore_shrine", "beach_stalls"]:
		var view := Node3D.new()
		PlaceProps.dress(view, _first_site(catalog, kind))
		assert_eq(view.get_child_count(), 0, "%s: nothing is added without the models" % kind)
		view.free()
	var mess := _first_site(catalog, "coffee_mess")
	assert_false(PlaceProps.replaces_dish("idli"), "the scripted idli plate stays")
	var models := PlaceModels.new()
	models.load_now(mess.kind)
	var made := PlaceView.make(mess, catalog, models, 0.0)
	var plates := 0
	for child in made.get_children():
		if child is MeshInstance3D and (child as MeshInstance3D).visibility_range_end == 30.0:
			plates += 1
	assert_eq(plates, mess.kind.dishes.size(), "every scripted dish is drawn")
	made.free()
	# The furnish catalogue draws its own cot, fan and lamp again.
	var data := HomeData.load_all()
	var fm := FurnitureMesh.new()
	var items: Array[PlacedProp] = []
	var it := PlacedProp.new()
	it.k = "cot"
	items.append(it)
	fm.build(items, data.props)
	assert_true(fm.solid.triangle_count() > 0, "the scripted cot is built when nothing replaces it")
	fm.skip_solid["cot"] = true
	fm.build(items, data.props)
	assert_eq(fm.solid.triangle_count(), 0, "a replaced cot leaves the merged mesh")
	RealHomeProps.enabled = true
	return true
