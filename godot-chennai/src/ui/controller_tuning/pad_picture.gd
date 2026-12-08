class_name PadPicture
extends Control
## A plain drawn gamepad (an original outline, not any maker's pad) whose buttons take the hint
## family's look; the input of the row in focus lights up amber, so a player sees where it is.

## The input to light ("" none).
var lit_id: String = "":
	set(value):
		lit_id = value
		queue_redraw()
var family: InputIds.Family = InputIds.Family.XBOX:
	set(value):
		family = value
		queue_redraw()

## The body outline in a 260 x 170 design box (an original shape).
const BODY := [Vector2(50, 26), Vector2(210, 26), Vector2(236, 36), Vector2(248, 70), Vector2(250, 110), Vector2(240, 150), Vector2(222, 158), Vector2(200, 150), Vector2(184, 120), Vector2(76, 120), Vector2(60, 150), Vector2(38, 158), Vector2(20, 150), Vector2(10, 110), Vector2(12, 70), Vector2(24, 36)]
const PLACES := {
	"pad:lt": Vector2(50, 9), "pad:rt": Vector2(210, 9), "pad:lb": Vector2(88, 17), "pad:rb": Vector2(172, 17),
	"pad:ls": Vector2(70, 64), "pad:rs": Vector2(160, 102), "pad:y": Vector2(204, 50), "pad:a": Vector2(204, 84),
	"pad:x": Vector2(187, 67), "pad:b": Vector2(221, 67), "pad:view": Vector2(112, 62), "pad:start": Vector2(148, 62),
	"pad:dpad": Vector2(100, 102),
}


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(180, 124)


func _draw() -> void:
	var k := minf(size.x / 260.0, size.y / 170.0)
	var off := (size - Vector2(260, 170) * k) * 0.5
	var pts := PackedVector2Array()
	for p: Vector2 in BODY:
		pts.append(off + p * k)
	draw_colored_polygon(pts, InputGlyphs.panel())
	pts.append(pts[0])
	draw_polyline(pts, Color(InputGlyphs.jasmine(), 0.6), maxf(1.5, 3.0 * k), true)
	var h := 24.0 * k
	for id: String in PLACES:
		var at: Vector2 = off + (PLACES[id] as Vector2) * k
		if id == "pad:dpad":
			var arm := lit_id if InputGlyphs.DPAD.has(lit_id) else ""
			if arm != "":
				InputGlyphs.draw(self, arm, family, at, h * 1.4)
			else:
				_plain_dpad(at, h * 0.7)
			continue
		var stick_lit := (id == "pad:ls" and (lit_id == "pad:l3" or lit_id == "pad:ls")) or (id == "pad:rs" and (lit_id == "pad:r3" or lit_id == "pad:rs"))
		var size_h := h * (1.5 if id == "pad:ls" or id == "pad:rs" else 0.75 if InputGlyphs.SHOULDER.has(id) or InputGlyphs.TRIGGER.has(id) else 0.9 if id == "pad:view" or id == "pad:start" else 1.0)
		InputGlyphs.draw(self, id, family, at, size_h, id == lit_id or stick_lit)


func _plain_dpad(c: Vector2, r: float) -> void:
	var arm := r * 0.42
	draw_rect(Rect2(c + Vector2(-arm, -r), Vector2(arm * 2, r * 2)), InputGlyphs.panel(), true)
	draw_rect(Rect2(c + Vector2(-r, -arm), Vector2(r * 2, arm * 2)), InputGlyphs.panel(), true)
	draw_rect(Rect2(c + Vector2(-arm, -r), Vector2(arm * 2, r * 2)), InputGlyphs.jasmine(), false, 1.5)
	draw_rect(Rect2(c + Vector2(-r, -arm), Vector2(r * 2, arm * 2)), InputGlyphs.jasmine(), false, 1.5)
