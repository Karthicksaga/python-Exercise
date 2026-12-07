extends TestCase
## The 28 realistic animals in the game (G-675, G-676; the zoo's six of 30 Nov 2026): they load, ship in every preset, each has a
## place in the city, unmoving ones stand on the ground, and a place's animals stay within the draw
## and triangle budgets.

const Filters := preload("res://tests/support/export_filters.gd")
## All the animal models and their manifest in the project, bytes (26.0 MB on 28 Nov 2026, 29.3 MB with the zoo's six on 30 Nov).
const MAX_BYTES: int = 30 * 1000 * 1000
## One place's animals: mesh surfaces drawn (one draw call each, before shadows).
const MAX_SURFACES := 24
## One place's animals at full detail cost at most this many people at the agreed person budget
## (`budgets.json` kinds.person.lod0, 9,700): a herd of three cattle with goats and hens is the most
## (G-677).
const BUDGETS := "res://tools/blender/real/budgets.json"
const PEOPLE_PER_PLACE := 10


func test_all_28_load_and_ship() -> bool:
	var ids := AnimalModels.ids()
	var ok := assert_eq(ids.size(), 28, "28 animals")
	var total := FileAccess.get_file_as_bytes(AnimalModels.MANIFEST).size()
	ok = assert_true(Filters.ships_everywhere(AnimalModels.MANIFEST.trim_prefix("res://")), "the manifest ships") and ok
	for id in ids:
		ok = assert_true(not AnimalModels.info(id).is_empty(), "%s is in the manifest" % id) and ok
		ok = assert_true(Filters.ships_everywhere(AnimalModels.path(id).trim_prefix("res://")), "%s ships in every preset" % id) and ok
		total += FileAccess.get_file_as_bytes(AnimalModels.path(id)).size()
		var model := AnimalModels.instance(id)
		if not assert_true(model != null, "%s loads" % id):
			ok = false
			continue
		var meshes := model.find_children("*", "MeshInstance3D", true, false)
		ok = assert_true(not meshes.is_empty(), "%s has a mesh" % id) and ok
		for m in meshes:
			ok = assert_true(is_equal_approx((m as MeshInstance3D).visibility_range_end, AnimalModels.hide_distance(id)), "%s hides at its distance" % id) and ok
		if AnimalModels.animated(id):
			var player := model.find_child("AnimationPlayer", true, false) as AnimationPlayer
			ok = assert_true(player != null and not player.get_animation_list().is_empty(), "%s has its clips" % id) and ok
		model.free()
	ok = assert_true(total <= MAX_BYTES, "the animals take %.1f MB" % (total / 1000000.0)) and ok
	return ok


func test_every_animal_has_a_place_in_the_game() -> bool:
	var used := PlaceAnimals.placed_ids()
	used.append(BeachAnimals.HORSE_ID)
	var ok := true
	for id in AnimalModels.ids():
		ok = assert_true(used.has(id), "%s is shown somewhere" % id) and ok
	ok = assert_eq(BeachAnimals.model_path(false), AnimalModels.path("street_dog"), "the beach dogs are the real dog") and ok
	ok = assert_eq(BeachAnimals.model_path(true), AnimalModels.path("beach_pony"), "the led ponies are the real pony") and ok
	ok = assert_true(ResourceLoader.exists(BeachAnimals.DOG_FALLBACK) and ResourceLoader.exists(BeachAnimals.HORSE_FALLBACK), "the stand-ins are kept") and ok
	for clip: String in ["walk", "trot"]:
		ok = assert_true(AnimalModels.clip_speed("street_dog", clip, 0.0) > 0.3, "the dog's %s speed is known" % clip) and ok
	return ok


func test_unmoving_animals_stand_on_the_ground() -> bool:
	var ok := true
	for id in AnimalModels.ids():
		if AnimalModels.animated(id):
			continue
		var low := INF
		var high := -INF
		for part: AnimalModels.Part in AnimalModels.parts(id):
			for v in part.mesh.get_faces():
				var y := (part.xf * v).y + AnimalModels.feet_offset(id)
				low = minf(low, y)
				high = maxf(high, y)
		ok = assert_true(absf(low) < 0.005, "%s stands on the ground (lowest %.3f)" % [id, low]) and ok
		var tall: float = AnimalModels.info(id).get("height", 0.0)
		ok = assert_true(high > 0.02 and high <= tall * 1.25 + 0.03, "%s is its real height (%.2f of %.2f)" % [id, high, tall]) and ok
	return ok


func _max_triangles() -> int:
	var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(BUDGETS))
	var kinds: Dictionary = doc["kinds"]
	var person: Dictionary = kinds["person"]
	return int(person["lod0"]) * PEOPLE_PER_PLACE


func test_the_places_show_their_animals_within_budget() -> bool:
	var catalog := PlaceCatalog.load_files(PlaceCatalog.KINDS_PATH, "")
	var max_triangles := _max_triangles()
	var ok := assert_eq(max_triangles, 97000, "the budget is ten people at 9,700")
	var kinds: Array = PlaceAnimals.SPOTS.keys()
	for kind_id: String in kinds:
		var site := catalog.add_site(catalog.kinds[kind_id], Vector2.ZERO, 0.0, "Marina")
		# The site number with every animal of the kind: the most this kind can cost.
		var rows: Array = PlaceAnimals.SPOTS[kind_id]
		var full := false
		for n in 20000:
			if PlaceAnimals.spots(n, kind_id).size() == rows.size():
				site.id = n
				full = true
				break
		ok = assert_true(full, "%s can show all its animals" % kind_id) and ok
		var view := Node3D.new()
		PlaceAnimals.dress(view, site)
		var holder := view.get_node_or_null("Animals")
		if not assert_true(holder != null, "%s has animals" % kind_id):
			ok = false
			view.free()
			continue
		var surfaces := 0
		var triangles := 0
		for n in holder.find_children("*", "GeometryInstance3D", true, false):
			var mesh: Mesh = null
			var copies := 1
			if n is MultiMeshInstance3D:
				mesh = (n as MultiMeshInstance3D).multimesh.mesh
				copies = (n as MultiMeshInstance3D).multimesh.instance_count
			elif n is MeshInstance3D:
				mesh = (n as MeshInstance3D).mesh
			ok = assert_true((n as GeometryInstance3D).visibility_range_end > 0.0, "%s: every animal has a draw distance" % kind_id) and ok
			surfaces += mesh.get_surface_count()
			triangles += mesh.get_faces().size() / 3 * copies
		print("    animals at %s: %d surfaces, %d triangles" % [kind_id, surfaces, triangles])
		ok = assert_true(surfaces <= MAX_SURFACES, "%s draws %d surfaces (budget %d)" % [kind_id, surfaces, MAX_SURFACES]) and ok
		ok = assert_true(triangles <= max_triangles, "%s draws %d triangles (budget %d)" % [kind_id, triangles, max_triangles]) and ok
		view.free()
	return ok


func test_repeated_fish_share_a_multimesh() -> bool:
	var catalog := PlaceCatalog.load_files(PlaceCatalog.KINDS_PATH, "")
	var site := catalog.add_site(catalog.kinds["marina_fish_stalls"], Vector2.ZERO, 0.0, "Marina")
	var view := Node3D.new()
	PlaceAnimals.dress(view, site)
	var fish := view.find_child("fish_mackerel_0", true, false) as MultiMeshInstance3D
	var ok := assert_true(fish != null and fish.multimesh.instance_count >= 4, "the mackerel are one MultiMesh")
	view.free()
	return ok


## The prawn scan is 21.6k triangles (the small-prop budget is 800): one a place, hidden soon (G-677).
func test_one_prawn_a_place() -> bool:
	var ok := true
	for table: Dictionary in [PlaceAnimals.SPOTS, PlaceAnimals.TRAYS]:
		for kind: String in table:
			var n := 0
			for row: Array in table[kind]:
				if str(row[0]) == "prawn":
					n += 1
			ok = assert_true(n <= 1, "%s shows %d prawns" % [kind, n]) and ok
	return assert_true(AnimalModels.hide_distance("prawn") <= 12.0, "the prawn hides by 12 m") and ok


## The animals that move stand on the ground in the pose they are shown in (their clip, not the
## bind pose), at their real size; the boats' catch lies on its side (G-677).
func test_animated_animals_stand_on_the_ground_as_placed() -> bool:
	var catalog := PlaceCatalog.load_files(PlaceCatalog.KINDS_PATH, "")
	var ok := true
	var seen := PackedStringArray()
	for kind_id: String in PlaceAnimals.SPOTS:
		var site := catalog.add_site(catalog.kinds[kind_id], Vector2.ZERO, 0.0, "Marina")
		var rows: Array = PlaceAnimals.SPOTS[kind_id]
		for n in 20000:
			if PlaceAnimals.spots(n, kind_id).size() == rows.size():
				site.id = n
				break
		var view := Node3D.new()
		root.add_child(view)
		PlaceAnimals.dress(view, site)
		await wait_physics_frames(3)
		var holder := view.get_node_or_null("Animals")
		if holder == null:
			view.queue_free()
			continue
		for c: Node in holder.get_children():
			if c is MultiMeshInstance3D or not (c is Node3D):
				continue
			var body := c as Node3D
			if body.get_child_count() == 0:
				continue
			var id := str(body.get_meta(&"animal", body.name))
			var box := AnimalModels.posed_box(body)
			var low := box.position.y - body.position.y
			var tall := box.size.y
			var real: float = AnimalModels.info(id).get("height", 0.0)
			seen.append(id)
			ok = assert_true(absf(low) < 0.02, "%s at %s stands on the ground (lowest %.3f)" % [id, kind_id, low]) and ok
			if id == "fish_swim":
				var wide: float = AnimalModels.info(id).get("width", 0.26)
				ok = assert_true(tall < real * 0.75 and tall <= wide * 1.5, "the catch lies on its side (%.2f high, upright %.2f)" % [tall, real]) and ok
				print("    the catch at %s: lowest %.3f, %.2f m high (upright %.2f, width %.2f)" % [kind_id, low, tall, real, wide])
			else:
				ok = assert_true(tall > real * 0.5 and tall <= real * 1.25 + 0.03, "%s at %s is its real height (%.2f of %.2f)" % [id, kind_id, tall, real]) and ok
		view.queue_free()
	for id: String in ["fish_swim", "cow_white", "buffalo", "hen", "street_dog", "zebu_bull", "crow", "pet_dog", "cat_black"]:
		ok = assert_true(seen.has(id), "%s was measured as placed" % id) and ok
	return ok


## The beach dogs and ponies (on in the game since G-675) are built from the real models.
func test_the_beach_animals_are_the_real_ones() -> bool:
	var ok := assert_true(Main.ANIMALS_ON, "the beach animals are on")
	var catalog := PlaceCatalog.load_files(PlaceCatalog.KINDS_PATH, "")
	var site := catalog.add_site(catalog.kinds["beach_stalls"], Vector2.ZERO, 0.0, "Marina")
	var focus := Node3D.new()
	root.add_child(focus)
	var beach := BeachAnimals.make(null, focus, null, PackedStringArray(), catalog)
	root.add_child(beach)
	var error: String = await beach.prepare()
	ok = assert_eq(error, "", "the beach animals load") and ok
	# Since G-1153 the models load on demand (a beach near), in the background: wait for them.
	ok = assert_true(await wait_until(func() -> bool: return beach._models_ready(), 60 * 30), "the dog and the pony load on demand") and ok
	var points := PackedVector2Array()
	for i in 12:
		points.append(Vector2(float(i) * 3.0, float(i % 3) * 2.0))
	beach._add_patch(site, points)
	ok = assert_eq(beach.stats["dogs"], BeachAnimals.DOGS_PER_PATCH, "the dogs are made") and ok
	ok = assert_eq(beach.stats["horses"], BeachAnimals.HORSES_PER_PATCH, "the ponies are made") and ok
	for a: BeachAnimals.Animal in beach._patches[site.id].animals:
		var id := BeachAnimals.HORSE_ID if a.horse else BeachAnimals.DOG_ID
		var model := a.node.get_child(0)
		ok = assert_true(a.real, "%s is the real model" % id) and ok
		ok = assert_eq(model.scene_file_path, AnimalModels.path(id), "%s comes from its real file" % id) and ok
		ok = assert_true(a.player != null and a.player.has_animation(&"walk"), "%s can walk" % id) and ok
	return ok


## The real dog walks at walking pace and trots above DOG_TROT_FROM, its clips sped to the manifest's
## speeds so its feet do not slide.
func test_the_beach_dog_walks_then_trots() -> bool:
	var model := AnimalModels.instance(BeachAnimals.DOG_ID)
	var player := model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var walk := AnimalModels.clip_speed(BeachAnimals.DOG_ID, "walk", 0.0)
	var trot := AnimalModels.clip_speed(BeachAnimals.DOG_ID, "trot", 0.0)
	var ok := assert_true(walk > 0.3 and trot > walk, "the dog's clip speeds are known (%.2f, %.2f)" % [walk, trot])
	var g := BeachAnimals.gait(player, true, false, 1.0, BeachAnimals.DOG_WALK_CLIP)
	var scale: float = g[1]
	ok = assert_eq(g[0], &"walk", "at 1.0 m/s the dog walks") and ok
	ok = assert_true(is_equal_approx(scale, clampf(1.0 / walk, 0.4, 3.0)), "its walk is sped to 1.0 m/s (%.2f)" % scale) and ok
	g = BeachAnimals.gait(player, true, false, 2.0, BeachAnimals.DOG_WALK_CLIP)
	scale = g[1]
	ok = assert_eq(g[0], &"trot", "at 2.0 m/s the dog trots") and ok
	ok = assert_true(is_equal_approx(scale, clampf(2.0 / trot, 0.4, 3.0)), "its trot is sped to 2.0 m/s (%.2f)" % scale) and ok
	g = BeachAnimals.gait(player, true, false, 0.0, BeachAnimals.DOG_WALK_CLIP)
	scale = g[1]
	ok = assert_true(g[0] == &"idle" and is_equal_approx(scale, 1.0), "standing, it idles") and ok
	g = BeachAnimals.gait(player, false, false, 2.0, BeachAnimals.DOG_WALK_CLIP)
	scale = g[1]
	ok = assert_true(g[0] == &"walk" and is_equal_approx(scale, 2.0), "the stand-in only walks, at its own clip speed") and ok
	model.free()
	return ok
