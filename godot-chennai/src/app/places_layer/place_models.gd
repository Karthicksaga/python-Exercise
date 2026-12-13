class_name PlaceModels
extends RefCounted
## The place models of `assets/places`, loaded once per kind and instanced per site (G-550).
##
## A kind's GLB holds one mesh `LOD0` and `COL_*` boxes; its 1024 px atlas carries cut-outs in the
## alpha (grills, railings, leaves), so the one material uses alpha scissor. `request` starts a
## threaded load (the main thread never waits on the file), `poll` collects it, `instance` then
## costs a mesh instance and a few box shapes.

## Beyond this the model is not drawn (the streamed chunk's own distance is about 250 m).
const ExtraSolidsScript := preload("res://src/places/extra_solids.gd")
const DRAW_END := 320.0

class Loaded:
	extends RefCounted
	## The model's scene (its moving parts are nodes named SPIN_*, HANG_*, BOB_*: G-557).
	var scene: PackedScene = null
	var mesh: Mesh = null
	var mesh_transform: Transform3D = Transform3D.IDENTITY
	var material: StandardMaterial3D = null
	## Collision boxes: [BoxShape3D, Transform3D] in the model's space.
	var boxes: Array[Array] = []
	var error: String = ""


var _loaded: Dictionary[String, Loaded] = {}
var _pending: Dictionary[String, bool] = {}


## Starts loading a kind's model and atlas in the background (no-op when known).
func request(kind: PlaceCatalog.Kind) -> void:
	if _loaded.has(kind.id) or _pending.has(kind.id):
		return
	_pending[kind.id] = true
	# Through the throttle (G-1153): a few threaded loads at a time.
	ThreadedLoads.request(kind.glb_path())
	ThreadedLoads.request(kind.atlas_path())


## True once the kind's model can be instanced (collects a finished load).
func ready(kind: PlaceCatalog.Kind) -> bool:
	if _loaded.has(kind.id):
		return true
	if not _pending.has(kind.id):
		request(kind)
		return false
	for path: String in [kind.glb_path(), kind.atlas_path()]:
		if ThreadedLoads.status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return false
	_pending.erase(kind.id)
	_loaded[kind.id] = _collect(kind, ThreadedLoads.take(kind.glb_path()) as PackedScene, ThreadedLoads.take(kind.atlas_path()) as Texture2D)
	return true


## Loads a kind now, on the calling thread (tools and tests).
func load_now(kind: PlaceCatalog.Kind) -> Loaded:
	if not _loaded.has(kind.id):
		_pending.erase(kind.id)
		_loaded[kind.id] = _collect(kind, ResourceLoader.load(kind.glb_path(), "PackedScene") as PackedScene, ResourceLoader.load(kind.atlas_path(), "Texture2D") as Texture2D)
	return _loaded[kind.id]


func loaded(kind: PlaceCatalog.Kind) -> Loaded:
	return _loaded.get(kind.id)


static func _collect(kind: PlaceCatalog.Kind, scene: PackedScene, atlas: Texture2D) -> Loaded:
	var out := Loaded.new()
	if scene == null:
		out.error = "%s: no model at %s" % [kind.id, kind.glb_path()]
		return out
	out.scene = scene
	var root := scene.instantiate() as Node3D
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var t := _in_root(root, mi)
		if String(mi.name).begins_with("COL_"):
			var aabb := mi.mesh.get_aabb()
			var box := BoxShape3D.new()
			box.size = aabb.size
			out.boxes.append([box, t * Transform3D(Basis.IDENTITY, aabb.get_center())])
		elif out.mesh == null:
			out.mesh = mi.mesh
			out.mesh_transform = t
	root.free()
	var extra := kind.solids.duplicate()
	extra.append_array(ExtraSolidsScript.for_place(kind.model))
	for b: AABB in extra:
		var box := BoxShape3D.new()
		box.size = b.size
		out.boxes.append([box, Transform3D(Basis.IDENTITY, b.get_center())])
	if out.mesh == null:
		out.error = "%s: no mesh in %s" % [kind.id, kind.glb_path()]
	var m := StandardMaterial3D.new()
	m.albedo_texture = atlas
	m.roughness = 0.92
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.5
	out.material = m
	return out


static func _in_root(root: Node3D, node: Node3D) -> Transform3D:
	var t := node.transform
	var p := node.get_parent() as Node3D
	while p != null and p != root:
		t = p.transform * t
		p = p.get_parent() as Node3D
	return root.transform * t if p == root else t


## The model of a kind as a node: every visible part of its scene (moving parts keep their
## names and pivots) and one static body of boxes (world layer).
func instance(kind: PlaceCatalog.Kind) -> Node3D:
	var l: Loaded = _loaded.get(kind.id)
	var holder := Node3D.new()
	if l == null or l.mesh == null:
		return holder
	var model := l.scene.instantiate() as Node3D
	model.name = "Model"
	for n in model.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if String(mi.name).begins_with("COL_"):
			mi.get_parent().remove_child(mi)
			mi.free()
			continue
		mi.material_override = l.material
		mi.visibility_range_end = DRAW_END
	holder.add_child(model)
	var body := StaticBody3D.new()
	body.name = "Collision"
	body.collision_layer = PlayerController.LAYER_WORLD
	body.collision_mask = 0
	for pair in l.boxes:
		var cs := CollisionShape3D.new()
		cs.shape = pair[0] as BoxShape3D
		cs.transform = pair[1] as Transform3D
		body.add_child(cs)
	holder.add_child(body)
	return holder
