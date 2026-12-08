extends TestCase
## The places of the street (G-550…G-555): the catalog of `data/places/kinds.json` agrees with the
## models it describes (people stand on floors, sit on seats, goods lie in the place), the baked
## sites are on the map and apart, the shop's rules, and the words on the boards.

## A seat or floor under a person is found within this much of the height the catalog gives.
const SEAT_TOL := 0.03
const FLOOR_TOL := 0.05


func _catalog() -> PlaceCatalog:
	return PlaceCatalog.load_files()


func test_the_catalog_reads_every_kind_and_prices_every_good() -> bool:
	var c := _catalog()
	var ok := assert_eq(c.error, "", "no error reading the places")
	# Seven street places (G-550), the bus terminus, the zoo and six of the Marina (G-558).
	ok = assert_eq(c.kinds.size(), 15, "fifteen kinds of place") and ok
	for id: String in c.kinds:
		var k := c.kinds[id]
		ok = assert_true(ResourceLoader.exists(k.glb_path()), "%s has its model" % id) and ok
		ok = assert_true(ResourceLoader.exists(k.atlas_path()), "%s has its atlas" % id) and ok
		for g in k.goods:
			var item := c.item(g.item)
			ok = assert_true(item != null and item.price > 0, "%s sells %s at a price" % [id, g.item]) and ok
			ok = assert_true(Tr.has_key(item.name_key()) and Tr.has_key(item.unit_key()), "%s has words" % g.item) and ok
			ok = assert_true(_in_rect(k, g.at, 0.5), "%s: %s lies in the place" % [id, g.item]) and ok
		for i in k.people.size():
			ok = assert_true(k.people[i].pose == &"walk" or _in_rect(k, k.people[i].at, 0.5), "%s: person %d stands in the place" % [id, i]) and ok
	var market := c.kinds["market_shed"]
	var kinds_sold: Dictionary[String, bool] = {}
	for g in market.goods:
		kinds_sold[g.item] = true
	for v: String in ["tomato", "onion", "potato", "brinjal", "cabbage", "coconut", "marigold"]:
		ok = assert_true(kinds_sold.has(v), "the market sells %s" % v) and ok
	return ok


static func _in_rect(k: PlaceCatalog.Kind, local: Vector3, margin: float) -> bool:
	var r := k.rect.grow(margin)
	return r.has_point(Vector2(local.x, -local.z))


## Flat triangles of a kind's model in its local space.
func _model_tris(k: PlaceCatalog.Kind) -> PackedVector3Array:
	var models := PlaceModels.new()
	models.load_now(k)
	var node := models.instance(k)
	root.add_child(node)
	var tris := MeshProbe.flat_triangles_under(node)
	node.free()
	return tris


func test_seated_people_sit_on_seats_and_standing_people_on_floors() -> bool:
	var c := _catalog()
	var ok := true
	var seated := 0
	var standing := 0
	for id: String in c.kinds:
		var k := c.kinds[id]
		var tris: PackedVector3Array = []
		for p in k.people:
			if p.pose == &"walk":
				continue
			if tris.is_empty():
				tris = _model_tris(k)
			var at := Vector2(p.at.x, p.at.z)
			if p.on_seat:
				seated += 1
				# The seat top: the highest flat face under the hips within a hand of the catalog's height.
				var top := MeshProbe.top_of_flat(tris, at, p.at.y - 0.1, p.at.y + 0.1)
				ok = assert_true(is_finite(top) and absf(top - p.at.y) <= SEAT_TOL, "%s: a seat at %.2f under %s (found %.3f)" % [id, p.at.y, at, top]) and ok
				# The feet: a floor (or the ground) at `floor`.
				var feet := Vector2(p.at.x - sin(p.yaw) * 0.42, p.at.z - cos(p.yaw) * 0.42)
				var floor_y := MeshProbe.top_of_flat(tris, feet, -0.05, p.floor + 0.08)
				if not is_finite(floor_y):
					floor_y = 0.0
				ok = assert_true(absf(floor_y - p.floor) <= FLOOR_TOL + 0.03, "%s: the feet of the seat at %s on %.2f (found %.3f)" % [id, at, p.floor, floor_y]) and ok
			else:
				standing += 1
				var floor_y := MeshProbe.top_of_flat(tris, at, -0.05, p.at.y + 0.2)
				if not is_finite(floor_y):
					floor_y = 0.0
				ok = assert_true(absf(floor_y - p.at.y) <= FLOOR_TOL, "%s: someone stands at %s on %.2f (the floor is %.3f)" % [id, at, p.at.y, floor_y]) and ok
	ok = assert_true(seated >= 20 and standing >= 30, "people sit (%d) and stand (%d)" % [seated, standing]) and ok
	return ok


func test_the_baked_sites_are_on_the_map_and_apart() -> bool:
	var c := _catalog()
	var ok := assert_true(c.sites.size() >= 500, "the map has places (%d)" % c.sites.size())
	var counts: Dictionary[String, int] = {}
	for s in c.sites:
		counts[s.kind.id] = int(counts.get(s.kind.id, 0)) + 1
	for id: String in c.kinds:
		ok = assert_true(int(counts.get(id, 0)) >= 1, "%s stands somewhere (%d)" % [id, int(counts.get(id, 0))]) and ok
	# No two places overlap (the finder kept them 3 m apart).
	var overlaps := 0
	for s in c.sites:
		for o in c.near(s.centre(), s.radius() + 60.0):
			if o.id <= s.id:
				continue
			if PlacePlots._rects_meet(s, o, 0.5):
				overlaps += 1
	ok = assert_eq(overlaps, 0, "no two places overlap") and ok
	# Near the start there is something to buy within a walk.
	var start := Vector2(40.0, 60.0)
	var near := c.near(start, 800.0)
	var shops := 0
	for s in near:
		if not s.kind.goods.is_empty():
			shops += 1
	ok = assert_true(shops >= 2, "places to buy from within 800 m of the start (%d)" % shops) and ok
	return ok


func test_sites_near_the_start_are_still_free_ground() -> bool:
	var c := _catalog()
	var kit := CityTestKit.regional_kit()
	var plots := PlacePlots.create(kit.source, kit.layouts, RailNetwork.load_file())
	var ok := true
	var checked := 0
	for s in c.near(Vector2(40.0, 60.0), 1500.0):
		var why := plots.reason(s)
		ok = assert_eq(why, "", "%s %d at %s stands on free ground" % [s.kind.id, s.id, s.origin]) and ok
		checked += 1
		if checked >= 12:
			break
	ok = assert_true(checked >= 4, "sites checked (%d)" % checked) and ok
	return ok


func test_buying_takes_the_price_fills_the_basket_and_feeds() -> bool:
	var c := _catalog()
	var shop := PlaceShop.new()
	var tomato := c.item("tomato")
	var tea := c.item("tea")
	var out := shop.buy(tomato, 100)
	var ok := assert_true(bool(out["ok"]), "a tomato is bought with ₹100")
	ok = assert_eq(int(out["cost"]), tomato.price, "it costs its price") and ok
	ok = assert_eq(shop.count("tomato"), 1, "into the basket") and ok
	out = shop.buy(tea, 5)
	ok = assert_false(bool(out["ok"]), "tea is not bought with ₹5") and ok
	ok = assert_eq(out["reason"], &"poor", "too poor") and ok
	out = shop.buy(tea, 50)
	ok = assert_true(bool(out["ok"]) and int(out["health"]) > 0, "tea gives health back") and ok
	ok = assert_eq(shop.count("tea"), 0, "tea is drunk, not carried") and ok
	for i in PlaceShop.BASKET_MAX:
		shop.buy(tomato, 1000)
	out = shop.buy(tomato, 1000)
	ok = assert_eq(out["reason"], &"full", "the basket holds at most %d of one thing" % PlaceShop.BASKET_MAX) and ok
	# The save: a round trip keeps the basket, and other sections of the file stay.
	var path := "user://test_places_save.json"
	var store := SaveStore.new(path)
	store.set_section("other", {"keep": 1})
	store.write()
	shop.save(path)
	var back := PlaceShop.load_from(SaveStore.new(path).read())
	ok = assert_eq(back.count("tomato"), PlaceShop.BASKET_MAX, "the basket is saved") and ok
	var other: Dictionary = SaveStore.new(path).read().section("other", {})
	ok = assert_eq(int(other.get("keep", 0)), 1, "other sections stay") and ok
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	return ok


func test_every_place_has_a_name_in_both_languages_and_names_are_stable() -> bool:
	var c := _catalog()
	var again := _catalog()
	var ok := true
	var stalls := 0
	for s in c.sites:
		var named := s.kind.name_pool != ""
		if named:
			ok = assert_true(s.name_en != "" and s.name_ta != "", "%s %d has a name in English and Tamil (%s / %s)" % [s.kind.id, s.id, s.name_en, s.name_ta]) and ok
			ok = assert_false(s.name_en.contains("{0}") or s.name_ta.contains("{0}"), "no placeholder left in %s" % s.name_en) and ok
		ok = assert_eq(again.sites[s.id].name_en, s.name_en, "the same name every load") and ok
		for b in s.kind.boards:
			var words := c.board_text(s, b)
			ok = assert_true(words[0] != "", "%s %d: board %s has words" % [s.kind.id, s.id, b.text]) and ok
			if b.text == &"stall":
				stalls += 1
		if not ok:
			return false
	ok = assert_true(stalls > 0, "market stalls carry their own names") and ok
	# A public place takes its neighbourhood: a bus stand by a named area says it.
	for s in c.sites:
		if s.kind.id == "bus_stand" and s.area != "":
			ok = assert_contains(s.name_en, s.area, "the bus stand is named after %s" % s.area) and ok
			break
	return ok


func test_the_label_over_a_good_says_its_name_and_price() -> bool:
	var c := _catalog()
	var text := PlacesLayer.label_text(c.item("tomato"))
	var ok := assert_contains(text, "Tomato", "the label names it")
	ok = assert_contains(text, "₹%d" % c.item("tomato").price, "and says the price") and ok
	ok = assert_contains(text, "kg", "and the unit") and ok
	return ok


func test_walkers_go_round_the_park_loop() -> bool:
	var line := PackedVector3Array([Vector3(0, 0, 0), Vector3(10, 0, 0), Vector3(10, 0, -10), Vector3(0, 0, -10)])
	var a: Array = PlaceView.path_point(line, 0.0, 1.0, 5.0)
	var ok := assert_true((a[0] as Vector3).distance_to(Vector3(5, 0, 0)) < 0.01, "5 m along the first side")
	var b: Array = PlaceView.path_point(line, 0.0, 1.0, 45.0)
	ok = assert_true((b[0] as Vector3).distance_to(Vector3(5, 0, 0)) < 0.01, "and round again after 40 m") and ok
	var back: Array = PlaceView.path_point(line, 0.0, -1.0, 5.0)
	ok = assert_true((back[0] as Vector3).distance_to(Vector3(0, 0, -5)) < 0.01, "the other way round with a negative speed") and ok
	return ok
