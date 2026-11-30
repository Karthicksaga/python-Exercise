extends SceneTree
## Buildings on the railway as the game builds the chunks (rule on): over every platform deck, and
## within RAIL_HARD / 6 m / 12 m of a running line, station by station. Headless:
##     godot --headless --path . --script res://tests/tools/rail_clear_audit.gd


func _initialize() -> void:
	var base := CityTestKit.regional_kit()
	var k := ChunkBuilder.Kit.new()
	k.source = base.source
	k.layouts = base.layouts
	k.models = base.models
	k.materials = base.materials
	k.trees = base.trees
	k.signs = base.signs
	k.palettes = base.palettes
	var src := base.source as RegionalWorldSource
	k.clearway = Clearway.load_default(src.get_grid_origin(), src.get_chunk_size())
	var net := RailNetwork.load_file()
	var size := src.get_chunk_size()
	var cells: Dictionary[Vector2i, bool] = {}
	var platforms := StationLayout.platforms(net)
	for p in platforms:
		var half := RailRules.PLATFORM_LENGTH / 2.0
		for q: Vector2 in [p.world(0.0, p.near), p.world(-half, p.near), p.world(half, p.far)]:
			var c := src.cell_at(q)
			for dx in range(-1, 2):
				for dz in range(-1, 2):
					cells[c + Vector2i(dx, dz)] = true
	print("rail_clear_audit: %d platforms, %d chunks" % [platforms.size(), cells.size()])
	var on_deck := 0
	var near := [0, 0, 0]
	var by_station := {}
	var seen := {}
	for cell in cells:
		var chunk := src.read_chunk(cell)
		if not chunk.ok():
			continue
		src.apply_fusion(chunk)
		ChunkBuilder.apply_detail(chunk, cell, src.detail_for(cell), k.palettes, k.signs)
		var layout := k.layouts.layout_for(cell)
		var square := Rect2(src.get_grid_origin() + Vector2(cell) * size, Vector2(size, size))
		for b in k.clearway.clear_chunk(chunk.buildings, layout, square):
			if b.outline.size() < 3 or seen.has(b.id) or b.min_height >= Clearway.HEADROOM:
				continue
			seen[b.id] = true
			var box := Clearway.box_of(b.outline)
			for pad in k.clearway.pads_in(box):
				var a := Clearway.overlap_area(b.outline, pad)
				if a > Clearway.PAD_TOLERANCE:
					on_deck += 1
					print("  DECK building %d at (%.0f, %.0f) overlaps a platform by %.1f m2" % [b.id, box.get_center().x, box.get_center().y, a])
					break
			for s in k.clearway.rail_in(box.grow(12.0)):
				if s.kind != Clearway.RAIL:
					continue
				var d := s.hard - Clearway.intrusion(s, b.outline, box)
				for i in 3:
					if d < [Clearway.RAIL_HARD, 6.0, 12.0][i]:
						near[i] += 1
				if d < 6.0:
					print("  NEAR building %d at (%.0f, %.0f): %.1f m from a running line" % [b.id, box.get_center().x, box.get_center().y, d])
				break
	print("rail_clear_audit: buildings over a platform deck %d; within %.1f m of a line %d, within 6 m %d, within 12 m %d" % [on_deck, Clearway.RAIL_HARD, near[0], near[1], near[2]])
	quit(0)
