class_name SwimHud
extends CanvasLayer
## The swimmer's energy (G-484, G-2454): a small glass plate at the bottom centre, shown only while
## swimming, with the word ENERGY and a bar (`MeterBar`, full is good). It is not a touch target.
## Below the low-energy share the plate's rim and bar turn chilli red and the plate pulses slowly
## (ENERGY LOW); out of energy it says EXHAUSTED and flashes fast while the swimmer struggles. Under
## reduced motion the colours change but nothing pulses. One flat item, no full-screen layer.

const WIDTH := 200.0
const BOTTOM := 18.0
## Pulses per second: low energy, struggling.
const PULSE_LOW := 1.1
const PULSE_STRUGGLE := 3.2

var bar: MeterBar
var label: Label
var reduced_motion: bool = TitleMenu.platform_reduces_motion()
## &"ok", &"low" or &"struggling" (tests read it).
var mood: StringName = &"ok"
var _plate: PanelContainer
var _calm_box: StyleBoxFlat
var _alarm_box: StyleBoxFlat
var _t: float = 0.0


func _init() -> void:
	name = "SwimHud"
	layer = 2
	visible = false
	var root := Control.new()
	root.name = "Root"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UiTheme.get_theme()
	add_child(root)
	_plate = PanelContainer.new()
	_plate.name = "Plate"
	_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_calm_box = UiTheme.glass_plate(0.45, 12)
	_alarm_box = UiTheme.glass_plate(0.6, 12)
	_alarm_box.border_color = UiTheme.CHILLI
	_alarm_box.set_border_width_all(2)
	_plate.add_theme_stylebox_override("panel", _calm_box)
	_plate.anchor_left = 0.5
	_plate.anchor_right = 0.5
	_plate.anchor_top = 1.0
	_plate.anchor_bottom = 1.0
	_plate.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_plate.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_plate.offset_top = -BOTTOM
	_plate.offset_bottom = -BOTTOM
	root.add_child(_plate)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 3)
	_plate.add_child(box)
	label = UiTheme.label("", 12, UiTheme.TEXT_DIM)
	label.name = "Label"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = WIDTH
	Tr.bind(label, "cul.swim.energy")
	box.add_child(label)
	bar = MeterBar.new()
	bar.name = "Bar"
	bar.custom_minimum_size = Vector2(WIDTH, 8)
	box.add_child(bar)


## Shows (or hides) the plate and sets the bar to a share 0..1; `low` turns it red, `struggling`
## says EXHAUSTED and flashes.
func show_energy(on: bool, share: float = 1.0, low: bool = false, struggling: bool = false) -> void:
	visible = on
	bar.set_value(share * 100.0)
	var want: StringName = &"struggling" if struggling else (&"low" if low else &"ok")
	if not on:
		want = &"ok"
	if want != mood:
		_set_mood(want)


func _set_mood(m: StringName) -> void:
	mood = m
	_t = 0.0
	var alarm := m != &"ok"
	_plate.add_theme_stylebox_override("panel", _alarm_box if alarm else _calm_box)
	bar.set_override(UiTheme.CHILLI if alarm else Color(0, 0, 0, 0))
	label.add_theme_color_override("font_color", UiTheme.CHILLI if alarm else UiTheme.TEXT_DIM)
	var key := "cul.swim.energy"
	if m == &"low":
		key = "cul.swim.energy_low"
	elif m == &"struggling":
		key = "cul.swim.exhausted_plate"
	Tr.bind(label, key, null, true)
	_plate.modulate = Color.WHITE


func _process(delta: float) -> void:
	if not visible or mood == &"ok" or reduced_motion:
		return
	_t += delta
	var hz := PULSE_STRUGGLE if mood == &"struggling" else PULSE_LOW
	var k := 0.5 + 0.5 * cos(_t * TAU * hz)
	_plate.modulate = Color(1, 1, 1, lerpf(0.55, 1.0, k))
