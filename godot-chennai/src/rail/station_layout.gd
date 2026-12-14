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

## FOB deck height above the ground, metres (clears the overhead wires; estimated).
const FOB_HEIGHT := 7.2
## FOB stairs on the platform: run along the platform, metres.
const FOB_STAIR_RUN := 12.5
## Half the FOB deck's width (along the platform), metres.
const FOB_HALF_WIDTH := 1.5
## How far from the stop's centre the FOB crosses, metres (towards the front of the train).
const FOB_AT := -30.0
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
	## Where people leave the platform (along it): its two end ramps and the FOB stair foot.
	var exits: PackedFloat64Array = PackedFloat64Array()
	## Busier stations get bigger crowds (Egmore, the islands); 0.5 to 1.
	var busy: float = 0.55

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

	## Along range of the platform stair: from the FOB's edge to its foot on the deck.
	func stair_along() -> Vector2:
		return Vector2(fob_u + FOB_HALF_WIDTH, fob_u + FOB_HALF_WIDTH + FOB_STAIR_RUN)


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
static func platforms(network: RailNetwork) -> Array[Platform]:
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
	_number_station_wide(out)
	return out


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
	var stair_u := p.stair_along()
	var stair_w := p.stair_across()
	for row in rows:
		for u in BENCH_AT:
			var b := Bench.new()
			b.u = u
			b.back = row.x
			b.facing = int(row.y)
			var w0 := minf(b.back, b.front())
			var w1 := maxf(b.back, b.front())
			var in_stair_u := u + BENCH_LENGTH / 2.0 > stair_u.x - 0.5 and u - BENCH_LENGTH / 2.0 < stair_u.y + 1.0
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
