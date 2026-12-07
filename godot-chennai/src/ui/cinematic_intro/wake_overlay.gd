class_name WakeOverlay
extends CanvasLayer
## Waking up (G-1170, G-1173): after a knock-out at the hospital, at a NEW GAME's first frame of play, and
## (plain) when an arrested player walks out of the police station. `RespawnFlow` drives it and
## moves the camera in step with `progress()`.
##
## - `hold_black()`: closed, ink black, an optional static line ("Waking up…" while the streets
##   load: nothing loops, chennai-game-design §4).
## - `eyes(seconds)`: the black opens like eyelids, a blink half-way, over 1.5 s.
## - `plain(seconds)`: one flat rect fading out (reduced motion, the short opening, walking out).
##
## One `VignetteRing` and one label: at most one full-screen item. Skippable when `accept_skip`:
## any key, tap or button ends it at once (`finished` still comes, once).

signal finished

var reduced_motion: bool = false
var accept_skip: bool = false

var _root: Control
var ring: VignetteRing
var caption: Label
var _mode: StringName = &""
var _t: float = 0.0
var _length: float = 1.5


func _ready() -> void:
	layer = 7  # over the HUD and the touch controls, under the pause menu (8)
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.name = "Root"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = UiTheme.get_theme()
	add_child(_root)
	ring = VignetteRing.new()
	ring.name = "Eyes"
	_root.add_child(ring)
	caption = UiTheme.label("", UiTheme.BODY_SIZE, RespawnPalette.dim())
	caption.name = "Caption"
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	caption.grow_horizontal = Control.GROW_DIRECTION_BOTH
	caption.grow_vertical = Control.GROW_DIRECTION_BEGIN
	caption.offset_bottom = -28.0
	_root.add_child(caption)
	visible = false


## Closed and black, with `line` under it (empty: no line).
func hold_black(line: String = "") -> void:
	visible = true
	_mode = &"black"
	ring.colour = Color(RespawnPalette.ink(), 1.0)
	ring.open = 0.0
	caption.text = line
	caption.visible = line != ""


## Eyes opening over `seconds` (plain under reduced motion).
func eyes(seconds: float = 1.5) -> void:
	if reduced_motion:
		plain(minf(seconds, 0.6))
		return
	_start(&"eyes", seconds)
	ring.softness = 0.35


## A flat black fading out over `seconds`.
func plain(seconds: float = 0.6) -> void:
	_start(&"plain", seconds)


func _start(mode: StringName, seconds: float) -> void:
	visible = true
	_mode = mode
	_t = 0.0
	_length = maxf(0.05, seconds)
	caption.visible = false
	_draw_at(0.0)


func playing() -> bool:
	return _mode == &"eyes" or _mode == &"plain"


## 0 at the start of the opening, 1 when it is done (the camera follows this).
func progress() -> float:
	if _mode == &"black":
		return 0.0
	if not playing():
		return 1.0
	return clampf(_t / _length, 0.0, 1.0)


## Ends it now (a skip, or the flow moving on).
func finish() -> void:
	if _mode == &"":
		return
	var was_playing := playing()
	_mode = &""
	visible = false
	accept_skip = false
	if was_playing:
		finished.emit()


func _process(delta: float) -> void:
	if not playing():
		return
	_t += delta / maxf(Engine.time_scale, 0.01)
	var p := clampf(_t / _length, 0.0, 1.0)
	_draw_at(p)
	if p >= 1.0:
		finish()


## Eyelids: half open, a blink nearly shut, then wide; the last fifth fades the edge away.
func _draw_at(p: float) -> void:
	var ink := RespawnPalette.ink()
	if _mode == &"plain":
		ring.open = 0.0
		ring.colour = Color(ink, 1.0 - p)
		return
	var open := 0.0
	if p < 0.25:
		open = lerpf(0.0, 0.32, p / 0.25)
	elif p < 0.4:
		open = lerpf(0.32, 0.08, (p - 0.25) / 0.15)
	else:
		var u := (p - 0.4) / 0.6
		open = lerpf(0.08, 1.0, u * u * (3.0 - 2.0 * u))
	ring.open = open
	ring.lid = lerpf(0.16, 0.7, clampf(p / 0.9, 0.0, 1.0))
	ring.colour = Color(ink, 1.0 if p < 0.8 else lerpf(1.0, 0.0, (p - 0.8) / 0.2))


func _input(event: InputEvent) -> void:
	if not accept_skip or not playing():
		return
	if IntroOverlay.is_skip_press(event):
		get_viewport().set_input_as_handled()
		finish()
