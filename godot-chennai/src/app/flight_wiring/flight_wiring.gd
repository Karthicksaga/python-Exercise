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
## - **Fire** (G-1920): FIRE (the button above UP, key R, pad RB) holds the nose gun (`HeliGun`: 300
##   rounds, ten a second, rearmed on boarding). The round leaves the nose towards where the camera's
##   centre meets the world (else straight ahead and a little down), draws a tracer and a flash
##   (`GunFx`), and where it lands hurts fighters through `CombatWiring.air_shot` (`Combat.blast`).
##   Nothing fires where a peace zone forbids violence (`may_fire`); every round is gunfire for the
##   police and the wanted level.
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
## The gun's muzzle in the helicopter's frame (under the nose), and how far the aim ray reaches
## past the gun's own range so the aim point is still found.
const MUZZLE := Vector3(0.0, 0.75, -2.9)
## Seconds before the peace zone's refusal is asked again while FIRE stays held.
const REFUSE_EVERY := 1.5
## A round's mask: the world and vehicles (the aim also meets people).
const SHOT_MASK := PhysicsLayers.WORLD | PhysicsLayers.VEHICLES
const AIM_MASK := PhysicsLayers.WORLD | PhysicsLayers.VEHICLES | PhysicsLayers.PEOPLE
const CAMERA_SHAKE := 0.02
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
## The nose gun and its effects (the tracer pool and puffs are the combat wiring's).
var gun := HeliGun.new()
var fx: GunFx = null
var puffs: HitPuffs = null
## (from: Vector3, to: Vector3, met: Object) -> void: a round landed (scene points): the damage and
## the police's ears (`CombatWiring.air_shot`).
var on_shot: Callable = Callable()
## (world point: Vector2) -> bool: false and a quiet word where a peace zone forbids violence.
var may_fire: Callable = Callable()
## Rounds fired this flight, and where the last one ended (scene).
var shots_fired := 0
var last_end := Vector3.INF
var _refuse_for := 0.0
var _dry_shown := false
var _ray := PhysicsRayQueryParameters3D.new()
var _excluded: Array[RID] = []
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
	if main.combat != null:
		var cw := main.combat
		f.fx = cw.gunplay.fx
		f.puffs = cw.puffs
		f.on_shot = cw.air_shot
	if main.culture != null:
		f.may_fire = main.culture.allow_violence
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
	gun.rearm()
	_dry_shown = false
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
	heli.stick = stick.limit_length(1.0)
	heli.lift = clampf(lift, -1.0, 1.0)
	gun.tick(dt)
	_refuse_for = maxf(0.0, _refuse_for - dt)
	var trigger := controls.visible and controls.fire_held()
	if driving.reads_devices and Input.is_action_pressed(&"player_fire"):
		trigger = true
	if trigger:
		_fire()
	else:
		_dry_shown = false
	controls.set_ammo(gun.ammo)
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
## From the air the view opens too (19 Dec 2026: the owner saw only white haze and no clouds from the
## helicopter): with height the streets load this much further out, the camera sees as far, the haze
## moves out with them, as a distance haze where the renderer draws one, so the nearer city is clear and
## the haze only hides the loaded edge, and the sky shows its clouds on every preset.
const AIR_VIEW := 1.8
## The distance haze in the air: clear to this share of the loaded reach, full just past the unloaded edge.
const AIR_CLEAR := 0.6
const AIR_EDGE := 20.0
var environment: CityEnvironment = null
## The ground's own view (load and unload distance, camera far, cloud layers), kept while flying.
var _ground_view: Dictionary = {}


func _open_haze(agl: float) -> void:
	if agl <= HAZE_FROM and _ground_view.is_empty() and (environment == null or not is_instance_valid(environment)):
		return
	if environment == null or not is_instance_valid(environment):
		environment = get_tree().root.find_child("CityEnvironment", true, false) as CityEnvironment
	if environment != null:
		environment.air_reach = haze_reach(agl)
	var reach := air_view(agl)
	if reach <= 1.0:
		_land_view()
		return
	var streamer := world.streamer if world != null else null
	var cam := rig.camera.camera if rig != null and rig.camera != null else null
	if _ground_view.is_empty():
		_ground_view = {
			"load": streamer.load_distance if streamer != null else 0.0,
			"unload": streamer.unload_distance if streamer != null else 0.0,
			"far": cam.far if cam != null else 0.0,
			"clouds": environment.cloud_layers if environment != null else 0,
		}
	var reach_load := float(_ground_view["load"])
	var unload := float(_ground_view["unload"])
	if streamer != null and reach_load > 0.0:
		streamer.load_distance = reach_load * reach
		streamer.unload_distance = unload * reach
	if cam != null:
		cam.far = maxf(float(_ground_view["far"]), (unload * reach) + 150.0)
	if environment == null:
		return
	if reach_load > 0.0:
		environment.air_depth = Vector2(reach_load * reach * AIR_CLEAR, (unload + AIR_EDGE) * reach)
	if reach >= 1.0 + (AIR_VIEW - 1.0) * 0.5:
		environment.cloud_layers = maxi(int(_ground_view["clouds"]), 1)


## Back on the ground (or out of the helicopter): the preset's own view again.
func _land_view() -> void:
	if _ground_view.is_empty():
		return
	var streamer := world.streamer if world != null else null
	if streamer != null and float(_ground_view["load"]) > 0.0:
		streamer.load_distance = float(_ground_view["load"])
		streamer.unload_distance = float(_ground_view["unload"])
	var cam := rig.camera.camera if rig != null and rig.camera != null else null
	if cam != null:
		cam.far = float(_ground_view["far"])
	if environment != null and is_instance_valid(environment):
		environment.air_depth = Vector2.ZERO
		environment.cloud_layers = int(_ground_view["clouds"])
	_ground_view = {}


## How much further the haze reaches `agl` metres above the ground.
static func haze_reach(agl: float) -> float:
	return lerpf(1.0, HAZE_REACH, clampf(inverse_lerp(HAZE_FROM, HAZE_FULL, agl), 0.0, 1.0))


## How much further the streets load and the camera sees `agl` metres above the ground (steps of 0.05,
## so the view is not rebuilt every frame).
static func air_view(agl: float) -> float:
	return snappedf(lerpf(1.0, AIR_VIEW, clampf(inverse_lerp(HAZE_FROM, HAZE_FULL, agl), 0.0, 1.0)), 0.05)


## One round if the trigger is ready: aim, peace zone, the belt, then the tracer and the damage.
func _fire() -> void:
	if gun.ammo <= 0:
		if not _dry_shown and toast.is_valid():
			toast.call(Tr.t("flight.no_ammo"), "", 1.5)
		_dry_shown = true
		return
	if not gun.ready() or _refuse_for > 0.0:
		return
	var from := heli.global_transform * MUZZLE
	var dir := _aim_dir(from)
	var end := from + dir * HeliGun.RANGE
	var met: Object = null
	var hit := false
	var normal := -dir
	var space := heli.get_world_3d().direct_space_state if heli.is_inside_tree() else null
	if space != null:
		_ray.from = from
		_ray.to = end
		_ray.collision_mask = SHOT_MASK
		_ray.exclude = _excluded_rids()
		var r := space.intersect_ray(_ray)
		if not r.is_empty():
			end = r["position"] as Vector3
			normal = r["normal"] as Vector3
			hit = true
			met = r.get("collider") as Object
	if may_fire.is_valid():
		var here := WorldOrigin.to_world(from)
		var there := WorldOrigin.to_world(end)
		if not bool(may_fire.call(here)) or not bool(may_fire.call(there)):
			_refuse_for = REFUSE_EVERY
			return
	if not gun.try_fire():
		return
	shots_fired += 1
	last_end = end
	if fx != null:
		fx.tracer(from, end)
		fx.flash(from, dir, 1.3)
	if hit:
		CombatFx.puff(puffs, end, normal, 0.5)
	if rig != null and rig.camera != null:
		rig.camera.add_trauma(CAMERA_SHAKE)
	if on_shot.is_valid():
		on_shot.call(from, end, met if met is TrafficVehicleView else null)


## The round's direction: at where the camera's centre meets the world (the crosshair a chase view
## has), within the gun's range; else straight ahead and a little down.
func _aim_dir(from: Vector3) -> Vector3:
	var yaw := heli.flight.yaw
	var ahead := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var fallback := (ahead * cos(HeliGun.DEPRESSION) + Vector3.DOWN * sin(HeliGun.DEPRESSION)).normalized()
	var cam: Camera3D = rig.camera.camera if rig != null and rig.camera != null else null
	if cam == null or not cam.is_inside_tree():
		return fallback
	var o := cam.global_position
	var d := -cam.global_basis.z.normalized()
	var space := heli.get_world_3d().direct_space_state
	_ray.from = o
	_ray.to = o + d * (HeliGun.RANGE + CAMERA_REACH * 3.0)
	_ray.collision_mask = AIM_MASK
	_ray.exclude = _excluded_rids()
	var r := space.intersect_ray(_ray)
	var aim := (r["position"] as Vector3) if not r.is_empty() else _ray.to
	var to_aim := aim - from
	# Behind the nose or on top of the gun: the fixed direction.
	if to_aim.length() < 4.0 or to_aim.normalized().dot(ahead) < 0.35:
		return fallback
	return to_aim.normalized()


func _excluded_rids() -> Array[RID]:
	if _excluded.size() != 2:
		_excluded = [heli.get_rid(), rig.body.get_rid()]
	return _excluded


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
