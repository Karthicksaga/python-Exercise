class_name Tower
extends RefCounted
## The runway and air traffic controller of one airfield (airport contract Part C; decisions
## G-2201…G-2206). Pure logic: the wiring passes every aircraft near the field as `AtcAircraft`
## each frame (`update`), aircraft ask for things (`request`), and each reads its current
## instruction from `clearance_for(id)`; radio lines collect in `messages` (`take_messages`).
## No scene access, no signals, no randomness: the same inputs give the same radio.
##
## Rules (all numbers are game-design estimates, real procedure squeezed to game scale):
## - **Runway in use from the wind** (`set_wind`): the runway end with the most headwind; calm
##   keeps the current one; a change waits until nobody holds the runway (G-2202).
## - **One aircraft on the runway at a time** (`lock_id`): line-up, take-off, landing and crossing
##   clearances each take the runway's lock, and are only given when the runway is physically
##   empty; the lock is released when the aircraft is airborne and away, has vacated, or has crossed.
## - **Landing has priority**: a departure is cleared only when the next arrival is more than
##   `DEP_GAP` s out, and lines up only when that leaves time for the departure spacing too.
## - **Departure spacing** `DEP_SPACING` s between take-offs (the real two minutes, scaled).
## - **Arrival sequence**: arrivals queue in the order they call; each is given its number and a
##   delay so that `ARR_SPACING` s separate landings; number one is cleared to land inside
##   `CLEAR_LAND_ETA` s when the runway is free; anyone without a landing clearance at
##   `GO_AROUND_ETA` s is sent round, as is a cleared arrival when anything is on the runway.
## - **Taxi** along the taxi graph to the holding point, holding short of the runway; a route that
##   crosses the runway in use stops short of it until a crossing clearance; AI aircraft hold
##   position for traffic ahead (they always give way to the player).
## - **Incursions**: anything that rolls onto an occupied runway is warned at once (and again every
##   `REWARN` s); the aircraft using the runway is protected (go around, or stop the take-off below
##   `V_ABORT`); entering an empty runway without clearance gets a warning too.
## - **Handoff**: a departure that is airborne and away is told to leave the frequency; it is
##   &"gone" past `LEAVE_RADIUS` m.

const DEP_GAP := 70.0
const DEP_SPACING := 40.0
const ARR_SPACING := 80.0
const CLEAR_LAND_ETA := 50.0
const GO_AROUND_ETA := 15.0
## A go-around flies its circuit this long before it is sequenced again (s).
const RESEQUENCE_AFTER := 45.0
## Under this ground speed a landing aircraft is told to vacate (m/s).
const VACATE_SPEED := 22.0
## Above this ground speed a take-off is not stopped for an incursion (the real V1 rule).
const V_ABORT := 40.0
## Airborne this high above the field, a departure releases the runway (m).
const RELEASE_AGL := 50.0
## Counting as on the ground for runway occupancy (m above the field).
const GROUND_AGL := 4.0
const LEAVE_RADIUS := 6000.0
## Near enough to a waypoint to take the next, near enough to the end of a route to have arrived,
## and the stopping speed (m, m, m/s).
const WAYPOINT_REACH := 15.0
const ARRIVE_REACH := 30.0
const STOPPED := 3.0
## Taxi separation: an AI aircraft holds when another is this close ahead within the cone (m, deg).
const TAXI_SEP := 55.0
const TAXI_CONE := 40.0
const HOLD_CLEAR := 1.5
## How far before a runway a crossing route stops (m from the runway's edge margin) and the
## sampling step used to find the runway along a route (m).
const HOLD_BACK := 40.0
const SAMPLE := 5.0
const REWARN := 10.0
## A runway lock whose holder never used it is given back after this long (s).
const LOCK_TIMEOUT := 120.0
## Calm wind (m/s) and the headwind gain needed to change runway (m/s).
const CALM := 1.5
const RUNWAY_HYSTERESIS := 1.0
const MIN_ETA_SPEED := 30.0


class Flight:
	extends RefCounted
	var id: StringName = &""
	var seen: bool = false
	## &"none", &"dep", &"arr".
	var flow: StringName = &"none"
	## &"idle", &"taxi_out", &"cross_wait", &"crossing", &"holding", &"lined_up", &"takeoff",
	## &"departed", &"gone", &"queued", &"cleared", &"go_around", &"rollout", &"vacating",
	## &"taxi_in", &"parked".
	var state: StringName = &"idle"
	var clearance: Dictionary = {}
	var route: Array[Vector2] = []
	var route_i: int = 0
	var after_hold: Array[Vector2] = []
	## What the current taxi route ends in: &"holding", &"gate", &"cross".
	var route_end: StringName = &""
	## Where a route that stops short of the runway goes after the crossing.
	var cross_then: StringName = &""
	var gate: Vector2 = Vector2.INF
	var gate_ref: String = ""
	var wants_takeoff: bool = false
	var hold_since: float = 0.0
	var hold_reason: StringName = &""
	var sequence: int = 0
	var delay_s: float = 0.0
	var go_arounds: int = 0
	var reseq_at: float = 0.0
	var on_runway: bool = false
	var used_runway: bool = false
	var warned_at: float = -1000.0
	var held: bool = false
	var clear_for: float = 0.0
	var lock_at: float = 0.0
	var pending: Array[StringName] = []
	var last_msg: Dictionary = {}


var airport: Dictionary = {}
var place: String = ""
var runways: Array[AtcRunway] = []
## The runway end in use ("07").
var active_runway: String = ""
var active: AtcRunway = null
var wind_dir: float = 0.0
var wind_speed: float = 0.0
## World height of the field's ground (the city is flat at y = 0; `field_y` in the airport
## dictionary overrides it).
var field_y: float = 0.0
var centre: Vector2 = Vector2.ZERO
## The aircraft holding the runway in use (&"" when free) and why (&"line_up", &"takeoff",
## &"land", &"cross").
var lock_id: StringName = &""
var lock_kind: StringName = &""
## Arrival ids in landing order.
var arrivals: Array[StringName] = []
var time: float = 0.0
var last_departure_t: float = -1000.0
var messages: Array[Dictionary] = []
## Counters for tests and the debug overlay.
var stats: Dictionary = {"landings": 0, "departures": 0, "go_arounds": 0, "incursions": 0, "runway_warnings": 0, "aborts": 0}

var _flights: Dictionary[StringName, Flight] = {}
var _aircraft: Dictionary[StringName, AtcAircraft] = {}
var _graph: AtcTaxiGraph = null
var _router: Callable = Callable()
var _holding_points: Array[Dictionary] = []
var _gates: Array[Dictionary] = []
var _tower_name: String = ""


func _init(p_airport: Dictionary = {}) -> void:
	airport = p_airport
	place = str(airport.get("name", ""))
	_tower_name = AtcPhrases.tower_name(place)
	field_y = float(airport.get("field_y", 0.0))
	for r: Variant in airport.get("runways", []) as Array:
		if r is Dictionary:
			var rw := AtcRunway.from_dict(r as Dictionary)
			if rw.ends.size() == 2:
				runways.append(rw)
	for h: Variant in airport.get("holding_points", []) as Array:
		if h is Dictionary:
			_holding_points.append(h as Dictionary)
	for g: Variant in airport.get("gates", []) as Array:
		if g is Dictionary:
			_gates.append(g as Dictionary)
	_graph = AtcTaxiGraph.from_taxiways(airport.get("taxiways", []) as Array)
	var tw: Variant = airport.get("tower", {})
	if tw is Dictionary and (tw as Dictionary).has("pos"):
		centre = (tw as Dictionary)["pos"] as Vector2
	elif not runways.is_empty():
		centre = (runways[0].a + runways[0].b) * 0.5
	_pick_default_runway()


## Use the airport data's router (`AirportData.route(from, to) -> Array[Vector2]`) instead of the
## tower's own graph.
func set_router(router: Callable) -> void:
	_router = router


func tower_name() -> String:
	return _tower_name


# --- Wind and the runway in use -------------------------------------------------------------

## `dir_deg` is where the wind blows from (meteorological), `speed` in m/s.
func set_wind(dir_deg: float, speed: float) -> void:
	wind_dir = fposmod(dir_deg, 360.0)
	wind_speed = maxf(0.0, speed)
	_reconsider_runway()


func _pick_default_runway() -> void:
	if runways.is_empty():
		return
	var pref := str(airport.get("preferred_runway", ""))
	for rw in runways:
		if pref != "" and rw.has_end(pref):
			_set_active(rw, pref)
			return
	var longest := runways[0]
	for rw in runways:
		if rw.length() > longest.length():
			longest = rw
	_set_active(longest, str(longest.ends[0]["ident"]))


func _set_active(rw: AtcRunway, ident: String) -> void:
	active = rw
	active_runway = ident


func headwind(heading_deg: float) -> float:
	return wind_speed * cos(deg_to_rad(heading_deg - wind_dir))


func _reconsider_runway() -> void:
	if runways.is_empty() or wind_speed < CALM or lock_id != &"":
		return
	var best_rw: AtcRunway = active
	var best_ident := active_runway
	var cur := headwind(float(active.end_of(active_runway)["heading_deg"]))
	var best := cur
	for rw in runways:
		for e in rw.ends:
			var h := headwind(float(e["heading_deg"]))
			if h > best + 0.001 or (is_equal_approx(h, best) and rw.length() > best_rw.length() + 1.0):
				best = h
				best_rw = rw
				best_ident = str(e["ident"])
	if best_ident == active_runway or best - cur < RUNWAY_HYSTERESIS:
		return
	_set_active(best_rw, best_ident)
	messages.append(AtcPhrases.message("tower", &"", AtcPhrases.tower_key(&"runway_change"), {"runway": active_runway}, &"info"))
	# Departures not yet on the runway go to the new holding point; arrivals hear their number again.
	for id in _flights:
		var f := _flights[id]
		var a: AtcAircraft = _aircraft.get(id, null)
		if a == null:
			continue
		if f.state in [&"taxi_out", &"holding", &"cross_wait"]:
			_clear_taxi_to_holding(f, a)
		elif f.state == &"queued":
			f.sequence = 0


# --- Public queries -------------------------------------------------------------------------

func clearance_for(id: StringName) -> Dictionary:
	var f: Flight = _flights.get(id, null)
	return f.clearance if f != null else {}


func state_of(id: StringName) -> StringName:
	var f: Flight = _flights.get(id, null)
	return f.state if f != null else &""


func flow_of(id: StringName) -> StringName:
	var f: Flight = _flights.get(id, null)
	return f.flow if f != null else &""


func go_arounds_of(id: StringName) -> int:
	var f: Flight = _flights.get(id, null)
	return f.go_arounds if f != null else 0


## The last tower line said to this aircraft ({} when none).
func last_message_for(id: StringName) -> Dictionary:
	var f: Flight = _flights.get(id, null)
	return f.last_msg if f != null else {}


func take_messages() -> Array[Dictionary]:
	var out := messages
	messages = []
	return out


## Aircraft ids physically on the runway in use (on the ground), in the order given to `update`.
func occupants() -> Array[StringName]:
	var out: Array[StringName] = []
	for id in _aircraft:
		if _on_active(_aircraft[id]):
			out.append(id)
	return out


## Seconds until this aircraft reaches the threshold in use (INF on the ground or unknown).
func eta_of(id: StringName) -> float:
	var a: AtcAircraft = _aircraft.get(id, null)
	if a == null or a.on_ground or active == null:
		return INF
	return _eta(a)


## The holding point of the runway in use (the data's, or one made beside the threshold).
func holding_point() -> Vector2:
	if active == null:
		return Vector2.ZERO
	var thr := _threshold()
	var best := Vector2.INF
	for h in _holding_points:
		if str(h.get("runway_ident", "")) != active_runway:
			continue
		var p := h.get("pos", Vector2.ZERO) as Vector2
		if best == Vector2.INF or p.distance_to(thr) < best.distance_to(thr):
			best = p
	if best != Vector2.INF:
		return best
	var fwd := AtcAircraft.heading_vector(_heading())
	var side := Vector2(-fwd.y, fwd.x) * (active.width * 0.5 + 60.0)
	var a := thr + side
	var b := thr - side
	if _graph.nodes.is_empty():
		return a
	return a if _graph.nodes[_graph.nearest(a)].distance_to(a) <= _graph.nodes[_graph.nearest(b)].distance_to(b) else b


# --- Requests -------------------------------------------------------------------------------

## &"taxi", &"takeoff", &"landing", &"pushback", &"go_around", &"vacate", &"say_again". Answered at
## once when the aircraft is known (it was in the last `update`), else on its first update.
func request(id: StringName, req: StringName) -> void:
	var f := _flight(id)
	var a: AtcAircraft = _aircraft.get(id, null)
	if a == null:
		f.pending.append(req)
		return
	_handle(f, a, req)


## Gives an aircraft its gate (arrivals taxi there after landing).
func assign_gate(id: StringName, pos: Vector2, ref: String = "") -> void:
	var f := _flight(id)
	f.gate = pos
	f.gate_ref = ref


func _flight(id: StringName) -> Flight:
	var f: Flight = _flights.get(id, null)
	if f == null:
		f = Flight.new()
		f.id = id
		_flights[id] = f
	return f


func _handle(f: Flight, a: AtcAircraft, req: StringName) -> void:
	match req:
		&"say_again":
			if f.last_msg.is_empty():
				_say(f, a, &"nothing_to_repeat", {}, &"info", false)
			else:
				var again := AtcPhrases.message("tower", f.id, AtcPhrases.tower_key(&"say_again"), {"callsign": a.callsign, "text": Tr.ref(str(f.last_msg["key"]), f.last_msg["args"])}, &"instruction")
				messages.append(again)
		&"pushback":
			if a.on_ground and f.state in [&"idle", &"parked"]:
				f.clearance = _clr(&"pushback", [], _say(f, a, &"pushback", {}, &"instruction"))
			else:
				_unable(f, a)
		&"taxi":
			if not a.on_ground:
				_unable(f, a)
			elif f.on_runway and f.state in [&"rollout", &"vacating"]:
				_clear_vacate(f, a)
			elif f.state in [&"idle", &"parked", &"taxi_in", &"departed", &"gone", &"taxi_out", &"holding"] or f.flow == &"none":
				f.flow = &"dep"
				_clear_taxi_to_holding(f, a)
			else:
				_unable(f, a)
		&"takeoff":
			if not a.on_ground:
				_unable(f, a)
			elif f.state in [&"holding", &"lined_up"]:
				f.wants_takeoff = true
				_departure_step(f, a)
			elif a.flat().distance_to(holding_point()) <= ARRIVE_REACH * 2.0 and f.state not in [&"takeoff"]:
				f.flow = &"dep"
				_arrive_holding(f, a)
				f.wants_takeoff = true
				_departure_step(f, a)
			else:
				_unable(f, a)
		&"landing":
			if f.state in [&"queued", &"cleared"]:
				_handle(f, a, &"say_again")
			elif a.on_ground:
				_unable(f, a)
			else:
				_join_sequence(f, a)
		&"go_around":
			if f.flow == &"arr" and f.state in [&"queued", &"cleared"] and not a.on_ground:
				_go_around(f, a, &"go_around_ack")
			else:
				_unable(f, a)
		&"vacate":
			if a.on_ground and f.on_runway:
				_clear_vacate(f, a)
			else:
				_unable(f, a)
		_:
			_unable(f, a)


func _unable(f: Flight, a: AtcAircraft) -> void:
	_say(f, a, &"unable", {}, &"info", false)


# --- The frame ------------------------------------------------------------------------------

func update(dt: float, aircraft: Array[AtcAircraft]) -> void:
	time += dt
	_aircraft.clear()
	for a in aircraft:
		_aircraft[a.id] = a
	# Aircraft that left the world (despawned, a crash, the player walked off): forget them.
	for id: StringName in _flights.keys():
		var f := _flights[id]
		if f.seen and not _aircraft.has(id):
			_forget(id)
	for a in aircraft:
		var f := _flight(a.id)
		if not f.seen:
			f.seen = true
			if f.state == &"idle" and a.on_ground:
				f.state = &"parked"
		while not f.pending.is_empty():
			_handle(f, a, f.pending.pop_front())
	_check_runway()
	_sequence_arrivals()
	for a in aircraft:
		var f := _flights[a.id]
		_step_flight(f, a, dt)
	_check_lock_timeout()


func _forget(id: StringName) -> void:
	if lock_id == id:
		_release()
	arrivals.erase(id)
	_flights.erase(id)


func _on_active(a: AtcAircraft) -> bool:
	if active == null:
		return false
	return (a.on_ground or a.pos.y - field_y < GROUND_AGL) and active.contains(a.flat())


## Occupancy and incursions.
func _check_runway() -> void:
	var occ := occupants()
	for id in _flights:
		var f := _flights[id]
		var a: AtcAircraft = _aircraft.get(id, null)
		if a == null:
			continue
		var now := occ.has(id)
		var entered := now and not f.on_runway
		f.on_runway = now
		if now:
			f.used_runway = f.used_runway or id == lock_id
		if not now or id == lock_id:
			continue
		var others := lock_id != &"" or occ.size() > 1
		if not entered and time - f.warned_at < REWARN:
			continue
		if not entered and not others:
			continue
		f.warned_at = time
		if others:
			stats["incursions"] = int(stats["incursions"]) + 1
			_say(f, a, &"incursion", {"runway": active_runway}, &"warning", false)
			_protect_holder(id)
		else:
			stats["runway_warnings"] = int(stats["runway_warnings"]) + 1
			_say(f, a, &"runway_entered", {"runway": active_runway}, &"warning", false)


## Someone is on the runway that `intruder` just entered: make the runway's user safe.
func _protect_holder(intruder: StringName) -> void:
	if lock_id == &"" or lock_id == intruder:
		return
	var f: Flight = _flights.get(lock_id, null)
	var a: AtcAircraft = _aircraft.get(lock_id, null)
	if f == null or a == null:
		return
	match f.state:
		&"cleared":
			if not a.on_ground:
				_go_around(f, a, &"go_around_occupied")
		&"takeoff":
			if a.on_ground and a.speed < V_ABORT:
				stats["aborts"] = int(stats["aborts"]) + 1
				f.state = &"lined_up"
				f.clearance = _clr(&"hold_position", [], _say(f, a, &"abort_takeoff", {}, &"warning"))
			else:
				_say(f, a, &"traffic_alert", {"runway": active_runway}, &"warning", false)
		&"lined_up":
			f.clearance = _clr(&"hold_position", [], _say(f, a, &"hold_traffic", {}, &"instruction"))
		_:
			_say(f, a, &"traffic_alert", {"runway": active_runway}, &"warning", false)


func _runway_clear_for(id: StringName) -> bool:
	for o in occupants():
		if o != id:
			return false
	return true


func _lock(f: Flight, kind: StringName) -> void:
	lock_id = f.id
	lock_kind = kind
	f.lock_at = time
	f.used_runway = f.on_runway


func _release() -> void:
	lock_id = &""
	lock_kind = &""
	_reconsider_runway()


func _check_lock_timeout() -> void:
	if lock_id == &"":
		return
	var f: Flight = _flights.get(lock_id, null)
	if f == null:
		_release()
		return
	if lock_kind in [&"line_up", &"takeoff", &"cross"] and not f.used_runway and time - f.lock_at > LOCK_TIMEOUT:
		var a: AtcAircraft = _aircraft.get(lock_id, null)
		_release()
		if a != null:
			if f.state == &"crossing":
				f.state = &"cross_wait"
			else:
				f.state = &"holding"
			f.clearance = _clr(&"hold_short", [], _say(f, a, &"hold_short_spacing", {"runway": active_runway, "n": 1}, &"instruction"), {"hold_short": active_runway})


# --- Arrivals -------------------------------------------------------------------------------

func _threshold() -> Vector2:
	return active.end_of(active_runway)["threshold"] as Vector2


func _heading() -> float:
	return float(active.end_of(active_runway)["heading_deg"])


func _far_threshold() -> Vector2:
	return active.far_end_of(active_runway)["threshold"] as Vector2


func _eta(a: AtcAircraft) -> float:
	return a.flat().distance_to(_threshold()) / maxf(a.speed, MIN_ETA_SPEED)


## The soonest an arrival will reach the threshold, counting the delays it was given.
func next_arrival_eta() -> float:
	var best := INF
	for id in arrivals:
		var a: AtcAircraft = _aircraft.get(id, null)
		var f: Flight = _flights.get(id, null)
		if a == null or f == null or a.on_ground:
			continue
		best = minf(best, _eta(a) + (f.delay_s if f.state == &"queued" else 0.0))
	return best


func _join_sequence(f: Flight, a: AtcAircraft) -> void:
	f.flow = &"arr"
	f.state = &"queued"
	f.sequence = 0
	f.delay_s = 0.0
	if not arrivals.has(f.id):
		# In order of time to the threshold among those not yet cleared (first come, first served).
		var at := arrivals.size()
		for i in arrivals.size():
			var o: Flight = _flights.get(arrivals[i], null)
			var oa: AtcAircraft = _aircraft.get(arrivals[i], null)
			if o != null and oa != null and o.state == &"queued" and _eta(oa) > _eta(a) and i > 0:
				at = i
				break
		arrivals.insert(at, f.id)
	_sequence_arrivals()


func _sequence_arrivals() -> void:
	var planned := -INF
	var n := 0
	for id: StringName in arrivals.duplicate():
		var f: Flight = _flights.get(id, null)
		var a: AtcAircraft = _aircraft.get(id, null)
		if f == null or a == null:
			continue
		n += 1
		var eta := _eta(a)
		if f.state == &"cleared":
			planned = eta
			continue
		if f.state != &"queued":
			continue
		var delay := 0.0
		if planned > -INF:
			delay = maxf(0.0, planned + ARR_SPACING - eta)
		f.delay_s = delay
		planned = eta + delay
		if f.sequence != n:
			f.sequence = n
			var args := {"runway": active_runway, "n": n}
			var phrase := &"continue_approach"
			if delay > 1.0:
				phrase = &"extend"
				args["delay"] = str(int(ceilf(delay / 10.0)) * 10)
			f.clearance = _clr(&"continue_approach", [_threshold(), _far_threshold()], _say(f, a, phrase, args, &"instruction"), {"sequence": n, "delay_s": delay})
		else:
			f.clearance["delay_s"] = delay
			f.clearance["sequence"] = n


func _go_around(f: Flight, a: AtcAircraft, phrase: StringName) -> void:
	if lock_id == f.id:
		_release()
	arrivals.erase(f.id)
	f.state = &"go_around"
	f.go_arounds += 1
	f.sequence = 0
	f.reseq_at = time + RESEQUENCE_AFTER
	stats["go_arounds"] = int(stats["go_arounds"]) + 1
	var climb := _far_threshold() + AtcAircraft.heading_vector(_heading()) * 3000.0
	f.clearance = _clr(&"go_around", [climb], _say(f, a, phrase, {"runway": active_runway}, &"instruction"))


func _step_arrival(f: Flight, a: AtcAircraft, dt: float) -> void:
	match f.state:
		&"queued":
			var eta := _eta(a)
			if a.on_ground:
				f.state = &"rollout"
				return
			if arrivals.size() > 0 and arrivals[0] == f.id and eta <= CLEAR_LAND_ETA and lock_id == &"" and _runway_clear_for(f.id):
				f.state = &"cleared"
				_lock(f, &"land")
				var args := {"runway": active_runway}
				args.merge(AtcPhrases.wind_args(wind_dir, wind_speed))
				f.clearance = _clr(&"cleared_land", [_threshold(), _far_threshold()], _say(f, a, &"cleared_land", args, &"instruction"))
			elif eta < GO_AROUND_ETA:
				_go_around(f, a, &"go_around_no_clearance")
		&"cleared":
			if a.on_ground and f.on_runway:
				f.state = &"rollout"
				arrivals.erase(f.id)
				stats["landings"] = int(stats["landings"]) + 1
			elif a.on_ground:
				# Down off the runway (a field landing): nothing left to protect.
				arrivals.erase(f.id)
				if lock_id == f.id:
					_release()
				f.state = &"taxi_in"
			elif not _runway_clear_for(f.id):
				_go_around(f, a, &"go_around_occupied")
			elif active.along(active_runway, a.flat()) > active.length() and a.pos.y - field_y > RELEASE_AGL:
				# Flew the length of the runway without landing: a missed approach.
				_go_around(f, a, &"go_around_ack")
		&"go_around":
			if a.on_ground:
				f.state = &"rollout" if f.on_runway else &"taxi_in"
			elif time >= f.reseq_at:
				_join_sequence(f, a)
		&"rollout":
			if a.speed < VACATE_SPEED:
				_clear_vacate(f, a)
		&"vacating":
			_progress(f, a)
			if not f.on_runway:
				if lock_id == f.id:
					_release()
				f.state = &"taxi_in"
				f.clearance = _clr(&"vacated", _remaining(f, a), _say(f, a, &"vacated", {"gate": _gate_label(f)}, &"instruction"), {"gate": f.gate_ref})
		&"taxi_in":
			_step_taxi(f, a, dt)


func _gate_label(f: Flight) -> String:
	return f.gate_ref if f.gate_ref != "" else "1"


func _pick_gate(f: Flight, from: Vector2) -> void:
	if f.gate != Vector2.INF:
		return
	var best := -1
	var best_d := INF
	for i in _gates.size():
		var p := _gates[i].get("pos", Vector2.ZERO) as Vector2
		var taken := false
		for id in _flights:
			if id != f.id and _flights[id].gate.distance_to(p) < 5.0:
				taken = true
		for id in _aircraft:
			if id != f.id and _aircraft[id].on_ground and _aircraft[id].flat().distance_to(p) < 20.0:
				taken = true
		var d := p.distance_to(from)
		if not taken and d < best_d:
			best_d = d
			best = i
	if best >= 0:
		f.gate = _gates[best].get("pos", Vector2.ZERO) as Vector2
		f.gate_ref = str(_gates[best].get("ref", ""))
	else:
		f.gate = centre


func _clear_vacate(f: Flight, a: AtcAircraft) -> void:
	_pick_gate(f, a.flat())
	# Leave by the first runway exit ahead (a taxi node on the runway), then the taxiways.
	var fwd := a.forward()
	var exit := Vector2.INF
	var best := INF
	for p in _graph.nodes:
		if active.contains(p, 0.0):
			var ahead := (p - a.flat()).dot(fwd)
			if ahead > -10.0 and ahead < best:
				best = ahead
				exit = p
	var route: Array[Vector2] = [a.flat()]
	if exit != Vector2.INF:
		route.append(exit)
		route.append_array(_route(exit, f.gate).slice(1))
	else:
		route.append_array(_route(a.flat(), f.gate).slice(1))
	f.state = &"vacating"
	if f.flow == &"none":
		f.flow = &"arr"
	_set_route(f, route, &"gate")
	f.clearance = _clr(&"taxi_via", route, _say(f, a, &"vacate", {"gate": _gate_label(f)}, &"instruction"), {"gate": f.gate_ref})


# --- Departures -----------------------------------------------------------------------------

func _route(from: Vector2, to: Vector2) -> Array[Vector2]:
	if _router.is_valid():
		var r: Variant = _router.call(from, to)
		if r is Array and not (r as Array).is_empty():
			var out: Array[Vector2] = []
			for p: Variant in r as Array:
				if p is Vector2:
					out.append(p as Vector2)
			if out[0].distance_to(from) > 0.5:
				out.insert(0, from)
			return out
	return _graph.route(from, to)


func _set_route(f: Flight, route: Array[Vector2], end: StringName) -> void:
	f.route = route
	f.route_i = mini(1, route.size() - 1)
	f.route_end = end
	f.held = false


func _remaining(f: Flight, a: AtcAircraft) -> Array[Vector2]:
	var out: Array[Vector2] = [a.flat()]
	if f.route_i < f.route.size():
		out.append_array(f.route.slice(f.route_i))
	return out


## Splits a route at its first entry onto the runway in use: [route to the hold, the rest from
## the hold], or [route] when it does not cross. A route that starts on the runway (vacating) only
## counts a second entry.
func _split_at_runway(route: Array[Vector2]) -> Array:
	if active == null or route.size() < 2:
		return [route]
	var pts := PackedVector2Array()
	var segs := PackedInt32Array()
	var inside := active.contains(route[0])
	for i in route.size() - 1:
		var p := route[i]
		var q := route[i + 1]
		var steps := maxi(1, int(ceilf(p.distance_to(q) / SAMPLE)))
		for k in steps:
			var s := p.lerp(q, float(k) / float(steps))
			pts.append(s)
			segs.append(i)
			var now := active.contains(s)
			if now and not inside:
				var back := maxi(0, pts.size() - 1 - int(HOLD_BACK / SAMPLE))
				var hold := pts[back]
				var seg := segs[back]
				var before: Array[Vector2] = route.slice(0, seg + 1)
				if before[before.size() - 1].distance_to(hold) > 0.5:
					before.append(hold)
				var after: Array[Vector2] = [hold]
				after.append_array(route.slice(seg + 1))
				return [before, after]
			inside = now
	return [route]


func _clear_taxi_to_holding(f: Flight, a: AtcAircraft) -> void:
	f.flow = &"dep"
	f.wants_takeoff = f.wants_takeoff and f.state in [&"holding", &"taxi_out", &"cross_wait"]
	if lock_id == f.id:
		_release()
	_taxi(f, a, _route(a.flat(), holding_point()), &"holding")


## Clears a taxi along `route`, stopping short of the runway in use if the route crosses it.
func _taxi(f: Flight, a: AtcAircraft, route: Array[Vector2], end: StringName) -> void:
	var parts := _split_at_runway(route)
	var first: Array[Vector2] = parts[0]
	f.state = &"taxi_out" if f.flow == &"dep" else &"taxi_in"
	if parts.size() == 2:
		f.after_hold = parts[1]
		_set_route(f, first, &"cross")
		f.clearance = _clr(&"taxi_via", first, _say(f, a, &"taxi_cross_hold", {"runway": active_runway}, &"instruction"), {"hold_short": active_runway})
		f.cross_then = end
	else:
		f.after_hold = []
		_set_route(f, first, end)
		var phrase := &"taxi_holding" if end == &"holding" else &"taxi_gate"
		f.clearance = _clr(&"taxi_via", first, _say(f, a, phrase, {"runway": active_runway, "gate": _gate_label(f)}, &"instruction"), {"hold_short": active_runway if end == &"holding" else ""})


func _arrive_holding(f: Flight, a: AtcAircraft) -> void:
	f.state = &"holding"
	f.hold_since = time
	f.hold_reason = &""
	f.clearance = _clr(&"hold_short", [], str(f.clearance.get("text", "")), {"hold_short": active_runway})
	if a.kind == &"ai":
		f.wants_takeoff = true


func _departure_number(f: Flight) -> int:
	var n := 1
	for id in _flights:
		var o := _flights[id]
		if o != f and o.state == &"holding" and o.wants_takeoff and o.hold_since < f.hold_since:
			n += 1
	return n


func _departure_step(f: Flight, a: AtcAircraft) -> void:
	if not f.wants_takeoff:
		return
	var eta := next_arrival_eta()
	var since := time - last_departure_t
	var clear := (lock_id == &"" or lock_id == f.id) and _runway_clear_for(f.id)
	if f.state == &"holding":
		var first := _departure_number(f) == 1
		if clear and first and eta > DEP_GAP and since >= DEP_SPACING:
			_clear_takeoff(f, a)
		elif clear and first and eta > DEP_GAP + maxf(0.0, DEP_SPACING - since):
			_lock(f, &"line_up")
			f.state = &"lined_up"
			var lineup := _threshold() + AtcAircraft.heading_vector(_heading()) * 30.0
			f.clearance = _clr(&"line_up", [lineup], _say(f, a, &"line_up", {"runway": active_runway}, &"instruction"))
		else:
			var reason := &"hold_short_landing" if eta <= DEP_GAP + DEP_SPACING else &"hold_short_spacing"
			if reason != f.hold_reason:
				f.hold_reason = reason
				f.clearance = _clr(&"hold_short", [], _say(f, a, reason, {"runway": active_runway, "n": _departure_number(f)}, &"instruction"), {"hold_short": active_runway})
	elif f.state == &"lined_up":
		if lock_id == f.id and _runway_clear_for(f.id) and since >= DEP_SPACING and eta > DEP_GAP * 0.5:
			_clear_takeoff(f, a)


func _clear_takeoff(f: Flight, a: AtcAircraft) -> void:
	_lock(f, &"takeoff")
	f.state = &"takeoff"
	var args := {"runway": active_runway}
	args.merge(AtcPhrases.wind_args(wind_dir, wind_speed))
	var from := _threshold() if not f.on_runway else a.flat()
	f.clearance = _clr(&"cleared_takeoff", [from, _far_threshold()], _say(f, a, &"cleared_takeoff", args, &"instruction"))


func _step_departure(f: Flight, a: AtcAircraft, dt: float) -> void:
	match f.state:
		&"taxi_out":
			_step_taxi(f, a, dt)
		&"cross_wait":
			if lock_id == &"" and _runway_clear_for(f.id) and next_arrival_eta() > DEP_GAP:
				_lock(f, &"cross")
				f.state = &"crossing"
				var rest: Array[Vector2] = f.after_hold
				_set_route(f, rest, f.cross_then if f.cross_then != &"" else &"holding")
				f.after_hold = []
				f.clearance = _clr(&"taxi_via", rest, _say(f, a, &"cross_runway", {"runway": active_runway}, &"instruction"))
		&"crossing":
			_progress(f, a)
			if (f.used_runway or _arrived(f, a)) and not f.on_runway:
				if lock_id == f.id:
					_release()
				f.state = &"taxi_out" if f.flow == &"dep" else &"taxi_in"
		&"holding", &"lined_up":
			_departure_step(f, a)
			if f.state == &"lined_up" and f.used_runway and not f.on_runway and a.flat().distance_to(holding_point()) > ARRIVE_REACH * 3.0 and a.speed < STOPPED and time - f.lock_at > 5.0:
				# Taxied off the runway again without going: give it back.
				if lock_id == f.id:
					_release()
				f.state = &"holding"
		&"takeoff":
			var agl := a.pos.y - field_y
			if not a.on_ground and (agl > RELEASE_AGL or active.along(active_runway, a.flat()) > active.length()):
				if lock_id == f.id:
					_release()
				last_departure_t = time
				stats["departures"] = int(stats["departures"]) + 1
				f.state = &"departed"
				f.wants_takeoff = false
				f.clearance = _clr(&"handoff", [], _say(f, a, &"handoff", {}, &"instruction"))
		&"departed":
			if a.flat().distance_to(centre) > LEAVE_RADIUS:
				f.state = &"gone"


func _step_flight(f: Flight, a: AtcAircraft, dt: float) -> void:
	if f.flow == &"dep" or f.state in [&"crossing", &"cross_wait"]:
		_step_departure(f, a, dt)
	elif f.flow == &"arr":
		_step_arrival(f, a, dt)


## Taxiing out or in: follow the route, give way, and at its end hold short (a crossing or the
## holding point) or park.
func _step_taxi(f: Flight, a: AtcAircraft, dt: float) -> void:
	_progress(f, a)
	_give_way(f, a, dt)
	if f.held or not _arrived(f, a):
		return
	match f.route_end:
		&"cross":
			f.state = &"cross_wait"
			f.clearance = _clr(&"hold_short", [], str(f.clearance.get("text", "")), {"hold_short": active_runway})
		&"holding":
			_arrive_holding(f, a)
		_:
			f.state = &"parked"
			f.flow = &"none"
			f.clearance = _clr(&"hold_position", [], _say(f, a, &"parked", {}, &"info", false))


# --- Taxi helpers ---------------------------------------------------------------------------

func _progress(f: Flight, a: AtcAircraft) -> void:
	while f.route_i < f.route.size() - 1 and a.flat().distance_to(f.route[f.route_i]) < WAYPOINT_REACH:
		f.route_i += 1


func _arrived(f: Flight, a: AtcAircraft) -> bool:
	if f.route.is_empty():
		return true
	return f.route_i >= f.route.size() - 1 and a.flat().distance_to(f.route[f.route.size() - 1]) < ARRIVE_REACH and a.speed < STOPPED


## AI aircraft hold position for traffic close ahead and continue when it has passed. Between two
## AI aircraft that face each other, the one with the larger id gives way; everyone gives way to
## the player; the player is only ever told, never stopped.
func _give_way(f: Flight, a: AtcAircraft, dt: float) -> void:
	if a.kind != &"ai":
		return
	var conflict := false
	for id in _aircraft:
		var b := _aircraft[id]
		if b == a or not b.on_ground or _on_active(b):
			continue
		if _sees_ahead(a, b):
			if b.kind == &"player" or not _sees_ahead(b, a) or String(a.id) > String(b.id):
				conflict = true
				break
	if conflict:
		f.clear_for = 0.0
		if not f.held:
			f.held = true
			f.clearance = _clr(&"hold_position", [], _say(f, a, &"hold_traffic", {}, &"instruction"), {"resume": f.route_end})
	elif f.held:
		f.clear_for += dt
		if f.clear_for >= HOLD_CLEAR:
			f.held = false
			var phrase := &"taxi_holding" if f.route_end == &"holding" else (&"taxi_cross_hold" if f.route_end == &"cross" else &"taxi_gate")
			f.clearance = _clr(&"taxi_via", _remaining(f, a), _say(f, a, phrase, {"runway": active_runway, "gate": _gate_label(f)}, &"instruction"), {"hold_short": active_runway if f.route_end != &"gate" else ""})


static func _sees_ahead(a: AtcAircraft, b: AtcAircraft) -> bool:
	var d := b.flat() - a.flat()
	var dist := d.length()
	if dist > TAXI_SEP or dist < 0.01:
		return false
	return a.forward().dot(d / dist) > cos(deg_to_rad(TAXI_CONE))


# --- Radio ----------------------------------------------------------------------------------

func _clr(kind: StringName, route: Array[Vector2], text: String, extra: Dictionary = {}) -> Dictionary:
	var c := {"kind": kind, "runway": active_runway, "route": route, "text": text}
	c.merge(extra)
	return c


## Says a tower line to an aircraft and returns its text; AI aircraft read instructions back.
func _say(f: Flight, a: AtcAircraft, phrase: StringName, args: Dictionary, kind: StringName, readback: bool = true) -> String:
	var full := {"callsign": a.callsign}
	full.merge(args)
	var m := AtcPhrases.message("tower", f.id, AtcPhrases.tower_key(phrase), full, kind)
	m["phrase"] = phrase
	m["args_raw"] = args
	messages.append(m)
	f.last_msg = m
	if readback and a.kind == &"ai" and kind == &"instruction":
		var rb_kind := _readback_kind(phrase)
		messages.append(AtcPhrases.message(a.callsign, f.id, AtcPhrases.readback_key(rb_kind), full, &"readback"))
	return str(m["text"])


static func _readback_kind(phrase: StringName) -> StringName:
	match phrase:
		&"taxi_holding", &"taxi_gate", &"taxi_cross_hold", &"cross_runway", &"vacate":
			return &"taxi_via"
		&"hold_short_landing", &"hold_short_spacing":
			return &"hold_short"
		&"line_up":
			return &"line_up"
		&"cleared_takeoff":
			return &"cleared_takeoff"
		&"cleared_land":
			return &"cleared_land"
		&"go_around_occupied", &"go_around_no_clearance", &"go_around_ack":
			return &"go_around"
		&"hold_traffic", &"abort_takeoff":
			return &"hold_position"
		&"vacated":
			return &"vacated"
		&"continue_approach", &"extend":
			return &"continue_approach"
		&"pushback":
			return &"pushback"
		&"handoff":
			return &"handoff"
	return &""
