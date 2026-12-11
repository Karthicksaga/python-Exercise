class_name PlaneWiring
extends Node3D
## The aeroplane the player can fly (G-2310), wired into the game like the helicopter (`FlightWiring`):
## - **The stand**: a light aircraft waits on a stand of Chennai Airport (`STAND_REF`, a gate of the
##   airport data), nose away from the terminal so it can taxi straight out. Nothing is searched: the
##   airport is data (`AirportData`), the stand is paved by `AirportLayer`.
## - **Boarding**: on foot beside it the ACTION button offers FLY; the door opens, the player sits in the
##   pilot's seat, the door shuts and the engine starts (`PlayerController.enter_vehicle`, the driving
##   rules hold the rider in the mode &"flying").
## - **Flying**: `PlaneControls` (stick: roll and pitch, on the ground steering; THROTTLE + and -, FLAPS,
##   WHEEL BRAKE, GET OUT once it stands still); keys (W/S push and pull, A/D roll and steer,
##   Space/Shift throttle, B brake, F flaps, E out) and a pad (left stick, RT/LT throttle, X brake).
##   The camera chases from 24 m. A stall warning beeps and shows STALL.
## - **Out**: only on the ground and nearly stopped; the door opens, the pilot steps out on its left.
## - **Crash**: a wall, the ground too hard or too fast, a wing in the ground: the pilot is hurt badly
##   and thrown clear, the aeroplane is back on its stand `BACK_AFTER` seconds later.
## Title, pause to the title and NEW GAME put it back on its stand with the pilot out. The player's
## position feeds the air traffic controller through `aircraft_record()`.

const MODE := &"flying"
const STAND_REF := "Bay 95"
const AIRPORT_ID := "MAA"
const OFFER_REACH := 4.5
const CAMERA_REACH := 24.0
const CAMERA_PITCH := 0.3
const BACK_AFTER := 25.0
const CRASH_HURT := 400.0
const HARD_HURT := 12.0
## Door shut this long after boarding; opened this long before the pilot steps out.
const DOOR_WAIT := 1.4
const ENGINE_GAIN_DB := -4.0
const PAINT := Color(0.92, 0.92, 0.9)
## Where the pilot gets out (model frame): beside the left door, on the ground.
const EXIT_POINT := Vector3(-2.2, 0.0, -0.4)

var world: CityWorld
var rig: PlayerRig
var driving: Driving
var plane: PlayerPlane = null
var controls: PlaneControls = null
var hurt_player: Callable = Callable()
var toast: Callable = Callable()
var active := false
## False: no model (tests set `stand` themselves).
var load_models := true
## The stand: scene point on the ground and the yaw it faces; INF until set.
var stand := Vector3.INF
var stand_yaw := 0.0
var stand_world := Vector2.INF
## The player's callsign on the radio.
var callsign := "Madras 247"
var _engine: AudioStreamPlayer3D = null
var _beep: AudioStreamPlayer3D = null
var _door: AudioStreamPlayer3D = null
var _back_in := -1.0
var _aboard_for := 0.0
var _door_timer := -1.0
var _stall_shown := false
var usec := 0
var usec_max := 0


static func make(w: CityWorld, r: PlayerRig, d: Driving) -> PlaneWiring:
	var f := PlaneWiring.new()
	f.name = "PlaneFlight"
	f.world = w
	f.rig = r
	f.driving = d
	f.process_mode = Node.PROCESS_MODE_PAUSABLE
	return f


## Adds the aeroplane to the game (`Main`): one call from the composition root. "" or the error.
static func add(main: Main) -> String:
	if main.world == null or main.rig == null or main.play_wiring == null:
		return ""
	var f := PlaneWiring.make(main.world, main.rig, main.play_wiring.driving)
	if main.combat != null and main.combat.extras != null:
		var extras := main.combat.extras
		f.hurt_player = func(d: float) -> void:
			if extras.hurt_player.is_valid():
				extras.hurt_player.call(d)
	var layer := main.find_child("MissionsLayer", false, false) as MissionsLayer
	if layer != null:
		f.toast = func(t: String, d: String, s: float) -> void:
			if layer.hud != null:
				layer.hud.toast(t, d, s)
	main.world.add_child(f)
	var err := await f.prepare(main.play_wiring.ui)
	if err != "":
		return err
	main.rig.controls.action_context.add_source(f.offer)
	f.active = main.state == &"play"
	main.state_changed.connect(func(s: StringName) -> void:
		f.active = s == &"play"
		if s != &"play":
			f.put_back())
	main.title.new_game_requested.connect(f.put_back)
	f.place_on_stand()
	return ""


func prepare(ui: Node) -> String:
	var high := QualitySettings.shared().preset == QualitySettings.HIGH
	var near := 0 if high else 1
	if load_models:
		var err := await PlaneModel.load_scenes(get_tree(), &"light", near)
		if err != "":
			return err
	plane = PlayerPlane.create(&"light", PAINT, near if load_models else -1)
	plane.visible = false
	plane.process_mode = Node.PROCESS_MODE_DISABLED
	if world != null:
		plane.ground_y = world.drawn_ground_y
	add_child(plane)
	plane.crashed.connect(_on_crash)
	plane.bumped.connect(_on_bump)
	controls = PlaneControls.new()
	controls.exit_pressed.connect(get_out)
	controls.flaps_pressed.connect(_cycle_flaps)
	controls.gear_button.visible = false
	if ui != null:
		ui.add_child(controls)
	if load_models:
		_engine = _player3d("Engine", 16.0, 600.0, ENGINE_GAIN_DB)
		_beep = _player3d("StallBeep", 6.0, 60.0, -6.0)
		_door = _player3d("Door", 8.0, 80.0, -3.0)
	return ""


func _player3d(node_name: String, unit: float, far: float, db: float) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.name = node_name
	p.bus = &"Vehicles"
	p.unit_size = unit
	p.max_distance = far
	p.volume_db = db
	p.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
	plane.add_child(p)
	return p


## The stand's gate from the airport data: the aeroplane stands in the middle of the paved stand, nose
## away from the terminal. Returns whether the gate exists.
func place_on_stand() -> bool:
	var a := AirportRegistry.data().airport(AIRPORT_ID)
	if a.is_empty():
		return false
	for g: Dictionary in a["gates"]:
		if str(g["ref"]) != STAND_REF:
			continue
		var h := deg_to_rad(float(g["heading_deg"]))
		var fwd := Vector2(sin(h), -cos(h))
		var at := (g["pos"] as Vector2) - fwd * (AirportData.STAND_LENGTH * 0.5)
		var heading := fposmod(float(g["heading_deg"]) + 180.0, 360.0)
		var y := world.drawn_ground_y(WorldOrigin.to_scene(at)) if world != null else 0.0
		set_stand(WorldOrigin.to_scene_xz(at.x, at.y, y), PlaneFlight.yaw_for_heading(heading))
		return true
	return false


func set_stand(at: Vector3, yaw: float) -> void:
	stand = at
	stand_yaw = yaw
	stand_world = WorldOrigin.to_world(at)
	put_back()


func _stand_scene() -> Vector3:
	if stand_world == Vector2.INF:
		return stand
	return WorldOrigin.to_scene_xz(stand_world.x, stand_world.y, stand.y)


## The pilot out (at once) and the aeroplane back on its stand, engine off, doors shut.
func put_back() -> void:
	if flying():
		_eject(false)
	_back_in = -1.0
	_door_timer = -1.0
	if plane == null or stand == Vector3.INF:
		return
	plane.process_mode = Node.PROCESS_MODE_PAUSABLE
	plane.park(_stand_scene(), stand_yaw)
	plane.visible = true


func flying() -> bool:
	return driving != null and plane != null and driving.hold_target == plane


func offer() -> Variant:
	if not active or plane == null or plane.wrecked or not plane.visible or flying() or driving == null:
		return null
	if driving.mode() != &"foot" or rig.body.swimming or not rig.body.is_on_foot():
		return null
	var gap := _gap_to_plane(rig.body.global_position)
	if gap > OFFER_REACH:
		return null
	return ActionCandidate.make(Tr.t("act.fly"), ActionContext.P_BOARD, gap, board)


## How far a point is from the fuselage (its box, in the model frame), metres.
func _gap_to_plane(p: Vector3) -> float:
	var local := plane.global_transform.affine_inverse() * p
	return Vector2(maxf(0.0, absf(local.x) - 1.0), maxf(0.0, absf(local.z + 0.2) - 3.6)).length()


func board() -> bool:
	if plane == null or plane.wrecked or flying():
		return false
	if not driving.hold_for(MODE, plane, put_back):
		return false
	plane.process_mode = Node.PROCESS_MODE_PAUSABLE
	plane.open_doors(true)
	_play_door()
	rig.body.enter_vehicle(plane, plane.seat)
	if rig.body.figure != null:
		rig.body.figure.set_seat(plane.pilot_pose(), 1.0)
	plane.flight.engine_on = true
	plane.flight.brakes = 1.0
	controls.throttle = 0.0
	_aboard_for = 0.0
	_door_timer = DOOR_WAIT
	_stall_shown = false
	controls.visible = true
	controls.set_can_exit(false)
	controls.set_flaps_label(0)
	rig.camera.reach = CAMERA_REACH
	rig.camera.pitch = CAMERA_PITCH
	return true


func get_out() -> bool:
	if not flying():
		return false
	if not _can_exit():
		if toast.is_valid():
			toast.call(Tr.t("plane.stop_first"), "", 1.8)
		return false
	plane.flight.engine_on = false
	plane.flight.throttle = 0.0
	plane.flight.brakes = 1.0
	plane.open_doors(true)
	_play_door()
	_door_timer = 3.0
	_eject(false)
	return true


func _can_exit() -> bool:
	return plane.flight.on_ground and plane.flight.ground_speed() < 1.5 and _aboard_for > 0.8


func _eject(crash: bool) -> void:
	if plane == null:
		return
	var out := plane.global_transform * EXIT_POINT
	if crash:
		out = plane.global_position + plane.global_basis.x * -6.0
	if world != null:
		out.y = maxf(world.drawn_ground_y(out), out.y if plane.flight.on_ground else -INF) + 0.05
	else:
		out.y += 0.05
	if rig.body.figure != null:
		rig.body.figure.set_seat(null)
	rig.body.exit_vehicle(out, plane.flight.yaw)
	plane.stick = Vector2.ZERO
	plane.rudder = 0.0
	controls.visible = false
	if driving.hold_target == plane:
		driving.release_hold()
	rig.camera.reach = FollowCamera.DISTANCE
	rig.camera.snap()


func _cycle_flaps() -> void:
	if plane == null or not flying():
		return
	plane.flight.flaps = (plane.flight.flaps + 1) % 3
	controls.set_flaps_label(plane.flight.flaps)


func _on_crash(_at: Vector3, speed: float) -> void:
	if flying():
		_eject(true)
		if hurt_player.is_valid():
			hurt_player.call(CRASH_HURT)
	if toast.is_valid():
		toast.call(Tr.t("plane.crashed_title"), Tr.t("plane.crashed_detail"), 3.5)
	if rig != null and rig.camera != null:
		rig.camera.add_trauma(clampf(speed / 20.0, 0.5, 1.0))
	if _engine != null:
		_engine.stop()
	if Sound.enabled and Sound.library != null and _door != null:
		_door.stream = Sound.library.stream("vehicle.crash.heavy")
		_door.play()
	plane.visible = false
	plane.process_mode = Node.PROCESS_MODE_DISABLED
	_back_in = BACK_AFTER


func _on_bump(strength: float) -> void:
	if rig != null and rig.camera != null:
		rig.camera.add_trauma(strength * 0.5)
	if strength >= 0.45 and flying() and hurt_player.is_valid():
		hurt_player.call(HARD_HURT * strength)


## For the air traffic controller: the player's aircraft as a Dictionary, or {} when not flying one.
func aircraft_record() -> Dictionary:
	if not flying():
		return {}
	var f := plane.flight
	return {"pos": plane.global_position, "heading_deg": fposmod(-rad_to_deg(f.yaw), 360.0), "speed": f.velocity.length(), "on_ground": f.on_ground, "callsign": callsign}


func _physics_process(dt: float) -> void:
	if _door_timer > 0.0:
		_door_timer -= dt
		if _door_timer <= 0.0 and plane != null:
			plane.open_doors(false)
			_play_door()
	if _back_in > 0.0:
		_back_in -= dt
		if _back_in <= 0.0:
			put_back()
	if not flying():
		if plane != null and plane.process_mode != Node.PROCESS_MODE_DISABLED and plane.flight.on_ground and plane.flight.thrust_level <= 0.0 and plane.door_amount == 0.0:
			plane.process_mode = Node.PROCESS_MODE_DISABLED
		return
	var t0 := Time.get_ticks_usec()
	_aboard_for += dt
	var stick := Vector2(controls.roll_value(), controls.pitch_value()) if controls.visible else Vector2.ZERO
	var rudder := controls.rudder_value() if controls.visible else 0.0
	var brake := controls.brake_value() if controls.visible else 0.0
	var thr_delta := 0.0
	if driving.reads_devices:
		var k := Input.get_vector(&"player_left", &"player_right", &"player_forward", &"player_back")
		stick += k
		rudder += k.x
		thr_delta += (1.0 if Input.is_action_pressed(&"player_jump") else 0.0) - (1.0 if Input.is_action_pressed(&"player_run") else 0.0)
		thr_delta += Input.get_joy_axis(0, JOY_AXIS_TRIGGER_RIGHT) - Input.get_joy_axis(0, JOY_AXIS_TRIGGER_LEFT)
		if Input.is_key_pressed(KEY_B) or Input.is_action_pressed(&"drive_handbrake"):
			brake = 1.0
		if Input.is_action_just_pressed(&"drive_exit") and _aboard_for > 0.6:
			get_out()
			if not flying():
				return
		if Input.is_key_pressed(KEY_F) and _aboard_for > 0.6 and Engine.get_physics_frames() % 20 == 0:
			_cycle_flaps()
	var f := plane.flight
	controls.throttle = clampf(controls.throttle + thr_delta * PlaneControls.THROTTLE_RATE * dt, 0.0, 1.0)
	controls.update_throttle(dt)
	f.throttle = controls.throttle
	# The parking brake is released by the first push on the throttle; the wheel brake is held.
	f.brakes = 1.0 if (controls.throttle < 0.02 and f.on_ground and f.ground_speed() < 1.0) else brake
	plane.stick = stick.limit_length(1.0)
	plane.rudder = clampf(rudder, -1.0, 1.0)
	controls.set_can_exit(_can_exit())
	var agl := plane.agl if plane.agl != INF else 0.0
	controls.set_readout(Tr.t("plane.readout", [roundi(f.velocity.length() * 3.6), roundi(maxf(0.0, agl)), roundi(f.throttle * 100.0)]))
	if f.stall_warning or f.stalled:
		if not _stall_shown and toast.is_valid():
			toast.call(Tr.t("plane.stall"), "", 1.5)
		_stall_shown = true
	else:
		_stall_shown = false
	rig.camera.reach = CAMERA_REACH
	rig.camera.chase(plane.velocity, f.yaw, f.velocity.dot(f.forward()), f.v_max, dt)
	usec = Time.get_ticks_usec() - t0
	usec_max = maxi(usec_max, usec)


func _play_door() -> void:
	if _door != null and Sound.enabled and Sound.library != null:
		_door.stream = Sound.library.stream("door.car")
		_door.play()


func _process(_dt: float) -> void:
	if plane == null:
		return
	var f := plane.flight
	if _engine != null:
		var running := plane.visible and f.engine_on and Sound.enabled and not get_tree().paused
		if running and _engine.stream == null and Sound.library != null:
			_engine.stream = Sound.library.stream("engine.race.loop.2.on")
		if running and _engine.stream != null:
			if not _engine.playing:
				_engine.play()
			_engine.pitch_scale = lerpf(0.6, 1.5, f.thrust_level)
			_engine.volume_db = ENGINE_GAIN_DB + linear_to_db(lerpf(0.35, 1.0, f.thrust_level))
		elif _engine.playing:
			_engine.stop()
	if _beep != null:
		var warn := flying() and (f.stall_warning or f.stalled) and Sound.enabled
		if warn and _beep.stream == null and Sound.library != null:
			_beep.stream = Sound.library.stream("vehicle.reverse_beep")
		if warn and _beep.stream != null:
			if not _beep.playing:
				_beep.play()
		elif _beep.playing:
			_beep.stop()
