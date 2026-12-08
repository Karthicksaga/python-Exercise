// Street signage (G-932, G-933): hoardings, messages, shop name boards, stop boards, route plates,
// gantries and street name signs, all of a chunk in one mesh and one draw call. Faces with U in
// 0..1 read the shared atlas of invented art (`sign_texture`); faces with U shifted by +2 read the
// chunk's baked lettering (`text_texture`). x the vertex colour (a painted wall's fade); the vertex
// alpha is how lit the sign is at night (a flood-lit hoarding 1, a painted wall 0), added as
// emission x the city's night (`city_night`), so signs light up after dusk with no light node and
// no CPU work.
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_disabled;

uniform sampler2D sign_texture : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D text_texture : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float glow = 0.75;
global uniform float city_night;

void fragment() {
	float lettering = step(1.5, UV.x);
	vec2 uv = UV - vec2(2.0 * lettering, 0.0);
	vec3 art = texture(sign_texture, uv).rgb;
	vec3 text = texture(text_texture, uv).rgb;
	vec3 albedo = mix(art, text, lettering) * COLOR.rgb;
	ALBEDO = albedo;
	ROUGHNESS = 0.85;
	EMISSION = albedo * (COLOR.a * city_night * glow);
}
