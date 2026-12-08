extends TestCase
## `PlacesLayer` (G-550…G-555) with the real place models and the cast's figures, without the city:
## a tea kadai and a market shed near a stand-in player. The places appear, their people get
## figures (sellers of the right trade, nobody under 18), the seated ones sit with their hips on
## the seat and their feet on the floor, the boards carry the places' names in Tamil and English,
## the label shows over the good the player stands at, and ACTION buys it with the player's money.


func _layer(sites: Array[Array]) -> Array:
	var catalog := PlaceCatalog.load_files(PlaceCatalog.KINDS_PATH, "")
	for s: Array in sites:
		catalog.add_site(catalog.kinds[str(s[0])], s[1] as Vector2, float(s[2]), str(s[3]))
	var focus := Node3D.new()
	focus.name = "Focus"
	root.add_child(focus)
	var pool := PeoplePool.new()
	root.add_child(pool)
	var people: Array[Dictionary] = []
	for id in pool.manifest.ids():
		people.append(pool.manifest.entry(id))
	var cast := CastPicker.create(people)
	cast.limit(8, 4, 0)
	var err := await pool.prepare(cast.walkers)
	var layer := PlacesLayer.make(null, focus, pool, cast.walkers, catalog, "user://test_places_layer.json")
	root.add_child(layer)
	var err2 := await layer.prepare()
	return [layer, focus, pool, err + err2]


func _cleanup(parts: Array) -> void:
	for n: Variant in parts.slice(0, 3):
		(n as Node).queue_free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_places_layer.json"))


func test_people_sit_stand_and_the_boards_carry_names() -> bool:
	var parts := await _layer([["tea_kadai", Vector2(0, 0), 0.0, ""], ["market_shed", Vector2(40, -10), 0.0, "Koyambedu"]])
	var layer := parts[0] as PlacesLayer
	var focus := parts[1] as Node3D
	var ok := assert_eq(str(parts[3]), "", "loaded")
	focus.global_position = WorldOrigin.to_scene(Vector2(3.0, 4.0), 0.0)
	ok = await wait_until(func() -> bool: return layer.views.size() == 2, 60 * 20) and ok
	ok = assert_eq(layer.views.size(), 2, "both places are shown") and ok
	# Everyone of the tea kadai in range gets a figure, one per check.
	var tea: PlaceView = null
	var market: PlaceView = null
	for id: int in layer.views:
		if layer.views[id].site.kind.id == "tea_kadai":
			tea = layer.views[id]
		else:
			market = layer.views[id]
	ok = await wait_until(func() -> bool: return tea.figure_count() == tea.site.kind.people.size(), 60 * 20) and ok
	ok = assert_eq(tea.figure_count(), tea.site.kind.people.size(), "the tea kadai's people are there") and ok
	await wait_physics_frames(30)
	await wait_frames(5)
	var manifest := layer.pool.manifest
	for i in tea.site.kind.people.size():
		var p := tea.site.kind.people[i]
		var fig := tea.figures[i]
		var entry := manifest.entry(tea.cast_ids[i])
		ok = assert_true(int(entry.get("years", 0)) >= 18, "%s is an adult" % tea.cast_ids[i]) and ok
		if p.role == &"vendor":
			ok = assert_eq(tea.cast_ids[i], "tea-vendor", "the tea master makes the tea") and ok
		if p.on_seat and fig.poser != null:
			var hips := fig.global_transform * PlacePoses.hips(fig.poser)
			var seat_top := tea.to_global(p.at).y
			ok = assert_true(hips.y - seat_top >= 0.03 and hips.y - seat_top <= 0.16, "the hips of person %d rest on the bench (%.3f above it)" % [i, hips.y - seat_top]) and ok
			var ankle := minf((fig.global_transform * fig.poser.at(PoseRig.FOOT[0])).y, (fig.global_transform * fig.poser.at(PoseRig.FOOT[1])).y)
			var floor_y := tea.to_global(Vector3(0, p.floor, 0)).y
			ok = assert_true(ankle - floor_y >= 0.0 and ankle - floor_y <= 0.16, "the feet of person %d are on the floor (ankle %.3f above it)" % [i, ankle - floor_y]) and ok
		if p.pose == &"drink" and fig.poser != null and not p.on_seat:
			var hand := fig.global_transform * fig.poser.palm(1)
			var chest := fig.global_transform * PlacePoses.hips(fig.poser)
			ok = assert_true(hand.y > chest.y + 0.15, "person %d holds the glass up (%.2f above the hips)" % [i, hand.y - chest.y]) and ok
	# Boards: the tea kadai's name, the market's with its neighbourhood, both languages.
	var tea_text := "\n".join(tea.board_texts())
	ok = assert_contains(tea_text, tea.site.name_en.to_upper(), "the tea kadai's board says its name") and ok
	ok = assert_contains(tea_text, tea.site.name_ta, "in Tamil too") and ok
	var market_text := "\n".join(market.board_texts())
	ok = assert_contains(market_text, "KOYAMBEDU", "the market is named after its neighbourhood") and ok
	ok = assert_true(market.board_texts().size() >= 15, "every stall has a board (%d)" % market.board_texts().size()) and ok
	_cleanup(parts)
	return ok


func test_standing_at_the_tea_urn_offers_tea_and_buys_it() -> bool:
	var parts := await _layer([["tea_kadai", Vector2(0, 0), 0.0, ""]])
	var layer := parts[0] as PlacesLayer
	var focus := parts[1] as Node3D
	var money := [100]
	var health := [50.0]
	layer.money_of = func() -> int: return money[0]
	layer.charge = func(r: int) -> void: money[0] -= r
	layer.heal = func(h: float) -> void: health[0] += h
	var ok := await wait_until(func() -> bool: return layer.views.size() == 1, 60 * 20)
	var view: PlaceView = layer.views.values()[0]
	# In front of the counter, by the urn (the tea), on the pavement.
	var urn := view.site.kind.goods[0]
	var stand := view.site.to_world(urn.at + Vector3(0.3, 0, 1.1))
	focus.global_position = WorldOrigin.to_scene(stand, 0.0)
	ok = await wait_until(func() -> bool: return layer.good != null, 60 * 3) and ok
	ok = assert_eq(layer.good.item if layer.good != null else "", "tea", "the urn is the tea") and ok
	ok = assert_true(layer.label.visible and layer.label.text.contains("Tea"), "the label says Tea") and ok
	var offer := layer.offer() as ActionCandidate
	ok = assert_true(offer != null and offer.label.contains("DRINK") and offer.enabled, "ACTION offers DRINK") and ok
	if offer != null:
		offer.activate.call()
	var price := layer.catalog.item("tea").price
	ok = assert_eq(money[0], 100 - price, "the tea is paid for") and ok
	# The health lands when the DRINK action ends (`PlacesLayer.DRINK_DURATION` of sipping, G-55x),
	# no longer at the moment of buying; waiting for it also lets the next purchase be judged on the
	# purse alone, not refused because the player is still drinking.
	var drunk := await wait_until(func() -> bool: return health[0] > 50.0, roundi(60 * (PlacesLayer.DRINK_DURATION + 1.0)))
	ok = assert_true(drunk, "and gives health back once drunk (%.1f)" % health[0]) and ok
	money[0] = 2
	var dim := layer.offer() as ActionCandidate
	ok = assert_true(dim != null and not dim.enabled, "too poor: the button is dimmed") and ok
	ok = assert_false(layer.buy("tea"), "and nothing is bought") and ok
	# Walking away hides the label.
	focus.global_position = WorldOrigin.to_scene(Vector2(30, 30), 0.0)
	ok = await wait_until(func() -> bool: return layer.good == null and not layer.label.visible, 60 * 3) and ok
	_cleanup(parts)
	return ok


func test_a_bus_terminus_is_shown_with_its_waiting_people() -> bool:
	var parts := await _layer([["bus_terminus", Vector2(0, 0), 0.0, "Koyambedu"]])
	var layer := parts[0] as PlacesLayer
	var focus := parts[1] as Node3D
	var ok := assert_eq(str(parts[3]), "", "loaded")
	focus.global_position = WorldOrigin.to_scene(Vector2(40.0, -30.0), 0.0)
	ok = await wait_until(func() -> bool: return layer.views.size() == 1, 60 * 20) and ok
	ok = assert_eq(layer.views.size(), 1, "the terminus is shown") and ok
	if layer.views.size() == 1:
		var v: PlaceView = layer.views.values()[0]
		ok = await wait_until(func() -> bool: return v.figure_count() > 8, 60 * 20) and ok
		ok = assert_true(v.figure_count() > 8, "people wait on its platform (%d)" % v.figure_count()) and ok
	_cleanup(parts)
	return ok


func test_a_zoo_is_shown_with_its_visitors_and_its_animals_in_their_pens() -> bool:
	var parts := await _layer([["zoo", Vector2(0, 0), 0.0, "Vandalur"]])
	var layer := parts[0] as PlacesLayer
	var focus := parts[1] as Node3D
	var ok := assert_eq(str(parts[3]), "", "loaded")
	focus.global_position = WorldOrigin.to_scene(Vector2(54.0, -20.0), 0.0)
	ok = await wait_until(func() -> bool: return layer.views.size() == 1, 60 * 20) and ok
	ok = assert_eq(layer.views.size(), 1, "the zoo is shown") and ok
	if layer.views.size() == 1:
		var v: PlaceView = layer.views.values()[0]
		ok = await wait_until(func() -> bool: return v.figure_count() > 8, 60 * 20) and ok
		ok = assert_true(v.figure_count() > 8, "visitors stand, sit and walk in it (%d)" % v.figure_count()) and ok
		var holder := v.find_child("Animals", true, false)
		ok = assert_true(holder != null, "it has its animals") and ok
		if holder != null:
			# the elephants (a clip each) are nodes; the rest are MultiMeshes by species
			var elephants := 0
			for n in holder.get_children():
				if n.has_meta(&"animal") and n.get_meta(&"animal") == "elephant":
					elephants += 1
			ok = assert_eq(elephants, 3, "three elephants") and ok
			for species: String in ["tiger", "hippo", "deer", "monkey", "crocodile"]:
				ok = assert_true(holder.find_child(species + "_0", true, false) != null, "%s stand in their pens" % species) and ok
	_cleanup(parts)
	return ok
