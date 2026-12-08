extends SceneTree
## How the roads are joined and ended across the whole regional world (G-1900): every node of every
## drivable road, judged from the road data and from the ground the chunk builder draws
## (`RoadAuditProbe`). Prints `road_audit …` lines: counts by fault and the worst places with
## coordinates (world metres, x east, z south), for screenshots with `city_shot.gd --at=x,z`.
##
##     godot --headless --audio-driver Dummy --path . --script res://tests/tools/road_audit.gd \
##       -- [--tiles=all|1_5,2_5] [--worst=10] [--mesh=1] [--trees=places|off] [--zebras=1] [--kerbs=1]
##          [--rules=off] [--kerb-rules=off] [--junction-trees=off]
##
## Faults:
## - gap: a wedge between two carriageways meeting at an angle (a join, a junction, a chunk edge)
##   with nothing drawn in it (bare verge or earth shows), square metres from the drawn triangles;
## - dead_end / short_end / touch_end: a road that ends on nothing, ends 0-3 m short of another
##   carriageway (a visible strip of earth), or ends inside another carriageway (drawn as an overlap);
## - step: two pieces meeting at different surface heights (> 0.1 m), notch: widths differing at a
##   join (> 0.6 m);
## - roundabout rings: pieces, joints with gaps, lane paint breaks, a bare island;
## - paint: joins where lane lines stop on both sides (16 m or more unpainted), junction boxes of two
##   main roads with lane paint inside the box;
## - zebras by source (mapped, rule spots at mapped signals, the road-detail rule at every main-road
##   junction) and fault (inside a junction box or over another road, on a raised road, duplicates).
## - kerbs (G-1907): yellow-black kerbs, footpath slabs, country kerb blocks and medians whose top lies
##   over another road's drawn carriageway (runs and m², every chunk of the tile);
## Trees over the carriageway are judged at the reference places from full chunk builds, with the
## trees whose crown covers a junction box or a roundabout ring from above (G-1908).

const PLACES: Dictionary[String, Vector2] = {
	"start": Vector2(12.65, 54.5),
	"t_nagar": Vector2(2543.0, 5160.0),
	"anna_salai": Vector2(4940.0, 2915.0),
	"marina": Vector2(7991.7, 3422.5),
	"lighthouse": Vector2(7507.96, 5037.3),
	"anna_flyover": Vector2(4311.0, 3910.0),
	"kathipara": Vector2(-655.0, 8037.0),
	"divided_road": Vector2(2709.0, 5624.0),
	# Added with G-1908 (the first eight are the places of G-1900's table).
	"roundabout_1709": Vector2(1709.0, -8167.0),
	"basin_bridge": Vector2(7113.0, -2150.0),
}
## Foliage below this height over a carriageway counts (lorry and bus height), metres.
const CLEAR_HEIGHT := 5.5
## A trunk needs this much beyond the carriageway edge, metres.
const TRUNK_MARGIN := 0.75


func _initialize() -> void:
	_run.call_deferred()


func _arg(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name):
			return a.trim_prefix("--%s=" % name)
	return fallback


func _run() -> void:
	await process_frame
	var started := Time.get_ticks_msec()
	# --rules=off: the roads as they were before G-1901…G-1904 (set before any layout is built).
	if _arg("rules", "on") == "off":
		GroundMeshes.joint_rules = false
		GroundMeshes.paint_rules = false
		RoadDetail.zebra_rules = false
		TreePlan.clear_rules = false
	# Each later rule alone (G-1907 kerbs and footpaths, G-1908 junction trees).
	if _arg("rules", "on") == "off" or _arg("kerb-rules", "on") == "off":
		GroundMeshes.kerb_rules = false
	if _arg("rules", "on") == "off" or _arg("junction-trees", "on") == "off":
		TreePlan.junction_rules = false
	print("road_audit rules=%s kerb_rules=%s junction_trees=%s" % [_arg("rules", "on"), GroundMeshes.kerb_rules, TreePlan.junction_rules])
	var kit := CityTestKit.regional_kit()
	var source := kit.source as RegionalWorldSource
	var worst_n := int(_arg("worst", "10"))
	var use_mesh := _arg("mesh", "1") == "1"
	var tiles: Array[Vector2i] = []
	var tiles_arg := _arg("tiles", "all")
	if tiles_arg == "none":
		pass
	elif tiles_arg == "all":
		for t: Vector2i in source.tiles:
			tiles.append(t)
	else:
		for s in tiles_arg.split(","):
			var xy := s.split("_")
			tiles.append(Vector2i(int(xy[0]), int(xy[1])))
	tiles.sort()
	var total := RoadAuditProbe.Report.new()
	var bounds := source.get_bounds()
	for tile in tiles:
		var t0 := Time.get_ticks_msec()
		var layout := kit.layouts.tile_layout(tile)
		var rect := source.tile_rect(tile)
		var r := _audit_tile(source, layout, rect, bounds, use_mesh, _arg("zebras", "1") == "1")
		if _arg("kerbs", "1") == "1":
			_kerbs(source, layout, rect, r)
		total.merge(r)
		print("road_audit tile %d_%d roads=%d nodes=%d gaps=%d gap_m2=%.0f dead=%d short=%d steps=%d paint_breaks=%d rings=%d zebras=%d kerb_over=%d footpath_over=%d (%d ms)" % [tile.x, tile.y, layout.roads.size(), int(r.n.get("nodes", 0.0)), int(r.n.get("gap_nodes", 0.0)), r.n.get("gap_m2", 0.0), int(r.n.get("dead_end", 0.0)), int(r.n.get("short_end", 0.0)), int(r.n.get("step", 0.0)), int(r.n.get("paint_break_joins", 0.0)), int(r.n.get("rings", 0.0)), int(r.n.get("zebra_all", 0.0)), int(r.n.get("over_kerb_runs", 0.0)), int(r.n.get("over_footpath_runs", 0.0)), Time.get_ticks_msec() - t0])
	_print(total, worst_n)
	if _arg("trees", "places") == "places":
		_trees(kit, worst_n)
	print("road_audit done in %d s" % ((Time.get_ticks_msec() - started) / 1000))
	quit(0)


func _audit_tile(source: RegionalWorldSource, layout: CityLayout, rect: Rect2, bounds: Rect2, use_mesh: bool, zebras: bool) -> RoadAuditProbe.Report:
	var r := RoadAuditProbe.Report.new()
	var nodes := RoadAuditProbe.nodes_of(layout, rect)
	var inner := bounds.grow(-RoadAuditProbe.EDGE_REACH)
	# Which chunks to draw: those near a node that needs the drawn ground.
	var want: Dictionary[Vector2i, bool] = {}
	var look: Array[RoadAuditProbe.Node_] = []
	var paint_joins: Array[RoadAuditProbe.Node_] = []
	var boxes: Array[RoadAuditProbe.Node_] = []
	var rings: Dictionary[int, bool] = {}
	var shorts: Array[Array] = []
	for nd in nodes:
		r.add("nodes")
		var deg := nd.arms.size()
		var ends := 0
		for a in nd.arms:
			if a.ends:
				ends += 1
		var main_arms := 0
		for a in nd.arms:
			if a.road.is_main():
				main_arms += 1
		if deg == 1:
			var a := nd.arms[0]
			var label := "%s %s w=%.1f" % [a.road.kind, a.road.name, a.road.width]
			if not inner.has_point(nd.p):
				r.add("edge_end")
			elif RoadAuditProbe.on_ground_carriageway(layout, nd.p, a.road.id, 0.0):
				r.add("touch_end")
			else:
				var d := RoadAuditProbe.edge_distance(layout, nd.p, a.road.id)
				if d < RoadAuditProbe.SHORT_REACH:
					r.add("short_end")
					r.add("short_end_" + String(a.road.kind))
					shorts.append([nd, maxf(d, 0.1)])
				else:
					r.add("dead_end")
					r.add("dead_end_" + String(a.road.kind))
					r.note("dead_end", a.half * 2.0 + (10.0 if a.road.is_main() else 0.0), nd.p, label)
		elif deg == 2 and ends == 2:
			r.add("joins")
			var a := nd.arms[0]
			var b := nd.arms[1]
			if a.road.id != b.road.id or a.road.piece == b.road.piece:
				r.add("way_joins")
				if not GroundMeshes.lane_lines(a.road).is_empty() and not GroundMeshes.lane_lines(b.road).is_empty():
					paint_joins.append(nd)
			if absf(a.road.width - b.road.width) > RoadAuditProbe.NOTCH:
				r.add("notch")
				r.note("notch", absf(a.road.width - b.road.width), nd.p, "%s %.1f m / %s %.1f m" % [a.road.kind, a.road.width, b.road.kind, b.road.width])
		elif deg >= 3:
			r.add("junctions")
			if main_arms >= 2:
				r.add("main_junctions")
				boxes.append(nd)
		if nd.chunk_joint:
			r.add("chunk_joints")
		# Height steps where pieces meet.
		var lo := INF
		var hi := -INF
		for a in nd.arms:
			lo = minf(lo, a.h)
			hi = maxf(hi, a.h)
		if deg >= 2 and hi - lo > RoadAuditProbe.STEP:
			r.add("step")
			r.note("step", hi - lo, nd.p, "%.2f m between %d arms (%s)" % [hi - lo, deg, nd.arms[0].road.name])
		if nd.roundabout:
			rings[nd.key] = true
		if not nd.wedges.is_empty():
			look.append(nd)
	for nd in look:
		want[layout.cell_at(nd.p)] = true
	for nd in paint_joins:
		want[layout.cell_at(nd.p)] = true
	for nd in boxes:
		want[layout.cell_at(nd.p)] = true
	for s: Array in shorts:
		want[layout.cell_at((s[0] as RoadAuditProbe.Node_).p)] = true
	if use_mesh:
		var carriage := PackedVector3Array()
		var paint := PackedVector3Array()
		var drawn: Dictionary[Vector2i, bool] = {}
		for c in want:
			for dx in range(-1, 2):
				for dz in range(-1, 2):
					var cc := c + Vector2i(dx, dz)
					if drawn.has(cc) or layout.spans_in(cc).is_empty():
						continue
					drawn[cc] = true
					RoadAuditProbe.chunk_ground(source, layout, cc, carriage, paint)
		r.add("chunks_drawn", drawn.size())
		var cg := MeshProbe.Grid.from_triangles(carriage)
		var pg := MeshProbe.Grid.from_triangles(paint)
		for nd in look:
			var g := RoadAuditProbe.wedge_gap(nd, cg)
			nd.gap = g
			if g >= RoadAuditProbe.GAP_VISIBLE:
				var deg := nd.arms.size()
				var kind := "junction" if deg >= 3 else ("join" if nd.arms[0].ends and nd.arms[1].ends else ("chunk_edge" if nd.chunk_joint else "bend"))
				r.add("gap_nodes")
				r.add("gap_" + kind)
				r.add("gap_m2", g)
				if nd.roundabout:
					r.add("gap_ring")
				r.note("gap", g, nd.p, "%s of %d arms, %s w=%.1f" % [kind, deg, nd.arms[0].road.name, nd.arms[0].half * 2.0])
		# A short end is open when the strip between it and the road it stops short of is not drawn.
		for s: Array in shorts:
			var nd: RoadAuditProbe.Node_ = s[0]
			var d: float = s[1]
			var a := nd.arms[0]
			var q := nd.p - a.dir * (d * 0.5 + 0.05)
			var open := 0
			for t: float in [-0.6, 0.0, 0.6]:
				if cg.top_at(q + Vector2(-a.dir.y, a.dir.x) * a.half * t, -1.0, 40.0) == -INF:
					open += 1
			if open > 0:
				r.add("short_end_open")
				r.note("short_end", a.half * 2.0 * d, nd.p, "%s %s w=%.1f, %.1f m short" % [a.road.kind, a.road.name, a.road.width, d])
		for nd in paint_joins:
			var miss_a := RoadAuditProbe.unpainted_lines(nd.arms[0], pg)
			var miss_b := RoadAuditProbe.unpainted_lines(nd.arms[1], pg)
			if miss_a > 0 and miss_b > 0:
				r.add("paint_break_joins")
				if nd.roundabout:
					r.add("paint_break_ring")
				r.note("paint_break", float(mini(miss_a, miss_b)) + nd.arms[0].half / 10.0, nd.p, "%s %s, %d/%d lines unpainted" % [nd.arms[0].road.kind, nd.arms[0].road.name, miss_a, miss_b])
		for nd in boxes:
			var by_kind := _paint_in_box(layout, nd, pg)
			var area := 0.0
			for k: String in by_kind:
				area += by_kind[k]
			if area > 0.5:
				r.add("paint_in_box")
				r.add("paint_in_box_m2", area)
				r.note("paint_in_box", area, nd.p, "%d arms, %s" % [nd.arms.size(), nd.arms[0].road.name])
			# By where the paint lies (G-1906): the box of two different main roads (paint must keep
			# off), the foot of a ramp at ground level, or a side street's mouth on a main road.
			for k: String in by_kind:
				if by_kind[k] > 0.5:
					r.add("paint_in_box_" + k)
					r.add("paint_in_box_%s_m2" % k, by_kind[k])
					r.note("paint_in_box_" + k, by_kind[k], nd.p, "%d arms, %s" % [nd.arms.size(), nd.arms[0].road.name])
	_rings(layout, rect, nodes, r)
	if zebras:
		_zebras(source, layout, rect, r)
	return r


## Square metres of lane paint inside a main junction's box: points within the widest half width of
## the node that lie on two or more carriageways (polar samples), by kind: "main" where two different
## main roads (or roads 6 m wide or more; pieces of one named road count once) overlap, "ramp" where
## one of them is a raised road (at its ground-level foot), "mouth" where a narrower street meets.
func _paint_in_box(layout: CityLayout, nd: RoadAuditProbe.Node_, pg: MeshProbe.Grid) -> Dictionary[String, float]:
	var reach := 0.0
	for a in nd.arms:
		reach = maxf(reach, a.half)
	var hits: Dictionary[String, int] = {"main": 0, "ramp": 0, "mouth": 0, "mouth_edge": 0}
	var count := 0
	for ri in 6:
		var rad := reach * (ri + 0.5) / 6.0
		var steps := maxi(8, ceili(TAU * rad / 0.8))
		for k in steps:
			var q := nd.p + Vector2.from_angle(TAU * k / steps) * rad
			var on := 0
			var ids: Dictionary[int, bool] = {}
			var wide: Dictionary[String, bool] = {}
			var ramp := false
			var edge := false
			for a in nd.arms:
				if ids.has(a.road.id):
					continue
				var off := Geometry2D.get_closest_point_to_segment(q, nd.p, nd.p + a.dir * reach * 2.0).distance_to(q)
				if off < a.half - 0.3:
					ids[a.road.id] = true
					on += 1
					ramp = ramp or a.road.is_raised()
					if a.road.is_main() or a.road.width >= 6.0:
						wide[a.road.name if a.road.name != "" else "#%d" % a.road.id] = true
						# Where the main road's edge line runs (its last 0.6 m inside the kerb).
						edge = edge or off > a.half - 0.6
			count += 1
			# Paint at the box's own level only: a deck's lines 6 m overhead are not in it (G-1906).
			if on >= 2 and pg.top_at(q, -1.0, 1.0) != -INF:
				var kind := "ramp" if ramp else ("main" if wide.size() >= 2 else ("mouth_edge" if edge else "mouth"))
				hits[kind] += 1
	var out: Dictionary[String, float] = {}
	for kind: String in hits:
		out[kind] = PI * reach * reach * float(hits[kind]) / maxf(1.0, float(count))
	return out


## Kerbs, footpath slabs, country kerb blocks and medians over another road's drawn carriageway
## (G-1907), every chunk of the tile with a main road: the runs as the chunk builder makes them, cut by
## `GroundMeshes.clear_runs` when the kerb rules are on (medians are not cut: measured only). Counts
## `over_<kind>_runs`, `over_<kind>_m2`, and `<kind>_runs` for the total drawn.
func _kerbs(source: RegionalWorldSource, layout: CityLayout, rect: Rect2, r: RoadAuditProbe.Report) -> void:
	for cell: Vector2i in layout.spans:
		var size := layout.chunk_size
		var square := Rect2(source.get_grid_origin() + Vector2(cell) * size, Vector2(size, size))
		if not rect.encloses(square):
			continue
		var has_main := false
		for span: CityLayout.RoadSpan in layout.spans_in(cell):
			has_main = has_main or span.road.is_main()
		if not has_main:
			continue
		var chunk := source.read_chunk(cell)
		var rural := chunk.ok() and chunk.buildings.size() < RoadDetail.RURAL_BUILDINGS
		var runs := RoadAuditProbe.street_runs(layout, cell, square, rural)
		var all: Array[StreetFurniture.KerbRun] = []
		for kind: String in runs:
			all.append_array(runs[kind])
		if all.is_empty():
			continue
		var box := GroundMeshes.runs_box(all)
		var near := RoadAuditProbe.carriage_boxes(layout, box)
		var keep: GroundMeshes.Carriage = null
		if GroundMeshes.kerb_rules:
			# With the chunk's own wedge fills, as `GroundMeshes.build` passes them.
			var fills: Array[RoadJoints.Fill] = RoadJoints.for_square(layout, square, false).fills if GroundMeshes.joint_rules else ([] as Array[RoadJoints.Fill])
			keep = GroundMeshes.Carriage.near(layout, box, fills)
		for kind: String in runs:
			var list: Array[StreetFurniture.KerbRun] = []
			list.assign(runs[kind])
			if keep != null and kind != "median":
				list = GroundMeshes.clear_runs(list, keep)
			for run in list:
				r.add(kind + "_runs")
				var o := RoadAuditProbe.run_over_carriageway(layout, run, near)
				if o.x >= 0.1:
					r.add("over_%s_runs" % kind)
					r.add("over_%s_m2" % kind, o.x)
					r.note("over_" + kind, o.x, Vector2(o.y, o.z), "%s of road %d, %.1f m2 over a carriageway" % [kind, run.road_id, o.x])


## Roundabout rings (pieces joined at shared nodes): how many, how many have a gap at a joint or a
## lane-paint break, and how many islands are bare (nothing drawn at the ring's centre).
func _rings(layout: CityLayout, rect: Rect2, nodes: Array[RoadAuditProbe.Node_], r: RoadAuditProbe.Report) -> void:
	var parent: Dictionary[int, int] = {}
	var ring_roads: Array[int] = []
	for ri in layout.roads.size():
		if layout.roads[ri].roundabout and RoadAuditProbe.drivable(layout.roads[ri]):
			ring_roads.append(ri)
			parent[ri] = ri
	if ring_roads.is_empty():
		return
	var at: Dictionary[int, int] = {}
	for ri in ring_roads:
		for p: Vector2 in [layout.roads[ri].points[0], layout.roads[ri].points[layout.roads[ri].points.size() - 1]]:
			var key := CityLayout.node_key(p)
			if at.has(key):
				_union(parent, at[key], ri)
			else:
				at[key] = ri
	var groups: Dictionary[int, Array] = {}
	for ri in ring_roads:
		var root := _root(parent, ri)
		if not groups.has(root):
			groups[root] = []
		(groups[root] as Array).append(ri)
	var islands := RoadJoints.islands(layout, rect)
	var gap_at: Dictionary[int, float] = {}
	for nd in nodes:
		if nd.roundabout:
			gap_at[nd.key] = nd.gap
	for root: int in groups:
		var list: Array = groups[root]
		var c := Vector2.ZERO
		var n := 0
		var width := 0.0
		for ri: int in list:
			for p in layout.roads[ri].points:
				c += p
				n += 1
			width = maxf(width, layout.roads[ri].width)
		c /= maxf(1.0, n)
		if not rect.has_point(c):
			continue
		r.add("rings")
		var radius := 0.0
		for ri: int in list:
			for p in layout.roads[ri].points:
				radius += p.distance_to(c)
		radius /= maxf(1.0, n)
		var gaps := 0.0
		for ri: int in list:
			for p: Vector2 in [layout.roads[ri].points[0], layout.roads[ri].points[layout.roads[ri].points.size() - 1]]:
				gaps += float(gap_at.get(CityLayout.node_key(p), 0.0))
		if gaps >= RoadAuditProbe.GAP_VISIBLE:
			r.add("rings_with_gaps")
			r.note("ring_gap", gaps, c, "ring r=%.0f m, %d pieces, w=%.1f" % [radius, list.size(), width])
		if radius > width / 2.0 + 2.0:
			# An island is drawn when the joint rules find one round this centre (G-1901).
			var drawn := false
			if GroundMeshes.joint_rules:
				for isl in islands:
					drawn = drawn or isl.centre.distance_to(c) < 3.0
			r.add("ring_islands_drawn" if drawn else "ring_islands_bare")
		r.note("ring", radius, c, "ring r=%.0f m, %d pieces, w=%.1f, joint gaps %.1f m2" % [radius, list.size(), width, gaps])


func _union(parent: Dictionary[int, int], a: int, b: int) -> void:
	var ra := _root(parent, a)
	var rb := _root(parent, b)
	if ra != rb:
		parent[ra] = rb


func _root(parent: Dictionary[int, int], x: int) -> int:
	var y := x
	while parent[y] != y:
		y = parent[y]
	return y


## Zebras of the tile: the infrastructure spots (mapped, and the build's rule at mapped signals) and
## the road-detail rule's crossings at every main-road junction (non-rural chunks), with their faults.
func _zebras(source: RegionalWorldSource, layout: CityLayout, rect: Rect2, r: RoadAuditProbe.Report) -> void:
	var by_id: Dictionary[int, Road] = {}
	for road in layout.roads:
		by_id[road.id] = road
	var all: Array[Array] = []  # [position, dir, width, road, source]
	var main_m := 0.0
	for cell: Vector2i in layout.spans:
		var size := layout.chunk_size
		var square := Rect2(source.get_grid_origin() + Vector2(cell) * size, Vector2(size, size))
		if not rect.encloses(square):
			continue
		var spots: Array = layout.spots_in(cell)
		for sp: WorldSpot in spots:
			if not sp.is_zebra():
				continue
			all.append([sp.position, sp.direction(), sp.width, by_id.get(sp.road_id), "mapped" if sp.mapped else "rule_spot"])
		var rural_known := false
		var rural := false
		for span: CityLayout.RoadSpan in layout.spans_in(cell):
			var road := span.road
			if road.is_main():
				for i in range(span.start, span.end):
					main_m += road.points[i].distance_to(road.points[i + 1])
			var style := RoadStyle.of(road)
			if style.klass != RoadStyle.ARTERIAL or road.tunnel:
				continue
			var crossings := RoadDetail.crossings_on(layout, span, square, spots)
			if crossings.is_empty():
				continue
			if not rural_known:
				rural_known = true
				var chunk := source.read_chunk(cell)
				rural = chunk.ok() and chunk.buildings.size() < RoadDetail.RURAL_BUILDINGS
			if rural:
				continue
			for c in crossings:
				all.append([c.position, c.dir, c.width, road, "detail_rule"])
	r.add("main_road_km", main_m / 1000.0)
	var seen: Dictionary[Vector2i, Array] = {}
	for z: Array in all:
		var p: Vector2 = z[0]
		var dir: Vector2 = z[1]
		var width: float = z[2]
		var road: Road = z[3]
		var src: String = z[4]
		r.add("zebra_all")
		r.add("zebra_" + src)
		var own := road.id if road != null else -1
		var across := Vector2(-dir.y, dir.x)
		var in_box := false
		for s: float in [-1.0, 1.0]:
			for t: float in [-1.0, 1.0]:
				var q := p + dir * s * 1.5 + across * t * maxf(0.5, width / 2.0 - 0.5)
				in_box = in_box or RoadAuditProbe.on_ground_carriageway(layout, q, own, 0.3)
		if in_box:
			r.add("zebra_in_box")
			r.add("zebra_in_box_" + src)
			r.note("zebra_in_box", width, p, "%s on %s" % [src, road.name if road != null else "?"])
		if road != null:
			var best := INF
			var seg := 0
			for i in road.points.size() - 1:
				var d := Geometry2D.get_closest_point_to_segment(p, road.points[i], road.points[i + 1]).distance_to(p)
				if d < best:
					best = d
					seg = i
			if road.is_raised() and road.height_at(seg, 0.5) > 0.05:
				r.add("zebra_raised")
				r.note("zebra_raised", road.height_at(seg, 0.5), p, "%s on %s" % [src, road.name])
			if road.kind == &"service" or road.width < 6.0:
				r.add("zebra_minor_road")
		var cell := Vector2i(floori(p.x / 8.0), floori(p.y / 8.0))
		var dup := false
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				for q: Vector2 in seen.get(cell + Vector2i(dx, dz), []):
					dup = dup or q.distance_to(p) < 6.0
		if dup:
			r.add("zebra_duplicate")
		if not seen.has(cell):
			seen[cell] = []
		(seen[cell] as Array).append(p)


## Trees whose foliage hangs over a carriageway below CLEAR_HEIGHT, or whose trunk stands within
## TRUNK_MARGIN of its edge, from full chunk builds round the reference places.
func _trees(kit: ChunkBuilder.Kit, worst_n: int) -> void:
	var low: Dictionary[StringName, PackedVector3Array] = {}
	for species: StringName in TreeSpecies.IDS:
		var kind := TreeSpecies.kind_of(species)
		if kind != TreeSpecies.TREE and kind != TreeSpecies.PALM and kind != TreeSpecies.DEAD:
			continue
		var b := kit.trees.models.builder(species, 0)
		var keep := PackedVector3Array()
		var trunk := TreeSpecies.number(species, "trunk") * 1.6
		for v in b.positions:
			if v.y < CLEAR_HEIGHT / 0.55 and Vector2(v.x, v.z).length() > trunk:
				keep.append(v)
		low[species] = keep
	var rep := RoadAuditProbe.Report.new()
	for place: String in PLACES:
		var at := PLACES[place]
		var centre := kit.source.cell_at(at)
		var counts := {"trees": 0, "over": 0, "trunk": 0, "palms": 0, "rain": 0, "young": 0, "crown_box": 0, "rain_box": 0}
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				var cell := centre + Vector2i(dx, dz)
				var b := ChunkBuilder.build(kit, cell)
				if b.error != "":
					continue
				var layout := kit.layouts.layout_for(cell)
				# Junction boxes and roundabout rings round the chunk, as the rule of G-1908 defines them
				# (measured whether the rule is on or off).
				var jctx := TreePlan.Context.new()
				jctx.layout = layout
				jctx.square = Rect2(kit.source.get_grid_origin() + Vector2(cell) * layout.chunk_size, Vector2(layout.chunk_size, layout.chunk_size))
				for s in b.spots:
					if not low.has(s.species):
						continue
					counts["trees"] = int(counts["trees"]) + 1
					if TreeSpecies.kind_of(s.species) == TreeSpecies.PALM:
						counts["palms"] = int(counts["palms"]) + 1
					if s.species == TreeSpecies.RAIN:
						counts["rain"] = int(counts["rain"]) + 1
					if s.scale < 0.6:
						counts["young"] = int(counts["young"]) + 1
					if TreeSpecies.kind_of(s.species) == TreeSpecies.TREE:
						var crown := TreeSpecies.number(s.species, "width") / 2.0 * s.scale
						var room := TreePlan.junction_room(jctx, s.position)
						if room < crown - 0.05:
							counts["crown_box"] = int(counts["crown_box"]) + 1
							if s.species == TreeSpecies.RAIN:
								counts["rain_box"] = int(counts["rain_box"]) + 1
							rep.note("crown_box", crown - room, s.position, "%s %s scale %.2f: crown %.1f m, %.1f m from a junction box or ring" % [place, s.species, s.scale, crown, room])
					var edge := RoadAuditProbe.edge_distance(layout, s.position, -1)
					if edge < TRUNK_MARGIN:
						counts["trunk"] = int(counts["trunk"]) + 1
						rep.note("trunk", TRUNK_MARGIN - edge, s.position, "%s %s trunk %.2f m from the edge" % [place, s.species, edge])
					var reach := TreeSpecies.number(s.species, "width") * 0.6 * s.scale + 2.0
					if edge > reach:
						continue
					var basis := Basis(Vector3.UP, s.yaw)
					if s.lean > 0.001 and s.lean_dir.length_squared() > 0.0:
						var d := Vector3(s.lean_dir.x, 0.0, s.lean_dir.y).normalized()
						basis = Basis(Vector3.UP.cross(d).normalized(), s.lean) * basis
					basis = basis.scaled(Vector3(s.scale, s.scale, s.scale))
					var over := 0
					var lowest := INF
					for v in low[s.species]:
						var w := basis * v
						if w.y >= CLEAR_HEIGHT:
							continue
						var q := s.position + Vector2(w.x, w.z)
						if RoadAuditProbe.on_ground_carriageway(layout, q, -1, 0.0):
							over += 1
							lowest = minf(lowest, w.y)
					if over > 0:
						counts["over"] = int(counts["over"]) + 1
						rep.note("tree_over", CLEAR_HEIGHT - lowest + over / 100.0, s.position, "%s %s scale %.2f lean %.2f: %d points over the road, lowest %.1f m" % [place, s.species, s.scale, s.lean, over, lowest])
				CityTestKit.free_build(b)
		print("road_audit trees %s: %d trees (%d palms, %d rain trees, %d young), %d with foliage over a carriageway below %.1f m, %d trunks within %.2f m of the edge, %d crowns over a junction box or ring (%d rain trees)" % [place, counts["trees"], counts["palms"], counts["rain"], counts["young"], counts["over"], CLEAR_HEIGHT, counts["trunk"], TRUNK_MARGIN, counts["crown_box"], counts["rain_box"]])
		rep.add("trees", counts["trees"])
		rep.add("palms", counts["palms"])
		rep.add("rain", counts["rain"])
		rep.add("young", counts["young"])
		rep.add("crown_box", counts["crown_box"])
		rep.add("rain_box", counts["rain_box"])
		rep.add("trees_over", counts["over"])
		rep.add("trunks_close", counts["trunk"])
	print("road_audit trees ALL: %d trees (%d palms, %d rain trees, %d young), %d over the carriageway below %.1f m, %d trunks too close, %d crowns over a junction box or ring (%d rain trees)" % [int(rep.n.get("trees", 0.0)), int(rep.n.get("palms", 0.0)), int(rep.n.get("rain", 0.0)), int(rep.n.get("young", 0.0)), int(rep.n.get("trees_over", 0.0)), CLEAR_HEIGHT, int(rep.n.get("trunks_close", 0.0)), int(rep.n.get("crown_box", 0.0)), int(rep.n.get("rain_box", 0.0))])
	for k: String in ["tree_over", "trunk", "crown_box"]:
		for e: Array in rep.top(k, worst_n):
			print("road_audit worst %s %.2f at (%.1f, %.1f): %s" % [k, float(e[0]), (e[1] as Vector2).x, (e[1] as Vector2).y, e[2]])


func _print(t: RoadAuditProbe.Report, worst_n: int) -> void:
	var keys := t.n.keys()
	keys.sort()
	var line := PackedStringArray()
	for k: String in keys:
		var v: float = t.n[k]
		line.append("%s=%s" % [k, ("%.1f" % v) if absf(v - roundf(v)) > 0.01 else str(int(v))])
	print("road_audit ALL " + " ".join(line))
	for k: String in ["gap", "short_end", "dead_end", "step", "notch", "paint_break", "paint_in_box", "paint_in_box_main", "paint_in_box_ramp", "paint_in_box_mouth", "ring_gap", "ring", "zebra_in_box", "zebra_raised", "over_kerb", "over_footpath", "over_block", "over_median"]:
		for e: Array in t.top(k, worst_n):
			print("road_audit worst %s %.2f at (%.1f, %.1f): %s" % [k, float(e[0]), (e[1] as Vector2).x, (e[1] as Vector2).y, e[2]])
