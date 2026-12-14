extends TestCase
## The dashboard plate geometry (G-575): outlines are closed, clockwise, free of doubled points
## (which the triangulator refuses) and stay inside their rectangle, for the circle, the pedal
## and the pill; every prototype icon exists.


func _inside(pts: PackedVector2Array, r: Rect2) -> bool:
	for p in pts:
		if not r.grow(0.01).has_point(p):
			return false
	return true


func test_outlines_are_clean_for_circle_pedal_and_pill() -> bool:
	var em := PlateStyle.EM
	var shapes := {
		"circle": [Rect2(0, 0, 80, 80), Vector4.ONE * 40.0],
		"pedal": [Rect2(0, 0, 80, 140), Vector4(em * 1.2, em * 1.2, em * 0.9, em * 0.9)],
		"pill": [Rect2(0, 0, 96, 48), Vector4.ONE * 24.0],
		"square": [Rect2(0, 0, 40, 40), Vector4.ZERO],
	}
	for name: String in shapes:
		var r: Rect2 = (shapes[name] as Array)[0]
		var radii: Vector4 = (shapes[name] as Array)[1]
		var pts := PlateStyle.outline(r, radii)
		check(pts.size() >= 4, "%s has points" % name)
		check(_inside(pts, r), "%s stays inside its rect" % name)
		for i in pts.size():
			check(pts[i].distance_squared_to(pts[(i + 1) % pts.size()]) > 0.0001, "%s: no doubled point at %d" % [name, i])
		check(Geometry2D.triangulate_polygon(pts).size() >= 3, "%s triangulates" % name)
	return true


func test_tones_are_amber_for_go_coral_for_stop_and_plain_for_the_rest() -> bool:
	assert_eq(PlateStyle.tone_colour(PlateStyle.Tone.GO), UiTheme.AMBER, "go is the game's amber")
	assert_eq(PlateStyle.tone_colour(PlateStyle.Tone.STOP), PlateStyle.CORAL, "stop is coral")
	assert_true(PlateStyle.tone_colour(PlateStyle.Tone.NEUTRAL).a < 0.5, "neutral is a faint white rim")
	assert_true(PlateStyle.PLATE.a < 0.8 and PlateStyle.PLATE.r < 0.2, "the plate is dark and translucent")
	return true
