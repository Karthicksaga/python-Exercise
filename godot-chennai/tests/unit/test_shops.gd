extends TestCase
## The open shops and petrol (G-1700, G-1711), pure parts: the catalog (every kind sells real items
## with words in both languages, kept by adults only), what buying does, petrol quotes, the tank,
## the bunks' frames, which boards open into which kinds, and the rooms the chunk builder opens.

const FIRST_TIER: Array[StringName] = [&"fruit", &"juice", &"vegetables", &"fish", &"snacks", &"tea", &"grocery", &"medical", &"mobile", &"carrom"]
const SECOND_TIER: Array[StringName] = [&"bakery", &"textiles", &"hardware", &"salon", &"tailor", &"flowers", &"books", &"footwear", &"repair"]


func test_the_catalog_has_every_kind_with_priced_items_and_words() -> bool:
	var c := ShopCatalog.load_file()
	var ok := assert_eq(c.error, "", "the shop catalog reads cleanly")
	for k: StringName in FIRST_TIER + SECOND_TIER + [&"petrol"]:
		ok = assert_true(c.kind(k) != null and not c.kind(k).items.is_empty(), "%s sells something" % k) and ok
	for id: String in c.items:
		var it := c.item(id)
		ok = assert_true(it.price > 0, "%s has a price" % id) and ok
		ok = assert_true(Tr.has_key(it.name_key()) and Tr.has_key(it.unit_key()), "%s has words (%s, %s)" % [id, it.name_key(), it.unit_key()]) and ok
		ok = assert_true(it.type in [&"food", &"drink", &"produce", &"flower", &"carry", &"play"], "%s has a known type" % id) and ok
	# Nothing sold is a blade (owner's rule, 8 Dec).
	for id: String in c.items:
		for word: String in ["knife", "blade", "scissor", "saw", "axe", "machete", "sickle", "razor"]:
			ok = assert_false(id.contains(word), "%s is not a blade" % id) and ok
	return ok


func test_keepers_are_adults_of_the_cast() -> bool:
	var c := ShopCatalog.load_file()
	var manifest := PeopleManifest.open("res://assets/people/people.json")
	var ok := true
	for k: StringName in c.kinds:
		ok = assert_false(c.kinds[k].cast.is_empty(), "%s has keepers" % k) and ok
		for id in c.kinds[k].cast:
			var e := manifest.entry(id)
			ok = assert_false(e.is_empty(), "%s: keeper %s is in the cast" % [k, id]) and ok
			ok = assert_false(CastPicker.is_minor(e), "%s: keeper %s is an adult" % [k, id]) and ok
	return ok


func test_buying_charges_feeds_bags_and_plays() -> bool:
	var c := ShopCatalog.load_file()
	var bag := PlaceShop.new()
	var poor := ShopRules.buy(c, bag, "banana", 5, 0.5)
	var ok := assert_false(bool(poor["ok"]), "₹5 does not buy a ₹10 banana")
	ok = assert_eq(poor["reason"], &"poor", "and says why") and ok
	var ate := ShopRules.buy(c, bag, "banana", 100, 0.5)
	ok = assert_true(bool(ate["ok"]) and int(ate["cost"]) == 10 and int(ate["health"]) == 8, "a banana costs ₹10 and gives 8 health (%s)" % [ate]) and ok
	ok = assert_eq(bag.count("banana"), 0, "eaten, not bagged") and ok
	var kit := ShopRules.buy(c, bag, "first_aid", 1000, 0.5)
	ok = assert_true(bool(kit["ok"]) and bag.count("first_aid") == 1, "a first-aid kit goes into the bag") and ok
	var used := ShopRules.use(c, bag, "first_aid")
	ok = assert_eq(int(used.get("health", 0)), 60, "and gives 60 health when used") and ok
	ok = assert_eq(bag.count("first_aid"), 0, "it is gone after use") and ok
	ok = assert_true(ShopRules.use(c, bag, "first_aid").is_empty(), "nothing to use with an empty bag") and ok
	var won := ShopRules.buy(c, bag, "carrom_game", 100, 0.1)
	ok = assert_true(bool(won["won"]) and int(won["prize"]) == 40, "a lucky carrom round pays ₹40") and ok
	var lost := ShopRules.buy(c, bag, "carrom_game", 100, 0.9)
	ok = assert_true(not bool(lost["won"]) and int(lost["prize"]) == 0, "an unlucky one pays nothing") and ok
	# The odds never pay on average (no money machine).
	var play: Dictionary = c.plays["carrom_game"]
	ok = assert_true(float(play["win"]) * float(play["prize"]) < float(c.item("carrom_game").price), "carrom loses money on average") and ok
	return ok


func test_petrol_quotes_round_and_fit_the_purse() -> bool:
	var full := ShopRules.petrol_quote(20.0, 100000)
	var ok := assert_near(float(full["litres"]), 20.0, 0.001, "a full tank fills the room")
	ok = assert_eq(int(full["cost"]), 20 * ShopCatalog.PETROL_PRICE, "at the litre price") and ok
	var hundred := ShopRules.petrol_quote(20.0, 100000, 100)
	ok = assert_true(int(hundred["cost"]) <= 100 and float(hundred["litres"]) >= 0.9, "₹100 buys about a litre (%s)" % [hundred]) and ok
	var broke := ShopRules.petrol_quote(20.0, 50, 0)
	ok = assert_true(int(broke["cost"]) <= 50, "never more than the purse (%s)" % [broke]) and ok
	ok = assert_eq(float(ShopRules.petrol_quote(0.0, 1000)["litres"]), 0.0, "nothing into a full tank") and ok
	return ok


func test_the_tank_burns_by_distance_warns_and_runs_dry() -> bool:
	var t := FuelTank.make(&"car", 1.0)
	var ok := assert_true(t != null and t.capacity == 35.0, "a car has a 35 L tank")
	ok = assert_true(FuelTank.make(&"bus") == null, "a bus never runs dry") and ok
	t.burn(9000.0, 0.0)
	ok = assert_near(t.share(), 0.5, 0.01, "half a tank after 9 of 18 km") and ok
	t.litres = t.capacity * 0.2
	ok = assert_false(t.is_low(), "20 % is not low") and ok
	t.burn(1000.0, 0.0)
	ok = assert_true(t.is_low(), "15 % and under is low") and ok
	var dried := false
	for i in 100:
		dried = t.burn(500.0, 1.0) or dried
	ok = assert_true(dried and t.is_empty(), "it runs dry and says so once") and ok
	ok = assert_false(t.burn(500.0, 1.0), "an empty tank does not run dry twice") and ok
	ok = assert_near(t.fill(5.0), 5.0, 0.001, "a 5 L can goes in") and ok
	ok = assert_near(t.fill(100.0), 30.0, 0.001, "and the rest fills only the room") and ok
	var s := FuelTank.found_share(1234)
	ok = assert_true(s >= 0.25 and s <= 0.85 and is_equal_approx(s, FuelTank.found_share(1234)), "a found vehicle is a quarter to most full, stable (%f)" % s) and ok
	var back := FuelTank.from_save(t.to_save())
	ok = assert_near(back.litres, t.litres, 0.001, "the tank saves and loads") and ok
	return ok


func test_bunk_frames_and_lookup() -> bool:
	var bunks := PetrolBunks.new()
	var b := bunks.add(Vector2(100, 200), 0.0, &"full")
	var ok := assert_true(b.contains(Vector2(105, 205)) and not b.contains(Vector2(120, 200)), "the forecourt holds its square")
	ok = assert_true(b.to_local(b.to_world(2.0, -3.0)).distance_to(Vector2(2.0, -3.0)) < 0.001, "frame round trip") and ok
	ok = assert_true(bunks.nearest(Vector2(0, 0)) == b and bunks.at_point(Vector2(101, 201)) == b, "found by point") and ok
	ok = assert_true(bunks.near(Vector2(3000, 0), 100.0).is_empty(), "none far away") and ok
	return ok


func test_every_kind_opens_behind_some_board() -> bool:
	var ok := true
	var table := SignCategories.shared()
	var reachable: Dictionary[StringName, bool] = {}
	for key: String in OpenFronts.KINDS_BY_CATEGORY:
		ok = assert_true(table.id_of(key) > 0, "board %s exists" % key) and ok
		for k: StringName in OpenFronts.KINDS_BY_CATEGORY[key]:
			reachable[k] = true
	for k: StringName in FIRST_TIER + SECOND_TIER:
		ok = assert_true(reachable.has(k), "%s opens behind a board" % k) and ok
		ok = assert_true(table.id_of(OpenFronts.CATEGORY_OF_KIND.get(k, "")) > 0, "%s has a board of its own word" % k) and ok
	ok = assert_false(table.is_public(table.id_of("carrom")), "the carrom club is a shop board") and ok
	for word: String in str(table.get_item(table.id_of("carrom"))["english"]).split(" "):
		ok = assert_true(ShopSigns.SIGN_WORDS.has(word), "%s is a sign word" % word) and ok
	return ok


## A two-storey shop building 9.6 m wide on its street wall (wall 0 faces -z), 10 m deep.
static func _building() -> Building:
	var b := Building.new()
	b.id = 424242
	b.outline = PackedVector2Array([Vector2(0, 0), Vector2(9.6, 0), Vector2(9.6, 10), Vector2(0, 10)])
	b.height = 7.5
	b.floors = 2
	b.kind = &"commercial"
	b.color_hex = 0xd8c8a8
	return b


func test_the_chunk_builder_opens_rooms_and_records_spots() -> bool:
	var b := _building()
	var plan := BuildingMeshes.Plan.new()
	plan.shop_walls[0] = true
	var closed := BuildingMeshes.new()
	closed.table = SignCategories.shared()
	closed.add(b, plan)
	var ok := assert_true(closed.shop_spots.is_empty(), "no table, no open shops")
	var fronts := OpenFronts.new()
	for bay in 3:
		fronts.start_shops["%d:0:%d" % [b.id, bay]] = [&"fruit", &"tea", &"carrom"][bay]
	var open := BuildingMeshes.new()
	open.table = SignCategories.shared()
	open.fronts = fronts
	open.add(b, plan)
	ok = assert_eq(open.shop_spots.size(), 3, "three bays open") and ok
	ok = assert_eq(int(open.stats.get("shop_open", 0)), 3, "and are counted") and ok
	for s in open.shop_spots:
		ok = assert_true(s.kind in [&"fruit", &"tea", &"carrom"], "a start kind (%s)" % s.kind) and ok
		ok = assert_eq(SignCategories.shared().get_item(s.category).get("key", ""), OpenFronts.CATEGORY_OF_KIND[s.kind], "%s shows its own board" % s.kind) and ok
		ok = assert_near(s.normal().dot(Vector2(0, -1)), 1.0, 0.001, "the opening faces the street") and ok
		ok = assert_true(Geometry2D.is_point_in_polygon(s.to_world(0.0, -s.depth + 0.2), b.outline), "the room is inside the building") and ok
		ok = assert_true(s.width >= OpenFronts.MIN_WIDTH - 0.3 and s.depth >= OpenFronts.MIN_DEPTH, "wide and deep enough (%.2f x %.2f)" % [s.width, s.depth]) and ok
		ok = assert_true(s.lit, "a start shop is open and lit") and ok
	# The room adds walls, floor and ceiling, and the opening takes out the shutter.
	ok = assert_true(open.walls.triangle_count() > closed.walls.triangle_count(), "the room's plaster is drawn") and ok
	return ok


func test_a_shallow_building_keeps_its_shutters() -> bool:
	var b := _building()
	b.outline = PackedVector2Array([Vector2(0, 0), Vector2(9.6, 0), Vector2(9.6, 1.8), Vector2(0, 1.8)])
	var plan := BuildingMeshes.Plan.new()
	plan.shop_walls[0] = true
	var fronts := OpenFronts.new()
	fronts.start_shops["%d:0:0" % b.id] = &"fruit"
	var m := BuildingMeshes.new()
	m.table = SignCategories.shared()
	m.fronts = fronts
	m.add(b, plan)
	return assert_true(m.shop_spots.is_empty(), "no room fits in 1.8 m, so the shop stays a front")
