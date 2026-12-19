class_name StationLayout
extends RefCounted
## How a station is laid out around each drawn platform, and what its departure board says (port
## of `packages/rail/src/station.ts`).
##
## OSM gives the tracks and the station's position; everything here is invented to look like a
## Chennai suburban station (estimated, not surveyed): the foot-over-bridge (FOB) spans every
## track within reach of the platform and lands beyond the outermost one, where the booking
## office stands; platforms are numbered from the first line's side; the board lists the next
## trains from the timetable. Pure data: the station view and the crowd read the same layout.

const StationSitesScript := preload("res://src/rail/station_sites.gd")
## FOB deck height above the ground, metres (clears the overhead wires; estimated).
const FOB_HEIGHT := 7.2
## FOB stairs on the platform: run along the platform, metres.
const FOB_STAIR_RUN := 12.5
## Half the FOB deck's width (along the platform), metres.
const FOB_HALF_WIDTH := 1.5
## How far from the stop's centre the FOB crosses, metres (towards the front of the train).
const FOB_AT := -30.0
## Platforms of one name this close (centres) are one station's, sharing its FOB (G-880), metres.
const SAME_STATION := 250.0
## Tracks this far from a platform still count as the station's (the FOB spans them), metres.
const STATION_REACH := 32.0
## FOB stairs: rise per metre of run (about 27°, the platform stair's 6.3 m over 12.5 m), and width.
const STAIR_SLOPE := (FOB_HEIGHT - 0.9) / FOB_STAIR_RUN
const STAIR_WIDTH := 2.0
## The shelter over the platform runs along it from SHED_FROM to SHED_TO (from the stop's centre),
## clear of the FOB stair, which climbs through where the roof would be (estimated, G-560).
const SHED_FROM := -14.0
const SHED_TO := 38.0
## Eaves above the deck, metres (clears a train's roof at the edge by about a quarter of a metre).
const SHED_EAVES := 3.6
## Concrete benches under the shelter (G-562): along the platform at these places, 1.8 m long, the
## seat's top this high above the deck and this deep, three seats each.
const BENCH_AT: Array[float] = [-8.0, 0.0, 8.0, 16.0, 24.0, 32.0]
const BENCH_LENGTH := 1.8
const BENCH_TOP := 0.45
const BENCH_DEPTH := 0.45
const BENCH_SEATS: Array[float] = [-0.6, 0.0, 0.6]
## A seated person's hip joints: this far above the seat's top and this far back from its front
## edge (measured on the cast in `test_rail_platform_people`).
const HIP_ABOVE_SEAT := 0.1
const HIP_BEHIND_FRONT := 0.24
## The booking office: half its length along the platform and half its depth across, metres.
const OFFICE_HALF_LENGTH := 6.0
const OFFICE_HALF_DEPTH := 3.0


## A line that stops at a platform, and where its track runs in the platform's frame.
class Service:
	extends RefCounted
	var line: RailLine
	## Index of the stop in `line.stops`.
	var stop: int = 0
	## The track's centre, metres to the left of the owning line's direction (owner's track is 0).
	var track: float = 0.0
	## The platform edge this line's trains stand at (same frame).
	var edge: float = 0.0
	## From the edge into the platform: +1 or -1.
	var inward: int = 1
	## Platform number painted on the boards (estimated numbering).
	var number: int = 1


## A drawn platform and the station around it. Lateral distances are in the owning line's frame.
class Platform:
	extends RefCounted
	## Unique per drawn platform: line id and stop index.
	var key: String = ""
	var station: RailNetwork.Station
	var line: RailLine
	var stop: RailLine.Stop
	var index: int = 0
	var island: bool = false
	## Lateral range of the deck, near edge (the owner's track side) to far edge.
	var near: float = 0.0
	var far: float = 0.0
	var services: Array[Service] = []
	## Foot-over-bridge: along the platform (from the stop's centre) and across, `from` to `to`.
	var fob_u: float = FOB_AT
	var fob_from: float = 0.0
	var fob_to: float = 0.0
	## Booking office at the FOB's outer landing: along, across, facing (+1/-1 across).
	var office_u: float = FOB_AT
	var office_w: float = 0.0
	var office_facing: int = 1
	## One footbridge per station (G-880): true when this platform's stair climbs to the FOB another
	## platform of the station builds (that one's `fob_openings` leave the way onto its deck open);
	## this one then builds no FOB or booking office of its own. `fob_u` is then where that FOB's deck
	## crosses this platform, in this platform's frame.
	var shares_fob: bool = false
	## Which way the platform stair runs along from the FOB's edge down to its foot (+1/-1).
	var stair_dir: float = 1.0
	## On the platform that builds the FOB: where other platforms' stairs join its deck, (w0, w1)
	## across in this frame and the deck's edge they join (z: +1 the edge at fob_u + half, -1 the other).
	var fob_openings: Array[Vector3] = []
	## Up on a viaduct: which place the MRTS stair takes (`mrts_stair_option`, G-881).
	var mrts_option: int = 0
	## How much further across its landing reaches before the flight goes down, metres: over the
	## carriageway under the viaduct to the side of the street (`StationSites`, G-1976).
	var mrts_reach: float = 0.0
	## Whether the FOB's ground stair at `fob_from` / `fob_to` and the booking office are built: not
	## where there is no place clear of the tracks and roads (`StationSites`).
	var stair_from: bool = true
	var stair_to: bool = true
	var has_office: bool = true
	## Where people leave the platform (along it): its two end ramps and the FOB stair foot.
	var exits: PackedFloat64Array = PackedFloat64Array()
	## Busier stations get bigger crowds (Egmore, the islands); 0.5 to 1.
	var busy: float = 0.55
	## Every track's train space (shared by the station's platforms): where the starter signal's mast
	## can stand clear of another line's trains (owner, 18 Dec 2026: masts on the tracks).
	var envelope: RailEnvelope = null

	## The deck's middle across.
	func middle() -> float:
		return (near + far) / 2.0

	## A point in the platform frame (`u` along from the stop's centre, `w` to the left) in world metres.
	func world(u: float, w: float) -> Vector2:
		return line.path.beside(stop.s + u, w)

	## Rail-top height under the platform (the viaduct; 0 on the ground).
	func base() -> float:
		return line.height_at(stop.s)

	## Up on a viaduct (the MRTS, the Metro): no foot-over-bridge or booking office at street level.
	func elevated() -> bool:
		return base() > 1.5

	## The deck's half width and the side (+1/-1 across) the deck lies on from the owner's track.
	func half_width() -> float:
		return absf(far - near) / 2.0

	## True when a train stands at the deck's edge at `w` (an edge of a service), else it is a back edge.
	func track_edge(w: float) -> bool:
		for sv in services:
			if absf(sv.edge - w) < 0.3:
				return true
		return false

	## Across range [from, to] (from < to) of the FOB stair down onto this platform: beside the middle
	## on an island (the walking lane and the benches keep clear), at the back of a side platform.
	func stair_across() -> Vector2:
		var lo := minf(near, far)
		var hi := maxf(near, far)
		if island:
			return Vector2(middle() + 0.25, middle() + 0.25 + STAIR_WIDTH)
		if not track_edge(hi):
			return Vector2(hi - 0.1 - STAIR_WIDTH, hi - 0.1)
		return Vector2(lo + 0.1, lo + 0.1 + STAIR_WIDTH)

	## Along the platform, the platform stair: x where it leaves the FOB's edge (its top), y its foot
	## on the deck (`stair_dir` says which way it runs).
	func stair_along() -> Vector2:
		return Vector2(fob_u + stair_dir * FOB_HALF_WIDTH, fob_u + stair_dir * (FOB_HALF_WIDTH + FOB_STAIR_RUN))

	## The stair's along range, low end first.
	func stair_band() -> Vector2:
		var s := stair_along()
		return Vector2(minf(s.x, s.y), maxf(s.x, s.y))

	## The platform stair's foot (along), where people step off it onto the deck.
	func stair_foot() -> float:
		return stair_along().y


## A bench under the shelter: along the platform at `u`, its back at `back` across and the sitter
## facing `facing` (+1/-1 across, towards a track edge); the front edge is BENCH_DEPTH in front.
class Bench:
	extends RefCounted
	var u: float = 0.0
	var back: float = 0.0
	var facing: int = 1

	func front() -> float:
		return back + facing * BENCH_DEPTH

	## Where seat `k`'s sitter has their hip joints, in the platform frame (x along, y across).
	func seat(k: int) -> Vector2:
		return Vector2(u + BENCH_SEATS[k], front() - facing * HIP_BEHIND_FRONT)


## The MRTS stair from a viaduct platform down to the street (G-560), in the platform's frame: a
## landing level with the deck, then straight flights of MRTS_STEP_RISE x MRTS_STEP_GOING steps
## along the platform (`dir` +1/-1: the way down) across `w0`..`w1`.
class MrtsStair:
	extends RefCounted
	## The landing: along `landing_from`..`landing_to`, across `landing_w0`..`landing_w1`.
	var landing_from: float = 0.0
	var landing_to: float = 0.0
	var landing_w0: float = 0.0
	var landing_w1: float = 0.0
	## Where the first step down starts (the landing's edge) and where the last one ends.
	var top_u: float = 0.0
	var foot_u: float = 0.0
	var dir: float = -1.0
	var w0: float = 0.0
	var w1: float = 0.0
	var steps: int = 0
	var rise: float = 0.0
	## Height of the deck's top (the landing) and of the street, metres.
	var top: float = 0.0

	## The middle of the flight across, and of the landing along.
	func w() -> float:
		return (w0 + w1) / 2.0

	func landing_u() -> float:
		return (landing_from + landing_to) / 2.0

	## Height of the tread under `u` along the flight (the landing's above it, the street below).
	func tread_at(u: float) -> float:
		var d := (u - top_u) * dir
		if d <= 0.0:
			return top
		var k := ceili(d / MRTS_STEP_GOING)
		return maxf(0.0, top - rise * k)


const MRTS_STEP_RISE := 0.3
const MRTS_STEP_GOING := 0.42
## Along the platform, where the MRTS stair's landing is (from the stop's centre).
const MRTS_STAIR_AT := -20.0
const MRTS_STAIR_WIDTH := 2.4
## An island's end stair: the landing reaches this far past the deck's end before the first step.
const MRTS_END_LANDING := 2.0


## The MRTS stair of an elevated platform (G-560), where `_place_mrts_stairs` chose it.
static func mrts_stair(p: Platform) -> MrtsStair:
	return mrts_stair_option(p, p.mrts_option, p.mrts_reach)


## The MRTS stair's candidate places (G-881), in order of preference: 0 beside the back edge (the
## one no train stands at) at MRTS_STAIR_AT going down towards -u, as before; 1 the same at
## -MRTS_STAIR_AT going towards +u; 2 off the deck's -u end; 3 off its +u end. An end stair keeps to
## the back half of a side platform (clear of the viaduct under the track) or to an island's middle.
## Options 0 and 1 need a back edge; on an island (trains at both edges) they give option 2. `reach`:
## options 0 and 1 stand this much further from the deck, their landing reaching over to them.
static func mrts_stair_option(p: Platform, option: int, reach: float = 0.0) -> MrtsStair:
	var lo := minf(p.near, p.far)
	var hi := maxf(p.near, p.far)
	var half := RailRules.PLATFORM_LENGTH / 2.0
	var s := MrtsStair.new()
	s.top = p.base() + RailRules.PLATFORM_HEIGHT
	s.steps = ceili(s.top / MRTS_STEP_RISE)
	s.rise = s.top / float(s.steps)
	var back := INF
	var order := PackedFloat64Array([hi, lo]) if absf(hi) > absf(lo) else PackedFloat64Array([lo, hi])
	for w in order:
		if not p.track_edge(w):
			back = w
			break
	if is_inf(back) and option < 2:
		option = 2
	s.dir = -1.0 if option == 0 or option == 2 else 1.0
	if option < 2:
		var side := signf(back - p.middle())
		var off := 0.4 + reach
		s.w0 = minf(back + side * off, back + side * (off + MRTS_STAIR_WIDTH))
		s.w1 = maxf(back + side * off, back + side * (off + MRTS_STAIR_WIDTH))
		var at := MRTS_STAIR_AT * (1.0 if option == 0 else -1.0)
		s.landing_from = minf(at - s.dir * 1.0, at + s.dir * 2.0)
		s.landing_to = maxf(at - s.dir * 1.0, at + s.dir * 2.0)
		s.landing_w0 = minf(back - side * 0.3, back + side * (off + MRTS_STAIR_WIDTH))
		s.landing_w1 = maxf(back - side * 0.3, back + side * (off + MRTS_STAIR_WIDTH))
	else:
		if is_inf(back):
			s.w0 = p.middle() - MRTS_STAIR_WIDTH / 2.0
			s.w1 = p.middle() + MRTS_STAIR_WIDTH / 2.0
		else:
			var inward := signf(p.middle() - back)
			s.w0 = minf(back + inward * 0.2, back + inward * (0.2 + MRTS_STAIR_WIDTH))
			s.w1 = maxf(back + inward * 0.2, back + inward * (0.2 + MRTS_STAIR_WIDTH))
			# A deck narrowed between its own track and the other line's (an island in all but name:
			# Greenways Road, Taramani): the stair goes down midway between the two tracks, where it
			# is clear of both trains (it reached 0.4 m into its own line's, 18 Dec 2026).
			var own := p.services[0].track if not p.services.is_empty() else 0.0
			for sv in p.services:
				var gap := absf(sv.track - own)
				if signf(sv.track - back) == -inward and gap < MRTS_STAIR_WIDTH + 2.0 * RailEnvelope.HALF + 3.0:
					var c := (sv.track + own) / 2.0
					s.w0 = c - MRTS_STAIR_WIDTH / 2.0
					s.w1 = c + MRTS_STAIR_WIDTH / 2.0
		s.landing_from = minf(s.dir * (half - 0.3), s.dir * (half + MRTS_END_LANDING))
		s.landing_to = maxf(s.dir * (half - 0.3), s.dir * (half + MRTS_END_LANDING))
		s.landing_w0 = s.w0
		s.landing_w1 = s.w1
	s.top_u = s.landing_from if s.dir < 0.0 else s.landing_to
	s.foot_u = s.top_u + s.dir * MRTS_STEP_GOING * s.steps
	return s


## Picks each elevated platform's MRTS stair place (G-881): the first option of `mrts_stair_option`
## whose landing and flight keep clear of every other platform's deck, of every track's viaduct and
## of the stairs already placed, else the one with the fewest points in the way. The walk test found
## the side stair standing on the other line's platform where the Metro's two side platforms are
## drawn back to back, and in the other platforms at Alandur (30 Nov 2026).
static func _place_mrts_stairs(list: Array[Platform], network: RailNetwork) -> void:
	var lines: Array[PackedVector2Array] = []
	for t in network.tracks:
		if t.points.size() >= 2:
			lines.append(t.points)
	for l in network.lines:
		lines.append(l.path.points)
	var boxes: Array[Rect2] = []
	for pts in lines:
		var box := Rect2(pts[0], Vector2.ZERO)
		for q in pts:
			box = box.expand(q)
		boxes.append(box.grow(120.0))
	# Each track's path once, built when a platform first needs it (G-881: building them per
	# platform took a second of the load's worker time).
	var built: Dictionary[int, RailPath] = {}
	var placed: Array[PackedVector2Array] = []
	for p in list:
		if not p.elevated():
			continue
		var centre := p.world(0.0, p.middle())
		var near: Array[Platform] = []
		for o in list:
			if o != p and o.world(0.0, o.middle()).distance_to(centre) < 300.0:
				near.append(o)
		var paths: Array[RailPath] = []
		for k in lines.size():
			if boxes[k].has_point(centre):
				if not built.has(k):
					built[k] = RailPath.new(lines[k])
				if built[k].project_near(centre, 120.0).distance < 120.0:
					paths.append(built[k])
		var decks: Array[PackedVector2Array] = []
		for o in near:
			decks.append(_deck_outline(o, 0.5))
		var best := 0
		var fewest := 1 << 30
		var best_pts := PackedVector2Array()
		for option in 4:
			var pts := _stair_points(p, mrts_stair_option(p, option))
			var n := _stair_conflicts(pts, decks, paths, placed)
			if n < fewest:
				fewest = n
				best = option
				best_pts = pts
			if n == 0:
				break
		p.mrts_option = best
		placed.append(best_pts)


## A platform's deck outline in world metres (along its curve every 5 m), grown by `margin`.
static func _deck_outline(p: Platform, margin: float) -> PackedVector2Array:
	var half := RailRules.PLATFORM_LENGTH / 2.0 + margin
	var lo := minf(p.near, p.far) - margin
	var hi := maxf(p.near, p.far) + margin
	var out := PackedVector2Array()
	var k := 0
	while k <= 22:
		out.append(p.world(lerpf(-half, half, k / 22.0), lo))
		k += 1
	k = 22
	while k >= 0:
		out.append(p.world(lerpf(-half, half, k / 22.0), hi))
		k -= 1
	return out


## World points over a stair's landing and flight, 2 m apart along, three across (the part over the
## platform's own deck left out).
static func _stair_points(p: Platform, s: MrtsStair) -> PackedVector2Array:
	var out := PackedVector2Array()
	var half := RailRules.PLATFORM_LENGTH / 2.0
	var lo := minf(p.near, p.far)
	var hi := maxf(p.near, p.far)
	var u0 := minf(s.landing_from, minf(s.top_u, s.foot_u))
	var u1 := maxf(s.landing_to, maxf(s.top_u, s.foot_u))
	var u := u0
	while u <= u1 + 0.01:
		var on_flight := u >= minf(s.top_u, s.foot_u) - 0.01 and u <= maxf(s.top_u, s.foot_u) + 0.01
		var on_landing := u >= s.landing_from - 0.01 and u <= s.landing_to + 0.01
		var w0 := s.landing_w0 if on_landing else s.w0
		var w1 := s.landing_w1 if on_landing else s.w1
		if on_flight and not on_landing:
			w0 = s.w0
			w1 = s.w1
		for k in 3:
			var w := lerpf(w0 + 0.1, w1 - 0.1, k / 2.0)
			if absf(u) <= half and w >= lo and w <= hi:
				continue
			out.append(p.world(u, w))
		u += 2.0
	return out


## How many of a stair's points stand where they must not: within TRACK_CLEAR of a track (its
## viaduct, a train), on another platform's deck, or on a stair already placed.
static func _stair_conflicts(pts: PackedVector2Array, decks: Array[PackedVector2Array], paths: Array[RailPath], placed: Array[PackedVector2Array]) -> int:
	# The MRTS viaduct is 5.2 m wide (RailGeometry.DECK_WIDTH).
	const TRACK_CLEAR := 2.8
	var n := 0
	for q in pts:
		var bad := false
		for path in paths:
			if path.project_near(q, TRACK_CLEAR + 1.0).distance < TRACK_CLEAR:
				bad = true
				break
		if not bad:
			for deck in decks:
				if Geometry2D.is_point_in_polygon(q, deck):
					bad = true
					break
		if not bad:
			for other in placed:
				for r in other:
					if r.distance_to(q) < 1.0:
						bad = true
						break
				if bad:
					break
		if bad:
			n += 1
	return n


## The stair a platform's crowd comes and goes by (G-882), and which of `p.exits` is its foot: the
## FOB stair up to the deck (its foot is exit 2), or the MRTS stair down to the street (exit 0).
static func crowd_stair(p: Platform) -> StationCrowd.Stair:
	var st := StationCrowd.Stair.new()
	if p.elevated():
		var s := mrts_stair(p)
		st.from_u = s.top_u
		st.to_u = s.foot_u
		st.w0 = s.w0
		st.w1 = s.w1
		st.rise = -s.top
		st.steps = s.steps
		st.on = Vector2(s.landing_u(), s.w())
		st.beyond = Vector2(s.foot_u + s.dir * 1.5, s.w())
		return st
	var run := p.stair_along()
	var across_stair := p.stair_across()
	st.from_u = run.y
	st.to_u = run.x
	st.w0 = across_stair.x
	st.w1 = across_stair.y
	st.rise = FOB_HEIGHT - RailRules.PLATFORM_HEIGHT
	st.on = Vector2(p.exits[2], st.w())
	st.beyond = Vector2(p.fob_u, st.w())
	return st


## Where the crowd's lane (the deck's middle) steps aside past the FOB stair (G-882), or NAN when it
## runs clear of it: on a side platform the stair stands across the middle, on an island it is a
## quarter of a metre off it (the walkers brushed its railing); they pass on the side away from it.
static func crowd_detour(p: Platform) -> float:
	if p.elevated():
		return NAN
	var stair := p.stair_across()
	var mid := p.middle()
	if mid < stair.x - 0.7 or mid > stair.y + 0.7:
		return NAN
	var lo := minf(p.near, p.far)
	var hi := maxf(p.near, p.far)
	if stair.x - lo > hi - stair.y:
		return maxf(lo + 1.2, stair.x - 0.6)
	return minf(hi - 1.2, stair.y + 0.6)


## Which of `p.exits` is the foot of `crowd_stair(p)`.
static func crowd_stair_exit(p: Platform) -> int:
	return 0 if p.elevated() else 2


## One row of a departure board.
class BoardRow:
	extends RefCounted
	var destination: String = ""
	var platform: int = 1
	## Seconds until it arrives (0 while it stands at the platform).
	var wait: float = 0.0
	## "On platform", "Arriving", "Due" or "N min".
	var status: String = ""
	## A train of this row stands at the platform now.
	var standing: bool = false
	## The last stop of its run on the map (its terminus, or where the map ends), from the timetable.
	var terminus: String = ""
	## Seconds from now until it reaches `terminus`, and its run time from leaving here (both -1 when
	## this platform is the last stop it makes on the map).
	var to_terminus: float = -1.0
	var journey: float = -1.0


## Lay out every drawn platform (one per non-twin stop). Other tracks near the platform come from
## the rail file, so the FOB spans the yard as mapped.
## `envelope`: the network's train space when the caller has one already (built here otherwise).
static func platforms(network: RailNetwork, envelope: RailEnvelope = null) -> Array[Platform]:
	var space := envelope if envelope != null else RailEnvelope.build(network)
	var tracks: Array[RailPath] = []
	# Each track's box: the regional network has 1,300 tracks, so only the few whose box reaches a
	# platform are projected onto (G-461).
	var boxes: Array[Rect2] = []
	for t in network.tracks:
		if t.kind == "main" and t.points.size() >= 2:
			tracks.append(RailPath.new(t.points))
			var box := Rect2(t.points[0], Vector2.ZERO)
			for q in t.points:
				box = box.expand(q)
			boxes.append(box.grow(STATION_REACH + 8.0))
	var out: Array[Platform] = []
	for line in network.lines:
		for index in line.stops.size():
			var stop := line.stops[index]
			if stop.twin:
				continue
			# No room for a deck clear of every track (G-2401): trains still stop, nothing is drawn.
			if StationSitesScript.value("%s:%d" % [line.id, index], "drop", 0.0) > 0.0:
				continue
			# A Metro station in a tunnel has no platform on the map (G-462).
			if line.underground_at(stop.s):
				continue
			var station := network.station(stop.id)
			if station == null:
				station = RailNetwork.Station.new()
				station.id = stop.id
				station.name = stop.name
				station.name_ta = stop.name_ta
			var side := stop.side
			var near := side * RailRules.PLATFORM_EDGE
			var far := side * (RailRules.PLATFORM_EDGE + stop.width)
			var island := stop.width > 6.0
			# Other tracks' laterals near the platform's middle (projected back into this line's frame).
			var centre := line.path.at(stop.s).point()
			var laterals: Array[float] = [0.0]
			for ti in tracks.size():
				if not boxes[ti].has_point(centre):
					continue
				var path := tracks[ti]
				var hit := path.project_near(centre, STATION_REACH + 4.0)
				if hit.distance > STATION_REACH + 4.0:
					continue
				var p := path.at(hit.s).point()
				var back := line.path.project_near(p, STATION_REACH + 8.0)
				if absf(back.s - stop.s) > 6.0:
					continue
				if absf(back.lateral) < 1.0 or absf(back.lateral) > STATION_REACH:
					continue
				var known := false
				for l in laterals:
					if absf(l - back.lateral) < 1.5:
						known = true
				if not known:
					laterals.append(back.lateral)
			var own := Service.new()
			own.line = line
			own.stop = index
			own.track = 0.0
			own.edge = near
			own.inward = side
			own.number = 1
			var services: Array[Service] = [own]
			for other in network.lines:
				if other == line:
					continue
				var twin_index := -1
				for k in other.stops.size():
					if other.stops[k].id == stop.id and other.stops[k].twin:
						twin_index = k
						break
				if twin_index < 0:
					continue
				var twin := other.stops[twin_index]
				var back := line.path.project(other.path.at(twin.s).point())
				var sv := Service.new()
				sv.line = other
				sv.stop = twin_index
				sv.track = back.lateral
				sv.inward = -1 if back.lateral > (near + far) / 2.0 else 1
				sv.edge = back.lateral + sv.inward * RailRules.PLATFORM_EDGE
				sv.number = 2
				services.append(sv)
			# Side platforms of the other direction (no twin) are numbered 2 too.
			if services.size() == 1 and line != network.lines[0]:
				services[0].number = 2
			var lo := minf(minf(far, near), _min(laterals)) - 5.0
			var hi := maxf(maxf(far, near), _max(laterals)) + 5.0
			var office_side := (1 if absf(hi) > absf(lo) else -1) if island else side
			var half := RailRules.PLATFORM_LENGTH / 2.0
			var p := Platform.new()
			p.key = "%s:%d" % [line.id, index]
			p.station = station
			p.line = line
			p.stop = stop
			p.index = index
			p.island = island
			p.near = near
			p.far = far
			p.services = services
			p.fob_from = lo
			p.fob_to = hi
			p.office_w = hi + 5.0 if office_side > 0 else lo - 5.0
			p.office_facing = -1 if office_side > 0 else 1
			p.exits = PackedFloat64Array([-half + 1.0, half - 1.0, FOB_AT + FOB_HALF_WIDTH + FOB_STAIR_RUN + 0.8])
			p.busy = minf(1.0, (0.8 if island else 0.55) + (0.2 if station.name.contains("Egmore") else 0.0))
			out.append(p)
	for p in out:
		p.envelope = space
	_share_footbridges(out)
	_place_mrts_stairs(out, network)
	for p in out:
		_take_sites(p)
	for p in out:
		if p.elevated():
			# Up on the viaduct people come and go by the MRTS stair (G-880), not by ramps or a FOB.
			var s := mrts_stair(p)
			var half := RailRules.PLATFORM_LENGTH / 2.0
			p.exits = PackedFloat64Array([clampf(s.landing_u(), -half + 1.0, half - 1.0)])
	_number_station_wide(out)
	return out


## Moves a platform's street stairs and office to where they stand clear (`StationSites`, G-1976).
static func _take_sites(p: Platform) -> void:
	if p.elevated():
		p.mrts_option = int(StationSitesScript.value(p.key, "option", p.mrts_option))
		p.mrts_reach = StationSitesScript.value(p.key, "reach", 0.0)
		return
	var from := StationSitesScript.value(p.key, "from", 0.0)
	var to := StationSitesScript.value(p.key, "to", 0.0)
	p.stair_from = from >= 0.0
	p.stair_to = to >= 0.0
	p.fob_from -= maxf(0.0, from)
	p.fob_to += maxf(0.0, to)
	var office := StationSitesScript.value(p.key, "office", 0.0)
	p.has_office = office >= 0.0
	if p.office_facing < 0:
		p.office_w += maxf(0.0, to) + maxf(0.0, office)
	else:
		p.office_w -= maxf(0.0, from) + maxf(0.0, office)


## One footbridge per station (G-880). Every drawn platform used to build its own FOB at FOB_AT in
## its own frame: two platforms of a station (the two directions' side platforms, 96 of the 125
## stations) built two, and one's deck stood over the other's stair a man's height up (the walk test
## stuck under it at Tambaram, 30 Nov 2026), or its ground stair came down onto the other platform.
## Now the station's first ground platform builds the FOB, its span widened to reach over every
## other platform of the station it serves; each of those gets only a stair up to that deck, where
## it crosses them, running towards the platform's middle, and the deck's side is left open there.
## A platform the FOB cannot serve (not parallel, or the deck crosses beyond its stair room) keeps
## its own FOB as before.
static func _share_footbridges(list: Array[Platform]) -> void:
	# A station: the same station id, or the same name within SAME_STATION metres (OSM often maps each
	# direction's platform as its own station node: Annanur's two came 30 m apart, each with a FOB).
	var groups: Array[Array] = []
	for p in list:
		if p.elevated():
			continue
		var centre := p.world(0.0, p.middle())
		var home: Array = []
		for g in groups:
			var first := g[0] as Platform
			if first.station.id == p.station.id or (first.station.name == p.station.name and first.world(0.0, first.middle()).distance_to(centre) < SAME_STATION):
				home = g
				break
		if home.is_empty():
			groups.append([p])
		else:
			home.append(p)
	for group in groups:
		var owner := group[0] as Platform
		for k in range(1, group.size()):
			_join_footbridge(owner, group[k] as Platform)


## Widens `a`'s FOB span (and moves its office out) to reach 4 m beyond `b`'s deck wherever the FOB
## or its ground stairs (and the room at their feet) pass over it or its ramps.
static func _widen_over(a: Platform, b: Platform) -> void:
	const REACH := 80.0
	var half := RailRules.PLATFORM_LENGTH / 2.0
	var ground_run := FOB_HEIGHT / STAIR_SLOPE
	var u := a.fob_u - FOB_HALF_WIDTH
	var widened := false
	while u <= a.fob_u + FOB_HALF_WIDTH + ground_run + 3.0:
		var hit := b.line.path.project_near(a.world(u, 0.0), REACH)
		u += 2.0
		if hit.distance > REACH or absf(hit.s - b.stop.s) > half + 7.0:
			continue
		var bu := clampf(hit.s - b.stop.s, -half, half)
		for w: float in [b.near, b.far]:
			var lat := a.line.path.project_near(b.world(bu, w), REACH).lateral
			a.fob_from = minf(a.fob_from, lat - 4.0)
			a.fob_to = maxf(a.fob_to, lat + 4.0)
		widened = true
	if widened:
		a.office_w = a.fob_to + 5.0 if a.office_facing < 0 else a.fob_from - 5.0


## Makes `q` climb to `owner`'s FOB when it can (see `_share_footbridges`).
static func _join_footbridge(owner: Platform, q: Platform) -> void:
	const REACH := 80.0
	var half := RailRules.PLATFORM_LENGTH / 2.0
	var centre := owner.world(owner.fob_u, 0.0)
	var first := q.line.path.project_near(centre, REACH)
	if first.distance > REACH:
		return
	# Where the deck's centre line crosses q's stair (refined once at the stair's lateral).
	var sw := q.stair_across()
	var q_mid := (sw.x + sw.y) / 2.0
	var at_stair := owner.line.path.project_near(q.world(first.s - q.stop.s, q_mid), REACH)
	var w_owner := at_stair.lateral
	var cross := q.line.path.project_near(owner.world(owner.fob_u, w_owner), REACH)
	var qu := cross.s - q.stop.s
	# Whether q climbs to it or not, the deck reaches beyond q's deck (or its ramp) where it crosses
	# it, so its ground stairs land clear of it (Annanur's came down onto the other platform).
	_widen_over(owner, q)
	var dir := 1.0 if qu < 0.0 else -1.0
	# The two tracks nearly parallel there, so the deck's edge lies square across q's stair.
	var d_owner := owner.line.path.at(owner.stop.s + owner.fob_u).yaw
	var d_q := q.line.path.at(cross.s).yaw
	if absf(qu) + FOB_HALF_WIDTH > half - 1.0 or absf(qu) - FOB_HALF_WIDTH - FOB_STAIR_RUN < -half + 1.0 or absf(cos(d_owner - d_q)) < 0.985:
		# q keeps its own FOB: that one reaches over the owner's deck in the same way.
		_widen_over(q, owner)
		return
	q.shares_fob = true
	q.fob_u = qu
	q.stair_dir = dir
	q.office_u = qu
	var half_rise := FOB_HALF_WIDTH + FOB_STAIR_RUN
	q.exits[2] = qu + dir * (half_rise + 0.8)
	# The way onto the deck from q's stair: which edge of the deck, and where across.
	var top := owner.line.path.project_near(q.world(qu + dir * FOB_HALF_WIDTH, q_mid), REACH)
	var side := 1.0 if top.s - owner.stop.s > owner.fob_u else -1.0
	owner.fob_openings.append(Vector3(top.lateral - STAIR_WIDTH / 2.0 - 0.05, top.lateral + STAIR_WIDTH / 2.0 + 0.05, side))


## Platform numbers are the station's, not the platform's (G-561): where a station has more than one
## drawn platform (two side platforms, or other lines' platforms), its edges are numbered 1, 2, 3 in
## the order the layout meets them; an edge two lines share (within 2 m) keeps one number. A station
## with a single island stays PF 1 and PF 2 as before. The numbering is estimated, not the real one.
static func _number_station_wide(list: Array[Platform]) -> void:
	var by_station: Dictionary[String, Array] = {}
	for p in list:
		if not by_station.has(p.station.id):
			by_station[p.station.id] = []
		by_station[p.station.id].append(p)
	for id: String in by_station:
		var group: Array = by_station[id]
		if group.size() < 2:
			continue
		var seen: Array[Vector2] = []
		for item: Variant in group:
			var p := item as Platform
			for sv in p.services:
				var at := p.world(0.0, sv.edge)
				var number := -1
				for k in seen.size():
					if seen[k].distance_to(at) < 2.0:
						number = k + 1
						break
				if number < 0:
					seen.append(at)
					number = seen.size()
				sv.number = number


## How many platform faces (numbered edges) the station `station_id` has among `list`.
static func platform_count(list: Array[Platform], station_id: String) -> int:
	var numbers: Dictionary[int, bool] = {}
	for p in list:
		if p.station.id == station_id:
			for sv in p.services:
				numbers[sv.number] = true
	return numbers.size()


## The benches under a platform's shelter (G-562): an island has two rows back to back either side
## of its middle walking lane, each facing its own edge; a side platform one row along its back,
## facing the track. None where the FOB stair comes down, none up on a viaduct's narrow deck.
static func benches(p: Platform) -> Array[Bench]:
	var out: Array[Bench] = []
	var lo := minf(p.near, p.far)
	var hi := maxf(p.near, p.far)
	var rows: Array[Vector2] = []  # (back across, facing)
	if p.island:
		var off := clampf(p.half_width() - 2.6, 0.25, 1.3)
		rows.append(Vector2(p.middle() + off, 1.0))
		rows.append(Vector2(p.middle() - off, -1.0))
	elif p.half_width() >= 1.6:
		if p.track_edge(lo):
			rows.append(Vector2(hi - 0.35, -1.0))
		else:
			rows.append(Vector2(lo + 0.35, 1.0))
	var stair_u := p.stair_band()
	var stair_w := p.stair_across()
	for row in rows:
		for u in BENCH_AT:
			var b := Bench.new()
			b.u = u
			b.back = row.x
			b.facing = int(row.y)
			var w0 := minf(b.back, b.front())
			var w1 := maxf(b.back, b.front())
			# Clear of the stair, and a metre more at its foot (people step off it there).
			var past_foot := 1.0 if p.stair_dir > 0.0 else 0.5
			var past_top := 0.5 if p.stair_dir > 0.0 else 1.0
			var in_stair_u := u + BENCH_LENGTH / 2.0 > stair_u.x - past_top and u - BENCH_LENGTH / 2.0 < stair_u.y + past_foot
			var in_stair_w := w1 > stair_w.x - 0.3 and w0 < stair_w.y + 0.3
			if not p.elevated() and in_stair_u and in_stair_w:
				continue
			out.append(b)
	return out


## The waiting depth a crowd keeps in front of the benches: from an edge, how far in people stand
## so that they stay clear of seated people's feet (metres; at most 3, as before).
static func waiting_depth(p: Platform) -> float:
	var depth := minf(3.0, absf(p.far - p.near) - 1.0)
	for b in benches(p):
		for sv in p.services:
			var gap := absf(b.front() - sv.edge)
			if signf(b.front() - sv.edge) == float(sv.inward):
				depth = minf(depth, gap - 0.9)
	return maxf(1.2, depth)


static func _min(values: Array[float]) -> float:
	var m := INF
	for v in values:
		m = minf(m, v)
	return m


static func _max(values: Array[float]) -> float:
	var m := -INF
	for v in values:
		m = maxf(m, v)
	return m


## Status text for a train `wait` seconds away (0 when standing, `standing` true).
static func board_status(wait: float, standing: bool) -> String:
	if standing:
		return Tr.t("rail.status.on_platform")
	if wait < 45.0:
		return Tr.t("rail.status.arriving")
	var minutes := ceili(wait / 60.0)
	return Tr.t("rail.status.due") if minutes <= 1 else Tr.t("rail.status.min", [minutes])


## The next trains at a platform, soonest first: each service's next train and the one after, at
## most `rows` in all. Trains that run off the map still show their real destination.
static func departure_rows(platform: Platform, clock: float, rows: int = 3) -> Array[BoardRow]:
	var out: Array[BoardRow] = []
	for service in platform.services:
		var line := service.line
		# A train ending its run here takes no passengers.
		if service.stop == line.stops.size() - 1 and not line.to.beyond:
			continue
		var wait := line.next_arrival(service.stop, clock)
		if is_inf(wait):
			continue
		var standing := false
		if wait == 0.0:
			for t in line.trains(clock):
				if t.state.stopped_at == service.stop:
					standing = true
		var first := _row(line.destination(), service.number, wait, board_status(wait, standing))
		first.standing = standing
		var second := _row(line.destination(), service.number, wait + line.headway, board_status(wait + line.headway, false))
		# Where the run ends on the map and when it gets there: the timetable's own arrival times
		# (G-563), never an estimate of the board's.
		var last := line.stops.size() - 1
		if service.stop < last:
			var k := line.next_departure(service.stop, clock)
			var journey := line.run_time(service.stop, last)
			for pair: Array in [[first, k], [second, k + 1]]:
				var r := pair[0] as BoardRow
				r.terminus = line.stops[last].name
				r.journey = journey
				r.to_terminus = line.arrival_time(int(pair[1]), last) - clock
		out.append(first)
		out.append(second)
	out.sort_custom(func(a: BoardRow, b: BoardRow) -> bool: return a.wait < b.wait)
	return out.slice(0, rows)


static func _row(destination: String, number: int, wait: float, status: String) -> BoardRow:
	var r := BoardRow.new()
	r.destination = destination
	r.platform = number
	r.wait = wait
	r.status = status
	return r


## Minutes on a board, rounded up ("38 min" for 37 min 10 s).
static func minutes(seconds: float) -> int:
	return ceili(maxf(0.0, seconds) / 60.0)


## "17:42 · 38 min" (arrival time at the terminus, and the run from here), with the terminus's name
## first when it is not the destination the row shows ("Sevvapet Road 17:42 · 38 min"), or "" when
## the train makes no stop on the map after this one. `hour`: the clock's hour now; `locale` "en"/"ta".
static func arrival_text(row: BoardRow, hour: float, locale: String) -> String:
	if row.to_terminus < 0.0:
		return ""
	var at := clock_text(hour + row.to_terminus / 3600.0)
	if row.terminus != row.destination:
		return Tr.lang("rail.board.arrives_at", locale, [row.terminus, at, minutes(row.journey)])
	return Tr.lang("rail.board.arrives", locale, [at, minutes(row.journey)])


## A departure board's text in one language, for drawing and for tests: `header` (station, clock,
## how many platforms), and the four columns (titles first, then one line per row).
class Board:
	extends RefCounted
	var header: String = ""
	var pf: PackedStringArray = PackedStringArray()
	var to: PackedStringArray = PackedStringArray()
	var due: PackedStringArray = PackedStringArray()
	var arrives: PackedStringArray = PackedStringArray()


## The richer board (G-563): station name and clock, the number of platforms, then the next trains'
## platform, destination, minutes and their arrival at the terminus. `count`: the station's platforms.
static func board(platform: Platform, clock: float, hour: float, count: int, locale: String = "en") -> Board:
	var b := Board.new()
	var name := platform.station.name.to_upper()
	if locale == "ta" and platform.station.name_ta != "":
		name = platform.station.name_ta
	var platforms_text := Tr.lang("rail.board.platforms.one", locale, {"n": count}) if count == 1 else Tr.lang("rail.board.platforms.other", locale, {"n": count})
	b.header = Tr.lang("rail.board.header", locale, [name, clock_text(hour), platforms_text])
	b.pf.append(Tr.lang("rail.board.col_pf", locale))
	b.to.append(Tr.lang("rail.board.col_to", locale))
	b.due.append(Tr.lang("rail.board.col_due", locale))
	b.arrives.append(Tr.lang("rail.board.col_arrives", locale))
	for row in departure_rows(platform, clock):
		b.pf.append(str(row.platform))
		b.to.append(row.destination.to_upper() if locale == "en" else _tamil_place(platform, row.destination))
		b.due.append(_status_in(row, locale))
		b.arrives.append(arrival_text(row, hour, locale))
	return b


## The status word in one language (the row's own `status` follows the display mode).
static func _status_in(row: BoardRow, locale: String) -> String:
	if row.standing:
		return Tr.lang("rail.status.on_platform", locale)
	if row.wait < 45.0:
		return Tr.lang("rail.status.arriving", locale)
	var m := minutes(row.wait)
	return Tr.lang("rail.status.due", locale) if m <= 1 else Tr.lang("rail.status.min", locale, [m])


## A destination's Tamil name when one of the platform's lines stops there (OSM `name:ta` or the
## reviewed transliteration), else the English name as it is.
static func _tamil_place(platform: Platform, place: String) -> String:
	for sv in platform.services:
		for st in sv.line.stops:
			if st.name == place and st.name_ta != "":
				return st.name_ta
	return place


## "17:05" for a time of day in hours.
static func clock_text(hour: float) -> String:
	var minutes := floori(fposmod(hour, 24.0) * 60.0)
	return "%02d:%02d" % [minutes / 60, minutes % 60]


## The board's lines of text, for drawing and for tests: a header, then one line per train.
static func board_text(platform: Platform, clock: float, hour: float) -> PackedStringArray:
	var out := PackedStringArray(["%s  %s" % [platform.station.name.to_upper(), clock_text(hour)]])
	for row in departure_rows(platform, clock):
		out.append("PF %d  %s  %s" % [row.platform, row.destination.to_upper(), row.status.to_upper()])
	return out
