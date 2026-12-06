class_name DriverView
extends RefCounted
## The driver's view of one vehicle type (decision G-1100): where the eyes are, the lens, how far
## the head turns and whether a generic cockpit prop is needed. Read from
## `data/driver_views.json` (per kind, overridden per model id), placed from the type's own seat:
## the eyes `eye_above` over the hip joints tipped by the seat pose's lean, `eye_forward` ahead of
## the head's centre, and in a closed body never closer than `roof_clear` under the roof.
##
## Frames: `eye` is in the chassis frame (like `VehicleType.driver`); the camera adds the model's
## own place (`VehicleModel.position`) to draw it.

const PATH := "res://src/vehicles/data/driver_views.json"

## The eyes, chassis frame (x right, y up, z back).
var eye: Vector3 = Vector3.ZERO
## Vertical field of view, degrees; the look stick's reach either way (yaw) and up/down (radians);
## the resting look down; the share of a two-wheeler's bank the view takes; the near plane.
var fov: float = 70.0
var yaw_limit: float = 1.4
var pitch_up: float = 0.35
var pitch_down: float = 0.55
var tilt: float = 0.07
var roll_share: float = 0.0
var near: float = 0.05
## "car", "van" or "" (none): the generic dashboard and wheel the view adds (`CockpitProp`).
var cockpit: String = ""

static var _data: Dictionary = {}
static var _cache: Dictionary = {}


static func _load() -> Dictionary:
	if _data.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		_data = parsed if parsed is Dictionary else {"kinds": {}}
	return _data


## The settings for `kind` overridden by `model`'s (raw, as in the JSON).
static func settings(kind: StringName, model: String) -> Dictionary:
	var d := _load()
	var kinds: Dictionary = d.get("kinds", {})
	var out: Dictionary = (kinds.get(String(kind), kinds.get("car", {})) as Dictionary).duplicate()
	var models: Dictionary = d.get("models", {})
	if models.has(model):
		out.merge(models[model] as Dictionary, true)
	return out


## The train cab's settings (the railway's driver view).
static func train_settings() -> Dictionary:
	return _load().get("train", {}) as Dictionary


## The view of a vehicle type (cached per type).
static func of(t: VehicleType) -> DriverView:
	var id := t.get_instance_id()
	if _cache.has(id):
		return _cache[id]
	var v := DriverView.new()
	var s := settings(t.kind, t.model)
	v.fov = float(s.get("fov", 70.0))
	v.yaw_limit = float(s.get("yaw", 1.4))
	v.pitch_up = float(s.get("up", 0.35))
	v.pitch_down = float(s.get("down", 0.55))
	v.tilt = float(s.get("tilt", 0.07))
	v.roll_share = float(s.get("roll", 0.0))
	v.near = float(s.get("near", 0.05))
	v.eye = eye_for(t, float(s.get("eye_above", 0.66)), float(s.get("eye_forward", 0.09)), float(s.get("roof_clear", 0.14)))
	var c := String(s.get("cockpit", "none"))
	if c == "auto":
		c = "car" if not t.pose.wheel_drawn and not t.leans else ""
	v.cockpit = "" if c == "none" else c
	_cache[id] = v
	return v


## Forgets cached views (a test that changes a type's pose).
static func clear_cache() -> void:
	_cache.clear()


## The eyes of `t`'s driver, chassis frame: over the hips, tipped by the seat's lean, ahead of the
## head's centre; a closed body keeps them `roof_clear` under its top.
static func eye_for(t: VehicleType, above: float, forward: float, roof_clear: float) -> Vector3:
	var lean := t.pose.lean
	var e := t.driver + Vector3(0.0, above * cos(lean), -above * sin(lean) - forward)
	if not t.leans and roof_clear > 0.0:
		var top := t.roof
		if top <= 0.0:
			var box := t.spec.extent()
			top = box.end.y if box.size != Vector3.ZERO else INF
		e.y = minf(e.y, top - roof_clear)
	return e


## True when `t`'s eye view must stay inside its body box (closed cabins and autos), else only over
## the footprint (two-wheelers, the open race car).
static func closed(t: VehicleType) -> bool:
	return not t.leans and t.kind != &"race"
