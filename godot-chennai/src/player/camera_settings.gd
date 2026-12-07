class_name CameraSettings
extends RefCounted
## The player's camera choices (G-1206; the Kerb Stripe settings' Camera tab), read by
## `FollowCamera` every frame: the field of view, the chase distance, how softly the view follows
## and how hard impacts shake it. The defaults are the camera as it was tuned (60°, 100 %, the
## follow rate 14/s, full shake), so nothing changes until the player moves a slider. Pure data and
## persistence, saved in the save file's section `chennai-camera-v1`.

signal changed

const SECTION := "chennai-camera-v1"
const VERSION := 1
const FOV_MIN := 55.0
const FOV_MAX := 100.0
const FOV_DEFAULT := 60.0
const DISTANCE_MIN := 0.6
const DISTANCE_MAX := 1.4
## Smoothing 0..1: 0.4 is the tuned follow (rate x1); 0 snappier (x1.4), 1 softest (x0.4).
const SMOOTHING_DEFAULT := 0.4
## Screen shake: Off, Low, Full.
const SHAKE_LEVELS: Array[float] = [0.0, 0.5, 1.0]
const SHAKE_FULL := 2

var fov: float = FOV_DEFAULT
## Multiplier on the chase distance.
var distance: float = 1.0
var smoothing: float = SMOOTHING_DEFAULT
var shake: int = SHAKE_FULL
var path: String = SaveStore.DEFAULT_PATH

static var _shared: CameraSettings = null


static func shared() -> CameraSettings:
	if _shared == null:
		_shared = CameraSettings.new()
		_shared.load_saved()
	return _shared


static func use_shared(s: CameraSettings) -> void:
	_shared = s


## The follow rate's multiplier for `smoothing`.
func follow_k() -> float:
	return 1.4 - clampf(smoothing, 0.0, 1.0)


## 0..1: how much of an impact's shake shows.
func shake_k() -> float:
	return SHAKE_LEVELS[clampi(shake, 0, SHAKE_LEVELS.size() - 1)]


func set_fov(v: float) -> void:
	fov = clampf(v, FOV_MIN, FOV_MAX)
	_commit()


func set_distance(v: float) -> void:
	distance = clampf(v, DISTANCE_MIN, DISTANCE_MAX)
	_commit()


func set_smoothing(v: float) -> void:
	smoothing = clampf(v, 0.0, 1.0)
	_commit()


func set_shake(i: int) -> void:
	shake = clampi(i, 0, SHAKE_LEVELS.size() - 1)
	_commit()


func to_dict() -> Dictionary:
	return {"version": VERSION, "fov": fov, "distance": distance, "smoothing": smoothing, "shake": shake}


func from_dict(d: Dictionary) -> void:
	fov = clampf(_num(d, "fov", FOV_DEFAULT), FOV_MIN, FOV_MAX)
	distance = clampf(_num(d, "distance", 1.0), DISTANCE_MIN, DISTANCE_MAX)
	smoothing = clampf(_num(d, "smoothing", SMOOTHING_DEFAULT), 0.0, 1.0)
	shake = clampi(int(_num(d, "shake", float(SHAKE_FULL))), 0, SHAKE_LEVELS.size() - 1)


static func _num(d: Dictionary, key: String, fallback: float) -> float:
	var v: Variant = d.get(key, fallback)
	return float(v) if (v is float or v is int) else fallback


func load_saved() -> void:
	var v: Variant = SaveStore.new(path).read().section(SECTION)
	if v is Dictionary:
		from_dict(v as Dictionary)


func save() -> void:
	var store := SaveStore.new(path).read()
	store.set_section(SECTION, to_dict())
	store.write()


func _commit() -> void:
	save()
	changed.emit()
