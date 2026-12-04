shader_type canvas_item;
// The camera's lens, full version (decision G-968, the High preset), one pass over the drawn 3D
// picture under the HUD:
// - heat haze: on hot, dry afternoons the far road shimmers in a band just under the horizon;
// - sun shafts: the bright sky round a low sun smeared towards the sun (radial light scattering,
//   GPU Gems 3 ch. 13), so light pours past buildings and trees;
// - a soft vignette and a fine film grain.
// One screen copy and 1 + SHAFT_TAPS reads a pixel (only `shafts` > 0 takes the extra reads).
render_mode unshaded;

uniform sampler2D screen : hint_screen_texture, filter_linear, repeat_disable;
uniform float vignette = 0.0;
uniform float grain = 0.0;
uniform float aspect = 2.2;
uniform float seed = 0.0;
uniform float time_s = 0.0;
// Heat haze strength (0 off) and the horizon's height on screen (0 top .. 1 bottom).
uniform float haze = 0.0;
uniform float horizon_y = 0.5;
// Sun shafts: strength (0 off), the sun's position on screen (UV, may be off screen) and colour.
uniform float shafts = 0.0;
uniform vec2 sun_uv = vec2(0.5, 0.3);
uniform vec3 sun_color : source_color = vec3(1.0, 0.8, 0.55);

const int SHAFT_TAPS = 12;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233)) + seed) * 43758.5453);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	if (haze > 0.0) {
		// Strongest a little under the horizon (the far road), nothing near the camera or in the sky.
		float below = uv.y - horizon_y;
		float band = smoothstep(-0.005, 0.015, below) * (1.0 - smoothstep(0.03, 0.09, below));
		float wobble = sin(uv.y * 380.0 + time_s * 7.0) * 0.6 + sin(uv.x * 95.0 - time_s * 4.3 + uv.y * 140.0) * 0.4;
		uv.x += wobble * band * haze * 0.0007;
		uv.y += cos(uv.x * 210.0 + time_s * 5.1) * band * haze * 0.0004;
	}
	vec3 col = textureLod(screen, uv, 0.0).rgb;
	if (shafts > 0.0) {
		vec2 delta = (uv - sun_uv) / float(SHAFT_TAPS) * 0.85;
		vec2 p = uv;
		float decay = 1.0;
		vec3 acc = vec3(0.0);
		float jitter = hash(FRAGCOORD.xy * 0.37);
		p -= delta * jitter;
		for (int i = 0; i < SHAFT_TAPS; i++) {
			p -= delta;
			vec3 t = textureLod(screen, clamp(p, vec2(0.001), vec2(0.999)), 0.0).rgb;
			float lum = dot(t, vec3(0.2126, 0.7152, 0.0722));
			acc += t * smoothstep(0.82, 1.0, lum) * decay;
			decay *= 0.9;
		}
		float near = 1.0 - smoothstep(0.0, 0.95, length((uv - sun_uv) * vec2(aspect, 1.0)) / aspect);
		col += acc / float(SHAFT_TAPS) * sun_color * shafts * (0.15 + 0.85 * near);
	}
	vec2 c = (SCREEN_UV - 0.5) * vec2(aspect, 1.0);
	float r = length(c) / length(vec2(aspect, 1.0) * 0.5);
	col *= 1.0 - vignette * smoothstep(0.45, 1.05, r);
	if (grain > 0.0) {
		col += vec3((hash(floor(FRAGCOORD.xy)) * 2.0 - 1.0) * grain);
	}
	COLOR = vec4(col, 1.0);
}
