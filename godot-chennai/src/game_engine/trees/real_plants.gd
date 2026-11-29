class_name RealPlants
extends RefCounted
## The owner-approved green models (G-670; `assets/green/`, built by `tools/blender/real/green.py`):
## per model its three LOD meshes (the imported GLB's own mesh, materials and all), the switch
## distances of its manifest, and where its trunk stands in the model so an instance can be placed
## by the trunk. Loaded once on the main thread (`TreeKit.commit`) and only read afterwards. A model
## with any missing file is left out: the kit's scripted plant is drawn in its place.

const DIR := "res://assets/green/"

const COCONUT := &"coconut_palms_twin"
const PEEPAL := &"peepal_tree"
const BANANA := &"banana_tree"
const BOUGAINVILLEA := &"bougainvillea_wall"
const HIBISCUS := &"hibiscus_clump"
const TULSI := &"tulsi_plant"
const GARLAND := &"marigold_garland"
const PARASOL_RAINBOW := &"parasol_rainbow"
const PARASOL_GREEN := &"parasol_green"
const ROCKS: Array[StringName] = [&"breakwater_rocks_a", &"breakwater_rocks_b", &"breakwater_rocks_c", &"breakwater_rocks_d"]

const NAMES: Array[StringName] = [
	COCONUT, PEEPAL, BANANA, BOUGAINVILLEA, HIBISCUS, TULSI, GARLAND, PARASOL_RAINBOW, PARASOL_GREEN,
	&"breakwater_rocks_a", &"breakwater_rocks_b", &"breakwater_rocks_c", &"breakwater_rocks_d",
]

## Where the trunk the plant is placed by meets the ground, in the model (measured on LOD 0; the
## twin palms are placed by the taller trunk, the peepal by the middle of its stems).
const TRUNK: Dictionary[StringName, Vector2] = {
	COCONUT: Vector2(0.69, 0.05), PEEPAL: Vector2(-0.22, -1.09), BANANA: Vector2(-0.62, 0.16),
}
## Size in the streets against the model's own: the 3.4 m bougainvillea fits the kit's 2.4 m bush,
## the 0.58 m hibiscus sprig clump stands for a waist-high shrub.
const GAME_SCALE: Dictionary[StringName, float] = {BOUGAINVILLEA: 0.72, HIBISCUS: 1.7}


class Model:
	extends RefCounted
	var id: StringName = &""
	var meshes: Array[Mesh] = []
	var triangles: PackedInt32Array = PackedInt32Array([0, 0, 0])
	## Where LOD 0 and LOD 1 end, and where the model stops being drawn, metres.
	var distances: PackedFloat32Array = PackedFloat32Array()
	## x = width (X), y = height, z = length (Z), metres, of LOD 0.
	var size: Vector3 = Vector3.ONE
	var trunk: Vector2 = Vector2.ZERO
	## LOD 0's vertices, kept for the rock tiles only (`Breakwaters` measures them).
	var points: PackedVector3Array = PackedVector3Array()
	var game_scale: float = 1.0


## Off: nothing is loaded and every plant is the scripted one (the "before" measurement, tests).
static var enabled: bool = true
static var _models: Dictionary[StringName, Model] = {}
static var _loaded: bool = false


## Loads every model once (main thread). Returns how many are ready.
static func load_all() -> int:
	if not _loaded:
		_loaded = true
		for id in NAMES:
			var m := load_model(id, DIR)
			if m != null:
				_models[id] = m
	return _models.size()


## The model, or null (switched off, a file missing, or `load_all` not run yet).
static func find(id: StringName) -> Model:
	return _models.get(id) if enabled else null


## Forgets what was loaded (tests).
static func reset() -> void:
	enabled = true
	_loaded = false
	_models.clear()


static func load_model(id: StringName, dir: String) -> Model:
	var path := dir + String(id) + ".json"
	if not FileAccess.file_exists(path):
		return null
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK or not json.data is Dictionary:
		return null
	var doc: Dictionary = json.data
	var lods: Array = doc.get("lods", [])
	var dist: Array = doc.get("lod_distances_m", [])
	if lods.size() != 3 or dist.size() != 3:
		return null
	var m := Model.new()
	m.id = id
	for i in 3:
		var lod: Dictionary = lods[i]
		var file := dir + str(lod.get("file", ""))
		if not ResourceLoader.exists(file):
			return null
		var mesh := mesh_of(load(file) as PackedScene)
		if mesh == null:
			return null
		m.meshes.append(mesh)
		m.triangles[i] = int(lod.get("triangles", 0))
		m.distances.append(float(dist[i]))
	if ROCKS.has(id):
		for s in m.meshes[0].get_surface_count():
			m.points.append_array(m.meshes[0].surface_get_arrays(s)[Mesh.ARRAY_VERTEX] as PackedVector3Array)
	var size: Dictionary = doc.get("size_m", {})
	m.size = Vector3(float(size.get("width", 1.0)), float(size.get("height", 1.0)), float(size.get("length", 1.0)))
	m.trunk = TRUNK.get(id, Vector2.ZERO)
	m.game_scale = GAME_SCALE.get(id, 1.0)
	return m


## The first mesh of a model's scene (the green files hold one mesh at the origin, unscaled).
static func mesh_of(scene: PackedScene) -> Mesh:
	if scene == null:
		return null
	var root := scene.instantiate()
	var found: Mesh = null
	var stack: Array[Node] = [root]
	while not stack.is_empty() and found == null:
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			found = (n as MeshInstance3D).mesh
		stack.append_array(n.get_children())
	root.free()
	return found


## Static copies of one model: one MultiMesh per LOD, each shown over its own distance band of
## the manifest (measured to the group's middle, so `spread` widens the bands by the group's
## radius). Only one band draws at a time. `far` (> 0) ends the last band sooner.
static func add_static(parent: Node3D, m: Model, xfs: Array[Transform3D], spread: float = 0.0, far: float = 0.0) -> void:
	if m == null or xfs.is_empty():
		return
	var end := m.distances[2] if far <= 0.0 else minf(far, m.distances[2])
	var begin := 0.0
	for lod in 3:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = m.meshes[lod]
		mm.instance_count = xfs.size()
		for i in xfs.size():
			mm.set_instance_transform(i, xfs[i])
		var node := MultiMeshInstance3D.new()
		node.name = "%s_%d" % [m.id, lod]
		node.multimesh = mm
		node.visibility_range_begin = begin
		var until := end if lod == 2 else minf(end, m.distances[lod] + spread)
		node.visibility_range_end = until
		begin = until
		if lod > 0:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(node)
