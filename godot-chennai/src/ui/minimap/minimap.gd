class_name Minimap
extends Control
## The corner minimap (G-281; a rounded square since G-608): a translucent plate round the player with the roads, an
## arrow for the player, the mission's marker and, when that marker is off the plate, an arrow
## pinned to the edge with the distance in metres. The map turns with the player (what is ahead
## is up) or stays north-up (`MapSettings`). Hazard zones and a followed target (the Monsoon Night
## flood, a tail) are drawn on it as before (G-144).
##
## Cheap by design: the road lines are one `draw_multiline` each, drawn in world metres under one
## canvas transform; `set_view` is called at 10 Hz at most and only then is anything redrawn. The
## disc clips the roads with `clip_children`, so nothing is computed per segment.

const PLATE := 136.0
## Metres from the plate's centre to its edge.
const RANGE := 260.0
const MARKER_INSET := 10.0
const TEXT_SIZE := 12
## G-608 (the Marina prototype): a rounded square, about a third more map in the same corner than
## the old disc; corner radius as a share of the side.
const CORNER := 0.22
## The turn strip under the plate while a route is set: next turn's arrow, distance, street
## (Tamil first). Its height and the gap above it; the HUD keeps this room free under the plate.
## Three lines: the arrow and the distance, the street, then the distance left and minutes
## (G-608; the only route readout since the centre card went, owner 28 Nov 2026).
const STRIP_HEIGHT := 60.0
const STRIP_GAP := 4.0

signal pressed

var projection := MapProjection.new()
var roads: MapRoads = null
## The railway round the player (G-465), drawn when `settings.rail_shown`; `cheap` (the Low
## preset) draws it without casing, tunnels or names (colours kept).
var rail: MapRail = null
var cheap := false
## Station names drawn on the plate at most (the nearest).
const RAIL_NAMES := 3
## [{x, z, radius, kind, depth (0..1), label}] in world metres.
var zones: Array[Dictionary] = []
## Marker 0 is the mission's: [{x, z, kind, label, radius}] in world metres.
var markers: Array[Dictionary] = []
var player := Vector2.ZERO
var heading := 0.0
var quarry := Vector2.INF
var route_polyline := PackedVector2Array()
var route_destination := Vector2.INF
var settings: MapSettings = null
## How many times `set_view` was called (tests count refreshes).
var updates := 0

var _disc: _Layer
var _content: _Layer
var _overlay: _Layer
## The turn strip (hidden with no route): the arrow kind (`&"left"`, `&"right"`, `&"slight_left"`,
## `&"slight_right"`, `&"uturn"`, `&"straight"`, `&"arrive"`), the distance and the street.
var turn_strip: _Layer
var turn_arrow: StringName = &""
var turn_distance: String = ""
var turn_street: String = ""
## The route's distance left and minutes ("5.9 km left · 14 min"), "" for none.
var turn_left: String = ""
var _font := ThemeDB.fallback_font


## A child Control that paints with a callable (so one script holds all three layers).
class _Layer extends Control:
	var painter := Callable()

	func _draw() -> void:
		if painter.is_valid():
			painter.call(self)


func _init() -> void:
	name = "Minimap"
	custom_minimum_size = Vector2(PLATE, PLATE)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	projection.pixels_per_metre = PLATE / 2.0 / RANGE
	_disc = _make_layer("Disc", _paint_disc, self)
	_disc.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	_content = _make_layer("Content", _paint_content, _disc)
	_overlay = _make_layer("Overlay", _paint_overlay, self)
	turn_strip = _make_layer("TurnStrip", _paint_strip, self)
	turn_strip.set_anchors_preset(Control.PRESET_TOP_LEFT)
	turn_strip.visible = false
	resized.connect(_place_strip)


func _ready() -> void:
	if settings == null:
		settings = MapSettings.shared()
	settings.changed.connect(_apply_settings)
	_apply_settings()


func _make_layer(layer_name: String, painter: Callable, parent: Control) -> _Layer:
	var l := _Layer.new()
	l.name = layer_name
	l.painter = painter
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent.add_child(l)
	return l


func _gui_input(event: InputEvent) -> void:
	# One finger is both a touch and an emulated click on a phone: count it once (G-492).
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		accept_event()
		return
	var tapped := false
	if event is InputEventMouseButton:
		var b := event as InputEventMouseButton
		tapped = b.pressed and b.button_index == MOUSE_BUTTON_LEFT
	elif event is InputEventScreenTouch:
		tapped = (event as InputEventScreenTouch).pressed
	if tapped:
		pressed.emit()
		accept_event()


## The plate's size in pixels (the corner it sits in decides): the same view shows less or more.
func set_plate(pixels: float) -> void:
	projection.pixels_per_metre = pixels / 2.0 / RANGE
	_redraw()


func _apply_settings() -> void:
	projection.rotate_with_heading = settings.rotating
	_redraw()


## One update (the layer calls it at 10 Hz at most). `at` and `yaw` are the player's, `hazards`
## the zones to show, `nearby` the road lines, `points` the markers (first: the mission's),
## `followed` a target to follow (Vector2.INF: none).
func set_view(at: Vector2, yaw: float, hazards: Array[Dictionary], nearby: MapRoads, points: Array[Dictionary], followed: Vector2) -> void:
	updates += 1
	player = at
	heading = yaw
	zones = hazards
	roads = nearby
	markers = points
	quarry = followed
	projection.centre = at
	projection.heading = yaw
	_redraw()


## The mission marker's world point, or Vector2.INF.
func marker_point() -> Vector2:
	return Vector2(float(markers[0]["x"]), float(markers[0]["z"])) if not markers.is_empty() else Vector2.INF


## Sets the active remaining route polyline (and optional destination pin) and redraws content layers.
func set_route(poly: PackedVector2Array, dest: Vector2 = Vector2.INF) -> void:
	route_polyline = poly
	route_destination = dest
	if poly.size() < 2:
		route_destination = Vector2.INF
		clear_turn()
	_redraw()


func _redraw() -> void:
	if _disc == null:
		return
	_disc.queue_redraw()
	_content.queue_redraw()
	_overlay.queue_redraw()


func _centre() -> Vector2:
	return size / 2.0


func _radius() -> float:
	return minf(size.x, size.y) / 2.0


## The plate's outline: a rounded square inside the control.
func shape() -> PackedVector2Array:
	var r := Rect2(Vector2.ZERO, size).grow(-1.0)
	return PlateStyle.outline(r, Vector4.ONE * minf(size.x, size.y) * CORNER, 8)


func _paint_disc(l: Control) -> void:
	var pts := shape()
	if pts.size() >= 3:
		l.draw_colored_polygon(pts, Color(0.06, 0.07, 0.09, 0.62))


## The turn strip flashes once when a turn comes within this many metres (the night-nav pass, restored
## from the uncommitted worktree, 29 Nov 2026): a glance tells the player "this one, now".
const PULSE_DISTANCE := 60.0
## Emitted on each flash (tests count them).
signal pulsed
var pulse_count := 0
## The turn (arrow and street) that flashed last, so it flashes once.
var _pulsed_turn: String = ""


## The next turn on the route, shown under the plate; `arrow` &"" hides the strip. `distance_m`,
## when known (>= 0), flashes the strip once as the turn comes within PULSE_DISTANCE.
func set_turn(arrow: StringName, distance_text: String, street: String, left: String = "", distance_m: float = -1.0) -> void:
	_maybe_pulse(arrow, street, distance_m)
	if arrow == turn_arrow and distance_text == turn_distance and street == turn_street and left == turn_left and turn_strip.visible == (arrow != &""):
		return
	turn_arrow = arrow
	turn_distance = distance_text
	turn_street = street
	turn_left = left
	turn_strip.visible = arrow != &""
	_place_strip()
	turn_strip.queue_redraw()


func clear_turn() -> void:
	set_turn(&"", "", "")
	_pulsed_turn = ""


func _maybe_pulse(arrow: StringName, street: String, distance_m: float) -> void:
	if arrow == &"" or distance_m < 0.0 or distance_m >= PULSE_DISTANCE:
		return
	var key := "%s|%s" % [arrow, street]
	if key == _pulsed_turn:
		return
	_pulsed_turn = key
	pulse_count += 1
	pulsed.emit()
	if is_inside_tree():
		var tw := create_tween()
		tw.tween_property(turn_strip, "modulate", Color(1.7, 1.35, 0.55, 1.0), 0.12)
		tw.tween_property(turn_strip, "modulate", Color.WHITE, 0.4)


func _place_strip() -> void:
	turn_strip.position = Vector2(0.0, size.y + STRIP_GAP)
	turn_strip.size = Vector2(size.x, STRIP_HEIGHT)


## The strip's words: the distance, then the street (as given: Tamil first when known).
func strip_text() -> String:
	return ("%s  %s  %s" % [turn_distance, turn_street, turn_left]).strip_edges()


func _paint_strip(l: Control) -> void:
	if turn_arrow == &"":
		return
	var r := Rect2(Vector2.ZERO, l.size)
	l.draw_colored_polygon(PlateStyle.outline(r, Vector4.ONE * 12.0, 6), Color(0.047, 0.059, 0.086, 0.8))
	var rim := PlateStyle.outline(r.grow(-0.5), Vector4.ONE * 12.0, 6)
	rim.append(rim[0])
	l.draw_polyline(rim, PlateStyle.RIM, 1.5, true)
	var c := Vector2(16.0, 15.0)
	_draw_turn_arrow(l, turn_arrow, c, 8.0)
	# The distance to the turn is what a driver reads first: bigger, in the HUD's amber.
	l.draw_string(_font, Vector2(31.0, c.y + 6.0), turn_distance, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 39.0, TEXT_SIZE + 4, UiTheme.AMBER)
	var street := fit_street(turn_street, _font, TEXT_SIZE - 1, r.size.x - 20.0)
	l.draw_string(_font, Vector2(10.0, 39.0), street, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 20.0, TEXT_SIZE - 1, Color(1, 1, 1, 0.9))
	if turn_left != "":
		var left := fit_street(turn_left, _font, TEXT_SIZE - 2, r.size.x - 20.0)
		l.draw_string(_font, Vector2(10.0, r.size.y - 7.0), left, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 20.0, TEXT_SIZE - 2, Color(1, 1, 1, 0.62))


## The street as it fits `room`: both names, else the first (Tamil when known) whole, else that
## cut with an ellipsis (never a word cut off with no sign).
static func fit_street(street: String, font: Font, font_size: int, room: float) -> String:
	var options: Array[String] = [street]
	if street.contains(" · "):
		options.append(street.get_slice(" · ", 0))
	for o in options:
		if font.get_string_size(o, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= room:
			return o
	var t := options[-1]
	while t.length() > 1 and font.get_string_size(t + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > room:
		t = t.left(t.length() - 1)
	return t.strip_edges() + "…"


## The prototype's amber turn arrows: a bent shaft and a head, by kind.
static func _draw_turn_arrow(l: Control, kind: StringName, c: Vector2, s: float) -> void:
	var col := UiTheme.AMBER
	var w := 2.4
	match kind:
		&"left", &"right", &"slight_left", &"slight_right":
			var dir := -1.0 if kind in [&"left", &"slight_left"] else 1.0
			var bend := 1.0 if kind in [&"left", &"right"] else 0.55
			var base := c + Vector2(-dir * s * 0.3, s)
			var knee := c + Vector2(-dir * s * 0.3, -s * 0.1)
			var tip := knee + Vector2(dir * s * bend, -s * (1.0 - bend) * 0.9)
			l.draw_polyline(PackedVector2Array([base, knee, tip]), col, w, true)
			var d := (tip - knee).normalized()
			var n := Vector2(-d.y, d.x)
			l.draw_polyline(PackedVector2Array([tip - d * 5.0 + n * 4.0, tip, tip - d * 5.0 - n * 4.0]), col, w, true)
		&"uturn":
			l.draw_polyline(PackedVector2Array([c + Vector2(s * 0.4, s), c + Vector2(s * 0.4, -s * 0.2)]), col, w, true)
			l.draw_arc(c + Vector2(0.0, -s * 0.2), s * 0.4, PI, TAU, 8, col, w, true)
			l.draw_polyline(PackedVector2Array([c + Vector2(-s * 0.4, -s * 0.2), c + Vector2(-s * 0.4, s * 0.6)]), col, w, true)
			l.draw_polyline(PackedVector2Array([c + Vector2(-s * 0.8, s * 0.2), c + Vector2(-s * 0.4, s * 0.6), c + Vector2(0.0, s * 0.2)]), col, w, true)
		&"arrive":
			l.draw_circle(c, s * 0.55, col)
			l.draw_circle(c, s * 0.25, Color(0.047, 0.059, 0.086, 1.0))
		_:
			l.draw_line(c + Vector2(0.0, s), c + Vector2(0.0, -s), col, w, true)
			l.draw_polyline(PackedVector2Array([c + Vector2(-4.0, -s + 5.0), c + Vector2(0.0, -s), c + Vector2(4.0, -s + 5.0)]), col, w, true)


## The arrow kind for a router manoeuvre ("TURN LEFT", "SLIGHT RIGHT", "U-TURN", "ARRIVE"...).
static func arrow_for(maneuver: String) -> StringName:
	match maneuver:
		"TURN LEFT":
			return &"left"
		"TURN RIGHT":
			return &"right"
		"SLIGHT LEFT":
			return &"slight_left"
		"SLIGHT RIGHT":
			return &"slight_right"
		"U-TURN":
			return &"uturn"
		"ARRIVE":
			return &"arrive"
	return &"straight"


func _paint_content(l: Control) -> void:
	var ppm := projection.pixels_per_metre
	var rot := projection.angle()
	# World metres drawn under one transform: point' = centre_px + R * ppm * (q - view centre).
	l.draw_set_transform(_centre() - projection.centre.rotated(rot) * ppm, rot, Vector2(ppm, ppm))
	if roads != null:
		if not roads.minor.is_empty():
			l.draw_multiline(roads.minor, Color(1, 1, 1, 0.20), 1.0 / ppm)
		if not roads.major.is_empty():
			l.draw_multiline(roads.major, Color(1, 0.93, 0.78, 0.55), 2.2 / ppm)
	if rail_drawn():
		rail.draw_lines(l, ppm, 2.6, cheap)
		rail.draw_stations(l, ppm, 5.0, cheap)
	for z in zones:
		_paint_zone(l, z)
	if route_polyline.size() >= 2:
		l.draw_polyline(route_polyline, Color(0.06, 0.25, 0.45, 0.9), 5.0 / ppm)
		l.draw_polyline(route_polyline, Color("#38bdf8"), 2.8 / ppm)
		var end_pt: Vector2 = route_destination if route_destination != Vector2.INF else route_polyline[route_polyline.size() - 1]
		l.draw_circle(end_pt, 5.2 / ppm, UiTheme.AMBER)
		l.draw_circle(end_pt, 2.2 / ppm, Color(0.05, 0.06, 0.09, 1.0))
	if quarry != Vector2.INF:
		l.draw_circle(quarry, 4.0 / ppm, Color.WHITE)
	# Areas of the markers that are on the plate: a thin ring of the real size.
	for m in markers:
		var r := float(m.get("radius", 0.0))
		if r * ppm >= 5.0:
			var c := MarkerKind.colour_of(StringName(str(m.get("kind", "mission"))))
			l.draw_arc(Vector2(float(m["x"]), float(m["z"])), r, 0.0, TAU, 24, Color(c, 0.8), 1.5 / ppm)
	l.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _paint_zone(l: Control, z: Dictionary) -> void:
	var ppm := projection.pixels_per_metre
	var c := Vector2(float(z["x"]), float(z["z"]))
	var r := float(z["radius"])
	var w := 1.5 / ppm
	match str(z["kind"]):
		"flood":
			var depth := clampf(float(z.get("depth", 0.0)), 0.0, 1.0)
			l.draw_circle(c, r, Color(0.2, 0.5, 0.9, 0.35 + 0.35 * depth))
			l.draw_arc(c, r, 0.0, TAU, 24, Color(0.55, 0.8, 1.0, 0.9), w)
			if depth >= 0.55:
				l.draw_circle(c, r * 0.4, Color(0.05, 0.2, 0.6, 0.8))
		"strike":
			l.draw_circle(c, r, Color(0.95, 0.25, 0.2, 0.45))
			l.draw_arc(c, r, 0.0, TAU, 24, UiTheme.DANGER, w)
			l.draw_line(c + Vector2(-r, -r) * 0.5, c + Vector2(r, r) * 0.5, UiTheme.DANGER, 2.0 / ppm)
			l.draw_line(c + Vector2(-r, r) * 0.5, c + Vector2(r, -r) * 0.5, UiTheme.DANGER, 2.0 / ppm)
		_:
			l.draw_circle(c, r, Color(1.0, 0.72, 0.1, 0.4))
			l.draw_arc(c, r, 0.0, TAU, 24, UiTheme.AMBER, w)


## True when the railway is drawn on the plate now.
func rail_drawn() -> bool:
	return rail != null and not rail.is_empty() and settings != null and settings.rail_shown


## The station names written on the plate now (tests): the nearest RAIL_NAMES on it, not on Low.
func rail_labels() -> PackedStringArray:
	var out := PackedStringArray()
	if not rail_drawn() or cheap:
		return out
	var radius := _radius()
	var order: Array[int] = []
	for i in rail.station_points.size():
		if projection.offset_of(rail.station_points[i]).length() < radius - 14.0:
			order.append(i)
	order.sort_custom(func(a: int, b: int) -> bool: return rail.station_points[a].distance_squared_to(player) < rail.station_points[b].distance_squared_to(player))
	var nearest: Array[int] = order.slice(0, RAIL_NAMES)
	for i in nearest:
		out.append(rail.station_names[i])
	return out


func _paint_rail_names(l: Control) -> void:
	if not rail_drawn() or cheap:
		return
	for p in rail_name_rects():
		var r: Rect2 = p["rect"]
		var tp := Vector2(r.position.x, r.end.y)
		l.draw_string_outline(_font, tp, str(p["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE - 1, 4, Color(0, 0, 0, 0.85))
		l.draw_string(_font, tp, str(p["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE - 1, Color(1, 1, 1, 0.9))


## Where the station names go (G-1959): [{text, rect}], the nearest station's first, each inside the
## plate (a long one shortened) and none over another (St. Thomas Mount's three stations were).
func rail_name_rects() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var c := _centre()
	var names := rail_labels()
	var order: Array[int] = []
	for i in rail.station_points.size():
		if names.has(rail.station_names[i]):
			order.append(i)
	order.sort_custom(func(a: int, b: int) -> bool: return rail.station_points[a].distance_squared_to(player) < rail.station_points[b].distance_squared_to(player))
	for i in order:
		var text: String = rail.station_names[i]
		var box := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE - 1)
		while box.x > size.x - 8.0 and text.length() > 2:
			text = text.trim_suffix("…").left(-1).strip_edges() + "…"
			box = _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE - 1)
		var at := c + projection.offset_of(rail.station_points[i])
		var rect := Rect2(clampf(at.x - box.x / 2.0, 4.0, maxf(4.0, size.x - box.x - 4.0)), at.y - 7.0 - box.y, box.x, box.y)
		if out.any(func(p: Dictionary) -> bool: return (p["rect"] as Rect2).intersects(rect)):
			continue
		out.append({"text": text, "rect": rect})
	return out


func _paint_overlay(l: Control) -> void:
	var c := _centre()
	var radius := _radius()
	var rim := shape()
	if rim.size() >= 3:
		rim.append(rim[0])
		l.draw_polyline(rim, Color(1, 1, 1, 0.35), 2.0, true)
	_paint_rail_names(l)
	for i in markers.size():
		var m := markers[i]
		var kind := StringName(str(m.get("kind", "mission")))
		var colour: Color = m.get("colour", MarkerKind.colour_of(kind))
		var world := Vector2(float(m["x"]), float(m["z"]))
		var hit := projection.clamp_to_rect(world, size * 0.5, MARKER_INSET + minf(size.x, size.y) * CORNER * 0.3)
		var at: Vector2 = c + (hit["at"] as Vector2)
		# Marker 0 is the mission's unless it says it is not (G-595: with no mission, contacts lead).
		var lead := i == 0 and bool(m.get("primary", true))
		if bool(hit["inside"]):
			MapGlyphs.draw(l, kind, at, 6.0 if lead else (5.5 if kind == MarkerKind.CONTACT else 4.5), colour, str(m.get("letter", "")))
			if kind == MarkerKind.PLACE and not cheap:
				var pname := str(m.get("label", ""))
				if pname != "":
					var pw := _font.get_string_size(pname, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE - 1).x
					var ptp := Vector2(clampf(at.x - pw / 2.0, 4.0, size.x - pw - 4.0), at.y - 8.0)
					l.draw_string_outline(_font, ptp, pname, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE - 1, 4, Color(0, 0, 0, 0.85))
					l.draw_string(_font, ptp, pname, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE - 1, colour)
		elif lead:
			# The waypoint arrow: pinned to the edge, with how far it is.
			MapGlyphs.draw_arrow(l, at, hit["direction"], 8.0, colour)
			var text := MapProjection.distance_text(world.distance_to(player))
			var width := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE).x
			var inward: Vector2 = -(hit["direction"] as Vector2)
			var tp := (c + (hit["at"] as Vector2) + inward * 22.0) - Vector2(width / 2.0, -4.0)
			l.draw_string_outline(_font, tp, text, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE, 4, Color(0, 0, 0, 0.85))
			l.draw_string(_font, tp, text, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE, colour)
	# North: a letter that moves round the rim when the map turns.
	var north := Vector2.UP.rotated(projection.angle())
	var np := c + north * (radius - 10.0)
	if not markers.is_empty() and bool(markers[0].get("primary", true)) and bool(projection.clamp_to_rect(marker_point(), size * 0.5, MARKER_INSET + minf(size.x, size.y) * CORNER * 0.3)["inside"]):
		var near := MapProjection.distance_text(marker_point().distance_to(player))
		var w2 := _font.get_string_size(near, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE).x
		var label_y := size.y - 20.0 if (north.y > 0.65 and absf(np.x - c.x) < w2 * 0.5 + 12.0) else size.y - 8.0
		var p2 := Vector2(c.x - w2 / 2.0, label_y)
		l.draw_string_outline(_font, p2, near, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE, 4, Color(0, 0, 0, 0.85))
		l.draw_string(_font, p2, near, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE, MarkerKind.colour_of(StringName(str(markers[0].get("kind", "mission")))))
	# The player: an arrow pointing the way they face (up when the map turns).
	var fwd := Vector2.UP if projection.rotate_with_heading else Vector2(-sin(heading), -cos(heading))
	var side := Vector2(-fwd.y, fwd.x)
	var tip := c + fwd * 8.0
	l.draw_colored_polygon(PackedVector2Array([tip, c - fwd * 6.0 + side * 5.0, c - fwd * 2.5, c - fwd * 6.0 - side * 5.0]), Color.WHITE)
	l.draw_polyline(PackedVector2Array([tip, c - fwd * 6.0 + side * 5.0, c - fwd * 2.5, c - fwd * 6.0 - side * 5.0, tip]), Color(0.05, 0.06, 0.09, 0.9), 1.5)
	l.draw_string_outline(_font, np + Vector2(-4, 4), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE, 4, Color(0, 0, 0, 0.85))
	l.draw_string(_font, np + Vector2(-4, 4), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE, Color(1, 1, 1, 0.85))
