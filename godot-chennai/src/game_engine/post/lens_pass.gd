class_name LensPass
extends Node
## The camera's lens over the 3D picture and under the HUD (decision G-968), by quality level
## (`QualitySettings` key "lens"):
## - 0 (Low): nothing at all: no layer, no shader, no pass (the Adreno 613 keeps every frame);
## - 1 (Medium): `lens_overlay.gdshader`, a soft vignette in one blended pass, no screen read;
## - 2 (High): `lens_screen.gdshader`, one pass over a copy of the screen: heat haze on hot dry
##   afternoons, sun shafts round a low sun, the vignette and a fine film grain.
## `CityEnvironment` feeds it the sun on screen, the horizon and the heat each frame.

const OVERLAY_SHADER := preload("res://src/game_engine/post/lens_overlay.gdshader")
const SCREEN_SHADER := preload("res://src/game_engine/post/lens_screen.gdshader")
## Below every HUD layer (the HUD is on 0 and up): the lens darkens the world, never the buttons.
const LAYER := -1
const VIGNETTE := 0.28
const GRAIN := 0.016
const SHAFTS := 0.32
const HAZE := 1.0

var level: int = 0
## What the effects are at now (tests and the overlay read these).
var shafts: float = 0.0
var haze: float = 0.0
var _layer: CanvasLayer = null
var _rect: ColorRect = null
var _material: ShaderMaterial = null
var _seed: float = 0.0
var _time: float = 0.0


func _init() -> void:
	name = "LensPass"


## 0 off, 1 vignette, 2 the full lens (see the class notes).
func set_level(value: int) -> void:
	var l := clampi(value, 0, 2)
	if l == level and (l == 0) == (_layer == null):
		return
	level = l
	if level == 0:
		if _layer != null:
			_layer.queue_free()
		_layer = null
		_rect = null
		_material = null
		shafts = 0.0
		haze = 0.0
		return
	if _layer == null:
		_layer = CanvasLayer.new()
		_layer.name = "LensLayer"
		_layer.layer = LAYER
		_rect = ColorRect.new()
		_rect.name = "Lens"
		_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_material = ShaderMaterial.new()
		_rect.material = _material
		_layer.add_child(_rect)
		add_child(_layer)
	_material.shader = SCREEN_SHADER if level == 2 else OVERLAY_SHADER
	_material.set_shader_parameter(&"vignette", VIGNETTE)
	_material.set_shader_parameter(&"grain", GRAIN if level == 2 else 0.0)


## True while a lens layer exists (tests: none on Low).
func is_drawing() -> bool:
	return _layer != null


## The shader in use (null when off).
func shader() -> Shader:
	return _material.shader if _material != null else null


## Once a frame. `sun_uv`: the sun on screen (UV, may lie outside 0..1); `sun_in_front` false when
## it is behind the camera; `shaft_amount` 0..1 (a low, clear sun); `heat` 0..1 (a hot dry
## afternoon); `horizon_y` the horizon's height on screen (UV).
func step(dt: float, aspect: float, sun_uv: Vector2, sun_in_front: bool, sun_color: Color, shaft_amount: float, heat: float, horizon_y: float) -> void:
	if _material == null:
		return
	_material.set_shader_parameter(&"aspect", aspect)
	if level < 2:
		return
	_time = fposmod(_time + dt, 600.0)
	_seed = fposmod(_seed + 1.618, 97.0)
	_material.set_shader_parameter(&"seed", _seed)
	_material.set_shader_parameter(&"time_s", _time)
	# Shafts fade out as the sun leaves the screen (a little beyond its edge they still pour in).
	var on_screen := 0.0
	if sun_in_front:
		var out := maxf(maxf(-sun_uv.x, sun_uv.x - 1.0), maxf(-sun_uv.y, sun_uv.y - 1.0))
		on_screen = 1.0 - clampf(out / 0.6, 0.0, 1.0)
	shafts = SHAFTS * clampf(shaft_amount, 0.0, 1.0) * on_screen
	haze = HAZE * clampf(heat, 0.0, 1.0)
	_material.set_shader_parameter(&"shafts", shafts)
	_material.set_shader_parameter(&"sun_uv", sun_uv)
	_material.set_shader_parameter(&"sun_color", sun_color)
	_material.set_shader_parameter(&"haze", haze)
	_material.set_shader_parameter(&"horizon_y", horizon_y)
