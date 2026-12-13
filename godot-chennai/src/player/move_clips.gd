class_name MoveClips
extends RefCounted
## The owner's jump and vehicle clips (decision G-1370): `jump_start`, `jump_air`, `jump_land` cut
## out of one standing jump, and getting into and out of a car (`car_enter_r`, `car_exit_r`, through
## the right-hand door of an Indian car; `_l` through the left) and being dragged out of the seat
## (`car_pulled_r`/`_l`), from `mixamo_moves.glb` (`tools/blender/bake_mixamo_moves.py`). Retargeted
## per skeleton on a worker thread and cached, like `ActionClips`; a figure merges them over its
## action clips (`merged`), so the motion-capture jump takes the place of the CC0 one.

const PATH := LocomotionClips.MOVES_PATH
const JUMP: PackedStringArray = ["jump_start", "jump_air", "jump_land"]
const VEHICLE: PackedStringArray = ["car_enter_r", "car_exit_r", "car_pulled_r", "car_enter_l", "car_exit_l", "car_pulled_l",
	"player_pull_r", "player_pull_l", "player_pull_bus_r", "player_pull_bus_l", "player_pull_bike_r", "player_pull_bike_l"]
const LOOPS: PackedStringArray = ["jump_air"]
## What a street person may need: being pulled out of the driver's seat in a carjack (12 Dec 2026: the
## theft pull authored with the carjacker's `player_pull_*` in Blender, `tools/blender/author_carjack.py`).
const PULLED: PackedStringArray = ["car_pulled_r", "car_pulled_l", "driver_pulled_r", "driver_pulled_l", "driver_pulled_bus_r",
	"driver_pulled_bus_l", "bike_pulled_r", "bike_pulled_l", "driver_fall_back"]

static var _source: RigData = null
static var _clips: Dictionary[String, Animation] = {}
static var _read := false
static var _cache: Dictionary[String, Retarget.Result] = {}
static var _pending: Dictionary[String, BackgroundTask] = {}


## The clip rig and its clips, read once (main thread), or null without the file.
static func source() -> RigData:
	if not _read:
		_read = true
		if LocomotionClips.use_moves and ResourceLoader.exists(PATH):
			var scene := load(PATH) as PackedScene
			if scene != null:
				var root := scene.instantiate() as Node3D
				var players := root.find_children("*", "AnimationPlayer", true, false)
				if not players.is_empty():
					var player := players[0] as AnimationPlayer
					for n in JUMP + VEHICLE + PULLED:
						if player.has_animation(n):
							_clips[n] = player.get_animation(n)
					_source = RigData.from_joints(root.get_node("Armature") as Node3D, root)
				root.free()
	return _source


static func clips() -> Dictionary[String, Animation]:
	source()
	return _clips


## True when the file and its jump are there.
static func available() -> bool:
	return source() != null and _clips.has("jump_air")


## Retargeted clips for `rig` (only these names, or all), planted on `soles`.
static func retarget(rig: RigData, skeleton_path: String, soles: SoleSet, tree: SceneTree, only: PackedStringArray = PackedStringArray()) -> Retarget.Result:
	var key := "moves:" + LocomotionClips.skeleton_key(rig, soles) + skeleton_path + ",".join(only)
	if _cache.has(key):
		return _cache[key]
	var src := source()
	var wanted := _wanted(only)
	var work := func() -> Retarget.Result:
		return Retarget.run(src, wanted, rig, skeleton_path, soles)
	return await _run(key, work, tree)


## As `retarget`, planting on the support points of `soles` (found on the worker; a street person).
static func retarget_on_supports(rig: RigData, skeleton_path: String, soles: SoleSet, tree: SceneTree, only: PackedStringArray = PackedStringArray()) -> Retarget.Result:
	var key := "moves:" + LocomotionClips.skeleton_key(rig, soles) + ":supports" + skeleton_path + ",".join(only)
	if _cache.has(key):
		return _cache[key]
	var src := source()
	var wanted := _wanted(only)
	var work := func() -> Retarget.Result:
		return Retarget.run(src, wanted, rig, skeleton_path, soles.subset(soles.support_points(rig.rest_model())))
	return await _run(key, work, tree)


## `base`'s clips with `over`'s laid over them (same names replaced), and both sets of sole
## candidates: a new result, the cached ones are left as they are.
static func merged(base: Retarget.Result, over: Retarget.Result) -> Retarget.Result:
	var out := Retarget.Result.new()
	if base != null:
		for n: String in base.clips:
			out.clips[n] = base.clips[n]
		out.candidates = base.candidates.duplicate()
		out.largest_lift = base.largest_lift
	if over != null:
		for n: String in over.clips:
			out.clips[n] = over.clips[n]
		for c in over.candidates:
			if not out.candidates.has(c):
				out.candidates.append(c)
		out.largest_lift = maxf(out.largest_lift, over.largest_lift)
	return out


static func _wanted(only: PackedStringArray) -> Dictionary[String, Animation]:
	var wanted: Dictionary[String, Animation] = {}
	for n: String in _clips:
		# (everything but a street person's own falls, unless asked for)
		if (only.is_empty() and (not PULLED.has(n) or VEHICLE.has(n))) or only.has(n):
			wanted[n] = _clips[n]
	return wanted


static func _run(key: String, work: Callable, tree: SceneTree) -> Retarget.Result:
	if not _pending.has(key):
		_pending[key] = BackgroundTask.start(work)
	var task: BackgroundTask = _pending[key]
	var result: Retarget.Result = await task.finish(tree)
	_pending.erase(key)
	if _cache.has(key):
		return _cache[key]
	for n: String in result.clips:
		result.clips[n].loop_mode = Animation.LOOP_LINEAR if LOOPS.has(n) else Animation.LOOP_NONE
	_cache[key] = result
	return result
