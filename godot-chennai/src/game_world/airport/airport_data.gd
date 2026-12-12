class_name AirportData
extends RefCounted
## The airfields of the world (airport work, part B; decisions G-2101...): runways, taxiways, aprons,
## gates, holding points, terminals, the tower and windsocks, read from `data/airport/airports.json`
## (`tools/geo/export_airports.py` writes it from the map's `aeroways`).
##
## Plain data, no nodes: safe on worker threads and in fast unit tests. Positions are world metres
## (+X east, -Z north: `Vector2(x, z)`), headings degrees clockwise from north (0 = -Z, 90 = +X).
##
## Every airport is a Dictionary:
##   id, name, osm_name, elevation_m, bounds: Rect2,
##   runways: [{ref, width, length, surface, ends: [{ident, threshold, heading_deg, displaced_m, stopway_m}, ...2],
##               center_a, center_b, dir (unit, a to b), center}],
##   taxiways: [{name, width, points: Array[Vector2]}], aprons: [{outline: Array[Vector2]}],
##   gates: [{ref, pos, heading_deg}], holding_points: [{pos, runway_ident, runway_ref}],
##   terminals / hangars / helipads: [{name, outline: Array[Vector2]}],
##   tower: {pos, invented}, windsocks: Array[Vector2].
## Runway ends are listed as the ref names them ("07/25": the 07 end first); `ends[0].threshold` is
## `center_a`, `ends[1].threshold` is `center_b`; an aircraft landing on end k flies `heading_deg` of
## that end and touches down at its threshold.

const PATH := "res://data/airport/airports.json"
## Taxiway points closer than this are one node of the taxi graph, metres.
const SNAP := 3.0
## A taxiway's end this near another taxiway's line joins it there (a T junction), metres.
const JUNCTION := 8.0
## A taxiway point within half a runway's width plus this of its centre line joins the runway, metres.
const RUNWAY_REACH := 10.0
## Runway nodes along one runway closer than this are one node, metres.
const RUNWAY_MERGE := 10.0
const _BUCKET := 64.0

var airports: Array[Dictionary] = []
var error: String = ""

var _graphs: Dictionary = {}
var _astars: Dictionary = {}
var _mutex := Mutex.new()


static func load_default() -> AirportData:
	return from_file(PATH)


static func from_file(path: String) -> AirportData:
	var data := AirportData.new()
	if not FileAccess.file_exists(path):
		data.error = "%s is missing" % path
		return data
	var doc: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not doc is Dictionary:
		data.error = "%s is not a JSON object" % path
		return data
	data.parse(doc as Dictionary)
	return data


func parse(doc: Dictionary) -> void:
	airports.clear()
	_graphs.clear()
	_astars.clear()
	var list: Array = doc.get("airports", []) as Array
	for item: Variant in list:
		airports.append(_airport(item as Dictionary))


static func _v(a: Variant) -> Vector2:
	var arr := a as Array
	return Vector2(float(arr[0]), float(arr[1]))


static func _vs(a: Variant) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for p: Variant in a as Array:
		out.append(_v(p))
	return out


static func _airport(src: Dictionary) -> Dictionary:
	var a: Dictionary = {}
	a["id"] = str(src.get("id", ""))
	a["name"] = str(src.get("name", ""))
	a["osm_name"] = str(src.get("osm_name", ""))
	a["elevation_m"] = float(src.get("elevation_m", 0.0))
	var b: Array = src.get("bounds", [0, 0, 0, 0]) as Array
	a["bounds"] = Rect2(Vector2(float(b[0]), float(b[1])), Vector2(float(b[2]) - float(b[0]), float(b[3]) - float(b[1])))
	var runways: Array[Dictionary] = []
	for rv: Variant in src.get("runways", []) as Array:
		var rs := rv as Dictionary
		var r: Dictionary = {}
		r["ref"] = str(rs.get("ref", ""))
		r["width"] = float(rs.get("width", 30.0))
		r["length"] = float(rs.get("length", 0.0))
		r["surface"] = str(rs.get("surface", "asphalt"))
		var ca := _v(rs["center_a"])
		var cb := _v(rs["center_b"])
		r["center_a"] = ca
		r["center_b"] = cb
		r["center"] = (ca + cb) / 2.0
		r["dir"] = (cb - ca).normalized()
		var ends: Array[Dictionary] = []
		for ev: Variant in rs.get("ends", []) as Array:
			var es := ev as Dictionary
			ends.append({
				"ident": str(es.get("ident", "")),
				"threshold": _v(es["threshold"]),
				"heading_deg": float(es.get("heading_deg", 0.0)),
				"displaced_m": float(es.get("displaced_m", 0.0)),
				"stopway_m": float(es.get("stopway_m", 0.0)),
			})
		r["ends"] = ends
		runways.append(r)
	a["runways"] = runways
	var taxiways: Array[Dictionary] = []
	for tv: Variant in src.get("taxiways", []) as Array:
		var ts := tv as Dictionary
		taxiways.append({"name": str(ts.get("name", "")), "width": float(ts.get("width", 23.0)), "points": _vs(ts["points"])})
	a["taxiways"] = taxiways
	a["aprons"] = _outlines(src.get("aprons", []))
	a["terminals"] = _outlines(src.get("terminals", []))
	a["hangars"] = _outlines(src.get("hangars", []))
	a["helipads"] = _outlines(src.get("helipads", []))
	var gates: Array[Dictionary] = []
	for gv: Variant in src.get("gates", []) as Array:
		var gs := gv as Dictionary
		gates.append({"ref": str(gs.get("ref", "")), "pos": _v(gs["pos"]), "heading_deg": float(gs.get("heading_deg", 0.0))})
	a["gates"] = gates
	var holds: Array[Dictionary] = []
	for hv: Variant in src.get("holding_points", []) as Array:
		var hs := hv as Dictionary
		holds.append({"pos": _v(hs["pos"]), "runway_ident": str(hs.get("runway_ident", "")), "runway_ref": str(hs.get("runway_ref", ""))})
	a["holding_points"] = holds
	var tower: Dictionary = src.get("tower", {}) as Dictionary
	a["tower"] = {"pos": _v(tower.get("pos", [0, 0])), "invented": bool(tower.get("invented", true))}
	a["windsocks"] = _vs(src.get("windsocks", []))
	return a


static func _outlines(list: Variant) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for item: Variant in list as Array:
		var d := item as Dictionary
		out.append({"name": str(d.get("name", "")), "osm_id": int(d.get("osm_id", 0)), "outline": _vs(d["outline"])})
	return out


# --- lookups -------------------------------------------------------------------------------

## The airport with this id ("MAA"), or {}.
func airport(id: String) -> Dictionary:
	for a in airports:
		if a["id"] == id:
			return a
	return {}


## Distance from `p` to an airport's bounds (0 inside), metres.
static func distance_to(a: Dictionary, p: Vector2) -> float:
	var r := a["bounds"] as Rect2
	var dx := maxf(maxf(r.position.x - p.x, 0.0), p.x - r.end.x)
	var dz := maxf(maxf(r.position.y - p.y, 0.0), p.y - r.end.y)
	return Vector2(dx, dz).length()


## The airport nearest to `p` within `max_distance` of its bounds, or {}.
func nearest_airport(p: Vector2, max_distance: float = INF) -> Dictionary:
	var best: Dictionary = {}
	var best_d := max_distance
	for a in airports:
		var d := distance_to(a, p)
		if d <= best_d:
			best_d = d
			best = a
	return best


## The runway with this ident at its end ("07", "25"): the runway's dictionary plus `airport_id`,
## `end` (the end dictionary of the ident) and `far_end`. With `airport_id` empty the first airport that
## has the ident wins (Chennai International first). {} when there is none.
func runway(ident: String, airport_id: String = "") -> Dictionary:
	for a in airports:
		if airport_id != "" and a["id"] != airport_id:
			continue
		for r: Dictionary in a["runways"]:
			var ends := r["ends"] as Array[Dictionary]
			for k in ends.size():
				if ends[k]["ident"] == ident:
					var out := r.duplicate()
					out["airport_id"] = a["id"]
					out["end"] = ends[k]
					out["far_end"] = ends[1 - k]
					return out
	return {}


## The runway whose paved rectangle (grown by `margin` metres all round) holds `p`: the runway's
## dictionary plus `airport_id`, `along` (metres from `center_a`) and `across` (metres right of the
## a-to-b direction, +right when looking along it). {} when none.
func runway_at(p: Vector2, margin: float = 0.0) -> Dictionary:
	for a in airports:
		if distance_to(a, p) > margin + 50.0:
			continue
		for r: Dictionary in a["runways"]:
			var dir := r["dir"] as Vector2
			var rel := p - (r["center_a"] as Vector2)
			var along := rel.dot(dir)
			var across := rel.dot(Vector2(-dir.y, dir.x))
			if along >= -margin and along <= float(r["length"]) + margin and absf(across) <= float(r["width"]) / 2.0 + margin:
				var out := r.duplicate()
				out["airport_id"] = a["id"]
				out["along"] = along
				out["across"] = across
				return out
	return {}


## Whether a road's centre line runs over a runway (a vertex or the middle of a piece lies on the
## pavement, `margin` metres grown): traffic keeps off runways (G-2104).
func line_on_runway(points: PackedVector2Array, margin: float = 1.0) -> bool:
	for i in points.size():
		if not runway_at(points[i], margin).is_empty():
			return true
		if i + 1 < points.size() and not runway_at((points[i] + points[i + 1]) / 2.0, margin).is_empty():
			return true
	return false


# --- footprints -----------------------------------------------------------------------------

## A runway's paved rectangle as a polygon, `extra_width` and `extra_length` metres larger in all.
static func runway_polygon(r: Dictionary, extra_width: float = 0.0, extra_length: float = 0.0) -> PackedVector2Array:
	var dir := r["dir"] as Vector2
	var side := Vector2(-dir.y, dir.x) * (float(r["width"]) / 2.0 + extra_width / 2.0)
	var a := (r["center_a"] as Vector2) - dir * (extra_length / 2.0)
	var b := (r["center_b"] as Vector2) + dir * (extra_length / 2.0)
	return PackedVector2Array([a - side, b - side, b + side, a + side])


## Length and width of the paved stand before a gate, metres: room for an airliner nose-in, and the
## stand starts this far behind the gate point (which is on the terminal's face).
const STAND_LENGTH := 56.0
const STAND_WIDTH := 52.0
const STAND_BACK := 1.0


## The paved stand of a gate: a rectangle behind the gate point, away from the terminal (the aircraft
## stands nose-in at `heading_deg`, which points at the terminal).
static func stand_polygon(gate: Dictionary) -> PackedVector2Array:
	var h := deg_to_rad(float(gate["heading_deg"]))
	var fwd := Vector2(sin(h), -cos(h))
	var side := Vector2(-fwd.y, fwd.x) * (STAND_WIDTH / 2.0)
	var near := (gate["pos"] as Vector2) - fwd * STAND_BACK
	var far := (gate["pos"] as Vector2) - fwd * (STAND_BACK + STAND_LENGTH)
	return PackedVector2Array([near - side, near + side, far + side, far - side])


## Everything paved of an airport as polygons, each `margin` metres larger: runways (and their
## stopways), taxiways and aprons. Entries are `{poly: PackedVector2Array, kind: &"runway"|&"taxiway"|&"apron"}`.
static func footprints(a: Dictionary, margin: float = 0.0) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for r: Dictionary in a["runways"]:
		var ends := r["ends"] as Array[Dictionary]
		var stop := maxf(float(ends[0]["stopway_m"]), float(ends[1]["stopway_m"]))
		out.append({"poly": runway_polygon(r, margin * 2.0, margin * 2.0 + stop * 2.0), "kind": &"runway"})
	for t: Dictionary in a["taxiways"]:
		var line := PackedVector2Array(t["points"] as Array[Vector2])
		for poly in Geometry2D.offset_polyline(line, float(t["width"]) / 2.0 + margin, Geometry2D.JOIN_ROUND, Geometry2D.END_ROUND):
			if poly.size() >= 3:
				out.append({"poly": poly, "kind": &"taxiway"})
	for g: Dictionary in a["gates"]:
		var stand := stand_polygon(g)
		if margin > 0.0:
			var grown := Geometry2D.offset_polygon(stand, margin, Geometry2D.JOIN_MITER)
			if grown.size() >= 1 and grown[0].size() >= 3:
				stand = grown[0]
		out.append({"poly": stand, "kind": &"apron"})
	for ap: Dictionary in a["aprons"]:
		var ring := PackedVector2Array(ap["outline"] as Array[Vector2])
		if margin > 0.0:
			var grown := Geometry2D.offset_polygon(ring, margin, Geometry2D.JOIN_MITER)
			if grown.size() >= 1 and grown[0].size() >= 3:
				ring = grown[0]
		out.append({"poly": ring, "kind": &"apron"})
	return out


# --- taxi graph -----------------------------------------------------------------------------

## The taxi graph of an airport (`airport_id` empty: the first): `{nodes: Array[Vector2], edges: Array of
## [int, int], runway_nodes: Array of int (the nodes that lie on a runway's centre line)}`. Taxiway points
## are joined where they meet (`SNAP`), a taxiway ending on another one's line is split there
## (`JUNCTION`), and the taxiways that reach a runway join its centre line, which runs between the
## runway's thresholds. Built once and cached.
func taxi_graph(airport_id: String = "") -> Dictionary:
	var a := airport(airport_id) if airport_id != "" else (airports[0] if not airports.is_empty() else {})
	if a.is_empty():
		return {"nodes": [] as Array[Vector2], "edges": [] as Array[Array], "runway_nodes": [] as Array[int]}
	var id := str(a["id"])
	_mutex.lock()
	if not _graphs.has(id):
		_graphs[id] = _build_graph(a)
	var g := _graphs[id] as Dictionary
	_mutex.unlock()
	return g


func _build_graph(a: Dictionary) -> Dictionary:
	var nodes: Array[Vector2] = []
	var grid: Dictionary = {}
	var segs: Array[Vector2i] = []
	var bucket: Dictionary = {}
	var ends: Array[int] = []
	var node_at := func(p: Vector2) -> int:
		var c := Vector2i(floori(p.x / SNAP), floori(p.y / SNAP))
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				for i: int in grid.get(Vector2i(c.x + dx, c.y + dz), []) as Array:
					if nodes[i].distance_to(p) < SNAP:
						return i
		nodes.append(p)
		var key := c
		if not grid.has(key):
			grid[key] = []
		(grid[key] as Array).append(nodes.size() - 1)
		return nodes.size() - 1
	var register := func(k: int) -> void:
		var s := segs[k]
		var lo := nodes[s.x].min(nodes[s.y])
		var hi := nodes[s.x].max(nodes[s.y])
		for bx in range(floori(lo.x / _BUCKET), floori(hi.x / _BUCKET) + 1):
			for bz in range(floori(lo.y / _BUCKET), floori(hi.y / _BUCKET) + 1):
				var key := Vector2i(bx, bz)
				if not bucket.has(key):
					bucket[key] = []
				(bucket[key] as Array).append(k)
	for t: Dictionary in a["taxiways"]:
		var pts := t["points"] as Array[Vector2]
		var ids: Array[int] = []
		for p in pts:
			ids.append(node_at.call(p) as int)
		for i in ids.size() - 1:
			if ids[i] != ids[i + 1]:
				segs.append(Vector2i(ids[i], ids[i + 1]))
				register.call(segs.size() - 1)
		if ids.size() >= 2:
			ends.append(ids[0])
			ends.append(ids[ids.size() - 1])
	# T junctions: an end that lies on another taxiway's line splits that line there.
	for e in ends:
		var p := nodes[e]
		var best_d := JUNCTION
		var best_k := -1
		var best_q := Vector2.ZERO
		var seen: Dictionary = {}
		for bx in range(floori((p.x - JUNCTION) / _BUCKET), floori((p.x + JUNCTION) / _BUCKET) + 1):
			for bz in range(floori((p.y - JUNCTION) / _BUCKET), floori((p.y + JUNCTION) / _BUCKET) + 1):
				for k: int in bucket.get(Vector2i(bx, bz), []) as Array:
					if seen.has(k):
						continue
					seen[k] = true
					var s := segs[k]
					if s.x == e or s.y == e:
						continue
					var q := Geometry2D.get_closest_point_to_segment(p, nodes[s.x], nodes[s.y])
					var d := q.distance_to(p)
					if d < best_d:
						best_d = d
						best_k = k
						best_q = q
		if best_k >= 0:
			var s := segs[best_k]
			var j: int = node_at.call(best_q) as int
			if j == e:
				continue
			if j != s.x and j != s.y:
				segs[best_k] = Vector2i(s.x, j)
				segs.append(Vector2i(j, s.y))
				register.call(segs.size() - 1)
			segs.append(Vector2i(e, j))
	# Runways: a node at each threshold, one under every taxiway point that reaches the runway.
	var runway_nodes: Array[int] = []
	var taxi_count := nodes.size()
	for r: Dictionary in a["runways"]:
		var ca := r["center_a"] as Vector2
		var cb := r["center_b"] as Vector2
		var dir := r["dir"] as Vector2
		var length := float(r["length"])
		var reach := float(r["width"]) / 2.0 + RUNWAY_REACH
		var on_line: Array[Dictionary] = [{"t": 0.0, "node": -1, "from": -1}, {"t": length, "node": -1, "from": -1}]
		for i in taxi_count:
			var p := nodes[i]
			var rel := p - ca
			var t := rel.dot(dir)
			if t < 0.0 or t > length:
				continue
			if absf(rel.dot(Vector2(-dir.y, dir.x))) > reach:
				continue
			on_line.append({"t": t, "node": -1, "from": i})
		on_line.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return float(x["t"]) < float(y["t"]))
		# Merge runway nodes closer than RUNWAY_MERGE (the thresholds stay).
		var merged: Array[Dictionary] = []
		for ent: Dictionary in on_line:
			if not merged.is_empty() and float(ent["t"]) - float(merged[merged.size() - 1]["t"]) < RUNWAY_MERGE and float(ent["t"]) < length - 0.5 and float(ent["t"]) > 0.5:
				(merged[merged.size() - 1]["joins"] as Array).append(int(ent["from"]))
				continue
			var m: Dictionary = {"t": ent["t"], "joins": [] as Array}
			if int(ent["from"]) >= 0:
				(m["joins"] as Array).append(int(ent["from"]))
			merged.append(m)
		var prev := -1
		for m: Dictionary in merged:
			var at := ca + dir * float(m["t"])
			nodes.append(at)
			var idx := nodes.size() - 1
			runway_nodes.append(idx)
			for j: int in m["joins"] as Array:
				segs.append(Vector2i(j, idx))
			if prev >= 0:
				segs.append(Vector2i(prev, idx))
			prev = idx
	var edges: Array[Array] = []
	var seen_edge: Dictionary = {}
	for s in segs:
		var key := Vector2i(mini(s.x, s.y), maxi(s.x, s.y))
		if s.x == s.y or seen_edge.has(key):
			continue
		seen_edge[key] = true
		edges.append([key.x, key.y])
	# The biggest connected part: routes snap their ends to it.
	var adj: Array = []
	adj.resize(nodes.size())
	for i in nodes.size():
		adj[i] = [] as Array[int]
	for edge: Array in edges:
		(adj[int(edge[0])] as Array).append(int(edge[1]))
		(adj[int(edge[1])] as Array).append(int(edge[0]))
	var comp := PackedInt32Array()
	comp.resize(nodes.size())
	comp.fill(-1)
	var sizes: Array[int] = []
	for i in nodes.size():
		if comp[i] >= 0:
			continue
		var c := sizes.size()
		var count := 0
		var stack: Array[int] = [i]
		comp[i] = c
		while not stack.is_empty():
			var x: int = stack.pop_back()
			count += 1
			for y: int in adj[x] as Array:
				if comp[y] < 0:
					comp[y] = c
					stack.append(y)
		sizes.append(count)
	var main := 0
	for c in sizes.size():
		if sizes[c] > sizes[main]:
			main = c
	return {"nodes": nodes, "edges": edges, "runway_nodes": runway_nodes, "component": comp, "main": main}


func _astar(id: String, g: Dictionary) -> AStar2D:
	_mutex.lock()
	var star: AStar2D = _astars.get(id) as AStar2D
	if star == null:
		star = AStar2D.new()
		var nodes := g["nodes"] as Array[Vector2]
		for i in nodes.size():
			star.add_point(i, nodes[i])
		for e: Array in g["edges"] as Array[Array]:
			star.connect_points(int(e[0]), int(e[1]))
		_astars[id] = star
	_mutex.unlock()
	return star


## The graph node nearest to `p` among those of the main connected part, or -1.
func nearest_node(p: Vector2, airport_id: String = "") -> int:
	var g := taxi_graph(airport_id)
	var nodes := g["nodes"] as Array[Vector2]
	var comp := g.get("component", PackedInt32Array()) as PackedInt32Array
	var main := int(g.get("main", 0))
	var best := -1
	var best_d := INF
	for i in nodes.size():
		if comp.size() > i and comp[i] != main:
			continue
		var d := nodes[i].distance_squared_to(p)
		if d < best_d:
			best_d = d
			best = i
	return best


## A taxi route from `from` to `to` along the taxi graph: `from`, the graph's points and `to`. The
## airport is the one nearest `from` unless `airport_id` is given. A straight line when the airport
## has no taxiways or no path joins the two. Runway thresholds are on the graph, so a route to a
## threshold follows the taxiways to the runway and then its centre line.
func route(from: Vector2, to: Vector2, airport_id: String = "") -> Array[Vector2]:
	var id := airport_id
	if id == "":
		var near := nearest_airport(from)
		id = str(near.get("id", ""))
	var out: Array[Vector2] = [from]
	var g := taxi_graph(id)
	var nodes := g["nodes"] as Array[Vector2]
	if nodes.is_empty():
		out.append(to)
		return out
	var i := nearest_node(from, id)
	var j := nearest_node(to, id)
	var path := _astar(str(airport(id)["id"]), g).get_point_path(i, j)
	for p in path:
		if out[out.size() - 1].distance_to(p) > 0.01:
			out.append(p)
	if out[out.size() - 1].distance_to(to) > 0.01:
		out.append(to)
	return out
