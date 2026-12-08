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
		var c := Vector2(size.x * 0.5, size.y * 0.36) if tall else Vector2(r + 14.0 + UiTheme.EDGE, size.y * 0.5)
		UiIcons.draw(self, kind, c, r)


func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	custom_minimum_size = Vector2(120, UiTheme.MIN_TARGET)
	_icon = _Icon.new()
	_icon.name = "Icon"
	add_child(_icon)
	resized.connect(_layout)
	# A new language changes the word: fit it again once the binding has set it.
	Tr.bus.changed.connect(func() -> void: _layout.call_deferred())


## `primary`: the amber rim (RESUME). `icon`: a `UiIcons` kind.
func dress(icon: StringName, primary: bool = false) -> void:
	icon_kind = icon
	_icon.kind = icon
	# Kerb Stripe (G-1200): a plate, amber edge, the display face; RESUME outlined in amber.
	UiTheme.style_plate(self, primary)
	_layout()


## A tall plate puts the word under the icon; a short one puts the icon left of the word.
func _layout() -> void:
	var tall := size.y > 90.0
	alignment = HORIZONTAL_ALIGNMENT_CENTER
	# Big plates in the display face; the small ones (PHONE, JOURNAL, CHARACTER) in the body face at
	# 16, where a Tamil word still fits beside the icon.
	add_theme_font_override("font", UiTheme.display_font() if tall else UiTheme.font(true))
	# A small plate's icon room comes from the height asked for, not the height it has now: in both
	# languages the two lines make the plate as tall as the font, so a size that followed the height
	# changed it back again, without end (the process died of a stack overflow, 7 Dec 2026).
	var h := maxf(custom_minimum_size.y, UiTheme.MIN_TARGET)
	var px := 20
	if not tall:
		# A long Tamil word on a small plate: 16, else 15, else 14 (never under the buttons' minimum).
		# Chosen before it is set: every change of size lays the plate out again at once.
		var room := size.x - (h * 0.64 + 14.0) - 8.0
		var f := UiTheme.font(true)
		px = UiTheme.BUTTON_SIZE
		while px > 14 and room > 0.0 and f.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > room:
			px -= 1
	add_theme_font_size_override("font_size", px)
	# A long word (Tamil, both languages) never widens a plate past the screen: a big plate wraps it,
	# a small one ends it with an ellipsis (the plates share the width equally).
	autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if tall else TextServer.AUTOWRAP_OFF
	clip_text = not tall
	text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING if tall else TextServer.OVERRUN_TRIM_ELLIPSIS
	vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		var box := get_theme_stylebox(state) as StyleBoxFlat
		if box == null:
			continue
		box.content_margin_top = size.y * 0.42 if tall else 6.0
		box.content_margin_bottom = 6.0
		box.content_margin_left = 8.0 + UiTheme.EDGE if tall else h * 0.64 + 14.0
		box.content_margin_right = 8.0 + UiTheme.SLANT * 0.5
	_icon.queue_redraw()
