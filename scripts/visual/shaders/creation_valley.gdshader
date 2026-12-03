shader_type spatial;
render_mode diffuse_burley, specular_disabled, fog_disabled;
#include "res://scripts/visual/shaders/creation_safe_math.gdshaderinc"
varying vec3 world_at;
varying vec3 terrain_normal;
varying float local_relief;
#include "res://scripts/visual/shaders/creation_meadow_palette.gdshaderinc"
#include "res://scripts/visual/shaders/creation_shore_palette.gdshaderinc"
uniform vec3 valley_haze_color = vec3(0.66, 0.79, 0.86);
uniform vec3 sky_horizon_color = vec3(0.81, 0.90, 0.94);
uniform float snow_line = 24.0;
uniform float night_tint = 0.0;
uniform float evening_tint = 0.0;

void vertex() {
	world_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	terrain_normal = safe_normalize(MODEL_NORMAL_MATRIX * NORMAL);
	local_relief = UV2.x;
}

void fragment() {
	vec3 grass = shore_ground(world_at, meadow_color(world_at.xz, PROJECTION_MATRIX));
	float dist = length(world_at.xz);
	vec3 n = safe_normalize(terrain_normal);
	float slope = 1.0 - clamp(n.y, 0.0, 1.0);
	float ridge_n = meadow_noise(world_at.xz * 0.042) * 0.58 + meadow_noise(world_at.xz * 0.13 + vec2(4.7, 9.2)) * 0.42;

	// Conifer & hillside woodland belt above valley floor (y = 5..24m)
	float forest_mask = smoothstep(4.5, 12.5, world_at.y + (ridge_n - 0.5) * 4.2) * (1.0 - smoothstep(20.0, 31.0, world_at.y));
	vec3 pine_belt = mix(vec3(0.18, 0.34, 0.23), vec3(0.28, 0.44, 0.27), ridge_n);
	pine_belt = mix(pine_belt, vec3(0.16, 0.33, 0.26), alpine_tint * 0.52);
	vec3 autumn_belt = mix(vec3(0.62, 0.38, 0.17), vec3(0.74, 0.54, 0.22), ridge_n);
	vec3 woodland = mix(pine_belt, autumn_belt, season_gold * 0.82);
	vec3 terrain = mix(grass, woodland, forest_mask * 0.74 * smoothstep(54.0, 92.0, dist));

	// Stratified alpine granite / limestone cliffs on steeper slopes & high ridges
	vec3 rock_base = mix(vec3(0.38, 0.43, 0.45), vec3(0.56, 0.58, 0.55), ridge_n);
	rock_base = mix(rock_base, vec3(0.42, 0.49, 0.58), alpine_tint * 0.75);
	rock_base = mix(rock_base, vec3(0.56, 0.45, 0.35), season_gold * 0.58);
	// Dipping beds broken by oblique flutes. Fade detail below the pixel footprint.
	float cliff = smoothstep(0.055, 0.33, slope) * smoothstep(120.0, 170.0, dist);
	vec3 bed_axis = vec3(0.145, 0.94, -0.19);
	vec3 flute_axis = vec3(-0.42, 0.19, 0.31);
	float bed = dot(world_at, bed_axis) + ridge_n * 5.8;
	float flute = dot(world_at, flute_axis) + ridge_n * 8.0;
	float bed_filter = 1.0 - smoothstep(0.8, 3.1, fwidth(bed));
	float flute_filter = 1.0 - smoothstep(0.8, 3.1, fwidth(flute));
	float ledge = sin(bed) * bed_filter;
	float grain = cos(flute) * flute_filter;
	vec3 relief_gradient = bed_axis * cos(bed) * bed_filter * 0.30 - flute_axis * sin(flute) * flute_filter * 0.42;
	vec3 rock_normal = safe_normalize(n - cliff * (relief_gradient - n * dot(n, relief_gradient)));
	vec3 rock = rock_base * (0.96 + cliff * (ledge * 0.115 + grain * 0.065));
	rock *= mix(vec3(1.0), vec3(1.10, 0.87, 0.75), season_gold * cliff);
	float rock_mask = clamp(smoothstep(0.18, 0.54, slope) * 0.88 + smoothstep(17.0, 30.0, world_at.y) * 0.65, 0.0, 0.94);
	terrain = mix(terrain, rock, rock_mask * smoothstep(52.0, 84.0, dist));

	// Crisp sunlit snowcaps on alpine shoulders & high ridges (steep cliff faces stay dark granite)
	float crest = smoothstep(0.015, 0.39, local_relief);
	float gully = smoothstep(0.025, 0.36, -local_relief);
	float drift = meadow_noise(world_at.xz * vec2(0.061, 0.029) + vec2(ridge_n * 2.0, 5.7));
	float snow_h = world_at.y + (ridge_n - 0.5) * 13.0 + (drift - 0.5) * 10.0
		+ 6.0 * crest + 9.0 * gully * drift - 21.0 * slope;
	float snow_mask = smoothstep(snow_line - 2.0, snow_line + 6.0, snow_h) * smoothstep(140.0, 200.0, dist);
	vec3 snow_col = mix(vec3(0.68, 0.74, 0.80), vec3(0.84, 0.75, 0.65), evening_tint * 0.65 + season_gold * 0.28);
	snow_col = mix(snow_col, vec3(0.46, 0.58, 0.78), night_tint * 0.80);
	terrain = mix(terrain, snow_col, snow_mask * 0.94);

	// Painterly warm-sun / cool-shadow ridge sculpting so distant peaks stay crisp and sculptural
	vec3 sun_dir = normalize(vec3(-0.42, 0.65, 0.62));
	vec3 shaded_normal = safe_normalize(mix(rock_normal, n, snow_mask));
	NORMAL = safe_normalize(mat3(VIEW_MATRIX) * shaded_normal);
	float lit = clamp(dot(shaded_normal, sun_dir) * 0.5 + 0.5, 0.0, 1.0);
	vec3 shadow_tint = mix(vec3(0.76, 0.84, 0.96), vec3(0.52, 0.62, 0.84), night_tint);
	vec3 sun_tint = mix(vec3(1.08, 1.05, 0.98), vec3(1.12, 0.92, 0.76), evening_tint * 0.6 + season_gold * 0.4);
	sun_tint = mix(sun_tint, vec3(0.78, 0.86, 1.02), night_tint);
	terrain *= mix(shadow_tint, sun_tint, smoothstep(0.15, 0.88, lit));

	// Controlled single-pass aerial perspective (no double-fogging!):
	// Valley bases gather luminous mist while high snowy ridges stay legible against the sky.
	float low_mist = exp(-max(world_at.y, 0.0) * 0.055) * smoothstep(95.0, 270.0, dist) * 0.44;
	float peak_clarity = 1.0 - smoothstep(22.0, 56.0, world_at.y) * 0.32;
	float dist_haze = smoothstep(95.0, 355.0, dist) * mix(0.62, 0.54, alpine_tint) * peak_clarity;
	float rim_blend = smoothstep(325.0, 364.0, dist);
	vec3 aerial = mix(valley_haze_color, sky_horizon_color, 0.48);
	float haze = mix(clamp(dist_haze + low_mist, 0.0, 0.82), 1.0, rim_blend * 0.92);
	vec3 air = mix(aerial, sky_horizon_color, rim_blend);
	ALBEDO = mix(terrain, air * (1.0 - night_tint), haze);
	float grazing = 1.0 - smoothstep(0.05, 0.75, abs(dot(NORMAL, VIEW)));
	float moon = night_tint * crest * smoothstep(10.0, 28.0, world_at.y) * (0.28 + 0.72 * grazing);
	EMISSION = air * haze * night_tint + mix(vec3(0.055, 0.075, 0.12), vec3(0.13, 0.16, 0.20), snow_mask) * moon * (1.0 - haze);
	ROUGHNESS = 1.0;
}
