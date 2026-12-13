class_name LocomotionClips
extends RefCounted
## The idle, walk, run and sprint clips and their retargeted copies per skeleton (decision G-61).
## Characters whose skeletons retarget the same way (same bone names, rest rotations and bone
## directions) share one result, as in the Three.js `clipCache`; retargeting runs on a worker
## thread (`BackgroundTask`).
##
## G-1370 (owner, 7 Dec 2026: "walking, running and jumping are not good; use Mixamo"): the gaits come
## from `mixamo_moves.glb` (the owner's motion-capture clips baked onto the same MPFB clip rig by
## `tools/blender/bake_mixamo_moves.py`) when it is there, else from the CC0 `locomotion.glb`
## (G-100). Each retarget also measures how fast every gait carries the body at a playback rate of
## 1 on that skeleton (`Retarget.Result.speeds`, model metres a second), so the figures play the
## clips at the rate that keeps a planted foot still under the moving body.

const PATH := "res://assets/animations/locomotion.glb"
const MOVES_PATH := "res://assets/animations/mixamo_moves.glb"
## The jog is "run"; the sprint was added by G-626 (the Movement Lab).
const NAMES: PackedStringArray = ["idle", "walk", "run", "sprint"]
## The gaits whose ground speed is measured.
const MOVING: PackedStringArray = ["walk", "run", "sprint"]
## How a person walks on the motion-capture gaits: their own recording in place of the men's (Standard
## Walk: arms straight down at the sides). An old person's stoop and short steps come from `GaitStyle`.
const WALKS: Dictionary[StringName, Dictionary] = {
	&"man": {},
	&"woman": {"walk": "walk_woman"},
}
const VARIANTS: PackedStringArray = ["walk_woman"]
const CAST := "res://assets/people/people.json"

static var _source: RigData = null
static var _clips: Dictionary[String, Animation] = {}
static var _cache: Dictionary[String, Retarget.Result] = {}
static var _from_moves: bool = false
## Off: the CC0 gaits even when the motion-capture file is there (tests comparing the two).
static var use_moves: bool = true
static var _walks_of: Dictionary[String, StringName] = {}
static var _skirted: Dictionary[String, bool] = {}


## The walk (a key of WALKS) of a cast manifest entry.
static func walk_of(entry: Dictionary) -> StringName:
	return &"woman" if str(entry.get("sex", "")) == "female" else &"man"


## The walk of the model file at `path` (the men's for one that is not in the cast).
static func walk_of_model(path: String) -> StringName:
	if _walks_of.is_empty():
		var m := PeopleManifest.open(CAST)
		for e in m.entries:
			_walks_of[m.model_path(str(e["id"]))] = walk_of(e)
			_skirted[m.model_path(str(e["id"]))] = GaitStyle.wears_long_skirt(e)
	return _walks_of.get(path, &"man")


## True for the model file of someone in a saree, a veshti or a lungi (shorter steps).
static func in_long_skirt(path: String) -> bool:
	walk_of_model(path)
	return _skirted.get(path, false)


## The recordings for `walk`, under the gaits' names: `only` of them, or all of NAMES.
static func gaits(walk: StringName, only: PackedStringArray = PackedStringArray()) -> Dictionary[String, Animation]:
	var out: Dictionary[String, Animation] = {}
	var own: Dictionary = WALKS.get(walk, {})
	for n in (only if not only.is_empty() else NAMES):
		var recorded := str(own.get(n, n))
		if _clips.has(recorded):
			out[n] = _clips[recorded]
		elif _clips.has(n):
			out[n] = _clips[n]
	return out


## The clip rig and its clips, read once (main thread: it instantiates the imported scene).
static func source() -> RigData:
	if _source == null:
		var path := MOVES_PATH if use_moves and ResourceLoader.exists(MOVES_PATH) else PATH
		var scene := load(path) as PackedScene
		var root := scene.instantiate() as Node3D
		var player := root.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
		if path == MOVES_PATH and not player.has_animation("walk"):
			# A file without the gaits: the CC0 ones.
			root.free()
			root = (load(PATH) as PackedScene).instantiate() as Node3D
			player = root.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
			path = PATH
		for n in NAMES + VARIANTS:
			if player.has_animation(n):
				_clips[n] = player.get_animation(n)
		_source = RigData.from_joints(root.get_node("Armature") as Node3D, root)
		_from_moves = path == MOVES_PATH
		if _from_moves and _clips.has("sprint") and _clips.has("run"):
			# The recorded sprint folds its arms over the chest: no cast body has the room (the hands went
			# up to 7 cm into the belly with the arms 22 degrees out). It pumps the run's arms.
			_clips["sprint"] = ArmRoom.with_arms_of(_clips["sprint"], _clips["run"], _source)
		root.free()
	return _source


static func clips() -> Dictionary[String, Animation]:
	source()
	return _clips


## True when the gaits are the motion-capture ones (G-1370).
static func from_moves() -> bool:
	source()
	return _from_moves


## A key that is equal for skeletons the clips retarget identically.
static func skeleton_key(rig: RigData, soles: SoleSet) -> String:
	var parts := PackedStringArray()
	var rest := rig.rest_model()
	for i in rig.count():
		var q := rig.rest_local[i].basis.get_rotation_quaternion()
		var p := rig.parents[i]
		var d := (rest[i].origin - rest[p].origin).normalized() if p >= 0 else Vector3.ZERO
		parts.append("%s:%.3f,%.3f,%.3f,%.3f:%.3f,%.3f,%.3f" % [rig.names[i], q.x, q.y, q.z, q.w, d.x, d.y, d.z])
	# The soles are this model's own: the hips track depends on them.
	parts.append("soles:%d" % soles.vertex_count())
	return "|".join(parts).md5_text()


## Retargeted clips for `rig` (tracks under `skeleton_path`), from the cache or baked on a
## worker thread while the caller awaits frames of `tree`. `only`: just these gaits (a street
## person needs no sprint), else all of NAMES.
static func retarget(rig: RigData, skeleton_path: String, soles: SoleSet, tree: SceneTree, only: PackedStringArray = PackedStringArray(), walk: StringName = &"man", arm_room: Dictionary = {}) -> Retarget.Result:
	var key := skeleton_key(rig, soles) + skeleton_path + ",".join(only) + String(walk) + str(arm_room)
	if _cache.has(key):
		return _cache[key]
	var src := source()
	var wanted := gaits(walk, only)
	var work := func() -> Retarget.Result:
		var res := Retarget.run(src, wanted, rig, skeleton_path, soles)
		for n: String in res.clips:
			ArmRoom.widen(res.clips[n], rig, ArmRoom.degrees(arm_room, n))
			ArmRoom.bend(res.clips[n], rig, ArmRoom.bend_degrees(arm_room, n))
			ArmRoom.turn_hands(res.clips[n], rig, ArmRoom.hand_degrees(arm_room, n))
			ArmRoom.stand_up(res.clips[n], src, rig)
		for n in MOVING:
			if res.clips.has(n):
				res.speeds[n] = ground_speed(rig, res.clips[n], n == "run" or n == "sprint")
		return res
	var task := BackgroundTask.start(work)
	var result: Retarget.Result = await task.finish(tree)
	_cache[key] = result
	return result


## As `retarget`, planting on the support points of `soles` (found on the worker; nothing but a
## cache key on the main thread), enough for the gaits of a street person (G-634's fight clips do
## the same).
static func retarget_on_supports(rig: RigData, skeleton_path: String, soles: SoleSet, tree: SceneTree, only: PackedStringArray = PackedStringArray(), walk: StringName = &"man", arm_room: Dictionary = {}) -> Retarget.Result:
	var key := skeleton_key(rig, soles) + ":supports" + skeleton_path + ",".join(only) + String(walk) + str(arm_room)
	if _cache.has(key):
		return _cache[key]
	var src := source()
	var wanted := gaits(walk, only)
	var work := func() -> Retarget.Result:
		var few := soles.subset(soles.support_points(rig.rest_model()))
		var res := Retarget.run(src, wanted, rig, skeleton_path, few)
		for n: String in res.clips:
			ArmRoom.widen(res.clips[n], rig, ArmRoom.degrees(arm_room, n))
			ArmRoom.bend(res.clips[n], rig, ArmRoom.bend_degrees(arm_room, n))
			ArmRoom.turn_hands(res.clips[n], rig, ArmRoom.hand_degrees(arm_room, n))
			ArmRoom.stand_up(res.clips[n], src, rig)
		for n in MOVING:
			if res.clips.has(n):
				res.speeds[n] = ground_speed(rig, res.clips[n], n == "run" or n == "sprint")
		return res
	var task := BackgroundTask.start(work)
	var result: Retarget.Result = await task.finish(tree)
	_cache[key] = result
	return result


## How fast a looping gait carries the body at a playback rate of 1, model metres a second: the
## speed at which its planted foot goes back under the hips (below). Pure data: worker-safe.
## `on_toes`: a run lands and pushes off on the toes while the ankle swings over them, so the toes
## tell its speed (by the ankle most of the cast's run read 1.7 m/s for 3.7: their feet ran too fast).
static func ground_speed(rig: RigData, clip: Animation, on_toes: bool = false) -> float:
	var hips := rig.find("Hips")
	var feet := PackedInt32Array([rig.find("LeftFoot"), rig.find("RightFoot")])
	if on_toes and rig.find("LeftToeBase") >= 0 and rig.find("RightToeBase") >= 0:
		feet = PackedInt32Array([rig.find("LeftToeBase"), rig.find("RightToeBase")])
	if hips < 0 or feet[0] < 0 or feet[1] < 0 or clip.length <= 0.0:
		return 0.0
	var track_of := PackedInt32Array()
	track_of.resize(rig.count())
	track_of.fill(-1)
	var hips_track := -1
	for t in clip.get_track_count():
		var b := rig.find(BoneNames.plain(clip.track_get_path(t).get_concatenated_subnames()))
		if b < 0:
			continue
		if clip.track_get_type(t) == Animation.TYPE_ROTATION_3D:
			track_of[b] = t
		elif clip.track_get_type(t) == Animation.TYPE_POSITION_3D and b == hips:
			hips_track = t
	# Each foot's height and its place along the body (the hips' own shift counted: `Retarget`) through
	# one loop.
	var steps := maxi(32, roundi(clip.length * 60.0))
	var ys: Array[PackedFloat32Array] = [PackedFloat32Array(), PackedFloat32Array()]
	var zs: Array[PackedFloat32Array] = [PackedFloat32Array(), PackedFloat32Array()]
	var locals: Array[Quaternion] = []
	locals.resize(rig.count())
	for k in steps:
		var time := clip.length * float(k) / float(steps)
		for i in rig.count():
			locals[i] = clip.rotation_track_interpolate(track_of[i], time) if track_of[i] >= 0 else rig.rest_local[i].basis.get_rotation_quaternion()
		var at := {}
		if hips_track >= 0:
			at[hips] = clip.position_track_interpolate(hips_track, time)
		var poses := rig.pose_model(locals, at)
		for s in 2:
			ys[s].append(poses[feet[s]].origin.y)
			zs[s].append(poses[feet[s]].origin.z)
	# The planted foot (within a centimetre and a half of its own lowest and below the other foot:
	# the flat-foot part of the stance, as `test_movement` counts it) slides back under the body at
	# the speed the body must move for it to stay still on the ground. Heel strike and toe-off turn
	# the ankle about the heel or the ball, and a run's feet leave the ground, so neither the swing
	# range over the loop nor the whole stance gives that speed.
	var band := 0.015 * rig.rest_model()[hips].origin.y / 0.95
	var dt := clip.length / float(steps)
	var samples := 0
	var travel := 0.0
	var time_on := 0.0
	for s in 2:
		var low := INF
		for y in ys[s]:
			low = minf(low, y)
		for k in steps:
			var j := (k + 1) % steps
			if ys[s][k] < low + band and ys[s][j] < low + band and ys[s][j] < ys[1 - s][j]:
				travel += absf(zs[s][j] - zs[s][k])
				time_on += dt
				samples += 1
	if samples >= 4:
		return travel / time_on
	# Hardly any flat-foot samples: two steps cover the feet's swing range twice.
	var reach := 0.0
	for s in 2:
		var lo := INF
		var hi := -INF
		for z in zs[s]:
			lo = minf(lo, z)
			hi = maxf(hi, z)
		reach += (hi - lo) * 0.5
	return 2.0 * reach / clip.length
