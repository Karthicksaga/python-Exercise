class_name BridgeBoards
extends RefCounted
## Where the name boards of bridges and flyovers stand (decisions G-570, G-571). Node-free, so a
## chunk build runs it on its worker thread from the tile's `CityLayout`.
##
## A *chain* is the rule of `tools/geo/chennai_geo/infra.py`: bridge road pieces (`bridge`, not a
## tunnel) joined at shared nodes with the same effective layer (`max(layer, 1)`); footbridges are
## left out (no carriageway to stand beside). Its name is what OSM maps on its pieces: a name that
## says bridge, flyover or interchange wins, else the name over most of its length. A chain gets
## boards when it has a name, the name is not only a generic word ("Bridge"), and it is at least
## `MIN_LENGTH` long or its name names a bridge (a 10 m culvert under a road gets none).
##
## One board per place where traffic enters the chain: both ends of a two-way chain, the first point
## of a one-way chain (a dual carriageway's two one-way chains give one board at each end of the
## bridge). The board stands at the foot of the approach (walked back along the approach road to
## where it reaches the ground), on the left verge (traffic keeps left; the right verge when the left
## is a median against the other carriageway), facing oncoming traffic and turned 11 degrees to the
## road. A spot on any carriageway moves back along the approach or out from the road (`SHIFTS`).
## Candidates are worked out for everything near a chunk and de-duplicated in a fixed order, so two
## chunks always agree; each chunk draws only the boards standing in its own square.

## Shortest chain (m) that gets boards when its name does not say bridge or flyover.
const MIN_LENGTH := 30.0
## How far back along the approach a board may stand (m) and how far at least (off the abutment).
const WALK := 160.0
const MIN_BACK := 6.0
## Road surface height (m) counted as on the ground.
const GROUND_H := 0.4
## Distance from the carriageway edge to the board's centre line (m).
const SIDE := 1.9
## Width of the board (m): its posts stand this far apart less 0.7 m.
const BOARD_WIDTH := 3.6
## Where else a board may stand when its spot is on a carriageway (another road, a slip road, a
## junction mouth): metres back along the approach (away from the bridge) and out from the road.
const SHIFTS: Array[Vector2] = [Vector2(0, 0), Vector2(6, 0), Vector2(-6, 0), Vector2(12, 0), Vector2(0, 1.5), Vector2(18, 0), Vector2(6, 1.5), Vector2(24, 0), Vector2(0, 3.0), Vector2(12, 3.0)]
## Two boards with the same name closer than this and facing the same way are one board.
const DEDUPE := 60.0
## Names that are only a generic word: not a name.
const GENERIC: PackedStringArray = ["bridge", "flyover", "fly over", "overbridge", "over bridge", "foot bridge", "footbridge", "road bridge", "rail bridge", "railway bridge", "river bridge", "canal bridge", "culvert"]
const BRIDGE_WORDS: PackedStringArray = ["bridge", "flyover", "fly over", "interchange", "overbridge", "grade separator", "பாலம்"]


class Board:
	extends RefCounted
	## World metres of the board's foot (between its two posts).
	var position: Vector2 = Vector2.ZERO
	## Unit direction the lettered face looks (towards oncoming traffic).
	var normal: Vector2 = Vector2.ZERO
	## Direction of travel into the bridge at the board.
	var travel: Vector2 = Vector2.ZERO
	## On the left verge of the approach (else the outer verge on its right: the left was a median).
	var left: bool = true
	var name_en: String = ""
	var name_ta: String = ""
	## Index (in the layout) of the approach road the board stands beside, and its half width.
	var road_index: int = -1
	var half_width: float = 0.0
	## Length of the chain (m) and the point where traffic enters it.
	var chain_length: float = 0.0
	var entry: Vector2 = Vector2.ZERO
	## Stable order key: OSM way id, piece, end.
	var key: Vector3i = Vector3i.ZERO


class Chain:
	extends RefCounted
	var members: PackedInt32Array = PackedInt32Array()
	var length: float = 0.0
	var name: String = ""
	var named_bridge: bool = false


## What `for_square` found (counts for the report and the tests).
class Result:
	extends RefCounted
	var boards: Array[Board] = []
	## Chain entries near the square: named ones that got a board, named but too short (culverts),
	## unnamed, de-duplicated, and entries whose approach never reaches the ground within WALK.
	var stats: Dictionary[String, int] = {}


static func effective_layer(r: Road) -> int:
	return maxi(r.layer, 1)


static func is_bridge(r: Road) -> bool:
	return r.bridge and not r.tunnel and r.kind != &"footway"


static func says_bridge(name: String) -> bool:
	var low := name.to_lower()
	for w in BRIDGE_WORDS:
		if low.contains(w):
			return true
	return false


static func is_generic(name: String) -> bool:
	return GENERIC.has(name.strip_edges().to_lower())


## Road indices of the layout with a point exactly at `p` (roads share quantised nodes).
static func touching(layout: CityLayout, p: Vector2) -> PackedInt32Array:
	var key := CityLayout.node_key(p)
	var out: Array[PackedInt32Array] = [PackedInt32Array()]
	layout.segments_near(p, 0.5, func(ri: int, i: int) -> bool:
		var pts := layout.roads[ri].points
		if (CityLayout.node_key(pts[i]) == key or CityLayout.node_key(pts[i + 1]) == key) and not out[0].has(ri):
			out[0].append(ri)
		return false)
	return out[0]


## The chain a bridge piece belongs to (as far as the layout reaches, at most 96 pieces).
static func chain_of(layout: CityLayout, start: int) -> Chain:
	var c := Chain.new()
	var layer := effective_layer(layout.roads[start])
	var seen: Dictionary[int, bool] = {start: true}
	var stack: Array[int] = [start]
	var lengths: Dictionary[String, float] = {}
	while not stack.is_empty() and seen.size() <= 96:
		var ri: int = stack.pop_back()
		c.members.append(ri)
		var road := layout.roads[ri]
		var length := road.length()
		c.length += length
		if road.name.strip_edges() != "" and not is_generic(road.name):
			lengths[road.name] = lengths.get(road.name, 0.0) + length
		for p in road.points:
			for rj in touching(layout, p):
				if not seen.has(rj) and is_bridge(layout.roads[rj]) and effective_layer(layout.roads[rj]) == layer:
					seen[rj] = true
					stack.append(rj)
	var best := -1.0
	for n: String in lengths:
		var score: float = lengths[n] + (1.0e6 if says_bridge(n) else 0.0)
		if score > best or (score == best and n < c.name):
			best = score
			c.name = n
	c.named_bridge = c.name != "" and says_bridge(c.name)
	return c


## Boards standing in `square` (world metres) from the layout's roads. `tamil` gives the mapped
## Tamil names (null: English only).
static func for_square(layout: CityLayout, square: Rect2, tamil: RoadNamesTa) -> Result:
	var out := Result.new()
	var reach := square.grow(WALK + DEDUPE + 20.0)
	var pieces: Dictionary[int, bool] = {}
	var c0 := layout.cell_at(reach.position)
	var c1 := layout.cell_at(reach.end)
	for cx in range(c0.x, c1.x + 1):
		for cz in range(c0.y, c1.y + 1):
			for span: CityLayout.RoadSpan in layout.spans_in(Vector2i(cx, cz)):
				if is_bridge(span.road):
					pieces[span.index] = true
	var order: Array[int] = []
	order.assign(pieces.keys())
	order.sort()
	var chains: Dictionary[int, Chain] = {}
	var candidates: Array[Board] = []
	for ri in order:
		var road := layout.roads[ri]
		var n := road.points.size()
		if n < 2:
			continue
		for end: int in [0, 1]:
			if end == 1 and road.oneway:
				continue
			var e := road.points[0] if end == 0 else road.points[n - 1]
			if not reach.has_point(e):
				continue
			var joined := false
			var layer := effective_layer(road)
			for rj in touching(layout, e):
				if rj != ri and is_bridge(layout.roads[rj]) and effective_layer(layout.roads[rj]) == layer:
					joined = true
					break
			if joined:
				continue
			if not chains.has(ri):
				var chain := chain_of(layout, ri)
				for m in chain.members:
					chains[m] = chain
			var ch: Chain = chains[ri]
			if ch.name == "":
				out.stats["unnamed"] = out.stats.get("unnamed", 0) + 1
				continue
			if not ch.named_bridge and ch.length < MIN_LENGTH:
				out.stats["named_short"] = out.stats.get("named_short", 0) + 1
				continue
			var inward := (road.points[1] - road.points[0]).normalized() if end == 0 else (road.points[n - 2] - road.points[n - 1]).normalized()
			var foot := walk_back(layout, layer, e, inward)
			if foot.is_empty():
				out.stats["no_ground"] = out.stats.get("no_ground", 0) + 1
				continue
			var b := Board.new()
			var travel: Vector2 = foot["dir"]
			var approach: Road = layout.roads[int(foot["road_index"])]
			var left := Vector2(travel.y, -travel.x)
			var right := -left
			b.half_width = approach.width / 2.0
			b.travel = travel
			var placed := false
			# The left verge first (traffic keeps left); where that is a median beside the other
			# carriageway, the outer verge.
			for side: Vector2 in [left, right]:
				var base := (foot["point"] as Vector2) + side * (b.half_width + SIDE)
				for shift in SHIFTS:
					var p := base - travel * shift.x + side * shift.y
					var normal := (-travel - side * 0.2).normalized()
					if clear_of_roads(layout, p, normal, BOARD_WIDTH):
						b.position = p
						b.normal = normal
						b.left = side == left
						placed = true
						break
				if placed:
					break
			if not placed:
				out.stats["no_room"] = out.stats.get("no_room", 0) + 1
				continue
			b.name_en = ch.name
			b.name_ta = tamil.tamil_of(ch.name) if tamil != null else ""
			b.road_index = int(foot["road_index"])
			b.chain_length = ch.length
			b.entry = e
			b.key = Vector3i(road.id, road.piece, end)
			candidates.append(b)
	candidates.sort_custom(func(a: Board, b: Board) -> bool:
		return a.key.x < b.key.x or (a.key.x == b.key.x and (a.key.y < b.key.y or (a.key.y == b.key.y and a.key.z < b.key.z))))
	var kept: Array[Board] = []
	for b in candidates:
		var dup := false
		for k in kept:
			if k.name_en.to_lower() == b.name_en.to_lower() and k.position.distance_to(b.position) < DEDUPE and k.normal.dot(b.normal) > 0.5:
				dup = true
				break
		if dup:
			out.stats["deduplicated"] = out.stats.get("deduplicated", 0) + 1
			continue
		kept.append(b)
	for b in kept:
		if square.has_point(b.position):
			out.boards.append(b)
	out.stats["boards"] = out.boards.size()
	return out


## The foot of the approach to a chain end `e` (travel into the bridge along `inward`): walks back
## along the road that continues the bridge until the surface is on the ground. {} when there is no
## approach road or it stays raised for WALK metres. Keys: point, dir (travel towards the bridge),
## road_index.
static func walk_back(layout: CityLayout, layer: int, e: Vector2, inward: Vector2) -> Dictionary:
	var at := e
	var heading := -inward
	var walked := 0.0
	var came_from := -1
	for hop in 6:
		var key := CityLayout.node_key(at)
		var best := -1
		var best_k := 0
		var best_dir := 0
		var best_score := 0.5
		for rk in touching(layout, at):
			var r := layout.roads[rk]
			if rk == came_from or r.kind == &"footway" or (is_bridge(r) and effective_layer(r) == layer):
				continue
			for k in r.points.size():
				if CityLayout.node_key(r.points[k]) != key:
					continue
				for dir: int in [1, -1]:
					var j := k + dir
					if j < 0 or j >= r.points.size():
						continue
					var score := (r.points[j] - r.points[k]).normalized().dot(heading)
					if score > best_score:
						best_score = score
						best = rk
						best_k = k
						best_dir = dir
		if best < 0:
			return {}
		var road := layout.roads[best]
		var pts := road.points
		var k := best_k
		while k + best_dir >= 0 and k + best_dir < pts.size():
			var a := pts[k]
			var b := pts[k + best_dir]
			var seg := a.distance_to(b)
			var steps := maxi(1, ceili(seg / 2.0))
			for s in range(1, steps + 1):
				var t := float(s) / steps
				var d := walked + seg * t
				var h := road.height_at(k, t) if best_dir > 0 else road.height_at(k - 1, 1.0 - t)
				if d >= MIN_BACK and h <= GROUND_H:
					return {"point": a.lerp(b, t), "dir": (a - b).normalized() if seg > 0.01 else -heading, "road_index": best}
				if d >= WALK:
					return {}
			walked += seg
			k += best_dir
		heading = (pts[k] - pts[k - best_dir]).normalized()
		at = pts[k]
		came_from = best
	return {}


## Whether a board on posts at `p` (its width across `normal`) is off every carriageway at its
## posts and its middle.
static func clear_of_roads(layout: CityLayout, p: Vector2, normal: Vector2, width: float) -> bool:
	var across := Vector2(normal.y, -normal.x)
	for q: Vector2 in [p, p + across * (width / 2.0), p - across * (width / 2.0)]:
		if on_carriageway(layout, q, 0.5):
			return false
	return true


## Whether `p` is on any carriageway of the layout (drivable roads, any height), with `margin`.
static func on_carriageway(layout: CityLayout, p: Vector2, margin: float) -> bool:
	var found := [false]
	layout.segments_near(p, 30.0, func(ri: int, i: int) -> bool:
		var road := layout.roads[ri]
		if road.kind == &"footway":
			return false
		var q := Geometry2D.get_closest_point_to_segment(p, road.points[i], road.points[i + 1])
		var reach := road.width / 2.0 + margin
		if q.distance_squared_to(p) < reach * reach:
			found[0] = true
		return found[0])
	return bool(found[0])
