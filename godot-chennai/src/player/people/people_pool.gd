class_name PeoplePool
extends Node3D
## Reusable `PersonView`s per person of the cast, so the streets never instantiate in play: the
## scenes load on worker threads during loading (`prepare`), views are made then (`warm`), and
## anyone asked for afterwards is taken from the free views of that person, or made then (about
## 0.1 ms; the scene is already in memory), at most MAKE_PER_FRAME a frame.
##
## Each frame the owner calls `begin_frame()`, `take(key, id)` for everyone it shows (`key`: who it
## is, stable from frame to frame), then `end_frame()`, which hides the views nobody took.

const MANIFEST := "res://assets/people/people.json"
const MAKE_PER_FRAME := 3

var manifest: PeopleManifest
var _scenes: Dictionary[String, PackedScene] = {}
var _sole_offsets: Dictionary[String, float] = {}
## Each person's rig and sole vertices, kept from the sole measurement for the fight clips'
## retarget (`PersonView.load_actions`, G-634): no mesh scan on the main thread mid-fight.
var _rigs: Dictionary[String, RigData] = {}
var _soles: Dictionary[String, SoleSet] = {}
var _free: Dictionary[String, Array] = {}
var _by_key: Dictionary[int, PersonView] = {}
var _frame_used: Dictionary[int, bool] = {}
var _made_this_frame: int = 0
## Views made in all (tests, HUD).
var made: int = 0


func _init() -> void:
	name = "People"
	manifest = PeopleManifest.open(MANIFEST)


## Load the scenes of `ids` on worker threads (awaitable during loading). "" or the error.
func prepare(ids: PackedStringArray) -> String:
	var paths: Dictionary[String, String] = {}
	for id in ids:
		if _scenes.has(id) or paths.has(id):
			continue
		var p := manifest.model_path(id)
		if p == "":
			continue
		paths[id] = p
		if ResourceLoader.load_threaded_request(p) != OK:
			return "Could not start loading %s." % p
	for id: String in paths:
		var p := paths[id]
		while ResourceLoader.load_threaded_get_status(p) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			await get_tree().process_frame
		var scene := ResourceLoader.load_threaded_get(p) as PackedScene
		if scene == null:
			return "Could not load %s." % p
		_scenes[id] = scene
		var measured := _measure_soles(scene)
		_sole_offsets[id] = float(measured[0])
		if measured[1] != null:
			_rigs[id] = measured[1]
			_soles[id] = measured[2]
	return ""


static func _measure_sole_offset(scene: PackedScene) -> float:
	return float(_measure_soles(scene)[0])


## [offset to put the rest soles on y = 0, the rig (or null), every sole vertex (or null)].
static func _measure_soles(scene: PackedScene) -> Array:
	var inst := scene.instantiate() as Node3D
	if inst == null:
		return [0.0, null, null]
	var kept_rig: RigData = null
	var kept_soles: SoleSet = null
	var skeletons := inst.find_children("*", "Skeleton3D", true, false)
	var offset := 0.0
	if not skeletons.is_empty():
		var sk := skeletons[0] as Skeleton3D
		var rig := RigData.from_skeleton(sk, inst)
		var meshes: Array[MeshInstance3D] = []
		for node in sk.find_children("*", "MeshInstance3D", true, false):
			meshes.append(node as MeshInstance3D)
		if not meshes.is_empty():
			var soles := SoleSet.from_meshes(meshes, sk, rig)
			if soles.vertex_count() > 0:
				kept_rig = rig
				kept_soles = soles
				# Rest soles exactly on y = 0: lifted when they are below it, lowered when the
				# model's feet rest above its origin (the boots of three workers hovered 2.6 cm).
				offset = -soles.lowest(rig.rest_model())
	inst.free()
	return [offset, kept_rig, kept_soles]


func has_person(id: String) -> bool:
	return _scenes.has(id)


## Make `count` hidden views of each of `ids` ahead of play.
func warm(ids: PackedStringArray, count: int) -> void:
	for id in ids:
		for i in count:
			var v := _make(id)
			if v != null:
				_give_back(v)


func _make(id: String) -> PersonView:
	var scene: PackedScene = _scenes.get(id)
	if scene == null:
		return null
	var v := _build(id, scene)
	v.visible = false
	add_child(v)
	made += 1
	return v


## A view of `id` the caller owns (not pooled; add it where it belongs), or null.
func make_view(id: String) -> PersonView:
	var scene: PackedScene = _scenes.get(id)
	if scene == null:
		return null
	return _build(id, scene)


## A view of `id` with the figures the manifest holds for that person.
func _build(id: String, scene: PackedScene) -> PersonView:
	var entry := manifest.entry(id)
	var v := PersonView.make(id, scene, float(entry.get("seatHeightM", 0.45)), float(_sole_offsets.get(id, 0.0)))
	var clip_speeds: Dictionary = entry.get("clipSpeedsMps", {})
	v.walk_clip_speed = float(clip_speeds.get("walk", PersonView.WALK_CLIP_SPEED))
	v.fight_rig = _rigs.get(id)
	v.fight_soles = _soles.get(id)
	return v


func _give_back(v: PersonView) -> void:
	v.visible = false
	if not _free.has(v.person_id):
		_free[v.person_id] = []
	_free[v.person_id].append(v)


func begin_frame() -> void:
	_frame_used.clear()
	_made_this_frame = 0


## The view of `id` shown for `key` this frame (the same view as last frame for the same key,
## so its clip runs on), or null when none is free and this frame has made enough already.
func take(key: int, id: String) -> PersonView:
	var v: PersonView = _by_key.get(key)
	if v != null and v.person_id != id:
		_by_key.erase(key)
		_give_back(v)
		v = null
	if v == null:
		var list: Array = _free.get(id, [])
		if not list.is_empty():
			v = list.pop_back()
		elif _made_this_frame < MAKE_PER_FRAME:
			v = _make(id)
			if v == null:
				return null
			_made_this_frame += 1
		else:
			return null
		_by_key[key] = v
		# Whoever had this view last may have been lying, mid-blow or fading (G-1011): a new person
		# starts upright and solid.
		v.reset_body()
		# The walk of whoever the key is (G-962): street walkers and station crowds alike, the
		# same walk every time the same person is drawn.
		v.gait_style = GaitStyle.pick(manifest.entry(id), key)
		v.injury = 0.0
	v.visible = true
	_frame_used[key] = true
	return v


## Views whose key was not taken since `begin_frame` are hidden and free again.
func end_frame() -> void:
	for key: int in _by_key.keys():
		if not _frame_used.has(key):
			_give_back(_by_key[key])
			_by_key.erase(key)


## The view shown for `key` since the last frame (null when none is).
func view_for(key: int) -> PersonView:
	return _by_key.get(key)


func shown() -> int:
	return _by_key.size()
