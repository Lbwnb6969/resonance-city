#include "res://scripts/visual/shaders/creation_tiled_field.gdshaderinc"
#include "res://scripts/visual/shaders/creation_valley_river.gdshaderinc"
uniform bool scenery_river = false;
uniform sampler2DArray water_field : filter_linear, repeat_disable;
uniform vec4 water_world_rect = vec4(-48.0, -48.0, 96.0, 96.0);
uniform vec4 bank_soil : source_color = vec4(0.54, 0.49, 0.36, 1.0);
uniform sampler2D bank_sand : source_color, filter_linear_mipmap, repeat_enable;
uniform bool bank_sand_enabled = false;
uniform vec4 bank_sand_tint : source_color = vec4(0.64, 0.58, 0.45, 1.0);
uniform float shore_water_level = -.16;

float shore_distance(vec2 at) {
	if (scenery_river) { return abs(at.x - valley_river_x(at.y, water_world_rect.y + water_world_rect.w)) - 2.3; }
	return tiled_field_sample(water_field, (at - water_world_rect.xy) / water_world_rect.zw).r;
}

vec3 shore_bank_soil(vec3 grass, float metres, float height) {
	float bank = (1.0 - smoothstep(-0.08, -0.012, height)) * (1.0 - smoothstep(0.14, 0.42, metres));
	return mix(grass, bank_soil.rgb * 0.80, bank * 0.34);
}

float shore_damp(float metres, float height) {
	return (1.0 - smoothstep(0.015, 0.14, height - shore_water_level)) * (1.0 - smoothstep(0.01, 0.18, metres));
}

float shore_sand_cover(vec3 at, float distance) {
	// Organic intermittent beaches & pebble pockets break up mechanical oval pond rims.
	float jitter = (meadow_noise(at.xz * 1.15) - 0.5) * 0.28 + (meadow_noise(at.xz * 3.4) - 0.5) * 0.08;
	float width = max(0.06, 0.20 + jitter);
	float sediment = smoothstep(0.32, 0.70, meadow_noise(at.xz * 0.92 + vec2(3.1, 7.4)));
	return sediment * (1.0 - smoothstep(-0.04, width, distance)) * (1.0 - smoothstep(0.03, 0.13, at.y - shore_water_level));
}

vec3 shore_ground(vec3 world, vec3 grass) {
	vec2 at = world.xz;
	float distance = shore_distance(at);
	float break_noise = (meadow_noise(at * 1.25) - 0.5) * 0.16 + (meadow_noise(at * 3.8) - 0.5) * 0.06;
	float organic_dist = distance + break_noise;
	float wet = (1.0 - smoothstep(-0.04, 0.19, organic_dist)) * (1.0 - smoothstep(0.012, 0.10, world.y - shore_water_level));
	// Blend warm damp river-moss/earth organically so grass tufts still reach the waterline.
	vec3 damp_grass = mix(grass * vec3(0.84, 0.90, 0.78), bank_soil.rgb * 0.82, 0.45);
	vec3 old_bank = mix(grass, damp_grass, wet * 0.52);
	if (!bank_sand_enabled || distance > 0.58) { return old_bank; }
	vec4 sand = texture(bank_sand, at * 0.34);
	vec3 mean_sample = OUTPUT_IS_SRGB ? vec3(0.451, 0.384, 0.290) : vec3(0.171, 0.122, 0.068);
	vec3 dry_sand = bank_sand_tint.rgb * mix(vec3(1.0), sand.rgb / mean_sample, 0.52);
	vec3 shore = dry_sand * mix(1.0, 0.72, wet);
	float edge = shore_sand_cover(world, distance);
	float relief = (sand.a - 0.5) * 0.32 - (meadow_noise(at * 2.4) - 0.5) * 0.08;
	float coverage = clamp(edge + edge * (1.0 - edge) * relief, 0.0, 1.0);
	return mix(old_bank, shore, coverage * 0.86);
}
