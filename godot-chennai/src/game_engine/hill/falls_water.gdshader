// Thendral Falls' moving water (G-894, G-896), modelled on how real falls read from a few metres:
// - the sheet: clear green water at the lip that breaks into white, aerated strands as it falls and
//   speeds up (the streaks stretch and move faster lower down), ragged edges that shift, a white
//   plunge where it meets the pool;
// - the plunge foam (`mode` 1): white churn round the impact thinning outwards, rings spreading;
// - the streams (`speed` low): clear water with white flecks over the stones.
// The model's UVs run downstream (`tools/hill/build_hill.py` WATER_REPEAT metres a repeat); the foam
// disc's UVs are 0..1 across it. `flow` (0..1, the season) thins the water. No textures: a few
// value-noise lookups a pixel, cheap enough for the Compatibility renderer.
shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_opaque, diffuse_burley, specular_schlick_ggx;

uniform float flow : hint_range(0.0, 1.0) = 1.0;
// Repeats a second down the water at the top (the falls speed up below it).
uniform float speed = 1.6;
uniform vec3 clear : source_color = vec3(0.16, 0.34, 0.32);
uniform vec3 foam : source_color = vec3(0.86, 0.9, 0.9);
// v at which the sheet meets the pool (its height / WATER_REPEAT); 0: a stream.
uniform float foot = 0.0;
// 0 the sheet or a stream, 1 the plunge foam on the pool.
uniform int mode = 0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	if (mode == 1) {
		vec2 c = UV - 0.5;
		float r = length(c) * 2.0;
		float a = atan(c.y, c.x);
		float churn = vnoise(vec2(a * 3.0, r * 6.0 - TIME * 1.4)) * 0.6 + vnoise(vec2(a * 7.0 + TIME * 0.3, r * 14.0 - TIME * 2.6)) * 0.4;
		float rings = smoothstep(0.75, 1.0, sin(r * 22.0 - TIME * 3.0) * 0.5 + 0.5) * (1.0 - r);
		float white = smoothstep(1.0, 0.15, r) * (0.55 + 0.45 * churn) * (0.4 + 0.6 * flow);
		ALBEDO = mix(clear, foam, clamp(white + rings * 0.3, 0.0, 1.0));
		ALPHA = clamp(white * 0.9 + rings * 0.25 * flow, 0.0, 0.9) * smoothstep(1.0, 0.85, r);
		ROUGHNESS = 0.6;
		SPECULAR = 0.3;
	} else {
		bool sheet = foot > 0.0;
		// Down the fall the water speeds up: streaks stretch and run faster lower down.
		float t = sheet ? clamp(UV.y / foot, 0.0, 1.0) : 0.5;
		float stretch = sheet ? mix(0.6, 0.18, t) : 0.45;
		float run = TIME * speed * (sheet ? (1.0 + 2.2 * t) : 1.0) * 3.0;
		vec2 p = vec2(UV.x * 9.0, UV.y * 3.0 * stretch - run * stretch);
		float streak = vnoise(vec2(p.x * 1.6, p.y)) * 0.55 + vnoise(vec2(p.x * 4.5, p.y * 2.3)) * 0.3 + vnoise(vec2(p.x * 11.0, p.y * 5.0)) * 0.15;
		// Aerated white grows from the clear lip down to the plunge.
		float air = sheet ? mix(0.15, 0.85, smoothstep(0.0, 0.55, t)) : 0.25;
		float white = smoothstep(0.62 - air * 0.45, 0.95, streak + air * 0.3);
		// Ragged, shifting edges; a low flow leaves only a few strands.
		float ragged = vnoise(vec2(UV.y * 2.0 - run * 0.2, UV.x * 3.0)) * 0.18;
		float edge = smoothstep(0.0, 0.1 + ragged, UV.x) * smoothstep(1.0, 0.9 - ragged, UV.x);
		float strands = smoothstep(0.55 - 0.5 * flow, 0.8, streak + 0.2 * flow);
		float plunge = sheet ? smoothstep(foot - 0.5, foot, UV.y) : 0.0;
		ALBEDO = mix(clear, foam, clamp(white + plunge, 0.0, 1.0));
		float body = sheet ? mix(0.55, 0.3, t) : 0.45;
		ALPHA = clamp((body + 0.5 * white) * strands * edge * (0.45 + 0.55 * flow) + plunge * 0.6 * edge, 0.0, 0.92);
		ROUGHNESS = mix(0.15, 0.55, white);
		SPECULAR = 0.5;
	}
}
