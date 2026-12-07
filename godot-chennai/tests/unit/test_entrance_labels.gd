extends TestCase
## 6 Dec 2026 bug list item 3 (labels): at the family home the place's "Home" label and the contact's
## "H · Amma and Paati" label were drawn over each other (fixed-size billboards at one height over
## anchors a metre apart). Entrances within `MissionBeacon.LABEL_SHARE` share one label, one name a
## line; entrances further apart keep their own.


func _point(x: float, z: float, label: String) -> Dictionary:
	return {"position": Vector3(x, 0.0, z), "radius": 2.0, "name": label}


func test_near_entrances_share_one_label() -> bool:
	var pts: Array[Dictionary] = [_point(10.0, 5.0, "Home"), _point(11.0, 5.5, "H · Amma and Paati")]
	var texts := MissionBeacon.entrance_labels(pts)
	assert_eq(texts[0], "Home\nH · Amma and Paati", "the home's label carries both names")
	assert_eq(texts[1], "", "the contact a metre away shows no label of its own")
	return true


func test_far_entrances_keep_their_own_labels() -> bool:
	var pts: Array[Dictionary] = [_point(0.0, 0.0, "Home"), _point(MissionBeacon.LABEL_SHARE + 1.0, 0.0, "Tea stall")]
	var texts := MissionBeacon.entrance_labels(pts)
	assert_eq(texts[0], "Home", "own label")
	assert_eq(texts[1], "Tea stall", "own label")
	return true


func test_no_two_shown_labels_are_closer_than_the_share_distance() -> bool:
	# A cluster: three at one door, one further down the street, a nameless ring among them.
	var pts: Array[Dictionary] = [_point(0.0, 0.0, "Home"), _point(2.0, 1.0, "H · Amma and Paati"), _point(1.0, -2.0, ""),
		_point(3.0, 3.0, "Home"), _point(20.0, 0.0, "Shop"), _point(22.0, 0.0, "S · Ravi")]
	var texts := MissionBeacon.entrance_labels(pts)
	for i in pts.size():
		for j in range(i + 1, pts.size()):
			if texts[i] == "" or texts[j] == "":
				continue
			var a: Vector3 = pts[i]["position"]
			var b: Vector3 = pts[j]["position"]
			assert_true(Vector2(a.x - b.x, a.z - b.z).length() >= MissionBeacon.LABEL_SHARE, "labels %d and %d are both shown %s apart" % [i, j, a.distance_to(b)])
	assert_eq(texts[0], "Home\nH · Amma and Paati", "a repeated name is not added twice")
	assert_eq(texts[4], "Shop\nS · Ravi", "the second cluster shares its own label")
	return true
