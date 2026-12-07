class_name AnimalModels
extends RefCounted
## The 28 realistic animals of `assets/animals/real` (G-576, wired in by G-675; the zoo's six of 30 Nov 2026): loaded once and
## shared. Each faces glTF +Z with its feet on y = 0 (the skinned ones, checked by the green
## batch); unmoving ones are put on the ground from their own vertices. A model drops out of the
## picture at its hide distance and uses the mesh LODs the import generates. A missing file is no
## animal.

const DIR := "res://assets/animals/real/"
const MANIFEST := "res://assets/animals/real/animals.json"
## Beyond this an animal is not drawn, metres (by its size on screen).
const HIDE: Dictionary[String, float] = {
	"street_dog": 90.0, "street_dog_mat": 60.0, "pet_dog": 80.0,
	"cat_ginger": 45.0, "cat_black": 45.0,
	"zebu_bull": 160.0, "cow_white": 160.0, "buffalo": 160.0, "beach_pony": 150.0,
	"goat_brown": 90.0, "goat_white": 90.0,
	"crow": 40.0, "crow_perched": 40.0, "myna": 35.0, "hen": 55.0, "hen_brown": 55.0,
	"fish_mackerel": 25.0, "fish_snapper": 30.0, "fish_tuna": 40.0, "prawn": 12.0, "crab": 25.0,
	"fish_swim": 40.0,
	# the zoo's: an elephant is seen from far across the compound, the macaques only close
	"elephant": 220.0, "tiger": 150.0, "hippo": 160.0, "crocodile": 140.0, "deer": 120.0, "monkey": 80.0,
}
## How the unmoving ones are laid down: the mackerel and the prawn were built standing upright and lie
## on a side (a quarter turn about their own length); the crab is drawn at a market crab's size.
const ON_ITS_SIDE: PackedStringArray = ["fish_mackerel", "prawn"]
const SIZE: Dictionary[String, float] = {"crab": 0.55}
## Animals at least this tall cast a shadow, metres.
const SHADOW_HEIGHT := 0.6


class Part:
	extends RefCounted
	var mesh: Mesh = null
	var xf: Transform3D = Transform3D.IDENTITY


static var _scenes: Dictionary[String, PackedScene] = {}
static var _parts: Dictionary[String, Array] = {}
static var _feet: Dictionary[String, float] = {}
static var _info: Dictionary = {}
## Models whose threaded load failed (left out like a missing file).
static var _failed: Dictionary[String, bool] = {}


static func ids() -> PackedStringArray:
	return PackedStringArray(HIDE.keys())


static func path(id: String) -> String:
	return "%s%s.glb" % [DIR, id]


static func available(id: String) -> bool:
	return not _failed.has(id) and ResourceLoader.exists(path(id), "PackedScene")


## The manifest entry of an animal, or an empty dictionary.
static func info(id: String) -> Dictionary:
	if _info.is_empty() and FileAccess.file_exists(MANIFEST):
		var doc: Variant = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
		if doc is Dictionary:
			var all: Dictionary = doc
			_info = all.get("animals", {})
	var entry: Dictionary = _info.get(id, {})
	return entry


static func hide_distance(id: String) -> float:
	return HIDE.get(id, 60.0)


static func casts_shadow(id: String) -> bool:
	var entry := info(id)
	var tall: float = entry.get("height", 1.0)
	return tall >= SHADOW_HEIGHT


## Metres per second a gait clip covers at speed_scale 1 (`fallback` when not measured).
static func clip_speed(id: String, clip: String, fallback: float) -> float:
	var speeds: Dictionary = info(id).get("clip_speeds", {})
	var speed: float = speeds.get(clip, fallback)
	return speed


## The model's scene, loading it now on the calling thread when nobody asked for it before (tools and
## tests). In the game the places and the beach ask `ready(id)` first (G-1153: on demand, a few
## threaded loads at a time), so this never waits there; while a threaded load of it runs, null.
static func scene(id: String) -> PackedScene:
	if not _scenes.has(id):
		if not available(id):
			return null
		if ThreadedLoads.status(path(id)) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return null
		var s := load(path(id)) as PackedScene
		if s == null:
			return null
		_scenes[id] = s
	return _scenes[id]


## Starts loading a model in the background (G-1153); nothing when it is loaded or has no file.
static func request(id: String) -> void:
	if not _scenes.has(id) and available(id):
		ThreadedLoads.request(path(id))


## True once the model can be instanced without loading (or has no file: then it is simply left
## out). Asks for the load when nobody has; takes a finished one in. Main thread, once a frame or so.
static func ready(id: String) -> bool:
	if _scenes.has(id) or not available(id):
		return true
	var p := path(id)
	var st := ThreadedLoads.status(p)
	if st == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		ThreadedLoads.request(p)
		return false
	if st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return false
	var s := ThreadedLoads.take(p) as PackedScene
	if s != null:
		_scenes[id] = s
		return true
	# A failed load is not tried again: the animal is left out like a missing file.
	_failed[id] = true
	return true


## True when every model of `wanted` is ready (`ready` for each; all are asked for at once, the
## throttle lets a few load at a time).
static func all_ready(wanted: PackedStringArray) -> bool:
	var out := true
	for id in wanted:
		if not ready(id):
			out = false
	return out


## Loads every model on worker threads, a few at a time (tools; the game loads on demand).
static func preload_all(tree: SceneTree) -> void:
	while not all_ready(ids()):
		await tree.process_frame


## A model instance facing glTF +Z, with its draw distance and shadows set. Null when missing.
static func instance(id: String) -> Node3D:
	var s := scene(id)
	if s == null:
		return null
	var model := s.instantiate() as Node3D
	limit(model, id)
	return model


## Sets the draw distance and shadows of an animal's meshes.
static func limit(model: Node3D, id: String) -> void:
	for n in model.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		g.visibility_range_end = hide_distance(id)
		if not casts_shadow(id):
			g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## The meshes of a model with their places in it (for MultiMeshes of the unmoving ones).
static func parts(id: String) -> Array:
	if not _parts.has(id):
		var out: Array = []
		var model := instance(id)
		if model == null:
			return out
		for n in model.find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			var part := Part.new()
			part.mesh = mi.mesh
			var t := mi.transform
			var p := mi.get_parent() as Node3D
			while p != null and p != model:
				t = p.transform * t
				p = p.get_parent() as Node3D
			part.xf = rest(id) * model.transform * t
			out.append(part)
		model.free()
		_parts[id] = out
	return _parts[id]


## How an unmoving model is laid down and sized, round its own origin.
static func rest(id: String) -> Transform3D:
	var size: float = SIZE.get(id, 1.0)
	var out := Transform3D(Basis.from_scale(Vector3.ONE * size), Vector3.ZERO)
	if ON_ITS_SIDE.has(id):
		var high: float = info(id).get("height", 0.0)
		# Turned about its length, then moved back so its middle lies over the origin.
		out = Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(high * 0.5, 0.0, 0.0)) * out
	return out


## How far to raise an unmoving model so its lowest vertex stands on y = 0, metres.
static func feet_offset(id: String) -> float:
	if not _feet.has(id):
		var low := INF
		for part: Part in parts(id):
			for v in part.mesh.get_faces():
				low = minf(low, (part.xf * v).y)
		_feet[id] = 0.0 if low == INF else -low
	return _feet[id]


## The box round a node's meshes as they are posed now (skinned ones through their skeleton), in the
## node's parent space. Works outside the tree (a clip seeked with `seek(t, true)` is included).
static func posed_box(top: Node3D) -> AABB:
	var lo := Vector3(INF, INF, INF)
	var hi := -lo
	for n in top.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var skel := mi.get_node_or_null(mi.skeleton) as Skeleton3D
		var mats: Array[Transform3D] = []
		var place := _above(mi, top)
		if skel != null and mi.skin != null:
			place = _above(skel, top)
			for b in mi.skin.get_bind_count():
				var bone := mi.skin.get_bind_bone(b)
				if bone < 0:
					bone = skel.find_bone(mi.skin.get_bind_name(b))
				mats.append(skel.get_bone_global_pose(maxi(bone, 0)) * mi.skin.get_bind_pose(b))
		for s in mi.mesh.get_surface_count():
			var arr: Array = mi.mesh.surface_get_arrays(s)
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var bones := PackedInt32Array()
			var weights := PackedFloat32Array()
			if not mats.is_empty() and arr[Mesh.ARRAY_BONES] != null and arr[Mesh.ARRAY_WEIGHTS] != null:
				bones = arr[Mesh.ARRAY_BONES]
				weights = arr[Mesh.ARRAY_WEIGHTS]
			var per := 0 if bones.is_empty() or verts.is_empty() else bones.size() / verts.size()
			for i in verts.size():
				var v := verts[i]
				var out := v
				if per > 0:
					out = Vector3.ZERO
					for k in per:
						var w := weights[i * per + k]
						if w > 0.0:
							out += (mats[bones[i * per + k]] * v) * w
				out = place * out
				lo = lo.min(out)
				hi = hi.max(out)
	if lo.x == INF:
		return AABB()
	return AABB(lo, hi - lo)


## A node's transform in the parent space of `top` (an ancestor or the node itself).
static func _above(node: Node3D, top: Node3D) -> Transform3D:
	var t := node.transform
	var p := node
	while p != top and p.get_parent() is Node3D:
		p = p.get_parent() as Node3D
		t = p.transform * t
	return t


## Holds a clip's first frame (the animal stays as the clip has it, not in its bind pose).
static func hold(model: Node3D, clip: StringName) -> AnimationPlayer:
	var player := model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if player == null:
		return null
	if not player.has_animation(clip):
		clip = StringName(player.get_animation_list()[0])
	player.autoplay = clip
	player.play(clip)
	player.seek(0.0, true)
	player.speed_scale = 0.0
	return player


## True when the model has a skeleton clip (it is then never drawn through a MultiMesh).
static func animated(id: String) -> bool:
	var clips: Dictionary = info(id).get("clips", {})
	return not clips.is_empty()
