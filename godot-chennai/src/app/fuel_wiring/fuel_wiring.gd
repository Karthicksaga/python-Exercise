class_name FuelWiring
extends Node
## Petrol in the game (G-1711), composition glue between `Driving` (the vehicle the player drives),
## the rules (`FuelTank`), the bunks (`PetrolBunks`, drawn and sold by `ShopsLayer`) and the driving
## HUD (`FuelGauge` on the speed plate):
## - each vehicle the player drives gets a tank the first time (a street vehicle is a quarter to most
##   full, stable per vehicle) and keeps it for the session; driving burns it by distance;
## - low (15 %): the gauge turns amber, a toast once, and the line under the plate names the nearest
##   bunk's distance with an arrow; empty: the engine stops pulling (`throttle` cut after `Driving`
##   set it), the vehicle can still be pushed at walking pace by holding GAS, and the ways out are
##   offered: POUR CAN with a 5 L can in the bag, the nearest bunk, or GET OUT and take another;
## - at a bunk, slow on its forecourt, the PETROL button opens the bunk's panel;
## - on foot beside the last vehicle with a can in the bag, ACTION pours it in.
## Only cars, two-wheelers and autos use petrol; buses, the ambulance and the rest never run dry.

## Runs after `Driving` (-10) has set the controls and before the physics step applies them.
const PRIORITY := -5
## A bunk's PETROL button shows below this speed, m/s.
const STOP_SPEED := 1.5
## ACTION pours a can into the last vehicle within this distance, metres.
const POUR_REACH := 3.5
## Vehicle kinds by petrol class (`VehicleType.kind`).
const CLASS_OF_KIND: Dictionary[StringName, StringName] = {
	&"car": &"car", &"saloon": &"car", &"suv": &"car", &"coupe": &"car", &"race": &"car",
	&"bike": &"two_wheeler", &"auto": &"auto",
}

var driving: Driving
var controls: DrivingControls
var shops: ShopsLayer
var bunks: PetrolBunks
var gauge: FuelGauge
## The bag (the places' basket) and the HUD toast, set by the composition root.
var bag_of: Callable = func() -> PlaceShop: return null
var save_path: String = SaveStore.DEFAULT_PATH
var active: bool = true
## Vehicle instance id → its tank, and the vehicle (weak).
var tanks: Dictionary[int, FuelTank] = {}
var _vehicles: Dictionary[int, WeakRef] = {}
var _last: WeakRef = null
var _warned_low: Dictionary[int, bool] = {}
var stats: Dictionary = {"burnt": 0.0, "emptied": 0, "pushed": 0.0, "poured": 0.0}


static func make(drive: Driving, hud: DrivingControls, layer: ShopsLayer, petrol: PetrolBunks) -> FuelWiring:
	var w := FuelWiring.new()
	w.name = "FuelWiring"
	w.driving = drive
	w.controls = hud
	w.shops = layer
	w.bunks = petrol
	w.process_physics_priority = PRIORITY
	if hud != null and hud.readout != null:
		w.gauge = FuelGauge.new()
		hud.readout.add_child(w.gauge)
		w.gauge.petrol_pressed.connect(w._on_petrol)
		w.gauge.pour_pressed.connect(w.pour_can)
	if layer != null:
		layer.fuel_space = w.space_here
		layer.fuel_pour = w.pour_here
	return w


static func class_of(v: Vehicle) -> StringName:
	if v == null or v.type == null or v.type.siren or (v.variant != null and v.variant.siren):
		return &""  # police and other siren vehicles are fuelled by their service
	return CLASS_OF_KIND.get(v.type.kind, &"")


## The tank of a vehicle (made the first time it is asked for), or null when it uses no petrol.
func tank_of(v: Vehicle) -> FuelTank:
	if v == null:
		return null
	var key := v.get_instance_id()
	if tanks.has(key):
		return tanks[key]
	var t := FuelTank.make(class_of(v), FuelTank.found_share(hash(String(v.id)) if v.id != &"" else key))
	if t != null:
		tanks[key] = t
		_vehicles[key] = weakref(v)
	return t


## The vehicle driven now (null on foot).
func vehicle() -> Vehicle:
	if driving == null or driving.mode() != &"driving":
		return null
	return driving.vehicle


func _physics_process(dt: float) -> void:
	if not active:
		return
	var v := vehicle()
	if v == null:
		return
	_last = weakref(v)
	var t := tank_of(v)
	if t == null:
		return
	var speed := v.planar_velocity().length()
	var before := t.litres
	if t.burn(speed * dt, dt):
		stats["emptied"] = int(stats["emptied"]) + 1
		_say(Tr.t("fuel.empty_toast"))
	stats["burnt"] = float(stats["burnt"]) + (before - t.litres)
	if t.is_low() and not t.is_empty() and not _warned_low.get(v.get_instance_id(), false):
		_warned_low[v.get_instance_id()] = true
		_say(Tr.t("fuel.low_toast"))
	elif not t.is_low():
		_warned_low.erase(v.get_instance_id())
	if t.is_empty():
		push_limit(v, speed)
		stats["pushed"] = float(stats["pushed"]) + speed * dt


## An empty engine pulls no more: the vehicle moves only as fast as someone pushing it.
static func push_limit(v: Vehicle, speed: float) -> void:
	if speed >= FuelTank.PUSH_SPEED:
		v.throttle = 0.0
	else:
		v.throttle = clampf(v.throttle, -0.35, 0.35)


func _process(_dt: float) -> void:
	if gauge == null:
		return
	var v := vehicle()
	var t := tank_of(v) if v != null else null
	if t == null:
		gauge.visible = false
		return
	gauge.visible = true
	var here := WorldOrigin.to_world(v.global_position)
	var at_bunk := bunks != null and bunks.at_point(here, 1.0) != null and v.planar_velocity().length() < STOP_SPEED
	var can := _bag() != null and _bag().count("petrol_can") > 0 and t.space() > 0.5 and t.is_low()
	var line := ""
	var to := NAN
	if t.is_low() and not at_bunk:
		var b := bunks.nearest(here) if bunks != null else null
		if t.is_empty():
			line = Tr.t("fuel.empty_line")
		elif b != null:
			line = Tr.t("fuel.low_line", [snappedf(b.at.distance_to(here) / 1000.0, 0.1)])
		if b != null:
			to = bearing_to(v, b.at)
	gauge.show_state(t.share(), t.is_low(), t.is_empty(), line, to, at_bunk, can)


## Radians from the vehicle's heading to a world point, clockwise (for the arrow, screen up = ahead).
static func bearing_to(v: Node3D, target: Vector2) -> float:
	var here := WorldOrigin.to_world(v.global_position)
	var fwd3 := -v.global_transform.basis.z
	var fwd := Vector2(fwd3.x, fwd3.z).normalized()
	var to := (target - here).normalized()
	return atan2(fwd.cross(to), fwd.dot(to))


func _bag() -> PlaceShop:
	return bag_of.call() as PlaceShop


func _say(text: String) -> void:
	if controls != null:
		controls.show_toast(text)


func _on_petrol() -> void:
	var v := vehicle()
	if v == null or bunks == null or shops == null:
		return
	var b := bunks.at_point(WorldOrigin.to_world(v.global_position), 1.0)
	if b != null:
		shops.open_bunk(b)


## The vehicle a bunk fills now: the one driven, else the last one if it stands within 12 m.
func vehicle_here() -> Vehicle:
	var v := vehicle()
	if v != null:
		return v
	var last := _last.get_ref() as Vehicle if _last != null else null
	if last == null or driving == null or driving.rider == null:
		return null
	var body := driving.rider.body as Node3D if driving.rider != null else null
	if body != null and body.global_position.distance_to(last.global_position) <= 12.0:
		return last
	return null


## Room in the tank of the vehicle being filled (litres), or -1 when there is none here.
func space_here() -> float:
	var t := tank_of(vehicle_here())
	return t.space() if t != null else -1.0


## Pours petrol into the vehicle being filled: the litres that went in.
func pour_here(litres: float) -> float:
	var t := tank_of(vehicle_here())
	if t == null:
		return 0.0
	var added := t.fill(litres)
	stats["poured"] = float(stats["poured"]) + added
	return added


## POUR CAN: a can from the bag into the vehicle being filled. True when poured.
func pour_can() -> bool:
	var t := tank_of(vehicle_here())
	var bag := _bag()
	if t == null or bag == null or shops == null or shops.catalog == null or t.space() < 0.5:
		return false
	var effect := ShopRules.use(shops.catalog, bag, "petrol_can")
	if effect.is_empty():
		return false
	var added := t.fill(float(effect.get("fuel", 0.0)))
	stats["poured"] = float(stats["poured"]) + added
	bag.save(save_path)
	_say(Tr.t("fuel.poured", [snappedf(added, 0.1)]))
	return true


## The ACTION button (on foot): POUR PETROL into the last vehicle with a can in the bag.
func offer() -> Variant:
	if not active or vehicle() != null or _last == null:
		return null
	var last := _last.get_ref() as Vehicle
	var t := tank_of(last)
	var bag := _bag()
	if last == null or t == null or bag == null or bag.count("petrol_can") <= 0 or t.space() < 0.5 or not t.is_low():
		return null
	var body := driving.rider.body as Node3D if driving != null and driving.rider != null else null
	if body == null:
		return null
	var d := body.global_position.distance_to(last.global_position)
	if d > POUR_REACH:
		return null
	return ActionCandidate.make(Tr.t("fuel.pour"), ActionContext.P_TALK - 1, d, func() -> void: pour_can())
