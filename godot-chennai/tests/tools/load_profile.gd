extends SceneTree
## Where the start's loading time and memory go, one piece at a time (no parallel overlap), for the
## load-time work of G-1154/G-1155 and its successors. Headless, light slot:
##
##     godot --headless --audio-driver Dummy --path . --script res://tests/tools/load_profile.gd \
##       -- [--skip-pack] [--cells=N] [--l0]
##
## Prints `[load] <piece> <ms> ms  static <MB> MB (+<delta>)  peak <MB> MB` for: opening the world,
## each start-area tile's roads, infra, fusion and detail decode, the start tile's layout (and its
## parts), the spawn, the building pack, prop and tree models, landmark specs and models, the
## clearway, then the start's chunks built one by one with the chunk trace on.

var _t0: int = 0
## `CityWorld.SPAWN_NEAR` (that script needs the WorldOrigin autoload, which a --script run lacks).
const SPAWN_NEAR := Vector2(40.0, 60.0)
var _m0: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _begin() -> void:
	_t0 = Time.get_ticks_usec()
	_m0 = OS.get_static_memory_usage()


func _end(what: String) -> void:
	var now := OS.get_static_memory_usage()
	print("[load] %-34s %8.1f ms  static %5d MB (%+5d)  peak %5d MB" % [what, (Time.get_ticks_usec() - _t0) / 1000.0, now >> 20, (now - _m0) >> 20, OS.get_static_memory_peak_usage() >> 20])


func _run() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var source := RegionalWorldSource.new()
	_begin()
	var err := source.open_index()
	_end("open_index")
	if err != "":
		printerr(err)
		quit(1)
		return
	_begin()
	source.open_roads()
	_end("open_roads (origin tile)")
	var spawn_tile := source.tile_at(SPAWN_NEAR)
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var t := spawn_tile + Vector2i(dx, dz)
			_begin()
			source.tile_infra(t)
			_end("infra %d,%d" % [t.x, t.y])
			_begin()
			source.tile_roads(t)
			_end("roads %d,%d" % [t.x, t.y])
	var layouts := CityLayouts.create(source)
	_begin()
	var layout := layouts.tile_layout(spawn_tile)
	_end("start tile layout (roads cached)")
	print("[load] layout roads %d, span cells %d, nodes %d, shelter cells %d" % [layout.roads.size(), layout.spans.size(), layout.nodes.size(), layout.shelters.size()])
	_begin()
	var hit := layout.nearest_road_point(SPAWN_NEAR)
	_end("spawn search")
	var spawn: Vector2 = hit.get("point", SPAWN_NEAR)
	_begin()
	source.tile_fusion(spawn_tile)
	_end("fusion %d,%d" % [spawn_tile.x, spawn_tile.y])
	_begin()
	source.tile_detail(spawn_tile)
	_end("detail %d,%d" % [spawn_tile.x, spawn_tile.y])
	var pack: BuildingPack = null
	if not args.has("--skip-pack"):
		_begin()
		pack = BuildingPack.load_pack(true)
		_end("building pack")
	_begin()
	var models := CityModels.create()
	_end("prop models")
	_begin()
	var tree_models := TreeKit.build_models()
	_end("tree models")
	_begin()
	var specs := LandmarkSpec.load_all()
	_end("landmark specs")
	_begin()
	var clear := Clearway.load_default(source.get_grid_origin(), source.get_chunk_size())
	_end("clearway")
	_begin()
	var materials := CityMaterials.create()
	_end("materials")
	# Landmark models need the WorldOrigin autoload, which a --script run does not compile against:
	# their time is the boot log's "city setup: landmark models".
	var kit := ChunkBuilder.Kit.new()
	kit.source = source
	kit.layouts = layouts
	kit.surface = RoadSurface.create(layouts)
	kit.models = models
	kit.materials = materials
	kit.trees = TreeKit.commit(tree_models, materials.trees)
	kit.signs = SignCategories.shared()
	kit.palettes = AreaPalettes.load_file()
	kit.building_pack = pack
	kit.landmarks = specs
	kit.clearway = clear
	kit.focus = spawn
	var sea := source.get_sea()
	if sea != null:
		kit.sea = sea.outline
		var lo := Vector2(INF, INF)
		var hi := Vector2(-INF, -INF)
		for p in sea.outline:
			lo = lo.min(p)
			hi = hi.max(p)
		kit.sea_box = Rect2(lo, hi - lo)
	ChunkBuilder.trace = true
	var cells := source.chunks_near(spawn, 40.0)
	var extra := int(_arg("cells", "0"))
	if extra > 0:
		cells = source.chunks_near(spawn, 260.0).slice(0, extra)
	print("[load] spawn %s, first-ring cells %s" % [spawn, cells])
	for cell in cells:
		_begin()
		var b := ChunkBuilder.build(kit, cell)
		_end("chunk %d,%d (%d buildings, %d bodies)" % [cell.x, cell.y, b.chunk.buildings.size() if b.chunk != null else 0, b.bodies.size()])
		_free_build(b)
	quit(0)


func _free_build(b: ChunkBuilder.Build) -> void:
	for body in b.bodies:
		body.free()
	if b.view != null:
		b.view.free()


func _arg(arg_name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % arg_name):
			return a.trim_prefix("--%s=" % arg_name)
	return fallback
