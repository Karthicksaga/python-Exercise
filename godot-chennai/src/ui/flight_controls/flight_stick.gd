class_name FlightStick
extends Control
## The helicopter's thumb stick (decision G-1502): touch anywhere in its zone (the left of the
## screen, where the driving set's steering ring is) and drag: up flies forward, down back, left and
## right turn the nose. A ring with a knob shows where the thumb landed and how far it is pushed;
## at rest the ring waits where the thumb usually lands (`rest`). Released, it springs back to the
## middle (the helicopter then hovers). It knows nothing of helicopters: `value` x right, y forward.

const RADIUS := 70.0

## Where the ring rests (the zone's frame); empty: the zone's middle.
var rest: Rect2 = Rect2()
var value := Vector2.ZERO
var _finger: int = -2
var _origin := Vector2.ZERO


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP


func _radius() -> float:
	return RADIUS if rest.size == Vector2.ZERO else minf(rest.size.x, rest.size.y) * 0.5


func _gui_input(event: InputEvent) -> void:
	var st := event as InputEventScreenTouch
	var sd := event as InputEventScreenDrag
	var mb := event as InputEventMouseButton
	var mm := event as InputEventMouseMotion
	if st != null:
		if st.pressed and _finger == -2:
			_begin(st.index, st.position)
		elif not st.pressed and st.index == _finger:
			release()
	elif sd != null and sd.index == _finger:
		_drag(sd.position)
	elif mb != null and mb.button_index == MOUSE_BUTTON_LEFT:
		if mb.pressed and _finger == -2:
			_begin(-1, mb.position)
		elif not mb.pressed and _finger == -1:
			release()
	elif mm != null and _finger == -1:
		_drag(mm.position)
	else:
		return
	accept_event()


func _begin(finger: int, at: Vector2) -> void:
	_finger = finger
	_origin = at
	value = Vector2.ZERO
	queue_redraw()


func _drag(at: Vector2) -> void:
	var d := (at - _origin) / _radius()
	if d.length() > 1.0:
		d = d.normalized()
	value = Vector2(d.x, -d.y)
	queue_redraw()


func release() -> void:
	_finger = -2
	value = Vector2.ZERO
	queue_redraw()


func held() -> bool:
	return _finger != -2


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree():
		release()


func _draw() -> void:
	var c := _origin if held() else (rest.get_center() if rest.size != Vector2.ZERO else size * 0.5)
	var r := _radius()
	var a := 1.0 if held() else 0.8
	draw_circle(c, r, Color(0.04, 0.055, 0.086, 0.22 * a))
	draw_arc(c, r - 1.0, 0.0, TAU, 64, Color(1, 1, 1, 0.45 * a), 2.0, true)
	# The cross of the four ways (forward, back, turn left, turn right), dashed.
	for k in 4:
		var dir := Vector2.from_angle(TAU * k / 4.0)
		draw_line(c + dir * r * 0.35, c + dir * r * 0.8, Color(1, 1, 1, 0.22 * a), 1.5, true)
	var knob := c + Vector2(value.x, -value.y) * r * 0.6
	var kr := r * 0.3
	PlateStyle.draw_plate(self, Rect2(knob - Vector2.ONE * kr, Vector2.ONE * kr * 2.0), Vector4.ONE * kr, PlateStyle.Tone.GO, false)
