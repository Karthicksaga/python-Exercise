class_name StickTester
extends Control
## A round pad to try the sticks on (G-1231): it shows the stick moved last (the real pad's left
## or right stick), or a finger or the mouse dragged over it, with the dead zone as a dashed ring,
## the raw position as a ring and what the game gets as a filled dot. `changed` fires with the raw
## travel so the curve and the text follow.

signal tested(raw: Vector2, right_stick: bool)

var stick: StickResponse = StickResponse.new()
var raw: Vector2 = Vector2.ZERO
var right_stick: bool = false
var touched: bool = false
var _dragging: bool = false
var _from_pad: bool = false


func _init() -> void:
	custom_minimum_size = Vector2(88, 88)
	mouse_filter = Control.MOUSE_FILTER_STOP


func dead() -> float:
	return stick.right_dead if right_stick else stick.left_dead


## What the game gets from `raw` (the move or look response, before look speeds).
func output() -> Vector2:
	if right_stick:
		var m := raw.length()
		var o := stick.respond(m, stick.right_dead)
		return Vector2.ZERO if o <= 0.0 else raw / m * o
	return stick.move(raw)


## Reads the real pad (`pad` device): the stick pushed further wins; a resting pad leaves the
## tester to the pointer.
func poll(pad: int) -> void:
	if _dragging:
		return
	var l := Vector2(Input.get_joy_axis(pad, JOY_AXIS_LEFT_X), Input.get_joy_axis(pad, JOY_AXIS_LEFT_Y))
	var r := Vector2(Input.get_joy_axis(pad, JOY_AXIS_RIGHT_X), Input.get_joy_axis(pad, JOY_AXIS_RIGHT_Y))
	if l.length() < 0.02 and r.length() < 0.02:
		# A pad let go of: back to the centre (a pointer or a caller's test value stays).
		if _from_pad and raw != Vector2.ZERO:
			set_raw(Vector2.ZERO, right_stick)
		return
	set_raw(r if r.length() > l.length() else l, r.length() > l.length())
	_from_pad = true


func set_raw(v: Vector2, right_side: bool) -> void:
	_from_pad = false
	raw = v.limit_length(1.0)
	right_stick = right_side
	queue_redraw()
	tested.emit(raw, right_stick)


func _radius() -> float:
	return minf(size.x, size.y) * 0.5 - 3.0


func _gui_input(event: InputEvent) -> void:
	var at := Vector2.ZERO
	var b := event as InputEventMouseButton
	var m := event as InputEventMouseMotion
	var t := event as InputEventScreenTouch
	var d := event as InputEventScreenDrag
	if b != null and b.button_index == MOUSE_BUTTON_LEFT:
		_dragging = b.pressed
		at = b.position
	elif t != null:
		_dragging = t.pressed
		at = t.position
	elif m != null and (_dragging or m.button_mask == 0):
		at = m.position
	elif d != null:
		at = d.position
	else:
		return
	touched = true
	set_raw((at - size * 0.5) / _radius(), false)
	accept_event()


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT and not _dragging:
		set_raw(Vector2.ZERO, false)


func _draw() -> void:
	var c := size * 0.5
	var r := _radius()
	draw_circle(c, r, InputGlyphs.ink())
	draw_arc(c, r, 0.0, TAU, 48, Color(InputGlyphs.jasmine(), 0.5), 2.0, true)
	var dz := dead() * r
	if dz > 1.0:
		var segments := 24
		for i in segments:
			if i % 2 == 0:
				draw_arc(c, dz, TAU * i / segments, TAU * (i + 1) / segments, 4, Color(InputGlyphs.jasmine(), 0.6), 1.5, true)
	draw_arc(c + raw * r, 6.0, 0.0, TAU, 20, InputGlyphs.jasmine(), 1.5, true)
	draw_circle(c + output() * r, 5.0, InputGlyphs.chilli())
