extends SceneTree
## Counts the bridge name boards and public place name plates the whole regional world would draw
## (decisions G-570 to G-573), with the same code the chunk builds run:
##
##     godot --headless --path . --audio-driver Dummy --script res://tests/tools/name_boards_audit.gd
##
## Bridges: `BridgeBoards.for_square` over every tile (its layout reaches 300 m past the edges, so
## boards at tile borders de-duplicate as in the game); chain entries are counted per entry point.
## Plates: `PlacePlates.for_square` for every chunk holding a stored public name (buildings and water
## of that chunk). Board spots blocked by a building or water are found only in the chunk build
## (`NameBoards.add_bridge`), so bridge boards here are before that last check.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var source := RegionalWorldSource.new()
	var err := source.open()
	if err != "":
		printerr(err)
		quit(1)
		return
	var layouts := CityLayouts.create(source)
	var tamil := RoadNamesTa.shared()
	var bridge_stats: Dictionary[String, int] = {}
	var boards := 0
	var boards_ta := 0
	var names: Dictionary[String, int] = {}
	for tile: Vector2i in source.tiles:
		var layout := layouts.tile_layout(tile)
		var res := BridgeBoards.for_square(layout, source.tile_rect(tile), tamil)
		for k in res.stats:
			bridge_stats[k] = bridge_stats.get(k, 0) + res.stats[k]
		for b in res.boards:
			# --list=<name part>: where each board of those bridges stands (for screenshots).
			for arg in OS.get_cmdline_user_args():
				if arg.begins_with("--list=") and b.name_en.contains(arg.trim_prefix("--list=")):
					print("board %s at=(%.1f, %.1f) normal=(%.2f, %.2f) left=%s ta=%s" % [b.name_en, b.position.x, b.position.y, b.normal.x, b.normal.y, b.left, b.name_ta])
			boards += 1
			boards_ta += 1 if b.name_ta != "" else 0
			names[b.name_en] = names.get(b.name_en, 0) + 1
	print("bridges boards=%d with_tamil=%d distinct_names=%d stats=%s" % [boards, boards_ta, names.size(), bridge_stats])
	var top: Array[String] = []
	top.assign(names.keys())
	top.sort_custom(func(a: String, b: String) -> bool: return names[a] > names[b])
	for n: String in top.slice(0, 25):
		print("  %3d %s" % [names[n], n])
	# Plates.
	var table := SignCategories.shared()
	var by_cell: Dictionary[Vector2i, bool] = {}
	var stored: Dictionary[String, int] = {}
	for tile: Vector2i in source.tiles:
		var t := source.tile_detail(tile)
		for s in t.signs:
			if (s.flags & DetailTile.SF_PUBLIC_NAME) != 0 and table.is_public(s.category):
				by_cell[t.cell_of(s.position)] = true
				var key := str(table.get_item(s.category).get("key", ""))
				stored[key] = stored.get(key, 0) + 1
	var plate_stats: Dictionary[String, int] = {}
	var plates_ta := 0
	var plates := 0
	for cell: Vector2i in by_cell:
		if not source.cells.has(cell):
			plate_stats["outside_chunks"] = plate_stats.get("outside_chunks", 0) + 1
			continue
		var detail := source.detail_for(cell)
		var chunk := source.read_chunk(cell)
		ChunkBuilder.apply_detail(chunk, cell, detail, null, table)
		var signs: Array[DetailTile.SignSpot] = []
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				var d := source.detail_for(cell + Vector2i(dx, dz))
				if d != null:
					signs.append_array(d.signs_in(cell + Vector2i(dx, dz)))
		var layout := layouts.layout_for(cell)
		var square := Rect2(source.get_grid_origin() + Vector2(cell) * source.get_chunk_size(), Vector2.ONE * source.get_chunk_size())
		var water := WaterMeshes.gather(chunk.areas, layout.water_in(cell), square)
		var res := PlacePlates.for_square(signs, square, layout, chunk.buildings, StreetFurniture.building_boxes(chunk.buildings), water, table)
		for k in res.stats:
			plate_stats[k] = plate_stats.get(k, 0) + res.stats[k]
		for p in res.plates:
			for arg in OS.get_cmdline_user_args():
				if arg.begins_with("--list=") and p.name_en.contains(arg.trim_prefix("--list=")):
					print("plate %s / %s %s at=(%.1f, %.1f) normal=(%.2f, %.2f) wall=%s y=%.1f" % [p.name_en, p.name_ta, p.category, p.position.x, p.position.y, p.normal.x, p.normal.y, p.on_wall, p.centre_y])
			plates += 1
			plates_ta += 1 if p.name_ta != "" else 0
	print("plates stored=%s" % stored)
	print("plates drawn=%d with_tamil=%d cells=%d stats=%s" % [plates, plates_ta, by_cell.size(), plate_stats])
	quit(0)
