shader_type spatial;
// A vehicle material with switchable lamps (G-780) for the two-sided materials of the models
// ported from the Three.js game (the motorbike); see the include.
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

#include "res://src/vehicles/lamps/vehicle_lamp.gdshaderinc"
