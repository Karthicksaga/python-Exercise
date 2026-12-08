class_name SliderRow
extends SettingRow
## A setting with a range (G-1202, G-1203): the name on a plate, and beside it a real slider and its
## value in amber (`control`, laid out by `SettingsPanel` in the same cell), 48 tall to the thumb. Moving the slider sets the value at once; left and right on a gamepad or the keys
## move it a step. `text` is the whole line ("Music: 60%") and pressing the plate steps to the
## next preset, as for every `SettingRow`. Hiding the plate hides its cell.

signal picked

## () -> float: the value now.
var read: Callable = Callable()
## (float) -> void: set the value.
var write: Callable = Callable()
## Values a press of the plate steps through (wrapping); empty: a quarter of the range at a time.
var presets: Array[float] = []
var slider: HSlider
## The value ("60%"), amber, right of the slider.
var value_label: Label
## The slider and its value, laid out beside the plate.
var control: HBoxContainer
var _quiet: bool = false


func _init() -> void:
	super()
	slider = HSlider.new()
	slider.custom_minimum_size = Vector2(120, UiTheme.MIN_TARGET)
	slider.focus_mode = Control.FOCUS_ALL
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.value_changed.connect(_on_slide)
	control = HBoxContainer.new()
	control.name = "Range"
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	control.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	control.add_theme_constant_override("separation", 10)
	control.add_child(slider)
	value_label = UiTheme.label("", 16, UiTheme.AMBER)
	value_label.name = "Value"
	value_label.add_theme_font_override("font", UiTheme.font(true))
	value_label.custom_minimum_size.x = 52
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	control.add_child(value_label)
	custom_minimum_size.y = UiTheme.MIN_TARGET


## The slider's range and step.
func set_range(from: float, to: float, step_size: float) -> void:
	slider.min_value = from
	slider.max_value = to
	slider.step = step_size
	slider.name = "%sSlider" % name


func _shows_chip() -> bool:
	return false


func _synced_value(parts: PackedStringArray) -> void:
	value_label.text = parts[1] if parts[1] != "" else parts[2]
	if read.is_valid():
		_quiet = true
		slider.set_value_no_signal(float(read.call()))
		_quiet = false


func _on_slide(v: float) -> void:
	if _quiet:
		return
	if write.is_valid():
		write.call(v)
	picked.emit()


## The next preset (what a press of the plate does).
func step() -> void:
	if not write.is_valid() or not read.is_valid():
		return
	var now := float(read.call())
	if presets.is_empty():
		var q := (slider.max_value - slider.min_value) * 0.25
		write.call(slider.min_value if now >= slider.max_value - 0.001 else minf(slider.max_value, now + q))
		return
	var nxt := presets[0]
	for p in presets:
		if p > now + 0.001:
			nxt = p
			break
	write.call(nxt)
