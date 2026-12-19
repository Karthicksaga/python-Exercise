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
## - The pull (G-1460, the owner's 28 Nov "open the door, pull the driver out, throw him down, get
##   in, shut the door, drive" on the Mixamo `car_pulled_r`/`_l` clip, `PullOut`): when the player's
##   hands reach him (`boarding_event` "grab") the driver struggles in his seat, is dragged out of the
##   door (or off the side of an auto, or off a two-wheeler from the moment the clip lifts him) on the
##   player's side and thrown down behind the player; the boarding's pull lasts until his hips clear
##   the sill ("pulled"). He lies a moment, gets up (`Knockdown`'s get-up from where the clip left
##   him) and reacts (`Carjack.reaction_roll`, "Madras 24/7 Hijack & Reverse", decision J1): runs
##   away shouting (about 55 %; half of them first stand with their hands up, "take it", the owner's
##   "real style" of G-55x), fights back (about 30 %: a real 1-on-1 duel, `CarjackFight`, win takes the
##   car, lose and he gets back in and drives off; the climb-in waits for it) or chases the car on foot
##   (about 15 %). Runners and chasers do not hold the player up: he climbs in (the quick car clip,
##   G-1371) while the driver is down. Each shouts (a recorded voice and a caption over his head).
##   Without the clip on this person yet (a worker retargets it at the swap), a bus driver, or a
##   two-wheeler's clip missing, the old beat: thrown clear and hands up (`_begin_out`).
## - The crime is reported at "pulled" (`Wanted` "carjacking", when the game has one) and `carjacked`
##   is emitted, walkers near by are scared. Once the player is seated, the agent is let go to a new
##   place out of sight and the vehicle is the player's.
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
## A bus's alighting passengers (owner, 30 Nov 2026): most just get off and walk away at an
## ordinary pace; only a couple scatter in a panic run. This many of them (at most) panic;
## the rest use `CALM_WALK_SPEED` and never stagger/lean.
const PANIC_COUNT := 2
const CALM_WALK_SPEED := 1.5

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
## Street police cruisers offered alongside AI traffic (`PoliceWiring.takeable_cars` / `take_car`).
var police_source: Callable = Callable()
var police_take: Callable = Callable()
## () -> float: the game hour (how full the bus is); invalid: midday.
var hour_of: Callable = Callable()
## The swapped vehicle is a bus.
var _is_bus := false
## The swapped vehicle is a street police cruiser.
var _is_police := false
## () -> bool: a HIT press since the last call, consumed (PUNCH in the fight); invalid: never punches.
var consume_hit: Callable = Callable()
## Forces every pulled driver's reaction until cleared (tests; sticky: a busy street can pull more
## than one driver before the one a test watches); &"" rolls normally.
var _forced_reaction: StringName = &""
var _rng := RandomNumberGenerator.new()
## &"" (not reacting), &"out" (thrown clear, hands up for a moment), &"fight" (the live 1-on-1
## duel, `CarjackFight`) or &"chase" (chasing the car on foot).
var _reaction_phase: StringName = &""
var _reaction: StringName = &""
var _reaction_time := 0.0
var _font: Font
## The live duel for a REACTION_FIGHT (null otherwise).
var _fight: CarjackFight = null
## The player's own figure during the fight (null until `_begin_fight` finds it).
var _fight_player: CombatFigure = null
## () -> bool: a KICK press since the last call, consumed; invalid: never kicks.
var consume_kick: Callable = Callable()
## () -> bool: a DODGE press since the last call, consumed; invalid: never dodges.
var consume_dodge: Callable = Callable()
## () -> bool: BLOCK held now; invalid: never blocks.
var is_blocking: Callable = Callable()
## The on-foot touch controls, so the fight can force PUNCH/BLOCK/KICK/DODGE on while the player
## is "boarding" (hidden otherwise, G-158); null: no touch controls (a test, or none wired yet).
var controls: TouchControls = null
## REACTION_CHASE: seconds spent chasing, and whether he has given up (walks off instead).
var _chase_t := 0.0
var _chase_given_up := false
## Longest a chase goes on before giving up, seconds, and how close counts as "caught up".
const CHASE_GIVE_UP := 7.0
const CHASE_CATCH_UP := 1.1
## How fast he runs after the car, m/s.
const CHASE_SPEED := 5.2
## The duel's spacing (owner, 7 Dec 2026: "he and I should fight ... real combat"): the driver squares
## up this far in front of the player (centre to centre, metres), inside every move's reach.
const DUEL_GAP := 1.3
## (at: Vector3, from: Vector3, by_player: bool, heavy: bool, blocked: bool) -> void: a blow of the
## duel landed or was blocked at scene point `at`, thrown from `from` (the puff, the impact sound, the
## camera's shake); invalid: none.
var hit_fx: Callable = Callable()

## --- The pull on the clip (G-1460) ---
## The longest the grab waits for the driver's clip to be ready (game seconds) before the old beat:
## the player's hands on him meanwhile, his struggle in the seat (a slow phone retargets the first
## time a driver is pulled; the warm-up below makes that rare).
const PULL_WAIT := 2.5
## The pulled-out clip is retargeted for every traffic driver of the cast in the background, one at a
## time, from WARM_AFTER seconds into play and WARM_GAP apart, while nothing else is going on: a
## driver's first pull then starts at once (the phone's first pulls fell back to the old beat).
const WARM_AFTER := 6.0
const WARM_GAP := 1.5
const WARM_GIVE_UP := 20.0
var _warm_queue := PackedStringArray()
var _warm_view: PersonView = null
var _warm_wait := WARM_AFTER
var _warm_t := 0.0
## The vehicle the pulled driver reacts around (stays set after the player drives off: the chase).
var _react_vehicle: Vehicle = null
## The clip, its time now and where it started, the door's side (+1 right), the travel's scale.
var _pull_clip: StringName = &""
var _pull_t := 0.0
var _pull_from := 0.0
var _pull_side := 1
var _pull_reach := 1.0
var _pull_astride := false
## The authored pair's layout (`PullOut.layout`): the carjacker's clip, his stand and facing, the
## driver's hips path. Empty: the old one-body clip (`car_pulled`).
var _pair: Dictionary = {}
## The seated hips and the ground under the door, both in the driver's (fixed) figure frame.
var _pull_seat_hips := Vector3.ZERO
var _pull_ground := 0.0
var _pull_hip_height := 0.95
var _pull_landed := false
## Seconds the grab has waited for the clip (`PULL_WAIT`).
var _pull_waited := 0.0
## A runner who first stands with his hands up ("take it"), and how long the hands-up beat lasts.
var _pleads := false
var _out_time := Carjack.OUT_CIVIL_TIME
## The caption over the shouting driver's head and its seconds left.
var _caption: Label3D = null
var _caption_left := 0.0
const CAPTION_TIME := 1.8
## For tests and the review shots: the beats the last pull went through, in order.
var pull_log: Array[StringName] = []
## Tests and the review shots: 1 every runner gives up first (hands up), 0 none does, -1 rolled.
var forced_pleads: int = -1
## Where the last swapped-in driver was seated (the model's hip point, chassis frame; tests).
var last_seat := Vector3.ZERO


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


## Whether the pulled driver's duel is on now (the fight's presses go to it, `CombatWiring`).
func in_fight() -> bool:
	return _fight != null


## The duel under way, or null (tests and the HUD).
func duel() -> CarjackFight:
	return _fight


## The reaction being played out (&"" when none), for tests and the debug HUD.
func reaction() -> StringName:
	return _reaction if _reaction_phase != &"" else &""


func _ready() -> void:
	life.between_steps.connect(_step)
	driving.boarding_event.connect(_on_boarding)
	_font = TransitFonts.with_tamil()
	if life.cast != null:
		var kinds: Array[StringName] = [&"car", &"auto", &"bike"]
		_warm_queue = life.cast.drivers_of(kinds)


func _traffic_list() -> Array:
	var out: Array = []
	var traffic := life.population.traffic
	for a in traffic.agents:
		if not a.active or life.taken.has(a.id):
			continue
		var k := traffic.kinds[a.kind]
		out.append({"id": a.id, "kind": String(k.group), "x": a.pos.x, "z": a.pos.y, "heading": a.heading, "speed": a.speed, "half_width": k.half_width, "half_length": k.half_length})
	if police_source.is_valid():
		for pc: Dictionary in police_source.call():
			out.append(pc)
	return out


func _step(dt: float) -> void:
	if not is_nan(_scare_at.x):
		life.population.walkers.scare(_scare_at, 14.0, 5.0)
		_scare_at = Vector2(NAN, NAN)
	_run_away(dt)
	_forget_far()
	_caption_step(dt)
	_warm_step(dt)
	_offered = {}
	# The pulled driver's beats run on whether or not the player is still on foot (he climbs in and
	# drives off while a runner is still getting up, G-1460).
	_driver_gone()
	_walk_away_step(dt)
	if _reaction_phase != &"":
		_step_reaction(dt)
	_watch(dt)
	if driving.rider == null:
		_request = -1
		return
	var feet := WorldOrigin.to_world(driving.rider.position())
	if vehicle != null:
		_request = -1
		if _driver != null and _reaction_phase == &"" and _driver.get_parent() == vehicle:
			# Waiting at the wheel.
			var cam := get_viewport().get_camera_3d()
			_driver.advance(dt, _driver.global_position.distance_to(cam.global_position) if cam != null else 0.0, true)
		if driving.vehicle == vehicle:
			_finish()
		elif driving.boarding_vehicle != vehicle and driving.mode() == &"foot" and not _pulled:
			var at := WorldOrigin.to_world(vehicle.global_position)
			if Carjack.distance_to_footprint(feet.x, feet.y, {"x": at.x, "z": at.y, "heading": vehicle.yaw(), "half_width": vehicle.type.spec.half_extents.x, "half_length": vehicle.type.spec.half_extents.z}) > GIVE_UP:
				_undo()
		return
	if driving.mode() != &"foot" or driving.boarding != null or _reaction_phase != &"":
		# (Not while the last pulled driver is still reacting: one at a time.)
		_request = -1
		return
	# Only as close as the Get-in button offers a vehicle (it then offers this one).
	var reach := minf(Carjack.REACH, Driving.ENTER_REACH - 0.2)
	var list := _traffic_list()
	var asked := _request
	_request = -1
	if asked != -1:
		# The one the player pressed for, not whoever is nearest by now.
		list = list.filter(func(e: Dictionary) -> bool: return int(e["id"]) == asked)
	var buses := not buses_allowed.is_valid() or bool(buses_allowed.call())
	if buses:
		# A bus only from its driver's side (the kerb side's front door is the passengers' BOARD).
		list = list.filter(func(e: Dictionary) -> bool: return String(e["kind"]) != "bus" or Carjacking.on_driver_side(feet, e))
	var pick := Carjack.pick(feet.x, feet.y, list, reach, Carjack.MAX_TAKE_SPEED, buses)
	if pick.is_empty():
		if asked != -1:
			# Gone, out of reach or too fast by now: never a silent press.
			driving.toast.emit(Tr.t("toast.too_far_take"))
		return
	var id := int(pick["id"])
	var stopped := absf(float(pick["speed"])) < Carjack.MAX_SPEED
	if stopped or id == asked:
		_swap(id)
		if id == asked:
			driving.enter(vehicle)
	else:
		_offered = pick


## One driver's pulled-out clip retargeted at a time, off screen (`WARM_*`).
func _warm_step(dt: float) -> void:
	if _warm_view != null:
		_warm_t += dt
		if not is_instance_valid(_warm_view):
			_warm_view = null
		elif _warm_view.has_move(PullOut.clip_name(1)) or _warm_t > WARM_GIVE_UP:
			_warm_view.queue_free()
			_warm_view = null
			_warm_wait = WARM_GAP
		return
	if _warm_queue.is_empty() or vehicle != null or _reaction_phase != &"" or life.pool == null:
		return
	_warm_wait -= dt
	if _warm_wait > 0.0:
		return
	var id := _warm_queue[0]
	_warm_queue.remove_at(0)
	_warm_view = life.pool.make_view(id)
	if _warm_view == null:
		_warm_wait = WARM_GAP
		return
	_warm_view.visible = false
	life.pool.add_child(_warm_view)
	_warm_t = 0.0
	_warm_view.load_moves()


## How many traffic drivers still wait for their pulled-out clip (tests).
func warm_left() -> int:
	return _warm_queue.size() + (1 if _warm_view != null else 0)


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


func _swap(id: int) -> void:
	if id <= PoliceWiring.POLICE_ID_BASE:
		_swap_police(id)
		return
	_is_police = false
	var traffic := life.population.traffic
	var a := traffic.agents[id]
	var view := life.views[id]
	traffic.hold(a)
	life.taken[id] = true
	view.set_shown(false)
	var v := Vehicle.new()
	v.variant = view.variant
	# Always the very car that was driving (G-1964): until then a car without a door leaf turned into
	# another model as it stopped, which the owner saw as cars changing by themselves.
	var seat := view.driver_seat
	v.type = v.variant.type
	v.id = StringName("taken_%d_%d" % [id, stats["swapped"]])
	v.name = String(v.id)
	v.setup(v.type.spec)
	v.model = VehicleModel.build(v.type, v.variant)
	last_seat = seat
	v.add_child(v.model)
	v.add_to_group(Vehicle.GROUP)
	v.add_to_group(WorldOrigin.GROUP)
	v.set_meta(&"driver_aboard", true)
	# Its dents and smoke come with it (G-990).
	v.adopt_body(view.body)
	view.repair()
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
		_driver.transform = Transform3D(Basis.IDENTITY, seat - Vector3(0, CityLife.SEAT_HIP, 0))
		_driver.play(&"sit")
		_driver.set_seat(life.driver_seat(v.type))
		_driver.advance(0.016, 0.0, true)
		_driver.visible = true
		# The pulled-out clip retargets on a worker while the player walks up (G-1460).
		_driver.load_moves()
	stats["swapped"] = int(stats["swapped"]) + 1


func _swap_police(id: int) -> void:
	if not police_take.is_valid():
		return
	var info := police_take.call(PoliceWiring.POLICE_ID_BASE - id) as Dictionary
	if info.is_empty():
		return
	var v := Vehicle.new()
	var variant := info.get("variant") as VehicleCatalog.VariantInfo
	if variant == null:
		variant = VehicleCatalog.variant(&"police")
	v.variant = variant
	v.type = v.variant.type
	v.id = StringName("taken_police_%d_%d" % [PoliceWiring.POLICE_ID_BASE - id, stats["swapped"]])
	v.name = String(v.id)
	v.setup(v.type.spec)
	v.model = VehicleModel.build(v.type, v.variant)
	var seat := _seat_of(v.variant) + v.model.position
	last_seat = seat
	v.add_child(v.model)
	v.add_to_group(Vehicle.GROUP)
	v.add_to_group(WorldOrigin.GROUP)
	var had_crew := bool(info.get("had_crew", false))
	if had_crew:
		v.set_meta(&"driver_aboard", true)
	var body_state := VehicleHealth.new()
	body_state.health = float(info.get("body_health", VehicleHealth.MAX))
	v.adopt_body(body_state)
	v.park()
	var at := info["at"] as Vector2
	v.place(WorldOrigin.to_scene(at, float(info.get("y", 0.0))), float(info.get("heading", 0.0)))
	life.world.add_child(v)
	vehicle = v
	agent_id = id
	_pulled = false
	_is_bus = false
	_is_police = true
	_driver = life.pool.make_view("police-constable") if had_crew and life.pool != null else null
	if _driver != null:
		v.add_child(_driver)
		_driver.transform = Transform3D(Basis.IDENTITY, seat - Vector3(0, CityLife.SEAT_HIP, 0))
		_driver.play(&"sit")
		_driver.set_seat(life.driver_seat(v.type))
		_driver.advance(0.016, 0.0, true)
		_driver.visible = true
		_driver.load_moves()
	stats["swapped"] = int(stats["swapped"]) + 1


## A taken bus's destination board (G-615, G-860): the swap only changes who drives, so the sign
## keeps whatever the AI bus was showing (a route bus's own destination, copied as-is); a bus with
## no sign up (not on a route, or between routes) shows OUT OF SERVICE instead, so the player's bus
## is never the one on the street with a blank board.
func _apply_taken_bus_sign(v: Vehicle, view: TrafficVehicleView) -> void:
	if view.route_sign != null and view.route_sign.visible:
		v.set_route_sign_raw(view.route_sign.ref_text(), view.route_sign.first_page(), _font)
		if view.route_sign.pages().size() > 1:
			v.route_sign.set_pages(view.route_sign.pages(), UiPrefs.shared().reduces_motion())
	else:
		v.set_route_sign("–", Tr.raw("transit.out_of_service", "en"), Tr.raw("transit.out_of_service", "ta"), _font)


## The driver's hip point of `look`'s model, in the model's frame (ground at 0).
func _seat_of(look: VehicleCatalog.VariantInfo) -> Vector3:
	var m := VehicleCatalog.manifest_for(look.type)
	if m != null:
		for st: Dictionary in m.data.get("seats", []):
			if String(st.get("role", "")) == "driver":
				var hip: Array = st.get("hip", [0, 0.6, 0])
				return Vector3(float(hip[0]), float(hip[1]), float(hip[2]))
	return look.type.driver


## The player walked away: the traffic vehicle is back where the drivable one stands.
func _undo() -> void:
	if driving.rider != null:
		driving.rider.pose_grip(Vector3(NAN, 0, 0), Vector3(NAN, 0, 0), 0.0)
	# Walked away mid-duel: the duel ends with it, and the buttons get their own names back.
	_fight = null
	if controls != null and controls.in_duel():
		controls.set_carjack_fight(false)
	if _fight_player != null:
		_fight_player.set_blocking(false)
		_fight_player = null
	if _is_police:
		if vehicle.has_meta(&"driver_aboard"):
			vehicle.remove_meta(&"driver_aboard")
		if _driver != null:
			_driver.queue_free()
		_driver = null
		stolen.append(vehicle)
		vehicle = null
		agent_id = -1
		_is_police = false
		stats["undone"] = int(stats["undone"]) + 1
		return
	var traffic := life.population.traffic
	var a := traffic.agents[agent_id]
	var at := WorldOrigin.to_world(vehicle.global_position)
	traffic.move_agent(a, at, vehicle.yaw())
	traffic.let_go(a)
	# The dents and smoke it was stopped with go back with it: without this a battered car turned
	# clean the moment the player walked away from it.
	var view := life.views[agent_id]
	if vehicle.damage > 0.0:
		view.adopt_body(vehicle.body, a.generation)
	life.taken.erase(agent_id)
	vehicle.queue_free()
	vehicle = null
	_driver = null
	agent_id = -1
	stats["undone"] = int(stats["undone"]) + 1


func _on_boarding(v: Vehicle, event: StringName) -> void:
	if v != vehicle:
		return
	if event == &"grab":
		_begin_pull()
		return
	if event != &"pulled":
		return
	_pulled = true
	v.remove_meta(&"driver_aboard")
	# The crime is the grab itself: reported at the yank, whatever the driver does next (owner,
	# 29 Nov 2026: the police who see it raise a star at once).
	var at := WorldOrigin.to_world(v.global_position)
	var look := v.variant.id if _is_police else life.views[agent_id].variant.id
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
		_reaction = Carjack.REACTION_RUN
	elif _forced_reaction != &"":
		_reaction = _forced_reaction
	else:
		_reaction = Carjack.reaction_roll(_rng.randf())
	_pleads = _reaction == Carjack.REACTION_RUN and not _is_bus and (Carjack.pleads(_rng.randf()) if forced_pleads < 0 else forced_pleads == 1)
	if _react_vehicle != v:
		_got_in = false
	_react_vehicle = v
	if _reaction_phase == &"pull":
		# On the clip and out of the door now: he lands behind the player. A driver who will fight
		# holds the climb-in until the duel is decided; anyone else lets the player get in.
		pull_log.append(&"pulled")
		if _reaction == Carjack.REACTION_FIGHT and driving.boarding != null:
			driving.boarding.paused = true
		return
	if driving.boarding != null:
		driving.boarding.paused = true
	_begin_out()


## --- Never stuck (the owner's play test of 17 Dec 2026, G-2610) ---------------------------------
## The beats in which the player still stands at the door, held by the driver (the climb-in waits).
const AT_THE_DOOR: Array[StringName] = [&"wait_clip", &"pull", &"down", &"rising", &"out", &"fight"]
## A driver who fights back gives up after this long (game seconds): out of breath, he backs off and
## runs. The duel itself decides most fights well within it (`CarjackFight`).
const DUEL_LIMIT := 20.0
## A player who presses nothing in the duel (no PUNCH, KICK, DODGE or BLOCK) for this long gives it up
## (game seconds): the driver keeps his vehicle and the player is on foot (owner 19 Dec 2026: "the
## driver NPC is hitting, I'm not even doing any response, the entire game is hung").
const DUEL_IDLE_LIMIT := 6.0
var _duel_idle := 0.0
## The watchdog: no carjack holds the player's boarding longer than this (game seconds), whatever
## goes wrong; past it the driver runs off and the climb-in goes on.
const HOLD_LIMIT := 30.0
var _held := 0.0
## The player sat in the vehicle the driver was pulled from (getting out again later is no break-off).
var _got_in := false
## For tests and the log: how often the watchdog or the break-off had to let the player go.
var rescues: Dictionary = {"broken_off": 0, "duel_limit": 0, "watchdog": 0, "driver_gone": 0, "walked_away": 0, "duel_idle": 0}
## Off only for the before/after measurement in `test_carjack_never_stuck` (the break-off, the duel's
## limit and the watchdog as they were before 18 Dec 2026). Always on in the game.
static var guards := true
## () -> bool: the player pushes the move stick (or the keys, or the pad) now; invalid: never (a test
## or no controls wired yet).
var wants_to_walk: Callable = Callable()
## (text: String) -> void: a hint that stays up a few seconds (the game's HUD); invalid: the
## driving toast, which is short.
var show_hint: Callable = Callable()
## Game seconds the player keeps pushing before the carjack lets them walk away (a brush of the stick
## is not enough).
const WALK_AWAY_AFTER := 0.35
var _walk_for := 0.0
## A push counts only once the stick was let go while held at the door: a player still holding the
## stick from the walk up to the car does not walk straight away again.
var _walk_armed := false


## True when there is no pulled driver (any more). A figure freed from outside (a scene change, a
## cleanup) is dropped here, so no beat ever touches a freed node.
func _driver_gone() -> bool:
	if _driver != null and not is_instance_valid(_driver):
		_driver = null
	return _driver == null


## The carjack was broken off from outside while the driver still held the player at the door (a
## knock-out, an arrest, a teleport or NEW GAME cancelled the boarding): the duel ends, the buttons
## get their names back, the driver runs off from where he is, and a vehicle he was already pulled
## out of stays where it stands, empty (forgotten once far, as any taken vehicle).
func _watch(dt: float) -> void:
	if not guards:
		return
	var v := _react_vehicle if _react_vehicle != null and is_instance_valid(_react_vehicle) else null
	if v != null and driving.vehicle == v:
		_got_in = true
	if _reaction_phase in AT_THE_DOOR and not _got_in and (v == null or (driving.boarding_vehicle != v and driving.vehicle != v)):
		rescues["broken_off"] = int(rescues["broken_off"]) + 1
		_break_off()
		_held = 0.0
		return
	var b := driving.boarding
	if b == null or not b.paused or (driving.boarding_vehicle != vehicle and driving.boarding_vehicle != v):
		_held = 0.0
		return
	_held += dt
	if _held < HOLD_LIMIT:
		return
	push_warning("Carjacking: the boarding was held %.0f s at %s; the driver gives up" % [_held, _reaction_phase])
	rescues["watchdog"] = int(rescues["watchdog"]) + 1
	_held = 0.0
	if _fight != null:
		_end_fight("player")
	else:
		_finish_reaction()
	if driving.boarding != null:
		driving.boarding.paused = false


## Never stuck at the door (the owner's play test of 17 Dec 2026: "the NPC is hitting someone, the
## entire thing is stuck"): while the driver holds the player at the open door (pulled out, lying,
## getting up, hands up or the duel), pushing the stick walks away. The carjack is given up as if the
## duel were lost: the driver keeps his car and drives on, and the player is on foot at once.
func _walk_away_step(dt: float) -> void:
	var b := driving.boarding
	var held := guards and b != null and b.paused and _reaction_phase in AT_THE_DOOR and not _got_in
	var pushing := held and wants_to_walk.is_valid() and bool(wants_to_walk.call())
	if not held:
		_walk_armed = false
		_walk_for = 0.0
		return
	if not pushing:
		_walk_armed = true
		_walk_for = 0.0
		return
	if not _walk_armed:
		return
	_walk_for += dt
	if _walk_for < WALK_AWAY_AFTER:
		return
	_walk_for = 0.0
	_walk_armed = false
	rescues["walked_away"] = int(rescues["walked_away"]) + 1
	pull_log.append(StringName("walked_away_" + String(_reaction_phase)))
	_abandon(Tr.t("toast.carjack_walked_away"))


func _break_off() -> void:
	var phase := _reaction_phase
	_reaction_phase = &""
	_fight = null
	if controls != null and controls.in_duel():
		controls.set_carjack_fight(false)
	if _fight_player != null:
		_fight_player.set_blocking(false)
		_fight_player.combat_interrupt()
		_fight_player = null
	if driving.rider != null:
		driving.rider.pose_grip(Vector3(NAN, 0, 0), Vector3(NAN, 0, 0), 0.0)
	var out_of_seat := not _driver_gone() and vehicle != null and _driver.get_parent() != vehicle
	if not _driver_gone() and (vehicle == null or _driver.get_parent() != vehicle):
		_driver.set_blocking(false)
		_driver.cancel_strike()
		_driver.rotation.x = 0.0
		_driver.play(&"idle")
		_driver.advance(0.0, 0.0, true)
		_fleeing.append([_driver, FLEE_SECONDS, -_driver.global_basis.z, false])
		_driver = null
	# Out of the seat (or reported pulled): the vehicle is left empty. Still at the wheel (the grab
	# waited for his clip): it stays as it is, for the walk-away check to give back to the traffic.
	if vehicle != null and (_pulled or out_of_seat):
		_release_taken()
	pull_log.append(StringName("broken_off_" + String(phase)))


## The taken vehicle stops being the carjacking's: its traffic agent goes back to the pool out of
## sight, and the vehicle is left where it stands among the stolen ones (forgotten once far).
func _release_taken() -> void:
	if not _is_police and agent_id >= 0:
		var traffic := life.population.traffic
		if agent_id < traffic.agents.size():
			traffic.let_go(traffic.agents[agent_id], true, life.focus_world())
		life.taken.erase(agent_id)
	if vehicle.has_meta(&"driver_aboard"):
		vehicle.remove_meta(&"driver_aboard")
	stolen.append(vehicle)
	vehicle = null
	agent_id = -1
	_is_police = false
	_pulled = false


## The pulled driver's beats: on the clip (`pull`), lying (`down`), getting up (`rising`), hands up
## (`out`), then the fight, the chase or the flee.
func _step_reaction(dt: float) -> void:
	if _reaction_phase == &"wait_clip":
		_step_wait_clip(dt)
	elif _reaction_phase == &"pull":
		_step_pull(dt)
	elif _reaction_phase == &"down":
		_step_down(dt)
	elif _reaction_phase == &"rising":
		_step_rising(dt)
	elif _reaction_phase == &"out":
		_step_out(dt)
	elif _reaction_phase == &"fight":
		_step_fight(dt)
	elif _reaction_phase == &"chase":
		_step_chase(dt)


## The fight went the player's way but he lost his nerve (not used today: kept for symmetry with
## the old struggle model and tests that still call it directly); undoes the swap as if the player
## had walked away.
func _abandon(toast: String = "") -> void:
	_reaction_phase = &""
	if _fight != null:
		_fight = null
	if controls != null and controls.in_duel():
		controls.set_carjack_fight(false)
	if _driver != null and _driver.get_parent() != vehicle:
		_driver.queue_free()
	_driver = null
	if _fight_player != null:
		_fight_player.set_blocking(false)
		_fight_player.combat_interrupt()
		_fight_player = null
	driving.cancel_boarding()
	driving.toast.emit(toast if toast != "" else Tr.t("toast.carjack_resisted"))
	if vehicle != null:
		_undo()


## Pulled out of the door the player opened, towards the player, set down a little behind them:
## he steps out on his own feet, hands up for a moment (G-55x, the owner's "real style": no fall),
## then runs, fights or chases depending on `_reaction`.
func _begin_out() -> void:
	_reaction_phase = &"out"
	_reaction_time = 0.0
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
	_driver.play(&"idle")
	_driver.advance(0.0, 0.0, true)
	# The fight's Mixamo clips (guard, block, dodges, punches, kicks) retarget on a worker during the
	# hands-up beat, so a driver who fights back fights with them from his first move.
	_driver.load_actions()


## --- The pull on the clip (G-1460) ------------------------------------------------------------

## The player's hands reach the driver: he is dragged out on his clip (`PullOut`), or, while it is
## still retargeting, the grab waits up to PULL_WAIT.
func _begin_pull() -> void:
	if _driver == null or vehicle == null or driving.boarding == null:
		return
	pull_log.clear()
	pull_log.append(&"grab")
	_react_vehicle = vehicle
	_got_in = false
	_pull_side = _side_of_player(vehicle)
	var pair := PullOut.pair_name(_pull_side, _is_bus, vehicle.type.leans)
	_pair = PullOut.layout(pair)
	_pull_clip = pair if not _pair.is_empty() else PullOut.clip_name(_pull_side)
	_driver.load_moves()
	if _driver.has_move(_pull_clip):
		_start_pull_clip()
		return
	# Not ready: the hands stay on him (the pull pose) a moment longer.
	_reaction_phase = &"wait_clip"
	_pull_waited = 0.0
	driving.boarding.paused = true


func _step_wait_clip(dt: float) -> void:
	_pull_waited += dt
	if _driver != null and _driver.get_parent() == vehicle:
		_driver.advance(dt, 0.0, true)
	if _driver != null and _driver.has_move(_pull_clip):
		_start_pull_clip()
		if driving.boarding != null:
			driving.boarding.paused = false
		return
	if _pull_waited >= PULL_WAIT or _driver == null:
		# The old beat: the pull runs out on its timer and he is set down beside the door.
		pull_log.append(&"no_clip")
		_reaction_phase = &""
		if driving.boarding != null:
			driving.boarding.paused = false


## +1 when the player stands on the vehicle's right (scene), else -1: he is pulled out towards the
## player (the driver's door of a car, either side of an auto or a two-wheeler).
func _side_of_player(v: Vehicle) -> int:
	var right := v.global_basis.x
	var toward := driving.rider.position() - v.global_position
	return 1 if right.dot(toward) >= 0.0 else -1


func _start_pull_clip() -> void:
	var v := vehicle
	_pull_astride = v.type.leans
	# The authored bike pair is astride from the start; the old car clip waited for the lift.
	_pull_from = PullOut.START if not _pair.is_empty() else PullOut.start_for(_pull_astride)
	_pull_t = _pull_from
	_pull_landed = false
	_driver.cancel_strike()
	_driver.reparent(life.pool)
	var r := _driver.poser
	_pull_hip_height = r.hip_height if r.hip_height > 0.3 else 0.95
	_pull_seat_hips = (r.at(PoseRig.UPLEG[0]) + r.at(PoseRig.UPLEG[1])) * 0.5
	var ground_world := v.global_position.y + v.model.position.y
	_pull_ground = (_driver.global_transform.affine_inverse() * Vector3(_driver.global_position.x, ground_world, _driver.global_position.z)).y
	# Something solid where he would land (a wall, a parked car): a shorter throw.
	_pull_door = _bus_door(v)
	_pull_fit = _side_fit(v)
	_pull_ahead = stand_ahead(v.variant.id) if not _pair.is_empty() else 0.0
	if _is_bus and not _pair.is_empty():
		# The authored bus pair sits him at its own step height by the door (1.1 m, the game's cab
		# 1.6 m): he comes down to it as he is hauled to the door, handed back to the clip as he is lifted.
		_pull_door.y = _pull_ground + PullOut.path_at(_pair["hips"] as Array, _pull_from).z * _pull_hip_height - _pull_seat_hips.y
	_doorway = Doorway.of(v, _driver, r, _pull_side)
	var land := _pull_door + _clip_hips(PullOut.END, 1.0)
	var from := _driver.global_transform * (_pull_seat_hips + Vector3(0.0, 0.25, 0.0))
	var to := _driver.global_transform * Vector3(land.x, _pull_seat_hips.y + 0.25, land.z)
	var needed := Vector2(to.x - from.x, to.z - from.z).length()
	_pull_reach = PullOut.room_scale(_clear_along(from, to, v), needed)
	_pull_aim = _landing_shift(v, from)
	driving.pull_pose = _pose_carjacker
	var toward := driving.rider.position() - v.global_position
	var dir := v.global_basis.x * float(_pull_side)
	last_pull_side = Vector2(dir.x, dir.z).normalized().dot(Vector2(toward.x, toward.z).normalized())
	_reaction_phase = &"pull"
	_reaction_time = 0.0
	pull_log.append(&"clip")
	# The pull lasts until the player has thrown him down and let go (the brief of 8 Dec: drag him out,
	# put him down, then get in); the crime and his reaction come then.
	driving.boarding.set_duration(&"pull", PullOut.seconds(_pull_from, PullOut.THROW_AT + PullOut.GRIP_OUT))
	_voice("shout")
	_pose_pull(0.0)


## Where a thrown driver lands, in the vehicle's frame: beside the door he came out of, LAND_OUT
## metres out from the body's side (clear of the wheels and of anything driving off) and LAND_BACK
## behind the middle of the door (the player stands in front of the opening). The recording threw
## him 1.6 m back along the car, against the rear wheel (owner's review of 12 Dec).
const LAND_OUT := 1.25
const LAND_BACK := 0.6
## The throw bends towards that spot from this clip second: the throw (the hands are on him until then).
const AIM_FROM := PullOut.THROW_AT
var _pull_aim := Vector3.ZERO


## The driver's hips on his clip's path at clip time `t` (his seated frame), the travel scaled by `reach`.
func _clip_hips(t: float, reach: float) -> Vector3:
	if not _pair.is_empty():
		var out := Vector3(float(_pull_side) * _pull_fit * smoothstep(PullOut.LIFT.x, PullOut.LIFT.y, t), 0.0, 0.0)
		return PullOut.hips_on(_pair["hips"] as Array, t, _pull_seat_hips, _pull_ground, _pull_hip_height, reach, _pull_from) + out
	return PullOut.hips_at(t, _pull_seat_hips, _pull_ground, _pull_hip_height, _pull_side, reach, _pull_from)


## The carjacker on his half of the pair while the boarding's pull lasts (`Driving.pull_pose`): his
## root where it was authored beside the door (a bus's at the foot of its steps), facing as authored,
## his clip at the driver's clip time. False when there is no pair or he cannot play it (the timed
## pose then).
func _pose_carjacker() -> bool:
	if _pair.is_empty() or _driver == null or vehicle == null or not (_reaction_phase in [&"pull"]):
		return false
	var clip := StringName(String(_pair["carjacker"]))
	if not driving.rider.has_board_clip(clip):
		return false
	var stand: Array = _pair["stand"]
	var h := float(_pair["hip_height"])
	var base := _pull_seat_hips + _pull_door
	var root := Vector3(base.x + float(stand[0]) * h + float(_pull_side) * _pull_fit, _pull_ground + float(stand[1]) * h, base.z + float(stand[2]) * h - _pull_ahead)
	driving.rider.pose_pull(false)
	driving.rider.set_walk_pace(0.0)
	driving.rider.place(_driver.global_transform * root, vehicle.yaw() + deg_to_rad(float(_pair["yaw"])))
	driving.rider.pose_board_clip(clip, _pull_t, 0.0)
	return true


## Per-vehicle stand fit (owner review of 12 Dec): the pair was authored with the car's side CLIP_SIDE
## metres out from the seated hips; a vehicle listed in FIT_PATH has the carjacker and the driver's way
## out moved out by its own gap less that (a wider car), where that was measured to clip less. Tests
## and the matrix tool force it on or off with `fit_override` (1 all, 0 none, -1 the file).
const FIT_PATH := "res://src/vehicles/data/pull_fit.json"
const CLIP_SIDE := 0.42
static var fit_override := -1
static var _fit_on: Dictionary = {}
var _pull_fit := 0.0


static func fits(id: StringName) -> bool:
	if fit_override >= 0:
		return fit_override == 1
	if _fit_on.is_empty():
		var f := FileAccess.open(FIT_PATH, FileAccess.READ)
		var parsed: Variant = JSON.parse_string(f.get_as_text()) if f != null else null
		_fit_on = (parsed as Dictionary).get("fit", {"": false}) if parsed is Dictionary else {"": false}
	return bool(_fit_on.get(String(id), false))


## How far the carjacker stands towards this vehicle's front from where the pair was authored
## (metres, + forwards; 0 when unlisted). 13 Dec 2026: the pair's stand suits no one door: on a
## four-door his rear arm went through the B-pillar and the closed rear door, on a long coupe door his
## front shoulder through the open leaf. Per vehicle from `stand_ahead` in FIT_PATH, chosen by measured
## clipping (tools/blender/pull_game_replay.py, then the theft matrix). His grip keeps his hands on the
## driver wherever he stands.
static var _ahead: Dictionary = {}
var _pull_ahead := 0.0


static func stand_ahead(id: StringName) -> float:
	if _ahead.is_empty():
		var f := FileAccess.open(FIT_PATH, FileAccess.READ)
		var parsed: Variant = JSON.parse_string(f.get_as_text()) if f != null else null
		_ahead = (parsed as Dictionary).get("stand_ahead", {"": 0.0}) if parsed is Dictionary else {"": 0.0}
		if _ahead.is_empty():
			_ahead = {"": 0.0}
	return float(_ahead.get(String(id), 0.0))


## The outward shift for this vehicle (metres; 0 for buses, two-wheelers and unlisted vehicles).
func _side_fit(v: Vehicle) -> float:
	if _pair.is_empty() or _is_bus or v.type.leans or not fits(v.variant.id):
		return 0.0
	var seat := v.global_transform.affine_inverse() * (_driver.global_transform * _pull_seat_hips)
	return maxf(0.0, v.type.spec.half_extents.x - absf(seat.x) - CLIP_SIDE)


## The shift (seated frame, x and z only) that moves the clip's landing to the spot beside the door;
## short of a wall or another vehicle in the way.
func _landing_shift(v: Vehicle, from: Vector3) -> Vector3:
	var natural := _pull_door + _clip_hips(PullOut.END, _pull_reach)
	var h := v.type.spec.half_extents
	var spot := Vector3(float(_pull_side) * (h.x + LAND_OUT), 0.0, v.type.entry.point.y + LAND_BACK)
	var world := v.global_transform * spot
	world.y = from.y
	var clear := _clear_along(from, world, v)
	if clear >= 0.0:
		world = from + (world - from).normalized() * maxf(0.3, clear - 0.35)
	var want := _driver.global_transform.affine_inverse() * world
	return Vector3(want.x - natural.x, 0.0, want.z - natural.z)


## Distance from `from` to the first solid (world or a vehicle other than `skip`) on the way to
## `to`, or -1 when clear.
func _clear_along(from: Vector3, to: Vector3, skip: Vehicle) -> float:
	if life == null or not life.is_inside_tree():
		return -1.0
	var q := PhysicsRayQueryParameters3D.create(from, to, PhysicsLayers.WORLD | PhysicsLayers.VEHICLES)
	q.exclude = [skip.get_rid()]
	var hit := life.get_world_3d().direct_space_state.intersect_ray(q)
	return -1.0 if hit.is_empty() else from.distance_to(hit["position"] as Vector3)


func _pose_pull(dt: float) -> void:
	var hips := _clip_hips(_pull_t, _pull_reach)
	# Out of the seat and thrown, nothing of him may go into the road (the clip's floor is flat, the
	# street's is not, and the throw is scaled to the room).
	var down := _pull_t >= PullOut.LIFT.y
	var door := Vector3(_pull_door.x, _pull_door.y * (1.0 - PullOut.lift(_pull_t)), _pull_door.z)
	hips += door * smoothstep(PullOut.START, BUS_AT_DOOR, _pull_t)
	hips += _pull_aim * smoothstep(AIM_FROM, PullOut.LANDED_AT, _pull_t)
	if _doorway != null:
		hips = _doorway.keep(hips, _pull_t)
	_driver.pose_move_at(_pull_clip, _pull_t, hips, _pull_ground, down, dt, PullOut.BLEND_IN if _pull_astride else 0.12)
	# The authored pair carries its own limbs (made in Blender, not posed here); the old clip is tucked.
	if _pair.is_empty() and _doorway != null and _pull_t < PullOut.LANDED_AT and _driver.poser != null:
		_doorway.tuck(_driver.poser, hips, _pull_t)
	_grip_driver()


## A bus driver sits across the cab from the only door (2 m and more from the player's hands): while
## he struggles he is hauled along the floor to the top of the steps, and from there thrown out as any
## driver is. Zero for everything else. In his seated frame.
const Doorway := preload("res://src/app/city_life/pull_doorway.gd")
var _doorway: Doorway = null
const BUS_AT_DOOR := 1.95
const BUS_SILL := 0.45
var _pull_door := Vector3.ZERO


func _bus_door(v: Vehicle) -> Vector3:
	if not _is_bus:
		return Vector3.ZERO
	var e := v.type.entry
	var side := float(_pull_side)
	var seat := v.global_transform.affine_inverse() * (_driver.global_transform * _pull_seat_hips)
	return Vector3(side * (v.type.spec.half_extents.x - BUS_SILL) - seat.x, 0.0, e.point.y - seat.z)


## How far the player's hands are on the pulled driver, 0..1 (tests and the pose checks).
var grip_weight := 0.0


## The player's hands on the driver (the brief of 8 Dec: "grabs the driver by the hand/arm"): the
## right hand on his near wrist, the left on his near upper arm, from the grab until the throw.
func _grip_driver() -> void:
	if driving.rider == null:
		return
	# Across a bus's cab the hands close on him only as he comes within reach, at the door.
	var w := PullOut.grip(_pull_t) if not _is_bus else smoothstep(1.7, BUS_AT_DOOR, _pull_t) * (1.0 - smoothstep(PullOut.THROW_AT, PullOut.THROW_AT + PullOut.GRIP_OUT, _pull_t))
	grip_weight = w if _driver != null else 0.0
	if _driver == null or _driver.poser == null or w <= 0.0:
		driving.rider.pose_grip(Vector3(NAN, 0, 0), Vector3(NAN, 0, 0), 0.0)
		return
	var r := _driver.poser
	var near := 1 if _pull_side >= 0 else 0
	var upper := _driver.to_global(r.at(PoseRig.ARM[near]).lerp(r.at(PoseRig.FOREARM[near]), 0.6))
	if _pair.is_empty():
		var wrist := _driver.to_global(r.at(PoseRig.HAND[near]))
		driving.rider.pose_grip(upper, wrist, w)
		return
	# The authored pair holds his collar and his near upper arm: each to the palm the clip put nearer.
	var collar := _driver.to_global(r.at(PoseRig.NECK).lerp(r.at(PoseRig.SHOULDER[near]), 0.5))
	var upper_held := _driver.to_global(r.at(PoseRig.ARM[near]).lerp(r.at(PoseRig.FOREARM[near]), 0.4))
	var palms := driving.rider.palms()
	if palms.size() == 2 and palms[0].distance_to(collar) + palms[1].distance_to(upper_held) > palms[0].distance_to(upper_held) + palms[1].distance_to(collar):
		driving.rider.pose_grip(upper_held, collar, w)
	else:
		driving.rider.pose_grip(collar, upper_held, w)


func _step_pull(dt: float) -> void:
	if _driver_gone():
		# Nobody left to pull (his figure was freed): the boarding goes on.
		rescues["driver_gone"] = int(rescues["driver_gone"]) + 1
		_finish_reaction()
		return
	_pull_t = minf(PullOut.END, _pull_t + dt * PullOut.RATE)
	_pose_pull(dt)
	if not _pull_landed and _pull_t >= PullOut.LANDED_AT:
		_pull_landed = true
		pull_log.append(&"landed")
		_voice("down")
	if _pull_t >= PullOut.STILL_AT:
		if _reaction == &"":
			# The boarding was held elsewhere before "pulled": roll now.
			_reaction = _forced_reaction if _forced_reaction != &"" else Carjack.reaction_roll(_rng.randf())
		_driver.lie_after_move(_pull_ground)
		_reaction_phase = &"down"
		_reaction_time = 0.0
		pull_log.append(&"down")


## Lying where he was thrown, a moment (`Carjack.lie_time`), then up.
func _step_down(dt: float) -> void:
	_reaction_time += dt
	if _driver_gone():
		rescues["driver_gone"] = int(rescues["driver_gone"]) + 1
		_finish_reaction()
		return
	_driver.advance(dt, 0.0, true)
	if _reaction_time >= Carjack.lie_time(_reaction):
		_driver.play_getup()
		_reaction_phase = &"rising"
		_reaction_time = 0.0
		pull_log.append(&"rising")
		# The fight's clips get ready while he gets up.
		_driver.load_actions()


func _step_rising(dt: float) -> void:
	_reaction_time += dt
	if _driver_gone():
		rescues["driver_gone"] = int(rescues["driver_gone"]) + 1
		_finish_reaction()
		return
	_driver.advance(dt, 0.0, true)
	if _driver.knockdown_state() != &"" and _reaction_time < 6.0:
		return
	pull_log.append(&"up")
	# On his feet facing the car's way: he turns to the player for anything but a plain run.
	var me := driving.rider.position()
	var to_player := me - _driver.global_position
	to_player.y = 0.0
	if to_player.length() > 0.01:
		_driver.global_rotation.y = atan2(-to_player.x, -to_player.z)
	match _reaction:
		Carjack.REACTION_FIGHT:
			_say("jack.say.my_car", "shout")
			_begin_fight()
		Carjack.REACTION_CHASE:
			_say("jack.say.thief", "shout")
			_begin_chase()
		_:
			if _pleads:
				_say("jack.say.take_it", "panic")
				_reaction_phase = &"out"
				_reaction_time = 0.0
				_out_time = Carjack.PLEAD_TIME
				pull_log.append(&"pleads")
			else:
				_say("jack.say.help", "panic")
				_finish_reaction()


## A cry in the driver's voice (`Sound.npc_react` kinds: "shout", "panic", "down", "pain").
func _voice(kind: String) -> void:
	if _driver == null:
		return
	var sound := get_node_or_null(^"/root/Sound") as SoundSystem
	if sound != null and sound.active:
		sound.npc_react(kind, _driver.global_position + Vector3.UP * 1.3, 1.0, agent_id if agent_id >= 0 else -1)


## The driver shouts: his voice and a caption over his head for CAPTION_TIME (the recorded voices are
## wordless; the words are the caption, English or Tamil as the language setting says).
func _say(key: String, kind: String) -> void:
	_voice(kind)
	if _driver == null:
		return
	if _caption != null and is_instance_valid(_caption):
		_caption.queue_free()
	_caption = Label3D.new()
	_caption.name = "Shout"
	_caption.text = Tr.t(key)
	_caption.font = _font
	_caption.font_size = 44
	_caption.outline_size = 12
	_caption.modulate = Color(1.0, 0.93, 0.75)
	_caption.outline_modulate = Color(0.05, 0.04, 0.03, 0.9)
	_caption.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_caption.fixed_size = true
	_caption.pixel_size = 0.0011
	_caption.no_depth_test = true
	_caption.position = Vector3(0.0, 2.15, 0.0)
	_driver.add_child(_caption)
	_caption_left = CAPTION_TIME
	pull_log.append(StringName(key))


func _caption_step(dt: float) -> void:
	if _caption == null:
		return
	_caption_left -= dt
	if not is_instance_valid(_caption):
		_caption = null
	elif _caption_left <= 0.0:
		_caption.queue_free()
		_caption = null


## Hands up for a moment, then branches on the reaction: runs off (`_finish_reaction`), starts the
## fight (`_begin_fight`) or starts the chase (`_begin_chase`).
func _step_out(dt: float) -> void:
	_reaction_time += dt
	if _driver != null:
		_driver.advance(dt, 0.0, true)
		if _driver.poser != null:
			PlacePoses.hands_up(_driver.poser, _reaction_time)
	if _reaction_time < _out_time:
		return
	_out_time = Carjack.OUT_CIVIL_TIME
	match _reaction:
		Carjack.REACTION_FIGHT:
			_begin_fight()
		Carjack.REACTION_CHASE:
			_begin_chase()
		_:
			_finish_reaction()


## He is out and up: the crime is reported, `carjacked` fires, walkers scare, a bus's passengers run,
## and he runs off away from the player; Boarding resumes to the climb-in.
func _finish_reaction() -> void:
	_reaction_phase = &""
	var v := _react_vehicle if _react_vehicle != null and is_instance_valid(_react_vehicle) else vehicle
	if _driver != null and v == null:
		# The car is gone (driven off and forgotten): he just runs off the way he faces.
		_fleeing.append([_driver, FLEE_SECONDS, -_driver.global_basis.z, false])
		_driver = null
	if _driver != null:
		var sound := get_node_or_null(^"/root/Sound") as SoundSystem
		if sound != null and sound.active and _caption_left <= 0.0:
			sound.npc_react("panic", _driver.global_position + Vector3.UP * 1.3)
		var away := _driver.global_position - v.global_position
		away.y = 0.0
		if away.length() < 0.01:
			away = Vector3(1.0, 0.0, 0.0)
		var back := Vector3(v.global_basis.z.x, 0.0, v.global_basis.z.z).normalized()
		_driver.play(&"idle")
		_driver.advance(0.0, 0.0, true)
		_fleeing.append([_driver, FLEE_SECONDS, (away.normalized() * 0.6 + back * 0.8).normalized(), false])
		_driver = null
	if driving.boarding != null:
		driving.boarding.paused = false


## --- REACTION_FIGHT: a real 1-on-1 duel (`CarjackFight`) beside the car -----------------------

func _begin_fight() -> void:
	if _driver_gone():
		# Nobody to fight (his figure is gone): the climb-in goes on.
		rescues["driver_gone"] = int(rescues["driver_gone"]) + 1
		_finish_reaction()
		return
	_reaction_phase = &"fight"
	_reaction_time = 0.0
	_duel_idle = 0.0
	_fight = CarjackFight.new(agent_id * 101 + int(stats["swapped"]))
	_fight.event.connect(_on_fight_event)
	_fight.move_started.connect(_on_fight_move_started)
	if controls != null:
		controls.set_carjack_fight(true)
	# Says the way out as well as the fight (the owner did not know there was one, 17 Dec 2026).
	if guards:
		if show_hint.is_valid():
			show_hint.call(Tr.t("toast.carjack_fight_hint"))
		else:
			driving.toast.emit(Tr.t("toast.carjack_fight_hint"))
	var link := driving.rider as PlayerRiderLink
	_fight_player = link.player.figure if link != null else null
	if _fight_player != null and _driver != null and link != null:
		# Face each other DUEL_GAP apart (both stand their ground through the duel, beside the car):
		# he steps up to the player, so every blow is drawn reaching the other's body.
		var me := link.player.global_position
		var to_driver := _driver.global_position - me
		to_driver.y = 0.0
		if to_driver.length() < 0.01:
			to_driver = -link.player.global_basis.z
		# Squared up where there is room (G-2610): never into the car, a bus beside it or a wall.
		var dir := _duel_way(me, to_driver.normalized())
		_driver.global_position = Vector3(me.x, _driver.global_position.y, me.z) + dir * DUEL_GAP
		_driver.global_rotation.y = atan2(-dir.x, -dir.z)
		var yaw := atan2(dir.x, dir.z)
		link.player.yaw = yaw
		link.player.figure.rotation.y = yaw - link.player.rotation.y
		# Both square up: the guard stance (the combat file's guard clip) between their blows.
		_fight_player.set_blocking(true)
	if _driver != null:
		_driver.set_blocking(true)


## The way from the player (`me`, scene) the driver squares up, nearest to `dir`: a body's width clear
## of every vehicle (the taken one too) and wall out to DUEL_GAP and a little beyond; `dir` when
## every way is shut.
func _duel_way(me: Vector3, dir: Vector3) -> Vector3:
	if life == null or not life.is_inside_tree():
		return dir
	var space := life.get_world_3d().direct_space_state
	var waist := me + Vector3(0, 0.9, 0)
	for turn: float in [0.0, 0.5, -0.5, 1.0, -1.0, 1.6, -1.6, 2.3, -2.3, PI]:
		var d := dir.rotated(Vector3.UP, turn)
		var side := Vector3(-d.z, 0.0, d.x) * 0.25
		var clear := true
		for off: Vector3 in [Vector3.ZERO, side, -side]:
			var q := PhysicsRayQueryParameters3D.create(waist + off, waist + off + d * (DUEL_GAP + 0.35), PhysicsLayers.WORLD | PhysicsLayers.VEHICLES)
			if not space.intersect_ray(q).is_empty():
				clear = false
				break
		if clear:
			return d
	return dir


func _step_fight(dt: float) -> void:
	if _fight == null:
		return
	if _driver_gone():
		rescues["driver_gone"] = int(rescues["driver_gone"]) + 1
		_end_fight("player")
		return
	_reaction_time += dt
	if guards and _reaction_time >= DUEL_LIMIT:
		# Out of breath, he backs off with his hands up and runs: the car is the player's.
		rescues["duel_limit"] = int(rescues["duel_limit"]) + 1
		pull_log.append(&"duel_limit")
		_end_fight("player")
		return
	var acted := false
	if consume_hit.is_valid() and bool(consume_hit.call()):
		_fight.player_punch()
		acted = true
	if consume_kick.is_valid() and bool(consume_kick.call()):
		_fight.player_kick()
		acted = true
	if consume_dodge.is_valid() and bool(consume_dodge.call()):
		acted = true
		if _fight.player_dodge() and _fight_player != null:
			_fight_player.play_dodge(1.0 if _rng.randi() % 2 == 0 else -1.0)
	var blocking := is_blocking.is_valid() and bool(is_blocking.call())
	_fight.player_block(blocking)
	_duel_idle = 0.0 if (acted or blocking) else _duel_idle + dt
	if guards and _duel_idle >= DUEL_IDLE_LIMIT:
		rescues["duel_idle"] = int(rescues["duel_idle"]) + 1
		pull_log.append(&"duel_idle")
		_duel_idle = 0.0
		_abandon(Tr.t("toast.carjack_gave_up"))
		return
	# Both keep their guard up between blows (a fighting stance, not a standing idle); a blow taken on
	# the guard plays the block clip (`_on_fight_event`).
	if _fight_player != null:
		_fight_player.set_blocking(true)
	if _driver != null:
		_driver.set_blocking(true)
	_fight.step(dt)
	if _driver != null:
		_driver.advance(dt, 0.0, true)
	if _fight.winner != "":
		_end_fight(_fight.winner)


## A blow landed (or was blocked): the one hit flinches; `CarjackFight` already applied the damage.
func _on_fight_event(kind: StringName, data: Dictionary) -> void:
	if kind == &"dodged":
		var dodger: CombatFigure = _driver if String(data.get("by", "")) == "driver" else _fight_player
		if dodger != null and dodger == _driver:
			_driver.play_dodge(1.0 if _rng.randi() % 2 == 0 else -1.0)
		return
	if kind != &"hit" and kind != &"blocked":
		return
	var who := String(data.get("by", ""))
	var victim: CombatFigure = _driver if who == "player" else _fight_player
	var attacker: Node3D = _fight_player if who == "player" else _driver
	if victim == null or attacker == null:
		return
	var heavy := bool(data.get("heavy", false))
	if kind == &"blocked":
		victim.play_block_parry()
	else:
		victim.play_flinch(attacker.global_position, 1.6 if heavy else 1.1)
	if hit_fx.is_valid():
		var a := attacker.global_position
		var v := victim.global_position
		var toward := Vector3(a.x - v.x, 0.0, a.z - v.z).normalized()
		hit_fx.call(v + Vector3(0.0, 1.3, 0.0) + toward * 0.25, a, who == "player", heavy, kind == &"blocked")


## A move started its wind-up: play the matching pose on whoever threw it.
func _on_fight_move_started(who: String, move: StringName) -> void:
	var fig: CombatFigure = _fight_player if who == "player" else _driver
	if fig == null:
		return
	var key := String(move)
	var windup: float = CarjackFight.WINDUP[key]
	var recover: float = CarjackFight.TOTAL[key] - windup
	if key == "front_kick" or key == "low_kick":
		fig.play_kick(move, 1, windup, recover)
	elif key == "haymaker":
		# A slower, bigger swing drawn with the existing hook pose, just telegraphed longer.
		fig.play_strike(&"mix_hook" if fig.has_action(&"mix_hook") else &"hook", 1, windup, recover)
	else:
		# The combat file's cross and hook where the figure has them (as the street fight draws them).
		var shown: StringName = ActionClips.CLIP_FOR_MOVE.get(move, move)
		if not fig.has_action(shown):
			shown = move
		var side := 1 if shown in [&"cross", &"mix_cross", &"mix_hook"] else 0
		fig.play_strike(shown, side, windup, recover)


## The fight is decided: the player's win is the same beat as a civil run reaction (he is knocked
## down, gets up and flees; Boarding resumes to the climb-in) -- a dedicated "lying beside the car"
## beat is future work (the prototype's animation shortlist). Losing is the same as a struggle lost:
## the attempt is cancelled and the driver keeps his car.
func _end_fight(winner: String) -> void:
	_fight = null
	if controls != null:
		controls.set_carjack_fight(false)
	if _fight_player != null:
		_fight_player.set_blocking(false)
		_fight_player.combat_interrupt()
		_fight_player = null
	if _driver != null:
		_driver.set_blocking(false)
	if winner == "player":
		_finish_reaction()
	else:
		_abandon()


## --- REACTION_CHASE: runs after the car on foot for a few seconds ------------------------------

func _begin_chase() -> void:
	_reaction_phase = &"chase"
	_reaction_time = 0.0
	_chase_t = 0.0
	_chase_given_up = false
	# Unlike the fight, chasing does not hold up the climb-in: the player may drive off at once.
	if driving.boarding != null:
		driving.boarding.paused = false


func _step_chase(dt: float) -> void:
	var car := _react_vehicle if _react_vehicle != null and is_instance_valid(_react_vehicle) else vehicle
	if _driver == null or car == null or not is_instance_valid(car):
		if _driver != null:
			_fleeing.append([_driver, FLEE_SECONDS, -_driver.global_basis.z, false])
			_driver = null
		_reaction_phase = &""
		return
	_chase_t += dt
	var dp := _driver.global_position
	var cp := car.global_position
	if _chase_given_up:
		_reaction_time += dt
		_driver.advance(dt, 0.0, true)
		if _reaction_time >= 2.0:
			var away := dp - cp
			away.y = 0.0
			if away.length() < 0.01:
				away = Vector3(1.0, 0.0, 0.0)
			_fleeing.append([_driver, FLEE_SECONDS, away.normalized(), false])
			_driver = null
			_reaction_phase = &""
		return
	var to_car := cp - dp
	to_car.y = 0.0
	var dist := to_car.length()
	if _chase_t > CHASE_GIVE_UP:
		_chase_given_up = true
		_reaction_time = 0.0
		_driver.play(&"idle")
		_driver.advance(0.0, 0.0, true)
		return
	if dist < CHASE_CATCH_UP and absf(car.forward_speed()) < 2.5:
		# Caught up to a slow or stopped car: bangs at it rather than pushing inside it.
		_driver.global_rotation.y = atan2(-to_car.x, -to_car.z)
		if _driver.clip != &"idle":
			_driver.play(&"idle")
		_driver.advance(dt, 0.0, true)
		return
	var dir := to_car / maxf(dist, 0.01)
	_driver.global_position += dir * minf(dist, CHASE_SPEED * dt)
	# Runs at the car, facing it (G-1460: he faced away and stood in the idle before).
	_driver.global_rotation.y = atan2(-dir.x, -dir.z)
	if _driver.clip != &"run":
		_driver.play(&"run", CHASE_SPEED)
	_driver.advance(dt, 0.0, true)


## The bus's passengers get off by the front door (kerb side): adults of the cast, as many as
## `Carjack.bus_passengers` says for the hour. Most just walk away at an ordinary pace; at most
## `PANIC_COUNT` of them (picked by a stable spread, not always the same seats) scatter in a
## panic run, so a hijack reads as alarming without every single passenger fleeing (owner, 30 Nov
## 2026). Returns how many got off.
func _passengers_run(v: Vehicle) -> int:
	if life.cast == null or life.pool == null:
		return 0
	var hour := float(hour_of.call()) if hour_of.is_valid() else 12.0
	var n := Carjack.bus_passengers(hour, fposmod(float(agent_id) * 0.618034 + float(stats["swapped"]) * 0.37, 1.0))
	var door := Vector3(v.type.entry.point.x, 0.0, v.type.entry.point.y)
	var out_dir := v.global_basis.x * (-1.0 if door.x < 0.0 else 1.0)
	out_dir.y = 0.0
	out_dir = out_dir.normalized()
	var panic := mini(PANIC_COUNT, n)
	var made := 0
	for i in n:
		var who := life.cast.walker(57 + agent_id * 3 + i * 7)
		if who == "":
			continue
		var fig := life.pool.make_view(who)
		if fig == null:
			continue
		life.pool.add_child(fig)
		# One after another out of the door, spreading out as they go.
		var spread := (float(i) / maxf(1.0, float(n - 1)) - 0.5) * 1.6
		var dir := (out_dir + v.global_basis.z * spread).normalized()
		var feet := v.global_transform * (door + Vector3(-0.6 if door.x < 0.0 else 0.6, 0.0, 0.5 * float(i)))
		feet.y = v.global_position.y + v.model.position.y
		fig.global_transform = Transform3D(Basis(Vector3.UP, atan2(-dir.x, -dir.z)), feet)
		fig.play(&"idle")
		fig.advance(0.0, 0.0, true)
		# Every other seat first, so the ones who panic are not always the first out: the first
		# `panic` passengers in that order scatter, the rest just walk off.
		var order := i / 2 if i % 2 == 0 else n - 1 - i / 2
		var calm := order >= panic
		# Staggered starts: the first out moves first.
		_fleeing.append([fig, FLEE_SECONDS + 0.25 * float(i), dir, calm])
		made += 1
	return made


## Seated: the vehicle is the player's, the agent goes back into the pool elsewhere.
func _finish() -> void:
	if not _is_police and agent_id >= 0:
		var traffic := life.population.traffic
		var a := traffic.agents[agent_id]
		traffic.let_go(a, true, life.focus_world())
		life.taken.erase(agent_id)
	if vehicle.has_meta(&"driver_aboard"):
		vehicle.remove_meta(&"driver_aboard")
	stolen.append(vehicle)
	vehicle = null
	agent_id = -1
	_is_police = false
	stats["taken"] = int(stats["taken"]) + 1


func _run_away(dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	for i in range(_fleeing.size() - 1, -1, -1):
		var f: Array = _fleeing[i]
		# A runner can be freed from outside (culling, a scene change): drop him, never touch him.
		var raw: Variant = f[0]
		if not is_instance_valid(raw):
			_fleeing.remove_at(i)
			continue
		var view: PersonView = raw
		var left: float = f[1] - dt
		f[1] = left
		var dir: Vector3 = f[2]
		# A calm passenger (most of them) just walks off, never staggers or leans; a panicked one
		# (the pulled driver, or the few scattering passengers) runs, leaning through the stumble.
		var calm: bool = f[3] if f.size() > 3 else false
		var speed := CALM_WALK_SPEED if calm else FLEE_SPEED
		var clip: StringName = &"walk" if calm else &"run"
		var staggering := not calm and FLEE_SECONDS - left < STAGGER_SECONDS
		view.rotation.x = -0.4 if staggering else 0.0
		if not staggering and view.clip != clip:
			# Turns from the bus to the way he goes (he lands facing the door he came out of).
			view.global_rotation.y = atan2(-dir.x, -dir.z)
			view.play(clip, speed)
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
		view.global_position += dir * speed * (0.4 if staggering else 1.0) * dt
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
