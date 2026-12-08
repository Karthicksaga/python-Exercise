extends TestCase
## Colour grading by time of day and weather (G-966): the looks the owner asked for (warm golden
## hour, hazy noon, teal-orange dusk, neon-wet night), smooth through the day, and a curve that
## never flattens or inverts the picture.


func test_the_looks_by_hour() -> bool:
	var golden := ColorGrade.at(17.75)
	assert_true(golden.highlight_tint.r > golden.highlight_tint.b + 0.05, "golden hour: warm light")
	assert_true(golden.shadow_tint.b > golden.shadow_tint.r + 0.02, "with cool shadows")
	var noon := ColorGrade.at(12.5)
	assert_true(noon.lift > golden.lift, "noon haze lifts the blacks")
	assert_true(noon.saturation < golden.saturation, "with less colour than the golden hour")
	var dusk := ColorGrade.at(19.0)
	assert_true(dusk.shadow_tint.g > 0.0 and dusk.shadow_tint.b > 0.0 and dusk.shadow_tint.r < 0.0, "dusk: teal shadows")
	assert_true(dusk.highlight_tint.r > 0.05 and dusk.highlight_tint.b < 0.0, "orange light")
	var night := ColorGrade.at(23.0)
	assert_true(night.shadow_tint.b > night.shadow_tint.r, "night: blue-teal shadows")
	assert_true(night.highlight_tint.r > night.highlight_tint.b, "amber highlights (sodium and neon)")
	assert_true(night.saturation > 1.1, "rich colour (neon and sodium)")
	assert_true(night.contrast <= 1.06 and night.lift >= 0.015, "but no crushed blacks: the night stays playable (owner, 28 Nov)")
	return true


func test_rain_greys_the_day_and_wets_the_night() -> bool:
	var dry_day := ColorGrade.at(13.0)
	var wet_day := ColorGrade.at(13.0, 1.0)
	assert_true(wet_day.saturation < dry_day.saturation - 0.05, "overcast day: less colour")
	assert_true(wet_day.shadow_tint.b > wet_day.shadow_tint.r, "cool grey")
	var dry_night := ColorGrade.at(23.0)
	var wet_night := ColorGrade.at(23.0, 1.0)
	assert_true(wet_night.saturation > dry_night.saturation, "wet night: more saturated (neon on wet roads)")
	assert_true(wet_night.contrast >= dry_night.contrast, "and no flatter")
	var half := ColorGrade.at(13.0, 0.5)
	assert_true(half.saturation < dry_day.saturation and half.saturation > wet_day.saturation, "the rain fades in")
	return true


func test_smooth_through_the_day_and_wraps() -> bool:
	var prev := ColorGrade.at(0.0)
	var worst := 0.0
	var h := 0.05
	while h <= 24.0:
		var g := ColorGrade.at(h)
		worst = maxf(worst, ColorGrade.distance(prev, g))
		prev = g
		h += 0.05
	assert_true(worst < 0.03, "no jump between 3-minute steps (worst %.4f)" % worst)
	assert_near(ColorGrade.distance(ColorGrade.at(0.0), ColorGrade.at(24.0)), 0.0, 1e-6, "midnight wraps")
	assert_near(ColorGrade.distance(ColorGrade.at(25.0), ColorGrade.at(1.0)), 0.0, 1e-6, "hours wrap")
	assert_true(ColorGrade.at(NAN) != null and ColorGrade.at(12.0, NAN) != null, "bad input tolerated")
	return true


func test_curve_is_monotonic_and_keeps_black_and_white() -> bool:
	for hour: float in [2.0, 5.85, 8.5, 12.5, 17.75, 19.0, 21.0]:
		for rain: float in [0.0, 1.0]:
			var g := ColorGrade.at(hour, rain)
			var img := ColorGrade.curve_image(g)
			assert_eq(img.get_size(), Vector2i(ColorGrade.SIZE, 1), "256 x 1")
			var last := Color(-1.0, -1.0, -1.0)
			var ok := true
			for x in ColorGrade.SIZE:
				var c := img.get_pixel(x, 0)
				if c.r < last.r - 0.005 or c.g < last.g - 0.005 or c.b < last.b - 0.005:
					ok = false
				last = c
			assert_true(ok, "%.2f h rain %.0f: every channel rises" % [hour, rain])
			var black := img.get_pixel(0, 0)
			var white := img.get_pixel(ColorGrade.SIZE - 1, 0)
			assert_true(maxf(black.r, maxf(black.g, black.b)) <= g.lift + 0.01, "black stays at the lift")
			assert_true(minf(white.r, minf(white.g, white.b)) >= 0.9, "white stays near white")
	return true
