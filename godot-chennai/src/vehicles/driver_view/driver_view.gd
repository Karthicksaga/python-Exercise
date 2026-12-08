class_name DriverView
extends RefCounted
## The driver's view of one vehicle type (decision G-1100): where the eyes are, the lens, how far
## the head turns and whether a generic cockpit prop is needed. Read from
## `data/driver_views.json` (per kind, overridden per model id), placed from the type's own seat:
## the neck tipped by the seat pose's lean, the head held level on it (G-1145: the eyes
## `EYE_OVER_NECK` over the top of the neck and `eye_forward` ahead of it; tipping the whole
## `eye_above` by the lean put a leaning rider's eyes 0.17 m in front of the face), and in a closed
## body never closer than `roof_clear` under the roof liner (measured by `CabinCut` once the
## model is built, else the manifest's height).
##
## The resting look down (G-1145) is worked out from where the palms are, so both hands on the
## wheel or bars are in the frame: at least `tilt` from the data, more until the palms sit within
## `HANDS_IN` of the half frame below its centre, at most `max_tilt`; a rider whose hands are still
## below the frame then has the eyes moved back (inside the hidden head) until they are in, at most
## `MAX_PULL_BACK` and never behind `NECK_AHEAD` in front of the top of the neck. With a 70° lens
## the hatchback's palms were 37° under the eye line, 2° below the frame (the review's "one hand at
## the bottom edge"), the motorbike's 61°. `seat_lean` sits a driver up in this view (the autos).
##
## Frames: `eye` is in the chassis frame (like `VehicleType.driver`); the camera adds the model's
## own place (`VehicleModel.position`) to draw it.

const PATH := "res://src/vehicles/data/driver_views.json"
## The eyes over the top of the neck (the head kept level when the body leans), metres.
const EYE_OVER_NECK := 0.09
## The palms are kept within this share of the half frame below its centre (the HUD's speed
## readout and pedals cover the bottom edge).
const HANDS_IN := 0.72
## The most the eyes are moved back to bring the hands into the frame, metres.
const MAX_PULL_BACK := 0.3
## The eyes stay at least this far ahead of the top of the neck (metres): further back the camera
## saw the back of the driver's own neck and shoulders (tried: 0.3 m and 0.08 m behind it).
const NECK_AHEAD := 0.03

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
## The windows of a closed body start this far below the eyes (metres, `CabinCut`).
var belt: float = 1.0
## The share of the body's half width inside which glass is cut (`CabinCut`).
var inside_width: float = 0.92
## The torso's lean in this view (radians): the ride pose's, or the data's `seat_lean` when the
## driver sits up to see over the bars (the ported auto's 0.45 rad put the head over its handlebar,
## the hands out of any frame looking ahead; G-1145). `upright` when it differs.
var lean: float = 0.0
var upright: bool = false
## How far the eyes were moved back to bring the hands into the frame (metres; 0 for most).
var pulled_back: float = 0.0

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
	v.roll_share = float(s.get("roll", 0.0))
	v.near = float(s.get("near", 0.05))
	v.belt = float(s.get("belt", CabinCut.BELT_BELOW))
	v.inside_width = float(s.get("inside_width", CabinCut.INSIDE_WIDTH))
	v.upright = s.has("seat_lean")
	v.lean = float(s.get("seat_lean", t.pose.lean))
	var above := float(s.get("eye_above", 0.66))
	v.eye = eye_for(t, above, float(s.get("eye_forward", 0.09)), float(s.get("roof_clear", 0.14)), v.lean)
	v._fit_hands(t, float(s.get("tilt", 0.07)), float(s.get("max_tilt", 0.3)), above)
	var c := String(s.get("cockpit", "none"))
	if c == "auto":
		c = "car" if not t.pose.wheel_drawn and not t.leans else ""
	v.cockpit = "" if c == "none" else c
	_cache[id] = v
	return v


## Forgets cached views (a test that changes a type's pose).
static func clear_cache() -> void:
	_cache.clear()


## Takes what `cut` measured on `t`'s model (whose place in the chassis frame is `model_y` high):
## the eyes keep `roof_clear` under the liner and come down by the cut's `sight_drop` to see out
## under the roof's front edge (G-1145). Forgets the cached view so the next `of` uses it.
static func fit_to_cabin(t: VehicleType, cut: CabinCut, model_y: float) -> void:
	var clear := float(settings(t.kind, t.model).get("roof_clear", 0.14))
	var roof := cut.liner
	if cut.sight_drop > 0.0:
		roof = minf(roof, cut.eye.y - cut.sight_drop + clear)
	if roof < INF:
		t.cabin_roof = roof + model_y
	forget(t)


## Forgets `t`'s cached view (its roof liner was just measured).
static func forget(t: VehicleType) -> void:
	_cache.erase(t.get_instance_id())


## The eyes of `t`'s driver, chassis frame: the neck tipped by the seat's lean over the hips, the
## level head's eyes over and ahead of it; a closed body keeps them `roof_clear` under its liner
## (`VehicleType.cabin_roof` once measured, else the drawn top).
static func eye_for(t: VehicleType, above: float, forward: float, roof_clear: float, lean: float = NAN) -> Vector3:
	if is_nan(lean):
		lean = t.pose.lean
	var neck := above - EYE_OVER_NECK
	var e := t.driver + Vector3(0.0, neck * cos(lean) + EYE_OVER_NECK, -neck * sin(lean) - forward)
	if not t.leans and roof_clear > 0.0:
		var top := t.roof
		if t.cabin_roof > 0.0:
			top = t.cabin_roof if top <= 0.0 else minf(top, t.cabin_roof)
		if top <= 0.0:
			var box := t.spec.extent()
			top = box.end.y if box.size != Vector3.ZERO else INF
		e.y = minf(e.y, top - roof_clear)
	return e


## The palms at rest (right then left), chassis frame: the pose's right palm and its mirror
## across the steering hub.
static func palms(t: VehicleType) -> Array[Vector3]:
	var r := t.driver + t.pose.hand
	var l := t.driver + Vector3(2.0 * t.pose.hub.x - t.pose.hand.x, t.pose.hand.y, t.pose.hand.z)
	return [r, l]


## How far below the eye line `p` is seen from `from` looking straight ahead (radians).
static func angle_below(from: Vector3, p: Vector3) -> float:
	return atan2(from.y - p.y, maxf(0.001, from.z - p.z))


## The resting tilt and, if needed, the eyes moved back, so both palms are in the frame.
func _fit_hands(t: VehicleType, base_tilt: float, max_tilt: float, above: float) -> void:
	tilt = base_tilt
	if t.pose.hand == Vector3.ZERO:
		return
	var allowed := HANDS_IN * deg_to_rad(fov) * 0.5
	var worst := 0.0
	for p in palms(t):
		worst = maxf(worst, angle_below(eye, p))
	tilt = clampf(worst - allowed, base_tilt, maxf(base_tilt, max_tilt))
	if worst - tilt <= allowed:
		return
	# Still below the frame: the eyes go back (into the hidden head) until the palms are in.
	var want := tilt + allowed
	# Never out of the back of the head (the camera would see the driver's own back).
	var neck_len := above - EYE_OVER_NECK
	var limit := t.driver.z - neck_len * sin(lean) - NECK_AHEAD
	if closed(t) and t.spec.extent().size != Vector3.ZERO:
		limit = minf(limit, t.spec.extent().end.z - 0.1)
	var back := 0.0
	for p in palms(t):
		var need := (eye.y - p.y) / tan(want) - (eye.z - p.z)
		back = maxf(back, clampf(need, 0.0, MAX_PULL_BACK))
	var before := eye.z
	eye.z = maxf(eye.z, minf(eye.z + back, limit))
	pulled_back = eye.z - before


## True when `t`'s eye view must stay inside its body box (closed cabins and autos), else only over
## the footprint (two-wheelers, the open race car).
static func closed(t: VehicleType) -> bool:
	return not t.leans and t.kind != &"race"
