class_name GraphicsChoices
extends RefCounted
## The player's own graphics choices on top of the quality level (G-1207; the Kerb Stripe settings'
## Graphics tab): frame-rate cap, shadows, 3D resolution scale, draw distance, traffic and
## pedestrian density, and the phone's battery saver. Each is "the level's" until set, so a level
## still means what it says and the benchmark measures the levels as they are.
## `QualitySettings.current()` passes the level's values through `apply_to`, so everything that
## applies a level (`PerfWiring.apply`: the viewport, the engine, the sun, the streamer, the street
## life caps) applies these too; the settings wiring re-emits `QualitySettings.changed` when one
## moves, so it applies at once. A choice can only lower a level's cost except where the player
## asks for more (shadows Full, Unlimited frames, 100 % resolution on Low).
## Saved in the save file's own section `chennai-graphics-v1`.

signal changed

const SECTION := "chennai-graphics-v1"
const VERSION := 1
## The Frame-rate cap row: the level's, 30, 45, 60, unlimited (-1).
const FPS_CAPS: Array[int] = [0, 30, 45, 60, -1]

## 0: the level's resolution; else the 3D resolution scale (0.5..1).
var res_scale: float = 0.0
## 0: the level's frame cap; -1 unlimited; else that many frames a second.
var fps_cap: int = 0
## -1: the level's shadows; 0 off, 1 near (28 m at most), 2 full (60 m, soft, 2048).
var shadow_mode: int = -1
## Multipliers on the level's draw distance (streaming and fog), traffic and people (0..1).
var draw_k: float = 1.0
var traffic_k: float = 1.0
var walkers_k: float = 1.0
## Phones: at most 30 frames a second whatever else is chosen.
var battery_saver: bool = false
var path: String = SaveStore.DEFAULT_PATH

static var _shared: GraphicsChoices = null


static func shared() -> GraphicsChoices:
	if _shared == null:
		_shared = GraphicsChoices.new()
		_shared.load_saved()
	return _shared


static func use_shared(g: GraphicsChoices) -> void:
	_shared = g


## True when nothing is chosen (the level as it is).
func is_default() -> bool:
	return res_scale <= 0.0 and fps_cap == 0 and shadow_mode < 0 and draw_k >= 0.999 and traffic_k >= 0.999 and walkers_k >= 0.999 and not battery_saver


## `v` (a level's values, a copy) with the choices applied.
func apply_to(v: Dictionary) -> Dictionary:
	if is_default():
		return v
	if res_scale > 0.0:
		v["scale"] = clampf(res_scale, 0.5, 1.0)
	match shadow_mode:
		0:
			v["shadows"] = false
		1:
			v["shadows"] = true
			v["shadow_distance"] = minf(float(v["shadow_distance"]), 28.0)
			v["shadow_size"] = mini(int(v["shadow_size"]), 1024)
			v["soft_shadows"] = false
		2:
			v["shadows"] = true
			v["shadow_distance"] = maxf(float(v["shadow_distance"]), 60.0)
			v["shadow_size"] = maxi(int(v["shadow_size"]), 2048)
			v["soft_shadows"] = true
	if draw_k < 0.999:
		for k: String in ["load_distance", "unload_distance", "near_distance", "fog_far", "camera_far"]:
			v[k] = float(v[k]) * clampf(draw_k, 0.4, 1.0)
	if traffic_k < 0.999:
		v["traffic"] = roundi(float(v["traffic"]) * clampf(traffic_k, 0.0, 1.0))
	if walkers_k < 0.999:
		var k := clampf(walkers_k, 0.0, 1.0)
		v["walkers"] = roundi(float(v["walkers"]) * k)
		v["figures"] = roundi(float(v["figures"]) * k)
		v["crowd"] = float(v["crowd"]) * k
	if fps_cap != 0:
		v["max_fps"] = 0 if fps_cap < 0 else fps_cap
	if battery_saver and (int(v["max_fps"]) == 0 or int(v["max_fps"]) > 30):
		v["max_fps"] = 30
	return v


func set_res_scale(v: float) -> void:
	res_scale = 0.0 if v <= 0.0 else clampf(v, 0.5, 1.0)
	_commit()


func set_fps_cap(v: int) -> void:
	fps_cap = v if FPS_CAPS.has(v) else 0
	_commit()


func set_shadow_mode(m: int) -> void:
	shadow_mode = clampi(m, -1, 2)
	_commit()


func set_draw_k(v: float) -> void:
	draw_k = clampf(v, 0.4, 1.0)
	_commit()


func set_traffic_k(v: float) -> void:
	traffic_k = clampf(v, 0.0, 1.0)
	_commit()


func set_walkers_k(v: float) -> void:
	walkers_k = clampf(v, 0.0, 1.0)
	_commit()


func set_battery_saver(on: bool) -> void:
	battery_saver = on
	_commit()


func to_dict() -> Dictionary:
	return {"version": VERSION, "res_scale": res_scale, "fps_cap": fps_cap, "shadow_mode": shadow_mode, "draw_k": draw_k,
		"traffic_k": traffic_k, "walkers_k": walkers_k, "battery_saver": battery_saver}


func from_dict(d: Dictionary) -> void:
	var r := _num(d, "res_scale", 0.0)
	res_scale = 0.0 if r <= 0.0 else clampf(r, 0.5, 1.0)
	var cap := int(_num(d, "fps_cap", 0.0))
	fps_cap = cap if FPS_CAPS.has(cap) else 0
	shadow_mode = clampi(int(_num(d, "shadow_mode", -1.0)), -1, 2)
	draw_k = clampf(_num(d, "draw_k", 1.0), 0.4, 1.0)
	traffic_k = clampf(_num(d, "traffic_k", 1.0), 0.0, 1.0)
	walkers_k = clampf(_num(d, "walkers_k", 1.0), 0.0, 1.0)
	var b: Variant = d.get("battery_saver", false)
	battery_saver = b if b is bool else false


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
