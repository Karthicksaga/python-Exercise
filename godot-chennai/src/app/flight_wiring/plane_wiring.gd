class_name PlaneWiring
extends Node3D
## The aeroplane the player can fly (G-2310), wired into the game like the helicopter (`FlightWiring`):
## - **The stands**: `FLEET`: a light aircraft and two airliners wait on stands of Chennai Airport
##   (gates of the airport data), nose away from the terminal so each can taxi straight out. Nothing is
##   searched: the airport is data (`AirportData`), the stands are paved by `AirportLayer`. Any of them
##   can be boarded and flown; `plane` is the one aboard (or the nearest one, before boarding).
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
## The aircraft of the airport the player can fly: type, stand (gate ref), the door on foot (model
## frame x, z: the offer's centre), where the pilot steps out (model frame, on the ground), the
## camera's distance, the engine pitch range.
const FLEET: Array[Dictionary] = [
	{"type": &"light", "gate": "Bay 95", "door": Vector2(-1.0, -0.4), "exit": Vector3(-2.2, 0.0, -0.4), "camera": 24.0, "pitch": Vector2(0.6, 1.5)},
	{"type": &"airliner", "gate": "Bay 97", "door": Vector2(-2.0, -11.4), "exit": Vector3(-4.6, 0.0, -11.4), "camera": 60.0, "pitch": Vector2(0.35, 0.9)},
	{"type": &"airliner", "gate": "Bay 98", "door": Vector2(-2.0, -11.4), "exit": Vector3(-4.6, 0.0, -11.4), "camera": 60.0, "pitch": Vector2(0.35, 0.9)},
]
const OFFER_REACH := 5.0
const CAMERA_REACH := 24.0
const CAMERA_PITCH := 0.3
const BACK_AFTER := 25.0
const CRASH_HURT := 400.0
const HARD_HURT := 12.0
## Door shut this long after boarding; opened this long before the pilot steps out.
const DOOR_WAIT := 1.4
## Walking to the open door: m/s, and the longest it may take (s). The door starts opening at once.
const WALK_SPEED := 2.0
const WALK_MAX := 2.6
const ENGINE_GAIN_DB := -4.0
const PAINT := Color(0.92, 0.92, 0.9)

var world: CityWorld
var rig: PlayerRig
var driving: Driving
## The aircraft aboard, or the one the player stands nearest (the first before anything else).
var plane: PlayerPlane = null
## Every aircraft of `FLEET`, in its order; `stands` holds each one's stand [scene point, yaw, world x, z].
var planes: Array[PlayerPlane] = []
var stands: Array[Array] = []
var controls: PlaneControls = null
var hurt_player: Callable = Callable()
var toast: Callable = Callable()
var active := false
## False: no model (tests set the stands themselves).
var load_models := true
## The first stand (kept for tests and the cheat): scene point on the ground and the yaw it faces.
var stand := Vector3.INF
var stand_yaw := 0.0
var stand_world := Vector2.INF
## The player's callsign on the radio.
var callsign := "Madras 247"
var _engine: AudioStreamPlayer3D = null
var _beep: AudioStreamPlayer3D = null
var _door: AudioStreamPlayer3D = null
var _back_in: Array[float] = []
var _aboard_for := 0.0
var _door_timer := -1.0
var _walking := false
var _walk_t := 0.0
var _walk_dur := 1.0
var _walk_from := Vector3.ZERO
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


## Adds the aeroplanes to the game (`Main`): one call from the composition root. "" or the error.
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
	f.place_on_stands()
	return ""


func prepare(ui: Node) -> String:
	# The nearest level on every preset: only it has the doors, and it is drawn within 40 to 90 m only
	# (6.5k and 7.7k triangles), so a phone pays for one aircraft at a time.
	var near := 0
	var loaded: Dictionary[StringName, bool] = {}
	for spec in FLEET:
		var type: StringName = spec["type"]
		if load_models and not loaded.has(type):
			var err := await PlaneModel.load_scenes(get_tree(), type, near)
			if err != "":
				return err
			loaded[type] = true
		var pl := PlayerPlane.create(type, PAINT, near if load_models else -1)
		pl.visible = false
		pl.process_mode = Node.PROCESS_MODE_DISABLED
		if world != null:
			pl.ground_y = world.drawn_ground_y
		add_child(pl)
		pl.crashed.connect(_on_crash.bind(pl))
		pl.bumped.connect(_on_bump.bind(pl))
		planes.append(pl)
		stands.append([Vector3.INF, 0.0, INF, INF])
		_back_in.append(-1.0)
	plane = planes[0]
	controls = PlaneControls.new()
	controls.exit_pressed.connect(get_out)
	controls.flaps_pressed.connect(_cycle_flaps)
	controls.gear_pressed.connect(_toggle_gear)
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
	add_child(p)
	return p


func _spec_of(pl: PlayerPlane) -> Dictionary:
	return FLEET[maxi(0, planes.find(pl))]


## The stands from the airport data: each aircraft in the middle of the paved stand of its gate, nose
## away from the terminal. Returns how many were placed.
func place_on_stands() -> int:
	var a := AirportRegistry.data().airport(AIRPORT_ID)
	if a.is_empty():
		return 0
	var placed := 0
	for i in planes.size():
		for g: Dictionary in a["gates"]:
			if str(g["ref"]) != str(FLEET[i]["gate"]):
				continue
			var h := deg_to_rad(float(g["heading_deg"]))
			var fwd := Vector2(sin(h), -cos(h))
			var at := (g["pos"] as Vector2) - fwd * (AirportData.STAND_LENGTH * 0.5)
			var heading := fposmod(float(g["heading_deg"]) + 180.0, 360.0)
			var y := world.drawn_ground_y(WorldOrigin.to_scene(at)) if world != null else 0.0
			set_stand_of(i, WorldOrigin.to_scene_xz(at.x, at.y, y), PlaneFlight.yaw_for_heading(heading))
			placed += 1
	return placed


## Where aircraft `i` stands (scene point on the ground and the yaw it faces); it is put there now.
func set_stand_of(i: int, at: Vector3, yaw: float) -> void:
	var w := WorldOrigin.to_world(at)
	stands[i] = [at, yaw, w.x, w.y]
	if i == 0:
		stand = at
		stand_yaw = yaw
		stand_world = w
	_put_back(i)


## The first aircraft's stand (tests).
func set_stand(at: Vector3, yaw: float) -> void:
	set_stand_of(0, at, yaw)


func _stand_scene(i: int) -> Vector3:
	var st: Array = stands[i]
	if st[2] == INF:
		return st[0]
	return WorldOrigin.to_scene_xz(float(st[2]), float(st[3]), (st[0] as Vector3).y)


## The pilot out (at once) and every aircraft back on its stand, engine off, doors shut.
func put_back() -> void:
	if _walking:
		_walking = false
		rig.body.collision_layer = PlayerController.LAYER_PLAYER
		rig.body.collision_mask = PlayerController.LAYER_WORLD | PlayerController.LAYER_PEOPLE | PlayerController.LAYER_VEHICLES
		if driving.hold_target == plane:
			driving.release_hold()
	if flying():
		_eject(false)
	_door_timer = -1.0
	for i in planes.size():
		_put_back(i)


func _put_back(i: int) -> void:
	_back_in[i] = -1.0
	var pl := planes[i]
	if (stands[i] as Array)[0] == Vector3.INF:
		return
	pl.process_mode = Node.PROCESS_MODE_PAUSABLE
	pl.park(_stand_scene(i), float((stands[i] as Array)[1]))
	pl.visible = true


func flying() -> bool:
	return driving != null and plane != null and driving.hold_target == plane


func offer() -> Variant:
	if not active or flying() or driving == null:
		return null
	if driving.mode() != &"foot" or rig.body.swimming or not rig.body.is_on_foot():
		return null
	var best: PlayerPlane = null
	var best_gap := OFFER_REACH
	for pl in planes:
		if pl.wrecked or not pl.visible:
			continue
		var gap := _gap_to_door(pl, rig.body.global_position)
		if gap <= best_gap:
			best_gap = gap
			best = pl
	if best == null:
		return null
	plane = best
	return ActionCandidate.make(Tr.t("act.fly"), ActionContext.P_BOARD, best_gap, board)


## How far a point is from the aircraft's door, metres (on the ground plane).
func _gap_to_door(pl: PlayerPlane, p: Vector3) -> float:
	var local := pl.global_transform.affine_inverse() * p
	return Vector2(local.x, local.z).distance_to(_spec_of(pl)["door"] as Vector2)


## Boarding: the door opens, the player walks to it (the body passes through the aircraft), steps
## in and sits, the door shuts. False when it cannot be now.
func board() -> bool:
	if plane == null or plane.wrecked or flying():
		return false
	if not driving.hold_for(MODE, plane, put_back):
		return false
	plane.process_mode = Node.PROCESS_MODE_PAUSABLE
	plane.open_doors(true)
	_play_door()
	_attach_sounds()
	var door: Vector2 = _spec_of(plane)["door"]
	var to := plane.global_transform * Vector3(door.x, 0.0, door.y)
	to.y = rig.body.global_position.y
	_walk_from = rig.body.global_position
	_walk_dur = clampf(_walk_from.distance_to(to) / WALK_SPEED, 0.4, WALK_MAX)
	_walk_t = 0.0
	_walking = true
	rig.body.collision_layer = 0
	rig.body.collision_mask = 0
	rig.body.velocity = Vector3.ZERO
	_aboard_for = 0.0
	return true


func is_boarding() -> bool:
	return _walking


## At the door: into the pilot's seat, the engine starts, the door shuts a moment later.
func _sit() -> void:
	_walking = false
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
	controls.gear_button.visible = plane.flight.retractable
	controls.set_gear_down(true)
	rig.camera.reach = float(_spec_of(plane)["camera"])
	rig.camera.pitch = CAMERA_PITCH


## One step of the walk to the door: the body glides at walking pace, the figure walks.
func _walk_step(dt: float) -> void:
	_walk_t += dt
	var door: Vector2 = _spec_of(plane)["door"]
	var to := plane.global_transform * Vector3(door.x, 0.0, door.y)
	to.y = _walk_from.y
	var k := clampf(_walk_t / _walk_dur, 0.0, 1.0)
	var at := _walk_from.lerp(to, k)
	rig.body.global_position = at
	rig.body.velocity = Vector3.ZERO
	var dir := to - at
	if dir.length() > 0.1:
		rig.body.yaw = atan2(-dir.x, -dir.z)
	if rig.body.figure != null:
		rig.body.figure.advance(dt, WALK_SPEED if k < 1.0 else 0.0, true)
	if k >= 1.0:
		_sit()


## The sound players ride on the aircraft being flown.
func _attach_sounds() -> void:
	for n: AudioStreamPlayer3D in [_engine, _beep, _door]:
		if n != null:
			if n.get_parent() != null:
				n.get_parent().remove_child(n)
			plane.add_child(n)


func get_out() -> bool:
	if not flying() or _walking:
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
	var out := plane.global_transform * (_spec_of(plane)["exit"] as Vector3)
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


func _toggle_gear() -> void:
	if plane == null or not flying() or not plane.flight.retractable:
		return
	plane.flight.gear_down = not plane.flight.gear_down
	controls.set_gear_down(plane.flight.gear_down)


func _on_crash(_at: Vector3, speed: float, pl: PlayerPlane) -> void:
	if flying() and plane == pl:
		_eject(true)
		if hurt_player.is_valid():
			hurt_player.call(CRASH_HURT)
	if toast.is_valid():
		toast.call(Tr.t("plane.crashed_title"), Tr.t("plane.crashed_detail"), 3.5)
	if rig != null and rig.camera != null:
		rig.camera.add_trauma(clampf(speed / 20.0, 0.5, 1.0))
	if _engine != null and plane == pl:
		_engine.stop()
	if Sound.enabled and Sound.library != null and _door != null and plane == pl:
		_door.stream = Sound.library.stream("vehicle.crash.heavy")
		_door.play()
	pl.visible = false
	pl.process_mode = Node.PROCESS_MODE_DISABLED
	_back_in[planes.find(pl)] = BACK_AFTER


func _on_bump(strength: float, pl: PlayerPlane) -> void:
	if rig != null and rig.camera != null:
		rig.camera.add_trauma(strength * 0.5)
	if strength >= 0.45 and flying() and plane == pl and hurt_player.is_valid():
		hurt_player.call(HARD_HURT * strength)


## For the air traffic controller: the player's aircraft as a Dictionary, or {} when not flying one.
func aircraft_record() -> Dictionary:
	if not flying() or _walking:
		return {}
	var f := plane.flight
	return {"pos": plane.global_position, "heading_deg": fposmod(-rad_to_deg(f.yaw), 360.0), "speed": f.velocity.length(), "on_ground": f.on_ground, "callsign": callsign}


func _physics_process(dt: float) -> void:
	if _door_timer > 0.0:
		_door_timer -= dt
		if _door_timer <= 0.0 and plane != null:
			plane.open_doors(false)
			_play_door()
	for i in planes.size():
		if _back_in[i] > 0.0:
			_back_in[i] -= dt
			if _back_in[i] <= 0.0:
				_put_back(i)
	for pl in planes:
		if pl != plane or not flying():
			# Parked and still: no physics of its own until boarded (one ray and a slide a step saved).
			if pl.process_mode != Node.PROCESS_MODE_DISABLED and pl.visible and pl.flight.on_ground and pl.flight.thrust_level <= 0.0 and pl.door_amount == 0.0 and pl != plane:
				pl.process_mode = Node.PROCESS_MODE_DISABLED
	if not flying():
		if plane != null and plane.process_mode != Node.PROCESS_MODE_DISABLED and plane.flight.on_ground and plane.flight.thrust_level <= 0.0 and plane.door_amount == 0.0:
			plane.process_mode = Node.PROCESS_MODE_DISABLED
		return
	if _walking:
		_walk_step(dt)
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
		if Input.is_key_pressed(KEY_G) and _aboard_for > 0.6 and Engine.get_physics_frames() % 20 == 0:
			_toggle_gear()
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
	rig.camera.reach = float(_spec_of(plane)["camera"])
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
			var range_: Vector2 = _spec_of(plane)["pitch"]
			if not _engine.playing:
				_engine.play()
			_engine.pitch_scale = lerpf(range_.x, range_.y, f.thrust_level)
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
