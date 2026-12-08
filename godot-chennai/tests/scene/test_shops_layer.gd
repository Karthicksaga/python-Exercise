extends TestCase
## `ShopsLayer` (G-1700, G-1711) without the city: open shops given straight to the layer near a
## stand-in player, the cast's pool and the real shop models (when built). Shops show within `far`,
## the kit and goods are MultiMesh instances (one draw call per mesh), keepers come only for the
## nearest few and are adults of the trade facing the street, the ACTION button opens the panel at a
## counter, BUY charges the purse and does what the item says, and the bunk sells petrol into the
## vehicle and a can into the bag.

const SAVE := "user://test_shops_layer.json"


func _spot(at: Vector2, kind: StringName, bay: int) -> OpenFronts.Spot:
	var s := OpenFronts.Spot.new()
	s.at = at
	s.yaw = 0.0
	s.width = 3.0
	s.depth = OpenFronts.DEPTH
	s.kind = kind
	s.building = 77
	s.wall = 0
	s.bay = bay
	s.lit = true
	return s


func _layer() -> Array:
	var focus := Node3D.new()
	focus.name = "Focus"
	root.add_child(focus)
	var pool := PeoplePool.new()
	root.add_child(pool)
	var bunks := PetrolBunks.new()
	bunks.add(Vector2(200, 0), 0.0, &"full", false)
	var layer := ShopsLayer.make(null, focus, pool, ShopCatalog.load_file(), bunks, SAVE)
	layer.pause_on_open = false
	root.add_child(layer)
	var err := await layer.prepare()
	layer.apply_level(QualitySettings.MEDIUM)
	return [layer, focus, pool, err]


func _cleanup(parts: Array) -> void:
	for n: Variant in parts.slice(0, 3):
		(n as Node).queue_free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))


func test_shops_show_with_keepers_and_sell() -> bool:
	var parts := await _layer()
	var layer := parts[0] as ShopsLayer
	var focus := parts[1] as Node3D
	var ok := assert_eq(str(parts[3]), "", "prepared")
	var spots: Array[OpenFronts.Spot] = [_spot(Vector2(0, 0), &"fruit", 0), _spot(Vector2(3.2, 0), &"tea", 1), _spot(Vector2(6.4, 0), &"medical", 2), _spot(Vector2(9.6, 0), &"grocery", 3), _spot(Vector2(12.8, 0), &"mobile", 4), _spot(Vector2(400, 0), &"fish", 5)]
	layer.add_spots(Vector2i(0, 0), spots)
	# The player on the footpath in front of the fruit stall, 2 m out.
	focus.global_position = WorldOrigin.to_scene(Vector2(0.0, 2.0), 0.0)
	ok = await wait_until(func() -> bool: return layer.shown().size() == 5, 60 * 5) and ok
	ok = assert_eq(layer.shown().size(), 5, "the five near shops show, the far one does not") and ok
	ok = await wait_until(func() -> bool: return layer.keeper_count() >= layer.max_keepers, 60 * 60) and ok
	ok = assert_eq(layer.keeper_count(), layer.max_keepers, "keepers only for the nearest %d" % layer.max_keepers) and ok
	var keeper := layer.keeper_of(spots[0])
	ok = assert_true(keeper != null, "the fruit stall has its keeper") and ok
	if keeper != null:
		ok = assert_true(layer.catalog.kind(&"fruit").cast.has(keeper.person_id), "of the fruit trade (%s)" % keeper.person_id) and ok
		ok = assert_false(CastPicker.is_minor(layer.pool.manifest.entry(keeper.person_id)), "an adult") and ok
		var faces := -keeper.global_transform.basis.z
		ok = assert_true(faces.z > 0.9, "facing the street (%s)" % faces) and ok
		ok = assert_true(WorldOrigin.to_world(keeper.global_position).y < -0.5, "inside the room, behind the counter") and ok
	if ShopModels.exists(ShopModels.KIT) and ShopModels.exists(&"fruit"):
		ok = await wait_until(func() -> bool: return layer.instances.counts().has("fruit_near"), 60 * 30) and ok
		var counts := layer.instances.counts()
		ok = assert_eq(int(counts.get("kit_awning", 0)), 5, "one awning per shown shop, one multimesh (%s)" % [counts]) and ok
		ok = assert_true(layer.instances.draw_calls() <= 4 + 2 * 5, "draw calls stay per mesh, not per shop (%d)" % layer.instances.draw_calls()) and ok
	else:
		print("test_shops_layer: shop models not built yet, instancing not checked")
	# ACTION at the counter opens the panel; buying a banana charges ₹10 and heals.
	var purse := [100]
	var healed := [0.0]
	layer.money_of = func() -> int: return int(purse[0])
	layer.charge = func(r: int) -> void: purse[0] = int(purse[0]) - r
	layer.heal = func(h: float) -> void: healed[0] = float(healed[0]) + h
	var c := layer.offer() as ActionCandidate
	ok = assert_true(c != null and c.label == Tr.t("shop.act.shop"), "ACTION offers the shop at its counter") and ok
	if c != null:
		c.activate.call()
	ok = assert_true(layer.is_panel_open(), "the panel opens") and ok
	ok = assert_true(layer.panel.press("banana"), "the banana row is there") and ok
	ok = assert_eq(int(purse[0]), 90, "₹10 paid") and ok
	ok = assert_near(float(healed[0]), 8.0, 0.01, "8 health back") and ok
	ok = assert_true(layer.panel.is_open(), "the panel stays open to buy more") and ok
	ok = assert_true(layer.panel.press("pomegranate"), "a pomegranate") and ok
	ok = assert_eq(layer.the_bag().count("pomegranate"), 1, "goes into the bag") and ok
	purse[0] = 5
	layer.panel.refresh("", layer.shop_rows(&"fruit"))
	ok = assert_true(layer.panel.button_of("apple").modulate.a < 1.0, "a row the purse cannot pay is dimmed") and ok
	ok = assert_false(layer.buy("apple"), "and is refused") and ok
	layer.panel.close()
	# Walking away: no shop offered.
	focus.global_position = WorldOrigin.to_scene(Vector2(0.0, 8.0), 0.0)
	ok = assert_true(layer.offer() == null, "nothing to buy 8 m out") and ok
	_cleanup(parts)
	return ok


func test_the_bunk_sells_petrol_and_cans() -> bool:
	var parts := await _layer()
	var layer := parts[0] as ShopsLayer
	var focus := parts[1] as Node3D
	var tank := FuelTank.make(&"car", 0.1)
	var purse := [5000]
	layer.money_of = func() -> int: return int(purse[0])
	layer.charge = func(r: int) -> void: purse[0] = int(purse[0]) - r
	layer.fuel_space = func() -> float: return tank.space()
	layer.fuel_pour = func(l: float) -> float: return tank.fill(l)
	var b := layer.bunks.bunks[0]
	var isl := b.islands()[0]
	focus.global_position = WorldOrigin.to_scene(b.to_world(isl.x, isl.y + 1.5), 0.0)
	var c := layer.offer() as ActionCandidate
	var ok := assert_true(c != null and c.label == Tr.t("shop.act.petrol"), "ACTION offers PETROL at the pump")
	if c != null:
		c.activate.call()
	ok = assert_true(layer.is_panel_open(), "the bunk's panel opens") and ok
	var space := tank.space()
	ok = assert_true(layer.panel.press("petrol:100"), "₹100 of petrol") and ok
	ok = assert_true(tank.space() < space and int(purse[0]) >= 4900, "about a litre went in for ₹100 at most (%.2f L, ₹%d)" % [space - tank.space(), 5000 - int(purse[0])]) and ok
	ok = assert_true(layer.panel.press("petrol:0"), "a full tank") and ok
	ok = assert_near(tank.space(), 0.0, 0.11, "the tank is full") and ok
	ok = assert_true(layer.panel.press("petrol_can"), "a 5 L can") and ok
	ok = assert_eq(layer.the_bag().count("petrol_can"), 1, "the can is in the bag") and ok
	layer.panel.close()
	_cleanup(parts)
	return ok
