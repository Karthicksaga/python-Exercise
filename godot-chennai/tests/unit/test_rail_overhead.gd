extends TestCase
## The overhead line (masts, contact and messenger wires, portal gantries) and the raised
## pantographs: spacing, heights, one draw call per chunk, the Low cap.

const WIRE_Y := RailGeometry.RAIL_TOP + RailGeometry.CONTACT


func _index(lines: Array, kind: String = "main", heights: float = 0.0) -> RailIndex:
	var idx := RailIndex.new()
	idx.chunk_size = 250.0
	idx.grid_origin = Vector2.ZERO
	var id := 1
	for l: Variant in lines:
		var pts: PackedVector2Array = l
		var hs := PackedFloat32Array()
		if heights > 0.0:
			for i in pts.size():
				hs.append(heights)
		idx._add(id, kind, pts, hs)
		id += 1
	return idx


## Every chunk of `idx` built; returns [full triangles, lite triangles, vertices of the full build in world space].
func _build_all(idx: RailIndex, lite: bool) -> Dictionary:
	var tris := 0
	var verts := PackedVector3Array()
	var surfaces_ok := true
	var mat := RailMaterials.create()
	for cell: Vector2i in idx.pieces.keys():
		var built := RailGeometry.build(idx, cell, mat.track, true, false, lite, mat.ohe)
		tris += built.ohe_triangles
		if built.ohe == null:
			continue
		if built.ohe.get_surface_count() != 1:
			surfaces_ok = false
		var arrays := built.ohe.surface_get_arrays(0)
		var vs: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var c := built.centre
		for v in vs:
			verts.append(Vector3(v.x + c.x, v.y, v.z + c.y))
	return {"tris": tris, "verts": verts, "one_surface": surfaces_ok}


func _straight() -> PackedVector2Array:
	return PackedVector2Array([Vector2(10, 40), Vector2(10, -460)])


func test_masts_stand_every_50_metres() -> bool:
	assert_eq(RailGeometry.MAST_EVERY, 50.0, "mast spacing constant")
	var idx := _index([_straight()])
	var stations: Array[float] = []
	for cell: Vector2i in idx.pieces.keys():
		for item: Variant in idx.pieces[cell] as Array:
			for s in RailGeometry.mast_stations(item as RailIndex.Piece):
				stations.append(s)
	stations.sort()
	assert_true(stations.size() >= 9, "a 500 m line has about ten masts (%d)" % stations.size())
	var worst := 0.0
	for i in range(1, stations.size()):
		var gap := stations[i] - stations[i - 1]
		if gap > 0.01:  # a mast on a chunk border belongs to both pieces
			worst = maxf(worst, absf(gap - 50.0))
	assert_near(worst, 0.0, 0.01, "neighbouring masts 50 m apart")
	return true


func test_contact_wire_is_level_at_5_5_m_and_the_messenger_sags() -> bool:
	var built := _build_all(_index([_straight()]), false)
	var verts: PackedVector3Array = built["verts"]
	var contact := 0
	var below_contact := 0
	for v in verts:
		if absf(v.y - WIRE_Y) < 0.001:
			contact += 1
		if v.y > RailGeometry.RAIL_TOP + 4.0 and v.y < WIRE_Y - 0.08:
			below_contact += 1
	assert_true(contact >= 40, "contact wire vertices at %.2f m (%d)" % [WIRE_Y, contact])
	assert_eq(below_contact, 0, "nothing hangs below the contact wire (the pantograph passes)")
	assert_near(RailGeometry.messenger_height(0.0), RailGeometry.CATENARY, 1e-6, "messenger at the mast is at 6.9 m")
	assert_near(RailGeometry.messenger_height(25.0), RailGeometry.CONTACT + RailGeometry.SAG_MIN, 1e-6, "messenger sags to 0.3 m above the contact wire")
	assert_true(absf(RailGeometry.stagger(0.0)) <= RailGeometry.STAGGER + 1e-6 and RailGeometry.stagger(0.0) * RailGeometry.stagger(50.0) < 0.0, "the contact wire zig-zags between masts")
	return true


func test_one_draw_call_per_chunk_and_a_triangle_budget() -> bool:
	var full := _build_all(_index([_straight()]), false)
	assert_true(bool(full["one_surface"]), "every chunk's overhead line is one surface (one draw call)")
	var cells := _index([_straight()]).pieces.size()
	assert_true(int(full["tris"]) < 1500 * cells, "full overhead line stays light (%d triangles in %d chunks)" % [int(full["tris"]), cells])
	return true


func test_low_keeps_masts_and_one_wire_only() -> bool:
	var idx := _index([_straight()])
	var full := _build_all(idx, false)
	var lite := _build_all(idx, true)
	assert_true(int(lite["tris"]) > 0, "Low still draws masts and a wire (%d)" % int(lite["tris"]))
	assert_true(int(lite["tris"]) * 10 < int(full["tris"]) * 6, "Low is under 60 %% of the full line (%d vs %d)" % [int(lite["tris"]), int(full["tris"])])
	var messenger_seen := false
	for v: Vector3 in lite["verts"]:
		if v.y > WIRE_Y + 0.1 and v.y < RailGeometry.RAIL_TOP + RailGeometry.CATENARY - 0.2:
			messenger_seen = true
	assert_false(messenger_seen, "no messenger wire or droppers on Low")
	return true


func test_wires_follow_the_viaduct_height() -> bool:
	var built := _build_all(_index([_straight()], "elevated", 8.0), false)
	var verts: PackedVector3Array = built["verts"]
	var at_height := 0
	for v in verts:
		if absf(v.y - (8.0 + WIRE_Y)) < 0.001:
			at_height += 1
	assert_true(at_height >= 40, "contact wire 5.5 m over a viaduct deck 8 m up (%d vertices)" % at_height)
	return true


func test_a_portal_gantry_spans_the_middle_of_three_tracks() -> bool:
	var idx := _index([
		PackedVector2Array([Vector2(10, 40), Vector2(10, -460)]),
		PackedVector2Array([Vector2(14.5, 40), Vector2(14.5, -460)]),
		PackedVector2Array([Vector2(19, 40), Vector2(19, -460)]),
	])
	var built := _build_all(idx, false)
	var verts: PackedVector3Array = built["verts"]
	var left := INF
	var right := -INF
	var beam_height := false
	for v in verts:
		left = minf(left, v.x)
		right = maxf(right, v.x)
		if v.y > RailGeometry.RAIL_TOP + RailGeometry.CATENARY + 0.5 and absf(v.x - 14.5) < 0.2:
			beam_height = true
	assert_true(left < 10.0 - 2.0 and right > 19.0 + 2.0, "gantry masts stand outside all three tracks (%.1f to %.1f)" % [left, right])
	assert_true(beam_height, "a cross-beam above the messenger wire")
	return true


func test_the_raised_pantograph_head_rests_on_the_contact_wire() -> bool:
	for n: String in Pantograph.SPECS.keys():
		var mesh := Pantograph.build(float(Pantograph.SPECS[n]["roof"]))
		var vs: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var top := -INF
		for v in vs:
			top = maxf(top, v.y)
		assert_near(top, RailGeometry.CONTACT + 0.01, 0.02, "%s: head top meets the wire at %.2f m" % [n, RailGeometry.CONTACT])
		assert_true(mesh.get_surface_count() == 1, "%s: one surface" % n)
		assert_true(TrainModels.FORMATIONS.values().any(func(f: Array) -> bool: return f.has(n)), "%s runs in a formation" % n)
	return true


func test_real_chunks_with_track_have_wires() -> bool:
	var net := RailNetwork.load_file()
	if not assert_eq(net.error, "", "rail network loads"):
		return true
	var idx := RailIndex.build(net, Vector2.ZERO, 250.0)
	var mat := RailMaterials.create()
	var checked := 0
	var bare := 0
	for cell: Vector2i in idx.pieces.keys():
		var has_main := false
		for item: Variant in idx.pieces[cell] as Array:
			if (item as RailIndex.Piece).kind != "service" and (item as RailIndex.Piece).points.size() >= 3:
				has_main = true
		if not has_main:
			continue
		checked += 1
		var built := RailGeometry.build(idx, cell, mat.track, true, false, false, mat.ohe)
		if built.ohe_triangles == 0:
			bare += 1
		if checked >= 40:
			break
	assert_true(checked > 0, "chunks with main track found")
	assert_eq(bare, 0, "every sampled chunk with a main line has an overhead line")
	return true


func _fake_flyover(p: Vector2) -> PackedFloat32Array:
	# A deck 8 m up across the line between z = -250 and z = -230 (a flyover 20 m wide).
	return PackedFloat32Array([0.0, 8.0]) if p.y < -230.0 and p.y > -250.0 else PackedFloat32Array([0.0])


func test_wires_stop_short_under_a_flyover() -> bool:
	var idx := _index([_straight()])
	idx.deck_probe = _fake_flyover
	var built := _build_all(idx, false)
	var verts: PackedVector3Array = built["verts"]
	var inside := 0
	var near_before := 0
	for v in verts:
		if v.z < -230.6 and v.z > -249.4:
			inside += 1
		if v.z < -200.0 and v.z > -228.0 and absf(v.y - WIRE_Y) < 0.001:
			near_before += 1
	assert_eq(inside, 0, "no wire or mast under the flyover deck")
	assert_true(near_before > 0, "the wire runs up to the flyover")
	return true
