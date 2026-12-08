class_name PersonView
extends CombatFigure
## One person of the cast drawn in the street (a walker, someone in a crowd, a driver): their GLB
## (`assets/people/<id>.glb`, decision G-10: `Body` near, `Body_LOD1` from 30 m) playing one of
## its own clips (idle, walk, run, sit, talk). No physics, no AnimationTree: the AI moves it and
## the clip loops; walking clips run at the walker's speed so the feet keep up.
##
## Far figures (beyond LOD_DISTANCE) animate every third frame (`AnimationPlayer` in manual mode,
## advanced by the owner with `advance(dt)`): a figure that small does not show it, and the
## skeleton update is most of a figure's cost (G-127, measured in `CityLife`).
##
## On top of the clip (G-260…G-263): walkers and runners swing their arms with the opposite leg
## (`GaitSwing`), a seated person can take a vehicle's seat pose (`set_seat`), and anyone can be
## knocked down and get up (`play_fall`, `play_landed`, `play_getup`; docs/handoff.md).

## Back on their feet after `play_getup()`.
signal got_up

## Fade between gait clips (idle <-> walk <-> run), seconds.
const GAIT_BLEND := 0.22
## The switch to the low-detail body, metres (brief §7: figures at 30 m).
const LOD_DISTANCE := 30.0
## Speed of the walk clip's feet at speed_scale 1, m/s, for a person whose manifest entry gives
## none; each of the cast has their own (`clipSpeedsMps`, G-105, G-540).
const WALK_CLIP_SPEED := 1.3
## Faster than the clip's own 2.0 m/s stride for a quicker cadence (G-264).
const RUN_CLIP_SPEED := 3.0
## A walk plays at most this rate before the person breaks into the run (fix round 2 of G-633):
## 1.8x the clip was about 160 steps a minute with the feet sliding a third of the speed. The paced
## cruising walkers stay below 1.45x.
const WALK_TOP_RATE := 1.5
## And never walks faster than this, m/s (city life's old switch for everyone).
const WALK_TOP_SPEED := 2.6
const GETUP_TIME := Knockdown.GETUP_TIME
## Frames between animation updates for a far figure.
const FAR_EVERY := 3
## Only figures this close cast a shadow (each shadow is two more draw calls).
const SHADOW_NEAR := 18.0

## Figures further than this, or outside the camera's view, hold their pose (no clip update,
## so no skeleton or skin update either); quality presets set it (G-258).
static var animate_reach: float = 45.0
## Figures nearer than this cast a shadow; 0: none do (Low and Medium, G-258).
static var shadow_near: float = SHADOW_NEAR
## The animation budget (G-1267; quality presets set these, High keeps the old behaviour): figures
## nearer than `anim_near` animate at every call; from there to LOD_DISTANCE every `anim_mid_every`th;
## beyond, every `anim_far_every`th, staggered by figure so the work spreads over frames. The walk's
## arm swing and an old person's stoop (procedural, the costliest part) only within `swing_near`.
## anim_near 0: off (every call within LOD_DISTANCE, as before).
static var anim_near: float = 0.0
static var anim_mid_every: int = 1
static var anim_far_every: int = FAR_EVERY
static var swing_near: float = 1000000.0

var person_id: String = ""
var player: AnimationPlayer = null
## The clip playing: &"idle", &"walk", &"run", &"sit", &"talk".
var clip: StringName = &""
## Seat height of the person (the `sit` clip sits on a seat this high), metres.
var seat_height: float = 0.45
## The speed at which this person's planted feet do not slide in `walk` at speed_scale 1, m/s.
var walk_clip_speed: float = WALK_CLIP_SPEED
var _far: bool = false
var _skip: int = 0
## The procedural arm swing and stoop run this update (within `swing_near`, G-1267).
var _swing_here: bool = true
var _staggered: bool = false
var _pending: float = 0.0
var _body_mesh: MeshInstance3D = null
var _shadow := true
var swing_enabled: bool = true
## How this person walks (G-962: relaxed, brisk, slow, elderly, hurried; `PeoplePool.take` sets it
## from the cast entry) and how hurt they are (0..1, G-963: a stoop, and a limp from 0.35).
var gait_style: StringName = GaitStyle.RELAXED:
	set(value):
		gait_style = value
		_style = GaitStyle.profile(value)
var injury: float = 0.0
var _style: GaitStyle.Profile = GaitStyle.profile(GaitStyle.RELAXED)
## The seat pose shown over the `sit` clip (null: the clip as it is).
var seat: SeatPose = null
var _knock: Knockdown = null
var _seat_rots: Array[Quaternion] = []
var _seat_hips: Vector3 = Vector3.ZERO
var _seat_id: int = 0
var _seat_version: int = -1
## The fight's action clips on this person's skeleton (G-629): blows and hit reactions, retargeted
## from `ActionClips` the first time the person fights (`load_actions`); until they are ready the
## poses draw the blows and hits as before.
var actions: Retarget.Result = null
## The action clip playing over `clip` (&"" none) and the clip time it ends at.
var action: StringName = &""
var _action_end: float = 0.0
var _actions_loading: bool = false
## The gait clip's speed scale (`play`), put back when an action clip ends.
var _gait_scale: float = 1.0
var _hits: int = 0
## The figure's transparency now (0 solid; `set_fade`).
var _fade: float = 0.0
## The cast member's model (the scene instance under this view).
var _model: Node3D = null
## Fade between a gait clip and an action clip, seconds.
const ACTION_FADE := 0.08
## The action clips' library on the AnimationPlayer.
const ACTIONS_LIBRARY := &"act"
## The fight clips for each cast member, legs and hips standing as in the person's own idle
## (G-632), shared by every view of that person.
static var _fight_libraries: Dictionary[String, AnimationLibrary] = {}
## The person's rig and every sole vertex, measured once per cast member by `PeoplePool` while
## loading (null for a view made elsewhere: `load_actions` measures them then).
var fight_rig: RigData = null
var fight_soles: SoleSet = null


## A view of person `id` from its loaded scene (no file access here; the pool loads scenes).
static func make(id: String, scene: PackedScene, seat: float, sole_offset: float = 0.0) -> PersonView:
	var v := PersonView.new()
	v.name = "Person_%s" % id.replace("-", "_")
	v.person_id = id
	v.seat_height = seat
	var body := scene.instantiate() as Node3D
	# The cast faces glTF +Z; the game's heading 0 faces -Z. Ground rest soles on y = 0.
	body.rotation.y = PI
	body.position.y = sole_offset
	v.add_child(body)
	v._model = body
	for n in body.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var lod1 := String(mi.name).ends_with("_LOD1")
		mi.visibility_range_begin = LOD_DISTANCE if lod1 else 0.0
		mi.visibility_range_end = 0.0 if lod1 else LOD_DISTANCE
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if lod1 else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if not lod1:
			v._body_mesh = mi
	v.player = body.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if v.player != null:
		v.player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var skeletons := body.find_children("*", "Skeleton3D", true, false)
	if not skeletons.is_empty():
		var sk := skeletons[0] as Skeleton3D
		v.poser = PoseRig.make(sk, body.transform * RigData._relative(sk, body))
	return v


## Show a clip; `speed` m/s sets the gait's pace (walk and run), `phase` seconds into the clip
## (so two people side by side are not in step).
func play(next: StringName, speed: float = 0.0, phase: float = 0.0) -> void:
	if player == null:
		return
	if next == &"walk" or next == &"run":
		# A gait style's shorter stride plays the walk that much faster (its thighs swing that much
		# less: `GaitSwing.apply_styled`), so the feet still keep up (G-962).
		var base := walk_clip_speed * _style.stride if next == &"walk" else RUN_CLIP_SPEED
		_gait_scale = clampf(speed / base, 0.35, 1.8) if speed > 0.05 else 0.0
		if action != &"" and _gait_scale > 0.0:
			# Setting off: a blow or a hit stands on the idle's legs (G-632), so the gait
			# takes over again rather than the body gliding on planted feet.
			clip = next
			_end_action()
	else:
		_gait_scale = 1.0
	if action == &"":
		player.speed_scale = _gait_scale
	if next != &"sit":
		seat = null
	if next == clip:
		return
	var first := clip == &""
	clip = next
	if action != &"":
		# The action clip fades back to this one when it ends.
		return
	if player.has_animation(next):
		player.play(next, 0.0 if first else GAIT_BLEND)
		if phase > 0.0:
			player.seek(fposmod(phase, maxf(0.1, player.current_animation_length)), true)


## Advance the clip by `dt` (called every frame by the owner); `distance` to the camera decides
## whether this frame's update can be skipped.
func advance(dt: float, distance: float, in_view: bool = true) -> void:
	if player == null:
		return
	_far = distance > LOD_DISTANCE
	var shadow := distance < shadow_near and in_view
	if shadow != _shadow and _body_mesh != null:
		_shadow = shadow
		_body_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pending += dt
	var knocked := _knock != null and _knock.active()
	if not knocked and (not in_view or distance > animate_reach):
		# Hold the pose; the clip resumes where the time says when it is seen again close up.
		_pending = fmod(_pending, 4.0)
		if is_striking():
			# Unseen, a blow still runs its clock so it lands (and signals) on time.
			combat_after_clip(dt, false)
		return
	var every := 1
	if _far:
		every = anim_far_every
	elif anim_near > 0.0 and distance > anim_near:
		every = anim_mid_every
	if every > 1:
		if not _staggered and anim_near > 0.0:
			# Each figure starts at its own place in the cycle, so the updates spread over frames.
			_staggered = true
			_skip = get_instance_id() % every
		_skip += 1
		if _skip < every:
			return
		_skip = 0
	_swing_here = distance <= swing_near
	player.advance(_pending)
	if action != &"" and (player.current_animation != "%s/%s" % [ACTIONS_LIBRARY, action] or player.current_animation_position >= _action_end - 0.0001):
		_end_action()
	_after_clip(_pending)
	_pending = 0.0


func _after_clip(dt: float) -> void:
	if poser == null:
		return
	if _knock != null and _knock.active():
		combat_interrupt()
		if _knock.step(dt):
			got_up.emit()
		return
	if seat != null:
		combat_interrupt()
		if _seat_rots.size() != poser.index.size():
			_seat_rots.resize(poser.index.size())
		if seat.get_instance_id() != _seat_id or seat.version != _seat_version:
			seat.apply(poser)
			_seat_hips = poser.capture(_seat_rots)
			_seat_id = seat.get_instance_id()
			_seat_version = seat.version
		else:
			poser.restore(_seat_rots, _seat_hips)
		return
	var styled := gait_style != GaitStyle.RELAXED or injury > 0.05
	if swing_enabled and _swing_here and action == &"" and player.speed_scale > 0.0 and (clip == &"walk" or clip == &"run"):
		if styled:
			GaitSwing.apply_styled(poser, 1.0 if clip == &"walk" else 0.0, 1.0 if clip == &"run" else 0.0, _style, limp_amount())
		else:
			GaitSwing.apply(poser, 1.0 if clip == &"walk" else 0.0, 1.0 if clip == &"run" else 0.0)
	if styled and _swing_here and action == &"" and clip != &"run" and clip != &"sit":
		# An old person's (or a hurt one's) stoop, walking and standing.
		GaitSwing.stoop(poser, _style.stoop + 0.1 * injury, _style.head_down + 0.04 * injury)
	combat_after_clip(dt)


## How much this person's walk limps, 0..1, from `injury` (as `HumanFigure.limp_amount`).
func limp_amount() -> float:
	return clampf(inverse_lerp(HumanFigure.LIMP_FROM, HumanFigure.LIMP_FULL, injury), 0.0, 1.0)


## Sit with `pose` over the `sit` clip (plays it); null back to the clip alone.
func set_seat(pose: SeatPose) -> void:
	if pose != null and clip != &"sit":
		play(&"sit")
	seat = pose


## Knocked off the feet with `velocity` (m/s, scene space). See docs/handoff.md (knockdown API).
func play_fall(velocity: Vector3) -> void:
	if poser == null:
		return
	_end_action()
	if _knock == null:
		_knock = Knockdown.new(poser)
	_knock.use_getup_clip(_getup_clip())
	_knock.fall(global_basis.orthonormalized().inverse() * velocity)
	# Asks for the clips now, so the get-up can play the get-up clip (G-628).
	load_actions()


## The body touched the ground: crumple, then lie still.
func play_landed() -> void:
	if _knock != null:
		_knock.land()


## Stand up from lying (lands first if still falling); `got_up` when done.
func play_getup() -> void:
	if _knock != null:
		_knock.use_getup_clip(_getup_clip())
		_knock.get_up()


## Lying still at once, as a body (G-1011): for a dead person's figure drawn again after it was
## out of sight or handed over, so a body never stands up or walks off lying (`reset_body`).
func lie_now() -> void:
	if poser == null:
		return
	_end_action()
	if _knock == null:
		_knock = Knockdown.new(poser)
	_knock.lie_now(0.0)


## A pooled figure given to someone else (G-1011; the owner's report "police I kill sleep on the
## ground and move": a dead officer's view, still lying, was handed to the next officer, who then
## slid along lying down): no knockdown, no action clip, no blow, no hurt walk, fully opaque.
func reset_body() -> void:
	if _knock != null:
		_knock.reset()
	_end_action()
	cancel_strike()
	cancel_kick()
	injury = 0.0
	set_fade(1.0)


## How opaque the figure is, 1 solid .. 0 gone (G-1011: a body fades before it is taken away).
## Uses the meshes' own transparency, so nothing is drawn in the alpha pass while it is 1.
func set_fade(alpha: float) -> void:
	var t := clampf(1.0 - alpha, 0.0, 1.0)
	if is_equal_approx(t, _fade):
		return
	_fade = t
	if _model == null:
		return
	for n in _model.find_children("*", "MeshInstance3D", true, false):
		(n as GeometryInstance3D).transparency = t


## True while the figure lies as a body or is falling (tests).
func is_lying() -> bool:
	return _knock != null and (_knock.state == &"down" or _knock.state == &"falling")


## The get-up clip on this skeleton, or null (the knockdown's key poses draw the get-up).
func _getup_clip() -> Animation:
	return actions.clips["get_up"] if has_action(&"get_up") else null


## &"" upright, &"falling", &"down", &"rising".
func knockdown_state() -> StringName:
	return _knock.state if _knock != null else &""


## True when the next (or this) get-up plays the get-up clip rather than the key poses.
func gets_up_on_clip() -> bool:
	return _knock != null and _knock.has_getup_clip()


# ---- The fight's action clips (G-629; CombatFigure hooks) ----

## Retargets the fight's clips to this person on a worker thread (once per cast member, cached);
## the first blows and hits before they are ready are drawn by the poses. Fire and forget.
func load_actions() -> void:
	if actions != null or _actions_loading or player == null or poser == null or _model == null or _body_mesh == null or not is_inside_tree():
		return
	_actions_loading = true
	var library: AnimationLibrary = _fight_libraries.get(person_id)
	var result: Retarget.Result = null
	if library == null:
		var sk := poser.skeleton
		if fight_rig == null or fight_soles == null:
			fight_rig = RigData.from_skeleton(sk, _model)
			var meshes: Array[MeshInstance3D] = [_body_mesh]
			fight_soles = SoleSet.from_meshes(meshes, sk, fight_rig)
		var root_node := player.get_node(player.root_node)
		# The feet's support points (found on the worker) keep the soles down in clips that
		# stand in place.
		result = await ActionClips.retarget_on_supports(fight_rig, String(root_node.get_path_to(sk)), fight_soles, get_tree(), ActionClips.FIGHT)
		if result == null or player == null:
			_actions_loading = false
			return
		library = _fight_libraries.get(person_id)
		if library == null:
			library = _stand_on_idle(result, player.get_animation(&"idle") if player.has_animation(&"idle") else null)
			_fight_libraries[person_id] = library
	_actions_loading = false
	if not player.has_animation_library(ACTIONS_LIBRARY):
		player.add_animation_library(ACTIONS_LIBRARY, library)
	# This person's own clips (the retarget's result is shared through ActionClips' cache).
	var mine := Retarget.Result.new()
	for n: StringName in library.get_animation_list():
		mine.clips[String(n)] = library.get_animation(n)
	actions = mine


## The fight clips with their hips and legs replaced by `idle`'s first frame (G-632): the clips
## stand in a wide fighting stance, which slid the feet 0.2-0.3 m out and back on every blow.
static func _stand_on_idle(clips: Retarget.Result, idle: Animation) -> AnimationLibrary:
	var library := AnimationLibrary.new()
	for n: String in clips.clips:
		var anim: Animation = clips.clips[n]
		if idle != null and ActionClips.OVER_LEGS.has(n):
			anim = anim.duplicate() as Animation
			for t in range(anim.get_track_count() - 1, -1, -1):
				if ActionClips.is_leg_bone(BoneNames.plain(anim.track_get_path(t).get_concatenated_subnames())):
					anim.remove_track(t)
			for t in idle.get_track_count():
				var kind := idle.track_get_type(t)
				var path := idle.track_get_path(t)
				if not ActionClips.is_leg_bone(BoneNames.plain(path.get_concatenated_subnames())):
					continue
				if kind != Animation.TYPE_POSITION_3D and kind != Animation.TYPE_ROTATION_3D and kind != Animation.TYPE_SCALE_3D:
					continue
				var k := anim.add_track(kind)
				anim.track_set_path(k, path)
				if kind == Animation.TYPE_POSITION_3D:
					anim.position_track_insert_key(k, 0.0, idle.position_track_interpolate(t, 0.0))
				elif kind == Animation.TYPE_ROTATION_3D:
					anim.rotation_track_insert_key(k, 0.0, idle.rotation_track_interpolate(t, 0.0))
				else:
					anim.scale_track_insert_key(k, 0.0, idle.scale_track_interpolate(t, 0.0))
		library.add_animation(n, anim)
	return library


## True once action clip `name` can play on this person.
func has_action(name: StringName) -> bool:
	return actions != null and actions.clips.has(String(name))


## The speed above which this person runs rather than walks, m/s: a short person's walk clip covers
## less ground, so they break into a run sooner.
func run_from() -> float:
	return minf(WALK_TOP_SPEED, walk_clip_speed * WALK_TOP_RATE)


## Walking or running: blows and hits are posed over the gait (the clips stand still, G-632).
func is_moving() -> bool:
	return (clip == &"walk" or clip == &"run") and _gait_scale > 0.0


func _play_action(name: StringName, start: float, rate: float) -> bool:
	if not has_action(name) or (_knock != null and _knock.active()) or seat != null or is_moving():
		return false
	var anim := "%s/%s" % [ACTIONS_LIBRARY, name]
	player.play(anim, ACTION_FADE)
	player.seek(start, true)
	player.speed_scale = maxf(0.05, rate)
	action = name
	_action_end = actions.clips[String(name)].length
	return true


## The action clip is over: back to the gait clip, at its pace.
func _end_action() -> void:
	if action == &"":
		return
	action = &""
	player.speed_scale = _gait_scale
	if player.has_animation(clip):
		player.play(clip, ACTION_FADE)
	else:
		player.stop()


func _start_strike_clip(kind: StringName, side: int, windup: float, _recover: float) -> bool:
	var name := ActionClips.strike_clip(kind, side)
	if name == &"" or actions == null or not has_action(name):
		load_actions()
		_end_strike_clip()
		return false
	var timing := ActionClips.strike_timing(name, windup)
	return _play_action(name, timing.x, timing.y)


func _end_strike_clip() -> void:
	if ActionClips.STRIKES.has(action) or ActionClips.MIXAMO_STRIKES.has(action):
		_end_action()


## A street fighter's kick on the combat file's clip (G-954), its contact on the rules' wind-up.
func _start_kick_clip(kind: StringName, windup: float, _recover: float) -> bool:
	var name := ActionClips.kick_clip(kind)
	if name == &"" or not has_action(name):
		load_actions()
		return false
	var timing := ActionClips.strike_timing(name, windup)
	return _play_action(name, timing.x, timing.y)


func _end_kick_clip() -> void:
	if ActionClips.MIXAMO_KICK_FEET.has(action):
		_end_action()


## A hit reaction by band (G-954): a flinch, a stagger or a big hit (`ActionClips.reaction`).
func _flinch_clip(strength: float) -> bool:
	if is_striking() or is_kicking():
		return false
	if actions == null:
		load_actions()
		return false
	var pick := ActionClips.reaction(strength, _hits, has_action)
	var name: StringName = pick[0]
	if name == &"" or not _play_action(name, 0.0, float(pick[1])):
		return false
	_hits += 1
	return true
