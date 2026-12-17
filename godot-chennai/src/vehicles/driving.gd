class_name Driving
extends Node
## Driving, getting in and out, and crashes (decisions G-74, G-75, G-77): turns what the player
## presses into a vehicle's controls through the `Gearbox`, runs the `Boarding` sequences that
## move the rider (a `RiderLink`) to and from the seat, judges crashes (`CrashRules`) and throws the
## rider off. A port of the vehicle parts of the Three.js `Game.ts`, `Boarder.ts` and
## `Crashes.ts`; it holds no world or mission logic.
##
## Wire it with a `rider` (`PlayerRiderLink` for the real player); the composition root connects the camera and the touch controls
## (`DrivingWiring` in `src/app/`), so this module uses no UI or camera code (AGENTS.md module
## boundaries). Input: the keyboard and pad actions of `DriveInput` plus the touch state the
## wiring copies into `touch_gas`, `touch_brake`, `touch_steer`; tests set `gas`, `brake`,
## `steer` directly.

## Faster than this (m/s) the driver cannot get out ("Stop the vehicle first").
const EXIT_SPEED := 2.5
## The knock of jumping from a burning vehicle on the move (health).
const BAIL_HURT := 8.0
## Vehicles this close (metres from the chassis edge) offer "Get in".
const ENTER_REACH := 2.5
## The steering beyond this sends a thrown body to that side; otherwise to the left (the kerb).
const STEER_SIDE := 0.2
## Feet this high above the road as the body leaves the seat (about the footpegs).
const START_LIFT := 0.35
## How far the body's start is kept from any wall (the capsule's radius plus a margin).
const CLEARANCE := 0.42
## A carjack (`pull` true) always shows at least this much of a walk-up to the door, metres, even
## pressed from right beside the car (the owner: "he just opens the door", no walk-up seen). The
## walk starts this far back, so the figure jumps back by up to this much when pressed at the door:
## 1.2 m read as a hop backwards, 0.5 m is one step.
const MIN_PULL_APPROACH := 0.5
## A seat this close to the middle (metres, chassis x) is got onto from either side (a motorbike,
## an auto, the race car).
const CENTRED_SEAT := 0.15
## Getting in or out, and this long after (game seconds), fighters hold their blows and people keep
## clear of the door (the owner's report, 4 Dec 2026: NPCs came at the player while he got in).
const SHIELD_TIME := 1.5
## People keep this far (metres) from the door in use and from the spot the rider stepped out to.
const DOOR_CLEAR := 1.0
## The rider's turn towards the way the walk goes, radians per second (no spin at a corner).
const WALK_TURN_RATE := 9.0
## Over the last this many metres of the walk the rider turns to stand as at the door.
const DOOR_TURN_FROM := 0.6

signal mode_changed(mode: StringName)
## A short message for the player.
signal toast(text: String)
## A crash was judged (shaken, fall or thrown); `outcome` is a `CrashRules.Outcome`.
signal crashed(vehicle: Vehicle, outcome: CrashRules.Outcome)
## A bump: felt (a wobble, effects, a sound) but nobody hurt; not a crash for missions (G-270).
signal bumped(vehicle: Vehicle, outcome: CrashRules.Outcome)
## The horn (or, on siren vehicles, the siren switch) was pressed.
signal horn(vehicle: Vehicle)
## The vehicle drove into a puddle at speed: `at` is the scene point, `strength` 0..1 (G-450).
signal splashed(vehicle: Vehicle, at: Vector3, strength: float)
## A boarding event: &"door_opening", &"seated", &"shut", &"free", &"done".
signal boarding_event(vehicle: Vehicle, event: StringName)
## The driven vehicle knocked street furniture over (G-991): the body, the item, the vehicle's
## velocity before the hit (scene, m/s) and the contact point.
signal knocked(vehicle: Vehicle, street: BreakableBody, item: int, velocity: Vector3, at: Vector3)

var rider: RiderLink
## What the road under a scene point does to a vehicle (`RoadSurface.feel_at` of its world
## position), set by the composition root; invalid: good tar everywhere (G-450). Asked a few times
## a second, not every step.
var ground_source: Callable = Callable()
## Seconds between two looks at the road under the driven vehicle.
const GROUND_EVERY := 0.1
## Slower than this (m/s) a puddle does not splash.
const SPLASH_FROM := 2.5
var _ground_clock := 0.0
## Flood water under a scene point, metres (G-1431; the app's `FloodLayer.depth_at_scene`); unset: none.
var water_source: Callable = Callable()
## The engine's share in the water now (1 dry): the throttle is scaled by it, so water drags.
var _water_share := 1.0
var _wet := false

## Touch controls held (copied in by the composition root each step).
var touch_gas := false
var touch_brake := false
var touch_handbrake := false
var touch_steer := 0.0
## How hard GAS and BRAKE are held, 0..1: 1 for a key or a touch, the trigger's travel on a pad.
var gas_amount := 1.0
var brake_amount := 1.0
## Hold BRAKE for 0.4 s when stopped to reverse, release to stop reversing (G-175). The game turns
## it on (`PlayWiring`); the P/R/D gear API stays for tests and scripted use.
var reverse_on_hold := false
var reverse_hold := ReverseHold.new()

## Held inputs (set by `DriveInput`/the touch controls, or directly by tests).
var gas := false
var brake := false
## The handbrake (G-575): a small HB button, X on a keyboard or pad.
var handbrake := false
var steer := 0.0

## False ignores the keyboard, pad and touch (menus); held inputs are let go.
var reads_devices: bool = true:
	set(on):
		reads_devices = on
		if not on:
			gas = false
			brake = false
			handbrake = false
			steer = 0.0
			touch_gas = false
			touch_brake = false
			touch_handbrake = false
			touch_steer = 0.0

var gearbox := Gearbox.new()
## The driver's look back over a shoulder while reversing, 0 to 1 (see `_hold_seat`): it starts
## once rolling back faster than LOOK_BACK_FROM (m/s) and eases at LOOK_BACK_RATE per second.
var look_back_amount := 0.0
const LOOK_BACK_FROM := 0.3
const LOOK_BACK_RATE := 5.0
## The vehicle being driven (seated, in control), else null.
var vehicle: Vehicle = null
## The vehicle being got into or out of, else null.
var boarding_vehicle: Vehicle = null
## Places where vehicles stay outside and the horn is quiet (a temple forecourt, G-481); null: none.
var peace: PeaceZones = null
var boarding: Boarding = null
## The last crash judged above a bump (tests, HUD).
var last_crash: CrashRules.Outcome = null
## The last hit judged, bumps included (tests).
var last_hit: CrashRules.Outcome = null

var _mode: StringName = &"foot"
var _path := PackedVector2Array()
## The way in or out in use: the vehicle's own entry or its mirror (the other front door), with
## standing room outside the body (`Boarding.with_room`); the leaf of the door that swings for it.
var _entry: VehicleType.Entry = null
var _leaf := 0
## The rider's heading on the walk to the door (turned at `WALK_TURN_RATE`).
var _walk_yaw := 0.0
## Getting in and out of cars on the motion-capture clips when the rider can (G-1371; false: the
## timed poses always). `_on_clip`: the sequence under way follows one.
var use_board_clips := true
var _on_clip := false
## A carjack's pull is over: the climb-in goes on the clip at the next step nothing holds it.
var _clip_after_pull := false
## Seconds of `SHIELD_TIME` left once off the boarding.
var _shield := 0.0
var _thrown_from: Vehicle = null
var _pending_damage := 0.0
var _input := DriveInput.new()
## The gear is R because BRAKE was held to reverse (not because R was selected).
var _auto_reversed := false


func _ready() -> void:
	process_physics_priority = -10
	_input.register_actions()


## &"foot", &"boarding" (getting in or out), &"driving", &"thrown" (thrown or fallen off).
func mode() -> StringName:
	return _mode


func _set_mode(m: StringName) -> void:
	if m == _mode:
		return
	_mode = m
	_water_share = 1.0
	mode_changed.emit(m)


## The nearest vehicle the rider can get into, or null.
func nearest_vehicle() -> Vehicle:
	if rider == null or _mode != &"foot":
		return null
	var best: Vehicle = null
	var best_gap := ENTER_REACH
	for node in get_tree().get_nodes_in_group(Vehicle.GROUP):
		var v := node as Vehicle
		if v == null or v.is_driven() or v.wrecked():
			continue
		var local := v.global_transform.affine_inverse() * rider.position()
		var h := v.type.spec.half_extents
		var gap := Vector2(maxf(0.0, absf(local.x) - h.x), maxf(0.0, absf(local.z) - h.z)).length()
		if gap < best_gap:
			best_gap = gap
			best = v
	return best


## Start getting into `v` (walk to the door, open, sit, shut). False if not possible now.
func enter(v: Vehicle, pull: bool = false) -> bool:
	if v == null or _mode != &"foot" or v.is_driven() or boarding != null or v.wrecked():
		return false
	# A peace zone (a temple forecourt) keeps vehicles outside: nobody gets in inside it (G-481).
	if peace != null and not peace.allows("boarding", WorldOrigin.to_world(rider.position())):
		toast.emit(Tr.t("cul.temple.vehicle_outside"))
		return false
	# A traffic vehicle with its driver still at the wheel (carjacking, TD-30): pull them out.
	pull = pull or bool(v.get_meta(&"driver_aboard", false))
	var local := v.global_transform.affine_inverse() * rider.position()
	var h := v.type.spec.half_extents
	var half := Vector2(h.x, h.z)
	var from := Vector2(local.x, local.z)
	# The nearer door: the driver's, or the one on the player's side when the vehicle has one
	# (the front passenger door, then a slide across; either side of a bike or an auto).
	var entry := Boarding.with_room(v.type.entry, h.x)
	var leaf := 0
	var mirror := _mirror_leaf(v, pull)
	if mirror >= 0:
		var other := Boarding.with_room(Boarding.mirrored(v.type.entry), h.x)
		if Boarding.nearer_entry(from, entry, other, half) == other:
			entry = other
			leaf = mirror
	if pull and _door_side_blocked(v, entry, PULL_ROOM):
		# A wall or another vehicle stands where the driver would come out: by the other side of a
		# vehicle with no doors, else not at all (never through it).
		var across := Boarding.with_room(Boarding.mirrored(v.type.entry), h.x)
		if entry.side != v.type.entry.side:
			across = Boarding.with_room(v.type.entry, h.x)
		if v.type.entry.door != "none" or _door_side_blocked(v, across, PULL_ROOM):
			toast.emit(Tr.t("toast.door_blocked"))
			return false
		entry = across
		leaf = 0
	if pull:
		var to_entry := from - entry.point
		var gap := to_entry.length()
		if gap < MIN_PULL_APPROACH:
			var away := to_entry / gap if gap > 0.001 else Vector2(float(entry.side), 0.0)
			from = entry.point + away * MIN_PULL_APPROACH
	_entry = entry
	_leaf = leaf
	_path = Boarding.approach_path(from, entry, half)
	boarding = Boarding.new("in", entry, Boarding.path_length(_path), _aisle_length(v.type), pull)
	_clip_after_pull = false
	_use_board_clip(v, boarding, entry)
	boarding_vehicle = v
	_walk_yaw = rider.facing()
	_shield = SHIELD_TIME
	v.upright()
	rider.begin_ride(v)
	# Held where they stand, facing the way they faced, until the first step poses the walk.
	rider.place(v.ground_point(from), _walk_yaw)
	_set_mode(&"boarding")
	return true


## The door leaf that mirrors the driver's way in on the far side, or -1 for none: a car's front
## passenger door (from its model); 0 (nothing swings) for a seat in the middle, got onto from
## either side. A bus keeps its own door (the aisle is on that side); a carjack opens the driver's
## door, where the driver is pulled out.
func _mirror_leaf(v: Vehicle, pull: bool) -> int:
	var e := v.type.entry
	if not e.aisle.is_empty():
		return -1
	if e.door == "none":
		return 0 if absf(v.type.driver.x) < CENTRED_SEAT else -1
	if pull or e.door != "hinged":
		return -1
	return v.mirror_door_leaf()


## True while getting in or out (not while a carjack's struggle holds the boarding) and for
## SHIELD_TIME after: fighters start no blow and land none (`Combat.PlayerState.shielded`).
func shielded() -> bool:
	if _mode == &"boarding" and boarding != null and not boarding.paused:
		return true
	return _shield > 0.0


## Where people should not walk just now, world metres (x, z, radius): the door in use while
## getting in or out, then the spot the rider stepped out to, for the rest of the shield. For
## `CityLife.clear_spots` (walkers and crowds keep clear of them).
func keep_clear_spots() -> PackedVector3Array:
	var out := PackedVector3Array()
	if rider == null or not shielded():
		return out
	var v := boarding_vehicle
	if _mode == &"boarding" and v != null and is_instance_valid(v) and _entry != null:
		var door := WorldOrigin.to_world(v.ground_point(_entry.point))
		out.append(Vector3(door.x, door.y, DOOR_CLEAR))
	elif _mode == &"foot":
		var at := WorldOrigin.to_world(rider.position())
		out.append(Vector3(at.x, at.y, DOOR_CLEAR))
	return out


## Clear ground needed beside a vehicle to pull its driver out, metres.
const PULL_ROOM := 0.8


## Start getting out. Refused (false, with a toast) while moving faster than `EXIT_SPEED`, unless the
## vehicle is on fire: then the driver jumps (G-1956).
func exit() -> bool:
	if _mode != &"driving" or vehicle == null:
		return false
	if absf(vehicle.forward_speed()) > EXIT_SPEED:
		if vehicle.body.stage() == VehicleHealth.Stage.BURNING:
			_bail_out(vehicle)
			return true
		toast.emit(Tr.t("toast.stop_first"))
		return false
	var v := vehicle
	v.set_siren(false)
	v.park()
	var h := v.type.spec.half_extents
	var entry := Boarding.with_room(v.type.entry, h.x)
	var leaf := 0
	if _door_side_blocked(v, entry):
		# Out by the other front door (a slide across) when that side has room, else at once.
		var mirror := _mirror_leaf(v, false)
		var other := Boarding.with_room(Boarding.mirrored(v.type.entry), h.x)
		if mirror < 0 or _door_side_blocked(v, other):
			_leave_at_once(v)
			return true
		entry = other
		leaf = mirror
	vehicle = null
	boarding_vehicle = v
	_entry = entry
	_leaf = leaf
	boarding = Boarding.new("out", entry, 0.0, _aisle_length(v.type))
	_use_board_clip(v, boarding, entry)
	_set_mode(&"boarding")
	return true


## Something outside the vehicles holds the rider (the flown helicopter, G-1502): `m` the mode while
## it lasts (not &"foot"/&"driving"/&"boarding"/&"thrown"), the camera follows `target`, and
## `cancel` takes the rider out when a sequence must stop at once (teleport, respawn, NEW GAME).
var hold_target: Node3D = null
var _hold_cancel: Callable = Callable()


## Takes the rider from their feet into a held mode. False unless on foot.
func hold_for(m: StringName, target: Node3D, cancel: Callable) -> bool:
	if _mode != &"foot" or boarding != null:
		return false
	hold_target = target
	_hold_cancel = cancel
	_set_mode(m)
	return true


## Back on foot from a held mode.
func release_hold() -> void:
	if hold_target == null:
		return
	hold_target = null
	_hold_cancel = Callable()
	_set_mode(&"foot")


## Stop a sequence at once (teleport, new game): getting in, back on foot; getting out, seated.
func cancel_boarding() -> void:
	if hold_target != null:
		var stop := _hold_cancel
		if stop.is_valid():
			stop.call()
		release_hold()
		return
	if boarding == null:
		return
	_let_go_of_clip()
	var v := boarding_vehicle
	var dir := boarding.direction
	boarding = null
	boarding_vehicle = null
	rider.pose_pull(false)
	rider.set_walk_pace(0.0)
	v.set_passenger_door(_leaf, 0.0)
	if dir == "in":
		_stand_beside(v)
	else:
		_seat(v)


func select_gear(g: String) -> void:
	if vehicle != null:
		gearbox.select(g, vehicle.forward_speed())
		var hint := gearbox.consume_hint()
		if hint != "":
			toast.emit(hint)


func press_horn() -> void:
	if vehicle == null:
		return
	# Quiet in a peace zone (G-481).
	if peace != null and not peace.allows("horn", WorldOrigin.to_world(vehicle.global_position)):
		return
	if vehicle.has_siren():
		vehicle.set_siren(not vehicle.siren())
	horn.emit(vehicle)


## The HUD's gear label (P, R, N, D, D1…), or "" on foot.
func gear_label() -> String:
	return gearbox.label(vehicle.type, vehicle.forward_speed()) if vehicle != null else ""


## Game seconds a paused boarding may hold the player before it goes on regardless (G-2610).
const PAUSE_LIMIT := 45.0
var _paused_for := 0.0


func _physics_process(delta: float) -> void:
	if rider == null:
		return
	if reads_devices:
		_input.read(self)
	rider.physics_step(delta)
	if _mode == &"boarding" and boarding != null and not boarding.paused:
		_shield = SHIELD_TIME
	else:
		_shield = maxf(0.0, _shield - delta)
	# The last line of the watchdog (G-2610): whoever paused the sequence (a carjack's struggle has
	# its own limits, `Carjacking.HOLD_LIMIT`), it never holds the player longer than this.
	_paused_for = _paused_for + delta if boarding != null and boarding.paused else 0.0
	if _paused_for > PAUSE_LIMIT:
		push_warning("Driving: a boarding was held %.0f s at %s; it goes on" % [_paused_for, boarding.phase()])
		boarding.paused = false
		_paused_for = 0.0
	if boarding != null:
		_boarding_step(delta)
	match _mode:
		&"driving":
			_drive_step(delta)
		&"thrown":
			_thrown_step()


## What the camera should follow now: the vehicle driven or being boarded, else the rider.
func camera_target() -> Node3D:
	if hold_target != null:
		return hold_target
	if _mode == &"driving" and vehicle != null:
		return vehicle
	if boarding_vehicle != null and _mode == &"boarding":
		return boarding_vehicle
	return rider.body


func _drive_step(dt: float) -> void:
	var v := vehicle
	if v.wrecked():
		# The fire finished it (G-990): whoever is still inside is blown or thrown clear.
		_blast_out(v)
		return
	if v.body.stage() == VehicleHealth.Stage.BURNING:
		rider.hurt(VehicleHealth.DRIVER_BURN * dt)
	var speed := v.forward_speed()
	if reverse_on_hold:
		_reverse_step(dt, speed)
	var c: Gearbox.Controls
	if _auto_reversed:
		# BRAKE held to reverse: it drives backwards in R, as hard as it is held.
		c = gearbox.controls(true, false, steer, speed)
		c.throttle *= brake_amount
	else:
		c = gearbox.controls(gas, brake, steer, speed)
		if gas and gas_amount < 1.0:
			c.throttle *= gas_amount
		if brake and brake_amount < 1.0 and gearbox.gear != "P" and gearbox.pending == "":
			c.brake *= brake_amount
	v.set_controls(c.throttle * _water_share, c.steer, c.brake)
	v.handbrake = handbrake
	var hint := gearbox.consume_hint()
	if hint != "":
		toast.emit(hint)
	_hold_seat(v)
	_read_ground(v, dt, speed)
	var hit := v.consume_hit()
	if hit == null:
		return
	var side := 1 if steer > STEER_SIDE else -1
	var outcome := CrashRules.judge_hit(v.type.crash, hit, side)
	if hit.gives_way:
		_knock_over(v, hit)
	if outcome.type == &"none":
		return
	last_hit = outcome
	_mark(v, outcome)
	if outcome.type == &"bump":
		bumped.emit(v, outcome)
		return
	last_crash = outcome
	crashed.emit(v, outcome)
	if outcome.type == &"shaken":
		rider.hurt(outcome.damage)
		return
	_throw(v, outcome)


## Looks at the road under the driven vehicle a few times a second and tells the vehicle (bad
## roads slow it, bump it and cut its grip); a puddle entered at speed splashes.
func _read_ground(v: Vehicle, dt: float, speed: float) -> void:
	if not ground_source.is_valid():
		return
	_ground_clock -= dt
	if _ground_clock > 0.0:
		return
	_ground_clock = GROUND_EVERY
	var feel: Dictionary = {}
	var got: Variant = ground_source.call(v.global_position)
	if got is Dictionary:
		feel = got
	var depth := float(water_source.call(v.global_position)) if water_source.is_valid() else 0.0
	var kind := v.type.kind
	var event := v.wading.step(kind, depth, GROUND_EVERY, absf(speed) > 1.0)
	_water_share = v.wading.top_speed(kind, depth)
	v.apply_road(feel, _water_share, VehicleWading.grip(depth))
	match event:
		VehicleWading.Event.STALLED:
			toast.emit(Tr.t("flood.car.stalled"))
		VehicleWading.Event.FLOODED:
			toast.emit(Tr.t("flood.car.flooded"))
		VehicleWading.Event.RESTARTED:
			toast.emit(Tr.t("flood.car.restarted"))
	var wet := bool(feel.get("wet", false)) or depth >= VehicleWading.WET_FROM
	if wet and not _wet and absf(speed) > SPLASH_FROM:
		splashed.emit(v, v.global_position, clampf(absf(speed) / 15.0, 0.2, 1.0))
	_wet = wet


## The marks a hit leaves: both vehicles wobble and take dents (a parked one is shoved by the
## physics itself; traffic is the AI's, G-270).
func _mark(v: Vehicle, outcome: CrashRules.Outcome) -> void:
	v.wobble(outcome.wobble)
	# A pole that gives way still meets the body head on (G-1321, `VehicleHealth.body_kmh`).
	v.add_damage(VehicleHealth.body_kmh(outcome.hit, outcome.impact_kmh))
	var other := outcome.hit.other as Vehicle if outcome.hit != null else null
	if other != null and is_instance_valid(other):
		# Equal and opposite: the other's severity is ours scaled by the mass ratio.
		var theirs := outcome.impact_kmh * v.mass / maxf(1.0, other.mass)
		other.wobble(clampf(theirs / maxf(1.0, other.type.crash.hurt_from), CrashRules.WOBBLE_MIN, 1.0))
		other.add_damage(theirs)
	var view := outcome.hit.other as TrafficVehicleView if outcome.hit != null else null
	if view != null and is_instance_valid(view):
		# AI traffic burns too (G-990), police cars included: its share by the mass ratio.
		view.take_hit(outcome.impact_kmh * v.mass / maxf(1.0, view.variant.type.spec.mass))


## Street furniture gave way (G-991): its box goes off at once and the vehicle carries on with the
## momentum the two share (a lamp pole takes a car's speed down by about half, a cone not at all).
func _knock_over(v: Vehicle, hit: CrashRules.Impact) -> void:
	var street := hit.other as BreakableBody
	if street == null or not is_instance_valid(street):
		return
	var m := street.mass_of(hit.item)
	var keep := v.mass / (v.mass + m) if is_finite(m) else 0.0
	var before := Vector3(hit.approach.x, 0.0, hit.approach.y)
	street.knock(hit.item, before, hit.point)
	v.carry_on(hit.approach * keep)
	knocked.emit(v, street, hit.item, before, hit.point)


## The vehicle burned out or blew up with the driver still in it: out at once, hurt (more if it
## exploded), thrown clear of the wreck.
func _blast_out(v: Vehicle) -> void:
	var exploded := v.body.exploded
	vehicle = null
	v.park()
	v.set_siren(false)
	var seat := v.global_transform * v.type.driver
	var start := _keep_clear(Vector3(seat.x, v.global_position.y + v.model.position.y + START_LIFT, seat.z), v)
	var side := v.global_basis.x * float(v.type.entry.side)
	var launch := side * (5.0 if exploded else 2.0) + Vector3(0, 4.0 if exploded else 1.5, 0)
	rider.throw_off(start, launch, 1.6 if exploded else 0.6, v)
	_pending_damage = VehicleHealth.EXPLOSION_DRIVER if exploded else VehicleHealth.EXPLOSION_DRIVER * 0.4
	_thrown_from = v
	_set_mode(&"thrown")


## Out of a burning vehicle that has not stopped (G-1956): the driver jumps from the door side (the
## other one when a wall is there), carries some of its speed and takes a small knock.
func _bail_out(v: Vehicle) -> void:
	var speed := v.forward_speed()
	var entry := Boarding.with_room(v.type.entry, v.type.spec.half_extents.x)
	var side := float(entry.side)
	if _door_side_blocked(v, entry):
		side = -side
	vehicle = null
	v.park()
	v.set_siren(false)
	var seat := v.global_transform * v.type.driver
	var start := _keep_clear(Vector3(seat.x, v.global_position.y + v.model.position.y + START_LIFT, seat.z), v)
	rider.throw_off(start, v.global_basis.x * side * 4.0 - v.global_basis.z * speed * 0.35 + Vector3(0, 1.5, 0), 0.3, v)
	_pending_damage = BAIL_HURT
	_thrown_from = v
	_set_mode(&"thrown")


## Reverse-on-hold: engages R when the hold completes and goes back to D when it ends.
func _reverse_step(dt: float, speed: float) -> void:
	var rev := reverse_hold.step(dt, brake, gas, speed)
	if rev and not _auto_reversed and gearbox.gear == "D" and gearbox.pending == "":
		_auto_reversed = true
		gearbox.set_now("R")
	elif not rev and _auto_reversed:
		_auto_reversed = false
		if gearbox.gear == "R":
			gearbox.set_now("D")


func _throw(v: Vehicle, outcome: CrashRules.Outcome) -> void:
	vehicle = null
	v.park()
	v.set_siren(false)
	var seat := v.global_transform * v.type.driver
	var start := Vector3(seat.x, v.global_position.y + v.model.position.y + START_LIFT, seat.z)
	start = _keep_clear(start, v)
	rider.throw_off(start, outcome.launch, outcome.lie_for, v)
	if outcome.topples:
		# The body goes one way, the bike falls the other.
		var toward := outcome.launch.dot(v.global_basis.x)
		v.topple(-1 if toward > 0.0 else 1)
	_pending_damage = outcome.damage
	_thrown_from = v
	_set_mode(&"thrown")


func _thrown_step() -> void:
	if rider.consume_landing():
		rider.hurt(_pending_damage)
		_pending_damage = 0.0
	if rider.knockdown() == &"":
		_thrown_from = null
		_set_mode(&"foot")


func _boarding_step(dt: float) -> void:
	var v := boarding_vehicle
	var b := boarding
	for e in b.step(dt):
		boarding_event.emit(v, e)
		if e == &"free":
			_let_go_of_clip()
			_stand_beside(v)
		if e == &"pulled":
			# The driver is out: the climb-in follows the car clip (G-1460), once nothing holds the
			# boarding (a driver who fights back pauses it in his handler above).
			_clip_after_pull = true
	if _clip_after_pull and not b.paused and boarding == b:
		_clip_after_pull = false
		_use_board_clip_after_pull(v, b)
	if b.done():
		_let_go_of_clip()
		boarding = null
		boarding_vehicle = null
		v.set_passenger_door(_leaf, 0.0)
		if b.direction == "in":
			_seat(v)
		elif _mode != &"foot":
			_stand_beside(v)
		return
	# A carjacked door is flung wide, clear of the two of them.
	var wide := b.pulls() and _entry_of(v).door == "hinged" and flings(b.phase())
	_flung = move_toward(_flung, 1.0 if wide else 0.0, dt * 3.0)
	v.set_passenger_door(_leaf, b.door() * (1.0 + FLUNG * _flung))
	if b.direction == "out" and b.is_free():
		return
	_pose_boarding(v, b, dt)


## How much further than usual a door flung open in a carjack swings.
const FLUNG := 0.22
## Whether the door is flung wide already as it is yanked and while the driver is pulled out (true),
## or only once he is out and the player climbs in.
static var fling_in_pull := true


## Whether a carjacked hinged door is flung past its open angle in this boarding phase: always while
## the player climbs in, and during the open and the pull too unless `fling_in_pull` is off (the door
## then holds its normal open angle until the driver is clear).
static func flings(phase: StringName) -> bool:
	if phase == &"climb":
		return true
	return fling_in_pull and (phase == &"open" or phase == &"pull")


var _flung := 0.0


## A carjack's pull posed by the carjacking itself (the authored two-body pair, G-1460 review of
## 12 Dec): called each frame of the boarding's pull; false lets the timed pull pose stand.
var pull_pose: Callable = Callable()
var _pull_posed := false


## Where the rider is during a sequence: on the walk, at the door, along the aisle, sitting down.
func _pose_boarding(v: Vehicle, b: Boarding, dt: float) -> void:
	if b.direction == "in" and b.phase() == &"pull" and pull_pose.is_valid() and bool(pull_pose.call()):
		_pull_posed = true
		return
	if _pull_posed:
		# The pair's clip is over: the figure's own poses (or the climb's clip) again.
		_pull_posed = false
		if not b.on_clip():
			rider.pose_board_clip(&"", 0.0, 0.0)
		_walk_yaw = rider.facing()
	if b.on_clip():
		_pose_board_clip(v, b)
		return
	var heading := v.yaw()
	var phase := b.phase()
	var e := _entry_of(v)
	rider.pose_pull(b.direction == "in" and phase == &"pull")
	# A visible walk, not a glide, while the rider's feet actually move: the walk to the door
	# (in, at its own pace) and the aisle (both ways); standing still (the door, the pull, sitting
	# down) shows no steps.
	var pace := 0.0
	if phase == &"approach":
		pace = b.approach_pace
	elif phase in [&"climb", &"out"]:
		pace = Boarding.BOARD_WALK_SPEED
	rider.set_walk_pace(pace)
	# Getting in, the rider faces the vehicle's side at the door (no about-turn as it opens) and
	# turns forwards while sitting down; getting out, they stand up turned away from it and step
	# out. A bus's aisle is walked facing forwards.
	# A bus's carjacker faces the doorway square on while he hauls the driver down the steps.
	var square := e.aisle.is_empty() or (b.direction == "in" and b.pulls() and phase in [&"approach", &"open", &"pull"])
	var side_yaw := float(e.side) * PI / 2.0 if square else 0.0
	var at_door := heading + side_yaw if b.direction == "in" else heading - side_yaw
	if b.direction == "in" and phase == &"approach":
		var p := Boarding.along_path(_path, b.walk())
		# Along the walk's leg, turning to stand as at the door over the last DOOR_TURN_FROM metres;
		# the turn itself is eased (WALK_TURN_RATE), so a corner or the first step never spins.
		var left := Boarding.path_length(_path) * (1.0 - b.walk())
		var want := lerp_angle(heading + p.z, at_door, clampf(1.0 - left / DOOR_TURN_FROM, 0.0, 1.0))
		_walk_yaw = _turn_toward(_walk_yaw, want, WALK_TURN_RATE * dt)
		rider.place(v.ground_point(Vector2(p.x, p.y)), _walk_yaw)
		return
	var standing := _standing_point(v, b.aisle())
	var hips := v.rider_transform().origin
	var sit := b.seated()
	# Seen in every vehicle now that the rider sits (G-265): through an open door, a windscreen.
	rider.set_figure_visible(true)
	rider.set_seated(v.type if sit > 0.0 else null, sit)
	# Turned to face forwards once on the seat.
	var facing := at_door if sit <= 0.0 else heading
	if b.direction == "in" and phase == &"climb" and not e.aisle.is_empty():
		# Up the steps and along the aisle facing the way he walks (walked sideways, his legs spread
		# through the door's leaves).
		var way := _standing_point(v, minf(1.0, b.aisle() + 0.05)) - _standing_point(v, maxf(0.0, b.aisle() - 0.05))
		if Vector2(way.x, way.z).length() > 0.02:
			facing = atan2(-way.x, -way.z)
	var yaw := lerp_angle(facing, heading, sit)
	if b.direction == "in":
		_walk_yaw = _turn_toward(_walk_yaw, yaw, WALK_TURN_RATE * dt)
		yaw = _walk_yaw
	var at := _through_door(v, standing.lerp(hips, Boarding.ease_in_out(sit)))
	if v.type.leans and b.direction == "in":
		# Up over the saddle, then down on it.
		at.y += SADDLE_LIFT * sin(PI * sit)
	if b.direction == "in" and phase == &"open" and e.door == "hinged":
		at += v.global_basis.z * _step_back(v, e, b.phase_progress())
	rider.place(at, yaw)


const SADDLE_LIFT := 0.2
const LEAF_ROOM := 0.3


## The rider steps back out of the sweep of the leaf he pulls open, and forward again behind it.
func _step_back(v: Vehicle, e: VehicleType.Entry, f: float) -> float:
	var box := v.model.door_box(_leaf)
	if box.size == Vector3.ZERO:
		return 0.0
	var dx := absf(e.point.x) - box.get_center().x * float(e.side)
	var sweep := box.size.z + LEAF_ROOM
	var clear := box.position.z + sqrt(maxf(0.0, sweep * sweep - dx * dx))
	return maxf(0.0, clear - e.point.y) * smoothstep(0.0, 0.3, f) * (1.0 - smoothstep(0.7, 1.0, f))


## The car clip is over (or cut short): the figure's own clips again.
func _let_go_of_clip() -> void:
	if _on_clip:
		_on_clip = false
		rider.pose_board_clip(&"", 0.0, 0.0)


## Getting in or out of a car on the motion-capture clips when the rider can play them (G-1371,
## `BoardClips`): the full clip the first time each way into this vehicle, the quick one after
## (suggestion 2026-12-07, option A). A carjack's pull, a bus aisle and seats without a hinged door
## (autos, bikes) keep the timed poses.
func _use_board_clip(v: Vehicle, b: Boarding, e: VehicleType.Entry) -> void:
	_on_clip = false
	if not use_board_clips or e.door != "hinged" or not e.aisle.is_empty() or b.duration_of(&"pull") > 0.0:
		return
	var getting_in := b.direction == "in"
	if not rider.has_board_clip(BoardClips.clip_name(getting_in, e.side)):
		return
	var seen := &"boarded_in_on_clip" if getting_in else &"boarded_out_on_clip"
	var full := not bool(v.get_meta(seen, false))
	var doors := v.model != null and v.model.has_doors()
	b.use_clip(BoardClips.enter(e.side, full, doors) if getting_in else BoardClips.exit(e.side, full, doors))
	v.set_meta(seen, true)
	_on_clip = b.plan != null


## A carjack's climb-in once the driver is out (G-1460): the quick car clip from the step in, through
## the door already yanked open (a seat without a hinged door keeps the timed poses).
func _use_board_clip_after_pull(v: Vehicle, b: Boarding) -> void:
	var e := _entry_of(v)
	if not use_board_clips or b.direction != "in" or e.door != "hinged" or not e.aisle.is_empty():
		return
	if not rider.has_board_clip(BoardClips.clip_name(true, e.side)):
		return
	var doors := v.model != null and v.model.has_doors()
	b.use_clip_after_pull(BoardClips.enter(e.side, false, doors))
	v.set_meta(&"boarded_in_on_clip", true)
	_on_clip = b.plan != null
	if _on_clip:
		# The hands let go of the driver: the clip draws the arms from here.
		rider.pose_pull(false)


## The rider on a car clip during `_pose_boarding` (G-1371): the clip at the sequence's clock, the
## body along the clip's own way from the door to the seat, turned so the clip faces the door
## while the body already faces the seat; the seat pose takes over as the clip sits.
func _pose_board_clip(v: Vehicle, b: Boarding) -> void:
	var heading := v.yaw()
	var t := b.clip_time()
	var getting_in := b.direction == "in"
	rider.set_walk_pace(0.0)
	rider.set_figure_visible(true)
	var sit := b.seated()
	rider.set_seated(v.type if sit > 0.0 else null, sit)
	rider.pose_board_clip(b.plan.clip, t, b.plan.turn if getting_in else 0.0)
	var standing := _standing_point(v, 0.0)
	var hips := v.rider_transform().origin
	var at := standing.lerp(hips, b.seat_share())
	at.y = lerpf(standing.y, hips.y, Boarding.ease_in_out(sit))
	_walk_yaw = heading
	rider.place(_through_door(v, at), heading)


## `at` (the rider on the way between the ground and the seat) moved along the vehicle so the body
## passes the middle of the doorway: the seats are level with the pillar behind the door, and a straight
## line from the ground took the shoulders through it.
const DOOR_PILLAR := 0.42
const DOOR_FRONT := 0.3


func _through_door(v: Vehicle, at: Vector3) -> Vector3:
	var e := _entry_of(v)
	if e.door != "hinged" or not e.aisle.is_empty():
		return at
	var box := v.model.door_box(_leaf)
	if box.size == Vector3.ZERO:
		return at
	var local := v.global_transform.affine_inverse() * at
	var side := float(e.side)
	var out := local.x * side - maxf(box.end.x * side, box.position.x * side)
	var near := smoothstep(-0.4, -0.1, out) * (1.0 - smoothstep(0.2, 0.5, out))
	var mid := (box.position.z + box.end.z) * 0.5
	var z := clampf(local.z, minf(box.position.z + DOOR_FRONT, mid), maxf(box.end.z - DOOR_PILLAR, mid))
	local.z = lerpf(local.z, z, near)
	return v.global_transform * local


## `from` turned towards `to` by at most `step` radians, the short way round.
static func _turn_toward(from: float, to: float, step: float) -> float:
	var d := wrapf(to - from, -PI, PI)
	return wrapf(from + clampf(d, -step, step), -PI, PI)


## The way in or out in use, else the vehicle's own.
func _entry_of(v: Vehicle) -> VehicleType.Entry:
	return _entry if _entry != null else Boarding.with_room(v.type.entry, v.type.spec.half_extents.x)


## The point a share `f` of the way from the door (on the ground) along the aisle, in scene space.
func _standing_point(v: Vehicle, f: float) -> Vector3:
	var e := _entry_of(v)
	var door := v.ground_point(e.point)
	var aisle := e.aisle
	if aisle.is_empty() or f <= 0.0:
		return door
	var points: Array[Vector3] = [door]
	for a in aisle:
		points.append(v.global_transform * a)
	var total := 0.0
	for i in range(1, points.size()):
		total += points[i].distance_to(points[i - 1])
	var left := f * total
	for i in range(1, points.size()):
		var leg := points[i].distance_to(points[i - 1])
		if left <= leg:
			var share := left / leg if leg > 0.0 else 1.0
			var on_way := points[i - 1].lerp(points[i], share)
			if i == 1 and e.door == "folding":
				# Up onto each step ahead of the body, not through it.
				on_way.y = lerpf(points[0].y, points[1].y, minf(1.0, share * 1.3))
			return on_way
		left -= leg
	return points[points.size() - 1]


func _aisle_length(t: VehicleType) -> float:
	var length := 0.0
	var prev := Vector3(t.entry.point.x, t.entry.aisle[0].y if not t.entry.aisle.is_empty() else 0.0, t.entry.point.y)
	for a in t.entry.aisle:
		length += a.distance_to(prev)
		prev = a
	return length


## Seated and in control (the end of getting in, or at once).
func _seat(v: Vehicle) -> void:
	vehicle = v
	v.take_controls()
	rider.set_seated(v.type, 1.0)
	rider.set_figure_visible(true)
	gearbox.reset("D")
	_ground_clock = 0.0
	_wet = false
	reverse_hold.reset()
	_auto_reversed = false
	_hold_seat(v)
	_set_mode(&"driving")


func _hold_seat(v: Vehicle) -> void:
	var t := v.rider_transform()
	rider.hold(Transform3D(t.basis.orthonormalized(), t.origin))
	rider.steer(v.shown_steering())
	# Reversing in R: the driver turns to look back (owner, 28 Nov 2026), eased over about a
	# quarter of a second; a car's driver on the right turns left, back through the cabin, a
	# two-wheeler's rider over the right shoulder.
	var want := 1.0 if gearbox.gear == "R" and v.forward_speed() < -LOOK_BACK_FROM else 0.0
	look_back_amount += (want - look_back_amount) * minf(1.0, LOOK_BACK_RATE / float(Engine.physics_ticks_per_second))
	if look_back_amount < 0.01 and want == 0.0:
		look_back_amount = 0.0
	var side := -1.0 if v.type.leans or v.type.driver.x < -0.05 else 1.0
	rider.look_back(look_back_amount, side)
	rider.foot_down(v.foot_down())


## On foot beside the door (or wherever there is room), in control, facing away from the
## vehicle as they stood up (no turn on the spot), shielded for SHIELD_TIME.
func _stand_beside(v: Vehicle) -> void:
	var e := _entry_of(v)
	rider.set_seated(null, 0.0)
	rider.set_figure_visible(true)
	var yaw := v.yaw() - float(e.side) * PI / 2.0 if e.aisle.is_empty() else v.yaw()
	rider.end_ride(_exit_point(v), yaw)
	_shield = SHIELD_TIME
	_set_mode(&"foot")


## Where the rider is put on their feet: the door's standing point, which is `Boarding.DOOR_ROOM`
## outside the body (the capsule turns solid one step later, G-361, and must not touch the side),
## moved off any wall or other vehicle closer than the capsule.
func _exit_point(v: Vehicle) -> Vector3:
	var p := _keep_clear(v.ground_point(_entry_of(v).point), v)
	p.y += 0.05
	return p


func _door_side_blocked(v: Vehicle, e: VehicleType.Entry, room: float = 1.4) -> bool:
	var from := v.global_transform * Vector3(0, 0, e.point.y)
	from.y = v.global_position.y + v.model.position.y + 0.9
	var to := from + v.global_basis.x * float(e.side) * (v.type.spec.half_extents.x + room)
	return _ray(from, to, v) >= 0.0


## The door side is blocked: out at once on whichever side (left, right, behind) has room.
func _leave_at_once(v: Vehicle) -> void:
	var centre := v.global_position
	centre.y = v.global_position.y + v.model.position.y + 0.9
	var h := v.type.spec.half_extents
	var dirs: Array[Vector3] = [-v.global_basis.x, v.global_basis.x, v.global_basis.z]
	var reach: Array[float] = [h.x + 0.9, h.x + 0.9, h.z + 0.9]
	var pick := 0
	for i in dirs.size():
		if _ray(centre, centre + dirs[i] * (reach[i] + 0.5), v) < 0.0:
			pick = i
			break
	vehicle = null
	var out := centre + dirs[pick] * reach[pick]
	out.y = v.global_position.y + v.model.position.y + 0.05
	rider.set_seated(null, 0.0)
	rider.set_figure_visible(true)
	rider.end_ride(out, v.yaw())
	_shield = SHIELD_TIME
	_set_mode(&"foot")


## Distance to the first solid along a segment (excluding `skip`), or -1.
func _ray(from: Vector3, to: Vector3, skip: CollisionObject3D) -> float:
	var q := PhysicsRayQueryParameters3D.create(from, to, PhysicsLayers.WORLD | PhysicsLayers.VEHICLES)
	if skip != null:
		q.exclude = [skip.get_rid()]
	var hit := rider.world().direct_space_state.intersect_ray(q)
	return -1.0 if hit.is_empty() else from.distance_to(hit["position"] as Vector3)


## Move a point away from walls it is closer to than the capsule's radius (rays at waist height).
func _keep_clear(at: Vector3, skip: CollisionObject3D) -> Vector3:
	var p := at
	for pass_i in 2:
		for i in 8:
			var a := i / 8.0 * TAU
			var dir := Vector3(sin(a), 0, cos(a))
			var waist := p + Vector3(0, 0.6, 0)
			var d := _ray(waist, waist + dir * CLEARANCE, skip)
			if d < 0.0:
				continue
			p -= dir * (CLEARANCE - d)
	return p
