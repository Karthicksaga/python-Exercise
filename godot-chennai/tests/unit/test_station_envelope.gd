extends TestCase
## Nothing solid of a station stands in a train's space (G-2401; owner, 18 Dec 2026: platforms,
## pillars and masts on the tracks): every drawn platform's built geometry, the mapped platforms as
## the chunks cut them, the masts, and the cut itself.

## A curve's chords, metres.
const SLACK := 0.03


func test_the_cut_takes_the_tracks_out_of_a_platform() -> bool:
	var env := RailEnvelope.new()
	env.add_line(PackedVector2Array([Vector2(-50, 0), Vector2(50, 0)]), PackedFloat32Array())
	var pieces := env.clip_ground(PackedVector2Array([Vector2(-20, -6), Vector2(20, -6), Vector2(20, 6), Vector2(-20, 6)]))
	assert_eq(pieces.size(), 2, "a track down the middle leaves a platform each side")
	for piece in pieces:
		for q in piece:
			assert_true(absf(q.y) >= RailEnvelope.DECK_CUT - 0.01, "a corner %.2f m from the track" % absf(q.y))
	# A short siding wholly inside a wide deck is cut out too.
	var short := RailEnvelope.new()
	short.add_line(PackedVector2Array([Vector2(-3, 0), Vector2(3, 0)]), PackedFloat32Array())
	for piece in short.clip_ground(PackedVector2Array([Vector2(-20, -8), Vector2(20, -8), Vector2(20, 8), Vector2(-20, 8)])):
		assert_false(Geometry2D.is_point_in_polygon(Vector2.ZERO, piece), "the siding's ground is left open")
	return true


func test_no_drawn_station_reaches_into_any_tracks_train_space() -> bool:
	var net := RailNetwork.load_file()
	var env := RailEnvelope.build(net)
	var bad := PackedStringArray()
	var list := StationLayout.platforms(net)
	var halves: Array[float] = [45.0, 45.0, 45.0, 45.0]
	for p in list:
		var kit := StationKit.new(p)
		kit.build_platform(halves)
		var worst := 0.0
		for mb: MeshBuilder in [kit.opaque, kit.cut]:
			for i in range(0, mb.indices.size(), 3):
				worst = maxf(worst, env.triangle_intrusion(mb.positions[mb.indices[i]], mb.positions[mb.indices[i + 1]], mb.positions[mb.indices[i + 2]], kit.centre))
		if worst > SLACK:
			bad.append("%s %s %.2f" % [p.key, p.station.name, worst])
	assert_eq(bad, PackedStringArray(), "platforms reaching into a train's space")
	return true


func test_no_station_lost_its_only_platform() -> bool:
	var net := RailNetwork.load_file()
	var drawn := {}
	for p in StationLayout.platforms(net):
		drawn[p.station.name] = true
	var lost := PackedStringArray()
	for line in net.lines:
		for stop in line.stops:
			if not line.underground_at(stop.s) and not drawn.has(stop.name) and not lost.has(stop.name):
				lost.append(stop.name)
	assert_eq(lost, PackedStringArray(), "stations on the map with no platform")
	return true


func test_egmores_mapped_platforms_are_cut_clear_and_no_mast_stands_on_one() -> bool:
	var net := RailNetwork.load_file()
	var env := RailEnvelope.build(net)
	var src := CityTestKit.regional()
	var index := RailIndex.build(net, src.get_grid_origin(), src.get_chunk_size())
	var egmore := Vector2(5498.0, 708.0)
	var cell := index.cell_at(egmore)
	index.mapped_platforms = func(c: Vector2i) -> Array[PackedVector2Array]:
		return DetailMeshes.platform_outlines_around(src, index, c)
	var mapped := DetailMeshes.platform_outlines_around(src, index, cell)
	assert_true(mapped.size() > 0, "Egmore has mapped platforms")
	var dm := DetailMeshes.new()
	dm.envelope = env
	var worst := 0.0
	for outline in mapped:
		for piece in dm.rail_platform_pieces(outline):
			var faces := Geometry2D.triangulate_polygon(piece)
			for i in range(0, faces.size(), 3):
				var a := piece[faces[i]]
				var b := piece[faces[i + 1]]
				var c := piece[faces[i + 2]]
				worst = maxf(worst, env.triangle_intrusion(Vector3(a.x, 0.9, a.y), Vector3(b.x, 0.9, b.y), Vector3(c.x, 0.9, c.y), Vector2.ZERO))
	assert_true(worst <= SLACK, "a mapped platform %.2f m into a train's space" % worst)
	var on := 0
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var near := cell + Vector2i(dx, dz)
			var built := RailGeometry.build(index, near, null, true)
			if built.ohe == null:
				continue
			var decks := index.decks_around(near, 0.0)
			var verts: PackedVector3Array = built.ohe.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			for v in verts:
				# Only a mast's plinth and foot are at the ground.
				if v.y > 0.2 or v.y < -0.01:
					continue
				var q := Vector2(v.x, v.z) + built.centre
				for deck in decks:
					if Geometry2D.is_point_in_polygon(q, deck):
						on += 1
						break
	assert_eq(on, 0, "mast feet on a platform at Egmore")
	return true
