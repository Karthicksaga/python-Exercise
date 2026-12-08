shader_type sky;
// The city sky (decisions G-86, G-967): a gradient from the horizon haze to the zenith, a warm
// glow round the sun and along the horizon below it, a forward-scatter halo (the bright haze
// round a tropical sun), the sun and moon discs, and a drifting layer of cumulus lit by the sun
// (silver edges towards it, darker undersides). Colours come from `Lighting`.
// Phone cost: a few ALU ops a pixel without clouds (the Low preset: cloud_layers 0); one or two
// reads of a 256 px noise texture with them (Medium 1, High 2). No radiance unless High turns on
// sky reflections.

uniform vec3 zenith : source_color = vec3(0.23, 0.5, 0.82);
uniform vec3 horizon : source_color = vec3(0.79, 0.86, 0.9);
uniform vec3 ground : source_color = vec3(0.55, 0.48, 0.38);
uniform vec3 glow : source_color = vec3(1.0, 0.95, 0.85);
uniform float glow_strength = 0.4;
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform float sun_disc = 1.0;
uniform vec3 moon_dir = vec3(-0.32, 0.8, 0.5);
uniform float moonlight = 0.0;
// Forward-scatter halo round the sun (0 off).
uniform float halo = 0.0;
// Clouds: 0 none (Low), 1 one layer, 2 two layers (detail). Cover 0 clear .. 1 overcast.
uniform int cloud_layers = 0;
uniform float cloud_cover = 0.35;
uniform vec3 cloud_lit : source_color = vec3(1.0, 0.97, 0.92);
uniform vec3 cloud_shade : source_color = vec3(0.62, 0.66, 0.74);
uniform float cloud_drift = 0.0;
uniform sampler2D cloud_tex : filter_linear_mipmap, repeat_enable, hint_default_black;

void sky() {
	vec3 d = normalize(EYEDIR);
	float up = clamp(d.y, 0.0, 1.0);
	vec3 col = mix(horizon, zenith, pow(up, 0.55));
	// Below the horizon the haze thickens towards the ground colour (fog hides the rest).
	col = mix(col, mix(horizon, ground, 0.35), clamp(-d.y * 6.0, 0.0, 1.0));
	vec3 sd = normalize(sun_dir);
	float s = max(dot(d, sd), 0.0);
	float low = pow(1.0 - up, 5.0);
	col += glow * glow_strength * (0.45 * pow(s, 12.0) + 0.35 * low * pow(s, 2.0));
	// Mie-like halo: a tight bright core and a wide soft skirt, stronger near the horizon.
	col += glow * halo * (0.55 * pow(s, 64.0) + 0.18 * pow(s, 6.0) * (0.5 + 0.5 * low));
	if (cloud_layers > 0 && d.y > 0.0) {
		// Clouds on a flat layer above the city: the uv grows towards the horizon, where the haze fades them.
		vec2 uv = d.xz / (d.y + 0.12) * 0.32 + vec2(cloud_drift, cloud_drift * 0.37);
		float n = texture(cloud_tex, uv).r;
		if (cloud_layers > 1) {
			n = n * 0.68 + texture(cloud_tex, uv * 2.7 + vec2(0.31, 0.17) + vec2(cloud_drift * 0.6)).r * 0.32;
		}
		float edge = 1.0 - cloud_cover;
		float dens = smoothstep(edge - 0.08, edge + 0.22, n);
		// Thicker parts are darker below; edges towards the sun shine (silver lining).
		vec3 cc = mix(cloud_lit, cloud_shade, smoothstep(0.25, 1.0, dens) * 0.85);
		cc += glow * glow_strength * pow(s, 8.0) * (1.0 - dens) * 1.6;
		float fade = smoothstep(0.0, 0.22, d.y);
		col = mix(col, cc, dens * fade * 0.92);
		// The sun disc dims behind cloud.
		s *= 1.0 - dens * fade * 0.9;
	}
	// Sun disc with a darker limb.
	float disc = smoothstep(0.99955, 0.99975, s);
	col += vec3(1.0, 0.96, 0.88) * sun_disc * 6.0 * disc * (0.75 + 0.25 * smoothstep(0.99975, 0.99995, s));
	float m = max(dot(d, normalize(moon_dir)), 0.0);
	col += vec3(0.85, 0.88, 0.95) * moonlight * 1.5 * smoothstep(0.99965, 0.99985, m);
	COLOR = col;
}
