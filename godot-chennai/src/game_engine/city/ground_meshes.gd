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
## The joint and end rules (G-1901: wedge fills, short ends carried on, dead-end aprons, roundabout
## islands) and the paint rules (G-1902: lines on across joins, kept off zebras and stop lines). Off
## only in tools that measure the ground as it was before them (`road_audit.gd --rules=off`).
static var joint_rules := true
static var paint_rules := true
## Joint fills, end pieces and islands drawn (tests, audits).
var joint_fills := 0
var end_pieces := 0
var islands := 0
## Height of a roundabout island's lawn: over the verges and footways, under every carriageway.
const Y_ISLAND := 0.047
const ISLAND_KERB := 0.18
## Lane paint keeps this clear of a zebra (along the road) and stops this far before it on the
## approach, where the stop line is (G-1902).
const ZEBRA_CLEAR := 0.4
const STOP_ZONE := 2.3
## Zebra footprints the paint keeps off, as for `_others` (x, z, reach) pairs (G-1902).
var _zones := PackedVector3Array()
## A raised road whose surface is lower than this where paint would cross it (the foot of a ramp)
## is a carriageway the paint keeps off, like a ground road (G-1906); higher, it passes overhead.
const RAMP_LOW := 0.5
## Side streets' mouths the edge lines are broken across (G-1906): per mouth the street's node,
## its unit direction away from the main road with the length in z, and its half width + flare in z.
var _mouths := PackedVector3Array()
## The piece being painted is an edge line (broken at side streets' mouths, G-1906).
var _edge_line := false
## A side street's mouth: the edge line stays off it for its half width plus this, metres.
const MOUTH_FLARE := 1.0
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
			# Where it meets another carriageway, strips across that follow it (G-741); trimmed back
			# off a lower road's lanes like the deck's collider (`DeckMeshes.trim_at`).
			var c0: PackedFloat32Array = (cross[i] as Array)[0]
			var c1: PackedFloat32Array = (cross[i + 1] as Array)[0]
			var t0 := DeckMeshes.trims(cross[i] as Array)
			var t1 := DeckMeshes.trims(cross[i + 1] as Array)
			var k := maxi(c0.size(), c1.size()) - 1
			if k > 1 or t0 != Vector2.ZERO or t1 != Vector2.ZERO:
				c0 = DeckMeshes.widen(c0, k)
				c1 = DeckMeshes.widen(c1, k)
				var l := -o / half
				for j in k:
					var s0 := 1.0 - 2.0 * j / k
					var s1 := 1.0 - 2.0 * (j + 1) / k
					mesh.quad(_v(a + l * DeckMeshes.across(s1, half, t0.x, t0.y), y + c0[j + 1], uv_scale), _v(b + l * DeckMeshes.across(s1, half, t1.x, t1.y), y + c1[j + 1], uv_scale), _v(b + l * DeckMeshes.across(s0, half, t1.x, t1.y), y + c1[j], uv_scale), _v(a + l * DeckMeshes.across(s0, half, t0.x, t0.y), y + c0[j], uv_scale))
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
		var p := points[k] - origin
		var yk := (y - DISC_DROP) + (heights[k] if raised else 0.0)
		# No joint over a trimmed edge (it would reach out over the lower road again).
		if cross.size() == points.size() and DeckMeshes.trims(cross[k] as Array) != Vector2.ZERO:
			continue
		if joint_rules:
			# G-1901: exactly the wedge the square cuts leave on the outside of the bend. The old disc
			# skipped bends under 3.6 degrees (a 2.4 m² hole on a 17 m road) and, inscribed, missed
			# the wedge's outer corners.
			var turn := d0.angle_to(d1)
			if half * half * absf(turn) * 0.5 < 0.01:
				continue
			var n0 := Vector2(-d0.y, d0.x) * (1.0 if turn < 0.0 else -1.0)
			var steps := maxi(1, ceili(absf(turn) * RoadJoints.ARC_STEPS))
			var c := _v(p, yk, uv_scale)
			var prev := _v(p + n0 * half, yk, uv_scale)
			for s in range(1, steps + 1):
				var cur := _v(p + n0.rotated(turn * s / steps) * half, yk, uv_scale)
				var p0 := mesh.positions[c]
				if (mesh.positions[prev] - p0).cross(mesh.positions[cur] - p0).y >= 0.0:
					mesh.triangle(c, prev, cur)
				else:
					mesh.triangle(c, cur, prev)
				prev = cur
			continue
		if d0.dot(d1) >= 0.998:
			continue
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
	# A ramp's paint near its foot keeps off the ground carriageways it lands among (G-1906).
	if layout != null and (not road.is_raised() or (paint_rules and minf(h0, h1) < RAMP_LOW)):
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
		var da := _deck_h(a, half)
		var db := _deck_h(b, half)
		# Off a deck trimmed back from a lower road's lanes (`DeckMeshes.trim_at`): no paint there.
		if is_nan(da) or is_nan(db):
			return
		_deck_stripe(a, b, dir, da, db, half, layer, 0)
		return
	_stripe((a + b) / 2.0, dir, (t1 - t0) * along, ha, hb, PAINT_WIDTH, layer)


## Paint a-b on the drawn deck: halved where the deck bends under it by more than DECK_BEND (a
## crest, a sag, a strip edge across it), down to pieces of DECK_PIECE.
func _deck_stripe(a: Vector2, b: Vector2, dir: Vector2, ha: float, hb: float, half: float, layer: int, depth: int) -> void:
	var length := a.distance_to(b)
	if length > DECK_PIECE and depth < 4:
		var m := (a + b) / 2.0
		var hm := _deck_h(m, half)
		if is_nan(hm):
			return
		if absf(hm - (ha + hb) / 2.0) > DECK_BEND:
			_deck_stripe(a, m, dir, ha, hm, half, layer, depth + 1)
			_deck_stripe(m, b, dir, hm, hb, half, layer, depth + 1)
			return
	_stripe((a + b) / 2.0, dir, length, ha, hb, PAINT_WIDTH, layer)


## The span being painted: the segments of the other carriageways its paint keeps off
## (`other_carriageways`), as triples: (x, z) of their ends with the reach in the third value, then
## the surface heights at the two ends (x, y; negative for a ground road).
var _others := PackedVector3Array()


## Whether p is free of every carriageway of `_others`.
func _free(p: Vector2) -> bool:
	for k in range(0, _others.size(), 3):
		var a := _others[k]
		var b := _others[k + 1]
		var r := a.z
		if p.x < minf(a.x, b.x) - r or p.x > maxf(a.x, b.x) + r or p.y < minf(a.y, b.y) - r or p.y > maxf(a.y, b.y) + r:
			continue
		var a2 := Vector2(a.x, a.y)
		var b2 := Vector2(b.x, b.y)
		var q := Geometry2D.get_closest_point_to_segment(p, a2, b2)
		if q.distance_squared_to(p) < r * r:
			var h := _others[k + 2]
			if h.x < 0.0:
				return false
			# A raised road blocks only where it is down at the ground (a ramp's foot), G-1906.
			var len2 := a2.distance_squared_to(b2)
			var t := 0.0 if len2 < 1e-6 else clampf((q - a2).dot(b2 - a2) / len2, 0.0, 1.0)
			if lerpf(h.x, h.y, t) < RAMP_LOW:
				return false
	if _edge_line:
		for k in range(0, _mouths.size(), 3):
			var o := _mouths[k]
			var d := _mouths[k + 1]
			var rel := p - Vector2(o.x, o.y)
			var along := rel.dot(Vector2(d.x, d.y))
			if along > 0.0 and along < d.z and absf(rel.cross(Vector2(d.x, d.y))) < _mouths[k + 2].z:
				return false
	for k in range(0, _zones.size(), 2):
		var a := _zones[k]
		var b := _zones[k + 1]
		var r := a.z
		if p.x < minf(a.x, b.x) - r or p.x > maxf(a.x, b.x) + r or p.y < minf(a.y, b.y) - r or p.y > maxf(a.y, b.y) + r:
			continue
		if Geometry2D.get_closest_point_to_segment(p, Vector2(a.x, a.y), Vector2(b.x, b.y)).distance_squared_to(p) < r * r:
			return false
	return true


## The zebras near `rect` the lane paint keeps off (G-1902): each as a segment along its road from
## the stop line's zone before it to its far edge (both ways for a mapped zebra, whose traffic comes
## from both sides), reaching across the carriageway.
func set_zebra_zones(rect: Rect2, crossings: Array[RoadDetail.Crossing]) -> void:
	_zones = PackedVector3Array()
	if not paint_rules or layout == null:
		return
	for c in crossings:
		var back := c.position - c.travel * (ZEBRA_LENGTH / 2.0 + STOP_ZONE)
		var front := c.position + c.travel * (ZEBRA_LENGTH / 2.0 + ZEBRA_CLEAR)
		_zones.append(Vector3(back.x, back.y, c.width / 2.0 + 0.5))
		_zones.append(Vector3(front.x, front.y, c.width / 2.0 + 0.5))
	var c0 := layout.cell_at(rect.position)
	var c1 := layout.cell_at(rect.end)
	for cx in range(c0.x, c1.x + 1):
		for cz in range(c0.y, c1.y + 1):
			for sp: WorldSpot in layout.spots_in(Vector2i(cx, cz)):
				if not sp.is_zebra() or not rect.has_point(sp.position):
					continue
				var d := sp.direction() * (ZEBRA_LENGTH / 2.0 + ZEBRA_CLEAR)
				_zones.append(Vector3(sp.position.x - d.x, sp.position.y - d.y, sp.width / 2.0 + 0.5))
				_zones.append(Vector3(sp.position.x + d.x, sp.position.y + d.y, sp.width / 2.0 + 0.5))


## The segments of the carriageways a span's lane paint keeps off (another ground-level main road, or one 6 m wide or more; a lane or a narrow street meeting
## a main road leaves its lines whole, as on Chennai's roads) near the
## span: triples per segment, Vector3(x, z, reach) of each end (reach = half the width less
## PAINT_CLEAR) and Vector3(h0, h1, 0) the surface heights at the ends, negative on the ground. A raised
## road counts only where it comes down near the ground (a ramp's foot, G-1906; with the paint rules
## off, never, as before).
static func other_carriageways(lay: CityLayout, span: CityLayout.RoadSpan, going_on: Array[Road] = []) -> PackedVector3Array:
	var road := span.road
	var box := Rect2(road.points[span.start], Vector2.ZERO)
	for i in range(span.start, span.end + 1):
		box = box.expand(road.points[i])
	var out := PackedVector3Array()
	for code in lay.segments_in(box.grow(CityLayout.MAX_HALF_WIDTH + 1.0)):
		var other := lay.roads[code >> 16]
		if other.id == road.id or other.kind == &"footway" or other.tunnel or going_on.has(other):
			continue
		if not other.is_main() and other.width < 6.0:
			continue
		var reach := other.width / 2.0 - PAINT_CLEAR
		if reach <= 0.0:
			continue
		var i := code & 0xffff
		var hs := Vector3(-1.0, -1.0, 0.0)
		if other.is_raised():
			if not paint_rules:
				continue
			hs = Vector3(other.height_at(i, 0.0), other.height_at(i, 1.0), 0.0)
			if minf(hs.x, hs.y) >= RAMP_LOW:
				continue
		var a := other.points[i]
		var b := other.points[i + 1]
		out.append(Vector3(a.x, a.y, reach))
		out.append(Vector3(b.x, b.y, reach))
		out.append(hs)
	return out


## The mouths of the side streets that meet a span's road at one of its nodes (G-1906): narrower
## streets the lane paint runs across (`other_carriageways` leaves them out), where the edge line is
## broken as the road-marking code asks (IRC 35: edge lines stop at junctions and openings). Triples:
## the node, the street's unit direction with the mouth's length in z, and (0, 0, half width + flare).
static func side_mouths(lay: CityLayout, span: CityLayout.RoadSpan) -> PackedVector3Array:
	var road := span.road
	var out := PackedVector3Array()
	var keys: Dictionary[int, bool] = {}
	var box := Rect2(road.points[span.start], Vector2.ZERO)
	for i in range(span.start, span.end + 1):
		keys[CityLayout.node_key(road.points[i])] = true
		box = box.expand(road.points[i])
	# Long enough to cross the edge line of a street meeting at a shallow angle (about 20 degrees).
	var length := road.width * 1.5 + 4.0
	for code in lay.segments_in(box.grow(2.0)):
		var other := lay.roads[code >> 16]
		if other.id == road.id or other.kind == &"footway" or other.tunnel or other.is_raised():
			continue
		if other.is_main() or other.width >= 6.0:
			continue
		var i := code & 0xffff
		for end: int in [i, i + 1]:
			var at := other.points[end]
			if not keys.has(CityLayout.node_key(at)):
				continue
			var to := other.points[i + 1 if end == i else i]
			var d := to - at
			if d.length() < 0.05:
				continue
			d = d.normalized()
			out.append(Vector3(at.x, at.y, 0.0))
			out.append(Vector3(d.x, d.y, length))
			out.append(Vector3(0.0, 0.0, other.width / 2.0 + MOUTH_FLARE))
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
## carriageway (G-741), else the profile's own heights; NAN off a trimmed edge.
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
	var pa := prof.points[bi]
	var pb := prof.points[bi + 1]
	# `ribbon`'s strips run from s = 1 (on the right of travel) to s = -1 (on the left).
	var l := Vector2(pb.y - pa.y, -(pb.x - pa.x)) / pa.distance_to(pb)
	var x := (p - pa.lerp(pb, bt)).dot(l)
	# A deck trimmed back off a lower road's lanes (`DeckMeshes.trim_at`) is drawn only within its
	# trimmed edges: NAN past them (no deck there).
	var trim := DeckMeshes.trims(cross[bi] as Array).lerp(DeckMeshes.trims(cross[bi + 1] as Array), bt)
	var s := clampf(x / half, -1.0, 1.0)
	if trim != Vector2.ZERO:
		var left := half - trim.x
		var right := half - trim.y
		if x > left + 0.05 or x < -right - 0.05:
			return NAN
		s = clampf((2.0 * x - (left - right)) / maxf(left + right, 0.01), -1.0, 1.0)
	var k := maxi(c0.size(), c1.size()) - 1
	if k <= 1:
		return flat
	c0 = DeckMeshes.widen(c0, k)
	c1 = DeckMeshes.widen(c1, k)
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
	# Where the lines stop: END_CLEAR before the road's real ends, but not where another main road
	# goes on from it (G-1902): there the lines run to the join and the next road is not "another
	# carriageway" to keep off.
	var dash_lo := END_CLEAR
	var dash_hi := span.total - END_CLEAR
	var solid_lo := END_CLEAR
	var solid_hi := span.total - END_CLEAR
	var going_on: Array[Road] = []
	# Also on a ramp (G-1906): a road that becomes a flyover keeps its lines across the join.
	if paint_rules and layout != null:
		var road0 := span.road
		var dist: PackedFloat64Array = layout.along.get(span.index, PackedFloat64Array())
		var span_end := dist[span.end] if dist.size() > span.end else span.offset
		if road0.offset_along < 0.01 and span.offset < END_CLEAR:
			var before := RoadJoints.continuation(layout, road0, true)
			if before != null:
				going_on.append(before)
				dash_lo = DASH / 2.0 + 0.1
				solid_lo = 0.0
		if span_end > span.total - END_CLEAR and absf(road0.offset_along + road0.length() - span.total) < 0.05:
			var after := RoadJoints.continuation(layout, road0, false)
			if after != null:
				going_on.append(after)
				dash_hi = span.total - DASH / 2.0 - 0.1
				solid_hi = span.total
	_mouths = PackedVector3Array()
	if layout != null and not span.road.is_raised():
		_others = other_carriageways(layout, span, going_on)
		if paint_rules:
			_mouths = side_mouths(layout, span)
	elif layout != null and paint_rules:
		# A ramp's paint keeps off the ground carriageways where it comes down among them (G-1906).
		_others = other_carriageways(layout, span, going_on)
	var edge_x := span.road.width / 2.0 - 0.35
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
					if next >= dash_lo and next <= dash_hi:
						_paint(road, a + u * (next - travelled) + side, u, DASH, road.height_along(next - DASH / 2.0 - local), road.height_along(next + DASH / 2.0 - local), paint_layer(road, line, floori(next / DASH_PITCH)))
					next += DASH_PITCH
			else:
				var from := maxf(0.0, solid_lo - travelled)
				var to := minf(length, solid_hi - travelled)
				_edge_line = line.z < 0.5 and absf(absf(line.x) - edge_x) < 0.01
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
				_edge_line = false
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


## Kerbs, footpath slabs and kerb blocks keep off every other road's ground-level carriageway (G-1907):
## where ways cross or lie side by side without a mapped junction, the runs (broken only round mapped
## junction nodes) were drawn straight across the asphalt. Off only in tools that measure the ground as
## it was before (`road_audit.gd --kerb-rules=off`).
static var kerb_rules := true
## A run is cut where it comes more than this inside another carriageway's edge, metres (a kerb along a
## road that only touches it stays).
const KERB_CLEAR := 0.1
## A piece of a run shorter than this left between cuts is dropped, metres.
const KERB_MIN_PIECE := 1.0
## Runs cut (tests, audits).
var kerbs_cut := 0
## The chunk's joints as `build` drew them (null with the joint rules off): their fills are kept off too.
var joint_set: RoadJoints.Result = null


## The carriageways near a box that kerbs keep off (G-1907): each segment of a drivable ground road (a
## raised road only where its surface is under RAMP_LOW, as for the paint) and each short end carried
## on (`RoadJoints.short_ends`), as a rectangle along a-b of half width `half` (the road's less
## KERB_CLEAR), each bend of a road as a disc of that radius (the joint drawn on the outside of the
## bend) and each wedge fill where ways meet (`RoadJoints.for_square`, drawn by G-1901) as its fan pulled
## in by KERB_CLEAR, with its road's id: a run never keeps off its own road. A disc is a piece with
## a == b; a fill has its outline in `polys` (empty for the others).
class Carriage:
	extends RefCounted
	var ends := PackedVector2Array()
	var halves := PackedFloat32Array()
	var ids := PackedInt64Array()
	var boxes: Array[Rect2] = []
	var polys: Array[PackedVector2Array] = []
	## Runs cut by `clear_runs` with this set.
	var cuts := 0

	func add(a: Vector2, b: Vector2, half: float, id: int, disc: bool = false) -> void:
		if half <= 0.0 or (a.distance_squared_to(b) < 1e-4 and not disc):
			return
		if disc:
			b = a
		ends.append(a)
		ends.append(b)
		halves.append(half)
		ids.append(id)
		boxes.append(Rect2(a, Vector2.ZERO).expand(b).grow(half))
		polys.append(PackedVector2Array())

	## A wedge fill: points[0] is the node, the rest its arc (a convex fan, under a half turn).
	func add_fill(points: PackedVector2Array, id: int) -> void:
		if points.size() < 3:
			return
		var c := points[0]
		var poly := PackedVector2Array([c])
		var box := Rect2(c, Vector2.ZERO)
		for k in range(1, points.size()):
			var d := points[k] - c
			var r := d.length()
			var q := c + d * (maxf(r - KERB_CLEAR, 0.0) / r) if r > 1e-4 else c
			poly.append(q)
			box = box.expand(q)
		ends.append(c)
		ends.append(c)
		halves.append(0.0)
		ids.append(id)
		boxes.append(box)
		polys.append(poly)

	## `fills`: the wedge fills to keep off (the chunk's own, as `build` draws them: no second joint pass).
	static func near(lay: CityLayout, box: Rect2, fills: Array[RoadJoints.Fill] = []) -> Carriage:
		var out := Carriage.new()
		for code in lay.segments_in(box.grow(CityLayout.MAX_HALF_WIDTH)):
			var road := lay.roads[code >> 16]
			if road.kind == &"footway" or road.tunnel:
				continue
			var i := code & 0xffff
			var a := road.points[i]
			var b := road.points[i + 1]
			var half := road.width / 2.0 - KERB_CLEAR
			if road.is_raised():
				# Only the parts of a ramp down at the ground.
				for part: Vector2 in GroundMeshes.low_parts(road, i):
					var pa := a.lerp(b, part.x)
					var pb := a.lerp(b, part.y)
					if Rect2(pa, Vector2.ZERO).expand(pb).grow(half).intersects(box):
						out.add(pa, pb, half, road.id)
			elif Rect2(a, Vector2.ZERO).expand(b).grow(half).intersects(box):
				out.add(a, b, half, road.id)
			# The bend at the segment's end (its wedge, G-1901), when that point is inside the road and
			# on the ground.
			var j := i + 1
			if j < road.points.size() - 1 and Rect2(b, Vector2.ZERO).grow(half).intersects(box) and (not road.is_raised() or road.height_at(j, 0.0) < RAMP_LOW):
				var d0 := b - a
				var d1 := road.points[j + 1] - b
				if d0.length_squared() > 1e-4 and d1.length_squared() > 1e-4 and absf(d0.angle_to(d1)) > 0.01:
					out.add(b, b, half, road.id, true)
		for e in RoadJoints.short_ends(lay, box.grow(RoadJoints.SHORT_REACH + RoadJoints.EXTEND_INTO)):
			out.add(e.p, e.p + e.dir * e.reach, e.road.width / 2.0 - KERB_CLEAR, e.road.id)
		for f in fills:
			if f.h < RAMP_LOW:
				out.add_fill(f.points, f.road.id)
		return out


## The parts (t0, t1) of a raised road's segment i whose surface is under RAMP_LOW (the foot of a
## ramp), from its heights every height step (linear between them).
static func low_parts(road: Road, i: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	var length := road.points[i].distance_to(road.points[i + 1])
	var steps := clampi(ceili(length / maxf(road.height_step * 0.5, 1.0)), 1, 256)
	var from := -1.0
	var h0 := road.height_at(i, 0.0)
	for k in steps:
		var t0 := float(k) / steps
		var t1 := float(k + 1) / steps
		var h1 := road.height_at(i, t1)
		if h0 < RAMP_LOW and h1 < RAMP_LOW:
			if from < 0.0:
				from = t0
		elif h0 < RAMP_LOW or h1 < RAMP_LOW:
			var tc := lerpf(t0, t1, (RAMP_LOW - h0) / (h1 - h0))
			if h0 < RAMP_LOW:
				out.append(Vector2(from if from >= 0.0 else t0, tc))
				from = -1.0
			else:
				from = tc
		elif from >= 0.0:
			out.append(Vector2(from, t0))
			from = -1.0
		h0 = h1
	if from >= 0.0:
		out.append(Vector2(from, 1.0))
	return out


## The box round every point of some runs.
static func runs_box(runs: Array[StreetFurniture.KerbRun]) -> Rect2:
	var box := Rect2()
	var first := true
	for run in runs:
		for side: PackedVector2Array in [run.inner, run.outer]:
			for p in side:
				if first:
					box = Rect2(p, Vector2.ZERO)
					first = false
				else:
					box = box.expand(p)
	return box.grow(1.0)


## The runs with every part over a carriageway of `keep` taken out (G-1907): each run segment loses the
## stretch where its carriageway edge, middle or back edge lies inside another road's rectangle; what is
## left is split into runs, pieces under KERB_MIN_PIECE dropped. A run nothing crosses is kept as is.
static func clear_runs(runs: Array[StreetFurniture.KerbRun], keep: Carriage) -> Array[StreetFurniture.KerbRun]:
	var out: Array[StreetFurniture.KerbRun] = []
	for run in runs:
		var n := run.inner.size()
		var cand := PackedInt32Array()
		if n >= 2:
			var box := Rect2(run.inner[0], Vector2.ZERO)
			for i in n:
				box = box.expand(run.inner[i]).expand(run.outer[i])
			for k in keep.boxes.size():
				if keep.ids[k] != run.road_id and keep.boxes[k].intersects(box):
					cand.append(k)
		if cand.is_empty():
			out.append(run)
			continue
		# Open parts of each segment, as (u0, u1) along it.
		var opens: Array[PackedVector2Array] = []
		var cut := false
		for i in n - 1:
			var shut := PackedVector2Array()
			var mid0 := (run.inner[i] + run.outer[i]) * 0.5
			var mid1 := (run.inner[i + 1] + run.outer[i + 1]) * 0.5
			for line: PackedVector2Array in [PackedVector2Array([run.inner[i], run.inner[i + 1]]), PackedVector2Array([mid0, mid1]), PackedVector2Array([run.outer[i], run.outer[i + 1]])]:
				for k in cand:
					var a := keep.ends[2 * k]
					var b := keep.ends[2 * k + 1]
					var iv := Vector2(1.0, 0.0)
					if not keep.polys[k].is_empty():
						iv = _inside_fan(line[0], line[1], keep.polys[k])
					elif a == b:
						iv = _inside_disc(line[0], line[1], a, keep.halves[k])
					else:
						iv = _inside_rect(line[0], line[1], a, b, keep.halves[k])
					if iv.y > iv.x:
						shut.append(iv)
			var open := _complement(shut)
			cut = cut or open.size() != 1 or open[0] != Vector2(0.0, 1.0)
			opens.append(open)
		if not cut:
			out.append(run)
			continue
		keep.cuts += 1
		var cur: StreetFurniture.KerbRun = null
		for i in n - 1:
			for o in opens[i]:
				if cur == null or o.x > 1e-5:
					_finish_piece(cur, out)
					cur = StreetFurniture.KerbRun.new()
					cur.paint = run.paint
					cur.road_id = run.road_id
					_run_point(run, i, o.x, cur)
				_run_point(run, i, o.y, cur)
				if o.y < 1.0 - 1e-5:
					_finish_piece(cur, out)
					cur = null
			if opens[i].is_empty():
				_finish_piece(cur, out)
				cur = null
		_finish_piece(cur, out)
	return out


static func _run_point(run: StreetFurniture.KerbRun, i: int, u: float, into: StreetFurniture.KerbRun) -> void:
	into.inner.append(run.inner[i].lerp(run.inner[i + 1], u))
	into.outer.append(run.outer[i].lerp(run.outer[i + 1], u))
	into.along.append(lerpf(run.along[i], run.along[i + 1], u))


static func _finish_piece(piece: StreetFurniture.KerbRun, out: Array[StreetFurniture.KerbRun]) -> void:
	if piece == null or piece.inner.size() < 2:
		return
	if absf(piece.along[piece.along.size() - 1] - piece.along[0]) >= KERB_MIN_PIECE:
		out.append(piece)


## The stretch (u0, u1) of segment p0-p1 inside the rectangle along a-b of half width `half`; u1 <= u0
## when none (clipping against its four sides).
static func _inside_rect(p0: Vector2, p1: Vector2, a: Vector2, b: Vector2, half: float) -> Vector2:
	var length := a.distance_to(b)
	var e := (b - a) / length
	var nrm := Vector2(-e.y, e.x)
	var d := p1 - p0
	var r := p0 - a
	var lo := 0.0
	var hi := 1.0
	for c: Vector3 in [Vector3(r.dot(e), d.dot(e), 0.0), Vector3(r.dot(nrm), d.dot(nrm), 1.0)]:
		var s0 := c.x
		var ds := c.y
		var lim_lo := 0.0 if c.z < 0.5 else -half
		var lim_hi := length if c.z < 0.5 else half
		if absf(ds) < 1e-9:
			if s0 < lim_lo or s0 > lim_hi:
				return Vector2(1.0, 0.0)
			continue
		var t0 := (lim_lo - s0) / ds
		var t1 := (lim_hi - s0) / ds
		lo = maxf(lo, minf(t0, t1))
		hi = minf(hi, maxf(t0, t1))
		if hi <= lo:
			return Vector2(1.0, 0.0)
	return Vector2(lo, hi)


## The stretch (u0, u1) of segment p0-p1 inside a convex polygon (any winding); u1 <= u0 when none.
static func _inside_fan(p0: Vector2, p1: Vector2, poly: PackedVector2Array) -> Vector2:
	var n := poly.size()
	var area := 0.0
	for k in n:
		area += poly[k].cross(poly[(k + 1) % n])
	if absf(area) < 1e-6:
		return Vector2(1.0, 0.0)
	var sgn := 1.0 if area > 0.0 else -1.0
	var d := p1 - p0
	var lo := 0.0
	var hi := 1.0
	for k in n:
		var a := poly[k]
		var e := poly[(k + 1) % n] - a
		# Inside: cross(e, p - a) * sgn >= 0, linear in u.
		var f0 := e.cross(p0 - a) * sgn
		var df := e.cross(d) * sgn
		if absf(df) < 1e-12:
			if f0 < 0.0:
				return Vector2(1.0, 0.0)
			continue
		var t := -f0 / df
		if df > 0.0:
			lo = maxf(lo, t)
		else:
			hi = minf(hi, t)
		if hi <= lo:
			return Vector2(1.0, 0.0)
	return Vector2(lo, hi)


## The stretch (u0, u1) of segment p0-p1 inside the disc round c of radius r; u1 <= u0 when none.
static func _inside_disc(p0: Vector2, p1: Vector2, c: Vector2, r: float) -> Vector2:
	var d := p1 - p0
	var f := p0 - c
	var qa := d.dot(d)
	var qb := 2.0 * f.dot(d)
	var qc := f.dot(f) - r * r
	var disc := qb * qb - 4.0 * qa * qc
	if qa < 1e-12 or disc <= 0.0:
		return Vector2(1.0, 0.0)
	var root := sqrt(disc)
	return Vector2(maxf(0.0, (-qb - root) / (2.0 * qa)), minf(1.0, (-qb + root) / (2.0 * qa)))


## The parts of [0, 1] outside every interval of `shut`, in order.
static func _complement(shut: PackedVector2Array) -> PackedVector2Array:
	var list: Array[Vector2] = []
	for v in shut:
		list.append(v)
	list.sort_custom(func(x: Vector2, y: Vector2) -> bool: return x.x < y.x)
	var out := PackedVector2Array()
	var at := 0.0
	for v in list:
		if v.x > at:
			out.append(Vector2(at, v.x))
		at = maxf(at, v.y)
	if at < 1.0:
		out.append(Vector2(at, 1.0))
	return out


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
	set_zebra_zones(square.grow(CityLayout.MAX_HALF_WIDTH + 10.0), plan.crossings if plan != null else ([] as Array[RoadDetail.Crossing]))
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
	if joint_rules and layout != null:
		joint_set = RoadJoints.for_square(layout, square)
		joints(joint_set, plan)
	# No kerb, footpath slab or kerb block over another road's carriageway (G-1907).
	var blocks: Array[StreetFurniture.KerbRun] = plan.blocks if plan != null else ([] as Array[StreetFurniture.KerbRun])
	var footpaths: Array[StreetFurniture.KerbRun] = plan.footpaths if plan != null else ([] as Array[StreetFurniture.KerbRun])
	if kerb_rules and layout != null:
		var all: Array[StreetFurniture.KerbRun] = kerb_runs.duplicate()
		all.append_array(blocks)
		all.append_array(footpaths)
		if not all.is_empty():
			var keep := Carriage.near(layout, runs_box(all), joint_set.fills if joint_set != null else ([] as Array[RoadJoints.Fill]))
			kerb_runs = clear_runs(kerb_runs, keep)
			blocks = clear_runs(blocks, keep)
			footpaths = clear_runs(footpaths, keep)
			kerbs_cut += keep.cuts
	kerbs(kerb_runs)
	kerbs(edges, CityAtlas.GROUND_PAVING, PARK_KERB)
	if plan != null:
		kerbs(blocks, CityAtlas.GROUND_KERB_BW, 0.22)
		kerbs(footpaths, CityAtlas.GROUND_SLAB, FOOT_H, CityAtlas.GROUND_SLAB, SLAB_TILE)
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


## The carriageway look of a road as `build` draws it: Vector3(height, layer, metres per repeat).
static func carriageway_of(road: Road, plan: RoadDetail.Plan) -> Vector3:
	if road.is_raised():
		return Vector3(Y_ROAD, CityAtlas.GROUND_ASPHALT, 9.0)
	var surface := RoadStyle.surface(road, plan.rural) if plan != null else CityAtlas.GROUND_ASPHALT
	return Vector3(road_y(road.kind, road.is_main(), surface), surface, 6.0 if surface == CityAtlas.GROUND_CONCRETE else 9.0)


## The chunk's joints and ends (G-1901, `RoadJoints`): wedge fills in the surface of the carriageway
## on top, a short end carried on into the road it stops short of, a dust apron round a dead end, a
## kerbed lawn in a roundabout. Fills sit a joint disc's drop under their road's own height.
func joints(j: RoadJoints.Result, plan: RoadDetail.Plan) -> void:
	for f in j.fills:
		var look := carriageway_of(f.road, plan)
		_fan(f.points, look.x + f.h - DISC_DROP, int(look.y), look.z)
		joint_fills += 1
	for e in j.ends:
		var look := carriageway_of(e.road, plan)
		if e.kind == &"short":
			var b := e.p + e.dir * e.reach
			var o := Vector2(-e.dir.y, e.dir.x) * (e.road.width / 2.0)
			_layer(int(look.y))
			var y := look.x - DISC_DROP
			var la := e.p - origin
			var lb := b - origin
			_up_quad(_v(la + o, y, look.z), _v(lb + o, y, look.z), _v(lb - o, y, look.z), _v(la - o, y, look.z))
			end_pieces += 1
			continue
		# A dead end: the verge carried round the end as a half disc, so the carriageway does not stop
		# against bare earth.
		var verge := -1.0
		var layer := CityAtlas.GROUND_PAVING
		var scale := 3.0
		if plan != null:
			var style := RoadStyle.of(e.road)
			verge = (RoadStyle.rural(e.road).verge if (plan.rural and style.klass == RoadStyle.ARTERIAL) else style.verge) + e.road.width / 2.0
			layer = CityAtlas.GROUND_LATERITE
			scale = 4.0
		elif e.road.is_main():
			verge = e.road.width / 2.0 + 2.5
		if verge <= 0.0:
			continue
		var rim := PackedVector2Array([e.p])
		var base := atan2(e.dir.y, e.dir.x)
		var steps := 8
		for s in steps + 1:
			var ang := base - PI / 2.0 + PI * s / steps
			rim.append(e.p + Vector2(cos(ang), sin(ang)) * verge)
		# A drop under the verge strips it meets, so the two never shimmer where they overlap.
		_fan(rim, Y_VERGE - DISC_DROP, layer, scale)
		end_pieces += 1
	for isl in j.islands:
		var outline := PackedVector2Array()
		var sides := clampi(ceili(isl.radius * 2.0), 12, 32)
		for s in sides:
			outline.append(isl.centre + Vector2.from_angle(TAU * s / sides) * isl.radius)
		polygon(outline, Y_ISLAND, COVER_LAWN)
		tops.append(outline)
		top_ys.append(Y_ISLAND)
		kerbs(edge_runs(outline, Rect2()), CityAtlas.GROUND_KERB_BW, ISLAND_KERB)
		islands += 1


## A fan of triangles from points[0] round the rest (world metres), flat at y, facing up.
func _fan(points: PackedVector2Array, y: float, layer: int, uv_scale: float) -> void:
	_layer(layer)
	var c := _v(points[0] - origin, y, uv_scale)
	var prev := _v(points[1] - origin, y, uv_scale)
	for k in range(2, points.size()):
		var cur := _v(points[k] - origin, y, uv_scale)
		var p0 := mesh.positions[c]
		if (mesh.positions[prev] - p0).cross(mesh.positions[cur] - p0).y >= 0.0:
			mesh.triangle(c, prev, cur)
		else:
			mesh.triangle(c, cur, prev)
		prev = cur


## A quad facing up whatever the order of its corners.
func _up_quad(a: int, b: int, c: int, d: int) -> void:
	var p0 := mesh.positions[a]
	if (mesh.positions[b] - p0).cross(mesh.positions[c] - p0).y >= 0.0:
		mesh.quad(a, b, c, d)
	else:
		mesh.quad(a, d, c, b)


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
	# The stop line 1.5 m before the zebra (G-1903; its centre 0.2 m further, the line is 0.4 m wide).
	var line_at := c.position - c.travel * (ZEBRA_LENGTH / 2.0 + (1.7 if RoadDetail.zebra_rules else 0.9))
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
