class_name TransitJobs
extends RefCounted
## The bus and train side jobs offered on the map (G-618, "Work on the map" in
## `suggestions/2026-11-27-godot-mission-redesign.md`): the depots read from the `work` list of the
## mission overlay (`world_missions.json`), and the jobs made from the real transit data: a stretch
## of a mapped bus route (`BusRouteShift`) or of a suburban line (`TrainRunJob`). Pure logic.
##
## Bus stops closer than `MERGE` m along the route are one stop for the job (OSM maps a pole on
## each side of a junction and several poles of one stand: 21G has five "LIC" stops within 300 m).
## Passengers are drawn from a seeded random (the same job gives the same crowd), more at the rush.

const MERGE := 120.0
## The bay (G-624): the front door's mark this far inside the left kerb of the road the route runs
## on, level with the pole; never nearer the route's line than BAY_MIN. OSM's poles stand anywhere
## from the middle of the road to 20 m beyond it, or across a divided road: a bay rule measured to
## the raw pole could not be met at about a third of the 21G's stops.
const BAY_INSET := 0.4
const BAY_MIN := 1.5
const BUS_ROUTE := "bus_route"
const TRAIN_RUN := "train_run"


## A place on the map that offers a side job.
class Depot:
	extends RefCounted
	var id := ""
	var kind := ""
	var title := ""
	var brief := ""
	## Letter and colour on the maps.
	var icon := "B"
	var colour := Color.WHITE
	var x := 0.0
	var z := 0.0
	var radius := 4.0
	var where := ""
	## Bus: the route's number and the names of its first and last stop for the job.
	var route := ""
	var from_stop := ""
	var to_stop := ""
	## Train: the line's id and the station names.
	var line := ""

	func position() -> Vector2:
		return Vector2(x, z)


## The depots in the overlay's `work` list (missing or damaged entries are skipped).
static func depots_from(data: Dictionary) -> Array[Depot]:
	var out: Array[Depot] = []
	var list: Variant = data.get("work", [])
	if not (list is Array):
		return out
	for item: Variant in list:
		if not (item is Dictionary):
			continue
		var d: Dictionary = item
		var place: Variant = d.get("place", {})
		if not (place is Dictionary):
			continue
		var p: Dictionary = place
		var dep := Depot.new()
		dep.id = str(d.get("id", ""))
		dep.kind = str(d.get("kind", ""))
		dep.title = str(d.get("title", ""))
		dep.brief = str(d.get("brief", ""))
		dep.icon = str(d.get("icon", "B"))
		dep.colour = Color.from_string(str(d.get("colour", "#f4a62a")), Color.WHITE)
		dep.x = float(p.get("x", 0.0))
		dep.z = float(p.get("z", 0.0))
		dep.radius = float(p.get("radius", 4.0))
		dep.where = str(d.get("where", ""))
		dep.route = str(d.get("route", ""))
		dep.from_stop = str(d.get("from", ""))
		dep.to_stop = str(d.get("to", ""))
		dep.line = str(d.get("line", ""))
		if dep.id != "" and (dep.kind == BUS_ROUTE or dep.kind == TRAIN_RUN):
			out.append(dep)
	return out


static func load_depots(path: String = MissionGraph.DEFAULT_PATH) -> Array[Depot]:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return depots_from(data) if data is Dictionary else ([] as Array[Depot])


## Fast travel (the bus ride's FAST TRAVEL) is never allowed while a side job runs.
static func allows_fast_travel(job_running: bool) -> bool:
	return not job_running


## The usable route with this number whose first stop is named `from_name` (or, without a name, the
## longest one with that number), or null.
static func find_route(net: TransitNetwork, ref: String, from_name: String = "") -> TransitNetwork.Route:
	var best: TransitNetwork.Route = null
	for r in net.routes:
		if r.ref != ref or r.stops.size() < 2 or r.path.size() < 2:
			continue
		if from_name != "" and net.stops[r.stops[0]].name != from_name and r.from_name != from_name:
			continue
		if best == null or r.length() > best.length():
			best = r
	return best


## The route's stop numbers kept for a job from stop number `first` to `last`, stops closer than
## MERGE m (along the route) to the last kept one dropped; the last is always kept.
static func merged_stops(route: TransitNetwork.Route, first: int, last: int, merge: float = MERGE) -> PackedInt32Array:
	var out := PackedInt32Array()
	last = mini(last, route.stops.size() - 1)
	for k in range(first, last + 1):
		if out.is_empty() or route.stop_at[k] - route.stop_at[out[out.size() - 1]] >= merge:
			out.append(k)
		elif k == last:
			out[out.size() - 1] = k
	return out


## The stop number on `route` whose stop is named `name` (the first such), or -1.
static func stop_number_named(net: TransitNetwork, route: TransitNetwork.Route, name: String) -> int:
	for k in route.stops.size():
		if net.stops[route.stops[k]].name == name:
			return k
	return -1


## Passengers getting on and off at each kept stop: [boarding, alighting] pairs. The rush (as
## `TransitLayer.full_at`) brings more. Seeded, so a job is the same each time it is played.
static func crowd(count: int, hour: float, seed_value: int) -> Array[Vector2i]:
	var rng := SeededRandom.new(seed_value)
	var rush := (hour >= 8.0 and hour < 10.5) or (hour >= 17.5 and hour < 20.5)
	var out: Array[Vector2i] = []
	for k in count:
		var board := floori(rng.next() * (7.0 if rush else 5.0))
		var alight := floori(rng.next() * (5.0 if rush else 4.0))
		if k == 0:
			board += 3
			alight = 0
		if k == count - 1:
			board = 0
		out.append(Vector2i(board, alight))
	return out


## A bus route shift over `route` from stop number `first` to `last` (merged).
static func bus_shift(net: TransitNetwork, route: TransitNetwork.Route, first: int, last: int, hour: float = 12.0, merge: float = MERGE) -> BusRouteShift:
	var ks := merged_stops(route, first, last, merge)
	if ks.size() < 2:
		return null
	var people := crowd(ks.size(), hour, route.osm + first * 31)
	var along := PackedFloat32Array()
	var dwells := PackedFloat32Array()
	for i in ks.size():
		along.append(route.stop_at[ks[i]])
		dwells.append(BusRouteShift.dwell_for(people[i].y, people[i].x))
	var due := BusRouteShift.due_times(along, dwells)
	var list: Array[BusRouteShift.Stop] = []
	for i in ks.size():
		var st := net.stops[route.stops[ks[i]]]
		var s := BusRouteShift.Stop.make(st.label(), st.position.x, st.position.y, due[i], people[i].x, people[i].y, along[i] - along[0])
		s.name_ta = st.name_ta
		s.route_at = along[i]
		list.append(s)
	var title := "%s %s → %s" % [route.ref, list[0].name, list[list.size() - 1].name]
	return BusRouteShift.make(title, list, along[along.size() - 1] - along[0])


## The bay for a stop at `at` metres along `route`: on the left of the direction of travel,
## `kerb_left` metres from the route's line (the road's left kerb there; the route lies on the
## road's centre line), `BAY_INSET` inside it.
static func bay_point(route: TransitNetwork.Route, at: float, kerb_left: float) -> Vector2:
	var f := route.direction_at(at)
	var left := Vector2(f.y, -f.x)
	return route.point_at(at) + left * maxf(BAY_MIN, kerb_left - BAY_INSET)


## Moves `stop`'s mark to its bay (`bay_point`); `kerb_left` < 0 (no road found) keeps the pole.
static func fit_bay(route: TransitNetwork.Route, stop: BusRouteShift.Stop, kerb_left: float) -> void:
	stop.bay_fitted = true
	if kerb_left < 0.0:
		return
	var p := bay_point(route, stop.route_at, kerb_left)
	stop.x = p.x
	stop.z = p.y


## The shift a bus depot offers (null when its route is not in the data).
static func shift_for(net: TransitNetwork, depot: Depot, hour: float = 12.0) -> BusRouteShift:
	var route := find_route(net, depot.route, "")
	if route == null:
		return null
	var first := stop_number_named(net, route, depot.from_stop) if depot.from_stop != "" else 0
	var last := stop_number_named(net, route, depot.to_stop) if depot.to_stop != "" else route.stops.size() - 1
	if first < 0:
		first = 0
	if last < 0 or last <= first:
		last = route.stops.size() - 1
	return bus_shift(net, route, first, last, hour)


## The stop index named `name` on `line`, or -1.
static func line_stop(on_line: RailLine, name: String) -> int:
	for i in on_line.stops.size():
		if on_line.stops[i].name == name:
			return i
	return -1


## The train job a train depot offers on `rail` (null when its line or stations are not there).
static func train_job_for(rail: RailNetwork, depot: Depot) -> TrainRunJob:
	var on_line: RailLine = null
	for l in rail.lines:
		if l.id == depot.line:
			on_line = l
	if on_line == null:
		return null
	var a := line_stop(on_line, depot.from_stop)
	var b := line_stop(on_line, depot.to_stop) if depot.to_stop != "" else on_line.stops.size() - 1
	if a < 0 or b <= a:
		return null
	return TrainRunJob.make(on_line, a, b)
