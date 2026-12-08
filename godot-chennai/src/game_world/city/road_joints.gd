class_name RoadJoints
extends RefCounted
## How the roads of one chunk meet and end, worked out from the centre lines by rule so it holds
## everywhere (decision G-1901). Plain data on the chunk's worker; nothing is stored in the files.
##
## A road is drawn as one flat quad per segment, cut square at its ends (`GroundMeshes.ribbon`), with a
## disc at the bends inside a chunk's run. Where two carriageways meet at an angle (two pieces of a
## road joined end to end, a junction whose arms spread over more than a half turn, a bend that falls
## on a chunk's edge, a roundabout's pieces) the square cuts leave a wedge between them that nothing
## covers: the verge or bare earth shows through (`tests/tools/road_audit.gd`, 8 Dec 2026). The rule:
## - **Wedge fill**: at every node (shared point) whose neighbouring arms spread more than a straight
##   line apart, the sector between their end edges is filled with the surface of the arm drawn on
##   top, at its height (a raised arm's deck height), from the node out to each arm's half width.
##   Exactly the uncovered sector: it overlaps neither arm, so it cannot shimmer against them.
## - **Short end**: a road that ends 0-3 m short of another carriageway (OSM did not join them) is
##   carried on to 0.6 m inside it.
## - **Dead end**: a road that ends on nothing gets a dust apron round its end and, on a street with
##   traffic (not a service drive or a footway), a striped barricade across it (`RoadDetail`).
## - **Roundabout islands**: a ring (OSM `junction=roundabout`) wider than its carriageway gets a
##   kerbed lawn island inside it, drawn by the chunk that holds its centre.
## - **Paint across joins** (`continuation`): a main road whose way ends where another main road goes
##   on (a join, or a junction where only lanes and narrow streets meet) keeps its lane lines going;
##   they stop only at junctions of main roads and at real ends.
## Each node is handled once, by the chunk whose square holds it.

## Neighbouring arms more than a straight line plus this apart leave a wedge (radians).
const WEDGE_MIN := 0.02
## A road ending this close to another carriageway's edge is carried on into it (metres).
const SHORT_REACH := 3.0
const EXTEND_INTO := 0.6
## A road at least this long that ends on nothing is a street's dead end (barricade), metres.
const DEAD_MIN_LENGTH := 25.0
## Kinds that get a barricade at a dead end.
const BARRICADE_KINDS: Array[StringName] = [&"primary", &"secondary", &"tertiary", &"residential", &"motorway"]
## Streets narrower than this (lanes) end with the apron only; a barricade is for a street with traffic.
const BARRICADE_MIN_WIDTH := 6.0
## A main road's end gets a barricade only with no other road this near (metres).
const BARRICADE_CLEAR := 30.0
## Paint goes on across a join when the next main road turns off by at most this (radians).
const CONTINUE_TURN := 0.7
## Arc steps per radian of a wedge fill or apron.
const ARC_STEPS := 4.0


class Arm:
	extends RefCounted
	var road: Road
	var i: int = 0
	## Unit direction from the node along the arm.
	var dir: Vector2
	var half: float = 0.0
	var ends: bool = false
	## Surface height above the ground at the node (decks and ramps).
	var h: float = 0.0
	var angle: float = 0.0


## The sector between two arms: a fan from the node (`points[0]`) along the rim, drawn with the
## surface of `road` at height `h` above the ground.
class Fill:
	extends RefCounted
	var road: Road
	var h: float = 0.0
	var points: PackedVector2Array = PackedVector2Array()


## A road end that needs drawing: &"short" (carry on by `reach` metres along `dir`) or &"dead"
## (apron and maybe a barricade). `dir` points beyond the end.
class End:
	extends RefCounted
	var kind: StringName = &"dead"
	var road: Road
	var p: Vector2
	var dir: Vector2
	var reach: float = 0.0
	var barricade: bool = false


class Island:
	extends RefCounted
	var centre: Vector2
	var radius: float = 0.0


class Result:
	extends RefCounted
	var fills: Array[Fill] = []
	var ends: Array[End] = []
	var islands: Array[Island] = []


## Height of a road's surface above the ground at its point i (0 on the ground).
static func height_at_point(road: Road, i: int) -> float:
	if not road.is_raised():
		return 0.0
	return road.height_at(mini(i, road.points.size() - 2), 1.0 if i == road.points.size() - 1 else 0.0)


static func _dir(road: Road, i: int, step: int) -> Vector2:
	var p := road.points[i]
	var j := i + step
	while j >= 0 and j < road.points.size():
		var d := road.points[j] - p
		if d.length() > 0.05:
			return d.normalized()
		j += step
	return Vector2.ZERO


## Every drivable road vertex near `rect`, grouped by node key: key -> PackedInt64Array of
## road index * 65536 + point index.
static func vertices_near(layout: CityLayout, rect: Rect2) -> Dictionary[int, PackedInt64Array]:
	var by: Dictionary[int, PackedInt64Array] = {}
	var seen: Dictionary[int, bool] = {}
	for code in layout.segments_in(rect):
		var ri := code >> 16
		var road := layout.roads[ri]
		if road.kind == &"footway" or road.points.size() < 2:
			continue
		var s := code & 0xffff
		for i: int in [s, s + 1]:
			var vc := ri * 65536 + i
			if seen.has(vc):
				continue
			seen[vc] = true
			var key := CityLayout.node_key(road.points[i])
			if not by.has(key):
				by[key] = PackedInt64Array()
			by[key].append(vc)
	return by


## The arms meeting at one node (sorted by angle) from its vertices.
static func arms_of(layout: CityLayout, list: PackedInt64Array) -> Array[Arm]:
	var out: Array[Arm] = []
	for code in list:
		var road := layout.roads[code >> 16]
		var i := code & 0xffff
		var n := road.points.size()
		var h := height_at_point(road, i)
		for step: int in [-1, 1]:
			if (step < 0 and i == 0) or (step > 0 and i == n - 1):
				continue
			var d := _dir(road, i, step)
			if d == Vector2.ZERO:
				continue
			var a := Arm.new()
			a.road = road
			a.i = i
			a.dir = d
			a.half = road.width / 2.0
			a.ends = i == 0 or i == n - 1
			a.h = h
			a.angle = atan2(d.y, d.x)
			out.append(a)
	out.sort_custom(func(a: Arm, b: Arm) -> bool: return a.angle < b.angle)
	return out


## Everything a chunk draws for its joints and ends (nodes inside `square` only).
static func for_square(layout: CityLayout, square: Rect2, with_islands: bool = true) -> Result:
	var out := Result.new()
	var by := vertices_near(layout, square.grow(1.0))
	for key in by:
		var list := by[key]
		var first := layout.roads[list[0] >> 16]
		var p := first.points[list[0] & 0xffff]
		if not _owns(square, p):
			continue
		var arms := arms_of(layout, list)
		if arms.is_empty():
			continue
		if arms.size() == 1:
			var e := _end(layout, arms[0], p)
			if e != null:
				out.ends.append(e)
			continue
		if list.size() == 1 and not _chunk_edge(layout, first, list[0] & 0xffff):
			# One road bending inside a chunk's run: the ribbon's own disc closes it.
			continue
		for k in arms.size():
			var a := arms[k]
			var b := arms[(k + 1) % arms.size()]
			var theta := b.angle - a.angle
			if theta <= 0.0:
				theta += TAU
			if theta <= PI + WEDGE_MIN:
				continue
			# A step between the arms (a deck meeting the ground) is not bridged by a flat fill.
			if absf(a.h - b.h) > 0.1:
				continue
			out.fills.append(_fill(p, a, b, theta))
	if with_islands:
		out.islands = islands(layout, square)
	return out


## The short ends (`_end` kind &"short", carried on into the road they stop short of) of the roads
## ending inside `rect`, whichever chunk draws them: kerbs and footpaths keep off the piece that is
## carried on (G-1907).
static func short_ends(layout: CityLayout, rect: Rect2) -> Array[End]:
	var out: Array[End] = []
	var by := vertices_near(layout, rect)
	for key in by:
		var list := by[key]
		if list.size() != 1:
			continue
		var road := layout.roads[list[0] >> 16]
		var i := list[0] & 0xffff
		if (i != 0 and i != road.points.size() - 1) or not rect.has_point(road.points[i]):
			continue
		var arms := arms_of(layout, list)
		if arms.size() != 1:
			continue
		var e := _end(layout, arms[0], road.points[i])
		if e != null and e.kind == &"short":
			out.append(e)
	return out


## Half-open ownership so a node on a chunk edge belongs to exactly one chunk.
static func _owns(square: Rect2, p: Vector2) -> bool:
	return p.x >= square.position.x and p.x < square.end.x and p.y >= square.position.y and p.y < square.end.y


## Whether a road's interior point i is where its chunk runs change (no disc is drawn there).
static func _chunk_edge(layout: CityLayout, road: Road, i: int) -> bool:
	if i <= 0 or i >= road.points.size() - 1:
		return true
	return layout.cell_at((road.points[i - 1] + road.points[i]) * 0.5) != layout.cell_at((road.points[i] + road.points[i + 1]) * 0.5)


## The fan between arm a and arm b (b lies `theta` counter-clockwise of a, more than a half turn):
## from a's end edge (a's direction turned a quarter towards b) round to b's end edge, the radius
## going from a's half width to b's. Drawn with the surface of the arm on top.
static func _fill(p: Vector2, a: Arm, b: Arm, theta: float) -> Fill:
	var f := Fill.new()
	var top := a if road_rank(a.road) >= road_rank(b.road) else b
	f.road = top.road
	f.h = maxf(a.h, b.h)
	f.points.append(p)
	var from := a.angle + PI / 2.0
	var sector := theta - PI
	var steps := maxi(1, ceili(sector * ARC_STEPS))
	for s in steps + 1:
		var t := float(s) / steps
		var ang := from + sector * t
		f.points.append(p + Vector2(cos(ang), sin(ang)) * lerpf(a.half, b.half, t))
	return f


## Which carriageway is drawn on top where two meet (`GroundMeshes.road_y` without the surface): the
## fill takes that one's look so it matches the surface beside it.
static func road_rank(road: Road) -> int:
	if road.is_raised():
		return 3
	if road.kind == &"primary" or road.kind == &"trunk":
		return 2
	return 1 if road.is_main() else 0


## A road's free end: short of another carriageway (carried on), touching one (nothing to do) or
## dead (apron, and a barricade on streets with traffic).
static func _end(layout: CityLayout, arm: Arm, p: Vector2) -> End:
	var road := arm.road
	if road.tunnel or road.is_raised() and arm.h > 0.05:
		return null
	var beyond := -arm.dir
	var hit := _edge_ahead(layout, road, p, beyond)
	if hit <= 0.0:
		return null
	var e := End.new()
	e.road = road
	e.p = p
	e.dir = beyond
	if hit <= SHORT_REACH:
		e.kind = &"short"
		e.reach = hit + EXTEND_INTO
		return e
	e.kind = &"dead"
	e.reach = 0.0
	e.barricade = BARRICADE_KINDS.has(road.kind) and road.highway != &"service" and not road.roundabout and road.width >= BARRICADE_MIN_WIDTH and _length(road) >= DEAD_MIN_LENGTH
	# A main road that stops is nearly always a mapping gap (a carriageway split, a missed join),
	# not a closed road: no barricade when any other road is within BARRICADE_CLEAR of its end.
	if e.barricade and road.is_main() and _other_road_near(layout, road, p, BARRICADE_CLEAR):
		e.barricade = false
	return e


static func _other_road_near(layout: CityLayout, road: Road, p: Vector2, reach: float) -> bool:
	var hit := [false]
	layout.segments_near(p, reach, func(ri: int, i: int) -> bool:
		var other := layout.roads[ri]
		if other.id == road.id or other.kind == &"footway" or other.tunnel:
			return false
		if Geometry2D.get_closest_point_to_segment(p, other.points[i], other.points[i + 1]).distance_to(p) < reach:
			hit[0] = true
			return true
		return false)
	return bool(hit[0])


static func _length(road: Road) -> float:
	return road.total_length if road.total_length > 0.0 else road.length()


## Distance from a road's end along `dir` to the nearest other carriageway's edge: 0 when the end
## already lies on one, INF when none is within reach. Looks along the road's width (three rays).
static func _edge_ahead(layout: CityLayout, road: Road, p: Vector2, dir: Vector2) -> float:
	var best := [INF]
	var side := Vector2(-dir.y, dir.x) * road.width * 0.35
	layout.segments_near(p, SHORT_REACH + CityLayout.MAX_HALF_WIDTH, func(ri: int, i: int) -> bool:
		var other := layout.roads[ri]
		if other == road or other.id == road.id or other.kind == &"footway" or other.tunnel:
			return false
		if other.is_raised() and other.height_at(i, 0.5) > 0.3:
			return false
		var a := other.points[i]
		var b := other.points[i + 1]
		var r := other.width / 2.0
		if Geometry2D.get_closest_point_to_segment(p, a, b).distance_to(p) < r:
			best[0] = 0.0
			return true
		for o: Vector2 in [Vector2.ZERO, side, -side]:
			var d := _ray_capsule(p + o, dir, a, b, r)
			if d < float(best[0]):
				best[0] = d
		return false)
	return float(best[0])


## Distance along a ray (unit dir) from `o` to a capsule a-b of radius r, or INF (sampled every
## 0.25 m up to SHORT_REACH: short and exact enough for a 3 m reach).
static func _ray_capsule(o: Vector2, dir: Vector2, a: Vector2, b: Vector2, r: float) -> float:
	var t := 0.0
	while t <= SHORT_REACH + 0.01:
		var q := o + dir * t
		if Geometry2D.get_closest_point_to_segment(q, a, b).distance_squared_to(q) < r * r:
			return t
		t += 0.25
	return INF


## Rings (roads flagged roundabout joined end to end) whose centre lies in `square`, with the island
## inside them: a circle round the centre clear of the carriageway by 0.3 m, when at least 1.5 m.
static func islands(layout: CityLayout, square: Rect2) -> Array[Island]:
	var out: Array[Island] = []
	var ring: Array[int] = []
	var seen: Dictionary[int, bool] = {}
	for code in layout.segments_in(square.grow(150.0)):
		var ri := code >> 16
		if seen.has(ri):
			continue
		seen[ri] = true
		if layout.roads[ri].roundabout and layout.roads[ri].points.size() >= 2:
			ring.append(ri)
	if ring.is_empty():
		return out
	# Pieces joined end to end form one ring.
	var parent: Dictionary[int, int] = {}
	var at: Dictionary[int, int] = {}
	for ri in ring:
		parent[ri] = ri
	for ri in ring:
		var pts := layout.roads[ri].points
		for p: Vector2 in [pts[0], pts[pts.size() - 1]]:
			var key := CityLayout.node_key(p)
			if at.has(key):
				var x := _root(parent, at[key])
				var y := _root(parent, ri)
				if x != y:
					parent[x] = y
			else:
				at[key] = ri
	var groups: Dictionary[int, Array] = {}
	for ri in ring:
		var root := _root(parent, ri)
		if not groups.has(root):
			groups[root] = []
		(groups[root] as Array).append(ri)
	for root: int in groups:
		var c := Vector2.ZERO
		var n := 0
		for ri: int in groups[root]:
			var pts := layout.roads[ri].points
			for k in pts.size() - 1:
				c += pts[k]
				n += 1
		if n < 3:
			continue
		c /= n
		if not _owns(square, c):
			continue
		var inner := INF
		for ri: int in groups[root]:
			var road := layout.roads[ri]
			for k in road.points.size() - 1:
				inner = minf(inner, Geometry2D.get_closest_point_to_segment(c, road.points[k], road.points[k + 1]).distance_to(c) - road.width / 2.0)
		# Any other road through the ring (an arm crossing it, a ramp) bounds the island too, so its lawn
		# and kerb never cross a carriageway; a deck high over it does not count.
		var members: Dictionary[int, bool] = {}
		for ri: int in groups[root]:
			members[ri] = true
		var bound: Array = [inner]
		layout.segments_near(c, maxf(inner, 0.0) + CityLayout.MAX_HALF_WIDTH, func(ri: int, i: int) -> bool:
			var road := layout.roads[ri]
			if members.has(ri) or road.kind == &"footway" or road.tunnel:
				return false
			var a := road.points[i]
			var b := road.points[i + 1]
			var q := Geometry2D.get_closest_point_to_segment(c, a, b)
			if road.is_raised():
				var t := 0.0 if a.distance_to(b) < 0.01 else a.distance_to(q) / a.distance_to(b)
				if road.height_at(i, t) > 3.0:
					return false
			bound[0] = minf(float(bound[0]), q.distance_to(c) - road.width / 2.0)
			return false)
		inner = float(bound[0])
		# A ring must go round its centre: an open arc (a ring cut by the tile's margin) is skipped.
		var turn := 0.0
		for ri: int in groups[root]:
			var pts := layout.roads[ri].points
			for k in pts.size() - 1:
				turn += (pts[k] - c).angle_to(pts[k + 1] - c)
		if absf(turn) < TAU * 0.8 or inner - 0.3 < 1.5:
			continue
		var isl := Island.new()
		isl.centre = c
		isl.radius = inner - 0.3
		out.append(isl)
	return out


static func _root(parent: Dictionary[int, int], x: int) -> int:
	var y := x
	while parent[y] != y:
		y = parent[y]
	return y


## How many different main roads (6 m wide or more) meet at a node: pieces of one road (same name, or
## same way when unnamed) count once. Two or more is a junction where people cross (G-1903).
static func main_roads_at(layout: CityLayout, p: Vector2) -> int:
	var key := CityLayout.node_key(p)
	var names: Dictionary[String, bool] = {}
	layout.segments_near(p, 1.0, func(ri: int, i: int) -> bool:
		var road := layout.roads[ri]
		if not road.is_main() or road.width < 6.0 or road.tunnel:
			return false
		if CityLayout.node_key(road.points[i]) != key and CityLayout.node_key(road.points[i + 1]) != key:
			return false
		names[road.name if road.name != "" else "#%d" % road.id] = true
		return false)
	return names.size()


## The main road whose way goes on where `road` ends (at its first point when `at_start`), so lane
## lines run through: exactly one other main arm ending at the node, turning off by at most
## CONTINUE_TURN, and no other arm that is a main road or 6 m wide. Null when the lines must stop.
static func continuation(layout: CityLayout, road: Road, at_start: bool) -> Road:
	var n := road.points.size()
	if n < 2:
		return null
	var p := road.points[0] if at_start else road.points[n - 1]
	var key := CityLayout.node_key(p)
	var arrive := (road.points[0] - road.points[1]).normalized() if at_start else (road.points[n - 1] - road.points[n - 2]).normalized()
	var partner: Array = [null, 0]
	var blocked := [false]
	layout.segments_near(p, 1.0, func(ri: int, i: int) -> bool:
		var other := layout.roads[ri]
		if other == road or other.kind == &"footway":
			return false
		for j: int in [i, i + 1]:
			if CityLayout.node_key(other.points[j]) != key:
				continue
			var m := other.points.size()
			var wide := other.is_main() or other.width >= 6.0
			if not wide:
				continue
			if other.id == road.id:
				continue
			if (j == 0 or j == m - 1) and other.is_main():
				var leave := _dir(other, j, 1 if j == 0 else -1)
				if leave != Vector2.ZERO and absf(arrive.angle_to(leave)) <= CONTINUE_TURN:
					if partner[0] != other:
						partner[0] = other
						partner[1] = int(partner[1]) + 1
					continue
			blocked[0] = true
		return false)
	if blocked[0] or int(partner[1]) != 1:
		return null
	return partner[0] as Road
