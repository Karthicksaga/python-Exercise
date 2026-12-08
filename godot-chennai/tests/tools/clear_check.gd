extends SceneTree
## Buildings near a point before and after the clear ways (G-700), with the carriageways near it:
## why a footprint was or was not cut. Headless:
##     godot --headless --path . --script res://tests/tools/clear_check.gd -- X Z [RADIUS]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var p := Vector2(float(args[0]), float(args[1]))
	var radius := float(args[2]) if args.size() > 2 else 12.0
	var kit := CityTestKit.regional_kit()
	var src := kit.source as RegionalWorldSource
	var clear := Clearway.load_default(src.get_grid_origin(), src.get_chunk_size())
	var cell := src.cell_at(p)
	var chunk := src.read_chunk(cell)
	src.apply_fusion(chunk)
	var layout := kit.layouts.layout_for(cell)
	var size := layout.chunk_size
	var square := Rect2(src.get_grid_origin() + Vector2(cell) * size, Vector2(size, size))
	var strips := Clearway.road_strips(layout, Rect2(p, Vector2.ZERO).grow(30.0))
	for s in strips:
		var d := Geometry2D.get_closest_point_to_segment(p, s.a, s.b).distance_to(p)
		if d < 20.0:
			print("clear_check strip %d %s: %.1f m from the point, hard %.2f clear %.2f lift %.2f" % [s.id, s.name, d, s.hard, s.clear, s.lift])
	var near := func(b: Building) -> bool:
		for k in b.outline.size():
			if Geometry2D.get_closest_point_to_segment(p, b.outline[k], b.outline[(k + 1) % b.outline.size()]).distance_to(p) < radius:
				return true
		return Geometry2D.is_point_in_polygon(p, b.outline)
	for b in chunk.buildings:
		if near.call(b):
			var w := Clearway.worst(b, strips)
			var ws: Clearway.Strip = w[1]
			print("clear_check before: building %d %s height %.1f min %.1f source %s: worst intrusion %.2f m into %s" % [b.id, b.kind, b.height, b.min_height, b.fusion_source, float(w[0]), ("%d %s" % [ws.id, ws.name]) if ws != null else "-"])
	var after := clear.clear_chunk(chunk.buildings, layout, square)
	for b in after:
		if near.call(b):
			var w2 := Clearway.worst(b, strips)
			var ws2: Clearway.Strip = w2[1]
			print("clear_check after: building %d height %.1f, %d outline points, worst intrusion %.2f m into %s, outline %s" % [b.id, b.height, b.outline.size(), float(w2[0]), ("%d %s" % [ws2.id, ws2.name]) if ws2 != null else "-", b.outline])
	quit(0)
