class_name AirportPaint
extends RefCounted
## Flat shapes for the airfield's pavement and paint (decision G-2102): rectangles, ribbons, polygons
## and the runway numbers, written into a `MeshBuilder` (plain arrays, safe on a worker thread).
## Every function takes positions as 2D points (x, z) of the builder's local frame and a height.
##
## Winding: `MeshBuilder.triangle` is counter-clockwise from the front, and a face is up when the
## 2D test below is positive (the rule `GroundMeshes.polygon` uses).

## A 3 by 5 block font for the runway designators, rows from the top, `#` painted.
const DIGITS: Dictionary = {
	"0": ["###", "#.#", "#.#", "#.#", "###"],
	"1": [".#.", "##.", ".#.", ".#.", "###"],
	"2": ["###", "..#", "###", "#..", "###"],
	"3": ["###", "..#", "###", "..#", "###"],
	"4": ["#.#", "#.#", "###", "..#", "..#"],
	"5": ["###", "#..", "###", "..#", "###"],
	"6": ["###", "#..", "###", "#.#", "###"],
	"7": ["###", "..#", ".#.", ".#.", ".#."],
	"8": ["###", "#.#", "###", "#.#", "###"],
	"9": ["###", "#.#", "###", "..#", "###"],
	"L": ["#..", "#..", "#..", "#..", "###"],
	"R": ["##.", "#.#", "##.", "#.#", "#.#"],
	"C": ["###", "#..", "#..", "#..", "###"],
}
## A painted square of the font, metres: a digit is 3 by 5 of them.
const CELL := 1.8
const DIGIT_GAP := 2.4


## One up-facing triangle, whichever way round the corners come.
static func tri_up(mb: MeshBuilder, a: Vector2, b: Vector2, c: Vector2, y: float, color: Color) -> void:
	var ia := mb.vertex(Vector3(a.x, y, a.y), Vector3.UP, Vector2.ZERO, color)
	var ib := mb.vertex(Vector3(b.x, y, b.y), Vector3.UP, Vector2.ZERO, color)
	var ic := mb.vertex(Vector3(c.x, y, c.y), Vector3.UP, Vector2.ZERO, color)
	if (b.y - a.y) * (c.x - a.x) - (b.x - a.x) * (c.y - a.y) > 0.0:
		mb.triangle(ia, ib, ic)
	else:
		mb.triangle(ia, ic, ib)


## A flat polygon (any outline `Geometry2D` can triangulate; a fan when it cannot).
static func polygon(mb: MeshBuilder, ring: PackedVector2Array, y: float, color: Color) -> void:
	if ring.size() < 3:
		return
	var tris := Geometry2D.triangulate_polygon(ring)
	if tris.is_empty():
		for i in range(1, ring.size() - 1):
			tri_up(mb, ring[0], ring[i], ring[i + 1], y, color)
		return
	for t in range(0, tris.size() - 2, 3):
		tri_up(mb, ring[tris[t]], ring[tris[t + 1]], ring[tris[t + 2]], y, color)


## A rectangle `length` long along unit `dir` and `width` across, centred on `c`.
static func rect(mb: MeshBuilder, c: Vector2, dir: Vector2, length: float, width: float, y: float, color: Color) -> void:
	var f := dir * (length / 2.0)
	var s := Vector2(-dir.y, dir.x) * (width / 2.0)
	tri_up(mb, c - f - s, c + f - s, c + f + s, y, color)
	tri_up(mb, c - f - s, c + f + s, c - f + s, y, color)


## A rectangle from point `a` to point `b`, `width` across.
static func between(mb: MeshBuilder, a: Vector2, b: Vector2, width: float, y: float, color: Color) -> void:
	var d := b - a
	var length := d.length()
	if length < 1e-3:
		return
	rect(mb, (a + b) / 2.0, d / length, length, width, y, color)


## A ribbon along a polyline: the corners are mitred (limited), so a curve is one strip.
static func ribbon(mb: MeshBuilder, points: Array[Vector2], width: float, y: float, color: Color) -> void:
	var n := points.size()
	if n < 2:
		return
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	var half := width / 2.0
	for i in n:
		var d0 := Vector2.ZERO
		var d1 := Vector2.ZERO
		if i > 0:
			d0 = (points[i] - points[i - 1]).normalized()
		if i < n - 1:
			d1 = (points[i + 1] - points[i]).normalized()
		var d := (d0 + d1).normalized() if (d0 + d1).length() > 0.2 else (d1 if d1 != Vector2.ZERO else d0)
		var nrm := Vector2(-d.y, d.x)
		var scale := 1.0
		if d0 != Vector2.ZERO and d1 != Vector2.ZERO:
			scale = minf(1.0 / maxf(nrm.dot(Vector2(-d1.y, d1.x)), 0.35), 2.5)
		left.append(points[i] + nrm * half * scale)
		right.append(points[i] - nrm * half * scale)
	for i in n - 1:
		tri_up(mb, left[i], right[i], right[i + 1], y, color)
		tri_up(mb, left[i], right[i + 1], left[i + 1], y, color)


## `text` painted on the pavement: its first character's lower left corner at `origin`, reading along
## `across` (unit, to the reader's right) with the tops of the letters towards `up` (unit).
## Centred on `origin` across the line when `centred`.
static func text(mb: MeshBuilder, text_value: String, origin: Vector2, across: Vector2, up: Vector2, y: float, color: Color, centred: bool = true) -> void:
	var total := text_width(text_value)
	var x0 := -total / 2.0 if centred else 0.0
	for k in text_value.length():
		var glyph: Array = DIGITS.get(text_value[k], []) as Array
		var left := x0 + k * (3.0 * CELL + DIGIT_GAP)
		for r in glyph.size():
			for c in 3:
				if str(glyph[r])[c] != "#":
					continue
				var cx := left + (c + 0.5) * CELL
				var cy := (4 - r + 0.5) * CELL
				rect(mb, origin + across * cx + up * cy, across, CELL, CELL, y, color)


static func text_width(text_value: String) -> float:
	return text_value.length() * 3.0 * CELL + maxi(text_value.length() - 1, 0) * DIGIT_GAP


## A light as a camera-facing card the lights' shader expands: `size` metres across at close range.
static func light(mb: MeshBuilder, at: Vector2, y: float, color: Color, size: float) -> void:
	mb.uv2 = Vector2(size, 0.0)
	var p := Vector3(at.x, y, at.y)
	var a := mb.vertex(p, Vector3.UP, Vector2(0, 0), color)
	var b := mb.vertex(p, Vector3.UP, Vector2(1, 0), color)
	var c := mb.vertex(p, Vector3.UP, Vector2(1, 1), color)
	var d := mb.vertex(p, Vector3.UP, Vector2(0, 1), color)
	mb.quad(a, b, c, d)


## An upright box (no floor) from `y0` to `y1`, `half_len` along `dir`, `half_wid` across, with colours
## for the walls and the roof; its faces also go to `faces` (collider triangles) when given.
static func box(mb: MeshBuilder, c: Vector2, dir: Vector2, half_len: float, half_wid: float, y0: float, y1: float, wall: Color, roof: Color, faces: PackedVector3Array = PackedVector3Array(), solid: bool = true) -> void:
	var f := dir * half_len
	var s := Vector2(-dir.y, dir.x) * half_wid
	var ring := PackedVector2Array([c - f - s, c + f - s, c + f + s, c - f + s])
	extrude(mb, ring, y0, y1, wall, roof, faces, solid)


## A prism of `ring` from `y0` to `y1`: outward walls (the winding of the ring does not matter) and a
## flat roof. Collider triangles go to `faces` when `solid`.
static func extrude(mb: MeshBuilder, ring: PackedVector2Array, y0: float, y1: float, wall: Color, roof: Color, faces: PackedVector3Array = PackedVector3Array(), solid: bool = true, wall_top: Color = Color(0, 0, 0, 0), band: float = 0.0) -> void:
	var n := ring.size()
	if n < 3:
		return
	var area := 0.0
	for i in n:
		var p := ring[i]
		var q := ring[(i + 1) % n]
		area += p.x * q.y - q.x * p.y
	var ccw := area > 0.0
	for i in n:
		var p := ring[i]
		var q := ring[(i + 1) % n]
		var e := q - p
		if e.length() < 0.05:
			continue
		var out := Vector2(e.y, -e.x).normalized() if ccw else Vector2(-e.y, e.x).normalized()
		var nrm := Vector3(out.x, 0.0, out.y)
		var split := y0 if wall_top.a == 0.0 else minf(y0 + band, y1)
		wall_quad(mb, p, q, y0, split, nrm, wall)
		if split < y1:
			wall_quad(mb, p, q, split, y1, nrm, wall_top)
		if solid:
			var a := Vector3(p.x, y0, p.y)
			var b := Vector3(q.x, y0, q.y)
			var c := Vector3(q.x, y1, q.y)
			var d := Vector3(p.x, y1, p.y)
			faces.append_array([a, b, c, a, c, d])
	polygon(mb, ring, y1, roof)
	if solid:
		var tris := Geometry2D.triangulate_polygon(ring)
		for t in range(0, tris.size() - 2, 3):
			for k in 3:
				var v := ring[tris[t + k]]
				faces.append(Vector3(v.x, y1, v.y))


## One wall quad p to q between two heights facing `nrm`.
static func wall_quad(mb: MeshBuilder, p: Vector2, q: Vector2, y0: float, y1: float, nrm: Vector3, color: Color) -> void:
	var a := mb.vertex(Vector3(p.x, y0, p.y), nrm, Vector2.ZERO, color)
	var b := mb.vertex(Vector3(q.x, y0, q.y), nrm, Vector2.ZERO, color)
	var c := mb.vertex(Vector3(q.x, y1, q.y), nrm, Vector2.ZERO, color)
	var d := mb.vertex(Vector3(p.x, y1, p.y), nrm, Vector2.ZERO, color)
	var geo := (Vector3(q.x, y0, q.y) - Vector3(p.x, y0, p.y)).cross(Vector3(0, y1 - y0, 0))
	if geo.dot(nrm) >= 0.0:
		mb.quad(a, b, c, d)
	else:
		mb.quad(a, d, c, b)
