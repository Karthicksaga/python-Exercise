shader_type canvas_item;
// The camera's lens, cheap version (decision G-968, the Medium preset): a soft vignette and,
// when `grain` > 0, a fine film grain. No screen read: one blended full-screen pass under the HUD.
// Premultiplied output: rgb is what is added, alpha how much of the picture below is kept out.
render_mode blend_premul_alpha, unshaded;

uniform float vignette = 0.0;
uniform float grain = 0.0;
uniform float aspect = 2.2;
uniform float seed = 0.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233)) + seed) * 43758.5453);
}

void fragment() {
	vec2 c = (UV - 0.5) * vec2(aspect, 1.0);
	float r = length(c) / length(vec2(aspect, 1.0) * 0.5);
	float dark = vignette * smoothstep(0.45, 1.05, r);
	vec3 add = vec3(0.0);
	if (grain > 0.0) {
		float n = hash(floor(FRAGCOORD.xy)) * 2.0 - 1.0;
		add = vec3(max(n, 0.0) * grain);
		dark += max(-n, 0.0) * grain;
	}
	COLOR = vec4(add, clamp(dark, 0.0, 1.0));
}
