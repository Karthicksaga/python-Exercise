extends SceneTree
## City-wide audit of plants in the road (G-791, the owner's complaint of 29 Nov: "in some places the
## trees are in the road"). Builds every chunk of the map with the game's own `ChunkBuilder.build` and
## counts each planted trunk (`ChunkBuilder.Build.spots`: trees, palms, shrubs, grass; each with
## its source `TreeSpot.origin`) standing inside a DRAWN carriageway: the road mesh is a ribbon of
## `Road.width`, so the test is the exact half width, margin 0 (trunk radius ignored), on every
## road that is not a footway, not in a tunnel and not a raised deck above the plant. The railway
## corridor is not this tool's (see `obstruction_props_audit.gd`).
##
##     godot --headless --audio-driver Dummy --path . --script res://tests/tools/road_plants_audit.gd \
##       -- --out=file.json [--net=0|1] [--sample=N] [--tiles=3_5,3_6] [--max=400] [--cells=x_z,x_z]
##
## --net=0 builds without the clearway net (`Kit.clearway = null`): the sources' own rules alone.
## --sample=N: about one chunk in N. Output: counts per origin and in total, and every case with
## its coordinates (world metres) and the nearest road's id, kind and width.

const CITY_PATH := "res://src/game_world/city/city_world.tscn"

var _counts: Dictionary = {}
var _cases: Array[Dictionary] = []


func _initialize() -> void:
	_run.call_deferred()


func _arg(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name):
			return a.trim_prefix("--%s=" % name)
	return fallback


func _bump(key: String, by: int = 1) -> void:
	_counts[key] = int(_counts.get(key, 0)) + by


## The road whose drawn carriageway holds `p` (trunk in the tar), or null.
static func road_at(layout: CityLayout, p: Vector2) -> Road:
	for code in layout.segments_in(Rect2(p, Vector2.ZERO).grow(CityLayout.MAX_HALF_WIDTH + 1.0)):
		var road := layout.roads[code >> 16]
		if road.kind == &"footway" or road.tunnel:
			continue
		var i := code & 0xffff
		var a := road.points[i]
		var ab := road.points[i + 1] - a
		var len2 := ab.length_squared()
		if len2 < 1e-9:
			continue
		var u := clampf((p - a).dot(ab) / len2, 0.0, 1.0)
		if (a + ab * u).distance_to(p) >= road.width / 2.0:
			continue
		if road.is_raised() and road.height_at(i, u) >= Clearway.RAISED:
			continue
		return road
	return null


func _run() -> void:
	await process_frame
	var out_path := _arg("out", "")
	var net := _arg("net", "1") == "1"
	var sample := int(_arg("sample", "0"))
	var limit := int(_arg("max", "100000"))
	var source := RegionalWorldSource.new()
	var err := source.open()
	if err != "":
		printerr(err)
		quit(1)
		return
	var city: Node3D = (load(CITY_PATH) as PackedScene).instantiate()
	root.add_child(city)
	await city.call("setup", source)
	var streamer := city.get("streamer") as ChunkStreamer
	streamer.set_process(false)
	streamer.set_physics_process(false)
	var kit := streamer.kit
	kit.rail_index = RailIndex.build(RailNetwork.load_file(), source.get_grid_origin(), source.get_chunk_size())
	if not net:
		kit.clearway = null
	var cells: Array[Vector2i] = []
	var wanted_cells := _arg("cells", "")
	if wanted_cells != "":
		for c in wanted_cells.split(","):
			var xy := c.split("_")
			cells.append(Vector2i(int(xy[0]), int(xy[1])))
	else:
		var tiles: Array[Vector2i] = []
		var wanted := _arg("tiles", "")
		if wanted != "":
			for t in wanted.split(","):
				var xy := t.split("_")
				tiles.append(Vector2i(int(xy[0]), int(xy[1])))
		else:
			tiles.assign(source.tiles.keys())
			tiles.sort()
		for tile in tiles:
			for cx in range(tile.x * source.tile_chunks, (tile.x + 1) * source.tile_chunks):
				for cz in range(tile.y * source.tile_chunks, (tile.y + 1) * source.tile_chunks):
					if posmod(cx * 7 + cz * 13, maxi(1, sample)) == 0 and source.cells.has(Vector2i(cx, cz)):
						cells.append(Vector2i(cx, cz))
	if cells.size() > limit:
		cells.resize(limit)
	print("road_plants_audit: %d chunks, net %s" % [cells.size(), net])
	var started := Time.get_ticks_msec()
	var built := 0
	for cell in cells:
		var out := ChunkBuilder.build(kit, cell)
		if out.error != "" or out.view == null:
			continue
		built += 1
		var layout := kit.layouts.layout_for(cell)
		for s in out.spots:
			_bump("n:plants")
			var road := road_at(layout, s.position)
			if road == null:
				continue
			var key := "%s" % [s.origin]
			_bump("road:" + key)
			_bump("road:all")
			if _cases.size() < 5000:
				_cases.append({"origin": String(s.origin), "species": String(s.species), "x": snappedf(s.position.x, 0.1), "z": snappedf(s.position.y, 0.1), "cell": [cell.x, cell.y], "road": road.id, "kind": String(road.kind), "width": snappedf(road.width, 0.1)})
		for body in out.bodies:
			body.free()
		if out.tree_batch != null and out.tree_batch.get_parent() == null:
			out.tree_batch.free()
		out.view.free()
		if built % 50 == 0:
			print("road_plants_audit: %d built, %.0f s, in the road so far %d" % [built, (Time.get_ticks_msec() - started) / 1000.0, int(_counts.get("road:all", 0))])
			await process_frame
	var result := {"net": net, "sample": sample, "chunks": built, "seconds": (Time.get_ticks_msec() - started) / 1000.0, "counts": _counts, "cases": _cases}
	print("road_plants_audit total: chunks %d, %s" % [built, JSON.stringify(_counts)])
	if out_path != "":
		var f := FileAccess.open(out_path, FileAccess.WRITE)
		f.store_string(JSON.stringify(result, " "))
		f.close()
	quit(0)
