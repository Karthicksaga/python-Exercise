class_name AirportBuild
extends RefCounted
## The geometry of one airfield (decision G-2102): runway, taxiway and apron surfaces, the paint on
## them, lights, a windsock, terminals, hangars, jet bridges and the control tower, as plain arrays
## and collider triangles. Built on a worker thread from an `AirportData` airport dictionary; the
## layer (`AirportLayer`) turns the arrays into nodes a step at a time.
##
## Everything is in a local frame: `origin` (world metres) is the frame's zero, +X east, +Z south,
## +Y up from the airfield's own ground (which is the world's ground: the map has no relief).
## Heights are a little over the city ground (0.0, the chunk's paving at 0.05) in strict layers, so
## the surfaces never share a plane: apron < taxiway < runway < paint. The runway is flat: one height.

const Y_APRON := 0.065
const Y_TAXI := 0.082
const Y_RUNWAY := 0.100
const Y_PAINT := 0.116
## The collider under a runway is a box this thick, so nothing tunnels through it, metres.
const SLAB := 1.2

const C_RUNWAY := Color(0.19, 0.19, 0.20)
const C_TAXI := Color(0.27, 0.27, 0.28)
const C_APRON := Color(0.52, 0.51, 0.48)
const C_WHITE := Color(0.90, 0.90, 0.87)
const C_YELLOW := Color(0.92, 0.74, 0.10)
const C_EDGE_WHITE := Color(1.0, 0.95, 0.80)
const C_EDGE_BLUE := Color(0.15, 0.30, 1.0)
const C_GREEN := Color(0.10, 1.0, 0.25)
const C_RED := Color(1.0, 0.12, 0.08)

## Detail levels: the phone's Low and Medium presets build the cheap one (G-2105).
const DETAIL_LOW := 0
const DETAIL_HIGH := 1

const NAVY := Color(0.25, 0.30, 0.38)

var id: String = ""
var origin: Vector2 = Vector2.ZERO
var detail: int = DETAIL_HIGH
var surface := MeshBuilder.new()
var paint := MeshBuilder.new()
var lights := MeshBuilder.new()
var buildings := MeshBuilder.new()
## Collider triangles of the taxiways, aprons and stands (flat, `Y_*` high), and of the buildings.
var ground_faces := PackedVector3Array()
var building_faces := PackedVector3Array()
## Runway slabs: `{centre: Vector3, size: Vector3, yaw: float}`, top at `Y_RUNWAY`.
var slabs: Array[Dictionary] = []
var light_count: int = 0
## Pavement polygons that would not triangulate (drawn as fans).
var fallbacks: int = 0
var stats: Dictionary = {}


## The geometry of an airport dictionary (`AirportData.airports[i]`).
static func create(a: Dictionary, level: int = DETAIL_HIGH) -> AirportBuild:
	var b := AirportBuild.new()
	b.id = str(a["id"])
	b.detail = level
	var bounds := a["bounds"] as Rect2
	b.origin = (bounds.position + bounds.end) / 2.0
	b.surface.uv2 = Vector2.ZERO
	b._ground(a)
	for r: Dictionary in a["runways"]:
		b._runway(r)
	b._taxi_paint(a)
	b._stands(a)
	b._buildings(a)
	b._tower(a)
	for w: Vector2 in a["windsocks"]:
		b._windsock(w)
	b.stats = {
		"surface_tris": b.surface.triangle_count(),
		"paint_tris": b.paint.triangle_count(),
		"lights": b.light_count,
		"building_tris": b.buildings.triangle_count(),
		"ground_faces": b.ground_faces.size() / 3,
		"fallbacks": b.fallbacks,
		"slabs": b.slabs.size(),
	}
	return b


func _l(p: Vector2) -> Vector2:
	return p - origin


func _ring(points: Array[Vector2]) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in points:
		out.append(_l(p))
	return out


## A flat piece of pavement: drawn and (as triangles) solid at height `y`.
func _flat(ring: PackedVector2Array, y: float, color: Color) -> void:
	if ring.size() < 3:
		return
	var tris := Geometry2D.triangulate_polygon(ring)
	if tris.is_empty():
		fallbacks += 1
		for i in range(1, ring.size() - 1):
			tris.append_array(PackedInt32Array([0, i, i + 1]))
	for t in range(0, tris.size() - 2, 3):
		var p0 := ring[tris[t]]
		var p1 := ring[tris[t + 1]]
		var p2 := ring[tris[t + 2]]
		AirportPaint.tri_up(surface, p0, p1, p2, y, color)
		for p: Vector2 in [p0, p1, p2]:
			ground_faces.append(Vector3(p.x, y, p.y))


## Aprons, stands and taxiways: surface and collider triangles at their own heights.
func _ground(a: Dictionary) -> void:
	for ap: Dictionary in a["aprons"]:
		_flat(_ring(ap["outline"] as Array[Vector2]), Y_APRON, C_APRON)
	for g: Dictionary in a["gates"]:
		var ring := PackedVector2Array()
		for p in AirportData.stand_polygon(g):
			ring.append(_l(p))
		_flat(ring, Y_APRON, C_APRON)
	for t: Dictionary in a["taxiways"]:
		var line := PackedVector2Array(t["points"] as Array[Vector2])
		for poly in Geometry2D.offset_polyline(line, float(t["width"]) / 2.0, Geometry2D.JOIN_ROUND, Geometry2D.END_BUTT):
			var ring := PackedVector2Array()
			for p in poly:
				ring.append(_l(p))
			_flat(ring, Y_TAXI, C_TAXI)


## One runway: the slab, the surface, the paint (edges, centre line, thresholds, numbers, aiming
## point, touchdown zone) and the lights (edge, threshold, approach).
func _runway(r: Dictionary) -> void:
	var ca := _l(r["center_a"] as Vector2)
	var cb := _l(r["center_b"] as Vector2)
	var dir := r["dir"] as Vector2
	var width := float(r["width"])
	var length := float(r["length"])
	var ends := r["ends"] as Array[Dictionary]
	var stop_a := float(ends[0]["stopway_m"])
	var stop_b := float(ends[1]["stopway_m"])
	var total := length + stop_a + stop_b
	var mid := (ca + cb) / 2.0 + dir * ((stop_b - stop_a) / 2.0)
	AirportPaint.rect(surface, mid, dir, total, width, Y_RUNWAY, C_RUNWAY)
	var yaw := atan2(-dir.x, -dir.y)
	slabs.append({"centre": Vector3(mid.x, Y_RUNWAY - SLAB / 2.0, mid.y), "size": Vector3(width, SLAB, total), "yaw": yaw})
	var side := Vector2(-dir.y, dir.x)
	# Edge lines: 0.9 m, a metre in from the edge, threshold to threshold.
	var edge := width / 2.0 - 1.4
	for sgn: float in [-1.0, 1.0]:
		AirportPaint.between(paint, ca + side * edge * sgn, cb + side * edge * sgn, 0.9, Y_PAINT, C_WHITE)
	# Centre line: 30 m dashes with 20 m gaps between the numbers' zones.
	var t := 80.0
	while t + 30.0 <= length - 80.0:
		AirportPaint.rect(paint, ca + dir * (t + 15.0), dir, 30.0, 0.9, Y_PAINT, C_WHITE)
		t += 50.0
	for k in 2:
		_runway_end(r, k)
	_runway_lights(r)


## The paint and approach lights at one end: threshold bars, the designator, the aiming point and
## touchdown zone bars (a runway longer than 1.2 km), the approach lights (longer than 1.5 km).
func _runway_end(r: Dictionary, k: int) -> void:
	var ends := r["ends"] as Array[Dictionary]
	var e := ends[k]
	var th := _l(e["threshold"] as Vector2)
	var dir := r["dir"] as Vector2
	var din := dir if k == 0 else -dir
	var rin := Vector2(-din.y, din.x)
	var width := float(r["width"])
	var length := float(r["length"])
	# Threshold bars: 1.8 m wide, 30 m long, a bar and a gap, none across the centre.
	var lat := 2.7
	while lat + 0.9 <= width / 2.0 - 1.8:
		for sgn: float in [-1.0, 1.0]:
			AirportPaint.rect(paint, th + din * 21.0 + rin * lat * sgn, din, 30.0, 1.8, Y_PAINT, C_WHITE)
		lat += 3.6
	# The designator, upright for a pilot on the approach, 12 m after the bars.
	AirportPaint.text(paint, str(e["ident"]), th + din * 54.0, rin, din, Y_PAINT, C_WHITE)
	if length < 1200.0:
		return
	var aim := 400.0 if length >= 2400.0 else 300.0
	for sgn: float in [-1.0, 1.0]:
		AirportPaint.rect(paint, th + din * (aim + 15.0) + rin * 11.0 * sgn, din, 30.0, 6.0, Y_PAINT, C_WHITE)
	# Touchdown zone pairs: bars 22.5 m by 1.8 m, three, two or one a side.
	var groups: Array = [[150.0, 3], [aim + 150.0, 2], [aim + 300.0, 2], [aim + 450.0, 1]] if length >= 2400.0 else [[150.0, 2], [450.0, 1]]
	if detail == DETAIL_LOW:
		groups = [[150.0, 2]]
	for gp: Array in groups:
		var at := float(gp[0])
		if at + 22.5 > length / 2.0:
			continue
		for sgn: float in [-1.0, 1.0]:
			for i in int(gp[1]):
				AirportPaint.rect(paint, th + din * (at + 11.25) + rin * (7.5 + 3.0 * i) * sgn, din, 22.5, 1.8, Y_PAINT, C_WHITE)
	if length >= 1500.0:
		_approach_lights(th, din, rin)


## Approach lights: a centre line of five-light bars every 30 m (60 m on the phone's cheap level) out
## to 300 m before the threshold, with a crossbar at 150 m.
func _approach_lights(th: Vector2, din: Vector2, rin: Vector2) -> void:
	var step := 30.0 if detail == DETAIL_HIGH else 60.0
	var d := step
	while d <= 300.0:
		var c := th - din * d
		for i in range(-2, 3):
			_light(c + rin * 1.5 * i, 0.3, C_EDGE_WHITE, 1.1)
		d += step
	for i in range(-5, 6):
		if i != 0:
			_light(th - din * 150.0 + rin * 3.0 * i, 0.3, C_EDGE_WHITE, 1.1)


func _runway_lights(r: Dictionary) -> void:
	var ca := _l(r["center_a"] as Vector2)
	var dir := r["dir"] as Vector2
	var side := Vector2(-dir.y, dir.x)
	var width := float(r["width"])
	var length := float(r["length"])
	var spacing := 60.0 if detail == DETAIL_HIGH else 120.0
	var off := width / 2.0 + 1.5
	var t := 0.0
	while t <= length + 0.1:
		for sgn: float in [-1.0, 1.0]:
			_light(ca + dir * t + side * off * sgn, 0.35, C_EDGE_WHITE, 1.3)
		t += spacing
	# Threshold bars of green lights, end bars of red a little outside them.
	var ends := r["ends"] as Array[Dictionary]
	for k in 2:
		var th := _l(ends[k]["threshold"] as Vector2)
		var din := dir if k == 0 else -dir
		var rin := Vector2(-din.y, din.x)
		var step := 3.0 if detail == DETAIL_HIGH else 6.0
		var lat := -width / 2.0
		while lat <= width / 2.0 + 0.01:
			_light(th - din * 0.6 + rin * lat, 0.3, C_GREEN, 1.2)
			_light(th + din * 0.6 + rin * lat, 0.3, C_RED, 1.0)
			lat += step


func _light(at: Vector2, y: float, color: Color, size: float) -> void:
	AirportPaint.light(lights, at, y, color, size)
	light_count += 1


## Yellow taxiway centre lines (not over a runway), hold-short lines and taxiway edge lights.
func _taxi_paint(a: Dictionary) -> void:
	var runways := a["runways"] as Array[Dictionary]
	for t: Dictionary in a["taxiways"]:
		var pts := t["points"] as Array[Vector2]
		var run: Array[Vector2] = []
		for i in pts.size():
			var inside := false
			for r: Dictionary in runways:
				if _on_runway(pts[i], r, 1.0):
					inside = true
			if inside:
				if run.size() >= 2:
					AirportPaint.ribbon(paint, run, 0.4, Y_PAINT, C_YELLOW)
				run = []
				continue
			run.append(_l(pts[i]))
		if run.size() >= 2:
			AirportPaint.ribbon(paint, run, 0.4, Y_PAINT, C_YELLOW)
		_taxi_lights(pts, float(t["width"]), runways)
	# Hold-short lines: two solid yellow bars across the taxiway.
	for h: Dictionary in a["holding_points"]:
		var p := h["pos"] as Vector2
		var tangent := _taxi_tangent(a, p)
		var across := Vector2(-tangent.y, tangent.x)
		for off: float in [-0.7, 0.7]:
			AirportPaint.rect(paint, _l(p) + tangent * off, across, 20.0, 0.45, Y_PAINT, C_YELLOW)


static func _on_runway(p: Vector2, r: Dictionary, margin: float) -> bool:
	var dir := r["dir"] as Vector2
	var rel := p - (r["center_a"] as Vector2)
	var along := rel.dot(dir)
	return along >= -margin and along <= float(r["length"]) + margin and absf(rel.dot(Vector2(-dir.y, dir.x))) <= float(r["width"]) / 2.0 + margin


static func _taxi_tangent(a: Dictionary, p: Vector2) -> Vector2:
	var best := INF
	var out := Vector2.RIGHT
	for t: Dictionary in a["taxiways"]:
		var pts := t["points"] as Array[Vector2]
		for i in pts.size() - 1:
			var q := Geometry2D.get_closest_point_to_segment(p, pts[i], pts[i + 1])
			var d := q.distance_squared_to(p)
			if d < best and pts[i].distance_squared_to(pts[i + 1]) > 0.01:
				best = d
				out = (pts[i + 1] - pts[i]).normalized()
	return out


## Blue lights along a taxiway's edges (one edge, wider spaced, on the cheap level).
func _taxi_lights(pts: Array[Vector2], width: float, runways: Array[Dictionary]) -> void:
	var spacing := 45.0 if detail == DETAIL_HIGH else 90.0
	var next := 0.0
	for i in pts.size() - 1:
		var d := pts[i + 1] - pts[i]
		var seg := d.length()
		if seg < 0.1:
			continue
		var dir := d / seg
		var side := Vector2(-dir.y, dir.x)
		var at := next
		while at <= seg:
			var p := pts[i] + dir * at
			var skip := false
			for r: Dictionary in runways:
				skip = skip or _on_runway(p, r, width)
			if not skip:
				_light(_l(p + side * (width / 2.0 + 0.8)), 0.25, C_EDGE_BLUE, 0.9)
				if detail == DETAIL_HIGH:
					_light(_l(p - side * (width / 2.0 + 0.8)), 0.25, C_EDGE_BLUE, 0.9)
			at += spacing
		next = at - seg


## Yellow lead-in lines and stop bars on the stands (the cheap level leaves them out).
func _stands(a: Dictionary) -> void:
	if detail == DETAIL_LOW:
		return
	for g: Dictionary in a["gates"]:
		var h := deg_to_rad(float(g["heading_deg"]))
		var fwd := Vector2(sin(h), -cos(h))
		var p := _l(g["pos"] as Vector2)
		AirportPaint.between(paint, p - fwd * 4.0, p - fwd * 54.0, 0.3, Y_PAINT, C_YELLOW)
		AirportPaint.rect(paint, p - fwd * 3.0, Vector2(-fwd.y, fwd.x), 6.0, 0.3, Y_PAINT, C_YELLOW)


## The terminals and hangars (extruded from their mapped outlines; heights are estimates), the jet
## bridges of the gates that touch a terminal.
func _buildings(a: Dictionary) -> void:
	for t: Dictionary in a["terminals"]:
		var name := str(t["name"])
		var ring := _ring(t["outline"] as Array[Vector2])
		var height := 16.0 if name.contains("International") or name.ends_with("2") else (9.0 if name.contains("Cargo") else 12.0)
		var tint := _tint(int(t["osm_id"]), 0.05)
		AirportPaint.extrude(buildings, ring, 0.0, height, Color(0.80, 0.78, 0.72) * tint, Color(0.58, 0.59, 0.61), building_faces, true, Color(0.30, 0.45, 0.55), 4.5)
	for h: Dictionary in a["hangars"]:
		var ring := _ring(h["outline"] as Array[Vector2])
		var tint := _tint(int(h["osm_id"]), 0.08)
		AirportPaint.extrude(buildings, ring, 0.0, 11.0, Color(0.70, 0.73, 0.70) * tint, Color(0.50, 0.52, 0.52), building_faces, true)
	# Jet bridges: from the terminal wall to the aircraft's door, 4.6 m up.
	var terminal_rings: Array[PackedVector2Array] = []
	for t: Dictionary in a["terminals"]:
		terminal_rings.append(PackedVector2Array(t["outline"] as Array[Vector2]))
	for g: Dictionary in a["gates"]:
		var gp := g["pos"] as Vector2
		var best := 14.0
		var wall := Vector2.INF
		for ring in terminal_rings:
			for i in ring.size():
				var q := Geometry2D.get_closest_point_to_segment(gp, ring[i], ring[(i + 1) % ring.size()])
				if q.distance_to(gp) < best:
					best = q.distance_to(gp)
					wall = q
		if wall == Vector2.INF:
			continue
		var h := deg_to_rad(float(g["heading_deg"]))
		var tip := gp - Vector2(sin(h), -cos(h)) * 5.0
		var d := tip - wall
		if d.length() < 1.0:
			continue
		AirportPaint.box(buildings, _l((wall + tip) / 2.0), d.normalized(), d.length() / 2.0, 1.5, 4.0, 6.8, Color(0.78, 0.78, 0.76), Color(0.62, 0.62, 0.62), PackedVector3Array(), false)


static func _tint(seed_id: int, spread: float) -> Color:
	var v := 1.0 + (float(posmod(seed_id * 2654435761, 1000)) / 1000.0 - 0.5) * 2.0 * spread
	return Color(v, v, v)


## The control tower: a base block, a shaft and a glass cab (invented in the data when the map has none).
func _tower(a: Dictionary) -> void:
	var tp := _l((a["tower"] as Dictionary)["pos"] as Vector2)
	AirportPaint.box(buildings, tp, Vector2.RIGHT, 7.0, 6.0, 0.0, 6.0, Color(0.78, 0.76, 0.70), Color(0.55, 0.55, 0.56), building_faces)
	_prism(tp, 3.0, 6.0, 36.0, 10, Color(0.82, 0.82, 0.80), Color(0.82, 0.82, 0.80), true)
	_prism(tp, 5.6, 36.0, 40.5, 10, Color(0.20, 0.34, 0.42), Color(0.55, 0.55, 0.56), true)
	_prism(tp, 5.9, 40.5, 41.2, 10, Color(0.60, 0.60, 0.60), Color(0.60, 0.60, 0.60), false)
	# A mast and a red beacon on the cab's roof.
	AirportPaint.box(buildings, tp, Vector2.RIGHT, 0.15, 0.15, 41.2, 46.0, Color(0.5, 0.5, 0.5), Color(0.5, 0.5, 0.5), PackedVector3Array(), false)
	_light(tp, 46.3, C_RED, 1.6)


## A regular prism (a drum) of `sides` sides between two heights.
func _prism(c: Vector2, radius: float, y0: float, y1: float, sides: int, wall: Color, roof: Color, solid: bool) -> void:
	var ring := PackedVector2Array()
	for i in sides:
		var ang := TAU * i / sides
		ring.append(c + Vector2(cos(ang), sin(ang)) * radius)
	AirportPaint.extrude(buildings, ring, y0, y1, wall, roof, building_faces, solid)


## A windsock: pole and a striped sock streaming north-east.
func _windsock(w: Vector2) -> void:
	var p := _l(w)
	AirportPaint.box(buildings, p, Vector2.RIGHT, 0.12, 0.12, 0.0, 6.5, Color(0.85, 0.85, 0.85), Color(0.85, 0.85, 0.85), PackedVector3Array(), false)
	var dir := Vector2(sin(deg_to_rad(45.0)), -cos(deg_to_rad(45.0)))
	var side := Vector2(-dir.y, dir.x)
	var segs := 4
	for s in segs:
		var color := Color(1.0, 0.45, 0.05) if s % 2 == 0 else Color(0.95, 0.95, 0.92)
		var r0 := lerpf(0.5, 0.22, float(s) / segs)
		var r1 := lerpf(0.5, 0.22, float(s + 1) / segs)
		var x0 := 0.15 + s * 0.8
		var x1 := 0.15 + (s + 1) * 0.8
		var ring0: Array[Vector3] = []
		var ring1: Array[Vector3] = []
		for k in 6:
			var ang := TAU * k / 6
			var off0 := side * cos(ang) * r0
			var off1 := side * cos(ang) * r1
			ring0.append(Vector3(p.x + dir.x * x0 + off0.x, 6.1 + sin(ang) * r0, p.y + dir.y * x0 + off0.y))
			ring1.append(Vector3(p.x + dir.x * x1 + off1.x, 6.1 + sin(ang) * r1, p.y + dir.y * x1 + off1.y))
		for k in 6:
			var k2 := (k + 1) % 6
			var mid := (ring0[k] + ring0[k2] + ring1[k] + ring1[k2]) / 4.0
			var nrm := (mid - Vector3(p.x + dir.x * (x0 + x1) / 2.0, 6.1, p.y + dir.y * (x0 + x1) / 2.0)).normalized()
			var ia := buildings.vertex(ring0[k], nrm, Vector2.ZERO, color)
			var ib := buildings.vertex(ring0[k2], nrm, Vector2.ZERO, color)
			var ic := buildings.vertex(ring1[k2], nrm, Vector2.ZERO, color)
			var id_ := buildings.vertex(ring1[k], nrm, Vector2.ZERO, color)
			var geo := (ring0[k2] - ring0[k]).cross(ring1[k] - ring0[k])
			if geo.dot(nrm) >= 0.0:
				buildings.quad(ia, ib, ic, id_)
			else:
				buildings.quad(ia, id_, ic, ib)
