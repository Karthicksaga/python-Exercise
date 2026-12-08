// The flat layers of a chunk in one draw call (GroundMeshes): floor(UV.x / 1024) picks a tile of
// the ground atlas (asphalt, paving, grass, sand, water, paint, kerb, earth) and UV repeats inside it.
// Explicit gradients keep the mipmap choice smooth across the tile seams made by fract().
// Layers 8 and up are ground covers (G-154): a base tile (grass or sand) tinted per cover, with a
// slow two-octave value noise so parks, meadows and scrub are not one flat colour. The noise
// repeats every PERIOD repeats and GroundMeshes counts repeats from a multiple of PERIOD, so it
// continues across chunk edges.
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float tiles = 8.0;
// Wet look (rain, owned by Sound/Environment later): darkens and smooths the paved layers.
uniform float wet : hint_range(0.0, 1.0) = 0.0;
// Quality (G-252): false skips the ground covers' noise (eight value-noise lookups a pixel),
// the lighter ground of the Low preset; covers keep their tint.
uniform bool detail = true;
// Road grain (G-971): a tileable normal map from a CC0 asphalt photograph tilts paved pixels so
// the sun's glint and the wet shine break up; 0 strength (no texture, or Low) skips it.
uniform sampler2D detail_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float normal_strength = 0.0;
// Lite (G-1269, Low on phones): the atlas read with an explicit mip level (textureLod) instead of
// explicit gradients (textureGrad is slow on Adreno 6xx) and no road-tone noise (four sin hashes a
// pixel); the ground was 14 ms of the owner's 38 ms GPU frame. Off: the shader as before.
uniform bool lite = false;
// Lamp light baked into UV2 at chunk build (LampBake, G-760): x sodium, y white; added as
// albedo x light x night. On a wet road at night the pools shine more (G-764).
uniform vec3 lamp_sodium : source_color = vec3(1.0, 0.651, 0.302);
uniform vec3 lamp_white : source_color = vec3(1.0, 0.8, 0.54);
uniform float lamp_gain = 2.0;
// Where several lamps add up the road stops short of white (G-1800): light x / (1 + knee x).
uniform float lamp_knee = 0.4;
uniform float lamp_wet_gain = 0.8;
global uniform float city_night;

// The layer rides in u (GroundMeshes.LAYER_U): vertex colours and UV2 did not reach this shader
// reliably under the Compatibility renderer.
const float LAYER_U = 1024.0;
const float PERIOD = 16.0;
const int COVERS = 12;

varying flat float ground_layer;
// Ground covers (GroundMeshes.COVER_*): base tile, tint, noise strength.
const float COVER_BASE[COVERS] = float[](2.0, 2.0, 2.0, 2.0, 2.0, 2.0, 2.0, 2.0, 3.0, 7.0, 1.0, 7.0);
const vec3 COVER_TINT[COVERS] = vec3[](
	vec3(0.84, 0.88, 0.72),  // lawn (parks, gardens): toned down, sun-dried
	vec3(1.12, 1.06, 0.74),  // meadow (dry grass)
	vec3(0.92, 0.86, 0.66),  // scrub
	vec3(0.70, 0.80, 0.68),  // forest floor
	vec3(0.62, 0.74, 0.62),  // mangrove and wetland
	vec3(0.98, 1.10, 0.80),  // farmland (paddy)
	vec3(0.86, 0.96, 0.74),  // sport pitch
	vec3(0.92, 0.94, 0.84),  // cemetery
	vec3(1.00, 0.97, 0.92),  // bare ground and salt pans (sand tile)
	vec3(1.25, 0.62, 0.46),  // running track (clay over the earth tile)
	vec3(0.78, 0.50, 0.44),  // playground and hard courts (rubber over the paving tile)
	vec3(0.70, 0.60, 0.50)   // allotments (tilled soil over the earth tile)
);
const float COVER_NOISE[COVERS] = float[](0.10, 0.18, 0.26, 0.16, 0.18, 0.12, 0.05, 0.12, 0.14, 0.10, 0.06, 0.30);

float hash2(vec2 p) {
	p = mod(p, PERIOD);
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// Value noise with a period of PERIOD cells.
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash2(i);
	float b = hash2(i + vec2(1.0, 0.0));
	float c = hash2(i + vec2(0.0, 1.0));
	float d = hash2(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void vertex() {
	// Decode the atlas layer in the highp vertex stage so large U offsets (20,480+ on road layers)
	// do not collapse into FP16 mediump precision quantization in mobile fragment shaders.
	ground_layer = floor(UV.x / LAYER_U);
	UV.x -= ground_layer * LAYER_U;
}

void fragment() {
	float l = ground_layer;
	vec2 uv = UV;
	int cover = int(l) - 8;
	float tile = l;
	if (cover >= 0 && cover < COVERS) {
		tile = COVER_BASE[cover];
	} else if (l > 19.5) {
		// Road detail layers 20 and up (CityAtlas.GROUND_ASPHALT_WORN...) live in tiles 8 and up.
		tile = l - 12.0;
	}
	vec2 inner = fract(uv);
	// A few texels in from the tile's edges, so neighbouring tiles never bleed in at a distance.
	float edge = 8.0 / 256.0;
	inner = clamp(inner, edge, 1.0 - edge);
	vec2 coord = vec2((tile + inner.x) / tiles, inner.y);
	// Mip level capped at 3 (8-texel footprint, inside the inset): far away a coarser mip would
	// average neighbouring tiles and draw seams; the haze hides the aliasing instead.
	vec2 gx = dFdx(uv);
	vec2 gy = dFdy(uv);
	float g = max(length(gx), length(gy));
	float cap = min(1.0, (1.0 / 32.0) / max(g, 1e-6));
	vec2 dx = gx * cap / vec2(tiles, 1.0);
	vec2 dy = gy * cap / vec2(tiles, 1.0);
	vec4 c;
	if (lite) {
		// The same capped footprint as textureGrad's, as a mip level of the 256-texel tile.
		c = textureLod(atlas, coord, max(0.0, log2(max(g * cap, 1e-6) * 256.0)));
	} else {
		c = textureGrad(atlas, coord, dx, dy);
	}
	vec3 rgb = c.rgb;
	if (cover >= 0 && cover < COVERS) {
		float n = 0.5;
		if (detail) {
			// Two octaves: patches of about 4 and 1 repeats (24 m and 6 m at the green scale).
			n = vnoise(uv / 4.0) * 0.65 + vnoise(uv) * 0.35;
		}
		rgb *= COVER_TINT[cover] * (1.0 + (n - 0.5) * 2.0 * COVER_NOISE[cover]);
	}
	// Road surfaces drift in tone over nine metres or so (wear, dust, old patching): one octave of
	// the continuous noise, only on asphalt, worn asphalt and concrete (road detail, G-311).
	if (detail && !lite && (l < 0.5 || (l > 19.5 && l < 21.5))) {
		rgb *= 0.88 + 0.24 * vnoise(uv);
	}
	float paved = (l < 1.5 || l > 19.5) ? 1.0 : 0.0;
	// Rain darkens paved ground by day; at night the street keeps its brightness (G-764).
	ALBEDO = rgb * (1.0 - 0.35 * wet * paved * (1.0 - 0.8 * city_night));
	// Water is smooth, asphalt and stone rough.
	ROUGHNESS = (l > 3.5 && l < 4.5) ? 0.2 : mix(0.95, 0.35, wet * paved);
	// Standing water on wet paving (G-971): patches a few metres across go nearly mirror-smooth and
	// a little darker, so the sky (High's reflections) and the lamps catch in pools, not in one even
	// gloss. Only while wet and with detail on (not Low): nothing is computed on a dry street.
	float pool = 0.0;
	if (detail && wet > 0.01 && paved > 0.5) {
		pool = smoothstep(0.56, 0.72, vnoise(uv + vec2(7.0, 3.0))) * wet;
		ROUGHNESS = mix(ROUGHNESS, 0.04, pool);
		ALBEDO *= 1.0 - 0.22 * pool;
	}
	if (detail && normal_strength > 0.0 && paved > 0.5) {
		// Water fills the grain: pools stay flat.
		vec2 g2 = texture(detail_normal, uv).xy * 2.0 - 1.0;
		float s = normal_strength * (0.6 + 0.4 * wet) * (1.0 - pool);
		NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(g2.x * s, 0.0, g2.y * s, 0.0)).xyz);
	}
	// Muddy puddles (road condition, G-315): shiny, shinier still after rain, no reflection pass.
	if (l > 29.5 && l < 30.5) {
		ROUGHNESS = mix(0.3, 0.05, wet);
		rgb *= 1.0 - 0.25 * wet;
		ALBEDO = rgb;
	}
	SPECULAR = lite ? 0.0 : 0.3;
	vec3 lamp = UV2.x * lamp_sodium + UV2.y * lamp_white;
	lamp /= 1.0 + lamp_knee * (UV2.x + UV2.y);
	EMISSION = ALBEDO * lamp * (lamp_gain * city_night * (1.0 + lamp_wet_gain * wet * paved));
}
