// Every lit vehicle's lamps in one additive MultiMesh draw (VehicleLights, G-1801): per instance
// two head lamp glows, the pool of headlight on the road ahead and two tail glows (brighter and
// bigger when braking). No texture, no light: the falloffs are computed here. The instance stands
// on the road under the vehicle, its front towards -Z.
//   INSTANCE_CUSTOM: front z, rear z, half the lamps' spacing (negative: one head lamp; about
//   zero: one tail lamp too), head lamp height.
//   COLOR (instance): beam length (0: none), brake 0..1, beam width at its far end, tail height.
// A vertex's part rides in UV2.x (0 head glow, 1 road pool, 2 tail glow), its side in UV2.y.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

// 0 off (day), 1 night.
uniform float level = 0.0;
uniform vec3 head_colour : source_color = vec3(1.0, 0.9, 0.68);
uniform vec3 tail_colour : source_color = vec3(1.0, 0.07, 0.03);
uniform float head_peak = 0.7;
uniform float tail_peak = 0.55;
uniform float brake_peak = 1.0;

varying float part;
varying float strength;

const float HEAD_SIZE = 0.5;
const float TAIL_SIZE = 0.3;
// The pool floats this far above the road (paint, camber).
const float ROAD_LIFT = 0.12;

void vertex() {
	part = UV2.x;
	float side = UV2.y;
	float front = INSTANCE_CUSTOM.x;
	float rear = INSTANCE_CUSTOM.y;
	float half_x = INSTANCE_CUSTOM.z;
	float head_y = INSTANCE_CUSTOM.w;
	float beam = COLOR.r;
	float brake = COLOR.g;
	float far_width = COLOR.b;
	float tail_y = COLOR.a;
	strength = 0.0;
	if (part > 0.5 && part < 1.5) {
		if (beam < 0.1) {
			POSITION = vec4(0.0, 0.0, 2.0, 1.0);
		} else {
			float along = UV.y;
			float width = mix(abs(half_x) * 2.0 + 0.7, far_width, along);
			vec3 p = vec3((UV.x - 0.5) * width, ROAD_LIFT, front - 0.15 - along * beam);
			// The player's long beam is brighter than the short one the traffic casts.
			strength = mix(0.2, 0.36, smoothstep(10.0, 16.0, beam));
			POSITION = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(p, 1.0));
		}
	} else {
		bool head = part < 0.5;
		bool one = head ? half_x < 0.05 : abs(half_x) < 0.05;
		vec3 centre = vec3(side * abs(half_x), head ? head_y : tail_y, head ? front : rear);
		if (one) {
			centre.x = 0.0;
		}
		vec3 normal = normalize(mat3(MODELVIEW_MATRIX) * vec3(0.0, 0.0, head ? -1.0 : 1.0));
		vec3 view = (MODELVIEW_MATRIX * vec4(centre, 1.0)).xyz;
		// Seen only from the side the lamp faces.
		float facing = smoothstep(-0.05, 0.45, dot(normal, normalize(-view)));
		strength = (head ? head_peak : mix(tail_peak, brake_peak, brake)) * facing;
		float size = head ? HEAD_SIZE : TAIL_SIZE * (1.0 + 0.45 * brake);
		// One lamp where there is one: the second quad is not drawn.
		if (one && side > 0.0) {
			size = 0.0;
		}
		// Towards the camera, so the body does not cut the glow in half.
		view -= normalize(view) * 0.3;
		view.xy += (UV - vec2(0.5)) * size;
		POSITION = PROJECTION_MATRIX * vec4(view, 1.0);
	}
}

void fragment() {
	float a = 0.0;
	vec3 c = head_colour;
	if (part > 0.5 && part < 1.5) {
		float x = (UV.x - 0.5) * 2.0;
		float across = max(1.0 - x * x, 0.0);
		float along = smoothstep(0.0, 0.14, UV.y) * pow(1.0 - UV.y, 1.5);
		a = across * across * along;
	} else {
		float r = clamp(length(UV - vec2(0.5)) * 2.0, 0.0, 1.0);
		a = pow(1.0 - r, 2.0);
		if (part > 1.5) {
			c = tail_colour;
		}
	}
	ALBEDO = c;
	ALPHA = clamp(a * strength * level, 0.0, 1.0);
}
