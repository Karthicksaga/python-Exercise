// Potholes and mud left on the roads after a flood (RoadDamageView, G-1433): round flat marks from
// one MultiMesh; the instance colour's red says which (0 a pothole, 1 a mud patch). A pothole is
// dark with a broken, lighter rim; mud is brown and still wet. Ragged edges from a couple of sines.
shader_type spatial;
render_mode cull_back, diffuse_burley;

uniform vec4 hole_colour : source_color = vec4(0.07, 0.065, 0.06, 1.0);
uniform vec4 rim_colour : source_color = vec4(0.30, 0.29, 0.27, 1.0);
uniform vec4 mud_colour : source_color = vec4(0.34, 0.26, 0.16, 1.0);
varying float kind;

void vertex() {
	kind = COLOR.r;
}

void fragment() {
	vec2 c = UV * 2.0 - 1.0;
	float a = atan(c.y, c.x);
	float ragged = sin(a * 5.0 + COLOR.g * 40.0) * 0.07 + sin(a * 11.0 + COLOR.g * 13.0) * 0.04;
	float r = length(c) + ragged;
	if (r > 1.0) {
		discard;
	}
	vec3 hole = mix(hole_colour.rgb, rim_colour.rgb, smoothstep(0.62, 0.95, r));
	ALBEDO = mix(hole, mud_colour.rgb, kind);
	ROUGHNESS = mix(0.95, 0.3, kind);
	SPECULAR = mix(0.2, 0.5, kind);
}
