class_name StreetDressingLayer
extends Node3D
## Street dressing in the streamed city (decision G-918): the benches, bins, cones, guard rails and
## water drums `StreetDressing.for_chunk` plans for each shown chunk (on a worker), drawn near the
## camera only, at most two draw calls a kind whatever the number of chunks: every REFRESH seconds
## (or when the camera has moved REFRESH_MOVE metres) the items within DRAW_RANGE go into one
## MultiMesh per kind and level of detail, the near level within that kind's NEAR metres.
##
## Models: the bench and the bin are the scripted ones of the mapped street objects
## (`DetailModels`, G-191); the cone and the guard rail the owner-approved RDF1 set (G-640,
## `assets/props/road_works/`); the water drum the WAT1 model (copied to `assets/props/street/`: `assets/real/` does not ship).
## Colliders (G-1450, was none): the items within `DressingSolids.REACH` of the camera get a box the
## size of their model in one pooled body: benches stand, bins, cones, drums and rails give way to a
## vehicle (knocked over by `StreetKnocks`) and are not drawn again. The heights come from the drawn
## ground (`GroundSurface`), read on the main thread when a chunk's plan arrives.
## Holds no gameplay.

const DRAW_RANGE := 110.0
const REFRESH := 0.4
const REFRESH_MOVE := 4.0
## Per kind: how far it is drawn (metres), how many of the nearest within `NEAR` get the near
## model, and how many in all (the rest are not drawn). Phone budget (G-918): at most
## `max_triangles()` triangles and two draw calls a kind (one for the scripted bench and bin).
const RANGE: Dictionary[StringName, float] = {&"bench": 110.0, &"bin": 90.0, &"cone": 60.0, &"rail": 45.0, &"drum": 60.0}
const NEAR_CAP: Dictionary[StringName, int] = {&"cone": 8, &"rail": 4, &"drum": 4}
const MAX_PER_KIND: Dictionary[StringName, int] = {&"bench": 60, &"bin": 60, &"cone": 40, &"rail": 24, &"drum": 30}
## Kind -> model files, nearest level first (the first and the last are used).
const FILES: Dictionary[StringName, Array] = {
	&"cone": ["res://assets/props/road_works/traffic_cone.glb", "res://assets/props/road_works/traffic_cone_lod2.glb"],
	&"rail": ["res://assets/props/road_works/barrier_crowd_rail.glb", "res://assets/props/road_works/barrier_crowd_rail_lod1.glb"],
	&"drum": ["res://assets/props/street/water_drum_200l.glb", "res://assets/props/street/water_drum_200l_lod2.glb"],
}
## Where a kind's near level ends (metres from the camera).
const NEAR: Dictionary[StringName, float] = {&"cone": 15.0, &"rail": 10.0, &"drum": 10.0}

var world: CityWorld
var active: bool = true
var use_models: bool = true
## Cell -> its items (world positions) and their ground heights.
var items: Dictionary[Vector2i, Array] = {}
var heights: Dictionary[Vector2i, PackedFloat32Array] = {}
var stats: Dictionary = {"planned": 0, "drawn": 0, "draw_calls": 0, "triangles": 0}
## Kind -> meshes [near, far] (scripted kinds: one mesh used for both).
var meshes: Dictionary[StringName, Array] = {}
## Kind -> [near MultiMeshInstance3D, far MultiMeshInstance3D].
var instances: Dictionary[StringName, Array] = {}
var material: StandardMaterial3D
var _plans: Dictionary[Vector2i, BackgroundTask] = {}
var _loads: PackedStringArray = PackedStringArray()
var _ready_models := false
var _clock := 0.0
var _last_at := Vector3(INF, INF, INF)
var _dirty := true
var _tri_cache: Dictionary[Mesh, int] = {}
## Colliders near the camera (G-1450); `collide` off: none, as before (a before and after comparison).
var solids: DressingSolids
var collide: bool = true
## Items knocked over: Vector3i(cell x, cell y, index in the cell's plan) (plans are the same every time).
var down: Dictionary[Vector3i, bool] = {}
## Kind -> [half size, centre] of its box, from its near model's bounds.
var _boxes: Dictionary[StringName, Array] = {}


static func make(city: CityWorld) -> StreetDressingLayer:
	var l := StreetDressingLayer.new()
	l.name = "StreetDressingLayer"
	l.world = city
	return l


func _ready() -> void:
	add_to_group(WorldOrigin.GROUP)
	material = StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.9
	material.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	var detail := DetailModels.create()
	meshes[&"bench"] = [detail.models[&"bench"].commit(material)]
	meshes[&"bin"] = [detail.models[&"waste_basket"].commit(material)]
	if use_models:
		for kind: StringName in FILES:
			for path: String in FILES[kind]:
				if ResourceLoader.exists(path) and ThreadedLoads.request(path, "PackedScene") == OK:
					_loads.append(path)
	_ready_models = _loads.is_empty()
	for kind: StringName in StreetDressing.KINDS:
		var pair: Array = []
		for lod in 2:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			var mi := MultiMeshInstance3D.new()
			mi.name = "%s_%d" % [kind, lod]
			mi.multimesh = mm
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
			add_child(mi)
			pair.append(mi)
		instances[kind] = pair
	solids = DressingSolids.make()
	solids.on_down = func(key: Vector3i) -> void:
		down[key] = true
		_dirty = true
	add_child(solids)
	world.streamer.chunk_shown.connect(_on_chunk_shown)
	world.streamer.chunk_hidden.connect(_on_chunk_hidden)
	for cell in world.streamer.shown_cells():
		_on_chunk_shown(cell)


## Loading work: the chunks round the start dressed (game time, bounded).
func prepare() -> String:
	for i in 60 * 20:
		_collect()
		if _plans.is_empty() and _ready_models:
			_refresh(_focus())
			return ""
		await get_tree().process_frame
	return ""


func _on_chunk_shown(cell: Vector2i) -> void:
	if _plans.has(cell) or items.has(cell):
		return
	var layout := world.layouts.layout_for(cell)
	if layout == null:
		return
	var b := world.streamer.build_of(cell)
	if b == null or b.chunk == null:
		return
	var buildings: Array[Building] = []
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var n := world.streamer.build_of(cell + Vector2i(dx, dz))
			if n != null and n.chunk != null:
				buildings.append_array(n.chunk.buildings)
	var trees := b.chunk.trees
	var rural := b.chunk.buildings.size() < RoadDetail.RURAL_BUILDINGS
	_plans[cell] = BackgroundTask.start(func() -> Array[StreetDressing.Item]: return StreetDressing.for_chunk(layout, cell, buildings, StreetFurniture.building_boxes(buildings), trees, rural))


func _on_chunk_hidden(cell: Vector2i) -> void:
	if _plans.has(cell):
		_plans[cell].result()
		_plans.erase(cell)
	if items.erase(cell):
		heights.erase(cell)
		_dirty = true


func _collect() -> void:
	if not _ready_models:
		_collect_models()
	for cell: Vector2i in _plans.keys():
		var t: BackgroundTask = _plans[cell]
		if not t.is_done():
			continue
		_plans.erase(cell)
		var list: Array = t.result()
		var hs := PackedFloat32Array()
		hs.resize(list.size())
		for i in list.size():
			var it := list[i] as StreetDressing.Item
			hs[i] = world.drawn_ground.height_at(it.position, 0.0) if world.drawn_ground != null else 0.0
		items[cell] = list
		heights[cell] = hs
		stats["planned"] = int(stats["planned"]) + list.size()
		_dirty = true


func _collect_models() -> void:
	for path in _loads:
		if ThreadedLoads.status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return
	for kind: StringName in FILES:
		var list: Array = []
		for path: String in FILES[kind]:
			var mesh: Mesh = null
			if _loads.has(path) and ThreadedLoads.status(path) == ResourceLoader.THREAD_LOAD_LOADED:
				mesh = RoadWorksLayer.mesh_of(ThreadedLoads.take(path) as PackedScene)
			if mesh == null:
				list.clear()
				break
			list.append(mesh)
		if not list.is_empty():
			meshes[kind] = list
	_loads.clear()
	_ready_models = true
	_dirty = true


func _focus() -> Vector3:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	return cam.global_position if cam != null else WorldOrigin.to_scene(world.streamer.focus)


## The instances within each kind's RANGE of `at` (scene position) into the MultiMeshes: nearest
## first, the first NEAR_CAP within NEAR on the near model, up to MAX_PER_KIND in all.
func _refresh(at: Vector3) -> void:
	_last_at = at
	_dirty = false
	var found: Dictionary[StringName, Array] = {}
	for kind: StringName in StreetDressing.KINDS:
		found[kind] = []
	var here := global_position
	if active:
		for cell: Vector2i in items:
			var list: Array = items[cell]
			var hs: PackedFloat32Array = heights[cell]
			for i in list.size():
				var it := list[i] as StreetDressing.Item
				if not meshes.has(it.kind) or down.has(Vector3i(cell.x, cell.y, i)):
					continue
				var p := WorldOrigin.to_scene(it.position, hs[i])
				var d2 := Vector2(p.x - at.x, p.z - at.z).length_squared()
				var reach: float = RANGE.get(it.kind, DRAW_RANGE)
				if d2 <= reach * reach:
					found[it.kind].append([d2, Transform3D(Basis(Vector3.UP, it.yaw), p - here)])
	var drawn := 0
	var calls := 0
	var tris := 0
	for kind: StringName in StreetDressing.KINDS:
		var list: Array = found[kind]
		list.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
		var near: Array = []
		var far: Array = []
		var lim: float = NEAR.get(kind, -1.0)
		var cap: int = NEAR_CAP.get(kind, 0)
		for e: Array in list.slice(0, int(MAX_PER_KIND.get(kind, 40))):
			if lim < 0.0 or (near.size() < cap and float(e[0]) <= lim * lim):
				near.append(e[1])
			else:
				far.append(e[1])
		var pair: Array = instances[kind]
		var levels: Array = meshes.get(kind, [])
		for lod in 2:
			var mi := pair[lod] as MultiMeshInstance3D
			var xfs: Array = near if lod == 0 else far
			var mm := mi.multimesh
			mm.instance_count = 0
			mm.mesh = (levels[mini(lod, levels.size() - 1)] as Mesh) if not levels.is_empty() else null
			mm.instance_count = xfs.size() if mm.mesh != null else 0
			for i in mm.instance_count:
				mm.set_instance_transform(i, xfs[i] as Transform3D)
			mi.visible = mm.instance_count > 0
			if mm.instance_count > 0:
				drawn += mm.instance_count
				calls += mm.mesh.get_surface_count()
				if not _tri_cache.has(mm.mesh):
					_tri_cache[mm.mesh] = mesh_triangles(mm.mesh)
				tris += mm.instance_count * _tri_cache[mm.mesh]
	stats["drawn"] = drawn
	stats["draw_calls"] = calls
	stats["triangles"] = tris
	update_solids(at)


## The boxes of the items within `DressingSolids.REACH` of `at` (scene), nearest first (G-1450).
func update_solids(at: Vector3) -> void:
	if solids == null:
		return
	var near: Array = []
	if collide and active:
		var here := global_position
		var reach := DressingSolids.REACH
		var at_world := WorldOrigin.to_world(at)
		for cell: Vector2i in items:
			if world.streamer.kit != null and world.streamer.distance_to_cell(cell, at_world) > reach:
				continue
			var list: Array = items[cell]
			var hs: PackedFloat32Array = heights[cell]
			for i in list.size():
				var it := list[i] as StreetDressing.Item
				var key := Vector3i(cell.x, cell.y, i)
				if down.has(key) or not meshes.has(it.kind):
					continue
				var p := WorldOrigin.to_scene(it.position, hs[i])
				var d2 := Vector2(p.x - at.x, p.z - at.z).length_squared()
				if d2 > reach * reach:
					continue
				var box := _box_of(it.kind)
				near.append([key, it.kind, p - here, it.yaw, box[0], box[1], (meshes[it.kind] as Array)[0], d2])
		near.sort_custom(func(a: Array, b: Array) -> bool: return float(a[7]) < float(b[7]))
	solids.update(at, near)


## Half size and centre (x, z middle; y bottom) of a kind's box: its near model's bounds.
func _box_of(kind: StringName) -> Array:
	if not _boxes.has(kind):
		var mesh := (meshes[kind] as Array)[0] as Mesh
		var aabb := mesh.get_aabb() if mesh != null else AABB(Vector3(-0.3, 0.0, -0.3), Vector3(0.6, 0.8, 0.6))
		_boxes[kind] = [aabb.size / 2.0, Vector3(aabb.get_center().x, aabb.position.y, aabb.get_center().z)]
	return _boxes[kind]


## The most triangles the layer can draw with the loaded meshes (the phone budget's bound).
func max_triangles() -> int:
	var n := 0
	for kind: StringName in StreetDressing.KINDS:
		var levels: Array = meshes.get(kind, [])
		if levels.is_empty():
			continue
		var total: int = MAX_PER_KIND.get(kind, 40)
		var near: int = mini(total, NEAR_CAP.get(kind, total)) if NEAR.has(kind) else total
		n += near * mesh_triangles(levels[0] as Mesh) + (total - near) * mesh_triangles(levels[levels.size() - 1] as Mesh)
	return n


## Triangles of a mesh (all surfaces).
static func mesh_triangles(mesh: Mesh) -> int:
	var n := 0
	if mesh == null:
		return 0
	for s in mesh.get_surface_count():
		var idx: Variant = mesh.surface_get_arrays(s)[Mesh.ARRAY_INDEX]
		if idx is PackedInt32Array and (idx as PackedInt32Array).size() > 0:
			n += (idx as PackedInt32Array).size() / 3
		else:
			n += (mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	return n


func _process(dt: float) -> void:
	_collect()
	_clock -= dt
	var at := _focus()
	if _dirty or (_clock <= 0.0 and at.distance_to(_last_at) > REFRESH_MOVE):
		_clock = REFRESH
		_refresh(at)
	elif solids != null and solids.wants_update(at):
		# The boxes follow the camera more closely than the drawing (a fast car must not outrun them).
		update_solids(at)


func _exit_tree() -> void:
	for cell: Vector2i in _plans:
		_plans[cell].result()
	_plans.clear()
