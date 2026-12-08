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


# --- The approved "sodium monsoon" night (G-760 to G-766). What the screenshots show is not
# testable headless (the dummy renderer draws nothing): these pin the numbers and the plumbing.

func test_night_ambient_is_moon_blue_and_about_2_5x_the_old_fill() -> bool:
	var night := Lighting.at(22.0)
	var fill := night.hemi_sky.lerp(night.hemi_ground, 0.3)
	var energy := night.hemi_intensity * CityEnvironment.AMBIENT_ENERGY
	# The old night: 0x34466e at 0.55 x 0.55.
	var old := Color8(0x34, 0x46, 0x6e).lerp(Color8(0x2e, 0x2a, 0x25), 0.3)
	var ratio := (energy * fill.get_luminance()) / (0.55 * 0.55 * old.get_luminance())
	assert_true(ratio > 2.2 and ratio < 4.0, "night fill about 2.5x the old one or more (%.2f)" % ratio)
	assert_true(night.hemi_sky.b > night.hemi_sky.r * 1.3, "the fill is moon blue (%s)" % night.hemi_sky)
	var wet := Lighting.at(22.0, 1.0)
	assert_true(wet.hemi_intensity >= night.hemi_intensity, "rain does not lower the night's ambient energy")
	return true


func test_lamp_colours_sodium_on_main_roads_led_on_masts_and_motorways() -> bool:
	assert_eq(RoadLamps.COOL.to_html(false), "ffa64d", "sodium is #ffa64d")
	assert_eq(StreetLights.COOL, RoadLamps.COOL, "the glow's default tint is the same sodium")
	var arm := StreetFurniture.Pole.new()
	assert_eq(RoadLamps.tint_of(arm), RoadLamps.COOL, "a main road's arm is sodium")
	arm.warm = true
	assert_eq(RoadLamps.tint_of(arm), RoadLamps.WARM, "a residential street's is warm white")
	var mast := StreetFurniture.Pole.new()
	mast.kind = &"mast"
	assert_eq(RoadLamps.tint_of(mast), RoadLamps.LED, "a high mast is an LED")
	var motorway := StreetFurniture.Pole.new()
	motorway.led = true
	assert_eq(RoadLamps.tint_of(motorway), RoadLamps.LED, "the motorway's new poles are LED")
	assert_true(RoadLamps.LED.b > RoadLamps.WARM.b, "LED is the whitest of the lamps")
	for c: Color in [RoadLamps.COOL, RoadLamps.WARM, RoadLamps.LED]:
		assert_true(c.r > c.g and c.g > c.b and c.b <= 0.7, "every street lamp is warm, none blue-white (%s)" % c)
	assert_false(LampBake.is_white(RoadLamps.COOL), "sodium bakes into the sodium channel")
	assert_true(LampBake.is_white(RoadLamps.WARM) and LampBake.is_white(RoadLamps.LED), "the whites into the white one")
	return true


func test_lamp_bake_light_falls_off_to_nothing_at_14_m() -> bool:
	var head := Vector3(0.0, 9.0, 0.0)
	var under := LampBake.light(head, Vector3.ZERO, Vector3.UP)
	assert_true(under > 0.5 and under < 1.0, "the ground under a 9 m head is lit (%.2f)" % under)
	assert_true(LampBake.light(head, Vector3(6.0, 0.0, 0.0), Vector3.UP) < under, "less light further out")
	assert_eq(LampBake.light(head, Vector3(11.0, 0.0, 0.0), Vector3.UP), 0.0, "nothing beyond 14 m from the head")
	assert_eq(LampBake.light(head, Vector3.ZERO, Vector3.DOWN), 0.0, "a face turned away gets nothing")
	var wall := LampBake.light(head, Vector3(3.0, 7.0, 0.0), Vector3.LEFT)
	assert_true(wall > under, "a wall beside the head is brighter than the road (%.2f)" % wall)
	assert_true(wall <= LampBake.MAX_GAIN, "capped")
	# The window reaches 0 smoothly: just inside the reach almost nothing.
	assert_true(LampBake.light(head, Vector3(0.0, 9.0 - 13.9, 0.0), Vector3.UP) < 0.01, "no hard edge at 14 m")
	return true


func test_lamp_bake_writes_uv2_near_lamps_only() -> bool:
	var mesh := MeshBuilder.new()
	var near := mesh.vertex(Vector3(1.0, 0.0, 1.0), Vector3.UP, Vector2.ZERO)
	var far := mesh.vertex(Vector3(60.0, 0.0, 0.0), Vector3.UP, Vector2.ZERO)
	var white_v := mesh.vertex(Vector3(-40.0, 0.0, 0.0), Vector3.UP, Vector2.ZERO)
	var origin := Vector2(1000.0, 2000.0)
	var lamps := LampBake.lamps_of(PackedVector3Array([Vector3(1000.0, 9.0, 2000.0), Vector3(960.0, 9.0, 2000.0)]), PackedColorArray([RoadLamps.COOL, RoadLamps.WARM]))
	lamps.index(Rect2(origin - Vector2(125, 125), Vector2(250, 250)))
	var lit := LampBake.bake(mesh, origin, lamps)
	assert_eq(lit, 2, "two vertices are within reach")
	assert_true(mesh.uv2s[near].x > 0.5 and mesh.uv2s[near].y == 0.0, "sodium light under the sodium lamp (%s)" % mesh.uv2s[near])
	assert_eq(mesh.uv2s[far], Vector2.ZERO, "none far away")
	assert_true(mesh.uv2s[white_v].y > 0.5 and mesh.uv2s[white_v].x == 0.0, "white light under the white lamp (%s)" % mesh.uv2s[white_v])
	return true


func test_chunks_carry_baked_lamp_light_fill_lamps_and_shop_fronts() -> bool:
	var kit := CityTestKit.regional_kit()
	# T. Nagar round Ranganathan Street: dense shops, residential streets and lanes.
	var cell := kit.source.cell_at(Vector2(2100.0, 5420.0))
	var b := ChunkBuilder.build(kit, cell)
	assert_true(b.error == "", "the chunk builds (%s)" % b.error)
	assert_true(b.lamp_points.size() > 0, "it has lamps")
	assert_true(int(b.detail.get("lamp_baked_ground", 0)) > 100, "ground vertices carry lamp light (%d)" % int(b.detail.get("lamp_baked_ground", 0)))
	assert_true(int(b.detail.get("lamp_baked_walls", 0)) > 100, "wall vertices carry lamp light (%d)" % int(b.detail.get("lamp_baked_walls", 0)))
	var ground := b.view.get_node("Ground") as MeshInstance3D
	var uv2: PackedVector2Array = ground.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2]
	var lit := 0
	for v in uv2:
		lit += 1 if v.x > 0.0 or v.y > 0.0 else 0
	assert_true(lit > 100, "the ground mesh's UV2 holds the light (%d of %d)" % [lit, uv2.size()])
	var walls := b.view.get_node("Near/Walls") as MeshInstance3D
	assert_true((walls.mesh as ArrayMesh).surface_get_format(0) & Mesh.ARRAY_FORMAT_TEX_UV2 != 0, "the walls carry UV2")
	assert_true(walls.mesh.surface_get_material(0) is ShaderMaterial, "the walls draw with the lamp-aware shader")
	var fills := 0
	for pole in b.roads.poles:
		if pole.fill:
			fills += 1
	assert_eq(int(b.detail.get("lamp_fill", -1)), fills, "fill lamps are counted apart (%d)" % fills)
	assert_true(fills > 0, "streets with no pole get fill lamps (%d)" % fills)
	assert_true(b.shop_lights.size() > 0, "open shops are listed for their light (%d)" % b.shop_lights.size())
	var square := Rect2(kit.source.get_grid_origin() + Vector2(cell) * kit.source.get_chunk_size(), Vector2.ONE * kit.source.get_chunk_size()).grow(30.0)
	for s in b.shop_lights:
		check(square.has_point(Vector2(s.x, s.y)) and s.w > 0.5, "a shop front in its chunk (%s)" % s)
	CityTestKit.free_build(b)
	# Switched off, nothing is baked (a before-and-after switch for tools).
	kit.lamp_bake = false
	var off := ChunkBuilder.build(kit, cell)
	kit.lamp_bake = true
	assert_false(off.detail.has("lamp_baked_ground"), "no bake when switched off")
	CityTestKit.free_build(off)
	return true


func test_shop_light_until_22_and_in_the_glow_multimesh() -> bool:
	assert_eq(CityEnvironment.shops_open(20.0), 1.0, "open at 20:00")
	assert_true(CityEnvironment.shops_open(21.75) > 0.4 and CityEnvironment.shops_open(21.75) < 0.6, "closing at 21:45")
	assert_eq(CityEnvironment.shops_open(22.0), 0.0, "closed at 22:00")
	assert_eq(CityEnvironment.shops_open(3.0), 0.0, "closed at night")
	assert_eq(CityEnvironment.shops_open(9.0), 1.0, "open in the morning")
	var lights := StreetLights.new(false)
	lights.set_lamps(PackedVector3Array([Vector3(0, 8.9, 0), Vector3(30, 8.9, 0)]), PackedColorArray([RoadLamps.COOL, RoadLamps.WARM]))
	lights.set_shops(PackedVector4Array([Vector4(5.0, 5.0, 0.0, 3.0)]))
	assert_eq(lights.glow_instances(), 3, "two lamps and one shop in the one glow MultiMesh")
	var shop := lights.shop_transform(0)
	assert_near(shop.origin.z, 5.0 + StreetLights.SHOP_OUT, 0.01, "the shop's pool lies in front of its wall")
	var pool_y := (shop * Vector3(0.0, -StreetLights.GLOW_REF + 0.2, 0.0)).y
	assert_near(pool_y, StreetLights.SHOP_Y, 0.01, "on the footpath")
	lights.step(0.1, Vector3.ZERO, 1.0)
	assert_true(lights.glow_level() > 0.9, "the glow is on at night")
	assert_true(StreetLights.POOL_PEAK > 0.3 and StreetLights.POOL_PEAK <= 0.4, "the lamp pool peaks about 0.35 (was 0.13)")
	lights.free()
	return true


func test_real_lights_leave_the_baked_city_alone_and_the_player_light_is_soft() -> bool:
	var env := CityEnvironment.new(false)
	for light in env.street_lights.lights:
		check(light.light_cull_mask & ChunkBuilder.RENDER_LAYER == 0, "a real lamp light skips the chunk meshes (G-259)")
		check(light.light_cull_mask & 1 != 0, "and lights people and vehicles")
	var p := env.player_light
	assert_near(p.omni_range, 6.0, 0.001, "player light range 6 m")
	assert_near(CityEnvironment.PLAYER_LIGHT_ENERGY, 0.35, 0.001, "energy 0.35")
	assert_false(p.shadow_enabled, "no shadow")
	assert_eq(p.light_cull_mask & ChunkBuilder.RENDER_LAYER, 0, "it does not light the 250 m chunk meshes")
	env.free()
	return true


func test_night_brightness_label_goes_through_the_catalog() -> bool:
	var s := QualitySettings.new()
	for i in 3:
		s.night_brightness = i
		check(s.night_brightness_label() == Tr.t("set.night", [Tr.ref(QualitySettings.NIGHT_KEYS[i])]), "row %d from the catalog" % i)
	s.night_brightness = 0
	assert_eq(s.night_brightness_label(), "Night brightness: Dark", "Dark in English")
	var env := CityEnvironment.new(false)
	env.night_brightness = QualitySettings.NIGHT_LEVELS[2]
	assert_true(env.night_brightness > 1.2, "Bright reaches the environment")
	env.free()
	return true
