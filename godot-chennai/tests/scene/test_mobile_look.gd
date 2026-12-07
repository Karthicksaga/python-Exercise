extends TestCase
## The phones' look (G-1268, G-1269): Low and Medium on Vulkan draw a distance haze (clear near the
## player, full at the edge of the loaded streets) instead of the exponential haze that whitened the
## street; zero gives the exponential haze back exactly (High, desktop, OpenGL). The ground's lite
## switch is one shader parameter.


func test_distance_haze_and_back() -> bool:
	var env := CityEnvironment.new()
	root.add_child(env)
	await wait_frames(1)
	assert_eq(env.environment.fog_mode, Environment.FOG_MODE_EXPONENTIAL, "default: the exponential haze")
	var exp_density := env.environment.fog_density
	env.depth_haze = Vector2(90.0, 300.0)
	env.call(&"_apply", true)
	assert_eq(env.environment.fog_mode, Environment.FOG_MODE_DEPTH, "the distance haze")
	assert_true(env.environment.fog_depth_begin > 0.0 and env.environment.fog_depth_begin <= 90.0, "clear near the player (begins by 90 m, nearer in thick haze)")
	assert_eq(env.environment.fog_depth_end, 300.0, "full at 300 m")
	assert_eq(env.environment.fog_density, CityEnvironment.DEPTH_HAZE_MAX, "full strength at the end hides the streaming edge")
	env.depth_haze = Vector2.ZERO
	env.call(&"_apply", true)
	assert_eq(env.environment.fog_mode, Environment.FOG_MODE_EXPONENTIAL, "zero: exponential again")
	assert_near(env.environment.fog_density, exp_density, 0.000001, "with the same density as before")
	env.queue_free()
	return true


func test_ground_lite_is_one_parameter() -> bool:
	var m := CityMaterials.create()
	assert_true(m.ground.get_shader_parameter(&"lite") == null or m.ground.get_shader_parameter(&"lite") == false, "off by default: the shader as before")
	m.set_ground_lite(true)
	assert_eq(m.ground.get_shader_parameter(&"lite"), true, "on")
	m.set_flat(true)
	assert_eq(m.ground.get_shader_parameter(&"lite"), true, "kept on the vertex-lit copy")
	assert_true(m.ground.shader.code.contains("uniform bool lite"), "the vertex-lit copy has the switch")
	return true
