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
## - When the driver is pulled out (`boarding_event` "pulled", the yank: Boarding's "pull" phase,
##   now the grab alone) a reaction is rolled (`Carjack.reaction_roll`, decision 4/C1/J1/R1,
##   "Madras 24/7 Night Pass"): gives up, holds the wheel (a tap contest), fights back (a punch
##   contest) or drives off (only a car, auto or bike that was really stopped). Boarding is paused
##   while this plays out as its own small state machine (`_step_reaction`); a favourable result
##   pulls the driver out TOWARDS the player (`play_fall`/`play_landed`/`play_getup`, not
##   teleported to the far side) and resumes Boarding so the climb-in finishes; an unfavourable
##   one cancels the boarding and undoes the swap (`_abandon`). Once favourable, the crime is
##   reported (`PoliceWiring.report_theft` when wired, else `Wanted.report` at once) and
##   `carjacked` is emitted; the driver runs off and walkers near by are scared. Once the player
##   is seated, the agent is let go to a new place out of sight and the vehicle is the player's.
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
## Counters for tests: swaps, undone, taken; buses taken and passengers who ran.
var stats: Dictionary = {"swapped": 0, "undone": 0, "taken": 0, "buses": 0, "passengers": 0}
## () -> bool: whether a bus may be taken now (false while riding one as a passenger); invalid: yes.
var buses_allowed: Callable = Callable()
## () -> float: the game hour (how full the bus is); invalid: midday.
var hour_of: Callable = Callable()
## The swapped vehicle is a bus.
var _is_bus := false
## (crime, at, passengers) -> StringName: through the police (G-720, `PoliceWiring.report_theft`);
## invalid: `wanted.report` at once, as before.
var report_theft: Callable = Callable()
## () -> bool: a HIT press since the last call, consumed (the struggle beat's taps); invalid: never taps.
var consume_hit: Callable = Callable()
## Forces every pulled driver's reaction until cleared (tests only; sticky, not one-shot: a busy
## street can pull more than one driver before the one a test means to watch); "" rolls normally.
var _forced_reaction: StringName = &""
## Whether the vehicle being swapped in was really stopped (a light, a jam): only then can
## "drives off" ever be rolled (it was already moving when a TAKE OVER swapped it in otherwise).
var _can_drive_off := true
var _rng := RandomNumberGenerator.new()
## &"" (not reacting), &"struggle" (the tap/hold contest or the gives-up beat) or &"out" (pulled
## towards the player, falling/getting up).
var _reaction_phase: StringName = &""
var _reaction: StringName = &""
var _reaction_time := 0.0
var _struggle: Carjack.Struggle = null
var _fight_cooldown := 0.0
## &"falling", &"lying" or &"rising" while `_reaction_phase` is &"out".
var _out_stage: StringName = &""


static func make(city_life: CityLife, session: Driving) -> Carjacking:
	var c := Carjacking.new()
	c.name = "Carjacking"
	c.life = city_life
	c.driving = session
	c._rng.seed = 247
	return c


## Tests only: every pulled driver reacts exactly this way instead of rolling one, until cleared
## with `set_forced_reaction(&"")`.
func set_forced_reaction(reaction: StringName) -> void:
	_forced_reaction = reaction


func _ready() -> void:
	life.between_steps.connect(_step)
	driving.boarding_event.connect(_on_boarding)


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
			# The struggle just went against the player (`_abandon`): undone this frame already.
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


## The yank ends (Boarding's "pull" phase, now the grab alone): roll the driver's reaction and
## start the struggle beat. Boarding is paused until `_finish_reaction` or `_abandon` runs.
func _on_boarding(v: Vehicle, event: StringName) -> void:
	if v != vehicle or event != &"pulled":
		return
	_pulled = true
	v.remove_meta(&"driver_aboard")
	if _is_bus:
		# A bus's own fixed beat (G-615): pulled down the steps, never the weighted roll.
		_reaction = Carjack.REACTION_GIVES_UP
	elif _forced_reaction != &"":
		_reaction = _forced_reaction
	else:
		_reaction = Carjack.reaction_roll(_rng.randf(), _can_drive_off)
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
			pass  # gives_up: a fixed beat below, no taps.


## The struggle beat (0.5-2.0s of the design, `Carjack.Struggle` or a fixed gives-up pause), then
## the out beat (pulled towards the player, falling then getting up).
func _step_reaction(dt: float) -> void:
	if _reaction_phase == &"struggle":
		_step_struggle(dt)
	elif _reaction_phase == &"out":
		_step_out(dt)


func _step_struggle(dt: float) -> void:
	if _reaction == Carjack.REACTION_FIGHTS_BACK and _driver != null and not _driver.is_striking():
		_fight_cooldown -= dt
		if _fight_cooldown <= 0.0:
			_driver.play_strike(&"jab", 1 if int(_rng.randi()) % 2 == 0 else -1)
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


## The struggle resolved against the player (held wheel failed, lost the fight, or let go while
## clinging on): the attempt is cancelled, as if the player had walked away.
func _abandon() -> void:
	_reaction_phase = &""
	_struggle = null
	if _driver != null:
		if _driver.get_parent() != vehicle:
			_driver.queue_free()
		_driver = null
	driving.cancel_boarding()
	driving.toast.emit(Tr.t("toast.carjack_resisted"))
	_undo()


## The struggle resolved for the player (gives up, won the struggle or the fight): pulled out
## towards the player, not teleported to the far side (4/C1/J1/R1).
func _begin_out() -> void:
	_struggle = null
	_reaction_phase = &"out"
	_reaction_time = 0.0
	_out_stage = &"falling"
	if _driver != null:
		var at := WorldOrigin.to_world(vehicle.global_position)
		var toward := WorldOrigin.to_world(driving.rider.position()) - at
		if toward.length() < 0.01:
			toward = Vector2(0.0, 1.0)
		toward = toward.normalized()
		var feet := vehicle.global_position + Vector3(toward.x, 0.0, toward.y) * (vehicle.type.spec.half_extents.x + 0.6)
		feet.y = vehicle.global_position.y + vehicle.model.position.y
		_driver.cancel_strike()
		_driver.reparent(life.pool)
		_driver.global_transform = Transform3D(Basis(Vector3.UP, atan2(-toward.x, -toward.y)), feet)
		_driver.play_fall(Vector3(toward.x, 0.0, toward.y) * 1.2)


## Falling, lying (the player climbs in while the driver is down), then getting up, as a struck
## walker does (`StreetReactions._animate`'s "flying"/"lying"/"rising", without the ballistic
## flight: the driver is pulled out, not launched).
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


## The out beat ends: the crime is reported, `carjacked` fires, walkers scare, the bus's
## passengers run, and the driver (now upright) runs off; Boarding resumes to the climb-in.
func _finish_reaction() -> void:
	_reaction_phase = &""
	var v := vehicle
	var at := WorldOrigin.to_world(v.global_position)
	var look := life.views[agent_id].variant.id
	var crime := "busHijack" if _is_bus else "carjacking"
	var may_report := wanted != null and (peace == null or peace.allows("wanted", at))
	var ran := 0
	if _is_bus:
		ran = _passengers_run(v)
	if may_report:
		if report_theft.is_valid():
			report_theft.call(crime, at, ran)
		else:
			wanted.report(crime)
	carjacked.emit(look, at)
	_scare_at = at
	if _is_bus:
		stats["buses"] = int(stats["buses"]) + 1
		stats["passengers"] = int(stats["passengers"]) + ran
		bus_taken.emit(agent_id, ran)
	if _driver != null:
		var away := _driver.global_position - v.global_position
		away.y = 0.0
		if away.length() < 0.01:
			away = Vector3(1.0, 0.0, 0.0)
		away = away.normalized()
		_driver.play(&"idle")
		_driver.advance(0.0, 0.0, true)
		_fleeing.append([_driver, FLEE_SECONDS, away])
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
			view.play(&"run", FLEE_SPEED)
		view.global_position += dir * FLEE_SPEED * (0.4 if staggering else 1.0) * dt
		view.advance(dt, view.global_position.distance_to(cam.global_position) if cam != null else 0.0)
		if left <= 0.0:
			view.queue_free()
			_fleeing.remove_at(i)


func _forget_far() -> void:
	var focus := life.focus_world()
	for i in range(stolen.size() - 1, -1, -1):
		var v := stolen[i]
		if not is_instance_valid(v):
			stolen.remove_at(i)
		elif not v.is_driven() and driving.boarding_vehicle != v and WorldOrigin.to_world(v.global_position).distance_to(focus) > FORGET:
			v.queue_free()
			stolen.remove_at(i)
