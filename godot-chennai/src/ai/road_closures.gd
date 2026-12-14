class_name RoadClosures
extends RefCounted
## Lanes and pavements closed by road works (G-637), for the traffic and the walkers
## (`AgentSystem.closures`). Each closure is a straight box beside a road's centre line: from `a`
## to `b` along it, a band of metres out on one side. Pure data, built from `RoadWorks.Site`s by
## the layer and handed to the AI between steps (never while a step runs).
##
## - Vehicles whose lane would touch the band (plus `clearance`) move out of it towards the middle
##   of the road: gradually over `taper` metres before the box in their direction of travel, back
##   over a few metres after it. Traffic the other way is untouched.
## - Walkers: a verge inside a band is blocked (`blocks`: they choose the other side of the street
##   where they can); one already walking on that side steps onto the road's edge beside the
##   barriers (`walker_lane`) and back onto the verge after it.

## Metres after a box in which a shifted vehicle eases back into its lane.
const AFTER := 6.0
## Metres before a box by which a vehicle is fully out of the closed lane, and after it in which it
## stays out: vehicles steer at a point ahead of their front (`AgentPresets.Settings.look_ahead`)
## and lag a little behind their line, so the shift starts early and ends late (G-637).
const LEAD := 4.0
const HOLD := 12.0
## Metres before and after a box in which a walker steps out and back, and how far before (and
## after) it they are already out: walkers steer at a point ahead and lag behind their line.
const WALK_EASE := 4.0
const WALK_LEAD := 1.5
## Metres between the barrier line and a walker stepping round it on the road.
const WALK_ASIDE := 0.6


class Closure:
	extends RefCounted
	var road_id: int = 0
	## Centre-line points of the box's two ends (world metres), and the unit direction a -> b.
	var a: Vector2 = Vector2.ZERO
	var b: Vector2 = Vector2.ZERO
	var dir: Vector2 = Vector2(0, -1)
	var length: float = 0.0
	## Band, metres left of a -> b (signed): from `lo` to `hi`.
	var lo: float = 0.0
	var hi: float = 0.0
	## Metres vehicles keep from the band (more where walkers step round on the road).
	var clearance: float = 0.3
	## Lead-in for vehicles coming towards the box, metres.
	var taper: float = 14.0
	## Whether walkers are closed out of it (a pavement closure).
	var pavement: bool = false
	var _mid: Vector2 = Vector2.ZERO
	var _reach_sq: float = 0.0

	func setup() -> void:
		length = a.distance_to(b)
		dir = (b - a) / maxf(length, 0.001)
		_mid = (a + b) * 0.5
		var r := length / 2.0 + taper + LEAD + HOLD + AFTER + absf(hi) + absf(lo) + 4.0
		_reach_sq = r * r

	## Along (from a) and left-of-dir coordinates of a point.
	func coords(p: Vector2) -> Vector2:
		var r := p - a
		return Vector2(r.dot(dir), r.x * dir.y - r.y * dir.x)

	func near(p: Vector2) -> bool:
		return p.distance_squared_to(_mid) < _reach_sq


var list: Array[Closure] = []
## Bumped on every change (the AI's caches compare it).
var version: int = 0


func is_empty() -> bool:
	return list.is_empty()


## A closure from a road works site. `pavement` sites close walkers out and keep vehicles a walker's
## width further off; `lane` sites keep vehicles a little off the barriers.
static func from_site(s: RoadWorks.Site) -> Closure:
	var c := Closure.new()
	c.road_id = s.road_id
	c.a = s.centre - s.dir * (s.length / 2.0)
	c.b = s.centre + s.dir * (s.length / 2.0)
	c.pavement = s.kind == &"pavement"
	if s.side > 0.0:
		c.lo = s.band.x
		c.hi = s.band.y
	else:
		c.lo = -s.band.y
		c.hi = -s.band.x
	c.clearance = 1.3 if c.pavement else 0.6
	c.taper = RoadWorks.TAPER
	c.setup()
	return c


static func from_sites(sites: Array[RoadWorks.Site]) -> RoadClosures:
	var out := RoadClosures.new()
	for s in sites:
		out.list.append(from_site(s))
	out.version = sites.size()
	return out


## Lane offset (metres left of the centre line in the direction of travel `travel`) for a vehicle
## of half width `half_width` at `pos` on road `road_id` that would drive at `lane`.
func vehicle_lane(road_id: int, pos: Vector2, travel: Vector2, lane: float, half_width: float) -> float:
	var out := lane
	for c in list:
		if c.road_id != road_id or not c.near(pos):
			continue
		var same := travel.dot(c.dir)
		if absf(same) < 0.8:
			continue
		var sgn := 1.0 if same > 0.0 else -1.0
		var q := c.coords(pos)
		# Distance into the box in the direction of travel: negative before it.
		var into := q.x if sgn > 0.0 else c.length - q.x
		var w := 0.0
		if into >= -LEAD and into <= c.length + HOLD:
			w = 1.0
		elif into < -LEAD and into > -LEAD - c.taper:
			w = 1.0 + (into + LEAD) / c.taper
		elif into > c.length + HOLD and into < c.length + HOLD + AFTER:
			w = 1.0 - (into - c.length - HOLD) / AFTER
		if w <= 0.0:
			continue
		var lc := out * sgn
		var shifted := lc
		if c.lo > 0.0:
			# Band on the left of a -> b: keep the right edge of the body clear of its inner edge.
			if lc + half_width > c.lo - c.clearance and lc - half_width < c.hi:
				shifted = c.lo - c.clearance - half_width
		elif c.hi < 0.0:
			if lc - half_width < c.hi + c.clearance and lc + half_width > c.lo:
				shifted = c.hi + c.clearance + half_width
		if shifted == lc:
			continue
		out = lerpf(lc, shifted, clampf(w, 0.0, 1.0)) * sgn
	return out


## Walker offset (metres left of the centre line along `travel`) for someone walking at `lane`
## on road `road_id`, plus their side-step `dodge`: on the road's edge beside a closed pavement,
## else unchanged. Beside the box a side-step never reaches past the edge into it.
func walker_lane(road_id: int, pos: Vector2, travel: Vector2, lane: float, dodge: float = 0.0) -> float:
	var out := lane
	for c in list:
		if not c.pavement or c.road_id != road_id or not c.near(pos):
			continue
		var same := travel.dot(c.dir)
		if absf(same) < 0.8:
			continue
		var sgn := 1.0 if same > 0.0 else -1.0
		var q := c.coords(pos)
		var lc := out * sgn
		if lc < c.lo or lc > c.hi:
			continue
		var w := 0.0
		if q.x >= -WALK_LEAD and q.x <= c.length + WALK_LEAD:
			w = 1.0
		elif q.x < -WALK_LEAD and q.x > -WALK_LEAD - WALK_EASE:
			w = 1.0 + (q.x + WALK_LEAD) / WALK_EASE
		elif q.x > c.length + WALK_LEAD and q.x < c.length + WALK_LEAD + WALK_EASE:
			w = 1.0 - (q.x - c.length - WALK_LEAD) / WALK_EASE
		if w <= 0.0:
			continue
		var edge := c.lo - WALK_ASIDE if c.lo > 0.0 else c.hi + WALK_ASIDE
		var r := lerpf(lc, edge, w) + dodge * sgn
		if q.x >= -WALK_LEAD and q.x <= c.length + WALK_LEAD:
			r = minf(r, edge) if c.lo > 0.0 else maxf(r, edge)
		return r * sgn
	return out + dodge


## Whether a point is inside a closed pavement (walkers' verges there are blocked), or inside any
## closure when `any` (spawning keeps clear of the boxes).
func blocks(p: Vector2, any: bool = false) -> bool:
	for c in list:
		if (not c.pavement and not any) or not c.near(p):
			continue
		var q := c.coords(p)
		if q.x >= -1.0 and q.x <= c.length + 1.0 and q.y >= c.lo - 0.2 and q.y <= c.hi + 0.2:
			return true
	return false
