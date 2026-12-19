extends SceneTree
## Whole-map audit (19 Dec 2026): every piece of water the map draws (WaterMeshes.gather: ponds, lakes,
## reservoirs and the widened rivers, canals and streams), is it water a swimmer can be in
## (SwimWater.sample in_water)? Headless, reads every chunk.
##   godot --headless --audio-driver Dummy --path . --script res://tests/tools/swim_water_audit.gd

var source: RegionalWorldSource
var layouts: CityLayouts
var rules: CultureData.Swim
var _chunks: Dictionary = {}


func _initialize() -> void:
	_run.call_deferred()


func _chunk(cell: Vector2i) -> ChunkData:
	if _chunks.has(cell):
		return _chunks[cell]
	var c: ChunkData = null
	if source.cells.has(cell):
		var r := source.read_chunk(cell)
		if r.ok():
			c = r
	_chunks[cell] = c
	if _chunks.size() > 400:
		_chunks.clear()
	return c


func _square(cell: Vector2i) -> Rect2:
	var size := source.get_chunk_size()
	return Rect2(source.get_grid_origin() + Vector2(cell) * size, Vector2(size, size))


func _ways(point: Vector2, radius: float) -> Array[WorldWaterway]:
	var out: Array[WorldWaterway] = []
	var cell := source.cell_at(point)
	var reach := ceili(radius / source.get_chunk_size())
	var seen: Dictionary[int, bool] = {}
	for dx in range(-reach, reach + 1):
		for dz in range(-reach, reach + 1):
			var c := cell + Vector2i(dx, dz)
			if not source.cells.has(c):
				continue
			var layout := layouts.layout_for(c)
			if layout == null:
				continue
			for w in layout.water_in(c):
				if not seen.has(w.get_instance_id()):
					seen[w.get_instance_id()] = true
					out.append(w)
	return out


func _areas(point: Vector2, radius: float) -> Array:
	var out: Array = []
	var lo := source.cell_at(point - Vector2(radius, radius))
	var hi := source.cell_at(point + Vector2(radius, radius))
	for cx in range(lo.x, hi.x + 1):
		for cz in range(lo.y, hi.y + 1):
			var c := _chunk(Vector2i(cx, cz))
			if c != null:
				out.append_array(SwimWater.patches_of(c.areas, _square(Vector2i(cx, cz)), rules))
	return out


func _run() -> void:
	await process_frame
	source = RegionalWorldSource.new()
	source.open()
	layouts = CityLayouts.create(source)
	rules = CultureData.load_file().swim
	var water := SwimWater.make(rules, source.get_sea(), _ways, _areas)
	var cells: Array = source.cells.keys()
	cells.sort()
	var pieces := 0
	var points := 0
	var dry := 0
	var by_why: Dictionary = {}
	var rows: PackedStringArray = []
	var done := 0
	for item: Variant in cells:
		var cell: Vector2i = item
		done += 1
		if done % 200 == 0:
			print("[swim] %d / %d cells, pieces %d, points %d, not swimmable %d" % [done, cells.size(), pieces, points, dry])
		var chunk := _chunk(cell)
		if chunk == null:
			continue
		var layout := layouts.layout_for(cell)
		var ways: Array[WorldWaterway] = layout.water_in(cell) if layout != null else ([] as Array[WorldWaterway])
		var square := _square(cell)
		var drawn := WaterMeshes.gather(chunk.areas, ways, square)
		for poly in drawn:
			pieces += 1
			var tris := Geometry2D.triangulate_polygon(poly)
			var best: Array = []
			for t in range(0, tris.size(), 3):
				var a := poly[tris[t]]
				var b := poly[tris[t + 1]]
				var c := poly[tris[t + 2]]
				best.append([absf((b - a).cross(c - a)) * 0.5, (a + b + c) / 3.0])
			best.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) > float(y[0]))
			for k in mini(3, best.size()):
				var p: Vector2 = best[k][1]
				points += 1
				var s := water.sample(p)
				if s != null and s.in_water():
					continue
				dry += 1
				# Which drawn thing is it?
				var why := "unknown"
				for area in chunk.areas:
					if GroundMeshes.is_water(area.kind) and Geometry2D.is_point_in_polygon(p, area.outline):
						why = "area %s %.0f m2" % [area.kind, absf(_area(area.outline))]
						break
				if why == "unknown":
					var bestd := INF
					for w in ways:
						for i in w.points.size() - 1:
							var cpt := Geometry2D.get_closest_point_to_segment(p, w.points[i], w.points[i + 1])
							var dd := cpt.distance_to(p) - w.width * 0.5
							if dd < bestd:
								bestd = dd
								why = "waterway %s %.1f m wide%s, %.1f m from its edge" % [w.kind, w.width, " tunnel" if w.tunnel else "", dd]
				var far := "near" if p.distance_to(Vector2(5000, 3000)) < 15000.0 else "far"
				var key := why.split(" ")[0] + " " + why.split(" ")[1] + " " + far
				by_why[key] = int(by_why.get(key, 0)) + 1
				if rows.size() < 60 and far == "near":
					rows.append("%s at (%.0f, %.0f): %s, sample %s" % [cell, p.x, p.y, why, "none" if s == null else "%s depth %.2f" % [s.kind, s.depth]])
	print("[swim] cells %d, drawn water pieces %d, points %d, not swimmable %d" % [cells.size(), pieces, points, dry])
	print("[swim] by kind: %s" % by_why)
	for r in rows:
		print("[swim] ", r)
	quit()


static func _area(poly: PackedVector2Array) -> float:
	var s := 0.0
	for i in poly.size():
		s += poly[i].cross(poly[(i + 1) % poly.size()])
	return s * 0.5
