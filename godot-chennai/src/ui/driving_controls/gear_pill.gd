class_name GearPill
extends Control
## The D / R gear pill above BRAKE (G-575, from the Marina controls prototype): two halves on one
## dark plate, the engaged one lit (D amber, R coral, as go and stop). A tap anywhere on it flips
## the gear and emits `gear_requested` with the gear it asks for ("D" or "R"); the vehicle decides
## (it brakes to a stop first when it is moving, `Gearbox.select`), and the composition root
## pushes the real gear back with `set_gear`. Holding BRAKE while stopped still reverses; the pill
## then lights R as well. Touch and mouse both work; one finger flips it once.

signal gear_requested(gear: String)

var gear: String = "D"
## The gamepad or key hint on the pill's corner (not used by touch).
var hint: String = ""
var _touches: Dictionary = {}
var _mouse := false


func _init() -> void:
	name = "GearPill"
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE


## Shows `g` ("D" or "R") as engaged.
func set_gear(g: String) -> void:
	if g == gear:
		return
	gear = g
	queue_redraw()


## The gear a tap asks for now.
func other() -> String:
	return "D" if gear == "R" else "R"


## A tap (tests, the keyboard): asks for the other gear.
func tap() -> void:
	gear_requested.emit(other())


func _held() -> bool:
	return _mouse or not _touches.is_empty()


func _gui_input(event: InputEvent) -> void:
	var before := _held()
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
	if _held() and not before:
		tap()
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree():
		_touches.clear()
		_mouse = false
	elif what == NOTIFICATION_RESIZED:
		queue_redraw()


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	var m := minf(size.x, size.y) * 0.5
	PlateStyle.draw_plate(self, rect, Vector4.ONE * m, PlateStyle.Tone.NEUTRAL, false)
	var font := UiTheme.font(true)
	var fs := clampi(int(size.y * 0.5), 14, 30)
	var keys: Array[String] = ["D", "R"]
	var shown: Array[String] = [Tr.t("ctl.gear_d"), Tr.t("ctl.gear_r")]
	var inner := rect.grow(-1.5)
	for i in 2:
		var half := Rect2(inner.position.x + inner.size.x * 0.5 * float(i), inner.position.y, inner.size.x * 0.5, inner.size.y)
		var key := keys[i]
		var on := gear == key
		if on:
			# The engaged half, clipped to the pill's own shape.
			var colour := UiTheme.AMBER if key == "D" else PlateStyle.CORAL
			var pill := PlateStyle.outline(inner, Vector4.ONE * (m - 1.5))
			for piece in Geometry2D.intersect_polygons(pill, PlateStyle.outline(half, Vector4.ZERO)):
				draw_colored_polygon(piece, colour)
		var text := shown[i]
		var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var at := Vector2(half.get_center().x - w * 0.5, half.get_center().y + fs * 0.36)
		var ink := PlateStyle.INK if (on and key == "D") else (Color.WHITE if on else Color(1, 1, 1, 0.4))
		draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ink)
	if hint != "":
		var gs := 12
		var gw := font.get_string_size(hint, HORIZONTAL_ALIGNMENT_CENTER, -1, gs).x
		var badge := Rect2((size.x - gw) * 0.5 - 6.0, -2.0, gw + 12.0, 18.0)
		draw_rect(badge, Color(0, 0, 0, 0.6), true)
		draw_string(font, Vector2(badge.position.x + 6.0, 11.0), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, gs, UiTheme.TEXT)
