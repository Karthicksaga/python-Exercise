class_name RiderLink
extends RefCounted
## How `Driving` moves the person who gets in, drives, gets out and is thrown (decision G-77).
## The vehicles module may not use the player module (AGENTS.md), so the composition root hands
## `Driving` a subclass that talks to the real player (`PlayerRiderLink` in `src/app/`, over
## `PlayerController.enter_vehicle` / `exit_vehicle` / `controls_enabled`).
##
## The crash throw (TD-29) is done here for any `CharacterBody3D`: the player's own movement is
## paused (`_own_control(false)`) and `CrashFlight` moves the body with `move_and_slide`, so walls
## and the ground stop it as they stop walking; control comes back once it is up. Health is kept
## here until Combat owns it.

## The person's body (its origin at the feet).
var body: CharacterBody3D
var health: float = 100.0
var flight := CrashFlight.new()
var _landed := false
var _from: PhysicsBody3D = null
var _phase: StringName = &""


## Off their feet for a vehicle: no own movement or collision; `place`/`hold` move them.
func begin_ride(_vehicle: Node3D) -> void:
	pass


## Back on foot at `feet`, facing `yaw` (0 = -Z), in control.
func end_ride(_feet: Vector3, _yaw: float) -> void:
	pass


## Put the feet at a scene position facing `yaw` (riding: the point the body follows).
func place(_feet: Vector3, _yaw: float) -> void:
	pass


## While seated: the body's place is the seat's (the driver's hip point and the vehicle's turn).
func hold(_seat: Transform3D) -> void:
	pass


## The seated pose of a vehicle type, 0 standing to 1 seated; null stands up.
func set_seated(_type: VehicleType, _amount: float) -> void:
	pass


## The front wheels' steering angle while seated (radians, + left): hands and head follow it.
func steer(_angle: float) -> void:
	pass


## Looking back over a shoulder while reversing, 0 to 1, and the side (+1 left, -1 right).
func look_back(_amount: float, _side: float) -> void:
	pass


## A two-wheeler's rider with the left foot down at a stop, 0 on the peg to 1 on the road (G-1102).
func foot_down(_amount: float) -> void:
	pass


## Shown or hidden (closed vehicles hide their driver).
func set_figure_visible(_on: bool) -> void:
	pass


## The carjack's pull beat (`Boarding`'s own `pull` phase, TD-30): true while the rider's hands
## should be reaching in to grab the driver, false the rest of the time. The default does nothing
## (no figure to pose); `PlayerRiderLink` plays it.
func pose_pull(_on: bool) -> void:
	pass


## The carjack's grip (G-1460): the rider's left and right palms held on these scene points (x NAN:
## that hand free) by `weight` 0..1; weight 0 lets go. The default does nothing.
func pose_grip(_left: Vector3, _right: Vector3, _weight: float) -> void:
	pass


## The rider's palms now (scene points, left then right): which hand is nearer which hold. Empty
## by default (no figure).
func palms() -> PackedVector3Array:
	return PackedVector3Array()


## The walk cycle's pace while held by a vehicle's anchor (`place`/`hold` move the body, not its
## own steps): 0 standing, else a scripted walk speed (m/s), as the railway's door walk already
## does for trains (G-331). `Boarding`'s approach, aisle and exit walks set this so the figure
## visibly walks instead of sliding in its idle pose. The default does nothing; `PlayerRiderLink`
## forwards it to the player's `vehicle_gait`.
func set_walk_pace(_speed: float) -> void:
	pass


## Getting in or out on a motion-capture car clip (G-1371, `BoardClips`): true when the rider's
## figure can play `clip` now. The default has no figure; `PlayerRiderLink` plays them.
func has_board_clip(_clip: StringName) -> bool:
	return false


## Poses car clip `clip` at `t` seconds of it, the whole body turned `turn` radians about the hips
## (+ left; the clip turns from the door to the seat by itself while the body faces the seat).
## `clip` &"" lets go of it (the clip fades out).
func pose_board_clip(_clip: StringName, _t: float, _turn: float) -> void:
	pass


## The player's own movement and input on or off (off during a throw).
func _own_control(_on: bool) -> void:
	pass


func position() -> Vector3:
	return body.global_position


## The way the person faces now (yaw, 0 faces -Z): the walk to a door turns from here.
func facing() -> float:
	return body.global_rotation.y


func world() -> World3D:
	return body.get_world_3d()


func hurt(damage: float) -> void:
	health = maxf(0.0, health - damage)


## Thrown from a crash: from `start`, with `launch` (m/s), lying `lie_for` seconds once stopped,
## passing through `vehicle` until up.
func throw_off(start: Vector3, launch: Vector3, lie_for: float, vehicle: PhysicsBody3D) -> void:
	set_seated(null, 0.0)
	set_figure_visible(true)
	end_ride(start, atan2(-launch.x, -launch.z))
	_own_control(false)
	_from = vehicle
	if vehicle != null:
		body.add_collision_exception_with(vehicle)
	flight.start(launch, lie_for, vehicle)
	_phase = flight.phase
	_show_fall(launch)


## &"" on foot or riding, else the throw's phase (&"flying", &"sliding", &"lying", &"rising").
func knockdown() -> StringName:
	return flight.phase


## True once, on the step a thrown body lands.
func consume_landing() -> bool:
	var l := _landed
	_landed = false
	return l


## Called by `Driving` every physics step.
func physics_step(dt: float) -> void:
	if not flight.active():
		return
	if flight.step(body, dt):
		_landed = true
	if flight.phase != _phase:
		_phase = flight.phase
		if _phase == &"sliding":
			_show_landed()
		elif _phase == &"rising":
			_show_getup()
	_show_knockdown(flight.tip())
	if not flight.active():
		if _from != null and is_instance_valid(_from):
			body.remove_collision_exception_with(_from)
		_from = null
		_show_knockdown(0.0)
		_own_control(true)


## Hook: draw a thrown body tipped over (`tip` 0 upright to 1 lying on its back). The fallback
## when the figure has no knockdown clips (G-275).
func _show_knockdown(_tip: float) -> void:
	pass


## Hook: the body left the vehicle with `velocity` (m/s): the figure starts its fall (the
## figures' `play_fall`, agent/godot-anim's knockdown API).
func _show_fall(_velocity: Vector3) -> void:
	pass


## Hook: the body touched the ground (crumple, then lie still).
func _show_landed() -> void:
	pass


## Hook: getting up begins (`CrashFlight.RISE_TIME` seconds).
func _show_getup() -> void:
	pass
