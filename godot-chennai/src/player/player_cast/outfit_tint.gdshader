// The player's outfit in another colour (decision G-1082): the cast's `Outfit` atlas drawn like its
// StandardMaterial3D (albedo texture and colour, roughness, metallic, alpha scissor, both sides), with
// the hue of saturated cloth turned by `hue_shift` (turns) and its saturation and value scaled.
// Grey, white, black and khaki pixels (hair cards, white shirts, veshtis) keep their colour.
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 albedo_color : source_color = vec4(1.0);
uniform float roughness = 1.0;
uniform float metallic = 0.0;
uniform float alpha_cut = 0.5;
uniform float hue_shift = 0.0;
uniform float sat_scale = 1.0;
uniform float val_scale = 1.0;

vec3 rgb_to_hsv(vec3 c) {
	vec4 k = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
	vec4 p = mix(vec4(c.bg, k.wz), vec4(c.gb, k.xy), step(c.b, c.g));
	vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));
	float d = q.x - min(q.w, q.y);
	float e = 1.0e-10;
	return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + e)), d / (q.x + e), q.x);
}

vec3 hsv_to_rgb(vec3 c) {
	vec3 p = abs(fract(c.xxx + vec3(1.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0);
	return c.z * mix(vec3(1.0), clamp(p - 1.0, 0.0, 1.0), c.y);
}

void fragment() {
	vec4 t = texture(albedo_tex, UV) * albedo_color;
	// Judged and turned in display (sRGB) space, as the eye sees the cloth: in linear space khaki
	// reads as strongly saturated and would be recoloured with the shirts.
	vec3 shown = pow(max(t.rgb, vec3(0.0)), vec3(1.0 / 2.2));
	vec3 hsv = rgb_to_hsv(shown);
	// Only coloured cloth: saturation above about a fifth and not near black.
	float w = smoothstep(0.16, 0.32, hsv.y) * smoothstep(0.04, 0.12, hsv.z);
	// Khaki, tan and beige (police and auto-driver uniforms, sandals) keep their colour: hue near
	// 40 degrees with sRGB saturation under about a half (measured 0.40-0.48 on the khaki uniforms;
	// a yellow saree is 0.7).
	float khaki = (1.0 - smoothstep(0.07, 0.085, abs(hsv.x - 0.12))) * (1.0 - smoothstep(0.52, 0.6, hsv.y));
	w *= 1.0 - khaki;
	vec3 turned = hsv_to_rgb(vec3(fract(hsv.x + hue_shift), clamp(hsv.y * sat_scale, 0.0, 1.0), clamp(hsv.z * val_scale, 0.0, 1.0)));
	ALBEDO = pow(mix(shown, turned, w), vec3(2.2));
	ROUGHNESS = roughness;
	METALLIC = metallic;
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_cut;
}
