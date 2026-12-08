class_name UiIcons
extends RefCounted
## The few HUD icons, drawn from lines so they stay crisp at any scale and cost no texture
## (free of any asset licence). White, thin, rounded: the same weight as the plates' rim
## (`PlateStyle`). `draw` paints icon `kind` centred on `c` inside radius `r`.
##
## The first three (pause, exit cross, jump) are the older hand-placed ones. The nine of the
## Marina controls prototype (G-575) are drawn on its 24 x 24 grid from the prototype's own
## outlines: get in, talk, pick up, horn, siren, gas, brake, run, swim, plus the hit fist and the
## door of GET OUT. For those, `r` is the radius of the circle the icon sits in and the icon
## fills half of it.

const PAUSE := &"pause"
const EXIT := &"exit"
const JUMP := &"jump"
const GET_IN := &"get_in"
const TALK := &"talk"
const PICK_UP := &"pick_up"
const HORN := &"horn"
const SIREN := &"siren"
const GAS := &"gas"
const BRAKE := &"brake"
const RUN := &"run"
const SWIM := &"swim"
const HIT := &"hit"
const DOOR := &"door"
## G-606..G-609: the camera button, the pause plates (play, map, settings, home, phone), the
## arrow steering buttons and the map's search, from the same prototype's outlines.
const CAMERA := &"camera"
const PLAY := &"play"
const MAP := &"map"
const SETTINGS := &"settings"
const HOME := &"home"
const PHONE := &"phone"
const LEFT := &"left"
const RIGHT := &"right"
const SEARCH := &"search"
## LOOK (G-chennai, the owner's bug report, 1 Dec 2026): a touch equivalent of the keyboard/pad
## LOOK BACK hold, which had no touch button. A backward-curving arrow, like a rewind glyph.
const LOOK := &"look"
const MENU_KINDS: Array[StringName] = [CAMERA, PLAY, MAP, SETTINGS, HOME, PHONE, LEFT, RIGHT, SEARCH, LOOK]

## Every grid icon; the order is the order of the prototype's list.
const GRID_KINDS: Array[StringName] = [GET_IN, TALK, PICK_UP, HORN, SIREN, GAS, BRAKE, RUN, SWIM, HIT, DOOR]

static var _shapes: Dictionary = {}


static func draw(ci: CanvasItem, kind: StringName, c: Vector2, r: float, colour: Color = UiTheme.ICON) -> void:
	var w := maxf(2.0, r * 0.16)
	match kind:
		PAUSE:
			for side: float in [-1.0, 1.0]:
				var x := c.x + side * r * 0.26
				ci.draw_line(Vector2(x, c.y - r * 0.38), Vector2(x, c.y + r * 0.38), colour, w * 1.5, true)
		EXIT:
			var a := r * 0.34
			ci.draw_line(c + Vector2(-a, -a), c + Vector2(a, a), colour, w, true)
			ci.draw_line(c + Vector2(-a, a), c + Vector2(a, -a), colour, w, true)
		JUMP:
			var a := r * 0.4
			ci.draw_polyline(PackedVector2Array([c + Vector2(-a, a * 0.45), c + Vector2(0.0, -a * 0.55), c + Vector2(a, a * 0.45)]), colour, w, true)
			ci.draw_line(c + Vector2(0.0, -a * 0.55), c + Vector2(0.0, a * 0.95), colour, w, true)
		_:
			_draw_grid(ci, kind, c, r * 0.5, colour)


## True for an icon this class can draw.
static func has(kind: StringName) -> bool:
	return kind in [PAUSE, EXIT, JUMP] or GRID_KINDS.has(kind) or MENU_KINDS.has(kind)


## Draws a grid icon `half` units from its centre to its edge (the prototype's 2.4em icon is
## half = 15.4 at the 915 base). Stroke 2.1 of 24, as in the prototype.
static func _draw_grid(ci: CanvasItem, kind: StringName, c: Vector2, half: float, colour: Color) -> void:
	var strokes := _strokes(kind)
	if strokes.is_empty():
		return
	var k := half * 2.0 / 24.0
	var w := maxf(1.6, 2.1 * k)
	for stroke: PackedVector2Array in strokes:
		var pts := PackedVector2Array()
		for p in stroke:
			pts.append(c + (p - Vector2(12, 12)) * k)
		if pts.size() == 1:
			ci.draw_circle(pts[0], w * 0.5, colour)
			continue
		ci.draw_polyline(pts, colour, w, true)
		# Round caps and joints.
		for p in pts:
			ci.draw_circle(p, w * 0.5, colour)


static func _strokes(kind: StringName) -> Array:
	if _shapes.is_empty():
		_build()
	return _shapes.get(kind, []) as Array


static func _p(coords: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(0, coords.size() - 1, 2):
		out.append(Vector2(float(coords[i]), float(coords[i + 1])))
	return out


static func _closed(coords: Array) -> PackedVector2Array:
	var out := _p(coords)
	out.append(out[0])
	return out


## A circular arc on the grid, centre (cx, cy), radius `rad`, from `a0` to `a1` degrees.
static func _arc(cx: float, cy: float, rad: float, a0: float, a1: float, steps: int = 10) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in steps + 1:
		var a := deg_to_rad(lerpf(a0, a1, float(i) / float(steps)))
		out.append(Vector2(cx + cos(a) * rad, cy + sin(a) * rad))
	return out


static func _build() -> void:
	# The outlines are the prototype's SVG paths, on the same 24-unit grid.
	_shapes[GET_IN] = [
		_closed([5, 17, 19, 17, 17.5, 12, 6.5, 12]),
		_p([7, 12, 8.5, 8, 15.5, 8, 17, 12]),
		_p([7.5, 17, 7.5, 19]),
		_p([16.5, 17, 16.5, 19]),
	]
	_shapes[TALK] = [
		_closed([4, 5, 20, 5, 20, 16, 11, 16, 7, 20, 7, 16, 4, 16]),
		_p([8, 9, 16, 9]),
		_p([8, 12, 13, 12]),
	]
	_shapes[PICK_UP] = [
		_closed([5, 12, 19, 12, 18, 20, 6, 20]),
		_p([12, 3, 12, 10]),
		_p([8.5, 7, 12, 10.5, 15.5, 7]),
	]
	_shapes[HORN] = [
		_closed([4, 10, 4, 14, 8, 14, 14, 18, 14, 6, 8, 10]),
		_arc(14.35, 12, 4.0, -48.6, 48.6),
		_arc(14.1, 12, 7.0, -45.6, 45.6),
	]
	_shapes[SIREN] = [
		_arc(12, 15, 6.0, 180.0, 360.0, 12) + PackedVector2Array([Vector2(18, 15), Vector2(6, 15)]),
		_p([4, 19, 20, 19]),
		_p([12, 3, 12, 6]),
		_p([4.5, 6, 6.6, 8.2]),
		_p([19.5, 6, 17.4, 8.2]),
	]
	_shapes[GAS] = [
		_closed([8, 3, 16, 3, 17, 20, 7, 20]),
		_p([9.5, 8, 14.5, 8]),
		_p([9.5, 12, 14.5, 12]),
		_p([9.5, 16, 14.5, 16]),
	]
	_shapes[BRAKE] = [
		_closed([5, 7, 19, 7, 19, 17, 5, 17]),
		_p([8, 11, 16, 11]),
		_p([8, 14, 16, 14]),
	]
	_shapes[RUN] = [
		_arc(15.5, 5, 1.8, 0.0, 360.0, 10),
		_p([14.5, 8.5, 11, 14]),
		_p([11, 14, 15, 17, 13, 21]),
		_p([11, 14, 8, 18, 4, 19]),
		_p([13.6, 10, 18, 12]),
		_p([13, 9.5, 9, 8.5, 6, 10.5]),
	]
	var wave := PackedVector2Array()
	for i in 19:
		var x := 3.0 + float(i)
		var seg := int((x - 3.0) / 6.0)
		var sign_ := -1.0 if seg == 1 else 1.0
		wave.append(Vector2(x, 17.0 - 1.2 * sign_ * sin(PI * fposmod(x - 3.0, 6.0) / 6.0)))
	_shapes[SWIM] = [
		wave,
		_p([6, 12, 11, 7, 15, 10]),
		_arc(17.5, 7.5, 1.5, 0.0, 360.0, 8),
	]
	_shapes[HIT] = [
		_closed([7, 13, 7, 9, 11, 9, 11, 7, 15, 7, 15, 9, 19, 9, 19, 14, 16, 20, 10, 20, 7, 17]),
		_p([11, 9, 11, 12]),
		_p([15, 9, 15, 12]),
	]
	_shapes[CAMERA] = [
		_closed([4, 8, 7, 8, 9, 5, 15, 5, 17, 8, 20, 8, 20, 19, 4, 19]),
		_arc(12, 13.5, 3.5, 0.0, 360.0, 14),
	]
	_shapes[PLAY] = [_closed([7, 5, 7, 19, 19, 12])]
	_shapes[MAP] = [
		_closed([3, 6, 9, 4, 15, 6, 21, 4, 21, 18, 15, 20, 9, 18, 3, 20]),
		_p([9, 4, 9, 18]),
		_p([15, 6, 15, 20]),
	]
	var cog := PackedVector2Array()
	for i in 17:
		var a := TAU * float(i) / 16.0
		var rad := 8.0 if i % 2 == 0 else 6.2
		cog.append(Vector2(12.0 + cos(a) * rad, 12.0 + sin(a) * rad))
	_shapes[SETTINGS] = [cog, _arc(12, 12, 3.0, 0.0, 360.0, 12)]
	_shapes[HOME] = [_closed([4, 11, 12, 4, 20, 11, 20, 20, 15, 20, 15, 14, 9, 14, 9, 20, 4, 20])]
	_shapes[PHONE] = [
		_closed([7, 3, 17, 3, 17, 21, 7, 21]),
		_p([10, 18, 14, 18]),
	]
	_shapes[LEFT] = [_closed([15, 5, 15, 19, 6, 12])]
	_shapes[RIGHT] = [_closed([9, 5, 9, 19, 18, 12])]
	_shapes[SEARCH] = [_arc(11, 11, 7.0, 0.0, 360.0, 16), _p([20, 20, 16.5, 16.5])]
	_shapes[LOOK] = [
		_arc(12, 13, 7.0, -210.0, 100.0, 14),
		_closed([4, 8, 4, 15, 10.5, 11.5]),
	]
	_shapes[DOOR] = [
		_p([14, 4, 19, 4, 19, 20, 14, 20]),
		_p([10, 8, 6, 12, 10, 16]),
		_p([6, 12, 15, 12]),
	]
