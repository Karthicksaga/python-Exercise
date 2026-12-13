class_name Vehicle
extends RaycastVehicle
## One drivable vehicle: its physics (`RaycastVehicle`), its model, doors, siren and crash
## detection (a port of the Three.js `Vehicle.ts`). Built with `Vehicle.create(variant_id)`.
##
## Nobody driving: call `park()` (handbrake, like the Three.js IDLE controls).

## A change of velocity bigger than this in one physics step (m/s) is a crash, not driving: the
## tyres' grip keeps engine, brakes and cornering under about 0.4 m/s per step (measured, G-71).
const IMPACT := 1.6
## Share of speed kept after a crash.
const CRASH_KEEP := 0.65
## Two-wheelers bank into corners, at most this much (radians); drawn only.
const MAX_LEAN := 0.5
## Share of the balancing lean drawn, below this speed (m/s) a ridden two-wheeler's rider puts a
## foot down, and how far it rests onto that foot (radians, to the left), G-1102.
const LEAN_SHARE := 0.9
const FOOT_DOWN_BELOW := 1.2
const REST_LEAN := 0.07
## A toppled motorbike slides to a stop at this rate (m/s²).
const TOPPLE_SCRAPE := 6.0
## A wobble after a hit rocks the body at this rate (rad/s), this far at most (radians: a
## two-wheeler; four wheels rock a third of it), dying away at this rate per second (G-271).
const WOBBLE_RATE := 14.0
const WOBBLE_MAX := 0.16
const WOBBLE_DECAY := 3.5
## Contacts reported while driven (the hit's other body, point and normal).
const CONTACTS := 4
const GROUP := &"vehicles"
## How much a road's bad condition costs each kind (G-450): 1 for the cheap ones (a bike, an auto
## rickshaw), less for cars, the least for heavy ones. Scales the surface's loss of top speed and grip.
const ROAD_SENSITIVITY := {
	&"bike": 1.0, &"auto": 1.0, &"car": 0.6, &"saloon": 0.55, &"coupe": 0.55, &"race": 0.7,
	&"suv": 0.35, &"ambulance": 0.4, &"bus": 0.3,
}
## The bump of a surface felt by the body: two-wheelers feel all of it, heavy ones half.
const ROAD_BUMP_MIN := 0.5

signal crashed(impact: float)
## The body's damage stage changed (0 clean, 1 dented, 2 smoking or burning, 3 burned-out wreck).
signal damage_changed(stage: int)

var id: StringName = &""
var type: VehicleType
## Its state in flood water (G-1431): kept with the vehicle, so a flooded car stays flooded.
var wading := VehicleWading.new()
var variant: VehicleCatalog.VariantInfo
var model: VehicleModel
## A destination board (G-214, G-860): a city bus the player drives (a bus job, a carjacked route
## bus) gets the same sign a traffic bus shows, so the player's own bus is never the only one on
## the street with a blank board.
var route_sign: RouteSign = null

var _impact := 0.0
var _approach := Vector2.ZERO
var _last_pos := Vector2.ZERO
var _last_vel := Vector2.ZERO
var _has_last := false
var _siren_on := false
var _siren_clock := 0.0
var _lean := 0.0
## 0..1: a ridden two-wheeler's rider has the left foot down (stopped), eased.
var _foot := 0.0
var _roll := 0.0
## Toppled to this side (1 right, -1 left), 0 upright; and how far over it is drawn (0 to 1).
var _toppled := 0
var _topple_amount := 0.0
var _wheels_settled := false
var _driven := false
## The last hit measured (consumed by `consume_hit`).
var _hit: CrashRules.Impact = null
## The body's health (G-990): dents, smoke, fire, the wreck. Not the rider's health.
var body: VehicleHealth:
	get:
		if _body == null:
			_body = VehicleHealth.new(type.durability if type != null else null)
		return _body
	set(value):
		_body = value
var _body: VehicleHealth = null
## Body damage, 0..100 (100 minus the body's health).
var damage: float:
	get:
		return VehicleHealth.MAX - body.health
var _wobble := 0.0
var _wobble_clock := 0.0


## A vehicle of a variant (`vehicle_types.json`), parked, ready to add to the tree. `paint`
## (alpha above 0) repaints this one vehicle (parked cars in the Three.js game's colours).
static func create(variant_id: StringName, vehicle_id: StringName = &"", paint: Color = Color(0, 0, 0, 0)) -> Vehicle:
	var v := Vehicle.new()
	v.variant = VehicleCatalog.variant(variant_id)
	if paint.a > 0.0:
		v.variant = VehicleCatalog.repainted(v.variant, paint)
	v.type = v.variant.type
	v.id = vehicle_id if vehicle_id != &"" else variant_id
	v.name = String(v.id)
	v.setup(v.type.spec)
	v.model = VehicleModel.build(v.type, v.variant)
	v.add_child(v.model)
	v.add_to_group(GROUP)
	v.park()
	return v


## What the road under this vehicle does to it (`RoadStyle.feel` numbers plus `wet`): its kind
## decides how much of it counts (`ROAD_SENSITIVITY`). An empty dictionary is good tar.
func apply_road(feel: Dictionary, water_top: float = 1.0, water_grip: float = 1.0) -> void:
	if feel.is_empty() and water_top >= 1.0 and water_grip >= 1.0:
		set_ground(null)
		return
	var s: float = float(ROAD_SENSITIVITY.get(type.kind, 0.6))
	# Flood water (G-1431) is not a surface: its share applies in full, on top of the road's.
	set_ground(GroundFeel.make(
		(1.0 - (1.0 - float(feel.get("top_speed", 1.0))) * s) * water_top,
		(1.0 - (1.0 - float(feel.get("grip", 1.0))) * s) * water_grip,
		float(feel.get("bump", 0.0)) * lerpf(ROAD_BUMP_MIN, 1.0, s),
		bool(feel.get("wet", false)) or water_top < 1.0))


## Place it parked on the ground at a scene position (x, z of `where`; y is the ground height).
func place(where: Vector3, heading: float) -> void:
	var at := Vector3(where.x, where.y + type.ride_height + 0.1, where.z)
	if is_inside_tree():
		teleport(at, heading)
	else:
		transform = Transform3D(Basis(Vector3.UP, heading), at)
	_has_last = false


## Nobody at the controls: the handbrake holds it.
func park() -> void:
	_driven = false
	_wheels_settled = false
	handbrake = false
	set_ground(null)
	contact_monitor = false
	set_controls(0.0, 0.0, 0.4)
	if model != null:
		model.set_stand(true)


## 0..1: how far a ridden two-wheeler's rider has a foot down (stopped); 0 for everything else.
func foot_down() -> float:
	return _foot


## The banked lean drawn now, radians (+ left).
func lean() -> float:
	return _lean


## The steering as drawn (the wheel, the hands on it, the front wheels), radians (+ left). At a
## standstill it is `steering()`. At speed the real lock narrows to a few degrees, and the wheel in the
## driver's hands then hardly moved; the drawn one gives back `SHOWN_SHARE` of that narrowing, never past
## the standing lock. Two-wheelers bank instead.
const SHOWN_SHARE := 0.6


func shown_steering() -> float:
	var a := steering()
	if type == null or type.leans:
		return a
	return clampf(a * lerpf(1.0, 1.0 + absf(forward_speed()) * RaycastVehicle.LOCK_NARROWS, SHOWN_SHARE), -spec.max_steer, spec.max_steer)


## The body's lean out of a bend and its dip under the brakes (drawn only: the chassis is kept level by
## the physics, so a loaded bus cornered like a tea tray). Radians per m/s² of sideways and forward
## acceleration, scaled by `VehicleSpec.sway`, at most `SWAY_MOST`, eased at `SWAY_RATE`.
const SWAY_ROLL := 0.008
const SWAY_PITCH := 0.005
const SWAY_MOST := 0.06
const SWAY_RATE := 5.0
var _sway := Vector2.ZERO
var _sway_speed := 0.0
var _sway_push := 0.0


## The body's drawn pitch (x, + nose up) and roll (y, + left side down) now, radians (tests).
func sway() -> Vector2:
	return _sway


func _step_sway(delta: float) -> void:
	if delta <= 0.0:
		return
	var speed := forward_speed()
	var push := clampf((speed - _sway_speed) / delta, -9.0, 9.0)
	_sway_speed = speed
	# The change of speed jumps from frame to frame between physics steps: smoothed first.
	_sway_push += (push - _sway_push) * minf(1.0, delta * 8.0)
	var want := Vector2.ZERO
	if not type.leans and type.kind != &"race" and _toppled == 0:
		var most := SWAY_MOST * minf(1.0, spec.sway)
		want.x = clampf(_sway_push * SWAY_PITCH * spec.sway, -most, most)
		want.y = clampf(-speed * angular_velocity.y * SWAY_ROLL * spec.sway, -most, most)
	_sway += (want - _sway) * minf(1.0, delta * SWAY_RATE)
	if _sway.length_squared() < 1e-8 and want.length_squared() < 1e-8:
		_sway = Vector2.ZERO


## Someone is driving: `set_controls` each step.
func take_controls() -> void:
	_driven = true
	_wheels_settled = false
	# Contacts tell a hit's other body (a traffic vehicle's mass, the world), point and normal.
	max_contacts_reported = CONTACTS
	contact_monitor = true
	# A hit taken while parked is not this driver's crash.
	_hit = null
	_impact = 0.0
	upright()
	# Ridden: the side stand up, and a handlebar that turns (G-1102).
	if model != null:
		model.set_stand(false)
		model.free_handlebar()


func is_driven() -> bool:
	return _driven


## Speed shown to the player, km/h.
func speed_kmh() -> float:
	return absf(forward_speed()) * 3.6


## Velocity over the ground before the last step's collision, if there was one (else now).
func approach_velocity() -> Vector2:
	return _approach


## Strength of a crash in the last step (change of speed, m/s), then 0 until the next one.
func consume_impact() -> float:
	var i := _impact
	_impact = 0.0
	_hit = null
	return i


## The last hit as measured (change of velocity, push, other body, contact), then null until
## the next one. Masses and kinds are filled in for `CrashRules.judge_hit`.
func consume_hit() -> CrashRules.Impact:
	var h := _hit
	_hit = null
	_impact = 0.0
	return h


## Rock the body after a hit, 0..1 (drawn only; the rider rides with it).
func wobble(amount: float) -> void:
	_wobble = maxf(_wobble, clampf(amount, 0.0, 1.0))
	_wobble_clock = 0.0


## How much it is still rocking, 0..1.
func wobbling() -> float:
	return _wobble


## Dents, smoke and fire from a hit of `severity_kmh` (G-272, G-990). Returns the health lost.
func add_damage(severity_kmh: float) -> float:
	var lost := body.hit(severity_kmh)
	if lost > 0.0:
		_show_body()
	return lost


## Advance the body's fire and wreck by `dt` (the wiring calls it for vehicles in `VehicleHealth.GROUP`).
func step_body(dt: float) -> void:
	body.step(dt)
	_show_body()


## 0 clean, 1 dented, 2 smoking or burning, 3 burned-out wreck.
func damage_stage() -> int:
	return body.look()


## Takes over a body already hurt (a traffic vehicle the player carjacked keeps its dents and fire).
func adopt_body(h: VehicleHealth) -> void:
	if h == null:
		return
	body = h
	_show_body()


## Repaired to new (a garage; tests).
func repair() -> void:
	body.repair()
	remove_from_group(VehicleHealth.GROUP)
	_show_body()


## True once the fire has finished it: the engine is dead and nobody can drive it.
func wrecked() -> bool:
	return body.stage() == VehicleHealth.Stage.WRECK


func _show_body() -> void:
	var look := body.look()
	if body.stage() != VehicleHealth.Stage.CLEAN and not is_in_group(VehicleHealth.GROUP):
		add_to_group(VehicleHealth.GROUP)
	if model != null and look != model.damage_stage():
		model.set_damage(look)
		damage_changed.emit(look)


## Where the driver's hip joints go and the way they face, in scene space (follows the lean).
func rider_transform() -> Transform3D:
	return model.global_transform * Transform3D(Basis.IDENTITY, type.driver - model.position)


## A point in the chassis frame (x right, z back) on the ground under it, in scene space.
func ground_point(local: Vector2) -> Vector3:
	var p := global_transform * Vector3(local.x, 0.0, local.y)
	p.y = global_position.y + model.position.y
	return p


## How far the driver's door is open, 0 to 1 (always 0 without a door).
func door() -> float:
	return model.door_amount(0)


func set_door(amount: float) -> void:
	model.set_door(0, amount)


func passenger_door(leaf: int) -> float:
	return model.door_amount(leaf)


func set_passenger_door(leaf: int, amount: float) -> void:
	model.set_door(leaf, amount)


## The leaf of the front door on the far side from the driver's (a car's passenger door), or -1.
func mirror_door_leaf() -> int:
	return model.mirror_leaf() if model != null else -1


## Shows (or with an empty `ref`, hides) the destination sign: route number, Tamil and English
## destination, sized and placed as the traffic bus of the same variant shows it
## (`RouteSign.for_vehicle`). `font` should carry a Tamil fallback.
func set_route_sign(ref: String, english: String, tamil: String, font: Font, pages: Array[String] = []) -> void:
	if ref == "":
		if route_sign != null:
			route_sign.visible = false
		return
	_ensure_route_sign(font)
	route_sign.show_route(ref, english, tamil, pages, UiPrefs.shared().reduces_motion())
	route_sign.visible = true


## Shows the board with text already composed (copied as-is from another sign, e.g. a route bus's
## board at the moment it was taken over): never hidden by an empty `ref`.
func set_route_sign_raw(ref: String, destination: String, font: Font) -> void:
	_ensure_route_sign(font)
	route_sign.show_raw(ref, destination)
	route_sign.visible = true


func _ensure_route_sign(font: Font) -> void:
	if route_sign == null:
		route_sign = RouteSign.for_vehicle(variant, model, font)
		add_child(route_sign)


func has_siren() -> bool:
	return variant.siren


func siren() -> bool:
	return _siren_on


## Switch the siren and lights. Ignored on vehicles without them.
func set_siren(on: bool) -> void:
	_siren_on = on and variant.siren
	if not _siren_on:
		model.flash_beacons(-1)


## The motorbike falls on its side (drawn only; the chassis stays upright) and scrapes to a stop.
func topple(side: int) -> void:
	_toppled = side
	park()


func toppled() -> bool:
	return _toppled != 0


## Picked up again (getting back on).
func upright() -> void:
	_toppled = 0


## Set the speed along the heading at once, m/s (mission starts, tests), without it counting
## as a crash.
func set_speed(forward: float) -> void:
	linear_velocity = -global_basis.z * forward
	sleeping = false
	_has_last = false


## Go on at `planar` m/s over the ground (x, z) without it counting as a crash: after a light
## AI vehicle gave way (G-750), the solver had stopped this one dead against it (AI traffic is
## kinematic, infinitely heavy to it), and the share of momentum it keeps is given back here.
func carry_on(planar: Vector2) -> void:
	linear_velocity = Vector3(planar.x, linear_velocity.y, planar.y)
	_last_vel = planar
	_approach = planar
	sleeping = false


## Lose some speed without it counting as a crash (hitting a person).
func knock(keep: float) -> void:
	linear_velocity = Vector3(linear_velocity.x * keep, linear_velocity.y, linear_velocity.z * keep)
	_last_vel *= keep
	_approach *= keep


func _before_wheels(state: PhysicsDirectBodyState3D) -> void:
	# Compare with the previous step: a sudden change of velocity means the vehicle hit something.
	var p := Vector2(state.transform.origin.x, state.transform.origin.z)
	var v := Vector2(state.linear_velocity.x, state.linear_velocity.z)
	var hit := false
	if _has_last and p.distance_to(_last_pos) < 3.0:
		var change := v.distance_to(_last_vel)
		if change > IMPACT:
			hit = true
			_impact = maxf(_impact, change)
			state.linear_velocity = Vector3(v.x * CRASH_KEEP, state.linear_velocity.y, v.y * CRASH_KEEP)
	_approach = _last_vel if hit else v
	if hit:
		_measure_hit(state, v)
	_last_pos = p
	_last_vel = Vector2(state.linear_velocity.x, state.linear_velocity.z)
	_has_last = true
	if hit:
		crashed.emit.call_deferred(_impact)


## What was hit, where and how hard (only on a hit, so the allocation is per crash, not per step).
func _measure_hit(state: PhysicsDirectBodyState3D, after: Vector2) -> void:
	var change := after - _last_vel
	var h := _hit if _hit != null else CrashRules.Impact.new()
	if change.length() >= h.measured:
		h.measured = change.length()
		h.push = change.normalized()
		h.approach = _last_vel
		var f := -state.transform.basis.z
		h.forward = Vector2(f.x, f.z).normalized()
		h.self_mass = mass
		h.point = state.transform.origin
		h.normal = Vector3(h.push.x, 0.0, h.push.y)
		h.other = null
		h.other_mass = INF
		h.other_fixed = true
		h.other_kind = &""
		for c in state.get_contact_count():
			var n := state.get_contact_local_normal(c)
			if absf(n.y) > 0.6:
				continue  # the ground under a scraping chassis
			h.point = state.get_contact_collider_position(c)
			h.normal = n if n.dot(h.normal) >= 0.0 else -n
			h.other = state.get_contact_collider_object(c)
			break
		var traffic := h.other as TrafficVehicleView
		var parked := h.other as Vehicle
		var street := h.other as BreakableBody
		h.item = -1
		h.gives_way = false
		if street != null:
			# Street furniture (G-991): a pole, a bollard, a cone. Hit hard enough it gives way and
			# its mass shares the hit (like kinematic traffic); softer, it stands like a wall.
			var shape_index := -1
			for c in state.get_contact_count():
				if state.get_contact_collider_object(c) == street:
					shape_index = state.get_contact_collider_shape(c)
					break
			h.item = street.item_of_shape(shape_index)
			if h.item >= 0:
				h.other_kind = street.kind_of(h.item)
				h.gives_way = street.gives_way(h.item, _last_vel.length() * 3.6)
				if h.gives_way:
					h.other_mass = street.mass_of(h.item)
		elif traffic != null:
			# Kinematic: the solver treats it as a wall, so its real mass is applied by the rules.
			h.other_mass = traffic.variant.type.spec.mass
			h.other_kind = traffic.variant.type.kind
		elif parked != null:
			# A free rigid body: the solver already shared the change by mass.
			h.other_mass = parked.mass
			h.other_fixed = false
			h.other_kind = parked.type.kind
	_hit = h


func _after_wheels(state: PhysicsDirectBodyState3D) -> void:
	if _toppled == 0:
		return
	var v := state.linear_velocity
	var flat := Vector2(v.x, v.z)
	var speed := flat.length()
	if speed > 0.0:
		flat *= maxf(0.0, speed - TOPPLE_SCRAPE * state.step) / speed
	state.linear_velocity = Vector3(flat.x, v.y, flat.y)
	state.angular_velocity = Vector3.ZERO


func _process(delta: float) -> void:
	if spec == null:
		return
	if not _driven and not _siren_on and _wobble <= 0.001 and _toppled == 0 and sleeping and absf(_lean) < 0.001 and _foot < 0.001 and _sway == Vector2.ZERO and _wheels_settled:
		return
	if _siren_on:
		# Red and blue take turns, about three flashes a second.
		_siren_clock += delta
		model.flash_beacons(int(floor(_siren_clock * 6.0)) % 2)
	var roll := 0.0
	if type.leans:
		# Banked as a real rider banks (G-1102): the lean that balances the turn, atan(v * yaw rate /
		# g), a share of it (the drawn bike, not the physics body, leans). The old steering-times-speed
		# guess stayed near upright at speed, where the wheel angle is small. Ridden and nearly stopped,
		# the rider puts the left foot down and the bike rests a little onto it.
		var v := forward_speed()
		var wanted := clampf(atan(v * angular_velocity.y / 9.81) * LEAN_SHARE, -MAX_LEAN, MAX_LEAN)
		var stop_k := clampf(1.0 - absf(v) / FOOT_DOWN_BELOW, 0.0, 1.0) if _driven and _toppled == 0 else 0.0
		_foot += (stop_k - _foot) * minf(1.0, delta * 5.0)
		wanted += REST_LEAN * _foot
		_lean += (wanted - _lean) * minf(1.0, delta * 6.0)
		roll = _lean
	if _wobble > 0.001:
		# A decaying rock about the forward axis (and a little pitch on four wheels).
		_wobble_clock += delta
		var reach := WOBBLE_MAX * (1.0 if type.leans else 0.35)
		roll += sin(_wobble_clock * WOBBLE_RATE) * _wobble * reach
		_wobble = maxf(0.0, _wobble - _wobble * WOBBLE_DECAY * delta - 0.02 * delta)
	_topple_amount = move_toward(_topple_amount, 1.0 if _toppled != 0 else 0.0, delta * 3.0)
	if _topple_amount > 0.0:
		roll = lerpf(roll, -float(_toppled) * 1.45, Boarding.ease_in_out(_topple_amount))
	_step_sway(delta)
	model.set_sway(_sway.x, _sway.y)
	model.set_roll(roll)
	model.set_steering(shown_steering() * type.pose.steer_ratio)
	var r0 := spec.wheels[0].radius if not spec.wheels.is_empty() else 0.3
	_roll += forward_speed() / r0 * delta
	for i in spec.wheels.size():
		model.set_wheel(i, spec.wheels[i].at.y - suspension_length(i), shown_steering() if spec.wheels[i].steers else 0.0, _roll)
	if not _driven and sleeping and _wobble <= 0.001 and _toppled == 0 and absf(_lean) < 0.001 and _foot < 0.001 and _sway == Vector2.ZERO:
		_wheels_settled = true
