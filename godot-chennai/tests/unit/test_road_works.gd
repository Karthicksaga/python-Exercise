extends TestCase
## Road works (G-635 to G-639) on hand-made streets: where sites go (a few per district, clear of
## junctions, bridges and peace zones, the same every time), what a site is made of (three draw
## calls, solid barriers, adult workers), and that traffic and walkers keep out of the closed lane
## and pavement while still getting past. Fixed 1/60 s steps (game time).

const ExportFilters := preload("res://tests/support/export_filters.gd")
const DT := 1.0 / 60.0
const BOUNDS := Rect2(-3000, -3000, 6000, 6000)


static func road(id: int, kind: StringName, points: Array[Vector2], width: float, lanes: int = -1, oneway: bool = false) -> Road:
	var r := Road.new()
	r.id = id
	r.kind = kind
	r.width = width
	r.lanes = lanes
	r.oneway = oneway
	r.points = PackedVector2Array(points)
	return r


## The same road with a point every `step` metres (mapped roads have short segments; a chunk draws
## the segments whose middles it holds).
static func fine(r: Road, step: float = 25.0) -> Road:
	var pts := PackedVector2Array()
	for i in r.points.size() - 1:
		var a := r.points[i]
		var b := r.points[i + 1]
		var n := maxi(1, ceili(a.distance_to(b) / step))
		for k in n:
			pts.append(a.lerp(b, float(k) / n))
	pts.append(r.points[r.points.size() - 1])
	r.points = pts
	return r


## A long four-lane main road north-south, a side street crossing it at z = 0, a residential street
## parallel to it 300 m east, and a bridge; further off, a residential street at x = 800, a
## four-lane secondary at x = -350 and a tertiary street in the south-west, touching nothing. The chunk grid (250 m) starts at -1125 so the streets
## run through the middle of chunks, not along their edges.
static func streets() -> CityLayout:
	var bridge := road(4, &"primary", [Vector2(-600, 900), Vector2(-600, 500)], 14.0, 4)
	bridge.bridge = true
	bridge.layer = 1
	var net := RoadNetwork.new()
	net.roads = [
		fine(road(1, &"primary", [Vector2(0, 1000), Vector2(0, 0), Vector2(0, -1000)], 14.0, 4)),
		fine(road(2, &"residential", [Vector2(-300, 0), Vector2(0, 0), Vector2(300, 0)], 7.0)),
		fine(road(3, &"residential", [Vector2(300, 1000), Vector2(300, 0), Vector2(300, -1000)], 7.0)),
		fine(bridge),
		fine(road(5, &"residential", [Vector2(800, 1100), Vector2(800, -1100)], 7.0)),
		fine(road(6, &"secondary", [Vector2(-350, -1100), Vector2(-350, -100)], 12.0, 4)),
		fine(road(7, &"tertiary", [Vector2(-1100, -800), Vector2(-400, -800)], 8.0)),
	]
	return CityLayout.build(net, Rect2(-1125, -1125, 2500, 2500), 250.0)


func _index_of(layout: CityLayout, id: int) -> int:
	for i in layout.roads.size():
		if layout.roads[i].id == id:
			return i
	return -1


func test_a_few_chunks_per_district_are_chosen_the_same_every_time() -> bool:
	for dx in range(-3, 4):
		for dz in range(-3, 4):
			var d := Vector2i(dx, dz)
			var n := RoadWorks.district_count(d)
			assert_true(n >= 1 and n <= RoadWorks.MAX_PER_DISTRICT, "district %s gets 1 to %d sites (%d)" % [d, RoadWorks.MAX_PER_DISTRICT, n])
			var chosen := 0
			for cx in RoadWorks.DISTRICT_CHUNKS:
				for cz in RoadWorks.DISTRICT_CHUNKS:
					var cell := Vector2i(dx * RoadWorks.DISTRICT_CHUNKS + cx, dz * RoadWorks.DISTRICT_CHUNKS + cz)
					if RoadWorks.chunk_chosen(cell):
						chosen += 1
					assert_eq(RoadWorks.chunk_chosen(cell), RoadWorks.chunk_chosen(cell), "the same answer twice")
			assert_eq(chosen, n, "district %s: exactly its count of chunks chosen" % d)
	return true


func test_kinds_by_road_and_never_on_a_bridge() -> bool:
	var layout := streets()
	assert_eq(RoadWorks.kind_for(layout.roads[_index_of(layout, 1)]), &"lane", "a four-lane main road gets lane closures")
	assert_eq(RoadWorks.kind_for(layout.roads[_index_of(layout, 3)]), &"pavement", "a residential street gets footpath works")
	assert_eq(RoadWorks.kind_for(layout.roads[_index_of(layout, 4)]), &"", "a bridge gets none")
	var narrow := road(9, &"secondary", [Vector2(0, 0), Vector2(0, -100)], 7.0, 2)
	assert_eq(RoadWorks.kind_for(narrow), &"pavement", "one lane each way: the footpath, never the only lane")
	var lane_way := road(10, &"footway", [Vector2(0, 0), Vector2(0, -100)], 3.0)
	assert_eq(RoadWorks.kind_for(lane_way), &"", "no works on footways")
	var bi := _index_of(layout, 4)
	var dist: PackedFloat64Array = layout.along[bi]
	for k in 40:
		assert_true(RoadWorks.try_at(layout, bi, dist[0] + 10.0 * k, Vector2i.ZERO) == null, "nothing on the bridge at %d m" % (10 * k))
	return true


func test_sites_keep_clear_of_junctions_and_peace_zones() -> bool:
	var layout := streets()
	var ri := _index_of(layout, 1)
	var dist: PackedFloat64Array = layout.along[ri]
	var zone := PackedVector3Array([Vector3(0, -500, 90)])
	var found := 0
	var d := dist[0]
	while d < dist[dist.size() - 1]:
		var s := RoadWorks.try_at(layout, ri, d, Vector2i.ZERO, zone)
		d += 5.0
		if s == null:
			continue
		found += 1
		var ext := s.extent()
		# The side street's carriageway (z = 0, 3.5 m each side) stays out of the whole site.
		var near_end := minf(absf(s.point(ext.x, 0).y), absf(s.point(ext.y, 0).y))
		var crosses := signf(s.point(ext.x, 0).y) != signf(s.point(ext.y, 0).y)
		check(not crosses and near_end > 3.5 + RoadWorks.JUNCTION_CLEAR - 4.1, "site at z=%.0f keeps %.1f m from the side street" % [s.centre.y, near_end])
		for x: float in [ext.x, 0.0, ext.y]:
			check(s.point(x, 0).distance_to(Vector2(0, -500)) >= 90.0, "site at z=%.0f stays out of the peace zone" % s.centre.y)
		check(s.band.x >= 3.4 and s.band.y <= 7.3, "only the kerb lane is closed (band %.2f to %.2f m out)" % [s.band.x, s.band.y])
		check(s.upstream == (-1.0 if s.side > 0.0 else 1.0), "the lead-in faces the traffic of the closed lane")
	assert_true(found > 50, "the long main road has plenty of places for works (%d)" % found)
	var again := RoadWorks.try_at(layout, ri, dist[0] + 300.0, Vector2i.ZERO)
	var twice := RoadWorks.try_at(layout, ri, dist[0] + 300.0, Vector2i.ZERO)
	assert_true(again != null and twice != null and again.id == twice.id and again.centre == twice.centre and again.side == twice.side, "the same site every time")
	return true


func test_a_chosen_chunk_gets_one_site_inside_its_square() -> bool:
	var layout := streets()
	var total := 0
	# Every chunk of the layout's grid (cells count from its corner).
	for cx in range(0, 10):
		for cz in range(0, 10):
			var cell := Vector2i(cx, cz)
			var square := Rect2(layout.bounds.position + Vector2(cell) * 250.0, Vector2(250, 250))
			var list := RoadWorks.for_chunk(layout, cell, square)
			assert_true(list.size() <= 1, "at most one site a chunk")
			if not RoadWorks.chunk_chosen(cell):
				assert_eq(list.size(), 0, "none in a chunk the district did not choose")
			for s in list:
				total += 1
				assert_true(square.grow(-RoadWorks.INSET + 0.01).has_point(s.centre), "the site's middle is inside its chunk")
				var same := RoadWorks.for_chunk(layout, cell, square)
				assert_true(same.size() == 1 and same[0].id == s.id, "the same site when the chunk loads again")
	assert_true(total >= 3, "the streets got some works (%d)" % total)
	return true


func _lane_site() -> RoadWorks.Site:
	var layout := streets()
	var ri := _index_of(layout, 1)
	var dist: PackedFloat64Array = layout.along[ri]
	var d := dist[0] + 400.0
	var s := RoadWorks.try_at(layout, ri, d, Vector2i.ZERO)
	while s == null:
		d += 5.0
		s = RoadWorks.try_at(layout, ri, d, Vector2i.ZERO)
	return s


func _pavement_site() -> RoadWorks.Site:
	var layout := streets()
	var ri := _index_of(layout, 3)
	var dist: PackedFloat64Array = layout.along[ri]
	var d := dist[0] + 400.0
	var s := RoadWorks.try_at(layout, ri, d, Vector2i.ZERO)
	while s == null:
		d += 5.0
		s = RoadWorks.try_at(layout, ri, d, Vector2i.ZERO)
	return s


## Three draw calls a site, whatever it holds; solid barriers; adults at work.
func test_a_site_is_three_draw_calls_with_solid_barriers_and_workers() -> bool:
	for s: RoadWorks.Site in [_lane_site(), _pavement_site()]:
		var r := RoadWorksLayer._build(s, 0.05, StandardMaterial3D.new(), StandardMaterial3D.new(), StandardMaterial3D.new())
		var b := r[0] as WorksModels.Built
		var surfaces := 0
		for k in 3:
			var mesh := r[k + 1] as ArrayMesh
			assert_true(mesh != null, "%s site: mesh %d is built" % [s.kind, k])
			surfaces += mesh.get_surface_count() if mesh != null else 0
		assert_eq(surfaces, 3, "%s site: three surfaces (body, signs, lamps)" % s.kind)
		var tris := b.body.triangle_count() + b.signs.triangle_count() + b.lamps.triangle_count()
		assert_true(tris < 9000, "%s site: %d triangles (budget 9000)" % [s.kind, tris])
		assert_true(b.solids.size() >= 4, "%s site: barriers, hut and heaps are solid (%d boxes)" % [s.kind, b.solids.size()])
		assert_true(b.lamp_count >= 3, "%s site: warning lamps (%d)" % [s.kind, b.lamp_count])
		assert_true(b.signs.triangle_count() >= 4, "%s site: at least two sign faces" % s.kind)
		var roles: Dictionary[StringName, int] = {}
		for w: Array in b.workers:
			roles[w[2]] = int(roles.get(w[2], 0)) + 1
			var p: Vector3 = w[0]
			# Workers stand inside the closed box (site frame: x is -side * u, z is -along).
			var u := -p.x * s.side
			check(absf(p.z) <= s.length / 2.0 + RoadWorks.TAPER and u >= s.band.x - 0.05 and u <= s.band.y + 0.05, "%s site: a %s worker stands inside the works (u %.2f)" % [s.kind, w[2], u])
		assert_true(roles.get(&"dig", 0) >= 2, "%s site: two digging" % s.kind)
		if s.kind == &"lane":
			assert_true(roles.has(&"flag") and b.machine != &"", "a lane site has a flagman and a machine (%s)" % b.machine)
	# Nobody under 18 plays a worker.
	var manifest := PeopleManifest.open(PeoplePool.MANIFEST)
	for role: StringName in RoadWorksLayer.CAST:
		for id: String in RoadWorksLayer.CAST[role]:
			var entry := manifest.entry(id)
			assert_true(not entry.is_empty(), "%s is in the cast" % id)
			assert_false(bool(entry.get("child", true)), "%s is an adult" % id)
			assert_true(int(entry.get("years", 0)) >= 18, "%s is 18 or older" % id)
	return true


## The approved RDF1 barrier set (owner decision S5, G-640): cones, concrete blocks and sawhorses on a
## lane site, crowd rails and cones on a footpath site, each kind one MultiMesh a site, one level of
## detail at a time: at most 3 + 3 draw calls from any distance; the colliders as before; the files
## ship (not under assets/real) and the sawhorse is the yellow and black repaint.
func test_the_rdf1_barriers_stand_in_a_few_draw_calls() -> bool:
	var meshes: Dictionary[StringName, Array] = {}
	for kind: StringName in RoadWorksLayer.PROP_FILES:
		var levels: Array[Mesh] = []
		for f: String in RoadWorksLayer.PROP_FILES[kind]:
			var path := RoadWorksLayer.PROP_DIR + f
			assert_false(ExportFilters.ships_nowhere(path.trim_prefix("res://")), "%s ships" % path)
			var mesh := RoadWorksLayer.mesh_of(load(path) as PackedScene)
			assert_true(mesh != null, "%s has a mesh" % path)
			if mesh != null:
				levels.append(mesh)
		meshes[kind] = levels
	var kinds: Array[StringName] = []
	for k: StringName in meshes:
		kinds.append(k)
	var saw := JSON.parse_string(FileAccess.get_file_as_string(RoadWorksLayer.PROP_DIR + "barrier_sawhorse.json")) as Dictionary
	assert_eq(str(saw.get("repaint", "")), "yellow_black", "the sawhorse is the yellow and black roadworks repaint")
	for s: RoadWorks.Site in [_lane_site(), _pavement_site()]:
		var plain := WorksModels.build(s, 0.05)
		var r := RoadWorksLayer._build(s, 0.05, StandardMaterial3D.new(), StandardMaterial3D.new(), StandardMaterial3D.new(), kinds)
		var b := r[0] as WorksModels.Built
		var view := Node3D.new()
		for k in 3:
			var mi := MeshInstance3D.new()
			mi.mesh = r[k + 1] as ArrayMesh
			mi.visibility_range_end = RoadWorksLayer.VIEW_END
			view.add_child(mi)
		RoadWorksLayer.add_props(view, b, meshes)
		var want: Array[StringName] = [&"cone", &"rail"]
		if s.kind == &"lane":
			want = [&"cone", &"concrete", &"sawhorse"]
		for k in want:
			assert_true(b.props.has(k) and b.props[k].size() >= 2, "%s site: %s models placed (%d)" % [s.kind, k, (b.props.get(k, []) as Array).size()])
		assert_eq(b.props.size(), want.size(), "%s site: only its kinds" % s.kind)
		assert_true(b.body.triangle_count() < plain.body.triangle_count(), "%s site: the scripted barriers and cones leave the body (%d < %d triangles)" % [s.kind, b.body.triangle_count(), plain.body.triangle_count()])
		assert_eq(b.solids.size(), plain.solids.size(), "%s site: the same solid boxes" % s.kind)
		for d: float in [2.0, 19.0, 21.0, 79.0, 81.0, 200.0, 259.0]:
			var calls := RoadWorksLayer.draw_calls_of(view, d)
			assert_true(calls >= 3 and calls <= 3 + want.size(), "%s site from %.0f m: %d draw calls (3 + %d)" % [s.kind, d, calls, want.size()])
		assert_eq(RoadWorksLayer.draw_calls_of(view, 300.0), 0, "%s site: nothing drawn past its view" % s.kind)
		# Every model stands inside the closed box or on its lead-in (site frame: x is -side * u, z is -along).
		for k: StringName in b.props:
			for xf: Transform3D in b.props[k]:
				var u := -xf.origin.x * s.side
				var along := -xf.origin.z
				check(along >= s.extent().x - 0.5 and along <= s.extent().y + 0.5 and u >= s.band.x - 0.6 and u <= s.band.y + 0.6, "%s site: a %s stands on the works (along %.1f, u %.2f)" % [s.kind, k, along, u])
		view.free()
	return true


func test_signs_carry_tamil_and_english() -> bool:
	var texts := RoadWorksLayer.sign_texts()
	assert_eq(texts.size(), WorksModels.SIGNS.size(), "a text per sign")
	for t in texts:
		assert_true(t[0] != "" and t[1] != "" and t[0] != t[1], "Tamil and English lines (%s / %s)" % [t[0], t[1]])
		assert_eq(NameBoardText.missing_glyphs(t[0]), 0, "every Tamil letter has a glyph")
	var img := WorksModels.sign_image(texts)
	assert_eq(img.get_size(), Vector2i(NameBoardText.CELL_W, NameBoardText.CELL_H * WorksModels.SIGNS.size()), "one cell per sign")
	return true


## Vehicles' bodies overlapping the closed box, and vehicles that went all the way past it.
func _drive(s: RoadWorks.Site, closures: RoadClosures, seconds: float) -> Vector2i:
	var street: Array[Road] = [road(1, &"primary", [Vector2(0, 1000), Vector2(0, 0), Vector2(0, -1000)], 14.0, 4)]
	var g := RoadGraph.build(street, AiArea.vehicle_road)
	var settings := AgentPresets.traffic(24)
	var sys := AgentSystem.new(g, BOUNDS, settings, 11)
	sys.closures = closures
	sys.populate(s.centre)
	var overlaps := 0
	var past := 0
	var before: Dictionary[int, float] = {}
	for step in roundi(seconds / DT):
		sys.update(DT, PackedVector3Array(), s.centre)
		for a in sys.agents:
			if not a.active:
				continue
			var k := sys.kinds[a.kind]
			var l := s.local(a.pos)
			if absf(l.x) < s.length / 2.0 + k.half_length * 0.5 and l.y + k.half_width > s.band.x and l.y - k.half_width < s.band.y:
				overlaps += 1
			# Travelling the closed lane's way, from before the site to beyond it.
			var travel := Vector2(-sin(a.heading), -cos(a.heading)).dot(s.dir) * -s.upstream
			if travel > 0.8 and l.y > 0.0:
				var into := l.x * -s.upstream
				if into < -s.length / 2.0 - 5.0:
					before[a.id] = into
				elif into > s.length / 2.0 + 5.0 and before.has(a.id):
					before.erase(a.id)
					past += 1
	return Vector2i(overlaps, past)


func test_traffic_keeps_out_of_the_closed_lane_and_gets_past() -> bool:
	var s := _lane_site()
	var open := _drive(s, null, 60.0)
	assert_true(open.x > 0, "without the closure, kerb-lane traffic drives where the works stand (%d agent-steps)" % open.x)
	var shut := _drive(s, RoadClosures.from_sites([s]), 60.0)
	assert_eq(shut.x, 0, "with it, no vehicle overlaps the closed lane")
	assert_true(shut.y >= 3, "and traffic that way still gets past the works (%d vehicles in 60 s)" % shut.y)
	return true


func test_walkers_keep_off_a_closed_footpath_and_get_past() -> bool:
	var s := _pavement_site()
	var street: Array[Road] = [road(3, &"residential", [Vector2(300, 1000), Vector2(300, 0), Vector2(300, -1000)], 7.0)]
	var g := RoadGraph.build(street, AiArea.walking_road, false)
	var closures := RoadClosures.from_sites([s])
	assert_true(closures.blocks(s.point(0.0, s.half_width + 1.4)), "the verge inside the works is blocked")
	assert_false(closures.blocks(s.point(0.0, -(s.half_width + 1.4))), "the other side's is not")
	var counts: Array[Vector2i] = []
	for shut: bool in [false, true]:
		var sys := AgentSystem.new(g, BOUNDS, AgentPresets.pedestrians(30), 5)
		sys.closures = closures if shut else null
		sys.populate(s.centre)
		# Everyone walks past the site: start them on its side, either way, around it.
		for i in sys.agents.size():
			var a := sys.agents[i]
			var e := i % g.edge_count()
			var l := (s.centre - g.node_pos[g.edge_from[e]]).dot(g.edge_dir[e])
			sys.put_on(a, e, clampf(l - 40.0 - (i / 2) * 3.0, 1.0, g.edge_length[e] - 1.0))
			a.side = 1.0 if g.edge_dir[e].dot(s.dir) * s.side > 0.0 else -1.0
			a.next = e
		var inside := 0
		var by := 0
		for step in roundi(90.0 / DT):
			sys.update(DT, PackedVector3Array(), s.centre)
			for a in sys.agents:
				if not a.active:
					continue
				if s.contains(a.pos, -0.1):
					inside += 1
				var l2 := s.local(a.pos)
				if absf(l2.x) < s.length / 2.0 - 1.0 and l2.y > 0.0:
					by += 1
		counts.append(Vector2i(inside, by))
	assert_true(counts[0].x > 0, "without the closure walkers walk where the works stand (%d agent-steps)" % counts[0].x)
	assert_eq(counts[1].x, 0, "with it nobody walks inside the works")
	assert_true(counts[1].y > 0, "and walkers on that side still get past, on the road's edge (%d agent-steps)" % counts[1].y)
	return true
