class_name RouteBoard
extends RefCounted
## What a city bus shows about its route (decision G-1326): the "via" places of a route in the
## order the bus passes them, the pages the destination board cycles through (route number stays;
## DESTINATION, then VIA stop 1, VIA stop 2, VIA stop 3, then round again), the page clock, and
## the state of the in-bus strip (which stop the bus is at, the next one, how far). Pure logic, no
## nodes, nothing random: the same route always gives the same pages and the same order.

## Seconds each board page stays up.
const PAGE_SECONDS := 2.5
## Via places on a board (2 to 4 wanted; fewer when the route names fewer).
const VIA_COUNT := 3
## Rows of the in-bus strip's stop window.
const WINDOW := 4
const WINDOW_NARROW := 3
const KIND_DEST := &"dest"
const KIND_VIA := &"via"
## Tamil for "via" (needs native review, `transit.via` in the catalogs).
const VIA_TA := "வழி"
const VIA_EN := "via"

## Stop names that read as a shop, a hall or a company rather than a place: kept off the board
## (no real business names, `chennai-game-design`).
static var _business: RegEx = null
static var _cache: Dictionary[int, Array] = {}
static var _via_cache: Dictionary[int, Array] = {}


static func _is_business(name: String) -> bool:
	if _business == null:
		_business = RegEx.new()
		_business.compile("(?i)\\b(theat(re|er)|cinema|mall|hospital|hotel|bank|mills?|textiles?|jewel|showroom|supermarket|petrol|bunk|restaurant|school|college|company|ltd|pvt)\\b")
	return _business.search(name) != null


## Up to `count` major places along the route, in the direction the bus runs (the order of
## `route.stops`): {en, ta, stop (index into the network's stops), number (stop number on the route)}.
## The route's named stops (not its first or last, not repeats, not shops) are cut into `count`
## equal runs in order and the busiest stop of each run (most routes calling) is taken, so the
## list is spread along the route and ordered.
static func via(net: TransitNetwork, route: TransitNetwork.Route, count: int = VIA_COUNT) -> Array[Dictionary]:
	if route == null:
		return []
	var key := route.get_instance_id() * 8 + count
	if not _via_cache.has(key):
		_via_cache[key] = _pick_via(net, route, count)
	var cached: Array[Dictionary] = []
	cached.assign(_via_cache[key])
	return cached


static func _pick_via(net: TransitNetwork, route: TransitNetwork.Route, count: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if net == null or route == null or route.stops.size() < 3:
		return out
	var ends: Array[String] = [route.from_name.to_lower(), route.to_name.to_lower()]
	var first_name := _label(net.stops[route.stops[0]]).to_lower()
	var last_name := _label(net.stops[route.stops[route.stops.size() - 1]]).to_lower()
	ends.append(first_name)
	ends.append(last_name)
	var seen: Dictionary = {}
	var cands: Array[Dictionary] = []
	for k in range(1, route.stops.size() - 1):
		var s := net.stops[route.stops[k]]
		var label := _label(s)
		var key := label.to_lower()
		if s.name == "" and s.name_ta == "":
			continue
		if ends.has(key) or seen.has(key) or _is_business(label):
			continue
		seen[key] = true
		cands.append({"en": label, "ta": s.name_ta, "stop": s.index, "number": k, "weight": s.routes.size()})
	var m := cands.size()
	var want := mini(count, m)
	for j in want:
		var lo := j * m / want
		var hi := (j + 1) * m / want
		var best := lo
		for i in range(lo, hi):
			if int(cands[i]["weight"]) > int(cands[best]["weight"]):
				best = i
		var c := cands[best]
		out.append({"en": c["en"], "ta": c["ta"], "stop": c["stop"], "number": c["number"]})
	return out


static func _label(s: TransitNetwork.Stop) -> String:
	return s.name if s.name != "" else s.name_ta


## The board's pages for a route: the destination page, then one page per via place, each
## {kind, en, ta} with the text ready for the destination label (Tamil above English, each line
## trimmed to the board). Cached per route.
static func pages(net: TransitNetwork, route: TransitNetwork.Route) -> Array[String]:
	var key := route.get_instance_id()
	if _cache.has(key):
		var cached: Array[String] = []
		cached.assign(_cache[key])
		return cached
	var out: Array[String] = [RouteSign.compose(route.to_name, route.to_ta)]
	for v in via(net, route):
		out.append(via_text(String(v["en"]), String(v["ta"])))
	_cache[key] = out
	return out


## One via page: "வழி <Tamil name>" above "via <English name>". Without a Tamil name the top line is
## just the Tamil word for via (no made-up Tamil).
static func via_text(english: String, tamil: String) -> String:
	var ta := RouteSign.compose("", (VIA_TA + " " + tamil) if tamil != "" else VIA_TA)
	var en := RouteSign.compose(VIA_EN + " " + english, "")
	return ta + "\n" + en


## Index of the page showing at `seconds` of game time. Reduced motion: always the first page.
static func page_at(page_count: int, seconds: float, reduced: bool) -> int:
	if page_count <= 1 or reduced:
		return 0
	return int(floorf(maxf(seconds, 0.0) / PAGE_SECONDS)) % page_count


# --- The in-bus strip ------------------------------------------------------------------------


## The strip's state. `current`: stop number the bus is at or last passed (-1 before the first),
## `next`: the stop it runs to (-1 past the last), `dist`: metres to `next`, `standing`: at a stop
## with its doors.
class StripState:
	extends RefCounted
	var ref: String = ""
	var dest_en: String = ""
	var dest_ta: String = ""
	var via: Array[Dictionary] = []
	var stops: Array[Dictionary] = []
	var current: int = -1
	var next: int = -1
	var dist: float = 0.0
	var eta_minutes: float = 0.0
	var fraction: float = 0.0
	var standing: bool = false
	var total_stops: int = 0
	## Stop numbers shown, in order.
	var window: PackedInt32Array = PackedInt32Array()


## `progress`: metres along the route (RouteBuses' `progress`), `next_stop`: the snapshot's `next`.
static func strip_from_progress(net: TransitNetwork, route: TransitNetwork.Route, progress: float, next_stop: int, standing: bool, window_size: int = WINDOW) -> StripState:
	var n := route.stops.size()
	var cur := next_stop if standing else next_stop - 1
	var nxt := next_stop + 1 if standing else next_stop
	cur = clampi(cur, -1, n - 1)
	nxt = nxt if nxt < n else -1
	var dist := 0.0
	var frac := 1.0
	if nxt >= 0:
		dist = maxf(0.0, route.stop_at[nxt] - progress)
		var from_at := route.stop_at[cur] if cur >= 0 else 0.0
		frac = clampf((progress - from_at) / maxf(route.stop_at[nxt] - from_at, 1.0), 0.0, 1.0)
		if standing:
			frac = 0.0
	return _state(net, route, cur, nxt, dist, frac, standing, window_size)


## For a driver who knows the distance to the next stop rather than the route's progress.
static func strip_from_distance(net: TransitNetwork, route: TransitNetwork.Route, next_stop: int, dist: float, standing: bool, window_size: int = WINDOW) -> StripState:
	var n := route.stops.size()
	var nxt := clampi(next_stop, 0, n - 1)
	var cur := nxt - 1
	var span := route.stop_at[nxt] - (route.stop_at[cur] if cur >= 0 else maxf(0.0, route.stop_at[nxt] - 400.0))
	var frac := clampf(1.0 - dist / maxf(span, 1.0), 0.0, 1.0)
	if standing:
		return _state(net, route, nxt, nxt + 1 if nxt + 1 < n else -1, 0.0, 0.0, true, window_size)
	return _state(net, route, cur, nxt, dist, frac, false, window_size)


static func _state(net: TransitNetwork, route: TransitNetwork.Route, cur: int, nxt: int, dist: float, frac: float, standing: bool, window_size: int) -> StripState:
	var st := StripState.new()
	st.ref = route.ref
	st.total_stops = route.stops.size()
	st.dest_en = route.to_name
	st.dest_ta = route.to_ta
	st.via = via(net, route)
	st.current = cur
	st.next = nxt
	st.dist = dist
	st.fraction = frac
	st.standing = standing
	st.eta_minutes = dist / TransitTimetable.metres_per_minute()
	st.window = window(route.stops.size(), cur, nxt, window_size)
	for k in st.window:
		var s := net.stops[route.stops[k]]
		st.stops.append({"number": k, "en": _label(s), "ta": s.name_ta})
	return st


## Stop numbers of the rows to show: `size` consecutive stops holding the current stop with one
## passed stop above it, kept inside the route.
static func window(total: int, cur: int, nxt: int, size: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	if total <= 0:
		return out
	size = mini(size, total)
	var anchor := cur if cur >= 0 else maxi(nxt, 0)
	var start := clampi(anchor - 1, 0, total - size)
	for i in size:
		out.append(start + i)
	return out


## A stop name for the display language: Tamil first when Tamil is on, English otherwise, each
## falling back to the other; both on one line when both are shown and differ.
static func pick_name(english: String, tamil: String, mode: Tr.Mode) -> String:
	match mode:
		Tr.Mode.TAMIL:
			return tamil if tamil != "" else english
		Tr.Mode.BOTH:
			if tamil != "" and english != "" and tamil != english:
				return "%s · %s" % [tamil, english]
			return english if english != "" else tamil
	return english if english != "" else tamil
