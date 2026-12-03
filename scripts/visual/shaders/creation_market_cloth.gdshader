shader_type spatial;
render_mode cull_disabled,specular_disabled;
#include "res://scripts/visual/shaders/creation_safe_math.gdshaderinc"
#include "res://scripts/visual/shaders/creation_wind.gdshaderinc"
uniform float wind_time_override=-1.;
uniform sampler2D linen_texture:source_color,filter_linear_mipmap,repeat_enable;
uniform bool use_linen_texture=false;
uniform float linen_scale=1.45;
varying float pin;
varying vec3 world_pos;
void vertex(){
 vec3 world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
 world_pos=world;
 float clock=wind_time_override<0.?TIME:wind_time_override;
 pin=COLOR.a;
 vec3 drift=creation_wind_offset(world.xz,clock,.018);
 float flutter=sin(world.x*5.8+world.z*4.2-clock*3.4)*.0085+cos(world.x*9.3-world.z*7.1-clock*4.9)*.0045;
 drift.y=creation_wind_gust(world.xz,clock)*.024+flutter;
 drift.xz+=vec2(cos(world.z*6.4-clock*3.1),sin(world.x*6.1-clock*2.9))*.0045;
 VERTEX+=inverse(mat3(MODEL_MATRIX))*drift*pin*pin;
}
void fragment(){
 vec3 base=COLOR.rgb;
 if(use_linen_texture){
  vec3 tex=texture(linen_texture,UV*linen_scale).rgb;
  base*=mix(vec3(1.),tex*1.18,.60);
 }
 ALBEDO=base;
 float detail=1.-smoothstep(8.,30.,length(VERTEX));
 vec2 weave=vec2(sin(UV.x*260.),sin(UV.y*260.));
 NORMAL=safe_normalize(NORMAL+vec3(weave*.014*detail,0.));
 ROUGHNESS=.95;
 AO=mix(.82,1.,smoothstep(0.,.30,pin));
}
