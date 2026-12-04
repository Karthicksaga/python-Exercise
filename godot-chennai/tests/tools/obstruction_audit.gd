extends SceneTree
## Measures what stands where it must not (G-700): buildings from every source (OSM, the added
## Overture / Google / Microsoft footprints, building parts) on a carriageway or in the railway's
## corridor, as the chunk build sees them (after fusion, landmarks and detail), with the clear-way
## rule off or on. Whole world, one 10 km tile at a time (a fresh source per tile, so memory stays
## flat); counts and the worst cases go to a JSON file.
##
##     godot --headless --audio-driver Dummy --path . --script res://tests/tools/obstruction_audit.gd \
##       -- --out=D:/tmp-build/obstructions/buildings_before.json [--rule=0|1] [--tiles=3_5,3_6] [--worst=40]
##
## Measures (the same functions the rule uses, `Clearway`): a building is "on a road" when its
## footprint reaches more than `Clearway.ROAD_TOLERANCE` inside a carriageway's edge (a deck counts
## only when the roof reaches its underside; tunnels never); "deep" when more than 2 m inside;
## "middle" when it touches the centre line. "On rail" when it comes within `Clearway.RAIL_HARD` of
## a running track's centre (or into the viaduct's deck when its roof reaches it); sidings and
## platform decks are counted apart.

const DEEP := 1.5


func _initialize() -> void:
	_run.call_deferred()


func _arg(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name):
			return a.trim_prefix("--%s=" % name)
	return fallback


func _bump(d: Dictionary, key: String, by: int = 1) -> void:
	d[key] = int(d.get(key, 0)) + by


func _run() -> void:
	await process_frame
	var out_path := _arg("out", "")
	var rule := _arg("rule", "0") == "1"
	var worst_n := int(_arg("worst", "40"))
	var probe := RegionalWorldSource.new()
	var err := probe.open()
	if err != "":
		printerr(err)
		quit(1)
		return
	var tiles: Array[Vector2i] = []
	var wanted := _arg("tiles", "")
	if wanted != "":
		for t in wanted.split(","):
			var xy := t.split("_")
			tiles.append(Vector2i(int(xy[0]), int(xy[1])))
	else:
		tiles.assign(probe.tiles.keys())
		tiles.sort()
	var clear := Clearway.load_default(probe.get_grid_origin(), probe.get_chunk_size())
	if clear.error != "":
		printerr(clear.error)
	var landmarks := LandmarkSpec.load_all()
	var palettes := AreaPalettes.load_file()
	var signs := SignCategories.shared()
	probe = null
	var total: Dictionary = {}
	var worst_road: Array[Dictionary] = []
	var worst_rail: Array[Dictionary] = []
	var by_line: Dictionary = {}
	var report := Clearway.Report.new()
	var started := Time.get_ticks_msec()
	for tile in tiles:
		var source := RegionalWorldSource.new()
		source.open()
		var layouts := CityLayouts.create(source)
		var layout := layouts.tile_layout(tile)
		var size := source.get_chunk_size()
		var t0 := Time.get_ticks_msec()
		var tile_counts: Dictionary = {}
		for cx in range(tile.x * source.tile_chunks, (tile.x + 1) * source.tile_chunks):
			for cz in range(tile.y * source.tile_chunks, (tile.y + 1) * source.tile_chunks):
				var cell := Vector2i(cx, cz)
				var chunk := source.read_chunk(cell)
				if not chunk.ok():
					continue
				source.apply_fusion(chunk)
				chunk.buildings = ChunkBuilder.without_landmark_buildings(chunk.buildings, landmarks)
				ChunkBuilder.apply_detail(chunk, cell, source.detail_for(cell), palettes, signs)
				if chunk.buildings.is_empty():
					continue
				var square := Rect2(source.get_grid_origin() + Vector2(cell) * size, Vector2(size, size))
				var reach := square.grow(80.0)
				var roads := Clearway.road_strips(layout, reach)
				if rule:
					chunk.buildings = clear.clear_buildings(chunk.buildings, _strips_for(layout, roads, reach, chunk.buildings), report)
				var rails := clear.rail_in(reach)
				var pads := clear.pads_in(reach)
				for b in chunk.buildings:
					if b.outline.size() < 3:
						continue
					var src := String(b.fusion_source) + (":part" if b.is_part else "")
					_bump(tile_counts, "buildings")
					_bump(tile_counts, "n:" + src)
					var box := Clearway.box_of(b.outline)
					var all_ways := roads if reach.encloses(box) else Clearway.road_strips(layout, box)
					var own_roads := Clearway.of_kind(all_ways, Clearway.ROAD)
					# Mapped footways through footprints (people walk their line), counted apart.
					if float(Clearway.worst(b, Clearway.of_kind(all_ways, Clearway.FOOTWAY))[0]) > 0.0:
						_bump(tile_counts, "footway:" + src)
					var hit := Clearway.worst(b, own_roads)
					var d := float(hit[0])
					if d > 0.0:
						var s := hit[1] as Clearway.Strip
						var middle := d >= s.hard - 0.01
						_bump(tile_counts, "road:" + src)
						if d > DEEP:
							_bump(tile_counts, "road_deep:" + src)
						if middle:
							_bump(tile_counts, "road_middle:" + src)
						if s.lift > 0.0:
							_bump(tile_counts, "road_deck:" + src)
						_keep(worst_road, {"d": snappedf(d, 0.01), "middle": middle, "src": src, "id": b.id, "x": snappedf(box.get_center().x, 0.1), "z": snappedf(box.get_center().y, 0.1), "road": s.name, "h": snappedf(b.height, 0.1), "area": snappedf(absf(Clearway.signed_area(b.outline)), 1.0), "lift": snappedf(s.lift, 0.1)}, worst_n)
					if rails.is_empty() and pads.is_empty():
						continue
					var own_rails := rails if reach.encloses(box) else clear.rail_in(box)
					var rhit := Clearway.worst(b, own_rails)
					var rd := float(rhit[0])
					if rd > 0.0:
						var rs := rhit[1] as Clearway.Strip
						var rmiddle := rd >= rs.hard - 0.01
						_bump(tile_counts, "rail:" + src)
						if rmiddle:
							_bump(tile_counts, "rail_middle:" + src)
						if rs.kind == Clearway.VIADUCT:
							_bump(tile_counts, "rail_viaduct:" + src)
						_bump(by_line, rs.name)
						_keep(worst_rail, {"d": snappedf(rd, 0.01), "middle": rmiddle, "src": src, "id": b.id, "x": snappedf(box.get_center().x, 0.1), "z": snappedf(box.get_center().y, 0.1), "line": rs.name, "h": snappedf(b.height, 0.1), "area": snappedf(absf(Clearway.signed_area(b.outline)), 1.0), "lift": snappedf(rs.lift, 0.1)}, worst_n)
					# Mapped sheds over sidings (which Clearway intentionally leaves alone) and platform decks, counted apart.
					for s in own_rails:
						if s.kind == Clearway.SIDING and not Clearway.concerns(s, b) and b.min_height < Clearway.HEADROOM and s.box.intersects(box) and Clearway.segment_polygon_distance(s.a, s.b, b.outline) < Clearway.RAIL_HARD:
							_bump(tile_counts, "siding_shed:" + src)
							break
					if b.min_height < Clearway.HEADROOM:
						for pad in pads:
							if Clearway.overlap_area(b.outline, pad) > Clearway.PAD_TOLERANCE:
								_bump(tile_counts, "platform:" + src)
								break
		for k: String in tile_counts:
			_bump(total, k, int(tile_counts[k]))
		print("obstruction_audit tile %d_%d: %s (%.1f s)" % [tile.x, tile.y, JSON.stringify(tile_counts), (Time.get_ticks_msec() - t0) / 1000.0])
		layouts.finish()
	# Landmark models stand where their specs say, whatever the buildings do.
	var marks: Array[Dictionary] = []
	for spec in landmarks:
		for part: String in spec.footprints:
			var o := spec.outline(part)
			if o.size() < 3:
				continue
			var fake := Building.new()
			fake.outline = o
			fake.height = maxf(spec.height, 6.0)
			var rhit := Clearway.worst(fake, clear.rail_in(Clearway.box_of(o)))
			if float(rhit[0]) > 0.0:
				marks.append({"landmark": spec.id, "part": part, "rail": snappedf(float(rhit[0]), 0.01), "line": (rhit[1] as Clearway.Strip).name, "hero": spec.hero})
	for list: Array[Dictionary] in [worst_road, worst_rail]:
		list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["d"]) > float(b["d"]))
		if list.size() > worst_n:
			list.resize(worst_n)
	var result := {
		"rule": rule, "tiles": tiles.size(), "seconds": (Time.get_ticks_msec() - started) / 1000.0,
		"tolerance": {"road": Clearway.ROAD_TOLERANCE, "rail_hard": Clearway.RAIL_HARD, "deep": DEEP},
		"total": total, "by_line": by_line, "landmarks_on_rail": marks,
		"rule_report": {"checked": report.checked, "trimmed": report.trimmed, "dropped": report.dropped, "pieces": report.pieces, "road_cuts": report.road_cuts, "rail_cuts": report.rail_cuts, "area_before": report.area_before, "area_after": report.area_after},
		"worst_road": worst_road, "worst_rail": worst_rail,
	}
	print("obstruction_audit total: %s" % JSON.stringify(total))
	print("obstruction_audit rule: %s" % JSON.stringify(result["rule_report"]))
	print("obstruction_audit landmarks on rail: %s" % JSON.stringify(marks))
	if out_path != "":
		var f := FileAccess.open(out_path, FileAccess.WRITE)
		f.store_string(JSON.stringify(result, " "))
		f.close()
	quit(0)


## The road strips for a chunk's buildings: the chunk's, plus those round any footprint that
## reaches outside the chunk's margin.
func _strips_for(layout: CityLayout, roads: Array[Clearway.Strip], reach: Rect2, buildings: Array[Building]) -> Array[Clearway.Strip]:
	var out := roads
	for b in buildings:
		if b.outline.size() >= 3 and not reach.encloses(Clearway.box_of(b.outline)):
			out = roads.duplicate()
			out.append_array(Clearway.road_strips(layout, Clearway.box_of(b.outline)))
			break
	return out


func _keep(list: Array[Dictionary], item: Dictionary, n: int) -> void:
	list.append(item)
	if list.size() > n * 2:
		list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["d"]) > float(b["d"]))
		list.resize(n)
