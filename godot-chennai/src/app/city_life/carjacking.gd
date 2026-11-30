class_name Carjacking
extends Node
## Carjacking in the game (TD-30, G-128): stop a traffic car, auto or bike (stand in front of it,
## or catch it at a red light), get in, pull the driver out, drive off; a crime.
##
## - While the player is on foot, the nearest traffic vehicle of a takeable kind that is all but
##   stopped and within `Carjack.REACH` (`Carjack.pick`) is swapped for a real drivable `Vehicle`
##   of the same variant and paint at the same place, with its driver seated in it. The AI agent
##   is held (it stays in everyone's way) and its view hidden. The swapped vehicle is marked
##   `driver_aboard`, so `Driving.enter` plays the pull phase of the boarding (G-77): the
##   game's usual Get-in button and boarding do the rest.
## - When the driver is pulled out (`boarding_event` "pulled", the yank) he reacts
##   (`Carjack.reaction_roll`, the "Night Pass" decision 4/C1/J1/R1, restored from the uncommitted
##   night-nav-carjack worktree on 29 Nov 2026): gives up, holds the wheel (a HIT tap contest),
##   fights back (a punch contest) or drives off (only a vehicle that was really stopped). Boarding
##   is paused meanwhile (`_step_reaction`). Won, he is pulled out towards the player, falls and
##   gets up, and Boarding resumes to the climb-in; lost, the boarding is cancelled and the swap
##   undone (`_abandon`). The crime is reported at the yank (`Wanted` "carjacking", when the game has
##   one) and `carjacked` is emitted, walkers near by are scared; once out, the driver runs off. Once
##   the player is seated, the agent is let go to a new place out of sight and the vehicle is the
##   player's.
## - If the player walks away instead, the swap is undone and the traffic drives on.
## - Moving ones too (G-300): within reach of a car, auto or bike going up to
##   `Carjack.MAX_TAKE_SPEED`, the ACTION button offers TAKE OVER (`offer`). Pressed, the next
##   step between the AI's steps swaps the vehicle in at once (stopped dead, the driver at the wheel)
##   and starts the boarding with the pull phase. Ambulances are never offered; drivers are adults
##   by `CastPicker`, so no child is ever pulled out.
## - Buses too (G-615, the owner: "Either I'm a passenger or I steal the bus and drive it"): a city
##   or route bus standing or crawling (`Carjack.bus_takeable`), from its driver's side (the right:
##   the kerb side's front door stays BOARD for passengers). The driver is pulled out as from a car,
##   the passengers get off by the front door and run (adults from the cast), walkers near by are
##   scared, the crime is `Wanted` "busHijack", and `bus_taken` tells the transit layer to stop the
##   bus's route (doors, sign, stops). The player drives it as any bus (`bus_city`, `RaycastVehicle`).
## Runs between the AI's steps (`CityLife.between_steps`), never while the AI thread runs.

signal carjacked(look: StringName, at: Vector2)
## A bus's driver was pulled out (G-615): `agent_id` is the traffic agent it was, `passengers` how
## many got off and ran.
signal bus_taken(agent_id: int, passengers: int)

## The swap is undone when the player is this far from the vehicle without getting in.
const GIVE_UP := 5.0
## Taken vehicles left behind are freed this far from the player (beyond the chunk unload).
const FORGET := 360.0
const FLEE_SECONDS := 9.0
const FLEE_SPEED := 3.2
## A pulled driver staggers (leans, slower) for this long before running (fallback for the fall clip).
const STAGGER_SECONDS := 0.6

var life: CityLife
var driving: Driving
## The game's wanted level (Phase 5 wires one); null: the crime is only signalled.
var wanted: Wanted = null
## Peace zones (G-481): nobody is pulled from a vehicle and no crime is reported inside one; null: none.
var peace: PeaceZones = null
## The swapped vehicle waiting to be taken, its agent and its seated driver.
var vehicle: Vehicle = null
var agent_id: int = -1
var _driver: PersonView = null
var _pulled := false
## The agent the player asked to take over (TAKE OVER pressed), done in the next step; -1: none.
var _request: int = -1
## The takeable moving vehicle offered by the last step ({} when none), read by `offer`.
var _offered: Dictionary = {}
## Walkers to scare at the next step (world point), else NAN: the pull is a boarding event, which
## comes from `Driving`'s physics step while the AI may be stepping (G-364).
var _scare_at := Vector2(NAN, NAN)
## Drivers running away: [view, seconds left, direction (scene)].
var _fleeing: Array[Array] = []
## Vehicles taken so far that still exist.
var stolen: Array[Vehicle] = []
## For tests: where the last pulled driver landed, as the dot of his side of the vehicle with the
## player's (positive: the player's side, as a real pull out of the door does).
var last_pull_side: float = 0.0
## Counters for tests: swaps, undone, taken; buses taken and passengers who ran.
var stats: Dictionary = {"swapped": 0, "undone": 0, "taken": 0, "buses": 0, "passengers": 0}
## () -> bool: whether a bus may be taken now (false while riding one as a passenger); invalid: yes.
var buses_allowed: Callable = Callable()
## (crime: String, at: Vector2, passengers: int) -> StringName: the police decide whether a theft
## counts (G-720, `PoliceWiring.report_theft`); invalid: `wanted.report` at once.
var report_theft: Callable = Callable()
## () -> float: the game hour (how full the bus is); invalid: midday.
var hour_of: Callable = Callable()
## The swapped vehicle is a bus.
var _is_bus := false
## () -> bool: a HIT press since the last call, consumed (the struggle's taps); invalid: never taps.
var consume_hit: Callable = Callable()
## Forces every pulled driver's reaction until cleared (tests; sticky: a busy street can pull more
## than one driver before the one a test watches); &"" rolls normally.
var _forced_reaction: StringName = &""
## Whether the swapped vehicle was really stopped (a light, a jam): only then can "drives off" be
## rolled (it was moving when a TAKE OVER swapped it in otherwise).
var _can_drive_off := true
var _rng := RandomNumberGenerator.new()
## &"" (not reacting), &"struggle" (the tap contest or the gives-up beat) or &"out" (pulled out
## towards the player, falling and getting up).
var _reaction_phase: StringName = &""
var _reaction: StringName = &""
var _reaction_time := 0.0
var _struggle: Carjack.Struggle = null
var _fight_cooldown := 0.0
## &"falling", &"lying" or &"rising" while `_reaction_phase` is &"out".
var _out_stage: StringName = &""
var _font: Font


static func make(city_life: CityLife, session: Driving) -> Carjacking:
	var c := Carjacking.new()
	c.name = "Carjacking"
	c.life = city_life
	c.driving = session
	c._rng.seed = 247
	return c


## Tests only: every pulled driver reacts this way instead of rolling, until set back to &"".
func set_forced_reaction(reaction: StringName) -> void:
	_forced_reaction = reaction


## The reaction being played out (&"" when none), for tests and the debug HUD.
func reaction() -> StringName:
	return _reaction if _reaction_phase != &"" else &""


func _ready() -> void:
	life.between_steps.connect(_step)
	driving.boarding_event.connect(_on_boarding)
	_font = TransitFonts.with_tamil()


func _traffic_list() -> Array:
	var out: Array = []
	var traffic := life.population.traffic
	for a in traffic.agents:
		if not a.active or life.taken.has(a.id):
			continue
		var k := traffic.kinds[a.kind]
		out.append({"id": a.id, "kind": String(k.group), "x": a.pos.x, "z": a.pos.y, "heading": a.heading, "speed": a.speed, "half_width": k.half_width, "half_length": k.half_length})
	return out


func _step(dt: float) -> void:
	if not is_nan(_scare_at.x):
		life.population.walkers.scare(_scare_at, 14.0, 5.0)
		_scare_at = Vector2(NAN, NAN)
	_run_away(dt)
	_forget_far()
	_offered = {}
	if driving.rider == null:
		_request = -1
		return
	var feet := WorldOrigin.to_world(driving.rider.position())
	if vehicle != null:
		_request = -1
		if _reaction_phase != &"":
			_step_reaction(dt)
			if vehicle == null:
				# The struggle went against the player (`_abandon`): undone already.
				return
		if _driver != null:
			var cam := get_viewport().get_camera_3d()
			_driver.advance(dt, _driver.global_position.distance_to(cam.global_position) if cam != null else 0.0, true)
		if driving.vehicle == vehicle:
			_finish()
		elif driving.boarding_vehicle != vehicle and driving.mode() == &"foot" and not _pulled:
			var at := WorldOrigin.to_world(vehicle.global_position)
			if Carjack.distance_to_footprint(feet.x, feet.y, {"x": at.x, "z": at.y, "heading": vehicle.yaw(), "half_width": vehicle.type.spec.half_extents.x, "half_length": vehicle.type.spec.half_extents.z}) > GIVE_UP:
				_undo()
		return
	if driving.mode() != &"foot" or driving.boarding != null:
		_request = -1
		return
	# Only as close as the Get-in button offers a vehicle (it then offers this one).
	var reach := minf(Carjack.REACH, Driving.ENTER_REACH - 0.2)
	var list := _traffic_list()
	var asked := _request
	_request = -1
	if asked >= 0:
		# The one the player pressed for, not whoever is nearest by now.
		list = list.filter(func(e: Dictionary) -> bool: return int(e["id"]) == asked)
	var buses := not buses_allowed.is_valid() or bool(buses_allowed.call())
	if buses:
		# A bus only from its driver's side (the kerb side's front door is the passengers' BOARD).
		list = list.filter(func(e: Dictionary) -> bool: return String(e["kind"]) != "bus" or Carjacking.on_driver_side(feet, e))
	var pick := Carjack.pick(feet.x, feet.y, list, reach, Carjack.MAX_TAKE_SPEED, buses)
	if pick.is_empty():
		if asked >= 0:
			# Gone, out of reach or too fast by now: never a silent press.
			driving.toast.emit(Tr.t("toast.too_far_take"))
		return
	var id := int(pick["id"])
	var stopped := absf(float(pick["speed"])) < Carjack.MAX_SPEED
	if stopped or id == asked:
		_swap(id, stopped)
		if id == asked:
			driving.enter(vehicle)
	else:
		_offered = pick


## The ACTION button's TAKE OVER (an `ActionContext` source): a moving vehicle in reach, or the
## stopped one already swapped in. Reads only what the last step cached, never the AI's agents.
func offer() -> Variant:
	if driving.mode() != &"foot" or driving.rider == null or driving.boarding != null:
		return null
	if peace != null and not peace.allows("take_over", WorldOrigin.to_world(driving.rider.position())):
		return null
	if vehicle != null:
		if _pulled:
			return null
		var gap := vehicle.global_position.distance_to(driving.rider.position())
		return ActionCandidate.make(Tr.t("act.take_over"), ActionContext.P_TAKE_OVER, gap, func() -> void: driving.enter(vehicle))
	if _offered.is_empty():
		return null
	var id := int(_offered["id"])
	var feet := WorldOrigin.to_world(driving.rider.position())
	var gap := Carjack.distance_to_footprint(feet.x, feet.y, _offered)
	return ActionCandidate.make(Tr.t("act.take_over"), ActionContext.P_TAKE_OVER, gap, func() -> void: request(id))


## Whether `feet` (world metres) is on the right of a vehicle ({x, z, heading}): the driver's side
## in India (right-hand drive), away from the kerb.
static func on_driver_side(feet: Vector2, v: Dictionary) -> bool:
	var h := float(v["heading"])
	var forward := Vector2(-sin(h), -cos(h))
	var right := Vector2(-forward.y, forward.x)
	return (feet - Vector2(float(v["x"]), float(v["z"]))).dot(right) > 0.0


## How many pulled-out drivers are still running off.
func fleeing_count() -> int:
	return _fleeing.size()


## Take over this traffic vehicle at the next step (it is checked again then: still in reach,
## still takeable). Pressing TAKE OVER calls this.
func request(id: int) -> void:
	_request = id


func _swap(id: int, can_drive_off: bool = true) -> void:
	_can_drive_off = can_drive_off
	var traffic := life.population.traffic
	var a := traffic.agents[id]
	var view := life.views[id]
	traffic.hold(a)
	life.taken[id] = true
	view.set_shown(false)
	var v := Vehicle.new()
	v.variant = view.variant
	v.type = view.variant.type
	v.id = StringName("taken_%d_%d" % [id, stats["swapped"]])
	v.name = String(v.id)
	v.setup(v.type.spec)
	v.model = VehicleModel.build(v.type, v.variant)
	v.add_child(v.model)
	v.add_to_group(Vehicle.GROUP)
	v.add_to_group(WorldOrigin.GROUP)
	v.set_meta(&"driver_aboard", true)
	v.park()
	# Where the view is drawn (it moved on since the AI's last step), standing still from now on.
	var drawn := WorldOrigin.to_world(view.global_position)
	v.place(WorldOrigin.to_scene(drawn, a.y), a.heading)
	life.world.add_child(v)
	vehicle = v
	agent_id = id
	_pulled = false
	_is_bus = traffic.kinds[a.kind].group == &"bus"
	if _is_bus:
		_apply_taken_bus_sign(v, view)
	var who := life.cast.driver(traffic.kinds[a.kind].group, id)
	_driver = life.pool.make_view(who) if who != "" else null
	if _driver != null:
		v.add_child(_driver)
		_driver.transform = Transform3D(Basis.IDENTITY, view.driver_seat - Vector3(0, CityLife.SEAT_HIP, 0))
		_driver.play(&"sit")
		_driver.set_seat(life.driver_seat(v.type))
		_driver.advance(0.016, 0.0, true)
		_driver.visible = true
	stats["swapped"] = int(stats["swapped"]) + 1


## A taken bus's destination board (G-615, G-860): the swap only changes who drives, so the sign
## keeps whatever the AI bus was showing (a route bus's own destination, copied as-is); a bus with
## no sign up (not on a route, or between routes) shows OUT OF SERVICE instead, so the player's bus
## is never the one on the street with a blank board.
func _apply_taken_bus_sign(v: Vehicle, view: TrafficVehicleView) -> void:
	if view.route_sign != null and view.route_sign.visible:
		v.set_route_sign_raw(view.route_sign.ref_text(), view.route_sign.destination_text(), _font)
	else:
		v.set_route_sign("–", Tr.raw("transit.out_of_service", "en"), Tr.raw("transit.out_of_service", "ta"), _font)


## The player walked away: the traffic vehicle is back where the drivable one stands.
func _undo() -> void:
	var traffic := life.population.traffic
	var a := traffic.agents[agent_id]
	var at := WorldOrigin.to_world(vehicle.global_position)
	traffic.move_agent(a, at, vehicle.yaw())
	traffic.let_go(a)
	life.taken.erase(agent_id)
	vehicle.queue_free()
	vehicle = null
	_driver = null
	agent_id = -1
	stats["undone"] = int(stats["undone"]) + 1


func _on_boarding(v: Vehicle, event: StringName) -> void:
	if v != vehicle or event != &"pulled":
		return
	_pulled = true
	v.remove_meta(&"driver_aboard")
	# The crime is the grab itself: reported at the yank, whatever the driver does next (owner,
	# 29 Nov 2026: the police who see it raise a star at once).
	var at := WorldOrigin.to_world(v.global_position)
	var look := life.views[agent_id].variant.id
	var crime := "busHijack" if _is_bus else "carjacking"
	var may_report := wanted != null and (peace == null or peace.allows("wanted", at))
	# G-720: through the police when wired (seen, a witness later, or nothing); else straight in.
	if may_report and not report_theft.is_valid():
		wanted.report(crime)
	carjacked.emit(look, at)
	_scare_at = at
	if may_report and report_theft.is_valid() and not _is_bus:
		report_theft.call(crime, at, 0)
	if _is_bus:
		var ran := _passengers_run(v)
		if may_report and report_theft.is_valid():
			report_theft.call(crime, at, ran)
		stats["buses"] = int(stats["buses"]) + 1
		stats["passengers"] = int(stats["passengers"]) + ran
		bus_taken.emit(agent_id, ran)
	if _is_bus:
		# A bus's driver is pulled down the steps: its own fixed beat, never the weighted roll.
		_reaction = Carjack.REACTION_GIVES_UP
	elif _forced_reaction != &"":
		_reaction = _forced_reaction
	else:
		_reaction = Carjack.reaction_roll(_rng.randf(), _can_drive_off)
	if driving.boarding != null:
		driving.boarding.paused = true
	_reaction_phase = &"struggle"
	_reaction_time = 0.0
	_fight_cooldown = 0.0
	_struggle = null
	match _reaction:
		Carjack.REACTION_HOLDS_WHEEL:
			_struggle = Carjack.Struggle.new(Carjack.WHEEL_TAPS, Carjack.WHEEL_TIME)
		Carjack.REACTION_FIGHTS_BACK:
			_struggle = Carjack.Struggle.new(Carjack.FIGHT_TAPS, Carjack.FIGHT_TIME)
		Carjack.REACTION_DRIVES_OFF:
			_struggle = Carjack.Struggle.new(Carjack.CLING_TAPS, Carjack.CLING_TIME)
		_:
			pass  # Gives up: a fixed beat, no taps.


## The struggle beat (a `Carjack.Struggle` tap contest, or the gives-up pause), then the out beat.
func _step_reaction(dt: float) -> void:
	if _reaction_phase == &"struggle":
		_step_struggle(dt)
	elif _reaction_phase == &"out":
		_step_out(dt)


func _step_struggle(dt: float) -> void:
	if _reaction == Carjack.REACTION_FIGHTS_BACK and _driver != null and not _driver.is_striking():
		_fight_cooldown -= dt
		if _fight_cooldown <= 0.0:
			_driver.play_strike(&"jab", 1 if _rng.randi() % 2 == 0 else -1)
			_fight_cooldown = 0.55
	if _struggle != null:
		if consume_hit.is_valid() and bool(consume_hit.call()):
			_struggle.tap()
		var r := _struggle.step(dt)
		if r == &"succeed":
			_begin_out()
		elif r == &"fail":
			_abandon()
		return
	_reaction_time += dt
	if _reaction_time >= Carjack.GIVES_UP_TIME:
		_begin_out()


## The struggle went against the player (the wheel held, the fight lost, let go while clinging on):
## the attempt is cancelled, as if the player had walked away; the driver keeps his vehicle.
func _abandon() -> void:
	_reaction_phase = &""
	_struggle = null
	if _driver != null and _driver.get_parent() != vehicle:
		_driver.queue_free()
	_driver = null
	driving.cancel_boarding()
	driving.toast.emit(Tr.t("toast.carjack_resisted"))
	_undo()


## The struggle went the player's way (gave up, the wheel or the fight won): pulled out of the door
## the player opened, on the player's side, set down a little behind the player, and falls.
func _begin_out() -> void:
	_struggle = null
	_reaction_phase = &"out"
	_reaction_time = 0.0
	_out_stage = &"falling"
	if _driver == null:
		return
	var v := vehicle
	var at := WorldOrigin.to_world(v.global_position)
	var side := v.global_basis.x
	var flat := Vector2(side.x, side.z)
	var toward := WorldOrigin.to_world(driving.rider.position()) - at
	var sgn := 1.0 if flat.dot(toward) >= 0.0 else -1.0
	var dir := Vector3(side.x, 0, side.z).normalized() * sgn
	var back := Vector3(v.global_basis.z.x, 0.0, v.global_basis.z.z).normalized()
	var feet := v.global_position + dir * (v.type.spec.half_extents.x + 0.9) + back * 0.9
	feet.y = v.global_position.y + v.model.position.y
	last_pull_side = Vector2(dir.x, dir.z).dot(toward.normalized())
	_driver.cancel_strike()
	_driver.reparent(life.pool)
	_driver.global_transform = Transform3D(Basis(Vector3.UP, atan2(dir.x, dir.z)), feet)
	_driver.play_fall(dir * 1.2)


## Falling, lying (the player climbs in while he is down), then getting up, as a struck walker
## does, without the flight: he is pulled out, not launched.
func _step_out(dt: float) -> void:
	_reaction_time += dt
	match _out_stage:
		&"falling":
			if _reaction_time >= Knockdown.FALL_TIME + Knockdown.CRUMPLE_TIME:
				if _driver != null:
					_driver.play_landed()
				_out_stage = &"lying"
				_reaction_time = 0.0
		&"lying":
			if _reaction_time >= Carjack.OUT_LIE_TIME:
				if _driver != null:
					_driver.play_getup()
				_out_stage = &"rising"
				_reaction_time = 0.0
		&"rising":
			if _driver == null or _driver.knockdown_state() == &"" or _reaction_time > Knockdown.GETUP_TIME + 0.5:
				_finish_reaction()


## He is out and up: the crime is reported, `carjacked` fires, walkers scare, a bus's passengers run,
## and he runs off away from the player; Boarding resumes to the climb-in.
func _finish_reaction() -> void:
	_reaction_phase = &""
	var v := vehicle
	if _driver != null:
		var away := _driver.global_position - v.global_position
		away.y = 0.0
		if away.length() < 0.01:
			away = Vector3(1.0, 0.0, 0.0)
		var back := Vector3(v.global_basis.z.x, 0.0, v.global_basis.z.z).normalized()
		_driver.play(&"idle")
		_driver.advance(0.0, 0.0, true)
		_fleeing.append([_driver, FLEE_SECONDS, (away.normalized() * 0.6 + back * 0.8).normalized()])
		_driver = null
	if driving.boarding != null:
		driving.boarding.paused = false


## The bus's passengers get off by the front door (kerb side) and run away from it: adults of the
## cast, as many as `Carjack.bus_passengers` says for the hour. Returns how many.
func _passengers_run(v: Vehicle) -> int:
	if life.cast == null or life.pool == null:
		return 0
	var hour := float(hour_of.call()) if hour_of.is_valid() else 12.0
	var n := Carjack.bus_passengers(hour, fposmod(float(agent_id) * 0.618034 + float(stats["swapped"]) * 0.37, 1.0))
	var door := Vector3(v.type.entry.point.x, 0.0, v.type.entry.point.y)
	var out_dir := v.global_basis.x * (-1.0 if door.x < 0.0 else 1.0)
	out_dir.y = 0.0
	out_dir = out_dir.normalized()
	var made := 0
	for i in n:
		var who := life.cast.walker(57 + agent_id * 3 + i * 7)
		if who == "":
			continue
		var fig := life.pool.make_view(who)
		if fig == null:
			continue
		life.pool.add_child(fig)
		# One after another out of the door, spreading out as they run.
		var spread := (float(i) / maxf(1.0, float(n - 1)) - 0.5) * 1.6
		var dir := (out_dir + v.global_basis.z * spread).normalized()
		var feet := v.global_transform * (door + Vector3(-0.6 if door.x < 0.0 else 0.6, 0.0, 0.5 * float(i)))
		feet.y = v.global_position.y + v.model.position.y
		fig.global_transform = Transform3D(Basis(Vector3.UP, atan2(-dir.x, -dir.z)), feet)
		fig.play(&"idle")
		fig.advance(0.0, 0.0, true)
		# Staggered starts: the first out runs first.
		_fleeing.append([fig, FLEE_SECONDS + 0.25 * float(i), dir])
		made += 1
	return made


## Seated: the vehicle is the player's, the agent goes back into the pool elsewhere.
func _finish() -> void:
	var traffic := life.population.traffic
	var a := traffic.agents[agent_id]
	traffic.let_go(a, true, life.focus_world())
	life.taken.erase(agent_id)
	if vehicle.has_meta(&"driver_aboard"):
		vehicle.remove_meta(&"driver_aboard")
	stolen.append(vehicle)
	vehicle = null
	agent_id = -1
	stats["taken"] = int(stats["taken"]) + 1


func _run_away(dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	for i in range(_fleeing.size() - 1, -1, -1):
		var f: Array = _fleeing[i]
		var view: PersonView = f[0]
		var left: float = f[1] - dt
		f[1] = left
		var dir: Vector3 = f[2]
		var staggering := FLEE_SECONDS - left < STAGGER_SECONDS
		view.rotation.x = -0.4 if staggering else 0.0
		if not staggering and view.clip != &"run":
			# Turns from the car to the way he runs (he lands facing the door he came out of).
			view.global_rotation.y = atan2(-dir.x, -dir.z)
			view.play(&"run", FLEE_SPEED)
		# Nobody runs through a wall (G-702): with a building, a pole or a vehicle just ahead he
		# turns along it, to the side with room, and stands where every way is shut.
		var way := _way_round(view.global_position, dir)
		if way != dir:
			dir = way
			f[2] = way
			if way != Vector3.ZERO and not staggering:
				view.global_rotation.y = atan2(-way.x, -way.z)
		if way == Vector3.ZERO and view.clip != &"idle":
			view.play(&"idle")
		view.global_position += dir * FLEE_SPEED * (0.4 if staggering else 1.0) * dt
		view.advance(dt, view.global_position.distance_to(cam.global_position) if cam != null else 0.0)
		if left <= 0.0:
			view.queue_free()
			_fleeing.remove_at(i)


## How far ahead a runner looks for a wall, metres, and the turns he tries, radians.
const FLEE_LOOK := 1.3
const FLEE_TURNS: Array[float] = [0.0, 0.9, -0.9, 1.6, -1.6, 2.4, -2.4]


## The way a runner at `from` (scene space) can go nearest to `dir`: `dir` itself when nothing solid
## (world or vehicle, a ray at the waist) is within FLEE_LOOK, else the first turn that is clear;
## zero when he is boxed in.
func _way_round(from: Vector3, dir: Vector3) -> Vector3:
	if dir == Vector3.ZERO or life == null or not life.is_inside_tree():
		return dir
	var space := life.get_world_3d().direct_space_state
	var waist := from + Vector3(0, 0.6, 0)
	for turn in FLEE_TURNS:
		var d := dir.rotated(Vector3.UP, turn)
		var q := PhysicsRayQueryParameters3D.create(waist, waist + d * FLEE_LOOK, PhysicsLayers.WORLD | PhysicsLayers.VEHICLES)
		if space.intersect_ray(q).is_empty():
			return d
	return Vector3.ZERO


func _forget_far() -> void:
	var focus := life.focus_world()
	for i in range(stolen.size() - 1, -1, -1):
		var v := stolen[i]
		if not is_instance_valid(v):
			stolen.remove_at(i)
		elif not v.is_driven() and driving.boarding_vehicle != v and WorldOrigin.to_world(v.global_position).distance_to(focus) > FORGET:
			v.queue_free()
			stolen.remove_at(i)
