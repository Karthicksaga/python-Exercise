class_name AiAircraft
extends Node3D
## One AI aeroplane at the airfield (decision G-2301): a Node3D carrying a `PlaneModel`, flown by its own
## `PlaneFlight` and `PlaneAutopilot` (no body; the same forces as the player's plane), that obeys
## the tower: it reads `Tower.clearance_for(id)` every step and turns it into the autopilot's
## calls (taxi a route, hold, line up and turn onto the runway, take off, land, go around, vacate,
## taxi to the gate). Positions are world metres (x, height, z); the node is placed through
## `WorldOrigin` and joins its group. On the ground it stands on the pavement height of
## `AirportSurface`; in the air the surface under it gives the height above ground.
## Far aeroplanes (`far`) step at 30 Hz. Every number is a game-design estimate.

## A far aeroplane's step (s).
const FAR_STEP := 1.0 / 30.0
## Turning on the spot (a tug at the gate, the turn onto the runway centre line), rad/s, and the
## error at which it counts as turned (rad).
const PIVOT_RATE := 0.6
const PIVOT_DONE := 0.12
## From a standstill a taxi route that starts more than this off the nose is turned to first (rad).
const START_TURN := 0.6
## The line-up point: this far along the runway from its threshold (as the tower's), metres.
const LINEUP_AHEAD := 30.0
## Lined up when within this of the centre line (m) and the runway heading (rad).
const LINED_CROSS := 8.0
const LINED_HEADING := 0.25
## After touchdown the roll-out is left for the taxi route below this ground speed (m/s).
const ROLL_HANDOFF := 10.0
## A taxi route's leading points this close are already reached (m).
const SKIP_NEAR := 4.0

var id: StringName = &""
var callsign: String = ""
var type: StringName = &"light"
var flight: PlaneFlight
var pilot: PlaneAutopilot
var model: PlaneModel = null
## What the tower sees; the same object every step.
var record: AtcAircraft
## World x, height of the gear above sea level (y = 0), world z.
var wpos: Vector3 = Vector3.ZERO
var surface: AirportSurface
## The airfield data (the runway of a take-off).
var data: AirportData
## &"park" (brakes on), &"pivot" (turning to its taxi route), &"taxi", &"align" (turning to the
## runway heading), &"lined" (on the runway, ready), &"roll" (take-off or landing roll), &"air",
## &"crashed".
var mode: StringName = &"park"
## Drawn and stepped at 30 Hz when far from the player; set by the wiring.
var far: bool = false
## Steps the autopilot has made (tests, perf).
var steps: int = 0

var _acc: float = 0.0
var _sig: String = ""
var _go_arounds: int = 0
var _path: Array[Vector3] = []
var _want_heading: float = 0.0
var _final_heading: float = NAN
var _h_at: Vector2 = Vector2.INF
var _h: float = 0.0


static func create(p_id: StringName, p_type: StringName, p_callsign: String, p_model: PlaneModel, p_surface: AirportSurface) -> AiAircraft:
	var a := AiAircraft.new()
	a.name = String(p_id)
	a.id = p_id
	a.type = p_type
	a.callsign = p_callsign
	a.surface = p_surface
	a.flight = PlaneFlight.for_type(p_type)
	a.pilot = PlaneAutopilot.new(a.flight)
	a.record = AtcAircraft.make(p_id, p_callsign, &"ai", Vector3.ZERO)
	a.record.type = p_type
	a.model = p_model
	if p_model != null:
		a.add_child(p_model)
	a.add_to_group(WorldOrigin.GROUP)
	return a


## Parked at `at` (world x, z), nose along `heading_deg`, engine off, brakes on.
func park_at(at: Vector2, heading_deg: float) -> void:
	wpos = Vector3(at.x, ground_at(at), at.y)
	flight.yaw = PlaneFlight.yaw_for_heading(heading_deg)
	flight.velocity = Vector3.ZERO
	flight.on_ground = true
	flight.engine_on = false
	flight.brakes = 1.0
	pilot.phase = &"idle"
	mode = &"park"
	_refresh()


## In the air at `at` (world x, height, z) on the approach to `ident` of `runway`, straight in.
func fly_in(at: Vector3, heading_deg: float, runway: Dictionary, ident: String) -> void:
	wpos = at
	flight.yaw = PlaneFlight.yaw_for_heading(heading_deg)
	flight.on_ground = false
	flight.gear_down = true
	flight.gear_position = 1.0
	flight.flaps = 1
	flight.flap_position = 0.5
	flight.engine_on = true
	flight.throttle = 0.4
	flight.thrust_level = 0.4
	flight.brakes = 0.0
	var v := pilot.v_approach * 1.15
	flight.velocity = flight.forward_flat() * v
	flight.airspeed = v
	pilot.set_runway_end(runway, ident, AirportBuild.Y_RUNWAY)
	pilot.land(wpos, true)
	mode = &"air"
	_refresh()


## Pavement height under a world point, cached while it moves less than half a metre.
func ground_at(p: Vector2) -> float:
	if p.distance_squared_to(_h_at) > 0.25:
		_h_at = p
		_h = surface.height(p) if surface != null else 0.0
	return _h


## One physics step: obey the tower, fly, place the node. Far aeroplanes step every other 1/60 s.
func advance(dt: float, tower: Tower) -> void:
	_acc += dt
	if far and _acc < FAR_STEP - 0.0001:
		return
	var h := _acc
	_acc = 0.0
	if flight.crashed:
		mode = &"crashed"
		return
	_obey(tower)
	_move(h)
	_refresh()
	steps += 1


func _refresh() -> void:
	record.pos = wpos
	record.heading_deg = flight.heading_deg()
	record.speed = flight.ground_speed()
	record.on_ground = flight.on_ground
	record.phase = pilot.phase
	position = WorldOrigin.to_scene_xz(wpos.x, wpos.z, wpos.y)
	rotation = Vector3(0.0, flight.yaw, 0.0)


## Moves the drawn parts (only when drawn).
func animate(dt: float) -> void:
	if model == null or not visible:
		return
	model.rotation = Vector3(flight.pitch, 0.0, -flight.roll)
	model.animate(dt, flight, pilot.stick, pilot.rudder)


# --- obeying the tower ---


func _obey(tower: Tower) -> void:
	var c := tower.clearance_for(id)
	var kind: StringName = c.get("kind", &"") as StringName
	if not flight.on_ground:
		if kind == &"go_around" and tower.go_arounds_of(id) > _go_arounds:
			_go_arounds = tower.go_arounds_of(id)
			pilot.go_around()
		return
	var route: Array[Vector2] = []
	if c.has("route"):
		route.assign(c["route"] as Array)
	match kind:
		&"taxi_via", &"vacated":
			if not route.is_empty():
				_taxi(route)
		&"line_up":
			_line_up(tower)
		&"cleared_takeoff":
			_take_off(tower)
		_:
			if mode in [&"taxi", &"pivot"]:
				_hold()


func _hold() -> void:
	pilot.phase = &"idle"
	mode = &"park"
	_sig = ""


func _taxi(route: Array[Vector2]) -> void:
	if mode == &"roll" and flight.ground_speed() > ROLL_HANDOFF:
		return
	var sig := "t%d:%s:%s" % [route.size(), str(route[0].snappedf(0.5)), str(route[route.size() - 1].snappedf(0.5))]
	if sig == _sig and mode in [&"taxi", &"pivot"]:
		return
	_sig = sig
	var path: Array[Vector3] = []
	for p in route:
		path.append(Vector3(p.x, 0.0, p.y))
	_goto(path, NAN)


## Along `path` (x, z used) and then, when `final_heading_deg` is a number, turned to it.
func _goto(path: Array[Vector3], final_heading_deg: float) -> void:
	var here := Vector2(wpos.x, wpos.z)
	var first := 0
	while first < path.size() - 1 and here.distance_to(Vector2(path[first].x, path[first].z)) < SKIP_NEAR:
		first += 1
	_path = path.slice(first)
	_final_heading = final_heading_deg
	flight.engine_on = true
	var to := Vector2(_path[0].x, _path[0].z) - here
	var err := 0.0
	if to.length() > 1.0:
		_want_heading = atan2(to.x, -to.y)
		err = absf(wrapf(_want_heading - deg_to_rad(flight.heading_deg()), -PI, PI))
	if flight.ground_speed() < 1.5 and err > START_TURN:
		mode = &"pivot"
		pilot.phase = &"idle"
	else:
		_start_taxi()


func _start_taxi() -> void:
	mode = &"taxi"
	pilot.taxi(_path)


func _line_up(tower: Tower) -> void:
	if mode in [&"taxi", &"pivot", &"align", &"lined"] and _sig.begins_with("lu"):
		return
	var e := tower.active.end_of(tower.active_runway)
	var thr := e["threshold"] as Vector2
	var hd := float(e["heading_deg"])
	var target := thr + AtcAircraft.heading_vector(hd) * LINEUP_AHEAD
	_sig = "lu" + tower.active_runway
	var path: Array[Vector3] = [Vector3(target.x, 0.0, target.y)]
	_goto(path, hd)


func _take_off(tower: Tower) -> void:
	if mode in [&"roll", &"air"]:
		return
	var e := tower.active.end_of(tower.active_runway)
	var thr := e["threshold"] as Vector2
	var hd := float(e["heading_deg"])
	var fwd := AtcAircraft.heading_vector(hd)
	var rel := Vector2(wpos.x, wpos.z) - thr
	var cross := rel.dot(Vector2(-fwd.y, fwd.x))
	var err := absf(wrapf(deg_to_rad(hd) - deg_to_rad(flight.heading_deg()), -PI, PI))
	if mode in [&"lined", &"park"] and absf(cross) < LINED_CROSS and err < LINED_HEADING and tower.active.contains(rel + thr, 0.0):
		var rw := tower.active_runway
		var rwd := data.runway(rw) if data != null else {}
		if rwd.is_empty() or not pilot.set_runway_end(rwd, rw, AirportBuild.Y_RUNWAY):
			return
		pilot.take_off(&"depart")
		mode = &"roll"
		_sig = ""
	else:
		_line_up(tower)


# --- flying ---


func _move(h: float) -> void:
	var flat := Vector2(wpos.x, wpos.z)
	var agl := wpos.y - ground_at(flat)
	match mode:
		&"taxi":
			if pilot.phase == &"stopped":
				if is_nan(_final_heading):
					mode = &"park"
				else:
					mode = &"align"
					_want_heading = deg_to_rad(_final_heading)
					pilot.phase = &"idle"
		&"roll", &"air":
			pass
		_:
			if pilot.phase not in [&"idle", &"stopped"]:
				pilot.phase = &"idle"
	var vel := pilot.step(h, wpos, agl)
	if mode in [&"pivot", &"align"]:
		_pivot(h)
	wpos += vel * h
	var g := ground_at(Vector2(wpos.x, wpos.z))
	if flight.on_ground or wpos.y < g:
		wpos.y = g
	if mode == &"air" and flight.on_ground and pilot.phase in [&"rollout", &"flare", &"stopped"]:
		mode = &"roll"
	elif mode == &"roll" and not flight.on_ground:
		mode = &"air"


## Turns on the spot toward `_want_heading` (a tug; nose-wheel steering cannot turn at rest).
func _pivot(h: float) -> void:
	var cur := deg_to_rad(flight.heading_deg())
	var err := wrapf(_want_heading - cur, -PI, PI)
	var d := clampf(err, -PIVOT_RATE * h, PIVOT_RATE * h)
	flight.yaw = wrapf(flight.yaw - d, -PI, PI)
	if absf(err - d) > PIVOT_DONE:
		return
	if mode == &"pivot":
		_start_taxi()
	else:
		mode = &"lined"
