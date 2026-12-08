extends SceneTree
## Writes the build-time packed start data (`BootPack`, G-1480): what the game would otherwise
## compute while the player waits. Run after the world data or the packed code paths change, then
## run `tests/unit/test_boot_pack.gd` (packed == computed):
##
##     godot --headless --audio-driver Dummy --path . --script res://tools/boot_pack/boot_pack_build.gd
##
## Every item is computed by the same function the game falls back to when the file is missing or
## stale, so the packed data and the computed data are the same by construction.

const BootPackScript := preload("res://src/game_world/boot_pack.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var source := RegionalWorldSource.new()
	var err := source.open_index()
	if err != "":
		printerr(err)
		quit(1)
		return
	var written := 0
	var bytes_out := 0
	var started := Time.get_ticks_msec()
	for tile: Vector2i in source.tiles:
		if source.fusion_file == "":
			break
		var path := source.dir.path_join("tiles/%d_%d/%s" % [tile.x, tile.y, source.fusion_file])
		if not FileAccess.file_exists(path):
			continue
		var index := FusionTile.scan_index(FileAccess.get_file_as_bytes(path))
		var out := source.dir.path_join("tiles/%d_%d/%s" % [tile.x, tile.y, BootPackScript.FUSION_INDEX])
		var e: String = BootPackScript.write_record(out, {"index": index})
		if e != "":
			printerr(e)
			quit(1)
			return
		written += 1
		bytes_out += FileAccess.get_file_as_bytes(out).size()
	print("boot_pack: fusion indexes %d tiles, %d bytes, %d ms" % [written, bytes_out, Time.get_ticks_msec() - started])
	# Each tile's roads as `tile_roads` computes them (pieces, deck heights, fork ramps).
	started = Time.get_ticks_msec()
	written = 0
	bytes_out = 0
	for tile: Vector2i in source.tiles:
		var net := source.decode_tile_roads(tile)
		if net.error != "":
			printerr("tile %s: %s" % [tile, net.error])
			continue
		var record := BootPackScript.pack_roads(net)
		record["src"] = BootPackScript.file_size(source.roads_path(tile))
		record["infra"] = BootPackScript.file_size(source.infra_path(tile))
		var out := source.dir.path_join("tiles/%d_%d/%s" % [tile.x, tile.y, BootPackScript.ROADS_PACKED])
		var e3: String = BootPackScript.write_record(out, record, true)
		if e3 != "":
			printerr(e3)
			quit(1)
			return
		written += 1
		bytes_out += FileAccess.get_file_as_bytes(out).size()
	print("boot_pack: roads %d tiles, %d bytes, %d ms" % [written, bytes_out, Time.get_ticks_msec() - started])
	started = Time.get_ticks_msec()
	var pack := BuildingPack.load_pack(false)
	if pack.error != "":
		printerr(pack.error)
		quit(1)
		return
	var e2: String = BootPackScript.write_record(BuildingPack.BAKED_PATH, pack.bake_record(), true)
	if e2 != "":
		printerr(e2)
		quit(1)
		return
	print("boot_pack: building pack meshes %d assets, %d bytes, %d ms" % [pack.asset_ids.size(), FileAccess.get_file_as_bytes(BuildingPack.BAKED_PATH).size(), Time.get_ticks_msec() - started])
	quit(0)
