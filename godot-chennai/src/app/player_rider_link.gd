class_name PlayerRiderLink
extends RiderLink
## `Driving`'s link to the real player (decisions G-67, G-77): getting in uses
## `PlayerController.enter_vehicle(vehicle, anchor)`, where `anchor` is a node this link moves
## along the walk to the door, onto the seat and with the vehicle; getting out uses
## `exit_vehicle(feet, yaw)`; a crash throw pauses the player's own step (`controls_enabled` and
## its physics process) while `CrashFlight` moves the body.
##
## Seated, the figure takes the vehicle's ride pose (`SeatPose` from `VehicleType.pose`, G-261):
## hips on the seat, palms on the grips or wheel following the steering, feet on the footrest or
## pedals. Thrown, it falls, lies and gets up through the figure's knockdown API (G-262).

## Height of the hips above the feet of a standing figure (the seated anchor is this much lower).
const HIP_HEIGHT := 0.92

var player: PlayerController
var _anchor := Node3D.new()
var _sit := 0.0
## One seat pose per vehicle type ridden (the steering angle lives on it).
var _seats: Dictionary[int, SeatPose] = {}
var _seat: SeatPose = null
var _flight_phase: StringName = &""
var _advanced_frame: int = -1
## Set while a crash throw puts the body on its feet: solid at once (it flies with `move_and_slide`).
var _throwing := false


## The anchor joins the tree on the first ride; a link that never rode would leave its node behind
## when it is freed (a node is not reference counted), so the last owner frees it (G-456).
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and is_instance_valid(_anchor) and _anchor.get_parent() == null:
		_anchor.free()


static func make(p: PlayerController) -> PlayerRiderLink:
	var link := PlayerRiderLink.new()
	link.player = p
	link.body = p
	link._anchor.name = "RideAnchor"
	return link


func begin_ride(vehicle: Node3D) -> void:
	if _anchor.get_parent() == null:
		player.get_parent().add_child(_anchor)
	_anchor.global_transform = player.global_transform
	player.enter_vehicle(vehicle, _anchor)
	# The body now turns with the anchor; the figure faces the body's way.
	player.figure.rotation = Vector3.ZERO
	player.figure.position = Vector3.ZERO


func end_ride(feet: Vector3, yaw: float) -> void:
	_sit = 0.0
	if player.vehicle != null:
		player.exit_vehicle(feet, yaw, _throwing)
	else:
		player.respawn(feet, yaw)
	player.figure.rotation = Vector3(0, yaw - player.rotation.y, 0)
	player.figure.position = Vector3.ZERO
	player.figure.set_seat(null)


func throw_off(start: Vector3, launch: Vector3, lie_for: float, vehicle: PhysicsBody3D) -> void:
	_throwing = true
	super.throw_off(start, launch, lie_for, vehicle)
	_throwing = false


func place(feet: Vector3, yaw: float) -> void:
	if player.vehicle == null:
		player.respawn(feet, yaw)
		player.global_position = feet
		return
	_anchor.global_transform = Transform3D(Basis(Vector3.UP, yaw), feet - Vector3(0, HIP_HEIGHT * Boarding.ease_in_out(_sit), 0))
	player.global_transform = _anchor.global_transform


func hold(seat: Transform3D) -> void:
	_anchor.global_transform = Transform3D(seat.basis, seat.origin - seat.basis.y * HIP_HEIGHT)
	player.global_transform = _anchor.global_transform


func set_seated(type: VehicleType, amount: float) -> void:
	_sit = amount if type != null else 0.0
	if type == null:
		set_view_lean(NAN)
		_seat = null
		player.figure.set_seat(null)
		return
	_seat = seat_for(type)
	player.figure.rotation = Vector3.ZERO
	player.figure.set_seat(_seat, amount)


## The seated pose of a vehicle type's driver, hip joints HIP_HEIGHT above the figure's origin.
func seat_for(type: VehicleType) -> SeatPose:
	var id := type.get_instance_id()
	if not _seats.has(id):
		_seats[id] = RidePoses.driver(type, HIP_HEIGHT)
	return _seats[id]


## The driver's view's own lean (G-1145) on the seat now; NAN puts the vehicle's ride pose back.
func set_view_lean(radians: float) -> void:
	if _seat == null:
		return
	if is_nan(radians):
		if not is_nan(_ride_lean):
			_seat.set_lean(_ride_lean)
		_ride_lean = NAN
		return
	if is_nan(_ride_lean):
		_ride_lean = _seat.lean
	_seat.set_lean(radians)


var _ride_lean: float = NAN


func steer(angle: float) -> void:
	if _seat != null:
		_seat.set_steer(angle)


func look_back(amount: float, side: float) -> void:
	if _seat != null:
		_seat.set_look_back(amount, side)


func foot_down(amount: float) -> void:
	if _seat != null:
		_seat.set_foot_down(amount)


func set_figure_visible(on: bool) -> void:
	player.figure.visible = on


func pose_pull(on: bool) -> void:
	player.figure.carry(on, &"pull")


func pose_grip(left: Vector3, right: Vector3, weight: float) -> void:
	if player.figure == null:
		return
	if weight <= 0.0:
		player.figure.release_grip()
		return
	player.figure.grip_palms[0] = left
	player.figure.grip_palms[1] = right
	player.figure.grip_weight = weight


func palms() -> PackedVector3Array:
	var f := player.figure
	if f == null or f.poser == null:
		return PackedVector3Array()
	return PackedVector3Array([f.global_transform * f.poser.palm(0), f.global_transform * f.poser.palm(1)])


func set_walk_pace(speed: float) -> void:
	player.vehicle_gait = speed


func has_board_clip(clip: StringName) -> bool:
	return player.figure != null and player.figure.has_action(clip)


func pose_board_clip(clip: StringName, t: float, turn: float) -> void:
	var f := player.figure
	if f == null:
		return
	if clip == &"":
		f.body_turn = 0.0
		f.release_action()
		return
	f.body_turn = turn
	f.pose_action_at(clip, t)


## On foot the figure turns on its own (`PlayerController.yaw`), not with the body.
func facing() -> float:
	return player.yaw if player.vehicle == null else player.global_rotation.y


func _own_control(on: bool) -> void:
	player.controls_enabled = on
	player.set_physics_process(on)
	player.velocity = Vector3.ZERO


func _show_knockdown(_tip: float) -> void:
	# The figure falls, lies and gets up on its own skeleton (G-262), facing the way it flew;
	# the body itself is the upright capsule the walls stop. The player's own step is off during
	# the throw, so the figure is advanced here, once per physics frame.
	var fig := player.figure
	var phase := flight.phase
	if phase != _flight_phase:
		match phase:
			&"flying":
				fig.rotation = Vector3(0, player.yaw - player.rotation.y, 0)
				fig.position = Vector3.ZERO
				fig.play_fall(body.velocity)
			&"sliding", &"lying":
				fig.play_landed()
			&"rising":
				fig.play_getup()
		_flight_phase = phase
	var frame := Engine.get_physics_frames()
	if frame != _advanced_frame and phase != &"":
		_advanced_frame = frame
		fig.advance(body.get_physics_process_delta_time(), 0.0, true)
