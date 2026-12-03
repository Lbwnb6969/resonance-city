shader_type spatial;
render_mode specular_disabled, cull_disabled;
#include "res://scripts/visual/shaders/creation_safe_math.gdshaderinc"
#include "res://scripts/visual/shaders/creation_paint_color.gdshaderinc"
#include "res://scripts/visual/shaders/creation_foliage_motion.gdshaderinc"
uniform float season_gold = 0.0;
uniform float alpine_tint = 0.0;
uniform float micro_normal_strength = 0.018;
uniform float transmission_strength = 0.52;
varying float leaf_height;
varying vec3 leaf_world;
varying vec3 canopy_normal;

float leaf_hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float leaf_grain(vec2 p) {
	vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(leaf_hash(i), leaf_hash(i + vec2(1, 0)), f.x), mix(leaf_hash(i + vec2(0, 1)), leaf_hash(i + vec2(1, 1)), f.x), f.y);
}
float leaf_paper(vec3 p, vec3 weights) { return dot(vec3(leaf_grain(p.yz), leaf_grain(p.xz), leaf_grain(p.xy)), weights); }
vec3 leaf_micro_normal(vec3 world, vec3 n) {
	vec3 weights = pow(abs(n), vec3(3)); weights /= max(dot(weights, vec3(1)), 0.0001);
	vec3 p = world * 23.0;
	float a = leaf_paper(p, weights);
	vec3 slope = vec3(leaf_paper(p + vec3(0.15, 0, 0), weights) - a, leaf_paper(p + vec3(0, 0.15, 0), weights) - a, leaf_paper(p + vec3(0, 0, 0.15), weights) - a) / 0.15;
	return safe_normalize(n - (slope - n * dot(n, slope)) * micro_normal_strength);
}

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1)).xyz;
	VERTEX += inverse(mat3(MODEL_MATRIX)) * creation_foliage_offset(world, COLOR.a);
	leaf_world = (MODEL_MATRIX * vec4(VERTEX, 1)).xyz;
	canopy_normal = safe_normalize(MODEL_NORMAL_MATRIX * NORMAL);
	leaf_height = COLOR.a;
}

void fragment() {
	float footprint = max(length(dFdx(leaf_world)), length(dFdy(leaf_world)));
	float detail = 1.0 - smoothstep(0.006, 0.028, footprint);
	vec3 normal = safe_normalize(canopy_normal);
	vec3 world_normal = normal;
	if (detail > 0.001) { world_normal = safe_normalize(mix(normal, leaf_micro_normal(leaf_world, normal), detail)); }
	NORMAL = safe_normalize((VIEW_MATRIX * vec4(world_normal, 0)).xyz);
	float cluster = leaf_grain(leaf_world.xz * 2.2 + vec2(leaf_world.y * 1.4, 3.1));
	float grain = detail > 0.001 ? (leaf_grain(leaf_world.xz * 18.0) * 0.05 - 0.025) * detail : 0.0;
	vec3 paint = creation_paint_color(COLOR.rgb);
	// Warm sunlit top crown vs cool lush shaded inner leaves
	vec3 sun_shift = mix(vec3(0.88, 0.97, 1.05), vec3(1.08, 1.04, 0.90), smoothstep(0.16, 0.86, leaf_height * 0.72 + cluster * 0.28));
	paint *= sun_shift;
	// Alpine crisp spruce-emerald tone vs rich clustered autumn (evergreen pine + ginkgo gold + maple crimson).
	paint = mix(paint, paint * vec3(0.84, 1.03, 1.05), alpine_tint * 0.65);
	float grove_band = leaf_grain(floor(leaf_world.xz * 0.22) * 0.73 + vec2(4.7, 9.1));
	vec3 autumn_color = paint;
	if (grove_band < 0.22) {
		autumn_color = paint * vec3(0.76, 0.92, 0.84); // evergreen alpine conifer contrast
	} else if (grove_band < 0.68) {
		autumn_color = paint * vec3(1.36, 0.96, 0.46); // luminous ginkgo & birch gold
	} else {
		autumn_color = paint * vec3(1.42, 0.66, 0.40); // warm maple & amber-crimson
	}
	ALBEDO = mix(paint, autumn_color, season_gold * 0.84) * (1.0 + grain);
	float canopy_ao = mix(0.70, 1.0, smoothstep(0.10, 0.90, leaf_height));
	AO = canopy_ao;
	ROUGHNESS = 0.95;
	SPECULAR = 0.0;
	float edge = pow(1.0 - abs(dot(safe_normalize(NORMAL), safe_normalize(VIEW))), 2.0);
	RIM = edge * 0.06;
	RIM_TINT = 0.92;
}

void light() {
	float ndl = dot(safe_normalize(NORMAL), safe_normalize(LIGHT));
	float wrapped = clamp((ndl + 0.38) / 1.38, 0.0, 1.0);
	float edge = pow(1.0 - abs(dot(safe_normalize(NORMAL), safe_normalize(VIEW))), 2.0);
	float transmitted = pow(max(-ndl, 0.0), 1.45) * transmission_strength * (0.55 + edge * 0.45);
	vec3 transmission_tint = mix(vec3(1.0), vec3(1.20, 1.02, 0.68), 0.48);
	DIFFUSE_LIGHT += (vec3(wrapped) + transmission_tint * transmitted) * LIGHT_COLOR * ATTENUATION / 3.14159265;
}
