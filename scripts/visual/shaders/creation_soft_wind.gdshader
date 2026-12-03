shader_type spatial;
render_mode cull_disabled,specular_disabled;
#include "res://scripts/visual/shaders/creation_safe_math.gdshaderinc"
#include "res://scripts/visual/shaders/creation_wind.gdshaderinc"
uniform vec4 tint:source_color=vec4(1.);
uniform bool cloth=false;
uniform float wind_time_override=-1.;
uniform sampler2D linen_texture:source_color,filter_linear_mipmap,repeat_enable;
uniform bool use_linen_texture=false;
uniform float linen_scale=0.95;
varying float motion_weight;
varying vec3 world_pos;
void vertex(){
	vec3 world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	world_pos=world;
	float clock=wind_time_override<0.?TIME:wind_time_override;
	motion_weight=COLOR.a*COLOR.a;
	vec3 drift=creation_wind_offset(world.xz,clock,cloth?.018:.022);
	if(cloth){
		float flutter=sin(world.x*5.4+world.z*4.6-clock*3.2)*.008+cos(world.x*8.7-world.z*6.9-clock*4.6)*.004;
		drift.y=creation_wind_gust(world.xz,clock)*.024+flutter;
		drift.xz+=vec2(cos(world.z*6.0-clock*3.0),sin(world.x*5.7-clock*2.8))*.004;
	}
	VERTEX+=inverse(mat3(MODEL_MATRIX))*drift*motion_weight;
}
void fragment(){
	vec3 base=tint.rgb;
	if(cloth&&use_linen_texture){
		vec2 luv=world_pos.xz*linen_scale;
		vec3 tex=texture(linen_texture,luv).rgb;
		base*=mix(vec3(1.),tex*1.18,.62);
		float detail=1.-smoothstep(8.,30.,length(VERTEX));
		vec2 weave=vec2(sin(luv.x*220.),sin(luv.y*220.));
		NORMAL=safe_normalize(NORMAL+vec3(weave*.012*detail,0.));
	}
	ALBEDO=base;
	ROUGHNESS=cloth?.95:.96;
	AO=mix(.86,1.,motion_weight);
}
