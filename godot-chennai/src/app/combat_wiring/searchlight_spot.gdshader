// The searchlight's spot on the ground (G-1500): a flat quad with a soft round falloff, additive. It also
// carries the marksman's warning (red).
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled;

uniform vec4 colour : source_color = vec4(1.0, 0.93, 0.78, 1.0);
uniform float strength = 0.3;

void fragment() {
	float r = length(UV - vec2(0.5)) * 2.0;
	ALBEDO = colour.rgb;
	ALPHA = strength * (1.0 - smoothstep(0.35, 1.0, r));
}
