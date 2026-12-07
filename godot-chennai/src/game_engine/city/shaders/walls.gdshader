// The city's merged walls (BuildingMeshes): what the StandardMaterial3D drew before (facade atlas x
// vertex colour x the wet shade, rough, no specular term (G-343), lit windows from the glow atlas
// at night), plus the lamp light baked into UV2 at chunk build (LampBake, G-760): x sodium, y white,
// added as albedo x light x night, so street lamps light the walls with no real light on them.
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_disabled;

uniform sampler2D albedo_tex : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec4 albedo_tint : source_color = vec4(1.0);
uniform float roughness_value = 0.93;
uniform sampler2D glow_tex : source_color, hint_default_black, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float glow_energy = 0.0;
// Baked lamp light (LampBake): the two lamp colours and their strength.
uniform vec3 lamp_sodium : source_color = vec3(1.0, 0.651, 0.302);
uniform vec3 lamp_white : source_color = vec3(1.0, 0.8, 0.54);
uniform float lamp_gain = 1.0;
global uniform float city_night;

void fragment() {
	vec3 albedo = texture(albedo_tex, UV).rgb * COLOR.rgb * albedo_tint.rgb;
	ALBEDO = albedo;
	// G-870: roughness rides the per-face shade hash already in COLOR (no extra sample) so
	// otherwise-identical walls don't all catch the sun the same way — a cheap break from the
	// uniform "plastic" look the owner compared unfavourably to Project Madras.
	ROUGHNESS = clamp(roughness_value + (COLOR.r - 0.96) * 0.3, 0.75, 1.0);
	vec3 lamp = city_night > 0.001 ? (UV2.x * lamp_sodium + UV2.y * lamp_white) * (lamp_gain * city_night / (1.0 + 0.2 * (UV2.x + UV2.y))) : vec3(0.0);
	vec3 window_glow = glow_energy > 0.001 ? texture(glow_tex, UV).rgb * glow_energy : vec3(0.0);
	EMISSION = window_glow + albedo * lamp;
}
