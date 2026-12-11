extends TestCase
## Viewpoints (owner request, 10 Dec 2026): the tall landmarks the player can climb, read from the
## landmark specs: platform height at 80 percent clamped 12..60 m, CLIMB within 6 m of the footprint
## edge, the stand point on the disc, and the layer's offer rules.


func _sites() -> Array[Viewpoints.Site]:
	return Viewpoints.sites(LandmarkSpec.load_all())


func _site(id: String) -> Viewpoints.Site:
	for s in _sites():
		if s.id == id:
			return s
	return null


func test_the_five_tall_landmarks_are_sites() -> bool:
	for id in Viewpoints.TALL_PART:
		assert_true(_site(id) != null, "%s is a viewpoint" % id)
	return true


func test_platform_height_is_80_percent_clamped() -> bool:
	assert_near(Viewpoints.platform_height(45.72), 36.576, 0.001, "lighthouse")
	assert_near(Viewpoints.platform_height(10.0), 12.0, 0.001, "low structures clamp up")
	assert_near(Viewpoints.platform_height(200.0), 60.0, 0.001, "high ones clamp down")
	assert_near(_site("chennai-lighthouse").platform_height(), 36.576, 0.01, "lighthouse from its spec")
	return true


func test_edge_distance_and_reach() -> bool:
	var ring := PackedVector2Array([Vector2(0, 0), Vector2(10, 0), Vector2(10, 10), Vector2(0, 10)])
	assert_near(Viewpoints.edge_distance(ring, Vector2(5, 5)), 0.0, 0.001, "inside")
	assert_near(Viewpoints.edge_distance(ring, Vector2(15, 5)), 5.0, 0.001, "5 m out")
	var s := _site("anna-nagar-tower")
	var out := s.centre + Vector2(s.radius + 30.0, 0.0)
	assert_true(Viewpoints.nearest([s] as Array[Viewpoints.Site], out) == null, "far away: no offer")
	assert_true(Viewpoints.nearest([s] as Array[Viewpoints.Site], s.centre) == s, "at the base: offer")
	return true


func test_stand_point_is_on_the_disc_on_the_side_they_came_from() -> bool:
	var s := _site("chennai-lighthouse")
	var from := s.centre + Vector2(0.0, 20.0)
	var at := s.stand_point(from)
	assert_near(at.distance_to(s.centre), s.radius * Viewpoints.STAND_SHARE, 0.001, "on the disc")
	assert_true(at.y > s.centre.y, "on the near side")
	assert_true(s.radius >= Viewpoints.RADIUS_MIN and s.radius <= Viewpoints.RADIUS_MAX, "radius in range")
	return true


func test_no_site_is_left_without_a_name() -> bool:
	for s in _sites():
		assert_true(s.name_en != "", "%s has a name" % s.id)
	return true
