extends TestCase
## 6 Dec 2026 bug list item 3: building footprints drawn inside one another. `BuildingOverlap` finds
## the pairs and resolves them on a chunk's footprints (OSM beats other datasets, a duplicate goes,
## a partial overlap is clipped off the smaller).


func _b(x: float, z: float, w: float, d: float, source: StringName = &"osm", id: int = 0) -> Building:
	var b := Building.new()
	b.id = id
	b.outline = PackedVector2Array([Vector2(x, z), Vector2(x + w, z), Vector2(x + w, z + d), Vector2(x, z + d)])
	b.height = 9.0
	b.fusion_source = source
	return b


func test_finds_overlaps_and_not_neighbours() -> bool:
	var list: Array[Building] = [_b(0, 0, 10, 10), _b(5, 5, 10, 10), _b(30, 0, 10, 10), _b(40.0, 0, 10, 10)]
	var found := BuildingOverlap.pairs(list)
	assert_eq(found.size(), 1, "one overlapping pair; touching walls (30..40 and 40..50) are not an overlap")
	assert_true(absf(found[0].z - 25.0) < 0.01, "shared 25 m² (%.2f)" % found[0].z)
	return true


func test_winding_does_not_matter() -> bool:
	var a := _b(0, 0, 10, 10)
	var c := _b(5, 5, 10, 10)
	c.outline.reverse()
	assert_true(absf(BuildingOverlap.shared(a.outline, c.outline) - 25.0) < 0.01, "same shared area either winding")
	return true


func test_osm_beats_other_datasets() -> bool:
	var osm := _b(0, 0, 10, 10, &"osm", 1)
	var other := _b(2, 2, 10, 10, &"microsoft", 2)
	var out := BuildingOverlap.drop_overlaps([other, osm] as Array[Building])
	assert_eq(out.size(), 1, "one left")
	assert_eq(out[0].id, 1, "the OSM footprint")
	return true


func test_a_duplicate_inside_another_goes() -> bool:
	var big := _b(0, 0, 20, 20, &"osm", 1)
	var dup := _b(1, 1, 8, 8, &"osm", 2)
	var out := BuildingOverlap.drop_overlaps([big, dup] as Array[Building])
	assert_eq(out.size(), 1, "the footprint inside the other is dropped")
	assert_eq(out[0].id, 1, "the bigger stays")
	return true


func test_a_partial_overlap_is_clipped_off_the_smaller() -> bool:
	var a := _b(0, 0, 12, 10, &"osm", 1)
	var b := _b(10, 0, 8, 10, &"osm", 2)
	var out := BuildingOverlap.drop_overlaps([a, b] as Array[Building])
	assert_eq(out.size(), 2, "both kept")
	assert_true(absf(BuildingOverlap.area(b.outline) - 60.0) < 0.1, "the smaller lost the 20 m² it shared (%.1f m² left)" % BuildingOverlap.area(b.outline))
	assert_true(BuildingOverlap.pairs(out).is_empty(), "no overlap left")
	return true


func test_stacked_parts_whose_heights_do_not_meet_are_not_overlaps() -> bool:
	var low := _b(0, 0, 10, 10)
	low.height = 4.0
	var high := _b(0, 0, 10, 10)
	high.min_height = 6.0
	high.height = 12.0
	assert_true(BuildingOverlap.pairs([low, high] as Array[Building]).is_empty(), "a part on stilts over another is not an overlap")
	return true
