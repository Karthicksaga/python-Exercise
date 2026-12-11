shader_type spatial;
// Airfield lights (G-2103): every light is a card with all four corners at its centre; the vertex
// stage opens it to a camera-facing square of UV2.x metres (grown with distance so far lights stay
// visible, capped), the fragment stage gives a round falloff in the light's own colour. By day they
// are faint, at night they glow. One additive draw for the whole airfield.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

global uniform float city_night;
uniform float day_level = 0.12;
uniform float night_gain = 1.7;
// Distance (metres) at which the card starts to grow, and how many times it may grow.
uniform float grow_from = 70.0;
uniform float grow_max = 8.0;

varying vec2 corner;
varying vec3 tint;

void vertex() {
	corner = UV * 2.0 - 1.0;
	tint = COLOR.rgb;
	vec4 view = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	float dist = max(-view.z, 1.0);
	float size = UV2.x * clamp(dist / grow_from, 1.0, grow_max);
	view.xy += corner * size * 0.5;
	POSITION = PROJECTION_MATRIX * view;
}

void fragment() {
	float fall = clamp(1.0 - length(corner), 0.0, 1.0);
	float k = mix(day_level, 1.0, city_night);
	ALBEDO = tint * fall * fall * k * night_gain;
}
