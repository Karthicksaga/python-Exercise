class_name FuelGauge
extends Control
## The driven vehicle's petrol (G-1711), on the speed read-out plate: a thin bar along its top edge
## (green, amber when low, coral and pulsing when empty), and just above the plate, only when it matters,
## one line ("LOW · bunk 1.2 km" with an arrow towards it, or "EMPTY · hold GAS to push") and under
## it the one button that applies: PETROL at a bunk, else POUR CAN with a can in the bag. It knows nothing of
## vehicles: `FuelWiring` passes the share, the words, the bearing and which buttons show.

signal petrol_pressed
signal pour_pressed

const HEIGHT := 4.0
const INSET := 12.0
const TOP := 3.0
const GOOD := Color(0.55, 0.8, 0.45)
const LOW_COLOUR := Color(1.0, 0.718, 0.012)
const EMPTY_COLOUR := Color(0.95, 0.36, 0.26)
const BACK := Color(0, 0, 0, 0.45)
const GAP := 6.0

var share: float = 1.0
var low: bool = false
var empty: bool = false
## Radians from the vehicle's heading to the nearest bunk (clockwise positive); NAN hides the arrow.
var bearing: float = NAN
var info: Label
var row: VBoxContainer
var _line: HBoxContainer
var _buttons: HBoxContainer
var petrol_button: Button
var pour_button: Button
var _arrow: Control
var _pulse: float = 0.0


func _init() -> void:
	name = "FuelGauge"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	# Two short lines above the plate, centred: the words (with the arrow), then one button. A narrow
	# stack, so it stays between the pedals at 640x320.
	row = VBoxContainer.new()
	row.name = "FuelRow"
	row.add_theme_constant_override("separation", 4)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	_line = HBoxContainer.new()
	_line.add_theme_constant_override("separation", 6)
	_line.alignment = BoxContainer.ALIGNMENT_CENTER
	_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_line)
	_buttons = HBoxContainer.new()
	_buttons.add_theme_constant_override("separation", 8)
	_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	_buttons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_buttons)
	_arrow = Control.new()
	_arrow.name = "Arrow"
	_arrow.custom_minimum_size = Vector2(22, 22)
	_arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_arrow.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_arrow.draw.connect(_draw_arrow)
	_line.add_child(_arrow)
	info = UiTheme.label("", 14, UiTheme.TEXT)
	info.name = "FuelInfo"
	info.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	info.add_theme_constant_override("outline_size", 4)
	info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_line.add_child(info)
	petrol_button = PlateBack.button(Tr.t("shop.act.petrol"), PlateStyle.Tone.GO, 15, Vector2(112, UiTheme.MIN_TARGET))
	petrol_button.name = "Petrol"
	petrol_button.pressed.connect(func() -> void: petrol_pressed.emit())
	_buttons.add_child(petrol_button)
	pour_button = PlateBack.button(Tr.t("fuel.pour"), PlateStyle.Tone.NEUTRAL, 15, Vector2(112, UiTheme.MIN_TARGET))
	pour_button.name = "Pour"
	pour_button.pressed.connect(func() -> void: pour_pressed.emit())
	_buttons.add_child(pour_button)
	show_state(1.0, false, false, "", NAN, false, false)


## Sets everything at once: share 0..1, low/empty, the line under the plate ("" hides it), the
## bearing to the nearest bunk (NAN: no arrow) and which buttons show.
func show_state(s: float, is_low: bool, is_empty: bool, line: String, to_bunk: float, petrol: bool, pour: bool) -> void:
	share = clampf(s, 0.0, 1.0)
	low = is_low
	empty = is_empty
	bearing = to_bunk
	info.text = line
	info.visible = line != ""
	_arrow.visible = line != "" and not is_nan(to_bunk)
	# One button at a time: at a pump PETROL wins over pouring a can.
	petrol_button.visible = petrol
	pour_button.visible = pour and not petrol
	_line.visible = info.visible
	_buttons.visible = petrol or pour
	row.visible = info.visible or petrol or pour
	set_process(is_empty)
	_place_row.call_deferred()
	_arrow.queue_redraw()
	queue_redraw()


func colour() -> Color:
	if empty:
		return EMPTY_COLOUR
	return LOW_COLOUR if low else GOOD


func bar_rect() -> Rect2:
	return Rect2(INSET, TOP, maxf(0.0, size.x - 2.0 * INSET), HEIGHT)


func _process(delta: float) -> void:
	_pulse += delta
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_place_row()


## The row sits just above the speed plate (the plate is at the bottom between the pedals), centred.
func _place_row() -> void:
	row.reset_size()
	var w := row.get_combined_minimum_size().x
	row.size = Vector2(w, row.get_combined_minimum_size().y)
	row.position = Vector2((size.x - w) * 0.5, -row.size.y - GAP)


func _draw() -> void:
	var r := bar_rect()
	if r.size.x <= 0.0:
		return
	draw_rect(r, BACK)
	var c := colour()
	if empty:
		c.a = 0.55 + 0.45 * absf(sin(_pulse * 4.0))
	draw_rect(Rect2(r.position, Vector2(maxf(2.0, r.size.x * share) if share > 0.0 else 2.0, r.size.y)), c)


func _draw_arrow() -> void:
	if is_nan(bearing):
		return
	var c := _arrow.size * 0.5
	var pts := PackedVector2Array([Vector2(0, -9), Vector2(6.5, 7), Vector2(0, 3.5), Vector2(-6.5, 7)])
	var out := PackedVector2Array()
	for p in pts:
		out.append(c + p.rotated(bearing))
	_arrow.draw_colored_polygon(out, colour())
