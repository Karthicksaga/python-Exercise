class_name DrivingWiring
extends Node
## Composition glue between `Driving` (vehicles), the player's `FollowCamera` and `PlayerRig`
## (player) and the touch `DrivingControls` (ui), so none of those modules knows the others
## (AGENTS.md boundaries, decision G-78). Holds no gameplay: it copies touch state in, pushes HUD
## state out, swaps the on-foot and driving controls, and points the camera at what `Driving`
## says to follow, chasing the vehicle while driving (`FollowCamera.chase`, G-65, G-79). It also
## registers GET IN with the walking controls' `ActionContext` (the ACTION button, G-176), turns
## crashes into haptics (G-178) and tells the controls when the vehicle is reversing on hold.
## Crash feedback (G-272…G-274): every felt hit (bump to throw) bursts sparks and glass from the
## contact (`CrashEffects`, sized by the band and the kinds), shakes the camera (trauma by band;
## none with reduced motion); a traffic vehicle that was hit honks back a moment later (`reaction`).
## Fire comes only from a body's health (G-990, `VehicleHealth`): every vehicle past clean (the
## player's, parked ones, AI traffic and police cars) is stepped here; it smokes from the bonnet,
## then flames come out of it (a toast tells the driver to get out), then it explodes (a fireball,
## a shake, people near by hurt) or burns out, smoulders, and the wreck fades away. The HUD's
## health bar shows the driven vehicle's body.
## The blast (G-1320…G-1324, the owner's play test of 7 Dec 2026): the vehicle is gone at once
## (hidden, out of the physics and the groups; a traffic or police view is handed back by its
## owner), `ExplosionFx` draws the flash, fireball, ring, debris, smoke and scorch, vehicles near
## by are dented and set alight on a short fuse (`BlastRules`: a chain with a delay), the camera
## shakes and the pad buzzes by distance, and `exploded` tells the composition root, which hands
## it to `CombatWiring.blast` (the player knocked out, people and officers killed).

var driving: Driving
var controls: DrivingControls
var camera: FollowCamera
var rig: PlayerRig
var action_source: Callable = Callable()
var _followed: Node3D = null
var _settings: ControlSettings = null
## Sparks, glass and smoke (one per wiring, in `WorldOrigin.GROUP`).
var effects: CrashEffects = null
## The blasts' fireball, debris, smoke column and scorch (G-1323; in `WorldOrigin.GROUP`).
var explosions: ExplosionFx = null
## The driven vehicle caught fire (G-1321): the composition root plays the warning sound.
signal fire_warning(at: Vector3)
## Peace zones: no crash effects or camera shake inside, no GET IN (G-481); null: none.
var peace: PeaceZones = null
## No camera shake (the platform's reduced-motion flag by default).
var reduced_motion: bool = TitleMenu.platform_reduces_motion()
## Camera trauma per band (game-feel tiers: bump small, shaken medium, fall and thrown large).
const TRAUMA := {&"bump": 0.18, &"shaken": 0.45, &"fall": 0.65, &"thrown": 0.9}
## A hit traffic driver honks this long after the hit (game seconds).
const HONK_AFTER := 0.6
## Someone hit by the player reacts (a honk): the kind of the vehicle hit (&"bike", &"car", …).
signal reaction(kind: StringName, at: Vector3)
signal fire_started(at: Vector3, strength: float)
signal fire_loop_state(on: bool, at: Vector3)
signal impact_voice(kind: String, at: Vector3)
## A vehicle exploded (G-990): the node and the scene point.
signal exploded(node: Node3D, at: Vector3)
var _honk_in := -1.0
var _honk_kind: StringName = &""
var _honk_at := Vector3.ZERO
var _fire_was_active := false
## GET OUT was pressed while moving (G-494): BRAKE is held for the player until the vehicle is
## slow enough to leave, then the rider gets out. GAS, a crash or leaving the seat cancels it.
var stopping_to_exit := false


func _ready() -> void:
	var q := QualitySettings.shared()
	if not q.changed.is_connected(_on_quality):
		q.changed.connect(_on_quality)


func _on_quality() -> void:
	apply_fire_budget(FireBudget.from_values(QualitySettings.shared().current()))


## The preset's fire and blast counts (G-1324) for the crash effects and the blasts.
func apply_fire_budget(b: FireBudget) -> void:
	if effects != null:
		effects.apply_budget(b)
	if explosions != null:
		explosions.apply_budget(b)


## GET OUT: out now when slow enough, else stop first and get out then.
func get_out() -> void:
	var v := driving.vehicle
	if driving.mode() != &"driving" or v == null:
		return
	if absf(v.forward_speed()) <= Driving.EXIT_SPEED or v.body.stage() == VehicleHealth.Stage.BURNING:
		stopping_to_exit = false
		driving.exit()
		return
	stopping_to_exit = true
	if controls != null:
		controls.show_toast(UiStrings.text(&"stopping_to_get_out"))


## GET IN, offered to the ACTION button while a vehicle is within reach on foot.
func _get_in() -> Variant:
	var v := driving.nearest_vehicle()
	if v == null:
		return null
	# Vehicles stay outside a peace zone (G-481): nothing to get into there.
	if peace != null and not peace.allows("boarding", WorldOrigin.to_world(driving.rider.position())):
		return null
	var gap := v.global_position.distance_to(driving.rider.position())
	return ActionCandidate.make(Tr.t("act.get_in"), ActionContext.P_BOARD, gap, func() -> void: driving.enter(driving.nearest_vehicle()))


func _on_crash(v: Vehicle, outcome: CrashRules.Outcome) -> void:
	var settings := _settings if _settings != null else ControlSettings.shared()
	HapticsPlan.play(HapticsPlan.crash(outcome.type, outcome.damage), settings, DeviceTracker.shared().current)
	feedback(v, outcome)


## The look and feel of a hit: effects, camera shake, smoke when wrecked, the other's reaction.
func feedback(v: Vehicle, outcome: CrashRules.Outcome) -> void:
	# A peace zone has no sparks, glass or shaking (G-481); the hit is still felt in the vehicle's wobble.
	if peace != null and not peace.allows("crash_effects", WorldOrigin.to_world(v.global_position)):
		return
	if camera != null:
		camera.shake_strength = 0.0 if reduced_motion else 1.0
		camera.add_trauma(float(TRAUMA.get(outcome.type, 0.0)))
	var hit := outcome.hit
	if effects != null and hit != null:
		var plan := burst_plan(v.type.kind, hit.other_kind, outcome.type, outcome.impact_kmh)
		# Sparks and glass only: a hit no longer sets anything alight by itself (G-990, the crash
		# fire of 09e0d36a lit a fireball on every hit over 16 km/h); fire comes from the body's health.
		effects.burst(hit.point, hit.normal, plan.z, int(plan.x), int(plan.y))
	if hit != null and hit.other is TrafficVehicleView and outcome.type != &"none":
		_honk_in = HONK_AFTER
		_honk_kind = hit.other_kind
		_honk_at = hit.point
		impact_voice.emit("panic", hit.point)


## Where smoke and flames come from in a vehicle's frame: the engine at the front of cars, autos
## and buses, under the seat of a two-wheeler.
static func engine_point(t: VehicleType) -> Vector3:
	var h := t.spec.half_extents
	return Vector3(0.0, h.y * 0.6, -h.z * 0.7 if not t.leans else 0.0)


## The body and type of a vehicle node (a drivable `Vehicle` or an AI `TrafficVehicleView`).
static func body_of(n: Node) -> VehicleHealth:
	var v := n as Vehicle
	if v != null:
		return v.body
	var t := n as TrafficVehicleView
	return t.body if t != null else null


static func type_of(n: Node) -> VehicleType:
	var v := n as Vehicle
	if v != null:
		return v.type
	var t := n as TrafficVehicleView
	return t.variant.type if t != null else null


## Every damaged vehicle one step on (G-990): the fire burns down, events turn into smoke, flames,
## the explosion and the fade. Only vehicles past clean are in the group (a handful at most).
## The player getting in, after his figure's own step of the frame: nothing of him goes through the
## bodywork (`BoardTuck`).
class RiderTuck extends Node:
	const Tuck := preload("res://src/app/board_tuck.gd")
	var wiring: DrivingWiring = null
	## The side he gets in from, as he starts to sit.
	var _side := 1

	func _ready() -> void:
		process_physics_priority = 50

	func _physics_process(_dt: float) -> void:
		var d := wiring.driving
		if d == null or d.boarding == null or d.boarding_vehicle == null or d.boarding.direction != "in":
			return
		var link := d.rider as PlayerRiderLink
		if link == null or link.player == null or link.player.figure == null or link.player.figure.poser == null:
			return
		var b := d.boarding
		var phase := b.phase()
		if not (phase in [&"climb", &"sit", &"close", &"settle"]):
			return
		# The feet start over the sill as he ducks in; the arms are held in all the way (a carjack: he
		# drives off, so the hand comes free for the wheel as the door shuts).
		var u := b.seated()
		if b.entry.aisle.is_empty() and phase == &"climb":
			u = 0.2 * smoothstep(0.6, 1.0, b.phase_progress())
		elif phase == &"sit":
			u = 0.2 + 0.8 * u if b.entry.aisle.is_empty() and not b.entry.door == "none" else u
		var arms := 0.0
		if b.pulls() and b.entry.door == "hinged":
			match phase:
				&"climb":
					arms = smoothstep(0.0, 0.12, b.phase_progress())
				&"close":
					arms = 1.0 - smoothstep(0.6, 1.0, b.phase_progress())
				_:
					arms = 1.0
		else:
			arms = sin(PI * u)
		var back := link.player.figure.global_basis.inverse() * d.boarding_vehicle.global_basis.z
		if b.seated() < 0.05:
			_side = 1 if (d.boarding_vehicle.global_transform.affine_inverse() * link.player.global_position).x >= 0.0 else -1
		Tuck.apply(link.player.figure.poser, u, _side, d.boarding_vehicle.type.leans, arms, back.normalized())


func step_bodies(dt: float) -> void:
	for n in get_tree().get_nodes_in_group(VehicleHealth.GROUP):
		var node := n as Node3D
		if node == null or not node.is_inside_tree():
			continue
		var body := body_of(node)
		var t := type_of(node)
		if body == null or t == null:
			continue
		var v := node as Vehicle
		if v != null:
			v.step_body(dt)
		else:
			(node as TrafficVehicleView).step_body(dt)
		for e in body.consume_events():
			_on_body_event(node, t, body, e)
		if body.stage() == VehicleHealth.Stage.WRECK:
			if effects != null and not body.smouldering():
				effects.stop_smoke(node)
			_fade_wreck(node, body.fade())
	if effects != null:
		# Smoke and fire on a vehicle that was repaired or handed back clean (a respawned traffic
		# car, a police car back in the pool) stop: at most a few attached at once. A burning
		# helicopter wreck has no vehicle body: its owner puts its fire out (`FlightWiring`,
		# `PoliceAirWiring`).
		for node in effects.attached():
			var b := body_of(node)
			if b == null and node.is_inside_tree() and (node is PlayerHeli or node is PoliceAirWiring):
				continue
			if b == null or b.stage() == VehicleHealth.Stage.CLEAN or not node.is_inside_tree():
				effects.stop_smoke(node)
				effects.extinguish(node)


func _on_body_event(node: Node3D, t: VehicleType, body: VehicleHealth, e: StringName) -> void:
	var engine := engine_point(t)
	var at := node.global_transform * engine
	var driven := driving != null and node == driving.vehicle
	match e:
		&"smoking":
			if effects != null:
				effects.smoke(node, engine)
			if driven and controls != null:
				controls.show_toast(Tr.t("ctl.vehicle_smoking"))
		&"ignited":
			if effects != null:
				effects.smoke(node, engine + Vector3(0, 0.3, 0), true)
				# As long as the body's fire lasts (a chain blast's fuse is shorter, G-1320).
				effects.ignite(node, engine, minf(body.burn_left(), t.durability.burn_seconds) + 1.0)
				effects.fire_burst(at, Vector3.UP, 0.4)
			fire_started.emit(at, 0.4)
			if driven:
				# Get out now (G-1321): the toast and a warning sound, no countdown.
				if controls != null:
					controls.show_toast(Tr.t("ctl.vehicle_fire"))
				fire_warning.emit(at)
		&"exploded", &"burned_out":
			var blast := e == &"exploded"
			if effects != null:
				effects.extinguish(node)
				if blast:
					effects.fire_burst(at + Vector3(0, 0.3, 0), Vector3.UP, 1.0)
					effects.burst(at, Vector3.UP, 1.0, 30, 24)
					effects.stop_smoke(node)
				else:
					effects.smoke(node, engine)
			if blast:
				# The vehicle is gone (G-1322): the fireball, debris, smoke and scorch are the blast's.
				var centre := node.global_position
				if explosions != null:
					explosions.reduced_motion = reduced_motion
					explosions.explode(centre + Vector3(0, 0.2, 0), _ground_under(node), _paint_of(node), 1.0)
				fire_started.emit(at, 1.0)
				blast_vehicles(node, centre)
				exploded.emit(node, centre)
				_blast_near(centre)
			if driven and controls != null:
				controls.show_toast(Tr.t("ctl.vehicle_burned"))


## The explosion shakes the camera and buzzes the phone or pad by distance (G-1320; none of the
## shake under reduced motion) and marks the rider's own count (`RiderLink.health`) on foot; the
## player's real health, the knock-out, is `CombatWiring.blast`'s (the composition root connects
## `exploded`). The driver still inside is thrown clear by `Driving`.
func _blast_near(at: Vector3) -> void:
	if driving == null or driving.rider == null:
		return
	var d := driving.rider.position().distance_to(at)
	if driving.mode() == &"driving" and driving.vehicle != null:
		d = driving.vehicle.global_position.distance_to(at)
	if camera != null and d < BlastRules.SHAKE_REACH:
		camera.shake_strength = 0.0 if reduced_motion else 1.0
		camera.add_trauma(BlastRules.shake(d))
	var plan := BlastRules.haptics(d)
	if not plan.is_empty():
		HapticsPlan.play(plan, _control_settings(), DeviceTracker.shared().current)
	if driving.mode() == &"foot":
		driving.rider.hurt(minf(BlastRules.person_damage(d), driving.rider.health))


## Every vehicle near a blast at `centre` (scene) but `source` itself (G-1320, `BlastRules`): dented
## by distance, set alight on a short fuse within `CHAIN_REACH` (it goes up a moment later: a chain
## with a delay), a free body pushed away. Found with one sphere query on the vehicles' layer.
## Returns how many were set alight.
func blast_vehicles(source: Node3D, centre: Vector3) -> int:
	if not is_inside_tree():
		return 0
	var space := get_viewport().get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = BlastRules.DENT_REACH
	q.shape = sphere
	q.transform = Transform3D(Basis.IDENTITY, centre)
	q.collision_mask = PhysicsLayers.VEHICLES
	q.collide_with_areas = false
	var lit := 0
	var seen: Dictionary[Node3D, bool] = {}
	for hit: Dictionary in space.intersect_shape(q, 32):
		var node := hit["collider"] as Node3D
		if node == null or node == source or seen.has(node) or not node.is_inside_tree():
			continue
		seen[node] = true
		var d := node.global_position.distance_to(centre)
		var dent := BlastRules.dent_kmh(d)
		var fuse := BlastRules.chain_fuse(d)
		var v := node as Vehicle
		var view := node as TrafficVehicleView
		if v != null:
			if v.body.gone():
				continue
			v.add_damage(dent)
			if fuse > 0.0 and v.body.blast_fuse(fuse):
				lit += 1
			v.step_body(0.0)
			if not v.freeze:
				var away := (v.global_position - centre)
				away.y = 0.0
				var push := maxf(0.0, 1.0 - d / BlastRules.DENT_REACH) * 4.0
				v.apply_central_impulse((away.normalized() * push + Vector3.UP * push * 0.4) * v.mass)
		elif view != null:
			if view.body != null and view.body.gone():
				continue
			if dent < VehicleHealth.FELT_FROM and fuse <= 0.0:
				continue
			view.take_hit(maxf(dent, VehicleHealth.FELT_FROM + 1.0) if fuse > 0.0 else dent)
			if fuse > 0.0 and view.body.blast_fuse(fuse):
				lit += 1
			view.step_body(0.0)
	return lit


## The ground under a vehicle (scene height), for the scorch and the debris.
static func _ground_under(node: Node3D) -> float:
	var v := node as Vehicle
	if v != null:
		return v.global_position.y + v.model.position.y
	var view := node as TrafficVehicleView
	if view != null:
		return view.global_position.y - view.ride_height()
	return node.global_position.y


static func _paint_of(node: Node3D) -> Color:
	var v := node as Vehicle
	if v != null:
		return v.variant.paint
	var view := node as TrafficVehicleView
	return view.paint if view != null else Color(0.3, 0.3, 0.32)


## A wreck sinks out of sight as it fades, then is put away: a `Vehicle` hidden, out of the physics
## and of the vehicle group (it is not freed: missions and parking may still hold it); a traffic
## view is handed back by `TrafficDamage` and a police car by `PoliceWiring`.
func _fade_wreck(node: Node3D, f: float) -> void:
	if f <= 0.0:
		return
	var v := node as Vehicle
	var body := body_of(node)
	if body != null and body.gone():
		# Blown up (G-1322): gone at once, not sinking. A traffic or police view is hidden now and
		# handed back by its owner at the AI's next step (no invisible car stays on the road).
		if v == null:
			(node as TrafficVehicleView).set_shown(false)
			return
		f = 1.0
	var model: VehicleModel = v.model if v != null else (node as TrafficVehicleView).model
	if not model.has_meta(&"rest_y"):
		model.set_meta(&"rest_y", model.position.y)
	model.position.y = float(model.get_meta(&"rest_y")) - 1.6 * f
	if f >= 1.0 and v != null:
		v.visible = false
		v.freeze = true
		v.collision_layer = 0
		v.remove_from_group(Vehicle.GROUP)
		v.remove_from_group(VehicleHealth.GROUP)
		if effects != null:
			effects.stop_smoke(v)


## How many sparks and shards a hit throws, and how hard (x sparks, y shards, z strength 0..1):
## glass from the windows and lamps of cars, autos and buses (a bike only has its lamp), sparks
## from metal on metal or on a wall, more the harder the hit.
static func burst_plan(kind: StringName, other_kind: StringName, band: StringName, kmh: float) -> Vector3:
	var s := clampf((kmh - CrashRules.BUMP_FROM) / 50.0, 0.0, 1.0)
	var glass := maxf(_glass(kind), 0.5 * _glass(other_kind))
	var sparks := roundi(lerpf(3.0, 30.0, s))
	var shards := 0
	if band != &"bump":
		shards = roundi(lerpf(4.0, 36.0, s) * glass)
	return Vector3(sparks, shards, s)


## Glass in a kind: 1 windows and lamps, a quarter for a bike's lamp, none for a wall.
static func _glass(kind: StringName) -> float:
	if kind == &"":
		return 0.0
	return 0.25 if kind == &"bike" else 1.0


static func wire(d: Driving, c: DrivingControls, player_rig: PlayerRig) -> DrivingWiring:
	var w := DrivingWiring.new()
	w.name = "DrivingWiring"
	w.driving = d
	w.controls = c
	w.rig = player_rig
	w.camera = player_rig.camera if player_rig != null else null
	# Before `Driving` (-10) in each step, so the touch state is fresh; the camera runs last (100).
	w.process_physics_priority = -20
	var tuck := RiderTuck.new()
	tuck.wiring = w
	w.add_child(tuck)
	if c != null:
		c.exit_pressed.connect(w.get_out)
		c.horn_pressed.connect(d.press_horn)
		c.gear_requested.connect(d.select_gear)
		c.camera_pressed.connect(w.cycle_camera)
		d.toast.connect(c.show_toast)
	if player_rig != null and player_rig.controls != null:
		w.action_source = player_rig.controls.action_context.add_source(w._get_in)
		w._settings = player_rig.controls.settings
	d.crashed.connect(w._on_crash)
	d.bumped.connect(w._on_bump)
	d.splashed.connect(func(_v: Vehicle, at: Vector3, strength: float) -> void: w.effects.splash(at, strength))
	w.effects = CrashEffects.new()
	w.effects.add_to_group(WorldOrigin.GROUP)
	w.add_child(w.effects)
	w.explosions = ExplosionFx.new()
	w.explosions.add_to_group(WorldOrigin.GROUP)
	w.add_child(w.explosions)
	w.apply_fire_budget(FireBudget.from_values(QualitySettings.shared().current()))
	d.mode_changed.connect(w._on_mode)
	return w


func _on_bump(v: Vehicle, outcome: CrashRules.Outcome) -> void:
	var settings := _settings if _settings != null else ControlSettings.shared()
	HapticsPlan.play(HapticsPlan.crash(&"bump", 0.0), settings, DeviceTracker.shared().current)
	feedback(v, outcome)


func _on_mode(mode: StringName) -> void:
	if mode != &"driving":
		stopping_to_exit = false
	var v := driving.vehicle
	if controls != null:
		controls.set_mode(mode, "ctl.siren" if v != null and v.has_siren() else "ctl.horn")
	if rig != null and rig.controls != null:
		# The walking controls (stick, ACTION, JUMP) only on foot.
		rig.controls.visible = mode == &"foot"


func _physics_process(dt: float) -> void:
	if _honk_in >= 0.0:
		_honk_in -= dt
		if _honk_in < 0.0:
			reaction.emit(_honk_kind, _honk_at)
	step_bodies(dt)
	if effects != null:
		var is_burning := effects.burning() > 0
		if is_burning or _fire_was_active:
			_fire_was_active = is_burning
			fire_loop_state.emit(is_burning, effects.burning_centre())
	if controls != null:
		driving.touch_gas = controls.gas_held()
		driving.touch_brake = controls.brake_held()
		driving.touch_handbrake = controls.handbrake_held()
		driving.touch_steer = controls.steer_value()
	_stop_to_exit_step()
	if camera == null:
		return
	var t := driving.camera_target()
	if t != _followed and t != null:
		camera.follow(t)
		var v := t as Vehicle
		camera.reach = v.type.camera_distance if v != null else FollowCamera.DISTANCE
		_set_vehicle_view(v)
		_followed = t
	_carjack_view(dt)
	# The Controls tab's reverse mode (G-607): "D/R only" turns hold-BRAKE-to-reverse off.
	driving.reverse_hold.enabled = _control_settings().reverse_mode != ControlSettings.REVERSE_PILL
	var driven := driving.vehicle
	if driving.mode() == &"driving" and driven != null:
		camera.reverse_gear = 1 if driving.gearbox.gear == "R" else 0
		camera.chase(driven.linear_velocity, driven.yaw(), driven.forward_speed(), driven.type.spec.max_speed, dt)
	_step_cockpit()
	_step_eyes(dt)


## The driver's eyes stay ahead of his own neck. At full lock the arms reach round the wheel and the
## seated body leans 0.11 m forward after them: the neck passed the eyes, and the shoulders and shirt
## filled both sides of the view. The eyes go forward with it, smoothly, and come back.
const EYES_AHEAD := 0.07
const EYES_MOST := 0.16
const EYES_RATE := 8.0
var _eyes_forward := 0.0


func _step_eyes(dt: float) -> void:
	if camera == null or not camera.in_driver_view() or driving.vehicle == null or not DriverView.closed(driving.vehicle.type):
		_eyes_forward = 0.0
		return
	var v := driving.vehicle
	var link := driving.rider as PlayerRiderLink
	var fig := link.player.figure if link != null else null
	if fig == null or fig.poser == null:
		return
	var base := DriverView.of(v.type).eye - v.model.position
	var neck := v.model.global_transform.affine_inverse() * (fig.global_transform * fig.poser.at(PoseRig.HEAD))
	var need := clampf(base.z - (neck.z - EYES_AHEAD), 0.0, EYES_MOST)
	_eyes_forward += (need - _eyes_forward) * (1.0 - exp(-EYES_RATE * dt))
	camera.driver_eye = base - Vector3(0.0, 0.0, _eyes_forward)


## A carjack is watched from the door's side (G-1461: the camera kept the on-foot heading while it
## followed the vehicle, so from behind or the kerb side the yanked door, the grab and the drag were
## hidden by the car): the heading eases to a three-quarter view from behind the driver's door,
## unless the player is turning the view.
const CARJACK_VIEW_ANGLE := deg_to_rad(58.0)
const CARJACK_VIEW_RATE := 2.5


func _carjack_view(dt: float) -> void:
	var b := driving.boarding
	var v := driving.boarding_vehicle
	if b == null or v == null or driving.mode() != &"boarding" or b.direction != "in" or not b.pulls():
		return
	var side := v.global_basis.x * (1.0 if b.entry.point.x >= 0.0 else -1.0)
	var back := v.global_basis.z
	var d := back * cos(CARJACK_VIEW_ANGLE) + side * sin(CARJACK_VIEW_ANGLE)
	camera.assist_yaw(atan2(d.x, d.z), CARJACK_VIEW_RATE, dt)


func _control_settings() -> ControlSettings:
	return _settings if _settings != null else ControlSettings.shared()


## The view remembered for this vehicle's kind (G-605); on foot the camera is the orbit again.
func _set_vehicle_view(v: Vehicle) -> void:
	camera.bonnet_eye = Vector3(NAN, 0.0, 0.0)
	if v == null:
		camera.two_wheeler = false
		camera.reverse_gear = -1
		camera.body_box = AABB()
		camera.set_view(FollowCamera.VIEW_CHASE)
		return
	camera.two_wheeler = v.type.leans
	camera.driver_seat = v.type.driver
	camera.body_box = v.type.spec.extent()
	var link := driving.rider as PlayerRiderLink
	camera.rider_figure = link.player.figure if link != null else null
	_apply_driver_view(v)
	camera.set_view(_control_settings().camera_view(v.type.kind))
	if DriverView.closed(v.type):
		_prepare_cut(v)


## The driver's view (G-1100): the eyes in the model's frame (`DriverView`), lens and reach.
func _apply_driver_view(v: Vehicle) -> void:
	var dv := DriverView.of(v.type)
	camera.driver_frame = v.model
	camera.driver_eye = dv.eye - v.model.position
	camera.driver_fov = dv.fov
	camera.driver_yaw_limit = dv.yaw_limit
	camera.driver_pitch_up = dv.pitch_up
	camera.driver_pitch_down = dv.pitch_down
	camera.driver_tilt = dv.tilt
	camera.driver_roll_share = dv.roll_share
	camera.driver_near = dv.near
	var bonnet := BonnetView.of(v.type, v.model)
	if bonnet.found:
		camera.bonnet_eye = bonnet.eye
		if bonnet.dash:
			camera.bonnet_eye = Vector3(dv.eye.x * BonnetView.ACROSS, dv.eye.y, dv.eye.z)
		camera.bonnet_near = bonnet.near


## Whether the view drawn of `v` is from inside its cabin: the driver's own, or a bus's bonnet
## view (a dash camera).
func _inside_view(v: Vehicle) -> bool:
	if camera.view == FollowCamera.VIEW_DRIVER:
		return true
	return camera.view == FollowCamera.VIEW_BONNET and BonnetView.of(v.type, v.model).dash


## The generic cockpit (G-1101) on the driven vehicle while the driver's view is drawn, off
## otherwise (built on first use, freed on leaving the view or the vehicle: nothing on Low or in the
## other views).
func _step_cockpit() -> void:
	var v := driving.vehicle
	var want: Vehicle = null
	if camera != null and v != null and driving.mode() == &"driving" and _inside_view(v):
		want = v
	var link := driving.rider as PlayerRiderLink
	if _cockpit_on != null and is_instance_valid(_cockpit_on) and _cockpit_on != want:
		_cockpit_on.model.attach_cockpit(null)
		_cockpit_on.model.set_cabin_cut(null)
		if link != null:
			link.set_view_lean(NAN)
		_cockpit_on = null
	if want == null or _cockpit_on == want:
		return
	_cockpit_on = want
	# An auto driver sits up in this view to see the bars (G-1145).
	if link != null and DriverView.of(want.type).upright:
		link.set_view_lean(DriverView.of(want.type).lean)
	# The windows open from inside (G-1145: every closed model's glass is opaque), and the eyes kept
	# under the roof liner measured on the model. Built over a few frames from boarding on
	# (`_prepare_cut`), so it is normally ready here; else it is put on when it is.
	if DriverView.closed(want.type):
		if CabinCut.ready_for(want.model, want.type):
			_take_cut(want, CabinCut.cached(want.model, want.type))
		else:
			_prepare_cut(want)
	var dv := DriverView.of(want.type)
	if dv.cockpit == "" or want.model.cockpit() != null:
		return
	var prop := CockpitProp.build(want.type, dv, want.model.position, dv.cockpit)
	want.model.attach_cockpit(prop)
	prop.set_steer(want.shown_steering() * want.type.pose.steer_ratio)


var _cockpit_on: Vehicle = null
## Vehicles whose glass cut is being built (`_prepare_cut`).
var _cutting: Dictionary[Vehicle, bool] = {}
## Work per frame while building a glass cut, milliseconds (G-1145).
const CUT_BUDGET_MS := 3.0


## Builds `v`'s glass cut over frames (G-1145), once per model and type, and puts it on if the
## driver's view of `v` is drawn by then.
func _prepare_cut(v: Vehicle) -> void:
	if _cutting.has(v) or v.model.cabin_cut() != null or CabinCut.ready_for(v.model, v.type):
		return
	_cutting[v] = true
	var dv := DriverView.of(v.type)
	var cut := await CabinCut.build(v.model, v.type, dv.eye - v.model.position, dv.belt, CUT_BUDGET_MS, dv.inside_width)
	_cutting.erase(v)
	if cut == null or not is_instance_valid(v):
		return
	print("[driver view] %s: glass cut %d of %d triangles, %.1f ms of work over frames, roof liner %.2f m" % [v.type.model, cut.cut, cut.triangles, cut.build_ms, cut.liner])
	if _cockpit_on == v:
		_take_cut(v, cut)
	elif v.type.cabin_roof == 0.0:
		_measured_roof(v, cut)


## Puts `cut` on `v`'s model and takes its roof liner for the eyes.
func _take_cut(v: Vehicle, cut: CabinCut) -> void:
	if cut == null or not is_instance_valid(v):
		return
	if v.type.cabin_roof == 0.0:
		_measured_roof(v, cut)
	v.model.set_cabin_cut(cut)


func _measured_roof(v: Vehicle, cut: CabinCut) -> void:
	DriverView.fit_to_cabin(v.type, cut, v.model.position.y)
	if camera != null and camera.driver_frame == v.model:
		_apply_driver_view(v)


## The toast words of each driving view (G-605, G-1100).
const VIEW_KEYS := {&"chase": "ctl.view.chase", &"driver": "ctl.view.driver", &"bonnet": "ctl.view.bonnet", &"helmet": "ctl.view.helmet", &"top": "ctl.view.top"}


## CAMERA (button, C, pad View): the next view this vehicle offers, remembered for its kind, named
## in a toast.
func cycle_camera() -> void:
	var v := driving.vehicle
	if camera == null or driving.mode() != &"driving" or v == null:
		return
	var view := camera.cycle_view()
	_control_settings().set_camera_view(v.type.kind, view)
	if controls != null:
		controls.show_toast(Tr.t(str(VIEW_KEYS.get(view, "ctl.view.chase"))))
	_step_cockpit()


## DRIVER'S VIEW (key N, pad D-pad left while driving, G-1100): straight into the driver's view, or
## back to the chase view from it; remembered for the vehicle's kind like CAMERA.
func toggle_driver_view() -> void:
	var v := driving.vehicle
	if camera == null or driving.mode() != &"driving" or v == null:
		return
	camera.set_view(FollowCamera.VIEW_CHASE if camera.view == FollowCamera.VIEW_DRIVER else FollowCamera.VIEW_DRIVER)
	_control_settings().set_camera_view(v.type.kind, camera.view)
	if controls != null:
		controls.show_toast(Tr.t(str(VIEW_KEYS.get(camera.view, "ctl.view.chase"))))
	_step_cockpit()


func _unhandled_input(event: InputEvent) -> void:
	if InputMap.has_action(&"camera_view") and event.is_action_pressed(&"camera_view") and driving != null and driving.mode() == &"driving":
		get_viewport().set_input_as_handled()
		cycle_camera()
	elif InputMap.has_action(&"driver_view") and event.is_action_pressed(&"driver_view") and driving != null and driving.mode() == &"driving":
		get_viewport().set_input_as_handled()
		toggle_driver_view()


func _stop_to_exit_step() -> void:
	if not stopping_to_exit:
		return
	var v := driving.vehicle
	if driving.mode() != &"driving" or v == null or driving.touch_gas or driving.gas:
		stopping_to_exit = false  # the player drives on
		return
	if absf(v.forward_speed()) <= Driving.EXIT_SPEED or v.body.stage() == VehicleHealth.Stage.BURNING:
		stopping_to_exit = false
		driving.touch_brake = false
		driving.exit()
		return
	# Holding BRAKE while reversing on hold drives backwards (G-175): let go first, then brake.
	driving.touch_brake = not driving.reverse_hold.reversing


func _process(_delta: float) -> void:
	if controls == null:
		return
	var mode := driving.mode()
	var v := driving.vehicle
	if mode == &"driving" and v != null:
		controls.set_readout("%d km/h   %s" % [roundi(v.speed_kmh()), driving.gear_label()])
		controls.set_reversing(driving.reverse_hold.reversing)
		# The pill shows the gear asked for (one waiting for the stop counts), R while BRAKE reverses.
		var g := driving.gearbox.pending if driving.gearbox.pending != "" else driving.gearbox.gear
		controls.set_gear("R" if (g == "R" or driving.reverse_hold.reversing) else "D")
		if v.has_siren():
			controls.set_siren_lit(v.siren())
		controls.set_vehicle_health(v.body.share(), int(v.body.stage()))
