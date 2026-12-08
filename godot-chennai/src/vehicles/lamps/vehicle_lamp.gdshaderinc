// Shared body of the vehicle lamp shaders (decision G-780): the imported vehicle material
// (StandardMaterial3D: albedo, metallic-roughness from one texture, emission multiplied by its
// texture) plus switchable tail lamps, stop lamps and turn indicators on the model's own lamp
// faces. No new geometry, no extra surfaces, no lights: one `instance uniform` per mesh.
//
// Which faces are lamps is decided per vertex in the model's frame (+X right, +Y up, front -Z,
// ground at y = 0; every lamp face of every vehicle GLB sits in a mesh at that frame, which
// `test_vehicle_lamps` checks):
//   lamp_role 0 (the palette atlas): the UV cell says the role (`tail_cell`, `indicator_cell`);
//   lamp_role 1: every face is a tail lamp; lamp_role 2: every face is an indicator lens.
//   A tail face behind the axles' centre (z > 0) is a tail lamp; one near the middle and high
//   (|x| < STOP_HALF_WIDTH, y > STOP_FROM) is the centre stop lamp (lit only when braking).
//   Tail-cell faces ahead of it (a fare meter's red digits) keep their own glow.
//   An indicator face lower than INDICATOR_BELOW is the left (x < 0) or right indicator; higher
//   ones (bus clearance markers, an ambulance's roof warning lamps) keep their own glow.

uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D texture_albedo : source_color, filter_nearest_mipmap, repeat_enable, hint_default_white;
uniform float metallic = 0.0;
uniform float roughness = 1.0;
uniform float specular = 0.5;
uniform sampler2D texture_mr : hint_default_white, filter_nearest_mipmap, repeat_enable;
uniform vec4 metallic_channel = vec4(0.0, 0.0, 1.0, 0.0);
uniform vec4 roughness_channel = vec4(0.0, 1.0, 0.0, 0.0);
uniform vec4 emission : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform sampler2D texture_emission : source_color, filter_nearest_mipmap, repeat_enable, hint_default_white;
uniform float emission_energy = 1.0;
uniform int lamp_role = 0;
uniform int tail_cell = 10;
uniform int indicator_cell = 11;
uniform int cells_per_side = 8;

// Per mesh: x tail lamps, y left indicators, z right indicators, w centre stop lamp; each a
// multiple of the lamp's own emission (0 off, 1 as modelled). Default: everything off (parked).
instance uniform vec4 lamps = vec4(0.0);

const float STOP_HALF_WIDTH = 0.3;
const float STOP_FROM = 1.0;
const float INDICATOR_BELOW = 1.6;
const float SIDE_DEAD = 0.02;

// r tail, g left indicator, b right indicator, a centre stop lamp (0 or 1 per vertex).
varying vec4 lamp_class;

void vertex() {
	float tail = 0.0;
	float indicator = 0.0;
	if (lamp_role == 0) {
		float n = float(cells_per_side);
		int cell = int(floor(UV.x * n)) + int(floor(UV.y * n)) * cells_per_side;
		tail = cell == tail_cell ? 1.0 : 0.0;
		indicator = cell == indicator_cell ? 1.0 : 0.0;
	} else if (lamp_role == 1) {
		tail = 1.0;
	} else if (lamp_role == 2) {
		indicator = 1.0;
	}
	vec3 p = VERTEX;
	float rear = p.z > 0.0 ? 1.0 : 0.0;
	float centre_stop = (abs(p.x) < STOP_HALF_WIDTH && p.y > STOP_FROM) ? 1.0 : 0.0;
	float low = p.y < INDICATOR_BELOW ? 1.0 : 0.0;
	float sided = abs(p.x) > SIDE_DEAD ? 1.0 : 0.0;
	float left = p.x < 0.0 ? 1.0 : 0.0;
	lamp_class = vec4(
		tail * rear * (1.0 - centre_stop),
		indicator * low * sided * left,
		indicator * low * sided * (1.0 - left),
		tail * rear * centre_stop);
}

void fragment() {
	vec4 a = texture(texture_albedo, UV);
	ALBEDO = albedo.rgb * a.rgb;
	vec4 mr = texture(texture_mr, UV);
	METALLIC = dot(mr, metallic_channel) * metallic;
	ROUGHNESS = dot(mr, roughness_channel) * roughness;
	SPECULAR = specular;
	float k = 1.0;
	k = mix(k, lamps.x, lamp_class.r);
	k = mix(k, lamps.w, lamp_class.a);
	k = mix(k, lamps.y, lamp_class.g);
	k = mix(k, lamps.z, lamp_class.b);
	EMISSION = emission.rgb * texture(texture_emission, UV).rgb * emission_energy * k;
}
