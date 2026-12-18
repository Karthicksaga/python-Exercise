extends RefCounted
## The work of `bake_station_sites.gd` (loaded once the classes are known).

const StationSites := preload("res://src/rail/station_sites.gd")
const OUT := "res://data/places/station_sites.json"
const Envelope := preload("res://src/rail/rail_envelope.gd")
const MIN_WIDTH := 3.0
## A station's only platform may be this narrow, and move this far along its line.
const LAST_WIDTH := 2.0
const SHIFT_REACH := 250
const FAR_SHIFT := 600
## A moved stop keeps this far from its neighbours along the line.
const STOP_GAP := 150.0
const FOB_REACH := 34
const OFFICE_REACH := 24
const STREET_REACH := 22
## A viaduct stair in a train's space counts this many times worse than one in a road or the
## viaduct's own structure: a train runs through it (Greenways Road's landing was taken over an end
## stair that stood only in the viaduct, 18 Dec 2026).
const TRAIN_WEIGHT := 10.0

var source: RegionalWorldSource
var layouts: CityLayouts
var clearway: Clearway
var envelope: Envelope
var sites: Dictionary = {}
var counts: Dictionary[String, int] = {}
## Keys of the decks already dropped: a station's other platform counts as its other only while it
## still stands (Kattangulathur's two each dropped for the other and the station had none, 18 Dec 2026).
var dropped: Dictionary[String, bool] = {}


func run() -> void:
	StationSites.off = true
	source = RegionalWorldSource.new()
	source.open()
	layouts = CityLayouts.create(source)
	clearway = Clearway.load_default(source.get_grid_origin(), source.get_chunk_size())
	var network := RailNetwork.load_file()
	envelope = Envelope.build(network)
	var list := StationLayout.platforms(network)
	# 1. Decks: moved along the line, flipped or narrowed where a track or another deck is in the
	# way; dropped where there is no room at all and the station has another platform.
	var placed: Array[PackedVector2Array] = []
	for i in list.size():
		_place(list, i, placed)
	_write()
	# The footbridges span the narrower decks: lay out again with the widths in.
	StationSites.off = false
	StationSites.forget()
	network = RailNetwork.load_file()
	list = StationLayout.platforms(network)
	for p in list:
		if p.elevated():
			_viaduct_stair(p, list)
		elif not p.shares_fob:
			_footbridge(p, list)
	_write()
	print("[stations] %d platforms, %s" % [list.size(), JSON.stringify(counts)])


func _count(k: String) -> void:
	counts[k] = counts.get(k, 0) + 1


func _put(p: StationLayout.Platform, k: String, v: float) -> void:
	if not sites.has(p.key):
		sites[p.key] = {}
	(sites[p.key] as Dictionary)[k] = snappedf(v, 0.01)


func _write() -> void:
	var keys := sites.keys()
	keys.sort()
	var lines: PackedStringArray = []
	for k: String in keys:
		lines.append("%s:%s" % [JSON.stringify(k), JSON.stringify(sites[k])])
	var f := FileAccess.open(OUT, FileAccess.WRITE)
	f.store_string("{\n" + ",\n".join(lines) + "\n}\n")
	f.close()


## Where platform `i`'s deck goes (G-2401): the nearest stop position along its line, on either side
## of its own track, where no track's train space and no earlier deck is in the way; first at (nearly)
## full width, then narrowed to MIN_WIDTH; else dropped, or for a station's only platform moved
## further and narrowed to LAST_WIDTH.
func _place(list: Array[StationLayout.Platform], i: int, placed: Array[PackedVector2Array]) -> void:
	var p := list[i]
	var width := absf(p.far - p.near)
	var side := signf(p.far - p.near)
	var others := false
	for k in list.size():
		var o := list[k]
		if k != i and not dropped.has(o.key) and o.station.name == p.station.name and o.world(0, 0).distance_to(p.world(0, 0)) < StationLayout.SAME_STATION:
			others = true
	var found := _search(p, maxf(MIN_WIDTH, width - 0.25), SHIFT_REACH, placed)
	if found.is_empty():
		found = _search(p, MIN_WIDTH, SHIFT_REACH, placed)
	if found.is_empty() and not others:
		found = _search(p, LAST_WIDTH, FAR_SHIFT, placed)
	if found.is_empty():
		dropped[p.key] = true
		_put(p, "drop", 1.0)
		_count("dropped")
		print("[stations] %s %s at %s: no room for a deck, dropped%s" % [p.key, p.station.name, p.world(0, p.middle()), "" if others else " (the station's only one)"])
		return
	var s: float = found["s"]
	var turn: float = found["side"]
	var clear: float = minf(width, float(found["width"]))
	if absf(s - p.stop.s) > 0.5:
		_put(p, "s", s)
		_count("moved")
		# The other direction's stop at this island moves with it.
		var centre := p.line.path.at(s).point()
		for k in range(1, p.services.size()):
			var sv := p.services[k]
			var key := "%s:%d" % [sv.line.id, sv.stop]
			if not sites.has(key):
				sites[key] = {}
			(sites[key] as Dictionary)["s"] = snappedf(sv.line.path.project(centre).s, 0.01)
	if turn != side:
		_put(p, "flip", 1.0)
		_count("flipped")
	if clear < width - 0.05:
		_put(p, "width", clear)
		_count("narrowed")
	placed.append(_outline(p, s, turn, clear, 0.2))


## {"s", "side", "width"} of the first place with at least `want` metres of clear deck, or {}.
func _search(p: StationLayout.Platform, want: float, reach: int, placed: Array[PackedVector2Array]) -> Dictionary:
	var side := signf(p.far - p.near)
	var width := absf(p.far - p.near)
	var length := p.line.path.length()
	var half := RailRules.PLATFORM_LENGTH / 2.0
	var line := p.line
	var from := 0.0
	var to := length
	if p.index > 0:
		from = line.stops[p.index - 1].s + STOP_GAP
	if p.index + 1 < line.stops.size():
		to = line.stops[p.index + 1].s - STOP_GAP
	var sides: Array[float] = [side]
	if p.services.size() == 1:
		sides.append(-side)
	for k in range(0, reach / 10 + 1):
		for dir: float in ([1.0] if k == 0 else [-1.0, 1.0]):
			var s := p.stop.s + dir * k * 10.0
			if k > 0 and (s < maxf(from, half + 8.0) or s > minf(to, length - half - 8.0) or line.underground_at(s)):
				continue
			for turn in sides:
				var clear := _clear_width(p, s, turn, width, placed)
				if clear >= minf(want, width):
					if k > 0 and _on_road(p, s, turn, clear):
						continue
					return {"s": s, "side": turn, "width": clear}
	return {}


func _outline(p: StationLayout.Platform, s: float, turn: float, width: float, margin: float) -> PackedVector2Array:
	var half := RailRules.PLATFORM_LENGTH / 2.0 + margin
	var lo := turn * (RailRules.PLATFORM_EDGE - margin)
	var hi := turn * (RailRules.PLATFORM_EDGE + width + margin)
	var out := PackedVector2Array()
	for k in 23:
		out.append(p.line.path.beside(s + lerpf(-half, half, k / 22.0), lo))
	for k in range(22, -1, -1):
		out.append(p.line.path.beside(s + lerpf(-half, half, k / 22.0), hi))
	return out


## How wide the deck at stop position `s` on side `turn` can be (up to `width`) before it (or its end
## ramps) reaches into a train's space or an earlier deck.
func _clear_width(p: StationLayout.Platform, s: float, turn: float, width: float, placed: Array[PackedVector2Array]) -> float:
	var half := RailRules.PLATFORM_LENGTH / 2.0
	var elevated := p.line.height_at(s) > 1.5
	var y := p.line.height_at(s) + RailRules.PLATFORM_HEIGHT
	# The deck from its foot to its top, and the shelter's roof where it stands: a viaduct deck
	# checked only at its top stood in a lower line's train space beside it (Alandur), and a roof in
	# a higher one's (St. Thomas Mount, 18 Dec 2026).
	var heights: Array[float] = [p.line.height_at(s) + 0.4, y]
	var roof: Array[float] = [y + StationLayout.SHED_EAVES - 1.0, y + StationLayout.SHED_EAVES + 0.7]
	var reach := half if elevated else half + 6.0
	var rows := ceili(2.0 * reach / 2.0)
	var box := Rect2(p.line.path.beside(s, 0.0), Vector2.ZERO).grow(half + 30.0)
	var decks: Array[PackedVector2Array] = []
	for deck in placed:
		if Clearway.box_of(deck).intersects(box):
			decks.append(deck)
	var w := 0.0
	var good := 0.0
	while true:
		var lateral := turn * (RailRules.PLATFORM_EDGE + w)
		var last := Vector2.INF
		for k in rows + 1:
			var u := lerpf(-reach, reach, float(k) / rows)
			var q := p.line.path.beside(s + u, lateral)
			for h in heights:
				if envelope.intrusion(q, h) > 0.03:
					return good
				# The deck is drawn in 2 m chords: on the inside of a bend a chord's middle comes
				# nearer the track than its ends (Alandur's edge, 0.09 m into its own line's, 18 Dec 2026).
				if last.is_finite() and envelope.intrusion((last + q) / 2.0, h) > 0.03:
					return good
			last = q
			if u >= StationLayout.SHED_FROM and u <= StationLayout.SHED_TO:
				for h in roof:
					if envelope.intrusion(q, h) > 0.03:
						return good
			if absf(u) <= half:
				for deck in decks:
					if Geometry2D.is_point_in_polygon(q, deck):
						return good
		good = w
		if w >= width - 0.001:
			return width
		w = minf(width, w + 0.1)
	return good


## Whether a moved deck would stand in a carriageway.
func _on_road(p: StationLayout.Platform, s: float, turn: float, width: float) -> bool:
	if p.line.height_at(s) > 1.5:
		return false
	var probe := Building.new()
	probe.outline = _outline(p, s, turn, width, 0.0)
	probe.height = 4.0
	var box := Clearway.box_of(probe.outline)
	var cell := source.cell_at(box.get_center())
	if not source.tiles.has(source.tile_of(cell)):
		return false
	return float(Clearway.worst(probe, Clearway.of_kind(Clearway.road_strips(layouts.layout_for(cell), box.grow(20.0)), Clearway.ROAD))[0]) > 0.5


## How badly a footprint on the ground (or from `low` up) stands on a track, a road or a deck, metres.
func _bad(p: StationLayout.Platform, u0: float, u1: float, w0: float, w1: float, low: float, high: float, list: Array[StationLayout.Platform]) -> float:
	var probe := Building.new()
	probe.outline = PackedVector2Array([p.world(u0, w0), p.world(u1, w0), p.world(u1, w1), p.world(u0, w1)])
	probe.min_height = low
	probe.height = high
	var box := Clearway.box_of(probe.outline)
	var bad := 0.0
	var cell := source.cell_at(box.get_center())
	if source.tiles.has(source.tile_of(cell)):
		bad = float(Clearway.worst(probe, Clearway.of_kind(Clearway.road_strips(layouts.layout_for(cell), box.grow(20.0)), Clearway.ROAD))[0])
	bad = maxf(bad, float(Clearway.worst(probe, _rails(box, low, high))[0]))
	# Up on a viaduct, any track's train space at its height (the stair's landing reached over the
	# other line's track at Greenways Road, Taramani and Guindy, 18 Dec 2026). On the ground the
	# rail strips above already keep a footbridge stair off every track.
	if p.elevated():
		bad = maxf(bad, TRAIN_WEIGHT * _in_train_space(p, u0, u1, w0, w1, low, high))
	for o in list:
		if o == p or o.world(0, 0).distance_to(p.world(0, 0)) > 250.0 or o.base() > high or o.base() + 1.0 < low:
			continue
		if Clearway.overlap_area(probe.outline, StationLayout._deck_outline(o, 0.0)) > 0.3:
			bad = maxf(bad, 2.0)
	return bad


## How deep a box (along u0..u1, across w0..w1, from `low` to `high`) reaches into a train's space.
func _in_train_space(p: StationLayout.Platform, u0: float, u1: float, w0: float, w1: float, low: float, high: float) -> float:
	var nu := maxi(1, ceili(absf(u1 - u0) / 0.5))
	var nw := maxi(1, ceili(absf(w1 - w0) / 0.5))
	var ny := maxi(1, ceili(absf(high - low) / 1.0))
	var worst := 0.0
	for i in nu + 1:
		for j in nw + 1:
			var q := p.world(lerpf(u0, u1, float(i) / nu), lerpf(w0, w1, float(j) / nw))
			for k in ny + 1:
				worst = maxf(worst, envelope.intrusion(q, lerpf(low, high, float(k) / ny)))
	return worst


func _rails(box: Rect2, _low: float, _high: float) -> Array[Clearway.Strip]:
	return clearway.rail_in(box)


func _footbridge(p: StationLayout.Platform, list: Array[StationLayout.Platform]) -> void:
	var u1 := p.fob_u + StationLayout.FOB_HALF_WIDTH
	var run := StationLayout.FOB_HEIGHT / StationLayout.STAIR_SLOPE
	var found := {"from": -1.0, "to": -1.0}
	var worst := {"from": 0.0, "to": 0.0}
	for end: String in ["from", "to"]:
		var dir := -1.0 if end == "from" else 1.0
		var w := p.fob_from if end == "from" else p.fob_to
		for e in FOB_REACH + 1:
			var outer := w + dir * e
			var inner := outer - dir * StationLayout.STAIR_WIDTH
			var bad := _bad(p, u1, u1 + run, minf(outer, inner), maxf(outer, inner), 0.0, 8.0, list)
			# Off the foot, where people step onto the ground.
			bad = maxf(bad, _bad(p, u1 + run, u1 + run + 1.0, minf(outer, inner), maxf(outer, inner), 0.0, 2.0, list) if bad <= 0.05 else bad)
			if e == 0:
				worst[end] = bad
			if bad <= 0.05:
				found[end] = float(e)
				break
	if float(found["from"]) < 0.0 and float(found["to"]) < 0.0:
		# One way to the street at least.
		found["from" if float(worst["from"]) <= float(worst["to"]) else "to"] = 0.0
		_count("no_clear_stair")
		print("[stations] %s %s: no clear place for a street stair" % [p.key, p.station.name])
	for end: String in found:
		if float(found[end]) > 0.0:
			_put(p, end, float(found[end]))
			_count("stair_moved")
		elif float(found[end]) < 0.0:
			# Both ends of every footbridge come down to the street (the walk test): it stays.
			_count("stair_in_the_way")
	# The office goes with its landing.
	var out := 1.0 if p.office_facing < 0 else -1.0
	var end := "to" if out > 0.0 else "from"
	var at := p.office_w + out * maxf(0.0, float(found[end]))
	var hu := StationLayout.OFFICE_HALF_LENGTH
	var hd := StationLayout.OFFICE_HALF_DEPTH
	for e in OFFICE_REACH + 1:
		var w := at + out * e
		if _bad(p, p.office_u - hu, p.office_u + hu, w - hd - 0.4, w + hd + 0.4, 0.0, 3.8, list) <= 0.05:
			if e > 0:
				_put(p, "office", float(e))
				_count("office_moved")
			return
	_put(p, "office", -1.0)
	_count("office_left_out")


func _viaduct_stair(p: StationLayout.Platform, list: Array[StationLayout.Platform]) -> void:
	var best := INF
	var option := p.mrts_option
	var reach := 0.0
	for e in STREET_REACH + 1:
		for k in 4:
			if k >= 2 and e > 0:
				continue
			var st := StationLayout.mrts_stair_option(p, k, float(e))
			# Past the end of its line (Chennai International Airport) the stair has no ground to stand on.
			if p.world(st.foot_u, 0.0).distance_to(p.world(st.foot_u - st.dir, 0.0)) < 0.5:
				continue
			# The flight (from head height down it is in the way), and its landing up at the deck.
			var mid := (st.top_u + st.foot_u) / 2.0
			var bad := _bad(p, minf(mid, st.foot_u), maxf(mid, st.foot_u), st.w0, st.w1, 0.0, st.top / 2.0, list)
			bad += _bad(p, minf(mid, st.top_u), maxf(mid, st.top_u), st.w0, st.w1, st.top / 2.0 - 0.3, st.top, list)
			bad += _bad(p, st.landing_from, st.landing_to, st.w0, st.w1, 0.0, st.top, list)
			# The whole landing, from the deck across to the flight, in no train space (only the
			# flight's width was looked at: Greenways Road's crossed the other line's track, 18 Dec
			# 2026); over the street it may reach (`reach`).
			bad += TRAIN_WEIGHT * _in_train_space(p, st.landing_from, st.landing_to, st.landing_w0, st.landing_w1, st.top - 1.0, st.top)
			if bad < best - 0.05:
				best = bad
				option = k
				reach = float(e)
		if best <= 0.05:
			break
	if option != p.mrts_option or reach > 0.0:
		_put(p, "option", float(option))
		if reach > 0.0:
			_put(p, "reach", reach)
		_count("viaduct_stair_moved")
	if best > 0.05:
		_count("viaduct_stair_in_road")
		print("[stations] %s %s: street stair still %.1f m in a road or track" % [p.key, p.station.name, best])


