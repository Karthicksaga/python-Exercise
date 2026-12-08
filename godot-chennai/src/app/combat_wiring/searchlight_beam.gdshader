// The police searchlight's beam (G-1500): a faint, soft shaft, never a solid cone. One layer of front
// faces, additive, no depth write: soft at the silhouette (view angle), fading towards the ground, gone
// near the camera (a chase camera inside the beam must not see a screen-wide wash).
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled;

uniform vec4 colour : source_color = vec4(1.0, 0.93, 0.78, 1.0);
uniform float strength = 0.05;
uniform float fade_near = 8.0;
uniform float fade_full = 40.0;

// 0 at the ground end, 1 at the lamp (the unit cylinder's y is -0.5..0.5).
varying float along;

void vertex() {
	along = VERTEX.y + 0.5;
}

void fragment() {
	float side = abs(dot(normalize(NORMAL), VIEW));
	ALBEDO = colour.rgb;
	ALPHA = strength * side * side * side * mix(0.2, 1.0, along) * smoothstep(fade_near, fade_full, length(VERTEX));
}
