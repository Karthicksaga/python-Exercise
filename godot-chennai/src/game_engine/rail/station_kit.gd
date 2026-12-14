class_name StationKit
extends RefCounted
## A suburban station in the look of the owner's approved prototype (G-560;
## `tools/blender/buildings/proto_real/place_suburban_station.py`): its photo-textured atlas
## (`assets/buildings/proto_real/proto_suburban_station_atlas.png`, 1024 px, 128 px cells laid out by
## the prototype's `paint()`) on the real platforms, which follow the track's curve: a grey concrete
## deck with a red-oxide strip and the yellow tactile line along each edge a train stands at, the
## red-and-white edge wall towards the track, a gable sheet shelter on steel columns, concrete
## benches, a picket fence along a side platform's back, and what `StationLayout` lays out: the
## foot-over-bridge (deck with mesh sides and a sheet roof on steel columns, a stair down onto the
## platform and one to the ground at each end; solid) and the booking office at its outer landing
## (cream walls, booking windows, tiled lean-to roof; solid).
##
## Built on a worker thread: two surfaces (opaque atlas, and the alpha-cut mesh and pickets), the
## solid faces, and where the boards' words go (`Sign`; the view adds the `Label3D`s). Each atlas
## piece is laid end to end (one cell per repeat), never stretched along the platform.

const ATLAS_PATH := "res://assets/places/suburban_station_atlas.png"
const ATLAS := 1024.0
const CELL := 128.0
## The prototype's cells: (column, row, columns wide, rows high) on the 8 x 8 grid.
const CELLS: Dictionary[String, Rect2i] = {
	"wall": Rect2i(0, 0, 2, 2), "front": Rect2i(2, 0, 2, 2), "concrete": Rect2i(6, 0, 2, 1),
	"edge": Rect2i(6, 1, 2, 1), "sheet": Rect2i(0, 2, 2, 1), "tiles": Rect2i(4, 2, 2, 1),
	"mesh": Rect2i(6, 2, 2, 1), "picket": Rect2i(0, 3, 2, 1), "steel": Rect2i(7, 3, 1, 1),
	"bench": Rect2i(2, 4, 1, 1), "redoxide": Rect2i(3, 4, 1, 1), "yellow": Rect2i(4, 4, 1, 1),
	"grey": Rect2i(5, 4, 1, 1), "lamp": Rect2i(6, 4, 1, 1), "steps": Rect2i(7, 4, 1, 1),
	"wire": Rect2i(0, 5, 1, 1), "conc_dark": Rect2i(1, 5, 2, 1),
}
## The prototype's paint colours: an 8 x 8 stand-in atlas when the PNG is missing (tests, a broken
## import), so the station still reads right in flat colour.
const FALLBACK: Dictionary[String, Color] = {
	"wall": Color("#d9cdb0"), "front": Color("#c9b898"), "concrete": Color("#8f8a80"),
	"edge": Color("#e9e4d8"), "sheet": Color("#9b9c97"), "tiles": Color("#b55a3c"), "mesh": Color(0.45, 0.46, 0.47, 0.0),
	"picket": Color("#e9dcc0"), "steel": Color("#6f7378"), "bench": Color("#cfc9bc"), "redoxide": Color("#9a4a36"),
	"yellow": Color("#e4c43a"), "grey": Color("#5c5f63"), "lamp": Color("#ece9e0"), "steps": Color("#a9a59b"),
	"wire": Color("#3a3630"), "conc_dark": Color("#8f8a80"),
}
const EDGE_RED := Color("#b7392a")
## Metres of platform per repeat of a cell along it.
const DECK_REPEAT := 4.0
const SLICE := 2.0
## Gable rise of the shelter's roof above the eaves, metres.
const RIDGE := 0.7
const COLUMNS: Array[float] = [-12.0, -4.0, 4.0, 12.0, 20.0, 28.0, 36.0]
## The departure board and the platform number signs (G-563): along the platform.
const DEPARTURE_AT := 0.0
const PF_SIGNS_AT: Array[float] = [-12.0, 26.0]
const NAME_HUNG_AT: Array[float] = [-8.0, 24.0]
const BLUE := Color(0.07, 0.22, 0.55)
const BOARD_DARK := Color(0.05, 0.05, 0.06)
const MRTS_STEP_RISE := 0.3
const MRTS_STEP_GOING := 0.42


## Where a board's words go: a `Label3D` at `xf` (local to the platform's node; text faces +Z).
class Sign:
	extends RefCounted
	## &"name" (station name board), &"pf" (platform number), &"departure" (live board, `side` 0/1
	## for its two faces), &"office" (booking office).
	var kind: StringName = &""
	var xf: Transform3D = Transform3D.IDENTITY
	var number: int = 0
	var side: int = 0


## The atlas, imported (VRAM compressed, mipmaps) or null when the PNG is not there.
static func load_atlas() -> Texture2D:
	if not ResourceLoader.exists(ATLAS_PATH):
		return null
	return ResourceLoader.load(ATLAS_PATH) as Texture2D


## The 8 x 8 stand-in: one pixel per cell in the prototype's colours (main thread).
static func fallback_atlas() -> ImageTexture:
	var img := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 1))
	for name: String in CELLS:
		var r := CELLS[name]
		for x in range(r.position.x, r.end.x):
			for y in range(r.position.y, r.end.y):
				img.set_pixel(x, y, FALLBACK[name])
	img.set_pixel(6, 1, EDGE_RED)
	return ImageTexture.create_from_image(img)


## UV rectangle (v down) of part (u0..u1, v0..v1, 0..1 across the cell) of a cell, inset half a texel.
static func uv(name: String, u0: float = 0.0, v0: float = 0.0, u1: float = 1.0, v1: float = 1.0) -> Rect2:
	var r := CELLS[name]
	var x0 := r.position.x * CELL
	var y0 := r.position.y * CELL
	var w := r.size.x * CELL
	var h := r.size.y * CELL
	var e := 0.75
	return Rect2((x0 + u0 * w + e) / ATLAS, (y0 + v0 * h + e) / ATLAS, ((u1 - u0) * w - 2.0 * e) / ATLAS, ((v1 - v0) * h - 2.0 * e) / ATLAS)


## A plain light patch of the atlas (the white half of the edge cell), for tinted pieces.
static func white() -> Rect2:
	return uv("edge", 0.6, 0.08, 0.92, 0.32)


# --- the builder ---------------------------------------------------------------------------------

var p: StationLayout.Platform
var centre: Vector2
var base: float = 0.0
var top: float = 0.0
var opaque := MeshBuilder.new()
var cut := MeshBuilder.new()
var faces := PackedVector3Array()
var signs: Array[Sign] = []


func _init(platform: StationLayout.Platform) -> void:
	p = platform
	centre = p.line.path.at(p.stop.s).point()
	base = p.base()
	top = base + RailRules.PLATFORM_HEIGHT


## Platform-frame point (u along, w across) at height y, local to the platform's node.
func at(u: float, w: float, y: float) -> Vector3:
	var q := p.world(u, w)
	return Vector3(q.x - centre.x, y, q.y - centre.y)


## Unit vectors (local) along the platform and across it (+w) at `u`.
func along(u: float) -> Vector3:
	return (at(u + 0.5, 0.0, 0.0) - at(u - 0.5, 0.0, 0.0)).normalized()


func across(u: float) -> Vector3:
	return (at(u, 1.0, 0.0) - at(u, 0.0, 0.0)).normalized()


## A quad a-b-c-d (a-b its bottom edge in the texture, d-c its top), facing `toward`, textured with
## `rect`; `alpha` puts it on the cut surface; `both` draws its back too.
func face(a: Vector3, b: Vector3, c: Vector3, d: Vector3, rect: Rect2, toward: Vector3, tint: Color = Color.WHITE, alpha: bool = false, both: bool = false) -> void:
	var mb := cut if alpha else opaque
	var n := (b - a).cross(d - a)
	if n.length_squared() < 1e-10:
		n = (c - b).cross(a - b)
	if n.length_squared() < 1e-10:
		return
	var flip := n.dot(toward) < 0.0
	var nn := n.normalized() * (-1.0 if flip else 1.0)
	var uvs: Array[Vector2] = [Vector2(rect.position.x, rect.end.y), Vector2(rect.end.x, rect.end.y), Vector2(rect.end.x, rect.position.y), Vector2(rect.position.x, rect.position.y)]
	var pts: Array[Vector3] = [a, b, c, d]
	var ids: Array[int] = []
	for k in 4:
		ids.append(mb.vertex(pts[k], nn, uvs[k], tint))
	if flip:
		mb.quad(ids[0], ids[3], ids[2], ids[1])
	else:
		mb.quad(ids[0], ids[1], ids[2], ids[3])
	if both:
		var back: Array[int] = []
		for k in 4:
			back.append(mb.vertex(pts[k], -nn, uvs[k], tint))
		if flip:
			mb.quad(back[0], back[1], back[2], back[3])
		else:
			mb.quad(back[0], back[3], back[2], back[1])


## `n` equal pieces along a-b (and d-c), each one whole repeat of the cell (or of `rect`).
func tile(a: Vector3, b: Vector3, c: Vector3, d: Vector3, rect: Rect2, n: int, toward: Vector3, tint: Color = Color.WHITE, alpha: bool = false, both: bool = false) -> void:
	var count := maxi(1, n)
	for k in count:
		var t0 := float(k) / count
		var t1 := float(k + 1) / count
		face(a.lerp(b, t0), a.lerp(b, t1), d.lerp(c, t1), d.lerp(c, t0), rect, toward, tint, alpha, both)


func solid(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	faces.append_array([a, b, c, a, c, d])


## A box in the platform frame (u0..u1 along, w0..w1 across, y0..y1), its top in `top_rect` and its
## sides in `side_rect` (the bottom too with `bottom`); `hard` adds it to the solid faces.
func pbox(u0: float, u1: float, w0: float, w1: float, y0: float, y1: float, top_rect: Rect2, side_rect: Rect2, tint: Color = Color.WHITE, hard: bool = false, bottom: bool = false) -> void:
	var um := (u0 + u1) / 2.0
	var a0 := at(u0, w0, y0)
	var b0 := at(u1, w0, y0)
	var c0 := at(u1, w1, y0)
	var d0 := at(u0, w1, y0)
	var a1 := Vector3(a0.x, y1, a0.z)
	var b1 := Vector3(b0.x, y1, b0.z)
	var c1 := Vector3(c0.x, y1, c0.z)
	var d1 := Vector3(d0.x, y1, d0.z)
	face(a1, b1, c1, d1, top_rect, Vector3.UP, tint)
	face(a0, b0, b1, a1, side_rect, -across(um), tint)
	face(c0, d0, d1, c1, side_rect, across(um), tint)
	face(b0, c0, c1, b1, side_rect, along(u1), tint)
	face(d0, a0, a1, d1, side_rect, -along(u0), tint)
	if bottom:
		face(a0, b0, c0, d0, side_rect, Vector3.DOWN, tint.darkened(0.2))
	if hard:
		solid(a1, b1, c1, d1)
		solid(a0, b0, b1, a1)
		solid(c0, d0, d1, c1)
		solid(b0, c0, c1, b1)
		solid(d0, a0, a1, d1)


## A post (square, `r` half side) from y0 to y1.
func post(u: float, w: float, y0: float, y1: float, r: float, rect: Rect2, tint: Color = Color.WHITE) -> void:
	pbox(u - r, u + r, w - r, w + r, y0, y1, rect, rect, tint)


# --- the platform ---------------------------------------------------------------------------------

## Everything for one platform; `half_trains` the half length of each service's train (stop boards).
func build_platform(half_trains: Array[float]) -> void:
	var half := RailRules.PLATFORM_LENGTH / 2.0
	var lo := minf(p.near, p.far)
	var hi := maxf(p.near, p.far)
	var lo_edge := p.track_edge(lo)
	var hi_edge := p.track_edge(hi)
	_deck(half, lo, hi, lo_edge, hi_edge)
	for end: float in [-1.0, 1.0]:
		_ramp(half * end, (half + 6.0) * end, lo, hi)
	_shelter()
	_benches()
	_name_boards(half)
	_departure_board()
	_pf_signs()
	_drivers(half_trains)
	if not lo_edge:
		_fence(lo, 1.0, half)
	if not hi_edge:
		_fence(hi, -1.0, half)
	if p.elevated():
		_mrts_stair(lo, hi)
	else:
		_fob()
		_office()


## The deck in 2 m slices along the curve: across it, from each track edge, the red-oxide strip
## (0.7 m) and the yellow tactile line (0.3 m), then concrete; walls down to the ground, the
## red-and-white edge wall where a train stands.
func _deck(half: float, lo: float, hi: float, lo_edge: bool, hi_edge: bool) -> void:
	var bands: Array[Array] = []  # [w0, w1, cell]
	var a := lo
	var b := hi
	if lo_edge:
		bands.append([lo, lo + 0.7, "redoxide"])
		bands.append([lo + 0.7, lo + 1.0, "yellow"])
		a = lo + 1.0
	if hi_edge:
		b = hi - 1.0
	var pieces := clampi(roundi((b - a) / 4.0), 1, 3)
	for k in pieces:
		bands.append([lerpf(a, b, float(k) / pieces), lerpf(a, b, float(k + 1) / pieces), "concrete"])
	if hi_edge:
		bands.append([hi - 1.0, hi - 0.7, "yellow"])
		bands.append([hi - 0.7, hi, "redoxide"])
	var i := 0
	var u := -half
	while u < half - 0.01:
		var u1 := minf(half, u + SLICE)
		# Half a 4 m concrete cell per slice, alternately.
		var cu0 := 0.5 * float(i % 2)
		for band in bands:
			var w0 := float(band[0])
			var w1 := float(band[1])
			var cell := String(band[2])
			var rect := uv(cell, cu0, 0.0, cu0 + 0.5, 1.0) if cell == "concrete" else uv(cell)
			# The texture's u runs along the platform: a-b is the slice's start edge across.
			var p0 := at(u, w0, top)
			var p1 := at(u, w1, top)
			var p2 := at(u1, w1, top)
			var p3 := at(u1, w0, top)
			face(p0, p3, p2, p1, rect, Vector3.UP)
			solid(p0, p1, p2, p3)
		for side in 2:
			var w := lo if side == 0 else hi
			var out := -1.0 if side == 0 else 1.0
			var track := lo_edge if side == 0 else hi_edge
			var g0 := at(u, w, base)
			var g1 := at(u1, w, base)
			var t0 := at(u, w, top)
			var t1 := at(u1, w, top)
			var rect := uv("edge") if track else uv("conc_dark", 0.0, 0.0, 0.5, 1.0)
			face(g0, g1, t1, t0, rect, across((u + u1) / 2.0) * out)
			solid(g0, g1, t1, t0)
		u = u1
		i += 1


## A ramp down from the deck at `u0` to the ground at `u1`.
func _ramp(u0: float, u1: float, lo: float, hi: float) -> void:
	var a := at(u0, lo, top)
	var b := at(u0, hi, top)
	var c := at(u1, hi, base + 0.02)
	var d := at(u1, lo, base + 0.02)
	face(a, b, c, d, uv("concrete", 0.0, 0.0, 1.0, 1.0), Vector3.UP)
	solid(a, b, c, d)
	for w: float in [lo, hi]:
		var t := at(u0, w, top)
		var g := at(u0, w, base)
		var e := at(u1, w, base + 0.02)
		var out := across(u0) * (1.0 if w == hi else -1.0)
		face(g, e, e, t, uv("conc_dark", 0.0, 0.0, 0.5, 1.0), out)


## The gable sheet shelter on a row of steel columns down the middle (from SHED_FROM to SHED_TO).
func _shelter() -> void:
	var mid := p.middle()
	var rh := clampf(p.half_width() - 0.3, 1.7, 5.5)
	var eaves := top + StationLayout.SHED_EAVES
	var ridge := eaves + RIDGE
	var steel := uv("steel")
	for u in COLUMNS:
		post(u, mid, top, eaves + 0.2, 0.13, steel)
		pbox(u - 0.08, u + 0.08, mid - rh + 0.1, mid + rh - 0.1, eaves - 0.26, eaves - 0.02, steel, steel)
	var u := StationLayout.SHED_FROM
	while u < StationLayout.SHED_TO - 0.01:
		var u1 := minf(StationLayout.SHED_TO, u + DECK_REPEAT)
		for side: float in [-1.0, 1.0]:
			var e0 := at(u, mid + side * rh, eaves)
			var e1 := at(u1, mid + side * rh, eaves)
			var r0 := at(u, mid, ridge)
			var r1 := at(u1, mid, ridge)
			var up := (across((u + u1) / 2.0) * side * 0.6 + Vector3.UP).normalized()
			face(e0, e1, r1, r0, uv("sheet"), up)
			face(e0, e1, r1, r0, uv("sheet"), -up, Color(0.72, 0.72, 0.72))
			# The gutter along the eaves.
			pbox(u, u1, mid + side * rh - 0.08, mid + side * rh + 0.08, eaves - 0.14, eaves, steel, steel)
		u = u1


## Concrete benches (`StationLayout.benches`): seat slab on two legs.
func _benches() -> void:
	var rect := uv("bench")
	for b in StationLayout.benches(p):
		var w0 := minf(b.back, b.front())
		var w1 := maxf(b.back, b.front())
		var u0 := b.u - StationLayout.BENCH_LENGTH / 2.0
		var u1 := b.u + StationLayout.BENCH_LENGTH / 2.0
		pbox(u0, u1, w0, w1, top + StationLayout.BENCH_TOP - 0.08, top + StationLayout.BENCH_TOP, rect, rect, Color.WHITE, true, true)
		for lu: float in [u0 + 0.12, u1 - 0.27]:
			pbox(lu, lu + 0.15, w0 + 0.05, w1 - 0.05, top, top + StationLayout.BENCH_TOP - 0.08, rect, rect, Color(0.9, 0.9, 0.9), true)


## A yellow name board (black frame) across the platform at `u`, centre height `y`, with its words
## on both faces.
func _name_board(u: float, y: float, posts: bool) -> void:
	var mid := p.middle()
	var dark := white()
	pbox(u - 0.03, u + 0.03, mid - 1.5, mid + 1.5, y - 0.6, y + 0.6, dark, dark, Color(0.08, 0.08, 0.08))
	var a := at(u, mid - 1.45, y - 0.55)
	var b := at(u, mid + 1.45, y - 0.55)
	var c := at(u, mid + 1.45, y + 0.55)
	var d := at(u, mid - 1.45, y + 0.55)
	var off := along(u) * 0.035
	face(a + off, b + off, c + off, d + off, uv("yellow"), along(u))
	face(b - off, a - off, d - off, c - off, uv("yellow"), -along(u))
	if posts:
		for w: float in [mid - 1.45, mid + 1.45]:
			post(u, w, top, y + 0.6, 0.08, uv("steel"))
	else:
		for w: float in [mid - 1.2, mid + 1.2]:
			post(u, w, y + 0.6, top + StationLayout.SHED_EAVES - 0.25, 0.02, uv("steel"))
	for k in 2:
		var dir := along(u) * (1.0 if k == 0 else -1.0)
		_sign(&"name", at(u, mid, y) + dir * 0.045, dir, 0, k)


func _name_boards(half: float) -> void:
	for u in NAME_HUNG_AT:
		_name_board(u, top + 2.6, false)
	for u: float in [-half + 4.0, half - 4.0]:
		_name_board(u, top + 2.1, true)


## The live departure board under the shelter: a dark housing with its words on both faces (across).
func _departure_board() -> void:
	var u := DEPARTURE_AT
	var mid := p.middle()
	var y := top + 2.75
	pbox(u - 1.75, u + 1.75, mid - 0.07, mid + 0.07, y - 0.66, y + 0.66, white(), white(), BOARD_DARK)
	for du: float in [-1.4, 1.4]:
		post(u + du, mid, y + 0.66, top + StationLayout.SHED_EAVES - 0.25, 0.02, uv("steel"))
	for k in 2:
		var dir := across(u) * (1.0 if k == 0 else -1.0)
		_sign(&"departure", at(u, mid, y) + dir * 0.08, dir, 0, k)


## "PF n" signs hung from the shelter by each edge a train stands at, read along the platform.
func _pf_signs() -> void:
	for sv in p.services:
		var w := sv.edge + sv.inward * 1.0
		for u in PF_SIGNS_AT:
			var y := top + 2.85
			pbox(u - 0.03, u + 0.03, w - 0.45, w + 0.45, y - 0.25, y + 0.25, white(), white(), BLUE)
			for dw: float in [-0.35, 0.35]:
				post(u, w + dw, y + 0.25, top + StationLayout.SHED_EAVES - 0.2, 0.015, uv("steel"))
			for k in 2:
				var dir := along(u) * (1.0 if k == 0 else -1.0)
				_sign(&"pf", at(u, w, y) + dir * 0.04, dir, sv.number, k)


func _sign(kind: StringName, origin: Vector3, facing: Vector3, number: int, side: int) -> void:
	var s := Sign.new()
	s.kind = kind
	s.number = number
	s.side = side
	s.xf = Transform3D(Basis(Vector3.UP, atan2(facing.x, facing.z)), origin)
	signs.append(s)


## The drivers' red STOP board where a train's front stands, and the starter signal's mast and head.
func _drivers(half_trains: Array[float]) -> void:
	for i in p.services.size():
		var sv := p.services[i]
		var dir := 1.0 if sv.line == p.line else -1.0
		var front := dir * half_trains[i]
		var w := sv.edge + float(sv.inward) * 0.5
		post(front, w, top, top + 1.6, 0.05, uv("steel"))
		pbox(front - 0.18, front + 0.18, w - 0.04, w + 0.04, top + 1.6, top + 1.95, white(), white(), Color(0.8, 0.12, 0.1))
		var sig := front + dir * CabDrive.SIGNAL_AHEAD
		var sw := sv.track - float(sv.inward) * 2.4
		post(sig, sw, base, base + 5.2, 0.09, white(), Color(0.12, 0.12, 0.13))
		pbox(sig - 0.12, sig + 0.12, sw - 0.12, sw + 0.12, base + 4.3, base + 5.15, white(), white(), Color(0.1, 0.1, 0.11))


## A cream picket fence with orange tips along a back edge (`inward` +1/-1 into the deck).
func _fence(w: float, inward: float, half: float) -> void:
	var fw := w + inward * 0.08
	var u := -half + 1.0
	while u < half - 1.01:
		var u1 := minf(half - 1.0, u + 2.0)
		var piece := (u1 - u) / 2.0
		tile(at(u, fw, top), at(u1, fw, top), at(u1, fw, top + 1.2), at(u, fw, top + 1.2), uv("picket", 0.0, 0.0, piece, 1.0), 1, across(u) * -inward, Color.WHITE, true, true)
		u = u1


## The MRTS: a straight stair from the street up to the viaduct platform, beside its outer edge.
func _mrts_stair(lo: float, hi: float) -> void:
	var outer := hi if absf(hi) > absf(lo) else lo
	var side := signf(outer)
	var w0 := minf(outer + side * 0.4, outer + side * 2.8)
	var w1 := maxf(outer + side * 0.4, outer + side * 2.8)
	var steps := ceili(top / MRTS_STEP_RISE)
	var rise := top / float(steps)
	var u0 := -20.0
	pbox(u0 - 2.0, u0 + 1.0, minf(outer - side * 0.3, outer + side * 2.8), maxf(outer - side * 0.3, outer + side * 2.8), top - 0.25, top, uv("steps"), uv("conc_dark", 0.0, 0.0, 0.5, 1.0), Color.WHITE, true)
	for i in steps:
		var y := top - rise * (i + 1)
		var ua := u0 - 2.0 - MRTS_STEP_GOING * (i + 1)
		pbox(ua, ua + MRTS_STEP_GOING, w0, w1, maxf(0.0, y - 0.25), y, uv("steps"), uv("conc_dark", 0.0, 0.0, 0.5, 1.0), Color.WHITE, true)


# --- the foot-over-bridge and the booking office ---------------------------------------------------

## The FOB (`StationLayout`: across every track within reach at `fob_u`, deck FOB_HEIGHT up): deck,
## mesh sides and a sheet roof on posts, steel columns on the platform and at both landings, a stair
## down onto this platform and one to the ground at each end. Solid: deck, stairs and their sides.
func _fob() -> void:
	var u0 := p.fob_u - StationLayout.FOB_HALF_WIDTH
	var u1 := p.fob_u + StationLayout.FOB_HALF_WIDTH
	var y := base + StationLayout.FOB_HEIGHT
	var w0 := p.fob_from
	var w1 := p.fob_to
	var span := w1 - w0
	var grey := uv("grey")
	var steel := uv("steel")
	# Deck: concrete-grey walking surface on a steel girder.
	var n := maxi(1, roundi(span / 3.0))
	tile(at(u0, w0, y), at(u0, w1, y), at(u1, w1, y), at(u1, w0, y), grey, n, Vector3.UP)
	solid(at(u0, w0, y), at(u0, w1, y), at(u1, w1, y), at(u1, w0, y))
	pbox(u0, u1, w0, w1, y - 0.4, y - 0.02, steel, steel, Color.WHITE, false, true)
	# Mesh sides 1.2 m high (solid walls for the player), with openings where the stairs join.
	var stair := p.stair_across()
	var gaps: Array[Vector2] = [stair, Vector2(w0, w0 + StationLayout.STAIR_WIDTH), Vector2(w1 - StationLayout.STAIR_WIDTH, w1)]
	_mesh_wall(u0, w0, w1, y, [] as Array[Vector2], -along(u0))
	_mesh_wall(u1, w0, w1, y, gaps, along(u1))
	for w: float in [w0, w1]:
		var a := at(u0, w, y)
		var b := at(u1, w, y)
		var out := across(p.fob_u) * (1.0 if w == w1 else -1.0)
		face(a, b, b + Vector3(0, 1.2, 0), a + Vector3(0, 1.2, 0), uv("mesh", 0.0, 0.0, 0.4, 1.0), out, Color.WHITE, true, true)
		solid(a, b, b + Vector3(0, 1.2, 0), a + Vector3(0, 1.2, 0))
	# Sheet roof on posts.
	var ry := y + 2.5
	var ra := at(u0 - 0.3, w0 - 0.2, ry)
	var rb := at(u0 - 0.3, w1 + 0.2, ry)
	var rc := at(u1 + 0.3, w1 + 0.2, ry)
	var rd := at(u1 + 0.3, w0 - 0.2, ry)
	tile(ra, rb, rc, rd, uv("sheet"), maxi(1, roundi(span / 4.0)), Vector3.UP)
	tile(ra, rb, rc, rd, uv("sheet"), maxi(1, roundi(span / 4.0)), Vector3.DOWN, Color(0.72, 0.72, 0.72))
	var posts := maxi(1, roundi(span / 6.0))
	for k in posts + 1:
		var w := lerpf(w0 + 0.1, w1 - 0.1, float(k) / posts)
		for u: float in [u0 + 0.06, u1 - 0.06]:
			post(u, w, y, ry, 0.05, steel)
	# Columns: at both landings from the ground, and on this platform from its deck.
	var on_deck := p.middle() - 1.0 if p.island else p.middle()
	for col: Array in [[w0 + 0.45, base], [w1 - 0.45, base], [on_deck, top]]:
		var cw := float(col[0])
		for u: float in [u0 + 0.3, u1 - 0.3]:
			post(u, cw, float(col[1]), y - 0.4, 0.17, steel)
		pbox(u0, u1, cw - 0.22, cw + 0.22, y - 0.8, y - 0.4, steel, steel)
	# The stair onto the platform, and to the ground at each end.
	var along_stair := p.stair_along()
	_flight(along_stair.x, along_stair.y, stair.x, stair.y, y, top)
	var run := StationLayout.FOB_HEIGHT / StationLayout.STAIR_SLOPE
	_flight(u1, u1 + run, w0, w0 + StationLayout.STAIR_WIDTH, y, base)
	_flight(u1, u1 + run, w1 - StationLayout.STAIR_WIDTH, w1, y, base)


## A mesh side along the FOB at `u`, from w0 to w1 without the `gaps`; solid behind.
func _mesh_wall(u: float, w0: float, w1: float, y: float, gaps: Array[Vector2], out: Vector3) -> void:
	# The free stretches: [w0, w1] without the gaps (sorted, clamped).
	var sorted: Array[Vector2] = gaps.duplicate()
	sorted.sort_custom(func(x: Vector2, z: Vector2) -> bool: return x.x < z.x)
	var free: Array[Vector2] = []
	var from := w0
	for g in sorted:
		var g0 := clampf(g.x, w0, w1)
		var g1 := clampf(g.y, w0, w1)
		if g0 > from:
			free.append(Vector2(from, g0))
		from = maxf(from, g1)
	if w1 > from:
		free.append(Vector2(from, w1))
	for piece in free:
		var a := piece.x
		var b := piece.y
		if b - a < 0.05:
			continue
		var pa := at(u, a, y)
		var pb := at(u, b, y)
		tile(pa, pb, pb + Vector3(0, 1.2, 0), pa + Vector3(0, 1.2, 0), uv("mesh"), maxi(1, roundi((b - a) / 2.0)), out, Color.WHITE, true, true)
		solid(pa, pb, pb + Vector3(0, 1.2, 0), pa + Vector3(0, 1.2, 0))


## A straight flight along the platform from (u_hi, height y_hi) down to (u_lo, y_lo), across wa..wb:
## a sloped tread drawn as steps, stringers under it, mesh railings 1 m high; solid tread and sides.
func _flight(u_hi: float, u_lo: float, wa: float, wb: float, y_hi: float, y_lo: float) -> void:
	var n := maxi(1, roundi(absf(u_lo - u_hi)))
	var a := at(u_lo, wa, y_lo + 0.01)
	var b := at(u_lo, wb, y_lo + 0.01)
	var c := at(u_hi, wb, y_hi)
	var d := at(u_hi, wa, y_hi)
	# Tread: the steps texture's nosings (stripes down the cell) laid across, three a metre of run.
	var up := (d - a).cross(b - a).normalized()
	if up.y < 0.0:
		up = -up
	for k in n:
		var t0 := float(k) / n
		var t1 := float(k + 1) / n
		face(a.lerp(d, t0), a.lerp(d, t1), b.lerp(c, t1), b.lerp(c, t0), uv("steps"), up)
	solid(a, b, c, d)
	var drop := Vector3(0, -0.35, 0)
	face(a + drop, b + drop, c + drop, d + drop, uv("grey"), -up, Color(0.8, 0.8, 0.8))
	for w: float in [wa, wb]:
		var lo_pt := at(u_lo, w, y_lo + 0.01)
		var hi_pt := at(u_hi, w, y_hi)
		var out := across((u_lo + u_hi) / 2.0) * (1.0 if w == wb else -1.0)
		face(lo_pt + drop, hi_pt + drop, hi_pt, lo_pt, uv("conc_dark", 0.0, 0.0, 0.5, 0.3), out)
		tile(lo_pt, hi_pt, hi_pt + Vector3(0, 1.0, 0), lo_pt + Vector3(0, 1.0, 0), uv("mesh"), maxi(1, n / 2), out, Color.WHITE, true, true)
		solid(lo_pt, hi_pt, hi_pt + Vector3(0, 1.1, 0), lo_pt + Vector3(0, 1.1, 0))


## The booking office at the FOB's outer landing: cream walls with a red-oxide dado, its booking
## windows and doors facing the station under a yellow board, a tiled lean-to roof. Solid.
func _office() -> void:
	var f := float(p.office_facing)
	var ou := p.office_u
	var ow := p.office_w
	var hl := StationLayout.OFFICE_HALF_LENGTH
	var hd := StationLayout.OFFICE_HALF_DEPTH
	var front := ow + f * hd
	var back := ow - f * hd
	var u0 := ou - hl
	var u1 := ou + hl
	var y0 := base
	var low := y0 + 3.2
	var high := y0 + 3.75
	var band := y0 + 2.45
	var out_front := across(ou) * f
	# Front: two bays of the prototype's window-and-door face, the yellow board band above.
	for k in 2:
		var ua := lerpf(u0, u1, k / 2.0)
		var ub := lerpf(u0, u1, (k + 1) / 2.0)
		var a := at(ua, front, y0)
		var b := at(ub, front, y0)
		face(a, b, Vector3(b.x, band, b.z), Vector3(a.x, band, a.z), uv("front", 0.0, 0.26, 1.0, 1.0), out_front)
	var fa := at(u0, front, band)
	var fb := at(u1, front, band)
	face(fa, fb, Vector3(fb.x, low, fb.z), Vector3(fa.x, low, fa.z), uv("yellow"), out_front)
	var ga := at(u0, front, y0)
	var gb := at(u1, front, y0)
	solid(ga, gb, Vector3(gb.x, low, gb.z), Vector3(ga.x, low, ga.z))
	_sign(&"office", at(ou, front, (band + low) / 2.0) + out_front * 0.03, out_front, 0, 0)
	# Back and ends.
	var ba := at(u1, back, y0)
	var bb := at(u0, back, y0)
	tile(ba, bb, Vector3(bb.x, high, bb.z), Vector3(ba.x, high, ba.z), uv("wall"), 3, -out_front)
	solid(ba, bb, Vector3(bb.x, high, bb.z), Vector3(ba.x, high, ba.z))
	for u: float in [u0, u1]:
		var e0 := at(u, front, y0)
		var e1 := at(u, back, y0)
		var e2 := Vector3(e1.x, high, e1.z)
		var e3 := Vector3(e0.x, low, e0.z)
		var out := along(u) * (1.0 if u == u1 else -1.0)
		face(e0, e1, e2, e3, uv("wall", 0.0, 0.0, 0.75, 1.0), out)
		solid(e0, e1, e2, e3)
	# Lean-to roof: low over the front, overhanging it, up to the back.
	var ra := at(u0 - 0.4, front + f * 0.9, low - 0.08)
	var rb := at(u1 + 0.4, front + f * 0.9, low - 0.08)
	var rc := at(u1 + 0.4, back - f * 0.3, high + 0.05)
	var rd := at(u0 - 0.4, back - f * 0.3, high + 0.05)
	tile(ra, rb, rc, rd, uv("tiles"), 4, Vector3.UP)
	tile(ra, rb, rc, rd, uv("tiles"), 4, Vector3.DOWN, Color(0.6, 0.55, 0.5))
	solid(ra, rb, rc, rd)
	# A step up to the doors along the front.
	pbox(u0, u1, minf(front, front + f * 1.2), maxf(front, front + f * 1.2), y0, y0 + 0.15, uv("concrete"), uv("conc_dark", 0.0, 0.0, 0.5, 0.3), Color.WHITE, true)


## The two surfaces as one mesh (opaque atlas, then the alpha-cut one), or null when empty.
func commit(opaque_material: Material, cut_material: Material) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for pair: Array in [[opaque, opaque_material], [cut, cut_material]]:
		var mb := pair[0] as MeshBuilder
		var arrays := mb.arrays()
		if arrays.is_empty():
			continue
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(mesh.get_surface_count() - 1, pair[1] as Material)
	return mesh if mesh.get_surface_count() > 0 else null


func triangle_count() -> int:
	return opaque.triangle_count() + cut.triangle_count()
