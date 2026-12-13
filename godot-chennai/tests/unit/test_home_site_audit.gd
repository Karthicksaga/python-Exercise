extends TestCase
## Every home for sale as the city draws it (G-2480; owner, 11 Dec 2026: "the building is present in
## the middle of the road"): measured on the footprints the chunk build draws, not the raw OSM
## outline. No footprint in a carriageway, the door on the drawn wall facing the road, the standing
## spot on open ground (not a carriageway, not inside a building, clear of walls), the walk to the
## door free, the FOR SALE board and the doorstep off the road, and never a building-pack model of
## another shape in its place. Also the content's own Home (GO INSIDE) stands by the road, not on it.

var source: RegionalWorldSource
var layouts: CityLayouts
var kit: ChunkBuilder.Kit
var data: HomeData


func before_each() -> void:
	source = RegionalWorldSource.new()
	source.open_index()
	source.open_roads()
	layouts = CityLayouts.create(source)
	kit = HomeSiteAudit.tool_kit(source, layouts)
	data = HomeData.load_all()


func test_every_listed_home_passes_the_audit() -> bool:
	assert_true(data.listings.listings.size() >= 11, "the listings are read")
	for l in data.listings.listings:
		var a := HomeSiteAudit.audit(l, kit)
		print("  ", a.row())
		assert_true(a.resolved, "%s resolves on the drawn city" % l.id)
		assert_true(a.drawn, "%s: its building is drawn" % l.id)
		assert_true(a.drawn_into_road <= HomeSiteAudit.ROAD_TOLERANCE, "%s: the drawn footprint is out of the carriageway (%.2f m in)" % [l.id, a.drawn_into_road])
		assert_true(a.raw_into_road <= HomeSiteAudit.ROAD_TOLERANCE, "%s: the OSM footprint is out of the carriageway (%.2f m in)" % [l.id, a.raw_into_road])
		assert_true(a.door_off_wall <= 0.25, "%s: the door is on the drawn wall (%.2f m)" % [l.id, a.door_off_wall])
		assert_false(a.stand_on_road, "%s: the standing spot is not on a carriageway" % l.id)
		assert_false(a.stand_in_own, "%s: the standing spot is outside the home" % l.id)
		assert_false(a.stand_in_building, "%s: the standing spot is not inside another building" % l.id)
		assert_true(a.stand_clear >= HomeSiteAudit.STAND_CLEAR, "%s: the spot is clear of other walls (%.2f m)" % [l.id, a.stand_clear])
		assert_false(a.path_blocked, "%s: the walk to the door is free" % l.id)
		assert_false(a.board_on_road, "%s: the board and doorstep are off the road" % l.id)
		assert_false(a.board_in_building, "%s: the board and doorstep are not inside a building" % l.id)
		assert_true(a.faces_road, "%s: the door faces the road (%.1f m)" % [l.id, a.road_distance])
		assert_false(a.pack_model, "%s: drawn from its own footprint, not a pack model" % l.id)
		assert_true(a.problems().is_empty(), "%s: no problems (%s)" % [l.id, "; ".join(a.problems())])
	return true


func test_the_audit_sees_a_door_on_the_road() -> bool:
	# The building of the old velachery-1 listing: its wall is on the carriageway's edge, so the
	# kerb spot fell inside the home and the doorstep on the road. The audit must catch that (and the
	# site code no longer offers it).
	var l := HomeListing.new()
	l.id = "old-velachery-1"
	l.osm = 354740475
	l.at = Vector2(1226.1, 11994.7)
	kit.own_footprint[l.osm] = true
	assert_true(HomeSite.resolve(l, source, layouts, kit) == null, "a home whose standing spot falls inside it is not offered")
	assert_true(HomeSite.resolve(l, source, layouts) == null, "not on the raw outline either")
	var a := HomeSiteAudit.audit(l, kit)
	assert_false(a.problems().is_empty(), "the audit reports it (%s)" % "; ".join(a.problems()))
	# A listing whose building the city does not draw is reported too.
	var ghost := HomeListing.new()
	ghost.id = "ghost"
	ghost.osm = 99999999
	ghost.at = l.at
	assert_false(HomeSiteAudit.audit(ghost, kit).problems().is_empty(), "a missing building is a problem")
	return true


func test_the_city_keeps_listed_homes_own_footprint() -> bool:
	var ids := HomeListings.osm_ids()
	# The listings and, since G-2500, the starting home.
	assert_eq(ids.size(), data.listings.listings.size() + 1, "one id per listing and the starting home")
	if kit.building_pack == null:
		return true
	var mapped := 0
	for id: int in ids:
		if kit.building_pack.asset_index_for(id) >= 0:
			mapped += 1
	# The pack maps most of them (all eleven before G-2480): the kit's list is what keeps them.
	print("  listed homes the pack would replace: %d of %d" % [mapped, ids.size()])
	for id: int in ids:
		assert_true(kit.own_footprint.has(id), "OSM %d keeps its footprint" % id)
	return true


func test_the_content_home_is_by_the_road_not_on_it() -> bool:
	var content := GameContent.load_file()
	var home: Dictionary = {}
	for p in content.places:
		if str(p["kind"]) == "home":
			home = p
	assert_false(home.is_empty(), "the content has a Home")
	var at := Vector2(float(home["x"]), float(home["z"]))
	var layout := layouts.layout_for(source.cell_at(at))
	assert_false(layout.on_carriageway(at, 0.3), "the Home's entrance is not on a carriageway")
	var nearest := INF
	var inside := false
	for cell in source.chunks_near(at, 60.0):
		for b in ChunkBuilder.drawn_buildings(kit, cell):
			if Geometry2D.is_point_in_polygon(at, b.outline):
				inside = true
			nearest = minf(nearest, HomeSiteAudit.ring_distance(at, b.outline))
	print("  content Home at %s: nearest drawn wall %.1f m, road %.1f m" % [at, nearest, float(layout.nearest_road_point(at)["distance"])])
	assert_false(inside, "the entrance is not inside a building")
	assert_true(nearest <= 6.0, "a building stands by the entrance (%.1f m)" % nearest)
	return true


## The family home the game starts in (G-2500) is a home you walk into: its door and standing spot
## pass the same audit as every home for sale, and the door is at the content's GO INSIDE spot, so
## the button and the door are one place.
func test_the_starting_home_passes_the_audit_at_its_go_inside_spot() -> bool:
	var st := data.listings.starter
	assert_true(st != null, "the data has a starting home")
	var a := HomeSiteAudit.audit(st, kit)
	print("  ", a.row())
	assert_true(a.resolved and a.drawn, "it resolves on the drawn city")
	assert_true(a.problems().is_empty(), "no problems (%s)" % "; ".join(a.problems()))
	assert_true(a.stand_clear >= HomeSiteAudit.STAND_CLEAR, "the spot is clear of other walls (%.2f m)" % a.stand_clear)
	var s := HomeSite.resolve(st, source, layouts, kit)
	var place := Vector2(float(GameContent.load_file().place("home")["x"]), float(GameContent.load_file().place("home")["z"]))
	print("  GO INSIDE at %s, door %s, stand %s: %.2f m" % [place, s.door, s.stand, s.stand.distance_to(place)])
	# GO INSIDE shows within the place's radius + 1 m (MissionSession.place_near): the standing spot
	# must be inside that, so the player who sees the button is at the door.
	assert_true(s.stand.distance_to(place) <= 3.0, "the standing spot is at the GO INSIDE ring (%.2f m)" % s.stand.distance_to(place))
	assert_true(s.door.distance_to(place) <= 4.0, "and the door beside it (%.2f m)" % s.door.distance_to(place))
	return true
