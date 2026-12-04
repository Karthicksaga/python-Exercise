extends RefCounted
## The body of `signage_audit.gd`, loaded once the autoloads exist (scripts that name `WorldOrigin`
## do not compile in a `--script` main loop before then).

const CITY_PATH := "res://src/game_world/city/city_world.tscn"


func _arg(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name):
			return a.trim_prefix("--%s=" % name)
		if a == "--%s" % name:
			return "1"
	return fallback


func run(tree: SceneTree) -> void:
	await tree.process_frame
	var sample := int(_arg("sample", "1"))
	var limit := int(_arg("max", "100000"))
	var every := _arg("all", "") == "1"
	var source := RegionalWorldSource.new()
	var err := source.open()
	if err != "":
		printerr(err)
		tree.quit(1)
		return
	var city: Node3D = (load(CITY_PATH) as PackedScene).instantiate()
	tree.root.add_child(city)
	await city.call("setup", source)
	var streamer := city.get("streamer") as ChunkStreamer
	streamer.set_process(false)
	streamer.set_physics_process(false)
	var kit := streamer.kit
	# --no-signage: the city as before G-930…G-933 (no signage, no transit or estimated stops).
	if _arg("no-signage", "") == "1":
		kit.signage = false
		kit.layouts.estimate_stops = false
	# --roads=Name|Name: signs along named main roads (name contains, any case), per km and chunk.
	if _arg("roads", "") != "":
		await _roads(tree, source, kit, _arg("roads", "").split("|"), int(_arg("max", "14")))
		tree.quit(0)
		return
	var tiles: Array[Vector2i] = []
	var wanted := _arg("tiles", "")
	if wanted != "":
		for t in wanted.split(","):
			var xy := t.split("_")
			tiles.append(Vector2i(int(xy[0]), int(xy[1])))
	else:
		tiles.assign(source.tiles.keys())
		tiles.sort()
	var total: Dictionary[String, int] = {}
	var detail: Dictionary[String, int] = {}
	var built := 0
	var usec := 0
	var max_usec := 0
	var max_surfaces := 0
	for tile in tiles:
		var index: WorldIndex = source.tiles.get(tile)
		if index == null:
			continue
		var rect := source.tile_rect(tile)
		var layout := kit.layouts.tile_layout(tile)
		var stops_by_cell: Dictionary[Vector2i, int] = {}
		for s in index.bus_stops:
			if rect.has_point(s.position):
				var c := source.cell_at(s.position)
				stops_by_cell[c] = stops_by_cell.get(c, 0) + 1
		var placed := 0
		for c: Vector2i in layout.shelters:
			if rect.has_point(source.get_grid_origin() + (Vector2(c) + Vector2(0.5, 0.5)) * source.get_chunk_size()):
				placed += (layout.shelters[c] as Array).size()
		var cells: Array[Vector2i] = []
		if every:
			for cx in range(tile.x * source.tile_chunks, (tile.x + 1) * source.tile_chunks):
				for cz in range(tile.y * source.tile_chunks, (tile.y + 1) * source.tile_chunks):
					if posmod(cx * 7 + cz * 13, maxi(1, sample)) == 0 and source.cells.has(Vector2i(cx, cz)):
						cells.append(Vector2i(cx, cz))
		else:
			for c: Vector2i in stops_by_cell:
				if source.cells.has(c):
					cells.append(c)
			for c: Vector2i in layout.shelters:
				if not stops_by_cell.has(c) and source.cells.has(c) and rect.has_point(source.get_grid_origin() + (Vector2(c) + Vector2(0.5, 0.5)) * source.get_chunk_size()):
					cells.append(c)
		var drawn := 0
		var empty_cells := 0
		var stop_cells := 0
		for cell in cells:
			if built >= limit:
				break
			var out := ChunkBuilder.build(kit, cell)
			if out.error != "" or out.view == null:
				continue
			built += 1
			usec += out.usec
			max_usec = maxi(max_usec, out.usec)
			max_surfaces = maxi(max_surfaces, out.surfaces)
			drawn += out.furniture.shelters.size()
			if stops_by_cell.has(cell):
				stop_cells += 1
				if out.furniture.shelters.is_empty():
					empty_cells += 1
			# --list=kind[,kind]: where those boards stand, and a camera spot for city_shot (--at, --view).
			var listed := _arg("list", "")
			if listed != "" and out.signage != null:
				for b in out.signage.boards:
					if listed.split(",").has(String(b.kind)):
						var eye := b.at + b.normal * 10.0
						print("board %s at=(%.1f, %.1f) n=(%.2f, %.2f) w=%.1f ta=%s en=%s art=%d shot=--at=%.1f,%.1f,%.3f" % [b.kind, b.at.x, b.at.y, b.normal.x, b.normal.y, b.width, b.text_ta, b.text_en, b.art, eye.x, eye.y, atan2(b.normal.x, b.normal.y)])
			for k in out.detail:
				if k.begins_with("sign") or k == "usec_signage" or k.begins_with("stop") or k.begins_with("shelter") or k == "name_board_texels":
					detail[k] = detail.get(k, 0) + out.detail[k]
			out.view.free()
			for b in out.bodies:
				b.free()
		var in_data := 0
		for c: Vector2i in stops_by_cell:
			in_data += stops_by_cell[c]
		print("tile %d_%d stops_in_data=%d stop_chunks=%d layout_shelters=%d drawn_shelters=%d stop_chunks_without_shelter=%d" % [tile.x, tile.y, in_data, stop_cells, placed, drawn, empty_cells])
		total["stops_in_data"] = total.get("stops_in_data", 0) + in_data
		total["layout_shelters"] = total.get("layout_shelters", 0) + placed
		total["drawn_shelters"] = total.get("drawn_shelters", 0) + drawn
		total["stop_chunks"] = total.get("stop_chunks", 0) + stop_cells
		total["stop_chunks_without_shelter"] = total.get("stop_chunks_without_shelter", 0) + empty_cells
		if built >= limit:
			break
	print("total %s" % total)
	var keys: Array[String] = []
	keys.assign(detail.keys())
	keys.sort()
	for k in keys:
		print("  detail %s = %d" % [k, detail[k]])
	print("built %d chunks, mean %.1f ms, worst %.1f ms, worst surfaces %d" % [built, usec / 1000.0 / maxf(1.0, built), max_usec / 1000.0, max_surfaces])
	tree.quit(0)


const ROAD_KINDS: Array[StringName] = [&"hoarding", &"rooftop", &"flyover", &"paint", &"shop", &"gantry", &"street", &"stop", &"flex", &"kiosk", &"pole_banner", &"pillar", &"road_name"]
## Boards within this many metres of the named road count as on it.
const ROAD_REACH := 60.0


func _roads(tree: SceneTree, source: RegionalWorldSource, kit: ChunkBuilder.Kit, names: PackedStringArray, per_road: int) -> void:
	var today := FileWorldSource.new()
	if today.open() != "":
		return
	var all_roads := today.loaded_roads()
	var size := source.get_chunk_size()
	var origin := source.get_grid_origin()
	for name in names:
		var roads: Array[Road] = []
		var labels: Dictionary[String, bool] = {}
		for r in all_roads.roads:
			if r.name.containsn(name) and r.is_main():
				roads.append(r)
				labels[r.name] = true
		# Chunks along the road, in order, with the road's length inside each.
		var length_in: Dictionary[Vector2i, float] = {}
		var order: Array[Vector2i] = []
		for r in roads:
			for i in r.points.size() - 1:
				var mid := (r.points[i] + r.points[i + 1]) * 0.5
				var c := source.cell_at(mid)
				if not source.cells.has(c):
					continue
				if not length_in.has(c):
					order.append(c)
				length_in[c] = length_in.get(c, 0.0) + r.points[i].distance_to(r.points[i + 1])
		var picked: Array[Vector2i] = []
		var stride := maxf(1.0, float(order.size()) / maxf(1.0, per_road))
		var f := 0.0
		while int(f) < order.size() and picked.size() < per_road:
			picked.append(order[int(f)])
			f += stride
		var counts: Dictionary[StringName, int] = {}
		var km := 0.0
		var bare := 0
		var no_hoarding := 0
		var line := ""
		for cell in picked:
			var out := ChunkBuilder.build(kit, cell)
			if out.error != "" or out.view == null:
				continue
			var rect := Rect2(origin + Vector2(cell) * size, Vector2(size, size)).grow(ROAD_REACH)
			var here: Dictionary[StringName, int] = {}
			if out.signage != null:
				for b in out.signage.boards:
					if _near_road(roads, b.at, rect):
						here[b.kind] = here.get(b.kind, 0) + 1
						if _arg("list", "").split(",").has(String(b.kind)):
							var eye := b.at + b.normal * 12.0
							print("board %s at=(%.1f, %.1f) n=(%.2f, %.2f) w=%.1f ta=%s en=%s art=%d shot=--at=%.1f,%.1f,%.3f" % [b.kind, b.at.x, b.at.y, b.normal.x, b.normal.y, b.width, b.text_ta, b.text_en, b.art, eye.x, eye.y, atan2(b.normal.x, b.normal.y)])
			var signs := 0
			for k: StringName in here:
				counts[k] = counts.get(k, 0) + here[k]
				if k != &"stop_ad" and k != &"stop_header" and k != &"route":
					signs += here[k]
			km += length_in[cell] / 1000.0
			if signs == 0:
				bare += 1
			if here.get(&"hoarding", 0) + here.get(&"flex", 0) + here.get(&"rooftop", 0) == 0:
				no_hoarding += 1
			line += " %d,%d:%d" % [cell.x, cell.y, signs]
			out.view.free()
			for body in out.bodies:
				body.free()
		var parts: PackedStringArray = []
		for k in ROAD_KINDS:
			parts.append("%s=%d (%.1f/km)" % [k, counts.get(k, 0), counts.get(k, 0) / maxf(0.01, km)])
		print("road %s names=%s chunks=%d/%d km=%.2f bare_chunks=%d chunks_without_hoarding_or_roof_board=%d" % [name, labels.keys(), picked.size(), order.size(), km, bare, no_hoarding])
		print("  %s" % " ".join(parts))
		print("  per chunk:%s" % line)
		await tree.process_frame


static func _near_road(roads: Array[Road], p: Vector2, rect: Rect2) -> bool:
	for r in roads:
		for i in r.points.size() - 1:
			var a := r.points[i]
			var b := r.points[i + 1]
			if not rect.has_point(a) and not rect.has_point(b):
				continue
			if Geometry2D.get_closest_point_to_segment(p, a, b).distance_to(p) < ROAD_REACH:
				return true
	return false
