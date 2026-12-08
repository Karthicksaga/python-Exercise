extends TestCase
## Bridge name boards and public place name plates (decisions G-570 to G-573): where they stand in the
## real data, their exact text, the Tamil font, nothing for unnamed bridges or shops, the baked
## lettering and one draw call a chunk.

## Napier Bridge on the Cooum near the coast: two one-way carriageways (OSM), so one board at each end.
const NAPIER := Vector2(8054.0, 1805.0)
const NAPIER_TA := "நேப்பியர் பாலம்"


func _kit() -> ChunkBuilder.Kit:
	return CityTestKit.regional_kit()


func _square_of(cell: Vector2i) -> Rect2:
	var source := CityTestKit.regional()
	return Rect2(source.get_grid_origin() + Vector2(cell) * source.get_chunk_size(), Vector2.ONE * source.get_chunk_size())


func _cell_at(p: Vector2) -> Vector2i:
	var source := CityTestKit.regional()
	return Vector2i(((p - source.get_grid_origin()) / source.get_chunk_size()).floor())


## Every board of the named chain around a point, gathered chunk by chunk as the streamer does.
func _boards_by_chunk(around: Vector2, name: String) -> Array[BridgeBoards.Board]:
	var kit := _kit()
	var centre := _cell_at(around)
	var out: Array[BridgeBoards.Board] = []
	for dx in range(-2, 3):
		for dz in range(-2, 3):
			var cell := centre + Vector2i(dx, dz)
			var res := BridgeBoards.for_square(kit.layouts.layout_for(cell), _square_of(cell), RoadNamesTa.shared())
			for b in res.boards:
				if b.name_en == name:
					out.append(b)
	return out


func test_napier_bridge_gets_two_boards_off_the_carriageway() -> bool:
	var boards := _boards_by_chunk(NAPIER, "Napier Bridge")
	assert_eq(boards.size(), 2, "one board at each end of Napier Bridge, de-duplicated across chunks and carriageways")
	if boards.size() != 2:
		return true
	var layout := _kit().layouts.layout_for(_cell_at(NAPIER))
	var south := boards[0] if boards[0].position.y > boards[1].position.y else boards[1]
	var north := boards[1] if south == boards[0] else boards[0]
	assert_true(south.position.y > 1731.0 and north.position.y < 1882.0, "the boards stand beyond the bridge ends (%s, %s)" % [south.position, north.position])
	assert_true(south.normal.y > 0.7, "the south board faces traffic coming from the south (%s)" % south.normal)
	assert_true(north.normal.y < -0.7, "the north board faces traffic coming from the north (%s)" % north.normal)
	for b in boards:
		assert_eq(b.name_en, "Napier Bridge", "the mapped English name")
		assert_eq(b.name_ta, NAPIER_TA, "the mapped Tamil name (name:ta)")
		assert_true(BridgeBoards.clear_of_roads(layout, b.position, b.normal, BridgeBoards.BOARD_WIDTH), "the board and its posts are off every carriageway (%s)" % b.position)
		# Beside its approach road: past the carriageway edge, within a few metres of it.
		var road := layout.roads[b.road_index]
		var off := INF
		for i in road.points.size() - 1:
			off = minf(off, Geometry2D.get_closest_point_to_segment(b.position, road.points[i], road.points[i + 1]).distance_to(b.position))
		assert_true(off >= b.half_width + 1.0 and off <= b.half_width + BridgeBoards.SIDE + 4.0, "beside the approach carriageway (%.1f m from its centre line, half width %.1f)" % [off, b.half_width])
	return true


func test_napier_boards_are_drawn_in_their_chunks() -> bool:
	var kit := _kit()
	var boards := _boards_by_chunk(NAPIER, "Napier Bridge")
	var drawn := 0
	for b in boards:
		var build := ChunkBuilder.build(kit, _cell_at(b.position))
		assert_eq(build.error, "", "chunk builds")
		drawn += int(build.detail.get("name_board_bridge", 0))
		var mi := build.view.get_node_or_null("Near/NameBoards") as MeshInstance3D
		assert_true(mi != null and mi.mesh != null, "the chunk has one lettering mesh")
		if mi != null:
			var mat := mi.mesh.surface_get_material(0) as StandardMaterial3D
			assert_true(mat != null and mat.albedo_texture != null, "the lettering is a baked texture")
		var names := 0
		for child in build.view.find_children("*", "Label3D", true, false):
			names += 1
		assert_eq(names, 0, "no Label3D")
		CityTestKit.free_build(build)
	assert_true(drawn >= 2, "both Napier Bridge boards are built (%d boards in their chunks)" % drawn)
	return true


func test_kathipara_boards_say_the_mapped_names_and_stand_off_the_road() -> bool:
	var kit := _kit()
	var centre := _cell_at(Vector2(-700, 8620))
	var seen := 0
	for dx in range(-2, 3):
		for dz in range(-2, 3):
			var cell := centre + Vector2i(dx, dz)
			var layout := kit.layouts.layout_for(cell)
			for b in BridgeBoards.for_square(layout, _square_of(cell), RoadNamesTa.shared()).boards:
				if not b.name_en.begins_with("Kathipara"):
					continue
				seen += 1
				assert_true(BridgeBoards.clear_of_roads(layout, b.position, b.normal, BridgeBoards.BOARD_WIDTH), "%s board and posts off every carriageway (%s)" % [b.name_en, b.position])
				assert_true(b.name_ta != "", "%s has its mapped Tamil name" % b.name_en)
	assert_true(seen >= 2, "Kathipara Interchange Flyover has boards (%d)" % seen)
	return true


## A synthetic bridge: approach roads on the ground both sides, the bridge 40 m long and 3 m up.
func _bridge_layout(name: String, length: float) -> CityLayout:
	var west := Road.new()
	west.id = 1
	west.kind = &"secondary"
	west.width = 9.0
	west.points = PackedVector2Array([Vector2(-200, 0), Vector2(0, 0)])
	var bridge := Road.new()
	bridge.id = 2
	bridge.kind = &"secondary"
	bridge.width = 9.0
	bridge.bridge = true
	bridge.layer = 1
	bridge.name = name
	bridge.points = PackedVector2Array([Vector2(0, 0), Vector2(length, 0)])
	var samples := PackedFloat32Array()
	for k in int(length / 5.0) + 1:
		samples.append(3.0)
	bridge.set_heights(samples, 5.0)
	var east := Road.new()
	east.id = 3
	east.kind = &"secondary"
	east.width = 9.0
	east.points = PackedVector2Array([Vector2(length, 0), Vector2(length + 200, 0)])
	# The approaches ramp down from the deck over 60 m (as the world build's ramps do).
	var ramp := PackedFloat32Array()
	for k in 41:
		ramp.append(maxf(0.0, 3.0 - k * 5.0 * 0.05))
	var down := ramp.duplicate()
	down.reverse()
	west.set_heights(down, 5.0)
	east.set_heights(ramp, 5.0)
	var net := RoadNetwork.new()
	net.roads = [west, bridge, east]
	return CityLayout.build(net, Rect2(-1000, -1000, 2000, 2000), 250.0)


func test_unnamed_bridges_get_no_board_and_named_ones_two() -> bool:
	var square := Rect2(-500, -500, 1000, 1000)
	var unnamed := BridgeBoards.for_square(_bridge_layout("", 40.0), square, null)
	assert_eq(unnamed.boards.size(), 0, "an unnamed bridge gets no board (never an invented name)")
	assert_eq(unnamed.stats.get("unnamed", 0), 2, "both ends counted as unnamed")
	var generic := BridgeBoards.for_square(_bridge_layout("Bridge", 40.0), square, null)
	assert_eq(generic.boards.size(), 0, "a bridge named only 'Bridge' gets no board")
	var culvert := BridgeBoards.for_square(_bridge_layout("Test Road", 12.0), square, null)
	assert_eq(culvert.boards.size(), 0, "a 12 m culvert carrying a named road gets no board")
	assert_eq(culvert.stats.get("named_short", 0), 2, "counted as named but short")
	var named := BridgeBoards.for_square(_bridge_layout("Test River Bridge", 40.0), square, null)
	assert_eq(named.boards.size(), 2, "a named two-way bridge gets a board at each end")
	for b in named.boards:
		assert_eq(b.name_en, "Test River Bridge", "exact mapped name")
		assert_eq(b.name_ta, "", "no Tamil when none is mapped")
		# The board stands where the approach reaches the ground (3 m at 1:20 is 54 m out at most).
		var out_from_bridge := -b.position.x if b.position.x < 0.0 else b.position.x - 40.0
		assert_true(out_from_bridge >= BridgeBoards.MIN_BACK and out_from_bridge <= 60.0, "at the foot of the ramp (%.1f m out)" % out_from_bridge)
		assert_true(absf(b.position.y) >= 4.5 + BridgeBoards.SIDE - 0.01, "beside the carriageway, not on it (%.2f)" % b.position.y)
		# Traffic keeps left: going east (+X) the left verge is north (-Z); going west, south (+Z).
		assert_true((b.travel.x > 0.0 and b.position.y < 0.0) or (b.travel.x < 0.0 and b.position.y > 0.0), "on the left verge")
		assert_true(b.normal.dot(-b.travel) > 0.9, "facing oncoming traffic")
	var long_named := BridgeBoards.for_square(_bridge_layout("Test Road", 40.0), square, null)
	assert_eq(long_named.boards.size(), 2, "a 40 m bridge carrying a named road gets that name")
	return true


func test_a_stored_public_name_gets_a_plate_with_that_exact_text() -> bool:
	var source := CityTestKit.regional()
	var kit := _kit()
	var table := SignCategories.shared()
	var t := source.tile_detail(Vector2i(3, 5))
	var wanted: DetailTile.SignSpot = null
	for s in t.signs:
		var key := str(table.get_item(s.category).get("key", ""))
		if (s.flags & DetailTile.SF_PUBLIC_NAME) != 0 and s.name_ta != "" and s.name_en != "" and key != "railway" and source.cells.has(t.cell_of(s.position)):
			wanted = s
			break
	assert_true(wanted != null, "a stored public place with both names in tile 3_5")
	if wanted == null:
		return true
	var cell := t.cell_of(wanted.position)
	var chunk := source.read_chunk(cell)
	ChunkBuilder.apply_detail(chunk, cell, t, null, table)
	var signs: Array[DetailTile.SignSpot] = []
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			signs.append_array(t.signs_in(cell + Vector2i(dx, dz)))
	var boxes := StreetFurniture.building_boxes(chunk.buildings)
	var none: Array[PackedVector2Array] = []
	var res := PlacePlates.for_square(signs, _square_of(cell), kit.layouts.layout_for(cell), chunk.buildings, boxes, none, table)
	var found: PlacePlates.Plate = null
	for p in res.plates:
		if p.name_en == wanted.name_en.strip_edges():
			found = p
	assert_true(found != null, "a plate for %s" % wanted.name_en)
	if found == null:
		return true
	assert_eq(found.name_ta, wanted.name_ta.strip_edges(), "the Tamil line is the stored name:ta, exactly")
	assert_true(found.position.distance_to(wanted.position) < 60.0, "at the place (%.1f m away)" % found.position.distance_to(wanted.position))
	assert_false(BridgeBoards.on_carriageway(kit.layouts.layout_for(cell), found.position, 0.3), "not on a carriageway")
	# The baked cell has white letters on the board colour.
	var boards := NameBoards.new()
	boards.add_plate(found)
	var mesh := boards.build(MeshBuilder.new())
	assert_true(mesh != null, "the plate's lettering mesh")
	var img := (mesh.surface_get_material(0) as StandardMaterial3D).albedo_texture.get_image()
	var white := 0
	for y in range(24, 104, 2):
		for x in range(30, 482, 2):
			var c := img.get_pixel(x, y)
			if c.r > 0.85 and c.g > 0.85 and c.b > 0.85:
				white += 1
	assert_true(white > 200, "lettering inked into the cell (%d white samples)" % white)
	return true


func test_shops_never_get_a_name_plate() -> bool:
	var table := SignCategories.shared()
	var shop := DetailTile.SignSpot.new()
	shop.category = table.id_of("bakery")
	shop.flags = DetailTile.SF_PUBLIC_NAME
	shop.name_en = "Some Bakery"
	shop.position = Vector2(10, 10)
	var signs: Array[DetailTile.SignSpot] = [shop]
	var none_b: Array[Building] = []
	var none_r: Array[Rect2] = []
	var none_w: Array[PackedVector2Array] = []
	var res := PlacePlates.for_square(signs, Rect2(-100, -100, 200, 200), _bridge_layout("", 40.0), none_b, none_r, none_w, table)
	assert_eq(res.plates.size(), 0, "a shop's name is never drawn (TD-18), even if it reached the data")
	var temple := DetailTile.SignSpot.new()
	temple.category = table.id_of("temple")
	temple.flags = DetailTile.SF_PUBLIC_NAME
	temple.name_en = "Test Temple"
	temple.position = Vector2(30, 1)
	var twin := DetailTile.SignSpot.new()
	twin.category = table.id_of("temple")
	twin.flags = DetailTile.SF_PUBLIC_NAME | 2
	twin.name_en = "Test Temple"
	twin.position = Vector2(50, 30)
	signs = [temple, twin]
	res = PlacePlates.for_square(signs, Rect2(-100, -100, 200, 200), _bridge_layout("", 40.0), none_b, none_r, none_w, table)
	assert_eq(res.plates.size(), 1, "the same name mapped twice close together is one plate")
	if res.plates.size() == 1:
		assert_false(BridgeBoards.on_carriageway(_bridge_layout("", 40.0), res.plates[0].position, 0.5), "a point mapped on the road is moved off it")
	return true


func test_every_stored_name_draws_with_the_board_font() -> bool:
	var source := CityTestKit.regional()
	var table := SignCategories.shared()
	var names := 0
	var tamil := 0
	var missing := 0
	var bad: PackedStringArray = []
	var chars: Dictionary[String, bool] = {}
	for tile: Vector2i in source.tiles:
		for s in source.tile_detail(tile).signs:
			if (s.flags & DetailTile.SF_PUBLIC_NAME) == 0 or not table.is_public(s.category):
				continue
			names += 1
			for text: String in [s.name_ta, s.name_en]:
				for ch: String in text:
					chars[ch] = true
			if s.name_ta != "":
				tamil += 1
	for name: String in RoadNamesTa.shared().by_name:
		if BridgeBoards.says_bridge(name):
			for text: String in [name, RoadNamesTa.shared().tamil_of(name)]:
				for ch: String in text:
					chars[ch] = true
	# One shaping run over every distinct character (a name per character would take minutes).
	var all := ""
	for ch: String in chars:
		if ch.unicode_at(0) > 32:
			all += ch + " "
	missing = NameBoardText.missing_glyphs(all)
	if missing > 0:
		for ch: String in chars:
			if ch.unicode_at(0) > 32 and NameBoardText.missing_glyphs(ch) > 0:
				bad.append("U+%04X" % ch.unicode_at(0))
	assert_true(names > 3000, "public names stored (%d)" % names)
	assert_true(tamil > 300, "of them with a Tamil name (%d)" % tamil)
	assert_eq(missing, 0, "every character of every stored name and bridge name has a glyph (%s)" % ", ".join(bad))
	assert_eq(NameBoardText.missing_glyphs(NAPIER_TA), 0, "Napier Bridge in Tamil draws")
	return true


func test_name_boards_cost_one_draw_call_and_no_label() -> bool:
	var kit := _kit()
	var boards := _boards_by_chunk(NAPIER, "Napier Bridge")
	assert_true(not boards.is_empty(), "Napier Bridge boards found")
	if boards.is_empty():
		return true
	var cell := _cell_at(boards[0].position)
	var with_boards := ChunkBuilder.build(kit, cell)
	kit.name_boards = false
	var without := ChunkBuilder.build(kit, cell)
	kit.name_boards = true
	assert_eq(with_boards.surfaces - without.surfaces, 1, "one more surface (draw call) for the chunk's boards")
	assert_true(int(with_boards.triangles.get("objects", 0)) > int(without.triangles.get("objects", 0)), "frames and posts join the objects mesh")
	var solids_with := 0
	var solids_without := 0
	for b in with_boards.bodies:
		solids_with += 1 if b.name.begins_with("DetailSolids") else 0
	for b in without.bodies:
		solids_without += 1 if b.name.begins_with("DetailSolids") else 0
	assert_true(solids_with >= solids_without and with_boards.street_obstacles.size() > without.street_obstacles.size(), "posts are solid and pedestrians avoid them")
	CityTestKit.free_build(with_boards)
	CityTestKit.free_build(without)
	return true
