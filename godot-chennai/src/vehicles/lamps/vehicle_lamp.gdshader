shader_type spatial;
// A vehicle material with switchable lamps (G-780); see the include. Back faces culled, as the
// imported atlas material.
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://src/vehicles/lamps/vehicle_lamp.gdshaderinc"
