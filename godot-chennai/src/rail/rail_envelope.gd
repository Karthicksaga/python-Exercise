class_name RailEnvelope
extends RefCounted
## The space a train needs round every drawn track (G-2401): nothing solid (platform deck, pillar,
## mast, stair, roof) may stand in it. A train body is within HALF of the track's centre line from
## LOW to HIGH above the track's formation (estimated; platform edges are PLATFORM_EDGE = 1.75 out,
## so a platform at its own track passes).
##
## Built from every track of the rail file (sidings and yards too) and every line's own path (the
## trains follow it), with the line's height where it runs on a viaduct. Pure data, read-only after
## `build`: worker threads share it.

const HALF := 1.65
const LOW := 0.35
const HIGH := 4.8
## Where ground platforms and ramps are cut back to: this far from the centre line, metres.
const DECK_CUT := 1.72
## Pieces of a cut platform smaller than this (m²) or thinner on average than this (m) are left out.
const MIN_PIECE := 12.0
const MIN_THICK := 1.2
const CELL := 64.0


class Seg:
	extends RefCounted
	var a: Vector2
	var b: Vector2
	var ha: float = 0.0
	var hb: float = 0.0


var _cells: Dictionary[Vector2i, Array] = {}


static func build(network: RailNetwork) -> RailEnvelope:
	var e := RailEnvelope.new()
	for t in network.tracks:
		e.add_line(t.points, PackedFloat32Array())
	for line in network.lines:
		var pts := line.path.points
		var heights := line.heights if line.elevated() and line.heights.size() == pts.size() else PackedFloat32Array()
		e.add_line(pts, heights)
	return e


## Adds a track line; `heights` (formation height per point) empty: on the ground. Tunnel stretches
## (below RailLine.UNDERGROUND) are left out.
func add_line(points: PackedVector2Array, heights: PackedFloat32Array) -> void:
	for i in points.size() - 1:
		var s := Seg.new()
		s.a = points[i]
		s.b = points[i + 1]
		if not heights.is_empty():
			s.ha = heights[i]
			s.hb = heights[i + 1]
		if minf(s.ha, s.hb) < RailLine.UNDERGROUND or s.a.distance_squared_to(s.b) < 1e-6:
			continue
		var lo := s.a.min(s.b) - Vector2(HALF, HALF)
		var hi := s.a.max(s.b) + Vector2(HALF, HALF)
		for cx in range(floori(lo.x / CELL), floori(hi.x / CELL) + 1):
			for cz in range(floori(lo.y / CELL), floori(hi.y / CELL) + 1):
				var cell := Vector2i(cx, cz)
				if not _cells.has(cell):
					_cells[cell] = []
				_cells[cell].append(s)


## The segments whose envelope may touch `rect`.
func near(rect: Rect2) -> Array[Seg]:
	var out: Array[Seg] = []
	var seen: Dictionary[Seg, bool] = {}
	var lo := rect.position
	var hi := rect.end
	for cx in range(floori(lo.x / CELL), floori(hi.x / CELL) + 1):
		for cz in range(floori(lo.y / CELL), floori(hi.y / CELL) + 1):
			for item: Variant in _cells.get(Vector2i(cx, cz), []) as Array:
				var s := item as Seg
				if not seen.has(s):
					seen[s] = true
					out.append(s)
	return out


## How far a point at height `y` (above the ground) is inside a train's space, metres (0: clear).
func intrusion(p: Vector2, y: float) -> float:
	var worst := 0.0
	for item: Variant in _cells.get(Vector2i(floori(p.x / CELL), floori(p.y / CELL)), []) as Array:
		var s := item as Seg
		var ab := s.b - s.a
		var t := clampf((p - s.a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		var d := p.distance_to(s.a + ab * t)
		if d >= HALF:
			continue
		var h := lerpf(s.ha, s.hb, t)
		if y > h + LOW and y < h + HIGH:
			worst = maxf(worst, HALF - d)
	return worst


## The deepest a triangle of a solid reaches into a train's space, sampled every `step` metres.
## `centre`: the world point the vertices are local to.
func triangle_intrusion(a: Vector3, b: Vector3, c: Vector3, centre: Vector2, step: float = 0.45) -> float:
	var n := clampi(ceili(maxf(a.distance_to(b), maxf(b.distance_to(c), c.distance_to(a))) / step), 1, 60)
	var worst := 0.0
	for i in n + 1:
		for j in n + 1 - i:
			var q := a + (b - a) * (float(i) / n) + (c - a) * (float(j) / n)
			worst = maxf(worst, intrusion(Vector2(q.x, q.z) + centre, q.y))
	return worst


## `outline` with the train space of every ground track cut out: the pieces worth keeping.
func clip_ground(outline: PackedVector2Array) -> Array[PackedVector2Array]:
	var box := Clearway.box_of(outline)
	var cutters: Array[PackedVector2Array] = []
	for s in near(box.grow(HALF)):
		if maxf(s.ha, s.hb) > HIGH:
			continue
		var d := (s.b - s.a).normalized()
		var n := Vector2(-d.y, d.x) * DECK_CUT
		# Past each end by the full cut, so no tooth is left at the joins of a curve and the round
		# end of a train's space where a track stops (or turns sharply) is covered too.
		var a := s.a - d * DECK_CUT
		var b := s.b + d * DECK_CUT
		var quad := PackedVector2Array([a + n, b + n, b - n, a - n])
		if Clearway.box_of(quad).intersects(box):
			cutters.append(quad)
	var polys: Array[PackedVector2Array] = [outline]
	if cutters.is_empty():
		return polys
	for cutter in cutters:
		var next: Array[PackedVector2Array] = []
		for poly in polys:
			_cut(poly, cutter, next)
		polys = next
	var out: Array[PackedVector2Array] = []
	for poly in polys:
		var area := absf(Clearway.signed_area(poly))
		if area >= MIN_PIECE and 2.0 * area / maxf(Clearway._perimeter(poly), 0.001) >= MIN_THICK:
			out.append(poly)
	return out


## `poly` without `cutter`, appended to `into`. A cutter wholly inside would leave a hole: the
## polygon is first halved across the cutter's middle, so each half is notched instead.
static func _cut(poly: PackedVector2Array, cutter: PackedVector2Array, into: Array[PackedVector2Array]) -> void:
	if not Clearway.box_of(poly).intersects(Clearway.box_of(cutter)):
		into.append(poly)
		return
	var pieces := Geometry2D.clip_polygons(poly, cutter)
	var hole := false
	for piece in pieces:
		hole = hole or Geometry2D.is_polygon_clockwise(piece)
	if not hole:
		for piece in pieces:
			if piece.size() >= 3:
				into.append(piece)
		return
	# The cutter's corners are [a+n, b+n, b-n, a-n].
	var mid := (cutter[0] + cutter[1] + cutter[2] + cutter[3]) / 4.0
	var d := (cutter[1] - cutter[0]).normalized() * 5000.0
	var n := Vector2(-d.y, d.x)
	for dir: float in [1.0, -1.0]:
		var half_plane := PackedVector2Array([mid + n, mid + n + d * dir, mid - n + d * dir, mid - n])
		for part in Geometry2D.intersect_polygons(poly, half_plane):
			if part.size() < 3:
				continue
			for piece in Geometry2D.clip_polygons(part, cutter):
				if piece.size() >= 3 and not Geometry2D.is_polygon_clockwise(piece):
					into.append(piece)
