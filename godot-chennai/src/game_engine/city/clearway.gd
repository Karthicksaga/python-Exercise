class_name Clearway
extends RefCounted
## What must stay clear in the built city (G-700): the carriageways and the railway's corridor.
##
## A building, tree, lamp or prop that stands in a carriageway or on a running line is a fault of
## the data (a road width guessed too wide, a footprint drawn across a road, a station mapped as
## one roof over its tracks), and the data comes from several sources that are rebuilt. So the
## rule lives here, in the chunk build, after every source has been merged: it holds whichever
## world is on disk.
##
## Buildings: a footprint that reaches further than the tolerance into a clear strip is cut back
## to the strip's edge (`Geometry2D.clip_polygons`); pieces too small or too thin to be a building
## are left out. Nothing is cut under a deck or a viaduct that clears the roof, in a tunnel, or
## for a part that starts above the headroom. Point objects (trees, poles, props): `blocked`.
##
## Pure data, built once on a worker thread, read-only after: every chunk build shares it.

## A footprint may reach this far inside a carriageway's edge before it is cut (guessed widths
## and hand-drawn footprints disagree by a few decimetres everywhere), metres.
const ROAD_TOLERANCE := 0.5
## Where the cut is made: this far behind the carriageway's edge, metres.
const ROAD_SETBACK := 0.25
## A footway: a footprint may reach this near its edge from inside, and is cut this far outside it.
const FOOTWAY_TOLERANCE := 0.4
const FOOTWAY_SETBACK := 0.1
## A footprint closer than this to a running track's centre line is cut (a 3.66 m wide coach and
## its sway), and the cut is made at RAIL_CLEAR (the ballast shoulder and the mast line), metres.
const RAIL_HARD := 3.8
const RAIL_CLEAR := 5.0
## The viaduct's deck (and OHE mast clearance at 3.0 m): half its width, and how far below the
## rail top its underside is, metres.
const DECK_HALF := 3.0
const DECK_CLEAR := 3.5
const DECK_UNDER := 1.6
## Mapped OSM building uses that intentionally roof over a siding (station canopies/sheds).
const SIDING_SHED_USES: Array[StringName] = [&"shed", &"roof", &"transport", &"train_station"]
## A road's deck: its underside this far below the surface, metres.
const ROAD_DECK_UNDER := 1.2
## A surface lower than this above the ground is treated as on the ground, metres.
const RAISED := 2.5
## A building part that starts this high clears what runs under it, metres.
const HEADROOM := 4.5
## Pieces smaller than this, or thinner than this on average, are not kept, m² and metres.
const MIN_PIECE := 12.0
const MIN_THICK := 1.2
## Point objects: kept this far outside a carriageway's edge and a track's centre, metres.
const OBJECT_RAIL := 3.9
## Poles and trees keep this far outside a carriageway's edge, metres; plants this far from a track.
const OBJECT_ROAD := 0.2
const PLANT_RAIL := 3.9
## A footprint may share this much of a platform's deck before it is cut, m².
const PAD_TOLERANCE := 0.5
## A platform's deck is kept clear this far round its edges too (a wall flush with a platform's far edge
## read as a building on the platform from the cab, 30 Nov 2026), metres.
const PAD_MARGIN := 5.0
## The other placed things' grounds are kept clear this far round, metres.
const PLACED_MARGIN := 0.5
## A wall this close to a road's very end stands at the end, not beside the road, metres.
const END_SLACK := 0.05
## Roads this far round a chunk's square are gathered for its buildings, metres.
const CHUNK_REACH := 80.0

const ROAD := 0
const RAIL := 1
const VIADUCT := 2
const SIDING := 3
## Spots of the standing transport scenery (the stabled train's cars among them, G-686).
const SITE_PADS_PATH := "res://data/places/terminus_pads.json"
## Every other placed thing's ground (`tools/places/bake_site_pads.gd`, G-1977): the street's places, petrol
## bunks, standing transport and the stations' street stairs and offices.
const PLACED_PADS_PATH := "res://data/places/site_pads.json"
const STANDS_PATH := "res://src/game_engine/transport_scenery/transport_spots.json"
## Length cleared under one standing rail car, metres (an LHB coach is 24 m over buffers).
const STAND_LENGTH := 26.0
const FOOTWAY := 4
## Airfield pavements (G-2104): buildings, trees, poles and props keep this far outside a runway's,
## a taxiway's or an apron's edge, and a footprint may share this much of one before it is cut, m and m².
const AIR_MARGIN := 3.0
const AIR_TOLERANCE := 1.0


## A stretch to keep clear: a centre line segment, how near a footprint may come (`hard`) and
## where it is cut (`clear`), and the surface's height above the ground (0 on the ground).
class Strip:
	extends RefCounted
	var a: Vector2
	var b: Vector2
	var hard: float = 0.0
	var clear: float = 0.0
	var lift: float = 0.0
	var kind: int = ROAD
	## Round the join at `b` (the next segment of the same line starts there, or another way
	## meets it), and at `a` (a way's first point where another way meets it).
	var joint: bool = false
	var joint_a: bool = false
	var box: Rect2
	## Road or track id and name, for the audit's lists.
	var id: int = 0
	var name: String = ""
	## Under a standing rail car (`add_stands`): the cut opens the building right across, not a hole.
	var stand: bool = false


## What `clear_buildings` did.
class Report:
	extends RefCounted
	var checked: int = 0
	var trimmed: int = 0
	var dropped: int = 0
	var pieces: int = 0
	var road_cuts: int = 0
	var rail_cuts: int = 0
	var area_before: float = 0.0
	var area_after: float = 0.0


var chunk_size: float = 250.0
## Every track's train space (G-2401), for the mapped platforms; null without a rail network.
var envelope: RailEnvelope = null
var grid_origin: Vector2 = Vector2.ZERO
## Chunk cell -> the railway's strips whose box touches it.
var _rail: Dictionary[Vector2i, Array] = {}
## Chunk cell -> platform decks on the ground (world outlines).
var _pads: Dictionary[Vector2i, Array] = {}
## Chunk cell -> platform decks up on a viaduct (the station view draws them there).
var _high_pads: Dictionary[Vector2i, Array] = {}
## Chunk cell -> the other placed things' grounds (G-1977).
var _placed: Dictionary[Vector2i, Array] = {}
## Chunk cell -> elevated platform records `{"poly": PackedVector2Array, "lift": float}` for height-aware clipping.
var _high_pad_entries: Dictionary[Vector2i, Array] = {}
## Chunk cell -> airfield pavements `{"poly": PackedVector2Array, "box": Rect2, "kind": StringName}`
## (runways, taxiways, aprons and the stands before the gates, grown by AIR_MARGIN).
var _air: Dictionary[Vector2i, Array] = {}
## Ids of the mapped terminals and hangars: the airport layer draws them, so the chunks do not.
var _air_drop: Dictionary[int, bool] = {}
var air_polygons: int = 0
var rail_strips: int = 0
var error: String = ""


## The clear ways of a world: its railway from the rail file (none when there is no file).
static func load_default(origin: Vector2, size: float) -> Clearway:
	var airports := AirportRegistry.data()
	if not FileAccess.file_exists(RailNetwork.PATH):
		return create(null, origin, size, airports)
	var net := RailNetwork.load_file()
	if net.error != "":
		var failed := create(null, origin, size, airports)
		failed.error = net.error
		return failed
	return create(net, origin, size, airports)


static func create(network: RailNetwork, origin: Vector2, size: float, airports: AirportData = null) -> Clearway:
	var c := Clearway.new()
	c.grid_origin = origin
	c.chunk_size = size
	if airports != null:
		c.add_airports(airports)
	for pad in read_site_pads(SITE_PADS_PATH):
		c._add_pad(pad, false)
	for pad in read_site_pads(PLACED_PADS_PATH):
		c._add_pad(pad, false, 0.0, PLACED_MARGIN, c._placed)
	if network == null:
		return c
	c.envelope = RailEnvelope.build(network)
	for t in network.tracks:
		var running := t.kind == "main"
		c._add_line(t.points, PackedFloat32Array(), RAIL if running else SIDING, t.id, t.kind)
	for line in network.lines:
		if not line.elevated():
			# A line's own path (the trains follow it; it lies on a drawn track).
			c._add_line(line.path.points, PackedFloat32Array(), RAIL, 0, line.id)
			continue
		var run := PackedVector2Array()
		var hs := PackedFloat32Array()
		for i in line.path.points.size():
			if line.heights[i] >= RailLine.UNDERGROUND:
				run.append(line.path.points[i])
				hs.append(line.heights[i])
				continue
			c._add_line(run, hs, VIADUCT, 0, line.id)
			run = PackedVector2Array()
			hs = PackedFloat32Array()
		c._add_line(run, hs, VIADUCT, 0, line.id)
	for p in StationLayout.platforms(network, c.envelope):
		var half := RailRules.PLATFORM_LENGTH / 2.0
		var pad := PackedVector2Array()
		var steps := 8
		for k in steps + 1:
			pad.append(p.world(lerpf(-half, half, float(k) / steps), p.near))
		for k in steps + 1:
			pad.append(p.world(lerpf(half, -half, float(k) / steps), p.far))
		c._add_pad(pad, p.elevated(), p.base() + RailRules.PLATFORM_HEIGHT if p.elevated() else 0.0)
	c.add_stands(read_stands(STANDS_PATH))
	return c


## The airfields' pavements (G-2104): nothing of the city stands on a runway, a taxiway, an apron or
## a stand. Terminals and hangars are the airport layer's own buildings: the chunks leave the mapped
## ones out (`drops`).
func add_airports(data: AirportData) -> void:
	for a in data.airports:
		for fp in AirportData.footprints(a, AIR_MARGIN):
			var poly := fp["poly"] as PackedVector2Array
			if poly.size() < 3:
				continue
			var box := box_of(poly)
			var entry := {"poly": poly, "box": box, "kind": fp["kind"]}
			var c0 := cell_at(box.position)
			var c1 := cell_at(box.end)
			for cx in range(c0.x, c1.x + 1):
				for cz in range(c0.y, c1.y + 1):
					var cell := Vector2i(cx, cz)
					if not _air.has(cell):
						_air[cell] = []
					_air[cell].append(entry)
			air_polygons += 1
		for key: String in ["terminals", "hangars"]:
			for t: Dictionary in a[key]:
				var id := int(t.get("osm_id", 0))
				if id != 0:
					_air_drop[id] = true


## The pavement polygons (`{"poly", "box", "kind"}`) that touch `rect`.
func air_in(rect: Rect2) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _air.is_empty():
		return out
	var c0 := cell_at(rect.position)
	var c1 := cell_at(rect.end)
	for cx in range(c0.x, c1.x + 1):
		for cz in range(c0.y, c1.y + 1):
			for item: Variant in _air.get(Vector2i(cx, cz), []) as Array:
				var e := item as Dictionary
				if (e["box"] as Rect2).intersects(rect) and not out.has(e):
					out.append(e)
	return out


## Whether a mapped building is a terminal or a hangar that the airport layer draws instead.
func drops(building_id: int) -> bool:
	return _air_drop.has(building_id)


## Whether a point is on an airfield's pavement (with AIR_MARGIN).
func on_air(p: Vector2) -> bool:
	for e in air_in(Rect2(p, Vector2.ZERO).grow(0.1)):
		if Geometry2D.is_point_in_polygon(p, e["poly"] as PackedVector2Array):
			return true
	return false


## Registers a ground (or viaduct) pad in every chunk cell its box touches.
func _add_pad(deck: PackedVector2Array, high: bool, lift: float = 0.0, margin: float = PAD_MARGIN, list: Dictionary[Vector2i, Array] = _pads) -> void:
	var pad := deck
	# Either winding grows the same: rings are turned one way round first.
	if Geometry2D.is_polygon_clockwise(pad):
		pad = pad.duplicate()
		pad.reverse()
	var grown := Geometry2D.offset_polygon(pad, margin, Geometry2D.JOIN_MITER)
	if grown.size() == 1 and grown[0].size() >= 3:
		pad = grown[0]
	var box := Rect2(pad[0], Vector2.ZERO)
	for q in pad:
		box = box.expand(q)
	var c0 := cell_at(box.position)
	var c1 := cell_at(box.end)
	var high_entry := {"poly": pad, "lift": lift} if high else {}
	for cx in range(c0.x, c1.x + 1):
		for cz in range(c0.y, c1.y + 1):
			var cell := Vector2i(cx, cz)
			var into := _high_pads if high else list
			if not into.has(cell):
				into[cell] = []
			into[cell].append(pad)
			if high:
				if not _high_pad_entries.has(cell):
					_high_pad_entries[cell] = []
				_high_pad_entries[cell].append(high_entry)


## The big termini's grounds (`tools/places/bake_sites.gd` writes them): buildings on them are cut
## away like those on a platform. [[x, z, x, z, ...], ...] in world metres.
static func read_site_pads(path: String) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	if not FileAccess.file_exists(path):
		return out
	var doc: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if doc is Dictionary and (doc as Dictionary).get("dm") is Array:
		# Packed in decimetres (`pack_pads`): a rectangle as [x, z, side dx, dz, width to its left],
		# else the first corner and each next corner's step from the one before.
		for e: Variant in (doc as Dictionary)["dm"] as Array:
			var v := e as Array
			var pad := PackedVector2Array()
			var a := Vector2(float(v[0]), float(v[1])) / 10.0
			if v.size() == 5:
				var side := Vector2(float(v[2]), float(v[3])) / 10.0
				var left := Vector2(-side.y, side.x).normalized() * float(v[4]) / 10.0
				pad = PackedVector2Array([a, a + side, a + side + left, a + left])
			else:
				pad.append(a)
				for i in range(2, v.size() - 1, 2):
					a += Vector2(float(v[i]), float(v[i + 1])) / 10.0
					pad.append(a)
			if pad.size() >= 3:
				out.append(pad)
		return out
	if not doc is Array:
		return out
	for e: Variant in doc as Array:
		var flat := e as Array
		var pad := PackedVector2Array()
		for i in range(0, flat.size() - 1, 2):
			pad.append(Vector2(float(flat[i]), float(flat[i + 1])))
		if pad.size() >= 3:
			out.append(pad)
	return out


## `pads` written the packed way `read_site_pads` reads (`dm`, decimetres): the shipped file keeps to
## the data budget (`test_export_data`).
static func pack_pads(pads: Array[PackedVector2Array]) -> String:
	var rows := PackedStringArray()
	for pad in pads:
		var dm := PackedInt32Array()
		for p in pad:
			dm.append(roundi(p.x * 10.0))
			dm.append(roundi(p.y * 10.0))
		var row := PackedStringArray([str(dm[0]), str(dm[1])])
		var rect := false
		if pad.size() == 4:
			var a := Vector2(dm[0], dm[1])
			var side := Vector2(dm[2], dm[3]) - a
			if side.length() > 0.0:
				var n := Vector2(-side.y, side.x).normalized()
				var w := roundi((Vector2(dm[6], dm[7]) - a).dot(n))
				var c := a + side + n * w
				var d := a + n * w
				rect = c.distance_to(Vector2(dm[4], dm[5])) <= 1.5 and d.distance_to(Vector2(dm[6], dm[7])) <= 1.5
				if rect:
					row.append_array(PackedStringArray([str(int(side.x)), str(int(side.y)), str(w)]))
		if not rect:
			for i in range(2, dm.size(), 2):
				row.append(str(dm[i] - dm[i - 2]))
				row.append(str(dm[i + 1] - dm[i - 1]))
		rows.append("[%s]" % ",".join(row))
	return "{\"note\":\"Pads in decimetres: a rectangle [x, z, first side dx, dz, width to its left]; else the first corner then each next corner's step from the one before\",\"dm\":[" + ",".join(rows) + "]}\n"


## Where rail cars stand on a siding (the stabled scenery train, G-686): [centre, yaw degrees] pairs
## from the transport scenery's spots, rail models only. A siding is left alone (sheds stand over
## sidings on purpose), but where a train stands on one it is a running line (G-708).
static func read_stands(path: String) -> Array[Array]:
	var out: Array[Array] = []
	if not FileAccess.file_exists(path):
		return out
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary:
		return out
	var fixed: Variant = (data as Dictionary).get("fixed", [])
	if not fixed is Array:
		return out
	for e: Variant in fixed as Array:
		if not e is Dictionary:
			continue
		var d := e as Dictionary
		var model := str(d.get("model", ""))
		if not (model.begins_with("loco_") or model.begins_with("coach_") or model.begins_with("emu_")):
			continue
		out.append([Vector2(float(d.get("x", 0.0)), float(d.get("z", 0.0))), float(d.get("yaw_deg", 0.0))])
	return out


## Adds a running-line strip of STAND_LENGTH under each standing rail car ([centre, yaw degrees];
## models face -Z, yaw about +Y).
func add_stands(stands: Array[Array]) -> void:
	for st in stands:
		var at: Vector2 = st[0]
		var yaw := deg_to_rad(float(st[1]))
		var ahead := Vector2(-sin(yaw), -cos(yaw)) * (STAND_LENGTH / 2.0)
		_add_line(PackedVector2Array([at - ahead, at + ahead]), PackedFloat32Array(), RAIL, 0, "stand")
		for cell: Vector2i in _rail:
			for item: Variant in _rail[cell] as Array:
				var st_strip := item as Strip
				if st_strip.name == "stand":
					st_strip.stand = true


func cell_at(p: Vector2) -> Vector2i:
	return Vector2i(floori((p.x - grid_origin.x) / chunk_size), floori((p.y - grid_origin.y) / chunk_size))


func _add_line(points: PackedVector2Array, heights: PackedFloat32Array, kind: int, id: int, name: String) -> void:
	for i in points.size() - 1:
		var s := Strip.new()
		s.a = points[i]
		s.b = points[i + 1]
		if s.a.distance_squared_to(s.b) < 1e-6:
			continue
		s.kind = kind
		s.id = id
		s.name = name
		s.joint = i + 2 < points.size()
		if kind == VIADUCT:
			s.lift = minf(heights[i], heights[i + 1])
			# Where the viaduct comes down to the ground it is a ground track.
			var low := s.lift < RAISED
			s.hard = RAIL_HARD if low else DECK_HALF
			s.clear = RAIL_CLEAR if low else DECK_CLEAR
			if low:
				s.lift = 0.0
		else:
			s.hard = RAIL_HARD
			s.clear = RAIL_CLEAR
		s.box = Rect2(s.a.min(s.b), (s.a.max(s.b) - s.a.min(s.b))).grow(s.clear)
		var c0 := cell_at(s.box.position)
		var c1 := cell_at(s.box.end)
		for cx in range(c0.x, c1.x + 1):
			for cz in range(c0.y, c1.y + 1):
				var cell := Vector2i(cx, cz)
				if not _rail.has(cell):
					_rail[cell] = []
				_rail[cell].append(s)
		rail_strips += 1


## Every chunk cell with railway in it.
func rail_cells() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	out.assign(_rail.keys())
	return out


## The railway's strips whose box touches `rect` (sidings too: `kind`).
func rail_in(rect: Rect2) -> Array[Strip]:
	var out: Array[Strip] = []
	var seen: Dictionary[int, bool] = {}
	var c0 := cell_at(rect.position)
	var c1 := cell_at(rect.end)
	for cx in range(c0.x, c1.x + 1):
		for cz in range(c0.y, c1.y + 1):
			for item: Variant in _rail.get(Vector2i(cx, cz), []) as Array:
				var s := item as Strip
				var key := s.get_instance_id()
				if not seen.has(key) and s.box.intersects(rect):
					seen[key] = true
					out.append(s)
	return out


## The grounds that stay clear and touch `rect`: platform decks on the ground and the placed things.
func pads_in(rect: Rect2) -> Array[PackedVector2Array]:
	return _pads_of([_pads, _placed], rect)


func _pads_of(lists: Array[Dictionary], rect: Rect2) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	var c0 := cell_at(rect.position)
	var c1 := cell_at(rect.end)
	for cx in range(c0.x, c1.x + 1):
		for cz in range(c0.y, c1.y + 1):
			for list: Dictionary in lists:
				for item: Variant in list.get(Vector2i(cx, cz), []) as Array:
					var pad := item as PackedVector2Array
					if not out.has(pad):
						out.append(pad)
	return out


## Elevated platform decks that touch `rect`, as `[{"poly": PackedVector2Array, "lift": float}]`.
func high_pads_in(rect: Rect2) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var c0 := cell_at(rect.position)
	var c1 := cell_at(rect.end)
	for cx in range(c0.x, c1.x + 1):
		for cz in range(c0.y, c1.y + 1):
			for item: Variant in _high_pad_entries.get(Vector2i(cx, cz), []) as Array:
				var entry := item as Dictionary
				if not out.has(entry):
					out.append(entry)
	return out


## Every platform deck the station view draws that touches `rect`, on the ground or on a viaduct
## (G-703: a mapped platform that shares its ground is not drawn a second time).
func drawn_platforms_in(rect: Rect2) -> Array[PackedVector2Array]:
	var out := _pads_of([_pads], rect)
	var c0 := cell_at(rect.position)
	var c1 := cell_at(rect.end)
	for cx in range(c0.x, c1.x + 1):
		for cz in range(c0.y, c1.y + 1):
			for item: Variant in _high_pads.get(Vector2i(cx, cz), []) as Array:
				var pad := item as PackedVector2Array
				if not out.has(pad):
					out.append(pad)
	return out


## The carriageways of a layout that touch `rect` as strips: every drivable road that is not in
## a tunnel, a deck with its height.
static func road_strips(layout: CityLayout, rect: Rect2) -> Array[Strip]:
	var out: Array[Strip] = []
	for code in layout.segments_in(rect.grow(20.0)):
		var road := layout.roads[code >> 16]
		if road.tunnel:
			continue
		var i := code & 0xffff
		var s := Strip.new()
		s.a = road.points[i]
		s.b = road.points[i + 1]
		if s.a.distance_squared_to(s.b) < 1e-6:
			continue
		var half := road.width / 2.0
		if road.kind == &"footway":
			# A mapped footway is a way through (a station's passage, a market aisle, a path between
			# plots): people walk its line, so a footprint on it is opened to the footway's own
			# width (G-702). Nothing drives there: a narrower band than a carriageway's.
			s.kind = FOOTWAY
			s.hard = maxf(0.3, half - FOOTWAY_TOLERANCE)
			s.clear = half + FOOTWAY_SETBACK
		else:
			s.kind = ROAD
			# The tolerance never reaches into a car driving its kerb lane (12 Dec 2026: on a 3.5 m
			# street the lanes are 0.875 m out, so a footprint 0.1 m in stood in every car's way).
			s.hard = maxf(0.9, maxf(half - ROAD_TOLERANCE, minf(half, outer_lane(road) + CAR_HALF)))
			s.clear = half + ROAD_SETBACK
		s.box = Rect2(s.a.min(s.b), (s.a.max(s.b) - s.a.min(s.b))).grow(s.clear)
		if not s.box.intersects(rect):
			continue
		if road.is_raised():
			var h := minf(road.height_at(i, 0.0), road.height_at(i, 1.0))
			s.lift = h if h >= RAISED else 0.0
		# Round where the way carries on: its own next piece, or (at its ends) another way that
		# meets it there, so the corner of a junction is clear as far as the carriageway is wide.
		s.joint = i + 2 < road.points.size() or _meets_another(layout, road, s.b)
		s.joint_a = i == 0 and _meets_another(layout, road, s.a)
		s.id = road.id
		s.name = road.name if road.name != "" else String(road.kind)
		out.append(s)
	return out


## Half a car's width and a little room: what the kerb lane's middle line must have clear beside it.
const CAR_HALF := 0.85


## How far out the kerb lane's middle line runs (`AgentPresets.lane`: traffic keeps to the middle of
## its lane, on a narrow two-way street a quarter of the way across), metres from the centre line.
static func outer_lane(road: Road) -> float:
	var n := CityLayout.lane_count(road)
	var half := road.width / 2.0
	if road.oneway:
		return half - minf(3.5, road.width / n) / 2.0
	var each := maxi(1, n / 2)
	if each == 1:
		return minf(road.width / 4.0, 2.6)
	return half - minf(3.5, half / each) / 2.0


## Whether another way of the layout (not a footway unless `road` is one) has a point at `p`.
static func _meets_another(layout: CityLayout, road: Road, p: Vector2) -> bool:
	for code in layout.segments_in(Rect2(p, Vector2.ZERO).grow(0.5)):
		var other := layout.roads[code >> 16]
		if other == road or other.tunnel or (other.kind == &"footway" and road.kind != &"footway"):
			continue
		var i := code & 0xffff
		if other.points[i].distance_squared_to(p) < 0.09 or other.points[i + 1].distance_squared_to(p) < 0.09:
			return true
	return false


## The strips of one kind (`ROAD`, `FOOTWAY`, `RAIL`, …).
static func of_kind(strips: Array[Strip], kind: int) -> Array[Strip]:
	var out: Array[Strip] = []
	for s in strips:
		if s.kind == kind:
			out.append(s)
	return out


## Distance from a segment to a polygon's outline or inside (0 when they touch or the segment
## starts inside it).
static func segment_polygon_distance(a: Vector2, b: Vector2, poly: PackedVector2Array) -> float:
	if Geometry2D.is_point_in_polygon(a, poly) or Geometry2D.is_point_in_polygon(b, poly):
		return 0.0
	var best := INF
	var j := poly.size() - 1
	for i in poly.size():
		var c := Geometry2D.get_closest_points_between_segments(a, b, poly[j], poly[i])
		best = minf(best, c[0].distance_squared_to(c[1]))
		j = i
	return sqrt(best)


## Area two outlines share, m².
static func overlap_area(a: PackedVector2Array, b: PackedVector2Array) -> float:
	var sum := 0.0
	for piece in Geometry2D.intersect_polygons(a, b):
		sum += absf(signed_area(piece))
	return sum


static func box_of(poly: PackedVector2Array) -> Rect2:
	var box := Rect2(poly[0], Vector2.ZERO)
	for p in poly:
		box = box.expand(p)
	return box


## Whether a strip's surface is something this building must make room for: on the ground unless
## the building starts above the headroom; a deck or viaduct only when the roof reaches its underside.
static func concerns(s: Strip, b: Building) -> bool:
	if s.kind == SIDING:
		if b.fusion_source == &"osm" and SIDING_SHED_USES.has(b.use):
			return false
		return b.min_height < HEADROOM
	if s.lift <= 0.0:
		return b.min_height < HEADROOM
	var under := s.lift - (DECK_UNDER if s.kind == VIADUCT else ROAD_DECK_UNDER)
	return b.height > under - 0.3 and b.min_height < s.lift + HEADROOM


## Distance from a strip's centre line to the part of a footprint that lies beside it: the ends
## are square (a road that ends at a wall is not blocked by it), a join is round. 0 when the
## centre line runs into the footprint.
static func strip_distance(s: Strip, outline: PackedVector2Array, holes: Array[PackedVector2Array] = []) -> float:
	var ab := s.b - s.a
	var length := ab.length()
	var dir := ab / length
	# Just inside each end (an end that only touches a wall is not inside it); a courtyard is open.
	var inset := minf(0.5, length / 2.0)
	if _in_solid(s.a + dir * inset, outline, holes) or _in_solid(s.b - dir * inset, outline, holes):
		return 0.0
	var best := _ring_distance(s, outline, length, dir)
	for h in holes:
		if h.size() >= 3:
			best = minf(best, _ring_distance(s, h, length, dir))
	return sqrt(best)


static func _in_solid(p: Vector2, outline: PackedVector2Array, holes: Array[PackedVector2Array]) -> bool:
	if not Geometry2D.is_point_in_polygon(p, outline):
		return false
	for h in holes:
		if h.size() >= 3 and Geometry2D.is_point_in_polygon(p, h):
			return false
	return true


## Squared distance from a strip's centre line to the part of a ring beside it.
static func _ring_distance(s: Strip, poly: PackedVector2Array, length: float, dir: Vector2) -> float:
	var best := INF
	var j := poly.size() - 1
	for i in poly.size():
		var p := poly[j]
		var q := poly[i]
		j = i
		if s.joint:
			best = minf(best, Geometry2D.get_closest_point_to_segment(s.b, p, q).distance_squared_to(s.b))
		if s.joint_a:
			best = minf(best, Geometry2D.get_closest_point_to_segment(s.a, p, q).distance_squared_to(s.a))
		var tp := (p - s.a).dot(dir)
		var tq := (q - s.a).dot(dir)
		# Beyond either end (a wall the road ends at, to within the clipper's rounding).
		if (tp <= END_SLACK and tq <= END_SLACK) or (tp >= length - END_SLACK and tq >= length - END_SLACK):
			continue
		var u0 := 0.0
		var u1 := 1.0
		if absf(tq - tp) > 1e-9:
			var ua := (0.0 - tp) / (tq - tp)
			var ub := (length - tp) / (tq - tp)
			u0 = clampf(minf(ua, ub), 0.0, 1.0)
			u1 = clampf(maxf(ua, ub), 0.0, 1.0)
		var c := Geometry2D.get_closest_points_between_segments(s.a, s.b, p.lerp(q, u0), p.lerp(q, u1))
		best = minf(best, c[0].distance_squared_to(c[1]))
	return best


## How far a footprint reaches past a strip's `hard` line, metres (0 or less: it does not).
static func intrusion(s: Strip, outline: PackedVector2Array, box: Rect2, holes: Array[PackedVector2Array] = []) -> float:
	if not s.box.intersects(box):
		return -INF
	return s.hard - strip_distance(s, outline, holes)


## The worst intrusion of a building into the given strips: [metres, the strip] ([<= 0, null] when clear).
static func worst(b: Building, strips: Array[Strip]) -> Array:
	var best := 0.0
	var which: Strip = null
	if b.outline.size() < 3:
		return [best, which]
	var box := box_of(b.outline)
	for s in strips:
		if not concerns(s, b):
			continue
		var d := intrusion(s, b.outline, box, b.holes)
		if d > best:
			best = d
			which = s
	return [best, which]


static func _quad(s: Strip) -> PackedVector2Array:
	var d := (s.b - s.a).normalized()
	var n := Vector2(d.y, -d.x) * s.clear
	return PackedVector2Array([s.a + n, s.b + n, s.b - n, s.a - n])


## A strip's length (plus its clearance at both ends) across the whole of `box`: cut out of a
## building, it leaves nothing of it beside or over the strip.
static func _band(s: Strip, box: Rect2) -> PackedVector2Array:
	var d := (s.b - s.a).normalized()
	var n := Vector2(d.y, -d.x) * (box.size.length() + s.clear)
	var a := s.a - d * s.clear
	var b := s.b + d * s.clear
	return PackedVector2Array([a + n, b + n, b - n, a - n])


static func _disc(c: Vector2, r: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for k in 12:
		var a := TAU * k / 12.0
		# Circumscribed, so the join is covered out to `r` between the corners too.
		out.append(c + Vector2(cos(a), sin(a)) * (r / cos(PI / 12.0)))
	return out


static func signed_area(poly: PackedVector2Array) -> float:
	var sum := 0.0
	var j := poly.size() - 1
	for i in poly.size():
		sum += poly[j].x * poly[i].y - poly[i].x * poly[j].y
		j = i
	return sum / 2.0


static func _perimeter(poly: PackedVector2Array) -> float:
	var sum := 0.0
	var j := poly.size() - 1
	for i in poly.size():
		sum += poly[j].distance_to(poly[i])
		j = i
	return sum


## The pieces with `cutter` taken out. A cutter that lies wholly inside a piece leaves a hole: the
## clipper gives it as a clockwise ring, and it joins `yards` (the open courtyards) instead of the
## pieces, so the next cut that touches it opens it (`_with_yards`).
static func _cut(polys: Array[PackedVector2Array], cutter: PackedVector2Array, yards: Array[PackedVector2Array]) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	var cbox := box_of(cutter)
	for p in polys:
		if p.size() < 3 or not box_of(p).intersects(cbox):
			out.append(p)
			continue
		for piece in Geometry2D.clip_polygons(p, cutter):
			if piece.size() < 3:
				continue
			if Geometry2D.is_polygon_clockwise(piece):
				yards.append(piece)
			else:
				out.append(piece)
	return out


## A cutter joined with every courtyard it touches (they leave `yards`): cutting the outline with
## the joined shape opens the courtyard to the road instead of laying one hole over another.
static func _with_yards(cutter: PackedVector2Array, yards: Array[PackedVector2Array]) -> PackedVector2Array:
	var out := cutter
	var i := 0
	while i < yards.size():
		var yard := yards[i]
		if yard.size() >= 3 and box_of(yard).intersects(box_of(out)) and not Geometry2D.intersect_polygons(yard, out).is_empty():
			# Same winding for both (a courtyard ring winds against its outline).
			var ring_in := yard.duplicate()
			if signf(signed_area(ring_in)) != signf(signed_area(out)):
				ring_in.reverse()
			var joined := Geometry2D.merge_polygons(out, ring_in)
			var biggest := out
			var area := 0.0
			for ring in joined:
				if absf(signed_area(ring)) > area:
					area = absf(signed_area(ring))
					biggest = ring
			out = biggest
			yards.remove_at(i)
		else:
			i += 1
	return out


## A band 4 m wide from the middle of `pad`, inside `outline`, out through its nearest wall.
static func _way_in(pad: PackedVector2Array, outline: PackedVector2Array) -> PackedVector2Array:
	var c := box_of(pad).get_center()
	var out := c + Vector2(1.0, 0.0)
	var best := INF
	for i in outline.size():
		var q := Geometry2D.get_closest_point_to_segment(c, outline[i], outline[(i + 1) % outline.size()])
		var d := q.distance_to(c)
		if d < best and d > 0.1:
			best = d
			out = q
	var u := (out - c).normalized()
	var n := Vector2(-u.y, u.x) * 2.0
	var e := out + u * 1.0
	return PackedVector2Array([c - n, e - n, e + n, c + n])


## The buildings of a chunk with the carriageways and the railway cut out of them. `strips` are the
## road strips of the chunk's layout (`road_strips`); the railway's are added here.
## `platforms`: the chunk's mapped railway platforms (`mapped_platforms`), kept clear like the decks.
func clear_buildings(buildings: Array[Building], strips: Array[Strip], report: Report = null, platforms: Array[PackedVector2Array] = []) -> Array[Building]:
	var kept: Array[Building] = []
	for b in buildings:
		if report != null:
			report.checked += 1
		if b.outline.size() < 3:
			kept.append(b)
			continue
		if _air_drop.has(b.id):
			if report != null:
				report.dropped += 1
			continue
		if b.fusion_source != &"osm" and between_tracks(centroid(b.outline)):
			# Another dataset's footprint on the island between two running lines is a platform's
			# shelter or a yard's hut traced from the air, drawn as a closed block of flats on the
			# platform (the owner, 18 Dec 2026: buildings in the middle of the railway platform).
			if report != null:
				report.dropped += 1
			continue
		var box := box_of(b.outline)
		var cutters: Array[Strip] = []
		var must := false
		var by_rail := false
		for s in strips:
			if not s.box.intersects(box) or not concerns(s, b):
				continue
			var d := intrusion(s, b.outline, box, b.holes)
			if d > -(s.clear - s.hard):
				cutters.append(s)
			if d > 0.0:
				must = true
		for s in rail_in(box):
			if not concerns(s, b):
				continue
			var d := intrusion(s, b.outline, box, b.holes)
			if d > -(s.clear - s.hard):
				cutters.append(s)
			if d > 0.0:
				must = true
				by_rail = true
		var pads: Array[PackedVector2Array] = []
		if b.min_height < HEADROOM:
			for pad in pads_in(box):
				if overlap_area(b.outline, pad) > PAD_TOLERANCE:
					pads.append(pad)
					must = true
					by_rail = true
			# A mapped platform the station view does not draw over (the owner, 18 Dec 2026: a block
			# of flats standing on Egmore's platforms beyond the shed).
			for pad in platforms:
				if box.intersects(box_of(pad)) and overlap_area(b.outline, pad) > PAD_TOLERANCE:
					pads.append(pad)
					must = true
					by_rail = true
		for entry: Dictionary in high_pads_in(box):
			var lift := float(entry["lift"])
			if b.height > lift - DECK_UNDER - 0.3 and b.min_height < lift + HEADROOM:
				var pad := entry["poly"] as PackedVector2Array
				if overlap_area(b.outline, pad) > PAD_TOLERANCE:
					pads.append(pad)
					must = true
					by_rail = true
		for fp in air_in(box):
			var apron := fp["poly"] as PackedVector2Array
			if overlap_area(b.outline, apron) > AIR_TOLERANCE:
				pads.append(apron)
				must = true
				by_rail = true
		if not must:
			kept.append(b)
			continue
		var sign := signf(signed_area(b.outline))
		var area := absf(signed_area(b.outline))
		var polys: Array[PackedVector2Array] = [b.outline]
		# Courtyards still open: one a cut runs into becomes part of the cut.
		var yards: Array[PackedVector2Array] = b.holes.duplicate()
		for s in cutters:
			# Under a standing car the building is opened right across (a shed over a siding, D1: a
			# hole of the car's size left the scenery train in a roofless pit inside the building).
			var cutter := _band(s, box) if s.stand else _quad(s)
			polys = _cut(polys, _with_yards(cutter, yards), yards)
			if s.joint:
				polys = _cut(polys, _with_yards(_disc(s.b, s.clear), yards), yards)
			if s.joint_a:
				polys = _cut(polys, _with_yards(_disc(s.a, s.clear), yards), yards)
		for pad in pads:
			polys = _cut(polys, _with_yards(pad, yards), yards)
		# A stair foot or an office wholly inside a hall: the hall is opened to it from outside (G-1977;
		# the cut alone leaves a yard nobody can walk into).
		for pad in _pads_of([_placed], box) if b.min_height < HEADROOM else ([] as Array[PackedVector2Array]):
			if overlap_area(b.outline, pad) > absf(signed_area(pad)) - 0.5:
				polys = _cut(polys, _with_yards(_way_in(pad, b.outline), yards), yards)
		var made := 0
		var left := 0.0
		for o in polys:
			if o.size() < 3:
				continue
			var a := absf(signed_area(o))
			if a < MIN_PIECE or 2.0 * a / maxf(_perimeter(o), 1e-3) < MIN_THICK:
				continue
			# What a cut leaves of another dataset's footprint between two lines: a shelter's piece.
			if b.fusion_source != &"osm" and between_tracks(centroid(o)):
				continue
			# Always a copy: buildings added by fusion are the tile's cached objects, shared by every
			# build of the chunk and read by other threads; cutting one in place raced with them
			# (heap corruption, G-706) and cut the cache itself.
			var piece := _copy(b)
			var ring := o.duplicate()
			if signf(signed_area(ring)) != sign:
				ring.reverse()
			piece.outline = ring
			# Courtyards (the mapped ones still closed, and the roads cut out inside the piece).
			var inner: Array[PackedVector2Array] = []
			for h in yards:
				if h.size() >= 3 and Geometry2D.is_point_in_polygon(h[0], o):
					var hr := h.duplicate()
					if signf(signed_area(hr)) == sign:
						hr.reverse()
					inner.append(hr)
					a -= absf(signed_area(hr))
			piece.holes = inner
			kept.append(piece)
			made += 1
			left += a
		if report != null:
			if made == 0:
				report.dropped += 1
			else:
				report.trimmed += 1
				report.pieces += made
			if by_rail:
				report.rail_cuts += 1
			else:
				report.road_cuts += 1
			report.area_before += area
			report.area_after += left
	return kept


## Road strips covering `square` and any building footprint extending beyond `CHUNK_REACH`.
static func road_strips_for(buildings: Array[Building], layout: CityLayout, square: Rect2) -> Array[Strip]:
	var reach := square.grow(CHUNK_REACH)
	var strips := road_strips(layout, reach)
	for b in buildings:
		if b.outline.size() >= 3:
			var box := box_of(b.outline)
			if not reach.encloses(box):
				strips.append_array(road_strips(layout, box))
	return strips


## True when a polygon footprint stays clear of carriageways, railway tracks and platform decks.
func is_clear(outline: PackedVector2Array, strips: Array[Strip], height: float = 7.0, min_height: float = 0.0, fusion_source: StringName = &"osm", use: StringName = &"unknown") -> bool:
	if outline.size() < 3:
		return true
	var probe := Building.new()
	probe.outline = outline
	probe.height = height
	probe.min_height = min_height
	probe.fusion_source = fusion_source
	probe.use = use
	if float(worst(probe, strips)[0]) > 0.0:
		return false
	var box := box_of(outline)
	if float(worst(probe, rail_in(box))[0]) > 0.0:
		return false
	if min_height < HEADROOM:
		for pad in pads_in(box):
			if overlap_area(outline, pad) > PAD_TOLERANCE:
				return false
	for entry: Dictionary in high_pads_in(box):
		var lift := float(entry["lift"])
		if height > lift - DECK_UNDER - 0.3 and min_height < lift + HEADROOM:
			var pad := entry["poly"] as PackedVector2Array
			if overlap_area(outline, pad) > PAD_TOLERANCE:
				return false
	for fp in air_in(box):
		if overlap_area(outline, fp["poly"] as PackedVector2Array) > AIR_TOLERANCE:
			return false
	return true


## The buildings of one chunk (`square`, world metres) cleared of the layout's carriageways and of
## the railway: what the chunk build calls.
func clear_chunk(buildings: Array[Building], layout: CityLayout, square: Rect2, report: Report = null, detail: DetailTile = null) -> Array[Building]:
	if buildings.is_empty():
		return buildings
	var reach := square
	for b in buildings:
		if b.outline.size() >= 3:
			reach = reach.merge(box_of(b.outline))
	return clear_buildings(buildings, road_strips_for(buildings, layout, square), report, mapped_platforms(detail, reach))


## How far each way a running line is looked for by `between_tracks`, metres: an island platform
## between two lines is 8 to 12 m wide, so its middle is under 12 m from each track.
const ISLAND_REACH := 12.0


## Whether `p` stands between two running lines on the ground, one each side within ISLAND_REACH
## (an island platform, the space between a station's tracks).
func between_tracks(p: Vector2) -> bool:
	var left := false
	var right := false
	# The map draws neighbouring tracks in either direction: sides are taken along the first track found
	# (at Egmore two tracks drawn opposite ways put a block between them on the "same" side of both).
	var ref := Vector2.ZERO
	for s in rail_in(Rect2(p, Vector2.ZERO).grow(ISLAND_REACH)):
		if s.kind != RAIL or s.lift > 0.0:
			continue
		var ab := s.b - s.a
		var l2 := ab.length_squared()
		if l2 < 1e-6:
			continue
		var t := (p - s.a).dot(ab) / l2
		if t < 0.0 or t > 1.0:
			continue
		var side := ab.cross(p - s.a) / sqrt(l2)
		if ref == Vector2.ZERO:
			ref = ab
		elif ab.dot(ref) < 0.0:
			side = -side
		if absf(side) > ISLAND_REACH:
			continue
		if side > 0.0:
			left = true
		else:
			right = true
		if left and right:
			return true
	return false


## The middle of a footprint (the mean of its corners).
static func centroid(poly: PackedVector2Array) -> Vector2:
	var c := Vector2.ZERO
	for q in poly:
		c += q
	return c / maxf(1.0, float(poly.size()))


## The mapped railway platforms of a detail tile that reach `rect`, as world outlines (a platform
## mapped as a line is DetailMeshes.PLATFORM_HALF either side of it, as drawn). Bus platforms are
## left to the street. Worker-thread safe (the tile is read only).
static func mapped_platforms(detail: DetailTile, rect: Rect2) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	if detail == null:
		return out
	for li in detail.lines:
		if li.kind != &"platform":
			continue
		for i in li.points.size() - 1:
			var ab := li.points[i + 1] - li.points[i]
			if ab.length_squared() < 1e-6:
				continue
			var u := ab.normalized()
			var n := Vector2(-u.y, u.x) * DetailMeshes.PLATFORM_HALF
			var quad := PackedVector2Array([li.points[i] + n, li.points[i + 1] + n, li.points[i + 1] - n, li.points[i] - n])
			if rect.intersects(box_of(quad)):
				out.append(quad)
	for z in detail.zones:
		if z.kind == &"platform" and z.outline.size() >= 3 and rect.intersects(box_of(z.outline)):
			out.append(z.outline)
	return out


static func _copy(b: Building) -> Building:
	var n := Building.new()
	for p in b.get_property_list():
		if int(p["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			n.set(str(p["name"]), b.get(str(p["name"])))
	return n


## What `clear_street` left out.
class StreetReport:
	extends RefCounted
	var poles: int = 0
	var shelters: int = 0
	var props: int = 0
	var posts: int = 0
	var trees: int = 0


## The last check on a chunk's street objects, whoever placed them (G-701): lamp and wire poles,
## masts, bus shelters, street props, chevron posts, kilometre stones and avenue trees that stand
## in a carriageway (any road's: crossing roads and junctions too) or in the railway's corridor are
## left out. A median's masts are checked against the other roads only.
func clear_street(layout: CityLayout, furniture: StreetFurniture.Result, props: Array[StreetProps.Prop], roads: RoadDetail.Plan, report: StreetReport = null) -> Array[StreetProps.Prop]:
	var r := report if report != null else StreetReport.new()
	var poles: Array[StreetFurniture.Pole] = []
	for pole in furniture.poles:
		if layout.on_carriageway(pole.position, OBJECT_ROAD) or on_rail(pole.position) or on_deck(pole.position):
			r.poles += 1
		else:
			poles.append(pole)
	furniture.poles = poles
	var shelters: Array[StreetFurniture.Shelter] = []
	for s in furniture.shelters:
		var bad := on_rail(s.position) or on_deck(s.position)
		for c in StreetFurniture.shelter_corners(s):
			bad = bad or layout.on_carriageway(c, 0.0) or on_rail(c) or on_deck(c)
		if bad:
			r.shelters += 1
		else:
			shelters.append(s)
	furniture.shelters = shelters
	var kept: Array[StreetProps.Prop] = []
	for p in props:
		var bad := on_rail(p.position) or on_deck(p.position)
		for c in StreetProps.corners(p):
			bad = bad or layout.on_carriageway(c, 0.0) or on_rail(c) or on_deck(c)
		if bad:
			r.props += 1
		else:
			kept.append(p)
	if roads != null:
		var road_poles: Array[StreetFurniture.Pole] = []
		for pole in roads.poles:
			var own := pole.road_id if pole.kind == &"mast" or pole.kind == &"twin" else -1
			if layout.on_carriageway(pole.position, OBJECT_ROAD, own) or on_rail(pole.position) or on_deck(pole.position):
				r.poles += 1
			else:
				road_poles.append(pole)
		roads.poles = road_poles
		roads.chevrons = _clear_posts(layout, roads.chevrons, r)
		roads.stones = _clear_posts(layout, roads.stones, r)
		var trees: Array[WorldTree] = []
		for t in roads.trees:
			if layout.on_carriageway(t.position, OBJECT_ROAD) or on_rail(t.position, PLANT_RAIL) or on_deck(t.position):
				r.trees += 1
			else:
				trees.append(t)
		roads.trees = trees
	return kept


func _clear_posts(layout: CityLayout, posts: Array[RoadDetail.Post], r: StreetReport) -> Array[RoadDetail.Post]:
	var out: Array[RoadDetail.Post] = []
	for post in posts:
		if layout.on_carriageway(post.position, 0.0) or on_rail(post.position) or on_deck(post.position):
			r.posts += 1
		else:
			out.append(post)
	return out


## Plants that stand in the railway's corridor are left out (the railway's own index arrives after
## the first chunks are built, G-383; the corridor is known from the start).
func clear_plants(spots: Array[TreeSpot]) -> Array[TreeSpot]:
	var out: Array[TreeSpot] = []
	for s in spots:
		if not on_rail(s.position, PLANT_RAIL) and not on_deck(s.position):
			out.append(s)
	return out


## Whether a point is on a platform deck (with its margin, `PAD_MARGIN`): no pole, tree, post or prop
## stands there that the station's own kit did not put there.
func on_deck(p: Vector2) -> bool:
	for pad in pads_in(Rect2(p, Vector2.ZERO).grow(0.1)):
		if Geometry2D.is_point_in_polygon(p, pad):
			return true
	return on_air(p)


## Within `reach` of the centre line of a drawn track (sidings too; the viaduct counts where it
## is near the ground, and its deck's width where it is up when `under_viaduct`).
func on_rail(p: Vector2, reach: float = OBJECT_RAIL, tall: float = 0.0) -> bool:
	for item: Variant in _rail.get(cell_at(p), []) as Array:
		var s := item as Strip
		if not s.box.grow(reach).has_point(p):
			continue
		if s.lift > 0.0 and tall < s.lift - DECK_UNDER:
			continue
		if Geometry2D.get_closest_point_to_segment(p, s.a, s.b).distance_squared_to(p) < reach * reach:
			return true
	return false


## True when `p` lies within `reach` of any ground railway track (main or siding).
func on_ground_rail(p: Vector2, reach: float = OBJECT_RAIL) -> bool:
	var box := Rect2(p, Vector2.ZERO).grow(reach)
	for s in rail_in(box):
		if s.lift > 0.0:
			continue
		if Geometry2D.get_closest_point_to_segment(p, s.a, s.b).distance_squared_to(p) < reach * reach:
			return true
	return false


## True when segment `a..b` comes within `reach` of any ground railway track (main or siding).
func segment_on_ground_rail(a: Vector2, b: Vector2, reach: float = OBJECT_RAIL) -> bool:
	var box := Rect2(a.min(b), a.max(b) - a.min(b)).grow(reach)
	var r2 := reach * reach
	for s in rail_in(box):
		if s.lift > 0.0:
			continue
		var closest := Geometry2D.get_closest_points_between_segments(a, b, s.a, s.b)
		if closest[0].distance_squared_to(closest[1]) < r2:
			return true
	return false
