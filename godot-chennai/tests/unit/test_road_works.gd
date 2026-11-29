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


## G-644: every site has one work flood light on a solid pole inside the works, its head high above
## the road; the layer's lamps join the street lights' (and leave them again) without touching the
## chunks' own lamps.
func test_a_site_has_a_work_light_for_the_night() -> bool:
	var scripted: Array[StringName] = []
	var rdf1: Array[StringName] = [&"cone", &"concrete", &"sawhorse", &"rail"]
	for models: Array[StringName] in [scripted, rdf1]:
		for s: RoadWorks.Site in [_lane_site(), _pavement_site()]:
			var b := WorksModels.build(s, 0.05, models)
			assert_eq(b.floods.size(), 1, "%s site: one work light" % s.kind)
			if b.floods.is_empty():
				continue
			var head := b.floods[0]
			var u := -head.x * s.side
			assert_true(head.y >= WorksModels.FLOOD_HEIGHT - 0.4 and head.y <= WorksModels.FLOOD_HEIGHT + 0.3, "%s site: the head is %.2f m up" % [s.kind, head.y])
			assert_true(absf(head.z) <= s.length / 2.0 and u >= s.band.x - 1.5 and u <= s.band.y, "%s site: the light stands at the works (along %.1f, u %.2f)" % [s.kind, -head.z, u])
			# The arm reaches out from the pole by the kerb or the back of the footpath, so the head
			# hangs up to 3 m from it (1.5 m before the arm was lengthened to light the hut's front).
			var pole := false
			var hut_front := INF
			var hut_along := Vector2.ZERO
			for solid: Array in b.solids:
				var size: Vector3 = solid[1]
				var at: Vector3 = (solid[0] as Transform3D).origin
				if is_equal_approx(size.y, WorksModels.FLOOD_HEIGHT) and Vector2(at.x, at.z).distance_to(Vector2(head.x, head.z)) < 3.0:
					pole = true
				if is_equal_approx(size.y, WorksModels.HUT_HEIGHT):
					hut_front = -at.x * s.side - size.x / 2.0
					hut_along = Vector2(-at.z - size.z / 2.0, -at.z + size.z / 2.0)
			assert_true(pole, "%s site: its pole is solid" % s.kind)
			# The head hangs in front of the hut's door side (towards the road's middle), beside the
			# hut along the road, over the closed band: the hut's front and the works are lit.
			assert_true(hut_front < INF, "%s site: it has a hut" % s.kind)
			assert_true(u <= hut_front - 0.5 and u >= s.band.x, "%s site: the head is out in front of the hut (u %.2f, hut front %.2f, band from %.2f)" % [s.kind, u, hut_front, s.band.x])
			assert_true(-head.z >= hut_along.x and -head.z <= hut_along.y, "%s site: the head is beside the hut's front (along %.1f, hut %.1f to %.1f)" % [s.kind, -head.z, hut_along.x, hut_along.y])
			# The ground under the head: the road on a lane site, the raised footpath on a footpath site.
			assert_eq(b.flood_grounds.size(), b.floods.size(), "%s site: a ground height per light" % s.kind)
			if not b.flood_grounds.is_empty():
				assert_near(b.flood_grounds[0], 0.0 if s.kind == &"lane" else 0.05, 1e-4, "%s site: the light's pool lies on the %s" % [s.kind, "road" if s.kind == &"lane" else "footpath"])
			# Its steady glow card shares the lamps surface: one card (4 triangles) per lamp and flood.
			assert_eq(b.lamps.triangle_count(), (b.lamp_count + b.floods.size()) * 4, "%s site: the flood's glow is in the lamps surface" % s.kind)
			var steady := 0
			for uv: Vector2 in b.lamps.uvs:
				if uv.x > 1.5:
					steady += 1
			assert_eq(steady, 8, "%s site: one steady (non-blinking) glow card" % s.kind)
	# The street lights take the floods beside the chunks' lamps.
	var wiring := EnvironmentWiring.new()
	wiring.environment = CityEnvironment.new(false)
	var own := PackedVector3Array([Vector3(10, 8.9, 0)])
	wiring._lamps[Vector2i.ZERO] = own
	wiring._tints[Vector2i.ZERO] = PackedColorArray([StreetLights.COOL])
	# A flood whose head is 4.1 m up (scene) over a footpath 0.15 m up.
	var floods := PackedVector3Array([Vector3(20, 4.1, 5), Vector3(5000, 4.1, 0)])
	var tints := PackedColorArray([RoadWorksLayer.FLOOD_TINT, RoadWorksLayer.FLOOD_TINT])
	wiring.set_extra_lamps(RoadWorksLayer.FLOOD_KEY, floods, tints, PackedFloat32Array([0.15, 0.0]), RoadWorksLayer.FLOOD_GAIN, RoadWorksLayer.FLOOD_FALLOFF)
	wiring._refresh_lamps(Vector2.ZERO)
	var street := wiring.environment.street_lights
	var lamps := street.lamps
	assert_eq(lamps.size(), 2, "the chunk's lamp and the near flood (the far one is out of reach)")
	var found := false
	for i in lamps.size():
		var flat := WorldOrigin.to_world(lamps[i])
		# The street lights hold a lamp's height above its ground; its head is where it was given.
		if flat.distance_to(Vector2(20, 5)) < 0.01 and is_equal_approx(street.head_position(i).y, 4.1):
			found = true
			assert_eq(street.tints[i], RoadWorksLayer.FLOOD_TINT, "the flood keeps its halogen tint")
			# Its glow's pool of light (the shared mesh's flat quad) lies just above the footpath, not
			# under it; the glow's middle is at the head.
			# (The transform the glow MultiMesh is given: headless, the MultiMesh reads back identity.)
			var xf := street.glow_transform(i)
			var pool_y := (xf * Vector3(0, -StreetLights.GLOW_REF + 0.2, 0)).y
			assert_true(pool_y >= 0.15 and pool_y <= 0.15 + 0.25, "the flood's pool lies on the footpath (%.3f m, footpath 0.15 m)" % pool_y)
			assert_near(xf.origin.y, 4.1, 1e-4, "the flood's glow is at its head")
		elif flat.distance_to(Vector2(10, 0)) < 0.01:
			assert_near(street.head_position(i).y, 8.9, 1e-4, "the chunk's own lamp is unchanged (ground 0)")
	assert_true(found, "the flood is a street light at its head")
	# At night both get a real light: the flood's FLOOD_GAIN times as strong with a gentler falloff (it
	# lights its works from 4 m), the street lamp's as before.
	street.step(0.1, WorldOrigin.to_scene(Vector2(15, 2), 2.0), 1.0)
	var flood_lit := false
	var lamp_lit := false
	for light in street.lights:
		if not light.visible:
			continue
		if light.position.distance_to(WorldOrigin.to_scene(Vector2(20, 5), 4.1 - 0.3)) < 0.01:
			flood_lit = true
			assert_near(light.light_energy, StreetLights.LIGHT_ENERGY * RoadWorksLayer.FLOOD_GAIN, 1e-4, "the work light's real light is %.1f times a street lamp's" % RoadWorksLayer.FLOOD_GAIN)
			assert_near(light.omni_attenuation, RoadWorksLayer.FLOOD_FALLOFF, 1e-4, "and falls off more gently")
		elif light.position.distance_to(WorldOrigin.to_scene(Vector2(10, 0), 8.9 - 0.3)) < 0.01:
			lamp_lit = true
			assert_near(light.light_energy, StreetLights.LIGHT_ENERGY, 1e-4, "the street lamp's real light is unchanged")
			assert_near(light.omni_attenuation, StreetLights.ATTENUATION, 1e-4, "its falloff too")
	assert_true(flood_lit and lamp_lit, "both have a real light at night (flood %s, lamp %s)" % [flood_lit, lamp_lit])
	wiring.set_extra_lamps(RoadWorksLayer.FLOOD_KEY, PackedVector3Array(), PackedColorArray())
	wiring._refresh_lamps(Vector2.ZERO)
	assert_eq(wiring.environment.street_lights.lamps.size(), 1, "the floods go when the sites go; the chunk's lamp stays")
	wiring.environment.free()
	wiring.free()
	return true


## No parked vehicle stands in the works: a footprint in the closed band or the cones' lead-in is
## closed (the site's own geometry, any heading), the open lane and the kerb past the works are not;
## a spot there gets no vehicle, and one parked there before the site was planned is taken away
## unless it was moved off its spot (the player's to keep).
func test_no_parked_vehicle_stands_in_the_works() -> bool:
	var s := _lane_site()
	var half := Vector2(0.9, 2.2)
	var mid_u := (s.band.x + s.band.y) * 0.5
	var along := s.yaw()
	assert_true(s.overlaps(s.point(0.0, mid_u), along, half), "a car along the closed lane is in it")
	assert_true(s.overlaps(s.point(s.upstream * (s.length / 2.0 + RoadWorks.TAPER * 0.5), mid_u), along, half), "and one on the cones' lead-in")
	assert_true(s.overlaps(s.point(0.0, s.band.x - 1.6), along + PI / 2.0, half), "a car across the open lane with its nose in the band")
	assert_false(s.overlaps(s.point(0.0, s.band.x - 1.6), along, half), "a car along the open lane beside the barriers is not")
	assert_false(s.overlaps(s.point(-s.upstream * (s.length / 2.0 + 6.0), mid_u), along, half), "nor one at the kerb past the works' far end")
	var p := _pavement_site()
	assert_true(p.overlaps(p.point(0.0, (p.band.x + p.band.y) * 0.5), p.yaw(), half), "a car on the closed footpath is in it")
	assert_false(p.overlaps(p.point(0.0, p.band.x - 2.0), p.yaw(), half), "a car in the kerb lane beside a closed footpath is not")
	# The layer answers for every planned site; the parked vehicles ask it.
	var layer := RoadWorksLayer.new()
	layer.sites[s.id] = s
	var parked := ParkedVehicles.new()
	parked.keep_clear = layer.closed_footprint
	var holder := Node3D.new()
	root.add_child(holder)
	var places: Array[Vector2] = [s.point(0.0, mid_u), s.point(0.0, s.band.x - 3.6), s.point(4.0, mid_u)]
	var names: Array[StringName] = [&"in_lane", &"open_lane", &"moved"]
	for k in 3:
		var spot := ParkingSpots.Spot.new()
		spot.id = names[k]
		spot.variant = &"hatchback"
		spot.point = places[k]
		spot.yaw = along
		spot.state = &"ready"
		parked.spots.append(spot)
		var v := Vehicle.create(&"hatchback", names[k])
		# The third was parked in the lane too, then driven 9 m on (it is not at its spot).
		var stand := places[k] if k < 2 else places[k] + s.dir * 9.0
		v.place(WorldOrigin.to_scene(stand, 0.0), along)
		holder.add_child(v)
		parked.vehicles[names[k]] = v
	assert_true(parked._ground_at(parked.spots[0]) == null, "the closed spot gets no vehicle")
	assert_eq(int(parked.stats["closed"]), 1, "counted as closed")
	assert_eq(parked.evict_closed(), 1, "the one parked in the lane before the site is taken away")
	assert_false(parked.vehicles.has(&"in_lane"), "it is gone")
	assert_true(parked.vehicles.has(&"open_lane") and parked.vehicles.has(&"moved"), "the one outside and the one moved off its spot stay")
	parked.keep_clear = Callable()
	assert_eq(parked.evict_closed(), 0, "with no works nothing is closed")
	holder.queue_free()
	parked.free()
	layer.free()
	await wait_frames(2)
	return true


func test_works_keep_clear_of_parking_spots() -> bool:
	var layout := streets()
	var half := Vector2(0.9, 2.2)
	var tried := 0
	var lanes := 0
	for cx in range(0, 10):
		for cz in range(0, 10):
			var cell := Vector2i(cx, cz)
			var square := Rect2(layout.bounds.position + Vector2(cell) * 250.0, Vector2(250, 250))
			var list := RoadWorks.for_chunk(layout, cell, square)
			if list.is_empty():
				continue
			tried += 1
			var s := list[0]
			# A car's spot at the kerb where the works would stand (given 30 m away, as spots are).
			var spot := ParkingSpots.Spot.new()
			spot.id = &"own"
			spot.variant = &"hatchback"
			spot.point = s.point(0.0, s.half_width - ParkingSpots.KERB_INSET)
			spot.near = spot.point + s.dir * 30.0
			spot.yaw = s.yaw()
			spot.state = &"ready"
			var spots: Array[ParkingSpots.Spot] = [spot]
			if s.kind == &"lane":
				lanes += 1
				assert_true(s.overlaps(spot.point, spot.yaw, half), "the car at the kerb would stand in the closed lane")
			var zones := RoadWorksLayer.spot_zones(spots, square.grow(100.0))
			assert_true(zones.size() == 1 and Vector2(zones[0].x, zones[0].y) == spot.point and zones[0].z == RoadWorksLayer.SPOT_KEEP, "a resolved spot keeps works off its kerb point")
			for m in RoadWorks.for_chunk(layout, cell, square, zones):
				assert_true(m.id != s.id, "the works went elsewhere in the chunk")
				assert_false(m.overlaps(spot.point, spot.yaw, half), "and not onto the spot")
				var ext := m.extent()
				var near := Geometry2D.get_closest_point_to_segment(spot.point, m.point(ext.x, 0.0), m.point(ext.y, 0.0))
				var away := Geometry2D.get_closest_point_to_segment(spot.point, m.point(ext.x, m.band.y + 1.0), m.point(ext.y, m.band.y + 1.0))
				assert_true(minf(near.distance_to(spot.point), away.distance_to(spot.point)) >= RoadWorksLayer.SPOT_KEEP, "the moved works keep %.0f m from the spot" % RoadWorksLayer.SPOT_KEEP)
			# The layer does not build a site whose spot resolved while it was being planned.
			var layer := RoadWorksLayer.new()
			var parked := ParkedVehicles.new()
			parked.spots = spots
			layer.parked = parked
			if s.kind == &"lane":
				assert_true(layer.on_a_spot(s), "a site planned over a resolved spot gives way")
			spot.state = &"new"
			assert_false(layer.on_a_spot(s), "a spot not resolved yet has no kerb point to give way to")
			var given := RoadWorksLayer.spot_zones(spots)
			assert_true(given.size() == 1 and Vector2(given[0].x, given[0].y) == spot.near, "it keeps works off the point it was given")
			assert_eq(RoadWorksLayer.spot_zones(spots, Rect2(spot.near + Vector2(500, 500), Vector2(10, 10))).size(), 0, "spots outside the chunk's surroundings are left out")
			spot.state = &"off_map"
			assert_eq(RoadWorksLayer.spot_zones(spots).size(), 0, "a spot off the map keeps nothing clear")
			parked.free()
			layer.free()
	assert_true(tried >= 3 and lanes >= 1, "tried on %d sites, %d of them lane sites" % [tried, lanes])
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
