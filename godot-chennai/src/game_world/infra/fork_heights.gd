class_name ForkHeights
extends RefCounted
## Where a ramp leaves a road that goes on along the ground, both stay drivable at once
## (decision G-760). Node-free, run once per tile on the road pieces as they are read
## (`RegionalWorldSource.tile_roads`), so the drawn surface, the colliders, the traffic and the
## pedestrians all see the same heights.
##
## OpenStreetMap draws a fork as two centre lines leaving one node at a small angle, so for tens
## of metres the two carriageways lie on top of each other. The height rule (G-151) starts a ramp
## climbing at once, so inside that stretch the ramp's surface stood up to 2 m above the other
## road's lanes with its retaining wall running diagonally across them: whoever drove on (the
## player on the ground road, or up the ramp past the ground road's edge) hit a wall, while the
## traffic, which does not collide, went through it (owner, 29 Nov 2026: "I take the bridge, an
## NPC goes down the road; that should happen in parallel, but I'm stuck").
##
## The rule: for every pair of drivable roads leaving one node within ANGLE of each other, the
## one whose height changes (the climber: a ramp leaving the ground or a deck) is held within BAND
## of the other while their carriageways (plus a parapet) overlap, and climbs at most GRADE
## from there: a lower and an upper envelope over the road's own heights, so the climb starts
## where the carriageways separate and catches up with the original ramp further on. Within
## BAND the two surfaces meet at the half-way line (G-741, `DeckMeshes.edge_height`) with no wall,
## and the ramp's wall stands only once it is beside the other road. Both ends of a changed run
## keep their heights where they join another road (a deck, the next piece).

## How far apart the two surfaces may be where the carriageways overlap, m: nearly one plane, as
## the pavement of a real fork (half-way between two height samples up to BAND + 2.5 m * GRADE,
## 0.31 m, inside G-741's 0.6 m snap). 0.35 left a 0.5 m cross slope a car met at 70 km/h.
const BAND := 0.1
## Steepest climb the rule makes where it moves a ramp's foot (1 in 12; the ramps themselves are
## 1 in 20 or 1 in 14, G-151; vehicles pitch with the road, G-740).
const GRADE := 1.0 / 12.0
## The second pass for short ramps that cannot start that late at GRADE (1 in 8; a bus pitches to
## 0.3 rad, G-740).
const STEEP := 1.0 / 8.0
## Roads leaving a node closer than this (degrees) form a fork.
const ANGLE := 40.0
## How far along each road the overlap is followed, m.
const REACH := 110.0
## Forks whose carriageways overlap for longer than this are two roads mapped side by side, not a
## ramp leaving a road: left alone (m).
const MAX_RUN := 100.0
## Sample spacing along the roads, m.
const STEP := 1.0
## Parapet and wall outside a carriageway edge, m (DeckMeshes.PARAPET_WIDTH).
const SIDE := 0.3
## A pair whose heights differ less than this inside the overlap needs nothing (G-741 snaps it).
const SNAP := 0.6
## A climber that is this high while still over the other carriageway is a deck over that road
## (or two roads mapped on top of each other for good): its heights are left alone.
const MAX_FIX := 3.0

## False leaves the heights as read (before/after measurements only; set before reading a tile).
static var enabled: bool = true
## Road ids the rule could not bind (their bounds crossed: pinned ends too close), recorded only
## when `record` is set (the probe, one thread).
static var record: bool = false
static var skipped: Dictionary = {}


## One fork or landing: two roads leaving `node`, how long their carriageways overlap and how far
## apart their surfaces get there. `climber` is the one whose height is bound (or would be).
class Pair:
	extends RefCounted
	var node := Vector2.ZERO
	var climber: Road
	var other: Road
	## Metres along the climber from the node to where the carriageways no longer overlap.
	var overlap := 0.0
	## Largest height difference inside the overlap, m (before any change).
	var gap := 0.0
	## The climber's height where the overlap ends, m.
	var clear_height := 0.0
	## True when the climber is above MAX_FIX while still over the other road (left alone).
	var long := false


## A line followed from a node along one road and on through the roads that continue it.
class Track:
	extends RefCounted
	var pts := PackedVector2Array()
	var hs := PackedFloat32Array()
	## Per sample: index of the road in the list, and metres along that road.
	var road_of := PackedInt32Array()
	var d_of := PackedFloat32Array()
	## Per sample: metres along the track from the node.
	var s_of := PackedFloat32Array()
	## Per road on the track: [road index, track distance where it is entered, metres along the
	## road there, +1 or -1 (the way along the road)].
	var legs: Array[Array] = []
	var width := 0.0


static func _drivable(r: Road) -> bool:
	return r.kind != &"footway" and not r.tunnel and r.points.size() >= 2


static func _key(p: Vector2) -> Vector2i:
	return Vector2i(roundi(p.x * 10.0), roundi(p.y * 10.0))


## What the tracks need: the roads, the points where they meet, and each road's distances along.
class Net:
	extends RefCounted
	var roads: Array[Road] = []
	## Point -> [Vector2i(road index, point index)] for every point a raised road passes through
	## and every road end (where tracks go on).
	var index: Dictionary = {}
	## Road index -> distance along it to each point.
	var alongs: Dictionary = {}

	func along_of(ri: int) -> PackedFloat32Array:
		var r := roads[ri]
		if r.along.size() == r.points.size():
			return r.along
		if alongs.has(ri):
			return alongs[ri]
		var out := PackedFloat32Array()
		out.resize(r.points.size())
		var run := 0.0
		for i in r.points.size():
			if i > 0:
				run += r.points[i - 1].distance_to(r.points[i])
			out[i] = run
		alongs[ri] = out
		return out


## The meeting points of a tile's roads (cheap when it has no raised road).
static func net_of(roads: Array[Road]) -> Net:
	var n := Net.new()
	n.roads = roads
	var raised: Dictionary = {}
	for r in roads:
		if r.is_raised() and _drivable(r):
			for p in r.points:
				raised[_key(p)] = true
	if raised.is_empty():
		return n
	for ri in roads.size():
		var r := roads[ri]
		if not _drivable(r):
			continue
		var last := r.points.size() - 1
		for k in r.points.size():
			var key := _key(r.points[k])
			if k != 0 and k != last and not raised.has(key):
				continue
			if not n.index.has(key):
				n.index[key] = []
			(n.index[key] as Array).append(Vector2i(ri, k))
	return n


## Follows road `ri` from point `k` the way `dir` (+1 to higher indices), then the road that
## continues it most nearly straight at each end, for `reach` metres, a sample every STEP.
static func track(net: Net, ri: int, k: int, dir: int, reach: float) -> Track:
	var roads := net.roads
	var t := Track.new()
	t.width = roads[ri].width
	var cur := ri
	var seg := k if dir > 0 else k - 1
	var sign := dir
	var s := 0.0
	var used: Dictionary = {}
	var al := net.along_of(cur)
	var d := al[k]
	while true:
		var r := roads[cur]
		used[cur] = true
		t.legs.append([cur, s, d, sign])
		var n := r.points.size()
		var end := al[n - 1] if sign > 0 else 0.0
		while s <= reach:
			# The segment holding d.
			while sign > 0 and seg < n - 2 and al[seg + 1] < d:
				seg += 1
			while sign < 0 and seg > 0 and al[seg] > d:
				seg -= 1
			seg = clampi(seg, 0, n - 2)
			var u := clampf((d - al[seg]) / maxf(al[seg + 1] - al[seg], 1e-6), 0.0, 1.0)
			var p := r.points[seg].lerp(r.points[seg + 1], u)
			if t.pts.is_empty() or t.pts[t.pts.size() - 1].distance_to(p) > 1e-3:
				t.pts.append(p)
				t.hs.append(r.height_along(d))
				t.road_of.append(cur)
				t.d_of.append(d)
				t.s_of.append(s)
			var left := (end - d) * sign
			if left <= 1e-3:
				break
			var step := minf(STEP, left)
			s += step
			d += step * sign
		if s > reach:
			break
		# The road that continues from this end most nearly straight (the next piece first).
		var at := r.points[n - 1] if sign > 0 else r.points[0]
		var last := r.points[n - 2] if sign > 0 else r.points[1]
		var heading := (at - last).normalized()
		var best := -1
		var best_k := 0
		var best_sign := 1
		var best_dot := 0.8
		for e: Vector2i in net.index.get(_key(at), []):
			if used.has(e.x):
				continue
			var o := roads[e.x]
			for way: int in [1, -1]:
				var nk := e.y + way
				if nk < 0 or nk >= o.points.size():
					continue
				var dot := (o.points[nk] - o.points[e.y]).normalized().dot(heading)
				if o.id == r.id:
					dot += 1.0
				if dot > best_dot:
					best_dot = dot
					best = e.x
					best_k = e.y
					best_sign = way
		if best < 0:
			break
		cur = best
		al = net.along_of(cur)
		d = al[best_k]
		sign = best_sign
		seg = best_k if sign > 0 else best_k - 1
	return t


## Distance from p to a track's line between samples `from` and `to`, the track's height at the
## nearest point and the index of the segment it is on.
static func _nearest(t: Track, p: Vector2, from: int, to: int) -> Vector3:
	var best := INF
	var h := t.hs[0]
	var at := from
	for i in range(maxi(from, 0), mini(to, t.pts.size() - 1)):
		var a := t.pts[i]
		var ab := t.pts[i + 1] - a
		var len2 := ab.length_squared()
		var u := 0.0 if len2 < 1e-9 else clampf((p - a).dot(ab) / len2, 0.0, 1.0)
		var dd := (a + ab * u).distance_squared_to(p)
		if dd < best:
			best = dd
			h = lerpf(t.hs[i], t.hs[i + 1], u)
			at = i
	return Vector3(sqrt(best), h, at)


## Samples of `a` (from the node on) whose carriageway overlaps `b`'s: per sample, the height of
## b there. Both tracks leave the same node a sample a metre, so the nearest part of b is looked
## for in a window that moves along with a.
static func _overlap(a: Track, b: Track) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var reach := (a.width + b.width) / 2.0 + SIDE
	var j := 0
	for m in a.pts.size():
		var n := _nearest(b, a.pts[m], j - 3, j + 12)
		if n.x >= reach:
			break
		out.append(n.y)
		j = int(n.z)
	return out


## Direction from point k of a road the way `dir`, to the point about 5 m on (or its last).
static func _heading(r: Road, k: int, dir: int) -> Vector2:
	var j := k + dir
	while j + dir >= 0 and j + dir < r.points.size() and r.points[j].distance_to(r.points[k]) < 5.0:
		j += dir
	return (r.points[j] - r.points[k]).normalized()


## Every fork or landing among a tile's roads (pairs leaving one node within ANGLE, at least one
## of them raised). `tracks_out` gets [climber track, the other's heights over its overlap].
static func pairs(roads: Array[Road], tracks_out: Array = [], net: Net = null) -> Array[Pair]:
	var out: Array[Pair] = []
	if net == null:
		net = net_of(roads)
	var min_cos := cos(deg_to_rad(ANGLE))
	for key: Vector2i in net.index:
		var list: Array = net.index[key]
		if list.size() < 2:
			continue
		for x in list.size():
			for y in range(x + 1, list.size()):
				var ea: Vector2i = list[x]
				var eb: Vector2i = list[y]
				var ra := roads[ea.x]
				var rb := roads[eb.x]
				if ra.id == rb.id or (not ra.is_raised() and not rb.is_raised()):
					continue
				for da: int in [1, -1]:
					if ea.y + da < 0 or ea.y + da >= ra.points.size():
						continue
					for db: int in [1, -1]:
						if eb.y + db < 0 or eb.y + db >= rb.points.size():
							continue
						if _heading(ra, ea.y, da).dot(_heading(rb, eb.y, db)) < min_cos:
							continue
						var ta := track(net, ea.x, ea.y, da, REACH)
						var tb := track(net, eb.x, eb.y, db, REACH)
						if ta.pts.size() < 3 or tb.pts.size() < 3:
							continue
						var oa := _overlap(ta, tb)
						var ob := _overlap(tb, ta)
						var ca := 0.0
						for m in oa.size():
							ca = maxf(ca, absf(ta.hs[m] - ta.hs[0]))
						var cb := 0.0
						for m in ob.size():
							cb = maxf(cb, absf(tb.hs[m] - tb.hs[0]))
						var climb := ta if ca >= cb else tb
						var under := oa if ca >= cb else ob
						var p := Pair.new()
						p.node = ra.points[ea.y]
						p.climber = roads[climb.road_of[0]]
						p.other = rb if ca >= cb else ra
						p.overlap = climb.s_of[mini(under.size(), climb.s_of.size() - 1)]
						# Overlapping to the end of what was followed: two roads mapped side by side.
						p.long = under.size() >= climb.pts.size() or p.overlap > MAX_RUN
						for m in under.size():
							p.gap = maxf(p.gap, absf(climb.hs[m] - under[m]))
							if absf(climb.hs[m] - under[m]) > MAX_FIX:
								p.long = true
						p.clear_height = climb.hs[mini(under.size(), climb.hs.size() - 1)]
						out.append(p)
						tracks_out.append([climb, under])
	return out


## Binds the climbers of every fork (see the class notes). Returns the number of road pieces
## whose heights changed. Call once per tile, before the roads are shared between threads.
static func apply(roads: Array[Road]) -> int:
	if not enabled:
		return 0
	var failed: Dictionary = {}
	var changed := _bind(roads, GRADE, failed)
	if not failed.is_empty():
		# Short ramps whose far end is too near: a second pass at STEEP for what is left.
		failed.clear()
		changed += _bind(roads, STEEP, failed)
	if record:
		skipped.merge(failed)
	return changed


static func _bind(roads: Array[Road], grade: float, failed: Dictionary) -> int:
	var cone := 20.0 / grade
	var tracks: Array = []
	var net := net_of(roads)
	var found := pairs(roads, tracks, net)
	# Per road index: [upper bounds, lower bounds] per height sample.
	var bounds: Dictionary = {}
	for i in found.size():
		if found[i].gap < SNAP or found[i].long:
			continue
		var climb: Track = tracks[i][0]
		var under: PackedFloat32Array = tracks[i][1]
		for leg: Array in climb.legs:
			var ri: int = leg[0]
			var r := roads[ri]
			if not r.is_raised():
				continue
			var s0: float = leg[1]
			var d0: float = leg[2]
			var sign: int = leg[3]
			if not bounds.has(ri):
				var up := PackedFloat32Array()
				var lo := PackedFloat32Array()
				up.resize(r.heights.size())
				lo.resize(r.heights.size())
				up.fill(INF)
				lo.fill(-INF)
				bounds[ri] = [up, lo]
			var b: Array = bounds[ri]
			var up2: PackedFloat32Array = b[0]
			var lo2: PackedFloat32Array = b[1]
			var length := _length(r)
			# Only samples a cone can still reach below the highest deck (|s| < cone).
			var span := climb.s_of[under.size() - 1]
			var d_a := d0 + (-cone - s0) * sign
			var d_b := d0 + (span + cone - s0) * sign
			var j0 := maxi(0, floori(minf(d_a, d_b) / r.height_step))
			var j1 := mini(r.heights.size() - 1, ceili(maxf(d_a, d_b) / r.height_step))
			for j in range(j0, j1 + 1):
				var dj := minf(j * r.height_step, length)
				var sj := s0 + (dj - d0) * sign
				for m in under.size():
					var run := absf(sj - climb.s_of[m]) * grade
					up2[j] = minf(up2[j], under[m] + BAND + run)
					lo2[j] = maxf(lo2[j], under[m] - BAND - run)
			bounds[ri] = [up2, lo2]
	if bounds.is_empty():
		return 0
	# Ends where a changed road joins another road keep their height (pinned), unless the other
	# road there changes the same way; a few passes settle it.
	var index := net.index
	var fresh: Dictionary = {}
	for pass_no in 5:
		fresh = _fresh(roads, bounds, failed)
		var pinned := false
		for ri: int in fresh:
			var r := roads[ri]
			var hs: PackedFloat32Array = fresh[ri]
			for end: int in [0, r.points.size() - 1]:
				var j := 0 if end == 0 else hs.size() - 1
				if absf(hs[j] - r.heights[j]) < 0.02:
					continue
				var mine := hs[j]
				var clash := false
				for e: Vector2i in index.get(_key(r.points[end]), []):
					if e.x == ri:
						continue
					var o := roads[e.x]
					var od := net.along_of(e.x)[e.y]
					var oh := o.height_along(od)
					if fresh.has(e.x):
						oh = _height_of(o, fresh[e.x], od)
					if absf(oh - mine) > 0.05 and absf(oh - r.heights[j]) < 0.05:
						clash = true
				# A piece continued in a tile not read here keeps its end.
				var cut := (end == 0 and r.offset_along > 0.01) or (end > 0 and r.total_length > 0.0 and r.offset_along + _length(r) < r.total_length - 0.5)
				if clash or cut:
					var b: Array = bounds[ri]
					var up: PackedFloat32Array = b[0]
					var lo: PackedFloat32Array = b[1]
					var length := _length(r)
					var d_end := 0.0 if end == 0 else length
					for k in hs.size():
						var run := absf(minf(k * r.height_step, length) - d_end) * grade
						up[k] = minf(up[k], r.heights[j] + run)
						lo[k] = maxf(lo[k], r.heights[j] - run)
					bounds[ri] = [up, lo]
					pinned = true
		if not pinned:
			break
	var changed := 0
	fresh = _fresh(roads, bounds, failed)
	for ri: int in fresh:
		var r := roads[ri]
		var hs: PackedFloat32Array = fresh[ri]
		var moved := false
		for j in hs.size():
			if absf(hs[j] - r.heights[j]) > 0.01:
				moved = true
		if moved:
			r.set_heights(hs, r.height_step)
			changed += 1
	return changed


## Length of a raised road piece (its distances along are set with its heights).
static func _length(r: Road) -> float:
	return r.along[r.along.size() - 1] if not r.along.is_empty() else 0.0


## Height at d along a road from a given sample list (as `Road.height_along`).
static func _height_of(r: Road, hs: PackedFloat32Array, d: float) -> float:
	var last := hs.size() - 1
	if last < 1:
		return hs[0] if last == 0 else 0.0
	var k := clampi(floori(d / r.height_step), 0, last - 1)
	var span_end := minf((k + 1) * r.height_step, _length(r))
	var span := maxf(span_end - k * r.height_step, 1e-4)
	return lerpf(hs[k], hs[k + 1], clampf((d - k * r.height_step) / span, 0.0, 1.0))


## New heights per road index from its bounds (roads whose bounds cannot all be met are left out).
static func _fresh(roads: Array[Road], bounds: Dictionary, failed: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for ri: int in bounds:
		var r := roads[ri]
		var b: Array = bounds[ri]
		var up: PackedFloat32Array = b[0]
		var lo: PackedFloat32Array = b[1]
		var hs := r.heights.duplicate()
		var ok := true
		for j in hs.size():
			if lo[j] > up[j] + 1e-4:
				ok = false
				failed[r.id] = true
				break
			hs[j] = maxf(0.0, clampf(hs[j], lo[j], up[j]))
		if ok:
			out[ri] = hs
	return out
