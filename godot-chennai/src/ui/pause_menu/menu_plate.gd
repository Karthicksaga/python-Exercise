class_name MenuPlate
extends Button
## A pause-menu plate (G-608, the Marina prototype's "four equal plates"): the dark plate of every
## button (`UiTheme.style_glass`), an icon over the word, amber rim for the primary one (RESUME).
## The word is the button's own translated `text`; the icon is drawn on a child above it.

var icon_kind: StringName = &""
var _icon: _Icon


class _Icon:
	extends Control
	var kind: StringName = &""

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_preset(Control.PRESET_FULL_RECT)

	func _draw() -> void:
		var tall := size.y > 90.0
		var r := clampf(size.y * (0.2 if tall else 0.32), 12.0, 30.0)
		var c := Vector2(size.x * 0.5, size.y * 0.36) if tall else Vector2(r + 14.0, size.y * 0.5)
		UiIcons.draw(self, kind, c, r)


func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	custom_minimum_size = Vector2(120, UiTheme.MIN_TARGET)
	_icon = _Icon.new()
	_icon.name = "Icon"
	add_child(_icon)
	resized.connect(_layout)


## `primary`: the amber rim (RESUME). `icon`: a `UiIcons` kind.
func dress(icon: StringName, primary: bool = false) -> void:
	icon_kind = icon
	_icon.kind = icon
	UiTheme.style_glass(self, primary, 0.0, 18)
	_layout()


## A tall plate puts the word under the icon; a short one puts the icon left of the word.
func _layout() -> void:
	var tall := size.y > 90.0
	alignment = HORIZONTAL_ALIGNMENT_CENTER
	vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		var box := get_theme_stylebox(state) as StyleBoxFlat
		if box == null:
			continue
		box.content_margin_top = size.y * 0.42 if tall else 6.0
		box.content_margin_bottom = 6.0
		box.content_margin_left = 8.0 if tall else size.y * 0.64 + 14.0
		box.content_margin_right = 8.0
	_icon.queue_redraw()
