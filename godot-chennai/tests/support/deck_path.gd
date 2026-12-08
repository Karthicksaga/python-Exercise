extends RefCounted
## A drivable line over a deck for the bridge tests and `bridge_drive_probe.gd` (not a test file):
## from the ground before a flyover's ramp, up, over the deck and down to the ground again (60 m
## further each way), following the roads joined end to end in the direction of travel. Two-way
## roads are driven in the left lane (India drives on the left). Points every 2 m with the
## road's own height at each (heights are not linear between a road's points).
##
## Use with `const DeckPath := preload("res://tests/support/deck_path.gd")`.

const SPARE := 60.0


## A point `d` metres along a road piece.
static func point_on(r: Road, d: float) -> Vector2:
	for i in r.points.size() - 1:
		if r.along[i + 1] >= d:
			var t := (d - r.along[i]) / maxf(r.along[i + 1] - r.along[i], 1e-6)
			return r.points[i].lerp(r.points[i + 1], clampf(t, 0.0, 1.0))
	return r.points[r.points.size() - 1]


## The road's points and heights every 2 m in its own order, or reversed.
static func _samples(r: Road, reversed: bool) -> Array:
	var pts := PackedVector2Array()
	var hs := PackedFloat32Array()
	for i in r.points.size() - 1:
		var steps := maxi(1, ceili(r.points[i].distance_to(r.points[i + 1]) / 2.0))
		for k in steps + 1:
			if i > 0 and k == 0:
				continue
			var t := float(k) / steps
			pts.append(r.points[i].lerp(r.points[i + 1], t))
			hs.append(r.height_at(i, t))
	if reversed:
		pts.reverse()
		hs.reverse()
	return [pts, hs]


static func _end_height(r: Road, at_start: bool) -> float:
	if not r.is_raised():
		return 0.0
	return r.height_along(0.0 if at_start else r.along[r.along.size() - 1])


## The path over the deck road `road_id` nearest `near` (dir 1: in the road's own direction,
## -1: against it, two-way roads only). {"pts", "hs"} or {} when the road is not there.
static func build(layout: CityLayout, road_id: int, near: Vector2, dir: int) -> Dictionary:
	var deck: Road = null
	var best_d := INF
	for r in layout.roads:
		if r.id != road_id or r.points.size() < 2:
			continue
		var d := INF
		for p in r.points:
			d = minf(d, p.distance_to(near))
		if d < best_d:
			best_d = d
			deck = r
	if deck == null:
		return {}
	# The chain as (road, reversed) pairs in the direction of travel.
	var chain: Array[Array] = [[deck, dir < 0]]
	for way: int in [-1, 1]:
		var spare := 0.0
		for guard in 40:
			var cur: Array = chain[0] if way < 0 else chain[chain.size() - 1]
			var cr: Road = cur[0]
			var crev: bool = cur[1]
			var pts := cr.points.duplicate()
			if crev:
				pts.reverse()
			var end := pts[0] if way < 0 else pts[pts.size() - 1]
			var heading := (pts[1] - pts[0]) if way < 0 else (pts[pts.size() - 1] - pts[pts.size() - 2])
			var best: Road = null
			var best_rev := false
			var best_dot := 0.3
			for r in layout.roads:
				if r == cr or r.kind == &"footway" or r.tunnel or r.points.size() < 2:
					continue
				var used := false
				for c in chain:
					if c[0] == r:
						used = true
				if used:
					continue
				for rev: bool in [false, true]:
					if rev and r.oneway:
						continue
					var rp := r.points.duplicate()
					if rev:
						rp.reverse()
					var joins := rp[rp.size() - 1].distance_to(end) < 0.05 if way < 0 else rp[0].distance_to(end) < 0.05
					if not joins:
						continue
					var dv := (rp[rp.size() - 1] - rp[rp.size() - 2]) if way < 0 else (rp[1] - rp[0])
					var dot := dv.normalized().dot(heading.normalized())
					if dot > best_dot:
						best_dot = dot
						best = r
						best_rev = rev
			if best == null:
				break
			if way < 0:
				chain.push_front([best, best_rev])
			else:
				chain.push_back([best, best_rev])
			# Its far end (in the direction of travel) on the ground: count the spare length.
			var far_at_start := (way < 0) != best_rev
			if _end_height(best, far_at_start) < 0.01:
				spare += best.length()
				if spare > SPARE:
					break
	var out_pts := PackedVector2Array()
	var out_hs := PackedFloat32Array()
	var halves := PackedFloat32Array()
	var widths := PackedFloat32Array()
	var names: PackedStringArray = []
	var run := 0.0
	for c in chain:
		var cr: Road = c[0]
		names.append("%d@%.0f(%.1fm%s)" % [cr.id, run, cr.width, "" if cr.oneway else ",2way"])
		run += cr.length()
		var r: Road = c[0]
		var s := _samples(r, c[1])
		var sp: PackedVector2Array = s[0]
		var sh: PackedFloat32Array = s[1]
		for k in sp.size():
			if not out_pts.is_empty() and out_pts[out_pts.size() - 1].distance_to(sp[k]) < 0.05:
				continue
			out_pts.append(sp[k])
			out_hs.append(sh[k])
			halves.append(0.0 if r.oneway else r.width / 4.0)
			widths.append(r.width if r.oneway else r.width / 2.0)
	if out_pts.size() < 3:
		return {}
	# Two-way roads: the left lane (offset to the left of the travel).
	var shifted := PackedVector2Array()
	for k in out_pts.size():
		var a := out_pts[maxi(k - 1, 0)]
		var b := out_pts[mini(k + 1, out_pts.size() - 1)]
		var u := (b - a).normalized()
		shifted.append(out_pts[k] + Vector2(u.y, -u.x) * halves[k])
	return {"pts": shifted, "hs": out_hs, "chain": " ".join(names), "widths": widths, "ground_start": out_hs[0] < 0.05, "ground_end": out_hs[out_hs.size() - 1] < 0.05}


## x = distance along the path to the point nearest p, y = distance off it.
static func closest(pts: PackedVector2Array, p: Vector2) -> Vector2:
	var best := Vector2(0.0, INF)
	var run := 0.0
	for i in pts.size() - 1:
		var q := Geometry2D.get_closest_point_to_segment(p, pts[i], pts[i + 1])
		var off := q.distance_to(p)
		if off < best.y:
			best = Vector2(run + pts[i].distance_to(q), off)
		run += pts[i].distance_to(pts[i + 1])
	return best


static func point_at(pts: PackedVector2Array, d: float) -> Vector2:
	var run := 0.0
	for i in pts.size() - 1:
		var l := pts[i].distance_to(pts[i + 1])
		if run + l >= d:
			return pts[i].lerp(pts[i + 1], (d - run) / maxf(l, 1e-6))
		run += l
	return pts[pts.size() - 1]


## The lane width (one-way carriageway or one side of a two-way road) `d` metres along the path.
static func width_at(pts: PackedVector2Array, widths: PackedFloat32Array, d: float) -> float:
	var run := 0.0
	for i in pts.size() - 1:
		run += pts[i].distance_to(pts[i + 1])
		if run >= d:
			return widths[i]
	return widths[widths.size() - 1]


## Surface height `d` metres along the path.
static func height_at(pts: PackedVector2Array, hs: PackedFloat32Array, d: float) -> float:
	if d <= 0.0:
		return hs[0]
	var run := 0.0
	for i in pts.size() - 1:
		var l := pts[i].distance_to(pts[i + 1])
		if run + l >= d:
			return lerpf(hs[i], hs[i + 1], clampf((d - run) / maxf(l, 1e-6), 0.0, 1.0))
		run += l
	return hs[hs.size() - 1]


static func length(pts: PackedVector2Array) -> float:
	var total := 0.0
	for i in pts.size() - 1:
		total += pts[i].distance_to(pts[i + 1])
	return total


## The two lines through a fork or landing (`ForkHeights.Pair`, G-760), for driving both at once:
## 60 m on the road before the node, then 120 m along the other road (the ground road), and the
## same along the climber (the ramp), each in its lane nearest the other road (the lane a wall
## or an edge would stand in). Oneway roads are driven their way (a landing is driven towards the
## node and on). [{"pts", "hs", "widths", "chain", "label"}, ...], empty when no line fits.
static func fork_paths(roads: Array[Road], pair: ForkHeights.Pair) -> Array[Dictionary]:
	var net := ForkHeights.net_of(roads)
	var index := net.index
	var key := Vector2i(roundi(pair.node.x * 10.0), roundi(pair.node.y * 10.0))
	var at: Array = index.get(key, [])
	var ci := roads.find(pair.climber)
	var oi := roads.find(pair.other)
	# The two ways leaving the node that run together.
	var best := -2.0
	var tc: ForkHeights.Track = null
	var to: ForkHeights.Track = null
	var dc := 1
	for ec: Vector2i in at:
		if ec.x != ci:
			continue
		for eo: Vector2i in at:
			if eo.x != oi:
				continue
			for a: int in [1, -1]:
				if ec.y + a < 0 or ec.y + a >= pair.climber.points.size():
					continue
				for b: int in [1, -1]:
					if eo.y + b < 0 or eo.y + b >= pair.other.points.size():
						continue
					var t1 := ForkHeights.track(net, ci, ec.y, a, 120.0)
					var t2 := ForkHeights.track(net, oi, eo.y, b, 120.0)
					if t1.pts.size() < 6 or t2.pts.size() < 6:
						continue
					var dot := (t1.pts[5] - t1.pts[0]).normalized().dot((t2.pts[5] - t2.pts[0]).normalized())
					if dot > best:
						best = dot
						tc = t1
						to = t2
						dc = a
	if tc == null:
		return []
	var u := (tc.pts[5] - tc.pts[0]).normalized()
	# A oneway climber walked against its own direction: a landing, driven towards the node.
	var landing := pair.climber.oneway and dc < 0
	# The road before the node (after it for a landing): one leaving it the other way.
	var lead := PackedVector2Array()
	var lead_h := PackedFloat32Array()
	var lead_best := -0.7
	var lead_w := 7.0
	for e: Vector2i in at:
		if e.x == ci or e.x == oi:
			continue
		for w: int in [1, -1]:
			if e.y + w < 0 or e.y + w >= roads[e.x].points.size():
				continue
			var t := ForkHeights.track(net, e.x, e.y, w, 60.0)
			if t.pts.size() < 6:
				continue
			var dot := -(t.pts[5] - t.pts[0]).normalized().dot(u)
			if dot > -lead_best:
				lead_best = -dot
				lead = t.pts
				lead_h = t.hs
				lead_w = roads[e.x].width if roads[e.x].oneway else roads[e.x].width / 2.0
	if lead.is_empty():
		for k in 61:
			lead.append(pair.node - u * float(k))
			lead_h.append(0.0)
	var out: Array[Dictionary] = []
	for side: int in [0, 1]:
		var t: ForkHeights.Track = to if side == 0 else tc
		var r: Road = pair.other if side == 0 else pair.climber
		var y: ForkHeights.Track = tc if side == 0 else to
		var pts := PackedVector2Array()
		var hs := PackedFloat32Array()
		if landing:
			for k in range(t.pts.size() - 1, -1, -1):
				pts.append(t.pts[k])
				hs.append(t.hs[k])
			for k in range(1, lead.size()):
				pts.append(lead[k])
				hs.append(lead_h[k])
		else:
			for k in range(lead.size() - 1, 0, -1):
				pts.append(lead[k])
				hs.append(lead_h[k])
			for k in t.pts.size():
				pts.append(t.pts[k])
				hs.append(t.hs[k])
		# The lane nearest the other road.
		var probe := mini(15, t.pts.size() - 1)
		var travel := (t.pts[probe] - t.pts[0]) * (-1.0 if landing else 1.0)
		var left := Vector2(travel.y, -travel.x).normalized()
		var toward := signf(left.dot(y.pts[mini(probe, y.pts.size() - 1)] - t.pts[probe]))
		var off := _lane(r, toward)
		# On the road before (or after) the node, the same side but inside that road's carriageway,
		# moving over to the lane within 15 m of the node.
		var lead_off := signf(off) * minf(absf(off), maxf(0.0, lead_w / 2.0 - 1.4))
		var node_at := (lead.size() - 1) if not landing else (t.pts.size() - 1)
		var shifted := PackedVector2Array()
		var widths := PackedFloat32Array()
		for k in pts.size():
			var a := pts[maxi(k - 1, 0)]
			var b := pts[mini(k + 1, pts.size() - 1)]
			var d := (b - a).normalized()
			# Samples are 1 m apart: k - node_at is metres past the node (negative before it).
			var past := float(k - node_at) * (1.0 if not landing else -1.0)
			# Past the node the lane of whichever road the line is on there (it may go on into a
			# narrower one).
			var own := off
			var ti := int(past)
			if ti >= 0 and ti < t.road_of.size():
				own = _lane(roads[t.road_of[ti]], toward)
			var o := lerpf(lead_off, own, clampf((past + 15.0) / 15.0, 0.0, 1.0))
			shifted.append(pts[k] + Vector2(d.y, -d.x) * o)
			widths.append(r.width)
		out.append({"pts": shifted, "hs": hs, "widths": widths, "chain": "%s %d lane %.1f m" % [r.name, r.id, off], "label": ("ground road" if side == 0 else "ramp") + (" (landing)" if landing else ""), "node_d": _length_to(shifted, node_at)})
	return out


## The middle of a road's lane nearest one side (`toward` +1 left of travel, -1 right), metres to
## the left of its centre line: a oneway road's outermost lane that side, a two-way road's own
## (left) half.
static func _lane(r: Road, toward: float) -> float:
	var lanes := CityLayout.lane_count(r)
	if r.oneway:
		var lw := minf(3.5, r.width / maxi(1, lanes))
		return toward * (r.width / 2.0 - lw / 2.0)
	var lw2 := minf(3.5, r.width / 2.0 / maxi(1, lanes / 2))
	return r.width / 2.0 - lw2 / 2.0 if toward > 0.0 else lw2 / 2.0


## Distance along a line to its point k.
static func _length_to(pts: PackedVector2Array, k: int) -> float:
	var run := 0.0
	for i in mini(k, pts.size() - 1):
		run += pts[i].distance_to(pts[i + 1])
	return run
