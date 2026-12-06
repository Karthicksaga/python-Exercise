extends SceneTree
## Screenshots of the driver's view (G-1100..G-1103) for the review in `chennai-game-design` §7
## (Compatibility renderer; write them to a scratch folder, never the repository):
##
##     godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 \
##       --audio-driver Dummy --resolution 915x412 --fixed-fps 60 \
##       --script res://tests/tools/driver_view_shots.gd -- --out=<scratch>/driver
##
## Writes `driver_<variant>.png` (the driver's view, wheel turned a little), `driver_<variant>_left.png`
## (the head turned left by the look stick) for a few, `bike_parked.png` / `bike_ridden.png` /
## `bike_stopped.png` (the motorbike from the side: on its stand, banking with the stand up, a foot
## down), `traffic_bike.png` (a traffic bike banking) and `cab.png` (the train cab's driver's view).
## Optional `--only=<variant>,...,bike,cab`. Everything waits in game time.

const VARIANTS: Array[StringName] = [&"hatchback", &"hatch_a", &"sedan_b", &"police", &"electric_suv", &"saloon", &"suv", &"coupe", &"super_gt", &"race_car", &"taxi", &"ambulance", &"goods_carrier", &"truck_a", &"auto", &"share_auto", &"motorbike", &"sport_bike", &"cruiser_bike", &"bus", &"bus_lowfloor", &"bus_mofussil"]
const LOOK_LEFT: Array[StringName] = [&"hatch_a", &"bus", &"motorbike"]

var out := "user://driver_shots"
var only := PackedStringArray()
var yard: VehicleYard
var cam: Camera3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
		elif arg.begins_with("--only="):
			only = arg.trim_prefix("--only=").split(",")
	DirAccess.make_dir_recursive_absolute(out)
	VehicleModel.split_headless = true
	await process_frame
	yard = VehicleYard.new()
	root.add_child(yard)
	await yard.load_player()
	cam = Camera3D.new()
	cam.fov = 40
	yard.add_child(cam)
	await _frames(5)
	for id in VARIANTS:
		if only.is_empty() or only.has(String(id)):
			await _driver(id)
	if only.is_empty() or only.has("bike"):
		await _bike()
	if only.is_empty() or only.has("cab"):
		await _cab()
	quit()


func _frames(n: int) -> void:
	for i in n:
		await physics_frame
	await process_frame


func _until(cond: Callable, max_frames: int) -> void:
	for i in max_frames:
		if cond.call() == true:
			return
		await physics_frame


func _shot(shot_name: String) -> void:
	await process_frame
	await process_frame
	var path := out.path_join(shot_name + ".png")
	root.get_viewport().get_texture().get_image().save_png(path)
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
	await _until(func() -> bool: return absf(v.forward_speed()) < 0.3, 600)
	yard.driving.brake = false
	yard.driving.exit()
	await _until(func() -> bool: return yard.driving.mode() == &"foot" and yard.driving.boarding == null, 600)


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
	yard.driving.steer = 0.0
	if fc.view == FollowCamera.VIEW_DRIVER:
		yard.wiring.toggle_driver_view()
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
		await physics_frame
	var f := -t.global_basis.z
	cam.look_at_from_position(t.global_position + f * 5.0 + Vector3(0, 1.0, 0), t.global_position + Vector3(0, 0.6, 0))
	cam.make_current()
	await _shot("traffic_bike")
	t.queue_free()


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
