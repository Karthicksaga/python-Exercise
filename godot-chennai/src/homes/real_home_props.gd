class_name RealHomeProps
extends RefCounted
## The owner-approved home, food, culture and game models (G-680; `assets/home/`, built by
## `tools/blender/real/home.py`): per model its LOD meshes (every mesh node of the imported GLB
## merged into one mesh, materials kept per surface), the LOD0 scene (for the fan, whose `Blades`
## node spins), its switch and hide distances from the manifest and its size. Loaded once on the
## main thread (`PlacesLayer.prepare`, or the first `find`) and only read afterwards. A model with
## any missing file is left out: the scripted stand-in is drawn in its place.
##
## Where they stand: `PlaceProps` (tea kadais, the coffee mess, the shore shrine, beach stalls),
## `HomeInterior` (the cot, the ceiling fan and the brass lamp of the furnish catalogue) and the
## drinkers' glasses of `PlaceView`. The pongal pot set (FES1) is not one of them (owner, H1).

const DIR := "res://assets/home/"

const HOUSE := &"old_tiled_house"
const COT := &"wooden_cot"
const FAN := &"ceiling_fan"
const HELMET := &"open_face_helmet"
const BAT := &"cricket_bat_used"
const CHAI := &"chai_glass"
const SAMOSA := &"samosa_plate"
const IDLI := &"idli_leaf"
const LAMP := &"brass_oil_lamp"

const NAMES: Array[StringName] = [HOUSE, COT, FAN, HELMET, BAT, CHAI, SAMOSA, IDLI, LAMP]

## The furnish catalogue's props (`data/homes/props.json`) a model replaces: its solid part is not
## drawn, its glow part (the brass lamp's flame) still is.
const HOME_PROPS: Dictionary[String, StringName] = {"cot": COT, "fan": FAN, "brass": LAMP}


class Model:
	extends RefCounted
	var id: StringName = &""
	## One mesh per LOD (2 or 3).
	var meshes: Array[Mesh] = []
	var triangles: PackedInt32Array = PackedInt32Array()
	## Where each LOD ends, metres; the last one is where the model stops being drawn.
	var distances: PackedFloat32Array = PackedFloat32Array()
	## x = width (X), y = height, z = length (Z), metres, of LOD 0.
	var size: Vector3 = Vector3.ONE
	## LOD 0 as the GLB's scene (moving parts stay nodes).
	var scene: PackedScene = null
	## The manifest's collision boxes: [centre, size] pairs.
	var boxes: Array[Array] = []


## Off: nothing is loaded and every prop is the scripted one (the "before" measurement, tests).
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


## The model, or null (switched off or a file missing). Loads on first use.
static func find(id: StringName) -> Model:
	if not enabled:
		return null
	load_all()
	return _models.get(id)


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
	if lods.size() < 2 or dist.size() < lods.size():
		return null
	var m := Model.new()
	m.id = id
	for i in lods.size():
		var lod: Dictionary = lods[i]
		var file := dir + str(lod.get("file", ""))
		if not ResourceLoader.exists(file):
			return null
		var scene := load(file) as PackedScene
		var mesh := merged_mesh(scene)
		if mesh == null:
			return null
		if i == 0:
			m.scene = scene
		m.meshes.append(mesh)
		m.triangles.append(int(lod.get("triangles", 0)))
		m.distances.append(float(dist[i]))
	# A two-LOD model's third entry is null: LOD 1 ends where the model is hidden.
	var size: Dictionary = doc.get("size_m", {})
	m.size = Vector3(float(size.get("width", 1.0)), float(size.get("height", 1.0)), float(size.get("length", 1.0)))
	for c: Variant in doc.get("collision", []):
		if c is Dictionary and str((c as Dictionary).get("shape", "")) == "box":
			var cd: Dictionary = c
			var ce: Array = cd.get("centre", [0, 0, 0])
			var sz: Array = cd.get("size", [1, 1, 1])
			m.boxes.append([Vector3(float(ce[0]), float(ce[1]), float(ce[2])), Vector3(float(sz[0]), float(sz[1]), float(sz[2]))])
	return m


## Every mesh node of a scene merged into one mesh (each surface keeps its material; the nodes'
## transforms are baked in). Null when the scene holds no mesh.
static func merged_mesh(scene: PackedScene) -> Mesh:
	if scene == null:
		return null
	var root := scene.instantiate() as Node3D
	if root == null:
		return null
	var out := ArrayMesh.new()
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		var xf := _in_root(root, mi)
		for s in mi.mesh.get_surface_count():
			var arrays := mi.mesh.surface_get_arrays(s)
			if xf != Transform3D.IDENTITY:
				var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				for v in verts.size():
					verts[v] = xf * verts[v]
				arrays[Mesh.ARRAY_VERTEX] = verts
				if arrays[Mesh.ARRAY_NORMAL] != null:
					var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
					for v in norms.size():
						norms[v] = (xf.basis * norms[v]).normalized()
					arrays[Mesh.ARRAY_NORMAL] = norms
				# Tangents would need the same turn; the props are only turned about Y or not at all.
			out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			var mat := mi.get_active_material(s)
			if mat != null:
				out.surface_set_material(out.get_surface_count() - 1, mat)
	root.free()
	return out if out.get_surface_count() > 0 else null


static func _in_root(root: Node3D, node: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var n: Node = node
	while n != null and n != root:
		if n is Node3D:
			xf = (n as Node3D).transform * xf
		n = n.get_parent()
	return xf


## Triangles of one LOD's mesh, counted from its index arrays.
static func mesh_triangles(mesh: Mesh) -> int:
	var tris := 0
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var index: Variant = arrays[Mesh.ARRAY_INDEX]
		if index is PackedInt32Array and not (index as PackedInt32Array).is_empty():
			tris += (index as PackedInt32Array).size() / 3
		else:
			tris += (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	return tris


## Static copies of one model: one MultiMesh per LOD, each shown over its own distance band of the
## manifest (measured to the group's middle, so `spread` widens the bands by the group's radius);
## only one band draws at a time, and nothing past the last. LOD 0 alone casts shadows.
static func add_static(parent: Node3D, m: Model, xfs: Array[Transform3D], spread: float = 0.0) -> void:
	if m == null or xfs.is_empty():
		return
	var count := m.meshes.size()
	var end := m.distances[count - 1] + spread
	var begin := 0.0
	for lod in count:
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
		var until := end if lod == count - 1 else minf(end, m.distances[lod] + spread)
		node.visibility_range_end = until
		begin = until
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if lod == 0 and m.size.y > 0.5 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(node)


## Solid boxes of the manifest (the house) on the world layer, in `xf`'s frame.
static func add_collision(parent: Node3D, m: Model, xf: Transform3D) -> void:
	if m == null or m.boxes.is_empty():
		return
	var body := StaticBody3D.new()
	body.name = "%s_collision" % m.id
	body.collision_layer = PlayerController.LAYER_WORLD
	body.collision_mask = 0
	body.transform = xf
	for pair in m.boxes:
		var shape := BoxShape3D.new()
		shape.size = pair[1] as Vector3
		var cs := CollisionShape3D.new()
		cs.shape = shape
		cs.position = pair[0] as Vector3
		body.add_child(cs)
	parent.add_child(body)
