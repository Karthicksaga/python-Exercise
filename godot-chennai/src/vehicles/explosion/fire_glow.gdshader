// Fire, fireball, flash, embers and the shockwave ring (decision G-1323): one additive sprite
// shader for the pooled multimeshes of `CrashEffects` (flames) and `ExplosionFx` (the blast).
// Camera-facing quads keeping the instance's scale (the ring lies flat). The shapes are drawn
// from the UV with a little arithmetic (no texture, no noise): a flame tongue narrowing upwards
// with a sideways wobble, a lobed fireball, a soft flash, a round ember, a thin ring. The colour
// and fade come per instance (COLOR); the kind from INSTANCE_CUSTOM.x, or from `fixed_kind`
// for a multimesh without custom data. Cheap on a phone: a few ALU per pixel, no discard, no
// depth write; the cost is overdraw, kept small by the counts (`FireBudget`). Premultiplied
// alpha, not plain additive: a flame covers part of what is behind it and adds its glow on top, so
// it still reads orange against a bright noon sky (plain additive went pale; seen in the shots).
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// -1: the kind is INSTANCE_CUSTOM.x; else 0 flame, 1 fireball, 2 flash, 3 ember, 4 ring.
uniform int fixed_kind = -1;

varying float v_kind;
varying float v_seed;

void vertex() {
	float kind = fixed_kind >= 0 ? float(fixed_kind) : INSTANCE_CUSTOM.x;
	v_kind = kind;
	vec3 o = MODEL_MATRIX[3].xyz;
	v_seed = fract(sin(dot(o, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
	if (kind < 3.5) {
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
	vec3 hot = vec3(1.0, 0.93, 0.7);
	vec3 col = COLOR.rgb;
	float a = 0.0;
	if (v_kind < 0.5) {
		// Flame tongue: 0 at the base, 1 at the tip; narrower and wobbling higher up.
		float up = 0.5 - 0.5 * p.y;
		float wob = sin(up * 7.0 - TIME * 11.0 + v_seed * 31.0) * 0.16 * up;
		float w = mix(0.95, 0.12, up * up);
		float x = (p.x + wob) / w;
		float body = (1.0 - smoothstep(0.45, 1.0, abs(x))) * smoothstep(0.0, 0.3, up) * (1.0 - smoothstep(0.55, 1.0, up));
		float core = 1.0 - smoothstep(0.0, 0.75, length(vec2(x * 0.9, (up - 0.32) * 2.2)));
		col = mix(col, hot, core * 0.85);
		col *= 0.65 + 0.85 * core;
		a = body;
	} else if (v_kind < 1.5) {
		// Fireball: a lobed ball, white-yellow in the middle.
		float ang = atan(p.y, p.x);
		float lob = 1.0 + 0.11 * sin(ang * 5.0 + v_seed * 20.0 + TIME * 2.0) + 0.06 * sin(ang * 9.0 - v_seed * 13.0);
		float rr = r * lob;
		float core = 1.0 - smoothstep(0.0, 0.65, rr);
		col = mix(col, hot, core * 0.7);
		col *= 0.7 + 0.8 * core;
		a = 1.0 - smoothstep(0.45, 1.0, rr);
	} else if (v_kind < 2.5) {
		// Flash: a soft white-hot disc.
		float f = max(0.0, 1.0 - r);
		col = mix(col, vec3(1.0), 0.6) * 1.5;
		a = f * f;
	} else if (v_kind < 3.5) {
		// Ember: a small round glow.
		float f = max(0.0, 1.0 - r);
		col *= 1.6;
		a = f * f;
	} else {
		// Shockwave ring, lying on the ground.
		a = smoothstep(0.74, 0.9, r) * (1.0 - smoothstep(0.9, 1.0, r));
	}
	// Premultiplied: the colour scaled by its cover; ALPHA below the cover keeps some glow added on
	// top (the flash and the ring are mostly glow).
	float cover = clamp(a * COLOR.a, 0.0, 1.0);
	float occlude = v_kind > 1.5 && v_kind < 2.5 ? 0.15 : (v_kind > 3.5 ? 0.2 : 0.7);
	ALBEDO = col * cover;
	ALPHA = cover * occlude;
}
