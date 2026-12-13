extends Node
## The work of `world_collision_audit.gd`, loaded once the autoloads exist. Not a test.
##
## --mode=plan: every chunk of the map (or of `--tiles=`): buildings, placed things, stations, roads
## and railway against one another (`WorldAudit`). Results in JSON (`--out=`), counts on stdout.


const WorldAudit := preload("res://tests/support/world_audit.gd")


func _arg(key: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % key):
			return a.substr(key.length() + 3)
	return fallback


func run() -> void:
	match _arg("mode", "plan"):
		"plan":
			_plan()
		"bridges":
			_bridges()
		"edges":
			_edges()


func _plan() -> void:
	var started := Time.get_ticks_msec()
	var audit := WorldAudit.new()
	print("[world] kit and %d placed things in %d ms" % [audit.things.size(), Time.get_ticks_msec() - started])
	var tiles: Array[Vector2i] = []
	var wanted := _arg("tiles", "all")
	if wanted == "all":
		tiles.assign(audit.source.tiles.keys())
		tiles.sort()
	elif wanted != "none":
		for t in wanted.split(","):
			var xy := t.split("_")
			tiles.append(Vector2i(int(xy[0]), int(xy[1])))
	for p in PoliceStations.points(audit.source):
		if wanted == "none" or tiles.has(audit.source.tile_at(p)):
			audit.add_police(p)
	audit.forget()
	print("[world] police planned, %d things, %d ms" % [audit.things.size(), Time.get_ticks_msec() - started])
	var n := audit.source.tile_chunks
	for tile in tiles:
		var t0 := Time.get_ticks_msec()
		for cx in range(tile.x * n, (tile.x + 1) * n):
			for cz in range(tile.y * n, (tile.y + 1) * n):
				audit.check_cell(Vector2i(cx, cz))
		audit.forget()
		# A tile's caches go with it: memory stays flat over the map.
		audit.source.detail_for(Vector2i.ZERO)
		print("[world] tile %d_%d: %d ms, %s" % [tile.x, tile.y, Time.get_ticks_msec() - t0, JSON.stringify(audit.counts)])
	if wanted == "none" or wanted == "all":
		audit.check_things()
		audit.check_platforms()
	var out := audit.summary()
	out["seconds"] = (Time.get_ticks_msec() - started) / 1000.0
	print("[world] plan: %d cells, %d buildings, %s" % [audit.cells_checked, audit.buildings_checked, JSON.stringify(audit.counts)])
	var path := _arg("out", "")
	if path != "":
		var f := FileAccess.open(path, FileAccess.WRITE)
		f.store_string(JSON.stringify(out, " "))
		f.close()


## --mode=bridges: every raised road of the map: headroom under it and its ends.
func _bridges() -> void:
	var audit: WorldAudit = WorldAudit.new(null, false)
	var tiles: Array[Vector2i] = []
	tiles.assign(audit.source.tiles.keys())
	tiles.sort()
	for tile in tiles:
		if _arg("tiles", "all") != "all" and not _arg("tiles", "all").split(",").has("%d_%d" % [tile.x, tile.y]):
			continue
		audit.check_bridges(tile)
		print("[bridges] %s %s" % [tile, JSON.stringify(audit.counts)])
	var f := FileAccess.open(_arg("out", "user://bridges.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(audit.summary(), " "))
	f.close()


## --mode=edges [--from=0 --to=47]: the buildings that stand in the next chunk's, over a run of the
## map's tiles; adds them to `data/places/edge_drops.json` (`EdgeDrops`). The footprints come
## from before the clearway's cuts (faster, and the same pairs).
func _edges() -> void:
	const EdgeDrops := preload("res://src/game_world/city/edge_drops.gd")
	EdgeDrops.off = true
	var audit: WorldAudit = WorldAudit.new(null, false)
	var tiles: Array[Vector2i] = []
	tiles.assign(audit.source.tiles.keys())
	tiles.sort()
	var found: Dictionary[String, Dictionary] = {}
	var n := audit.source.tile_chunks
	for i in range(int(_arg("from", "0")), mini(tiles.size(), int(_arg("to", "99")))):
		var t0 := Time.get_ticks_msec()
		var tile := tiles[i]
		for cx in range(tile.x * n, (tile.x + 1) * n):
			for cz in range(tile.y * n, (tile.y + 1) * n):
				audit.edge_losers(Vector2i(cx, cz), found)
			# Two columns are in use at a time.
			audit.forget_before(cx + 1)
		audit.forget()
		print("[edges] tile %d %s: %d ms" % [i, tile, Time.get_ticks_msec() - t0])
	var doc: Dictionary = {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(EdgeDrops.PATH)) if FileAccess.file_exists(EdgeDrops.PATH) else null
	if parsed is Dictionary and (parsed as Dictionary).get("delta") is Dictionary and _arg("from", "0") != "0":
		var old: Dictionary = (parsed as Dictionary)["delta"]
		for key: String in old:
			doc[key] = EdgeDrops.decode(old[key] as Array)
	var total := 0
	for key: String in found:
		var ids: Dictionary[int, bool] = {}
		for id: int in doc.get(key, []):
			ids[id] = true
		for id: int in found[key]:
			ids[id] = true
		var list := ids.keys()
		list.sort()
		doc[key] = list
		total += list.size()
	var f := FileAccess.open(EdgeDrops.PATH, FileAccess.WRITE)
	f.store_string(EdgeDrops.to_text(doc))
	f.close()
	print("[edges] done: %d buildings, %s" % [total, JSON.stringify(audit.counts)])
