shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, diffuse_burley, specular_disabled;
#include "res://scripts/visual/shaders/creation_meadow_blades.gdshaderinc"

void light() {
	float ndotl = dot(NORMAL,LIGHT);
	float wrapped = mix(max(ndotl,0.0),grass2_sun_wrap(ndotl),smoothstep(.02,.48,tip));
	float back_sun = clamp(dot(-VIEW,LIGHT)*0.5+0.5,0.0,1.0);
	float transmission = pow(tip,1.35)*detail*(0.35+0.65*back_sun);
	// Godot multiplies final diffuse by ALBEDO; LIGHT_COLOR already includes PI.
	DIFFUSE_LIGHT += (vec3(wrapped)+vec3(0.24,0.28,0.09)*transmission)*LIGHT_COLOR*ATTENUATION/PI;
}
