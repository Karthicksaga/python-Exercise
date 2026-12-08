class_name ShopModels
extends RefCounted
## The shop models of `assets/shops/` (G-1700): the shop-front kit (counter, rolled shutter, awning,
## tube light), one goods set per shop kind (`near` and `far` meshes), the petrol bunk and the can.
## Every GLB carries UVs into the one shared atlas `shop_atlas.png` and no images; all of them are
## drawn with one `StandardMaterial3D`, so a mesh costs one draw call however many shops show it
## (`ShopsLayer` instances them with MultiMeshes). Loads go through `ThreadedLoads` (G-1153), one
## model on demand at a time, never all at the start.

const DIR := "res://assets/shops/"
const ATLAS := DIR + "shop_atlas.png"
const KIT := &"kit"
const BUNK := &"petrol_bunk"
const CAN := &"jerrycan"
## The kit's meshes, in draw order.
const KIT_PARTS: PackedStringArray = ["counter", "shutter_roll", "awning", "tube_light"]
const BUNK_PARTS: PackedStringArray = ["forecourt", "island", "canopy", "kiosk", "pump", "far"]

## A loaded model: its meshes by node name, each with the node's transform in the model's space.
class Loaded:
	extends RefCounted
	var meshes: Dictionary[String, Mesh] = {}
	var transforms: Dictionary[String, Transform3D] = {}
	var triangles: Dictionary[String, int] = {}
	var error: String = ""

	func mesh(part: String) -> Mesh:
		return meshes.get(part)

	func xform(part: String) -> Transform3D:
		return transforms.get(part, Transform3D.IDENTITY)


var material: StandardMaterial3D = null
var _loaded: Dictionary[StringName, Loaded] = {}
var _pending: Dictionary[StringName, String] = {}
var _atlas_pending: bool = false


static func path_of(model: StringName) -> String:
	if model == KIT or model == BUNK or model == CAN:
		return DIR + String(model) + ".glb"
	return DIR + "goods_" + String(model) + ".glb"


## Whether the model's file is in the game (a goods set may not be built yet).
static func exists(model: StringName) -> bool:
	return ResourceLoader.exists(path_of(model))


## Starts loading a model (and the atlas once) in the background; no-op when known or missing.
func request(model: StringName) -> void:
	if material == null and not _atlas_pending and ResourceLoader.exists(ATLAS):
		_atlas_pending = true
		ThreadedLoads.request(ATLAS)
	if _loaded.has(model) or _pending.has(model):
		return
	var path := path_of(model)
	if not ResourceLoader.exists(path):
		var missing := Loaded.new()
		missing.error = "no model at %s" % path
		_loaded[model] = missing
		return
	_pending[model] = path
	ThreadedLoads.request(path)


## True once the model can be drawn (collects a finished load; false while loading or missing).
func ready(model: StringName) -> bool:
	_collect_atlas()
	if _loaded.has(model):
		return material != null and _loaded[model].error == ""
	if not _pending.has(model):
		request(model)
		return false
	var path := _pending[model]
	if ThreadedLoads.status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return false
	_pending.erase(model)
	_loaded[model] = collect(ThreadedLoads.take(path) as PackedScene, path)
	return material != null and _loaded[model].error == ""


## Loads a model now on the calling thread (tools and tests).
func load_now(model: StringName) -> Loaded:
	if material == null:
		material = make_material(ResourceLoader.load(ATLAS, "Texture2D") as Texture2D if ResourceLoader.exists(ATLAS) else null)
	if not _loaded.has(model) or _pending.has(model):
		_pending.erase(model)
		var path := path_of(model)
		_loaded[model] = collect(ResourceLoader.load(path, "PackedScene") as PackedScene if ResourceLoader.exists(path) else null, path)
	return _loaded[model]


func loaded(model: StringName) -> Loaded:
	return _loaded.get(model)


func _collect_atlas() -> void:
	if not _atlas_pending:
		return
	if ThreadedLoads.status(ATLAS) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return
	_atlas_pending = false
	material = make_material(ThreadedLoads.take(ATLAS) as Texture2D)


## The one shop material: the atlas, matte, no shadows of its own work (the goods sit in shade).
static func make_material(atlas: Texture2D) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.resource_name = "shop_atlas"
	m.albedo_texture = atlas
	m.roughness = 0.82
	m.metallic_specular = 0.3
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if atlas == null:
		m.albedo_color = Color(0.7, 0.66, 0.6)
	return m


## The meshes of a model scene, by node name, with their transforms in the model's space.
static func collect(scene: PackedScene, path: String) -> Loaded:
	var out := Loaded.new()
	if scene == null:
		out.error = "no model at %s" % path
		return out
	var root := scene.instantiate() as Node3D
	if root == null:
		out.error = "%s is not a 3D scene" % path
		return out
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		var part := String(mi.name)
		var t := Transform3D.IDENTITY
		var node: Node = mi
		while node != null and node != root:
			t = (node as Node3D).transform * t
			node = node.get_parent()
		out.meshes[part] = mi.mesh
		out.transforms[part] = t
		out.triangles[part] = triangles_of(mi.mesh)
	root.free()
	if out.meshes.is_empty():
		out.error = "%s holds no mesh" % path
	return out


static func triangles_of(mesh: Mesh) -> int:
	var n := 0
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var idx: Variant = arrays[Mesh.ARRAY_INDEX]
		if idx is PackedInt32Array and (idx as PackedInt32Array).size() > 0:
			n += (idx as PackedInt32Array).size() / 3
		else:
			n += (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	return n
