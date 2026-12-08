extends TestCase
## 6 Dec 2026 bug list item 2 ("the lands are not properly added"): beside the town arterials the
## footpath was a fixed width, then a strip of dust verge, then bare earth up to the building fronts:
## flat brown plots with hard seams in front of every shop and house. `RoadDetail.forecourts_for`
## paves from a footpath's back edge to the wall behind it (within `FORECOURT_MAX`), drawn by
## `GroundMeshes.forecourts`.


func _straight_footpath() -> StreetFurniture.KerbRun:
	var run := StreetFurniture.KerbRun.new()
	run.inner = PackedVector2Array([Vector2(0, 0), Vector2(20, 0)])
	run.outer = PackedVector2Array([Vector2(0, 2), Vector2(20, 2)])
	run.along = PackedFloat64Array([0.0, 20.0])
	return run


func _house(x: float, z: float, w: float, d: float) -> Building:
	var b := Building.new()
	b.outline = PackedVector2Array([Vector2(x, z), Vector2(x + w, z), Vector2(x + w, z + d), Vector2(x, z + d)])
	b.height = 7.0
	return b


func test_the_gap_to_a_wall_is_paved_and_open_ground_is_not() -> bool:
	var houses: Array[Building] = [_house(0.0, 6.0, 9.0, 8.0)]
	var runs := RoadDetail.forecourts_for([_straight_footpath()] as Array[StreetFurniture.KerbRun], houses, StreetFurniture.building_boxes(houses))
	assert_eq(runs.size(), 1, "one forecourt, in front of the house only")
	if runs.is_empty():
		return true
	var r := runs[0]
	for i in r.inner.size():
		assert_true(absf(r.outer[i].y - (6.0 - RoadDetail.FORECOURT_GAP)) < 0.001, "paved up to the wall (%s)" % r.outer[i])
		assert_true(r.inner[i].x <= 9.0 + 0.001, "not past the house's end (%s)" % r.inner[i])
	return true


func test_no_forecourt_when_the_wall_is_out_of_reach() -> bool:
	var houses: Array[Building] = [_house(0.0, 2.0 + RoadDetail.FORECOURT_MAX + 1.0, 9.0, 8.0)]
	var runs := RoadDetail.forecourts_for([_straight_footpath()] as Array[StreetFurniture.KerbRun], houses, StreetFurniture.building_boxes(houses))
	assert_true(runs.is_empty(), "open ground stays open")
	return true


## Round the game's start in Anna Nagar (the owner's screenshots): footpath points (every metre of its
## back edge, not the last metre of a frontage) with a wall within reach behind them have paving half
## way to that wall (97 %), at the forecourt's own height; before
## the fix none had.
func test_frontages_round_the_start_are_paved() -> bool:
	var kit := CityTestKit.regional_kit()
	var cells: Dictionary[Vector2i, bool] = {}
	for x in range(-150, 180, 60):
		for z in range(-120, 220, 60):
			cells[kit.source.cell_at(Vector2(x, z))] = true
	var fronts := 0
	var paved := 0
	var forecourt_area := 0.0
	for cell in cells:
		var chunk := kit.source.read_chunk(cell)
		if not chunk.ok():
			continue
		kit.source.apply_fusion(chunk)
		chunk.buildings = BuildingOverlap.drop_overlaps(chunk.buildings)
		var layout := kit.layouts.layout_for(cell)
		var size := layout.chunk_size
		var square := Rect2(kit.source.get_grid_origin() + Vector2(cell) * size, Vector2(size, size))
		var furniture := StreetFurniture.for_chunk(layout, chunk, cell)
		var plan := RoadDetail.for_chunk(layout, chunk, cell, square, furniture, 2)
		var ground := GroundMeshes.new()
		ground.origin = ChunkBuilder.centre_of(kit.source, cell)
		ground.forecourts(plan.forecourts)
		var boxes := StreetFurniture.building_boxes(chunk.buildings)
		for i in ground.tops.size():
			forecourt_area += BuildingOverlap.area(ground.tops[i])
		for fp in plan.footpaths:
			for k in fp.outer.size() - 1:
				# Every metre along the footpath's back edge.
				var steps := maxi(1, floori(fp.outer[k].distance_to(fp.outer[k + 1])))
				for st in steps:
					var t := (float(st) + 0.5) / float(steps)
					var p := fp.outer[k].lerp(fp.outer[k + 1], t)
					var n := (fp.outer[k] - fp.inner[k]).normalized().lerp((fp.outer[k + 1] - fp.inner[k + 1]).normalized(), t).normalized()
					var d := RoadDetail.wall_behind(p, n, chunk.buildings, boxes, RoadDetail.FORECOURT_MAX)
					if d < 1.0:
						continue
					# Inside a frontage, not at its last metre (a run ends between two samples there).
					var along := (fp.outer[k + 1] - fp.outer[k]).normalized()
					if RoadDetail.wall_behind(p - along, n, chunk.buildings, boxes, RoadDetail.FORECOURT_MAX) < 1.0 or RoadDetail.wall_behind(p + along, n, chunk.buildings, boxes, RoadDetail.FORECOURT_MAX) < 1.0:
						continue
					fronts += 1
					var mid := p + n * d * 0.5
					for i in ground.tops.size():
						if Geometry2D.is_point_in_polygon(mid, ground.tops[i]):
							assert_true(absf(ground.top_ys[i] - GroundMeshes.Y_FORECOURT) < 0.0001, "drawn at the forecourt's height")
							paved += 1
							break
	print("    frontages round the start: %d of %d footpath points with a wall behind are paved; %.0f m2 of forecourt" % [paved, fronts, forecourt_area])
	assert_true(fronts > 50, "footpaths with buildings behind them round the start (%d)" % fronts)
	assert_true(float(paved) >= 0.97 * float(fronts), "the ground between the footpath and the wall is paved (%d of %d)" % [paved, fronts])
	return true
