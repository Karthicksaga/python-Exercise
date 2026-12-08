extends TestCase
## Build-time packed start data (G-1480): every packed item equals what the game computes at load
## (`tools/boot_pack/boot_pack_build.gd` writes them; a stale or missing file falls back to the
## computed path), and the lazy reads give the same objects as the whole-file decoders.

const BootPackScript := preload("res://src/game_world/boot_pack.gd")
## `CityWorld.SPAWN_NEAR` (that script needs the WorldOrigin autoload, which a --script run lacks).
const SPAWN_NEAR := Vector2(40.0, 60.0)
## The start tile (the spawn near (40, 60)) and a suburban one.
const TILES: Array[Vector2i] = [Vector2i(2, 5), Vector2i(1, 5)]


func test_packed_fusion_indexes_equal_the_scanned_ones() -> bool:
	var source := CityTestKit.regional()
	var checked := 0
	for tile: Vector2i in source.tiles:
		var path := source.dir.path_join("tiles/%d_%d/%s" % [tile.x, tile.y, source.fusion_file])
		if not FileAccess.file_exists(path):
			continue
		var packed: PackedInt32Array = BootPackScript.fusion_index(source.dir, tile)
		var computed := FusionTile.scan_index(FileAccess.get_file_as_bytes(path))
		assert_true(not packed.is_empty(), "tile %s has a packed fusion index (run tools/boot_pack/boot_pack_build.gd)" % tile)
		assert_eq(packed, computed, "tile %s: packed index == scanned index" % tile)
		checked += 1
	assert_true(checked > 20, "fusion indexes checked for %d tiles" % checked)
	return true


func test_lazy_fusion_squares_equal_the_whole_tile_decode() -> bool:
	var source := CityTestKit.regional()
	for tile in TILES:
		var bytes := FileAccess.get_file_as_bytes(source.dir.path_join("tiles/%d_%d/%s" % [tile.x, tile.y, source.fusion_file]))
		var whole := FusionTile.decode(bytes, source.grid_origin, source.chunk_size)
		var lazy := FusionTile.open(bytes, source.grid_origin, source.chunk_size, BootPackScript.fusion_index(source.dir, tile))
		var scanned := FusionTile.open(bytes, source.grid_origin, source.chunk_size)
		assert_eq(lazy.error, "", "tile %s opens" % tile)
		assert_eq(lazy.buildings, whole.buildings, "tile %s: same building count" % tile)
		assert_eq(scanned.buildings, whole.buildings, "tile %s: same count without the packed index" % tile)
		assert_eq(lazy.heights, whole.heights, "tile %s: same height fixes" % tile)
		var cells: Array = whole.cells.keys()
		assert_eq(lazy.cells.size(), cells.size(), "tile %s: same squares" % tile)
		# Every 37th square compared building by building (all of them takes a minute).
		for k in range(0, cells.size(), 37):
			var cell: Vector2i = cells[k]
			var want: Array = whole.cells[cell]
			var got: Array = FusionTile.open(bytes, source.grid_origin, source.chunk_size, BootPackScript.fusion_index(source.dir, tile)).buildings_in(cell)
			assert_eq(got.size(), want.size(), "tile %s square %s: same count" % [tile, cell])
			for i in mini(got.size(), want.size()):
				var a: Building = got[i]
				var b: Building = want[i]
				check(a.id == b.id and a.source_id == b.source_id and a.outline == b.outline and a.height == b.height and a.floors == b.floors
					and a.kind == b.kind and a.color_hex == b.color_hex and a.height_from == b.height_from and a.fusion_source == b.fusion_source
					and a.fusion_origin == b.fusion_origin and a.confidence == b.confidence and a.dataset == b.dataset,
					"tile %s square %s building %d equal" % [tile, cell, i])
	return true


func test_packed_building_pack_meshes_equal_the_glbs() -> bool:
	var pack := BuildingPack.load_pack(false)
	assert_eq(pack.error, "", "the pack's lookup reads")
	var packed: Dictionary = BootPackScript.read_record(BuildingPack.BAKED_PATH)
	assert_true(not packed.is_empty(), "baked meshes exist (run tools/boot_pack/boot_pack_build.gd)")
	var computed := pack.bake_record()
	assert_eq(packed.get("ids"), computed["ids"], "same assets in the same order")
	for lod: String in ["lod0", "lod1", "lod2"]:
		var a: Array = packed.get(lod, [])
		var b: Array = computed[lod]
		assert_eq(a.size(), b.size(), "%s: one entry per asset" % lod)
		for i in mini(a.size(), b.size()):
			check(a[i] == b[i], "%s of %s: packed arrays == computed arrays" % [lod, pack.asset_ids[i]])
	# And the pack made from them draws the same: same AABBs and vertex counts as the GLB path.
	var baked := BuildingPack.load_pack(false)
	assert_true(baked.use_baked(packed), "the baked record is taken")
	var glb := BuildingPack.load_pack(false)
	glb._load_glbs()
	for i in glb.asset_ids.size():
		var m0 := glb.lod0_meshes[i]
		var m1 := baked.lod0_meshes[i]
		check((m0 == null) == (m1 == null), "%s: LOD0 present in both or neither" % glb.asset_ids[i])
		if m0 != null and m1 != null:
			check(m0.get_aabb() == m1.get_aabb() and m0.get_surface_count() == m1.get_surface_count(), "%s: same LOD0 box and surfaces" % glb.asset_ids[i])
		check((glb.lod2_builders[i] == null) == (baked.lod2_builders[i] == null), "%s: LOD2 present in both or neither" % glb.asset_ids[i])
	return true


func test_packed_tile_roads_equal_the_decoded_ones() -> bool:
	var source := CityTestKit.regional()
	var start := source.tile_at(SPAWN_NEAR)
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var tile := start + Vector2i(dx, dz)
			if not source.tiles.has(tile):
				continue
			var packed: RoadNetwork = BootPackScript.tile_roads(source.dir, tile, source.roads_path(tile), source.infra_path(tile))
			assert_true(packed != null, "tile %s has packed roads (run tools/boot_pack/boot_pack_build.gd)" % tile)
			if packed == null:
				continue
			var want := source.decode_tile_roads(tile)
			assert_eq(packed.roads.size(), want.roads.size(), "tile %s: same pieces" % tile)
			var bad := 0
			for i in mini(packed.roads.size(), want.roads.size()):
				var a := packed.roads[i]
				var b := want.roads[i]
				if not (a.id == b.id and a.piece == b.piece and a.kind == b.kind and a.highway == b.highway and a.oneway == b.oneway
						and a.bridge == b.bridge and a.tunnel == b.tunnel and a.roundabout == b.roundabout and a.layer == b.layer and a.lanes == b.lanes and a.width == b.width
						and a.offset_along == b.offset_along and a.total_length == b.total_length and a.height_step == b.height_step
						and a.name == b.name and a.ref == b.ref and a.points == b.points and a.heights == b.heights and a.along == b.along):
					bad += 1
			assert_eq(bad, 0, "tile %s: every piece equal field by field" % tile)
	return true


func test_stale_packed_roads_are_not_used() -> bool:
	var source := CityTestKit.regional()
	var tile := source.tile_at(SPAWN_NEAR)
	# Sizes that are not this world's files: the record is refused and the game decodes instead.
	assert_true(BootPackScript.tile_roads(source.dir, tile, source.infra_path(tile), source.infra_path(tile)) == null, "a record made from another roads.bin is refused")
	return true


func test_a_stale_fusion_index_falls_back_to_the_scan() -> bool:
	var source := CityTestKit.regional()
	var bytes := FileAccess.get_file_as_bytes(source.dir.path_join("tiles/2_5/%s" % source.fusion_file))
	var good := FusionTile.scan_index(bytes)
	var bad := good.duplicate()
	bad[2] += 3
	var t := FusionTile.open(bytes, source.grid_origin, source.chunk_size, bad)
	assert_eq(t.buildings, FusionTile.decode(bytes, source.grid_origin, source.chunk_size).buildings, "a wrong offset is caught and the scan used")
	return true
