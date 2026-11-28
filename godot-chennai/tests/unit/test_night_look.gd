extends TestCase
## The readable night (owner, 28 Nov 2026: "the night is too dark, I can't see anything"): a moonlit
## blue fill that rain no longer greys away, sodium main-road lamps, and the Night brightness choice.


func test_night_fill_is_bright_enough_to_read_walls() -> bool:
	var night := Lighting.at(22.0)
	var fill := night.hemi_sky.lerp(night.hemi_ground, 0.3)
	var energy := night.hemi_intensity * CityEnvironment.AMBIENT_ENERGY
	# The old night gave about 0.30 energy on a grey of about 0.24: about 0.07; now about 0.21.
	assert_true(energy * fill.get_luminance() > 0.15, "the night's fill lights a wall (%.3f)" % (energy * fill.get_luminance()))
	assert_true(maxf(night.zenith.r, maxf(night.zenith.g, night.zenith.b)) < 0.15, "the sky still reads as night")
	return true


func test_rain_at_night_keeps_most_of_the_moonlit_fill() -> bool:
	var dry := Lighting.at(22.0, 0.0)
	var wet := Lighting.at(22.0, 1.0)
	assert_true(wet.hemi_sky.get_luminance() > dry.hemi_sky.get_luminance() * 0.75, "rain greys the night fill a little, not away")
	# By day rain still greys the sky as before.
	var day_dry := Lighting.at(12.5, 0.0)
	var day_wet := Lighting.at(12.5, 1.0)
	assert_true(day_wet.hemi_sky.is_equal_approx(Lighting.overcast(day_dry.hemi_sky, 0.7)), "a rainy day greys the sky exactly as before")
	return true


func test_main_road_lamps_are_sodium_orange() -> bool:
	var c := RoadLamps.COOL
	assert_true(c.r > c.g and c.g > c.b and c.b < 0.5, "sodium orange (%s)" % c)
	assert_eq(StreetLights.COOL, RoadLamps.COOL, "the default lamp tint matches")
	return true


func test_night_brightness_choice_cycles_and_is_saved() -> bool:
	var s := QualitySettings.new()
	assert_eq(s.night_brightness_label(), "Night brightness: Normal", "Normal by default")
	assert_eq(s.night_factor(), 1.0, "Normal changes nothing")
	s.night_brightness = 2
	assert_true(s.night_factor() > 1.2, "Bright lifts the night")
	var again := QualitySettings.new()
	again.from_dict(s.to_dict())
	assert_eq(again.night_brightness, 2, "the choice survives a save")
	again.from_dict({"night_brightness": "nonsense"})
	assert_eq(again.night_brightness, 1, "a bad save falls back to Normal")
	return true


func test_night_brightness_only_changes_the_night() -> bool:
	var env := CityEnvironment.new(false)
	env.night_brightness = 1.38
	var noon := Lighting.at(12.5)
	var bright := lerpf(1.0, env.night_brightness, noon.night)
	assert_eq(bright, 1.0, "noon is untouched")
	env.free()
	return true
