class_name InputGlyphs
extends RefCounted
## Button glyphs drawn in code (decision G-1233): Xbox-style lettered face buttons, PlayStation-
## style face buttons with simple drawn shapes (a cross, a ring, a square, a triangle), shoulder and
## trigger plates, sticks, a D-pad with the pressed arm lit, the two small menu buttons as icons, and
## keyboard keycaps. Plain geometry and generic names only: no maker's logo or artwork. Colours are
## the look's tokens (`UiTheme.palette()`, Kerb Stripe).

const FACE: Array[String] = ["pad:a", "pad:b", "pad:x", "pad:y"]
const SHOULDER: Array[String] = ["pad:lb", "pad:rb"]
const TRIGGER: Array[String] = ["pad:lt", "pad:rt"]
const STICK: Array[String] = ["pad:ls", "pad:rs", "pad:l3", "pad:r3"]
const DPAD: Array[String] = ["pad:up", "pad:down", "pad:left", "pad:right"]

static func ink() -> Color:
	return UiTheme.palette().ink


static func jasmine() -> Color:
	return UiTheme.palette().jasmine


static func amber() -> Color:
	return UiTheme.palette().amber


static func teal() -> Color:
	return UiTheme.palette().teal


static func chilli() -> Color:
	return UiTheme.palette().chilli


static func panel() -> Color:
	return UiTheme.palette().night


static func sandstone() -> Color:
	return UiTheme.palette().sandstone


## How wide the badge for `id` is at height `h` (keycaps grow with their name).
static func width(id: String, family: InputIds.Family, h: float) -> float:
	if id == "":
		return h
	if InputIds.is_key(id):
		var font := UiTheme.font(true)
		var w := font.get_string_size(InputIds.key_name(InputIds.keycode(id)), HORIZONTAL_ALIGNMENT_LEFT, -1, _fs(h)).x
		return maxf(h, w + h * 0.6)
	if SHOULDER.has(id) or TRIGGER.has(id) or id == "pad:view" or id == "pad:start":
		return h * 1.6
	return h


static func _fs(h: float) -> int:
	return maxi(8, int(h * 0.5))


## Draws the badge for `id` centred at `centre`, `h` tall, onto `ci`. `lit` draws it pressed.
static func draw(ci: CanvasItem, id: String, family: InputIds.Family, centre: Vector2, h: float, lit: bool = false) -> void:
	var w := width(id, family, h)
	var rect := Rect2(centre - Vector2(w, h) * 0.5, Vector2(w, h))
	var line := maxf(1.0, h * 0.08)
	if id == "":
		ci.draw_line(centre - Vector2(h * 0.25, 0), centre + Vector2(h * 0.25, 0), Color(jasmine(), 0.6), line * 1.5, true)
		return
	if InputIds.is_key(id):
		_keycap(ci, rect, InputIds.key_name(InputIds.keycode(id)), h, lit)
	elif FACE.has(id):
		_face(ci, id, family, centre, h * 0.5, line, lit)
	elif SHOULDER.has(id) or TRIGGER.has(id):
		_plate(ci, rect, InputIds.text(id, family), TRIGGER.has(id), h, lit)
	elif STICK.has(id):
		_stick(ci, id, centre, h * 0.5, line, lit)
	elif DPAD.has(id):
		_dpad(ci, id, centre, h * 0.5, line)
	elif id == "pad:view" or id == "pad:start":
		_menu_button(ci, rect, id == "pad:start", line, lit)


static func _text(ci: CanvasItem, centre: Vector2, s: String, fs: int, colour: Color) -> void:
	var font := UiTheme.font(true)
	var size := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	ci.draw_string(font, Vector2(centre.x - size.x * 0.5, centre.y + fs * 0.36), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, colour)


static func _keycap(ci: CanvasItem, rect: Rect2, name: String, h: float, lit: bool) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = amber() if lit else jasmine()
	box.set_corner_radius_all(int(h * 0.18))
	box.border_color = Color(ink(), 0.55)
	box.border_width_bottom = int(maxf(2.0, h * 0.12))
	box.anti_aliasing = true
	box.draw(ci.get_canvas_item(), rect)
	_text(ci, rect.get_center() - Vector2(0, h * 0.04), name, _fs(h), ink())


static func _face(ci: CanvasItem, id: String, family: InputIds.Family, c: Vector2, r: float, line: float, lit: bool) -> void:
	ci.draw_circle(c, r, amber() if lit else jasmine())
	ci.draw_arc(c, r - line * 0.5, 0.0, TAU, 32, ink(), line, true)
	if family != InputIds.Family.PLAYSTATION:
		_text(ci, c, InputIds.text(id, InputIds.Family.XBOX), _fs(r * 2.0) + 1, ink())
		return
	var s := r * 0.42
	var w := maxf(1.5, r * 0.16)
	match id:
		"pad:a":
			ci.draw_line(c + Vector2(-s, -s), c + Vector2(s, s), ink(), w, true)
			ci.draw_line(c + Vector2(-s, s), c + Vector2(s, -s), ink(), w, true)
		"pad:b":
			ci.draw_arc(c, s, 0.0, TAU, 24, ink(), w, true)
		"pad:x":
			ci.draw_rect(Rect2(c - Vector2.ONE * s * 0.85, Vector2.ONE * s * 1.7), ink(), false, w)
		"pad:y":
			var pts := PackedVector2Array([c + Vector2(0, -s), c + Vector2(s, s * 0.75), c + Vector2(-s, s * 0.75), c + Vector2(0, -s)])
			ci.draw_polyline(pts, ink(), w, true)


static func _plate(ci: CanvasItem, rect: Rect2, label: String, trigger: bool, h: float, lit: bool) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = amber() if lit else panel()
	box.border_color = jasmine()
	box.set_border_width_all(int(maxf(1.0, h * 0.08)))
	var low := int(h * 0.2)
	var high := int(h * 0.45) if trigger else low
	box.corner_radius_top_left = high
	box.corner_radius_top_right = high
	box.corner_radius_bottom_left = low
	box.corner_radius_bottom_right = low
	box.anti_aliasing = true
	box.draw(ci.get_canvas_item(), rect)
	_text(ci, rect.get_center(), label, _fs(h), ink() if lit else jasmine())


static func _stick(ci: CanvasItem, id: String, c: Vector2, r: float, line: float, lit: bool) -> void:
	ci.draw_circle(c, r, panel())
	ci.draw_arc(c, r - line * 0.5, 0.0, TAU, 32, jasmine(), line, true)
	ci.draw_circle(c, r * 0.62, Color(amber() if lit else jasmine(), 0.25))
	var label := {"pad:ls": "L", "pad:rs": "R", "pad:l3": "L3", "pad:r3": "R3"}.get(id, "") as String
	_text(ci, c, label, _fs(r * 2.0) - (1 if label.length() > 1 else 0), jasmine())


static func _dpad(ci: CanvasItem, id: String, c: Vector2, r: float, line: float) -> void:
	var arm := r * 0.42
	var arms := {"pad:up": Rect2(c + Vector2(-arm, -r), Vector2(arm * 2, r - arm)),
		"pad:down": Rect2(c + Vector2(-arm, arm), Vector2(arm * 2, r - arm)),
		"pad:left": Rect2(c + Vector2(-r, -arm), Vector2(r - arm, arm * 2)),
		"pad:right": Rect2(c + Vector2(arm, -arm), Vector2(r - arm, arm * 2))}
	ci.draw_rect(Rect2(c - Vector2.ONE * arm, Vector2.ONE * arm * 2), panel(), true)
	for key: String in arms:
		var rr := arms[key] as Rect2
		ci.draw_rect(rr, amber() if key == id else panel(), true)
		ci.draw_rect(rr, jasmine(), false, line)


static func _menu_button(ci: CanvasItem, rect: Rect2, start: bool, line: float, lit: bool) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = amber() if lit else panel()
	box.border_color = jasmine()
	box.set_border_width_all(int(maxf(1.0, line)))
	box.set_corner_radius_all(int(rect.size.y * 0.5))
	box.anti_aliasing = true
	box.draw(ci.get_canvas_item(), rect)
	var c := rect.get_center()
	var s := rect.size.y * 0.22
	var colour := ink() if lit else jasmine()
	if start:
		for i in 3:
			var y := c.y + (i - 1) * s * 0.8
			ci.draw_line(Vector2(c.x - s, y), Vector2(c.x + s, y), colour, line, true)
	else:
		ci.draw_rect(Rect2(c + Vector2(-s, -s * 0.8), Vector2(s * 1.3, s * 1.1)), colour, false, line)
		ci.draw_rect(Rect2(c + Vector2(-s * 0.3, -s * 0.3), Vector2(s * 1.3, s * 1.1)), colour, false, line)
