// Thendral Falls' moving water (G-894): the sheet falling from the lip and the streams above and
// below the pool. Streaks of white water over a clear green-blue, scrolling down the mesh's v (the
// model's UVs run downstream, `tools/hill/build_hill.py` WATER_REPEAT metres a repeat), foam where the
// sheet meets the pool. `flow` (0..1, the season) thins the water: at a trickle only a few strands are
// left. Cheap enough for the Compatibility renderer: two value-noise lookups a pixel, no textures.
shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_opaque, diffuse_burley, specular_schlick_ggx;

uniform float flow : hint_range(0.0, 1.0) = 1.0;
// Repeats a second down the water (the falls are fast, the streams slow).
uniform float speed = 1.6;
uniform vec3 deep : source_color = vec3(0.32, 0.52, 0.52);
uniform vec3 foam : source_color = vec3(0.93, 0.96, 0.97);
// v at which the sheet meets the pool (its height / WATER_REPEAT); 0: no foam band (streams).
uniform float foot = 0.0;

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
	vec2 p = vec2(UV.x * 7.0, UV.y * 3.0 - TIME * speed * 3.0);
	float streak = vnoise(vec2(p.x * 2.0, p.y * 0.35)) * 0.6 + vnoise(p * vec2(4.0, 1.5)) * 0.4;
	// Fewer, thinner strands at a low flow.
	float strands = smoothstep(1.0 - (0.35 + 0.65 * flow), 1.0, streak + 0.25 * flow);
	float edge = smoothstep(0.0, 0.12, UV.x) * smoothstep(1.0, 0.88, UV.x);
	float base_foam = foot > 0.0 ? smoothstep(foot - 0.6, foot, UV.y) : 0.0;
	float white = clamp(streak * 0.9 + base_foam, 0.0, 1.0);
	ALBEDO = mix(deep, foam, white);
	ALPHA = clamp((0.25 + 0.75 * strands) * edge * (0.35 + 0.65 * flow) + base_foam * 0.5, 0.0, 0.95);
	ROUGHNESS = 0.25;
	SPECULAR = 0.5;
}
