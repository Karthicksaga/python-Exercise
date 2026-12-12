class_name AiTraffic
extends RefCounted
## The airfield's AI traffic scheduler (airport contract Part C; decision G-2205). It decides when
## an AI aircraft appears, as an arrival on the extended centreline of the runway in use or as a
## departure parked at a free gate, gives arrivals a gate, keeps landed aircraft at the gate for a
## turnaround and then sends them out again, and takes aircraft away once the tower says they
## have gone. Pure data: `update` returns commands for the wiring to carry out with
## `PlaneAutopilot`; the aircraft's requests to the tower (landing, taxi) are made here, its other
## steps come from the tower. Deterministic for a seed.
##
## Commands: `{op: &"spawn"|&"despawn", id, type: &"light"|&"airliner", route: Array[Vector3],
## phase: &"inbound"|&"parked"|&"gone", callsign, heading_deg, gate}`. A spawn's route is where it
## starts and, for an arrival, the approach (entry, final fix, threshold, far threshold; world
## metres, y the height); the taxi and runway routes come from `Tower.clearance_for(id)`.
##
## Caps (owner's phone budget): 3 aircraft at once on phones and the Low preset, 4 on Medium, 6 on
## High. Every number is a game-design estimate.

const CAP_LOW := 3
const CAP_MEDIUM := 4
const CAP_HIGH := 6
## Seconds between spawn attempts (uniform between the two).
const SPAWN_MIN := 35.0
const SPAWN_MAX := 75.0
## The first aircraft appears soon after the airfield loads.
const FIRST_SPAWN_MAX := 10.0
const ARRIVAL_SHARE := 0.5
const AIRLINER_SHARE := 0.6
## Arrivals never appear closer together than this (s), and at most this many are in the air.
const ARRIVAL_MIN_GAP := 60.0
const MAX_AIRBORNE_ARRIVALS := 2
## Where arrivals appear: distance from the threshold along the extended centreline (m) and the
## glide path (deg). The final fix is where the approach turns into the final descent.
const ENTRY_AIRLINER := 9000.0
const ENTRY_LIGHT := 5000.0
const FINAL_FIX := 3000.0
const GLIDE_DEG := 3.0
## Seconds parked at the gate after landing before asking to taxi out, and a fresh departure's
## boarding time.
const TURNAROUND_MIN := 90.0
const TURNAROUND_MAX := 180.0
const BOARDING_MIN := 20.0
const BOARDING_MAX := 60.0
## A safety net: an aircraft alive this long is taken away when it is not on a runway (s).
const MAX_LIFE := 1500.0

var cap: int = CAP_LOW
var time: float = 0.0
var stats: Dictionary = {"arrivals": 0, "departures": 0, "despawned": 0, "turnarounds": 0}

var _rng: AiRandom
var _gates: Array[Dictionary] = []
var _field_y: float = 0.0
## id -> {type, role: &"arrival"|&"departure", gate: int, spawned_at, ready_at, asked_taxi}
var _active: Dictionary[StringName, Dictionary] = {}
var _gate_owner: Dictionary[int, StringName] = {}
var _next_spawn: float = 0.0
var _last_arrival: float = -1000.0
var _serial: int = 0


## `quality` &"low", &"medium" or &"high"; `mobile` (a phone) always uses the Low cap.
static func cap_for(quality: StringName, mobile: bool = false) -> int:
	if mobile:
		return CAP_LOW
	match quality:
		&"high":
			return CAP_HIGH
		&"medium":
			return CAP_MEDIUM
	return CAP_LOW


func _init(airport: Dictionary = {}, seed_value: int = 1, p_cap: int = CAP_LOW) -> void:
	_rng = AiRandom.new(seed_value)
	cap = p_cap
	_field_y = float(airport.get("field_y", 0.0))
	for g: Variant in airport.get("gates", []) as Array:
		if g is Dictionary:
			_gates.append(g as Dictionary)
	_next_spawn = _rng.next() * FIRST_SPAWN_MAX


func active_count() -> int:
	return _active.size()


func active_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	out.assign(_active.keys())
	return out


func role_of(id: StringName) -> StringName:
	return _active[id]["role"] as StringName if _active.has(id) else &""


func _range(lo: float, hi: float) -> float:
	return lo + (hi - lo) * _rng.next()


func update(dt: float, tower: Tower) -> Array[Dictionary]:
	time += dt
	var out: Array[Dictionary] = []
	for id: StringName in _active.keys():
		var rec := _active[id]
		var state := tower.state_of(id)
		var role := rec["role"] as StringName
		if state == &"gone" or (_gates.is_empty() and role == &"arrival" and state in [&"taxi_in", &"parked"]) or (time - float(rec["spawned_at"]) > MAX_LIFE and tower.lock_id != id and state not in [&"rollout", &"vacating", &"takeoff", &"cleared"]):
			out.append(_despawn(id))
			continue
		if role == &"arrival" and state == &"parked":
			# Landed and at the gate: turn round, then go out again as a departure.
			rec["role"] = &"departure"
			rec["ready_at"] = time + _range(TURNAROUND_MIN, TURNAROUND_MAX)
			rec["asked_taxi"] = false
			stats["turnarounds"] = int(stats["turnarounds"]) + 1
		elif role == &"departure" and not bool(rec["asked_taxi"]) and time >= float(rec["ready_at"]):
			rec["asked_taxi"] = true
			tower.request(id, &"taxi")
		elif role == &"departure" and bool(rec["asked_taxi"]) and int(rec["gate"]) >= 0 and state in [&"taxi_out", &"holding", &"lined_up", &"takeoff", &"departed"]:
			_gate_owner.erase(int(rec["gate"]))
			rec["gate"] = -1
	if time >= _next_spawn:
		_next_spawn = time + _range(SPAWN_MIN, SPAWN_MAX)
		if _active.size() < cap:
			var cmd := _spawn(tower)
			if not cmd.is_empty():
				out.append(cmd)
	return out


func _despawn(id: StringName) -> Dictionary:
	var rec := _active[id]
	if int(rec["gate"]) >= 0:
		_gate_owner.erase(int(rec["gate"]))
	_active.erase(id)
	stats["despawned"] = int(stats["despawned"]) + 1
	var none: Array[Vector3] = []
	return {"op": &"despawn", "id": id, "type": rec["type"], "route": none, "phase": &"gone", "callsign": "", "heading_deg": 0.0, "gate": ""}


func _free_gates() -> Array[int]:
	var out: Array[int] = []
	for i in _gates.size():
		if not _gate_owner.has(i):
			out.append(i)
	return out


func _airborne_arrivals(tower: Tower) -> int:
	var n := 0
	for id in _active:
		if _active[id]["role"] == &"arrival" and tower.state_of(id) in [&"", &"idle", &"queued", &"cleared", &"go_around"]:
			n += 1
	return n


func _spawn(tower: Tower) -> Dictionary:
	if tower.active == null:
		return {}
	var free := _free_gates()
	if free.is_empty() and not _gates.is_empty():
		return {}
	var arrival := _rng.next() < ARRIVAL_SHARE
	if _gates.is_empty():
		arrival = true
	elif arrival and (_airborne_arrivals(tower) >= MAX_AIRBORNE_ARRIVALS or time - _last_arrival < ARRIVAL_MIN_GAP):
		arrival = false
	var type := &"airliner" if _rng.next() < AIRLINER_SHARE else &"light"
	_serial += 1
	var id := StringName("ai_%d" % _serial)
	var callsign := AtcPhrases.callsign(int(_rng.next() * 97.0), 100 + int(_rng.next() * 900.0)) if type == &"airliner" else AtcPhrases.registration(_rng)
	var gate_i := -1
	if not free.is_empty():
		gate_i = free[int(_rng.next() * free.size()) % free.size()]
		_gate_owner[gate_i] = id
	var gate_pos := Vector2.INF
	var gate_ref := ""
	var gate_heading := 0.0
	if gate_i >= 0:
		gate_pos = _gates[gate_i].get("pos", Vector2.ZERO) as Vector2
		gate_ref = str(_gates[gate_i].get("ref", ""))
		gate_heading = float(_gates[gate_i].get("heading_deg", 0.0))
	var route: Array[Vector3] = []
	var phase := &"parked"
	var heading := gate_heading
	if arrival:
		var ident := tower.active_runway
		var end := tower.active.end_of(ident)
		var thr := end["threshold"] as Vector2
		heading = float(end["heading_deg"])
		var fwd := AtcAircraft.heading_vector(heading)
		var far := tower.active.far_end_of(ident)["threshold"] as Vector2
		var entry_d := ENTRY_AIRLINER if type == &"airliner" else ENTRY_LIGHT
		var slope := tan(deg_to_rad(GLIDE_DEG))
		var entry := thr - fwd * entry_d
		var fix := thr - fwd * FINAL_FIX
		route = [Vector3(entry.x, _field_y + entry_d * slope, entry.y), Vector3(fix.x, _field_y + FINAL_FIX * slope, fix.y), Vector3(thr.x, _field_y, thr.y), Vector3(far.x, _field_y, far.y)]
		phase = &"inbound"
		_last_arrival = time
		stats["arrivals"] = int(stats["arrivals"]) + 1
		if gate_i >= 0:
			tower.assign_gate(id, gate_pos, gate_ref)
		tower.request(id, &"landing")
		_active[id] = {"type": type, "role": &"arrival", "gate": gate_i, "spawned_at": time, "ready_at": INF, "asked_taxi": false}
	else:
		route = [Vector3(gate_pos.x, _field_y, gate_pos.y)]
		stats["departures"] = int(stats["departures"]) + 1
		_active[id] = {"type": type, "role": &"departure", "gate": gate_i, "spawned_at": time, "ready_at": time + _range(BOARDING_MIN, BOARDING_MAX), "asked_taxi": false}
	return {"op": &"spawn", "id": id, "type": type, "route": route, "phase": phase, "callsign": callsign, "heading_deg": heading, "gate": gate_ref}
