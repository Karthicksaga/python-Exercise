class_name CityWorld
extends Node3D
## The streamed city (phase 1, decisions G-50…G-59): the chunk streamer, the always-loaded
## landmarks and sea, the ground plane and the map's edge walls. It holds no gameplay.
##
## `setup(source)` prepares everything on worker threads (road layout, prop models, materials,
## landmark specs and models, the sea), then streaming runs every frame round `focus_node` (or `focus`).
## Systems that must not run on unloaded ground (AI, combat, the player's first frame) wait on
## `world_ready_around(point)` / `await wait_ready_around(point)`.
##
## The scene carries a minimal sun, sky and haze and a preview camera so it can be looked at on
## its own; the environment and camera work replace them.

signal ready_to_stream

## Where streaming centres when no `focus_node` is set (world metres).
@export var focus: Vector2 = Vector2.ZERO
## Followed every frame when set (its scene position, converted to world metres).
@export var focus_node: Node3D
## Landmark models from their specs (G-183); off leaves the OSM buildings in their place (for
## measuring the landmarks' cost).
@export var show_landmarks: bool = true
## Class-based road detail (G-310 to G-313); off only to measure before and after.
@export var road_detail: bool = true
## Optional road detail by quality preset, 0 Low, 1 Medium, 2 High (G-317); the performance wiring sets it.
@export var road_extras: int = 2
## Blender 100-building replacement pack (`BuildingPack`); off leaves legacy procedural boxes only.
@export var pack100_buildings: bool = true
## Keep carriageways and the railway's corridor clear of buildings, plants and street objects
## (`Clearway`, G-700); off only to measure before and after.
@export var clear_ways: bool = true
## Recentre the floating origin on `focus_node` when it wanders far (G-7).
@export var manage_origin: bool = false
## The Three.js game's spawn: the nearest road to this point (`content.ts`).
const SPAWN_NEAR := Vector2(40.0, 60.0)
## Where this game starts (world metres; the nearest drivable road is the spawn): `Main` sets it to
## one of `StartPlaces` for a new game; the original by default (tests).
var start_near: Vector2 = SPAWN_NEAR

var source: WorldSource
var layouts: CityLayouts
## The height of the ground as drawn (kerbs, slabs, carriageways, platforms, decks), for
## everything that stands on the street without a body of its own (G-530).
var drawn_ground: GroundSurface
## What the roads do to vehicles on them (G-450), filled in as chunks are built.
var surface: RoadSurface
var models: CityModels
var building_pack: BuildingPack
var materials: CityMaterials
## The committed tree kit every chunk plants from; the hill plants from it too (G-893).
var tree_kit: TreeKit = null
var streamer: ChunkStreamer
## The airfields (G-2102): built when the focus is within `AirportLayer.LOAD_RADIUS` of one.
var airports: AirportLayer
## {"point": Vector2, "heading": float} on the road nearest SPAWN_NEAR.
var spawn: Dictionary = {}
var error: String = ""
## Landmark specs (G-181); the chunk builder leaves out OSM buildings under their footprints.
var landmarks: Array[LandmarkSpec] = []

## Called with a short line at each stage of `setup` (main sets the boot log's mark): the phone's
## boot log then says which part of the setup takes the time.
var progress: Callable = Callable()

var _ground: StaticBody3D
var _fixed: Node3D

@onready var camera: Camera3D = $Camera


func _ready() -> void:
	# `-- --no-clear-ways` runs the game as it was before G-700, for before and after pictures.
	if OS.get_cmdline_user_args().has("--no-clear-ways"):
		clear_ways = false
	streamer = ChunkStreamer.new()
	streamer.name = "Chunks"
	add_child(streamer)
	_ground = StaticBody3D.new()
	_ground.name = "Ground"
	var cs := CollisionShape3D.new()
	cs.shape = WorldBoundaryShape3D.new()
	_ground.add_child(cs)
	add_child(_ground)
	_fixed = Node3D.new()
	_fixed.name = "Landmarks"
	add_child(_fixed)


## Prepares the city from an opened source; "" or what went wrong. Awaits worker threads.
func setup(world: WorldSource) -> String:
	source = world
	layouts = await BackgroundTask.start(CityLayouts.create.bind(world)).finish(get_tree())
	_progress("city setup: road layouts")
	# Materials on the main thread: a ShaderMaterial set up on a worker lost its parameters
	# under the Compatibility renderer (G-52). Made first so the landmark models (which need them)
	# can load beside the other tasks (G-1342).
	materials = CityMaterials.create()
	# The signs' texel format is asked of the GPU here, on the main thread, before any chunk worker (G-1152).
	SignageAtlas.lean_format()
	# The independent loads start together (G-1154): the pool runs two low-priority tasks at a time,
	# so the start's road layout (the spawn search builds its tile, ~12 s on the POCO) and the
	# building pack (~10 s) no longer wait for each other; each is collected below in order.
	var headless := DisplayServer.get_name() == "headless"
	var spawn_task := BackgroundTask.start(_find_spawn)
	var pack_task: BackgroundTask = null
	if not headless and pack100_buildings and BuildingPack.available():
		pack_task = BackgroundTask.start(func() -> BuildingPack: return BuildingPack.load_pack(true))
	var models_task: BackgroundTask = null if headless else BackgroundTask.start(func() -> CityModels: return CityModels.create())
	var trees_task := BackgroundTask.start(TreeKit.build_models)
	var specs_task: BackgroundTask = null
	if show_landmarks:
		specs_task = BackgroundTask.start(func() -> Array[LandmarkSpec]: return LandmarkSpec.load_all())
	var clear_task: BackgroundTask = null
	if clear_ways:
		# The railway's corridor is needed before the first chunk is built (G-700); the railway
		# itself loads later (`Railway.prepare`).
		var grid_origin := world.get_grid_origin()
		var grid_size := world.get_chunk_size()
		clear_task = BackgroundTask.start(func() -> Clearway: return Clearway.load_default(grid_origin, grid_size))
	# The landmark models load beside the rest as soon as their specs are read (they were the last,
	# serial stage: 6 s on the POCO, G-1342); streaming starts without waiting for them.
	var fixed_task: BackgroundTask = null
	if specs_task != null:
		landmarks = await specs_task.finish(get_tree())
		_progress("city setup: landmark specs")
	if not headless:
		fixed_task = BackgroundTask.start(_build_fixed)
	spawn = await spawn_task.finish(get_tree())
	_progress("city setup: spawn")
	models = CityModels.create() if headless else await models_task.finish(get_tree())
	if models.error != "":
		push_warning(models.error)
	_progress("city setup: prop models")
	var kit := ChunkBuilder.Kit.new()
	kit.road_detail = road_detail
	kit.road_extras = road_extras
	kit.source = world
	kit.layouts = layouts
	surface = RoadSurface.create(layouts)
	kit.surface = surface
	drawn_ground = GroundSurface.create(layouts, road_detail)
	streamer.chunk_shown.connect(_on_chunk_shown)
	streamer.chunk_hidden.connect(drawn_ground.remove_chunk)
	kit.models = models
	kit.materials = materials
	var tree_models: TreeModels = await trees_task.finish(get_tree())
	kit.trees = TreeKit.commit(tree_models, materials.trees)
	tree_kit = kit.trees
	_progress("city setup: trees")
	var sea := world.get_sea()
	if sea != null:
		kit.sea = sea.outline
		var lo := Vector2(INF, INF)
		var hi := Vector2(-INF, -INF)
		for p in sea.outline:
			lo = lo.min(p)
			hi = hi.max(p)
		kit.sea_box = Rect2(lo, hi - lo)
	kit.signs = SignCategories.shared()
	kit.palettes = AreaPalettes.load_file()
	if headless and pack100_buildings and BuildingPack.available():
		building_pack = BuildingPack.load_pack(true)
		if building_pack.error != "":
			push_warning(building_pack.error)
		else:
			kit.building_pack = building_pack
		_progress("city setup: building pack")
	elif pack_task != null:
		building_pack = await pack_task.finish(get_tree())
		if building_pack.error != "":
			push_warning(building_pack.error)
		else:
			kit.building_pack = building_pack
		_progress("city setup: building pack")
	kit.landmarks = landmarks
	# The homes for sale keep their own footprint (G-2480): their door and board are on its wall.
	kit.own_footprint = HomeListings.osm_ids()
	# The built hospitals (G-1350): the chunks leave their ground clear, the layer draws them.
	kit.hospitals = HospitalSites.all()
	var hospital_layer := HospitalLayer.make(self, kit.hospitals)
	if clear_task != null:
		kit.clearway = await clear_task.finish(get_tree())
		if kit.clearway.error != "":
			push_warning(kit.clearway.error)
	_progress("city setup: clearway")
	if focus_node == null and focus == Vector2.ZERO:
		focus = spawn["point"]
	streamer.focus = _focus_world()
	streamer.start(kit)
	add_child(hospital_layer)
	airports = AirportLayer.make(self, AirportRegistry.data())
	add_child(airports)
	var fixed: Dictionary = _build_fixed() if headless else await fixed_task.finish(get_tree())
	_progress("city setup: landmark models")
	var fixed_nodes: Array = fixed["nodes"]
	for node: Node3D in fixed_nodes:
		_fixed.add_child(node)
	# The heroes' own atlas materials follow the preset's lighting like the shared ones (G-452).
	var fixed_materials: Array = fixed["materials"]
	for m: StandardMaterial3D in fixed_materials:
		materials.add_hero(m)
	_place_preview_camera()
	ready_to_stream.emit()
	return ""


func _progress(what: String) -> void:
	if progress.is_valid():
		progress.call(what)


## The railway's index arrived (G-383): chunks built from now on keep plants clear of the tracks,
## and the ones already in the scene lose the plants within `TreePlan.RAIL_MARGIN` of a track.
func set_rail_index(index: RailIndex) -> int:
	if streamer == null or streamer.kit == null:
		return 0
	streamer.kit.rail_index = index
	var removed := 0
	for b in streamer.shown_builds():
		if b.tree_batch == null:
			continue
		var centre := b.centre
		removed += b.tree_batch.prune(func(p: Vector3) -> bool:
			return index.track_distance(Vector2(p.x + centre.x, p.z + centre.y)) < TreePlan.RAIL_MARGIN)
	return removed


## The nearest road point to SPAWN_NEAR and its heading (worker thread).
func _find_spawn() -> Dictionary:
	var hit := nearest_road_point(start_near)
	return {"point": hit.get("point", start_near), "heading": hit.get("heading", 0.0)}


## Nearest drivable road point to a world point (`CityLayout.nearest_road_point`); may build a
## tile's layout, so prefer a worker thread.
func nearest_road_point(point: Vector2) -> Dictionary:
	return layouts.layout_for(source.cell_at(point)).nearest_road_point(point)


## True when `point` sits inside the nearest drivable road's carriageway, `margin` metres past its
## edge (G-741: a passenger stepping off a bus must land off the road, never on it).
func on_carriageway(point: Vector2, margin: float = 0.0) -> bool:
	var layout := layouts.layout_for(source.cell_at(point))
	var hit := layout.nearest_road_point(point)
	if hit.is_empty():
		return false
	var road := layout.roads[int(hit["road_index"])]
	return float(hit["distance"]) < road.width / 2.0 + margin


## Landmarks, sea and edge walls as nodes outside the tree (worker thread). Landmark models come
## from their specs and GLBs (`LandmarkModels`, G-183); the GLBs load here, on the worker.
func _build_fixed() -> Dictionary:
	var out: Array = []
	var hero_materials: Array[StandardMaterial3D] = []
	var bounds := source.get_bounds()
	for spec in landmarks:
		if not bounds.has_point(spec.origin):
			continue
		var built := LandmarkModels.build(spec, materials.landmark)
		if built.error != "":
			push_warning(built.error)
		if built.node != null:
			out.append(built.node)
		if built.material != null:
			hero_materials.append(built.material)
	var sea := source.get_sea()
	if sea != null and sea.outline.size() >= 3:
		out.append(_sea(sea))
	out.append(_edges(source.get_bounds()))
	return {"nodes": out, "materials": hero_materials}


## Places itself at its world point when it enters the tree, and follows the floating origin.
class _Placed:
	extends Node3D
	var world: Vector2

	func _enter_tree() -> void:
		position = WorldOrigin.to_scene(world)
		add_to_group(WorldOrigin.GROUP)


## The sea is drawn by the chunks it covers (ground water, `GroundMeshes.sea`); here only an
## invisible wall a few metres out
## past the surf (`coastSolids`), so nobody walks or drives into the water.
func _sea(sea: WorldSea) -> Node3D:
	var holder := _Placed.new()
	holder.name = "Sea"
	var c := Vector2.ZERO
	for p in sea.outline:
		c += p
	c /= sea.outline.size()
	holder.world = c
	var faces := PackedVector3Array()
	var bounds := source.get_bounds().grow(50.0)
	var coast := sea.coast
	const SURF := 6.0
	for i in coast.size() - 1:
		var a := coast[i]
		var e := coast[i + 1]
		if not bounds.has_point(a) and not bounds.has_point(e):
			continue
		var length := a.distance_to(e)
		if length < 0.5:
			continue
		var d := (e - a) / length
		var o := Vector2(-d.y, d.x) * (SURF + 1.0)
		var pieces := maxi(1, ceili(length / 200.0))
		for k in pieces:
			var p0 := a + (e - a) * (float(k) / pieces)
			var p1 := a + (e - a) * (float(k + 1) / pieces)
			if not bounds.has_point(p0) and not bounds.has_point(p1):
				continue
			var mid := (p0 + p1) / 2.0 + o - c
			ChunkBuilder.solid_box(faces, Vector3(mid.x, 2.0, mid.y), Vector3(1.0, 2.5, length / pieces / 2.0 + 0.6), atan2(-d.x, -d.y))
	if not faces.is_empty():
		var body := StaticBody3D.new()
		body.name = "CoastWall"
		var shape := ConcavePolygonShape3D.new()
		shape.backface_collision = true
		shape.set_faces(faces)
		var cs := CollisionShape3D.new()
		cs.shape = shape
		body.add_child(cs)
		holder.add_child(body)
	var arms := Breakwaters.make(coast, c)
	if arms != null:
		holder.add_child(arms)
	return holder


## Four invisible walls round the playable area (`boundarySolids`).
func _edges(bounds: Rect2) -> Node3D:
	var holder := _Placed.new()
	holder.name = "Edges"
	var c := bounds.get_center()
	holder.world = c
	var faces := PackedVector3Array()
	var hw := bounds.size.x / 2.0
	var hd := bounds.size.y / 2.0
	ChunkBuilder.solid_box(faces, Vector3(-hw - 1, 6, 0), Vector3(1, 6, hd + 2), 0.0)
	ChunkBuilder.solid_box(faces, Vector3(hw + 1, 6, 0), Vector3(1, 6, hd + 2), 0.0)
	ChunkBuilder.solid_box(faces, Vector3(0, 6, -hd - 1), Vector3(hw + 2, 6, 1), 0.0)
	ChunkBuilder.solid_box(faces, Vector3(0, 6, hd + 1), Vector3(hw + 2, 6, 1), 0.0)
	var body := StaticBody3D.new()
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	holder.add_child(body)
	return holder


func _focus_world() -> Vector2:
	if focus_node != null and focus_node.is_inside_tree():
		return WorldOrigin.to_world(focus_node.global_position)
	return focus


func _process(_delta: float) -> void:
	if streamer == null or not streamer.active:
		return
	if manage_origin and focus_node != null:
		WorldOrigin.follow(focus_node.global_position)
	var f := _focus_world()
	streamer.focus = f
	# The ground plane follows the focus (Jolt caps a boundary plane's size, G-55).
	var here := WorldOrigin.to_scene(f)
	_ground.global_position = Vector3(snappedf(here.x, 100.0), 0.0, snappedf(here.z, 100.0))


func _on_chunk_shown(cell: Vector2i) -> void:
	var b := streamer.build_of(cell)
	if b != null and drawn_ground != null:
		drawn_ground.add_chunk(cell, b.surface_tops, b.surface_ys, b.rural)


## Scene height of the drawn ground under a scene point, for a figure standing at that point's
## height (the deck it is on, or the street below a flyover). 0 before the city is set up.
func drawn_ground_y(scene_pos: Vector3) -> float:
	if drawn_ground == null:
		return 0.0
	return drawn_ground.height_at(WorldOrigin.to_world(scene_pos), scene_pos.y)


## True when the chunks round a point (world metres) are in the scene with their colliders.
func world_ready_around(point: Vector2, radius: float = -1.0) -> bool:
	return streamer != null and streamer.kit != null and streamer.world_ready_around(point, radius)


func wait_ready_around(point: Vector2, radius: float = -1.0, max_frames: int = 60 * 120) -> bool:
	return await streamer.wait_ready_around(point, radius, max_frames)


## True once the ground's collider is in the physics world (a ray from above hits it).
func ground_ready() -> bool:
	if not is_inside_tree():
		return false
	var here := WorldOrigin.to_scene(_focus_world())
	var query := PhysicsRayQueryParameters3D.create(here + Vector3(0, 50, 0), here + Vector3(0, -50, 0))
	return not get_world_3d().direct_space_state.intersect_ray(query).is_empty()


## Moves streaming to a world point (and the preview camera there).
func look_at_world(point: Vector2, heading: float, back: float = 9.0, height: float = 3.2) -> void:
	focus = point
	focus_node = null
	if streamer != null:
		streamer.focus = point
	_place_camera(point, heading, back, height)


func _place_preview_camera() -> void:
	_place_camera(spawn.get("point", focus), spawn.get("heading", 0.0), 9.0, 3.2)


func _place_camera(point: Vector2, heading: float, back: float, height: float) -> void:
	if camera == null:
		return
	var forward := Vector3(-sin(heading), 0.0, -cos(heading))
	var target := WorldOrigin.to_scene(point, 1.5) + forward * 12.0
	camera.look_at_from_position(WorldOrigin.to_scene(point, height) - forward * back, target)
