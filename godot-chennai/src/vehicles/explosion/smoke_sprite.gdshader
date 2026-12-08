// Smoke puffs and the scorch mark (decision G-1323): one alpha-blended sprite shader for the
// pooled multimeshes of `CrashEffects` (engine smoke, black smoke from a fire) and `ExplosionFx`
// (the smoke column and the scorch on the road). A puff is a camera-facing lobed disc, lighter
// on top (a hint of sky light without lighting it); the scorch lies flat, darkest in the middle
// with a ragged edge. Kind from INSTANCE_CUSTOM.x or `fixed_kind` (0 puff, 1 scorch). Unshaded,
// fog applies (the smoke sits in the city's haze). No texture, no discard, no depth write.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

// -1: the kind is INSTANCE_CUSTOM.x; else 0 puff, 1 scorch.
uniform int fixed_kind = -1;

varying float v_kind;
varying float v_seed;

void vertex() {
	float kind = fixed_kind >= 0 ? float(fixed_kind) : INSTANCE_CUSTOM.x;
	v_kind = kind;
	vec3 o = MODEL_MATRIX[3].xyz;
	v_seed = fract(sin(dot(o, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
	if (kind < 0.5) {
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
		MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(
				vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
				vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
				vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
				vec4(0.0, 0.0, 0.0, 1.0));
		MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	}
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float ang = atan(p.y, p.x);
	vec3 col = COLOR.rgb;
	float a = 0.0;
	if (v_kind < 0.5) {
		float lob = 1.0 + 0.13 * sin(ang * 4.0 + v_seed * 25.0) + 0.07 * sin(ang * 7.0 - v_seed * 11.0);
		float rr = r * lob;
		a = 1.0 - smoothstep(0.3, 1.0, rr);
		col *= 0.8 + 0.45 * (0.5 - 0.5 * p.y);
	} else {
		float lob = 1.0 + 0.16 * sin(ang * 5.0 + v_seed * 17.0) + 0.09 * sin(ang * 11.0 + v_seed * 5.0);
		float rr = r * lob;
		a = (1.0 - smoothstep(0.45, 1.0, rr)) * (0.75 + 0.25 * (1.0 - r));
		col *= 0.55 + 0.45 * r;
	}
	ALBEDO = col;
	ALPHA = clamp(a * COLOR.a, 0.0, 1.0);
}
