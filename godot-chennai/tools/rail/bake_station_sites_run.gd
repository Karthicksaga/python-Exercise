extends RefCounted
## The work of `bake_station_sites.gd` (loaded once the classes are known).

const StationSites := preload("res://src/rail/station_sites.gd")
const OUT := "res://data/places/station_sites.json"
const MIN_WIDTH := 3.0
const FOB_REACH := 34
const OFFICE_REACH := 24
const STREET_REACH := 22

var source: RegionalWorldSource
var layouts: CityLayouts
var clearway: Clearway
var sites: Dictionary = {}
var counts: Dictionary[String, int] = {}


func run() -> void:
	StationSites.off = true
	source = RegionalWorldSource.new()
	source.open()
	layouts = CityLayouts.create(source)
	clearway = Clearway.load_default(source.get_grid_origin(), source.get_chunk_size())
	var network := RailNetwork.load_file()
	var list := StationLayout.platforms(network)
	# 1. Decks: narrower where a track or another deck is in the way.
	for i in list.size():
		_width(list, i)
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


func _width(list: Array[StationLayout.Platform], i: int) -> void:
	var p := list[i]
	var width := absf(p.far - p.near)
	if p.island or p.track_edge(p.far):
		if _clear_width(p, list, i) < width - 0.3:
			_count("island_on_track")
			print("[stations] island %s %s keeps its deck over a track" % [p.key, p.station.name])
		return
	var clear := _clear_width(p, list, i)
	if clear >= width - 0.05:
		return
	# The other side of its own track, where the rail file put it over the neighbouring one.
	if clear < width - 0.5 and p.services.size() == 1:
		p.near = -p.near
		p.far = -p.far
		var other := _clear_width(p, list, i)
		if other >= MIN_WIDTH and other > clear + 0.5:
			_put(p, "flip", 1.0)
			_count("flipped")
			if other < width - 0.05:
				_put(p, "width", other)
				p.far = p.near + signf(p.far) * other
			return
		p.near = -p.near
		p.far = -p.far
	if clear < MIN_WIDTH:
		_count("no_room")
		print("[stations] %s %s at %s: %.1f m of %.1f m clear, left as it is" % [p.key, p.station.name, p.world(0, p.middle()), clear, width])
		return
	_count("narrowed")
	_put(p, "width", clear)
	p.far = p.near + signf(p.far - p.near) * clear


## How wide the deck can be before it lies over another line's track or an earlier platform's deck.
func _clear_width(p: StationLayout.Platform, list: Array[StationLayout.Platform], i: int) -> float:
	var half := RailRules.PLATFORM_LENGTH / 2.0
	var side := signf(p.far - p.near)
	var width := absf(p.far - p.near)
	var box := Rect2(p.world(0, p.middle()), Vector2.ZERO).grow(90.0)
	var strips: Array[Clearway.Strip] = []
	for s in clearway.rail_in(box):
		if absf(s.lift - (p.base() if p.elevated() else 0.0)) < 3.0:
			strips.append(s)
	var decks: Array[PackedVector2Array] = []
	for k in i:
		var o := list[k]
		if o.world(0, 0).distance_to(p.world(0, 0)) < 220.0 and absf(o.base() - p.base()) < 3.0:
			decks.append(StationLayout._deck_outline(o, 0.2))
	var d := 0.5
	while d <= width:
		for k in 23:
			var q := p.world(lerpf(-half, half, k / 22.0), p.near + side * d)
			for s in strips:
				if Geometry2D.get_closest_point_to_segment(q, s.a, s.b).distance_to(q) < 1.6:
					return d - 0.5
			for deck in decks:
				if Geometry2D.is_point_in_polygon(q, deck):
					return d - 0.5
		d += 0.25
	return width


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
	for o in list:
		if o == p or o.world(0, 0).distance_to(p.world(0, 0)) > 250.0 or o.base() > high or o.base() + 1.0 < low:
			continue
		if Clearway.overlap_area(probe.outline, StationLayout._deck_outline(o, 0.0)) > 0.3:
			bad = maxf(bad, 2.0)
	return bad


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


