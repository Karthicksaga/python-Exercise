extends SceneTree
## Every station's solids against every track's train space (`RailEnvelope`, G-2401): each drawn
## platform's whole built geometry (deck, ramps, shelter, footbridge, stairs, office, boards), the
## overhead masts round it, and the mapped OSM platforms the chunks draw. One line per fault, then
## totals. Headless:
##     godot --headless --audio-driver Dummy --path . --script res://tests/tools/station_envelope_audit.gd

const Envelope := preload("res://src/rail/rail_envelope.gd")
## A touch smaller than this is the tolerance of a curve's chords, metres.
const SLACK := 0.03
const STEP := 0.45


func _initialize() -> void:
	var verbose := not OS.get_cmdline_user_args().has("--quiet")
	var net := RailNetwork.load_file()
	var env := Envelope.build(net)
	var list := StationLayout.platforms(net)
	var bad_platforms := 0
	var stations := {}
	var bad_stations := {}
	var on_track := {"deck": 0, "low": 0, "high": 0}
	for p in list:
		stations[p.station.name] = true
		var kit := StationKit.new(p)
		var halves: Array[float] = []
		for sv in p.services:
			halves.append(45.0)
		kit.build_platform(halves)
		var worst := {"deck": 0.0, "low": 0.0, "high": 0.0}
		var where := {}
		for mb: MeshBuilder in [kit.opaque, kit.cut]:
			for i in range(0, mb.indices.size(), 3):
				_triangle(env, kit.centre, p.base(), mb.positions[mb.indices[i]], mb.positions[mb.indices[i + 1]], mb.positions[mb.indices[i + 2]], worst, where)
		var any := false
		for k: String in worst:
			if float(worst[k]) > SLACK:
				on_track[k] = int(on_track[k]) + 1
				any = true
		if any:
			bad_platforms += 1
			bad_stations[p.station.name] = true
			if verbose:
				print("  FAULT %s %s: deck %.2f, low %.2f, high %.2f m into a train's space; at %s" % [p.key, p.station.name, worst["deck"], worst["low"], worst["high"], JSON.stringify(where)])
	var served := {}
	for p in list:
		served[p.station.name] = true
	print("envelope_audit: %d platforms at %d stations; %d platforms (%d stations) intrude: deck %d, up to 3 m %d, above %d" % [list.size(), stations.size(), bad_platforms, bad_stations.size(), on_track["deck"], on_track["low"], on_track["high"]])
	_masts(net, env, list, verbose)
	_mapped(env, list, verbose)
	quit(0)


func _triangle(env: Envelope, centre: Vector2, base: float, a: Vector3, b: Vector3, c: Vector3, worst: Dictionary, where: Dictionary) -> void:
	var n := maxi(1, ceili(maxf(a.distance_to(b), maxf(b.distance_to(c), c.distance_to(a))) / STEP))
	n = mini(n, 60)
	for i in n + 1:
		for j in n + 1 - i:
			var q := a + (b - a) * (float(i) / n) + (c - a) * (float(j) / n)
			var d := env.intrusion(Vector2(q.x, q.z) + centre, q.y)
			if d <= 0.0:
				continue
			var h := q.y - base
			var k := "deck" if h <= 0.93 else ("low" if h <= 3.0 else "high")
			if d > float(worst[k]):
				worst[k] = d
				where[k] = [snappedf(q.x + centre.x, 0.1), snappedf(q.z + centre.y, 0.1), snappedf(h, 0.1)]


## Mast feet (the overhead line's, over the whole network) standing on a platform deck.
func _masts(net: RailNetwork, env: Envelope, list: Array[StationLayout.Platform], verbose: bool) -> void:
	var origin := Vector2(-20000, -40000)
	var index := RailIndex.build(net, origin, 250.0)
	var decks := _decks(list)
	for tile_poly in _mapped_pieces(env, list, true):
		decks.append(tile_poly)
	if index.has_method(&"set_decks"):
		index.call(&"set_decks", decks)
	var cells: Dictionary[Vector2i, bool] = {}
	for p in list:
		for c in index.cells_near(p.world(0.0, p.middle()), 120.0):
			cells[c] = true
	var total := 0
	var on_deck := 0
	var in_space := 0
	var boxes: Array[Rect2] = []
	for d in decks:
		boxes.append(Clearway.box_of(d))
	for cell in cells:
		var built := RailGeometry.build(index, cell, null, true)
		if built.ohe == null:
			continue
		# A mast's plinth is the only thing of the overhead line that stands on the ground.
		var verts: PackedVector3Array = built.ohe.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var seen := {}
		for v in verts:
			if v.y > 0.2 or v.y < -0.01:
				continue
			var q := Vector2(v.x, v.z) + built.centre
			var key := Vector2i((q / 0.8).round())
			if seen.has(key):
				continue
			seen[key] = true
			total += 1
			if env.intrusion(q, 1.0) > SLACK:
				in_space += 1
			for k in decks.size():
				if boxes[k].has_point(q) and Geometry2D.is_point_in_polygon(q, decks[k]):
					on_deck += 1
					if verbose:
						print("  MAST on a platform at (%.0f, %.0f)" % [q.x, q.y])
					break
	print("envelope_audit: %d mast foot corners near stations; %d on a platform, %d in a train's space" % [total, on_deck, in_space])


func _decks(list: Array[StationLayout.Platform]) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for p in list:
		if not p.elevated():
			out.append(StationLayout._deck_outline(p, 0.0))
	return out


## The mapped rail platforms as the chunks draw them (`clipped`) or as the data has them.
func _mapped_pieces(env: Envelope, list: Array[StationLayout.Platform], clipped: bool) -> Array[PackedVector2Array]:
	var src := CityTestKit.regional()
	var drawn := _decks(list)
	var out: Array[PackedVector2Array] = []
	for tile: Vector2i in src.tiles.keys():
		var t := src.tile_detail(tile)
		if t == null or not t.ok():
			continue
		var outlines: Array[PackedVector2Array] = []
		var size := src.get_chunk_size()
		var cells: Dictionary[Vector2i, bool] = {}
		for li: DetailTile.LineFeature in t.lines:
			if li.kind == &"platform":
				for i in li.points.size() - 1:
					var u := (li.points[i + 1] - li.points[i]).normalized()
					var n := Vector2(-u.y, u.x) * DetailMeshes.PLATFORM_HALF
					outlines.append(PackedVector2Array([li.points[i] + n, li.points[i + 1] + n, li.points[i + 1] - n, li.points[i] - n]))
		for z: DetailTile.Zone in t.zones:
			if z.kind == &"platform":
				outlines.append(z.outline)
		for o in outlines:
			var meta := DetailMeshes.new()
			meta.station_decks = drawn
			if meta.has_method(&"rail_platform_pieces"):
				if clipped:
					meta.set(&"envelope", env)
					for piece: PackedVector2Array in meta.call(&"rail_platform_pieces", o):
						out.append(piece)
				elif not bool(meta.call(&"_drawn_by_station", o)):
					out.append(o)
			elif not meta._drawn_by_station(o):
				out.append(o)
	return out


func _mapped(env: Envelope, list: Array[StationLayout.Platform], verbose: bool) -> void:
	for clipped: bool in [false, true]:
		var pieces := _mapped_pieces(env, list, clipped)
		var bad := 0
		for poly in pieces:
			var worst := 0.0
			var faces := Geometry2D.triangulate_polygon(poly)
			var dummy := {"deck": 0.0, "low": 0.0, "high": 0.0}
			var where := {}
			for i in range(0, faces.size(), 3):
				var a := poly[faces[i]]
				var b := poly[faces[i + 1]]
				var c := poly[faces[i + 2]]
				_triangle(env, Vector2.ZERO, 0.0, Vector3(a.x, 0.9, a.y), Vector3(b.x, 0.9, b.y), Vector3(c.x, 0.9, c.y), dummy, where)
			worst = float(dummy["deck"])
			if worst > SLACK:
				bad += 1
				if verbose and clipped:
					print("  MAPPED platform %.2f m into a train's space at %s" % [worst, JSON.stringify(where)])
		print("envelope_audit: mapped platforms %s: %d pieces, %d intrude" % ["as drawn now" if clipped else "as mapped", pieces.size(), bad])
