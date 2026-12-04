extends TestCase
## Kurinji Hill's data (G-890): the ghat road the Blender script wrote. Steep (8 % straights) but
## drivable: flatter, widened hairpins a bus can turn in, level at the foot where it meets the mapped
## road and at the view point, 14 numbered bends, and the hill inside its forest area.

var hill: HillData


func before_each() -> void:
	hill = HillData.load_file()


func test_the_file_loads() -> bool:
	assert_true(hill != null, "data/hill/kurinji_hill.json loads")
	if hill == null:
		return true
	assert_true(ResourceLoader.exists(hill.model_path), "its model exists (%s)" % hill.model_path)
	assert_true(hill.length() > 4000.0, "a long climb (%.0f m)" % hill.length())
	assert_true(hill.top > 300.0, "rises over 300 m above the plain (%.0f m)" % hill.top)
	assert_eq(hill.hairpin_count(), 14, "fourteen hairpin bends")
	assert_eq(hill.plates.size(), 14, "a number plate before every bend")
	assert_true(hill.trees.size() > 500, "the slopes are wooded (%d trees)" % hill.trees.size())
	return true


func test_grades_are_steep_but_drivable() -> bool:
	var steepest := 0.0
	var steepest_bend := 0.0
	var climbing := 0
	# Over 10 m: the file keeps heights to the centimetre.
	for i in range(5, hill.points.size()):
		var run := hill.along[i] - hill.along[i - 5]
		if run < 2.5:
			continue
		var g := (hill.points[i].y - hill.points[i - 5].y) / run
		check(g >= -0.001, "the road only climbs from the foot (%.3f at %.0f m)" % [g, hill.along[i]])
		steepest = maxf(steepest, g)
		if hill.bend[i] > 0 and hill.bend[i - 5] > 0:
			steepest_bend = maxf(steepest_bend, g)
		if g > 0.075:
			climbing += 1
	assert_true(steepest > 0.075 and steepest < 0.0815, "straights at 8 %% (steepest %.3f)" % steepest)
	assert_true(steepest_bend < 0.07, "bends flatter than straights (%.3f)" % steepest_bend)
	assert_true(climbing * hill.step > 2500.0, "most of the road climbs at 8 %% (%.0f m)" % (climbing * hill.step))
	return true


func test_level_at_the_foot_and_the_top() -> bool:
	assert_near(hill.point_at(0.0).y, 0.0, 0.01, "the junction is on the plain")
	assert_true(hill.point_at(150.0).y < 0.05, "the first 150 m are level (%.2f m)" % hill.point_at(150.0).y)
	var end := hill.length()
	assert_near(hill.point_at(end).y, hill.point_at(end - 10.0).y, 0.15, "level at the view point")
	assert_near(hill.point_at(end).y, hill.summit.y, 0.2, "the road ends on the view point's pad")
	return true


func test_hairpins_are_tight_wide_and_numbered_in_order() -> bool:
	var last_s := -1.0
	for i in hill.hairpins.size():
		var h := hill.hairpins[i]
		assert_eq(int(h["number"]), i + 1, "bend %d is numbered in order up the hill" % (i + 1))
		var s := float(h["s"])
		check(s > last_s, "bend %d comes after bend %d" % [i + 1, i])
		last_s = s
		var k := hill.curvature_at(s)
		check(k > 1.0 / 20.0 and k < 1.0 / 12.0, "bend %d has a radius of 12-20 m (%.1f m)" % [i + 1, 1.0 / maxf(k, 1e-6)])
		check(hill.half_width_at(s) > 5.5, "bend %d is widened (%.1f m half width)" % [i + 1, hill.half_width_at(s)])
		check(hill.bend_at(s) == i + 1, "the road knows it is on bend %d" % (i + 1))
	return true


func test_the_road_is_smooth() -> bool:
	for i in range(1, hill.points.size() - 1):
		var a := Vector2(hill.points[i].x - hill.points[i - 1].x, hill.points[i].z - hill.points[i - 1].z)
		var b := Vector2(hill.points[i + 1].x - hill.points[i].x, hill.points[i + 1].z - hill.points[i].z)
		if a.length() < 0.5 or b.length() < 0.5:
			continue
		check(absf(a.angle_to(b)) < deg_to_rad(12.0), "no kink at %.0f m (%.1f deg)" % [hill.along[i], rad_to_deg(absf(a.angle_to(b)))])
	return true


func test_left_lane_and_world_placement() -> bool:
	# India drives on the left: climbing north, the left lane is west of the centre line.
	var s := 600.0
	var c := hill.point_at(s)
	var up := hill.lane_point(s, 1)
	var down := hill.lane_point(s, -1)
	var h := hill.heading_at(s)
	var right := Vector2(-h.y, h.x)
	assert_true(Vector2(up.x - c.x, up.z - c.z).dot(right) < -1.0, "climbing traffic keeps left")
	assert_true(Vector2(down.x - c.x, down.z - c.z).dot(right) > 1.0, "coming down keeps to its own left")
	var j := hill.to_world(hill.junction)
	assert_vec_near(j, Vector2(-5268.0, 29400.0), 1.0, "the foot road leaves the Medavakkam-Mambakkam road")
	assert_true(hill.covers(hill.to_world(Vector2(hill.summit.x, hill.summit.z))), "the view point is inside the hill's area")
	assert_false(hill.covers(Vector2(0, 0)), "the city centre is not")
	var n := hill.nearest(Vector2(c.x + 2.0, c.z))
	assert_near(n.x, s, 3.0, "nearest() finds the place along the road")
	assert_true(n.y < 2.5, "and how far off the centre line it is")
	return true


## G-895: the city's animals wander zones of gentle ground, their feet on the zone's height grid.
func test_the_herds_have_zones_with_their_ground() -> bool:
	assert_eq(hill.zones.size(), 5, "meadow, glade, goat slope, falls bay, view point")
	var ids := {}
	for z in hill.zones:
		assert_true(z.walk.size() >= 12, "%s has room to walk" % z.name)
		for row in z.herd:
			ids[row[0]] = true
			assert_true(AnimalModels.available(row[0]), "%s is one of the city's animals" % row[0])
		if z.n > 0:
			assert_eq(z.heights.size(), z.n * z.n, "%s has its height grid" % z.name)
			# The grid's middle is the zone's own height (the centre the search found).
			assert_true(absf(z.height_at(z.centre) - z.y) < 0.05, "%s grid matches its centre" % z.name)
			var p := z.walk[z.walk.size() / 2]
			assert_true(absf(z.height_at(p) - z.height_at(p + Vector2(0.1, 0.0))) < 0.2, "%s ground is smooth" % z.name)
		else:
			assert_eq(z.height_at(z.walk[0]), z.y, "%s is flat paving" % z.name)
	for id: String in ["zebu_bull", "cow_white", "buffalo", "goat_brown", "goat_white", "hen", "street_dog", "beach_pony", "pet_dog", "cat_black"]:
		assert_true(ids.has(id), "%s lives on the hill" % id)
	return true


func test_the_view_point_looks_over_the_bends() -> bool:
	var out := hill.view_dir()
	assert_true(absf(out.length() - 1.0) < 0.001 and out.y == 0.0, "level")
	# Most bends lie ahead of the view point.
	var ahead := 0
	for h in hill.hairpins:
		var c := h["centre"] as Vector2
		if Vector2(out.x, out.z).dot(c - Vector2(hill.summit.x, hill.summit.z)) > 0.0:
			ahead += 1
	assert_true(ahead >= 10, "%d of 14 bends ahead" % ahead)
	return true
