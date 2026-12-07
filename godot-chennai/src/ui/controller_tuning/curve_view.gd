class_name CurveView
extends Control
## The stick's response drawn live (G-1231): stick travel across, what the game gets up; the
## dashed diagonal is a straight line for comparison, the flat start is the dead zone, and a dot
## marks where the stick is now. Reads a `StickResponse`; draws only.

const STEPS := 32

var stick: StickResponse = StickResponse.new()
## Which dead zone to draw: the left stick's (walking, steering) or the right's (looking).
var right: bool = false
## The stick's travel now (0..1), or < 0 for none.
var marker: float = -1.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(88, 88)


func dead() -> float:
	return stick.right_dead if right else stick.left_dead


## The curve's points in local coordinates (tests).
func points() -> PackedVector2Array:
	var r := _plot()
	var pts := PackedVector2Array()
	for i in STEPS + 1:
		var x := float(i) / STEPS
		pts.append(Vector2(r.position.x + x * r.size.x, r.end.y - minf(1.0, stick.respond(x, dead())) * r.size.y))
	return pts


func _plot() -> Rect2:
	var side := minf(size.x, size.y)
	return Rect2((size - Vector2.ONE * side) * 0.5 + Vector2.ONE * 4.0, Vector2.ONE * (side - 8.0))


func _draw() -> void:
	var side := minf(size.x, size.y)
	var frame := Rect2((size - Vector2.ONE * side) * 0.5, Vector2.ONE * side)
	draw_rect(frame, InputGlyphs.ink(), true)
	draw_rect(frame, Color(InputGlyphs.jasmine(), 0.5), false, 2.0)
	var r := _plot()
	draw_dashed_line(Vector2(r.position.x, r.end.y), Vector2(r.end.x, r.position.y), Color(InputGlyphs.jasmine(), 0.35), 1.5, 5.0)
	var dz := r.position.x + dead() * r.size.x
	draw_rect(Rect2(Vector2(r.position.x, r.position.y), Vector2(dz - r.position.x, r.size.y)), Color(InputGlyphs.chilli(), 0.12), true)
	draw_polyline(points(), InputGlyphs.chilli(), 3.0, true)
	if marker >= 0.0:
		var m := minf(marker, 1.0)
		var at := Vector2(r.position.x + m * r.size.x, r.end.y - minf(1.0, stick.respond(m, dead())) * r.size.y)
		draw_circle(at, 5.0, InputGlyphs.amber())
