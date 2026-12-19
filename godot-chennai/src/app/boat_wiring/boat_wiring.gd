class_name BoatWiring
extends Node3D
## A small boat the player can drive on the monsoon flood (owner, 19 Dec 2026: "can we drive the boat
## in the game"). While the streets are flooded, one boat waits moored in deep water near the player
## (looked for every few seconds); BOAT beside it, on foot or swimming, takes the helm. It is driven
## with the driving controls (gas, brake, steering, GET OUT), floats on the flood's surface, runs
## aground where the water is too shallow and stops at walls. GET OUT once it is nearly still puts the
## player beside it, in the water. When the flood has gone the boat goes too. The model is the
## owner-approved fishing boat of the transport scenery (`assets/transport/boat_fishing`, CC BY).

const MODE := &"boating"
const MODEL := "res://assets/transport/boat_fishing.glb"
## Water it needs to move (m), and the depth it is moored in.
const FLOAT_DEPTH := 0.45
const MOOR_DEPTH := 0.7
## Where it is looked for round the player (m) and how often (s); further than KEEP it is moved.
const MOOR_FROM := 6.0
const MOOR_TO := 30.0
const LOOK_EVERY := 2.0
const KEEP := 120.0
## Top speed ahead and astern (m/s), how fast it gets there (m/s per s), turning (rad/s) and drag.
const SPEED := 6.5
const ASTERN := 2.5
const ACCEL := 2.2
const TURN := 1.1
const DRAG := 1.2
## BOAT is offered this close to its middle (m); GET OUT under this speed (m/s).
const OFFER_REACH := 4.0
const EXIT_SPEED := 1.0
## The helm at the stern, in the boat's frame (it faces -Z), and where GET OUT puts the player.
const SEAT := Vector3(0.0, 0.42, 1.7)
const EXIT_SIDE := 2.6
## The camera from further back than on foot.
const CAMERA_REACH := 8.0

var world: CityWorld
var rig: PlayerRig
var driving: Driving
var flood: FloodLayer
var controls: DrivingControls
var culture: CultureWiring
var active: bool = true
var toast: Callable = Callable()
var boat: Node3D = null
var seat: Marker3D = null
## Heading (0 faces -Z, as the camera's yaw) and speed ahead (m/s, negative astern).
var yaw: float = 0.0
var speed: float = 0.0
var aground: bool = false
var _look_in := 0.0
var _told := false
var _bob := 0.0
var _aground_told := false
## Water depth at a scene point and whether the streets are flooded; tests set them, else the flood's.
var depth_source: Callable = Callable()
var wet_source: Callable = Callable()


static func make(w: CityWorld, r: PlayerRig, d: Driving, f: FloodLayer) -> BoatWiring:
	var b := BoatWiring.new()
	b.name = "Boat"
	b.world = w
	b.rig = r
	b.driving = d
	b.flood = f
	b.process_mode = Node.PROCESS_MODE_PAUSABLE
	return b


## Adds the boat to the game (`Main`), after the flood. "" or the error.
static func add(main: Main) -> String:
	if main.world == null or main.rig == null or main.play_wiring == null or main.flood == null:
		return ""
	var b := BoatWiring.make(main.world, main.rig, main.play_wiring.driving, main.flood)
	b.controls = main.play_wiring.controls
	b.culture = main.culture
	b.toast = main.flood.toast
	main.world.add_child(b)
	b.build_boat(load(MODEL) as PackedScene)
	main.rig.controls.action_context.add_source(b.offer)
	if b.culture != null:
		b.culture.swim_offers.append(b.offer_swimming)
	if b.controls != null:
		b.controls.exit_pressed.connect(b.get_out)
	b.active = main.state == &"play"
	main.state_changed.connect(func(s: StringName) -> void:
		b.active = s == &"play"
		if s != &"play":
			b.put_back())
	return ""


## The boat's node from its model (null: a plain hull, as tests use).
func build_boat(model: PackedScene) -> void:
	boat = Node3D.new()
	boat.name = "FloodBoat"
	if model != null:
		# The model's bow is at +Z (as the transport scenery's props); the boat drives towards -Z.
		var hull := model.instantiate() as Node3D
		hull.rotation.y = PI
		boat.add_child(hull)
	else:
		var hull := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(1.8, 0.8, 5.4)
		hull.mesh = box
		hull.position.y = 0.2
		boat.add_child(hull)
	seat = Marker3D.new()
	seat.name = "Helm"
	seat.position = SEAT
	boat.add_child(seat)
	boat.visible = false
	add_child(boat)


func _depth(at: Vector3) -> float:
	if depth_source.is_valid():
		return float(depth_source.call(at))
	return flood.depth_at_scene(at) if flood != null else 0.0


func _wet() -> bool:
	if wet_source.is_valid():
		return bool(wet_source.call())
	return flood != null and flood.cycle.wet()


func boating() -> bool:
	return driving != null and driving.mode() == MODE and driving.hold_target == boat


## Scene height of the flood's surface at a scene point (the drawn ground plus the water).
func surface_y(at: Vector3) -> float:
	var ground := world.drawn_ground_y(at) if world != null else 0.0
	return ground + _depth(at)


func _physics_process(dt: float) -> void:
	if boat == null or (flood == null and not depth_source.is_valid()):
		return
	if boating():
		_drive(dt)
		return
	if not active:
		return
	_look_in -= dt
	if _look_in <= 0.0:
		_look_in = LOOK_EVERY
		_moor_near_player()
	if boat.visible:
		_float(dt)


## Keeps one boat moored in deep water near the player while the streets are flooded.
func _moor_near_player() -> void:
	if not _wet():
		boat.visible = false
		_told = false
		return
	var me := rig.body.global_position
	if boat.visible and Vector2(boat.global_position.x - me.x, boat.global_position.z - me.z).length() < KEEP and _depth(boat.global_position) >= FLOAT_DEPTH:
		return
	var at := find_mooring(me)
	if at == Vector3.INF:
		boat.visible = false
		return
	yaw = atan2(at.x - me.x, at.z - me.z)
	speed = 0.0
	boat.global_position = Vector3(at.x, surface_y(at), at.z)
	boat.global_basis = Basis(Vector3.UP, yaw)
	boat.visible = true
	if not _told and toast.is_valid():
		_told = true
		toast.call(Tr.t("boat.moored"), Tr.t("boat.moored.detail"), 4.0)


## A point near `me` (scene) with water at least MOOR_DEPTH deep and room for the hull, nearest
## first; INF where there is none.
func find_mooring(me: Vector3) -> Vector3:
	var r := MOOR_FROM
	while r <= MOOR_TO:
		for k in 16:
			var a := TAU * k / 16.0
			var p := me + Vector3(sin(a), 0.0, cos(a)) * r
			if _depth(p) >= MOOR_DEPTH and _room(p):
				return p
		r += 3.0
	return Vector3.INF


## Nothing solid within the hull's reach of `p` at deck height.
func _room(p: Vector3) -> bool:
	if not is_inside_tree():
		return true
	var space := get_world_3d().direct_space_state
	var y := surface_y(p) + 0.6
	for k in 4:
		var d := Vector3(sin(TAU * k / 4.0), 0.0, cos(TAU * k / 4.0)) * 3.0
		var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, y, p.z), Vector3(p.x, y, p.z) + d, 1)
		if not space.intersect_ray(q).is_empty():
			return false
	return true


## Moored: rides the surface with a gentle bob.
func _float(dt: float) -> void:
	_bob += dt
	var p := boat.global_position
	p.y = surface_y(p) + sin(_bob * 1.3) * 0.04
	boat.global_position = p
	boat.global_basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, sin(_bob * 0.9) * 0.02)


## One step at the helm: gas ahead, brake slows and then goes astern, steering turns (more at speed).
func _drive(dt: float) -> void:
	var gas := driving.gas_amount if driving.gas else 0.0
	var brake := driving.brake_amount if driving.brake else 0.0
	var want := gas * SPEED - brake * ASTERN
	if gas <= 0.0 and brake <= 0.0:
		speed = move_toward(speed, 0.0, DRAG * dt)
	else:
		speed = move_toward(speed, want, ACCEL * dt)
	var grip := clampf(absf(speed) / 2.0, 0.25, 1.0)
	yaw -= driving.steer * TURN * grip * dt * (1.0 if speed >= -0.1 else -1.0)
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var here := boat.global_position
	var next := here + fwd * speed * dt
	aground = _depth(here + fwd * signf(speed) * 2.6) < FLOAT_DEPTH
	if absf(speed) > 0.01 and (aground or _hits(here, fwd * signf(speed))):
		speed = 0.0
		next = here
		if aground and not _aground_told and toast.is_valid():
			_aground_told = true
			toast.call(Tr.t("boat.aground"), "", 2.0)
	elif not aground:
		_aground_told = false
	_bob += dt
	next.y = surface_y(next) + sin(_bob * 1.6) * 0.03
	boat.global_position = next
	var pitch := clampf(speed / SPEED, -1.0, 1.0) * 0.06
	var roll := -driving.steer * clampf(absf(speed) / SPEED, 0.0, 1.0) * 0.08
	boat.global_basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch) * Basis(Vector3.BACK, roll)
	if controls != null:
		controls.set_readout("%d km/h" % roundi(absf(speed) * 3.6))
	if Input.is_action_just_pressed(&"drive_exit"):
		get_out()


## A wall, a vehicle or a person just ahead of the bow (or the stern going astern).
func _hits(here: Vector3, dir: Vector3) -> bool:
	if not is_inside_tree():
		return false
	var space := get_world_3d().direct_space_state
	var from := here + Vector3(0.0, 0.6, 0.0)
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * 3.2, 1 | 8)
	q.exclude = [rig.body.get_rid()]
	return not space.intersect_ray(q).is_empty()


## BOAT beside the moored boat, on foot.
func offer() -> Variant:
	if not _can_board() or rig.body.swimming:
		return null
	var gap := _gap()
	if gap > OFFER_REACH:
		return null
	return ActionCandidate.make(Tr.t("act.boat"), ActionContext.P_BOARD, gap, board)


## BOAT beside it while swimming (the swim button asks it: `CultureWiring.swim_offers`); it beats
## GET OUT, so a swimmer next to the boat climbs in.
func offer_swimming() -> Variant:
	if not _can_board() or not rig.body.swimming:
		return null
	var gap := _gap()
	if gap > OFFER_REACH:
		return null
	return ActionCandidate.make(Tr.t("act.boat"), ActionContext.P_PICK_UP, gap, board)


func _can_board() -> bool:
	return active and boat != null and boat.visible and driving != null and driving.mode() == &"foot" and rig != null and driving.boarding == null


func _gap() -> float:
	var me := rig.body.global_position
	return Vector2(boat.global_position.x - me.x, boat.global_position.z - me.z).length()


## Takes the helm: the player sits at the stern, the driving controls show, the camera follows.
func board() -> bool:
	if not _can_board():
		return false
	if rig.body.swimming and culture != null:
		culture.leave_water()
	if not driving.hold_for(MODE, boat, put_back):
		return false
	rig.body.enter_vehicle(boat, seat)
	if rig.body.figure != null:
		rig.body.figure.set_seat(PlayerHeli.pilot_pose(), 1.0)
	speed = 0.0
	_aground_told = false
	rig.camera.reach = CAMERA_REACH
	return true


## GET OUT: nearly still; the player is put beside the boat (in the water, where they wade or swim).
func get_out() -> bool:
	if not boating():
		return false
	if absf(speed) > EXIT_SPEED:
		if toast.is_valid():
			toast.call(Tr.t("boat.stop_first"), "", 1.8)
		return false
	_leave()
	return true


func _leave() -> void:
	var side := boat.global_basis.x.normalized()
	var out := boat.global_position + side * EXIT_SIDE
	out.y = (world.drawn_ground_y(out) if world != null else out.y) + 0.05
	if rig.body.figure != null:
		rig.body.figure.set_seat(null)
	rig.body.exit_vehicle(out, yaw)
	speed = 0.0
	if driving.hold_target == boat:
		driving.release_hold()
	rig.camera.reach = FollowCamera.DISTANCE
	rig.camera.snap()


## Stopped at once (teleport, respawn, the title): the helmsman out where they are.
func put_back() -> void:
	if boating():
		_leave()
