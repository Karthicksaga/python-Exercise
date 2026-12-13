class_name PlayerPlane
extends CharacterBody3D
## An aeroplane body (decision G-2002; contract `docs/airport_contract.md` Part A): a kinematic body
## with the manifest's collision shapes plus one gear box it stands on, moved by `PlaneFlight` with
## `move_and_slide`, the `PlaneModel` pitched and banked on it for the eye. The flight model judges
## the ground (touchdown, hard landing, crash by sink rate, gear, bank); this body judges everything
## else it meets: a wall, a building or a tree at `WALL_CRASH` m/s or more is a crash (`crashed`),
## from `WALL_BUMP` a bump. `open_doors` swings the doors (`door_changed`). Its pilot's seat is
## `seat` (on the model, so the pilot pitches with the cabin). Inputs (set by the wiring or an
## `PlaneAutopilot`): `stick`, `rudder`, and `flight.throttle`, `flaps`, `gear_down`, `brakes`,
## `engine_on`. Scene positions; it joins `WorldOrigin.GROUP` like the parked vehicles.
##
## The collision shapes stay level with the body (only the drawn model pitches and banks), as on
## `PlayerHeli`; the airliner's gear box stays when the gear is up (the flight model judges a
## belly landing all the same).

signal bumped(strength: float)
signal crashed(at: Vector3, speed: float)
signal landed
signal lifted_off
signal door_changed(open: bool)

## The manifests' collision shapes (`assets/aircraft/*.json`), copied because the export leaves
## those JSONs out of the APK (`test_player_plane` checks they still match): boxes as centre then
## half size; the airliner's fuselage capsule as centre, (radius, height, 0).
const LIGHT_MANIFEST := "res://assets/aircraft/light_aircraft.json"
const AIRLINER_MANIFEST := "res://assets/aircraft/airliner.json"
const LIGHT_BOXES: Array[Vector3] = [
	Vector3(0.0, 1.35, 1.6), Vector3(0.55, 0.55, 4.0),
	Vector3(0.0, 2.05, -0.2), Vector3(5.5, 0.1, 0.75),
	Vector3(0.0, 1.9, 5.0), Vector3(1.7, 0.6, 0.5),
]
const AIRLINER_BOXES: Array[Vector3] = [
	Vector3(0.0, 2.6, -1.0), Vector3(17.0, 0.4, 3.0),
	Vector3(0.0, 8.0, 17.0), Vector3(0.4, 3.6, 2.8),
	Vector3(0.0, 4.5, 17.0), Vector3(6.2, 0.3, 1.8),
]
const AIRLINER_CAPSULE: Array[Vector3] = [Vector3(0.0, 3.55, 2.0), Vector3(1.97, 36.0, 0.0)]
## Not in the manifests: a box around the wheels so the body stands on its gear (its bottom on the
## origin's plane, the ground), centre then half size.
const LIGHT_GEAR_BOX: Array[Vector3] = [Vector3(0.0, 0.4, -0.75), Vector3(1.4, 0.4, 1.0)]
const AIRLINER_GEAR_BOX: Array[Vector3] = [Vector3(0.0, 0.75, -6.3), Vector3(4.8, 0.75, 7.0)]
## Pilot's seat (the GLBs' `seat_pilot` / `seat_captain`: the hips) and yoke grip, model frame;
## the seated figure's hips above its own origin (as `PlayerRiderLink.HIP_HEIGHT`).
const LIGHT_SEAT := Vector3(-0.27, 1.2, -0.55)
const LIGHT_GRIP := Vector3(-0.27, 1.45, -1.05)
const AIRLINER_SEAT := Vector3(-0.45, 3.3, -14.0)
const AIRLINER_GRIP := Vector3(-0.45, 3.45, -14.5)
const HIP_HEIGHT := 0.92
## Walls: at or above this speed into them (m/s) a crash, from `WALL_BUMP` a bump.
const WALL_CRASH := 8.0
const WALL_BUMP := 2.5
## Doors open and shut only when stopped (m/s).
const DOOR_MAX_SPEED := 1.0

var flight: PlaneFlight = PlaneFlight.for_type(&"light")
var model: PlaneModel = null
## The pilot's seat (the figure's feet anchor), on the model.
var seat: Node3D = null
var stick := Vector2.ZERO
var rudder := 0.0
## Metres above the ground under it (INF when no ground has loaded there).
var agl := INF
## Scene y of the drawn ground under a scene point (fallback floor where no collider has loaded).
var ground_y: Callable = Callable()
var wrecked := false
var doors_open := false
## 0 shut .. 1 open.
var door_amount := 0.0
## The last impact judged (tests): {kind, into}.
var last_impact: Dictionary = {}


## A plane of `type` (&"light", &"airliner"); `paint` for the light aircraft; `near_lod` as
## `HeliModel` (1 on phones). The model is left out when its scenes are not loaded.
static func create(type: StringName, paint: Color, near_lod: int = 0) -> PlayerPlane:
	var p := PlayerPlane.new()
	p.name = "PlayerPlane"
	p.flight = PlaneFlight.for_type(type)
	p.collision_layer = PhysicsLayers.VEHICLES
	p.collision_mask = PhysicsLayers.WORLD | PhysicsLayers.VEHICLES
	p.floor_max_angle = deg_to_rad(20.0)
	p.floor_snap_length = 0.3
	p.motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED
	p.safe_margin = 0.04
	var airliner := type == &"airliner"
	var boxes: Array[Vector3] = AIRLINER_BOXES.duplicate() if airliner else LIGHT_BOXES.duplicate()
	boxes.append_array(AIRLINER_GEAR_BOX if airliner else LIGHT_GEAR_BOX)
	for i in range(0, boxes.size(), 2):
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = boxes[i + 1] * 2.0
		cs.shape = box
		cs.position = boxes[i]
		p.add_child(cs)
	if airliner:
		var cs := CollisionShape3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = AIRLINER_CAPSULE[1].x
		cap.height = AIRLINER_CAPSULE[1].y
		cs.shape = cap
		cs.position = AIRLINER_CAPSULE[0]
		cs.rotation = Vector3(PI * 0.5, 0.0, 0.0)
		p.add_child(cs)
	p.model = PlaneModel.make(type, near_lod, paint)
	if p.model != null:
		p.add_child(p.model)
	p.seat = Node3D.new()
	p.seat.name = "Seat"
	p.seat.position = (AIRLINER_SEAT if airliner else LIGHT_SEAT) - Vector3(0.0, HIP_HEIGHT, 0.0)
	if p.model != null:
		p.model.add_child(p.seat)
	else:
		p.add_child(p.seat)
	p.add_to_group(WorldOrigin.GROUP)
	return p


## The pilot's seated pose: hips on the seat, both hands on the yoke ahead, feet on the pedals.
func pilot_pose() -> SeatPose:
	var airliner := flight.type == &"airliner"
	var grip := (AIRLINER_GRIP - AIRLINER_SEAT) if airliner else (LIGHT_GRIP - LIGHT_SEAT)
	return SeatPose.driver(HIP_HEIGHT, 0.06, Vector3(0.18, grip.y + 0.04, grip.z + 0.05), Vector3(0.16, -0.78, -0.6), 0.2)


## Stands it at `at` (scene point on the ground) with yaw `heading_rad` (radians about +Y, as
## `PlayerHeli.park`; from a heading in degrees use `PlaneFlight.yaw_for_heading`): stopped, engine
## off, flaps up, gear down, parking brake on, doors shut.
func park(at: Vector3, heading_rad: float) -> void:
	global_transform = Transform3D(Basis(Vector3.UP, heading_rad), at)
	velocity = Vector3.ZERO
	var f := flight
	f.velocity = Vector3.ZERO
	f.yaw = heading_rad
	f.pitch = 0.0
	f.roll = 0.0
	f.on_ground = true
	f.engine_on = false
	f.throttle = 0.0
	f.thrust_level = 0.0
	f.flaps = 0
	f.flap_position = 0.0
	f.gear_down = true
	f.gear_position = 1.0
	f.brakes = 1.0
	f.stalled = false
	f.stall_warning = false
	f.crashed = false
	stick = Vector2.ZERO
	rudder = 0.0
	wrecked = false
	visible = true
	last_impact = {}
	door_amount = 0.0
	doors_open = false
	if model != null:
		model.rotation = Vector3.ZERO
		model.set_door(0.0)
	reset_physics_interpolation()


func speed() -> float:
	return velocity.length()


## Opens or shuts the doors (they swing over `PlaneModel.DOOR_TIME`); only on the ground and
## stopped. Emits `door_changed` when the command is taken. Returns whether it was.
func open_doors(open: bool) -> bool:
	if open == doors_open:
		return true
	if wrecked or not flight.on_ground or flight.ground_speed() > DOOR_MAX_SPEED:
		return false
	doors_open = open
	door_changed.emit(open)
	return true


func _physics_process(dt: float) -> void:
	_doors(dt)
	if wrecked:
		return
	_measure_agl()
	var want := flight.step(dt, stick, rudder, agl)
	match flight.last_event:
		&"crash":
			_crash(flight.last_sink)
			return
		&"hard_landing":
			last_impact = {"kind": &"hard", "into": flight.last_sink}
			bumped.emit(clampf(flight.last_sink / flight.crash_sink, 0.3, 1.0))
			landed.emit()
		&"touchdown":
			landed.emit()
		&"takeoff":
			lifted_off.emit()
	velocity = want
	move_and_slide()
	var fy := _floor_y()
	if fy != -INF and global_position.y < fy - 0.02:
		# Over ground with no collider yet (a chunk still loading): the drawn ground holds it.
		global_position.y = fy
	_judge_collisions(want)
	if wrecked:
		return
	rotation = Vector3(0.0, flight.yaw, 0.0)
	if model != null:
		model.rotation = Vector3(flight.pitch, 0.0, -flight.roll)
		model.animate(dt, flight, stick, rudder)


func _doors(dt: float) -> void:
	var want := 1.0 if doors_open else 0.0
	if is_equal_approx(door_amount, want):
		return
	door_amount = move_toward(door_amount, want, dt / PlaneModel.DOOR_TIME)
	if model != null:
		model.set_door(door_amount)


func _floor_y() -> float:
	if ground_y.is_valid():
		return float(ground_y.call(global_position))
	return -INF


func _measure_agl() -> void:
	var space := get_world_3d().direct_space_state if is_inside_tree() else null
	agl = INF
	if space != null:
		var from := global_position + Vector3(0.0, 0.2, 0.0)
		var q := PhysicsRayQueryParameters3D.create(from, from - Vector3(0.0, 1200.0, 0.0), PhysicsLayers.WORLD)
		q.exclude = [get_rid()]
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			agl = maxf(0.0, global_position.y - (hit["position"] as Vector3).y)
	var fy := _floor_y()
	if fy != -INF:
		agl = minf(agl, global_position.y - fy) if agl != INF else global_position.y - fy


func _judge_collisions(before: Vector3) -> void:
	var walled := false
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		var n := c.get_normal()
		var into := -before.dot(n)
		if into <= 0.0:
			continue
		var floor_like := n.dot(Vector3.UP) > cos(floor_max_angle)
		if floor_like:
			# The ground under the gear is the flight model's to judge; a fast drop onto a roof
			# that the height ray missed (under a wing) is a crash.
			if not flight.on_ground and into >= flight.crash_sink:
				_crash(into)
				return
			continue
		walled = true
		if into >= WALL_CRASH:
			_crash(into)
			return
		if into >= WALL_BUMP:
			last_impact = {"kind": &"hard", "into": into}
			bumped.emit(clampf(into / WALL_CRASH, 0.2, 1.0))
	if walled:
		# Held off by the wall: the flight model goes on with what is left of the motion.
		var keep_y := flight.velocity.y
		flight.velocity = Vector3(velocity.x, keep_y, velocity.z)


func _crash(speed_into: float) -> void:
	if wrecked:
		return
	wrecked = true
	velocity = Vector3.ZERO
	flight.velocity = Vector3.ZERO
	flight.crashed = true
	flight.engine_on = false
	flight.thrust_level = 0.0
	last_impact = {"kind": &"crash", "into": speed_into}
	crashed.emit(global_position, speed_into)
