class_name ActionClips
extends RefCounted
## The action clips (CC0, `assets/animations/actions.glb`, decisions G-626…G-629): punches, hit
## reactions, the jump, the phone, picking something up and carrying a box, from Quaternius' Universal Animation
## Libraries 1 and 2, baked onto the MPFB clip rig by `tools/blender/characters.py --actions`.
## Like `LocomotionClips`, they are retargeted per skeleton on a worker thread (`Retarget`) and
## cached for skeletons that retarget alike.
##
## A blow's damage lands on the rules' wind-up (`Strikes.windup`, 0.12 s for a punch): the clip is
## started that long before its contact frame, the moment the striking fist is furthest in
## front of the hips (G-632: the moment it arrives within 3 % of that), measured from the clip
## itself (`contact`).

const PATH := "res://assets/animations/actions.glb"
const MIXAMO_PATH := "res://assets/animations/mixamo_combat.glb"
## Every clip the game plays from the file. One-shots end on their last frame; loops wrap. The
## file's `hook` is not read (G-632: unused, see STRIKES), so nobody retargets it.
const NAMES: PackedStringArray = ["jab", "cross", "hit_head", "hit_chest", "jump_start", "jump_air", "jump_land", "phone", "pick_up", "carry", "get_up"]
const MIXAMO_NAMES: PackedStringArray = ["mix_cross", "mix_hook", "uppercut", "mma_kick", "roundhouse_kick", "guard", "block", "dodge_left", "dodge_right", "dodge_back", "pistol_idle", "pistol_draw", "pistol_lower", "pistol_shoot", "reload", "hit_stagger", "hit_big", "death_back", "death_forward"]
## The jab's arm goes up this much, degrees: over the upright standing hips (11 Dec 2026) it went out at the
## chest, 15 cm under the shoulder.
const JAB_UP := 6.0
const LOOPS: PackedStringArray = ["jump_air", "phone", "carry", "guard", "pistol_idle"]
## The blows that have a clip, and the hand that lands each (0 left, 1 right). The hook is not
## here (G-628): library 2's `Melee_Hook`, mirrored to the left hand, read as a crouching lunge
## with both arms flung wide in the review strips, so `StrikePose` still draws the hook. Its clip
## stays in the file for a better source later.
const STRIKES: Dictionary[StringName, int] = {&"jab": 0, &"cross": 1}
const MIXAMO_STRIKES: Dictionary[StringName, int] = {&"mix_cross": 1, &"mix_hook": 1, &"uppercut": 0}
const MIXAMO_KICKS: Dictionary[StringName, StringName] = {&"front_kick": &"mma_kick", &"low_kick": &"roundhouse_kick"}
const MIXAMO_KICK_FEET: Dictionary[StringName, int] = {&"mma_kick": 0, &"roundhouse_kick": 1}
## The rules' blows drawn by the combat file's clips where a figure has them (G-954).
const CLIP_FOR_MOVE: Dictionary[StringName, StringName] = {&"cross": &"mix_cross", &"hook": &"mix_hook", &"uppercut": &"uppercut"}
## The clips a street person needs in a fight (G-629): fewer to retarget than the player's. The
## get-up (library 2's `LayToIdle`) is how a knocked-down person stands again (`Knockdown`).
## G-954: the street fighter's hook, cross and two kicks come from the combat file too, so enemies
## throw more than the jab and cross (they fall back to the poses until the clips are ready).
## 7 Dec 2026 (owner: "use the real Mixamo clips for actions"): the guard stance, the block and the
## side dodges too, so a street fighter or a carjacked driver squares up, blocks and slips with the
## combat file's clips instead of the posed guard.
const FIGHT: PackedStringArray = ["jab", "cross", "hit_head", "hit_chest", "get_up", "mix_cross", "mix_hook", "mma_kick", "roundhouse_kick", "guard", "block", "dodge_left", "dodge_right", "hit_stagger", "hit_big", "death_back", "death_forward"]
## The hit reactions by band (G-954), best first: clips this game may gain later (dropped in under
## these names, they are used at once), then the reactions it has. A flinch alternates head and
## chest; a stagger and a big hit (a counter or a parried blow's riposte) rock the chest, played
## slower so the body reels for longer. Knocked down and getting up are `Knockdown` and `get_up`.
const REACTIONS: Dictionary[StringName, Array] = {
	&"stagger": [&"hit_stagger", &"hit_chest"],
	&"big": [&"hit_big", &"hit_chest"],
}
const REACTION_RATE: Dictionary[StringName, float] = {&"flinch": 1.0, &"stagger": 0.85, &"big": 0.72}
## A clip's own rate in place of its band's: Mixamo's small hit (`hit_stagger`, G-1344) is longer than
## its large one, so at the band's rate a stagger reeled longer than a big hit (G-1604).
const CLIP_RATE: Dictionary[StringName, float] = {&"hit_stagger": 1.3}
## The flinch strength (`CombatFigure.play_flinch`) from which a hit is a stagger, and a big hit.
const STAGGER_FROM := 1.3
const BIG_FROM := 1.55
## The clips drawn over the gait's hips and legs (G-632): the clips' own legs stand in a wide
## fighting stance, which slid the feet 0.2-0.3 m out and back on every blow and froze a walk.
const OVER_LEGS: PackedStringArray = ["jab", "cross", "hit_head", "hit_chest", "mix_cross", "mix_hook", "uppercut", "guard", "block", "hit_stagger", "pistol_shoot", "reload"]
## A blow's fist has arrived (the contact) once this share of its furthest reach in front of
## the hips is out (G-632; the reach then holds within a centimetre or so).
const ARRIVED := 0.97
## A blow at least this strong (a bat) takes the hit in the chest.
const HEAVY_HIT_FROM := 1.3

static var _source: RigData = null
static var _clips: Dictionary[String, Animation] = {}
static var _mixamo_source: RigData = null
static var _mixamo_clips: Dictionary[String, Animation] = {}
static var _cache: Dictionary[String, Retarget.Result] = {}
static var _contact: Dictionary[StringName, float] = {}
## Retargets under way, by cache key: a second figure of the same skeleton waits for the first.
static var _pending: Dictionary[String, BackgroundTask] = {}


## The clip rig and its clips, read once (main thread: it instantiates the imported scene).
static func source() -> RigData:
	if _source == null:
		var scene := load(PATH) as PackedScene
		var root := scene.instantiate() as Node3D
		var player := root.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
		# The standing idle's hips (same clip rig as the gaits').
		var idle := LocomotionClips.clips().get("idle") as Animation
		var idle_hips := _rotation_track(idle, "Hips") if idle != null else -1
		for n in NAMES:
			if player.has_animation(n):
				_clips[n] = player.get_animation(n)
				if OVER_LEGS.has(n) and idle_hips >= 0:
					_clips[n] = _on_standing_hips(_clips[n], idle.rotation_track_interpolate(idle_hips, 0.0))
		_source = RigData.from_joints(root.get_node("Armature") as Node3D, root)
		root.free()
		for kind: StringName in STRIKES:
			_contact[kind] = _measure_contact(_source, _clips, kind, "LeftHand" if STRIKES[kind] == 0 else "RightHand")
		if ResourceLoader.exists(MIXAMO_PATH):
			var mscene := load(MIXAMO_PATH) as PackedScene
			if mscene != null:
				var mroot := mscene.instantiate() as Node3D
				var mplayers := mroot.find_children("*", "AnimationPlayer", true, false)
				if not mplayers.is_empty():
					var mplayer := mplayers[0] as AnimationPlayer
					for mn in MIXAMO_NAMES:
						if mplayer.has_animation(mn):
							_mixamo_clips[mn] = mplayer.get_animation(mn)
							if OVER_LEGS.has(mn) and idle_hips >= 0:
								_mixamo_clips[mn] = _on_standing_hips(_mixamo_clips[mn], idle.rotation_track_interpolate(idle_hips, 0.0))
					_mixamo_source = RigData.from_joints(mroot.get_node("Armature") as Node3D, mroot)
					for mkind: StringName in MIXAMO_STRIKES:
						_contact[mkind] = _measure_contact(_mixamo_source, _mixamo_clips, mkind, "LeftHand" if MIXAMO_STRIKES[mkind] == 0 else "RightHand")
					for mkick: StringName in MIXAMO_KICK_FEET:
						_contact[mkick] = _measure_contact(_mixamo_source, _mixamo_clips, mkick, "LeftFoot" if MIXAMO_KICK_FEET[mkick] == 0 else "RightFoot")
				mroot.free()
	return _source


static func clips() -> Dictionary[String, Animation]:
	source()
	return _clips


## Seconds into the blow's clip where its fist arrives in front of the hips (the contact frame:
## the first moment within ARRIVED of its furthest reach), or -1 for a blow without a clip.
static func contact(kind: StringName) -> float:
	source()
	return _contact[kind] if _contact.has(kind) else -1.0


## Where `kind`'s clip starts and how fast it plays so that its contact frame comes `windup`
## seconds after the blow begins: Vector2(start seconds, rate). A wind-up longer than the
## clip's lead-in plays the lead-in slower (an enemy's telegraphed swing).
static func strike_timing(kind: StringName, windup: float) -> Vector2:
	var at := contact(kind)
	if at < 0.0 or windup <= 0.0:
		return Vector2(0.0, 1.0)
	if windup <= at:
		return Vector2(at - windup, 1.0)
	return Vector2(0.0, at / windup)


## The clip that draws blow `kind` thrown with `side`'s hand, or &"" (the pose draws it): a
## straight punch is the jab with the left hand and the cross with the right (a street person's
## jab is thrown with the right, G-629).
static func strike_clip(kind: StringName, side: int) -> StringName:
	source()
	if MIXAMO_STRIKES.has(kind) and _mixamo_clips.has(String(kind)):
		return kind
	if STRIKES.has(kind) and STRIKES[kind] == side:
		return kind
	if kind == &"jab" or kind == &"cross":
		return &"jab" if side == 0 else &"cross"
	return &""


static func kick_clip(kind: StringName) -> StringName:
	source()
	var clip: StringName = MIXAMO_KICKS.get(kind, &"")
	if clip != &"" and _mixamo_clips.has(String(clip)):
		return clip
	return &""


## The hit reaction for the `count`-th blow taken, of `strength` (1 a punch): a heavy blow rocks
## the chest, punches alternate head and chest.
static func hit_clip(strength: float, count: int) -> StringName:
	if strength >= HEAVY_HIT_FROM:
		return &"hit_chest"
	return &"hit_head" if count % 2 == 0 else &"hit_chest"


## The reaction band for a blow of `strength` (G-954): &"flinch", &"stagger" or &"big".
static func reaction_band(strength: float) -> StringName:
	if strength >= BIG_FROM:
		return &"big"
	if strength >= STAGGER_FROM:
		return &"stagger"
	return &"flinch"


## The clip a figure plays for the `count`-th blow of `strength`, given the clips it has
## (`has`: Callable(StringName) -> bool), and its rate: [clip, rate]; clip &"" when it has none
## (the procedural flinch draws it).
static func reaction(strength: float, count: int, has: Callable) -> Array:
	var band := reaction_band(strength)
	var options: Array = REACTIONS.get(band, [hit_clip(strength, count)])
	for c: StringName in options:
		if has.call(c):
			return [c, CLIP_RATE.get(c, REACTION_RATE[band])]
	return [&"", 1.0]


static func _measure_contact(src_rig: RigData, src_clips: Dictionary[String, Animation], kind: StringName, limb_name: String) -> float:
	if src_rig == null or not src_clips.has(String(kind)):
		return -1.0
	var clip: Animation = src_clips[String(kind)]
	var limb := src_rig.find(limb_name)
	var hips := src_rig.find("Hips")
	if limb < 0 or hips < 0:
		return -1.0
	var best := -INF
	var reach := PackedFloat32Array()
	var steps := maxi(2, roundi(clip.length * 120.0))
	for k in steps + 1:
		var t := clip.length * float(k) / float(steps)
		var poses := Retarget.sample_source(src_rig, clip, t)
		# The clip rig faces glTF +Z.
		var ahead := poses[limb].origin.z - poses[hips].origin.z
		reach.append(ahead)
		best = maxf(best, ahead)
	# The fist arrives, then holds out a while within millimetres (G-632): the contact is the
	# arrival, the first moment within ARRIVED of the furthest reach.
	for k in reach.size():
		if reach[k] >= best * ARRIVED:
			return clip.length * float(k) / float(steps)
	return 0.0


## The clip with its hips held as the standing idle holds them and the hips' turn and lean moved
## into the spine (G-632): drawn over the gait's hips (OVER_LEGS), the chest still faces where
## the clip's did, so a jab goes forward, not out to the side.
static func _on_standing_hips(clip: Animation, stand: Quaternion) -> Animation:
	var out := clip.duplicate() as Animation
	var h := _rotation_track(out, "Hips")
	var sp := _rotation_track(out, "Spine")
	if h < 0 or sp < 0:
		return out
	var times := PackedFloat32Array()
	var spine: Array[Quaternion] = []
	var steps := maxi(2, ceili(out.length * 60.0))
	for k in steps + 1:
		var t := out.length * float(k) / float(steps)
		times.append(t)
		spine.append((stand.inverse() * out.rotation_track_interpolate(h, t) * out.rotation_track_interpolate(sp, t)).normalized())
	for track: int in [h, sp]:
		for i in range(out.track_get_key_count(track) - 1, -1, -1):
			out.track_remove_key(track, i)
	out.rotation_track_insert_key(h, 0.0, stand)
	for k in times.size():
		out.rotation_track_insert_key(sp, times[k], spine[k])
	return out


static func _rotation_track(clip: Animation, plain: String) -> int:
	for t in clip.get_track_count():
		if clip.track_get_type(t) == Animation.TYPE_ROTATION_3D and BoneNames.plain(clip.track_get_path(t).get_concatenated_subnames()) == plain:
			return t
	return -1


## True for the bones a blow or a hit leaves to the gait (`OVER_LEGS`, G-632): hips and legs.
static func is_leg_bone(plain: String) -> bool:
	return plain == "Hips" or plain.contains("UpLeg") or plain.ends_with("Leg") or plain.contains("Foot") or plain.contains("Toe")


## A key that is equal for skeletons the clips retarget identically (as `LocomotionClips`).
static func skeleton_key(rig: RigData, soles: SoleSet) -> String:
	return "actions:" + LocomotionClips.skeleton_key(rig, soles)


## Retargeted clips for `rig` (tracks under `skeleton_path`), from the cache or baked on a
## worker thread while the caller awaits frames of `tree`. One-shots do not loop. `only`: just
## these clips (e.g. FIGHT), else all of NAMES.
static func retarget(rig: RigData, skeleton_path: String, soles: SoleSet, tree: SceneTree, only: PackedStringArray = PackedStringArray(), arm_room: Dictionary = {}) -> Retarget.Result:
	var key := skeleton_key(rig, soles) + skeleton_path + ",".join(only)
	var rooms := {}
	for n: StringName in MIXAMO_KICKS.values() + [&"pick_up"]:
		if arm_room.has(String(n)):
			rooms[String(n)] = arm_room[String(n)]
	if not rooms.is_empty():
		key += str(rooms)
	if _cache.has(key):
		return _cache[key]
	var src := source()
	var wanted := _wanted(only, _clips)
	var mix_wanted := _wanted(only, _mixamo_clips)
	var work := func() -> Retarget.Result:
		var res := Retarget.run(src, wanted, rig, skeleton_path, soles)
		if _mixamo_source != null and not mix_wanted.is_empty():
			var mres := Retarget.run(_mixamo_source, mix_wanted, rig, skeleton_path, soles)
			for mn: String in mres.clips:
				res.clips[mn] = mres.clips[mn]
			for c in mres.candidates:
				if not res.candidates.has(c):
					res.candidates.append(c)
			res.largest_lift = maxf(res.largest_lift, mres.largest_lift)
		if res.clips.has("jab"):
			ArmRoom.raise_arm(res.clips["jab"], rig, "LeftArm", JAB_UP)
		for n: String in rooms:
			# Hands beside a wide skirt or a raised thigh, not in it.
			if res.clips.has(n):
				ArmRoom.widen(res.clips[n], rig, ArmRoom.pair(rooms[n]))
		return res
	return await _run(key, work, tree)


## As `retarget`, planting on the support points of `soles` (`SoleSet.support_points`, enough for
## clips that stand in place), which are found on the worker too: nothing but a cache key on the
## main thread (G-634; a street person's first fight cost a 17 ms frame).
static func retarget_on_supports(rig: RigData, skeleton_path: String, soles: SoleSet, tree: SceneTree, only: PackedStringArray = PackedStringArray()) -> Retarget.Result:
	var key := skeleton_key(rig, soles) + ":supports" + skeleton_path + ",".join(only)
	if _cache.has(key):
		return _cache[key]
	var src := source()
	var wanted := _wanted(only, _clips)
	var mix_wanted := _wanted(only, _mixamo_clips)
	var work := func() -> Retarget.Result:
		var few := soles.subset(soles.support_points(rig.rest_model()))
		var res := Retarget.run(src, wanted, rig, skeleton_path, few)
		if _mixamo_source != null and not mix_wanted.is_empty():
			var mres := Retarget.run(_mixamo_source, mix_wanted, rig, skeleton_path, few)
			for mn: String in mres.clips:
				res.clips[mn] = mres.clips[mn]
		return res
	return await _run(key, work, tree)


static func _wanted(only: PackedStringArray, pool: Dictionary[String, Animation]) -> Dictionary[String, Animation]:
	if only.is_empty():
		return pool
	var wanted: Dictionary[String, Animation] = {}
	for n in only:
		if pool.has(n):
			wanted[n] = pool[n]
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
		if not LOOPS.has(n):
			result.clips[n].loop_mode = Animation.LOOP_NONE
		else:
			result.clips[n].loop_mode = Animation.LOOP_LINEAR
	_cache[key] = result
	return result


## True once `retarget` has a result for this key (no waiting).
static func cached(rig: RigData, skeleton_path: String, soles: SoleSet, only: PackedStringArray = PackedStringArray()) -> Retarget.Result:
	var key := skeleton_key(rig, soles) + skeleton_path + ",".join(only)
	return _cache[key] if _cache.has(key) else null
