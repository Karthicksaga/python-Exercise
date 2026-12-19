class_name CityEnvironment
extends Node3D
## Day, night and weather in the scene (decisions G-86…G-88): the sun (or moon) with shadows only
## near the camera, flat ambient light, the sky, the haze that hides the streaming edge, exposure,
## rain streaks round the camera, sodium street lights at night and the wet look. It reads the
## time of day from `GameLoop.clock` and the rain from `Weather`; it has no state of its own
## beyond the place's haze. Add one to the world scene (it replaces a static WorldEnvironment and
## sun); `register_wet()` the ground and road materials.
##
## Phone budget (Mobile renderer, Adreno 613): one orthogonal directional shadow 40 m round the
## camera, no sky reflections or radiance, rain one draw call (none when dry), lamp heads one
## draw call, at most six omni lights.
##
## The cinematic look (G-966…G-971, by quality level through `QualityApplier.apply_environment`):
## colour grading by hour on every level (`ColorGrade`, in the tonemap pass), sun glare in the haze,
## night bloom; clouds in the sky (Medium one layer, High two); the lens (`LensPass`: Medium a
## vignette, High heat haze, sun shafts and grain); on High also two shadow cascades, sky
## reflections and wide bloom. Low adds nothing but the grade (measured: no change to its frame).

## The last night value given to the shaders (0 day, 1 night). Read this, never
## `global_shader_parameter_get`: on Vulkan that waits for the render thread (an editor-only call).
static var night_level: float = 0.0
const SKY_SHADER := preload("res://src/game_engine/environment/sky.gdshader")
## Light units: the Three.js intensities and Godot's energies differ by about this much for the
## same picture (tuned on the Compatibility screenshots).
const SUN_ENERGY := 0.32
const AMBIENT_ENERGY := 0.55
## The haze reaches 1 - e^-FOG_EDGE (about 89 %) at FOG_FAR on a clear noon.
const FOG_FAR := 340.0
const FOG_EDGE := 2.2
const SHADOW_REACH := 40.0
const RAIN_DROPS := 1100
## Re-apply the look when the hour moves this much (half a game minute) or the rain changes.
const HOUR_STEP := 1.0 / 120.0

## The camera to follow (rain, lights, shadows); defaults to the viewport's current camera.
var camera: Camera3D = null
## 1 inland; above 1 thickens the haze (sea haze near the coast).
var place_haze: float = 1.0
## Where the haze reaches about 89 % (metres); quality presets pull it in with the view distance (G-252).
var fog_far: float = FOG_FAR:
	set(value):
		fog_far = clampf(value, 60.0, 2000.0)
		_applied_haze = -1.0
## How much further than `fog_far` the haze reaches (1..8): high ground with a view, such as the
## hill's view point (G-895), opens the view; the streets keep 1.
var view_reach: float = 1.0:
	set(value):
		var v := clampf(value if not is_nan(value) else 1.0, 1.0, 8.0)
		if absf(v - view_reach) > 0.01:
			view_reach = v
			_applied_haze = -1.0

## The same from the air (the flown helicopter, G-1961), for the exponential haze only: the distance
## haze of Low and Medium ends where the camera's view does. The larger of the two counts.
var air_reach: float = 1.0:
	set(value):
		var v := snappedf(clampf(value if not is_nan(value) else 1.0, 1.0, 4.0), 0.05)
		if absf(v - air_reach) > 0.01:
			air_reach = v
			_applied_haze = -1.0

## The distance haze from the air (the flown helicopter, 19 Dec 2026): (clear to, full at) metres, set
## with the further streets loaded up there; used on every preset where the renderer draws a distance
## haze. Zero on the ground.
var air_depth: Vector2 = Vector2.ZERO:
	set(value):
		if value.distance_to(air_depth) > 0.5:
			air_depth = value
			_applied_haze = -1.0

## A distance haze instead of the exponential one (G-1268; Low and Medium on Vulkan): none nearer than
## x metres, full at y metres (the edge of the streets loaded round the player), so the street is clear
## and the streaming edge is hidden. Zero: the exponential haze, as before (High, desktop, OpenGL).
var depth_haze: Vector2 = Vector2.ZERO:
	set(value):
		depth_haze = value
		_applied_haze = -1.0
## The distance haze's curve (above 1: thin for longer, then quickly full) and its full strength.
const DEPTH_HAZE_CURVE := 1.6
const DEPTH_HAZE_MAX := 1.0

var look: Lighting.Look = Lighting.at(Lighting.DEFAULT_HOUR)
var sun: DirectionalLight3D
var world_environment: WorldEnvironment
var environment: Environment
var rain: RainView
var street_lights: StreetLights
## A soft light on the player at night, so the player is never a black silhouette (the open-world
## "hero light"; the approved night, G-765: range 6 m, energy 0.35, no shadow). It lights people,
## vehicles and props, not the merged chunk meshes (G-259). It follows `player` when set (above
## the head, a little towards the camera), else a point ahead of the camera.
var player_light: OmniLight3D
const PLAYER_LIGHT_ENERGY := 0.35
const PLAYER_LIGHT_RANGE := 6.0
## The player's body (set by the game's wiring); null: follow the camera.
var player: Node3D = null
## Tone mapping (G-766): ACES by day (the golden hour as it was), AgX at night, which keeps the
## shadows readable where ACES crushes them. Switched with the night level past NIGHT_TONE, with
## exposure matched so the switch does not jump.
const NIGHT_TONE := 0.5
var night_tonemap: Environment.ToneMapper = Environment.TONE_MAPPER_AGX
## AgX at the same exposure reads darker in the mid-tones than ACES: this times the exposure.
const AGX_EXPOSURE := 1.0
## Colour grading (G-871, owner: push towards a cleaner "high graphics" look within the mobile
## budget). Cheap: it is a few extra ALU ops in the tonemap pass that already runs every frame, on
## top of ACES/AgX (G-766), never instead of it. Small numbers on purpose: this is a finishing
## pass, not a new look.
const ADJUST_CONTRAST := 1.06
const ADJUST_SATURATION := 1.1
## Bloom (G-871): one extra blur pass a frame, so it is a preset switch
## (`QualityApplier.apply_environment`), off on Low where the owner's own Adreno 613 auto-detects.
## A high threshold keeps it to real highlights (lit windows and signs, the sun itself) rather than
## blooming the whole sunlit scene; only the default single glow level is enabled, for one blur
## pass, not several.
const GLOW_INTENSITY := 0.25
const GLOW_HDR_THRESHOLD := 1.15
## At night the threshold drops and the glow grows (G-969): lamps, lit windows, signs and head and
## tail lights bloom, the neon-wet night; by day only real highlights do.
## G-1800: 0.5 at 0.82 -> 0.36 at 0.98, so the lamps and the lit road no longer bloom into white.
const NIGHT_GLOW_INTENSITY := 0.36
const NIGHT_GLOW_THRESHOLD := 0.98
## High's wide bloom (G-969): more blur levels mixed in (Medium keeps the engine's default levels).
const WIDE_GLOW_LEVELS: Array[float] = [0.0, 0.35, 1.0, 0.75, 0.5, 0.0, 0.0]
const DEFAULT_GLOW_LEVELS: Array[float] = [0.0, 0.0, 1.0, 0.0, 1.0, 0.0, 0.0]
## Light scattered towards the sun in the haze (G-967): the bright glare of a low sun through
## dust and sea air. Times the look's glow strength; none from the moon.
const SUN_SCATTER := 0.18
## Clouds (G-967): cover by hour (cumulus build through the day), overcast in the rain.
const CLOUD_COVER_DRY := 0.34
const CLOUD_COVER_NOON := 0.44
const CLOUD_COVER_RAIN := 0.96
## Cloud drift, texture repeats a real second.
const CLOUD_SPEED := 0.0016
## Real seconds between drift updates (a texel moves in about 2.5 s: steps never show).
const CLOUD_EVERY := 0.5
## The shops close (G-763): their light on the footpath fades out over the half hour before 22:00
## and comes back at 06:00.
const SHOPS_CLOSE := 22.0
const SHOPS_OPEN := 6.0
## The Settings choice Night brightness (Dark 0.72, Normal 1, Bright 1.38): scales the night's fill
## light and exposure only; the day is untouched.
var night_brightness: float = 1.0:
	set(value):
		night_brightness = clampf(value, 0.5, 2.0)
		_applied_hour = -100.0

## Colour grading (G-966): the grade now and its per-channel curve.
var grade: ColorGrade.Grade = null
var grade_texture: ImageTexture = null
## The lens over the picture (G-968): vignette, grain, heat haze, sun shafts; off on Low.
var lens: LensPass
## The cinematic look by quality level (`QualityApplier.apply_environment`): cloud layers in the
## sky (0 none), High's wide bloom, sky reflections (wet roads and car paint mirror the sky).
var cloud_layers: int = 0:
	set(value):
		cloud_layers = clampi(value, 0, 2)
		if _sky_material != null:
			_sky_material.set_shader_parameter(&"cloud_layers", cloud_layers)
var wide_glow: bool = false:
	set(value):
		wide_glow = value
		var levels := WIDE_GLOW_LEVELS if value else DEFAULT_GLOW_LEVELS
		for i in levels.size():
			environment.set_glow_level(i, levels[i])
var sky_reflections: bool = false:
	set(value):
		sky_reflections = value
		environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY if value else Environment.REFLECTION_SOURCE_DISABLED
static var _clouds: NoiseTexture2D = null

var _sky_material: ShaderMaterial
var _cloud_drift: float = 0.0
var _cloud_clock: float = 0.0
var _applied_hour: float = -100.0
var _applied_rain: float = -1.0
var _applied_haze: float = -1.0
var _wet: Array[BaseMaterial3D] = []


func _init(with_poles: bool = false) -> void:
	name = "CityEnvironment"
	environment = Environment.new()
	environment.background_mode = Environment.BG_SKY
	_sky_material = ShaderMaterial.new()
	_sky_material.shader = SKY_SHADER
	var sky := Sky.new()
	sky.sky_material = _sky_material
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	environment.fog_enabled = true
	environment.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	environment.fog_sky_affect = 0.0
	environment.fog_light_energy = 0.85
	environment.adjustment_enabled = true
	environment.adjustment_contrast = ADJUST_CONTRAST
	environment.adjustment_saturation = ADJUST_SATURATION
	# Off by default (Low); `QualityApplier.apply_environment` turns it on at Medium and High.
	environment.glow_enabled = false
	environment.glow_intensity = GLOW_INTENSITY
	environment.glow_hdr_threshold = GLOW_HDR_THRESHOLD
	# Screen, not soft light (G-969): soft light barely lifts a dark night, so lamps had no halo.
	environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	environment.fog_sun_scatter = 0.0
	_sky_material.set_shader_parameter(&"cloud_tex", cloud_texture())
	_sky_material.set_shader_parameter(&"cloud_layers", cloud_layers)
	grade_texture = ImageTexture.create_from_image(ColorGrade.curve_image(ColorGrade.Grade.new()))
	environment.adjustment_color_correction = grade_texture
	world_environment = WorldEnvironment.new()
	world_environment.environment = environment
	add_child(world_environment)
	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = SHADOW_REACH
	sun.shadow_bias = 0.02
	sun.shadow_normal_bias = 0.35
	sun.shadow_blur = 1.6
	sun.directional_shadow_pancake_size = 20.0
	add_child(sun)
	rain = RainView.new(RAIN_DROPS)
	add_child(rain)
	street_lights = StreetLights.new(with_poles)
	add_child(street_lights)
	player_light = OmniLight3D.new()
	player_light.name = "PlayerLight"
	player_light.light_color = Color(0.86, 0.9, 1.0)
	player_light.omni_range = PLAYER_LIGHT_RANGE
	player_light.omni_attenuation = 1.6
	player_light.shadow_enabled = false
	player_light.light_cull_mask = 0xFFFFF & ~ChunkBuilder.RENDER_LAYER
	player_light.light_energy = 0.0
	player_light.visible = false
	add_child(player_light)
	lens = LensPass.new()
	add_child(lens)


## The sky's cloud noise (G-967): one 256 px seamless greyscale texture, made once on a worker
## thread by the engine (no file, nothing in the APK). Until it is ready the sky draws clear.
static func cloud_texture() -> NoiseTexture2D:
	if _clouds == null:
		var noise := FastNoiseLite.new()
		noise.seed = 2026
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise.frequency = 0.012
		noise.fractal_type = FastNoiseLite.FRACTAL_FBM
		noise.fractal_octaves = 5
		noise.fractal_gain = 0.52
		_clouds = NoiseTexture2D.new()
		_clouds.width = 256
		_clouds.height = 256
		_clouds.seamless = true
		_clouds.generate_mipmaps = true
		_clouds.noise = noise
	return _clouds


func _ready() -> void:
	_apply(true)


## Make a ground or road material look wet in the rain (darker, glossier).
func register_wet(material: BaseMaterial3D) -> void:
	if material == null or _wet.has(material):
		return
	material.set_meta(&"dry_roughness", material.roughness)
	material.set_meta(&"dry_albedo", material.albedo_color)
	_wet.append(material)
	_apply_wet(Weather.rain_level())


func set_haze(amount: float) -> void:
	place_haze = clampf(amount if not is_nan(amount) else 1.0, 0.5, 3.0)


func _process(dt: float) -> void:
	_apply(false)
	var cam := camera if camera != null else get_viewport().get_camera_3d()
	var at := cam.global_position if cam != null else Vector3.ZERO
	rain.step(dt, at, Weather.rain_level(), look.night)
	street_lights.wet = Weather.rain_level()
	street_lights.shop_open = shops_open(look.hour)
	street_lights.step(dt, at, look.night)
	var glow := clampf((look.night - 0.3) / 0.7, 0.0, 1.0)
	var on_player := player != null and is_instance_valid(player) and player.is_inside_tree()
	player_light.visible = glow > 0.01 and (cam != null or on_player)
	if player_light.visible:
		if on_player:
			# Above the head and a little towards the camera, so the face and chest the camera sees are lit.
			var toward := Vector3.ZERO
			if cam != null:
				toward = cam.global_position - player.global_position
				toward.y = 0.0
				toward = toward.normalized() if toward.length_squared() > 0.01 else Vector3.ZERO
			player_light.global_position = player.global_position + Vector3(0.0, 2.1, 0.0) + toward * 1.2
		else:
			player_light.global_position = at - cam.global_basis.z * 4.0 + Vector3(0.0, 1.5, 0.0)
		player_light.light_energy = PLAYER_LIGHT_ENERGY * glow * night_brightness
	if cloud_layers > 0:
		_cloud_drift = fposmod(_cloud_drift + dt * CLOUD_SPEED, 64.0)
		_cloud_clock -= dt
		if _cloud_clock <= 0.0:
			_cloud_clock = CLOUD_EVERY
			_sky_material.set_shader_parameter(&"cloud_drift", _cloud_drift)
	if lens.level > 0 and cam != null:
		_step_lens(dt, cam)


## The sun and the horizon on screen for the lens (G-968).
func _step_lens(dt: float, cam: Camera3D) -> void:
	var size := get_viewport().get_visible_rect().size
	if size.x < 1.0 or size.y < 1.0:
		return
	var aspect := size.x / size.y
	var sun := screen_uv(cam, aspect, look.sun_sky)
	var flat := -cam.global_basis.z
	flat.y = 0.0
	var horizon_y := 0.5
	if flat.length_squared() > 0.0001:
		var h := screen_uv(cam, aspect, flat.normalized())
		if h.z > 0.0:
			horizon_y = clampf(h.y, -1.0, 2.0)
	lens.step(dt, aspect, Vector2(sun.x, sun.y), sun.z > 0.0, look.light_color, shaft_amount(look), heat_amount(look), horizon_y)


## Where a direction (a point at infinity) falls on the screen, from the camera's own field of
## view and the given aspect: x, y in UV (0..1 on screen, beyond it off screen), z 1 in front of
## the camera, 0 behind.
static func screen_uv(cam: Camera3D, aspect: float, direction: Vector3) -> Vector3:
	var local := cam.global_basis.inverse() * direction
	if local.z >= -0.0001:
		return Vector3(-9.0, -9.0, 0.0)
	var half_v := tan(deg_to_rad(cam.fov) * 0.5)
	var half_h := half_v * aspect
	if cam.keep_aspect == Camera3D.KEEP_WIDTH:
		half_h = half_v
		half_v = half_h / aspect
	var x := (local.x / -local.z) / half_h
	var y := (local.y / -local.z) / half_v
	return Vector3(0.5 + 0.5 * x, 0.5 - 0.5 * y, 1.0)


## Sun shafts: strongest for a low clear sun (golden hour, morning), none at night or in rain.
static func shaft_amount(l: Lighting.Look) -> float:
	var elevation := rad_to_deg(asin(clampf(l.sun_sky.y, -1.0, 1.0)))
	var low := 1.0 - smoothstep(18.0, 45.0, elevation)
	var up := smoothstep(-1.0, 3.0, elevation)
	return low * up * (1.0 - l.night) * (1.0 - l.rain)


## Heat haze: hot dry hours only (11:00 to 16:30, strongest at 13:30-14:30).
static func heat_amount(l: Lighting.Look) -> float:
	var h := l.hour
	var rise := smoothstep(11.0, 13.0, h)
	var fall := 1.0 - smoothstep(15.0, 16.5, h)
	return rise * fall * (1.0 - l.rain)


## 1 while the shops are open, 0 from 22:00 to 06:00, fading over the half hour before closing.
static func shops_open(hour: float) -> float:
	var h := Lighting.wrap_hour(hour)
	if h < SHOPS_OPEN or h >= SHOPS_CLOSE:
		return 0.0
	return clampf((SHOPS_CLOSE - h) / 0.5, 0.0, 1.0)


## Turn the clock, the rain and the place into lights, sky, fog and exposure.
func _apply(force: bool) -> void:
	var clock: GameClock = GameLoop.clock
	var hour := clock.hour
	var wet := Weather.rain_level()
	var moved := absf(hour - _applied_hour)
	# The rain's end values (0 dry, 1 soaked) are always applied: a fade's last step can be smaller
	# than the 0.01 threshold and left the ground a little wet for good.
	var rain_settled := absf(wet - _applied_rain) < 0.01 and (wet == _applied_rain or (wet > 0.0 and wet < 1.0))
	if not force and minf(moved, 24.0 - moved) < HOUR_STEP and rain_settled and place_haze == _applied_haze:
		return
	_applied_hour = hour
	_applied_rain = wet
	_applied_haze = place_haze
	look = Lighting.at(hour, wet)
	sun.light_color = look.light_color
	sun.light_energy = look.light_intensity * SUN_ENERGY
	# Godot lights shine along their -Z: point it from the light towards the ground.
	sun.basis = Basis.looking_at(-look.light, Vector3.FORWARD if absf(look.light.y) > 0.999 else Vector3.UP)
	environment.ambient_light_color = look.hemi_sky.lerp(look.hemi_ground, 0.3)
	var bright := lerpf(1.0, night_brightness, look.night)
	environment.ambient_light_energy = look.hemi_intensity * AMBIENT_ENERGY * bright
	var exposure := look.exposure * lerpf(1.0, sqrt(night_brightness), look.night)
	if look.night >= NIGHT_TONE and night_tonemap != Environment.TONE_MAPPER_ACES:
		environment.tonemap_mode = night_tonemap
		exposure *= AGX_EXPOSURE if night_tonemap == Environment.TONE_MAPPER_AGX else 1.0
	else:
		environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	environment.tonemap_exposure = exposure
	environment.fog_light_color = look.horizon
	var haze := look.haze * place_haze
	# Exponential haze (depth fog draws nothing on the Compatibility renderer): about 89 % at the
	# far edge, so the streaming edge melts into the horizon; thicker at golden hour and in rain.
	var air := air_depth.y > air_depth.x and RenderingServer.get_current_rendering_method() != "gl_compatibility"
	if air or depth_haze.y > depth_haze.x:
		# Thicker haze (golden hour, rain, the coast) begins nearer, like the exponential one.
		var span := air_depth if air else depth_haze * view_reach
		environment.fog_mode = Environment.FOG_MODE_DEPTH
		environment.fog_depth_begin = span.x / (1.0 + (haze - 1.0) * 0.6)
		environment.fog_depth_end = span.y
		environment.fog_depth_curve = DEPTH_HAZE_CURVE
		environment.fog_density = DEPTH_HAZE_MAX
	else:
		environment.fog_mode = Environment.FOG_MODE_EXPONENTIAL
		environment.fog_density = FOG_EDGE / (fog_far * maxf(view_reach, air_reach) / (1.0 + (haze - 1.0) * 0.6))
	_sky_material.set_shader_parameter(&"zenith", look.zenith)
	_sky_material.set_shader_parameter(&"horizon", look.horizon)
	_sky_material.set_shader_parameter(&"ground", look.hemi_ground)
	_sky_material.set_shader_parameter(&"glow", look.glow)
	_sky_material.set_shader_parameter(&"glow_strength", look.glow_strength)
	_sky_material.set_shader_parameter(&"sun_dir", look.sun_sky)
	_sky_material.set_shader_parameter(&"sun_disc", look.sun_disc)
	_sky_material.set_shader_parameter(&"moon_dir", look.moon)
	_sky_material.set_shader_parameter(&"moonlight", look.moonlight)
	_apply_cinematic(look)
	RenderingServer.global_shader_parameter_set(WeatherService.NIGHT_PARAM, look.night)
	night_level = look.night
	_apply_wet(wet)


## The grade, the glow, the sun's glare in the haze and the clouds for a look (G-966, G-967,
## G-969). Cheap: runs with `_apply`, at most every half game minute.
func _apply_cinematic(l: Lighting.Look) -> void:
	var g := ColorGrade.at(l.hour, l.rain, l.night)
	if ColorGrade.distance(g, grade) > ColorGrade.EPSILON:
		grade = g
		grade_texture.update(ColorGrade.curve_image(g))
	environment.adjustment_contrast = ADJUST_CONTRAST * grade.contrast
	environment.adjustment_saturation = ADJUST_SATURATION * grade.saturation
	var glow := clampf((l.night - 0.3) / 0.7, 0.0, 1.0)
	environment.glow_intensity = lerpf(GLOW_INTENSITY, NIGHT_GLOW_INTENSITY, glow)
	environment.glow_hdr_threshold = lerpf(GLOW_HDR_THRESHOLD, NIGHT_GLOW_THRESHOLD, glow)
	environment.fog_sun_scatter = SUN_SCATTER * l.glow_strength * (1.0 - l.night) * (1.0 - 0.8 * l.rain)
	_sky_material.set_shader_parameter(&"halo", 0.35 * l.sun_disc * (1.0 - l.night))
	var noon := smoothstep(9.0, 13.0, l.hour) * (1.0 - smoothstep(15.0, 18.0, l.hour))
	var cover := lerpf(lerpf(CLOUD_COVER_DRY, CLOUD_COVER_NOON, noon), CLOUD_COVER_RAIN, l.rain)
	_sky_material.set_shader_parameter(&"cloud_cover", cover)
	# Lit tops take the sunlight (dimmer as it fades), undersides the sky's own blue-grey; at night
	# both sink into the dark sky with a little city glow from below.
	var day := clampf(l.light_intensity / 2.0, 0.0, 1.0) * (1.0 - l.night)
	var lit := l.horizon.lerp(l.light_color, 0.55).lerp(Color(0.86, 0.86, 0.88), 0.5 * l.rain)
	var shade := l.zenith.lerp(l.horizon, 0.55).darkened(0.18)
	var night_cloud := l.zenith.lerp(Color(0.32, 0.24, 0.2), 0.35)
	_sky_material.set_shader_parameter(&"cloud_lit", night_cloud.lerp(lit, maxf(day, 0.25 * (1.0 - l.night))))
	_sky_material.set_shader_parameter(&"cloud_shade", night_cloud.darkened(0.3).lerp(shade, maxf(day, 0.25 * (1.0 - l.night))))


func _apply_wet(wet: float) -> void:
	for m in _wet:
		var dry_r: float = m.get_meta(&"dry_roughness", 0.9)
		var dry_c: Color = m.get_meta(&"dry_albedo", Color.WHITE)
		m.roughness = lerpf(dry_r, 0.18, wet * 0.85)
		m.albedo_color = dry_c.darkened(0.28 * wet * (1.0 - 0.6 * night_level))
