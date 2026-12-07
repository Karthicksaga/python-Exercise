class_name CityMaterials
extends RefCounted
## Materials shared by every chunk, created once (decision G-52): one per atlas, so a chunk is
## a handful of draw calls whatever it holds. Textures are baked PNGs
## (`tools/bake_city_textures.gd`); a missing texture leaves the vertex colours alone, so the
## city still draws (and tests run) before a bake.
##
## `set_night` and `set_wet` are the hooks for the time of day and weather (owned by the
## environment work): windows and shops glow after dark, paved ground darkens in the rain.

const GROUND_SHADER := preload("res://src/game_engine/city/shaders/ground.gdshader")
const WATER_SHADER := preload("res://src/game_engine/city/shaders/water.gdshader")
## The walls' shader (G-760): the StandardMaterial3D look plus the lamp light baked into UV2.
const WALLS_SHADER := preload("res://src/game_engine/city/shaders/walls.gdshader")

## Walls: `walls.gdshader` (facade atlas x vertex colour, lit windows at night, baked lamp light).
var walls: ShaderMaterial
var roofs: StandardMaterial3D
var kit: StandardMaterial3D
var ground: ShaderMaterial
## Vertex colours only: street furniture, props, far buildings.
var objects: StandardMaterial3D
## Trees, palms, bushes and grass (G-382): `trees.gdshader` on the one atlas, wind in the vertex stage.
var trees: ShaderMaterial
var landmark: StandardMaterial3D
## Rivers, canals, ponds (G-152): `water.gdshader`.
var water: ShaderMaterial
## Bridges, flyovers, ramps, covers (G-151): vertex colours, both sides.
var decks: StandardMaterial3D
## The road grain normal map was found (G-971).
var has_road_normal: bool = false
## Textures that were found, by file name.
var loaded: PackedStringArray = PackedStringArray()


static func _texture(name: String, out: PackedStringArray) -> Texture2D:
	var path := CityAtlas.DIR.path_join(name)
	if not ResourceLoader.exists(path):
		return null
	var t := load(path) as Texture2D
	if t != null:
		out.append(name)
	return t


static func _vertex_coloured(roughness: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = roughness
	# No specular term on the city's rough surfaces (G-343): at roughness 0.8-1 it adds almost
	# nothing by day, costs a GGX evaluation a pixel, and is the suspect for the single-pixel white
	# dots the owner's Adreno 613 drew on window glass and walls (half-precision specular).
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


static func create() -> CityMaterials:
	var c := CityMaterials.new()
	c.walls = ShaderMaterial.new()
	c.walls.shader = WALLS_SHADER
	var facade := _texture("facade.png", c.loaded)
	if facade != null:
		c.walls.set_shader_parameter(&"albedo_tex", facade)
	var glow := _texture("facade_glow.png", c.loaded)
	if glow != null:
		c.walls.set_shader_parameter(&"glow_tex", glow)
	c.walls.set_shader_parameter(&"lamp_sodium", RoadLamps.COOL)
	c.walls.set_shader_parameter(&"lamp_white", RoadLamps.WARM)
	c.roofs = _vertex_coloured(1.0)
	c.roofs.albedo_texture = _texture("roof_tiles.png", c.loaded)
	c.roofs.cull_mode = BaseMaterial3D.CULL_DISABLED
	c.kit = _vertex_coloured(0.8)
	c.kit.albedo_texture = _texture("kit.png", c.loaded)
	c.kit.texture_repeat = false
	c.kit.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	c.kit.alpha_scissor_threshold = 0.5
	c.kit.cull_mode = BaseMaterial3D.CULL_DISABLED
	var kit_glow := _texture("kit_glow.png", c.loaded)
	if kit_glow != null:
		c.kit.emission_enabled = true
		c.kit.emission_texture = kit_glow
		c.kit.emission = Color.BLACK
		c.kit.emission_energy_multiplier = 0.0
	c.ground = ShaderMaterial.new()
	c.ground.shader = GROUND_SHADER
	var atlas := _texture("ground.png", c.loaded)
	if atlas == null:
		atlas = _fallback_ground()
	c.ground.set_shader_parameter("atlas", atlas)
	c.ground.set_shader_parameter("tiles", float(CityAtlas.GROUND_TILES))
	c.ground.set_shader_parameter(&"lamp_sodium", RoadLamps.COOL)
	c.ground.set_shader_parameter(&"lamp_white", RoadLamps.WARM)
	# Road grain (G-971): the CC0 asphalt normal map; off (strength 0) until a preset with ground
	# detail turns it on, and when the texture is missing.
	var road_normal := _texture("road_normal.png", c.loaded)
	if road_normal != null:
		c.ground.set_shader_parameter(&"detail_normal", road_normal)
		c.has_road_normal = true
	c.objects = _vertex_coloured(0.85)
	c.trees = TreeKit.make_material()
	c.landmark = _vertex_coloured(0.82)
	c.decks = _vertex_coloured(0.9)
	c.decks.cull_mode = BaseMaterial3D.CULL_DISABLED
	c.water = ShaderMaterial.new()
	c.water.shader = WATER_SHADER
	return c


## Plain colours per ground layer, used until the atlas is baked.
static func _fallback_ground() -> ImageTexture:
	var colours: Array[Color] = [Color.hex(0x4a4c52ff), Color.hex(0xb9b2a6ff), Color.hex(0x5f9a4eff), Color.hex(0xe9d6a6ff), Color.hex(0x3f7fa6ff), Color.hex(0xf0efe6ff), Color.hex(0xdeba34ff), Color.hex(0xb9a37cff), Color.hex(0x57585cff), Color.hex(0xa9a79fff), Color.hex(0xb4aea3ff), Color.hex(0x966249ff), Color.hex(0xe0ddd2ff), Color.hex(0x1d1c1eff), Color.hex(0xe0b92cff), Color.hex(0xbdbab0ff), Color.hex(0x7d7a74ff), Color.hex(0x8a5a3aff), Color.hex(0x6a5744ff), Color.hex(0xb4553bff), Color.hex(0x4a3a2eff)]
	var img := Image.create(CityAtlas.GROUND_TILES * 4, 4, false, Image.FORMAT_RGB8)
	for i in colours.size():
		img.fill_rect(Rect2i(i * 4, 0, 4, 4), colours[i])
	return ImageTexture.create_from_image(img)


## Lighting per vertex instead of per pixel (the Low preset, G-342): the city is flat walls,
## roofs and ground whose normals do not change across a face, so the sun and the ambient light
## look the same; the pixel shaders lose their lighting loop and the specular term (the glossy
## glint on the ground and walls). Shadows are still sampled per pixel. Live: the ground and water
## swap to a vertex-lit copy of their shader (made once, on first use).
var flat: bool = false
## The hero landmarks' own atlas materials (`LandmarkModels.atlas_material`, one per landmark that
## has an atlas, G-390): they follow the same lighting mode as the shared ones (G-452).
var heroes: Array[StandardMaterial3D] = []
static var _vertex_shaders: Dictionary[Shader, Shader] = {}


func set_flat(on: bool) -> void:
	if on == flat:
		return
	flat = on
	var mode := BaseMaterial3D.SHADING_MODE_PER_VERTEX if on else BaseMaterial3D.SHADING_MODE_PER_PIXEL
	for m: StandardMaterial3D in [roofs, kit, objects, landmark, decks]:
		if m != null:
			m.shading_mode = mode
	for m in heroes:
		m.shading_mode = mode
	if walls != null:
		walls.shader = vertex_lit(WALLS_SHADER) if on else WALLS_SHADER
	ground.shader = vertex_lit(GROUND_SHADER) if on else GROUND_SHADER
	trees.shader = vertex_lit(TreeKit.SHADER) if on else TreeKit.SHADER
	water.shader = vertex_lit(WATER_SHADER) if on else WATER_SHADER


## Road grain on or off (G-971): the ground shader's `detail` already gates it; this sets its
## strength (0 where the texture is missing).
const ROAD_NORMAL_STRENGTH := 0.45


func set_road_grain(on: bool) -> void:
	ground.set_shader_parameter(&"normal_strength", ROAD_NORMAL_STRENGTH if on and has_road_normal else 0.0)


## The ground's lite path on or off (G-1269, Low): cheaper atlas read, no road-tone noise.
func set_ground_lite(on: bool) -> void:
	ground.set_shader_parameter(&"lite", on)


## A hero landmark's material joins the set: it takes the lighting mode in force now (main
## thread; the worker that built it knows nothing of the preset).
func add_hero(m: StandardMaterial3D) -> void:
	if m == null or heroes.has(m):
		return
	heroes.append(m)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX if flat else BaseMaterial3D.SHADING_MODE_PER_PIXEL


## A copy of `shader` lit per vertex, without the specular term (cached).
static func vertex_lit(shader: Shader) -> Shader:
	if not _vertex_shaders.has(shader):
		var copy := Shader.new()
		copy.code = shader.code.replace("render_mode ", "render_mode vertex_lighting, ").replace("specular_schlick_ggx", "specular_disabled")
		_vertex_shaders[shader] = copy
	return _vertex_shaders[shader]


## The walls' lit-window glow now (tests: it follows the night).
func window_glow() -> float:
	return float(walls.get_shader_parameter(&"glow_energy"))


## 0 by day, 1 at night: lit windows and open shops glow. (The baked lamp light reads the global
## `city_night` itself.)
func set_night(night: float) -> void:
	walls.set_shader_parameter(&"glow_energy", night * 1.15)
	kit.emission_energy_multiplier = night * 1.15
	trees.set_shader_parameter(&"night", night)


## 0 dry, 1 soaked; `night` (0 day, 1 night) keeps a wet street's brightness at night (G-764).
func set_wet(wet: float, night: float = 0.0) -> void:
	ground.set_shader_parameter("wet", wet)
	water.set_shader_parameter("wet", wet)
	trees.set_shader_parameter(&"wet", wet)
	# A wet wall darkens a little by day; at night the street keeps its brightness (G-764: the rain
	# no longer darkens an already dark night).
	var shade := 1.0 - 0.12 * wet * (1.0 - 0.75 * clampf(night, 0.0, 1.0))
	walls.set_shader_parameter(&"albedo_tint", Color(shade, shade, shade))
	roofs.roughness = 1.0 - 0.45 * wet
