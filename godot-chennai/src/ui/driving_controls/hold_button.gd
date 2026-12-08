class_name HoldButton
extends Button
## A button that knows when it is held, by any finger (multi-touch: GAS stays held while another
## finger steers or taps a gear) or the mouse. `pressed_down` fires on touch, not on release, so
## a tap feels immediate (decision G-78). Drawn as a dashboard plate (`PlateStyle`, G-575): the
## plate sits on a child layer behind the button's own text, so the label stays a real, translated
## `Button.text`; `dress` picks the shape (round, pedal, pill), the tone (go amber, stop coral,
## neutral white) and an icon.

signal pressed_down
signal released

enum Look { ROUND, PEDAL, PILL }

## The gamepad or key hint drawn on the button's corner when that device was used last.
var hint: String = "":
	set(value):
		hint = value
		queue_redraw()
## The bound input behind `hint` (`InputIds`, G-1233): with one, the hint is a drawn badge (a
## lettered or shaped face button, a trigger plate, a keycap); without, the text.
var hint_id: String = ""
var hint_family: InputIds.Family = InputIds.Family.XBOX
## Height of the drawn badge.
const HINT_HEIGHT := 24.0
## The plate's shape, tone and icon (see `dress`).
var look: Look = Look.ROUND
var tone: int = PlateStyle.Tone.NEUTRAL
var icon_kind: StringName = &""
## The word is kept (tests, screen readers, the tooltip) but not drawn: the icon says it.
var icon_only: bool = false
## How far inside the hit area the plate is drawn (a 56 dp horn is a 50 dp plate).
var visual_inset: float = 0.0
var _plate: PlateLayer
var _touches: Dictionary = {}
var _mouse := false


func _init() -> void:
	focus_mode = Control.FOCUS_NONE
	toggle_mode = true
	action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
	draw.connect(_draw_hint)
	_plate = PlateLayer.new()
	_plate.name = "Plate"
	add_child(_plate)


## Gives the button its plate: `look` shape, `tone`, an optional `icon` (with `icon_only` the word
## is hidden) and the plate's inset inside the hit area.
func dress(look_: Look, tone_: int, icon_: StringName = &"", icon_only_: bool = false, inset: float = 0.0) -> void:
	look = look_
	tone = tone_
	icon_kind = icon_
	icon_only = icon_only_
	visual_inset = inset
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	for colour: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color", "font_disabled_color"]:
		add_theme_color_override(colour, Color.TRANSPARENT if icon_only else UiTheme.TEXT)
	add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.5))
	add_theme_constant_override("outline_size", 0 if icon_only else 2)
	_shift_text()
	_plate.queue_redraw()


## Moves the word off the middle of the plate: below the pedal's grip marks, right of a pill's icon.
func _shift_text() -> void:
	var top := 0.0
	var left := 0.0
	if look == Look.PEDAL:
		top = size.y * 0.2
	elif look == Look.PILL and icon_kind != &"" and not icon_only:
		left = size.y * 0.6
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		var box := get_theme_stylebox(state)
		if box is StyleBoxEmpty:
			box.content_margin_top = top
			box.content_margin_left = left


## Redraws the plate (the pressed look changed without a signal).
func refresh() -> void:
	_plate.queue_redraw()


## Shrinks the letters until the text (each line) sits inside the round glass: Tamil words are
## wider than the English ones they replace and both languages are stacked on two lines.
func fit_text() -> void:
	if size.x < 1.0:
		return
	_shift_text()
	var base := int(get_meta(&"tr_size", 0)) if has_meta(&"tr_size") else 0
	if base <= 0:
		return
	var font := get_theme_font("font")
	var lines := text.split("\n")
	var fs := Tr.fit(base)
	while fs > 9:
		var widest := 0.0
		for line in lines:
			widest = maxf(widest, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
		if widest <= size.x * 0.76 and fs * 1.3 * lines.size() <= size.y * 0.72:
			break
		fs -= 1
	add_theme_font_size_override("font_size", fs)


func held() -> bool:
	return _mouse or not _touches.is_empty()


func _gui_input(event: InputEvent) -> void:
	var before := held()
	var st := event as InputEventScreenTouch
	var mb := event as InputEventMouseButton
	if st != null:
		if st.pressed:
			_touches[st.index] = true
		else:
			_touches.erase(st.index)
	elif mb != null and mb.button_index == MOUSE_BUTTON_LEFT:
		_mouse = mb.pressed
	else:
		return
	accept_event()
	_changed(before)


## Tests and the composition root can hold it as a finger would.
func set_held(on: bool) -> void:
	var before := held()
	_mouse = on
	_changed(before)


func _changed(before: bool) -> void:
	var now := held()
	set_pressed_no_signal(now)
	_plate.queue_redraw()
	if now and not before:
		pressed_down.emit()
	elif before and not now:
		released.emit()


func _notification(what: int) -> void:
	if _plate == null:
		return
	if what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree():
		_touches.clear()
		_mouse = false
		set_pressed_no_signal(false)
		_plate.queue_redraw()
	elif what == NOTIFICATION_RESIZED:
		_plate.queue_redraw()


## Sets the drawn badge's input and family (G-1233).
func set_hint_glyph(id: String, family: InputIds.Family) -> void:
	hint_id = id
	hint_family = family
	queue_redraw()


func _draw_hint() -> void:
	if hint_id != "":
		InputGlyphs.draw(self, hint_id, hint_family, Vector2(size.x * 0.5, HINT_HEIGHT * 0.5 - 2.0), HINT_HEIGHT)
		return
	if hint == "":
		return
	var font := get_theme_default_font()
	var w := font.get_string_size(hint, HORIZONTAL_ALIGNMENT_CENTER, -1, 12).x
	var badge := Rect2((size.x - w) * 0.5 - 6.0, -2.0, w + 12.0, 18.0)
	draw_rect(badge, Color(0, 0, 0, 0.6), true)
	draw_string(font, Vector2(badge.position.x + 6.0, 11.0), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, UiTheme.TEXT)


## The plate and its icon, drawn behind the button's own text.
class PlateLayer:
	extends Control

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		show_behind_parent = true
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	func _draw() -> void:
		var b := get_parent() as HoldButton
		if b == null:
			return
		var rect := Rect2(Vector2.ONE * b.visual_inset, size - Vector2.ONE * b.visual_inset * 2.0)
		var m := minf(rect.size.x, rect.size.y) * 0.5
		var radii := Vector4.ONE * m
		match b.look:
			HoldButton.Look.PEDAL:
				radii = Vector4(PlateStyle.EM * 1.2, PlateStyle.EM * 1.2, PlateStyle.EM * 0.9, PlateStyle.EM * 0.9)
		var pressed := b.button_pressed
		PlateStyle.draw_plate(self, rect, radii, b.tone, pressed)
		var shift := Vector2(0.0, PlateStyle.EM * 0.15) if pressed else Vector2.ZERO
		var c := rect.get_center() + shift
		match b.look:
			HoldButton.Look.PEDAL:
				# The pedals have grip marks; the steering arrows (G-607) show only their arrow.
				if b.icon_kind == &"":
					PlateStyle.draw_tread(self, Vector2(c.x, c.y - rect.size.y * 0.2), rect.size.x * 0.6)
		if b.icon_kind != &"":
			if b.icon_only:
				UiIcons.draw(self, b.icon_kind, c, m * 0.9)
			else:
				# Icon at the left of a pill, the word to its right.
				UiIcons.draw(self, b.icon_kind, Vector2(rect.position.x + rect.size.y * 0.55, c.y), m * 0.62)
