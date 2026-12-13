extends TestCase
## The starting home and the furnishings (G-2500…G-2502): the family home owned from the start and
## its save migration, the catalogue's new pieces (both languages, prices, footprints, live parts),
## the furnishings a home starts with (valid under the editor's own rules, no overlaps), the clock's
## hands against the game clock, moving a piece, and gifts that pay nothing back.

const SAVE := "user://test-home-furnishing.json"
const NEW_PIECES: Array[String] = ["alarm", "almirah", "mirror", "petti", "curtain", "easychair", "radio", "poojaframes", "doormat", "broom"]
## What the owner asked a home to have (12 Dec 2026), each as a catalogue id.
const ASKED: Dictionary = {"wall clock": "clock", "table or alarm clock": "alarm", "calendar": "calendar",
	"pooja shelf": "pooja", "kuthuvilakku": "brass", "pooja frames": "poojaframes", "TV": "tvunit",
	"ceiling fan": "fan", "tube light": "tube", "bulb": "pend", "almirah": "almirah", "cot": "cot", "mat": "mat",
	"counter and stove": "counter", "vessels": "vessels", "water pot": "kudam", "water filter": "filter",
	"mirror": "mirror", "shoe rack": "shoe", "bookshelf": "shelf", "photo frames": "frames", "curtain": "curtain",
	"tulsi": "tulsi", "doormat": "doormat", "newspaper": "easychair", "radio": "radio"}

var data: HomeData


func before_each() -> void:
	data = HomeData.load_all()


func _has_tamil(s: String) -> bool:
	for i in s.length():
		var c := s.unicode_at(i)
		if c >= 0x0B80 and c <= 0x0BFF:
			return true
	return false


func _editor_for(type_id: String, items: Array[PlacedProp]) -> HomeEditor:
	return HomeEditor.make(HomeRoom.make(data.homes.type_of(type_id), 0), data.props, data.prices, items)


# --- The catalogue ---------------------------------------------------------------------------

func test_the_catalogue_has_what_a_home_needs() -> bool:
	assert_eq(data.props.props.size(), 57, "47 props and ten new pieces")
	for what: String in ASKED:
		assert_true(data.props.has_prop(str(ASKED[what])), "%s is in the catalogue (%s)" % [what, ASKED[what]])
	for id in NEW_PIECES:
		var p := data.props.get_prop(id)
		assert_true(p != null, "%s exists" % id)
		if p == null:
			continue
		assert_true(p.en != "" and _has_tamil(p.ta), "%s has both names (%s / %s)" % [id, p.en, p.ta])
		assert_true(data.prices.props.has(id) and data.prices.prop(id) >= data.prices.minimum, "%s has a price (%d)" % [id, data.prices.prop(id)])
		assert_true(data.prices.prop(id) <= 500, "%s is on the catalogue's scale (%d)" % [id, data.prices.prop(id)])
		# The footprint fits every home type's room, and a wall piece fits every wall.
		for t in data.homes.types:
			var room := HomeRoom.make(t, 0)
			if p.kind == PropDef.WALL:
				assert_true(p.w <= mini(room.width, room.depth), "%s fits a wall of the %s" % [id, t.id])
			else:
				assert_true(p.w <= room.width and p.d <= room.depth, "%s fits the %s" % [id, t.id])
	assert_true(data.props.get_prop("doormat").walkable, "a doormat is walked over")
	return true


func test_live_parts_are_declared() -> bool:
	var clock := data.props.get_prop("clock")
	assert_true(clock.has_clock() and clock.kind == PropDef.WALL, "the wall clock has live hands")
	assert_true(data.props.get_prop("alarm").has_clock(), "and the alarm clock")
	assert_true(data.props.get_prop("calendar").has_calendar(), "the calendar shows the date")
	assert_true(data.props.get_prop("tvunit").has_screen(), "the TV has a screen")
	# The hands fit inside the face: the reach is less than the face's radius.
	assert_true(clock.clock_reach < 0.27, "the minute hand stays on the face (%.2f)" % clock.clock_reach)
	for p in data.props.props:
		if p.has_clock() or p.has_calendar() or p.has_screen():
			print("  live: %s" % p.id)
	return true


func test_the_new_pieces_are_small_models_standing_on_the_floor() -> bool:
	var ids: Array[String] = NEW_PIECES.duplicate()
	ids.append_array(["clock", "calendar", "tvunit", "counter"])
	for id in ids:
		var def := data.props.get_prop(id)
		var parts := PropMesh.build(def)
		var solid: MeshBuilder = parts["solid"]
		var tris := solid.triangle_count() + (parts["glow"] as MeshBuilder).triangle_count()
		assert_true(tris > 0 and tris < 700, "%s is a small model (%d triangles)" % [id, tris])
		var low := INF
		var high := -INF
		for v in solid.positions:
			low = minf(low, v.y)
			high = maxf(high, v.y)
		if def.kind == PropDef.FLOOR:
			assert_near(low, 0.0, 0.02, "%s stands on the floor, not floating or sunk (lowest %.3f)" % [id, low])
			assert_true(high <= HomeRoom.HEIGHT - 0.3, "%s is under the fan (%.2f)" % [id, high])
		else:
			# Wall pieces hang at FurnitureMesh.WALL_HEIGHT: nothing below the floor or above the ceiling.
			assert_true(low + FurnitureMesh.WALL_HEIGHT > 0.3 and high + FurnitureMesh.WALL_HEIGHT < HomeRoom.HEIGHT, "%s hangs inside the wall (%.2f to %.2f)" % [id, low + FurnitureMesh.WALL_HEIGHT, high + FurnitureMesh.WALL_HEIGHT])
	return true


func test_no_deity_images_and_no_brands_in_the_new_pieces() -> bool:
	for id in NEW_PIECES:
		var def := data.props.get_prop(id)
		for part in def.parts:
			assert_true(str(part["t"]) in ["box", "cyl", "sph", "cone", "tor"], "%s: plain geometry" % id)
		for word: String in ["god", "idol", "deity", "statue", "photo of", "godrej", "philips", "sony", "bajaj", "prestige", "usha"]:
			assert_false(def.en.to_lower().contains(word), "%s names no deity or brand (%s)" % [id, word])
	return true


# --- The furnishings -------------------------------------------------------------------------

func _check_furnishing(name: String, type_id: String) -> void:
	var pieces := data.homes.furnishing(name)
	var items: Array[PlacedProp] = []
	var e := _editor_for(type_id, items)
	for p in pieces:
		var problem := e.fit_problem(p)
		assert_eq(problem, &"", "%s in a %s: %s at (%d, %d) %s fits" % [name, type_id, p.k, p.x, p.z, p.wall])
		items.append(p)
		e.rebuild()
	var fresh: Array[PlacedProp] = []
	assert_eq(_editor_for(type_id, fresh).furnish(pieces), pieces.size(), "%s in a %s: furnish puts every piece in" % [name, type_id])
	# Nothing overlaps: every occupancy key is taken once.
	var keys: Dictionary[String, String] = {}
	for it in items:
		for k in e.keys_of(it):
			assert_false(keys.has(k), "%s: %s and %s share %s" % [name, it.k, keys.get(k, ""), k])
			keys[k] = it.k
	# The way in and round the room stays open: the door's cells reach the middle of the room.
	var door := e.room.door_cells()[0]
	var reached := 0
	var open := 0
	for x in e.room.width:
		for z in e.room.depth:
			if not e.walkable(Vector2i(x, z)):
				continue
			open += 1
			if not e.path(Vector2(float(door.x) + 0.5, float(door.y) + 0.5), Vector2(float(x) + 0.5, float(z) + 0.5)).is_empty():
				reached += 1
	assert_eq(reached, open, "%s in a %s: every free cell can be walked to from the door (%d of %d)" % [name, type_id, reached, open])


func test_the_furnishings_are_valid_under_the_editor_rules() -> bool:
	assert_true(data.homes.furnishing("starter").size() >= 20, "the starting home is furnished (%d pieces)" % data.homes.furnishing("starter").size())
	assert_eq(data.homes.furnishing("move_in").size(), 3, "a bought home gets a light, a clock and a calendar")
	_check_furnishing("starter", data.listings.starter.type_id)
	for t in data.homes.types:
		_check_furnishing("move_in", t.id)
	for p in data.homes.furnishing("move_in"):
		assert_eq(data.props.get_prop(p.k).kind, PropDef.WALL, "the move-in pieces leave the floor free (%s)" % p.k)
	var have: Dictionary[String, bool] = {}
	for p in data.homes.furnishing("starter"):
		have[p.k] = true
	for id: String in ["cot", "clock", "fan", "tube", "pooja", "kudam", "mat", "calendar", "brass", "doormat"]:
		assert_true(have.has(id), "the starting home has a %s" % id)
	return true


func test_a_doormat_may_lie_in_the_doorway_but_nothing_else() -> bool:
	var items: Array[PlacedProp] = []
	var e := _editor_for("flat", items)
	var door := e.room.door_cells()[0]
	assert_eq(e.place("chair", door, 999).code, &"doorway", "a chair is refused")
	assert_true(e.place("doormat", door, 999).ok, "a doormat lies there")
	assert_true(e.walkable(door), "and the doorway is still walkable")
	return true


func test_gifts_pay_nothing_back_and_bought_pieces_half() -> bool:
	var items: Array[PlacedProp] = []
	var e := _editor_for("flat", items)
	assert_eq(e.furnish(data.homes.furnishing("move_in")), 3, "three pieces furnished")
	assert_eq(e.refund_all(), 0, "nothing to get back for gifts")
	var sofa := e.place("sofa", Vector2i(2, 2), 999)
	assert_eq(e.refund_all(), data.prices.refund("sofa"), "only the sofa refunds")
	assert_eq(e.remove(items[0]).delta, 0, "removing a gift pays nothing")
	assert_eq(e.remove(sofa.item).delta, data.prices.refund("sofa"), "removing the sofa pays half")
	assert_eq(e.clear().delta, 0, "clearing gifts pays nothing")
	return true


func test_a_piece_moves_for_free_and_keeps_its_turn() -> bool:
	var items: Array[PlacedProp] = []
	var e := _editor_for("terrace", items)
	var sofa := e.place("sofa", Vector2i(2, 2), 999).item
	e.rotate(sofa)
	var r := e.move(sofa, Vector2i(5, 3))
	assert_true(r.ok, "moved")
	assert_eq(r.delta, 0, "free")
	assert_eq([sofa.x, sofa.z, sofa.r], [5, 2, 1], "centred on the tapped cell, still turned")
	assert_true(e.item_at(Vector2i(5, 3)) == sofa and e.item_at(Vector2i(2, 2)) == null, "the cells follow it")
	var chair := e.place("chair", Vector2i(0, 0), 999).item
	assert_eq(e.move(chair, Vector2i(5, 3)).code, &"taken", "not onto another piece")
	assert_eq(e.move(chair, e.room.door_cells()[0]).code, &"doorway", "not into the doorway")
	var clock := e.place("clock", Vector2i(2, 0), 999).item
	assert_true(e.move(clock, Vector2i(0, 4)).ok, "a wall piece moves to the nearer wall")
	assert_eq([clock.wall, clock.z], ["l", 4], "the left wall now")
	assert_eq(e.move(null, Vector2i(1, 1)).code, &"nothing", "nothing selected")
	return true


# --- The clock -------------------------------------------------------------------------------

func test_the_hands_follow_the_game_clock() -> bool:
	assert_vec_near(Vector2(ClockHands.angles(0.0)), Vector2(0.0, 0.0), 1e-5, "midnight: both at twelve")
	var three := ClockHands.angles(15.0)
	assert_near(three.x, TAU / 4.0, 1e-5, "15:00: the hour hand at three")
	assert_near(three.y, 0.0, 1e-5, "and the minute hand at twelve")
	var half := ClockHands.angles(9.5)
	assert_near(half.y, PI, 1e-5, "09:30: the minute hand at six")
	assert_near(half.x, TAU * 9.5 / 12.0, 1e-5, "the hour hand half way from nine to ten")
	# It ticks: the minute hand moves only on whole minutes.
	assert_eq(ClockHands.minute_of(10.0 + 20.0 / 60.0 + 0.004), ClockHands.minute_of(10.0 + 20.0 / 60.0), "the same minute a few seconds on")
	assert_near(ClockHands.angles(10.0 + 20.9 / 60.0).y, TAU * 20.0 / 60.0, 1e-5, "10:20 and most of a minute: still at twenty")
	assert_eq(ClockHands.minute_of(23.999), 1439, "the last minute of the day")
	# The built geometry points where the angles say: at 15:00 the minute hand's tip is straight up
	# from the centre and the hour hand's to the right (a clock on the back wall faces the room).
	var b := MeshBuilder.new()
	ClockHands.add(b, Transform3D.IDENTITY, Vector3.ZERO, 0.24, 15.0)
	var up := -INF
	var right := -INF
	for v in b.positions:
		up = maxf(up, v.y)
		right = maxf(right, v.x)
	assert_near(up, 0.24, 0.02, "the minute hand reaches up to the twelve")
	assert_near(right, 0.24 * ClockHands.HOUR_LENGTH, 0.02, "the hour hand reaches right to the three")
	return true


# --- The starting home and the save --------------------------------------------------------------

func test_the_starting_home_is_listed_but_not_for_sale() -> bool:
	var st := data.listings.starter
	assert_true(st != null, "the data has a starting home")
	assert_eq(st.id, "home", "it is the content's Home place")
	assert_true(st.starter and st.door_near.is_finite(), "with its GO INSIDE spot")
	assert_false(data.listings.listings.has(st), "not among the homes for sale")
	assert_true(data.listings.get_listing("home") == st, "found by its id")
	assert_true(HomeListings.osm_ids().has(st.osm), "its building keeps its own footprint")
	var content := GameContent.load_file()
	var place := content.place("home")
	assert_eq(str(place.get("kind", "")), "home", "the content's place of that id is the Home")
	assert_true(Vector2(float(place["x"]), float(place["z"])).distance_to(st.door_near) < 0.01, "the door is slid to its entrance")
	return true


func test_a_new_game_owns_the_furnished_starting_home() -> bool:
	var s := HomeState.from_save(null, data)
	assert_true(s.owns("home"), "owned from the start")
	var h := s.get_home("home")
	assert_eq(h.type_id, "old", "an old house with a thinnai")
	assert_true(h.kolam, "with the kolam at the door")
	assert_eq(h.items.size(), data.homes.furnishing("starter").size(), "every starter piece is in")
	assert_true(h.items.all(func(it: PlacedProp) -> bool: return it.gift), "all of them gifts")
	assert_eq(s.migrated_from, 0, "nothing was migrated")
	s.get_home("home").items.clear()
	s.reset(data)
	assert_eq(s.get_home("home").items.size(), data.homes.furnishing("starter").size(), "NEW GAME gives it back furnished")
	return true


func test_an_old_save_is_migrated_explicitly() -> bool:
	# A version 1 section as the game wrote it before G-2500: a bought home with two pieces.
	var v1 := {"version": 1, "current": "mylapore-1", "owned": {"mylapore-1": {"type": "old", "extensions": 1, "wall": "#f3c9d0", "kolam": false,
		"items": [{"k": "sofa", "x": 1, "z": 1, "r": 0}, {"k": "tube", "x": 2, "z": 0, "r": 0, "wall": "b"}]}}}
	DirAccess.remove_absolute(SAVE)
	var store := SaveStore.new(SAVE)
	store.set_section(HomeState.SAVE_KEY, v1)
	assert_eq(store.write(), OK, "an old save on disk")
	var s := HomeState.from_save(SaveStore.new(SAVE).read().section(HomeState.SAVE_KEY), data)
	assert_eq(s.migrated_from, 1, "migrated from version 1")
	assert_false(s.too_new, "not read-only")
	assert_eq(s.dropped, 0, "nothing dropped")
	assert_eq(s.current, "mylapore-1", "the current home is kept")
	var bought := s.get_home("mylapore-1")
	assert_eq([bought.extensions, bought.wall, bought.items.size()], [1, "#f3c9d0", 2], "the bought home exactly as it was (no move-in pieces added)")
	assert_false(bought.items[0].gift, "its pieces were bought")
	assert_true(s.owns("home"), "the starting home is added")
	assert_eq(s.get_home("home").items.size(), data.homes.furnishing("starter").size(), "furnished")
	var out := s.to_save()
	assert_eq(int(out["version"]), 2, "written back as version 2")
	DirAccess.remove_absolute(SAVE)
	return true


func test_a_new_save_round_trips() -> bool:
	DirAccess.remove_absolute(SAVE)
	var s := HomeState.from_save(null, data)
	var e := s.editor("home", data)
	var clock: PlacedProp = null
	for it in e.items:
		if it.k == "clock":
			clock = it
	assert_true(e.move(clock, Vector2i(1, 0)).ok, "the clock moved")
	e.remove(e.items[0])
	assert_true(e.place("radio", Vector2i(0, 0), 99999).ok, "a radio bought")
	s.set_wall("home", "#c9e0e6")
	s.current = "home"
	var store := SaveStore.new(SAVE)
	store.set_section(HomeState.SAVE_KEY, s.to_save())
	assert_eq(store.write(), OK, "saved")
	var back := HomeState.from_save(SaveStore.new(SAVE).read().section(HomeState.SAVE_KEY), data)
	assert_eq(back.migrated_from, 0, "a version 2 save needs no migration")
	assert_eq(back.dropped, 0, "nothing dropped")
	assert_eq(back.current, "home", "current")
	var h := back.get_home("home")
	var before := s.get_home("home")
	assert_eq(h.items.size(), before.items.size(), "the same pieces")
	for i in h.items.size():
		assert_eq(h.items[i].to_dict(), before.items[i].to_dict(), "piece %d is the same (%s)" % [i, h.items[i].k])
	assert_eq(h.wall, "#c9e0e6", "the wall colour")
	assert_true(h.kolam, "and the kolam")
	DirAccess.remove_absolute(SAVE)
	return true
