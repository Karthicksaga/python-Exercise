// The monsoon flood's water (FloodWater, G-1430): one muddy surface whose height comes from the
// flood datum (`level`) minus each vertex's lift (UV2.x, `FloodGround`). Where that is below
// a couple of centimetres the vertex sinks well under the street, so the drawn ground hides the
// dry side and the water's edge falls where the street meets it. Cheap enough for the Mobile and
// Compatibility renderers: a few sines, no reflections. UV is world metres / 8 counted from a
// multiple of 32 (like water.gdshader), so the ripples continue when the mesh moves.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform float level = -1.0;
// Muddy brown, darker than the paving: the light tan of a wet street read as see-through legs in
// knee-deep water under a street lamp (owner, 13 Dec 2026).
uniform vec4 shallow_water : source_color = vec4(0.33, 0.29, 0.21, 1.0);
uniform vec4 deep_water : source_color = vec4(0.21, 0.2, 0.15, 1.0);
// Rain on the water: small moving rings in the normal (0 when it has stopped).
uniform float rain : hint_range(0.0, 1.0) = 1.0;
uniform bool animated = true;

const float W = 6.28318530718 / 32.0;
const float SINK = 1.5;
varying float depth;

void vertex() {
	depth = level - UV2.x;
	VERTEX.y += depth > 0.02 ? depth : depth - SINK;
}

void fragment() {
	vec2 p = UV;
	float t = TIME;
	float n = 0.0;
	vec3 bend = vec3(0.0);
	if (animated) {
		float a = sin(p.x * W * 6.0 + t * 1.1) * sin(p.y * W * 5.0 - t * 0.8);
		float b = sin((p.x - p.y) * W * 13.0 + t * 1.9) * 0.5;
		n = a + b;
		vec2 cell = fract(p * 2.0) - 0.5;
		float ring = sin(length(cell) * 40.0 - t * 9.0) * rain * 0.06;
		bend = vec3(cos(p.x * W * 6.0 + t * 1.1) * 0.08 + cell.x * ring, 0.0, cos(p.y * W * 5.0 - t * 0.8) * 0.08 + cell.y * ring);
	}
	float d = clamp(depth / 0.9, 0.0, 1.0);
	ALBEDO = mix(shallow_water.rgb, deep_water.rgb, d) * (1.0 + n * 0.04);
	// Muddy water hides what is under it by shin depth (a puddle still shows the street).
	ALPHA = mix(0.55, 0.96, smoothstep(0.02, 0.3, depth));
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(bend, 0.0)).xyz);
	ROUGHNESS = 0.06;
	SPECULAR = 0.65;
}
