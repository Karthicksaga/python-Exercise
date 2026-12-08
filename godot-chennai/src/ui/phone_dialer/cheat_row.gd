class_name CheatRow
extends Button
## One line of the cheat hints (shown only with Settings, Show cheat hints): the number and word in amber over the name, 48 tall. Tap dials it. A cheat the
## game cannot do yet is dimmed and says so.

var entry: CheatEntry = null
var _code: Label
var _name: Label


func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	clip_text = true
	custom_minimum_size = Vector2(120, UiTheme.MIN_TARGET)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiTheme.style_glass(self, false, 0.0, 12)
	for colour: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color", "font_disabled_color", "font_outline_color"]:
		add_theme_color_override(colour, Color.TRANSPARENT)
	add_theme_font_size_override("font_size", 1)
	add_theme_constant_override("outline_size", 0)
	var box := VBoxContainer.new()
	box.name = "Lines"
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 10
	box.offset_right = -6
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 0)
	add_child(box)
	_code = UiTheme.label("", 11, UiTheme.AMBER)
	_code.name = "Code"
	_code.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_code.clip_text = true
	box.add_child(_code)
	_name = UiTheme.label("", 14, UiTheme.TEXT)
	_name.name = "Name"
	_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_name.clip_text = true
	box.add_child(_name)


## Fills the row from a cheat; `available` false dims it and adds the "not available" tag.
func show_entry(e: CheatEntry, available: bool) -> void:
	entry = e
	name = "Row_" + e.id
	_code.text = "%s · %s" % [e.number, e.code] if available else "%s · %s · %s" % [e.number, e.code, Tr.t("cheat.not_available_tag")]
	_name.text = e.display_name()
	_name.add_theme_color_override("font_color", UiTheme.TEXT if available else UiTheme.TEXT_DIM)
	tooltip_text = e.description()
	text = "%s %s" % [e.code, _name.text]
