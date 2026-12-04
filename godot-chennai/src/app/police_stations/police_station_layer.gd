class_name PoliceStationLayer
extends Node
## Police stations in the streamed city (decisions G-915, G-916, G-917): at every OpenStreetMap
## police point of the world data (`PoliceStations.points`), a station kit when its chunk is shown.
##
## - A chunk shown: each station point in it is planned on a worker (`PoliceStations.plan`, from
##   the chunk's layout and the buildings and trees of the loaded chunks round it); the heights of
##   its props are read on the main thread from the drawn ground; its mesh is built on a worker
##   (`StationModels.build`); then one node joins the scene (in `WorldOrigin.GROUP`): one
##   vertex-coloured mesh (one draw call), the RDF1 cones and sawhorse as MultiMeshes switched by
##   distance (`RoadWorksLayer.add_props`, at most four more calls near), and box colliders for the
##   walls, posts and block. The place models of the plan (G-919: the station building of the two
##   larger compounds, the guard booth, the road-side check post; `assets/buildings/police`, CC BY
##   with credits on the ABOUT page) are one MeshInstance3D per LOD, switched by the distances of
##   their manifests: one more draw call per model near. A chunk hidden: its stations go.
## - The rack: once a station is planned, its rack pickup (`GameContent.police_rack`: weapon,
##   rounds, the crime of taking it) is handed to `add_pickup` (`ArmsWiring.add_spot`). It stays
##   known after the chunk goes, so its "taken" time keeps running.
## - The parked police car: one parking spot per station (`parking_spots`, given to
##   `ParkedVehicles` at start), resolved to the kerb of the nearest road like every parked vehicle.
## Holds no gameplay.

const PROP_KINDS: Array[StringName] = [&"cone", &"sawhorse"]
## The place models (G-919): <id>.glb, <id>_lod1.glb, <id>_lod2.glb and <id>.json in MODEL_DIR.
const MODEL_DIR := "res://assets/buildings/police/"
const MODEL_IDS: Array[StringName] = [&"police_station_b", &"police_station_a", &"guard_booth", &"checkpoint_post"]
const MODEL_LODS := 3
## A station's view ends here (metres from the camera).
const VIEW_END := 320.0

var world: CityWorld
## Station points (world metres) and, per chunk cell, the indices of the points in it.
var points := PackedVector2Array()
var _by_cell: Dictionary[Vector2i, PackedInt32Array] = {}
## The rack rule ({} : no racks).
var rack_rule: Dictionary = {}
## Called with each rack's pickup spot Dictionary (unset: no racks given out).
var add_pickup: Callable = Callable()
var sites: Dictionary[int, PoliceStations.Site] = {}
var views: Dictionary[int, Node3D] = {}
var builts: Dictionary[int, StationModels.Built] = {}
var stats: Dictionary = {"planned": 0, "shown": 0, "compound": 0, "frontage": 0, "board": 0, "racks": 0, "models": 0}
var body_material: StandardMaterial3D
var prop_meshes: Dictionary[StringName, Array] = {}
## Place model id -> its LOD meshes (Array of Mesh) and where each LOD ends (metres from the camera).
var model_meshes: Dictionary[StringName, Array] = {}
var model_ends: Dictionary[StringName, PackedFloat32Array] = {}
var use_models: bool = true
var _prop_loads: PackedStringArray = PackedStringArray()
var _props_ready := false
var _plans: Dictionary[int, BackgroundTask] = {}
var _builds: Dictionary[int, BackgroundTask] = {}
var _cell_sites: Dictionary[Vector2i, PackedInt64Array] = {}
var _racks_given: Dictionary[int, bool] = {}


static func make(city: CityWorld, station_points: PackedVector2Array, rule: Dictionary = {}) -> PoliceStationLayer:
	var l := PoliceStationLayer.new()
	l.name = "PoliceStationLayer"
	l.world = city
	l.points = station_points
	l.rack_rule = rule
	return l


## One parking spot for a police car at each station point (resolved to the nearest kerb by
## `ParkedVehicles` like the others; ids from the point, so they are stable).
static func parking_spots(station_points: PackedVector2Array) -> Array[ParkingSpots.Spot]:
	var out: Array[ParkingSpots.Spot] = []
	if VehicleCatalog.variant(&"police") == null:
		return out
	for p in station_points:
		var s := ParkingSpots.Spot.new()
		s.id = StringName("police-station-%d" % PoliceStations.id_of(p))
		s.variant = &"police"
		s.near = p
		out.append(s)
	return out


## The GLB files of a place model, LOD0 first.
static func model_files(id: StringName) -> PackedStringArray:
	var out := PackedStringArray()
	for i in MODEL_LODS:
		out.append(MODEL_DIR + ("%s.glb" % id if i == 0 else "%s_lod%d.glb" % [id, i]))
	return out


## Where each LOD of a place model ends (metres from the camera), from its manifest's
## lod_distances_m (LOD0 -> LOD1, LOD1 -> LOD2, LOD2 -> hidden).
static func model_lod_ends(id: StringName) -> PackedFloat32Array:
	var out := PackedFloat32Array([20.0, 80.0, 250.0])
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(MODEL_DIR + "%s.json" % id))
	if parsed is Dictionary and (parsed as Dictionary).get("lod_distances_m") is Array:
		var d: Array = (parsed as Dictionary)["lod_distances_m"]
		for i in mini(d.size(), MODEL_LODS):
			if d[i] != null:
				out[i] = float(d[i])
	return out


## The rack pickup of a planned station, or {} without a rule.
static func rack_spot(s: PoliceStations.Site, rule: Dictionary, ground_y: float = 0.0) -> Dictionary:
	if rule.is_empty() or not s.has_rack or not Weapons.is_weapon(str(rule.get("weapon", ""))):
		return {}
	var at := s.rack_world()
	return {
		"id": "%s%d" % [str(rule.get("id_prefix", "police-rack-")), s.id],
		"weapon": str(rule["weapon"]),
		"ammo": int(rule.get("ammo", 0)),
		"x": at.x,
		"z": at.y,
		"y": ground_y,
		"crime": str(rule.get("crime", "")),
	}


func _ready() -> void:
	body_material = StandardMaterial3D.new()
	body_material.vertex_color_use_as_albedo = true
	body_material.roughness = 0.9
	body_material.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	var size := world.source.get_chunk_size()
	for i in points.size():
		var cell := world.source.cell_at(points[i])
		if not _by_cell.has(cell):
			_by_cell[cell] = PackedInt32Array()
		_by_cell[cell].append(i)
	if size <= 0.0:
		return
	if use_models:
		for kind: StringName in PROP_KINDS:
			for f: String in RoadWorksLayer.PROP_FILES[kind]:
				var path := RoadWorksLayer.PROP_DIR + f
				if ResourceLoader.exists(path) and ResourceLoader.load_threaded_request(path, "PackedScene") == OK:
					_prop_loads.append(path)
		for id in MODEL_IDS:
			model_ends[id] = model_lod_ends(id)
			for path in model_files(id):
				if ResourceLoader.exists(path) and ResourceLoader.load_threaded_request(path, "PackedScene") == OK:
					_prop_loads.append(path)
	_props_ready = _prop_loads.is_empty()
	world.streamer.chunk_shown.connect(_on_chunk_shown)
	world.streamer.chunk_hidden.connect(_on_chunk_hidden)
	for cell in world.streamer.shown_cells():
		_on_chunk_shown(cell)


## Loading work: the stations of the chunks round the start in place (game time, bounded).
func prepare() -> String:
	for i in 60 * 20:
		_collect()
		if _plans.is_empty() and _builds.is_empty() and _props_ready:
			return ""
		await get_tree().process_frame
	return ""


func _on_chunk_shown(cell: Vector2i) -> void:
	if not _by_cell.has(cell) or _cell_sites.has(cell):
		return
	var layout := world.layouts.layout_for(cell)
	if layout == null:
		return
	var buildings: Array[Building] = []
	var trees: Array[WorldTree] = []
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var b := world.streamer.build_of(cell + Vector2i(dx, dz))
			if b != null and b.chunk != null:
				buildings.append_array(b.chunk.buildings)
				trees.append_array(b.chunk.trees)
	var ids := PackedInt64Array()
	for i in _by_cell[cell]:
		var p := points[i]
		var id := PoliceStations.id_of(p)
		ids.append(id)
		if sites.has(id) or _plans.has(id):
			continue
		_plans[id] = BackgroundTask.start(func() -> PoliceStations.Site: return PoliceStations.plan(p, layout, buildings, StreetFurniture.building_boxes(buildings), trees))
	_cell_sites[cell] = ids


func _on_chunk_hidden(cell: Vector2i) -> void:
	if not _cell_sites.has(cell):
		return
	for id in _cell_sites[cell]:
		if _plans.has(id):
			_plans[id].result()
			_plans.erase(id)
		if _builds.has(id):
			_builds[id].result()
			_builds.erase(id)
		if views.has(id):
			views[id].queue_free()
			views.erase(id)
		builts.erase(id)
		sites.erase(id)
	_cell_sites.erase(cell)
	stats["shown"] = views.size()


func _ground(p: Vector2) -> float:
	return world.drawn_ground.height_at(p, 0.0) if world.drawn_ground != null else 0.0


func _collect() -> void:
	if not _props_ready:
		_collect_props()
		if not _props_ready:
			return
	for id: int in _plans.keys():
		var task: BackgroundTask = _plans[id]
		if not task.is_done():
			continue
		_plans.erase(id)
		var s := task.result() as PoliceStations.Site
		if s == null:
			continue
		sites[id] = s
		stats["planned"] = int(stats["planned"]) + 1
		stats[String(s.kind)] = int(stats.get(String(s.kind), 0)) + 1
		# Props stand on the drawn ground (a footpath slab, a verge or the earth), read here on the
		# main thread; the frame's own height is the ground at its centre.
		var base := _ground(s.centre) if s.kind != PoliceStations.COMPOUND else 0.0
		for kind: StringName in s.props:
			var list: Array = s.props[kind]
			for k in list.size():
				var at: Vector3 = list[k]
				at.y = _ground(s.to_world(at)) - base
				list[k] = at
		s.rack.y = _ground(s.to_world(s.rack)) - base
		if not _racks_given.has(id) and add_pickup.is_valid():
			var spot := rack_spot(s, rack_rule, 0.0)
			if not spot.is_empty():
				spot["y"] = _ground(s.rack_world())
				add_pickup.call(spot)
				_racks_given[id] = true
				stats["racks"] = _racks_given.size()
		_builds[id] = BackgroundTask.start(_build.bind(s, body_material))
	for id: int in _builds.keys():
		var t: BackgroundTask = _builds[id]
		if not t.is_done():
			continue
		_builds.erase(id)
		var r: Array = t.result()
		if sites.has(id):
			_show(sites[id], r)


func _collect_props() -> void:
	for path in _prop_loads:
		if ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return
	for kind: StringName in PROP_KINDS:
		var meshes: Array[Mesh] = []
		for f: String in RoadWorksLayer.PROP_FILES[kind]:
			var path := RoadWorksLayer.PROP_DIR + f
			var mesh: Mesh = null
			if _prop_loads.has(path) and ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_LOADED:
				mesh = RoadWorksLayer.mesh_of(ResourceLoader.load_threaded_get(path) as PackedScene)
			if mesh == null:
				meshes.clear()
				break
			meshes.append(mesh)
		if not meshes.is_empty():
			prop_meshes[kind] = meshes
	for id in MODEL_IDS:
		var levels: Array[Mesh] = []
		for path in model_files(id):
			if not _prop_loads.has(path) or ResourceLoader.load_threaded_get_status(path) != ResourceLoader.THREAD_LOAD_LOADED:
				levels.clear()
				break
			var mesh := RoadWorksLayer.mesh_of(ResourceLoader.load_threaded_get(path) as PackedScene)
			if mesh == null:
				levels.clear()
				break
			levels.append(mesh)
		if not levels.is_empty():
			model_meshes[id] = levels
	_prop_loads.clear()
	_props_ready = true


static func _build(s: PoliceStations.Site, material: Material) -> Array:
	var b := StationModels.build(s)
	return [b, b.body.commit(material)]


func _show(s: PoliceStations.Site, r: Array) -> void:
	var b := r[0] as StationModels.Built
	var node := Node3D.new()
	node.name = "PoliceStation_%d" % s.id
	var base := _ground(s.centre) if s.kind != PoliceStations.COMPOUND else 0.0
	node.position = WorldOrigin.to_scene(s.centre, base)
	node.rotation.y = s.yaw
	var mesh := r[1] as ArrayMesh
	if mesh != null:
		var mi := MeshInstance3D.new()
		mi.name = "Body"
		mi.mesh = mesh
		mi.visibility_range_end = VIEW_END
		node.add_child(mi)
	var wb := WorksModels.Built.new()
	wb.props = b.props
	RoadWorksLayer.add_props(node, wb, prop_meshes)
	add_models(node, b.models, model_meshes, model_ends)
	if not b.solids.is_empty():
		var body := StaticBody3D.new()
		body.name = "Solids"
		body.collision_layer = PhysicsLayers.WORLD
		body.collision_mask = 0
		for solid: Array in b.solids:
			var shape := BoxShape3D.new()
			shape.size = solid[1] as Vector3
			var cs := CollisionShape3D.new()
			cs.shape = shape
			cs.transform = solid[0] as Transform3D
			body.add_child(cs)
		node.add_child(body)
	add_child(node)
	node.add_to_group(WorldOrigin.GROUP)
	views[s.id] = node
	builts[s.id] = b
	stats["shown"] = views.size()
	for id: StringName in b.models:
		stats["models"] = int(stats["models"]) + b.models[id].size()


## The place models under `node`: per model one MeshInstance3D per LOD, each shown from where the
## LOD before it ends to its own end. Models whose meshes did not load are left out.
static func add_models(node: Node3D, models: Dictionary[StringName, Array], meshes: Dictionary[StringName, Array], ends: Dictionary[StringName, PackedFloat32Array]) -> void:
	for id: StringName in models:
		if not meshes.has(id):
			continue
		var levels: Array = meshes[id]
		var lod_ends: PackedFloat32Array = ends.get(id, PackedFloat32Array([20.0, 80.0, 250.0]))
		var k := 0
		for xf: Transform3D in models[id]:
			for i in levels.size():
				var mi := MeshInstance3D.new()
				mi.name = "%s_%d_lod%d" % [id, k, i]
				mi.mesh = levels[i] as Mesh
				mi.transform = xf
				mi.visibility_range_begin = 0.0 if i == 0 else lod_ends[i - 1]
				mi.visibility_range_end = lod_ends[mini(i, lod_ends.size() - 1)]
				node.add_child(mi)
			k += 1


func _process(_dt: float) -> void:
	_collect()


func _exit_tree() -> void:
	for id: int in _plans:
		_plans[id].result()
	_plans.clear()
	for id: int in _builds:
		_builds[id].result()
	_builds.clear()
