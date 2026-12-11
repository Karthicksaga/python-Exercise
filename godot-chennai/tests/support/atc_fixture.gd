extends RefCounted
## A small invented airfield and a toy aircraft mover for the air traffic control tests (not a
## test file). The airfield follows the `AirportData` dictionary of the airport contract: one
## runway 09/27 along x (3 km, 45 m wide), a parallel taxiway 200 m south with three runway exits,
## a connector with a holding point at each end, five gates on an apron 400 m south.
## The toy mover flies and taxis aircraft in straight lines by their tower clearances: it is the
## stand-in for `PlaneAutopilot`, simple on purpose (no physics, a go-around re-joins the approach
## by jumping back to 6 km out).

const THR_09 := Vector2(-1500.0, 0.0)
const THR_27 := Vector2(1500.0, 0.0)
const GATE_X: Array[float] = [-300.0, -150.0, 0.0, 150.0, 300.0]
const TAXI_SPEED := 8.0
## Taxi speed on the runway on the way to an exit, slowing to `TAXI_SPEED` near the turn.
const RUNWAY_TAXI_SPEED := 16.0
const LINE_UP_SPEED := 5.0
const GLIDE := 0.0524  # tan(3 deg)
const REJOIN := 6000.0


static func airport() -> Dictionary:
	var parallel: Array[Vector2] = []
	for x: float in [-1600.0, -500.0, -300.0, -150.0, 0.0, 150.0, 300.0, 500.0, 1600.0]:
		parallel.append(Vector2(x, 200.0))
	var taxiways: Array = [
		{"name": "A", "width": 23.0, "points": parallel},
		{"name": "W", "width": 23.0, "points": [Vector2(-1600.0, 200.0), Vector2(-1550.0, 80.0), Vector2(-1500.0, 0.0)]},
		{"name": "E", "width": 23.0, "points": [Vector2(1600.0, 200.0), Vector2(1550.0, 80.0), Vector2(1500.0, 0.0)]},
	]
	for x: float in [-500.0, 0.0, 500.0]:
		taxiways.append({"name": "X", "width": 23.0, "points": [Vector2(x, 0.0), Vector2(x, 200.0)]})
	var gates: Array = []
	for i in GATE_X.size():
		taxiways.append({"name": "G", "width": 20.0, "points": [Vector2(GATE_X[i], 200.0), Vector2(GATE_X[i], 400.0)]})
		gates.append({"pos": Vector2(GATE_X[i], 400.0), "heading_deg": 0.0, "ref": str(i + 1)})
	return {
		"id": "TST", "name": "Chennai International Airport", "elevation_m": 16.0,
		"runways": [{"ref": "09/27", "width": 45.0, "length": 3000.0, "surface": "asphalt",
			"ends": [{"ident": "09", "threshold": THR_09, "heading_deg": 90.0, "displaced_m": 0.0},
				{"ident": "27", "threshold": THR_27, "heading_deg": 270.0, "displaced_m": 0.0}],
			"center_a": THR_09, "center_b": THR_27}],
		"taxiways": taxiways,
		"aprons": [], "gates": gates,
		"holding_points": [{"pos": Vector2(-1550.0, 80.0), "runway_ident": "09"}, {"pos": Vector2(1550.0, 80.0), "runway_ident": "27"}],
		"tower": {"pos": Vector2(0.0, 500.0)}, "windsocks": [],
	}


## The same field with a taxiway from the parallel taxiway north over the runway to a north
## apron at (-500, -300), for the runway-crossing tests.
static func airport_with_crossing() -> Dictionary:
	var ap := airport()
	(ap["taxiways"] as Array).append({"name": "N", "width": 23.0, "points": [Vector2(-500.0, 200.0), Vector2(-500.0, 0.0), Vector2(-500.0, -300.0)]})
	return ap


class Toy:
	extends RefCounted
	var a: AtcAircraft
	var route: Array[Vector2] = []
	var ri: int = 0
	var last_kind: StringName = &"-"
	## Distance before the threshold on the approach (m).
	var s: float = 0.0
	var climbing_out: bool = false
	var rolling: bool = false
	var landed: bool = false
	var touched: bool = false
	var went_around: bool = false
	var approach_speed: float = 70.0
	var rotate_speed: float = 75.0
	var accel: float = 2.5


static func toy(a: AtcAircraft) -> Toy:
	var t := Toy.new()
	t.a = a
	if a.type == &"light":
		t.approach_speed = 40.0
		t.rotate_speed = 30.0
		t.accel = 2.0
	return t


## An aircraft on the approach to `tower`'s runway in use, `s` metres out.
static func on_approach(tower: Tower, id: StringName, callsign: String, s: float, type: StringName = &"airliner") -> Toy:
	var a := AtcAircraft.make(id, callsign, &"ai", Vector3.ZERO, 0.0, 0.0, false, &"approach")
	a.type = type
	var t := toy(a)
	t.s = s
	t.a.speed = t.approach_speed
	place_on_approach(tower, t)
	return t


static func place_on_approach(tower: Tower, t: Toy) -> void:
	var e := tower.active.end_of(tower.active_runway)
	var thr := e["threshold"] as Vector2
	var hd := float(e["heading_deg"])
	var p := thr - AtcAircraft.heading_vector(hd) * t.s
	t.a.pos = Vector3(p.x, maxf(0.0, t.s * GLIDE), p.y)
	t.a.heading_deg = hd
	t.a.on_ground = false


static func _runway_heading(tower: Tower) -> float:
	return float(tower.active.end_of(tower.active_runway)["heading_deg"])


## One step of the toy mover by the aircraft's clearance.
static func step(t: Toy, tower: Tower, dt: float) -> void:
	var c := tower.clearance_for(t.a.id)
	var kind: StringName = c.get("kind", &"") as StringName
	var route: Array[Vector2] = []
	if c.has("route"):
		route.assign(c["route"] as Array)
	if kind != t.last_kind or route != t.route:
		t.last_kind = kind
		t.route = route
		t.ri = 0
	var a := t.a
	if not a.on_ground:
		_fly(t, tower, kind, c, dt)
		return
	match kind:
		&"cleared_land":
			_decelerate(t, dt, 0.0)
		&"cleared_takeoff":
			if not t.rolling and not t.route.is_empty() and a.flat().distance_to(t.route[0]) > 60.0:
				_taxi(t, dt, TAXI_SPEED)
			else:
				t.rolling = true
				a.heading_deg = _runway_heading(tower)
				a.speed += t.accel * dt
				_advance(a, dt)
				if a.speed >= t.rotate_speed:
					a.on_ground = false
					t.climbing_out = true
		&"taxi_via", &"vacated":
			t.rolling = false
			var v := TAXI_SPEED
			if tower.active.contains(a.flat()) and not t.route.is_empty():
				_steer(t)
				if a.flat().distance_to(t.route[t.ri]) > 80.0:
					v = RUNWAY_TAXI_SPEED
			if a.speed > v + 0.5:
				_decelerate(t, dt, v)
				_steer(t)
			else:
				_taxi(t, dt, v)
		&"line_up":
			_taxi(t, dt, LINE_UP_SPEED)
			if a.speed == 0.0:
				a.heading_deg = _runway_heading(tower)
		_:
			t.rolling = false
			_decelerate(t, dt, 0.0)


static func _fly(t: Toy, tower: Tower, kind: StringName, c: Dictionary, dt: float) -> void:
	var a := t.a
	if kind in [&"go_around", &"handoff", &"cleared_takeoff", &"hold_position", &"taxi_via"] or (t.climbing_out and kind != &"continue_approach"):
		if kind == &"go_around" and not t.climbing_out:
			t.went_around = true
		t.climbing_out = true
		_advance(a, dt)
		a.pos.y = minf(a.pos.y + 7.0 * dt, 400.0)
		return
	if t.climbing_out and kind == &"continue_approach":
		# Back from the circuit: re-join the approach.
		t.climbing_out = false
		t.s = REJOIN
	a.speed = t.approach_speed
	var holding := kind == &"continue_approach" and float(c.get("delay_s", 0.0)) > 1.0
	if not holding:
		t.s -= a.speed * dt
	if t.s <= 0.0 and kind == &"cleared_land":
		t.s = 0.0
		place_on_approach(tower, t)
		a.pos.y = 0.0
		a.on_ground = true
		t.touched = true
		return
	if t.s <= 0.0:
		# Over the runway without a clearance: keep flying level; the tower sends it round.
		_advance(a, dt)
		return
	place_on_approach(tower, t)


static func _advance(a: AtcAircraft, dt: float) -> void:
	var f := a.forward() * a.speed * dt
	a.pos.x += f.x
	a.pos.z += f.y


static func _decelerate(t: Toy, dt: float, to: float) -> void:
	t.a.speed = maxf(to, t.a.speed - 3.0 * dt)
	_advance(t.a, dt)


static func _steer(t: Toy) -> void:
	if t.route.is_empty():
		return
	while t.ri < t.route.size() - 1 and t.a.flat().distance_to(t.route[t.ri]) < 2.0:
		t.ri += 1
	var d := t.route[t.ri] - t.a.flat()
	if d.length() > 0.5:
		t.a.heading_deg = AtcAircraft.heading_of(d)


static func _taxi(t: Toy, dt: float, v: float) -> void:
	var a := t.a
	if t.route.is_empty():
		a.speed = 0.0
		return
	var budget := v * dt
	while budget > 0.0:
		var target := t.route[t.ri]
		var d := target - a.flat()
		var dist := d.length()
		if dist <= budget:
			a.pos.x = target.x
			a.pos.z = target.y
			budget -= dist
			if dist > 0.01:
				a.heading_deg = AtcAircraft.heading_of(d)
			if t.ri < t.route.size() - 1:
				t.ri += 1
			else:
				a.speed = 0.0
				return
		else:
			a.heading_deg = AtcAircraft.heading_of(d)
			var m := d / dist * budget
			a.pos.x += m.x
			a.pos.z += m.y
			budget = 0.0
	a.speed = v

