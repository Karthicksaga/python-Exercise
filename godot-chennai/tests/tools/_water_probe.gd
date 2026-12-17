extends SceneTree
## Scratch probe (water work, 18 Dec): waterways, water areas and bridges near a point.
##   godot --headless --script res://tests/tools/_water_probe.gd -- --at=6200,1100 --r=600


func _initialize() -> void:
	var at := Vector2(6200, 1100)
	var r := 600.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--at="):
			var p := a.trim_prefix("--at=").split(",")
			at = Vector2(p[0].to_float(), p[1].to_float())
		if a.begins_with("--r="):
			r = a.trim_prefix("--r=").to_float()
	var src := RegionalWorldSource.new()
	print("open: ", src.open())
	var seen := {}
	for cell in src.chunks_near(at, r):
		var tile := src.tile_of(cell)
		if seen.has(tile):
			continue
		seen[tile] = true
		var infra := src.tile_infra(tile)
		if infra == null or not infra.ok():
			continue
		for w in infra.waterways:
			var near := INF
			for p in w.points:
				near = minf(near, p.distance_to(at))
			if near < r:
				print("waterway id=%d kind=%s width=%.1f tunnel=%s pts=%d near=%.0f first=%s last=%s" % [w.id, w.kind, w.width, w.tunnel, w.points.size(), near, w.points[0], w.points[w.points.size() - 1]])
	var areas := 0
	for cell in src.chunks_near(at, r):
		var c := src.read_chunk(cell)
		if c == null:
			continue
		for a in c.areas:
			if GroundMeshes.is_water(a.kind):
				areas += 1
				var lo := Vector2(INF, INF)
				var hi := -lo
				for v in a.outline:
					lo = lo.min(v)
					hi = hi.max(v)
				print("area cell=%s kind=%s name=%s box=%s..%s n=%d" % [cell, a.kind, a.name, lo, hi, a.outline.size()])
	for road in src.roads_near(at, r):
		if road.bridge or road.is_raised() or road.layer != 0:
			print("road id=%d kind=%s name=%s bridge=%s raised=%s layer=%d a=%s b=%s maxh=%.1f" % [road.id, road.kind, road.name, road.bridge, road.is_raised(), road.layer, road.points[0], road.points[road.points.size() - 1], _maxh(road)])
	quit(0)


func _maxh(road: Road) -> float:
	var m := 0.0
	for h in road.heights:
		m = maxf(m, h)
	return m
