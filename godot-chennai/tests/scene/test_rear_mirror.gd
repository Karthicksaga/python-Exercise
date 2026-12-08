extends YardTest
## The driving mirror (owner, 28 Nov 2026, reversing list): a car has one rear-view pane looking
## back from just behind its rear face; a bus has two side mirrors outside its flanks looking back
## along them; panes redraw every few frames as the quality says, and none on Low.

const AT := Vector3(-40, 0, 60)


func _mirror() -> RearMirror:
	var m := RearMirror.new()
	m.size = Vector2(300, 100)
	yard.add_child(m)
	return m


func test_a_car_has_one_rear_view_pane_behind_it() -> bool:
	var car := await spawn(&"hatchback", AT)
	var m := _mirror()
	m.follow(car, 2)
	assert_true(m.visible, "shown while driving")
	assert_eq(m.panes.size(), 1, "one pane")
	var box := car.type.spec.extent()
	var t := car.global_transform.affine_inverse() * m.pane_transform(0)
	assert_true(t.origin.z > box.end.z, "behind the rear face (%.2f, rear %.2f)" % [t.origin.z, box.end.z])
	assert_true(absf(t.origin.x) < 0.01, "on the centre line")
	var look := -t.basis.z
	assert_true(look.z > 0.95, "looking back (%s)" % look)
	assert_true(look.y < 0.0, "a little down")
	assert_true(m.panes[0].rect.flip_h, "shown as a mirror shows it")
	assert_true(m.panes[0].rect.texture == m.panes[0].viewport.get_texture(), "the pane shows its camera")
	await wait_frames(8)
	assert_true(m.redraws >= 3 and m.redraws <= 5, "redrawn every other frame (%d in 8)" % m.redraws)
	assert_true(m.panes[0].camera.global_transform.origin.distance_to(m.pane_transform(0).origin) < 0.5, "the camera follows")
	m.follow(car, 0)
	assert_false(m.visible, "off when the quality says none")
	m.follow(null, 2)
	assert_false(m.visible, "none on foot")
	m.queue_free()
	return true


func test_a_bus_has_two_side_mirrors_along_its_flanks() -> bool:
	var bus := await spawn(&"bus", AT)
	var m := _mirror()
	m.follow(bus, 3)
	assert_eq(m.panes.size(), 2, "two panes")
	var box := bus.type.spec.extent()
	var sides: Array[float] = []
	for i in 2:
		var t := bus.global_transform.affine_inverse() * m.pane_transform(i)
		assert_true(t.origin.x > box.end.x or t.origin.x < box.position.x, "outside the body (x %.2f)" % t.origin.x)
		assert_true(t.origin.z < box.position.z + box.size.z * 0.25, "near the front (z %.2f)" % t.origin.z)
		var look := -t.basis.z
		assert_true(look.z > 0.95, "looking back along the flank (%s)" % look)
		assert_true(signf(look.x) == signf(t.origin.x), "turned a little outward")
		sides.append(signf(t.origin.x))
	assert_true(sides[0] != sides[1], "one each side")
	var r0 := m.panes[0].rect.get_rect()
	var r1 := m.panes[1].rect.get_rect()
	assert_false(r0.intersects(r1), "side by side, not over each other")
	assert_true(r0.end.x <= m.size.x + 0.5 and r1.end.x <= m.size.x + 0.5, "inside the mirror's rect")
	m.queue_free()
	return true


func test_low_quality_has_no_mirror() -> bool:
	assert_eq(int(QualitySettings.values(QualitySettings.LOW)["mirror"]), 0, "none on Low")
	assert_true(int(QualitySettings.values(QualitySettings.MEDIUM)["mirror"]) > 0, "Medium has one")
	assert_true(int(QualitySettings.values(QualitySettings.HIGH)["mirror"]) > 0, "High has one")
	assert_true(int(QualitySettings.values(QualitySettings.HIGH)["mirror"]) <= int(QualitySettings.values(QualitySettings.MEDIUM)["mirror"]), "High redraws at least as often")
	return true
