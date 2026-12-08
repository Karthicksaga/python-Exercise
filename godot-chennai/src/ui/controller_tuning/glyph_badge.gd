class_name GlyphBadge
extends Control
## One or more drawn input badges side by side (`InputGlyphs`), or a short text when nothing can be
## drawn (the mouse). Used by the Controller screen's binding rows. Draws only; takes no input.

const GAP := 3.0

var ids: Array[String] = []:
	set(value):
		ids = value
		_resize()
var family: InputIds.Family = InputIds.Family.XBOX:
	set(value):
		family = value
		_resize()
var text: String = "":
	set(value):
		text = value
		_resize()
var badge_height: float = 24.0:
	set(value):
		badge_height = value
		_resize()
var lit: bool = false:
	set(value):
		lit = value
		queue_redraw()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_vertical = Control.SIZE_SHRINK_CENTER


## The drawn width (tests and layout).
func content_width() -> float:
	if ids.is_empty():
		if text == "":
			return badge_height
		return UiTheme.font(true).get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(badge_height * 0.5)).x
	var w := 0.0
	for id in ids:
		w += InputGlyphs.width(id, family, badge_height) + GAP
	return w - GAP


func _resize() -> void:
	custom_minimum_size = Vector2(ceilf(content_width()), badge_height)
	queue_redraw()


func _draw() -> void:
	var y := size.y * 0.5
	if ids.is_empty():
		if text == "":
			InputGlyphs.draw(self, "", family, Vector2(size.x * 0.5, y), badge_height)
			return
		var font := UiTheme.font(true)
		var fs := int(badge_height * 0.5)
		draw_string(font, Vector2(size.x - content_width(), y + fs * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, InputGlyphs.jasmine())
		return
	var x := size.x - content_width()
	for id in ids:
		var w := InputGlyphs.width(id, family, badge_height)
		InputGlyphs.draw(self, id, family, Vector2(x + w * 0.5, y), badge_height, lit)
		x += w + GAP
