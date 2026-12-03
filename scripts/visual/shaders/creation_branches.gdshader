shader_type spatial;
render_mode diffuse_burley, specular_disabled;
#include "res://scripts/visual/shaders/creation_safe_math.gdshaderinc"
#include "res://scripts/visual/shaders/creation_foliage_motion.gdshaderinc"

varying vec3 bark_world;
varying float bark_height;

float bark_hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float bark_noise(vec2 p) {
	vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(bark_hash(i), bark_hash(i + vec2(1, 0)), f.x), mix(bark_hash(i + vec2(0, 1)), bark_hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX += inverse(mat3(MODEL_MATRIX)) * creation_foliage_offset(world, COLOR.a);
	bark_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	bark_height = COLOR.a;
}

void fragment() {
	// Vertical fibrous bark grain + subtle mossy darkening at the trunk base
	float angle_coord = atan(bark_world.z, bark_world.x) * 3.0 + bark_world.x * 1.7 + bark_world.z * 1.3;
	float ridge = bark_noise(vec2(angle_coord * 4.5, bark_world.y * 2.2));
	float fine = bark_noise(vec2(angle_coord * 14.0, bark_world.y * 5.5));
	float grain = (ridge * 0.65 + fine * 0.35 - 0.5) * 0.24;
	float base_moss = 1.0 - smoothstep(0.0, 0.38, bark_height);
	vec3 bark = COLOR.rgb * (1.0 + grain);
	bark = mix(bark, bark * vec3(0.76, 0.88, 0.72), base_moss * 0.32);
	ALBEDO = bark;
	AO = mix(0.76, 1.0, smoothstep(0.0, 0.45, bark_height));
	ROUGHNESS = 0.96;
	SPECULAR = 0.0;
}
