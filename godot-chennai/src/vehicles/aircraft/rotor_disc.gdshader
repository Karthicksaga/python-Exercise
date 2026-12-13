shader_type spatial;
// The rotor's blur at speed (`HeliModel`; owner, 13 Dec 2026: the rotor must be seen turning): one
// flat disc per rotor, unshaded and alpha-blended (one transparent layer, no light,
// no shadow pass: cheap on the Mobile renderer and on Compatibility). Drawn on a plane mesh whose UV
// spans the disc; it turns with the blades, so each blade drags a faint smear behind it and the
// painted tips draw a thin ring. `blur` (0..1) follows the rotor's power: nothing at rest, a
// translucent grey disc at full speed. Values are art-direction estimates.
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

uniform float blur : hint_range(0.0, 1.0) = 0.0;
uniform float blades = 3.0;
// Hub radius and where the painted tips start, as shares of the disc's radius.
uniform float hub = 0.05;
uniform float tip_from = 0.9;
// +1 or -1: which side of a blade the smear trails (the way the rotor turns in this UV frame).
uniform float trail = 1.0;
uniform vec4 tint : source_color = vec4(0.11, 0.11, 0.12, 1.0);
uniform vec4 tip : source_color = vec4(0.78, 0.5, 0.08, 1.0);

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float r = length(q);
	float sector = 6.2831853 / blades;
	// 0 on a blade (blade 0 along -V, the model's nose at rest), growing behind it.
	float a = atan(q.x, -q.y) * trail;
	float behind = mod(a, sector) / sector;
	float smear = exp(-behind * 4.0);
	float body = smoothstep(hub, hub + 0.06, r) * (1.0 - smoothstep(0.96, 1.0, r));
	float tips = smoothstep(tip_from - 0.02, tip_from + 0.01, r) * (1.0 - smoothstep(0.95, 1.0, r));
	ALBEDO = mix(tint.rgb, tip.rgb, tips * 0.8);
	ALPHA = clamp(blur * body * (0.07 + 0.26 * smear + 0.12 * tips), 0.0, 1.0);
}
