// Every lamp's glow in one additive MultiMesh draw (StreetLights, G-316, G-761): per instance a
// halo at the head (two crossed quads), the pool of light on the ground under it and, on a wet
// road, a streak of reflected light that runs from the pool towards the camera. Shop instances
// (INSTANCE_CUSTOM.x = 1) are only a pool: the tube light of an open shop on its footpath, until
// the shops close. The part a vertex belongs to rides in UV2.x (0 halo, 1 pool, 2 streak); the
// falloffs are computed here, smooth to zero at the edge (no white disc, no texture).
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

// 0 by day, 1 at night (the lamps' fade).
uniform float glow = 0.0;
// 0 dry, 1 soaked: the streaks.
uniform float wet = 0.0;
// 1 while the shops are open (fades out before 22:00).
uniform float shops = 1.0;
// The halo is two crossed quads, so its centre adds up to twice this (G-1800: below white).
uniform float halo_peak = 0.32;
uniform float pool_peak = 0.35;
uniform float streak_peak = 0.3;
uniform float shop_peak = 0.24;
// Metres: the streak's width, and its length is this share of the distance to the camera.
uniform float streak_width = 1.1;
uniform float streak_share = 0.75;
uniform float streak_max = 22.0;

varying float part;
varying float kind;

void vertex() {
	part = UV2.x;
	kind = INSTANCE_CUSTOM.x;
	bool shop = kind > 0.5;
	if ((shop && part < 0.5) || (shop && part > 1.5) || (part > 1.5 && wet < 0.02)) {
		// Not drawn for this instance: collapse it.
		VERTEX = vec3(0.0);
	} else if (part > 1.5) {
		// The streak: on the pool's plane, from just behind the pool's centre towards the camera.
		// A lamp's instance is only scaled (no turn), so the camera in model space is a division.
		float sx = length(MODEL_MATRIX[0].xyz);
		vec3 cam = (INV_VIEW_MATRIX[3].xyz - MODEL_MATRIX[3].xyz) / sx;
		vec2 to = cam.xz;
		float dist = length(to) * sx;
		vec2 dir = dist > 0.01 ? normalize(to) : vec2(0.0, 1.0);
		vec2 across = vec2(-dir.y, dir.x);
		float len = clamp(dist * streak_share, 3.0, streak_max) / sx;
		float half_w = streak_width * 0.5 / sx;
		vec2 xz = across * (UV.x - 0.5) * 2.0 * half_w + dir * mix(-1.0 / sx, len, UV.y);
		VERTEX = vec3(xz.x, VERTEX.y, xz.y);
	}
}

void fragment() {
	vec2 c = UV - vec2(0.5);
	float a = 0.0;
	if (part < 0.5) {
		float r = clamp(length(c) * 2.0, 0.0, 1.0);
		a = halo_peak * pow(1.0 - r, 2.5);
	} else if (part < 1.5) {
		float r2 = clamp(dot(c, c) * 4.0, 0.0, 1.0);
		float s = 1.0 - r2;
		a = (kind > 0.5 ? shop_peak * shops : pool_peak) * s * s * s;
	} else {
		float across = 1.0 - pow(abs(UV.x - 0.5) * 2.0, 2.0);
		float along = pow(1.0 - UV.y, 1.6) * smoothstep(0.0, 0.08, UV.y);
		a = streak_peak * wet * across * along;
	}
	ALBEDO = COLOR.rgb;
	ALPHA = clamp(a * glow, 0.0, 1.0);
}
