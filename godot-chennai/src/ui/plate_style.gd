class_name PlateStyle
extends RefCounted
## The "dashboard plate" every touch button is drawn as (G-575, from the owner-approved Marina
## controls prototype, `suggestions/2026-11-27-godot-buttons-beach-prototype.html`): a dark
## translucent plate with a soft shadow, a lighter top edge, a darker raised edge along the bottom
## and a thin rim; amber rim for "go", coral for "stop", white for neutral. Pressed, the plate
## sinks 2 units, shrinks 4 % and glows in its tone. Drawn from polygons (no texture, no shader),
## so it costs a handful of draw items per button and stays crisp at any scale.
##
## Sizes in the prototype are in `em` (12.8 px at the 915x412 base); `EM` is that unit here.

enum Tone { NEUTRAL, GO, STOP }

const EM := 12.8
## Kerb Stripe (G-1200): the plate is the ink ground, translucent; the rim jasmine; "stop" is chilli.
const PLATE := Color(0.043, 0.059, 0.102, 0.72)
const HIGHLIGHT := Color(1.0, 0.965, 0.898, 0.18)
const RIM := Color(1.0, 0.965, 0.898, 0.24)
const EDGE := Color(0, 0, 0, 0.35)
const CORAL := UiTheme.CHILLI
## Dark letters on amber: the Kerb Stripe ink.
const INK := UiTheme.INK
const TREAD_ALPHA: Array[float] = [0.35, 0.22, 0.12]


static func tone_colour(tone: int) -> Color:
	match tone:
		Tone.GO:
			return UiTheme.AMBER
		Tone.STOP:
			return CORAL
	return RIM


## The closed outline of `r` with corner radii `radii` (x top-left, y top-right, z bottom-right,
## w bottom-left), clockwise, each corner an arc of up to `segments` steps.
static func outline(r: Rect2, radii: Vector4, segments: int = 10) -> PackedVector2Array:
	var m := maxf(0.0, minf(r.size.x, r.size.y) * 0.5)
	var rad := PackedFloat32Array([clampf(radii.x, 0.0, m), clampf(radii.y, 0.0, m), clampf(radii.z, 0.0, m), clampf(radii.w, 0.0, m)])
	var centres: Array[Vector2] = [
		Vector2(r.position.x + rad[0], r.position.y + rad[0]),
		Vector2(r.end.x - rad[1], r.position.y + rad[1]),
		Vector2(r.end.x - rad[2], r.end.y - rad[2]),
		Vector2(r.position.x + rad[3], r.end.y - rad[3]),
	]
	var out := PackedVector2Array()
	for i in 4:
		var start := PI + float(i) * PI * 0.5
		var radius := rad[i]
		var steps := 1 if radius < 0.5 else clampi(int(radius * 0.7), 3, segments)
		for s in steps + 1:
			var a := start + PI * 0.5 * float(s) / float(steps)
			var pt := centres[i] + Vector2(cos(a), sin(a)) * radius
			# Where two arcs meet (a circle, a pill) the same point would come twice, which the
			# triangulator refuses.
			if out.is_empty() or out[out.size() - 1].distance_squared_to(pt) > 0.0001:
				out.append(pt)
	if out.size() > 1 and out[0].distance_squared_to(out[out.size() - 1]) <= 0.0001:
		out.remove_at(out.size() - 1)
	return out


## Draws one plate filling `rect` (the drawn shape; the hit area may be larger). `radii` as in
## `outline`. `pressed` is held or switched on.
static func draw_plate(ci: CanvasItem, rect: Rect2, radii: Vector4, tone: int = Tone.NEUTRAL, pressed: bool = false) -> void:
	var accent := tone_colour(tone)
	var body := rect
	var rad := radii
	if pressed:
		# Sinks and shrinks (translateY .15em, scale .96).
		var c := rect.get_center() + Vector2(0.0, EM * 0.15)
		body = Rect2(c - rect.size * 0.48, rect.size * 0.96)
		rad = radii * 0.96
		# The glow: a 0.45em ring in the tone.
		var ring := body.grow(EM * 0.225)
		var glow := Color(accent.r, accent.g, accent.b, 0.25) if tone != Tone.NEUTRAL else Color(UiTheme.AMBER, 0.22)
		var ring_pts := outline(ring, rad + Vector4.ONE * EM * 0.225)
		ring_pts.append(ring_pts[0])
		ci.draw_polyline(ring_pts, glow, EM * 0.45, true)
	# Shadow: three offset, growing, faint copies stand in for the blur.
	var drop := EM * (0.15 if pressed else 0.45)
	for i in 3:
		var grow := float(i) * EM * 0.18
		var s := Rect2(body.position + Vector2(0.0, drop), body.size).grow(grow)
		ci.draw_colored_polygon(outline(s, rad + Vector4.ONE * grow), Color(0, 0, 0, 0.17 - float(i) * 0.04))
	var pts := outline(body, rad)
	ci.draw_colored_polygon(pts, PLATE)
	if pressed and tone != Tone.NEUTRAL:
		ci.draw_colored_polygon(pts, Color(accent.r, accent.g, accent.b, 0.35))
	elif pressed:
		ci.draw_colored_polygon(pts, Color(UiTheme.AMBER, 0.2))
	# The lighter top edge: white fading to nothing over the top 38 %.
	var colours := PackedColorArray()
	var fade := maxf(1.0, body.size.y * 0.38)
	for p in pts:
		colours.append(Color(1, 1, 1, HIGHLIGHT.a * clampf(1.0 - (p.y - body.position.y) / fade, 0.0, 1.0)))
	ci.draw_polygon(pts, colours)
	# The raised edge: a dark band along the bottom, as tall as 0.25em, inside the shape.
	var band := PackedVector2Array([
		Vector2(body.position.x - 1.0, body.end.y - EM * 0.25),
		Vector2(body.end.x + 1.0, body.end.y - EM * 0.25),
		Vector2(body.end.x + 1.0, body.end.y + 1.0),
		Vector2(body.position.x - 1.0, body.end.y + 1.0),
	])
	for piece in Geometry2D.intersect_polygons(pts, band):
		ci.draw_colored_polygon(piece, EDGE)
	# The rim, drawn inside the edge.
	var rim_w := 2.0 if tone != Tone.NEUTRAL or pressed else 1.5
	var rim_col := accent if (tone != Tone.NEUTRAL or pressed) else RIM
	if pressed and tone == Tone.NEUTRAL:
		rim_col = UiTheme.AMBER
	var inner := body.grow(-rim_w * 0.5)
	var rim_pts := outline(inner, rad - Vector4.ONE * rim_w * 0.5)
	rim_pts.append(rim_pts[0])
	ci.draw_polyline(rim_pts, rim_col, rim_w, true)


## The pedal's grip marks: three bars, the first the brightest, centred on `c`, `width` across.
static func draw_tread(ci: CanvasItem, c: Vector2, width: float) -> void:
	var h := EM * 0.35
	for i in 3:
		var alpha := TREAD_ALPHA[i]
		var y := c.y + float(i) * EM * 0.7
		ci.draw_rect(Rect2(c.x - width * 0.5, y, width, h), Color(1, 1, 1, alpha), true)
