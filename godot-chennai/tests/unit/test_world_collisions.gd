extends TestCase
## Nothing newly placed stands in something else (owner, 11 Dec 2026). A fast set of cells round the
## start, the landmarks and the busy junctions, through the chunk build's own plan; the whole map is
## `tests/tools/world_collision_audit.gd --mode=plan` (the same checks, `WorldAudit`). And the two
## baked files the plan relies on must match what they were baked from.

const WorldAudit := preload("res://tests/support/world_audit.gd")
## World points checked: the start, Central, T. Nagar, Guindy, Marina, Velachery, Tambaram, Koyambedu,
## George Town, Adyar.
const SPOTS: Array[Vector2] = [Vector2(40, 60), Vector2(7100, 200), Vector2(2600, 4700), Vector2(-930, 8980), Vector2(7190, 4500), Vector2(900, 11700), Vector2(-9900, 17000), Vector2(-540, 2040), Vector2(8200, -900), Vector2(4295, 9918), Vector2(5600, 800), Vector2(266, -16)]
## What stays, by type, with why.
const ALLOWED: Dictionary[String, int] = {}


func test_nothing_in_the_busy_places_stands_in_something_else() -> bool:
	var audit: WorldAudit = WorldAudit.new(CityTestKit.regional())
	for at in SPOTS:
		audit.check_cell(audit.source.cell_at(at))
	assert_true(audit.buildings_checked > 300, "%d buildings looked at" % audit.buildings_checked)
	for type: String in audit.counts:
		var bad: PackedStringArray = []
		for f in audit.faults:
			if f["type"] == type:
				bad.append("%s in %s at (%s, %s): %s" % [f["a"], f["b"], f["x"], f["z"], f["m"]])
		assert_true(audit.counts[type] <= int(ALLOWED.get(type, 0)), "%s: %d\n  %s" % [type, audit.counts[type], "\n  ".join(bad.slice(0, 8))])
	return true


func test_the_placed_things_grounds_are_the_baked_ones() -> bool:
	var now: Array[PackedVector2Array] = (load("res://tools/places/site_pads.gd") as GDScript).call(&"collect")
	var baked := Clearway.read_site_pads(Clearway.PLACED_PADS_PATH)
	assert_eq(baked.size(), now.size(), "run tools/places/bake_site_pads.gd")
	for i in mini(baked.size(), now.size()):
		if baked[i][0].distance_to(now[i][0]) > 0.2 or baked[i][2].distance_to(now[i][2]) > 0.2:
			assert_true(false, "pad %d moved to %s: run tools/places/bake_site_pads.gd" % [i, now[i][0]])
			break
	return true


## The invisible wall on a river's banks ends under a low bridge (11 Dec 2026: it stood up through
## Porur Bridge's 1.2 m deck and stopped every car on it).
func test_the_river_banks_do_not_stand_up_through_a_bridge() -> bool:
	var source := CityTestKit.regional()
	var layouts := CityLayouts.create(source)
	var at := Vector2(-6632, 5844)
	var cell := source.cell_at(at)
	var size := source.get_chunk_size()
	var square := Rect2(source.get_grid_origin() + Vector2(cell) * size, Vector2(size, size))
	var layout := layouts.layout_for(cell)
	var water := WaterMeshes.new()
	water.origin = square.get_center()
	water.polygons = WaterMeshes.gather(source.read_chunk(cell).areas, layout.water_in(cell), square)
	var decks := DeckMeshes.new()
	decks.origin = square.get_center()
	decks.layout = layout
	water.build(square, decks, layout)
	assert_true(water.bund_pieces > 20, "%d pieces of bank" % water.bund_pieces)
	var looked := 0
	for piece in decks.faces:
		for v in piece:
			var p := Vector2(v.x, v.z) + decks.origin
			var bad := [false]
			var seen := [0]
			layout.segments_near(p, 20.0, func(ri: int, i: int) -> bool:
				var road := layout.roads[ri]
				if not road.is_raised() or road.tunnel:
					return false
				var a := road.points[i]
				var q := Geometry2D.get_closest_point_to_segment(p, a, road.points[i + 1])
				var h := road.height_at(i, a.distance_to(q) / maxf(a.distance_to(road.points[i + 1]), 0.01))
				if h > 0.6 and q.distance_to(p) < road.width / 2.0 - 0.3:
					seen[0] += 1
					bad[0] = bad[0] or v.y > h
				return false)
			looked += int(seen[0])
			assert_false(bool(bad[0]), "the bank stands %.1f m up through a bridge at %s" % [v.y, p])
	assert_true(looked > 8, "%d corners under a bridge" % looked)
	return true


## No thick trunk stands half in a wall or a handcart.
func test_a_trunk_half_in_a_wall_is_left_out() -> bool:
	var b := Building.new()
	b.outline = PackedVector2Array([Vector2(0, 0), Vector2(10, 0), Vector2(10, 10), Vector2(0, 10)])
	b.height = 8.0
	var spots: Array[TreeSpot] = []
	for x: float in [-0.05, -3.0]:
		var t := TreeSpot.new()
		t.position = Vector2(x, 5.0)
		spots.append(t)
	var kept := ChunkBuilder.trunks_clear(spots, [b], StreetFurniture.building_boxes([b]), [])
	assert_eq(kept.size(), 1, "the trunk in the wall goes")
	assert_eq(kept[0].position.x, -3.0, "the one out of the wall stays")
	return true


## A covered road under a deck has the deck for its roof: its walls stop under the slab (12 Dec
## 2026: at the airport the arrivals road's cover walls stood 5.6 m tall along the departures deck
## at 5 m and stopped every car on it). Looked at over the carriageway 1 m in from its edges (a
## parapet stands at the edge, mitred at a bend); a step up to 0.3 m (a sloping deck's joints) is
## one a wheel climbs.
func test_nothing_stands_up_through_the_airport_departures_deck() -> bool:
	var source := CityTestKit.regional()
	var layouts := CityLayouts.create(source)
	var looked: Array[int] = [0]
	for cell: Vector2i in [Vector2i(91, 275), Vector2i(92, 275), Vector2i(92, 276), Vector2i(93, 275)]:
		var layout := layouts.layout_for(cell)
		var decks := DeckMeshes.new()
		decks.origin = ChunkBuilder.centre_of(source, cell)
		decks.layout = layout
		for span: CityLayout.RoadSpan in layout.spans_in(cell):
			decks.add_span(span)
		for piece in decks.faces:
			for v in piece:
				var p := Vector2(v.x, v.z) + decks.origin
				var bad := [""]
				layout.segments_near(p, 20.0, func(ri: int, i: int) -> bool:
					var road := layout.roads[ri]
					if not road.is_raised() or road.tunnel or road.kind == &"footway":
						return false
					var a := road.points[i]
					var q := Geometry2D.get_closest_point_to_segment(p, a, road.points[i + 1])
					var h := road.height_at(i, a.distance_to(q) / maxf(a.distance_to(road.points[i + 1]), 0.01))
					if h >= 2.5 and q.distance_to(p) < road.width / 2.0 - 1.0:
						looked[0] += 1
						# The deck's own surface there: where it meets another deck it follows it (a fork
						# leans across the overlap, `DeckMeshes.edge_height`).
						var top := DeckMeshes.edge_height(layout, road, p, h, q.distance_to(p)).x
						if v.y > top + 0.3 and v.y < top + 2.0:
							bad[0] = "%.2f m up at %s on %s (deck %.2f m)" % [v.y, p, road.name, top]
					return bad[0] != "")
				assert_eq(bad[0], "", "a collider stands up through a deck")
	assert_true(looked[0] > 20, "%d collider corners on the decks" % looked[0])
	return true
