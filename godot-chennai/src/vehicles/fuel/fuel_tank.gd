class_name FuelTank
extends RefCounted
## Petrol in a vehicle (G-1710): how much is in the tank, how fast driving uses it, the low warning
## and empty. Pure logic, no nodes.
##
## Game scale, not real: a full tank runs `range_km` of driving (a car about 18 km, a real one
## 500 km) so that petrol bunks matter in play; the idling engine sips a little. Only cars, two-
## wheelers and autos use petrol (`FuelTank.for_kind` returns null for buses, police and the rest,
## which never run dry).

## Below this share of the tank the gauge warns.
const LOW := 0.15
## Litres an idling engine uses a minute.
const IDLE_PER_MIN := 0.02
## Pushing an empty vehicle: the most it moves, m/s (walking pace).
const PUSH_SPEED := 1.3

## Tank size (litres) and the game range of a full tank (km) by vehicle class.
const CLASSES: Dictionary[StringName, Vector2] = {
	&"two_wheeler": Vector2(10.0, 14.0),
	&"auto": Vector2(8.0, 12.0),
	&"car": Vector2(35.0, 18.0),
}

var vehicle_class: StringName = &"car"
var capacity: float = 35.0
var litres: float = 35.0
var range_km: float = 18.0


static func make(cls: StringName, start_share: float = 1.0) -> FuelTank:
	if not CLASSES.has(cls):
		return null
	var t := FuelTank.new()
	t.vehicle_class = cls
	t.capacity = CLASSES[cls].x
	t.range_km = CLASSES[cls].y
	t.litres = t.capacity * clampf(start_share, 0.0, 1.0)
	return t


## How full a vehicle found on the street is: between a quarter and most of the tank, stable per id.
static func found_share(id: int) -> float:
	var h := ((id + 1711) * 2654435761) & 0xffffffff
	h = ((h ^ (h >> 15)) * 2246822519) & 0xffffffff
	return 0.25 + 0.6 * float(h ^ (h >> 13)) / 4294967296.0


## Litres used per metre driven.
func per_metre() -> float:
	return capacity / (range_km * 1000.0)


## Uses petrol for `metres` driven with the engine on and `dt` seconds of running. Returns true the
## step the tank runs dry.
func burn(metres: float, dt: float) -> bool:
	if litres <= 0.0:
		return false
	litres = maxf(0.0, litres - maxf(0.0, metres) * per_metre() - IDLE_PER_MIN * dt / 60.0)
	return litres <= 0.0


func share() -> float:
	return litres / capacity if capacity > 0.0 else 0.0


func is_low() -> bool:
	return share() <= LOW


func is_empty() -> bool:
	return litres <= 0.0


## Room left, litres.
func space() -> float:
	return maxf(0.0, capacity - litres)


## Pours up to `amount` litres in; returns the litres that went in.
func fill(amount: float) -> float:
	var added := clampf(amount, 0.0, space())
	litres += added
	return added


## Kilometres left at the game rate.
func km_left() -> float:
	return litres / per_metre() / 1000.0 if per_metre() > 0.0 else 0.0


func to_save() -> Dictionary:
	return {"class": String(vehicle_class), "litres": litres}


static func from_save(d: Dictionary) -> FuelTank:
	var t := make(StringName(str(d.get("class", ""))), 0.0)
	if t != null:
		t.litres = clampf(float(d.get("litres", 0.0)), 0.0, t.capacity)
	return t
