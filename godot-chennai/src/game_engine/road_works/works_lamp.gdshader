shader_type spatial;
// Road works warning lamps (G-636): amber glow cards that blink, brighter at night. UV.x is the
// lamp's blink phase (0 or 0.5), UV.y the card corner (0..3) for a round falloff. UV.x 2: the head of a
// work flood light (G-644): steady halogen white, only at night.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

global uniform float city_night;
uniform vec3 glow : source_color = vec3(1.0, 0.62, 0.12);
uniform float blink_hz = 1.1;
uniform vec3 flood : source_color = vec3(1.0, 0.9, 0.72);

varying vec2 corner;

void vertex() {
	float k = UV.y;
	corner = vec2(k > 0.5 && k < 2.5 ? 1.0 : 0.0, k > 1.5 ? 1.0 : 0.0) * 2.0 - 1.0;
}

void fragment() {
	float fall = clamp(1.0 - length(corner), 0.0, 1.0);
	if (UV.x > 1.5) {
		ALBEDO = flood * fall * fall * city_night * 1.7;
	} else {
		float on = step(0.5, fract(TIME * blink_hz + UV.x));
		float strength = mix(0.18, 1.0, city_night) * mix(0.15, 1.0, on);
		ALBEDO = glow * fall * fall * strength * 2.2;
	}
}
