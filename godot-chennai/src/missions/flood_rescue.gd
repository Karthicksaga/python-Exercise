class_name FloodRescue
extends RefCounted
## Flood rescue (decision G-1432): pure rules. When the rivers overflow, people in the flooded low
## areas near the player call for help (SOS sites, set by the app from the flood's areas); the
## player brings a high vehicle (one that wades waist-deep: a bus, an ambulance, an SUV), stops
## beside a site to take people aboard up to its seats, and drives them to a relief camp on high
## ground, earning REWARD a person. The target is always the nearest site with people while there
## is room aboard, else the nearest camp.

const PICKUP_REACH := 12.0
const DROP_REACH := 20.0
## Slower than this (m/s) counts as stopped.
const STOP_SPEED := 2.5
const REWARD := 250
## Seats for rescued people by vehicle kind; kinds not listed cannot rescue (too low: the water
## would flood them on the way).
const SEATS: Dictionary[StringName, int] = {&"bus": 8, &"ambulance": 4, &"suv": 4}

class Site:
	extends RefCounted
	var id: String = ""
	var position: Vector2 = Vector2.ZERO
	var people: int = 0

var sites: Array[Site] = []
var camps: PackedVector2Array = PackedVector2Array()
var onboard: int = 0
var saved: int = 0


static func seats(kind: StringName) -> int:
	return SEATS.get(kind, 0)


## Adds an SOS site unless one with the same id is open; returns true when added.
func add_site(id: String, at: Vector2, people: int) -> bool:
	for s in sites:
		if s.id == id:
			return false
	var site := Site.new()
	site.id = id
	site.position = at
	site.people = maxi(people, 1)
	sites.append(site)
	return true


func set_camps(points: PackedVector2Array) -> void:
	camps = points


## The water has gone down: the calls end (people already aboard can still be taken to a camp).
func close_sites() -> void:
	sites.clear()


func waiting() -> int:
	var n := 0
	for s in sites:
		n += s.people
	return n


## What to drive to now: {kind: "sos" | "camp", position, people} or {} when nothing.
func target(at: Vector2, capacity: int) -> Dictionary:
	if onboard < capacity:
		var best: Site = null
		for s in sites:
			if s.people > 0 and (best == null or s.position.distance_squared_to(at) < best.position.distance_squared_to(at)):
				best = s
		if best != null:
			return {"kind": "sos", "position": best.position, "people": best.people, "id": best.id}
	if onboard > 0 and not camps.is_empty():
		var c := camps[0]
		for p in camps:
			if p.distance_squared_to(at) < c.distance_squared_to(at):
				c = p
		return {"kind": "camp", "position": c, "people": onboard}
	return {}


## One look from the player (world position, speed, seats of the vehicle; 0 on foot or in a low
## vehicle). Returns {} or {type: "picked", count, id} / {type: "saved", count, reward}.
func step(at: Vector2, speed: float, capacity: int) -> Dictionary:
	if capacity <= 0 or absf(speed) > STOP_SPEED:
		return {}
	if onboard > 0:
		for c in camps:
			if c.distance_to(at) <= DROP_REACH:
				var n := onboard
				saved += n
				onboard = 0
				return {"type": "saved", "count": n, "reward": n * REWARD}
	for s in sites:
		if s.people > 0 and s.position.distance_to(at) <= PICKUP_REACH and onboard < capacity:
			var take := mini(s.people, capacity - onboard)
			s.people -= take
			onboard += take
			if s.people == 0:
				sites.erase(s)
			return {"type": "picked", "count": take, "id": s.id}
	return {}
