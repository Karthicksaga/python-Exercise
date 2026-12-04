// Kurinji Hill's slopes (G-893) drawn with the city's own ground tiles (`ground.png`, `CityAtlas`):
// the grass tile tinted as the city's scrub and forest-floor covers, the laterite tile on the road
// cuts and verges, the earth tile darkened for bare rock. The model's vertex colours are not colours
// but the tiles' weights (`tools/hill/build_hill.py` `terrain_colours`): red laterite, green rock,
// blue forest floor. Tiles repeat every REPEAT metres of the hill's ground plan, as the city's do.
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// No anisotropic filtering: on a steep face its long footprint reached the next tile of the atlas
// (paving beside the grass) and drew pale lines along the tile seams.
uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform float tiles = 21.0;
uniform float wet : hint_range(0.0, 1.0) = 0.0;
// The falls' cliff (a wall): tiles follow the mesh's UVs (along, up) instead of the ground plan.
uniform bool wall = false;

const float REPEAT = 6.0;
const float TILE_GRASS = 2.0;
const float TILE_EARTH = 7.0;
const float TILE_LATERITE = 11.0;
// The city's cover tints (ground.gdshader COVER_TINT): scrub and forest floor.
const vec3 SCRUB = vec3(0.92, 0.86, 0.66);
const vec3 FOREST = vec3(0.70, 0.80, 0.68);

varying vec2 plan;

float hash2(vec2 p) {
	return fract(sin(dot(mod(p, 64.0), vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash2(i), hash2(i + vec2(1.0, 0.0)), f.x), mix(hash2(i + vec2(0.0, 1.0)), hash2(i + vec2(1.0, 1.0)), f.x), f.y);
}

vec3 tile(float t, vec2 uv) {
	vec2 inner = clamp(fract(uv), 16.0 / 256.0, 1.0 - 16.0 / 256.0);
	vec2 gx = dFdx(uv);
	vec2 gy = dFdy(uv);
	float g = max(length(gx), length(gy));
	float cap = min(1.0, (1.0 / 64.0) / max(g, 1e-6));
	return textureGrad(atlas, vec2((t + inner.x) / tiles, inner.y), gx * cap / vec2(tiles, 1.0), gy * cap / vec2(tiles, 1.0)).rgb;
}

void vertex() {
	plan = wall ? UV : VERTEX.xz / REPEAT;
}

void fragment() {
	vec3 grass = tile(TILE_GRASS, plan);
	float n = vnoise(plan / 4.0) * 0.65 + vnoise(plan) * 0.35;
	vec3 cover = grass * mix(SCRUB, FOREST, COLOR.b) * (1.0 + (n - 0.5) * 0.4);
	vec3 rgb = mix(cover, tile(TILE_LATERITE, plan), clamp(COLOR.r, 0.0, 1.0));
	// Rock: the earth tile's grain, greyed (the hill's granite, not its soil).
	vec3 earth = tile(TILE_EARTH, plan);
	float grain = dot(earth, vec3(0.3, 0.55, 0.15));
	vec3 rock = mix(vec3(grain), earth, 0.25) * vec3(0.72, 0.71, 0.7);
	rgb = mix(rgb, rock, clamp(COLOR.g, 0.0, 1.0));
	ALBEDO = rgb * (1.0 - 0.25 * wet);
	ROUGHNESS = 0.95;
	SPECULAR = 0.2;
}
