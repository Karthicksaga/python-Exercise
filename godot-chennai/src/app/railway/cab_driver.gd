class_name CabDriver
extends RefCounted
## The train driver's view (decision G-1103): in the cab's inside view the player's own body sits
## at the driver's desk with the right hand on the master controller (it moves through the notches
## as the lever does) and the left on the vigilance handle, the head hidden (the camera is in it),
## the arms and hands drawn. Two original levers are drawn on the cab desk (`CoachInterior.cab`)
## for the hands to hold. The railway calls `show` every frame of the cab's inside view and
## `release` when the view or the state changes.
##
## Frames: the car's own frame (x right, y up, z back, metres), the driver's hip joints at the car
## type's `driver_seat`.

## Each lever's pivot on the desk relative to the hips (the right one; the left mirrors it), its
## length to the knob's centre and the knob's radius, metres.
const PIVOT := Vector3(0.2, 0.25, -0.76)
const LENGTH := 0.2
const KNOB := 0.026
## The master controller's tilt (radians from upright, + forwards) at EMG and at full power; the
## vigilance handle's fixed tilt.
const TILT_EMG := -0.5
const TILT_FULL := 0.5
const TILT_HANDLE := -0.2
## The torso tipped towards the desk, radians; the soles on the cab floor.
const LEAN := 0.12
const FOOT := Vector3(0.14, -0.6, -0.42)
const LEVER_COLOUR := Color(0.16, 0.16, 0.17)
const KNOB_COLOUR := Color(0.75, 0.12, 0.08)
const HANDLE_KNOB := Color(0.85, 0.85, 0.82)

var seat: SeatPose
var levers: Node3D = null
var _controller: Node3D = null
var _hid_head: HumanFigure = null
var _notch: int = -1


func _init() -> void:
	var left_knob := knob(-1.0, TILT_HANDLE)
	seat = SeatPose.driver(PlayerRiderLink.HIP_HEIGHT, LEAN, Vector3(-left_knob.x, left_knob.y, left_knob.z), FOOT, 0.0)
	seat.steer_ratio = 0.0
	seat.grip_radius = KNOB


## A lever knob's centre relative to the hips: `side` +1 right (the controller), -1 left; `tilt`
## radians forwards from upright.
static func knob(side: float, tilt: float) -> Vector3:
	var p := Vector3(PIVOT.x * side, PIVOT.y, PIVOT.z)
	return p + Vector3(0.0, cos(tilt), -sin(tilt)) * LENGTH


## The controller's tilt at `notch` (0 EMG to 8 full power, `CabDrive.NOTCHES`).
static func tilt_at(notch: int) -> float:
	return lerpf(TILT_EMG, TILT_FULL, clampf(float(notch) / float(CabDrive.NOTCHES.size() - 1), 0.0, 1.0))


## Every frame of the cab's inside view: the figure seated at the desk, hands on the levers, head
## hidden; the levers drawn in `cab_node` (the cab interior, in the car's frame) at `hips`.
func show(figure: HumanFigure, notch: int, hips: Vector3, cab_node: Node3D) -> void:
	if levers == null or not is_instance_valid(levers):
		levers = _build_levers()
	if levers.get_parent() != cab_node:
		if levers.get_parent() != null:
			levers.get_parent().remove_child(levers)
		cab_node.add_child(levers)
	levers.position = hips
	if notch != _notch:
		_notch = notch
		var t := tilt_at(notch)
		_controller.basis = Basis(Vector3.RIGHT, -t)
		var right := knob(1.0, t)
		var mirror := Vector3(seat.hand.x, seat.hand.y, seat.hand.z)
		seat.set_right_shift(right - mirror)
	figure.visible = true
	if figure.seat != seat:
		figure.set_seat(seat)
	if _hid_head != figure:
		figure.set_head_hidden(true)
		_hid_head = figure


## Out of the cab's inside view: the head back (only if this hid it) and the levers hidden.
func release() -> void:
	if _hid_head != null and is_instance_valid(_hid_head):
		_hid_head.set_head_hidden(false)
	_hid_head = null
	if levers != null and is_instance_valid(levers) and levers.get_parent() != null:
		levers.get_parent().remove_child(levers)


## The eyes in the car's frame: over the hips, tipped forwards with the torso, ahead of the head.
static func eye(hips: Vector3) -> Vector3:
	var s := DriverView.train_settings()
	var above := float(s.get("eye_above", 0.7))
	var forward := float(s.get("eye_forward", 0.1))
	return hips + Vector3(0.0, above * cos(LEAN), -above * sin(LEAN) - forward)


func _build_levers() -> Node3D:
	var root := Node3D.new()
	root.name = "CabLevers"
	var mat := CockpitProp.material()
	for side: float in [-1.0, 1.0]:
		var pivot := Node3D.new()
		pivot.position = Vector3(PIVOT.x * side, PIVOT.y, PIVOT.z)
		root.add_child(pivot)
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		CockpitProp._box(st, Vector3(0, LENGTH * 0.5, 0), Vector3(0.01, 0, 0), Vector3(0, LENGTH * 0.5, 0), Vector3(0, 0, 0.01), LEVER_COLOUR)
		CockpitProp._box(st, Vector3(0, LENGTH, 0), Vector3(KNOB, 0, 0), Vector3(0, KNOB, 0), Vector3(0, 0, KNOB), KNOB_COLOUR if side > 0.0 else HANDLE_KNOB)
		CockpitProp._box(st, Vector3(0, 0.01, 0), Vector3(0.04, 0, 0), Vector3(0, 0.01, 0), Vector3(0, 0, 0.06), LEVER_COLOUR)
		var mesh := st.commit()
		mesh.surface_set_material(0, mat)
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pivot.add_child(mi)
		if side > 0.0:
			_controller = pivot
		else:
			pivot.basis = Basis(Vector3.RIGHT, -TILT_HANDLE)
	return root
