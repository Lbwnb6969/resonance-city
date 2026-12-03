#include "res://scripts/visual/shaders/creation_safe_math.gdshaderinc"
#include "res://scripts/visual/shaders/creation_material_noise.gdshaderinc"
#include "res://scripts/visual/shaders/creation_roof_layer_direction.gdshaderinc"
uniform vec4 roof_color : source_color = vec4(0.73, 0.44, 0.33, 1.0);
uniform sampler2D roof_glaze_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform bool use_roof_glaze = false;
varying vec3 roof_normal;
varying vec3 roof_at;

float tile_hash(vec2 p) {
	return material_hash(p);
}

void vertex() {
	roof_normal = safe_normalize(MODEL_NORMAL_MATRIX * NORMAL);
	roof_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float pulse_integral(float x, float width) {
	return floor(x) * width + min(fract(x), width);
}

float filtered_joint(float at, float width, float footprint) {
	float half_pixel = footprint * 0.5;
	return clamp((pulse_integral(at + half_pixel, width) - pulse_integral(at - half_pixel, width)) / footprint, 0.0, 1.0);
}

void fragment() {
	vec3 normal = safe_normalize(roof_normal);
	vec3 contour = vec3(normal.z, 0.0, -normal.x);
	if (dot(contour, contour) < 0.0001) { contour = vec3(1.0, 0.0, 0.0); }
	contour = safe_normalize(contour);
	vec3 downhill = safe_normalize(cross(contour, normal));
	vec3 px = dFdx(roof_at), py = dFdy(roof_at);
	vec2 ux = dFdx(UV), uy = dFdy(UV);
	float determinant = ux.x * uy.y - ux.y * uy.x;
	if (abs(determinant) > 0.0000000001) {
		vec3 u = (px * uy.y - py * ux.y) / determinant;
		vec3 v = (py * ux.x - px * uy.x) / determinant;
		contour = safe_normalize(u - normal * dot(normal, u));
		downhill = safe_normalize(v - normal * dot(normal, v) - contour * dot(contour, v));
	}
	downhill = roof_layer_downhill(downhill);
	vec2 tile = UV;
	vec2 footprint = max(fwidth(tile), vec2(0.0001));
	float detail = 1.0 - smoothstep(0.22, 0.78, max(footprint.x, footprint.y));
	tile.x += mod(floor(tile.y), 2.0) * 0.5;
	vec2 cell = floor(tile);
	float seed = tile_hash(cell);
	float tilt = tile_hash(cell + vec2(19.3, 47.1));
	float patch_var = tile_hash(floor(cell * 0.35 + vec2(3.1, 7.7)));
	float side_joint = filtered_joint(tile.x + 0.035, 0.075, footprint.x);
	float overlap = filtered_joint(tile.y, 0.125, footprint.y);
	float barrel = (sin(PI * fract(tile.x + footprint.x * 0.5)) - sin(PI * fract(tile.x - footprint.x * 0.5))) / (PI * footprint.x);
	float across = -barrel * 0.22 + (seed - 0.5) * 0.035;
	float along = 0.055 + (tilt - 0.5) * 0.045;
	vec3 tile_normal = safe_normalize(normal + (contour * across - downhill * along) * detail);
	NORMAL = safe_normalize((VIEW_MATRIX * vec4(tile_normal, 0.0)).xyz);

	// Hand-fired clay & slate kiln variation + subtle weathered patina
	vec3 scatter = mix(vec3(0.905, 0.895, 0.880), vec3(1.085, 1.045, 0.985), seed);
	vec3 weather = mix(vec3(0.96, 0.97, 0.98), vec3(1.04, 1.01, 0.96), patch_var);
	vec3 base = roof_color.rgb * mix(vec3(1.0), scatter * weather, 0.35 + 0.65 * detail);
	float glaze_lum = 0.5;
	if (use_roof_glaze) {
		vec3 glaze_rgb = texture(roof_glaze_tex, roof_at.xz * 0.42).rgb;
		vec3 glaze_mod = clamp(glaze_rgb / 0.95, vec3(0.86), vec3(1.12));
		base *= mix(vec3(1.0), glaze_mod, 0.36 + 0.34 * detail);
		glaze_lum = dot(glaze_rgb, vec3(0.3, 0.59, 0.11));
	}
	// Restrained moss tucked inside shaded overlap seams
	float moss = smoothstep(0.80, 0.98, tilt) * overlap * detail;
	base = mix(base, base * vec3(0.74, 0.92, 0.68), moss * 0.34);
	float cavity = 1.0 - detail * (overlap * 0.21 + side_joint * 0.072);
	ALBEDO = base * cavity;
	AO = cavity;
	AO_LIGHT_AFFECT = 0.42;
	ROUGHNESS = clamp(mix(0.66, 0.84, seed) + (0.95 - glaze_lum) * 0.22, 0.58, 0.90);
	SPECULAR = 0.40;
}
