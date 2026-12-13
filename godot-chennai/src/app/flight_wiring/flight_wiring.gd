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
## - **Crash** (owner, 13 Dec 2026: "a proper crash with fire, burn it"): hitting a building fast, a
##   hard fall or the rotor meeting a wall at speed: sparks and flame where it hit (`crash_hit`), the
##   main rotor thrown off, the body bouncing off and falling, spinning and tipping over
##   (`HeliCrashFall`); on the ground (`PlayerHeli.wreck_down`) the pilot, still aboard until then,
##   is hurt badly (`hurt_player`: a knock-out, the usual respawn) and thrown clear, it explodes
##   (`crash_blast`: the fireball, the blast hurting and scattering people near), burns
##   `BURN_SECONDS` (`crash_burn`: the fire budget's flames and black smoke) and lies there a soot-
##   dark wreck; it is back on its pad `BACK_AFTER` seconds of game time after it came down.
## Title, pause to the title and NEW GAME put it back on the pad with the pilot out.
## Phone budget: the near model is LOD 1 on Low and Medium (LOD 0 on High only), the height is
## capped (`HeliFlight.CEILINGS`) so the street ring loaded round the player still fills the view.

const MODE := &"flying"
const OFFER_REACH := 5.5
const CAMERA_REACH := 15.0
const CAMERA_PITCH := 0.36
const BACK_AFTER := 45.0
## How long the wreck burns, and the engine bay the fire comes from (the model's frame: above the
## cabin, behind the mast).
const BURN_SECONDS := 24.0
const ENGINE_BAY := Vector3(0.0, 1.9, 0.9)
## The crash's hurt: more than the player's health (a knock-out), and a lighter one for a hard
## landing.
const CRASH_HURT := 400.0
const HARD_HURT := 12.0
## The rotor sound from the pilot's seat and outside, dB.
const ROTOR_GAIN_DB := 2.0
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
## The crash's effects (the driving wiring's, set by `add`; unset in tests without them):
## (node: Node3D, at: Vector3) -> void: the explosion where the wreck came down;
## (at: Vector3, normal: Vector3) -> void: sparks and a burst of flame where it hit;
## (node: Node3D, local: Vector3, seconds: float) -> void: the fire on the wreck (node's frame);
## (node: Node3D) -> void: its fire and smoke out (back on the pad).
var crash_blast: Callable = Callable()
var crash_hit: Callable = Callable()
var crash_burn: Callable = Callable()
var crash_clear: Callable = Callable()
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
## The helicopter's gun (owner, 10 Dec 2026): held FIRE (touch, R / pad RB) fires GUN_RATE rounds a
## second from the nose, pitched GUN_DOWN down, to GUN_RANGE metres; `gun_hit(from, to, normal, met)`
## is the combat wiring's (unset: tracer-less, no damage). It heats: GUN_BURST s of fire, then it
## cools for GUN_COOL s.
const GUN_RATE := 10.0
const GUN_RANGE := 170.0
const GUN_DOWN := 0.12
const GUN_BURST := 4.0
const GUN_COOL := 2.5
var gun_hit: Callable = Callable()
var _gun_in := 0.0
var _gun_heat := 0.0
var _gun_cooling := 0.0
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
	if main.combat != null:
		f.gun_hit = main.combat.heli_fire
	f.use_effects(main.play_wiring.wiring)
	# The police helicopter crashes the same way (`PoliceAirWiring`).
	if main.combat != null and main.combat.extras != null and main.combat.extras.air != null:
		var air := main.combat.extras.air
		air.crash_blast = f.crash_blast
		air.crash_hit = f.crash_hit
		air.crash_burn = f.crash_burn
		air.crash_clear = f.crash_clear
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
	_near_lod = near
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
	heli.wreck_down.connect(_on_wreck_down)
	heli.bumped.connect(_on_bump)
	controls = FlightControls.new()
	controls.exit_pressed.connect(get_out)
	if ui != null:
		ui.add_child(controls)
	# The sound is this node's, not a helicopter's, and follows the one being flown (G-1966): as a
	# child of the first helicopter it stayed behind, silent, when another was boarded.
	_rotor = AudioStreamPlayer3D.new()
	_rotor.name = "Rotor"
	_rotor.bus = &"Vehicles"
	_rotor.unit_size = 14.0
	_rotor.max_distance = 400.0
	_rotor.volume_db = ROTOR_GAIN_DB
	_rotor.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
	add_child(_rotor)
	return ""


## A body with the manifest's boxes and no model (tests without the GLBs).
static func _bare_heli() -> PlayerHeli:
	return PlayerHeli.create(-1, HeliModel.WHITE_RED)


## The crash's effects from the driving wiring's pools (`CrashEffects`, `ExplosionFx`; the fire
## budget is theirs): the explosion with its blast on vehicles and people, the burst at the hit, the
## fire on the wreck, and putting it out.
func use_effects(dw: DrivingWiring) -> void:
	crash_blast = func(node: Node3D, at: Vector3) -> void:
		if dw.explosions != null:
			dw.explosions.reduced_motion = dw.reduced_motion
			dw.explosions.explode(at + Vector3(0.0, 0.2, 0.0), node.global_position.y, Color(0.9, 0.9, 0.92), 1.4)
		dw.fire_started.emit(at, 1.0)
		dw.blast_vehicles(node, at)
		dw.exploded.emit(node, at)
		dw._blast_near(at)
	crash_hit = func(at: Vector3, normal: Vector3) -> void:
		if dw.effects != null:
			dw.effects.fire_burst(at, normal, 0.9)
			dw.effects.burst(at, normal, 1.0, 30, 12)
		dw.fire_started.emit(at, 0.6)
	crash_burn = func(node: Node3D, local: Vector3, seconds: float) -> void:
		if dw.effects != null:
			dw.effects.ignite(node, local, seconds)
	crash_clear = func(node: Node3D) -> void:
		if dw.effects != null:
			dw.effects.extinguish(node)
			dw.effects.stop_smoke(node)


## The scene point of a `PadFinder.step` result [world x, ground y, world z, heading].
static func pad_point(found: PackedFloat32Array) -> Vector3:
	return WorldOrigin.to_scene_xz(found[0], found[2], found[1])


## The pad is here (scene point on the ground, heading): the marker and the helicopter on it.
func set_pad(at: Vector3, heading: float) -> void:
	pad = at
	pad_heading = heading
	pad_world = WorldOrigin.to_world(at)
	var known := false
	for e: Array in _extra:
		known = known or (e[0] as Vector2).distance_to(pad_world) < 5.0
	if not known:
		_extra.append([pad_world, at.y, heading, null, heli])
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
	if heli.wrecked and crash_clear.is_valid():
		crash_clear.call(heli)
	heli.process_mode = Node.PROCESS_MODE_PAUSABLE
	heli.park(_pad_scene(), pad_heading)
	heli.visible = true


## More places to find a helicopter (owner, 10 Dec 2026: "add more helicopters in multiple places and
## a marker on the map"). `HeliPadSites` lists the places (the map marks each). The player comes
## within SITE_REACH of one: a pad is found there (once), painted, and a helicopter of its own
## stands on it. The one the player boards becomes `heli` (`_pick_heli`); the others stay parked,
## their physics off.
const SITE_REACH := 420.0
const SITE_EVERY := 1.5
var sites := PackedVector2Array()
## Found pads: [world Vector2, scene ground y, heading, marker node, its helicopter].
var _extra: Array = []
var _site_busy := -1
var _site_in := 0.0
var _sites_tried: Dictionary[int, bool] = {}
var _near_lod := 1


func _visit_sites(dt: float) -> void:
	_site_in -= dt
	if _site_in > 0.0 or flying() or heli == null:
		return
	_site_in = SITE_EVERY
	if sites.is_empty() and world != null and world.source != null:
		sites = HeliPadSites.sites(world.source)
	var me := WorldOrigin.to_world(rig.body.global_position)
	if _move_bad_pad(me):
		return
	# A site near the player with no pad yet: look for one.
	for i in sites.size():
		if _sites_tried.has(i) or sites[i].distance_to(me) > SITE_REACH:
			continue
		_sites_tried[i] = true
		# The start pad is a site too (its helicopter is there already).
		var known := false
		for e: Array in _extra:
			known = known or (e[0] as Vector2).distance_to(sites[i]) < 300.0
		if known:
			continue
		_site_busy = i
		finder.start(world, sites[i])
		return


## Pads are looked at again as the player comes near (G-1966): what is built there later (a police
## station's compound, a landmark) is in by then. One that no longer stands clear gets another place;
## true while one is being looked for.
const RECHECK_WITHIN := 130.0
const RECHECK_BEYOND := 25.0
var _moving: Array = []


func _move_bad_pad(me: Vector2) -> bool:
	if not load_models or world == null:
		return false
	for e: Array in _extra:
		var at: Vector2 = e[0]
		var h := e[4] as PlayerHeli
		var d := at.distance_to(me)
		if h == null or h.wrecked or not h.visible or d > RECHECK_WITHIN or d < RECHECK_BEYOND:
			continue
		if WorldOrigin.to_world(h.global_position).distance_to(at) > 3.0 or not world.world_ready_around(at):
			continue
		if not is_nan(finder.fits(get_world_3d().direct_space_state, at, false, PhysicsLayers.WORLD)):
			continue
		_moving = e
		finder.start(world, at)
		return true
	return false


func _moved(found: PackedFloat32Array) -> void:
	var e := _moving
	_moving = []
	var h := e[4] as PlayerHeli
	if found.is_empty():
		# Nowhere near: no helicopter here.
		h.visible = false
		h.collision_layer = 0
		return
	var at := Vector2(found[0], found[2])
	var scene := WorldOrigin.to_scene_xz(at.x, at.y, found[1])
	e[0] = at
	e[1] = found[1]
	e[2] = found[3]
	var marker := e[3] as Node3D
	if h == heli:
		pad = scene
		pad_heading = found[3]
		pad_world = at
		if marker == null:
			marker = _pad_mesh
	if marker != null:
		marker.global_transform = Transform3D(Basis(Vector3.UP, found[3]), scene + Vector3(0.0, 0.03, 0.0))
	h.park(scene, found[3])


func _extra_pad_found(found: PackedFloat32Array) -> void:
	var at := Vector2(found[0], found[2])
	var node: Node3D = null
	var h: PlayerHeli = null
	var scene := WorldOrigin.to_scene_xz(at.x, at.y, found[1])
	if load_models:
		node = PadMarker.make(PAD_RADIUS)
		add_child(node)
		node.global_transform = Transform3D(Basis(Vector3.UP, found[3]), scene + Vector3(0.0, 0.03, 0.0))
		h = _new_heli()
		h.park(scene, found[3])
	_extra.append([at, found[1], found[3], node, h])
	_site_busy = -1


## One more helicopter of the same make, parked and still (its physics off until it is boarded).
func _new_heli() -> PlayerHeli:
	var h := PlayerHeli.create(_near_lod, HeliModel.WHITE_RED)
	h.flight.ceiling = HeliFlight.ceiling_for(QualitySettings.shared().preset)
	if world != null:
		h.ground_y = world.drawn_ground_y
	add_child(h)
	h.crashed.connect(_on_crash)
	h.wreck_down.connect(_on_wreck_down)
	h.bumped.connect(_on_bump)
	h.process_mode = Node.PROCESS_MODE_DISABLED
	return h


## The helicopter nearest the player is the one to fly (they stand on different pads).
func _pick_heli() -> void:
	if flying() or _extra.size() < 2:
		return
	var best: PlayerHeli = heli
	var best_gap := _gap_to_heli(rig.body.global_position)
	for e: Array in _extra:
		var h := e[4] as PlayerHeli
		if h == null or h == heli or h.wrecked or not h.visible:
			continue
		var local := h.global_transform.affine_inverse() * rig.body.global_position
		var gap := Vector2(maxf(0.0, absf(local.x) - 1.3), maxf(0.0, absf(local.z + 0.4) - 2.6)).length()
		if gap < best_gap:
			best = h
			best_gap = gap
	if best != heli:
		heli = best
		for e: Array in _extra:
			if e[4] == heli:
				pad = WorldOrigin.to_scene_xz((e[0] as Vector2).x, (e[0] as Vector2).y, float(e[1]))
				pad_world = e[0]
				pad_heading = float(e[2])


func _gun(dt: float, fire: bool) -> void:
	_gun_in -= dt
	if _gun_cooling > 0.0:
		_gun_cooling -= dt
		fire = false
	if not fire or not heli.flight.can_lift() or heli.flight.grounded:
		_gun_heat = maxf(0.0, _gun_heat - dt * 1.5)
		return
	_gun_heat += dt
	if _gun_heat >= GUN_BURST:
		_gun_cooling = GUN_COOL
		_gun_heat = 0.0
		return
	if _gun_in > 0.0:
		return
	_gun_in = 1.0 / GUN_RATE
	var basis := heli.global_transform.basis
	var nose := -basis.z
	nose.y = 0.0
	nose = nose.normalized()
	var dir := (nose * cos(GUN_DOWN) + Vector3.DOWN * sin(GUN_DOWN) + basis.x * randf_range(-0.01, 0.01)).normalized()
	var from := heli.global_position + nose * 2.6 + Vector3.DOWN * 0.9
	var to := from + dir * GUN_RANGE
	var q := PhysicsRayQueryParameters3D.create(from, to, PhysicsLayers.WORLD | PhysicsLayers.VEHICLES)
	q.exclude = [heli.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	var normal := -dir
	var met: Object = null
	if not hit.is_empty():
		to = hit["position"] as Vector3
		normal = hit["normal"] as Vector3
		met = hit.get("collider") as Object
	if gun_hit.is_valid():
		gun_hit.call(from, to, normal, met)


func _pad_scene() -> Vector3:
	# The pad's scene point follows the floating origin from its world point.
	if pad_world == Vector2.INF:
		return pad
	return WorldOrigin.to_scene_xz(pad_world.x, pad_world.y, pad.y)


func flying() -> bool:
	return driving != null and driving.hold_target == heli and heli != null


## The ACTION button's offer: FLY beside the parked helicopter, on foot.
func offer() -> Variant:
	if active and heli != null and not flying() and rig != null:
		_pick_heli()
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


## The hit: sparks and flame where it struck, the camera jolted; the pilot rides the fall down.
func _on_crash(at: Vector3, speed: float) -> void:
	if toast.is_valid():
		toast.call(Tr.t("flight.crashed_title"), Tr.t("flight.crashed_detail"), 3.5)
	if rig != null and rig.camera != null:
		rig.camera.add_trauma(clampf(speed / 20.0, 0.4, 1.0))
	if crash_hit.is_valid() and heli != null:
		var fwd := heli.flight.forward()
		crash_hit.call(at + fwd * 2.4 + Vector3(0.0, 1.6, 0.0), -fwd)


## Down on the ground: the pilot hurt and thrown clear, the explosion, the fire, the black wreck
## (owner, 10 and 13 Dec 2026: "it should blast and burn"); back on its pad after BACK_AFTER.
func _on_wreck_down(at: Vector3) -> void:
	if heli == null:
		return
	if flying():
		_eject(true)
		if hurt_player.is_valid():
			hurt_player.call(CRASH_HURT)
	if rig != null and rig.camera != null:
		rig.camera.add_trauma(0.8)
	if crash_blast.is_valid():
		crash_blast.call(heli, at)
	if heli.model != null:
		heli.model.scorch()
	if crash_burn.is_valid():
		crash_burn.call(heli, heli.wreck_point(ENGINE_BAY), BURN_SECONDS)
	_back_in = BACK_AFTER


func _on_bump(strength: float) -> void:
	if rig != null and rig.camera != null:
		rig.camera.add_trauma(strength * 0.5)
	if strength >= 0.45 and flying() and hurt_player.is_valid():
		hurt_player.call(HARD_HURT * strength)


func _physics_process(dt: float) -> void:
	if finder.busy() and load_models:
		var found := finder.step(get_world_3d().direct_space_state)
		if not _moving.is_empty():
			if found.size() == 4 or not finder.busy():
				_moved(found)
		elif found.size() == 4:
			if pad == Vector3.INF:
				set_pad(pad_point(found), found[3])
			else:
				_extra_pad_found(found)
	elif load_models and pad != Vector3.INF and active:
		_visit_sites(dt)
	if _back_in > 0.0:
		_back_in -= dt
		if _back_in <= 0.0:
			put_back()
	_open_haze(heli.agl if flying() and heli.agl != INF else 0.0)
	if not flying():
		# Parked and still: no physics of its own until boarded (one ray and a slide a step saved).
		if heli != null and heli.process_mode != Node.PROCESS_MODE_DISABLED and heli.flight.grounded and heli.flight.power <= 0.0 and (not heli.wrecked or heli.settled()):
			heli.process_mode = Node.PROCESS_MODE_DISABLED
		return
	var t0 := Time.get_ticks_usec()
	_aboard_for += dt
	var stick := controls.stick_value() if controls.visible else Vector2.ZERO
	var lift := controls.lift_value() if controls.visible else 0.0
	if driving.reads_devices:
		stick += Input.get_vector(&"player_left", &"player_right", &"player_back", &"player_forward")
		# The controller's left stick (the pad actions, not the keys') flies: x turns, y pitches.
		stick += ControlActions.pad_move()
		lift += (1.0 if Input.is_action_pressed(&"player_jump") else 0.0) - (1.0 if Input.is_action_pressed(&"player_run") else 0.0)
		lift += Input.get_joy_axis(0, JOY_AXIS_TRIGGER_RIGHT) - Input.get_joy_axis(0, JOY_AXIS_TRIGGER_LEFT)
		if Input.is_action_just_pressed(&"drive_exit") and _aboard_for > 0.6:
			get_out()
			if not flying():
				return
	var fire := controls.visible and controls.fire_value()
	if driving.reads_devices:
		fire = fire or Input.is_action_pressed(&"player_fire")
	_gun(dt, fire)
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
	# The camera always trails the nose, also hovering and backing (a negative speed swung it round
	# to the rear: the owner's "back" complaint): a steady, slightly higher view.
	rig.camera.chase(v, heli.flight.yaw, maxf(2.0, heli.flight.forward_speed()), HeliFlight.MAX_FORWARD, dt)
	usec = Time.get_ticks_usec() - t0
	usec_max = maxi(usec_max, usec)


## The haze opens with height (G-1961): at the streets' own reach from 100 m up the whole city was white.
const HAZE_FROM := 8.0
const HAZE_FULL := 70.0
## More than this showed the edge of the loaded streets from 150 m.
const HAZE_REACH := 2.2
var environment: CityEnvironment = null


func _open_haze(agl: float) -> void:
	if environment == null or not is_instance_valid(environment):
		if agl <= HAZE_FROM:
			return
		environment = get_tree().root.find_child("CityEnvironment", true, false) as CityEnvironment
		if environment == null:
			return
	environment.air_reach = haze_reach(agl)


## How much further the haze reaches `agl` metres above the ground.
static func haze_reach(agl: float) -> float:
	return lerpf(1.0, HAZE_REACH, clampf(inverse_lerp(HAZE_FROM, HAZE_FULL, agl), 0.0, 1.0))


func _process(_dt: float) -> void:
	if _rotor == null or heli == null:
		return
	_rotor.global_position = heli.global_position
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
