class_name SwimClips
extends RefCounted
## The swimmer's clips (18 Dec 2026, G-2620): `swim` (a front crawl, the body lying in the water) and
## `tread` (treading water, upright), authored in Blender on the hero's own MPFB rig by
## `tools/blender/swim_clips.py` into `assets/animations/swim.glb` (skeleton only). Retargeted per
## skeleton on a worker thread and cached like `MoveClips`, but never planted on the soles: a swimmer
## has no ground (the figure is held at the water's surface by `PlayerController`).

const PATH := "res://assets/animations/swim.glb"
const NAMES: PackedStringArray = ["swim", "tread"]

static var _source: RigData = null
static var _clips: Dictionary[String, Animation] = {}
static var _read := false
static var _cache: Dictionary[String, Retarget.Result] = {}
static var _pending: Dictionary[String, BackgroundTask] = {}


## The clip rig and its clips, read once (main thread), or null without the file.
static func source() -> RigData:
	if not _read:
		_read = true
		if ResourceLoader.exists(PATH):
			var scene := load(PATH) as PackedScene
			if scene != null:
				var root := scene.instantiate() as Node3D
				var players := root.find_children("*", "AnimationPlayer", true, false)
				var armature := root.find_child("Armature", true, false) as Node3D
				if not players.is_empty() and armature != null:
					var player := players[0] as AnimationPlayer
					for n in NAMES:
						if player.has_animation(n):
							_clips[n] = player.get_animation(n)
					# The joints' prefix as the rig has it ("mixamorig:" on the MPFB clip rigs, none otherwise).
					var hips := armature.find_child("*Hips", true, false)
					var prefix := String(hips.name).trim_suffix("Hips") if hips != null else ""
					_source = RigData.from_joints(armature, root, prefix)
				root.free()
	return _source


static func clips() -> Dictionary[String, Animation]:
	source()
	return _clips


## True when the file and both clips are there.
static func available() -> bool:
	return source() != null and _clips.has("swim") and _clips.has("tread")


## The clips retargeted onto `rig` (no sole planting), or null without the file.
static func retarget(rig: RigData, skeleton_path: String, tree: SceneTree) -> Retarget.Result:
	if not available():
		return null
	var key := "swim:" + _key(rig) + skeleton_path
	if _cache.has(key):
		return _cache[key]
	var src := source()
	var wanted: Dictionary[String, Animation] = {}
	for n: String in _clips:
		wanted[n] = _clips[n]
	if not _pending.has(key):
		_pending[key] = BackgroundTask.start(func() -> Retarget.Result: return Retarget.run(src, wanted, rig, skeleton_path, null))
	var task: BackgroundTask = _pending[key]
	var result: Retarget.Result = await task.finish(tree)
	_pending.erase(key)
	if _cache.has(key):
		return _cache[key]
	if result == null:
		return null
	for n: String in result.clips:
		result.clips[n].loop_mode = Animation.LOOP_LINEAR
	_cache[key] = result
	return result


## Retargets alike for rigs with the same bones and rest (as `LocomotionClips.skeleton_key`, no soles).
static func _key(rig: RigData) -> String:
	var parts := PackedStringArray()
	var rest := rig.rest_model()
	for i in rig.count():
		var q := rig.rest_local[i].basis.get_rotation_quaternion()
		var p := rig.parents[i]
		var d := (rest[i].origin - rest[p].origin).normalized() if p >= 0 else Vector3.ZERO
		parts.append("%s:%.3f,%.3f,%.3f,%.3f:%.3f,%.3f,%.3f" % [rig.names[i], q.x, q.y, q.z, q.w, d.x, d.y, d.z])
	return "|".join(parts).md5_text()
