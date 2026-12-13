extends RefCounted
## AI traffic flown by toys for the air traffic control tests (not a test file): runs the tower and
## the scheduler, carries out the scheduler's spawn and despawn commands with the toy aircraft of
## `atc_fixture.gd`, and keeps the radio log, each line stamped with the tower's time (`t`).

const Fx := preload("res://tests/support/atc_fixture.gd")

var tower: Tower
var traffic: AiTraffic
var toys: Dictionary[StringName, Fx.Toy] = {}
## id -> &"inbound" or &"parked" (how it appeared), and when it appeared and went.
var spawned_as: Dictionary[StringName, StringName] = {}
var spawned_at: Dictionary[StringName, float] = {}
var despawned_at: Dictionary[StringName, float] = {}
var landed: Dictionary[StringName, bool] = {}
var went_around: Dictionary[StringName, bool] = {}
## id -> when it first taxied out.
var taxied_at: Dictionary[StringName, float] = {}
var radio: Array[Dictionary] = []
var commands: Array[Dictionary] = []


func _init(seed_value: int, cap: int) -> void:
	var ap := Fx.airport()
	tower = Tower.new(ap)
	tower.set_wind(90.0, 5.0)
	traffic = AiTraffic.new(ap, seed_value, cap)


func aircraft(extra: Array[AtcAircraft] = []) -> Array[AtcAircraft]:
	var out: Array[AtcAircraft] = []
	for id in toys:
		out.append(toys[id].a)
	out.append_array(extra)
	return out


func step(dt: float, extra: Array[AtcAircraft] = []) -> void:
	tower.update(dt, aircraft(extra))
	for cmd in traffic.update(dt, tower):
		commands.append(cmd)
		var id := cmd["id"] as StringName
		if cmd["op"] == &"spawn":
			var route: Array = cmd["route"]
			var p := route[0] as Vector3
			var a := AtcAircraft.make(id, str(cmd["callsign"]), &"ai", p, float(cmd["heading_deg"]), 0.0, cmd["phase"] == &"parked", cmd["phase"] as StringName)
			a.type = cmd["type"] as StringName
			var t := Fx.toy(a)
			if cmd["phase"] == &"inbound":
				t.s = Vector2(p.x, p.z).distance_to(tower.active.end_of(tower.active_runway)["threshold"] as Vector2)
				a.speed = t.approach_speed
			toys[id] = t
			spawned_as[id] = cmd["phase"] as StringName
			spawned_at[id] = tower.time
		else:
			toys.erase(id)
			despawned_at[id] = tower.time
	for id in toys:
		var t := toys[id]
		Fx.step(t, tower, dt)
		if t.touched:
			landed[id] = true
		if t.went_around:
			went_around[id] = true
		if not taxied_at.has(id) and tower.state_of(id) == &"taxi_out":
			taxied_at[id] = tower.time
	for m in tower.take_messages():
		m["t"] = tower.time
		radio.append(m)
