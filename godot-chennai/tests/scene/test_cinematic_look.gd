extends TestCase
## The cinematic look (G-966…G-971) in the scene: the grade follows the hour, the night blooms,
## the presets switch clouds, lens, reflections, cascades and clear coat (Low takes none of
## them), the shaders compile with the uniforms the code sets, and the sun shafts and heat haze
## appear only when they should.

const SETTINGS := "user://test_cinematic_save.json"

var env: CityEnvironment
var camera: Camera3D
var old_hour: float
var old_settings: String


func before_each() -> void:
	old_hour = GameLoop.clock.hour
	old_settings = Weather.settings_path
	Weather.settings_path = SETTINGS
	Weather.set_raining(false, true, false)
	camera = Camera3D.new()
	root.add_child(camera)
	camera.make_current()
	env = CityEnvironment.new(false)
	env.camera = camera
	root.add_child(env)
	await wait_frames(1)


func _at(hour: float) -> void:
	GameLoop.clock.hour = hour
	env._apply(true)


func _done() -> void:
	GameLoop.clock.hour = old_hour
	Weather.set_raining(false, true, false)
	Weather.settings_path = old_settings
	CarPaint.set_enabled(false)
	env.queue_free()
	camera.queue_free()


func test_grade_follows_the_hour_and_the_rain() -> bool:
	assert_true(env.environment.adjustment_enabled, "adjustments on")
	assert_eq(env.environment.adjustment_color_correction, env.grade_texture, "the grade's curve is the colour correction")
	_at(17.75)
	# The curve the texture was given (the headless renderer keeps no texture data to read back).
	var golden := ColorGrade.curve_image(env.grade)
	var mid := golden.get_pixel(200, 0)
	assert_true(mid.r > mid.b + 0.03, "golden hour: warm highlights in the curve (%s)" % mid)
	_at(12.5)
	var noon := ColorGrade.curve_image(env.grade)
	assert_true(noon.get_pixel(0, 0).r > golden.get_pixel(0, 0).r, "noon: lifted blacks")
	var day_sat := env.environment.adjustment_saturation
	Weather.set_raining(true, true, false)
	env._apply(true)
	assert_true(env.environment.adjustment_saturation < day_sat, "rain greys the day")
	_done()
	return true


func test_the_night_blooms_more_than_the_day() -> bool:
	_at(12.5)
	var day_threshold := env.environment.glow_hdr_threshold
	var day_intensity := env.environment.glow_intensity
	var day_scatter := env.environment.fog_sun_scatter
	_at(23.0)
	assert_true(env.environment.glow_hdr_threshold < day_threshold, "lamps and windows pass the bloom threshold at night")
	assert_true(env.environment.glow_intensity > day_intensity, "and glow more")
	assert_eq(env.environment.fog_sun_scatter, 0.0, "no sun glare in the haze at night")
	_at(17.75)
	assert_true(env.environment.fog_sun_scatter > day_scatter, "golden hour: the low sun glares through the haze")
	assert_eq(env.environment.glow_blend_mode, Environment.GLOW_BLEND_MODE_SCREEN, "screen blend (soft light gave lamps no halo)")
	_done()
	return true


func test_presets_switch_the_look_and_low_takes_none() -> bool:
	QualityApplier.apply_environment(env, QualitySettings.values(QualitySettings.LOW))
	QualityApplier.apply_sun(env.sun, QualitySettings.values(QualitySettings.LOW))
	await wait_frames(1)
	assert_false(env.lens.is_drawing(), "Low: no lens layer at all")
	assert_eq(env.cloud_layers, 0, "no clouds")
	assert_eq(env.environment.reflected_light_source, Environment.REFLECTION_SOURCE_DISABLED, "no sky radiance")
	assert_false(env.environment.glow_enabled, "no bloom")
	assert_false(env.environment.ssao_enabled or env.environment.ssr_enabled or env.environment.ssil_enabled, "no screen-space effects")
	assert_eq(env.sun.directional_shadow_mode, DirectionalLight3D.SHADOW_ORTHOGONAL, "one orthogonal shadow map")
	QualityApplier.apply_environment(env, QualitySettings.values(QualitySettings.MEDIUM))
	await wait_frames(1)
	assert_true(env.lens.is_drawing() and env.lens.shader() == LensPass.OVERLAY_SHADER, "Medium: the vignette overlay")
	assert_true(LensPass.LAYER < 0, "the lens draws under every HUD layer (0 and up), never over the buttons")
	assert_eq(env.cloud_layers, 1, "one cloud layer")
	QualityApplier.apply_environment(env, QualitySettings.values(QualitySettings.HIGH))
	QualityApplier.apply_sun(env.sun, QualitySettings.values(QualitySettings.HIGH))
	await wait_frames(1)
	assert_true(env.lens.is_drawing() and env.lens.shader() == LensPass.SCREEN_SHADER, "High: the full lens")
	assert_eq(env.cloud_layers, 2, "two cloud layers")
	assert_eq(env.environment.reflected_light_source, Environment.REFLECTION_SOURCE_SKY, "sky reflections")
	assert_true(env.environment.get_glow_level(1) > 0.0 and env.environment.get_glow_level(3) > 0.0, "wide bloom")
	assert_eq(env.sun.directional_shadow_mode, DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS, "two cascades")
	assert_true(env.sun.directional_shadow_blend_splits, "blended at the seam")
	var m := QualityApplier.method()
	assert_eq(env.environment.ssr_enabled, m == "forward_plus", "SSR only where the renderer has it (%s)" % m)
	QualityApplier.apply_environment(env, QualitySettings.values(QualitySettings.LOW))
	await wait_frames(2)
	assert_false(env.lens.is_drawing(), "back to Low: the lens layer is gone")
	_done()
	return true


func test_shafts_and_heat_only_when_they_should() -> bool:
	assert_true(CityEnvironment.shaft_amount(Lighting.at(17.75)) > 0.5, "golden hour: shafts")
	assert_true(CityEnvironment.shaft_amount(Lighting.at(7.2)) > 0.3, "morning: shafts")
	assert_true(CityEnvironment.shaft_amount(Lighting.at(12.5)) < 0.05, "noon: none (high sun)")
	assert_eq(CityEnvironment.shaft_amount(Lighting.at(23.0)), 0.0, "night: none")
	assert_true(CityEnvironment.shaft_amount(Lighting.at(17.75, 1.0)) < 0.01, "rain: none")
	assert_true(CityEnvironment.heat_amount(Lighting.at(14.0)) > 0.9, "afternoon: heat haze")
	assert_eq(CityEnvironment.heat_amount(Lighting.at(8.5)), 0.0, "morning: none")
	assert_eq(CityEnvironment.heat_amount(Lighting.at(14.0, 1.0)), 0.0, "rain: none")
	# A viewport with a size (the headless root has none), its own camera and environment.
	var vp := SubViewport.new()
	vp.size = Vector2i(640, 288)
	vp.own_world_3d = true
	root.add_child(vp)
	var cam := Camera3D.new()
	vp.add_child(cam)
	cam.make_current()
	var e := CityEnvironment.new(false)
	e.camera = cam
	vp.add_child(e)
	QualityApplier.apply_environment(e, QualitySettings.values(QualitySettings.HIGH))
	GameLoop.clock.hour = 17.75
	e._apply(true)
	# Face the setting sun: the lens gets shafts.
	cam.global_position = Vector3(0.0, 2.0, 0.0)
	var flat := Vector3(e.look.sun_sky.x, 0.0, e.look.sun_sky.z).normalized()
	cam.look_at(cam.global_position + flat * 10.0 + Vector3(0.0, 1.5, 0.0), Vector3.UP)
	e._process(0.016)
	assert_true(e.lens.shafts > 0.1, "facing the low sun: shafts drawn (%.2f)" % e.lens.shafts)
	cam.look_at(cam.global_position - flat * 10.0, Vector3.UP)
	e._process(0.016)
	assert_eq(e.lens.shafts, 0.0, "sun behind the camera: none")
	vp.queue_free()
	_done()
	return true


func test_shaders_compile_with_the_uniforms_the_code_sets() -> bool:
	var want := {
		"res://src/game_engine/environment/sky.gdshader": ["cloud_tex", "cloud_layers", "cloud_cover", "cloud_lit", "cloud_shade", "cloud_drift", "halo", "sun_dir", "zenith"],
		"res://src/game_engine/post/lens_overlay.gdshader": ["vignette", "grain", "aspect", "seed"],
		"res://src/game_engine/post/lens_screen.gdshader": ["vignette", "grain", "haze", "horizon_y", "shafts", "sun_uv", "sun_color", "time_s"],
		"res://src/game_engine/city/shaders/ground.gdshader": ["atlas", "wet", "detail"],
	}
	for path: String in want:
		var shader := load(path) as Shader
		assert_true(shader != null, "%s loads" % path)
		var names: Array[String] = []
		for u: Dictionary in shader.get_shader_uniform_list():
			names.append(str(u["name"]))
		for n: String in want[path]:
			assert_true(names.has(n), "%s compiles with uniform %s" % [path.get_file(), n])
	_done()
	return true


func test_clear_coat_follows_the_level_and_restores_the_paint() -> bool:
	CarPaint.set_enabled(false)
	var m := StandardMaterial3D.new()
	m.roughness = 0.6
	m.metallic = 0.0
	CarPaint.finish(m)
	assert_false(m.clearcoat_enabled, "off: as the model made it")
	CarPaint.set_enabled(true)
	assert_true(m.clearcoat_enabled and m.clearcoat > 0.5, "on: lacquered")
	assert_true(m.roughness < 0.6 and m.metallic > 0.0, "a smoother base with a little flake")
	CarPaint.set_enabled(false)
	assert_false(m.clearcoat_enabled, "off again")
	assert_near(m.roughness, 0.6, 1e-6, "roughness restored")
	assert_near(m.metallic, 0.0, 1e-6, "metallic restored")
	_done()
	return true
