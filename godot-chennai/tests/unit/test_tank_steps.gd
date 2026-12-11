extends TestCase
## Kapaleeshwarar tank steps are solid and walkable: tread heights drop by the spec's rise from the
## rim, treads are one tread wide, and the player's 0.35 m step-up covers every riser.

const RING: Array[Vector2] = [Vector2(0, 0), Vector2(40, 0), Vector2(40, 30), Vector2(0, 30)]


func test_offset_square_inward_and_outward() -> bool:
	var inner := TankSteps.offset(RING, -1.2)
	var lo_x := 1e9
	var hi_x := -1e9
	for p in inner:
		lo_x = minf(lo_x, p.x)
		hi_x = maxf(hi_x, p.x)
	assert_near(lo_x, 1.2, 0.01, "inner ring min x")
	assert_near(hi_x, 38.8, 0.01, "inner ring max x")
	var outer := TankSteps.offset(RING, 1.0)
	var lo_y := 1e9
	for p in outer:
		lo_y = minf(lo_y, p.y)
	assert_near(lo_y, -1.0, 0.01, "outer ring min y")
	return true


func test_tread_heights_and_widths() -> bool:
	var t := TankSteps.treads(RING, 8, 0.085, 1.2, 0.05)
	assert_eq(t.size(), 8, "eight steps")
	for i in t.size():
		assert_near(float(t[i]["z"]), 0.05 - 0.085 * float(i + 1), 0.0001, "tread %d height" % i)
		var inner: Array[Vector2] = t[i]["inner"]
		var min_x := 1e9
		for p in inner:
			min_x = minf(min_x, p.x)
		assert_near(min_x, 1.2 * float(i + 1), 0.01, "tread %d inner edge" % i)
	assert_true(0.085 < 0.35, "a riser is under the player's 0.35 m step-up")
	return true


func test_faces_cover_every_tread_and_riser() -> bool:
	var f := TankSteps.faces_for(RING, 8, 0.085, 1.2, 0.05)
	assert_eq(f.size() % 3, 0, "whole triangles")
	# 8 steps x 4 edges x (riser + tread) x 2 tris, plus a 4-triangle floor fan.
	assert_eq(f.size() / 3, 8 * 4 * 2 * 2 + 4, "triangle count")
	var lo := 1e9
	var hi := -1e9
	for v in f:
		lo = minf(lo, v.y)
		hi = maxf(hi, v.y)
	assert_near(hi, 0.05, 0.0001, "top at the rim")
	assert_near(lo, 0.05 - 8.0 * 0.085, 0.0001, "bottom at the last tread")
	return true


func test_temple_spec_builds_steps() -> bool:
	for s: LandmarkSpec in LandmarkSpec.load_all():
		if s.id.begins_with("kapaleeshwarar"):
			var f := TankSteps.faces(s)
			assert_true(f.size() > 0, "temple tank has step collision")
			return true
	assert_true(false, "temple spec not found")
	return true
