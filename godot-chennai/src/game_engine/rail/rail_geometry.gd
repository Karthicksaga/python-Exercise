class_name RailGeometry
extends RefCounted
## Builds one chunk of railway as merged meshes on a worker thread (G-325): ballast with the
## sleeper texture, two rails per track, the MRTS viaduct deck and piers, and (a separate mesh
## shown only near, off on Low) the overhead line: masts, cantilevers, contact and catenary
## wires. Everything shares `RailMaterials.track` (vertex colours), so a chunk's track is one
## draw call and its overhead line another. No lights, no per-object nodes.
##
## Heights (estimated): ballast top 0.15 m, rail top RAIL_TOP above the formation; contact wire
## 5.5 m above the rail, catenary 6.9 m; masts every 50 m along each line.

const BALLAST_TOP := 0.15
const RAIL_TOP := 0.3
## Half the gauge (1,676 mm broad gauge) to the rail's centre, metres.
const RAIL_HALF := 0.8375
const RAIL_HEAD := 0.075
const MAST_EVERY := 50.0
const MAST_OFFSET := 3.0
const MAST_HEIGHT := 8.2
const CONTACT := 5.5
const CATENARY := 6.9
## Viaduct (estimated): deck width and depth, pier spacing.
const DECK_WIDTH := 5.2
const DECK_DEPTH := 1.3
const PIER_EVERY := 30.0
## Ballast is left out this close to a level crossing (the road runs over the rails there).
const CROSSING_CLEAR := 5.0
## The station yard's loose ballast: this far each side of a track's centre, along tracks within
## YARD_REACH of a platform, metres.
const YARD_HALF := 3.5
const YARD_REACH := 30.0
## The real track segment (`RealTrack`, G-688): its length. Pieces stop CROSSING_CLEAR from a
## level crossing, exactly where the built rails take over.
const SLAB_LENGTH := 13.0
## A piece's chord may stray this far from the line before it is split, down to SLAB_MIN, metres.
const SLAB_STRAY := 0.2
const SLAB_MIN := 2.6
## A piece this close along its whole length to a track with a lower id is the same track drawn
## twice, metres: it is left out.
const SLAB_SAME := 0.5
## Pieces of different tracks that overlap (switches, close sidings) are drawn a few millimetres
## apart in height, never above the wheels, so they do not flicker.
const SLAB_STAGGER := 0.004

const BALLAST := Color(1, 1, 1)
const STEEL := Color(0.52, 0.52, 0.55)
const RAIL_SHINE := Color(0.78, 0.78, 0.8)
const CONCRETE := Color(0.72, 0.70, 0.66)
const MAST := Color(0.48, 0.5, 0.5)
const WIRE := Color(0.24, 0.22, 0.20)
## A flyover deck is this thick (underside below its surface), metres; the overhead line stops
## short of any deck whose underside is lower than the top of the masts and arms.
const DECK_THICKNESS := 1.3
## Wires are sampled this often along the track (a divisor of MAST_EVERY), metres.
const SAMPLE_EVERY := 10.0
## The messenger wire's lowest point at mid-span above the contact wire, metres.
const SAG_MIN := 0.3
## Sideways zig-zag of the contact wire at the masts, metres.
const STAGGER := 0.2
## A portal gantry looks for the outermost track this far (metres) each side, in these steps.
const PORTAL_SCAN := 18.0
const PORTAL_STEP := 0.75
const PORTAL_REACH := 42.0


## What a chunk build gives the view.
class Built:
	extends RefCounted
	var cell: Vector2i
	var centre: Vector2
	var track: ArrayMesh = null
	var ohe: ArrayMesh = null
	## Solid faces (the viaduct deck), local to the centre.
	var faces: PackedVector3Array = PackedVector3Array()
	var triangles: int = 0
	var ohe_triangles: int = 0
	## Where the real track segments go (local to the centre, formation height), when the build
	## was asked for them; the ground track's ballast and rails are then left out of `track`.
	var slabs: Array[Transform3D] = []


## `lite` draws the overhead line as masts and one wire only (the Low preset); `ohe_material` is its own
## material (a little emission, so the wires read at night), default `material`.
static func build(index: RailIndex, cell: Vector2i, material: Material, with_ohe: bool, real_track: bool = false, lite: bool = false, ohe_material: Material = null) -> Built:
	var out := Built.new()
	out.cell = cell
	out.centre = index.cell_centre(cell)
	var mb := MeshBuilder.new()
	var wires := MeshBuilder.new()
	var crossings: PackedVector2Array = index.crossings.get(cell, PackedVector2Array())
	for item: Variant in index.pieces.get(cell, []) as Array:
		var piece := item as RailIndex.Piece
		var elevated := piece.kind == "elevated"
		var left := _lefts(piece.points)
		if elevated:
			_viaduct(mb, piece, left, out.centre, out.faces, index)
			_rails(mb, piece, left, out.centre)
		elif real_track:
			var near := crossings_around(index, cell)
			_slabs(out.slabs, index, piece, out.centre, near)
			if not near.is_empty():
				_crossing_rails(mb, piece, left, out.centre, near)
		else:
			_ballast(mb, piece, left, out.centre, crossings, 3.0 if piece.kind == "main" else 2.6)
			_rails(mb, piece, left, out.centre)
		if not elevated:
			_yard_bed(mb, piece, left, out.centre, index.decks_around(cell, 0.0), crossings)
		if with_ohe:
			_ohe(wires, piece, left, out.centre, index, index.decks_around(cell, _base(piece, 0)), lite)
	out.triangles = mb.triangle_count()
	out.ohe_triangles = wires.triangle_count()
	out.track = mb.commit(material)
	out.ohe = wires.commit(ohe_material if ohe_material != null else material)
	return out


## Unit vectors to the left of the direction of travel at each point (mitred at the joins).
static func _lefts(pts: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(pts.size())
	for i in pts.size():
		var d := Vector2.ZERO
		if i > 0:
			d += (pts[i] - pts[i - 1]).normalized()
		if i + 1 < pts.size():
			d += (pts[i + 1] - pts[i]).normalized()
		d = d.normalized() if d.length() > 1e-6 else Vector2(0, -1)
		# Left of (dx, dz) is (dz, -dx) in this frame (path.ts).
		out[i] = Vector2(d.y, -d.x)
	return out


static func _base(piece: RailIndex.Piece, i: int) -> float:
	return piece.heights[i] if not piece.heights.is_empty() else 0.0


static func _v3(p: Vector2, y: float, c: Vector2) -> Vector3:
	return Vector3(p.x - c.x, y, p.y - c.y)


static func _ballast(mb: MeshBuilder, piece: RailIndex.Piece, left: PackedVector2Array, c: Vector2, crossings: PackedVector2Array, top_width: float) -> void:
	var hb := top_width / 2.0 + 0.6
	var ht := top_width / 2.0
	var u_edge := RailMaterials.BALLAST_U0 + 0.01
	for i in piece.points.size() - 1:
		var mid := (piece.points[i] + piece.points[i + 1]) / 2.0
		var near_road := false
		for x in crossings:
			if x.distance_to(mid) < CROSSING_CLEAR:
				near_road = true
		if near_road:
			continue
		var a := piece.points[i]
		var b := piece.points[i + 1]
		var la := left[i]
		var lb := left[i + 1]
		var va := piece.along[i] / RailMaterials.SLEEPER_REPEAT
		var vb := piece.along[i + 1] / RailMaterials.SLEEPER_REPEAT
		# Top: textured with the sleepers.
		var n := Vector3.UP
		var q0 := mb.vertex(_v3(a + la * ht, BALLAST_TOP, c), n, Vector2(RailMaterials.BALLAST_U0, va), BALLAST)
		var q1 := mb.vertex(_v3(a - la * ht, BALLAST_TOP, c), n, Vector2(RailMaterials.BALLAST_U1, va), BALLAST)
		var q2 := mb.vertex(_v3(b - lb * ht, BALLAST_TOP, c), n, Vector2(RailMaterials.BALLAST_U1, vb), BALLAST)
		var q3 := mb.vertex(_v3(b + lb * ht, BALLAST_TOP, c), n, Vector2(RailMaterials.BALLAST_U0, vb), BALLAST)
		mb.quad(q0, q3, q2, q1)
		# Shoulders: plain ballast (the texture's edge, no sleepers).
		for side: float in [1.0, -1.0]:
			var sn := Vector3(la.x * side, 1.2, la.y * side).normalized()
			var s0 := mb.vertex(_v3(a + la * ht * side, BALLAST_TOP, c), sn, Vector2(u_edge, va), BALLAST)
			var s1 := mb.vertex(_v3(a + la * hb * side, 0.0, c), sn, Vector2(u_edge, va), BALLAST)
			var s2 := mb.vertex(_v3(b + lb * hb * side, 0.0, c), sn, Vector2(u_edge, vb), BALLAST)
			var s3 := mb.vertex(_v3(b + lb * ht * side, BALLAST_TOP, c), sn, Vector2(u_edge, vb), BALLAST)
			if side > 0.0:
				mb.quad(s0, s1, s2, s3)
			else:
				mb.quad(s0, s3, s2, s1)


## Loose ballast between and beside the tracks at a station (the bare ground showed between the
## platforms, G-2401): a flat strip YARD_HALF wide each side, under the track's own ballast.
static func _yard_bed(mb: MeshBuilder, piece: RailIndex.Piece, left: PackedVector2Array, c: Vector2, decks: Array[PackedVector2Array], crossings: PackedVector2Array) -> void:
	if decks.is_empty():
		return
	var boxes: Array[Rect2] = []
	for d in decks:
		boxes.append(Clearway.box_of(d).grow(YARD_REACH))
	# Strips of neighbouring tracks overlap: a few millimetres apart so they do not flicker.
	var y := 0.012 + 0.003 * posmod(piece.track_id, 4)
	var u := RailMaterials.BALLAST_U0 + 0.01
	for i in piece.points.size() - 1:
		var a := piece.points[i]
		var b := piece.points[i + 1]
		var mid := (a + b) / 2.0
		var near := false
		for box in boxes:
			near = near or box.has_point(mid)
		for x in crossings:
			near = near and x.distance_to(mid) >= CROSSING_CLEAR + YARD_HALF
		if not near:
			continue
		var la := left[i] * YARD_HALF
		var lb := left[i + 1] * YARD_HALF
		var va := piece.along[i] / RailMaterials.SLEEPER_REPEAT
		var vb := piece.along[i + 1] / RailMaterials.SLEEPER_REPEAT
		var q0 := mb.vertex(_v3(a + la, y, c), Vector3.UP, Vector2(u, va), BALLAST)
		var q1 := mb.vertex(_v3(a - la, y, c), Vector3.UP, Vector2(u, va), BALLAST)
		var q2 := mb.vertex(_v3(b - lb, y, c), Vector3.UP, Vector2(u, vb), BALLAST)
		var q3 := mb.vertex(_v3(b + lb, y, c), Vector3.UP, Vector2(u, vb), BALLAST)
		mb.quad(q0, q3, q2, q1)


## Whether a mast's plinth at `p` would stand on a platform.
static func _on_platform(p: Vector2, decks: Array[PackedVector2Array]) -> bool:
	for d in decks:
		for off: Vector2 in [Vector2.ZERO, Vector2(0.35, 0.35), Vector2(-0.35, 0.35), Vector2(0.35, -0.35), Vector2(-0.35, -0.35)]:
			if Geometry2D.is_point_in_polygon(p + off, d):
				return true
	return false


## The level crossings of a chunk and the ones round it (one near an edge clears both sides).
static func crossings_around(index: RailIndex, cell: Vector2i) -> PackedVector2Array:
	var out := PackedVector2Array()
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			out.append_array(index.crossings.get(cell + Vector2i(dx, dz), PackedVector2Array()))
	return out


## The part of the segment a..b within CROSSING_CLEAR of `x`, as [from, to] fractions;
## empty (from >= to) when none of it is.
static func _covered(a: Vector2, b: Vector2, x: Vector2) -> Vector2:
	var d := b - a
	var f := a - x
	var qa := d.length_squared()
	var qb := 2.0 * f.dot(d)
	var disc := qb * qb - 4.0 * qa * (f.length_squared() - CROSSING_CLEAR * CROSSING_CLEAR)
	if qa < 1e-9 or disc <= 0.0:
		return Vector2.ZERO
	var half := sqrt(disc)
	return Vector2(clampf((-qb - half) / (2.0 * qa), 0.0, 1.0), clampf((-qb + half) / (2.0 * qa), 0.0, 1.0))


## The stretches of a..b near any crossing, joined, as [from, to] fractions in order.
static func covered_spans(a: Vector2, b: Vector2, crossings: PackedVector2Array) -> Array[Vector2]:
	var spans: Array[Vector2] = []
	for x in crossings:
		var span := _covered(a, b, x)
		if span.y - span.x > 0.0001:
			spans.append(span)
	spans.sort_custom(func(p: Vector2, q: Vector2) -> bool: return p.x < q.x)
	var out: Array[Vector2] = []
	for span in spans:
		if not out.is_empty() and span.x <= out[out.size() - 1].y:
			out[out.size() - 1] = Vector2(out[out.size() - 1].x, maxf(out[out.size() - 1].y, span.y))
		else:
			out.append(span)
	return out


## The built rails over level crossings: exactly the stretches the real pieces leave out.
static func _crossing_rails(mb: MeshBuilder, piece: RailIndex.Piece, left: PackedVector2Array, c: Vector2, crossings: PackedVector2Array) -> void:
	for i in piece.points.size() - 1:
		var a := piece.points[i]
		var b := piece.points[i + 1]
		for span in covered_spans(a, b, crossings):
			var part := RailIndex.Piece.new()
			part.points = PackedVector2Array([a.lerp(b, span.x), a.lerp(b, span.y)])
			var l := PackedVector2Array([left[i].lerp(left[i + 1], span.x).normalized(), left[i].lerp(left[i + 1], span.y).normalized()])
			_rails(mb, part, l, c)


## The point `s` metres along a drawn track.
static func _along(pts: PackedVector2Array, along: PackedFloat32Array, s: float) -> Vector2:
	var i := clampi(along.bsearch(s) - 1, 0, pts.size() - 2)
	return pts[i].lerp(pts[i + 1], clampf((s - along[i]) / maxf(0.001, along[i + 1] - along[i]), 0.0, 1.0))


## The real track segments whose middle lies on this piece: the whole track cut into equal
## lengths of about SLAB_LENGTH, trimmed where a level crossing takes over.
static func _slabs(out: Array[Transform3D], index: RailIndex, piece: RailIndex.Piece, c: Vector2, crossings: PackedVector2Array) -> void:
	var length: float = index.lengths.get(piece.track_id, 0.0)
	if length <= 0.1:
		return
	var pts: PackedVector2Array = index.track_points[piece.track_id]
	var along: PackedFloat32Array = index.track_along[piece.track_id]
	var count := maxi(1, roundi(length / SLAB_LENGTH))
	var step := length / count
	var from := piece.along[0]
	var to := piece.along[piece.along.size() - 1]
	var lower := _lower_tracks(index, index.cell_at(_along(pts, along, (from + to) / 2.0)), piece.track_id)
	for k in range(maxi(0, ceili(from / step - 0.5)), count):
		var s := (k + 0.5) * step
		if s >= to:
			break
		# What no crossing covers of this length, walked segment by segment.
		var open_from := k * step
		var end := (k + 1) * step
		var i := clampi(along.bsearch(open_from) - 1, 0, pts.size() - 2)
		while not crossings.is_empty() and i + 1 < pts.size() and along[i] < end:
			for span in covered_spans(pts[i], pts[i + 1], crossings):
				var u0 := lerpf(along[i], along[i + 1], span.x)
				var u1 := lerpf(along[i], along[i + 1], span.y)
				if u1 <= open_from or u0 >= end:
					continue
				if u0 > open_from:
					_lay(out, pts, along, open_from, u0, piece.track_id, c, lower)
				open_from = u1
			i += 1
		if end > open_from:
			_lay(out, pts, along, open_from, end, piece.track_id, c, lower)


## Segment ends (in pairs) of the ground tracks with lower ids near a chunk.
static func _lower_tracks(index: RailIndex, cell: Vector2i, id: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for item: Variant in index.pieces.get(cell + Vector2i(dx, dz), []) as Array:
				var other := item as RailIndex.Piece
				if other.kind == "elevated" or other.track_id >= id:
					continue
				for i in other.points.size() - 1:
					out.append(other.points[i])
					out.append(other.points[i + 1])
	return out


static func _drawn_by(p: Vector2, segments: PackedVector2Array) -> bool:
	for i in range(0, segments.size(), 2):
		if Geometry2D.get_closest_point_to_segment(p, segments[i], segments[i + 1]).distance_squared_to(p) < SLAB_SAME * SLAB_SAME:
			return true
	return false


## One piece on the chord from `s0` to `s1` metres along the track, halved while the line strays
## from the chord.
static func _lay(out: Array[Transform3D], pts: PackedVector2Array, along: PackedFloat32Array, s0: float, s1: float, id: int, c: Vector2, lower: PackedVector2Array) -> void:
	if s1 - s0 < 0.05:
		return
	var a := _along(pts, along, s0)
	var b := _along(pts, along, s1)
	if s1 - s0 > SLAB_MIN:
		var i := along.bsearch(s0)
		while i < along.size() and along[i] < s1:
			if Geometry2D.get_closest_point_to_segment(pts[i], a, b).distance_to(pts[i]) > SLAB_STRAY:
				_lay(out, pts, along, s0, (s0 + s1) / 2.0, id, c, lower)
				_lay(out, pts, along, (s0 + s1) / 2.0, s1, id, c, lower)
				return
			i += 1
	var chord := a.distance_to(b)
	if chord < 0.05:
		return
	var mid := (a + b) / 2.0
	if _drawn_by(mid, lower) and _drawn_by(a, lower) and _drawn_by(b, lower):
		return
	var dir := (b - a) / chord
	var turn := Basis(Vector3.UP, atan2(-dir.x, -dir.y)) * Basis.from_scale(Vector3(1, 1, chord / SLAB_LENGTH))
	out.append(Transform3D(turn, _v3(mid, -SLAB_STAGGER * posmod(id, 5), c)))


static func _rails(mb: MeshBuilder, piece: RailIndex.Piece, left: PackedVector2Array, c: Vector2) -> void:
	var white := Vector2(RailMaterials.WHITE_U, 0.5)
	var h := RAIL_HEAD / 2.0
	for i in piece.points.size() - 1:
		var a := piece.points[i]
		var b := piece.points[i + 1]
		var la := left[i]
		var lb := left[i + 1]
		var ya := _base(piece, i)
		var yb := _base(piece, i + 1)
		for side: float in [1.0, -1.0]:
			var oa := la * RAIL_HALF * side
			var ob := lb * RAIL_HALF * side
			var top_a := ya + RAIL_TOP
			var top_b := yb + RAIL_TOP
			var foot_a := ya + BALLAST_TOP
			var foot_b := yb + BALLAST_TOP
			var t0 := mb.vertex(_v3(a + oa + la * h, top_a, c), Vector3.UP, white, RAIL_SHINE)
			var t1 := mb.vertex(_v3(a + oa - la * h, top_a, c), Vector3.UP, white, RAIL_SHINE)
			var t2 := mb.vertex(_v3(b + ob - lb * h, top_b, c), Vector3.UP, white, RAIL_SHINE)
			var t3 := mb.vertex(_v3(b + ob + lb * h, top_b, c), Vector3.UP, white, RAIL_SHINE)
			mb.quad(t0, t3, t2, t1)
			for face: float in [1.0, -1.0]:
				var fn := Vector3(la.x * face, 0.0, la.y * face)
				var e0 := mb.vertex(_v3(a + oa + la * h * face, top_a, c), fn, white, STEEL)
				var e1 := mb.vertex(_v3(a + oa + la * h * face, foot_a, c), fn, white, STEEL)
				var e2 := mb.vertex(_v3(b + ob + lb * h * face, foot_b, c), fn, white, STEEL)
				var e3 := mb.vertex(_v3(b + ob + lb * h * face, top_b, c), fn, white, STEEL)
				if face > 0.0:
					mb.quad(e0, e1, e2, e3)
				else:
					mb.quad(e0, e3, e2, e1)


## The MRTS viaduct: a deck (top textured as ballast, sides and underside concrete) wherever the
## line is up, piers down to the ground; on the ground it is ballast as any track.
static func _viaduct(mb: MeshBuilder, piece: RailIndex.Piece, left: PackedVector2Array, c: Vector2, faces: PackedVector3Array, index: RailIndex = null) -> void:
	var hw := DECK_WIDTH / 2.0
	var white := Vector2(RailMaterials.WHITE_U, 0.5)
	for i in piece.points.size() - 1:
		var a := piece.points[i]
		var b := piece.points[i + 1]
		var la := left[i]
		var lb := left[i + 1]
		var ya := _base(piece, i)
		var yb := _base(piece, i + 1)
		var va := piece.along[i] / RailMaterials.SLEEPER_REPEAT
		var vb := piece.along[i + 1] / RailMaterials.SLEEPER_REPEAT
		var ta := ya + BALLAST_TOP
		var tb := yb + BALLAST_TOP
		var q0 := mb.vertex(_v3(a + la * hw, ta, c), Vector3.UP, Vector2(RailMaterials.BALLAST_U0, va), BALLAST)
		var q1 := mb.vertex(_v3(a - la * hw, ta, c), Vector3.UP, Vector2(RailMaterials.BALLAST_U1, va), BALLAST)
		var q2 := mb.vertex(_v3(b - lb * hw, tb, c), Vector3.UP, Vector2(RailMaterials.BALLAST_U1, vb), BALLAST)
		var q3 := mb.vertex(_v3(b + lb * hw, tb, c), Vector3.UP, Vector2(RailMaterials.BALLAST_U0, vb), BALLAST)
		mb.quad(q0, q3, q2, q1)
		if ya > 0.5 or yb > 0.5:
			faces.append_array([_v3(a + la * hw, ta, c), _v3(b + lb * hw, tb, c), _v3(b - lb * hw, tb, c)])
			faces.append_array([_v3(a + la * hw, ta, c), _v3(b - lb * hw, tb, c), _v3(a - la * hw, ta, c)])
			# Sides and underside.
			var da := maxf(0.0, ya - DECK_DEPTH)
			var db := maxf(0.0, yb - DECK_DEPTH)
			for side: float in [1.0, -1.0]:
				var sn := Vector3(la.x * side, 0.0, la.y * side)
				var s0 := mb.vertex(_v3(a + la * hw * side, ta + 0.6, c), sn, white, CONCRETE)
				var s1 := mb.vertex(_v3(a + la * hw * side, da, c), sn, white, CONCRETE.darkened(0.1))
				var s2 := mb.vertex(_v3(b + lb * hw * side, db, c), sn, white, CONCRETE.darkened(0.1))
				var s3 := mb.vertex(_v3(b + lb * hw * side, tb + 0.6, c), sn, white, CONCRETE)
				if side > 0.0:
					mb.quad(s0, s1, s2, s3)
				else:
					mb.quad(s0, s3, s2, s1)
				# The low parapet's inner face, so the deck edge reads from the train.
				var p0 := mb.vertex(_v3(a + la * (hw - 0.2) * side, ta + 0.6, c), -sn, white, CONCRETE)
				var p1 := mb.vertex(_v3(a + la * (hw - 0.2) * side, ta, c), -sn, white, CONCRETE)
				var p2 := mb.vertex(_v3(b + lb * (hw - 0.2) * side, tb, c), -sn, white, CONCRETE)
				var p3 := mb.vertex(_v3(b + lb * (hw - 0.2) * side, tb + 0.6, c), -sn, white, CONCRETE)
				if side > 0.0:
					mb.quad(p0, p3, p2, p1)
				else:
					mb.quad(p0, p1, p2, p3)
			var u0 := mb.vertex(_v3(a + la * hw, da, c), Vector3.DOWN, white, CONCRETE.darkened(0.3))
			var u1 := mb.vertex(_v3(a - la * hw, da, c), Vector3.DOWN, white, CONCRETE.darkened(0.3))
			var u2 := mb.vertex(_v3(b - lb * hw, db, c), Vector3.DOWN, white, CONCRETE.darkened(0.3))
			var u3 := mb.vertex(_v3(b + lb * hw, db, c), Vector3.DOWN, white, CONCRETE.darkened(0.3))
			mb.quad(u0, u1, u2, u3)
		# Piers at every PIER_EVERY metres along the line.
		var k0 := ceili(piece.along[i] / PIER_EVERY)
		var k1 := floori(piece.along[i + 1] / PIER_EVERY)
		for k in range(k0, k1 + 1):
			var s := k * PIER_EVERY
			var t := (s - piece.along[i]) / maxf(0.001, piece.along[i + 1] - piece.along[i])
			var at := a.lerp(b, t)
			var y := lerpf(ya, yb, t) - DECK_DEPTH
			if y < 1.5:
				continue
			if index != null and index.ground_track_distance(at) < 3.0:
				continue
			_box(mb, _v3(at, y / 2.0, c), Vector3(0.8, y / 2.0, 0.7), atan2(-(b - a).x, -(b - a).y), CONCRETE.darkened(0.05))


## One point of a piece's line: where, which way is left, formation height and heading.
class Frame:
	extends RefCounted
	var at: Vector2 = Vector2.ZERO
	var left: Vector2 = Vector2.ZERO
	var base: float = 0.0
	var yaw: float = 0.0


static func _frame(piece: RailIndex.Piece, left: PackedVector2Array, s: float) -> Frame:
	var i := 0
	while i + 2 < piece.along.size() and piece.along[i + 1] < s:
		i += 1
	var t := clampf((s - piece.along[i]) / maxf(0.001, piece.along[i + 1] - piece.along[i]), 0.0, 1.0)
	var f := Frame.new()
	f.at = piece.points[i].lerp(piece.points[i + 1], t)
	f.left = left[i].lerp(left[i + 1], t).normalized()
	f.base = lerpf(_base(piece, i), _base(piece, i + 1), t)
	var d := piece.points[i + 1] - piece.points[i]
	f.yaw = atan2(-d.x, -d.y)
	return f


## True when a raised road deck crosses over the line at `p` low enough to meet the wires or masts.
static func under_deck(index: RailIndex, p: Vector2, base: float) -> bool:
	if not index.deck_probe.is_valid():
		return false
	var top := base + RAIL_TOP + MAST_HEIGHT + 0.8
	for h: float in index.deck_probe.call(p) as PackedFloat32Array:
		if h > base + 1.0 and h - DECK_THICKNESS < top:
			return true
	return false


## Distances along a piece where the wires are sampled: its ends and every SAMPLE_EVERY metres
## between (the masts, every MAST_EVERY, are a multiple of it).
static func ohe_samples(piece: RailIndex.Piece) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var s0 := piece.along[0]
	var s1 := piece.along[piece.along.size() - 1]
	out.append(s0)
	var k := ceili(s0 / SAMPLE_EVERY)
	while k * SAMPLE_EVERY < s1:
		if k * SAMPLE_EVERY - s0 > 0.5 and s1 - k * SAMPLE_EVERY > 0.5:
			out.append(k * SAMPLE_EVERY)
		k += 1
	out.append(s1)
	return out


## Distances along the track of the masts that fall on `piece`: every MAST_EVERY metres.
static func mast_stations(piece: RailIndex.Piece) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for k in range(ceili(piece.along[0] / MAST_EVERY), floori(piece.along[piece.along.size() - 1] / MAST_EVERY) + 1):
		out.append(k * MAST_EVERY)
	return out


## Height of the messenger wire above the rail top at distance `s` along the track: it hangs
## from the cantilevers at CATENARY and sags in a parabola to SAG_MIN above the contact wire at
## mid-span. The contact wire itself stays level (the droppers take up the sag).
static func messenger_height(s: float) -> float:
	var u := fposmod(s, MAST_EVERY) / MAST_EVERY
	return CATENARY - (CATENARY - CONTACT - SAG_MIN) * 4.0 * u * (1.0 - u)


## The contact wire's sideways stagger at `s` (zig-zag, so the pantograph wears evenly), metres.
static func stagger(s: float) -> float:
	return STAGGER * (absf(fposmod(s, 2.0 * MAST_EVERY) - MAST_EVERY) / (MAST_EVERY / 2.0) - 1.0)


## The overhead line along a piece: masts every MAST_EVERY metres beside the track (on the side
## with room; portal gantries over the middle tracks of a multi-track stretch), cantilevers to the
## wires, a level contact wire and a sagging messenger wire joined by droppers. `lite` (the Low
## preset) keeps the masts and the contact wire only. Tunnels are not drawn, so no wire either.
static func _ohe(mb: MeshBuilder, piece: RailIndex.Piece, left: PackedVector2Array, c: Vector2, index: RailIndex, decks: Array[PackedVector2Array], lite: bool = false) -> void:
	var samples := ohe_samples(piece)
	var prev: Frame = null
	var prev_s := 0.0
	for s in samples:
		var f := _frame(piece, left, s)
		if f.base < -1.0 or under_deck(index, f.at, f.base):
			prev = null
			continue
		if prev != null:
			var la := prev.at + prev.left * stagger(prev_s)
			var lb := f.at + f.left * stagger(s)
			_strip(mb, la, lb, prev.base + RAIL_TOP + CONTACT, f.base + RAIL_TOP + CONTACT, c, prev.left, f.left, 0.05)
			if not lite:
				_strip(mb, prev.at, f.at, prev.base + RAIL_TOP + messenger_height(prev_s), f.base + RAIL_TOP + messenger_height(s), c, prev.left, f.left, 0.035)
		if not lite and fposmod(s, MAST_EVERY) > 0.5 and fposmod(s, MAST_EVERY) < MAST_EVERY - 0.5 and absf(fposmod(s, SAMPLE_EVERY)) < 0.01:
			var y0 := f.base + RAIL_TOP + CONTACT
			var y1 := f.base + RAIL_TOP + messenger_height(s)
			if y1 - y0 > 0.12:
				_box(mb, _v3(f.at + f.left * stagger(s), (y0 + y1) * 0.5, c), Vector3(0.015, (y1 - y0) * 0.5, 0.015), 0.0, WIRE)
		prev = f
		prev_s = s
	for ms in mast_stations(piece):
		var f := _frame(piece, left, ms)
		if f.base < -1.0 or under_deck(index, f.at, f.base):
			continue
		var side := 0.0
		var offset_m := MAST_OFFSET
		# On the viaduct the masts stand on the deck (its half width is DECK_WIDTH / 2).
		var offsets: Array[float] = [MAST_OFFSET, 4.3]
		if piece.kind == "elevated":
			offsets = [2.2]
		for cand_off: float in offsets:
			for try: float in [1.0, -1.0]:
				var spot := f.at + f.left * cand_off * try
				if index.track_distance(spot) > 2.15 and not _on_platform(spot, decks):
					side = try
					offset_m = cand_off
					break
			if side != 0.0:
				break
		if side == 0.0:
			# A viaduct has nowhere else to stand one: that mast is left out.
			if piece.kind != "elevated":
				_portal(mb, f, c, index, decks, lite)
			continue
		var foot := f.at + f.left * offset_m * side
		_box(mb, _v3(foot, f.base + 0.08, c), Vector3(0.28, 0.08, 0.28), f.yaw, CONCRETE)
		_box(mb, _v3(foot, f.base + MAST_HEIGHT / 2.0, c), Vector3(0.14, MAST_HEIGHT / 2.0, 0.14), f.yaw, MAST)
		# Cantilever arm out over the track at the messenger wire, and a brace down to the contact wire.
		var arm_mid := f.at + f.left * (offset_m * side / 2.0)
		_box(mb, _v3(arm_mid, f.base + RAIL_TOP + CATENARY + 0.1, c), Vector3(0.05, 0.05, 0.0), f.yaw, MAST, Vector2(offset_m / 2.0 + 0.3, 0.05))
		if not lite:
			_box(mb, _v3(arm_mid, f.base + RAIL_TOP + CONTACT + 0.25, c), Vector3(0.04, 0.04, 0.0), f.yaw, MAST, Vector2(offset_m / 2.0 + 0.2, 0.04))


## A portal gantry over a multi-track stretch (or a yard throat, a station): a mast each side of
## the outermost tracks and a cross-beam at the messenger height, from which this track's wires hang.
static func _portal(mb: MeshBuilder, f: Frame, c: Vector2, index: RailIndex, decks: Array[PackedVector2Array], lite: bool) -> void:
	var edges := PackedFloat32Array([0.0, 0.0])
	for d in 2:
		var dir := 1.0 if d == 0 else -1.0
		var last_hit := 0.0
		var off := PORTAL_STEP
		while off < PORTAL_SCAN:
			if index.track_distance(f.at + f.left * off * dir) < 1.0:
				last_hit = off
			elif off - last_hit > 3.2:
				break
			off += PORTAL_STEP
		edges[d] = last_hit + 2.2
		# The leg goes on outwards, past a platform or the next track, to open ground (G-2401).
		while edges[d] < PORTAL_REACH:
			var foot := f.at + f.left * edges[d] * dir
			if index.track_distance(foot) >= 2.15 and not _on_platform(foot, decks):
				break
			edges[d] += 0.5
		# No open ground within reach: no gantry here (the wires run on).
		if edges[d] >= PORTAL_REACH:
			return
	var half_span := (edges[0] + edges[1]) * 0.5
	var mid := f.at + f.left * ((edges[0] - edges[1]) * 0.5)
	for d in 2:
		var dir := 1.0 if d == 0 else -1.0
		var foot := f.at + f.left * edges[d] * dir
		_box(mb, _v3(foot, f.base + 0.08, c), Vector3(0.3, 0.08, 0.3), f.yaw, CONCRETE)
		_box(mb, _v3(foot, f.base + (MAST_HEIGHT + 0.8) / 2.0, c), Vector3(0.16, (MAST_HEIGHT + 0.8) / 2.0, 0.16), f.yaw, MAST)
	var beam_y := f.base + RAIL_TOP + CATENARY + 0.9
	_box(mb, _v3(mid, beam_y, c), Vector3(0.05, 0.12, 0.0), f.yaw, MAST, Vector2(half_span, 0.1))
	if not lite:
		# Registration hangers from the beam to the messenger wire and the contact wire.
		_box(mb, _v3(f.at, beam_y - 0.45, c), Vector3(0.03, 0.45, 0.03), f.yaw, MAST)
		_box(mb, _v3(f.at, f.base + RAIL_TOP + (CONTACT + CATENARY) * 0.5, c), Vector3(0.025, (CATENARY - CONTACT) * 0.5, 0.025), f.yaw, MAST)


static func _strip(mb: MeshBuilder, a: Vector2, b: Vector2, ya: float, yb: float, c: Vector2, la: Vector2, lb: Vector2, w: float = 0.045) -> void:
	var white := Vector2(RailMaterials.WHITE_U, 0.5)
	# Flat strip seen from below/above and a thin upright one seen from the side (rendered double-sided via ohe.cull_mode = CULL_DISABLED).
	var f0 := mb.vertex(_v3(a + la * w, ya, c), Vector3.DOWN, white, WIRE)
	var f1 := mb.vertex(_v3(a - la * w, ya, c), Vector3.DOWN, white, WIRE)
	var f2 := mb.vertex(_v3(b - lb * w, yb, c), Vector3.DOWN, white, WIRE)
	var f3 := mb.vertex(_v3(b + lb * w, yb, c), Vector3.DOWN, white, WIRE)
	mb.quad(f0, f1, f2, f3)
	var n := Vector3(la.x, 0, la.y)
	var g0 := mb.vertex(_v3(a, ya + w, c), n, white, WIRE)
	var g1 := mb.vertex(_v3(a, ya - w, c), n, white, WIRE)
	var g2 := mb.vertex(_v3(b, yb - w, c), n, white, WIRE)
	var g3 := mb.vertex(_v3(b, yb + w, c), n, white, WIRE)
	mb.quad(g0, g1, g2, g3)


## An upright box at `centre` (local), half extents `half` (x across, y up, z along), turned by
## `yaw`. `across` (when given) replaces x/z: x = half length across the track, y = half depth.
static func _box(mb: MeshBuilder, centre: Vector3, half: Vector3, yaw: float, color: Color, across: Vector2 = Vector2.ZERO) -> void:
	var h := half
	var basis := Basis(Vector3.UP, yaw)
	if across != Vector2.ZERO:
		# A horizontal bar across the track: long along the local x axis.
		h = Vector3(across.x, half.y, across.y)
	var white := Vector2(RailMaterials.WHITE_U, 0.5)
	var corners: Array[Vector3] = []
	for sx: float in [-1.0, 1.0]:
		for sy: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				corners.append(centre + basis * Vector3(sx * h.x, sy * h.y, sz * h.z))
	# Faces: +x, -x, +y, +z, -z (no bottom).
	var faces := [[4, 6, 7, 5, Vector3.RIGHT], [0, 1, 3, 2, Vector3.LEFT], [2, 3, 7, 6, Vector3.UP], [1, 5, 7, 3, Vector3.BACK], [0, 2, 6, 4, Vector3.FORWARD]]
	for f: Array in faces:
		var n: Vector3 = basis * (f[4] as Vector3)
		var shade := color.darkened(0.12) if absf(n.y) < 0.5 and n.dot(Vector3(0.4, 0, 0.9)) < 0.0 else color
		var i0 := mb.vertex(corners[int(f[0])], n, white, shade)
		var i1 := mb.vertex(corners[int(f[1])], n, white, shade)
		var i2 := mb.vertex(corners[int(f[2])], n, white, shade)
		var i3 := mb.vertex(corners[int(f[3])], n, white, shade)
		mb.quad(i0, i1, i2, i3)
