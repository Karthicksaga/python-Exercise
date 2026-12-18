class_name HumanFigure
extends CombatFigure
## A walking, running person drawn from a MakeHuman (MPFB) model with the retargeted CC0
## locomotion clips; port of the Three.js `HumanFigure` for the player (decisions G-61, G-62).
## The node sits at the figure's feet, facing -Z like every Node3D (the model is turned round).
##
##     var figure := HumanFigure.new()
##     add_child(figure)
##     var error := await figure.load_model(PeopleManifest.DEFAULT_PLAYER, 1.75)
##     figure.advance(delta, speed, grounded)   # every physics step
##
## Each step, after the clips: the upper arms are brought in towards the body (the clips hold
## them 13-16° out, which looks wrong on MakeHuman shoulders), then the hips are moved so the
## lowest sole vertex is exactly on the ground: each clip is planted when retargeted, but a
## blend of two (starting, stopping) is not, and a sole sank up to 8.5 cm in the Three.js blends.

signal model_loaded
## The person is back on their feet after `play_getup()` (the clips have taken over).
signal got_up
## The car clips (G-1370) can play on this figure now (`has_action(&"car_enter_r")`).
signal vehicle_moves_ready

## Gait clip speeds at a playback rate of 1 (m/s), and where the run takes over. The CC0 walk
## (G-100) covers about 1.09 m/s at the player's size with planted feet (`clipSpeedsMps` in
## people.json, scaled to 1.75 m): 1.1 keeps the feet from sliding and gives ~131 steps a minute
## at 1.6 m/s (the Mixamo walk was 1.5). The run keeps the Three.js value: its natural ~1.95 m/s
## would need a frantic rate at 6.2 m/s, so it plays for a believable cadence (~174 steps a
## minute) and the feet slide, as before (decision G-105). G-264 quickened the run's cadence
## (4.6 → 4.2: about 186 steps a minute at 6.2 m/s) and blends walk into run by speed between
## RUN_BLEND_FROM and RUN_BLEND_TO, both clips on one normalised stride cycle so their feet stay
## in step through the blend.
const WALK_CLIP_SPEED := 1.1
const RUN_CLIP_SPEED := 4.2
## G-625/G-626: three gaits on one stride cycle: the formal walk up to about 2 m/s, the jog
## (`run`) to about 5, the sprint above. Walk ↔ jog blends between RUN_BLEND_FROM and
## RUN_BLEND_TO, jog ↔ sprint between SPRINT_BLEND_FROM and SPRINT_BLEND_TO (the Movement Lab's
## thresholds). The walk plays at the rate that keeps its feet planted, limited to WALK_RATE_MIN
## …WALK_RATE_MAX; the jog and the sprint play at a human cadence for the speed (steps a minute,
## `cadence`), so their feet slide at speed rather than scurry (G-105).
const RUN_BLEND_FROM := 2.0
const RUN_BLEND_TO := 2.8
## The sprint is fully on just under the player's run (`PlayerController.RUN_SPEED`, 5 m/s since 13 Dec
## 2026; it was 4.8-5.6 for 6.2).
const SPRINT_BLEND_FROM := 4.2
const SPRINT_BLEND_TO := 4.8
const WALK_RATE_MIN := 0.75
const WALK_RATE_MAX := 1.45
## Steps a minute of the jog from JOG_CADENCE_SPEEDS.x to .y m/s, and of the sprint.
const JOG_CADENCE := Vector2(150.0, 170.0)
const JOG_CADENCE_SPEEDS := Vector2(2.8, 5.0)
const SPRINT_CADENCE := Vector2(170.0, 192.0)
const SPRINT_CADENCE_SPEEDS := Vector2(5.6, 7.5)
## A gentle runner (sarees, G-627) jogs at every speed: the sprint opened the saree at the waist
## in the Movement Lab. The jog's cadence then rises to this at the top speed.
const GENTLE_TOP_CADENCE := 178.0
## Where the run is the larger part of the blend (the reported `gait` switches here).
const RUN_FROM := 2.4
const IDLE_BELOW := 0.25
## Gait blend time (standing ↔ moving), seconds; how fast the walk/run share follows speed, 1/s.
const BLEND_TIME := 0.22
const RUN_SHARE_RATE := 6.0
## Seconds to get up (`play_getup`), as the crash throw's own get-up.
const GETUP_TIME := Knockdown.GETUP_TIME
## Degrees each upper arm is brought in at full weight of each gait, and the least it stays out.
const ARM_SETTLE := {"idle": 3.5, "walk": 3.0, "run": 6.0, "sprint": 6.0}
const ARM_MIN_OUT := 7.5
const GAITS: PackedStringArray = ["idle", "walk", "run", "sprint"]
## Action clips (G-626): fade in and out, seconds; airborne this long before the jump's air pose.
const ACTION_FADE := 0.08
const AIR_POSE_AFTER := 0.12
## A landing after at least this long in the air plays the landing clip.
const LAND_AFTER := 0.3
## The jump: where in its clip the take-off push starts (share) and how fast it plays; the landing
## clip from its touch-down (share), how much of it and how fast (the rest stands up slowly).
const JUMP_TAKEOFF := 0.55
const JUMP_TAKEOFF_RATE := 1.4
const JUMP_LAND_FROM := 0.0
const JUMP_LAND_SHARE := 0.5
const JUMP_LAND_RATE := 1.3
## The landing clip at this weight over the gait: the clip's own crouch is nearly a squat (G-632).
const JUMP_LAND_WEIGHT := 0.45
## The motion-capture jump (G-1370; `MoveClips`): its landing (touch-down, the absorbing squat and
## standing up, 0.8 s) plays whole and a little quicker, at a weight that keeps the squat a knee
## bend over the gait (the clip's own squat drops the hips by about 30 %).
## The recorded idle (a calm 1.3 s of breathing played forwards and back) at half speed: one breath in
## about 5 s, as people stand, and the chest and arms drift under 2 cm in the 0.7 s a blow takes, so
## its arms come back to where they hung (G-1372; at full speed the hands moved 2.7-3 cm).
const MOCAP_IDLE_RATE := 0.5
const MOCAP_LAND_SHARE := 1.0
## Its take-off clip is only the last of the crouch and the push (0.4 s): most of it plays.
const MOCAP_TAKEOFF := 0.3
const MOCAP_TAKEOFF_RATE := 1.3
const MOCAP_LAND_RATE := 1.4
const MOCAP_LAND_WEIGHT := 0.6
## Fade of the upper-body layer, seconds.
const UPPER_FADE := 0.2
## Bones the upper-body action layer (the phone) moves; the legs keep walking.
const UPPER_BODY: PackedStringArray = ["Spine", "Spine1", "Spine2", "Neck", "Head", "LeftShoulder", "LeftArm", "LeftForeArm", "LeftHand", "RightShoulder", "RightArm", "RightForeArm", "RightHand"]
## The action layers: "blow" (blows and hit reactions, `ActionClips.OVER_LEGS`) moves every bone
## but the hips and legs, so the feet stay where the gait puts them, standing or walking (G-632:
## the clips' wide fighting stance slid the feet 0.2-0.3 m out and back); "act" (the jump) moves
## the whole body.
const ACTION_LAYERS: PackedStringArray = ["blow", "act"]
## Where a cast model's far mesh (`Body_LOD1`) takes over from `Body`, metres (as `PersonView`).
const LOD_DISTANCE := 30.0

## The model instance (turned to face -Z, scaled to its height).
var model: Node3D = null
var skeleton: Skeleton3D = null
var rig: RigData = null
var tree: AnimationTree = null
## The jump's clips are the motion-capture ones (G-1370), not the CC0 ones.
var mocap_jump: bool = false
## Radians the whole body is turned about the hips after the clips (+ left; 0 normally): getting
## into a car the node faces the seat while the clip still faces the door (G-1370).
var body_turn: float = 0.0
## The action's clock is the caller's (`pose_action_at`).
var _action_held: bool = false
## The scale the model is drawn at (manifest height over its own height).
var model_scale: float = 1.0
## Keep the soles on the ground every step (the player); false: only during blends.
var plants_feet: bool = true
## Current weight of each gait (sum 1).
var weights: Dictionary[String, float] = {"idle": 1.0, "walk": 0.0, "run": 0.0, "sprint": 0.0}
## Jog at every running speed instead of sprinting (saree outfits, G-627).
var gentle_run: bool = false
## Dressed in a saree, a veshti or a lungi (set by `load_model`): walks with shorter steps.
var _short_steps: bool = false
## Retarget and play the action clips (blows, hits, the jump, carry; the player). Set false
## before `load_model` for figures that never act (fare passengers, G-634): no retarget, no
## action layers.
var wants_actions: bool = true
## Steps a minute the gaits played at on the last step (0 standing; tests).
var steps_per_minute: float = 0.0
## The retargeted action clips (null until loaded, or for a model without them).
var actions: Retarget.Result = null
## The full-body action playing (&"" none), its clip time, rate and end, and its weight.
var action: StringName = &""
var action_time: float = 0.0
var action_weight: float = 0.0
var _action_rate: float = 1.0
var _action_end: float = 0.0
var _action_loop: bool = false
var _action_fading: bool = false
var _action_next: StringName = &""
## Each action layer's weight and the clip time it holds (a layer fading out keeps its pose).
var _layer_weight: Dictionary[String, float] = {"blow": 0.0, "act": 0.0}
var _layer_time: Dictionary[String, float] = {"blow": 0.0, "act": 0.0}
## The upper-body layer (&"phone" or &""), its clip time and weight.
var upper: StringName = &""
var _upper_time: float = 0.0
## Strides a second the legs took on the last step (0 standing): the carry clip keeps in step.
var _strides: float = 0.0
var _upper_weight: float = 0.0
var _air_time: float = 0.0
var _sprint_share: float = 0.0
var _hits: int = 0
var gait: String = "idle"
## The retargeted clips and run-time sole candidates this figure plays.
var baked: Retarget.Result = null
## The last step's correction of the hips, metres (diagnostics and tests).
var last_plant: float = 0.0
var _from: Dictionary[String, float] = {}
var _fade: float = 0.0
var _soles: SoleSet = null
var _candidates: SoleSet = null
var _all_feet: SoleSet = null
var _rest_low: float = 0.0
var _hips: int = -1
var _arms: Dictionary[String, PackedInt32Array] = {}
## Natural arm swing, torso turn, head nod and run lean on top of the gait clips (G-263).
var swing_enabled: bool = true
## Cornering roll fed by `PlayerController` when turning at speed (radians).
var turn_bank: float = 0.0
## Subtle landing compression spring displacement (metres downward into knees/spine).
var _land_dip: float = 0.0
var _land_dip_vel: float = 0.0
## The leg split the swing used on the last step, radians (tests).
var last_split: float = 0.0
## Sitting: the seat (null standing) and how far down, 0 standing to 1 seated (G-261).
var seat: SeatPose = null
var seat_amount: float = 0.0
var _knock: Knockdown = null
var _run_share: float = 0.0
var _cycle_offset: float = 0.0
var _seat_cache: Array[Quaternion] = []
var _pose_buf: Array[Transform3D] = []
var _seat_cache_hips: Vector3 = Vector3.ZERO
var _seat_cache_id: int = 0
var _seat_cache_version: int = -1
var _stand: Array[Quaternion] = []

# ---- Postures over the gaits (G-960…G-964) ----
## Idle variants (look round, weight shift, stretch, the phone) while standing still: on for the
## player; `idle_variants.variant` says which plays.
var idle_variants_enabled: bool = true
var idle_variants: IdleVariants = IdleVariants.new(7)
## Crouching: wanted (0 or 1, set by the controller) and shown (eased).
var crouch_target: float = 0.0
var crouch: float = 0.0
## How hurt or tired the person is, 0..1 (CombatWiring sets the player's from health): a stoop and
## hard breathing standing, a limp walking from LIMP_FROM.
var injury: float = 0.0
## Strafing (G-961): the direction of travel relative to the way the body faces, radians (+ left),
## and how much the body is strafing (0 walking where it faces, 1 facing a target): set by the
## controller each step.
var travel_angle: float = 0.0
var strafe_target: float = 0.0
var strafe: float = 0.0
## Walking backwards: the gaits play in reverse (AnimationNodeTimeScale takes a negative scale).
var backwards: bool = false
## Setting off and stopping: seconds since, and how fast the stop was (m/s).
var _start_t: float = START_TIME
var _stop_t: float = STOP_TIME
var _stop_speed: float = 0.0
var _last_speed: float = 0.0
## Turning on the spot: how far the legs trail the body's turn (radians) and the shuffle's phase.
var turn_lag: float = 0.0
var _shuffle: float = 0.0
var _last_yaw: float = NAN
var _idle_phone: bool = false
var _shift_side: float = 1.0
var _posture: BodyPosture = BodyPosture.new()
var _clock: float = 0.0
## Time constants of the postures (game-design estimates judged by eye).
const START_TIME := 0.35
const STOP_TIME := 0.6
const CROUCH_RATE := 4.0
const STRAFE_RATE := 5.0
## Injury from which the walk limps (full limp at LIMP_FULL).
const LIMP_FROM := 0.35
const LIMP_FULL := 0.85
## The legs trail a turn on the spot by at most this (radians), catching up at this rate (rad/s).
const TURN_LAG_MAX := 0.7
const TURN_CATCH_UP := 2.6
## Strafing: the hips turn towards the travel by this share, at most STRAFE_HIPS_MAX radians.
const STRAFE_HIPS_SHARE := 0.75
const STRAFE_HIPS_MAX := 1.15
## Beyond this angle from the facing (radians) the person walks backwards.
const BACKWARDS_FROM := 1.95


func is_ready() -> bool:
	return tree != null


## Loads a model (a glTF scene with a Skeleton3D and skinned meshes), drawn `height` metres
## tall (0: as modelled), and retargets the clips to it. Returns "" or what went wrong.
func load_model(path: String, height: float = 0.0) -> String:
	if not ResourceLoader.exists(path):
		return "No model at %s." % path
	# Through the throttle (G-1153).
	if ThreadedLoads.request(path) != OK:
		return "Could not start loading %s." % path
	while ThreadedLoads.status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		await get_tree().process_frame
	var scene := ThreadedLoads.take(path) as PackedScene
	if scene == null:
		return "Could not load %s." % path
	var instance := scene.instantiate() as Node3D
	var found := instance.find_children("*", "Skeleton3D", true, false)
	if found.is_empty():
		instance.free()
		return "%s has no skeleton." % path
	var sk := found[0] as Skeleton3D
	var new_rig := RigData.from_skeleton(sk, instance)
	if new_rig.find("Hips") < 0:
		instance.free()
		return "%s has no Hips bone." % path
	var meshes: Array[MeshInstance3D] = []
	var far_meshes: Array[MeshInstance3D] = []
	for node in sk.find_children("*", "MeshInstance3D", true, false):
		# The cast's `Body_LOD1` (G-10) is the far mesh: drawn from LOD_DISTANCE only, never part of
		# the soles or the height (it was drawn over `Body` before G-1080, two bodies at once).
		var mi := node as MeshInstance3D
		if String(mi.name).ends_with("_LOD1"):
			far_meshes.append(mi)
		else:
			meshes.append(mi)
	if meshes.is_empty():
		meshes = far_meshes
		far_meshes = []
	_strip_vertex_colour(meshes)
	_strip_vertex_colour(far_meshes)
	for mi in far_meshes:
		mi.visibility_range_begin = LOD_DISTANCE
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for mi in meshes:
		if not far_meshes.is_empty():
			mi.visibility_range_end = LOD_DISTANCE
	var soles := SoleSet.from_meshes(meshes, sk, new_rig)
	var all_feet := SoleSet.from_meshes(meshes, sk, new_rig, true)
	var skeleton_path := String(instance.get_path_to(sk))
	_short_steps = LocomotionClips.in_long_skirt(path)
	var result := await LocomotionClips.retarget(new_rig, skeleton_path, soles, get_tree(), PackedStringArray(), LocomotionClips.walk_of_model(path), ArmRoom.of(path))
	if not is_inside_tree():
		instance.free()
		return "The figure left the scene while loading."
	# The action clips plant on the gaits' sole candidates only (a tenth of the work of every
	# sole vertex; G-626).
	var acted: Retarget.Result = null
	if wants_actions:
		acted = await ActionClips.retarget(new_rig, skeleton_path, soles.subset(result.candidates), get_tree(), PackedStringArray(), ArmRoom.of(path))
		if not is_inside_tree():
			instance.free()
			return "The figure left the scene while loading."
		# The motion-capture jump over the CC0 one (G-1370); the vehicle clips follow in the
		# background once the figure stands (`_load_vehicle_moves`).
		if acted != null and MoveClips.available():
			var jump := await MoveClips.retarget(new_rig, skeleton_path, soles.subset(result.candidates), get_tree(), MoveClips.JUMP)
			if not is_inside_tree():
				instance.free()
				return "The figure left the scene while loading."
			acted = MoveClips.merged(acted, jump)
			mocap_jump = jump != null and jump.clips.has("jump_land")
	actions = acted
	_install(instance, sk, new_rig, soles, all_feet, result, height, meshes)
	model_loaded.emit()
	if acted != null and (MoveClips.available() or wants_swim):
		_load_more_moves(new_rig, skeleton_path, soles.subset(result.candidates))
	return ""


## After the figure stands: the vehicle clips, then (`wants_swim`) the swim clips, one after the
## other so they never replace `actions` at once. Fire and forget.
func _load_more_moves(new_rig: RigData, skeleton_path: String, soles: SoleSet) -> void:
	if MoveClips.available():
		await _load_vehicle_moves(new_rig, skeleton_path, soles)
	if wants_swim and is_inside_tree():
		await load_swim()


## Getting in and out of cars on the motion-capture clips (G-1370): retargeted on a worker after
## the figure is up (the first boarding before they are ready is posed as before), then added to
## the action clips. Fire and forget.
func _load_vehicle_moves(new_rig: RigData, skeleton_path: String, soles: SoleSet, names: PackedStringArray = MoveClips.VEHICLE) -> void:
	var for_model := model
	var res := await MoveClips.retarget(new_rig, skeleton_path, soles, get_tree(), names)
	if res == null or model != for_model or tree == null or actions == null:
		return
	actions = MoveClips.merged(actions, res)
	var library := tree.get_animation_library("")
	for n: String in res.clips:
		if library.has_animation(n):
			library.remove_animation(n)
		library.add_animation(n, res.clips[n])
	var more := PackedInt32Array(baked.candidates)
	for v in actions.candidates:
		if v < baked.candidates.size() and not more.has(baked.candidates[v]):
			more.append(baked.candidates[v])
	_candidates = _soles.subset(more)
	vehicle_moves_ready.emit()


## More clips of `mixamo_moves.glb` on this figure (e.g. `MoveClips.PULLED`, a driver pulled out in a
## carjack, for the two-body check); returns when they are in (at once without the file or a model).
func load_moves(names: PackedStringArray) -> void:
	if model == null or skeleton == null or rig == null or actions == null or not MoveClips.available():
		return
	await _load_vehicle_moves(rig, String(model.get_path_to(skeleton)), _candidates if _candidates != null else _soles, names)


## MPFB exports a black vertex-colour channel: never use it as albedo (§7 lesson).
static func _strip_vertex_colour(meshes: Array[MeshInstance3D]) -> void:
	for mesh in meshes:
		for s in mesh.mesh.get_surface_count():
			var m := mesh.get_active_material(s) as BaseMaterial3D
			if m != null and m.vertex_color_use_as_albedo:
				var copy := m.duplicate() as BaseMaterial3D
				copy.vertex_color_use_as_albedo = false
				mesh.set_surface_override_material(s, copy)


func _install(instance: Node3D, sk: Skeleton3D, new_rig: RigData, soles: SoleSet, all_feet: SoleSet, baked_clips: Retarget.Result, height: float, meshes: Array[MeshInstance3D]) -> void:
	if model != null:
		# A weapon in the old model's hand goes with it (G-1080): the hand is empty until the caller
		# puts the weapon in the new hand (`CharacterWiring.swap`), never a freed node.
		if held_node != null and (not is_instance_valid(held_node) or model.is_ancestor_of(held_node)):
			held_node = null
			held_id = &""
		model.queue_free()
	model = instance
	baked = baked_clips
	skeleton = sk
	rig = new_rig
	_soles = soles
	_all_feet = all_feet
	_candidates = soles.subset(baked_clips.candidates)
	if actions != null:
		# The action clips' own candidates are indices into the gaits' candidate subset.
		var more := PackedInt32Array(baked_clips.candidates)
		for v in actions.candidates:
			if v < baked_clips.candidates.size() and not more.has(baked_clips.candidates[v]):
				more.append(baked_clips.candidates[v])
		_candidates = soles.subset(more)
	_hips = rig.find("Hips")
	_rest_low = soles.lowest(rig.rest_model())
	_arms.clear()
	for side: String in ["Left", "Right"]:
		_arms[side] = PackedInt32Array([rig.find(side + "Arm"), rig.find(side + "ForeArm"), rig.find(side + "Hand"), rig.find(side + "HandMiddle1")])
	# Height: the skinned meshes at rest (MPFB rigs have no head-top bone): soles to hair.
	var box := AABB()
	for i in meshes.size():
		var b := meshes[i].get_aabb()
		box = b if i == 0 else box.merge(b)
	var own := box.size.y
	model_scale = height / own if height > 0.0 and own > 0.01 else 1.0
	# glTF figures face +Z; Godot's forward is -Z. Feet on this node's origin.
	model.transform = Transform3D(Basis(Vector3.UP, PI).scaled(Vector3.ONE * model_scale), Vector3(0.0, -_rest_low * model_scale, 0.0))
	add_child(model)
	for mesh in meshes:
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	poser = PoseRig.make(sk, model.transform * rig.to_model)
	_knock = null
	_seat_cache_id = 0
	_build_tree()


func _build_tree() -> void:
	if tree != null:
		tree.queue_free()
	var library := AnimationLibrary.new()
	for n in GAITS:
		if baked.clips.has(n):
			library.add_animation(n, baked.clips[n])
	if actions != null:
		for n: String in actions.clips:
			library.add_animation(n, actions.clips[n])
	tree = AnimationTree.new()
	tree.name = "Locomotion"
	tree.add_animation_library("", library)
	var blend := AnimationNodeBlendTree.new()
	var x := 0.0
	var offsets := stride_offsets(baked)
	for n in GAITS:
		var clip := AnimationNodeAnimation.new()
		# A model without a sprint (an old clip rig) sprints on the jog.
		clip.animation = n if library.has_animation(n) else "run"
		if n != "idle":
			# One stride per second of the tree's time, starting at the left foot's
			# furthest-forward moment, so the gaits are always at the same point of the stride.
			clip.use_custom_timeline = true
			clip.timeline_length = 1.0
			clip.stretch_time_scale = true
			clip.start_offset = offsets[n] if library.has_animation(n) else offsets["run"]
			clip.loop_mode = Animation.LOOP_LINEAR
		blend.add_node(n, clip, Vector2(x, 0))
		blend.add_node(n + "_rate", AnimationNodeTimeScale.new(), Vector2(x, 120))
		blend.connect_node(n + "_rate", 0, n)
		x += 200.0
	var fast := AnimationNodeBlend2.new()
	fast.sync = true
	blend.add_node("jog_sprint", fast, Vector2(500, 260))
	blend.connect_node("jog_sprint", 0, "run_rate")
	blend.connect_node("jog_sprint", 1, "sprint_rate")
	var moving := AnimationNodeBlend2.new()
	moving.sync = true
	blend.add_node("walk_run", moving, Vector2(300, 260))
	blend.connect_node("walk_run", 0, "walk_rate")
	blend.connect_node("walk_run", 1, "jog_sprint")
	var gait_node := AnimationNodeBlend2.new()
	gait_node.sync = true
	blend.add_node("gait", gait_node, Vector2(400, 380))
	blend.connect_node("gait", 0, "idle_rate")
	blend.connect_node("gait", 1, "walk_run")
	var last := "gait"
	if actions != null:
		# Action layers (G-626), their clip time set by `advance` (a seek each step): the upper
		# body (the phone, carry) over the gaits, then blows and hits over all but the legs
		# (G-632), then a full-body clip (the jump) on top.
		var skeleton_path := String(model.get_path_to(skeleton))
		var first := {"upper": "carry", "blow": "jab", "act": "jump_air"}
		for layer: String in ["upper", "blow", "act"]:
			var clip := AnimationNodeAnimation.new()
			clip.animation = String(first[layer])
			blend.add_node(layer + "_clip", clip, Vector2(x, 500))
			blend.add_node(layer + "_seek", AnimationNodeTimeSeek.new(), Vector2(x, 620))
			blend.connect_node(layer + "_seek", 0, layer + "_clip")
			var mix := AnimationNodeBlend2.new()
			# The gaits keep their time under an action (a jump lands in step; after a blow the
			# idle is where it would have been): without sync a Blend2 stops an input at weight 0.
			mix.sync = true
			if layer == "upper":
				mix.filter_enabled = true
				for bone in UPPER_BODY:
					var i := rig.find(bone)
					if i >= 0:
						mix.set_filter_path(NodePath("%s:%s" % [skeleton_path, rig.raw_names[i]]), true)
			elif layer == "blow":
				mix.filter_enabled = true
				for i in rig.count():
					if not ActionClips.is_leg_bone(rig.names[i]):
						mix.set_filter_path(NodePath("%s:%s" % [skeleton_path, rig.raw_names[i]]), true)
			blend.add_node(layer, mix, Vector2(x + 200, 560))
			blend.connect_node(layer, 0, last)
			blend.connect_node(layer, 1, layer + "_seek")
			last = layer
			x += 400.0
		if has_action(&"swim") and has_action(&"tread"):
			# Swimming (G-2620): treading water and the crawl, blended by the stroke, over everything.
			for n: String in ["swim", "tread"]:
				var sc := AnimationNodeAnimation.new()
				sc.animation = n
				blend.add_node(n + "_clip", sc, Vector2(x, 700))
				blend.add_node(n + "_seek", AnimationNodeTimeSeek.new(), Vector2(x, 820))
				blend.connect_node(n + "_seek", 0, n + "_clip")
				x += 200.0
			var stroke := AnimationNodeBlend2.new()
			blend.add_node("stroke", stroke, Vector2(x, 760))
			blend.connect_node("stroke", 0, "tread_seek")
			blend.connect_node("stroke", 1, "swim_seek")
			var in_water := AnimationNodeBlend2.new()
			blend.add_node("swimming", in_water, Vector2(x + 200, 660))
			blend.connect_node("swimming", 0, last)
			blend.connect_node("swimming", 1, "stroke")
			last = "swimming"
	blend.connect_node("output", 0, last)
	tree.tree_root = blend
	tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	tree.deterministic = true
	add_child(tree)
	tree.root_node = tree.get_path_to(model)
	tree.active = true
	weights = {"idle": 1.0, "walk": 0.0, "run": 0.0, "sprint": 0.0}
	gait = "idle"
	_fade = 0.0
	_run_share = 0.0
	_sprint_share = 0.0
	action = &""
	action_weight = 0.0
	for layer in ACTION_LAYERS:
		_layer_weight[layer] = 0.0
		_layer_time[layer] = 0.0
	upper = &""
	_upper_weight = 0.0
	advance(0.0, 0.0, true)


## The action layer a clip plays on: "blow" (over the gait's legs) or "act" (whole body).
static func layer_of(clip: StringName) -> String:
	return "blow" if ActionClips.OVER_LEGS.has(String(clip)) else "act"


## How much of the body the action layers hold now (0 none, 1 an action at full weight).
func action_cover() -> float:
	return maxf(_layer_weight["blow"], _layer_weight["act"])


## Seconds into each gait clip where its left foot is furthest ahead of the right (the stride's
## start for the normalised timelines): from the baked tracks, so it holds for any skeleton.
static func stride_offsets(clips: Retarget.Result) -> Dictionary[String, float]:
	var out: Dictionary[String, float] = {"idle": 0.0, "walk": 0.0, "run": 0.0, "sprint": 0.0}
	for n: String in ["walk", "run", "sprint"]:
		if not clips.clips.has(n):
			continue
		var clip: Animation = clips.clips[n]
		var tl := -1
		var tr := -1
		for t in clip.get_track_count():
			if clip.track_get_type(t) != Animation.TYPE_ROTATION_3D:
				continue
			var bone := BoneNames.plain(clip.track_get_path(t).get_concatenated_subnames())
			if bone == "LeftUpLeg":
				tl = t
			elif bone == "RightUpLeg":
				tr = t
		if tl < 0 or tr < 0:
			continue
		var best := -INF
		for k in 60:
			var time := clip.length * k / 60.0
			# Thigh lines in the hips' frame: forwards is +Z for the glTF figures.
			var dl := clip.rotation_track_interpolate(tl, time) * Vector3.UP
			var dr := clip.rotation_track_interpolate(tr, time) * Vector3.UP
			var split := dl.z - dr.z
			if split > best:
				best = split
				out[n] = time
	return out


## Gait for a horizontal speed (m/s): "idle", "walk" or "run" (the jog and the sprint).
static func gait_for(speed: float) -> String:
	if speed < IDLE_BELOW:
		return "idle"
	return "walk" if speed < RUN_FROM else "run"


## Steps a minute of the jog ("run") or the sprint ("sprint") at `speed` m/s (G-626).
static func cadence(which: String, speed: float) -> float:
	if which == "sprint":
		var u := clampf(inverse_lerp(SPRINT_CADENCE_SPEEDS.x, SPRINT_CADENCE_SPEEDS.y, speed), 0.0, 1.0)
		return lerpf(SPRINT_CADENCE.x, SPRINT_CADENCE.y, u)
	var j := clampf(inverse_lerp(JOG_CADENCE_SPEEDS.x, JOG_CADENCE_SPEEDS.y, speed), 0.0, 1.0)
	return lerpf(JOG_CADENCE.x, JOG_CADENCE.y, j)


# ---- Gaits on their measured ground speed (G-1370) ----

## A gait slower than this share of its recorded pace takes shorter steps instead (people
## shorten their stride before they slow their cadence much), down to STRIDE_SHORTEST. Only a
## little on this figure: its feet are planted on the lowest sole (`_plant`), and thighs turned
## much nearer straight down drop the swinging foot to the ground (measured: at 0.84 m/s a 0.66
## stride left the planted foot 43 % behind the body; street people, planted otherwise, take
## shorter steps, `PersonView`).
const MATCH_RATE_MIN := 0.65
const STRIDE_SHORTEST := 0.85
## Faster than a gait's own speed: the stride lengthens up to this much before the rate rises.
const STRIDE_LONGEST := 1.1
## The run's and sprint's stride against the recorded one, at most (`run_cadence` sets it below that;
## past this the feet slip rather than the legs split).
const RUN_STRIDE_LONGEST := 1.45
## Steps a minute each matched gait never exceeds (people walk briskly at about 140, jog at
## 150-180, sprint at 170-200).
const MATCH_TOP_CADENCE: Dictionary[String, float] = {"walk": 140.0, "run": 200.0, "sprint": 200.0}
## The stride's length on the last step against the recorded one (tests and the swing).
var stride_scale: float = 1.0


## True when the gaits carry a measured ground speed (the motion-capture gaits): they are played at
## the rate that keeps the planted foot still.
func matched_gaits() -> bool:
	return baked != null and baked.speeds.has("walk") and baked.speeds.has("run")


## How fast gait `n` carries this figure at its recorded pace, m/s (0 when not measured).
func gait_speed(n: String) -> float:
	if baked == null or not baked.speeds.has(n):
		return 0.0
	return baked.speeds[n] * model_scale


## Strides a second for `speed` on the matched gaits, blended like the clips; sets `stride_scale`.
func _matched_strides(speed: float) -> float:
	var top_run := "run" if gentle_run or not baked.speeds.has("sprint") else "sprint"
	var run_top := GENTLE_TOP_CADENCE if gentle_run else MATCH_TOP_CADENCE["run"]
	if _short_steps:
		# A long skirt's short steps come quicker (`SKIRT_RUN_CADENCE`), up to SKIRT_RUN_TOP_SPEED.
		run_top = SKIRT_RUN_CADENCE
	var w := _match("walk", speed, MATCH_TOP_CADENCE["walk"])
	var r := _match("run", speed, run_top)
	var s := _match(top_run, speed, run_top if top_run == "run" else MATCH_TOP_CADENCE["sprint"])
	var share_s := 0.0 if top_run == "run" else _sprint_share
	stride_scale = lerpf(w.y, lerpf(r.y, s.y, share_s), _run_share)
	return lerpf(w.x, lerpf(r.x, s.x, share_s), _run_share)


## Steps a minute a person walks at, at `speed` m/s (about 109 at 1.4): the recorded Standard Walk
## alone takes 0.9 m steps.
static func natural_cadence(speed: float) -> float:
	return 78.0 + 22.0 * speed


## Running in a saree, a veshti or a lungi (`LocomotionClips.in_long_skirt`): steps this long at most,
## metres, so the ankles part at most about 0.6 m fore and aft (the hem, about 1.3 m round, holds that),
## at up to SKIRT_RUN_CADENCE steps a minute: short quick steps, the feet keeping up to
## SKIRT_RUN_TOP_SPEED m/s (13 Dec 2026: at 1.1-1.3 m the cloth spread flat between the feet or let the
## shins out; 0.85 m steps still parted the ankles 0.66 m on the homemaker and 0.73 m on the lungi, whose
## ankles part 0.76-0.83 of the step).
const SKIRT_RUN_STEP := 0.7
const SKIRT_RUN_CADENCE := 205.0
const SKIRT_RUN_TOP_SPEED := SKIRT_RUN_STEP * SKIRT_RUN_CADENCE / 60.0
## The walk gives way to that run between these speeds (m/s; RUN_BLEND_FROM/TO for everyone else), so it
## is a run, not half a walk, at its top speed.
const SKIRT_RUN_BLEND := Vector2(1.6, 2.2)
## The least stride against the recorded run that a long skirt's run takes.
const SKIRT_RUN_STRIDE_LEAST := 0.45


## The fastest this figure's feet keep pace with the ground running, m/s: SKIRT_RUN_TOP_SPEED in a long
## skirt (`PlayerController.SKIRT_RUN_SPEED`), else no limit.
func top_run_speed() -> float:
	return SKIRT_RUN_TOP_SPEED if _short_steps else INF


## The run's stride against the recorded one (`own_step` metres) in a long skirt.
static func skirt_run_stride(own_step: float) -> float:
	return clampf(SKIRT_RUN_STEP / maxf(0.1, own_step), SKIRT_RUN_STRIDE_LEAST, 1.0)


## Steps a minute a person runs at, at `speed` m/s: about 160 at 3.2 (1.2 m steps), 170 at 4 (1.4 m),
## 196 at 6.2 (1.9 m). The recorded run (Mixamo "Running") steps at 171 a minute at its own 4.1 m/s.
## Until 13 Dec 2026 a run faster than its clip lengthened the stride first, up to RUN_STRIDE_LONGEST,
## at the clip's own cadence: 2.2 m steps at 172 a minute at the player's 6.2 m/s (owner: "the running
## step is too long").
static func run_cadence(speed: float) -> float:
	return 122.0 + 12.0 * speed


## Vector2(strides a second, stride length against the recorded one) of gait `n` at `speed`, its
## cadence at most `top_spm` steps a minute (past that the feet slip a little rather than scurry).
func _match(n: String, speed: float, top_spm: float) -> Vector2:
	var own := maxf(0.05, gait_speed(n))
	var length := maxf(0.05, clip_length(n))
	var ratio := speed / own
	# A run: at the cadence people run this fast (`run_cadence`), the stride making up the rest.
	var k := clampf(ratio * 120.0 / length / run_cadence(speed), STRIDE_SHORTEST, RUN_STRIDE_LONGEST)
	if n == "walk":
		k = clampf(ratio * 120.0 / length / natural_cadence(speed), STRIDE_SHORTEST, STRIDE_LONGEST)
	elif ratio < MATCH_RATE_MIN:
		k = maxf(STRIDE_SHORTEST, ratio / MATCH_RATE_MIN)
	if _short_steps and n == "walk":
		# In a saree or a veshti: no longer steps than recorded, the legs inside the cloth.
		k = minf(k, 1.0)
	elif _short_steps:
		# Running in one: short quick steps, the ankles at most about 0.6 m apart (`SKIRT_RUN_STEP`).
		k = minf(k, skirt_run_stride(own * length * 0.5))
		top_spm = minf(top_spm, SKIRT_RUN_CADENCE)
	var rate := minf(ratio / k, top_spm * length / 120.0)
	return Vector2(rate / length, k)


## One step: choose the gait, play the clips at a pace for the speed (slower in the air), lay
## any action clip over them, then settle the arms and plant the soles.
func advance(dt: float, speed: float, grounded: bool) -> void:
	if tree == null:
		return
	var seated := seat != null and seat_amount > 0.0
	var knocked := _knock != null and _knock.active()
	if seated or knocked:
		speed = 0.0
	var next := gait_for(speed)
	if next != gait:
		# Standing ↔ moving fades; walk ↔ run follows the speed (below), not a fade.
		if (next == "idle") != (gait == "idle"):
			_from = weights.duplicate()
			_fade = BLEND_TIME
			# Setting off pushes the trunk forwards; stopping lets it settle (G-960).
			if next == "idle":
				_stop_t = 0.0
				_stop_speed = _last_speed
			else:
				_start_t = 0.0
		gait = next
	var want_run := smoothstep(SKIRT_RUN_BLEND.x, SKIRT_RUN_BLEND.y, speed) if _short_steps else smoothstep(RUN_BLEND_FROM, RUN_BLEND_TO, speed)
	var want_sprint := 0.0 if gentle_run else smoothstep(SPRINT_BLEND_FROM, SPRINT_BLEND_TO, speed)
	_run_share = want_run if dt <= 0.0 else move_toward(_run_share, want_run, RUN_SHARE_RATE * dt)
	_sprint_share = want_sprint if dt <= 0.0 else move_toward(_sprint_share, want_sprint, RUN_SHARE_RATE * dt)
	var moving := 0.0 if gait == "idle" else 1.0
	if _fade > 0.0:
		_fade = maxf(0.0, _fade - dt)
		var from_moving := 1.0 - float(_from["idle"])
		moving = lerpf(from_moving, moving, 1.0 - _fade / BLEND_TIME)
	weights["idle"] = 1.0 - moving
	weights["walk"] = moving * (1.0 - _run_share)
	weights["run"] = moving * _run_share * (1.0 - _sprint_share)
	weights["sprint"] = moving * _run_share * _sprint_share
	var air := 1.0 if grounded else 0.55
	# Strides per second (one stride is two steps): the walk's for planted feet, the jog's and the
	# sprint's for a human cadence; blended like the clips.
	var stride_rate := 0.0
	if matched_gaits():
		# G-1370: each motion-capture gait at the rate that keeps its planted foot still under the
		# body (its measured ground speed); past a gait's own speed the stride lengthens first.
		stride_rate = _matched_strides(speed) * air
	else:
		var walk_len := maxf(0.01, clip_length("walk"))
		var f_walk := clampf(speed / WALK_CLIP_SPEED, WALK_RATE_MIN, WALK_RATE_MAX) / walk_len
		var jog_steps := cadence("run", speed)
		if gentle_run:
			var top := clampf(inverse_lerp(JOG_CADENCE_SPEEDS.y, SPRINT_CADENCE_SPEEDS.x, speed), 0.0, 1.0)
			jog_steps = lerpf(jog_steps, GENTLE_TOP_CADENCE, top)
		var f_run := jog_steps / 120.0
		var f_sprint := cadence("sprint", speed) / 120.0
		stride_rate = lerpf(f_walk, lerpf(f_run, f_sprint, _sprint_share), _run_share) * air
		stride_scale = 1.0
	steps_per_minute = stride_rate * 120.0 if moving > 0.0 else 0.0
	_strides = stride_rate * moving
	# Walking backwards (strafing away from a target, G-961): the gaits play in reverse, so the feet
	# step back instead of sliding (AnimationNodeTimeScale takes a negative scale in 4.7).
	var rate_sign := -1.0 if backwards and moving > 0.0 else 1.0
	tree.set("parameters/idle_rate/scale", MOCAP_IDLE_RATE if LocomotionClips.from_moves() else 1.0)
	tree.set("parameters/walk_rate/scale", stride_rate * rate_sign)
	tree.set("parameters/run_rate/scale", stride_rate * rate_sign)
	tree.set("parameters/sprint_rate/scale", stride_rate * rate_sign)
	tree.set("parameters/walk_run/blend_amount", _run_share)
	tree.set("parameters/jog_sprint/blend_amount", _sprint_share)
	tree.set("parameters/gait/blend_amount", moving)
	# Thrown off the feet is not a jump: the knockdown draws the flight (G-632).
	_air_step(dt, grounded or seated or knocked)
	_action_step(dt)
	var in_water := _swim_step(dt, speed)
	tree.advance(dt)
	if in_water:
		# Afloat (G-2620): the clips hold the whole body; nothing plants it, leans it or swings it.
		if _head_hidden:
			_shrink_head(true)
		_last_speed = speed
		return
	if absf(body_turn) > 0.0001 and poser != null:
		# The whole body turned about its hips (G-1370): a car clip that turns from the door to the
		# seat plays on a node already facing the seat.
		var hb := poser.index[PoseRig.HIPS]
		var up := poser.axis(Vector3.UP)
		var hips_parent := skeleton.get_bone_parent(hb)
		if hips_parent >= 0:
			up = skeleton.get_bone_global_pose(hips_parent).basis.get_rotation_quaternion().inverse() * up
		skeleton.set_bone_pose_rotation(hb, (Quaternion(up.normalized(), body_turn) * skeleton.get_bone_pose_rotation(hb)).normalized())
	if _knock != null and _knock.active():
		combat_interrupt()
		if _knock.step(dt):
			got_up.emit()
		return
	var free := 1.0 - action_cover()
	_settle_arms(free * (1.0 - _upper_weight))
	var run_w := weights["run"] + weights["sprint"]
	# The sprint clip leans into the stride by itself: the swing's run lean is the jog's alone.
	var limp := limp_amount()
	if swing_enabled and poser != null and not seated and matched_gaits() and absf(stride_scale - 1.0) > 0.001:
		# Off the gait's own speed: a longer (or shorter) stride before a quicker (or slower) cadence,
		# the planted foot still keeping pace with the ground (G-1370). A blow leaves the legs to the
		# gait (`ActionClips.OVER_LEGS`): their whole stride with it.
		var legs := 1.0 if ActionClips.OVER_LEGS.has(String(action)) else free
		GaitSwing.lengthen_stride(poser, 1.0 + (stride_scale - 1.0) * (1.0 - weights["idle"]) * legs)
	if swing_enabled and poser != null and not seated and free > 0.01:
		var on_clip := matched_gaits()
		if limp > 0.0:
			# A hurt right leg (G-963): shorter step, trunk over it, stiffer arms.
			if on_clip:
				last_split = GaitSwing.apply_styled_over_clip(poser, weights["walk"] * free, run_w * free, GaitStyle.profile(GaitStyle.RELAXED), limp, turn_bank * free)
			else:
				last_split = GaitSwing.apply_styled(poser, weights["walk"] * free, run_w * free, GaitStyle.profile(GaitStyle.RELAXED), limp, weights["run"] * free, turn_bank * free)
		elif on_clip:
			# The motion-capture gaits swing the arms and lean by themselves: nothing twice.
			last_split = GaitSwing.apply_over_clip(poser, weights["walk"] * free, run_w * free, turn_bank * free)
		else:
			last_split = GaitSwing.apply(poser, weights["walk"] * free, run_w * free, weights["run"] * free, turn_bank * free)
	else:
		last_split = 0.0
	if not seated and (_land_dip > 0.0005 or absf(_land_dip_vel) > 0.0005):
		var dip_dt := minf(dt, 0.05)
		_land_dip_vel += (-190.0 * _land_dip - 22.0 * _land_dip_vel) * dip_dt
		_land_dip = clampf(_land_dip + _land_dip_vel * dip_dt, 0.0, 0.14)
		if poser != null and _land_dip > 0.001:
			var dip_bend := _land_dip * 2.2
			poser.bend(PoseRig.SPINE, Vector3.RIGHT, -dip_bend)
			poser.bend(PoseRig.SPINE2, Vector3.RIGHT, dip_bend * 0.45)
	if poser != null and not seated:
		_postures(dt, speed, free)
	_last_speed = speed
	if seated:
		combat_interrupt()
		_sit()
	else:
		combat_after_clip(dt)
		if plants_feet or _fade > 0.0 or action_cover() > 0.0:
			_plant()
		# Holding on to someone (G-1460, the carjack's drag): last, over the clip and the carry.
		apply_grip()
	if _head_hidden:
		_shrink_head(true)


# ---- Postures over the gaits (G-960…G-964) ----

## Strafing towards `travel` radians from the facing (+ left): Vector2(the hips' turn towards the
## travel at full strafe, 1 when the person walks backwards else 0). Backwards (beyond
## BACKWARDS_FROM) the hips turn towards the reverse of the travel and the gaits play in reverse.
static func strafe_hips(travel: float) -> Vector2:
	var a := wrapf(travel, -PI, PI)
	var back := absf(a) > BACKWARDS_FROM
	if back:
		a = wrapf(a - PI, -PI, PI)
	return Vector2(clampf(a * STRAFE_HIPS_SHARE, -STRAFE_HIPS_MAX, STRAFE_HIPS_MAX), 1.0 if back else 0.0)


## How much the walk limps, 0..1, from `injury` (none below LIMP_FROM).
func limp_amount() -> float:
	return clampf(inverse_lerp(LIMP_FROM, LIMP_FULL, injury), 0.0, 1.0)


## True while the figure stands free for an idle variant: still, nothing in the hands or the
## action layers, not crouched, strafing or knocked down.
func _free_standing(speed: float, free: float) -> bool:
	return speed < IDLE_BELOW and gait == "idle" and _fade <= 0.0 and free > 0.99 and not combat_busy() \
		and (upper == &"" or (upper == &"phone" and _idle_phone)) and crouch < 0.02 and strafe < 0.02 \
		and _stop_t >= STOP_TIME and absf(turn_lag) < 0.05


## Lays the postures on after the clip and the swing (not seated, not knocked down): crouch,
## strafe, the turn on the spot, setting off and stopping, the tired stoop and the idle variants.
## Anything that moves the hips keeps the feet where the clip put them (`BodyPosture`).
func _postures(dt: float, speed: float, free: float) -> void:
	_clock += dt
	var r := poser
	crouch = crouch_target if dt <= 0.0 else move_toward(crouch, crouch_target, CROUCH_RATE * dt)
	strafe = strafe_target if dt <= 0.0 else move_toward(strafe, strafe_target, STRAFE_RATE * dt)
	_start_t = minf(START_TIME, _start_t + dt)
	_stop_t = minf(STOP_TIME, _stop_t + dt)
	# Turning on the spot: the legs trail the body's turn and catch up in small shuffling steps.
	var gb := global_basis
	var yaw_now := atan2(gb.z.x, gb.z.z)
	if is_nan(_last_yaw):
		_last_yaw = yaw_now
	var turned := wrapf(yaw_now - _last_yaw, -PI, PI)
	_last_yaw = yaw_now
	var standing := gait == "idle" and speed < IDLE_BELOW
	var lag_before := absf(turn_lag)
	if standing and crouch < 0.5:
		turn_lag = clampf(turn_lag + turned, -TURN_LAG_MAX, TURN_LAG_MAX)
		turn_lag = move_toward(turn_lag, 0.0, TURN_CATCH_UP * dt)
	else:
		turn_lag = move_toward(turn_lag, 0.0, maxf(TURN_CATCH_UP, absf(turn_lag) * 12.0) * dt)
	var shuffling := absf(turn_lag) > 0.03 and absf(turn_lag) <= lag_before + 0.0001
	if shuffling:
		_shuffle += TURN_CATCH_UP * dt * 7.0
	# The idle variants: scheduled in game time, faded in and out.
	var idle_free := idle_variants_enabled and _free_standing(speed, free)
	idle_variants.phone_allowed = has_action(&"phone") and (upper == &"" or _idle_phone)
	var before := idle_variants.started
	idle_variants.step(dt, idle_free)
	var variant := idle_variants.variant
	if idle_variants.started != before:
		_shift_side = -_shift_side
	if variant == IdleVariants.PHONE and not _idle_phone and upper == &"" and hold_upper(&"phone"):
		_idle_phone = true
	if _idle_phone and variant != IdleVariants.PHONE:
		_idle_phone = false
		if upper == &"phone":
			hold_upper(&"")
	var amount := idle_variants.amount()
	var limp := limp_amount()
	var tired := injury * (1.0 - weights["walk"] - weights["run"] - weights["sprint"]) if injury > 0.05 else 0.0
	var start_lean := sin(PI * _start_t / START_TIME) * 0.09 if _start_t < START_TIME else 0.0
	var stop_k := clampf(_stop_speed / 4.0, 0.3, 1.0)
	var stop_u := _stop_t / STOP_TIME
	var stop_lean := 0.09 * stop_k * sin(TAU * stop_u) * (1.0 - stop_u) if _stop_t < STOP_TIME else 0.0
	var stop_dip := 0.022 * stop_k * sin(PI * stop_u) if _stop_t < STOP_TIME else 0.0
	var hips_yaw := 0.0
	var reverse := false
	if strafe > 0.001:
		var s := strafe_hips(travel_angle)
		reverse = s.y > 0.5
		hips_yaw = s.x * strafe * free
	backwards = reverse and strafe > 0.5
	var moves_hips := crouch > 0.001 or absf(turn_lag) > 0.001 or absf(hips_yaw) > 0.001 or stop_dip > 0.0005 \
		or (variant == IdleVariants.SHIFT and amount > 0.001)
	if moves_hips:
		_posture.hold_feet(r)
		BodyPosture.turn_hips(r, hips_yaw - turn_lag, 1.0)
		if variant == IdleVariants.SHIFT:
			BodyPosture.weight_shift(r, _shift_side, amount)
		BodyPosture.crouch(r, crouch)
		if stop_dip > 0.0005:
			BodyPosture.shift_hips(r, Vector3(0.0, -stop_dip, 0.0))
		var lift_l := 0.0
		var lift_r := 0.0
		if shuffling:
			lift_l = 0.035 * maxf(0.0, sin(_shuffle))
			lift_r = 0.035 * maxf(0.0, -sin(_shuffle))
		_posture.plant_feet(r, lift_l, lift_r, 0.6 * crouch)
	BodyPosture.lean(r, (start_lean + stop_lean) * free)
	if tired > 0.001:
		BodyPosture.tired(r, tired * free, _clock)
	elif limp > 0.0:
		BodyPosture.stoop(r, 0.08 * limp * free, 0.03 * limp * free)
	if amount > 0.001:
		match variant:
			IdleVariants.LOOK:
				BodyPosture.look_around(r, idle_variants.progress(), amount)
			IdleVariants.STRETCH:
				BodyPosture.stretch(r, idle_variants.progress(), amount)


# ---- Action clips (G-626) ----

## Plays action clip `name` over the gaits from `start` s at `rate`, for `duration` s of clip time
## (-1: to its end; a loop then runs until `stop_action`). `then` follows it (a loop, e.g. the
## jump's air pose). False when the model has no such clip.
func play_action(name: StringName, start: float = 0.0, rate: float = 1.0, duration: float = -1.0, then: StringName = &"") -> bool:
	if not has_action(name) or tree == null:
		return false
	var clip: Animation = actions.clips[String(name)]
	var anim := (tree.tree_root as AnimationNodeBlendTree).get_node(layer_of(name) + "_clip") as AnimationNodeAnimation
	anim.animation = String(name)
	action = name
	action_time = clampf(start, 0.0, clip.length)
	_action_rate = maxf(0.05, rate)
	_action_loop = clip.loop_mode != Animation.LOOP_NONE and duration < 0.0
	_action_end = clip.length if duration < 0.0 else minf(clip.length, action_time + duration)
	_action_fading = false
	_action_next = then
	_action_held = false
	return true


## Fades the action out (its clip holds its pose while it fades).
func stop_action() -> void:
	_action_fading = true
	_action_next = &""


## Action clip `name` at `t` seconds of it on the caller's clock (getting in and out of a car,
## G-1371): it neither advances nor ends by itself until `release_action`. False without the clip.
func pose_action_at(name: StringName, t: float) -> bool:
	if action != name or _action_fading or not _action_held:
		if not play_action(name, t, 1.0):
			return false
	_action_held = true
	action_time = clampf(t, 0.0, _action_end)
	return true


## Lets go of a clip posed by `pose_action_at` (it fades out); nothing otherwise.
func release_action() -> void:
	if _action_held:
		_action_held = false
		stop_action()


## Drops any action at once (a knockdown takes the body, G-632).
func cut_action() -> void:
	action = &""
	_action_held = false
	action_weight = 0.0
	_action_fading = false
	_action_next = &""
	for layer in ACTION_LAYERS:
		_layer_weight[layer] = 0.0
		if tree != null:
			tree.set("parameters/%s/blend_amount" % layer, 0.0)


## The upper-body layer: &"phone" holds the phone to the ear (the legs keep their gait), &"carry"
## (set by itself while a box is carried), &"" none.
func hold_upper(name: StringName) -> bool:
	if name == &"":
		upper = &""
		return true
	if not has_action(name) or tree == null:
		return false
	var anim := (tree.tree_root as AnimationNodeBlendTree).get_node("upper_clip") as AnimationNodeAnimation
	anim.animation = String(name)
	if upper != name:
		_upper_time = 0.0
	upper = name
	return true


## The Mixamo draw plays this fast and hands over to the pistol idle at this share of its length.
const GUN_DRAW_RATE := 1.6
const GUN_DRAW_END := 0.92


## A pistol is in the hand and the figure has the Mixamo pistol clips (`_holds_by_clip`).
func _gun_clip_wanted() -> bool:
	return held_node != null and held_id == &"pistol" and has_action(&"pistol_idle")


func _holds_by_clip(id: StringName) -> bool:
	return id == &"pistol" and (upper == &"pistol_idle" or upper == &"pistol_draw")


## True while the model has action clip `name` (callers fall back to the poses otherwise).
func has_action(name: StringName) -> bool:
	return actions != null and actions.clips.has(String(name))


## ---- Swimming (G-2620) ----

## Swim clips are retargeted for this figure after its model loads (`SwimClips`; the player).
var wants_swim: bool = false
## Afloat: the swim clips take the body (eased in and out over SWIM_FADE).
var swimming: bool = false
## 0 treading water .. 1 the full crawl; follows the swimming speed.
var swim_stroke: float = 0.0
var swim_weight: float = 0.0
var _swim_time: float = 0.0
var _tread_time: float = 0.0
const SWIM_FADE := 0.3
## The crawl's speed at its clip's own rate (one cycle `SwimClips` long), m/s.
const CRAWL_CLIP_SPEED := 1.4
## The stroke follows the speed: treading below SWIM_STROKE_FROM, the full crawl from SWIM_STROKE_TO.
const SWIM_STROKE_FROM := 0.15
const SWIM_STROKE_TO := 0.7
## Treading water: the feet this share of the figure's height under the surface (the shoulders at it).
const TREAD_DEPTH := 0.76


## True once the swim and tread clips are on this figure.
func can_swim() -> bool:
	return tree != null and has_action(&"swim") and has_action(&"tread") and tree.tree_root is AnimationNodeBlendTree and (tree.tree_root as AnimationNodeBlendTree).has_node("swimming")


## How far below the water's surface the figure's feet go: the crawl's hips just under it (the back at
## the surface), treading the shoulders at it (18 Dec 2026: at 0.84 of the height only the top of the
## head showed in play); blended by the stroke. Metres, for `PlayerController`.
func swim_drop() -> float:
	if rig == null or _hips < 0:
		return 0.95
	var hips_h := (rig.rest_model()[_hips].origin.y - _rest_low) * model_scale
	var tall := hips_h / 0.53
	return lerpf(tall * TREAD_DEPTH, hips_h + 0.1, swim_stroke)


## Retargets the swim clips for this model on a worker and adds them (fire and forget).
func load_swim() -> void:
	if model == null or skeleton == null or rig == null or actions == null or can_swim():
		return
	var for_model := model
	var res := await SwimClips.retarget(rig, String(model.get_path_to(skeleton)), get_tree())
	if res == null or model != for_model or tree == null or actions == null:
		return
	actions = MoveClips.merged(actions, res)
	# The tree gets its swim nodes; built again now, while the figure stands (its state is the gait's).
	_build_tree()


func _swim_step(dt: float, speed: float) -> bool:
	var target := 1.0 if swimming else 0.0
	swim_weight = target if dt <= 0.0 else move_toward(swim_weight, target, dt / SWIM_FADE)
	if not can_swim():
		swim_weight = 0.0
		return false
	var want := smoothstep(SWIM_STROKE_FROM, SWIM_STROKE_TO, speed) if swimming else swim_stroke
	swim_stroke = want if dt <= 0.0 else move_toward(swim_stroke, want, dt * 2.0)
	var swim_len := maxf(0.01, clip_length("swim"))
	var tread_len := maxf(0.01, clip_length("tread"))
	_swim_time = fmod(_swim_time + dt * clampf(speed / CRAWL_CLIP_SPEED, 0.55, 1.3), swim_len)
	_tread_time = fmod(_tread_time + dt, tread_len)
	tree.set("parameters/swim_seek/seek_request", _swim_time)
	tree.set("parameters/tread_seek/seek_request", _tread_time)
	tree.set("parameters/stroke/blend_amount", swim_stroke)
	tree.set("parameters/swimming/blend_amount", swim_weight)
	return swim_weight > 0.001


## The jump's take-off (the controller's `jumped`): the end of the clip's push from the ground,
## then the air pose until landing.
func play_jump() -> void:
	if has_action(&"jump_start") and not is_striking():
		var clip: Animation = actions.clips["jump_start"]
		var from := MOCAP_TAKEOFF if mocap_jump else JUMP_TAKEOFF
		play_action(&"jump_start", clip.length * from, MOCAP_TAKEOFF_RATE if mocap_jump else JUMP_TAKEOFF_RATE, clip.length * (1.0 - from), &"jump_air")
		_air_time = AIR_POSE_AFTER


func _air_step(dt: float, grounded: bool) -> void:
	if actions == null:
		return
	var jumping := action == &"jump_air" or action == &"jump_start"
	if not grounded:
		_air_time += dt
		if _air_time >= AIR_POSE_AFTER and not jumping and not is_striking():
			play_action(&"jump_air")
		return
	if jumping and not _action_fading:
		if _air_time >= LAND_AFTER:
			var clip: Animation = actions.clips["jump_land"]
			if mocap_jump:
				play_action(&"jump_land", 0.0, MOCAP_LAND_RATE, clip.length * MOCAP_LAND_SHARE)
			else:
				play_action(&"jump_land", clip.length * JUMP_LAND_FROM, JUMP_LAND_RATE, clip.length * JUMP_LAND_SHARE)
		else:
			stop_action()
	_air_time = 0.0


func _action_step(dt: float) -> void:
	if actions == null:
		return
	var current := ""
	if action != &"":
		if not _action_fading and not _action_held:
			action_time += dt * _action_rate
			if action_time >= _action_end:
				if _action_loop:
					action_time = fmod(action_time, maxf(0.01, _action_end))
				elif _action_next != &"":
					play_action(_action_next)
				else:
					action_time = _action_end
					_action_fading = true
		current = layer_of(action)
		_layer_time[current] = action_time
	# Each layer fades towards 1 while its action plays, else towards 0 holding its last pose, so
	# a blow thrown as the landing fades does not snap the legs.
	for layer in ACTION_LAYERS:
		var full := (MOCAP_LAND_WEIGHT if mocap_jump else JUMP_LAND_WEIGHT) if action == &"jump_land" else 1.0
		var target := full if layer == current and not _action_fading else 0.0
		_layer_weight[layer] = target if dt <= 0.0 else move_toward(_layer_weight[layer], target, dt / ACTION_FADE)
		tree.set("parameters/%s_seek/seek_request" % layer, _layer_time[layer])
		tree.set("parameters/%s/blend_amount" % layer, _layer_weight[layer])
	action_weight = _layer_weight[current] if current != "" else 0.0
	if action != &"" and _action_fading and action_weight <= 0.0:
		action = &""
	# A box carried in both hands (G-630): the carry clip holds the upper body, one loop a stride
	# and still when standing; the hands still go to the box (`CarryPose`). The phone comes first.
	var carry_clip: StringName = &"carry" if carrying() == CarryPose.BOX and has_action(&"carry") else &""
	if (upper == &"" and carry_clip != &"") or (upper == &"carry" and carry_clip == &""):
		hold_upper(carry_clip)
	# A drawn pistol (7 Dec 2026, owner: "when I hold the gun, that hand is not good"): the Mixamo
	# draw, then the pistol idle on the upper body while the legs keep their gait; the solved hold
	# (`AimPose`) only takes over as the gun comes up to aim. Put away: the arms are free again.
	var gun := _gun_clip_wanted()
	if gun and upper != &"pistol_draw" and upper != &"pistol_idle" and (upper == &"" or upper == &"carry"):
		hold_upper(&"pistol_draw" if has_action(&"pistol_draw") else &"pistol_idle")
	elif not gun and (upper == &"pistol_draw" or upper == &"pistol_idle"):
		hold_upper(&"")
	if upper != &"":
		var clip: Animation = actions.clips[String(upper)]
		var rate := clip.length * _strides if upper == &"carry" else (GUN_DRAW_RATE if upper == &"pistol_draw" else 1.0)
		if upper == &"pistol_draw" and _upper_time + dt * rate >= clip.length * GUN_DRAW_END:
			hold_upper(&"pistol_idle")
			clip = actions.clips["pistol_idle"]
			rate = 1.0
		_upper_time = fmod(_upper_time + dt * rate, maxf(0.01, clip.length))
	var upper_target := 1.0 if upper != &"" else 0.0
	_upper_weight = upper_target if dt <= 0.0 else move_toward(_upper_weight, upper_target, dt / UPPER_FADE)
	tree.set("parameters/upper_seek/seek_request", _upper_time)
	tree.set("parameters/upper/blend_amount", _upper_weight)


# ---- Blows and hits on the clips (CombatFigure hooks, G-628) ----

func _start_strike_clip(kind: StringName, side: int, windup: float, recover: float) -> bool:
	var clip := ActionClips.strike_clip(kind, side)
	if clip == &"" or not has_action(clip):
		_end_strike_clip()
		return false
	if ActionClips.MIXAMO_STRIKES.has(clip):
		var rate := 1.55
		var timing := ActionClips.strike_timing(clip, windup * rate)
		return play_action(clip, timing.x, maxf(rate, timing.y), (windup + recover) * rate)
	var timing := ActionClips.strike_timing(clip, windup)
	return play_action(clip, timing.x, timing.y)


func _end_strike_clip() -> void:
	if action == &"jab" or action == &"cross" or action == &"hook" or ActionClips.MIXAMO_STRIKES.has(action):
		if _blocking and has_action(&"guard"):
			play_action(&"guard")
		else:
			stop_action()


func _start_kick_clip(kind: StringName, windup: float, recover: float) -> bool:
	var clip := ActionClips.kick_clip(kind)
	if clip == &"" or not has_action(clip):
		return false
	var rate := 1.65
	var timing := ActionClips.strike_timing(clip, windup * rate)
	return play_action(clip, timing.x, maxf(rate, timing.y), (windup + recover) * rate)


func _end_kick_clip() -> void:
	if action == &"mma_kick" or action == &"roundhouse_kick":
		if _blocking and has_action(&"guard"):
			play_action(&"guard")
		else:
			stop_action()


func _set_block_clip(on: bool) -> bool:
	if on:
		if has_action(&"guard") and not is_striking() and not is_kicking():
			return play_action(&"guard")
		return false
	if action == &"guard" or action == &"block":
		stop_action()
	return false


func _play_parry_clip() -> void:
	if not has_action(&"block"):
		return
	var next_clip := &"guard" if _blocking and has_action(&"guard") else &""
	play_action(&"block", 0.14, 1.85, 0.65, next_clip)


func _start_dodge_clip(side: float, back: bool) -> bool:
	var clip := &"dodge_back" if back else (&"dodge_left" if side < 0.0 else &"dodge_right")
	if not has_action(clip):
		return false
	var rate := 1.8 if back else 1.7
	var start := 0.08 if back else 0.05
	return play_action(clip, start, rate, DODGE_TIME * rate)


func _flinch_clip(strength: float) -> bool:
	if is_striking() or action == &"jump_air" or action == &"jump_start":
		return false
	# By band (G-954): punches alternate head and chest, a stagger or a big hit rocks the chest
	# slower. Library 2's knock-back falls to the ground: knockdowns stay `Knockdown`'s (G-628).
	var pick := ActionClips.reaction(strength, _hits, has_action)
	var name: StringName = pick[0]
	_hits += 1
	return name != &"" and play_action(name, 0.0, float(pick[1]))


## The pistol's shot and reload on the Mixamo clips (G-1381), both over the gait's legs
## (`ActionClips.OVER_LEGS`). A shot plays its first `SHOT_CLIP_TIME` seconds again each round; the
## reload plays whole at `RELOAD_RATE`.
const SHOT_CLIP_TIME := 0.6
const RELOAD_RATE := 1.5


func _play_shot_clip() -> void:
	if held_id == &"pistol" and held_node != null and has_action(&"pistol_shoot") and not is_striking() and not is_kicking():
		play_action(&"pistol_shoot", 0.0, 1.0, SHOT_CLIP_TIME)


func play_reload(seconds: float = 1.2) -> void:
	# The pistol reloads on its clip; every other gun with the solved hold's hands (13 Dec 2026).
	if held_id == &"pistol" and held_node != null and has_action(&"reload") and not is_striking() and not is_kicking():
		play_action(&"reload", 0.0, RELOAD_RATE)
	else:
		super(seconds)


func _hands_on_clip() -> bool:
	return action == &"reload" and not _action_fading


## Model-space bone poses in rig order.
func poses() -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	return poses_into(out)


func poses_into(out: Array[Transform3D]) -> Array[Transform3D]:
	var count := rig.count()
	if out.size() != count:
		out.resize(count)
	for i in count:
		out[i] = rig.to_model * skeleton.get_bone_global_pose(rig.skeleton_index[i])
	return out


## How far (degrees) an upper arm stands out from straight down, in the figure's front plane.
func arm_out(side: String, at: Array[Transform3D] = []) -> float:
	var p := at if not at.is_empty() else poses()
	var bones := _arms[side]
	var dir := (p[bones[1]].origin - p[bones[0]].origin).normalized()
	# The model's own +X is its left (glTF figures face +Z).
	var outward := 1.0 if side == "Left" else -1.0
	return rad_to_deg(atan2(dir.x * outward, -dir.y))


## The wrist's bend: degrees between the forearm (elbow to wrist) and the hand (wrist to the
## middle knuckle). Natural hands stay within about 25°; the Three.js bug bent them about 70°.
func wrist_bend(side: String, at: Array[Transform3D] = []) -> float:
	var p := at if not at.is_empty() else poses()
	var bones := _arms[side]
	var fore := p[bones[2]].origin - p[bones[1]].origin
	var hand := p[bones[3]].origin - p[bones[2]].origin
	return rad_to_deg(fore.angle_to(hand))


## `share`: how much of the settling applies (less under an action clip, which places its own arms).
func _settle_arms(share: float = 1.0) -> void:
	if matched_gaits():
		# The motion-capture gaits hold the arms where this body needs them (`ArmRoom`).
		return
	var want := 0.0
	for n in GAITS:
		want += float(ARM_SETTLE[n]) * weights[n]
	want *= share
	if want <= 0.0:
		return
	var p := poses_into(_pose_buf)
	for side: String in ["Left", "Right"]:
		var arm := _arms[side][0]
		var by := minf(want, maxf(0.0, arm_out(side, p) - ARM_MIN_OUT))
		if by <= 0.0 or arm < 0:
			continue
		var parent := rig.parents[arm]
		var parent_basis := (p[parent].basis if parent >= 0 else rig.to_model.basis).orthonormalized()
		var axis := (parent_basis.inverse() * Vector3.BACK).normalized()
		var angle := deg_to_rad(by) * (-1.0 if side == "Left" else 1.0)
		var bone := rig.skeleton_index[arm]
		skeleton.set_bone_pose_rotation(bone, (Quaternion(axis, angle) * skeleton.get_bone_pose_rotation(bone)).normalized())


func _plant() -> void:
	var p := poses_into(_pose_buf)
	var low := _candidates.lowest(p)
	var dy := _rest_low - low
	last_plant = dy
	if absf(dy) < 0.0002:
		return
	var bone := rig.skeleton_index[_hips]
	var parent := rig.parents[_hips]
	var parent_basis := rig.to_model.basis if parent < 0 else p[parent].basis
	skeleton.set_bone_pose_position(bone, skeleton.get_bone_pose_position(bone) + parent_basis.inverse() * Vector3(0.0, dy, 0.0))


## Adds a soft landing impact spring compression when touching down at vertical speed `drop_speed`.
func add_landing_impact(drop_speed: float) -> void:
	var mag := clampf((absf(drop_speed) - 2.2) / 9.0, 0.0, 1.0)
	if mag > 0.05:
		_land_dip_vel += 0.95 * mag


## Height of the lowest foot vertex above this node, metres, in the current pose (every vertex
## of both feet, not only the candidates; for tests).
func feet_height() -> float:
	var low := _all_feet.lowest(poses())
	return (low - _rest_low) * model_scale


## Seconds into each gait's clip loop is not exposed by AnimationTree; tests sample poses
## over game time instead.
func clip_length(name: String) -> float:
	var library := tree.get_animation_library("")
	return library.get_animation(name).length if library.has_animation(name) else 0.0


## The driver's view (G-1100): the camera sits inside this person's head, so the head (and hair,
## eyes, anything skinned to or hung on the head bone) is shrunk to nothing while the body, arms
## and hands stay drawn. Applied after every pose update; cleared, the head is restored.
var _head_hidden := false


func set_head_hidden(on: bool) -> void:
	if on == _head_hidden:
		return
	_head_hidden = on
	_shrink_head(on)


func head_hidden() -> bool:
	return _head_hidden


func _shrink_head(on: bool) -> void:
	if poser == null or poser.index.size() <= PoseRig.HEAD:
		return
	var b := poser.index[PoseRig.HEAD]
	if b >= 0:
		poser.skeleton.set_bone_pose_scale(b, Vector3.ONE * (0.001 if on else 1.0))


## Sit on `pose` (null stands up), `amount` 0 standing to 1 seated (getting in and out blend).
func set_seat(pose: SeatPose, amount: float = 1.0) -> void:
	seat = pose
	seat_amount = clampf(amount, 0.0, 1.0) if pose != null else 0.0


## The seated pose on the skeleton, blended from the clip's standing pose by `seat_amount`. The
## solve is cached while the seat and steering are unchanged (passengers solve once).
func _sit() -> void:
	if poser == null:
		return
	var n := poser.index.size()
	if _seat_cache.size() != n:
		_seat_cache.resize(n)
		_stand.resize(n)
	var stand_hips := poser.capture(_stand)
	if seat.get_instance_id() != _seat_cache_id or seat.version != _seat_cache_version:
		seat.apply(poser)
		_seat_cache_hips = poser.capture(_seat_cache)
		_seat_cache_id = seat.get_instance_id()
		_seat_cache_version = seat.version
	if seat_amount >= 1.0:
		poser.restore(_seat_cache, _seat_cache_hips)
	else:
		poser.blend(_stand, stand_hips, _seat_cache, _seat_cache_hips, smoothstep(0.0, 1.0, seat_amount))


## Knocked off the feet with `velocity` (m/s, scene space). See docs/handoff.md (knockdown API).
func play_fall(velocity: Vector3, fatal: bool = false) -> void:
	if poser == null:
		return
	# A blow, hit or jump clip in progress gives way to the fall at once (G-632).
	cancel_strike()
	cut_action()
	_hits = 0
	if _knock == null:
		_knock = Knockdown.new(poser)
	_knock.use_getup_clip(_getup_clip())
	var local := global_basis.orthonormalized().inverse() * velocity
	var face_first := fatal and Knockdown.falls_forward(local) and has_action(&"death_forward")
	var clip := "death_forward" if face_first else "death_back"
	_knock.use_fall_clip(actions.clips[clip] if has_action(StringName(clip)) else null)
	_knock.fall(local, face_first)


## The body touched the ground: crumple, then lie still.
func play_landed() -> void:
	if _knock != null:
		_knock.land()


## Stand up from lying (lands first if still falling); `got_up` when done.
func play_getup() -> void:
	if _knock != null:
		_knock.use_getup_clip(_getup_clip())
		_knock.get_up()


## The get-up clip on this skeleton, or null (the knockdown's key poses draw the get-up).
func _getup_clip() -> Animation:
	return actions.clips["get_up"] if has_action(&"get_up") else null


## Seconds the current get-up eases into the get-up clip before it plays (`Knockdown.rise_ease`).
func getup_ease() -> float:
	return _knock.rise_ease() if _knock != null else 0.0


## &"" upright, &"falling", &"down", &"rising".
func knockdown_state() -> StringName:
	return _knock.state if _knock != null else &""


## True when the next (or this) get-up plays the get-up clip rather than the key poses.
func gets_up_on_clip() -> bool:
	return _knock != null and _knock.has_getup_clip()
