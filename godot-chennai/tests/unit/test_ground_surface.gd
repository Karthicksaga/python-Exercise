extends TestCase
## `GroundSurface` (G-530) must answer with the height the ground is actually drawn at: built
## from the real streets round the start (the regional world, with road detail), its answer is
## checked against the ground mesh's own triangles (`MeshProbe`) on a grid of points, and on the
## kinds of place the owner's screenshots showed people floating or sinking: a footpath slab, the
## cut in the slab before a junction, a carriageway, a dust verge.

const GRID := 3.0
## Paint, patches and manholes lie up to this much above the carriageway they are on; a foot on
## a zebra stripe is on the road.
const TOL := 0.035


func test_the_drawn_ground_height_matches_the_ground_mesh() -> bool:
	var kit := CityTestKit.regional_kit()
	var surface := GroundSurface.create(kit.layouts, true)
	var cells: Array[Vector2i] = []
	for x in range(-60, 121, 60):
		for z in range(0, 121, 60):
			var c := kit.source.cell_at(Vector2(x, z))
			if not cells.has(c):
				cells.append(c)
	# A road's ribbon is drawn by the chunk its stretch belongs to and runs on past the square's
	# edge: the truth under a point is the union of the chunk's mesh and its neighbours'.
	var grids: Dictionary[Vector2i, MeshProbe.Grid] = {}
	var built_by: Dictionary[Vector2i, Dictionary] = {}
	for cell in cells:
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				var c := cell + Vector2i(dx, dz)
				if built_by.has(c):
					continue
				var built := _ground(kit, c)
				built_by[c] = built
				if not built.is_empty():
					var g: GroundMeshes = built["ground"]
					grids[c] = MeshProbe.Grid.from_builder(g.mesh, g.origin)
					surface.add_chunk(c, g.tops, g.top_ys, (built["plan"] as RoadDetail.Plan).rural)
	var points := 0
	var worst := 0.0
	var worst_at := Vector2.ZERO
	var off := 0
	var slab_points := 0
	var road_points := 0
	var classes: Dictionary[String, int] = {}
	var examples: Dictionary[String, Vector2] = {}
	for cell in cells:
		var built: Dictionary = built_by[cell]
		if built.is_empty():
			continue
		var square: Rect2 = built["square"]
		var x := square.position.x + 1.0
		while x < square.end.x:
			var z := square.position.y + 1.0
			while z < square.end.y:
				var p := Vector2(x, z)
				var truth := -INF
				for dx in range(-1, 2):
					for dz in range(-1, 2):
						var g: MeshProbe.Grid = grids.get(cell + Vector2i(dx, dz))
						if g != null:
							truth = maxf(truth, g.top_at(p, -0.5, 0.95))
				if truth > -INF:
					var got := surface.height_at(p, 0.0)
					var diff := got - truth
					points += 1
					if absf(diff) > absf(worst):
						worst = diff
						worst_at = p
					if absf(diff) > TOL:
						off += 1
						var cls := "got %.3f truth %.3f" % [got, truth]
						classes[cls] = classes.get(cls, 0) + 1
						if not examples.has(cls):
							examples[cls] = p
					if is_equal_approx(truth, GroundMeshes.FOOT_H):
						slab_points += 1
					elif truth >= GroundMeshes.Y_ROAD - 0.001 and truth < GroundMeshes.FOOT_H:
						road_points += 1
				z += GRID
			x += GRID
	var keys := classes.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return classes[a] > classes[b])
	for key: String in keys.slice(0, 12):
		print("    ground_surface off: %s x%d e.g. %s" % [key, classes[key], examples[key]])
	assert_true(points > 3000, "the streets round the start were sampled (%d points)" % points)
	assert_true(slab_points > 50 and road_points > 500, "footpath slabs (%d) and carriageways (%d) are among them" % [slab_points, road_points])
	assert_true(off <= points / 200, "the answer is within %.0f cm of the drawn ground almost everywhere (%d of %d points off, worst %+.1f cm at %s)" % [TOL * 100.0, off, points, worst * 100.0, worst_at])
	assert_true(absf(worst) < 0.07, "and never off by a kerb's height (worst %+.1f cm at %s)" % [worst * 100.0, worst_at])
	return true


func test_removed_chunks_take_their_patches_with_them() -> bool:
	var layouts := CityTestKit.regional_kit().layouts
	var surface := GroundSurface.create(layouts, true)
	var slab := PackedVector2Array([Vector2(5000, 5000), Vector2(5010, 5000), Vector2(5010, 5002), Vector2(5000, 5002)])
	var tops: Array[PackedVector2Array] = [slab]
	surface.add_chunk(Vector2i(999, 999), tops, PackedFloat32Array([0.12]), false)
	assert_near(surface.height_at(Vector2(5005, 5001)), 0.12, 0.001, "a slab patch lifts the ground")
	assert_near(surface.height_at(Vector2(5005, 5003)), 0.0, 0.001, "not beside it")
	assert_near(surface.height_at(Vector2(5005, 5001), -1.0, 0.5), 0.0, 0.001, "a body too far below it stands on the ground under it")
	surface.remove_chunk(Vector2i(999, 999))
	assert_near(surface.height_at(Vector2(5005, 5001)), 0.0, 0.001, "gone with its chunk")
	assert_eq(surface.patch_count, 0, "no patches left")
	return true


## One chunk's ground as `ChunkBuilder.build` makes it, with its plan and square.
func _ground(kit: ChunkBuilder.Kit, cell: Vector2i) -> Dictionary:
	var chunk := kit.source.read_chunk(cell)
	if not chunk.ok():
		return {}
	kit.source.apply_fusion(chunk)
	var layout := kit.layouts.layout_for(cell)
	var size := layout.chunk_size
	var square := Rect2(kit.source.get_grid_origin() + Vector2(cell) * size, Vector2(size, size))
	var furniture := StreetFurniture.for_chunk(layout, chunk, cell)
	var plan := RoadDetail.for_chunk(layout, chunk, cell, square, furniture, 2)
	if plan.rural:
		furniture.kerbs.clear()
	var ground := GroundMeshes.new()
	ground.origin = ChunkBuilder.centre_of(kit.source, cell)
	ground.build(layout.spans_in(cell), chunk.areas, square, furniture.kerbs, WaterMeshes.gather(chunk.areas, layout.water_in(cell), square), furniture.medians, plan)
	for spot: WorldSpot in layout.spots_in(cell):
		if spot.is_zebra():
			ground.zebra(spot, 0.0)
	return {"ground": ground, "plan": plan, "square": square}
