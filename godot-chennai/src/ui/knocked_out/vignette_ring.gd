class_name VignetteRing
extends Control
## A vignette that can close to a flat colour and open again like eyes (the knocked-out and
## wake-up screens, G-1172). One canvas item, one triangle list with per-vertex colours: a clear
## elliptical hole (not drawn at all), a soft band from clear to `colour`, then `colour` out past
## the screen's corners. No shader, no texture, no blur, so on a weak phone GPU (the Adreno 613
## that failed layered fades, chennai-game-design §4) it costs one flat full-screen pass at most;
## closed, it is a single rectangle. The fade to black is this ring with its colour turned black.

const SEGMENTS := 40

## Edge colour (its alpha is the edge's strength).
var colour: Color = Color.BLACK:
	set(v):
		colour = v
		queue_redraw()
## 1: the hole reaches past the screen's corners (only a faint edge shows); 0: closed.
var open: float = 1.0:
	set(v):
		open = clampf(v, 0.0, 1.0)
		queue_redraw()
## Height of the hole over its width at the same `open`: 1 a round vignette, small like eyelids.
var lid: float = 0.62:
	set(v):
		lid = clampf(v, 0.02, 1.5)
		queue_redraw()
## Width of the soft band as a share of the hole's half-width.
var softness: float = 0.55:
	set(v):
		softness = clampf(v, 0.05, 2.0)
		queue_redraw()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## True when nothing of the 3D view shows through.
func is_closed() -> bool:
	return open <= 0.001 and colour.a >= 0.999


func _draw() -> void:
	if colour.a <= 0.001:
		return
	var view := size
	if open <= 0.001:
		draw_rect(Rect2(Vector2.ZERO, view), colour)
		return
	var centre := view * 0.5
	var half_diag := centre.length()
	# At open = 1 the clear hole's edge lies at the corners; the band then reaches just past them.
	var rx := half_diag * 1.05 * open
	var ry := rx * lid
	var band := maxf(2.0, rx * softness)
	var far := half_diag * 3.0 + band
	var points := PackedVector2Array()
	var colours := PackedColorArray()
	var clear := Color(colour, 0.0)
	for i in SEGMENTS:
		var a := TAU * i / SEGMENTS
		var d := Vector2(cos(a), sin(a))
		points.append(centre + Vector2(d.x * rx, d.y * ry))
		colours.append(clear)
		points.append(centre + Vector2(d.x * (rx + band), d.y * (ry + band)))
		colours.append(colour)
		points.append(centre + d * far)
		colours.append(colour)
	var indices := PackedInt32Array()
	for i in SEGMENTS:
		var j := (i + 1) % SEGMENTS
		for ring in 2:
			var a0 := i * 3 + ring
			var b0 := j * 3 + ring
			for v: int in [a0, b0, a0 + 1, b0, b0 + 1, a0 + 1]:
				indices.append(v)
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), indices, points, colours)
