extends TestCase
## Day, night and weather in the scene (G-86…G-88): the sun follows the clock, the haze and
## exposure follow the look, the rain toggles and fades in game time, the ground looks wet, the
## street lights come on at night within the light budget, and weather adds at most one draw call.

const SETTINGS := "user://test_weather_save.json"

var env: CityEnvironment
var old_hour: float
var old_settings: String


func before_each() -> void:
	old_hour = GameLoop.clock.hour
	old_settings = Weather.settings_path
	Weather.settings_path = SETTINGS
	Weather.set_raining(false, true, false)
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.make_current()
	env = CityEnvironment.new(true)
	env.camera = camera
	root.add_child(env)
	var lamps := PackedVector3Array()
	for i in 12:
		lamps.append(Vector3(i * 25.0 - 140.0, 0.0, -7.0))
	env.street_lights.set_lamps(lamps)
	await wait_frames(1)


func _at(hour: float) -> void:
	GameLoop.clock.hour = hour
	env._apply(true)


func _restore() -> void:
	GameLoop.clock.hour = old_hour
	Weather.set_raining(false, true, false)
	Weather.settings_path = old_settings


func test_sun_sky_and_haze_follow_the_hour() -> bool:
	_at(17.75)
	var golden_down := -env.sun.global_basis.z
	assert_true(golden_down.y < 0.0, "the sun shines down")
	assert_true(golden_down.x > 0.8, "from the west, towards the east (%.2f)" % golden_down.x)
	assert_eq(env.environment.fog_light_color, env.look.horizon, "the haze is the horizon colour")
	var golden_density := env.environment.fog_density
	var golden_energy := env.sun.light_energy
	_at(12.5)
	assert_true(-env.sun.global_basis.z.y < -0.85, "high noon sun")
	assert_true(env.environment.fog_density < golden_density, "clearer at noon than at golden hour")
	assert_true(1.0 - exp(-env.environment.fog_density * CityEnvironment.FOG_FAR) > 0.85, "but the haze still hides the streaming edge")
	assert_eq(env.environment.fog_mode, Environment.FOG_MODE_EXPONENTIAL, "fog every renderer draws")
	_at(21.5)
	assert_true(env.sun.light_energy < golden_energy / 4.0, "dim moonlight at night")
	assert_true(env.environment.tonemap_exposure > 1.2, "exposure lifts the night")
	assert_eq(env.sun.directional_shadow_mode, DirectionalLight3D.SHADOW_ORTHOGONAL, "one cheap shadow split")
	assert_true(env.sun.directional_shadow_max_distance <= 40.0, "shadows only near the player")
	assert_eq(env.environment.reflected_light_source, Environment.REFLECTION_SOURCE_DISABLED, "no sky radiance on the phone budget")
	_restore()
	return true


func test_street_lights_at_night_within_the_budget() -> bool:
	_at(12.5)
	env._process(0.3)
	assert_eq(env.street_lights.lit_lights(), 0, "no lamps lit at noon")
	_at(21.5)
	env._process(0.3)
	assert_eq(env.street_lights.lit_lights(), StreetLights.POOL, "the nearest few lamps light the street")
	assert_true(StreetLights.POOL <= 6, "at most six real lights")
	for light in env.street_lights.lights:
		check(not light.shadow_enabled, "street lights cast no shadows")
		check(light.light_energy <= StreetLights.LIGHT_ENERGY + 0.01 and light.light_energy <= 1.8, "street light energy stays balanced (%.2f)" % light.light_energy)
	# The glow is a shader since G-761: its strength is the `glow` parameter, its pool peak POOL_PEAK.
	assert_true(env.street_lights.glow_level() <= StreetLights.GLOW_ALPHA + 0.01 and StreetLights.POOL_PEAK <= 0.5, "additive road glow does not clip white")
	assert_true(env.street_lights.lamps.size() > StreetLights.POOL, "more lamps than real lights: the rest only glow")
	# Moving down the street preserves existing slot assignments and fades newly acquired lamps in smoothly.
	var prev_slot := -1
	var kept_pos := Vector3.ZERO
	for k in env.street_lights.lights.size():
		if env.street_lights.lights[k].position.x < 10.0 and env.street_lights.lights[k].position.x > -40.0:
			prev_slot = k
			kept_pos = env.street_lights.lights[k].position
			break
	env.camera.global_position = Vector3(110.0, 2.0, 0.0)
	env.street_lights.step(0.24, env.camera.global_position, 1.0)
	env.street_lights.step(0.016, env.camera.global_position, 1.0)
	if prev_slot >= 0 and absf(kept_pos.x - 110.0) < 15.0:
		assert_true(env.street_lights.lights[prev_slot].position.distance_to(kept_pos) < 0.5, "still-nearby lamp keeps its slot")
	var faded := 0
	for light in env.street_lights.lights:
		if light.visible and light.light_energy < StreetLights.LIGHT_ENERGY * 0.25:
			faded += 1
	assert_true(faded > 0, "newly switched lamps fade in smoothly rather than popping")
	env.street_lights.step(0.5, env.camera.global_position, 1.0)
	for light in env.street_lights.lights:
		if light.visible:
			check(absf(light.light_energy - StreetLights.LIGHT_ENERGY) < 0.02, "fades up to full energy (%.2f)" % light.light_energy)
	_restore()
	return true


func test_rain_toggles_fades_in_game_time_and_wets_the_ground() -> bool:
	var ground := StandardMaterial3D.new()
	ground.roughness = 0.95
	ground.albedo_color = Color(0.56, 0.5, 0.42)
	env.register_wet(ground)
	_at(17.75)
	env._process(0.016)
	assert_false(env.rain.visible, "dry: no rain drawn")
	Weather.set_raining(true, false, false)
	assert_eq(Weather.label(), "Weather: Rain", "menu label")
	await wait_game_seconds(1.0)
	assert_true(Weather.rain_level() > 0.2 and Weather.rain_level() < 0.6, "fading in (%.2f)" % Weather.rain_level())
	await wait_game_seconds(2.0)
	assert_eq(Weather.rain_level(), 1.0, "raining after the fade")
	env._process(0.016)
	assert_true(env.rain.visible, "streaks round the camera")
	assert_true(RenderingServer.global_shader_parameter_get_list().has(WeatherService.WETNESS_PARAM), "road shaders can read the wet (global uniform)")
	assert_eq(Weather.published_wetness, 1.0, "and it is set")
	assert_true(ground.roughness < 0.4, "the ground is glossy when wet")
	assert_true(env.look.light_intensity < Lighting.at(17.75).light_intensity * 0.5, "the sun dims in the rain")
	Weather.set_raining(false, false, false)
	await wait_game_seconds(3.0)
	env._process(0.016)
	assert_false(env.rain.visible, "dry again: no draw call")
	assert_near(ground.roughness, 0.95, 0.001, "and the ground dries")
	_restore()
	return true


func test_weather_costs_at_most_one_draw_call() -> bool:
	# Count what the weather adds to the scene: visible geometry instances and lights.
	var geometry := func() -> int:
		var n := 0
		for node in env.find_children("*", "GeometryInstance3D", true, false):
			if (node as GeometryInstance3D).is_visible_in_tree():
				n += 1
		return n
	_at(17.75)
	env._process(0.016)
	var dry: int = geometry.call()
	Weather.set_raining(true, true, false)
	env._process(0.016)
	var wet: int = geometry.call()
	assert_eq(wet - dry, 1, "rain is one mesh (one draw call)")
	assert_eq(env.rain.drops, CityEnvironment.RAIN_DROPS, "every drop in that mesh")
	assert_true(env.rain.mesh.get_surface_count() == 1, "one surface")
	# Lamp heads and the stand-in poles are one MultiMesh each, however many lamps.
	assert_true(dry <= 2, "street lights draw in at most two calls (%d)" % dry)
	_restore()
	return true


## G-766: ACES by day keeps the golden hour as it was; AgX at night keeps the shadows readable.
func test_aces_by_day_agx_at_night() -> bool:
	_at(17.75)
	assert_eq(env.environment.tonemap_mode, Environment.TONE_MAPPER_ACES, "golden hour keeps ACES")
	_at(12.5)
	assert_eq(env.environment.tonemap_mode, Environment.TONE_MAPPER_ACES, "noon keeps ACES")
	_at(21.5)
	assert_eq(env.environment.tonemap_mode, Environment.TONE_MAPPER_AGX, "AgX at night")
	env.night_tonemap = Environment.TONE_MAPPER_ACES
	_at(21.6)
	assert_eq(env.environment.tonemap_mode, Environment.TONE_MAPPER_ACES, "ACES day and night when chosen")
	env.night_tonemap = Environment.TONE_MAPPER_AGX
	_restore()
	return true


func test_from_the_air_a_distance_haze_clears_the_city() -> bool:
	_at(12.5)
	assert_eq(env.environment.fog_mode, Environment.FOG_MODE_EXPONENTIAL, "on the ground: the preset's own haze")
	env.air_depth = Vector2(400.0, 650.0)
	_at(12.5)
	if RenderingServer.get_current_rendering_method() == "gl_compatibility":
		assert_eq(env.environment.fog_mode, Environment.FOG_MODE_EXPONENTIAL, "Compatibility draws no distance haze: the exponential one stays")
	else:
		assert_eq(env.environment.fog_mode, Environment.FOG_MODE_DEPTH, "from the air: a distance haze")
		assert_true(env.environment.fog_depth_begin > 300.0, "clear over the nearer city (%.0f m)" % env.environment.fog_depth_begin)
		assert_near(env.environment.fog_depth_end, 650.0, 0.01, "full at the loaded edge")
	env.air_depth = Vector2.ZERO
	_at(12.5)
	assert_eq(env.environment.fog_mode, Environment.FOG_MODE_EXPONENTIAL, "landed: the preset's own haze again")
	_restore()
	return true
