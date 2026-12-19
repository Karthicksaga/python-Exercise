extends TestCase
## Culture and life, the logic (G-480…G-489): the data is consistent with the landmark specs and the
## catalogs, the peace zones' rules, the heritage journal and its save section, the temple visit's
## steps, and swimming (G-484, G-2450…G-2453): every drawn water is swimming water (sea, rivers,
## canals, streams, ponds and lakes), no rope line at sea, only the world's edge; out of energy the
## swimmer struggles, can still be saved near the shore, and drowns.

const SAVE := "user://test-culture.json"

var _data: CultureData = null


func before_each() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	_data = CultureData.load_file()
	Tr.set_mode(Tr.Mode.ENGLISH)


func _remove(path: String) -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


# --- the data ---------------------------------------------------------------------------

func test_data_loads_with_stops_zones_temple_and_swim_rules() -> bool:
	assert_eq(_data.error, "", "culture.json reads")
	assert_true(_data.stops.size() >= 8, "at least eight places in the journal (%d)" % _data.stops.size())
	assert_true(_data.temple != null and _data.swim != null and _data.zones.size() >= 1, "temple, swim rules and a zone")
	var seen: Dictionary[String, bool] = {}
	for s in _data.stops:
		assert_false(seen.has(s.id), "%s once" % s.id)
		seen[s.id] = true
		assert_true(s.radius >= 20.0 and s.radius <= 200.0, "%s radius %.0f is a walk, not a district" % [s.id, s.radius])
		assert_true(s.source != "", "%s names where its position comes from" % s.id)
	return true


func test_every_stop_is_where_the_landmark_spec_says_and_named_like_it() -> bool:
	var specs: Dictionary[String, LandmarkSpec] = {}
	for sp in LandmarkSpec.load_all():
		specs[sp.id] = sp
	var world := JSON.parse_string(FileAccess.get_file_as_string("res://world/world.json")) as Dictionary
	var world_marks: Dictionary[String, Dictionary] = {}
	for l: Dictionary in world.get("landmarks", []):
		world_marks[str(l["id"])] = l
	var en := Tr.catalog("en")
	var ta := Tr.catalog("ta")
	for s in _data.stops:
		for key: String in [s.name_key(), s.line_key()]:
			assert_true(en.texts.has(key) and ta.texts.has(key), "%s is in both catalogs" % key)
		assert_true(Tr.catalog("ta").texts.get(s.name_key(), "") != "", "%s has Tamil" % s.name_key())
		if s.landmark == "":
			continue
		if specs.has(s.landmark):
			var sp := specs[s.landmark]
			assert_vec_near(s.position, sp.origin, 6.0, "%s: the stop is at the landmark's origin" % s.id)
			assert_eq(en.texts[s.name_key()], sp.name_en, "%s: English name is the landmark's" % s.id)
			assert_eq(ta.texts[s.name_key()], sp.name_ta, "%s: Tamil name is the landmark's" % s.id)
		else:
			assert_true(world_marks.has(s.landmark), "%s: landmark %s is in a spec or in world.json" % [s.id, s.landmark])
			var l: Dictionary = world_marks.get(s.landmark, {})
			assert_vec_near(s.position, Vector2(float(l.get("x", 0.0)), float(l.get("z", 0.0))), 6.0, "%s: at the world landmark" % s.id)
			assert_eq(en.texts[s.name_key()], str(l.get("name", "")), "%s: English name is the world landmark's" % s.id)
	return true


func test_no_stop_text_names_a_business_or_a_child() -> bool:
	# Original content: places and public buildings only (AGENTS.md); no brand words in the lines.
	var banned: PackedStringArray = ["Inc", "Ltd", "Pvt", "Coffee", "Mall", "Hotel", "child", "kid", "boy", "girl"]
	for s in _data.stops:
		for key: String in [s.name_key(), s.line_key()]:
			var text: String = Tr.catalog("en").texts.get(key, "")
			for word in banned:
				assert_false(text.contains(word), "%s does not say %s" % [key, word])
	return true


func test_zone_and_temple_places_agree() -> bool:
	var zone := _data.zone(_data.temple.zone)
	assert_true(zone != null, "the temple's zone exists")
	var stop := _data.stop(zone.stop)
	assert_true(stop != null and stop.activity == &"temple_visit", "the zone belongs to the temple stop")
	assert_vec_near(zone.centre, stop.position, 2.0, "the zone is centred on the temple")
	for place: Vector2 in [_data.temple.stand, _data.temple.lamp, _data.temple.circle_centre]:
		assert_true(place.distance_to(zone.centre) < zone.radius, "%s is inside the zone" % place)
	assert_true(_data.temple.stand.distance_to(zone.centre) > zone.walk_radius * 0.6, "the sandal stand is out at the forecourt, not in the sanctum")
	assert_true(_data.temple.circle_max < zone.walk_radius, "the walk round stays inside the walk radius")
	var t := _data.temple
	assert_true(t.threshold > t.circle_max and t.threshold < zone.walk_radius, "the threshold rings the walk round, inside the grounds")
	assert_true(t.lamp.distance_to(t.circle_centre) < t.threshold, "the lamp is inside the threshold")
	assert_true(t.stand.distance_to(t.circle_centre) - t.stand_reach > t.threshold, "the stand is outside it, with its reach")
	# The rules a place of worship has: nothing violent, no police heat, no crash show, no horn, no vehicles, walking pace.
	for rule: String in ["violence", "wanted", "crash_effects", "horn", "boarding", "take_over", "run", "swim"]:
		assert_true(zone.rules.has(rule) and zone.rules[rule] == false, "the temple forbids %s" % rule)
	return true


# --- the peace zones --------------------------------------------------------------------

func test_peace_zone_rules_apply_inside_only() -> bool:
	var p := PeaceZones.from_data(_data)
	var z := _data.zones[0]
	var inside := z.centre + Vector2(10.0, 0.0)
	var outside := z.centre + Vector2(z.radius + 5.0, 0.0)
	assert_true(p.inside(inside) and not p.inside(outside), "inside and outside")
	for rule: String in ["violence", "wanted", "crash_effects", "horn", "take_over", "swim", "run"]:
		assert_false(p.allows(rule, inside), "%s is not allowed inside" % rule)
		assert_true(p.allows(rule, outside), "%s is allowed outside" % rule)
	# Vehicles are kept out of the forecourt (walk radius), not the whole zone.
	var rim := z.centre + Vector2((z.walk_radius + z.radius) * 0.5, 0.0)
	assert_true(p.inside(rim), "the rim is in the zone")
	assert_true(p.allows("boarding", rim), "a vehicle may still be entered at the zone's rim")
	assert_false(p.allows("boarding", z.centre + Vector2(z.walk_radius - 5.0, 0.0)), "not in the forecourt")
	assert_true(p.allows("unknown_rule", inside), "a rule nobody listed is allowed")
	assert_true(p.depth(inside) > 0.0 and p.depth(outside) < 0.0, "depth is positive inside")
	return true


# --- the journal and the save -----------------------------------------------------------

func test_journal_fills_in_order_counts_visits_and_saves() -> bool:
	var j := HeritageJournal.new()
	var added: Array[String] = []
	j.visited.connect(func(id: String) -> void: added.append(id))
	assert_true(j.visit("ripon-building"), "first visit is new")
	assert_false(j.visit("ripon-building"), "the second is not")
	assert_true(j.visit("marina-beach"), "another place")
	assert_eq(added, ["ripon-building", "marina-beach"] as Array[String], "the signal fires once per new place")
	assert_eq(j.visits("ripon-building"), 2, "visits are counted")
	assert_true(j.complete("kapaleeshwarar-temple"), "a visit done also writes the place")
	assert_false(j.complete("kapaleeshwarar-temple"), "only once")
	assert_eq(j.order(), ["ripon-building", "marina-beach", "kapaleeshwarar-temple"] as Array[String], "the order visited")
	assert_eq(j.save(SAVE), OK, "writes")
	var back := HeritageJournal.load_from(SaveStore.new(SAVE).read())
	assert_eq(back.order(), j.order(), "the order survives")
	assert_true(back.is_done("kapaleeshwarar-temple") and not back.is_done("ripon-building"), "done survives")
	assert_eq(back.visits("ripon-building"), 2, "counts survive")
	assert_eq(HeritageJournal.load_from(SaveStore.new("user://no-such-save.json").read()).count(), 0, "no save: an empty journal")
	_remove(SAVE)
	return true


func test_the_journal_has_its_own_section_and_the_mission_save_keeps_it() -> bool:
	var j := HeritageJournal.new()
	j.visit("chennai-central")
	j.save(SAVE)
	# The mission session opened the file before the journal wrote to it; its save must not lose the section.
	var older := SaveStore.new(SAVE)
	older.data = {SaveStore.PROGRESS: {"completed": [], "money": 5}}
	assert_eq(older.write(), OK, "the older store writes")
	var again := SaveStore.new(SAVE).read()
	assert_true(again.section(SaveStore.HERITAGE) is Dictionary, "the heritage section is still in the file")
	assert_eq(HeritageJournal.load_from(again).order(), ["chennai-central"] as Array[String], "with its place")
	assert_eq(again.progress()["money"], 5.0, "and the stage progress was written")
	# A settings section saved meanwhile also stays (the sound switch, the controls).
	var s := SaveStore.new(SAVE).read()
	s.set_section("cow-sound-v1", "off")
	s.write()
	var stale := SaveStore.new(SAVE)
	stale.data = {SaveStore.PROGRESS: {"completed": ["a"], "money": 7}}
	stale.write()
	assert_eq(str(SaveStore.new(SAVE).read().section("cow-sound-v1")), "off", "a setting saved in between survives a progress write")
	# NEW GAME clears the progress sections (they are the store's own), not the journal's.
	var fresh := SaveStore.new(SAVE).read()
	fresh.data = {}
	fresh.write()
	var cleared := SaveStore.new(SAVE).read()
	assert_true(cleared.progress().is_empty(), "NEW GAME's empty store clears the stage progress")
	_remove(SAVE)
	return true


# --- the temple visit -------------------------------------------------------------------

func _visit() -> TempleVisit:
	return TempleVisit.make(_data.temple, _data.zone(_data.temple.zone))


func _ring(v: TempleVisit, radius: float, from_angle: float, sweep: float, steps: int) -> void:
	var c := _data.temple.circle_centre
	for i in steps + 1:
		var a := from_angle + sweep * float(i) / steps
		v.update(c + Vector2(cos(a), sin(a)) * radius, true)


func test_temple_visit_goes_stand_lamp_walk_round_in_that_order() -> bool:
	var v := _visit()
	var events: Array[StringName] = []
	v.event.connect(func(what: StringName, _n: int) -> void: events.append(what))
	var zone := v.zone
	var out := zone.centre + Vector2(zone.radius + 20.0, 0.0)
	v.update(out, true)
	assert_true(events.is_empty() and not v.inside, "outside: nothing")
	v.update(_data.temple.stand, true)
	assert_true(v.inside, "entering the forecourt")
	assert_eq(events, [&"entered"] as Array[StringName], "and it says so")
	assert_false(v.light_lamp(_data.temple.lamp), "no lamp with the sandals on")
	assert_false(v.leave_shoes(zone.centre), "the sandals are left at the stand only")
	assert_true(v.leave_shoes(_data.temple.stand + Vector2(1.0, 0.0)), "sandals off at the stand")
	assert_false(v.leave_shoes(_data.temple.stand), "not twice")
	v.update(_data.temple.lamp, true)
	assert_false(v.light_lamp(_data.temple.stand), "the lamp is lit at the lamp")
	assert_true(v.light_lamp(_data.temple.lamp), "lamp lit")
	# A walk round: clockwise (east, south, west, north on the map), all the way.
	var r := (_data.temple.circle_min + _data.temple.circle_max) * 0.5
	_ring(v, r, 0.0, TAU * 0.95, 240)
	assert_true(v.done, "the walk round counts")
	assert_eq(events, [&"entered", &"shoes_off", &"lamp", &"quarter", &"quarter", &"quarter", &"complete"] as Array[StringName], "the whole visit in order")
	return true


## G-1916: slippers off before the temple proper. A walk across the threshold with them on is held
## at the line (once said); with them on the stand it goes in; a jump inside is not held.
func test_the_threshold_holds_a_visitor_with_slippers_on() -> bool:
	var v := _visit()
	var events: Array[StringName] = []
	v.event.connect(func(what: StringName, _n: int) -> void: events.append(what))
	var c := _data.temple.circle_centre
	var start := _data.temple.stand
	var dir := (c - start).normalized()
	var p := start
	var closest := INF
	for i in 200:
		p = v.hold(p + dir * 0.5, true)
		v.update(p, true)
		closest = minf(closest, p.distance_to(c))
	assert_true(closest >= _data.temple.threshold, "never past the line with slippers on (%.2f)" % closest)
	assert_eq(events.count(&"held"), 1, "said once")
	# Back to the stand, slippers off, the same walk goes in.
	p = start
	v.update(p, true)
	v.hold(p, true)
	assert_true(v.leave_shoes(p), "slippers on the stand")
	for i in 400:
		if p.distance_to(c) <= 5.0:
			break
		p = v.hold(p + dir * 0.5, true)
		v.update(p, true)
	assert_true(v.past_threshold(p), "barefoot, inside")
	# A jump (teleport) inside with slippers on is not held.
	var w := _visit()
	w.hold(start, true)
	w.update(start, true)
	var inside := c + Vector2(_data.temple.circle_min + 2.0, 0.0)
	assert_eq(w.hold(inside, true), inside, "a jump inside stays where it lands")
	# In a vehicle the threshold does nothing (vehicles stay outside the grounds anyway).
	var u := _visit()
	var edge := c - dir * (_data.temple.threshold + 0.3)
	u.hold(edge, false)
	assert_eq(u.hold(edge + dir * 0.5, false), edge + dir * 0.5, "not on foot: not held")
	return true


func test_walking_the_wrong_way_or_not_at_all_does_not_count() -> bool:
	var v := _visit()
	v.update(_data.temple.stand, true)
	v.leave_shoes(_data.temple.stand)
	v.light_lamp(_data.temple.lamp)
	var r := (_data.temple.circle_min + _data.temple.circle_max) * 0.5
	_ring(v, r, 0.0, -TAU * 1.5, 360)
	assert_false(v.done, "anticlockwise never completes")
	assert_eq(v.swept, 0.0, "and never counts below nothing")
	# Outside the ring (too close to the centre, too far) does not count either.
	_ring(v, _data.temple.circle_min * 0.4, 0.0, TAU * 1.2, 300)
	_ring(v, _data.temple.circle_max * 1.2, 0.0, TAU * 1.2, 300)
	assert_false(v.done, "only inside the ring")
	# A jump (teleport) round the circle is not a walk.
	var c := _data.temple.circle_centre
	for k in 8:
		var a := TAU * float(k) / 4.0
		v.update(c + Vector2(cos(a), sin(a)) * r, true)
	assert_false(v.done, "jumping is not walking")
	return true


func test_leaving_puts_the_sandals_back_and_a_vehicle_is_outside() -> bool:
	var v := _visit()
	var events: Array[StringName] = []
	v.event.connect(func(what: StringName, _n: int) -> void: events.append(what))
	v.update(_data.temple.stand, true)
	v.leave_shoes(_data.temple.stand)
	v.light_lamp(_data.temple.lamp) if v.near_lamp(_data.temple.lamp) else null
	v.update(_data.temple.stand, false)
	assert_true(not v.inside and not v.shoes_off, "in a vehicle counts as outside: sandals back on")
	assert_true(events.has(&"shoes_on") and events.has(&"left"), "and it says so")
	v.reset()
	assert_true(not v.lamp_lit and not v.done and v.swept == 0.0, "NEW GAME starts over")
	return true


# --- swimming ---------------------------------------------------------------------------

## A straight coast along x = 0 (land to the west, sea to the east) and, on the land, a river 12 m wide along x = -300.
func _water() -> SwimWater:
	var sea := WorldSea.new()
	sea.coast = PackedVector2Array([Vector2(0, -3000), Vector2(0, 3000)])
	sea.outline = PackedVector2Array([Vector2(0, -3000), Vector2(0, 3000), Vector2(6000, 3000), Vector2(6000, -3000)])
	var river := WorldWaterway.new()
	river.id = 1
	river.kind = &"river"
	river.width = 12.0
	river.points = PackedVector2Array([Vector2(-300, -1000), Vector2(-300, 1000)])
	var drain := WorldWaterway.new()
	drain.id = 2
	drain.kind = &"drain"
	drain.width = 3.0
	drain.points = PackedVector2Array([Vector2(-500, -1000), Vector2(-500, 1000)])
	var tunnel := WorldWaterway.new()
	tunnel.id = 3
	tunnel.kind = &"river"
	tunnel.width = 12.0
	tunnel.tunnel = true
	tunnel.points = PackedVector2Array([Vector2(-900, -1000), Vector2(-900, 1000)])
	# A stream 6 m wide (drawn by the map; swimmable since G-2450).
	var stream := WorldWaterway.new()
	stream.id = 4
	stream.kind = &"stream"
	stream.width = 6.0
	stream.points = PackedVector2Array([Vector2(-700, -1000), Vector2(-700, 1000)])
	var all: Array[WorldWaterway] = [river, drain, tunnel, stream]
	return SwimWater.make(_data.swim, sea, func(_p: Vector2, _r: float) -> Array[WorldWaterway]: return all)


func test_water_samples_say_depth_shore_and_way_in() -> bool:
	var w := _water()
	var land := w.sample(Vector2(-3.0, 40.0))
	assert_true(land != null and land.kind == &"sea", "the sea is the water by the beach")
	assert_near(land.depth, -3.0, 0.01, "3 m on land")
	assert_vec_near(land.inward, Vector2(1, 0), 0.01, "the way in is east")
	assert_vec_near(land.shore, Vector2(0, 40), 0.01, "the shore point")
	var wet := w.sample(Vector2(12.0, 40.0))
	assert_near(wet.depth, 12.0, 0.01, "12 m out")
	assert_vec_near(wet.inward, Vector2(1, 0), 0.01, "the way in is away from the shore")
	var river := w.sample(Vector2(-297.0, 0.0))
	assert_eq(river.kind, &"river", "the river")
	assert_near(river.depth, 3.0, 0.01, "3 m from the bank (6 m half width, 3 m off the centre)")
	assert_true(w.sample(Vector2(-500.0, 0.0)) == null, "a drain is not swimming water")
	var stream := w.sample(Vector2(-701.0, 0.0))
	assert_true(stream != null and stream.kind == &"stream" and stream.depth > 1.9, "a 6 m stream is (G-2450)")
	assert_true(w.sample(Vector2(-900.0, 0.0)) == null, "nor is a covered river, far from the sea")
	assert_true(w.sample(Vector2(-150.0, 0.0)) == null, "water further than the reach is none")
	return true


## A copy of the game's rules with stamina that lasts `seconds`.
func _rules(seconds: float = 75.0) -> CultureData.Swim:
	var r := CultureData.load_file().swim
	r.stamina_seconds = seconds
	return r


func test_the_sea_has_no_rope_line_only_the_world_edge() -> bool:
	var w := _water()
	w.rules = _rules(100000.0)
	w.bounds = Rect2(-6000.0, -3000.0, 12000.0, 6000.0)
	var s := SwimState.make(w.rules, w)
	assert_true(s.entry(Vector2(-3.0, 0.0)) != null, "in reach of the sea from the beach")
	assert_true(s.entry(Vector2(-30.0, 0.0)) == null, "not from 30 m up the beach")
	var start := s.begin(Vector2(-3.0, 0.0))
	assert_vec_near(start, Vector2(1.0, 0.0), 0.01, "starts 1 m into the water")
	assert_true(s.swimming, "swimming")
	var at := start
	for i in 60 * 200:
		at = s.move(at, Vector2(1.0, 0.0), 1.0 / 60.0)
	assert_true(s.swimming, "still swimming")
	assert_true(at.x > 300.0, "far past the old 30 m rope line (%.1f m)" % at.x)
	assert_false(s.at_rope(at), "no rope line")
	assert_false(s.can_leave(at), "no GET OUT 300 m out: swim back")
	# Out past the coast window (no shore known): still water, still swimming.
	var far := w.sample(Vector2(2000.0, 0.0))
	assert_true(far != null and far.in_water() and not far.has_shore(), "far out at sea is water with no shore at hand")
	# The world's edge holds the swimmer 60 m inside the bounds.
	at = Vector2(5900.0, 0.0)
	for i in 60 * 60:
		at = s.move(at, Vector2(1.0, 0.0), 1.0 / 60.0)
	assert_true(s.swimming, "still swimming at the edge")
	assert_near(at.x, 6000.0 - w.rules.edge_margin, 0.01, "held at the edge of the map")
	assert_true(s.at_edge(at), "the edge is what holds it")
	return true


## A square pond 40 m a side west of x = -1000, split by a chunk square's edge at x = -1000 into
## two pieces (the cut is not a shore), a tiny puddle and a wetland.
func _pond() -> SwimWater:
	var w := _water()
	var pond := WorldArea.new()
	pond.id = 7
	pond.kind = &"water"
	pond.outline = PackedVector2Array([Vector2(-1020, -20), Vector2(-980, -20), Vector2(-980, 20), Vector2(-1020, 20)])
	var puddle := WorldArea.new()
	puddle.id = 8
	puddle.kind = &"water"
	puddle.outline = PackedVector2Array([Vector2(-1200, 0), Vector2(-1196, 0), Vector2(-1196, 4), Vector2(-1200, 4)])
	var marsh := WorldArea.new()
	marsh.id = 9
	marsh.kind = &"wetland"
	marsh.outline = PackedVector2Array([Vector2(-1400, 0), Vector2(-1300, 0), Vector2(-1300, 100), Vector2(-1400, 100)])
	var areas: Array[WorldArea] = [pond, puddle, marsh]
	var west := SwimWater.patches_of(areas, Rect2(-1250.0, -125.0, 250.0, 250.0), _data.swim)
	var east := SwimWater.patches_of(areas, Rect2(-1000.0, -125.0, 250.0, 250.0), _data.swim)
	var all: Array = []
	all.append_array(west)
	all.append_array(east)
	w.areas = func(_p: Vector2, _r: float) -> Array: return all
	return w


func test_water_areas_are_swimming_water_with_their_edge_as_the_shore() -> bool:
	var w := _pond()
	var inside := w.sample(Vector2(-1001.0, 0.0))
	assert_true(inside != null and inside.kind == &"water", "the pond is swimming water")
	assert_near(inside.depth, 19.0, 0.01, "19 m from its north and south edges, not 1 m from the chunk cut")
	assert_near(inside.surface, -0.75, 0.001, "at the drawn water's level")
	var near := w.sample(Vector2(-983.0, 5.0))
	assert_near(near.depth, 3.0, 0.01, "3 m from the east edge")
	assert_vec_near(near.inward, Vector2(-1, 0), 0.01, "the way in is west")
	var land := w.sample(Vector2(-977.0, 5.0))
	assert_near(land.depth, -3.0, 0.01, "3 m on land")
	assert_vec_near(land.shore, Vector2(-980.0, 5.0), 0.01, "the shore point")
	assert_vec_near(land.inward, Vector2(-1, 0), 0.01, "the way in")
	assert_true(w.sample(Vector2(-1198.0, 2.0)) == null, "a 16 m2 puddle is not swimming water")
	assert_true(w.sample(Vector2(-1350.0, 50.0)) == null, "nor is a wetland")
	# In from the shore by SWIM: from beside the bund (0.8 m out) and from 4 m out.
	var s := SwimState.make(_data.swim, w)
	for gap: float in [0.8, 4.0]:
		var from := Vector2(-980.0 + gap, 0.0)
		assert_true(s.entry(from) != null, "SWIM offered %.1f m from the pond" % gap)
		var start := s.begin(from)
		assert_vec_near(start, Vector2(-981.0, 0.0), 0.01, "starts 1 m inside the pond")
		assert_true(s.swimming, "swimming in the pond")
		s.leave(start)
	assert_true(s.entry(Vector2(-975.0, 0.0)) == null, "not from 5 m away")
	return true


func test_a_swimmer_is_held_inside_the_pond_and_gets_out_at_its_edge() -> bool:
	var w := _pond()
	var s := SwimState.make(_data.swim, w)
	var at := s.begin(Vector2(-977.0, 0.0))
	# Along the north edge, leaning on it: held inside by the margin.
	for i in 60 * 8:
		at = s.move(at, Vector2(-1.0, -0.15), 1.0 / 60.0)
	assert_true(s.swimming, "still swimming")
	assert_true(at.x < -985.0, "swam west across the chunk cut and on (%.1f)" % at.x)
	# Straight west to the far edge: out on the west bank.
	for i in 60 * 40:
		at = s.move(at, Vector2(-1.0, 0.0), 1.0 / 60.0)
		if not s.swimming:
			break
	assert_false(s.swimming, "got out at the west edge")
	assert_true(at.x < -1020.0 and at.x > -1024.0, "on land just west of the pond (%.2f)" % at.x)
	return true


func test_out_of_energy_the_swimmer_struggles_then_drowns() -> bool:
	var w := _pond()
	var s := SwimState.make(_rules(20.0), w)
	var said: Array[String] = []
	var where := [Vector2.INF]
	s.low_energy.connect(func() -> void: said.append("low"))
	s.exhausted.connect(func() -> void: said.append("exhausted"))
	s.drowned.connect(func(p: Vector2) -> void:
		said.append("drowned")
		where[0] = p)
	s.reached_shore.connect(func(_p: Vector2) -> void: said.append("shore"))
	var at := s.begin(Vector2(-977.0, 0.0))
	var seconds := 0.0
	var low_at := -1.0
	var out_at := -1.0
	# Swims laps in the middle of the pond (east-west), never heading for the shore.
	var dir := Vector2(-1.0, 0.0)
	while s.swimming and seconds < 120.0:
		if at.x < -1010.0:
			dir = Vector2(1.0, 0.0)
		elif at.x > -990.0:
			dir = Vector2(-1.0, 0.0)
		at = s.move(at, dir, 1.0 / 60.0)
		seconds += 1.0 / 60.0
		if low_at < 0.0 and said.has("low"):
			low_at = seconds
		if out_at < 0.0 and said.has("exhausted"):
			out_at = seconds
			assert_true(s.struggling, "struggling")
			assert_true(s.low(), "the plate is red")
	assert_eq(said, ["low", "exhausted", "drowned"] as Array[String], "warned once, exhausted once, drowned; never carried to the shore")
	assert_near(low_at, 20.0 * 0.75, 0.1, "low energy at a quarter left")
	assert_near(out_at, 20.0, 0.1, "out of energy after 20 s of swimming")
	assert_near(seconds - out_at, _data.swim.drown_seconds, 0.05, "drowns after the grace time")
	assert_false(s.swimming, "no longer swimming")
	assert_true((where[0] as Vector2).distance_to(Vector2(-1000.0, 0.0)) < 15.0, "where it was, in the pond (%s)" % where[0])
	assert_near(s.stamina, 1.0, 0.001, "rested again for the hospital")
	return true


func test_a_struggling_swimmer_next_to_the_shore_can_still_get_out() -> bool:
	var w := _pond()
	var s := SwimState.make(_rules(20.0), w)
	var drowned := [false]
	var shore := [Vector2.INF]
	s.drowned.connect(func(_p: Vector2) -> void: drowned[0] = true)
	s.reached_shore.connect(func(p: Vector2) -> void: shore[0] = p)
	s.begin(Vector2(-977.0, 0.0))
	s.stamina = 0.0001
	var at := Vector2(-981.8, 0.0)
	at = s.move(at, Vector2.ZERO, 1.0 / 60.0)
	assert_true(s.struggling and s.swimming, "exhausted 1.8 m from the shore")
	assert_false(s.can_leave(at), "too far for GET OUT while struggling (1.8 m)")
	at = Vector2(-981.2, 0.0)
	assert_true(s.can_leave(at), "GET OUT within 1.5 m while struggling")
	# Struggling towards the shore from 1.8 m: out inside the grace time.
	at = Vector2(-981.8, 0.0)
	var seconds := 0.0
	while s.swimming and seconds < 10.0:
		at = s.move(at, Vector2(1.0, 0.0), 1.0 / 60.0)
		seconds += 1.0 / 60.0
	assert_false(drowned[0], "saved: did not drown")
	assert_true(seconds < _data.swim.drown_seconds, "out within the grace time (%.1f s)" % seconds)
	assert_true((shore[0] as Vector2).x > -980.0, "on the bank (%s)" % shore[0])
	# Too far out: the struggle does not reach the shore in time.
	var s2 := SwimState.make(_rules(20.0), w)
	var drowned2 := [false]
	s2.drowned.connect(func(_p: Vector2) -> void: drowned2[0] = true)
	s2.begin(Vector2(-977.0, 0.0))
	s2.stamina = 0.0005
	at = Vector2(-990.0, 0.0)
	seconds = 0.0
	while s2.swimming and seconds < 10.0:
		at = s2.move(at, Vector2(1.0, 0.0), 1.0 / 60.0)
		seconds += 1.0 / 60.0
	assert_true(drowned2[0], "10 m out it drowns, struggling for the shore")
	# Resting on land restores energy.
	s2.stamina = 0.0
	for i in 60 * 25:
		s2.rest(1.0 / 60.0)
	assert_near(s2.stamina, 1.0, 0.001, "rested")
	return true


func test_get_out_only_near_a_shore() -> bool:
	var w := _water()
	var s := SwimState.make(_data.swim, w)
	s.begin(Vector2(-3.0, 0.0))
	assert_true(s.can_leave(Vector2(2.5, 0.0)), "2.5 m out: GET OUT")
	assert_false(s.can_leave(Vector2(40.0, 0.0)), "40 m out: no GET OUT")
	return true


## The water-area look-up keeps within its budget on a big lake (G-2450): a circle of 2000 edges,
## 600 m across, cut into its 250 m chunk squares like the map's water.
func test_the_area_look_up_is_cheap_on_a_big_lake() -> bool:
	var lake := WorldArea.new()
	lake.kind = &"water"
	for i in 2000:
		var a := TAU * i / 2000.0
		lake.outline.append(Vector2(cos(a), sin(a)) * 300.0)
	var areas: Array[WorldArea] = [lake]
	var all: Array = []
	for cx in range(-2, 2):
		for cz in range(-2, 2):
			all.append_array(SwimWater.patches_of(areas, Rect2(cx * 250.0, cz * 250.0, 250.0, 250.0), _data.swim))
	var w := SwimWater.make(_data.swim, null, Callable(), func(_p: Vector2, _r: float) -> Array: return all)
	var mid := w.sample(Vector2(10.0, 10.0))
	assert_true(mid != null and mid.in_water() and not mid.has_shore(), "the middle of the lake is water, the shore far")
	var edge := w.sample(Vector2(297.0, 0.0))
	assert_near(edge.depth, 3.0, 0.05, "3 m from its edge")
	var started := Time.get_ticks_usec()
	for i in 400:
		w.sample(Vector2(280.0 + float(i % 40), float(i % 13) * 3.0))
		w.sample(Vector2(float(i % 50) * 4.0, 20.0))
	var per_call := float(Time.get_ticks_usec() - started) / 800.0
	print("    water-area look-up on a 2000-edge lake: %.0f us per call" % per_call)
	assert_true(per_call < 600.0, "cheap (%.0f us; the budget on the development machine is 150)" % per_call)
	return true


## A real pond (`natural=water`, about 70 x 74 m) in the regional world's chunk record, prepared as
## the game does (`patches_of` on the chunk square): swimming water, enterable from its bank.
func test_a_real_pond_in_the_map_is_swimming_water() -> bool:
	if not RegionalWorldSource.available():
		return true
	var src := RegionalWorldSource.new()
	if not assert_eq(src.open_index(), "", "the regional world opens"):
		return true
	var centre := Vector2(3445.0, 2775.0)
	var patches: Array = []
	for cell in src.chunks_near(centre, 260.0):
		var chunk := src.read_chunk(cell)
		var square := Rect2(src.get_grid_origin() + Vector2(cell) * src.get_chunk_size(), Vector2.ONE * src.get_chunk_size())
		patches.append_array(SwimWater.patches_of(chunk.areas, square, _data.swim))
	var w := SwimWater.make(_data.swim, null, Callable(), func(_p: Vector2, _r: float) -> Array: return patches)
	var mid := w.sample(centre)
	assert_true(mid != null and mid.kind == &"water" and mid.depth > 20.0, "the pond's middle is deep inside it (%s)" % (mid.depth if mid != null else -1.0))
	if mid == null:
		return true
	var bank := mid.shore - mid.inward * 2.0
	var s := SwimState.make(_data.swim, w)
	assert_true(s.entry(bank) != null, "SWIM is offered 2 m from its edge")
	var start := s.begin(bank)
	assert_false(is_inf(start.x), "and the swimmer gets in")
	assert_true(w.sample(start).in_water(), "in the water")
	return true


## A pool 10 x 20 m (G-2456), drawn flat at ground level, prepared as the wiring does (not clipped).
func _pool_water() -> SwimWater:
	var w := _water()
	var pool := WorldArea.new()
	pool.kind = &"swimming_pool"
	pool.outline = PackedVector2Array([Vector2(-2000, 0), Vector2(-1990, 0), Vector2(-1990, 20), Vector2(-2000, 20)])
	var patches: Array = SwimWater.patches_of([pool] as Array[WorldArea], Rect2(-2002.0, -2.0, 14.0, 24.0), _data.swim)
	w.areas = func(_p: Vector2, _r: float) -> Array: return patches
	return w


func test_a_swimming_pool_is_swimming_water_at_its_own_level() -> bool:
	var w := _pool_water()
	var mid := w.sample(Vector2(-1995.0, 10.0))
	assert_true(mid != null and mid.kind == &"swimming_pool", "the pool is swimming water")
	assert_near(mid.depth, 5.0, 0.01, "5 m from its long sides")
	assert_near(mid.surface, _data.swim.pool_surface, 0.001, "at the pool's drawn level, not a river's")
	var s := SwimState.make(_data.swim, w)
	assert_true(s.entry(Vector2(-1988.0, 10.0)) != null, "SWIM from its edge")
	assert_true(s.wet_entry(Vector2(-1995.0, 10.0)) != null, "walked onto it: swimming starts by itself")
	assert_true(s.wet_entry(Vector2(-1990.2, 10.0)) == null, "not on its very edge (0.2 m in)")
	var start := s.begin_here(Vector2(-1995.0, 10.0))
	assert_vec_near(start, Vector2(-1995.0, 10.0), 0.001, "starts where it stands")
	var at := start
	for i in 60 * 10:
		at = s.move(at, Vector2(1.0, 0.0), 1.0 / 60.0)
		if not s.swimming:
			break
	assert_false(s.swimming, "out at the pool's side")
	assert_true(at.x > -1990.0, "on the paving beside it (%.2f)" % at.x)
	return true


## A flood (G-2457): 1.6 m of water west of x = -3000, 1.0 m between -3000 and -2980, 0.5 m east of it.
func _flood_water() -> SwimWater:
	var w := _water()
	w.flood = func(p: Vector2) -> float:
		if p.x < -3000.0:
			return 1.6
		return 1.0 if p.x < -2980.0 else 0.5
	return w


func test_deep_flood_water_can_be_swum_and_shallow_is_waded() -> bool:
	var w := _flood_water()
	var s := SwimState.make(_data.swim, w)
	assert_true(s.entry(Vector2(-2970.0, 0.0)) == null, "0.5 m: wading, no SWIM")
	assert_true(s.wet_entry(Vector2(-2970.0, 0.0)) == null, "and no swimming by itself")
	var waist := s.entry(Vector2(-2990.0, 0.0))
	assert_true(waist != null and waist.kind == &"flood", "1.0 m: SWIM offered")
	assert_true(s.wet_entry(Vector2(-2990.0, 0.0)) == null, "but it does not start by itself below 1.3 m")
	var deep := s.wet_entry(Vector2(-3010.0, 0.0))
	assert_true(deep != null, "1.6 m: swimming starts by itself")
	assert_near(deep.surface, 1.6, 0.001, "on the flood's surface over the flat ground")
	var at := s.begin_here(Vector2(-3010.0, 0.0))
	assert_true(s.swimming, "swimming in the flood")
	assert_false(s.can_leave(at), "too deep to stand: no GET OUT")
	# Into shallower water: standing up where it gets below the swimming depth.
	for i in 60 * 30:
		at = s.move(at, Vector2(1.0, 0.0), 1.0 / 60.0)
		if not s.swimming:
			break
	assert_false(s.swimming, "stood up")
	assert_true(at.x > -2980.0 and at.x < -2978.0, "where the water got shallow (%.2f)" % at.x)
	# Out of energy in deep flood water: the same drowning.
	var s2 := SwimState.make(_rules(20.0), w)
	var drowned := [false]
	s2.drowned.connect(func(_p: Vector2) -> void: drowned[0] = true)
	at = s2.begin_here(Vector2(-3050.0, 0.0))
	s2.stamina = 0.0001
	for i in 60 * 7:
		at = s2.move(at, Vector2.ZERO, 1.0 / 60.0)
	assert_true(drowned[0], "drowned in the flood")
	return true


func test_a_swimmer_left_in_shallow_water_by_the_flood_gets_out() -> bool:
	var level := [1.6]
	var w := _water()
	w.flood = func(_p: Vector2) -> float: return level[0]
	var s := SwimState.make(_data.swim, w)
	var at := s.begin_here(Vector2(-2000.0, 0.0))
	assert_true(s.swimming, "swimming in the flood on land")
	at = s.move(at, Vector2.ZERO, 1.0 / 60.0)
	assert_true(s.swimming, "still in it")
	level[0] = 0.0
	at = s.move(at, Vector2.ZERO, 1.0 / 60.0)
	assert_false(s.swimming, "the flood went down: standing on the street")
	# Over a river's edge water: the flood goes, the swimmer is put on the bank.
	level[0] = 1.6
	var edge := Vector2(-305.0, 0.0)
	var s2 := SwimState.make(_data.swim, w)
	at = s2.begin_here(edge)
	assert_true(s2.swimming, "swimming in the flood over the river's edge")
	at = s2.move(at, Vector2.ZERO, 1.0 / 60.0)
	level[0] = 0.0
	var left := s2.move(at, Vector2.ZERO, 1.0 / 60.0)
	var under := w.sample(left)
	assert_false(s2.swimming, "out of the water when the flood is gone (%s)" % [w.sample(at).kind if w.sample(at) != null else &"none"])
	assert_true(under == null or under.depth <= 0.0, "on dry ground (%s)" % left)
	# A swimmer in the river with no flood keeps swimming.
	var s3 := SwimState.make(_data.swim, w)
	at = s3.begin_here(Vector2(-300.0, 0.0))
	assert_true(s3.swimming, "swimming in the river")
	for i in 30:
		at = s3.move(at, Vector2.ZERO, 1.0 / 60.0)
	assert_true(s3.swimming, "a river swim does not end by itself")
	return true


func test_water_that_is_not_drawn_as_water_is_still_refused() -> bool:
	var w := _water()
	var marsh := WorldArea.new()
	marsh.kind = &"wetland"
	marsh.outline = PackedVector2Array([Vector2(-4000, 0), Vector2(-3900, 0), Vector2(-3900, 100), Vector2(-4000, 100)])
	var salt := WorldArea.new()
	salt.kind = &"saltpan"
	salt.outline = PackedVector2Array([Vector2(-4200, 0), Vector2(-4100, 0), Vector2(-4100, 100), Vector2(-4200, 100)])
	var patches: Array = SwimWater.patches_of([marsh, salt] as Array[WorldArea], Rect2(-4250.0, -125.0, 500.0, 250.0), _data.swim)
	assert_eq(patches.size(), 0, "wetland and saltpan (drawn as ground covers) make no water")
	w.areas = func(_p: Vector2, _r: float) -> Array: return patches
	assert_true(w.sample(Vector2(-3950.0, 50.0)) == null, "no swimming in a wetland")
	assert_true(w.sample(Vector2(-4150.0, 50.0)) == null, "nor in a saltpan")
	assert_true(w.sample(Vector2(-500.0, 0.0)) == null, "nor in a drain")
	var s := SwimState.make(_data.swim, w)
	assert_true(s.wet_entry(Vector2(-300.0, 0.0)) != null, "the river's middle is water (the wiring then checks the feet)")
	return true


## A real mapped pool (about 300 m2) from the regional world's detail tile, prepared as the wiring
## does: swimming water at the pool's level.
func test_a_real_swimming_pool_in_the_map_is_swimming_water() -> bool:
	if not RegionalWorldSource.available():
		return true
	var src := RegionalWorldSource.new()
	if not assert_eq(src.open_index(), "", "the regional world opens"):
		return true
	var centre := Vector2(5533.763, 2496.162)
	var cell := src.cell_at(centre)
	var detail := src.detail_for(cell)
	assert_true(detail != null, "the detail tile")
	if detail == null:
		return true
	var pools: Array[WorldArea] = []
	for z in detail.zones_in(cell):
		if z.kind == &"swimming_pool" and z.centre.distance_to(centre) < 1.0:
			var a := WorldArea.new()
			a.kind = &"swimming_pool"
			a.outline = z.outline
			pools.append(a)
	assert_eq(pools.size(), 1, "the pool is mapped there")
	var patches: Array = SwimWater.patches_of(pools, Rect2(centre - Vector2(60, 60), Vector2(120, 120)), _data.swim)
	var w := SwimWater.make(_data.swim, null, Callable(), func(_p: Vector2, _r: float) -> Array: return patches)
	var mid := w.sample(centre)
	assert_true(mid != null and mid.kind == &"swimming_pool" and mid.in_water(), "its middle is swimming water")
	assert_true(SwimState.make(_data.swim, w).wet_entry(centre) != null, "walking onto it starts a swim")
	return true


func test_a_swimmer_in_a_river_stays_between_the_banks_and_can_get_out() -> bool:
	var w := _water()
	var s := SwimState.make(_data.swim, w)
	var start := s.begin(Vector2(-309.0, 0.0))
	assert_vec_near(start, Vector2(-305.0, 0.0), 0.2, "starts inside the west bank")
	var at := start
	# Leaning on the east bank while swimming along it: held inside, never over it.
	for i in 60 * 12:
		at = s.move(at, Vector2(0.2, -1.0), 1.0 / 60.0)
	assert_true(s.swimming, "still swimming")
	assert_true(at.y < -15.0, "it swam along the river (%.1f)" % at.y)
	assert_true(at.x > -306.0 and at.x < -294.4 + 0.01, "between the banks (%.2f)" % at.x)
	# Pushing straight at the east bank: out of the water on that side.
	for i in 60 * 20:
		at = s.move(at, Vector2(1.0, 0.0), 1.0 / 60.0)
		if not s.swimming:
			break
	assert_false(s.swimming, "got out at the east bank")
	assert_true(at.x > -294.0 and at.x < -290.0, "on land just east of the river (%.2f)" % at.x)
	# And back: in from the east bank, across, out on the west.
	var back := s.begin(at)
	assert_false(is_inf(back.x), "in again from the east bank")
	for i in 60 * 30:
		at = s.move(back if i == 0 else at, Vector2(-1.0, 0.0), 1.0 / 60.0)
		if not s.swimming:
			break
	assert_false(s.swimming, "across and out")
	assert_true(at.x < -306.0, "on land west of the river (%.2f)" % at.x)
	return true


func test_no_swimming_in_a_forbidden_circle() -> bool:
	var rules := CultureData.Swim.new()
	rules.kinds = [&"sea"]
	rules.no_swim = [Vector3(0.0, 0.0, 50.0)]
	var w := _water()
	w.rules = rules
	var s := SwimState.make(rules, w)
	assert_true(s.entry(Vector2(-3.0, 10.0)) == null, "no entry inside a no-swim circle")
	assert_true(s.entry(Vector2(-3.0, 100.0)) != null, "entry outside it")
	return true
