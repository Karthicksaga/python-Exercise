extends Node
## The work of `driver_view_shots.gd`, loaded once the autoloads exist (a SceneTree script is compiled
## before them, so it cannot name `WorldOrigin`). Not a test.

const VARIANTS: Array[StringName] = [&"hatchback", &"hatch_a", &"sedan_b", &"police", &"electric_suv", &"saloon", &"suv", &"coupe", &"super_gt", &"race_car", &"taxi", &"ambulance", &"goods_carrier", &"auto", &"share_auto", &"motorbike", &"sport_bike", &"cruiser_bike", &"bus", &"bus_lowfloor", &"bus_mofussil"]
## Close-ups of the hands on the wheel or bars, turned (`--only=hands` or `hands_<id>`).
const HANDS: Array[StringName] = [&"hatch_a", &"bus", &"auto", &"motorbike"]
const LOOK_LEFT: Array[StringName] = [&"hatch_a", &"sedan_b", &"bus", &"motorbike", &"auto"]
## The seated driver seen from outside (`--only=seated` or `seated_<id>`): the lorries whose seats were
## estimated (6 Dec 2026 bug list item 1).
const SEATED: Array[StringName] = [&"goods_carrier"]

var out := "user://driver_shots"
var only := PackedStringArray()
var yard: VehicleYard
var cam: Camera3D


func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
		elif arg.begins_with("--only="):
			only = arg.trim_prefix("--only=").split(",")
	DirAccess.make_dir_recursive_absolute(out)
	VehicleModel.split_headless = true
	await get_tree().process_frame
	yard = VehicleYard.new()
	get_tree().root.add_child(yard)
	await yard.load_player()
	cam = Camera3D.new()
	cam.fov = 40
	yard.add_child(cam)
	await _frames(5)
	for id in VARIANTS:
		if only.is_empty() or only.has(String(id)):
			await _driver(id)
	for id: StringName in HANDS:
		if only.has("hands") or only.has("hands_" + String(id)):
			await _hands(id)
	for id: StringName in SEATED:
		if only.has("seated") or only.has("seated_" + String(id)):
			await _seated(id)
	for arg in only:
		if arg.begins_with("wheel_"):
			await _wheel(StringName(arg.trim_prefix("wheel_")))
	if only.is_empty() or only.has("bike"):
		await _bike()
	if only.is_empty() or only.has("cab"):
		await _cab()
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame
	await get_tree().process_frame


func _until(cond: Callable, max_frames: int) -> void:
	for i in max_frames:
		if cond.call() == true:
			return
		await get_tree().physics_frame


func _shot(shot_name: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var path := out.path_join(shot_name + ".png")
	get_tree().root.get_viewport().get_texture().get_image().save_png(path)
	print("wrote ", path)


func _board(v: Vehicle) -> void:
	yard.rider.place(v.ground_point(v.type.entry.point + Vector2(float(v.type.entry.side) * 0.4, 0.0)), 0.0)
	await _frames(1)
	yard.driving.enter(v)
	await _until(func() -> bool: return yard.driving.mode() == &"driving", 900)
	await _frames(10)


func _leave(v: Vehicle) -> void:
	yard.driving.steer = 0.0
	yard.driving.gas = false
	yard.driving.brake = true
	await _until(func() -> bool: return absf(v.forward_speed()) < 0.3, 1800)
	yard.driving.brake = false
	# A bus driver walks down the aisle and the steps: give it time, and never free a vehicle that is
	# still being driven (the next shots froze on the bus when that happened).
	for attempt in 3:
		yard.driving.exit()
		await _until(func() -> bool: return yard.driving.mode() == &"foot" and yard.driving.boarding == null, 1200)
		if yard.driving.mode() == &"foot":
			break
	if yard.driving.mode() != &"foot":
		push_error("driver_view_shots: could not get out of %s" % v.type.model)


func _driver(id: StringName) -> void:
	var v := yard.spawn(id, Vector3(0, 0, 20), 0.0, &"ride")
	await _frames(30)
	await _board(v)
	var fc := yard.camera()
	fc.camera.make_current()
	if fc.view != FollowCamera.VIEW_DRIVER:
		yard.wiring.toggle_driver_view()
	yard.driving.steer = -0.35
	await _frames(25)
	await _shot("driver_%s" % id)
	if LOOK_LEFT.has(id):
		fc.look(-180.0, 30.0)
		await _frames(3)
		await _shot("driver_%s_left" % id)
	# Moving (G-1145: the eyes ride with the body, not a physics step behind it).
	yard.driving.steer = 0.0
	fc.driver_look = Vector2.ZERO
	yard.driving.gas = true
	await _frames(120)
	await _shot("driver_%s_moving" % id)
	yard.driving.gas = false
	if fc.view == FollowCamera.VIEW_DRIVER:
		yard.wiring.toggle_driver_view()
	await _leave(v)
	v.queue_free()
	await _frames(5)


## `--only=wheel_<id>`: the driver's view with the wheel hard left, straight and hard right, the bonnet
## view hard left, and the vehicle from outside ahead hard left and hard right (the front wheels), all
## one after another on full lock, standing still.
func _wheel(id: StringName) -> void:
	var v := yard.spawn(id, Vector3(0, 0, 20), 0.0, &"ride")
	await _frames(30)
	await _board(v)
	var fc := yard.camera()
	fc.camera.make_current()
	if fc.view != FollowCamera.VIEW_DRIVER:
		yard.wiring.toggle_driver_view()
	await _frames(240)
	for turn: Array in [["left", -1.0], ["ahead", 0.0], ["right", 1.0]]:
		yard.driving.steer = float(turn[1])
		await _frames(50)
		await _shot("wheel_%s_driver_%s" % [id, turn[0]])
		var fig := yard.rig.body.figure
		var seat := (yard.rider as PlayerRiderLink).seat_for(v.type)
		print("[wheel] %s %s: steering %.2f, hand miss %.3f m, seat lean %.2f, eye pulled back %.2f, head %s" % [id, turn[0], v.steering(), seat.last_miss, seat.lean, DriverView.of(v.type).pulled_back, fig.to_global(fig.poser.at(PoseRig.HEAD)) - fc.camera.global_position if fig.poser != null else Vector3.ZERO])
		if float(turn[1]) != 0.0:
			# The same seen from ahead, the vehicle hidden: what the body in the seat does.
			v.model.visible = false
			cam.fov = 40
			cam.look_at_from_position(v.global_transform * (v.type.driver + Vector3(-0.9, 0.9, -2.0)), v.global_transform * (v.type.driver + Vector3(0, 0.3, 0)))
			cam.make_current()
			await _shot("wheel_%s_body_%s" % [id, turn[0]])
			v.model.visible = true
			fc.camera.make_current()
	yard.driving.steer = -1.0
	fc.set_view(FollowCamera.VIEW_BONNET)
	await _frames(50)
	await _shot("wheel_%s_bonnet" % id)
	fc.set_view(FollowCamera.VIEW_CHASE)
	await _frames(40)
	await _shot("wheel_%s_chase" % id)
	var c := v.global_position
	var e := v.type.spec.extent()
	cam.fov = 40
	cam.look_at_from_position(c + v.global_basis * Vector3(3.2, 1.2, e.position.z - 3.4), c + v.global_basis * Vector3(0, 0, e.position.z + 1.0))
	cam.make_current()
	await _shot("wheel_%s_outside" % id)
	fc.camera.make_current()
	await _leave(v)
	v.queue_free()
	await _frames(5)


func _side(v: Node3D, distance: float, height: float) -> void:
	var c := v.global_position
	cam.look_at_from_position(c - v.global_basis.x * distance + Vector3(0, height, 0) + v.global_basis.z * 0.6, c + Vector3(0, 0.6, 0))
	cam.make_current()


func _bike() -> void:
	var v := yard.spawn(&"motorbike", Vector3(0, 0, 20), 0.0, &"ride")
	await _frames(30)
	_side(v, 3.2, 0.5)
	await _shot("bike_parked")
	await _board(v)
	yard.driving.gas = true
	await _frames(100)
	yard.driving.steer = 0.7
	await _frames(70)
	# From ahead and to the right, looking back at the banked bike.
	var c := v.global_position
	var fwd := -v.global_basis.z
	cam.look_at_from_position(c + fwd * 5.0 + Vector3(0, 1.0, 0), c + Vector3(0, 0.7, 0))
	cam.make_current()
	await _shot("bike_ridden")
	_side(v, 3.0, 0.5)
	await _shot("bike_ridden_side")
	yard.driving.gas = false
	yard.driving.steer = 0.0
	yard.driving.brake = true
	await _until(func() -> bool: return absf(v.forward_speed()) < 0.1, 600)
	await _frames(70)
	yard.driving.brake = false
	c = v.global_position
	cam.look_at_from_position(c - v.global_basis.z * 3.4 - v.global_basis.x * 1.6 + Vector3(0, 0.9, 0), c + Vector3(0, 0.5, 0))
	await _shot("bike_stopped")
	await _leave(v)
	v.queue_free()
	await _frames(5)
	var t := TrafficVehicleView.make(&"motorbike", 0.4)
	yard.add_child(t)
	var heading := 0.0
	var at := Vector3(6, 0, 10)
	for i in 50:
		heading += 0.025
		at += Vector3(-sin(heading), 0.0, -cos(heading)) * 8.0 / 60.0
		t.set_pose(at, heading, 8.0, 1.0 / 60.0, 5.0)
		await get_tree().physics_frame
	var f := -t.global_basis.z
	cam.look_at_from_position(t.global_position + f * 5.0 + Vector3(0, 1.0, 0), t.global_position + Vector3(0, 0.6, 0))
	cam.make_current()
	await _shot("traffic_bike")
	t.queue_free()


## The driver of `id` seen from outside after boarding: `seated_<id>_side.png` (from the driver's side,
## chase view: the glass as the street sees it), `seated_<id>_cut.png` (the same with the driver's view
## on, so the cabin's glass is cut and the body in the seat shows; the head is hidden in that view) and
## `seated_<id>_front.png` (ahead and to the driver's side, glass cut), then the driver's view itself.
func _seated(id: StringName) -> void:
	var v := yard.spawn(id, Vector3(0, 0, 20), 0.0, &"ride")
	await _frames(30)
	await _board(v)
	var fc := yard.camera()
	var b := v.global_basis
	var c := v.global_position
	var side := float(v.type.entry.side)
	var length := v.type.spec.extent().size.z
	cam.fov = 40
	cam.look_at_from_position(c + b.x * side * (length * 0.9 + 2.0) + Vector3(0, 1.6, 0), c + Vector3(0, 1.0, 0))
	cam.make_current()
	await _shot("seated_%s_side" % id)
	if fc.view != FollowCamera.VIEW_DRIVER:
		yard.wiring.toggle_driver_view()
	# The cut is built over frames after the view goes on.
	await _frames(240)
	cam.look_at_from_position(c + b.x * side * (length * 0.9 + 2.0) + Vector3(0, 1.6, 0), c + Vector3(0, 1.0, 0))
	cam.make_current()
	await _shot("seated_%s_cut" % id)
	var seat := v.global_transform * v.type.driver
	cam.look_at_from_position(seat - b.z * 4.0 + b.x * side * 2.6 + Vector3(0, 1.2, 0), seat)
	await _shot("seated_%s_front" % id)
	# Inside the cab from the passenger's side, looking across at the driver, the seat and the wheel.
	cam.fov = 70
	cam.near = 0.02
	cam.look_at_from_position(seat - b.x * side * 0.75 + b.y * 0.45 + b.z * 0.25, seat - b.z * 0.25 + b.y * 0.2)
	await _shot("seated_%s_cabin" % id)
	cam.fov = 40
	cam.near = 0.05
	# X-ray: the body hidden (wheels kept), from the driver's side: where the seated figure is.
	var bodies: Array[MeshInstance3D] = []
	for n: Node in v.model.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.visible and String(mi.name).begins_with("body"):
			bodies.append(mi)
	for mi in bodies:
		mi.visible = false
	cam.look_at_from_position(c + b.x * side * (length * 0.9 + 2.0) + Vector3(0, 1.6, 0), c + Vector3(0, 1.0, 0))
	await _shot("seated_%s_xray" % id)
	for mi in bodies:
		mi.visible = true
	fc.camera.make_current()
	await _frames(5)
	await _shot("seated_%s_view" % id)
	if fc.view == FollowCamera.VIEW_DRIVER:
		yard.wiring.toggle_driver_view()
	await _leave(v)
	v.queue_free()
	await _frames(5)


## The train cab: the cab interior, the player seated at the desk with the levers, the camera at
## the eyes (the railway's inside view without the timetable).
func _cab() -> void:
	var seat := Vector3(0.45, 1.95, -9.5)
	var car := Node3D.new()
	car.position = Vector3(0, 0, 40)
	yard.add_child(car)
	var interior := MeshInstance3D.new()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	interior.mesh = CoachInterior.cab(seat, 3.66, mat)
	car.add_child(interior)
	var anchor := Node3D.new()
	car.add_child(anchor)
	anchor.position = seat - Vector3(0, PlayerRiderLink.HIP_HEIGHT, 0)
	var body := yard.rig.body
	body.enter_vehicle(car, anchor)
	body.figure.rotation = Vector3.ZERO
	body.figure.position = Vector3.ZERO
	var driver := CabDriver.new()
	for notch: int in [4, 7]:
		driver.show(body.figure, notch, seat, interior)
		await _frames(10)
		var eye := car.global_transform * CabDriver.eye(seat)
		cam.global_transform = Transform3D(Basis.from_euler(Vector3(-0.12, 0.0, 0.0)), eye)
		cam.fov = 70
		cam.near = 0.05
		cam.make_current()
		await _shot("cab_notch%d" % notch)
	driver.release()


## The hands on the wheel or bars of `id`, turned left 0.6 of lock, seen close from inside the cabin
## (the driver's view on, so the glass is open) beside and ahead of the right hand, and from above
## the left one: `hands_<id>_right.png`, `hands_<id>_left.png`.
func _hands(id: StringName) -> void:
	var v := yard.spawn(id, Vector3(0, 0, 20), 0.0, &"ride")
	await _frames(30)
	await _board(v)
	var fc := yard.camera()
	if fc.view != FollowCamera.VIEW_DRIVER:
		yard.wiring.toggle_driver_view()
	yard.driving.steer = 0.6
	await _frames(90)
	var b := v.model.global_basis
	for side in 2:
		var grip := v.model.global_transform * v.model.drawn_grip(v.type, side, SeatPose.MAX_HAND_TURN)
		var out_dir := 1.0 if side == 1 else -1.0
		var from := grip + b * Vector3(-out_dir * 0.22, 0.16, -0.18)
		cam.near = 0.02
		cam.fov = 50
		cam.look_at_from_position(from, grip, b.y)
		cam.make_current()
		await _shot("hands_%s_%s" % [id, "right" if side == 1 else "left"])
	cam.near = 0.05
	cam.fov = 40
	yard.driving.steer = 0.0
	if fc.view == FollowCamera.VIEW_DRIVER:
		yard.wiring.toggle_driver_view()
	await _leave(v)
	v.queue_free()
	await _frames(5)
