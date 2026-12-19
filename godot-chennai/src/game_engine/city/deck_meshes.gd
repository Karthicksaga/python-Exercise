class_name DeckMeshes
extends RefCounted
## Bridges, flyovers, ramps, footbridges and covered roads of one chunk (decisions G-150, G-151),
## on a worker thread like the rest of `ChunkBuilder`. The road surface of a raised road is drawn
## by `GroundMeshes` (same ground surface, at the road's height); this builds what holds it up and
## keeps people on it, in one vertex-coloured surface, plus the collider faces:
##
## - **Bridges** (`bridge=*`): a deck slab `DEPTH` deep with a fascia and an underside, parapets
##   1 m high on both edges, piers every `PIER_SPACING` m (two under wide decks) on a cap beam,
##   never on a lower road's carriageway. Footbridges: a thin slab, railings, slim columns.
## - **Ramps and embankments** (raised roads that are not bridges): retaining walls from the
##   ground to the parapet.
## - **Covered roads** (`tunnel=*`, `covered=yes`, drivable): side walls and a roof 5 m above the
##   road (the subways under the railway), cut where another road crosses at ground level.
##
## Heights come from `Road.heights` (estimated, G-150). Everything is laid out by distance along
## the whole road, so a deck that crosses a chunk edge continues exactly in the next chunk.
## Parapets are left out where they would cross another raised carriageway at about the same
## height (where a ramp leaves the deck), so the merge stays open.

const DEPTH := 1.1
const FOOT_DEPTH := 0.45
const PARAPET := 1.0
const PARAPET_WIDTH := 0.3
## A low footway loses its colliders only where its parapet would come this near a ground track's
## centre line, metres: a 3.66 m coach and 0.57 m. At 3.2 m the lower flight of the Egmore footbridge
## stairs (parapet 2.9 m off the line) had no floor (G-1386).
const FOOT_RAIL := 2.4
const RAILING := 1.15
const PIER_SPACING := 30.0
## No parapet or pier below this deck height (ramp feet blend into the street).
const MIN_PARAPET := 0.45
const MIN_PIER := 2.8
## A raised carriageway's edge on another carriageway within this height moves onto it (G-741).
const SNAP := 0.6
## Two raised carriageways joined end to end that fork or merge (a flyover's ramp leaving the road
## it shares a node with) overlap for some way, and their estimated heights part faster than SNAP:
## at Kathipara the flyover ramp stood 0.8 m above the trunk road inside its lanes (12 Dec 2026,
## a car stopped at the step). Where they overlap within this cross slope (height apart over the
## overlap's width there) the surface leans across the overlap from one road's height at the other's
## edge to the other's height at this one's edge.
const MERGE_SLOPE := 0.25
## A deck less than this above a lower road (metres) leaves no room for a car under it: where it
## overhangs that road's carriageway its verge is trimmed back towards the road's kerb line (`trim_at`).
const CLEARANCE := 2.4
## Strips across a deck top where it meets another carriageway, at most this wide (m).
const STRIP := 2.5
## How far round a point other carriageways are looked for: more than the widest road's half.
const SEARCH := 16.0
## A raised footway's profile is sampled this often (its railings open per segment), metres.
const FOOT_STEP := 1.0
const COVER_HEIGHT := 5.0
const COVER_ROOF := 0.6
const COVER_WALL := 0.4
## Collider pieces: Jolt builds a trimesh's tree when its body enters the space (G-55), so
## pieces stay small enough to add within the frame budget.
const PIECE_FACES := 1200

const CONCRETE := Color(0.73, 0.71, 0.67)
const FASCIA := Color(0.66, 0.64, 0.60)
const UNDERSIDE := Color(0.46, 0.45, 0.43)
const PARAPET_TOP := Color(0.83, 0.81, 0.76)
const PIER := Color(0.68, 0.66, 0.62)
const WALL := Color(0.62, 0.58, 0.52)
const RAIL := Color(0.30, 0.33, 0.36)

## False builds every raised road flat across as before G-741 (only for before/after measurements).
static var meet_others: bool = true
## False stands a deck's side faces on its centre line's height as before 19 Dec 2026 (only for
## before/after measurements).
static var faces_on_edge: bool = true
## Heights across raised roads, per span, shared with the chunk's `GroundMeshes` (`cross_of`).
var cross_cache: Dictionary = {}

var mesh := MeshBuilder.new()
## World metres of the chunk centre (mesh and collider vertices are local to it).
var origin := Vector2.ZERO
var layout: CityLayout
## Railway and platform clearways (set by `ChunkBuilder`): piers, embankment walls and tunnel
## covers stay clear of ground railway tracks so trains and vehicles along the track are not hit.
var clearway: Clearway = null
## Collider triangles (chunk-local), split into pieces of at most PIECE_FACES triangles.
var faces: Array[PackedVector3Array] = []
## For tests and the report.
var piers := 0
## Every drawn road pier column (G-934, for the pillar boards): world centre x, z and the road's unit
## direction there; `pier_sizes` the column's half extents along and across the road and the height
## of the cap beam's underside.
var pier_spots: PackedVector4Array = PackedVector4Array()
var pier_sizes: PackedVector3Array = PackedVector3Array()
var parapet_gaps := 0
## Deck edge stretches trimmed back off a lower road's carriageway (`trim_at`).
var decks_trimmed := 0
var covers := 0


## A span's centre line resampled where it is raised, with the height of each point: the piece's
## own points plus every height sample inside a raised segment (the ramp's kinks).
class Profile:
	extends RefCounted
	var points := PackedVector2Array()
	var heights := PackedFloat32Array()
	## Distance along the whole road to each point.
	var along := PackedFloat32Array()


static func profile(span: CityLayout.RoadSpan) -> Profile:
	var road := span.road
	var out := Profile.new()
	var pts := road.points
	var base := road.offset_along
	for i in range(span.start, span.end + 1):
		var d := road.along[i] if road.is_raised() else 0.0
		out.points.append(pts[i])
		out.heights.append(road.height_along(d))
		out.along.append(base + d)
		if i == span.end or not road.is_raised():
			continue
		var d1 := road.along[i + 1]
		# A footway every FOOT_STEP metres: its railings are opened per profile segment where
		# another walkway joins, and a 5 m segment left the ramp's railing standing across the deck
		# at the corner of Egmore's footbridge (G-881, the walk test, 30 Nov 2026).
		var step := minf(road.height_step, FOOT_STEP) if road.kind == &"footway" else road.height_step
		var k := floori(d / step) + 1
		while k * step < d1 - 0.05:
			var s := k * step
			var t := (s - d) / maxf(d1 - d, 1e-6)
			out.points.append(pts[i].lerp(pts[i + 1], t))
			out.heights.append(road.height_along(s))
			out.along.append(base + s)
			k += 1
	return out


## Left normals per profile point, mitred at bends (clamped like the kerbs).
static func normals(pts: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := pts.size()
	for i in n:
		var n0 := Vector2.ZERO
		var n1 := Vector2.ZERO
		if i > 0:
			var d := (pts[i] - pts[i - 1]).normalized()
			n0 = Vector2(d.y, -d.x)
		if i < n - 1:
			var d := (pts[i + 1] - pts[i]).normalized()
			n1 = Vector2(d.y, -d.x)
		if i == 0:
			out.append(n1)
		elif i == n - 1:
			out.append(n0)
		else:
			var m := n0 + n1
			if m.length() < 1e-6:
				out.append(n1)
				continue
			m = m.normalized()
			out.append(m / maxf(0.5, m.dot(n0)))
	return out


func _v3(p: Vector2, y: float) -> Vector3:
	return Vector3(p.x - origin.x, y, p.y - origin.y)


## A quad a-b-c-d (world xz + height) facing `toward` (a rough outward direction): visual and,
## when `solid`, collider faces.
func _face(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color, solid: bool) -> void:
	var n := (b - a).cross(d - a)
	if n.length_squared() < 1e-10:
		n = (c - b).cross(d - b)
	n = n.normalized()
	var ia := mesh.vertex(a, n, Vector2.ZERO, color)
	var ib := mesh.vertex(b, n, Vector2.ZERO, color)
	var ic := mesh.vertex(c, n, Vector2.ZERO, color)
	var id := mesh.vertex(d, n, Vector2.ZERO, color)
	# MeshBuilder takes counter-clockwise from the front, which is the side (b-a)x(d-a) points
	# to; the deck material is double-sided, so the winding only has to agree with the normal.
	mesh.quad(ia, ib, ic, id)
	if solid:
		_solid([a, b, c, a, c, d])


func _solid(tris: Array[Vector3]) -> void:
	if faces.is_empty() or faces[faces.size() - 1].size() / 3 >= PIECE_FACES:
		faces.append(PackedVector3Array())
	var last := faces[faces.size() - 1]
	for v in tris:
		last.append(v)
	faces[faces.size() - 1] = last


## Adds ready-made collider triangles (speed breakers) to the pieces.
func solid_faces(tris: PackedVector3Array) -> void:
	for k in range(0, tris.size(), 3):
		_solid([tris[k], tris[k + 1], tris[k + 2]])


## Collider faces of the road surface itself (flush with the ground where the ramp starts), from
## the heights across it at both ends (`cross_of`, G-741): one quad, or strips where the road meets
## another carriageway.
func _deck_top(p0: Vector2, p1: Vector2, l0: Vector2, l1: Vector2, c0: PackedFloat32Array, c1: PackedFloat32Array, half: float, solid: bool = true, t0: Vector2 = Vector2.ZERO, t1: Vector2 = Vector2.ZERO) -> void:
	if not solid:
		return
	var k := maxi(c0.size(), c1.size()) - 1
	c0 = widen(c0, k)
	c1 = widen(c1, k)
	for j in k:
		var s0 := 1.0 - 2.0 * j / k
		var s1 := 1.0 - 2.0 * (j + 1) / k
		var a := _v3(p0 + l0 * across(s0, half, t0.x, t0.y), c0[j])
		var b := _v3(p1 + l1 * across(s0, half, t1.x, t1.y), c1[j])
		var c := _v3(p1 + l1 * across(s1, half, t1.x, t1.y), c1[j + 1])
		var d := _v3(p0 + l0 * across(s1, half, t0.x, t0.y), c0[j + 1])
		_solid([a, b, c, a, c, d])


## Heights across a raised carriageway at each point of a span's profile (G-741), computed once
## per chunk build and shared by the drawn surface (`GroundMeshes`) and the colliders here
## (`cache` is the chunk's, keyed by span). Each entry: [heights from the left edge (+normal) to
## the right edge: 2 values when nothing is met, else one per STRIP; left edge meets another
## carriageway; right edge does; left trim; right trim (`trim_at`)].
static func cross_of(cache: Dictionary, lay: CityLayout, span: CityLayout.RoadSpan, prof: Profile, ns: PackedVector2Array, half: float) -> Array:
	if cache.has(span):
		return cache[span]
	var out: Array = []
	var n := prof.points.size()
	for i in n:
		var h := prof.heights[i]
		var near := maxf(h, maxf(prof.heights[maxi(i - 1, 0)], prof.heights[mini(i + 1, n - 1)]))
		if near < 0.02:
			out.append([PackedFloat32Array([h, h]), false, false, 0.0, 0.0])
			continue
		var entry := cross_at(lay, span.road, prof.points[i], ns[i], half, h)
		entry.append(trim_at(lay, span.road, prof.points[i], ns[i], half, h))
		entry.append(trim_at(lay, span.road, prof.points[i], -ns[i], half, h))
		out.append(entry)
	_ease_meets(out, prof)
	cache[span] = out
	return out


## Where a carriageway stops meeting another (a fork or landing's overlap ends, G-760), the wall
## would otherwise spring from no wall to full height in a single profile sample: a bend there
## lets a wider vehicle (a bus) swing wide enough to clip the sudden corner (owner, 29 Nov 2026,
## Anna Arch fork: bus stalled against the parapet 0.6-1.8 m up, just past the overlap). Samples
## within EASE metres along the road of one that meets another carriageway also count as meeting
## it, so the wall only resumes a short, gentler distance past the real overlap (and starts the
## same distance early before one begins).
const EASE := 4.0


static func _ease_meets(out: Array, prof: Profile) -> void:
	var n := out.size()
	if n < 2:
		return
	for side: int in [1, 2]:
		var orig: Array[bool] = []
		for i in n:
			orig.append(bool(out[i][side]))
		var eased: Array[bool] = orig.duplicate()
		var since := -INF
		for i in n:
			if orig[i]:
				since = prof.along[i]
			elif prof.along[i] - since <= EASE:
				eased[i] = true
		since = INF
		for i in range(n - 1, -1, -1):
			if orig[i]:
				since = prof.along[i]
			elif since - prof.along[i] <= EASE:
				eased[i] = true
		for i in n:
			out[i][side] = eased[i]


## Heights across a raised carriageway at centre point p (left normal l, half width, own height
## h), left edge first, and whether each edge meets another carriageway. See `edge_height`.
static func cross_at(lay: CityLayout, road: Road, p: Vector2, l: Vector2, half: float, h: float) -> Array:
	var left := edge_height(lay, road, p + l * half, h, half)
	var right := edge_height(lay, road, p - l * half, h, half)
	var split := left.x != h or right.x != h
	if not split:
		# Neither edge moves: check the middle too (a road crossing it at about its height).
		split = edge_height(lay, road, p, h, 0.0).y > 0.0
	var out := PackedFloat32Array([left.x])
	if split:
		var k := maxi(2, ceili(half * 2.0 / STRIP))
		for j in range(1, k):
			var s := 1.0 - 2.0 * j / k
			out.append(edge_height(lay, road, p + l * half * s, h, half * absf(s)).x)
	out.append(right.x)
	return [out, left.y > 0.0, right.y > 0.0]


## Heights across resampled to k strips (k + 1 values; a plain 2-value cross is spread evenly).
static func widen(c: PackedFloat32Array, k: int) -> PackedFloat32Array:
	if c.size() == k + 1:
		return c
	var out := PackedFloat32Array()
	for j in k + 1:
		out.append(lerpf(c[0], c[c.size() - 1], float(j) / k))
	return out


## The surface height a raised carriageway takes at world point q, where its own surface is h
## (decision G-741). Roads meeting at a node, a ramp leaving a deck or a street lifted to meet a
## flyover overlap there, with heights estimated per road (G-151) and each road's surface flat
## across: the higher one's edge stood up to 0.4 m inside the other's carriageway and stopped
## cars and buses dead (owner, 29 Nov 2026: Anna Flyover north ramp, Anna Arch). So where q
## (`own` metres from this road's centre line) lies on another drivable carriageway (raised or on
## the ground) whose surface there is within SNAP of h and whose centre line is nearer, q takes
## that road's surface (the nearest such): overlapping carriageways split at the line half-way
## between their centres, each side at the height of the road it is nearer to, so no edge
## stands up inside another's lanes and each road's own lanes keep their height. x = the height,
## y = 1 when q is on another carriageway within SNAP of h at all (no wall stands there), else 0.
## A road's carriageway ends at its end points (no disc past them). Further apart than SNAP, a raised
## carriageway joined to this one (`joined`) is met within MERGE_SLOPE: q takes the height leaning
## across the overlap (h at the other's edge, the other's at this one's), the same for both roads.
static func edge_height(lay: CityLayout, road: Road, q: Vector2, h: float, own: float = INF) -> Vector2:
	if lay == null or not meet_others:
		return Vector2(h, 0.0)
	# [height, met, nearest centre, merge height, merge centre distance]
	var best := [h, 0.0, own, h, INF]
	lay.segments_near(q, SEARCH, func(ri: int, i: int) -> bool:
		var other := lay.roads[ri]
		if other.id == road.id or other.kind == &"footway" or other.tunnel:
			return false
		var a := other.points[i]
		var b := other.points[i + 1]
		var ab := b - a
		var len2 := ab.length_squared()
		if len2 < 1e-9:
			return false
		var t := (q - a).dot(ab) / len2
		var over := maxf(-t, t - 1.0) * sqrt(len2)
		var at_end := (t < 0.0 and i == 0) or (t > 1.0 and i == other.points.size() - 2)
		if at_end and over > 0.3:
			return false
		t = clampf(t, 0.0, 1.0)
		var reach := other.width / 2.0 - 0.05
		var d := (a + ab * t).distance_to(q)
		if d > reach:
			return false
		var oh := other.height_at(i, t)
		# Two raised roads joined at a node lean across their overlap (a sudden split half-way between
		# them stood up to SNAP high there, and a fork parting faster than SNAP had a full step).
		if road.is_raised() and other.is_raised() and not is_inf(own) and d < float(best[4]) and joined(road, other):
			var lean := _lean(road, other, a + ab * t, h, oh, own, d)
			if not is_nan(lean):
				best[1] = 1.0
				best[3] = lean
				best[4] = d
				return false
		if absf(oh - h) >= SNAP:
			return false
		best[1] = 1.0
		if d < float(best[2]):
			best[0] = oh
			best[2] = d
		return false)
	if not is_inf(float(best[4])) and (float(best[2]) >= own or float(best[4]) <= float(best[2])):
		return Vector2(float(best[3]), 1.0)
	return Vector2(float(best[0]), float(best[1]))


## The height across the overlap at a point q of `road` (height h, q `own` from its centre line) and a road
## joined to it (height oh at its point c, q d from its centre line): road's height at the other's
## edge, the other's at road's edge, the same whichever of the two asks. NAN when they do not
## overlap here or would lean more steeply than MERGE_SLOPE.
static func _lean(road: Road, other: Road, c: Vector2, h: float, oh: float, own: float, d: float) -> float:
	var in_other := maxf(0.0, other.width / 2.0 - d)
	var in_own := maxf(0.0, road.width / 2.0 - own)
	var across := in_other + in_own
	if across < 1e-3:
		return NAN
	# The overlap's width on the line between the two centre lines here (alike for every point across,
	# so the lean does not start part-way over).
	var apart := INF
	for k in road.points.size() - 1:
		apart = minf(apart, Geometry2D.get_closest_point_to_segment(c, road.points[k], road.points[k + 1]).distance_to(c))
	var overlap := road.width / 2.0 + other.width / 2.0 - apart
	if overlap <= 0.0 or absf(oh - h) > MERGE_SLOPE * overlap:
		return NAN
	return lerpf(h, oh, in_other / across)


## Whether two roads share a node at an end of either (a fork, a merge, a road going on as another).
static func joined(a: Road, b: Road) -> bool:
	for pair: Array in [[a, b], [b, a]]:
		var x: Road = pair[0]
		var y: Road = pair[1]
		for e: Vector2 in [x.points[0], x.points[x.points.size() - 1]]:
			for p in y.points:
				if p.distance_squared_to(e) < 0.25:
					return true
	return false


static func tint(color: Color, id: int, salt: int) -> Color:
	var v := 0.96 + CityHash.unit(id, salt) * 0.08
	return Color(color.r * v, color.g * v, color.b * v)


## True when a point at height h is on another raised road's carriageway at about the same height
## (where a ramp leaves or joins the deck).
func _on_other_deck(p: Vector2, road: Road, h: float) -> bool:
	if layout == null:
		return false
	var hit := [false]
	layout.segments_near(p, 20.0, func(ri: int, i: int) -> bool:
		var other := layout.roads[ri]
		if other == road or other.id == road.id or not other.is_raised():
			return false
		var a := other.points[i]
		var b := other.points[i + 1]
		var ab := b - a
		var len2 := ab.length_squared()
		var t := 0.0 if len2 < 1e-9 else clampf((p - a).dot(ab) / len2, 0.0, 1.0)
		var reach := other.width / 2.0 + 0.2
		if (a + ab * t).distance_squared_to(p) > reach * reach:
			return false
		if absf(other.height_at(i, t) - h) < 1.6:
			hit[0] = true
		return hit[0])
	return hit[0]


## How far a raised carriageway's edge (height h, centre p, `dir` the unit vector from the centre
## line out to that edge, `half` its half width) is trimmed in: where its outer face (the parapet's
## back, PARAPET_WIDTH out) stands over a lower road's carriageway and the deck is less than
## CLEARANCE above it, where a car would meet its edge (OSM draws a slip road partly over
## the street it rises from; 12 Dec 2026, a car stopped dead at (-6073.6, 12498.3)), the edge comes
## in to that road's kerb line. Where the two meet within SNAP the deck already follows the street
## (`edge_height`) and nothing is trimmed. 0 when nothing is under it.
## Only the verge goes (the deck outside where this road's outermost car runs: its outer lane
## line plus Clearway.CAR_HALF), never this road's own lanes (G-2019): cutting a ramp back to the
## street's kerb line took its near lane with it and a car on the ramp dropped through (13 Dec 2026
## sweep of tile 2_6: 49 holes, deck height faults 94 to 418), and a lower road that is itself raised
## (a ramp beside a flyover) took 6.75 m of the Anna Flyover's 7.5 m half. Where the two roads' lanes
## themselves overlap the map has them too close; that is left (suggestions/2026-12-13-godot-collision-leftovers.md).
static func trim_at(lay: CityLayout, road: Road, p: Vector2, dir: Vector2, half: float, h: float) -> float:
	if lay == null or not meet_others or h < SNAP or road.kind == &"footway":
		return 0.0
	var verge := maxf(0.0, half - Clearway.outer_lane(road) - Clearway.CAR_HALF)
	if verge <= 0.0:
		return 0.0
	return _trim_over(lay, road, p, dir, half, verge, h)


## How far in from the edge (at most `most`) the deck's outer face stays over a lower road's carriageway.
static func _trim_over(lay: CityLayout, road: Road, p: Vector2, dir: Vector2, half: float, most: float, h: float) -> float:
	var o := p + dir * (half + PARAPET_WIDTH)
	if not _over_low_lane(lay, road, o, h):
		return 0.0
	var k := 0.25
	while k < most and _over_low_lane(lay, road, o - dir * k, h):
		k += 0.25
	return minf(k, most)


static func _over_low_lane(lay: CityLayout, road: Road, q: Vector2, h: float) -> bool:
	var hit := [false]
	lay.segments_near(q, SEARCH, func(ri: int, i: int) -> bool:
		var other := lay.roads[ri]
		if other.id == road.id or other.kind == &"footway" or other.tunnel:
			return false
		var a := other.points[i]
		var b := other.points[i + 1]
		var ab := b - a
		var len2 := ab.length_squared()
		var t := 0.0 if len2 < 1e-9 else clampf((q - a).dot(ab) / len2, 0.0, 1.0)
		if (a + ab * t).distance_squared_to(q) > other.width * other.width / 4.0:
			return false
		# The street a ramp rises from or lands on (joined at a node) is where its traffic comes from:
		# the ramp's walls already keep off it where they meet (`_guards`).
		if joined(road, other):
			return false
		var below := h - other.height_at(i, t)
		# Higher up a car drives under it (a flyover's approach over the road beside it is left alone:
		# 13 Dec 2026, trimming the Anna and Airport flyovers at 3 to 4.6 m narrowed their own lanes).
		hit[0] = below >= SNAP and below < CLEARANCE
		return hit[0])
	return hit[0]


## Where across a trimmed deck the strip edge s (1 on the left edge, -1 on the right) lies, metres
## left of the centre line: the edges come in by the left and right trims.
static func across(s: float, half: float, left_trim: float, right_trim: float) -> float:
	return (1.0 + s) / 2.0 * (half - left_trim) - (1.0 - s) / 2.0 * (half - right_trim)


## The left and right trims of a `cross_of` entry (0 for an entry without them).
static func trims(entry: Array) -> Vector2:
	if entry.size() < 5:
		return Vector2.ZERO
	return Vector2(float(entry[3]), float(entry[4]))


## True when a point is on a road's carriageway that is clearly below height h (no pier there).
func _on_lower_road(p: Vector2, road: Road, h: float, margin: float) -> bool:
	if layout == null:
		return false
	var hit := [false]
	layout.segments_near(p, 24.0, func(ri: int, i: int) -> bool:
		var other := layout.roads[ri]
		if other.id == road.id or other.kind == &"footway":
			return false
		var a := other.points[i]
		var b := other.points[i + 1]
		var ab := b - a
		var len2 := ab.length_squared()
		var t := 0.0 if len2 < 1e-9 else clampf((p - a).dot(ab) / len2, 0.0, 1.0)
		var reach := other.width / 2.0 + margin
		if (a + ab * t).distance_squared_to(p) > reach * reach:
			return false
		if other.height_at(i, t) < h - 2.5:
			hit[0] = true
		return hit[0])
	return hit[0]


## Whether each profile segment of a raised span has a wall (parapet, and a blocking retaining wall
## on a ramp) on its left ([0]) and right ([1]) edge: at least MIN_PARAPET high, and not where the
## edge lies on another carriageway it meets (G-741: it would stand in that road's lanes; Anna
## Arch: a ramp's wall end across the approach road) or on another deck.
func _guards(span: CityLayout.RoadSpan, prof: Profile, ns: PackedVector2Array, cross: Array, half: float) -> Array:
	var road := span.road
	var pts := prof.points
	var out := []
	for side: float in [1.0, -1.0]:
		var flag := 1 if side > 0.0 else 2
		var g: Array[bool] = []
		for i in pts.size() - 1:
			var h0 := prof.heights[i]
			var h1 := prof.heights[i + 1]
			var mid := (pts[i] + ns[i] * side * half + pts[i + 1] + ns[i + 1] * side * half) / 2.0
			var x0: Array = cross[i]
			var x1: Array = cross[i + 1]
			var meets := bool(x0[flag]) or bool(x1[flag]) or edge_height(layout, road, mid, (h0 + h1) / 2.0).y > 0.0
			g.append(minf(h0, h1) >= MIN_PARAPET and not meets and not _on_other_deck(mid + (mid - (pts[i] + pts[i + 1]) / 2.0).normalized() * 0.6, road, (h0 + h1) / 2.0))
		out.append(g)
	return out


## Where a wall run starts or ends because the edge leaves another carriageway (a fork, a landing),
## its end used to stand full height at once: a vehicle a little wide of its lane (a bus cutting a
## bend just past the Anna Arch fork, 29 Nov 2026) hit that end face square and stopped dead. So,
## like a crash barrier's turned-down end, the wall rises from the deck to full height over NOSE
## metres from such an end. Returns, per profile point, the share of the full wall height. Span
## ends are left full height: the run may go on in the next chunk's span.
const NOSE := 8.0


static func _nose_scales(guard: Array[bool], prof: Profile) -> PackedFloat32Array:
	var n := prof.along.size()
	var out := PackedFloat32Array()
	out.resize(n)
	out.fill(1.0)
	var ends := PackedFloat32Array()
	for i in range(1, n - 1):
		if guard[i - 1] != guard[i]:
			ends.append(prof.along[i])
	if ends.is_empty():
		return out
	for i in n:
		for e: float in ends:
			out[i] = minf(out[i], clampf(absf(prof.along[i] - e) / NOSE, 0.0, 1.0))
	return out


## Mapped roads bend at sharp corners (OSM vertices), and a wall right on the carriageway edge left
## a bus no way round one: on the inside of a 22-degree kink just past the Anna Arch fork (29 Nov
## 2026) a 12 m bus in the inner lane of a 7 m ramp cuts the corner and its rear wheels track
## further in, so its side crosses the edge line by about 0.7 m and it hit the wall whoever drove.
## Flyovers have a shoulder there. So on the inside of each bend of the whole road (not just this
## chunk's span, so neighbouring chunks agree) the wall stands BEND_ROOM metres per radian of turn
## further out (at most MAX_ROOM), fading out over BEND_SPREAD metres either side of the corner,
## never onto another carriageway. Returns per profile point the extra room on the left ([0]) and
## right ([1]).
const BEND_ROOM := 3.0
const MAX_ROOM := 1.2
const BEND_SPREAD := 12.0
const MIN_BEND := 0.09


func _bend_room(road: Road, prof: Profile, ns: PackedVector2Array, half: float) -> Array:
	var n := prof.along.size()
	var left := PackedFloat32Array()
	var right := PackedFloat32Array()
	left.resize(n)
	right.resize(n)
	left.fill(0.0)
	right.fill(0.0)
	var pts := road.points
	if pts.size() < 3 or road.along.size() != pts.size():
		return [left, right]
	var first := prof.along[0] - BEND_SPREAD
	var last := prof.along[n - 1] + BEND_SPREAD
	for k in range(1, pts.size() - 1):
		var at := road.offset_along + road.along[k]
		if at < first or at > last:
			continue
		var d0 := (pts[k] - pts[k - 1]).normalized()
		var d1 := (pts[k + 1] - pts[k]).normalized()
		var turn := absf(d0.angle_to(d1))
		if turn < MIN_BEND:
			continue
		var room := minf(MAX_ROOM, turn * BEND_ROOM)
		# The inside of the bend is the side it turns to: the left (+normal) when d1 leans that way.
		var to_left := d1.dot(Vector2(d0.y, -d0.x)) > 0.0
		for i in n:
			var w := 1.0 - absf(prof.along[i] - at) / BEND_SPREAD
			if w <= 0.0:
				continue
			if to_left:
				left[i] = maxf(left[i], room * w)
			else:
				right[i] = maxf(right[i], room * w)
	for i in n:
		for side: float in [1.0, -1.0]:
			var r := left[i] if side > 0.0 else right[i]
			if r <= 0.0:
				continue
			if _on_carriageway(prof.points[i] + ns[i] * side * (half + r + PARAPET_WIDTH), road):
				if side > 0.0:
					left[i] = 0.0
				else:
					right[i] = 0.0
	return [left, right]


## True when p lies on another drivable carriageway, at any height.
func _on_carriageway(p: Vector2, road: Road) -> bool:
	if layout == null:
		return false
	var hit := [false]
	layout.segments_near(p, SEARCH, func(ri: int, i: int) -> bool:
		var other := layout.roads[ri]
		if other.id == road.id or other.kind == &"footway" or other.tunnel:
			return false
		var a := other.points[i]
		var ab := other.points[i + 1] - a
		var len2 := ab.length_squared()
		var t := 0.0 if len2 < 1e-9 else clampf((p - a).dot(ab) / len2, 0.0, 1.0)
		if (a + ab * t).distance_to(p) <= other.width / 2.0:
			hit[0] = true
		return hit[0])
	return hit[0]


## True when a raised footway segment intersects a drivable carriageway's vehicle headroom.
func _footway_in_carriageway(p0: Vector2, p1: Vector2, h0: float, h1: float, road: Road) -> bool:
	if layout == null:
		return false
	var samples: Array[Array] = [[p0, h0], [(p0 + p1) * 0.5, (h0 + h1) * 0.5], [p1, h1]]
	for sample: Array in samples:
		var sp: Vector2 = sample[0]
		var sh: float = float(sample[1])
		var hit := [false]
		layout.segments_near(sp, SEARCH, func(ri: int, i: int) -> bool:
			var other := layout.roads[ri]
			if other.id == road.id or other.kind == &"footway" or other.tunnel:
				return false
			var a := other.points[i]
			var b := other.points[i + 1]
			var ab := b - a
			var len2 := ab.length_squared()
			var t := 0.0 if len2 < 1e-9 else clampf((sp - a).dot(ab) / len2, 0.0, 1.0)
			if (a + ab * t).distance_squared_to(sp) > pow(other.width / 2.0, 2.0):
				return false
			var oh := other.height_at(i, t)
			if sh >= oh - 0.5 and sh <= oh + 2.8:
				hit[0] = true
			return hit[0])
		if hit[0]:
			return true
	return false


## Everything for one span of a raised or covered road.
func add_span(span: CityLayout.RoadSpan) -> void:
	var road := span.road
	if road.tunnel:
		if road.kind != &"footway":
			_cover(span)
		return
	if not road.is_raised():
		return
	var prof := profile(span)
	var pts := prof.points
	if pts.size() < 2:
		return
	var ns := normals(pts)
	var foot := road.kind == &"footway"
	var half := road.width / 2.0
	var depth := FOOT_DEPTH if foot else DEPTH
	var bridge := road.bridge
	var cross := cross_of(cross_cache, layout, span, prof, ns, half)
	var guards := _guards(span, prof, ns, cross, half)
	var noses := [_nose_scales(guards[0] as Array[bool], prof), _nose_scales(guards[1] as Array[bool], prof)]
	var rooms := _bend_room(road, prof, ns, half)
	for i in pts.size() - 1:
		var h0 := prof.heights[i]
		var h1 := prof.heights[i + 1]
		if maxf(h0, h1) < 0.02:
			continue
		var p0 := pts[i]
		var p1 := pts[i + 1]
		var l0 := ns[i]
		var l1 := ns[i + 1]
		var y0 := h0 + GroundMeshes.Y_ROAD
		var y1 := h1 + GroundMeshes.Y_ROAD
		var x0: Array = cross[i]
		var x1: Array = cross[i + 1]
		var foot_solid := not foot or not _footway_in_carriageway(p0, p1, h0, h1, road)
		if foot_solid and foot and clearway != null and minf(y0, y1) < Clearway.HEADROOM and clearway.segment_on_ground_rail(p0, p1, half + PARAPET_WIDTH + FOOT_RAIL):
			foot_solid = false
		var span_bridge := bridge or (clearway != null and minf(y0, y1) >= 4.0 and clearway.segment_on_ground_rail(p0, p1, half + 3.5))
		var tr0 := trims(x0)
		var tr1 := trims(x1)
		_deck_top(p0, p1, l0, l1, x0[0], x1[0], half, foot_solid, tr0, tr1)
		var seg_id := int(prof.along[i] / 7.0)
		for side: float in [1.0, -1.0]:
			var si := 0 if side > 0.0 else 1
			var guard: bool = (guards[si] as Array[bool])[i]
			# A wall on the inside of a bend stands back from the carriageway edge (see `_bend_room`).
			var room: PackedFloat32Array = rooms[si]
			# Trimmed back off a lower road's lanes (`trim_at`): no bend room there.
			var cut0 := tr0.x if side > 0.0 else tr0.y
			var cut1 := tr1.x if side > 0.0 else tr1.y
			if cut0 > 0.0 or cut1 > 0.0:
				decks_trimmed += 1
			var r0 := room[i] if guard and cut0 <= 0.0 and cut1 <= 0.0 else 0.0
			var r1 := room[i + 1] if guard and cut0 <= 0.0 and cut1 <= 0.0 else 0.0
			var e0 := p0 + l0 * side * (half + r0 - cut0)
			var e1 := p1 + l1 * side * (half + r1 - cut1)
			var o0 := p0 + l0 * side * (half + r0 - cut0 + PARAPET_WIDTH)
			var o1 := p1 + l1 * side * (half + r1 - cut1 + PARAPET_WIDTH)
			if r0 > 0.0 or r1 > 0.0:
				# The shoulder between the carriageway edge and the wall, flush with the deck top's
				# edge (its collider; a step up to the drawn road height caught a bus's wheels).
				var k0 := p0 + l0 * side * half
				var k1 := p1 + l1 * side * half
				var c0: PackedFloat32Array = x0[0]
				var c1: PackedFloat32Array = x1[0]
				var s0 := c0[0] if side > 0.0 else c0[c0.size() - 1]
				var s1 := c1[0] if side > 0.0 else c1[c1.size() - 1]
				_face(_v3(e0, s0), _v3(e1, s1), _v3(k1, s1), _v3(k0, s0), tint(CONCRETE, road.id, seg_id), true)
			# The faces along this edge stand on the deck top's own edge height (the cross heights): where
			# the edge meets another carriageway it takes that road's height (`edge_height`), and faces
			# drawn at the centre line's height instead stood up to 2 m above the junction, a wall across it
			# that cars drove through, as it is not solid there (owner, 17 Dec 2026, St Andrews and Harris Bridges).
			var ec0: PackedFloat32Array = x0[0]
			var ec1: PackedFloat32Array = x1[0]
			var ey0 := (ec0[0] if side > 0.0 else ec0[ec0.size() - 1]) + GroundMeshes.Y_ROAD if faces_on_edge else y0
			var ey1 := (ec1[0] if side > 0.0 else ec1[ec1.size() - 1]) + GroundMeshes.Y_ROAD if faces_on_edge else y1
			if minf(h0, h1) >= MIN_PARAPET and not guard:
				parapet_gaps += 1
			# Wall height at each end: full, or less on a nose where a wall run starts or ends.
			var rise := RAILING if foot else PARAPET
			var g0 := rise * (noses[si] as PackedFloat32Array)[i] if guard else 0.0
			var g1 := rise * (noses[si] as PackedFloat32Array)[i + 1] if guard else 0.0
			# Outer face: the slab's fascia on a bridge, the retaining wall to the ground on a ramp.
			var bottom0 := maxf(0.0, ey0 - depth) if span_bridge else 0.0
			var bottom1 := maxf(0.0, ey1 - depth) if span_bridge else 0.0
			var top0 := ey0 + g0
			var top1 := ey1 + g1
			var outer_color := tint(FASCIA if span_bridge else WALL, road.id, seg_id)
			# A ramp's retaining wall blocks only where it is a real wall (a parapet stands on it, so it is
			# at least MIN_PARAPET high and not on another deck). Lower, it is a kerb-height strip, and at
			# ramp feet where streets lifted a few cm to meet the ramp overlap the approach, those strips
			# stood inside the carriageway and stopped cars dead (owner, 28 Nov 2026, Anna Arch flyover).
			_face(_v3(o0, bottom0), _v3(o1, bottom1), _v3(o1, top1), _v3(o0, top0), outer_color, not span_bridge and guard and foot_solid)
			if not guard:
				# The deck edge between the carriageway and the outer face; none where the edge lies on
				# another carriageway at both ends (that road's surface is there, and the pale strip on
				# it read as a stray wall or road marking across the junction).
				var flag := 1 if side > 0.0 else 2
				if not (faces_on_edge and bool(x0[flag]) and bool(x1[flag])):
					_face(_v3(o0, ey0), _v3(o1, ey1), _v3(e1, ey1), _v3(e0, ey0), tint(CONCRETE, road.id, seg_id), false)
				continue
			if foot:
				# A railing: posts and a rail as one thin solid strip.
				_face(_v3(e0, ey0), _v3(e1, ey1), _v3(e1, top1), _v3(e0, top0), RAIL, foot_solid)
				_face(_v3(e0, top0), _v3(e1, top1), _v3(o1, top1), _v3(o0, top0), RAIL, false)
				continue
			_face(_v3(e1, ey1), _v3(e0, ey0), _v3(e0, top0), _v3(e1, top1), tint(CONCRETE, road.id, seg_id + 1), true)
			_face(_v3(e0, top0), _v3(e1, top1), _v3(o1, top1), _v3(o0, top0), PARAPET_TOP, true)
		if span_bridge and minf(y0, y1) > depth + 0.15:
			var u0 := p0 + l0 * (half - tr0.x + PARAPET_WIDTH)
			var u1 := p1 + l1 * (half - tr1.x + PARAPET_WIDTH)
			var v0 := p0 - l0 * (half - tr0.y + PARAPET_WIDTH)
			var v1 := p1 - l1 * (half - tr1.y + PARAPET_WIDTH)
			_face(_v3(u1, y1 - depth), _v3(u0, y0 - depth), _v3(v0, y0 - depth), _v3(v1, y1 - depth), UNDERSIDE, false)
	if bridge:
		_piers(span, prof, foot, depth)


## Piers at fixed distances along the whole road (so neighbouring chunks agree).
func _piers(span: CityLayout.RoadSpan, prof: Profile, foot: bool, depth: float) -> void:
	var road := span.road
	var first := prof.along[0]
	var last := prof.along[prof.along.size() - 1]
	var k := ceili(first / PIER_SPACING)
	var dir_cache := prof.points
	while k * PIER_SPACING < last:
		var d := k * PIER_SPACING
		k += 1
		var j := 0
		while j < prof.along.size() - 2 and prof.along[j + 1] < d:
			j += 1
		var span_len := maxf(prof.along[j + 1] - prof.along[j], 1e-6)
		var t := clampf((d - prof.along[j]) / span_len, 0.0, 1.0)
		var h := lerpf(prof.heights[j], prof.heights[j + 1], t)
		if h < MIN_PIER and not (foot and h > 2.0):
			continue
		var p := dir_cache[j].lerp(dir_cache[j + 1], t)
		var u := (dir_cache[j + 1] - dir_cache[j]).normalized()
		var n := Vector2(u.y, -u.x)
		var top := h + GroundMeshes.Y_ROAD - depth
		var columns: Array[float] = [0.0]
		if road.width >= 12.0 and not foot:
			columns = [-road.width / 4.0, road.width / 4.0]
		var placed := false
		for off in columns:
			var c := p + n * off
			var col_half := Vector2(0.25, 0.25) if foot else Vector2(0.7, minf(1.1, road.width * 0.12))
			if _on_lower_road(c, road, h, col_half.y + 0.3):
				continue
			if clearway != null and (clearway.on_ground_rail(c, maxf(col_half.x, col_half.y) + 3.2) or clearway.on_deck(c)):
				continue
			_box(c, u, n, col_half, 0.0, top - (0.0 if foot else 0.7), PIER)
			placed = true
			piers += 1
			if not foot:
				pier_spots.append(Vector4(c.x, c.y, u.x, u.y))
				pier_sizes.append(Vector3(col_half.x, col_half.y, top - 0.7))
		if placed and not foot:
			_box(p, u, n, Vector2(0.6, road.width / 2.0 + 0.1), top - 0.7, top, tint(PIER, road.id, k))


## A closed box along u (half.x) and n (half.y) from y0 to y1: visual and collider.
func _box(c: Vector2, u: Vector2, n: Vector2, half: Vector2, y0: float, y1: float, color: Color) -> void:
	var corners: Array[Vector2] = [c - u * half.x - n * half.y, c + u * half.x - n * half.y, c + u * half.x + n * half.y, c - u * half.x + n * half.y]
	for i in 4:
		var a := corners[i]
		var b := corners[(i + 1) % 4]
		_face(_v3(a, y0), _v3(b, y0), _v3(b, y1), _v3(a, y1), color, true)
	_face(_v3(corners[0], y1), _v3(corners[1], y1), _v3(corners[2], y1), _v3(corners[3], y1), color, false)


## Side walls and a roof over a covered drivable road, open where another road crosses at ground
## level (G-151: covered sections instead of lowered roads; the ground is a flat plane).
func _cover(span: CityLayout.RoadSpan) -> void:
	var road := span.road
	var pts := road.points.slice(span.start, span.end + 1)
	if pts.size() < 2:
		return
	var ns := normals(pts)
	var half := road.width / 2.0 + 0.3
	covers += 1
	for i in pts.size() - 1:
		var a := pts[i]
		var b := pts[i + 1]
		if _crossed_at_ground((a + b) / 2.0, road):
			continue
		var l0 := ns[i]
		var l1 := ns[i + 1]
		var rail_reach := half + COVER_WALL + 3.5
		var steps := 1
		if clearway != null and clearway.segment_on_ground_rail(a, b, rail_reach):
			steps = maxi(1, ceili(a.distance_to(b) / 4.0))
		for step_i in steps:
			var t0 := float(step_i) / steps
			var t1 := float(step_i + 1) / steps
			var p0 := a.lerp(b, t0)
			var p1 := a.lerp(b, t1)
			if clearway != null and clearway.segment_on_ground_rail(p0, p1, rail_reach):
				continue
			var nl0 := l0.lerp(l1, t0).normalized()
			var nl1 := l0.lerp(l1, t1).normalized()
			# Where a deck runs over the covered road (an airport's departures level over its arrivals
			# road), the deck is the roof: the walls stop under its slab instead of standing up
			# through the road on it (11 Dec 2026: a 5.6 m wall along Departures Level Road).
			var roofed := false
			for side: float in [1.0, -1.0]:
				var a0 := p0 + nl0 * side * half
				var a1 := p1 + nl1 * side * half
				var b0 := p0 + nl0 * side * (half + COVER_WALL)
				var b1 := p1 + nl1 * side * (half + COVER_WALL)
				var over := minf(deck_over((a0 + a1) / 2.0, road), deck_over((b0 + b1) / 2.0, road))
				var wall := COVER_HEIGHT
				var fascia := COVER_HEIGHT + COVER_ROOF
				if over < fascia + PARAPET:
					wall = maxf(0.0, minf(wall, over - DEPTH))
					fascia = wall
					roofed = true
				if wall <= 0.0:
					continue
				_face(_v3(a1, 0.0), _v3(a0, 0.0), _v3(a0, wall), _v3(a1, wall), tint(WALL, road.id, i), true)
				_face(_v3(b0, 0.0), _v3(b1, 0.0), _v3(b1, fascia), _v3(b0, fascia), tint(FASCIA, road.id, i), true)
			if roofed:
				continue
			var w0 := p0 + nl0 * (half + COVER_WALL)
			var w1 := p1 + nl1 * (half + COVER_WALL)
			var v0 := p0 - nl0 * (half + COVER_WALL)
			var v1 := p1 - nl1 * (half + COVER_WALL)
			_face(_v3(w0, COVER_HEIGHT + COVER_ROOF), _v3(w1, COVER_HEIGHT + COVER_ROOF), _v3(v1, COVER_HEIGHT + COVER_ROOF), _v3(v0, COVER_HEIGHT + COVER_ROOF), CONCRETE, false)
			_face(_v3(w1, COVER_HEIGHT), _v3(w0, COVER_HEIGHT), _v3(v0, COVER_HEIGHT), _v3(v1, COVER_HEIGHT), UNDERSIDE, false)


## The lowest deck over `p` (a raised road's carriageway and parapets, not `road` itself), metres
## above the ground; INF when none is.
func deck_over(p: Vector2, road: Road) -> float:
	if layout == null:
		return INF
	var low: Array[float] = [INF]
	layout.segments_near(p, 24.0, func(ri: int, i: int) -> bool:
		var other := layout.roads[ri]
		if other.id == road.id or other.tunnel or not other.is_raised():
			return false
		var a := other.points[i]
		var b := other.points[i + 1]
		var q := Geometry2D.get_closest_point_to_segment(p, a, b)
		var h := other.height_at(i, a.distance_to(q) / maxf(a.distance_to(b), 0.01))
		if h >= 0.6 and q.distance_to(p) < other.width / 2.0 + PARAPET_WIDTH:
			low[0] = minf(low[0], h)
		return false)
	return low[0]


func _crossed_at_ground(p: Vector2, road: Road) -> bool:
	if layout == null:
		return false
	var hit := [false]
	layout.segments_near(p, 20.0, func(ri: int, i: int) -> bool:
		var other := layout.roads[ri]
		if other.id == road.id or other.tunnel or other.kind == &"footway":
			return false
		var q := Geometry2D.get_closest_point_to_segment(p, other.points[i], other.points[i + 1])
		if q.distance_to(p) < other.width / 2.0 + road.width / 2.0 + 1.0 and other.height_at(i, 0.5) < 0.5:
			hit[0] = true
		return hit[0])
	return hit[0]


## Collider bodies' face count (tests).
func face_count() -> int:
	var n := 0
	for f in faces:
		n += f.size() / 3
	return n
