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
static var lod_distance: float = LOD_DISTANCE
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
## Dressed in a saree, a veshti or a lungi: shorter steps. Set before `gait_style`.
var long_skirt: bool = false
## The shortest walking step against the walk clip's own, the style's shorter steps included
## (`_rate_for`): shorter, the planted foot no longer keeps up and the rate drops instead.
## `PeoplePool` sets WOMAN_WALK_SHORTEST for the women's walk (`LocomotionClips.walk_of`).
var walk_shortest: float = HumanFigure.STRIDE_SHORTEST
## Measured 13 Dec 2026 (homemaker and elderly-woman on the women's walk, 0.7-0.85 m/s): at 0.85 of
## the recorded step the planted foot kept 16-25 % of the pace (75-84 % slide), at 0.96 it kept it
## (1-2 %); a long skirt's 0.8 on top sent it backwards. The men's walk kept it at 0.8 (2-3 %).
const WOMAN_WALK_SHORTEST := 0.96
## How this person walks (G-962: relaxed, brisk, slow, elderly, hurried; `PeoplePool.take` sets it
## from the cast entry) and how hurt they are (0..1, G-963: a stoop, and a limp from 0.35).
var gait_style: StringName = GaitStyle.RELAXED:
	set(value):
		gait_style = value
		_style = GaitStyle.in_long_skirt(value) if long_skirt else GaitStyle.profile(value)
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
## The motion-capture gaits on this person (G-1370; null: the person's own clips) and their library.
var gaits: Retarget.Result = null
const GAITS_LIBRARY := &"mx"
## The run's speed at speed_scale 1, m/s (RUN_CLIP_SPEED, or the motion-capture run's measured one).
var run_clip_speed: float = RUN_CLIP_SPEED
## The walk's top rate before the run (`run_from`): the motion-capture walks step at about 100 to 116 a
## minute at their own pace, and a quicker walker lengthens the stride first (`_rate_for`), so 1.45
## times it is a brisk 140 at most.
var walk_top_rate: float = WALK_TOP_RATE
const MOCAP_WALK_TOP_RATE := 1.45
## Under this share of the gait's own pace a street person takes shorter steps (down to
## SHORTEST_STEP of the recorded stride) rather than a slow-motion one (measured 7 Dec 2026: at
## 0.8 m/s the planted foot within 12 % of the body on six cast members).
const SHORT_STEPS_BELOW := 0.75
const SHORTEST_STEP := 0.6
var _last_speed: float = 0.0
## The stride against the clip's own (below 1: shorter steps at a slow pace; `_rate_for`).
var _stride_k: float = 1.0
## One gait library per cast member, shared by every view of them.
static var _gait_libraries: Dictionary[String, AnimationLibrary] = {}
static var _gait_results: Dictionary[String, Retarget.Result] = {}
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
## The vehicle moves on this person (G-1460: dragged out of the driver's seat in a carjack, the owner's
## motion-capture `car_pulled_r`/`_l`), retargeted the first time a carjack may need them
## (`load_moves`), one library per cast member. `move`: the one posed now (&"" none), on the
## caller's clock (`pose_move_at`); the gait clip, the seat pose and the swing wait meanwhile.
const MOVES_LIBRARY := &"mv"
static var _move_libraries: Dictionary[String, AnimationLibrary] = {}
var move: StringName = &""
var _moves_loading: bool = false
## The pose on screen when the move began, blended out over `_move_blend_len` game seconds.
var _move_from: Array[Quaternion] = []
var _move_from_hips: Vector3 = Vector3.ZERO
var _move_blend_len: float = 0.0
var _move_blend_t: float = 0.0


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
		_gait_scale = _rate_for(speed, next)
		_last_speed = speed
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
	var anim := gait_anim(next)
	if player.has_animation(anim):
		player.play(anim, 0.0 if first else GAIT_BLEND)
		if phase > 0.0:
			player.seek(fposmod(phase, maxf(0.1, player.current_animation_length)), true)


## The stride's length against the recorded clip's now (below 1: shorter steps; tests).
func stride_length() -> float:
	return _stride_k


## The rate of gait `n` (&"walk" or &"run") at `speed` m/s. On the motion-capture gaits a pace well
## under the clip's own takes shorter steps (`_stride_k`, drawn by `GaitSwing.lengthen_stride` while
## the swing runs) rather than a slow-motion stride (G-1370). A gait style's shorter stride comes on
## top of that (G-1910): worked out together, a slow pace gave every style the same cadence.
func _rate_for(speed: float, n: StringName) -> float:
	_stride_k = 1.0
	if speed <= 0.05:
		return 0.0
	var ratio := speed / maxf(0.05, walk_clip_speed if n == &"walk" else run_clip_speed)
	if gaits != null and swing_enabled and _swing_here and n == &"walk":
		# At the cadence people walk this fast (as the player, `HumanFigure._match`); a long skirt's
		# shorter steps come on top (`GaitStyle.in_long_skirt`).
		var own_cadence := 120.0 / maxf(0.1, (gaits.clips["walk"] as Animation).length)
		# No shorter than HumanFigure.STRIDE_SHORTEST: `GaitSwing.lengthen_stride` turns only the thighs,
		# and much shorter the planted foot no longer kept up (13 Dec 2026: at 0.78 of the recorded stride a
		# 1.1 m/s walker's planted foot went back at 0.43 m/s, 61 % slide); slower than that the cadence drops.
		# The least counts the style's own shorter steps too (`GaitStyle`: a long skirt's 0.8; both turn
		# the thighs alone), and the women's walk takes less (`walk_shortest`).
		var styled_stride := maxf(0.1, _style.stride)
		var longest := (1.0 if long_skirt else HumanFigure.STRIDE_LONGEST) * styled_stride
		var total := maxf(minf(ratio * own_cadence / HumanFigure.natural_cadence(speed) * styled_stride, longest), walk_shortest)
		_stride_k = total / styled_stride
	elif gaits != null and swing_enabled and _swing_here and n == &"run" and gaits.clips.has("run"):
		# At the cadence people run this fast (`HumanFigure.run_cadence`): fleeing at 3.2 m/s took the
		# recorded 1.4 m steps at 135 a minute, a slow-motion run.
		var run_cadence := 120.0 / maxf(0.1, (gaits.clips["run"] as Animation).length)
		_stride_k = clampf(ratio * run_cadence / HumanFigure.run_cadence(speed), SHORTEST_STEP, HumanFigure.STRIDE_LONGEST)
		if long_skirt:
			# Short quick steps in a saree or a veshti (`HumanFigure.SKIRT_RUN_STEP`); faster than
			# SKIRT_RUN_TOP_SPEED the feet slip rather than scurry.
			_stride_k = minf(_stride_k, HumanFigure.skirt_run_stride(run_clip_speed * (gaits.clips["run"] as Animation).length * 0.5))
			return clampf(minf(ratio / _stride_k, HumanFigure.SKIRT_RUN_CADENCE / run_cadence), 0.35, 1.8)
	elif gaits != null and swing_enabled and _swing_here and ratio < SHORT_STEPS_BELOW:
		_stride_k = maxf(SHORTEST_STEP, ratio / SHORT_STEPS_BELOW)
	var styled := _style.stride if n == &"walk" else 1.0
	return clampf(ratio / (_stride_k * styled), 0.35, 1.8)


## The animation that draws gait `n` on this person: the motion-capture gait once loaded (G-1370,
## `use_gaits`), else the person's own clip.
func gait_anim(n: StringName) -> StringName:
	if gaits != null and (gaits.clips.has(String(n)) or (n == &"talk" and player.has_animation(&"%s/talk" % GAITS_LIBRARY))):
		return StringName("%s/%s" % [GAITS_LIBRARY, n])
	return n


## The motion-capture idle, walk and run retargeted to this person (G-1370; `PeoplePool` shares one
## result per cast member): played from now on, at the rates their measured ground speeds give.
## The clip under way crossfades to its new version.
func use_gaits(res: Retarget.Result) -> void:
	if res == null or player == null or gaits == res:
		return
	var library: AnimationLibrary = _gait_libraries.get(person_id)
	if library == null or _gait_results.get(person_id) != res:
		library = AnimationLibrary.new()
		for n: String in res.clips:
			library.add_animation(n, res.clips[n])
		# Their own talk, the arms held out of their body as the gaits' are.
		var room := ArmRoom.degrees(ArmRoom.of(_model.scene_file_path), "talk") if _model != null else Vector2.ZERO
		if room != Vector2.ZERO and fight_rig != null and player.has_animation(&"talk"):
			var talk := player.get_animation(&"talk").duplicate() as Animation
			ArmRoom.widen(talk, fight_rig, room)
			library.add_animation(&"talk", talk)
		_gait_libraries[person_id] = library
		_gait_results[person_id] = res
	if player.has_animation_library(GAITS_LIBRARY):
		player.remove_animation_library(GAITS_LIBRARY)
	player.add_animation_library(GAITS_LIBRARY, library)
	gaits = res
	if res.speeds.has("walk"):
		walk_clip_speed = res.speeds["walk"]
	if res.speeds.has("run"):
		run_clip_speed = res.speeds["run"]
	walk_top_rate = MOCAP_WALK_TOP_RATE
	if action == &"" and clip != &"" and player.has_animation(gait_anim(clip)):
		var at := player.current_animation_position
		player.play(gait_anim(clip), GAIT_BLEND)
		player.seek(fposmod(at, maxf(0.1, player.current_animation_length)), true)
		if clip == &"walk" or clip == &"run":
			_gait_scale = _rate_for(_last_speed, clip)
			player.speed_scale = _gait_scale


## Accumulate time on catch-up physics ticks without evaluating AnimationPlayer/skeleton poses.
func defer_advance(dt: float) -> void:
	if player == null:
		return
	_pending = fmod(_pending + dt, 4.0)


## Advance the clip by `dt` (called every frame by the owner); `distance` to the camera decides
## whether this frame's update can be skipped.
func advance(dt: float, distance: float, in_view: bool = true) -> void:
	if player == null:
		return
	_far = distance > lod_distance
	var shadow := distance < shadow_near and in_view
	if shadow != _shadow and _body_mesh != null:
		_shadow = shadow
		_body_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pending += dt
	if move != &"":
		# A vehicle move is posed by its caller each step (`pose_move_at`); nothing else on top.
		_pending = 0.0
		return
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
		# The guard loops while it is up (a reaction or the block clip ends back in it).
		_back_to_guard()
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
	var styled := gait_style != GaitStyle.RELAXED or long_skirt or injury > 0.05
	if swing_enabled and _swing_here and action == &"" and player.speed_scale > 0.0 and (clip == &"walk" or clip == &"run"):
		var w := 1.0 if clip == &"walk" else 0.0
		var r := 1.0 if clip == &"run" else 0.0
		if gaits != null:
			# The motion-capture gaits swing the arms and lean by themselves (G-1370).
			if absf(_stride_k - 1.0) > 0.001:
				GaitSwing.lengthen_stride(poser, _stride_k)
			if styled:
				GaitSwing.apply_styled_over_clip(poser, w, r, _style, limp_amount())
			else:
				GaitSwing.apply_over_clip(poser, w, r)
		elif styled:
			GaitSwing.apply_styled(poser, w, r, _style, limp_amount())
		else:
			GaitSwing.apply(poser, w, r)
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
## `fatal`: they will not get up; killed from behind they go down on their face (G-1381).
func play_fall(velocity: Vector3, fatal: bool = false) -> void:
	if poser == null:
		return
	_end_action()
	if _knock == null:
		_knock = Knockdown.new(poser)
	_knock.use_getup_clip(_getup_clip())
	var local := global_basis.orthonormalized().inverse() * velocity
	var face_first := fatal and Knockdown.falls_forward(local) and has_action(&"death_forward")
	var clip := "death_forward" if face_first else "death_back"
	_knock.use_fall_clip(actions.clips[clip] if has_action(StringName(clip)) else null)
	_knock.fall(local, face_first)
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
	cancel_move()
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
			library = _stand_on_idle(result, player.get_animation(gait_anim(&"idle")) if player.has_animation(gait_anim(&"idle")) else null)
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


# ---- Vehicle moves (G-1460): pulled out of the seat ----

## Retargets the carjack clips (`MoveClips.PULLED`) to this person on a worker thread (once per
## cast member, shared); a pull before they are ready falls back to the timed beat. Fire and forget.
func load_moves() -> void:
	if _moves_loading or player == null or poser == null or _model == null or _body_mesh == null or not is_inside_tree():
		return
	if player.has_animation_library(MOVES_LIBRARY) or not MoveClips.available():
		return
	_moves_loading = true
	var library: AnimationLibrary = _move_libraries.get(person_id)
	if library == null:
		var sk := poser.skeleton
		if fight_rig == null or fight_soles == null:
			fight_rig = RigData.from_skeleton(sk, _model)
			var meshes: Array[MeshInstance3D] = [_body_mesh]
			fight_soles = SoleSet.from_meshes(meshes, sk, fight_rig)
		var root_node := player.get_node(player.root_node)
		var result := await MoveClips.retarget_on_supports(fight_rig, String(root_node.get_path_to(sk)), fight_soles, get_tree(), MoveClips.PULLED)
		if result == null or player == null:
			_moves_loading = false
			return
		library = _move_libraries.get(person_id)
		if library == null:
			library = AnimationLibrary.new()
			for n: String in result.clips:
				library.add_animation(n, result.clips[n])
			_move_libraries[person_id] = library
	_moves_loading = false
	if not player.has_animation_library(MOVES_LIBRARY):
		player.add_animation_library(MOVES_LIBRARY, library)


## True once vehicle move `name` can play on this person.
func has_move(name: StringName) -> bool:
	return player != null and player.has_animation("%s/%s" % [MOVES_LIBRARY, name])


## Poses vehicle move `name` at `t` seconds of its clip with the middle of the hip joints at
## `hips` (this figure's frame: the clip's rotations, the caller's path), `ground_y` the ground in
## this frame: joints are kept JOINT_CLEARANCE off it once `on_ground` (lying). The first call
## starts the move: it ends any action, the seat pose and a knockdown, and the pose on screen fades
## into the clip over `blend_in` seconds of `dt`. False without the clip (nothing changes then).
func pose_move_at(name: StringName, t: float, hips: Vector3, ground_y: float, on_ground: bool, dt: float, blend_in: float = 0.0) -> bool:
	if poser == null or not has_move(name):
		return false
	if move != name:
		if blend_in > 0.0:
			if _move_from.size() != poser.index.size():
				_move_from.resize(poser.index.size())
			_move_from_hips = poser.capture(_move_from)
		_end_action()
		cancel_strike()
		cancel_kick()
		if _knock != null:
			_knock.reset()
		seat = null
		move = name
		_move_blend_len = blend_in
		_move_blend_t = 0.0
		player.speed_scale = 0.0
		player.play("%s/%s" % [MOVES_LIBRARY, name], 0.0)
	else:
		_move_blend_t += maxf(0.0, dt)
	player.seek(clampf(t, 0.0, player.current_animation_length), true)
	poser.place_hips(hips)
	if _move_blend_len > 0.0 and _move_blend_t < _move_blend_len:
		var to: Array[Quaternion] = []
		to.resize(poser.index.size())
		var to_hips := poser.capture(to)
		poser.blend(_move_from, _move_from_hips, to, to_hips, smoothstep(0.0, 1.0, _move_blend_t / _move_blend_len))
		poser.place_hips(hips)
	if on_ground:
		var low := poser.lowest_joint() - ground_y
		if low < PullOut.JOINT_CLEARANCE:
			poser.place_hips(hips + Vector3(0.0, PullOut.JOINT_CLEARANCE - low, 0.0))
	return true


## Ends the vehicle move with the person lying where the clip left him: the figure's node moves under
## the hips onto the ground (`ground_y` in this frame), the pose on screen stays, and the knockdown
## holds it until `play_getup()` (its get-up starts from this pose).
func lie_after_move(ground_y: float) -> void:
	if move == &"" or poser == null:
		return
	var rots: Array[Quaternion] = []
	rots.resize(poser.index.size())
	var bone_hips := poser.capture(rots)
	var mid_fig := (poser.at(PoseRig.UPLEG[0]) + poser.at(PoseRig.UPLEG[1])) * 0.5
	var mid_world := global_transform * mid_fig
	var under := global_transform * Vector3(mid_fig.x, ground_y, mid_fig.z)
	move = &""
	player.speed_scale = 1.0
	clip = &"idle"
	if player.has_animation(gait_anim(&"idle")):
		player.play(gait_anim(&"idle"), 0.0)
	global_position = under
	poser.restore(rots, bone_hips)
	poser.place_hips(global_transform.affine_inverse() * mid_world)
	if _knock == null:
		_knock = Knockdown.new(poser)
	_knock.use_getup_clip(_getup_clip())
	_knock.hold_posed()
	load_actions()


## Drops a vehicle move at once (the clip's gait again from the next update).
func cancel_move() -> void:
	if move == &"":
		return
	move = &""
	if player != null:
		player.speed_scale = _gait_scale
		if player.has_animation(gait_anim(clip)):
			player.play(gait_anim(clip), 0.0)


## Steps a minute a long skirt's quickest walk stays under the brisk top (counted from the feet it read 140.4).
const RUN_FROM_MARGIN := 4.0


## The speed above which this person runs rather than walks, m/s: a short person's walk clip covers
## less ground, so they break into a run sooner.
func run_from() -> float:
	var top := minf(WALK_TOP_SPEED, walk_clip_speed * walk_top_rate)
	if long_skirt and gaits != null and gaits.clips.has("walk"):
		# In a long skirt the steps are shorter (`GaitStyle.in_long_skirt`): the run takes over where the walk
		# reaches a brisk cadence (`HumanFigure.MATCH_TOP_CADENCE`), sooner (the hurrying walk was 149 steps a
		# minute, 13 Dec 2026).
		var own_cadence := 120.0 / maxf(0.1, (gaits.clips["walk"] as Animation).length)
		top = minf(top, walk_clip_speed * maxf(_style.stride, walk_shortest) * (HumanFigure.MATCH_TOP_CADENCE["walk"] - RUN_FROM_MARGIN) / own_cadence)
	return top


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
	if player.has_animation(gait_anim(clip)):
		player.play(gait_anim(clip), ACTION_FADE)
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
		_back_to_guard()


## While a fight's guard is up (`set_blocking`), the guard clip again after any other action clip.
func _back_to_guard() -> void:
	if _blocking and action == &"" and has_action(&"guard"):
		_play_action(&"guard", 0.0, 1.0)


## The guard (the combat file's guard loop, G-954 clips): a fighter squared up or blocking.
func _set_block_clip(on: bool) -> bool:
	if on:
		if has_action(&"guard") and not is_striking() and not is_kicking():
			return _play_action(&"guard", 0.0, 1.0)
		load_actions()
		return false
	if action == &"guard" or action == &"block":
		_end_action()
	return false


## A blow taken on the guard: the combat file's block, then the guard again.
func _play_parry_clip() -> void:
	if has_action(&"block"):
		_play_action(&"block", 0.14, 1.85)


## A slip to the side on the combat file's dodge clips.
func _start_dodge_clip(side: float, _back: bool) -> bool:
	var name := &"dodge_left" if side < 0.0 else &"dodge_right"
	if not has_action(name):
		load_actions()
		return false
	return _play_action(name, 0.05, 1.7)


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
		_back_to_guard()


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
