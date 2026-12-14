class_name SettingRow
extends Button
## One settings row (G-608, the Marina prototype's settings plates): the same dark plate for every
## row, the setting's name on the left, its value as an amber chip on the right, and a long value
## or a second line ("Graphics: High\nfull resolution, ...") as small text under the name. `text`
## stays the whole line ("Weather: Rain"): tests, the tooltip and the language checks read it; the
## button does not draw it itself (font size 1, transparent), the labels inside do.

const HEIGHT := 52.0
## A value longer than this is the small line, not a chip (a chip that long would squeeze the name).
const CHIP_MAX_CHARS := 18
const CHIP_MIN_WIDTH := 64.0

var key_label: Label
var small_label: Label
var chip: Label
var _shown := ""
var _synced := false


func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	clip_text = true
	custom_minimum_size = Vector2(160, HEIGHT)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiTheme.style_glass(self, false, 0.0, 16)
	for colour: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color", "font_disabled_color", "font_outline_color"]:
		add_theme_color_override(colour, Color.TRANSPARENT)
	add_theme_font_size_override("font_size", 1)
	add_theme_constant_override("outline_size", 0)
	var box := HBoxContainer.new()
	box.name = "Box"
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 14
	box.offset_right = -8
	box.add_theme_constant_override("separation", 8)
	add_child(box)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", -2)
	box.add_child(column)
	key_label = UiTheme.label("", 15)
	key_label.name = "Key"
	key_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	key_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	column.add_child(key_label)
	small_label = UiTheme.label("", 11, UiTheme.TEXT_DIM)
	small_label.name = "Small"
	small_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	small_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	column.add_child(small_label)
	chip = UiTheme.label("", 13, UiTheme.AMBER)
	chip.name = "Chip"
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	chip.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	chip.custom_minimum_size = Vector2(CHIP_MIN_WIDTH, 30)
	var chip_box := StyleBoxFlat.new()
	chip_box.bg_color = Color(UiTheme.AMBER, 0.16)
	chip_box.border_color = Color(UiTheme.AMBER, 0.6)
	chip_box.set_border_width_all(2)
	chip_box.set_corner_radius_all(13)
	chip_box.content_margin_left = 10
	chip_box.content_margin_right = 10
	chip_box.anti_aliasing = true
	chip.add_theme_stylebox_override("normal", chip_box)
	box.add_child(chip)


## Sets the whole line and splits it for the plate.
func set_line(line: String) -> void:
	text = line
	_sync()


func _notification(what: int) -> void:
	# Something else set `text` directly (a wiring relabelling its row): follow it.
	if what == NOTIFICATION_DRAW and (text != _shown or not _synced):
		_sync.call_deferred()


## "Name: value\nmore" -> name, chip "value" (or the small line when long), small "more".
static func split(line: String) -> PackedStringArray:
	var lines := line.split("\n")
	var first := lines[0]
	var rest := "\n".join(lines.slice(1)).replace("\n", " · ")
	var at := first.find(": ")
	var key := first
	var value := ""
	if at > 0:
		key = first.left(at)
		value = first.substr(at + 2)
	if value.length() > CHIP_MAX_CHARS:
		rest = value if rest == "" else value + " · " + rest
		value = ""
	return PackedStringArray([key, value, rest])


func _sync() -> void:
	_synced = true
	_shown = text
	var parts := split(text)
	key_label.text = parts[0]
	chip.text = parts[1]
	chip.visible = parts[1] != ""
	small_label.text = parts[2]
	small_label.visible = parts[2] != ""
	tooltip_text = text.replace("\n", " · ")
