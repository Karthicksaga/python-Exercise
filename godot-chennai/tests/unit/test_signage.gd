extends TestCase
## Street signage and bus stops (decisions G-930 to G-934): the invented catalogue and its words in
## both languages, no real brand, film star, politician or party anywhere, Tamil glyphs present in the
## font, the stop table (Tamil names and route numbers as OSM maps them), estimated stops on main roads
## with none mapped, and in real chunks: a shelter at a mapped stop with its Tamil name board, signs off
## every carriageway, and the draw-call and texture budget.

## Vadapalani Junction's stop (on a dense arterial).
const VADAPALANI := Vector2(204.49, 4016.44)
## Arumbakkam's stop: OSM maps `name:ta` there (world/transit/transit.json); the shelter stands at the kerb.
const ARUMBAKKAM := Vector2(173.0, 2594.9)
const ARUMBAKKAM_TA := "அரும்பாக்கம்"
## Words (lower case, whole words) that must never appear on a sign: real Chennai and Indian brands and
## businesses, media, parties, politicians and film stars (TD-18, AGENTS.md "Original content only").
const BANNED: PackedStringArray = [
	"saravana", "pothys", "nalli", "rmkv", "kumaran", "grt", "lalithaa", "thangamayil", "joyalukkas", "alukkas",
	"tanishq", "kalyan", "malabar", "aachi", "sakthi", "hatsun", "arun", "aavin", "ramraj", "poorvika", "sangeetha",
	"vasanth", "adyar ananda", "grand sweets", "ramco", "dalmia", "chettinad", "coromandel", "ultratech", "birla",
	"asian paints", "berger", "nerolac", "tata", "reliance", "jio", "airtel", "vodafone", "bsnl", "amul", "nestle",
	"coca", "pepsi", "bovonto", "kalimark", "idhayam", "cavinkare", "chik", "preethi", "butterfly", "prestige",
	"hawkins", "sun tv", "kalaignar", "thanthi", "dinamalar", "vikatan", "kumudam", "apollo", "kauvery", "miot",
	"fortis", "manipal", "aakash", "byju", "fiitjee", "chaitanya", "narayana", "casagrand", "olympia", "mtc",
	"dmk", "aiadmk", "admk", "bjp", "congress", "pmk", "mdmk", "vck", "tvk", "ntk", "naam tamilar", "amma",
	"rajinikanth", "rajini", "kamal", "vijay", "ajith", "suriya", "dhanush", "karunanidhi", "jayalalithaa", "mgr",
	"stalin", "periyar", "anna dmk", "vidiyal",
	"சரவணா", "போத்தீஸ்", "நல்லி", "ஆவின்", "அம்மா", "ஸ்டாலின்", "ரஜினி", "விஜய்", "கமல்", "அஜித்", "திமுக",
	"அதிமுக", "பாஜக", "காங்கிரஸ்", "ஜெயலலிதா", "கருணாநிதி", "எம்ஜிஆர்", "ஆச்சி", "சக்தி", "ஹட்சன்", "ராம்ராஜ்",
	"பூர்விகா", "வசந்த்", "தங்கமயில்", "லலிதா", "அப்பல்லோ", "விடியல்",
]


func _texts() -> Dictionary[String, String]:
	var out: Dictionary[String, String] = {}
	var cat := SignageCatalog.shared()
	for art in cat.arts:
		for key: String in [art.title_key(), art.slogan_key()]:
			if key != "":
				out[key + "@en"] = Tr.catalog("en").texts.get(key, "")
				out[key + "@ta"] = Tr.catalog("ta").texts.get(key, "")
	return out


func test_catalogue_has_every_word_in_both_languages() -> bool:
	var cat := SignageCatalog.shared()
	assert_eq(cat.error, "", "signage.json reads")
	assert_true(cat.brands.size() >= 12, "at least twelve invented brands (%d)" % cat.brands.size())
	assert_true(cat.psas.size() >= 5, "public service messages (%d)" % cat.psas.size())
	assert_true(cat.shops.size() >= 10, "shop names (%d)" % cat.shops.size())
	assert_true(cat.stop_header >= 0, "the bus-stop header")
	var ta := Tr.catalog("ta")
	for art in cat.arts:
		for key: String in [art.title_key(), art.slogan_key()]:
			if key == "":
				continue
			var en_text: String = Tr.catalog("en").texts.get(key, "")
			var ta_text: String = ta.texts.get(key, "")
			assert_true(en_text != "", "English text for %s" % key)
			assert_true(_has_tamil(ta_text), "Tamil text for %s (%s)" % [key, ta_text])
			assert_true(ta.status.get(key, "") != "", "a review status for %s" % key)
			assert_eq(NameBoardText.missing_glyphs(ta_text), 0, "every Tamil glyph of %s is in the board font" % key)
			assert_eq(NameBoardText.missing_glyphs(en_text), 0, "every English glyph of %s is in the board font" % key)
	# The reverse (test_i18n treats signage.brand/psa/shop keys as data-driven): no signage key in
	# the catalogs that no catalogue entry uses.
	# Two words the code puts on boards itself: the bus-stop header and the word for a flyover on the
	# direction boards (G-1905); both must be drawable in the board font.
	var used: Dictionary[String, bool] = {"signage.stop.header": true, "signage.flyover": true}
	for lang: String in ["en", "ta"]:
		var word: String = Tr.catalog(lang).texts.get("signage.flyover", "")
		assert_true(word != "", "%s text for signage.flyover" % lang)
		assert_eq(NameBoardText.missing_glyphs(word), 0, "every glyph of signage.flyover (%s) is in the board font" % lang)
	for art in cat.arts:
		used[art.title_key()] = true
		used[art.slogan_key()] = true
	for key: String in Tr.catalog("en").texts:
		if key.begins_with("signage."):
			assert_true(used.has(key), "%s belongs to an entry of signage.json" % key)
	return true


static func _has_tamil(s: String) -> bool:
	for i in s.length():
		var c := s.unicode_at(i)
		if c >= 0x0B80 and c <= 0x0BFF:
			return true
	return false


func test_no_real_brand_party_or_person_on_any_sign() -> bool:
	var texts := _texts()
	texts["signage.json"] = FileAccess.get_file_as_string(SignageCatalog.PATH)
	var hits: Array[String] = []
	for key in texts:
		var words := " " + _normal(texts[key]) + " "
		for banned in BANNED:
			if words.contains(" " + banned + " "):
				hits.append("%s: %s" % [key, banned])
	assert_eq(hits.size(), 0, "no banned word on a sign (%s)" % ", ".join(hits))
	assert_true(texts.size() > 60, "the check read every text (%d)" % texts.size())
	return true


## Lower case, every non-letter a space (Tamil letters and signs kept).
static func _normal(s: String) -> String:
	var out := ""
	for i in s.length():
		var c := s.unicode_at(i)
		var letter := (c >= 0x61 and c <= 0x7A) or (c >= 0x41 and c <= 0x5A) or (c >= 0x0B80 and c <= 0x0BFF)
		out += s[i].to_lower() if letter else " "
	return out


func test_stop_table_names_and_routes_as_mapped() -> bool:
	var doc := {"stops": [["a", 0.0, 0.0, "Alpha", "ஆல்ஃபா", "", 0], ["b", 10.0, 0.0, "Alpha", "", "", 2], ["c", 500.0, 0.0, "", "", "", 1], ["d", 900.0, 0.0, "Station", "", "", 3]],
		"routes": [{"ref": "21G", "stops": [0, 2]}, {"ref": "M70", "stops": [1]}, {"ref": "", "stops": [0]}]}
	var t := BusStopTable.from_doc(doc)
	var e := t.lookup(Vector2(2.0, 1.0))
	assert_true(e != null and e.name_ta == "ஆல்ஃபா", "the nearest stop's Tamil name")
	assert_eq(t.routes_near(Vector2(2.0, 0.0)), PackedStringArray(["21G", "M70"]), "route numbers of both sides' mapped stops, each once")
	assert_true(t.lookup(Vector2(900.0, 0.0), 10.0) == null, "a railway station is not a bus stop")
	var known: Array[Place] = []
	var pole := Place.new()
	pole.position = Vector2(1.0, 0.0)
	known.append(pole)
	var extra := t.places_in(Rect2(-100, -100, 1200, 200), known)
	assert_eq(extra.size(), 1, "only the platform far from the mapped pole is added (the stop position 9 m away is the same stop)")
	return true


## A straight primary road 3 km long, two-way, 16 m wide, and a residential road beside it.
func _strip_layout(stops: Array[Place]) -> CityLayout:
	var net := RoadNetwork.new()
	var main := Road.new()
	main.id = 1
	main.kind = &"primary"
	main.width = 16.0
	main.name = "Test Salai"
	for i in 31:
		main.points.append(Vector2(-1500.0 + i * 100.0, 0.0))
	net.roads.append(main)
	var lane := Road.new()
	lane.id = 2
	lane.kind = &"residential"
	lane.width = 6.0
	lane.points = PackedVector2Array([Vector2(-1500.0, 300.0), Vector2(1500.0, 300.0)])
	net.roads.append(lane)
	return CityLayout.build(net, Rect2(-5000, -5000, 10000, 10000), 250.0, stops, [], [], null, true)


func test_estimated_stops_fill_long_main_roads_only() -> bool:
	var none: Array[Place] = []
	var layout := _strip_layout(none)
	var all: Array[StreetFurniture.Shelter] = []
	for list: Array in layout.shelters.values():
		for s: StreetFurniture.Shelter in list:
			all.append(s)
	assert_true(all.size() >= 6, "a 3 km arterial with no mapped stop gets estimated pairs (%d)" % all.size())
	for s in all:
		assert_true(s.estimated, "every one is marked estimated")
		assert_eq(s.name, "", "an estimated stop has no invented name")
		assert_true(absf(s.position.y) < 15.0, "on the primary road, not the residential one (%s)" % s.position)
		for c in StreetFurniture.shelter_corners(s):
			assert_false(layout.on_carriageway(c, 0.0), "the shelter stands off the carriageway (%s)" % c)
	# One mapped stop in the middle: nothing estimated within the gap around it.
	var stop := Place.new()
	stop.position = Vector2(10.0, 12.0)
	stop.name = "Middle"
	var stops: Array[Place] = [stop]
	var with_stop := _strip_layout(stops)
	for list: Array in with_stop.shelters.values():
		for s: StreetFurniture.Shelter in list:
			if s.estimated:
				assert_true(s.position.distance_to(stop.position) >= StreetFurniture.ESTIMATED_GAP - 1.0, "no estimated stop next to a mapped one (%s)" % s.position)
	return true


func _cell_at(p: Vector2) -> Vector2i:
	var source := CityTestKit.regional()
	return Vector2i(((p - source.get_grid_origin()) / source.get_chunk_size()).floor())


func test_mapped_stop_gets_shelter_pole_and_tamil_name_board() -> bool:
	var kit := CityTestKit.regional_kit()
	var build := ChunkBuilder.build(kit, _cell_at(ARUMBAKKAM))
	assert_eq(build.error, "", "chunk builds")
	var near_shelter := false
	for s in build.furniture.shelters:
		near_shelter = near_shelter or s.position.distance_to(ARUMBAKKAM) < 35.0
	assert_true(near_shelter, "a shelter at Arumbakkam's mapped stop")
	assert_true(build.signage != null, "the chunk planned its signage")
	var board_ta := false
	if build.signage != null:
		for b in build.signage.boards:
			if b.kind == &"stop" and b.text_ta == ARUMBAKKAM_TA and b.text_en == "Arumbakkam":
				board_ta = true
	assert_true(board_ta, "the stop board carries OSM's Tamil name %s over the English" % ARUMBAKKAM_TA)
	assert_eq(int(build.detail.get("stop_pole", 0)), build.furniture.shelters.size(), "a stop pole at every shelter")
	assert_eq(build.view.find_children("*", "Label3D", true, false).size(), 0, "no Label3D")
	CityTestKit.free_build(build)
	return true


## Chunks of central Chennai with mapped stops on arterials: Vadapalani, Guindy, DPI, Nandanam.
const DENSE: Array[Vector2] = [VADAPALANI, Vector2(-25.69, 8592.16), Vector2(4697.83, 1945.25), Vector2(3483.57, 5883.59)]


func test_signs_stand_off_the_carriageways_and_keep_the_budget() -> bool:
	var kit := CityTestKit.regional_kit()
	var kinds: Dictionary[StringName, int] = {}
	for p in DENSE:
		var cell := _cell_at(p)
		kit.signage = false
		var before := ChunkBuilder.build(kit, cell)
		kit.signage = true
		var after := ChunkBuilder.build(kit, cell)
		assert_eq(after.error, "", "chunk %s builds" % cell)
		assert_true(after.surfaces - before.surfaces <= 1, "signage costs at most one draw call in chunk %s (%d -> %d)" % [cell, before.surfaces, after.surfaces])
		assert_true(int(after.triangles.get("signage", 0)) <= 400, "signage faces stay small in chunk %s (%d triangles)" % [cell, after.triangles.get("signage", 0)])
		assert_true(int(after.detail.get("sign_text_texels", 0)) <= 512 * 1024, "the chunk's lettering image stays under 512 x 1024 (%d texels)" % after.detail.get("sign_text_texels", 0))
		var layout := kit.layouts.layout_for(cell)
		for b in after.signage.boards:
			kinds[b.kind] = kinds.get(b.kind, 0) + 1
			if b.mount == &"posts" or b.mount == &"blade":
				assert_false(layout.on_carriageway(b.at, 0.0), "%s at %s stands off the carriageway" % [b.kind, b.at])
			if b.mount == &"cantilever":
				assert_false(layout.on_carriageway(b.post, 0.0), "the gantry's post at %s stands off the carriageway" % b.post)
			# Not inside a building (G-934): whatever stands on the ground.
			if b.mount in [&"posts", &"flex", &"panel", &"blade", &"kiosk"]:
				assert_false(StreetFurniture.in_building(after.chunk.buildings, StreetFurniture.building_boxes(after.chunk.buildings), b.at, 0.0), "%s at %s stands outside every building" % [b.kind, b.at])
			if b.mount == &"flex":
				assert_false(layout.on_carriageway(b.at, 0.0), "flex banner at %s stands off the carriageway" % b.at)
			# No hoarding's body overlaps a building outline (G-2402).
			if b.kind == &"hoarding" and b.mount == &"posts":
				var across := Vector2(b.normal.y, -b.normal.x)
				var rect := PackedVector2Array([b.at - across * b.width / 2.0, b.at + across * b.width / 2.0, b.at + across * b.width / 2.0 - b.normal * 0.5, b.at - across * b.width / 2.0 - b.normal * 0.5])
				for bld in after.chunk.buildings:
					assert_true(Geometry2D.intersect_polygons(rect, bld.outline).is_empty(), "hoarding at %s does not overlap a building" % b.at)
			# Hoardings and flex banners face their road.
			if b.kind == &"hoarding" or b.kind == &"flex":
				var hit := layout.nearest_road_point(b.at)
				assert_true(b.normal.dot((hit["point"] as Vector2) - b.at) > 0.0, "%s at %s faces the road" % [b.kind, b.at])
			# A kiosk hangs on a lamp pole, a pillar board on a pier: never on nothing.
			if b.kind == &"kiosk":
				var on_pole := false
				for pole in after.furniture.poles:
					on_pole = on_pole or pole.position.distance_to(b.at) < 0.01
				assert_true(on_pole, "kiosk at %s is on a lamp pole" % b.at)
				assert_true(b.bottom >= 3.5, "kiosk clears a bus")
			if b.kind == &"pillar":
				assert_true(b.base == 0.0 and b.bottom + b.height < 6.0, "pillar board at %s stands low on its pier" % b.at)
			if b.art >= 0:
				assert_true(b.art < SignageCatalog.shared().arts.size(), "a real atlas cell")
			else:
				assert_true(b.text_en != "" or b.text_ta != "", "a text board has words")
		for node in after.view.find_children("*", "MeshInstance3D", true, false):
			var mi := node as MeshInstance3D
			if mi.name == "Signs":
				assert_eq(String(mi.get_parent().name), "Near", "%s is part of the near layer only" % mi.name)
		CityTestKit.free_build(before)
		CityTestKit.free_build(after)
	for k: StringName in [&"stop", &"street", &"hoarding", &"stop_side", &"kiosk"]:
		assert_true(kinds.get(k, 0) > 0, "dense chunks hold %s signs (%s)" % [k, kinds])
	return true


## Chunks along Anna Salai (the owner's playtest found stretches with no boards, G-934): each has at
## least one big board (hoarding, flex banner, rooftop board or gantry), and together they carry
## pole kiosks, shop boards and Tamil lettering.
const ANNA_SALAI: Array[Vector2i] = [Vector2i(131, 243), Vector2i(120, 257), Vector2i(135, 240), Vector2i(143, 233), Vector2i(127, 252), Vector2i(139, 237)]


func test_main_road_chunks_all_carry_big_boards() -> bool:
	var kit := CityTestKit.regional_kit()
	var kinds: Dictionary[StringName, int] = {}
	var tamil := 0
	for cell in ANNA_SALAI:
		var build := ChunkBuilder.build(kit, cell)
		assert_eq(build.error, "", "chunk %s builds" % cell)
		var big := 0
		for b in build.signage.boards:
			kinds[b.kind] = kinds.get(b.kind, 0) + 1
			if b.kind in [&"hoarding", &"flex", &"rooftop", &"gantry", &"road_name", &"flyover"]:
				big += 1
		tamil += int(build.detail.get("sign_tamil", 0))
		assert_true(big >= 1, "chunk %s on Anna Salai has a big board (%d)" % [cell, big])
		CityTestKit.free_build(build)
	for k: StringName in [&"hoarding", &"shop", &"kiosk", &"flex"]:
		assert_true(kinds.get(k, 0) > 0, "Anna Salai chunks hold %s boards (%s)" % [k, kinds])
	assert_true(tamil > 0, "Tamil lettering on Anna Salai")
	return true


func test_atlas_paints_every_cell() -> bool:
	var atlas := SignageAtlas.shared()
	assert_true(atlas.material != null, "the atlas has its material")
	assert_eq(atlas.image_size.x, SignageAtlas.CELL_W * SignageAtlas.COLUMNS, "two cells a row")
	assert_true(atlas.bytes() <= 6 * 1024 * 1024, "the shared atlas stays under 6 MB with mipmaps (%d)" % atlas.bytes())
	assert_eq(atlas.texture.get_format(), Image.FORMAT_RGB565, "16 bits a texel")
	# The painter, cell by cell, into an image the test can read (the GPU copy is not readable headless).
	var cat := SignageCatalog.shared()
	var img := Image.create_empty(SignageAtlas.CELL_W, SignageAtlas.CELL_H, false, Image.FORMAT_RGBA8)
	var cell := Rect2i(0, 0, SignageAtlas.CELL_W, SignageAtlas.CELL_H)
	for art in cat.arts:
		var slogan := art.slogan_key()
		SignPainter.paint_art(img, cell, art, Tr.raw(art.title_key(), "ta"), Tr.raw(art.title_key(), "en"), Tr.raw(slogan, "ta") if slogan != "" else "", Tr.raw(slogan, "en") if slogan != "" else "")
		var inked := 0
		for y in range(6, cell.size.y - 6, 3):
			for x in range(6, cell.size.x - 6, 3):
				if absf(img.get_pixel(x, y).get_luminance() - art.bg.get_luminance()) > 0.25:
					inked += 1
		assert_true(inked > 60, "art %s has lettering or marks on its board (%d samples)" % [art.id, inked])
	# A gantry with both arrows and a street sign in Tamil and English.
	var small := Image.create_empty(256, 64, false, Image.FORMAT_RGBA8)
	SignPainter.paint_text(small, Rect2i(0, 0, 256, 64), &"street", "அண்ணா சாலை", "Anna Salai", 0)
	var white := 0
	for y in range(4, 60, 2):
		for x in range(4, 252, 2):
			white += 1 if small.get_pixel(x, y).get_luminance() > 0.8 else 0
	assert_true(white > 80, "the street sign's letters are drawn (%d white samples)" % white)
	return true
