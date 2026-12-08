class_name FlightWiring
extends Node3D
## The helicopter the player can fly (decision G-1502), wired into the game:
## - **The pad**: once the streets round the start are in, a clear, flat patch of open ground near
##   the start (`PadFinder`: no building, tree, pole or wall within the rotor's reach, off the
##   carriageway) gets a painted helipad and the helicopter parked on it, nose to the start.
## - **Boarding**: on foot beside it the ACTION button offers FLY; the player sits in the pilot's
##   seat (`PlayerController.enter_vehicle`, the pilot's seat pose), the driving rules hold the
##   rider in the mode &"flying" (`Driving.hold_for`: the walking and driving controls hide, the
##   camera follows the helicopter, and a teleport, respawn or NEW GAME takes the pilot out).
## - **Flying**: `FlightControls` (the stick where steering is, UP/DOWN where GAS/BRAKE are, the
##   height and speed read-out), keys (W/S forward and back, A/D turn, Space up, Shift down, E out)
##   and a pad (left stick, RT up, LT down, B out). The camera chases from farther back.
## - **Out**: GET OUT shows once it stands on the ground; the pilot steps out by the right door.
## - **Crash**: hitting a building fast, a hard fall or the rotor meeting a wall at speed: the pilot
##   is hurt badly (`hurt_player`, usually a knock-out) and thrown clear, and the helicopter is back
##   on its pad `BACK_AFTER` seconds of game time later.
## Title, pause to the title and NEW GAME put it back on the pad with the pilot out.
## Phone budget: the near model is LOD 1 on Low and Medium (LOD 0 on High only), the height is
## capped (`HeliFlight.CEILINGS`) so the street ring loaded round the player still fills the view.

const MODE := &"flying"
const OFFER_REACH := 5.5
const CAMERA_REACH := 15.0
const CAMERA_PITCH := 0.36
const BACK_AFTER := 20.0
## The crash's hurt: more than the player's health (a knock-out), and a lighter one for a hard
## landing.
const CRASH_HURT := 400.0
const HARD_HURT := 12.0
## The rotor sound from the pilot's seat and outside, dB.
const ROTOR_GAIN_DB := -2.0
## Pad size (the painted disc), metres.
const PAD_RADIUS := 6.5

var world: CityWorld
var rig: PlayerRig
var driving: Driving
var heli: PlayerHeli = null
var controls: FlightControls = null
var finder := PadFinder.new()
## (damage: float) -> void: hurts the player (the fight's rules).
var hurt_player: Callable = Callable()
## (title: String, detail: String, seconds: float) -> void: the HUD's toast.
var toast: Callable = Callable()
## Play (true) or a menu.
var active := false
## False: no model, no pad search on its own (tests set `pad` themselves).
var load_models := true
## The pad: scene point on the ground and the heading it faces; INF until found.
var pad := Vector3.INF
var pad_heading := 0.0
## World point the pad stands on (x, z), for the origin shifts.
var pad_world := Vector2.INF
var _pad_mesh: Node3D = null
var _rotor: AudioStreamPlayer3D = null
var _back_in := -1.0
var _aboard_for := 0.0
var _hard_shown := false
var _ceiling_shown := false
## Main-thread cost of a flying step, µs (the last and the most).
var usec := 0
var usec_max := 0


static func make(w: CityWorld, r: PlayerRig, d: Driving) -> FlightWiring:
	var f := FlightWiring.new()
	f.name = "Flight"
	f.world = w
	f.rig = r
	f.driving = d
	f.process_mode = Node.PROCESS_MODE_PAUSABLE
	return f


## Adds the helicopter to the game (`Main`): one call from the composition root. "" or the error.
static func add(main: Main) -> String:
	if main.world == null or main.rig == null or main.play_wiring == null:
		return ""
	var f := FlightWiring.make(main.world, main.rig, main.play_wiring.driving)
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
	f.finder.start(main.world, main.world.spawn["point"] as Vector2)
	return ""


## Loading work: the model (worker threads), the controls under `ui`, the sound player.
func prepare(ui: Node) -> String:
	var high := QualitySettings.shared().preset == QualitySettings.HIGH
	var near := 0 if high else 1
	if load_models:
		var err := await HeliModel.load_scenes(get_tree(), near)
		if err != "":
			return err
	heli = PlayerHeli.create(near, HeliModel.WHITE_RED) if load_models else _bare_heli()
	heli.flight.ceiling = HeliFlight.ceiling_for(QualitySettings.shared().preset)
	heli.visible = false
	heli.process_mode = Node.PROCESS_MODE_DISABLED
	if world != null:
		heli.ground_y = world.drawn_ground_y
	add_child(heli)
	heli.crashed.connect(_on_crash)
	heli.bumped.connect(_on_bump)
	controls = FlightControls.new()
	controls.exit_pressed.connect(get_out)
	if ui != null:
		ui.add_child(controls)
	if load_models:
		_rotor = AudioStreamPlayer3D.new()
		_rotor.name = "Rotor"
		_rotor.bus = &"Vehicles"
		_rotor.unit_size = 14.0
		_rotor.max_distance = 400.0
		_rotor.volume_db = ROTOR_GAIN_DB
		_rotor.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
		heli.add_child(_rotor)
	return ""


## A body with the manifest's boxes and no model (tests without the GLBs).
static func _bare_heli() -> PlayerHeli:
	return PlayerHeli.create(-1, HeliModel.WHITE_RED)


## The scene point of a `PadFinder.step` result [world x, ground y, world z, heading].
static func pad_point(found: PackedFloat32Array) -> Vector3:
	return WorldOrigin.to_scene_xz(found[0], found[2], found[1])


## The pad is here (scene point on the ground, heading): the marker and the helicopter on it.
func set_pad(at: Vector3, heading: float) -> void:
	pad = at
	pad_heading = heading
	pad_world = WorldOrigin.to_world(at)
	if _pad_mesh == null and load_models:
		_pad_mesh = PadMarker.make(PAD_RADIUS)
		add_child(_pad_mesh)
	if _pad_mesh != null:
		_pad_mesh.global_transform = Transform3D(Basis(Vector3.UP, heading), at + Vector3(0.0, 0.03, 0.0))
	put_back()


## The pilot out (at once) and the helicopter back on its pad, engine off.
func put_back() -> void:
	if flying():
		_eject(false)
	_back_in = -1.0
	if heli == null or pad == Vector3.INF:
		return
	heli.process_mode = Node.PROCESS_MODE_PAUSABLE
	heli.park(_pad_scene(), pad_heading)
	heli.visible = true


func _pad_scene() -> Vector3:
	# The pad's scene point follows the floating origin from its world point.
	if pad_world == Vector2.INF:
		return pad
	return WorldOrigin.to_scene_xz(pad_world.x, pad_world.y, pad.y)


func flying() -> bool:
	return driving != null and driving.hold_target == heli and heli != null


## The ACTION button's offer: FLY beside the parked helicopter, on foot.
func offer() -> Variant:
	if not active or heli == null or heli.wrecked or not heli.visible or flying() or driving == null:
		return null
	if driving.mode() != &"foot" or rig.body.swimming or not rig.body.is_on_foot():
		return null
	var gap := _gap_to_heli(rig.body.global_position)
	if gap > OFFER_REACH:
		return null
	return ActionCandidate.make(Tr.t("act.fly"), ActionContext.P_BOARD, gap, board)


## How far a point is from the helicopter's body (its fuselage box), metres.
func _gap_to_heli(p: Vector3) -> float:
	var local := heli.global_transform.affine_inverse() * p
	return Vector2(maxf(0.0, absf(local.x) - 1.3), maxf(0.0, absf(local.z + 0.4) - 2.6)).length()


## Into the pilot's seat; the rotor spins up. False when it cannot be now.
func board() -> bool:
	if heli == null or heli.wrecked or flying():
		return false
	# Stopped at once (teleport, respawn, NEW GAME): the pilot out and the helicopter on its pad.
	if not driving.hold_for(MODE, heli, put_back):
		return false
	heli.process_mode = Node.PROCESS_MODE_PAUSABLE
	rig.body.enter_vehicle(heli, heli.seat)
	if rig.body.figure != null:
		rig.body.figure.set_seat(PlayerHeli.pilot_pose(), 1.0)
	heli.flight.engine_on = true
	_aboard_for = 0.0
	_hard_shown = false
	controls.visible = true
	controls.set_can_exit(false)
	rig.camera.reach = CAMERA_REACH
	rig.camera.pitch = CAMERA_PITCH
	return true


## GET OUT: only standing on the ground and nearly still.
func get_out() -> bool:
	if not flying():
		return false
	if not _can_exit():
		if toast.is_valid():
			toast.call(Tr.t("flight.land_first"), "", 1.8)
		return false
	_eject(false)
	return true


func _can_exit() -> bool:
	return heli.flight.grounded and heli.velocity.length() < 1.0 and _aboard_for > 0.6


## The pilot out by the right door (or thrown clear in a crash); the controls back to walking.
func _eject(crash: bool) -> void:
	if heli == null:
		return
	var out := heli.global_transform * PlayerHeli.EXIT_POINT
	if crash:
		out = heli.global_position + heli.global_basis.x * 4.0
	if world != null:
		out.y = maxf(world.drawn_ground_y(out), out.y if heli.flight.grounded else -INF) + 0.05
	else:
		out.y += 0.05
	if rig.body.figure != null:
		rig.body.figure.set_seat(null)
	rig.body.exit_vehicle(out, heli.flight.yaw)
	heli.flight.engine_on = false
	heli.stick = Vector2.ZERO
	heli.lift = 0.0
	controls.visible = false
	if driving.hold_target == heli:
		driving.release_hold()
	rig.camera.reach = FollowCamera.DISTANCE
	rig.camera.snap()


func _on_crash(_at: Vector3, speed: float) -> void:
	var was := flying()
	if was:
		_eject(true)
		if hurt_player.is_valid():
			hurt_player.call(CRASH_HURT)
	if toast.is_valid():
		toast.call(Tr.t("flight.crashed_title"), Tr.t("flight.crashed_detail"), 3.5)
	if rig != null and rig.camera != null:
		rig.camera.add_trauma(clampf(speed / 20.0, 0.4, 1.0))
	heli.visible = false
	heli.process_mode = Node.PROCESS_MODE_DISABLED
	_back_in = BACK_AFTER


func _on_bump(strength: float) -> void:
	if rig != null and rig.camera != null:
		rig.camera.add_trauma(strength * 0.5)
	if strength >= 0.45 and flying() and hurt_player.is_valid():
		hurt_player.call(HARD_HURT * strength)


func _physics_process(dt: float) -> void:
	if finder.busy() and pad == Vector3.INF and load_models:
		var found := finder.step(get_world_3d().direct_space_state)
		if found.size() == 4:
			set_pad(pad_point(found), found[3])
	if _back_in > 0.0:
		_back_in -= dt
		if _back_in <= 0.0:
			put_back()
	if not flying():
		# Parked and still: no physics of its own until boarded (one ray and a slide a step saved).
		if heli != null and heli.process_mode != Node.PROCESS_MODE_DISABLED and heli.flight.grounded and heli.flight.power <= 0.0:
			heli.process_mode = Node.PROCESS_MODE_DISABLED
		return
	var t0 := Time.get_ticks_usec()
	_aboard_for += dt
	var stick := controls.stick_value() if controls.visible else Vector2.ZERO
	var lift := controls.lift_value() if controls.visible else 0.0
	if driving.reads_devices:
		stick += Input.get_vector(&"player_left", &"player_right", &"player_back", &"player_forward")
		lift += (1.0 if Input.is_action_pressed(&"player_jump") else 0.0) - (1.0 if Input.is_action_pressed(&"player_run") else 0.0)
		lift += Input.get_joy_axis(0, JOY_AXIS_TRIGGER_RIGHT) - Input.get_joy_axis(0, JOY_AXIS_TRIGGER_LEFT)
		if Input.is_action_just_pressed(&"drive_exit") and _aboard_for > 0.6:
			get_out()
			if not flying():
				return
	heli.stick = stick.limit_length(1.0)
	heli.lift = clampf(lift, -1.0, 1.0)
	controls.set_can_exit(_can_exit())
	var agl := heli.agl if heli.agl != INF else 0.0
	controls.set_readout(Tr.t("flight.readout", [roundi(maxf(0.0, agl)), roundi(heli.velocity.length() * 3.6)]))
	if heli.agl != INF and heli.agl >= heli.flight.ceiling - 1.0 and heli.lift > 0.0:
		if not _ceiling_shown and toast.is_valid():
			toast.call(Tr.t("flight.ceiling"), "", 2.0)
		_ceiling_shown = true
	elif heli.agl != INF and heli.agl < heli.flight.ceiling - 10.0:
		_ceiling_shown = false
	rig.camera.reach = CAMERA_REACH
	var v := heli.velocity
	rig.camera.chase(v, heli.flight.yaw, heli.flight.forward_speed(), HeliFlight.MAX_FORWARD, dt)
	usec = Time.get_ticks_usec() - t0
	usec_max = maxi(usec_max, usec)


func _process(_dt: float) -> void:
	if _rotor == null or heli == null:
		return
	var spinning := heli.visible and heli.flight.power > 0.02 and Sound.enabled and not get_tree().paused
	if spinning and _rotor.stream == null and Sound.library != null:
		_rotor.stream = Sound.library.stream("heli.rotor")
	if spinning and _rotor.stream != null:
		if not _rotor.playing:
			_rotor.play()
		_rotor.pitch_scale = lerpf(0.55, 1.0, heli.flight.power)
		_rotor.volume_db = ROTOR_GAIN_DB + linear_to_db(maxf(0.05, heli.flight.power))
	elif _rotor.playing:
		_rotor.stop()
