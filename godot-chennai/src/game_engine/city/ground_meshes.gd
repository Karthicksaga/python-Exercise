class_name GroundMeshes
extends RefCounted
## The flat layers of one chunk in **one** surface (`GroundMeshes.ts` and the kerbs of
## `StreetFurniture.ts`): bare earth, parks, water, sand, verges and footpaths, road surface,
## lane markings and the yellow-black kerbs of the main roads. Each vertex carries its layer in
## its texture u (`layer * LAYER_U + repeats`) and the ground shader (`ground.gdshader`) picks that layer's tile of the ground atlas,
## so a chunk's whole ground is one draw call.
##
## Markings follow the road class (invented, OSM does not map paint): a dashed centre line on
## two-way main roads, dashed lane lines where there is more than one lane each way, solid edge
## lines on primary roads. Lanes come from OSM `lanes` where mapped, else from the width.

## Heights above the ground plane, far enough apart not to shimmer. Two textures never share a
## height: wherever they overlap on one plane the phone flickers between them
## (`test_ground_layers.gd`).
const Y_EARTH := 0.0
const Y_SEA := 0.01
const Y_PARK := 0.02
const Y_VERGE := 0.035
## Separately mapped footways (paving) often run along an arterial's own dust verge (laterite).
const Y_FOOTWAY := 0.043
## Paved forecourts between a footpath and the building fronts behind it (`RoadDetail.forecourts_for`):
## over the dust verge and the footways, under every carriageway.
const Y_FORECOURT := 0.05
## The lowest carriageway; `road_y` lifts the others above it, `ROAD_STEP` apart.
const Y_ROAD := 0.06
const ROAD_STEP := 0.002
## Wheel ruts and soil lips lie above every carriageway, road marks above those, paint on top.
const Y_LIP := 0.085
const Y_RUT := 0.088
const Y_DECAL := 0.092
const Y_MARKING := 0.098
## Speed breakers are drawn from just above the highest carriageway (their colliders are unmoved).
const Y_BUMP := 0.083
## A joint disc sits this far under its own ribbon.
const DISC_DROP := 0.0003
const DASH := 3.2
const DASH_PITCH := 9.0
## No paint this close to a road's ends, where junctions usually are.
const END_CLEAR := 8.0
const PAINT_WIDTH := 0.15
## Height of the kerb round parks and grounds (G-154) and of medians (G-153). The park kerb stands
## 1 cm above the footpath slabs (FOOT_H) it meets: at one height their tops shared a plane (G-912).
const PARK_KERB := 0.13
const MEDIAN_HEIGHT := 0.22
## Zebra crossings (G-153): bars along the road, their length, width and pitch across it.
const ZEBRA_LENGTH := 3.0
const ZEBRA_BAR := 0.5
const ZEBRA_PITCH := 1.0
## Zebras painted (tests).
var zebras := 0
## The raised top faces drawn, as world polygons with their heights (kerb runs, footpath slabs,
## park and sand covers): `GroundSurface` places people on them exactly (G-530).
var tops: Array[PackedVector2Array] = []
var top_ys: PackedFloat32Array = PackedFloat32Array()
var bumps := 0
## Stop lines, decals, footpath runs (tests).
var stop_lines := 0
var decals := 0

var mesh := MeshBuilder.new()
var origin := Vector2.ZERO
## The street layout, for the edges of raised carriageways where they meet others (G-741); null
## draws every raised road flat across.
var layout: CityLayout = null
## Heights across raised roads per span, shared with the chunk's `DeckMeshes` (G-741).
var deck_cross: Dictionary = {}
## The lamps whose light is baked into this ground (G-760; null: none). Ribbon pieces near the
## chunk's own lamps, or near the chunk's edge (its neighbours' lamps), are cut every
## `LampBake.STEP` metres so the light pool has vertices to live on.
var lamps: LampBake.Lamps = null
var lamp_square := Rect2()
## Stripes painted (for tests).
var stripes := 0
var _layer_index := 0
## The layer is stored in u: u / LAYER_U (`ground.gdshader`); repeats stay below it.
const LAYER_U := 1024.0


func _layer(layer: int) -> void:
	_layer_index = layer


## Ground covers (G-154), drawn by `ground.gdshader` as layers 8 and up: a base tile tinted
## per cover with slow noise.
const COVER_LAWN := 8
const COVER_MEADOW := 9
const COVER_SCRUB := 10
const COVER_FOREST := 11
const COVER_WETLAND := 12
const COVER_FARMLAND := 13
const COVER_SPORT := 14
const COVER_CEMETERY := 15
const COVER_BARE := 16
## Zones from OSM detail (G-191): running track (clay), playground and hard courts (rubber),
## allotments (tilled soil).
const COVER_TRACK := 17
const COVER_PLAYGROUND := 18
const COVER_ALLOTMENT := 19
## The shader's noise repeats every NOISE_PERIOD repeats; UVs count from a multiple of it.
const NOISE_PERIOD := 16.0


## Texture coordinates of a world point at `scale` metres per repeat, carrying the layer: u is
## `layer * LAYER_U +` the repeat count from a whole number of repeats 1 km left of the chunk (so tiling stays continuous across chunks and the numbers stay small).
## The whole number is a multiple of NOISE_PERIOD, so the ground covers' noise continues too.
func _uv(world: Vector2, scale: float) -> Vector2:
	var base := Vector2(floorf((origin.x - 1000.0) / scale / NOISE_PERIOD) * NOISE_PERIOD, floorf((origin.y - 1000.0) / scale / NOISE_PERIOD) * NOISE_PERIOD)
	var uv := world / scale - base
	return Vector2(uv.x + _layer_index * LAYER_U, uv.y)


## A flat ribbon along a polyline with a disc at every vertex to close joints (`ribbon`). With
## `heights` (one per point, G-151) the ribbon follows a deck or ramp; with `cross` (one entry of
## `DeckMeshes.cross_of` per point) it is split into strips where the road meets another, like the
## deck colliders (G-741).
func ribbon(points: PackedVector2Array, width: float, y: float, uv_scale: float, layer: int, heights: PackedFloat32Array = PackedFloat32Array(), cross: Array = []) -> void:
	_layer(layer)
	var half := width / 2.0
	var raised := heights.size() == points.size()
	for i in points.size() - 1:
		var a := points[i] - origin
		var b := points[i + 1] - origin
		var length := a.distance_to(b)
		if length < 0.01:
			continue
		var ya := y + (heights[i] if raised else 0.0)
		var yb := y + (heights[i + 1] if raised else 0.0)
		var o := Vector2(-(b.y - a.y), b.x - a.x) / length * half
		if not cross.is_empty():
			# Where it meets another carriageway, strips across that follow it (G-741).
			var c0: PackedFloat32Array = (cross[i] as Array)[0]
			var c1: PackedFloat32Array = (cross[i + 1] as Array)[0]
			var k := maxi(c0.size(), c1.size()) - 1
			if k > 1:
				c0 = DeckMeshes.widen(c0, k)
				c1 = DeckMeshes.widen(c1, k)
				var l := -o / half
				for j in k:
					var s0 := 1.0 - 2.0 * j / k
					var s1 := 1.0 - 2.0 * (j + 1) / k
					mesh.quad(_v(a + l * half * s1, y + c0[j + 1], uv_scale), _v(b + l * half * s1, y + c1[j + 1], uv_scale), _v(b + l * half * s0, y + c1[j], uv_scale), _v(a + l * half * s0, y + c0[j], uv_scale))
				continue
		var pieces := _lamp_pieces(a + origin, b + origin, length, half)
		for j in pieces:
			var t0 := float(j) / pieces
			var t1 := float(j + 1) / pieces
			var p0 := a.lerp(b, t0)
			var p1 := a.lerp(b, t1)
			var y0 := lerpf(ya, yb, t0)
			var y1 := lerpf(ya, yb, t1)
			mesh.quad(_v(p0 + o, y0, uv_scale), _v(p1 + o, y1, uv_scale), _v(p1 - o, y1, uv_scale), _v(p0 - o, y0, uv_scale))
	var sides := 10 if width > 8.0 else 8
	for k in range(1, points.size() - 1):
		var d0 := (points[k] - points[k - 1]).normalized()
		var d1 := (points[k + 1] - points[k]).normalized()
		if d0.dot(d1) >= 0.998:
			continue
		var p := points[k] - origin
		var yk := (y - DISC_DROP) + (heights[k] if raised else 0.0)
		var centre := _v(p, yk, uv_scale)
		var rim: Array[int] = []
		for s in sides:
			var angle := TAU * s / sides
			rim.append(_v(p + Vector2(cos(angle), sin(angle)) * half, yk, uv_scale))
		for s in sides:
			mesh.triangle(centre, rim[(s + 1) % sides], rim[s])


## One painted strip a-b (world metres) as a single quad, flat at y.
func strip(a: Vector2, b: Vector2, width: float, y: float, layer: int, uv_scale: float = 3.0) -> void:
	_layer(layer)
	var length := a.distance_to(b)
	if length < 0.01:
		return
	var o := Vector2(-(b.y - a.y), b.x - a.x) / length * (width / 2.0)
	var la := a - origin
	var lb := b - origin
	mesh.quad(_v(la + o, y, uv_scale), _v(lb + o, y, uv_scale), _v(lb - o, y, uv_scale), _v(la - o, y, uv_scale))


## Pieces a ribbon segment (world a-b) is cut into: 1, or one every `LampBake.STEP` metres where a
## lamp's light falls on it (its own lamps, or the chunk's edge band where a neighbour's may).
func _lamp_pieces(a: Vector2, b: Vector2, length: float, half: float) -> int:
	if lamps == null or length <= LampBake.STEP:
		return 1
	var reach := LampBake.REACH + half
	var inner := lamp_square.grow(-reach)
	var lit := lamps.near_segment(a, b, reach) or not (inner.has_point(a) and inner.has_point(b))
	return ceili(length / LampBake.STEP) if lit else 1


func _v(p: Vector2, y: float, uv_scale: float) -> int:
	# UVs from world positions, so textures line up across chunks.
	return mesh.vertex(Vector3(p.x, y, p.y), Vector3.UP, _uv(p + origin, uv_scale))


## Lines painted on a road: x = offset from the centre line, y = 1 when dashed, z = 1 when yellow
## (`laneLines`, extended by road class in G-311: faded edge lines on every two-way arterial of 6.5 m
## or more, double yellow centre lines on some undivided secondary and tertiary roads).
static func lane_lines(road: Road) -> Array[Vector3]:
	var out: Array[Vector3] = []
	if not road.is_main():
		return out
	var lanes := CityLayout.lane_count(road)
	var lane_width := road.width / lanes
	if road.oneway:
		for k in range(1, lanes):
			out.append(Vector3(-road.width / 2.0 + k * lane_width, 1.0, 0.0))
	else:
		var double_yellow := road.kind != &"primary" and road.width >= 8.0 and not StreetFurniture.has_median(road) and CityHash.unit(RoadStyle.way(road), 104) < 0.35
		if double_yellow:
			out.append(Vector3(0.14, 0.0, 1.0))
			out.append(Vector3(-0.14, 0.0, 1.0))
		else:
			# The centre line stays under a median (G-153): the Three.js marking rule is kept as is.
			out.append(Vector3(0.0, 1.0, 0.0))
		for k in range(1, lanes / 2):
			out.append(Vector3(k * lane_width, 1.0, 0.0))
			out.append(Vector3(-k * lane_width, 1.0, 0.0))
	if (road.kind == &"primary" and road.width >= 7.0) or (road.kind != &"primary" and not road.oneway and road.width >= 6.5):
		out.append(Vector3(road.width / 2.0 - 0.35, 0.0, 0.0))
		out.append(Vector3(-road.width / 2.0 + 0.35, 0.0, 0.0))
	return out


func _stripe(centre: Vector2, dir: Vector2, along: float, h0: float = 0.0, h1: float = 0.0, width: float = PAINT_WIDTH, layer: int = CityAtlas.GROUND_PAINT) -> void:
	_layer(layer)
	var c := centre - origin
	var a := dir * (along / 2.0)
	var s := Vector2(-dir.y, dir.x) * (width / 2.0)
	var uv := Vector2(_layer_index * LAYER_U + 0.5, 0.5)
	var n := Vector3.UP
	var y0 := Y_MARKING + h0
	var y1 := Y_MARKING + h1
	var i0 := mesh.vertex(Vector3(c.x - a.x - s.x, y0, c.y - a.y - s.y), n, uv)
	var i1 := mesh.vertex(Vector3(c.x + a.x - s.x, y1, c.y + a.y - s.y), n, uv)
	var i2 := mesh.vertex(Vector3(c.x + a.x + s.x, y1, c.y + a.y + s.y), n, uv)
	var i3 := mesh.vertex(Vector3(c.x - a.x + s.x, y0, c.y - a.y + s.y), n, uv)
	# Face up: check the winding against +Y and fix it.
	var p0 := mesh.positions[i0]
	if (mesh.positions[i1] - p0).cross(mesh.positions[i2] - p0).y >= 0.0:
		mesh.quad(i0, i1, i2, i3)
	else:
		mesh.quad(i0, i3, i2, i1)
	stripes += 1


## Lane paint stops this far inside the edge of another carriageway it would cross (G-910).
const PAINT_CLEAR := 0.3
## Bisection steps that find where a dash or piece meets another carriageway (1/32 of its length).
const CLEAR_STEPS := 5
## Longest piece of paint on a deck or ramp, metres (its ends sit on the drawn surface).
const DECK_PIECE := 1.0
## Paint on a deck is halved where the surface leaves its straight line by more than this, metres.
const DECK_BEND := 0.005
## The raised span being drawn (`_raised`): its profile and heights across, so its paint lies on
## the surface as drawn (G-911). Null outside `_raised`.
var _deck_prof: DeckMeshes.Profile = null
var _deck_cross: Array = []
## The profile segment the last paint point on the deck lay on (`_deck_h`).
var _deck_hint := 0
## Paint pieces dropped or shortened where they met another carriageway (tests, audits).
var paint_cleared := 0


## One dash or solid piece of a road's lane line, centred at `centre` along unit `dir`. Lane paint
## keeps off the carriageway of every other ground-level main road (or one 6 m or wider) it would
## cross: the junction box, and the twin carriageway of a dual road whose estimated width overlaps
## its own (G-910). A piece reaching into one is shortened to the part outside; one whose middle
## lies in one is dropped. On a raised road the paint takes the drawn deck's height (G-911).
func _paint(road: Road, centre: Vector2, dir: Vector2, along: float, h0: float, h1: float, layer: int) -> void:
	var e0 := centre - dir * (along / 2.0)
	var e1 := centre + dir * (along / 2.0)
	var t0 := 0.0
	var t1 := 1.0
	if layout != null and not road.is_raised():
		var ok0 := _free(e0)
		var ok1 := _free(e1)
		if not (ok0 and ok1):
			paint_cleared += 1
			if (not ok0 and not ok1) or not _free(centre):
				return
			# One end reaches in: keep the part outside, found by bisection.
			var inside := 1.0 if ok0 else 0.0
			var outside := 0.5
			for _k in CLEAR_STEPS:
				var mid := (inside + outside) / 2.0
				if _free(e0.lerp(e1, mid)):
					outside = mid
				else:
					inside = mid
			if ok0:
				t1 = outside
			else:
				t0 = outside
			if (t1 - t0) * along < 0.3:
				return
	var a := e0.lerp(e1, t0)
	var b := e0.lerp(e1, t1)
	var ha := lerpf(h0, h1, t0)
	var hb := lerpf(h0, h1, t1)
	if _deck_prof != null:
		var half := road.width / 2.0
		_deck_stripe(a, b, dir, _deck_h(a, half), _deck_h(b, half), half, layer, 0)
		return
	_stripe((a + b) / 2.0, dir, (t1 - t0) * along, ha, hb, PAINT_WIDTH, layer)


## Paint a-b on the drawn deck: halved where the deck bends under it by more than DECK_BEND (a
## crest, a sag, a strip edge across it), down to pieces of DECK_PIECE.
func _deck_stripe(a: Vector2, b: Vector2, dir: Vector2, ha: float, hb: float, half: float, layer: int, depth: int) -> void:
	var length := a.distance_to(b)
	if length > DECK_PIECE and depth < 4:
		var m := (a + b) / 2.0
		var hm := _deck_h(m, half)
		if absf(hm - (ha + hb) / 2.0) > DECK_BEND:
			_deck_stripe(a, m, dir, ha, hm, half, layer, depth + 1)
			_deck_stripe(m, b, dir, hm, hb, half, layer, depth + 1)
			return
	_stripe((a + b) / 2.0, dir, length, ha, hb, PAINT_WIDTH, layer)


## The span being painted: the segments of the other carriageways its paint keeps off
## (`other_carriageways`), as (x, z) pairs of their ends and the reach in the third value.
var _others := PackedVector3Array()


## Whether p is free of every carriageway of `_others`.
func _free(p: Vector2) -> bool:
	for k in range(0, _others.size(), 2):
		var a := _others[k]
		var b := _others[k + 1]
		var r := a.z
		if p.x < minf(a.x, b.x) - r or p.x > maxf(a.x, b.x) + r or p.y < minf(a.y, b.y) - r or p.y > maxf(a.y, b.y) + r:
			continue
		if Geometry2D.get_closest_point_to_segment(p, Vector2(a.x, a.y), Vector2(b.x, b.y)).distance_squared_to(p) < r * r:
			return false
	return true


## The segments of the carriageways a span's lane paint keeps off (another ground-level main road, or one 6 m wide or more; a lane or a narrow street meeting
## a main road leaves its lines whole, as on Chennai's roads) near the
## span: pairs of Vector3(x, z, reach) per segment, reach = half the width less PAINT_CLEAR.
static func other_carriageways(lay: CityLayout, span: CityLayout.RoadSpan) -> PackedVector3Array:
	var road := span.road
	var box := Rect2(road.points[span.start], Vector2.ZERO)
	for i in range(span.start, span.end + 1):
		box = box.expand(road.points[i])
	var out := PackedVector3Array()
	for code in lay.segments_in(box.grow(CityLayout.MAX_HALF_WIDTH + 1.0)):
		var other := lay.roads[code >> 16]
		if other.id == road.id or other.kind == &"footway" or other.tunnel or other.is_raised():
			continue
		if not other.is_main() and other.width < 6.0:
			continue
		var reach := other.width / 2.0 - PAINT_CLEAR
		if reach <= 0.0:
			continue
		var i := code & 0xffff
		var a := other.points[i]
		var b := other.points[i + 1]
		out.append(Vector3(a.x, a.y, reach))
		out.append(Vector3(b.x, b.y, reach))
	return out


## `deck_height` on the span being painted: the segments round the last one first (paint runs
## along the deck), the whole profile only when p is not beside them.
func _deck_h(p: Vector2, half: float) -> float:
	var n := _deck_prof.points.size()
	var lo := maxi(_deck_hint - 2, 0)
	var hi := mini(_deck_hint + 3, n - 1)
	var box := Rect2(_deck_prof.points[lo], Vector2.ZERO)
	for i in range(lo, hi + 1):
		box = box.expand(_deck_prof.points[i])
	var at := deck_segment(_deck_prof, p, lo, hi) if box.grow(half + 1.0).has_point(p) else deck_segment(_deck_prof, p)
	if at.x >= 0.0:
		_deck_hint = int(at.x)
	return deck_height_on(_deck_prof, _deck_cross, p, half, at)


## The profile segment nearest p among segments [from, to): Vector2(index, fraction along it), or
## index -1 when there is none.
static func deck_segment(prof: DeckMeshes.Profile, p: Vector2, from: int = 0, to: int = -1) -> Vector2:
	var best := INF
	var out := Vector2(-1.0, 0.0)
	var last := prof.points.size() - 1 if to < 0 else mini(to, prof.points.size() - 1)
	for i in range(maxi(from, 0), last):
		var a := prof.points[i]
		var ab := prof.points[i + 1] - a
		var len2 := ab.length_squared()
		if len2 < 1e-6:
			continue
		var t := clampf((p - a).dot(ab) / len2, 0.0, 1.0)
		var d := (a + ab * t).distance_squared_to(p)
		if d < best:
			best = d
			out = Vector2(i, t)
	return out


## Height of a raised carriageway's drawn surface at world point p (G-911): along the nearest
## segment of its profile, and across it by the strips `ribbon` draws where it meets another
## carriageway (G-741), else the profile's own heights.
static func deck_height(prof: DeckMeshes.Profile, cross: Array, p: Vector2, half: float) -> float:
	return deck_height_on(prof, cross, p, half, deck_segment(prof, p))


## `deck_height` on a known segment (`deck_segment`).
static func deck_height_on(prof: DeckMeshes.Profile, cross: Array, p: Vector2, half: float, at: Vector2) -> float:
	if at.x < 0.0:
		return prof.heights[0] if not prof.heights.is_empty() else 0.0
	var bi := int(at.x)
	var bt := at.y
	var flat := lerpf(prof.heights[bi], prof.heights[bi + 1], bt)
	if cross.size() != prof.points.size():
		return flat
	var c0: PackedFloat32Array = (cross[bi] as Array)[0]
	var c1: PackedFloat32Array = (cross[bi + 1] as Array)[0]
	var k := maxi(c0.size(), c1.size()) - 1
	if k <= 1:
		return flat
	c0 = DeckMeshes.widen(c0, k)
	c1 = DeckMeshes.widen(c1, k)
	var pa := prof.points[bi]
	var pb := prof.points[bi + 1]
	# `ribbon`'s strips run from s = 1 (on the right of travel) to s = -1 (on the left).
	var l := Vector2(pb.y - pa.y, -(pb.x - pa.x)) / pa.distance_to(pb)
	var s := clampf((p - pa.lerp(pb, bt)).dot(l) / half, -1.0, 1.0)
	var jf := (1.0 - s) * k / 2.0
	var j := clampi(floori(jf), 0, k - 1)
	var f := jf - j
	# The strip's quad A-B-C-D (A, B on the s1 edge at the segment's start and end; D, C on the s0
	# edge) as `ribbon` splits it: triangles A-B-C and A-C-D, the diagonal A-C at bt + f = 1.
	var ha := c0[j + 1]
	var hb := c1[j + 1]
	var hc := c1[j]
	var hd := c0[j]
	if bt + f >= 1.0:
		return ha + bt * (hb - ha) + (1.0 - f) * (hc - hb)
	return hd + bt * (hc - hd) + f * (ha - hd)


## A span's lane paint alone, as `build` paints it (on a raised road, on its drawn deck): for the
## audits and tests that judge paint per road.
func paint_span(span: CityLayout.RoadSpan) -> void:
	if span.road.is_raised():
		_deck_prof = DeckMeshes.profile(span)
		_deck_hint = 0
		_deck_cross = []
		if layout != null:
			_deck_cross = DeckMeshes.cross_of(deck_cross, layout, span, _deck_prof, DeckMeshes.normals(_deck_prof.points), span.road.width / 2.0)
	add_stripes(span)
	_deck_prof = null
	_deck_cross = []


## Paint layer of one dash or piece: white most of the time, a greyer faded white for about a
## third, yellow lines stay yellow (G-311).
static func paint_layer(road: Road, line: Vector3, key: int) -> int:
	if line.z > 0.5:
		return CityAtlas.GROUND_PAINT_YELLOW
	return CityAtlas.GROUND_PAINT_FADED if CityHash.unit(RoadStyle.way(road) * 7 + key, 105) < 0.35 else CityAtlas.GROUND_PAINT


## Solid pieces are about this long; a few have worn away altogether.
const PIECE := 6.0
const WORN_AWAY := 0.12


## Dashes at fixed distances along the whole road, so chunks line up (`addStripes`).
func add_stripes(span: CityLayout.RoadSpan) -> void:
	var lines := lane_lines(span.road)
	if lines.is_empty():
		return
	var pts := span.road.points
	_others = PackedVector3Array()
	if layout != null and not span.road.is_raised():
		_others = other_carriageways(layout, span)
	var travelled := span.offset
	for i in range(span.start, span.end):
		var a := pts[i]
		var b := pts[i + 1]
		var length := a.distance_to(b)
		if length < 0.01:
			continue
		var u := (b - a) / length
		var road := span.road
		var local := road.offset_along
		for line in lines:
			var side := Vector2(-u.y, u.x) * line.x
			if line.y > 0.0:
				var next := maxf(DASH_PITCH, ceilf(travelled / DASH_PITCH) * DASH_PITCH)
				while next < travelled + length:
					if next >= END_CLEAR and next <= span.total - END_CLEAR:
						_paint(road, a + u * (next - travelled) + side, u, DASH, road.height_along(next - DASH / 2.0 - local), road.height_along(next + DASH / 2.0 - local), paint_layer(road, line, floori(next / DASH_PITCH)))
					next += DASH_PITCH
			else:
				var from := maxf(0.0, END_CLEAR - travelled)
				var to := minf(length, span.total - END_CLEAR - travelled)
				if to - from > 0.5:
					if road.is_raised():
						# Solid lines on a ramp follow it in pieces of one height step.
						var pieces := maxi(1, ceili((to - from) / road.height_step))
						for k in pieces:
							var f0 := from + (to - from) * k / pieces
							var f1 := from + (to - from) * (k + 1) / pieces
							_paint(road, a + u * ((f0 + f1) / 2.0) + side, u, f1 - f0, road.height_along(travelled + f0 - local), road.height_along(travelled + f1 - local), paint_layer(road, line, floori((travelled + f0) / PIECE)))
					else:
						# Pieces at fixed distances along the road: some faded, a few gone.
						var k0 := floori((travelled + from) / PIECE)
						var k1 := floori((travelled + to) / PIECE)
						for k in range(k0, k1 + 1):
							var f0 := maxf(from, k * PIECE - travelled)
							var f1 := minf(to, (k + 1) * PIECE - travelled)
							if f1 - f0 < 0.05:
								continue
							if CityHash.unit(RoadStyle.way(road) * 11 + k, 106 + int(line.x * 10.0)) < WORN_AWAY and line.z < 0.5:
								continue
							_paint(road, a + u * ((f0 + f1) / 2.0) + side, u, f1 - f0, 0.0, 0.0, paint_layer(road, line, k))
		travelled += length


## A flat polygon (park, water, beach) at height y.
func polygon(outline: PackedVector2Array, y: float, layer: int, uv_scale: float = 6.0) -> void:
	_layer(layer)
	var local := PackedVector2Array()
	for p in outline:
		local.append(p - origin)
	var faces := Geometry2D.triangulate_polygon(local)
	if faces.is_empty():
		return
	var base := mesh.vertex_count()
	for p in local:
		mesh.vertex(Vector3(p.x, y, p.y), Vector3.UP, _uv(p + origin, uv_scale))
	for t in range(0, faces.size(), 3):
		var p0 := local[faces[t]]
		var p1 := local[faces[t + 1]]
		var p2 := local[faces[t + 2]]
		if (p1.y - p0.y) * (p2.x - p0.x) - (p1.x - p0.x) * (p2.y - p0.y) > 0.0:
			mesh.triangle(base + faces[t], base + faces[t + 1], base + faces[t + 2])
		else:
			mesh.triangle(base + faces[t], base + faces[t + 2], base + faces[t + 1])


## Ground layer of an area kind (format 1 and 2), or -1 for land use drawn as bare earth
## (residential, industrial…, which the earth under every chunk already shows). Water areas are
## drawn by `WaterMeshes` (sunk below the banks) and return -1 here too (`is_water`).
static func area_layer(kind: StringName) -> int:
	match kind:
		&"park":
			return COVER_LAWN
		&"meadow", &"orchard":
			return COVER_MEADOW
		&"scrub":
			return COVER_SCRUB
		&"forest":
			return COVER_FOREST
		&"wetland", &"mangrove":
			return COVER_WETLAND
		&"farmland":
			return COVER_FARMLAND
		&"sport":
			return COVER_SPORT
		&"cemetery":
			return COVER_CEMETERY
		&"bare", &"saltpan":
			return COVER_BARE
		&"beach":
			return CityAtlas.GROUND_SAND
		&"apron", &"helipad":
			return CityAtlas.GROUND_PAVING
	return -1


## Areas drawn as open water by `WaterMeshes`.
static func is_water(kind: StringName) -> bool:
	return kind == &"water" or kind == &"reservoir"


## Covers that get a kerbed edge (parks and grounds in town).
static func kerbed(kind: StringName) -> bool:
	return kind == &"park" or kind == &"sport" or kind == &"cemetery"


## The part of the sea inside a chunk square, as ground water just above the earth (the whole
## sea outline did not triangulate for the regional world; the clipped pieces do).
func sea(outline: PackedVector2Array, square: Rect2) -> void:
	var box := PackedVector2Array([square.position, Vector2(square.end.x, square.position.y), square.end, Vector2(square.position.x, square.end.y)])
	for piece in Geometry2D.intersect_polygons(outline, box):
		polygon(piece, Y_SEA, CityAtlas.GROUND_WATER)


## The bare earth under a whole chunk square.
func earth(square: Rect2) -> void:
	_layer(CityAtlas.GROUND_EARTH)
	var corners := [square.position, Vector2(square.end.x, square.position.y), square.end, Vector2(square.position.x, square.end.y)]
	var ids: Array[int] = []
	for c: Vector2 in corners:
		var p := c - origin
		ids.append(mesh.vertex(Vector3(p.x, Y_EARTH, p.y), Vector3.UP, _uv(c, 8.0)))
	mesh.quad(ids[0], ids[3], ids[2], ids[1])


## A road on a deck, ramp or embankment (G-151): the surface follows the road's heights; the
## verge of a main road is drawn only on the parts that touch the ground, in the same layer and
## width as a ground road's verge (laterite with road detail, else paving): drawn in paving at the
## laterite verge's own height it shared a plane with the streets' verges next to it, 4,661 m2 round
## Anna Salai alone (`tests/tools/lane_audit.gd`, G-912).
func _raised(span: CityLayout.RoadSpan, plan: RoadDetail.Plan = null) -> void:
	var road := span.road
	var prof := DeckMeshes.profile(span)
	if road.kind == &"footway":
		ribbon(prof.points, road.width, Y_FOOTWAY, 3.0, CityAtlas.GROUND_PAVING, prof.heights)
		return
	if road.is_main():
		var verge_width := road.width + 5.0
		var verge_layer := CityAtlas.GROUND_PAVING
		var verge_scale := 3.0
		if plan != null:
			var style := RoadStyle.of(road)
			var verge := RoadStyle.rural(road).verge if (plan.rural and style.klass == RoadStyle.ARTERIAL) else style.verge
			verge_width = road.width + 2.0 * verge
			verge_layer = CityAtlas.GROUND_LATERITE
			verge_scale = 4.0
		var run := PackedVector2Array()
		for i in prof.points.size():
			if prof.heights[i] < 0.05:
				run.append(prof.points[i])
				continue
			if run.size() >= 2:
				ribbon(run, verge_width, Y_VERGE, verge_scale, verge_layer)
			run = PackedVector2Array()
		if run.size() >= 2:
			ribbon(run, verge_width, Y_VERGE, verge_scale, verge_layer)
	var cross: Array = []
	if layout != null:
		cross = DeckMeshes.cross_of(deck_cross, layout, span, prof, DeckMeshes.normals(prof.points), road.width / 2.0)
	ribbon(prof.points, road.width, Y_ROAD, 9.0, CityAtlas.GROUND_ASPHALT, prof.heights, cross)
	_deck_prof = prof
	_deck_hint = 0
	_deck_cross = cross
	add_stripes(span)
	_deck_prof = null
	_deck_cross = []


## Footpath height: a little under the kerb, so the kerb stone shows as a lip (G-311).
const FOOT_H := 0.12
## Side of one footpath slab picture, metres (the baked tile holds 4 x 4 slabs).
const SLAB_TILE := 2.4


## Overlapping runs of one call stand this far apart in height (metres): their tops were one plane
## with each run's own texture coordinates, so where two met or crossed (footpaths round a corner,
## 207 m² of slab round the game's start) the depth test showed one or the other per pixel and frame
## (owner's bug list 6 Dec 2026, item 4, `test_ground_flicker.gd`). 2 mm is far above the 24-bit
## depth step at street distances (a grazing view turns it into ~8 cm along the ray at 100 m).
const RUN_LIFT := 0.002
const RUN_LIFTS := 4


## A height step (0, RUN_LIFT, 2 RUN_LIFT …) per run, the lowest one not taken by an earlier run whose
## box overlaps it, so no two overlapping runs share a plane (up to RUN_LIFTS runs at one spot).
static func run_lifts(runs: Array[StreetFurniture.KerbRun]) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var boxes: Array[Rect2] = []
	for run in runs:
		var box := Rect2(run.inner[0], Vector2.ZERO) if not run.inner.is_empty() else Rect2()
		for p in run.inner:
			box = box.expand(p)
		for p in run.outer:
			box = box.expand(p)
		var taken: Array[int] = []
		for j in boxes.size():
			if boxes[j].grow(0.01).intersects(box):
				taken.append(roundi(out[j] / RUN_LIFT))
		var step := 0
		while taken.has(step) and step < RUN_LIFTS - 1:
			step += 1
		out.append(float(step) * RUN_LIFT)
		boxes.append(box)
	return out


## Kerbs: a low edge along the carriageway, painted in 1 m bands (yellow-black or black-white, per
## run). With `top_layer` >= 0 the top face takes that layer instead and repeats every `top_tile`
## metres both ways (footpath slabs, median soil); the sides stay in `layer`.
func kerbs(runs: Array[StreetFurniture.KerbRun], layer: int = CityAtlas.GROUND_KERB, h0: float = StreetFurniture.KERB_HEIGHT, top_layer: int = -1, top_tile: float = 2.0) -> void:
	var lifts := run_lifts(runs)
	for ri in runs.size():
		var run := runs[ri]
		var h_run := h0 + lifts[ri]
		_layer(run.paint if run.paint >= 0 else layer)
		var side_layer := _layer_index
		var n := run.inner.size()
		var run_base := floorf(run.along[0] / 2.0)
		for i in n - 1:
			# A textured top's neighbouring pieces overlap on the inside of a bend, each with its own
			# texture coordinates: every other piece stands half a step higher (odd millimetres, so
			# never another run's height; the slabs stay under the park kerb, FOOT_H + 7 mm < PARK_KERB).
			var h := h_run + (float(i % 2) * RUN_LIFT * 0.5 if top_layer >= 0 else 0.0)
			var a0 := run.inner[i] - origin
			var a1 := run.inner[i + 1] - origin
			var b0 := run.outer[i] - origin
			var b1 := run.outer[i + 1] - origin
			tops.append(PackedVector2Array([run.inner[i], run.inner[i + 1], run.outer[i + 1], run.outer[i]]))
			top_ys.append(h)
			var u0 := run.along[i] / 2.0
			var u1 := run.along[i + 1] / 2.0
			var f := (a0 - b0).normalized()
			var verts: Array[Vector3] = [
				Vector3(a0.x, h, a0.y), Vector3(a1.x, h, a1.y), Vector3(b1.x, h, b1.y), Vector3(b0.x, h, b0.y),
				Vector3(a0.x, 0.0, a0.y), Vector3(a1.x, 0.0, a1.y), Vector3(b1.x, 0.0, b1.y), Vector3(b0.x, 0.0, b0.y)]
			var us := [u0 - run_base, u1 - run_base, u1 - run_base, u0 - run_base, u0 - run_base, u1 - run_base, u1 - run_base, u0 - run_base]
			var d := a1 - a0
			if top_layer >= 0:
				var wa := a0.distance_to(b0) / top_tile
				var wb := a1.distance_to(b1) / top_tile
				var t0 := fmod(run.along[i], 240.0) / top_tile
				var t1 := t0 + (run.along[i + 1] - run.along[i]) / top_tile
				_layer(top_layer)
				_kerb_face(verts, [t0, t1, t1, t0, 0, 0, 0, 0], [0, 1, 2, 3], Vector3.UP, [0.0, 0.0, wb, wa])
				_layer(side_layer)
			else:
				_kerb_face(verts, us, [0, 1, 2, 3], Vector3.UP)
			_kerb_face(verts, us, [4, 5, 1, 0], Vector3(f.x, 0.0, f.y))
			_kerb_face(verts, us, [7, 6, 2, 3], Vector3(-f.x, 0.0, -f.y))
			if i == 0:
				_kerb_face(verts, us, [4, 0, 3, 7], Vector3(-d.x, 0.0, -d.y).normalized())
			if i == n - 2:
				_kerb_face(verts, us, [5, 1, 2, 6], Vector3(d.x, 0.0, d.y).normalized())


func _kerb_face(verts: Array[Vector3], us: Array, k: Array, normal: Vector3, vs: Array = []) -> void:
	var ids: Array[int] = []
	for q in k.size():
		var j: int = k[q]
		var v := float(vs[q]) if not vs.is_empty() else 0.5
		ids.append(mesh.vertex(verts[j], normal, Vector2(float(us[j]) + _layer_index * LAYER_U, v)))
	var p := verts[k[0]]
	if (verts[k[1]] - p).cross(verts[k[3]] - p).dot(normal) >= 0.0:
		mesh.quad(ids[0], ids[1], ids[2], ids[3])
	else:
		mesh.quad(ids[0], ids[3], ids[2], ids[1])


## Paved forecourts (`RoadDetail.forecourts_for`): flat paving at `Y_FORECOURT` from a footpath's
## back edge to the building front, textured in world space like the footways. Their top faces join
## `tops` so people stand on them.
func forecourts(runs: Array[StreetFurniture.KerbRun]) -> void:
	_layer(CityAtlas.GROUND_PAVING)
	for run in runs:
		for i in run.inner.size() - 1:
			var quad := PackedVector2Array([run.inner[i], run.inner[i + 1], run.outer[i + 1], run.outer[i]])
			tops.append(quad)
			top_ys.append(Y_FORECOURT)
			var ids: Array[int] = []
			for w in quad:
				var l := w - origin
				ids.append(mesh.vertex(Vector3(l.x, Y_FORECOURT, l.y), Vector3.UP, _uv(w, 3.0)))
			var p0 := mesh.positions[ids[0]]
			if (mesh.positions[ids[1]] - p0).cross(mesh.positions[ids[2]] - p0).y >= 0.0:
				mesh.quad(ids[0], ids[1], ids[2], ids[3])
			else:
				mesh.quad(ids[0], ids[3], ids[2], ids[1])


## Flat strips (open drains) just above the earth, in one layer.
func flat_runs(runs: Array[StreetFurniture.KerbRun], layer: int, y: float) -> void:
	for run in runs:
		_layer(run.paint if run.paint >= 0 else layer)
		for i in run.inner.size() - 1:
			var a0 := run.inner[i] - origin
			var a1 := run.inner[i + 1] - origin
			var b0 := run.outer[i] - origin
			var b1 := run.outer[i + 1] - origin
			if y > Y_ROAD:
				# Ruts and soil lips stand a little proud of the road; drains lie below it.
				tops.append(PackedVector2Array([run.inner[i], run.inner[i + 1], run.outer[i + 1], run.outer[i]]))
				top_ys.append(y)
			var ids := [
				mesh.vertex(Vector3(a0.x, y, a0.y), Vector3.UP, Vector2(_layer_index * LAYER_U + 0.5, 0.5)),
				mesh.vertex(Vector3(a1.x, y, a1.y), Vector3.UP, Vector2(_layer_index * LAYER_U + 0.5, 0.5)),
				mesh.vertex(Vector3(b1.x, y, b1.y), Vector3.UP, Vector2(_layer_index * LAYER_U + 0.5, 0.5)),
				mesh.vertex(Vector3(b0.x, y, b0.y), Vector3.UP, Vector2(_layer_index * LAYER_U + 0.5, 0.5))]
			var p0 := mesh.positions[ids[0]]
			if (mesh.positions[ids[1]] - p0).cross(mesh.positions[ids[2]] - p0).y >= 0.0:
				mesh.quad(ids[0], ids[1], ids[2], ids[3])
			else:
				mesh.quad(ids[0], ids[3], ids[2], ids[1])


## A manhole cover, repair patch or pothole lying on the road (G-311).
func decal(d: RoadDetail.Mark) -> void:
	_layer(d.layer)
	var c := d.position - origin
	var across := Vector2(-d.dir.y, d.dir.x)
	var uv := Vector2(_layer_index * LAYER_U + 0.5, 0.5)
	var y := Y_DECAL + decal_lift(d.layer)
	if d.kind == &"patch" or d.kind == &"stripped":
		var a := d.dir * (d.length / 2.0)
		var s := across * (d.width / 2.0)
		var ids := [mesh.vertex(Vector3(c.x - a.x - s.x, y, c.y - a.y - s.y), Vector3.UP, uv), mesh.vertex(Vector3(c.x + a.x - s.x, y, c.y + a.y - s.y), Vector3.UP, uv), mesh.vertex(Vector3(c.x + a.x + s.x, y, c.y + a.y + s.y), Vector3.UP, uv), mesh.vertex(Vector3(c.x - a.x + s.x, y, c.y - a.y + s.y), Vector3.UP, uv)]
		var p0 := mesh.positions[ids[0]]
		if (mesh.positions[ids[1]] - p0).cross(mesh.positions[ids[2]] - p0).y >= 0.0:
			mesh.quad(ids[0], ids[1], ids[2], ids[3])
		else:
			mesh.quad(ids[0], ids[3], ids[2], ids[1])
		decals += 1
		return
	# Manholes are octagons, potholes lopsided hexagons, both fans round the middle.
	var sides := 8 if d.kind == &"manhole" else (10 if d.kind == &"puddle" else 6)
	var centre := mesh.vertex(Vector3(c.x, y, c.y), Vector3.UP, uv)
	var rim: Array[int] = []
	for k in sides:
		var angle := TAU * k / sides
		var wobble := 1.0 if d.kind == &"manhole" else (0.85 + 0.25 * fposmod(sin(float(k) * 12.9898 + d.position.x), 1.0) if d.kind == &"puddle" else 0.7 + 0.5 * fposmod(sin(float(k) * 12.9898 + d.position.x), 1.0))
		var q := d.dir * cos(angle) * (d.length / 2.0) * wobble + across * sin(angle) * (d.width / 2.0) * wobble
		rim.append(mesh.vertex(Vector3(c.x + q.x, y, c.y + q.y), Vector3.UP, uv))
	for k in sides:
		mesh.triangle(centre, rim[k], rim[(k + 1) % sides])
	decals += 1


## Height of a carriageway. Roads cross and run over each other in the data, so the height says
## which one shows: first by class (primary and trunk over other main roads over minor ones), then
## by surface (fresh tar over worn over concrete over mud). Equal class and surface may share a
## height: their textures are placed by world position, so they look the same.
static func road_y(kind: StringName, main: bool, surface: int) -> float:
	var klass := 2 if kind == &"primary" or kind == &"trunk" else (1 if main else 0)
	var top := 0
	match surface:
		CityAtlas.GROUND_CONCRETE:
			top = 1
		CityAtlas.GROUND_ASPHALT_WORN:
			top = 2
		CityAtlas.GROUND_ASPHALT:
			top = 3
	return Y_ROAD + (klass * 4 + top) * ROAD_STEP


## Marks of different textures can overlap too: broad ones lie lowest.
static func decal_lift(layer: int) -> float:
	match layer:
		CityAtlas.GROUND_STRIPPED:
			return -0.0012
		CityAtlas.GROUND_PUDDLE:
			return 0.0006
		CityAtlas.GROUND_DARK:
			return 0.0012
		CityAtlas.GROUND_BRICK:
			return 0.0018
	return 0.0


## Everything flat in one chunk (`buildGround`), roads first-come in the span order. `water` are
## the chunk's water polygons (`WaterMeshes.polygons`): the earth and the covers are cut round
## them, so the sunk water shows through.
func build(spans: Array, areas: Array[WorldArea], square: Rect2, kerb_runs: Array[StreetFurniture.KerbRun], water: Array[PackedVector2Array] = [], medians: Array[StreetFurniture.KerbRun] = [], plan: RoadDetail.Plan = null) -> void:
	if water.is_empty():
		earth(square)
	else:
		for piece in subtract([_square(square)], water):
			polygon(piece, Y_EARTH, CityAtlas.GROUND_EARTH, 8.0)
	var edges: Array[StreetFurniture.KerbRun] = []
	for area in areas:
		var layer := area_layer(area.kind)
		if layer < 0:
			continue
		var pieces: Array[PackedVector2Array] = [area.outline]
		if not water.is_empty():
			pieces = subtract(pieces, water)
		for piece in pieces:
			polygon(piece, Y_PARK, layer)
			tops.append(piece)
			top_ys.append(Y_PARK)
		if kerbed(area.kind):
			edges.append_array(edge_runs(area.outline, square))
	for span: CityLayout.RoadSpan in spans:
		var road := span.road
		var pts := road.points.slice(span.start, span.end + 1)
		if road.is_raised():
			_raised(span, plan)
			continue
		if road.kind == &"footway":
			ribbon(pts, road.width, Y_FOOTWAY, 3.0, CityAtlas.GROUND_PAVING)
			continue
		var style := RoadStyle.of(road)
		if plan != null:
			# Dust (laterite) beside every street, wider where a footpath will cover most of it.
			var verge := RoadStyle.rural(road).verge if (plan.rural and style.klass == RoadStyle.ARTERIAL) else style.verge
			ribbon(pts, road.width + 2.0 * verge, Y_VERGE, 4.0, CityAtlas.GROUND_LATERITE)
		elif road.is_main():
			ribbon(pts, road.width + 5.0, Y_VERGE, 3.0, CityAtlas.GROUND_PAVING)
		var surface := RoadStyle.surface(road, plan.rural) if plan != null else CityAtlas.GROUND_ASPHALT
		ribbon(pts, road.width, road_y(road.kind, road.is_main(), surface), 6.0 if surface == CityAtlas.GROUND_CONCRETE else 9.0, surface)
		add_stripes(span)
	kerbs(kerb_runs)
	kerbs(edges, CityAtlas.GROUND_PAVING, PARK_KERB)
	if plan != null:
		kerbs(plan.blocks, CityAtlas.GROUND_KERB_BW, 0.22)
		kerbs(plan.footpaths, CityAtlas.GROUND_SLAB, FOOT_H, CityAtlas.GROUND_SLAB, SLAB_TILE)
		forecourts(plan.forecourts)
		flat_runs(plan.drains, CityAtlas.GROUND_DARK, Y_ROAD - 0.012)
		flat_runs(plan.lips, CityAtlas.GROUND_MUD, Y_LIP)
		# Tar tracks (a damaged road) and mud ruts (an unpaved one) cross at junctions.
		var tar: Array[StreetFurniture.KerbRun] = []
		var mud: Array[StreetFurniture.KerbRun] = []
		for run in plan.ruts:
			if run.paint == CityAtlas.GROUND_ASPHALT:
				tar.append(run)
			else:
				mud.append(run)
		flat_runs(mud, CityAtlas.GROUND_RUT, Y_RUT)
		flat_runs(tar, CityAtlas.GROUND_ASPHALT, Y_RUT + 0.001)
		for d in plan.decals:
			decal(d)
		for c in plan.crossings:
			crossing(c)
		kerbs(medians, CityAtlas.GROUND_KERB_BW, MEDIAN_HEIGHT, CityAtlas.GROUND_LATERITE, 3.0)
	else:
		kerbs(medians, CityAtlas.GROUND_KERB, MEDIAN_HEIGHT)


static func _square(square: Rect2) -> PackedVector2Array:
	return PackedVector2Array([square.position, Vector2(square.end.x, square.position.y), square.end, Vector2(square.position.x, square.end.y)])


## `pieces` minus every polygon of `holes`, as simple polygons (no holes): where a hole would fall
## inside a piece, the piece is first cut in two through the hole (G-152).
static func subtract(pieces: Array[PackedVector2Array], holes: Array[PackedVector2Array]) -> Array[PackedVector2Array]:
	var out := pieces
	for hole in holes:
		var next: Array[PackedVector2Array] = []
		for piece in out:
			next.append_array(_minus(piece, hole, 0))
		out = next
	return out


static func _minus(piece: PackedVector2Array, hole: PackedVector2Array, depth: int) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	var res := Geometry2D.clip_polygons(piece, hole)
	var outer_cw := Geometry2D.is_polygon_clockwise(piece)
	var has_hole := false
	for r in res:
		if r.size() >= 3 and Geometry2D.is_polygon_clockwise(r) != outer_cw:
			has_hole = true
	if not has_hole:
		for r in res:
			if r.size() >= 3:
				out.append(r)
		return out
	if depth >= 6:
		# Give up cutting: keep the outer outlines (the hole is drawn over, not cut).
		for r in res:
			if r.size() >= 3 and Geometry2D.is_polygon_clockwise(r) == outer_cw:
				out.append(r)
		return out
	var c := Vector2.ZERO
	for p in hole:
		c += p
	c /= hole.size()
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for p in piece:
		lo = lo.min(p)
		hi = hi.max(p)
	lo -= Vector2(1, 1)
	hi += Vector2(1, 1)
	for half: PackedVector2Array in [
			PackedVector2Array([lo, Vector2(c.x, lo.y), Vector2(c.x, hi.y), Vector2(lo.x, hi.y)]),
			PackedVector2Array([Vector2(c.x, lo.y), Vector2(hi.x, lo.y), hi, Vector2(c.x, hi.y)])]:
		for part in Geometry2D.intersect_polygons(piece, half):
			if part.size() >= 3 and Geometry2D.is_polygon_clockwise(part) == outer_cw:
				out.append_array(_minus(part, hole, depth + 1))
	return out


## True when both ends of an edge lie on the same side of the chunk square (a clip edge).
static func on_square_edge(a: Vector2, b: Vector2, square: Rect2) -> bool:
	const E := 0.05
	for v: float in [square.position.x, square.end.x]:
		if absf(a.x - v) < E and absf(b.x - v) < E:
			return true
	for v: float in [square.position.y, square.end.y]:
		if absf(a.y - v) < E and absf(b.y - v) < E:
			return true
	return false


## Kerb runs along a polygon's real edges (not the chunk square's clip edges), inside it.
static func edge_runs(outline: PackedVector2Array, square: Rect2) -> Array[StreetFurniture.KerbRun]:
	var out: Array[StreetFurniture.KerbRun] = []
	var n := outline.size()
	if n < 3:
		return out
	var inward := -1.0 if Geometry2D.is_polygon_clockwise(outline) else 1.0
	var run: StreetFurniture.KerbRun = null
	var along := 0.0
	for i in n:
		var a := outline[i]
		var b := outline[(i + 1) % n]
		if on_square_edge(a, b, square) or a.distance_to(b) < 0.3:
			run = null
			continue
		var d := (b - a).normalized()
		var nrm := Vector2(-d.y, d.x) * inward * StreetFurniture.KERB_WIDTH
		if run == null:
			run = StreetFurniture.KerbRun.new()
			out.append(run)
			run.inner.append(a)
			run.outer.append(a + nrm)
			run.along.append(along)
		along += a.distance_to(b)
		run.inner.append(b)
		run.outer.append(b + nrm)
		run.along.append(along)
	return out


## A zebra crossing across the carriageway at a spot (bars along the travel direction).
func zebra(sp: WorldSpot, h: float) -> void:
	var dir := sp.direction()
	var across := Vector2(-dir.y, dir.x)
	var usable := sp.width - 0.8
	var bars := maxi(2, floori(usable / ZEBRA_PITCH))
	var first := -(bars - 1) * ZEBRA_PITCH / 2.0
	for k in bars:
		_stripe(sp.position + across * (first + k * ZEBRA_PITCH), dir, ZEBRA_LENGTH, h, h, ZEBRA_BAR)
	zebras += 1


## A zebra crossing and, on the approach side, a stop line before it (G-312). The bars lie along
## the road; the stop line spans the lane of the traffic that stops here (all of a one-way road).
func crossing(c: RoadDetail.Crossing) -> void:
	var sp := WorldSpot.new()
	sp.kind = &"zebra"
	sp.position = c.position
	sp.yaw = atan2(c.dir.x, c.dir.y)
	sp.width = c.width
	zebra(sp, 0.0)
	var across := Vector2(-c.dir.y, c.dir.x)
	var left := Vector2(c.travel.y, -c.travel.x)
	var line_at := c.position - c.travel * (ZEBRA_LENGTH / 2.0 + 0.9)
	var span_len := c.width - 0.7 if c.oneway else c.width / 2.0 - 0.45
	var shift := 0.0 if c.oneway else c.width / 4.0 + 0.05
	_stripe(line_at + left * shift, across, span_len, 0.0, 0.0, 0.4, CityAtlas.GROUND_PAINT)
	stop_lines += 1


## A speed breaker's surface, painted in the kerb's yellow and black bands across the road; returns
## its collider triangles (chunk-local; the top surface only, flush with the road at its edges).
func bump(b: RoadBumps.Bump, h: float) -> PackedVector3Array:
	_layer(CityAtlas.GROUND_KERB)
	var dir := b.direction
	var across := Vector2(-dir.y, dir.x)
	var rows := 9
	var cols := maxi(2, ceili(b.width / 1.0))
	var c := b.position - origin
	var ids: Array[PackedInt32Array] = []
	var pos: Array[PackedVector3Array] = []
	for r in rows:
		var u := -1.0 + 2.0 * r / (rows - 1)
		var along := u * b.length / 2.0
		var y := h + Y_BUMP + b.height * RoadBumps.Bump.profile(u, b.kind)
		var row := PackedInt32Array()
		var prow := PackedVector3Array()
		for k in cols + 1:
			var w := -b.width / 2.0 + b.width * k / cols
			var q := c + dir * along + across * w
			var v := Vector3(q.x, y, q.y)
			# Bands 1 m wide across the road (the kerb tile's u), and a light dip line at the crest.
			row.append(mesh.vertex(v, Vector3.UP, Vector2((w + b.width / 2.0) / 2.0 + _layer_index * LAYER_U, 0.5)))
			prow.append(Vector3(v.x, v.y - Y_BUMP, v.z))
		ids.append(row)
		pos.append(prow)
	var faces := PackedVector3Array()
	for r in rows - 1:
		for k in cols:
			var a := ids[r][k]
			var b2 := ids[r][k + 1]
			var c2 := ids[r + 1][k + 1]
			var d := ids[r + 1][k]
			var p0 := mesh.positions[a]
			if (mesh.positions[b2] - p0).cross(mesh.positions[c2] - p0).y >= 0.0:
				mesh.quad(a, b2, c2, d)
			else:
				mesh.quad(a, d, c2, b2)
			faces.append_array([pos[r][k], pos[r][k + 1], pos[r + 1][k + 1], pos[r][k], pos[r + 1][k + 1], pos[r + 1][k]])
	bumps += 1
	return faces
