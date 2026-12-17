class_name PlayerController
extends CharacterBody3D
## The player on foot: a kinematic capsule moved in the fixed 60 Hz physics step (TD-6, G-2),
## walking, running and jumping relative to the camera, stepping up kerbs, stopped by walls.
## The body is an upright cylinder 1.75 m tall, 0.32 m in radius.
## Port of the Three.js `PlayerController` rules (speeds, response, gravity, jump, turn rate)
## and its Rapier character settings (autostep 0.35 m, snap to ground 0.3 m, 50° slopes);
## decision G-60.
##
## It reads a `PlayerInput` each step (`input`, set by `PlayerRig` from touch and keyboard, or
## by a test) and knows nothing about devices or the camera node. The figure (`HumanFigure`)
## is a child, advanced after each move.
##
## For vehicles: `enter_vehicle(vehicle, seat)` takes the player off their feet (no collision,
## no movement, the body follows the seat) and `exit_vehicle(feet, yaw)` puts them back.
## For combat later: `knock(velocity)`, `facing()`, `figure`.
## For swimming (culture, G-484): `begin_swim(at)` takes the body off the ground (no collision) and
## `_swim_step` moves it on the water's surface by `swim_mover`, which decides where it may go;
## `end_swim(feet, yaw)` puts it back on its feet.

signal entered_vehicle(vehicle: Node3D)
signal exited_vehicle(vehicle: Node3D)
signal jumped
signal landed
signal swim_started
signal swim_ended

const HEIGHT := 1.75
const RADIUS := 0.32
## A person's ordinary walk (G-540): about 115 steps a minute on the walk clip.
const WALK_SPEED := 1.4
## A hard run: about 1.6 m steps at about 185 a minute (`HumanFigure.run_cadence`). 6.2 until 13 Dec 2026,
## when the owner found the step too long ("the running step is too long"): 1.9 m at 196 a minute.
const RUN_SPEED := 5.0
## In a saree, a veshti or a lungi (`runs_gently`) the run is short quick steps, the ankles at most about
## 0.6 m apart, so it tops out lower (`HumanFigure.SKIRT_RUN_TOP_SPEED`; 13 Dec 2026).
const SKIRT_RUN_SPEED := HumanFigure.SKIRT_RUN_TOP_SPEED
## Pushing the stick past this share of its travel runs.
const RUN_THRESHOLD := 0.82
## How quickly speed follows the stick, per second (higher is snappier).
const RESPONSE := 10.0
const GRAVITY := 24.0
const JUMP_SPEED := 7.2
const MAX_FALL := 40.0
## Turn towards the direction of travel, rad/s.
const TURN_RATE := 12.0
## Steps and kerbs up to this height are climbed without jumping, metres.
const STEP_HEIGHT := 0.35
## A step is climbed at least this far onto it (one physics step's move at a walk is 2 cm), metres.
const STEP_REACH := 0.1
## Less steering in the air.
const AIR_CONTROL := 0.35
## Swimming: how far the figure sits below the water surface (the water hides the legs), how far it
## leans forward, and how quickly the speed follows the stick.
const SWIM_DROP := 0.95
const SWIM_LEAN := 0.35
const SWIM_RESPONSE := 5.0
## Crouched, the top speed (no running), m/s (G-964).
const CROUCH_SPEED := 1.1
## Facing a target (`face_yaw`, a fight's lock, G-961), the top speed: a jog, m/s.
const STRAFE_SPEED := 2.6

## Physics layers (decision G-64): what each body is on. The camera's view is blocked by
## WORLD, PEOPLE and VEHICLES, never by the player.
const LAYER_WORLD := 1
const LAYER_PLAYER := 2
const LAYER_PEOPLE := 4
const LAYER_VEHICLES := 8

## This step's request; replaced by the rig or a test before each physics step.
var input: PlayerInput = PlayerInput.new()
## Heading the character faces, radians (0 = towards -Z, north).
var yaw: float = 0.0
## Horizontal speed actually moved in the last step, m/s (for the figure and the camera).
var speed: float = 0.0
## Multiplies the top running speed (fitness, later).
var run_scale: float = 1.0
## Multiplies the top running speed and gravity while a phone cheat is on (G-1452; 1 otherwise).
var power_scale: float = 1.0
var gravity_scale: float = 1.0
## Multiplies walking and running in flood water (G-1431; 1 when dry), set by the app.
var wade_scale: float = 1.0
## The vehicle being ridden, or null on foot.
var vehicle: Node3D = null
## Walking pace the figure shows while held by a vehicle's anchor (0 standing): a scripted walk,
## such as through a train's doorway (G-331).
var vehicle_gait: float = 0.0
var seat: Node3D = null
## False stops reading input (cutscenes, menus); gravity still applies.
var controls_enabled: bool = true
var figure: HumanFigure = null
## Scene height of the drawn ground under a scene point (`CityWorld.drawn_ground_y`, G-530):
## the body walks on the flat physics ground, the figure is drawn standing on the street's
## surface (verge, carriageway, footpath slab) up to FIGURE_LIFT_MAX above it.
var ground_lift: Callable = Callable()
const FIGURE_LIFT_MAX := 0.3
var _was_grounded: bool = true
## Jump buffer and coyote time (G-173).
var _jump := JumpState.new()
var _knock: Vector3 = Vector3.ZERO
## Off a vehicle: collisions come back after this physics frame (G-361), else -1.
var _solid_after: int = -1
## True while swimming (`begin_swim`).
var swimming: bool = false
## (from: Vector3, want: Vector2, dt: float) -> Vector3: where a swimmer at `from` (scene space)
## wanting to go `want` (unit or shorter, scene x and z) is after `dt` seconds.
var swim_mover: Callable = Callable()
var _swim_speed: float = 0.0
var _turn_bank: float = 0.0
var _last_fall_speed: float = 0.0
## The heading to keep facing while moving (radians), or NAN to face the way of travel (G-961):
## set by the fight to the locked enemy, so the player strafes and backs off facing them.
var face_yaw: float = NAN
## Crouched on the last step (G-964).
var crouched: bool = false

## The drawn body stays out of walls it slides along (G-1451, owner 7 Dec 2026: "my legs and arms are
## going inside the home"). Measured with `tests/tools/collision_audit.gd --mode=body`: the stride
## reaches 0.64 m ahead of the axis walking and 0.73 m running (the cylinder is 0.32 m), and the
## figure faced the stick, so pushed into a wall at 30-60 degrees it slid along it facing into it,
## mid-stride, the skin up to 0.28 m in the wall walking and 0.30 m running. Now, on the ground:
## - slid along a wall or a pole by the stick, the body is held off it by `clear_at(speed)` (0.26 m
##   walking, 0.36 m running) times how much the stick slides along it (pushed straight in, the
##   body still meets the wall: points by a wall stay reachable, `test_walk_bridges_and_stairs`,
##   `test_player`);
## - turned aside by a wall it faces the way it actually goes (at least TURN_ASIDE m/s).
## Not fixed: walking or running straight into a wall the stopping pose still reaches 0.11-0.17 m
## into it, as before (the gait's stop, not the body). Sensed at chest height (SENSE_FROM up, so
## steps and low things such as benches are not), on the world layer only (vehicles, people and
## fights are not: walking up to a car's door is the boarding's business).
## Off (`--no-keep-clear` on the command line, or false): as before (a before and after comparison).
static var keep_clear: bool = not OS.get_cmdline_user_args().has("--no-keep-clear")
const CLEAR := 0.06
const WALK_CLEAR := 0.2
const RUN_CLEAR := 0.1
## The sensing cylinder's radius: the body, the running clearance and a sprint step.
const SENSE := RADIUS + 0.55
## The sensing cylinder starts this high above the feet: walls and poles reach it, a stair or a ramp
## within SENSE of the body does not (a 45-degree flight rises 0.87 m in SENSE).
const SENSE_FROM := 0.9
const TURN_ASIDE := 0.3
var _clear_query: PhysicsShapeQueryParameters3D = null


## A jump press from outside `step` (the rig, between steps); same as `PlayerInput.jump`.
func press_jump() -> void:
	_jump.press()


func _init() -> void:
	collision_layer = LAYER_PLAYER
	collision_mask = LAYER_WORLD | LAYER_PEOPLE | LAYER_VEHICLES
	floor_max_angle = deg_to_rad(50.0)
	floor_snap_length = 0.3
	floor_stop_on_slope = true
	floor_constant_speed = true
	safe_margin = 0.01
	# A cylinder, not a capsule: its flat base can stand on a kerb's edge once lifted over it
	# (`_step_up`); a capsule's round base slid back off small steps.
	var shape := CylinderShape3D.new()
	shape.radius = RADIUS
	shape.height = HEIGHT
	var col := CollisionShape3D.new()
	col.name = "Body"
	col.shape = shape
	col.position = Vector3(0.0, HEIGHT * 0.5, 0.0)
	add_child(col)


func _ready() -> void:
	if figure == null:
		figure = HumanFigure.new()
		figure.name = "Figure"
		add_child(figure)
	# The player swims on the swim clips (G-2620), retargeted once the model stands.
	figure.wants_swim = true
	figure.rotation.y = 0.0


## Loads the player's model: a person from a manifest (`person` id), else the default model. A
## person is drawn at their own height within `PlayerCast.PLAYER_MIN..PLAYER_MAX` (G-1081); the
## collision cylinder stays HEIGHT. Called again, it swaps the figure's model (G-1080).
func load_figure(manifest_path: String = "", person: String = "") -> String:
	var path := PeopleManifest.DEFAULT_PLAYER
	var height := HEIGHT
	var gentle := false
	if manifest_path != "" and person != "":
		var m := PeopleManifest.open(manifest_path)
		path = m.model_path(person)
		if path == "":
			return "No person %s in %s." % [person, manifest_path]
		gentle = runs_gently(m, person)
		height = PlayerCast.player_height(m.height(person))
	var error := await figure.load_model(path, height)
	if error == "":
		figure.gentle_run = gentle
		long_skirt = gentle
	return error


## Sarees, veshtis and lungis jog instead of sprinting (G-627: the sprint threw the legs out of the cloth).
static func runs_gently(m: PeopleManifest, person: String) -> bool:
	return GaitStyle.wears_long_skirt(m.entry(person))


func is_on_foot() -> bool:
	return vehicle == null


## Dressed in a long skirt (`load_figure`): runs at SKIRT_RUN_SPEED at most.
var long_skirt: bool = false


func top_speed() -> float:
	return (SKIRT_RUN_SPEED if long_skirt else RUN_SPEED) * run_scale * power_scale


## Unit vector the player faces.
func facing() -> Vector3:
	return Vector3(-sin(yaw), 0.0, -cos(yaw))


func _physics_process(dt: float) -> void:
	if (swimming or vehicle != null) and figure != null:
		# No crouching or strafing in the water or a seat.
		figure.crouch_target = 0.0
		figure.strafe_target = 0.0
		crouched = false
	if swimming:
		_swim_step(input if controls_enabled else PlayerInput.new(), dt)
		return
	if vehicle != null:
		if seat != null:
			global_transform = seat.global_transform
		# Seated (or getting in and out): the figure poses itself on the seat it was given.
		if figure != null:
			figure.advance(dt, vehicle_gait, true)
		return
	if _solid_after >= 0:
		if Engine.get_physics_frames() <= _solid_after:
			# The step that carries the body from the seat to its feet: no movement of its own.
			if figure != null:
				figure.advance(dt, 0.0, true)
			return
		_make_solid()
	step(input if controls_enabled else PlayerInput.new(), dt)
	if figure != null:
		figure.rotation.y = yaw - rotation.y
		figure.position.y = _figure_lift()
		figure.turn_bank = _turn_bank
		# Crouch and strafe (G-961, G-964): the figure eases into them.
		figure.crouch_target = 1.0 if crouched else 0.0
		figure.strafe_target = 0.0 if is_nan(face_yaw) else 1.0
		figure.travel_angle = travel_angle(velocity.x, velocity.z, yaw)
		figure.advance(dt, speed, is_on_floor())


## The direction of travel (velocity `vx`, `vz`, scene metres a second) relative to heading `facing`,
## radians, + to the left (as yaw turns), in (-PI, PI]; 0 when barely moving (G-961).
static func travel_angle(vx: float, vz: float, facing: float) -> float:
	if vx * vx + vz * vz < 0.04:
		return 0.0
	return wrapf(atan2(-vx, -vz) - facing, -PI, PI)


## How far the figure stands above the body's feet: onto the drawn street surface.
func _figure_lift() -> float:
	if not ground_lift.is_valid():
		return 0.0
	return clampf(float(ground_lift.call(global_position)) - global_position.y, 0.0, FIGURE_LIFT_MAX)


## One fixed step of movement (also called directly by tests).
func step(i: PlayerInput, dt: float) -> void:
	var magnitude := minf(1.0, i.move.length())
	crouched = i.crouch
	var facing_target := not is_nan(face_yaw)
	var running := (magnitude > RUN_THRESHOLD or (i.run and magnitude >= 0.08)) and not crouched
	var target := 0.0
	if magnitude >= 0.08:
		target = top_speed() if running else WALK_SPEED * minf(1.0, magnitude / RUN_THRESHOLD)
		if crouched:
			target = CROUCH_SPEED * minf(1.0, magnitude / RUN_THRESHOLD)
		elif facing_target:
			target = minf(target, STRAFE_SPEED)
		target *= wade_scale
	var dir := Vector3.ZERO
	if target > 0.0:
		var s := sin(i.camera_yaw)
		var c := cos(i.camera_yaw)
		dir = Vector3(i.move.x * c - i.move.y * s, 0.0, -i.move.x * s - i.move.y * c) / magnitude
	var grounded := is_on_floor()
	var blend := minf(1.0, RESPONSE * (1.0 if grounded else AIR_CONTROL) * dt)
	velocity.x += (dir.x * target - velocity.x) * blend
	velocity.z += (dir.z * target - velocity.z) * blend
	if i.jump:
		_jump.press()
	if _jump.tick(dt, grounded):
		velocity.y = JUMP_SPEED
		if figure != null:
			figure.play_jump()
		jumped.emit()
	elif grounded:
		velocity.y = 0.0
	else:
		velocity.y = maxf(-MAX_FALL, velocity.y - GRAVITY * gravity_scale * dt)
	if _knock != Vector3.ZERO:
		velocity += _knock
		_knock = Vector3.ZERO
	var held := keep_clear and grounded and _hold_off_walls(dt, dir)
	var before := global_position
	var wanted := Vector3(velocity.x, 0.0, velocity.z) * dt
	# On the ground, move_and_slide snaps to it (floor_snap_length) unless jumping.
	move_and_slide()
	if grounded and velocity.y <= 0.0 and wanted.length() > 0.0005:
		_step_up(before, wanted)
	var moved := global_position - before
	speed = Vector2(moved.x, moved.z).length() / dt
	var now := is_on_floor()
	if now and not _was_grounded:
		if figure != null:
			figure.add_landing_impact(_last_fall_speed)
		landed.emit()
	_last_fall_speed = -velocity.y if not now else 0.0
	_was_grounded = now
	var turn_k := 1.0 - exp(-TURN_RATE * dt)
	var bank_k := 1.0 - exp(-9.0 * dt)
	if facing_target:
		# Facing the target whatever the stick says: no banking, the figure strafes (G-961).
		yaw = wrapf(yaw + wrapf(face_yaw - yaw, -PI, PI) * turn_k, -PI, PI)
		_turn_bank = lerpf(_turn_bank, 0.0, bank_k)
	elif target > 0.0:
		var face := dir
		if keep_clear and (held or is_on_wall()) and speed > TURN_ASIDE:
			# Turned aside by a wall: face the way it goes, not into the wall (G-1451).
			var along := Vector3(moved.x, 0.0, moved.z)
			if along.length_squared() > 1e-8:
				face = along.normalized()
		var wanted_yaw := atan2(-face.x, -face.z)
		var turn_delta := wrapf(wanted_yaw - yaw, -PI, PI)
		yaw = wrapf(yaw + turn_delta * turn_k, -PI, PI)
		var speed_share := clampf(speed / maxf(RUN_SPEED, 1.0), 0.0, 1.0)
		var want_bank := clampf(turn_delta * 0.25 * speed_share, -0.14, 0.14)
		_turn_bank = lerpf(_turn_bank, want_bank, bank_k)
	else:
		_turn_bank = lerpf(_turn_bank, 0.0, bank_k)


## Takes out of this step's velocity what would bring the body nearer than its clearance to a wall
## or a pole it slides along (G-1451). A cylinder SENSE wide round the body (chest height up) finds
## the nearest such point; the gap is measured straight out from it, so a slanting approach is held
## as far off as a square one. `wish` is the stick's direction. True when held.
func _hold_off_walls(dt: float, wish: Vector3) -> bool:
	var spd := Vector2(velocity.x, velocity.z).length()
	if spd < 0.05 or wish == Vector3.ZERO or not is_inside_tree():
		return false
	if _clear_query == null:
		var shape := CylinderShape3D.new()
		shape.radius = SENSE
		shape.height = HEIGHT - SENSE_FROM
		_clear_query = PhysicsShapeQueryParameters3D.new()
		_clear_query.shape = shape
		_clear_query.collision_mask = LAYER_WORLD
		_clear_query.exclude = [get_rid()]
	var axis := global_position
	_clear_query.transform = Transform3D(Basis.IDENTITY, axis + Vector3(0.0, SENSE_FROM + (HEIGHT - SENSE_FROM) * 0.5, 0.0))
	var info := get_world_3d().direct_space_state.get_rest_info(_clear_query)
	if info.is_empty():
		return false
	var n: Vector3 = info["normal"]
	if absf(n.y) > 0.4:
		return false
	# Out from the nearest point, not along its face's normal: a door jamb's front face points back at
	# a walker heading through the doorway beside it.
	var p: Vector3 = info["point"]
	var out := Vector3(axis.x - p.x, 0.0, axis.z - p.z)
	var dist := out.length()
	n = out / dist if dist > 1e-3 else Vector3(n.x, 0.0, n.z).normalized()
	var gap := dist - RADIUS
	if gap < -0.02:
		# Inside the cylinder's own reach: over the head (a stair's underside, a deck's edge), not
		# beside it; `move_and_slide` deals with it.
		return false
	# Only a slide along it is held off (pushed straight in, the body meets the wall as before).
	var along := sqrt(maxf(0.0, 1.0 - pow(wish.x * n.x + wish.z * n.z, 2.0)))
	var keep := clear_at(spd) * minf(1.0, 2.0 * along)
	if gap > keep + spd * dt:
		return false
	var into := -(velocity.x * n.x + velocity.z * n.z)
	if into <= 0.0:
		return true
	var allowed := maxf(0.0, gap - keep) / dt
	if into > allowed:
		velocity.x += n.x * (into - allowed)
		velocity.z += n.z * (into - allowed)
	return true


## How far off a wall the body sliding along it is held at a speed: CLEAR (the idle arms reach
## 0.06-0.08 m past the cylinder), CLEAR + WALK_CLEAR by walking speed (the stride reaches 0.64 m
## ahead of the axis), up to CLEAR + WALK_CLEAR + RUN_CLEAR running (0.73-0.78 m). Measured with
## `collision_audit.gd --mode=body` (G-1451).
static func clear_at(spd: float) -> float:
	return CLEAR + WALK_CLEAR * clampf(spd / WALK_SPEED, 0.0, 1.0) + RUN_CLEAR * clampf((spd - WALK_SPEED) / (RUN_SPEED - WALK_SPEED), 0.0, 1.0)


## Climbs a kerb or step (at most STEP_HEIGHT) that stopped this step's move: up, across, down.
func _step_up(before: Vector3, wanted: Vector3) -> void:
	var moved := global_position - before
	var short := Vector2(wanted.x - moved.x, wanted.z - moved.z)
	if short.length() < wanted.length() * 0.3:
		return
	var from := Transform3D(global_basis, before)
	var up := Vector3(0.0, STEP_HEIGHT, 0.0)
	if test_move(from, up):
		return
	var raised := from.translated(up)
	# A step at least a little deep: the whole move has to fit up there. At a walk one step's move
	# is 2 cm: the flat base then reached barely past a mesh step's edge, the cast down met the
	# edge, not the top, and its normal (about 60 degrees) refused the step, so a 2 cm lip of
	# mesh faces stopped a walker dead (G-881). The step is taken at least STEP_REACH deep.
	var across := Vector3(wanted.x, 0.0, wanted.z)
	if across.length() < STEP_REACH:
		across = across.normalized() * STEP_REACH
	if test_move(raised, across):
		return
	var over := raised.translated(across)
	var hit := KinematicCollision3D.new()
	if not test_move(over, -up - Vector3(0.0, 0.05, 0.0), hit):
		return
	if hit.get_normal().angle_to(Vector3.UP) > floor_max_angle:
		return
	var rise := STEP_HEIGHT - hit.get_travel().length()
	if rise <= 0.01:
		return
	global_position = over.origin + hit.get_travel()
	velocity.y = 0.0
	apply_floor_snap()


## A push (a blow, a bump), m/s, added on the next step.
func knock(push: Vector3) -> void:
	_knock += push


## Puts the player back at a known place (fell out of the world, restart).
func respawn(feet: Vector3, facing_yaw: float) -> void:
	global_position = feet
	velocity = Vector3.ZERO
	yaw = facing_yaw
	speed = 0.0


## Off the player's feet into a vehicle: no collision or movement; the body follows `at` (a
## seat node) until `exit_vehicle`. The figure stays shown for the vehicle to pose or hide.
func enter_vehicle(ride: Node3D, at: Node3D) -> void:
	if vehicle != null:
		return
	vehicle = ride
	seat = at
	_solid_after = -1
	if figure != null:
		figure.position.y = 0.0
	input = PlayerInput.new()
	velocity = Vector3.ZERO
	speed = 0.0
	collision_layer = 0
	collision_mask = 0
	entered_vehicle.emit(ride)


## Back on foot at `feet`, facing `facing_yaw`.
##
## The body is kinematic, and Jolt moves a kinematic body to a transform set from code by sweeping
## there within one step (`MoveKinematic`): solid at once, it would travel from the seat, inside
## the vehicle's box, to the feet at tens of m/s and shove the vehicle (a car got 82 m/s, G-361).
## So the body becomes solid one physics step after it is put on its feet; `solid_now` (a crash
## throw, which passes through its own vehicle by a collision exception) skips the wait.
func exit_vehicle(feet: Vector3, facing_yaw: float, solid_now: bool = false) -> void:
	if vehicle == null:
		return
	var ride := vehicle
	vehicle = null
	seat = null
	global_basis = Basis.IDENTITY
	input = PlayerInput.new()
	respawn(feet, facing_yaw)
	if solid_now:
		_make_solid()
	else:
		_solid_after = Engine.get_physics_frames()
	exited_vehicle.emit(ride)


## Collides with the world, people and vehicles again.
func _make_solid() -> void:
	_solid_after = -1
	collision_layer = LAYER_PLAYER
	collision_mask = LAYER_WORLD | LAYER_PEOPLE | LAYER_VEHICLES


## Collides now, or waits for the step after leaving a vehicle (G-361).
func is_solid() -> bool:
	return collision_layer != 0


## Into the water at `at` (scene space, on the surface): no collision, no gravity, the figure sinks
## to its chest and leans forward.
func begin_swim(at: Vector3) -> void:
	if swimming or vehicle != null:
		return
	swimming = true
	_solid_after = -1
	collision_layer = 0
	collision_mask = 0
	velocity = Vector3.ZERO
	_swim_speed = 0.0
	global_position = at
	if figure != null:
		figure.swimming = true
		_place_swimmer()
	swim_started.emit()


## Out of the water onto `feet`, facing `facing_yaw`; solid again after one physics step (as getting
## out of a vehicle, G-361).
func end_swim(feet: Vector3, facing_yaw: float) -> void:
	if not swimming:
		return
	swimming = false
	if figure != null:
		figure.swimming = false
		figure.position.y = 0.0
		figure.rotation.x = 0.0
	global_basis = Basis.IDENTITY
	respawn(feet, facing_yaw)
	_solid_after = Engine.get_physics_frames()
	swim_ended.emit()


## One fixed step in the water: the stick moves the body on the surface where `swim_mover` lets it.
func _swim_step(i: PlayerInput, dt: float) -> void:
	var dir := Vector2.ZERO
	if i.move.length() >= 0.08:
		var s := sin(i.camera_yaw)
		var c := cos(i.camera_yaw)
		dir = Vector2(i.move.x * c - i.move.y * s, -i.move.x * s - i.move.y * c).limit_length(1.0)
	var want_speed := dir.length()
	_swim_speed += (want_speed - _swim_speed) * minf(1.0, SWIM_RESPONSE * dt)
	var before := global_position
	if swim_mover.is_valid():
		var to: Variant = swim_mover.call(before, dir, dt)
		if to is Vector3 and swimming:
			global_position = to as Vector3
	var moved := global_position - before
	speed = Vector2(moved.x, moved.z).length() / maxf(dt, 0.0001)
	if dir != Vector2.ZERO:
		var wanted_yaw := atan2(-dir.x, -dir.y)
		yaw += wrapf(wanted_yaw - yaw, -PI, PI) * minf(1.0, TURN_RATE * 0.5 * dt)
		yaw = wrapf(yaw, -PI, PI)
	if figure != null and swimming:
		figure.rotation.y = yaw - rotation.y
		# The swim clips (G-2620): treading water still, the crawl moving; the speed picks the blend.
		figure.advance(dt, minf(speed, 1.6), true)
		_place_swimmer()


## The figure in the water: on the swim clips, its feet `HumanFigure.swim_drop` under the surface
## (the crawl's back at it, treading its chin), the clips lay the body down; without them (a model
## still loading) the old upright lean, SWIM_DROP down.
func _place_swimmer() -> void:
	if figure.can_swim():
		figure.position.y = -figure.swim_drop()
		figure.rotation.x = 0.0
	else:
		figure.position.y = -SWIM_DROP
		figure.rotation.x = -SWIM_LEAN
