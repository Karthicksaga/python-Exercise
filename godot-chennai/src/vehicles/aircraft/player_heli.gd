class_name PlayerHeli
extends CharacterBody3D
## The helicopter the player flies (decision G-1502): a kinematic body with the manifest's boxes
## (fuselage, tail boom, fin, skids; the rotor disc is checked apart, `rotor_strike`) moved by
## `HeliFlight` with `move_and_slide`, the `HeliModel` tilted on it for the eye, and the hits it
## meets judged (`HeliFlight.impact`): a hard landing or a wall is felt (`bumped`), a crash ends the
## flight (`crashed`): the main rotor is thrown off (`HeliModel.break_rotor`), the body bounces off
## what it hit and falls, spinning and tipping over (`HeliCrashFall`), and once it lies on the ground
## `wreck_down` asks for the explosion and the fire (the wiring's). Its pilot's seat is `seat` (the player rides it through
## `PlayerController.enter_vehicle`). Inputs are set by `FlightWiring`: `stick`, `lift`,
## `flight.engine_on`. Scene positions; it joins `WorldOrigin.GROUP` like the parked vehicles.

## The crash fall (by path: usable before the class cache knows `HeliCrashFall`).
const CrashFall := preload("res://src/vehicles/aircraft/heli_crash_fall.gd")

signal bumped(strength: float)
signal crashed(at: Vector3, speed: float)
## The crashed helicopter has come down and lies still (scene point): it blows up and burns there.
signal wreck_down(at: Vector3)
signal landed
signal lifted_off

## The manifest's collision boxes (`assets/aircraft/helicopter.json`: fuselage, tail boom, fin,
## skids), centre then half size, copied here because the export leaves that JSON out of the APK
## (`test_player_heli` checks they still match it).
const MANIFEST := "res://assets/aircraft/helicopter.json"
const BOXES: Array[Vector3] = [
	Vector3(0.0, 1.35, -0.4), Vector3(0.85, 0.8, 2.2),
	Vector3(0.0, 1.85, 4.6), Vector3(0.25, 0.3, 2.4),
	Vector3(0.0, 2.2, 6.8), Vector3(0.1, 0.6, 0.6),
	Vector3(0.0, 0.3, 0.0), Vector3(1.2, 0.3, 1.8),
]
## The rotor disc (the manifest's `collision` cylinder) and how often it is checked in flight.
const ROTOR_RADIUS := 5.35
const ROTOR_Y := 2.78
const ROTOR_EVERY := 0.1
## Faster than this (m/s) a rotor touching anything is a crash; slower it is held off (a nudge): a
## slow drift into a wall is forgiven on a phone, as a wall met under `HeliFlight.WALL_HARD` is.
const ROTOR_CRASH_FROM := 4.0
## The pilot's seat (`seat_pilot` in helicopter.glb: the hips) and the cyclic's grip, model frame;
## the seated figure's hips above its own origin (as `PlayerRiderLink.HIP_HEIGHT`).
const SEAT_PILOT := Vector3(0.38, 1.05, -1.0)
const GRIP_CYCLIC := Vector3(0.38, 1.1, -1.38)
const HIP_HEIGHT := 0.92
## Where the pilot steps out: beside the right front door, on the ground (model frame).
const EXIT_POINT := Vector3(2.0, 0.0, -1.1)
## A wreck lying on its side is lifted this much (times the roll's sine) so the cabin's side, not
## its middle, is on the ground.
const WRECK_LIFT := 0.6

var flight := HeliFlight.new()
var model: HeliModel = null
## The pilot's seat (hips), moved with the body; the player's anchor while flying.
var seat: Node3D = null
var stick := Vector2.ZERO
var lift := 0.0
## Metres above the ground under it (INF when no ground has loaded there).
var agl := INF
## Scene y of the drawn ground under a scene point (fallback floor where no collider has loaded),
## or invalid.
var ground_y: Callable = Callable()
## Wrecked: it neither flies nor offers a seat until put back on its pad.
var wrecked := false
var _rotor_clock := 0.0
var _rotor_shape := CylinderShape3D.new()
var _was_grounded := true
## The last impact judged (tests): {kind, into}.
var last_impact: Dictionary = {}
## The crash's fall (bounce, tumble, down).
var fall: CrashFall = CrashFall.new()


static func create(near_lod: int, paint: Color) -> PlayerHeli:
	var h := PlayerHeli.new()
	h.name = "PlayerHeli"
	h.collision_layer = PhysicsLayers.VEHICLES
	# Parked, its processing is off; its body stays solid (G-1966: the player walked through it).
	h.disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE
	h.collision_mask = PhysicsLayers.WORLD | PhysicsLayers.VEHICLES
	h.floor_max_angle = deg_to_rad(28.0)
	h.floor_snap_length = 0.3
	h.motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED
	h.safe_margin = 0.04
	for i in range(0, BOXES.size(), 2):
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = BOXES[i + 1] * 2.0
		cs.shape = box
		cs.position = BOXES[i]
		h.add_child(cs)
	h._rotor_shape.radius = ROTOR_RADIUS
	h._rotor_shape.height = 0.3
	h.model = HeliModel.make(near_lod, paint)
	if h.model != null:
		h.model.power = 0.0
		h.add_child(h.model)
	# The rider's anchor is the feet of a figure whose hips sit on the pilot's seat.
	h.seat = Node3D.new()
	h.seat.name = "Seat"
	h.seat.position = SEAT_PILOT - Vector3(0.0, HIP_HEIGHT, 0.0)
	# On the model, so the pilot tilts with the cabin.
	if h.model != null:
		h.model.add_child(h.seat)
	else:
		h.add_child(h.seat)
	h.add_to_group(WorldOrigin.GROUP)
	return h


## The pilot's seated pose: hips on `seat_pilot`, both hands on the cyclic between the knees
## (`grip_cyclic`, 38 cm ahead of the hips), feet on the pedals.
static func pilot_pose() -> SeatPose:
	var grip := GRIP_CYCLIC - SEAT_PILOT
	return SeatPose.driver(HIP_HEIGHT, 0.06, Vector3(0.1, grip.y + 0.04, grip.z + 0.02), Vector3(0.16, -0.78, -0.56), 0.25)


## On the pad (scene point on the ground), facing `heading`; stopped, engine off.
func park(at: Vector3, heading: float) -> void:
	global_transform = Transform3D(Basis(Vector3.UP, heading), at)
	velocity = Vector3.ZERO
	flight.velocity = Vector3.ZERO
	flight.yaw = heading
	flight.yaw_rate = 0.0
	flight.grounded = true
	flight.engine_on = false
	flight.power = 0.0
	flight.pitch = 0.0
	flight.roll = 0.0
	stick = Vector2.ZERO
	lift = 0.0
	wrecked = false
	fall.reset()
	visible = true
	collision_layer = PhysicsLayers.VEHICLES
	_was_grounded = true
	if model != null:
		model.restore()
		model.power = 0.0
		model.rotation = Vector3.ZERO
		model.position = Vector3.ZERO
	reset_physics_interpolation()


func speed() -> float:
	return velocity.length()


func _physics_process(dt: float) -> void:
	if wrecked:
		_wreck_step(dt)
		return
	_measure_agl()
	var want := flight.step(dt, stick, lift, agl)
	var before := want
	velocity = want
	move_and_slide()
	if global_position.y < _floor_y() - 0.02:
		# Over ground with no collider yet (a chunk still loading): the drawn ground holds it.
		global_position.y = _floor_y()
		velocity.y = 0.0
		_judge(maxf(0.0, -before.y), true, Vector3.UP, before)
		flight.grounded = true
	else:
		flight.grounded = is_on_floor()
		_judge_collisions(before)
	if wrecked:
		return
	flight.velocity = velocity
	rotation = Vector3(0.0, flight.yaw, 0.0)
	if model != null:
		# The model turns its rotors itself, once a drawn frame (`HeliModel._process`).
		model.rotation = Vector3(-flight.pitch, 0.0, -flight.roll)
		model.power = flight.power
	if flight.grounded and not _was_grounded:
		landed.emit()
	elif not flight.grounded and _was_grounded:
		lifted_off.emit()
	_was_grounded = flight.grounded
	_rotor_clock -= dt
	if _rotor_clock <= 0.0 and not flight.grounded:
		_rotor_clock = ROTOR_EVERY
		if rotor_strike():
			if before.length() > ROTOR_CRASH_FROM:
				var flat := Vector3(before.x, 0.0, before.z)
				_crash(before.length(), -flat.normalized() if flat.length() > 0.1 else Vector3.ZERO, false, before)
			else:
				# A gentle touch: pushed back the way it came.
				global_position -= Vector3(before.x, 0.0, before.z).normalized() * 0.3
				flight.velocity = Vector3.ZERO
				bumped.emit(0.2)


func _floor_y() -> float:
	if ground_y.is_valid():
		return float(ground_y.call(global_position))
	return -INF


func _measure_agl() -> void:
	var space := get_world_3d().direct_space_state if is_inside_tree() else null
	agl = INF
	if space != null:
		var from := global_position + Vector3(0.0, 0.2, 0.0)
		var q := PhysicsRayQueryParameters3D.create(from, from - Vector3(0.0, 600.0, 0.0), PhysicsLayers.WORLD)
		q.exclude = [get_rid()]
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			agl = global_position.y - (hit["position"] as Vector3).y
	var fy := _floor_y()
	if fy != -INF:
		agl = minf(agl, global_position.y - fy) if agl != INF else global_position.y - fy


func _judge_collisions(before: Vector3) -> void:
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		var n := c.get_normal()
		var into := -before.dot(n)
		if into <= 0.0:
			continue
		var on_floor := n.dot(Vector3.UP) > cos(floor_max_angle)
		_judge(into, on_floor, n, before)
		if wrecked:
			return


func _judge(into: float, on_floor: bool, normal: Vector3, before: Vector3) -> void:
	var kind := HeliFlight.impact(into, on_floor)
	if kind == &"none":
		return
	last_impact = {"kind": kind, "into": into}
	if kind == &"crash":
		_crash(into, normal, on_floor, before)
	else:
		bumped.emit(clampf(into / HeliFlight.CRASH_SPEED, 0.2, 1.0))


## The rotor disc touches the world (a wall, a tree, a pole).
func rotor_strike() -> bool:
	if not is_inside_tree():
		return false
	var space := get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _rotor_shape
	q.transform = Transform3D(Basis.IDENTITY, global_position + Vector3(0.0, ROTOR_Y, 0.0))
	q.collision_mask = PhysicsLayers.WORLD
	q.exclude = [get_rid()]
	return not space.intersect_shape(q, 1).is_empty()


func _crash(speed_into: float, normal: Vector3, on_ground: bool, before: Vector3) -> void:
	if wrecked:
		return
	wrecked = true
	flight.engine_on = false
	flight.power = 0.0
	# It rolls over away from the wall's side it met (or to the right).
	var side := signf(global_basis.x.dot(normal)) if normal.length_squared() > 0.01 else 1.0
	if side == 0.0:
		side = 1.0
	fall.start(before, normal, on_ground, side)
	velocity = fall.velocity
	flight.velocity = velocity
	if model != null:
		var away := global_basis.x * side
		if normal.length_squared() > 0.01:
			away = (away + Vector3(normal.x, 0.0, normal.z) * 0.6)
		model.break_rotor(away, _floor_y() if ground_y.is_valid() else global_position.y - (agl if agl != INF else 0.0))
	last_impact = {"kind": &"crash", "into": speed_into}
	crashed.emit(global_position, speed_into)
	if fall.down():
		wreck_down.emit(global_position)


## Where the model's point `local` (its own frame) will be once the wreck has settled, in this body's
## frame (the fire on the engine bay, placed as it comes down).
func wreck_point(local: Vector3) -> Vector3:
	var rest := fall.rest_rotation()
	var t := Transform3D(Basis.from_euler(rest), Vector3(0.0, WRECK_LIFT * sin(absf(rest.z)), 0.0))
	return t * local


## True once the crashed helicopter lies still (its physics may stop).
func settled() -> bool:
	return wrecked and fall.settled()


## The wreck's fall: bounced off what it hit, falling and tumbling (drawn), down on the ground.
func _wreck_step(dt: float) -> void:
	if not fall.active() or fall.settled():
		return
	velocity = fall.step(dt, is_on_floor())
	move_and_slide()
	var fy := _floor_y()
	if fy != -INF and global_position.y < fy - 0.02:
		global_position.y = fy
		velocity = Vector3.ZERO
		if not fall.down():
			fall.step(0.0, true)
	flight.velocity = velocity
	flight.grounded = fall.down()
	if model != null:
		model.rotation = Vector3(-fall.pitch, fall.yaw, -fall.roll)
		# Rolled about its ground point, the cabin's side would sink: it lies on it instead.
		model.position.y = WRECK_LIFT * sin(absf(fall.roll))
	if fall.just_down():
		wreck_down.emit(global_position)
