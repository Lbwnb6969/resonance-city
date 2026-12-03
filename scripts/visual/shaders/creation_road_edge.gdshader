shader_type spatial;
render_mode blend_mix, diffuse_burley, specular_disabled, cull_disabled;
#include "res://scripts/visual/shaders/creation_safe_math.gdshaderinc"
varying vec3 world_at;
varying flat vec4 edge_a;
varying flat vec4 edge_b;
varying flat vec4 edge_c;
varying flat vec4 edge_middle;
varying float deck_amount;
#include "res://scripts/visual/shaders/creation_path_palette.gdshaderinc"
#include "res://scripts/visual/shaders/creation_meadow_palette.gdshaderinc"
#include "res://scripts/visual/shaders/creation_shore_palette.gdshaderinc"
#include "res://scripts/visual/shaders/creation_meadow_contact.gdshaderinc"
#include "res://scripts/visual/shaders/creation_window_bounce.gdshaderinc"

void vertex() {
	world_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	edge_a = vec4(UV, UV2); edge_b = CUSTOM0; edge_c = CUSTOM1;
	edge_middle = CUSTOM2; deck_amount = COLOR.r;
}

float edge_distance(vec2 at, vec4 edge) {
	vec2 delta = edge.zw - edge.xy;
	float t = clamp(dot(at - edge.xy, delta) / max(dot(delta, delta), 0.00000001), 0., 1.);
	return length(at - edge.xy - delta * t);
}

void fragment() {
	EMISSION = window_ground_bounce(world_at.xz);
	float distance = min(edge_distance(world_at.xz, edge_a), min(edge_distance(world_at.xz, edge_b), edge_distance(world_at.xz, edge_c)));
	distance = min(distance, edge_distance(world_at.xz, edge_middle));
	// Wider multi-scale grass encroachment softens rounded road caps & linear shoulders into the meadow.
	float across = clamp(distance / 0.30, 0.0, 1.0);
	float broad = path_noise(world_at.xz * 2.0);
	float mid = path_noise(world_at.xz * 6.0 + vec2(5.3, 1.9));
	float fine = path_noise(world_at.xz * 15.0);
	float roots = broad * 0.46 + mid * 0.35 + fine * 0.19;
	float fringe = clamp(across + (roots - 0.5) * 1.12 * (4.0 * across * (1.0 - across)), 0.0, 1.0);
	float reveal = smoothstep(0.06, 0.85, fringe);
	float dry_land = smoothstep(0.08, 0.60, shore_distance(world_at.xz));
	vec3 grass = meadow_contact_color(world_at.xz, shore_ground(world_at, meadow_color(world_at.xz, PROJECTION_MATRIX)));
	vec3 earth = path_color(world_at.xz);
	vec3 loam = mix(earth * vec3(0.84, 0.83, 0.76), grass, 0.34);
	ALBEDO = mix(grass, loam, smoothstep(0.0, 0.52, fringe));
	ALPHA = (1.0 - reveal) * dry_land * (1.0 - deck_amount);
	vec3 normal = safe_normalize(mix(meadow_normal(world_at.xz), vec3(0.0, 1.0, 0.0), reveal));
	NORMAL = safe_normalize((VIEW_MATRIX * vec4(normal, 0.0)).xyz);
	ROUGHNESS = 1.0;
}
