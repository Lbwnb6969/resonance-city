shader_type spatial;
render_mode diffuse_burley, specular_disabled;
#include "res://scripts/visual/shaders/creation_safe_math.gdshaderinc"
varying vec3 world_at;
varying vec2 bridge_paving;
varying float surface_pattern;
uniform float season_rain = 0.0;
uniform sampler2D cobble_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform bool use_cobble_tex = false;
#include "res://scripts/visual/shaders/creation_path_palette.gdshaderinc"
#include "res://scripts/visual/shaders/creation_era_road.gdshaderinc"
#include "res://scripts/visual/shaders/creation_promenade_pattern.gdshaderinc"
#include "res://scripts/visual/shaders/creation_road_paving.gdshaderinc"
#include "res://scripts/visual/shaders/creation_road_paving_seams.gdshaderinc"
vec3 bridge_timber(vec2 at) {
	float board=floor(at.x/.35);
	float joint=min(fract(at.x/.35),1.0-fract(at.x/.35))*.35;
	float aa=max(fwidth(joint),.0005);
	float face=smoothstep(.003-aa,.009+aa,joint);
	float variation=path_hash(vec2(board,17.0));
	vec3 wood=mix(vec3(.56,.46,.32),vec3(.66,.56,.40),variation);
	float footprint=max(length(dFdx(at)),length(dFdy(at)));
	float detail=1.0-smoothstep(.012,.045,footprint);
	float grain=path_noise(vec2(at.x*35.0,at.y*1.8));
	wood*=1.0+(grain-.5)*.11*detail;
	return mix(wood*.70,wood,face);
}
#include "res://scripts/visual/shaders/creation_meadow_contact.gdshaderinc"
#include "res://scripts/visual/shaders/creation_window_bounce.gdshaderinc"
void vertex() { world_at = (MODEL_MATRIX*vec4(VERTEX,1.0)).xyz; bridge_paving = COLOR.rg; surface_pattern=COLOR.b; }
void fragment() {
	EMISSION=window_ground_bounce(world_at.xz);
	NORMAL = safe_normalize(NORMAL);
	vec3 earth = path_color(world_at.xz);
	float keep = mix(junction_paving_keep(world_at.xz), 1.0, max(bridge_paving.x, bridge_paving.y));
	vec4 paving = mix(vec4(earth, 0.0), paving_sample(world_at.xz, surface_pattern, earth), keep);
	NORMAL=paving_normal(NORMAL,VERTEX,paving.a*(1.0-bridge_paving.x)*(1.0-bridge_paving.y)+promenade_height(world_at.xz)*bridge_paving.y);
	vec3 surface=mix(paving.rgb,bridge_timber(UV),bridge_paving.x);
	surface=mix(surface,promenade_color(world_at.xz),bridge_paving.y);
	ALBEDO = era_road_color(world_at.xz,surface,surface_pattern>.125 ? 1.0 - keep : 1.0);
	if (use_cobble_tex && bridge_paving.x < 0.5) {
		vec3 cobble_rgb = texture(cobble_tex, world_at.xz * 0.38).rgb;
		vec3 cobble_mod = clamp(cobble_rgb / 0.952, vec3(0.86), vec3(1.12));
		ALBEDO *= mix(vec3(1.0), cobble_mod, 0.44 * (0.5 + 0.5 * keep));
	}
	if (season_rain > 0.001) {
		float wet_patch = smoothstep(0.44, 0.78, path_noise(world_at.xz * 0.48 + vec2(3.1, 7.4)));
		float puddle = smoothstep(0.62, 0.86, path_noise(world_at.xz * 0.82 - vec2(5.2, 2.7))) * (1.0 - bridge_paving.x * 0.65);
		// Damp stone darkens warmly; shallow rain puddles catch soft sky glint and tiny raindrop rings
		ALBEDO *= mix(1.0, 0.82, season_rain * (0.45 + 0.55 * wet_patch));
		vec2 rcell = floor(world_at.xz * 2.4);
		vec2 rctr = (rcell + vec2(path_hash(rcell), path_hash(rcell + 13.0))) / 2.4;
		float rage = fract(TIME * 1.55 + path_hash(rcell + 5.0));
		float rring = (1.0 - smoothstep(0.010, 0.028, abs(distance(world_at.xz, rctr) - rage * 0.22))) * (1.0 - rage);
		vec3 sky_glint = vec3(0.76, 0.84, 0.86);
		ALBEDO = mix(ALBEDO, mix(ALBEDO * 0.86, sky_glint, 0.34), puddle * season_rain);
		ALBEDO += vec3(0.08, 0.09, 0.085) * rring * puddle * season_rain;
	}
	ROUGHNESS = mix(1.0, 0.52, season_rain * 0.65);
}
