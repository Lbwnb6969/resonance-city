shader_type spatial;
#include "res://scripts/visual/shaders/creation_safe_math.gdshaderinc"
#include "res://scripts/visual/shaders/creation_festival_wave.gdshaderinc"
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform vec4 water_deep : source_color = vec4(0.16, 0.43, 0.47, 1.0);
uniform vec4 water_shallow : source_color = vec4(0.42, 0.66, 0.54, 1.0);
uniform vec4 sky_reflection_day : source_color = vec4(0.74, 0.89, 0.96, 1.0);
uniform vec4 sky_reflection_evening : source_color = vec4(0.98, 0.70, 0.46, 1.0);
uniform float evening : hint_range(0.0, 1.0) = 0.0;
uniform float night : hint_range(0.0, 1.0) = 0.0;
uniform float warm_night : hint_range(0.0, 1.0) = 0.0;
uniform vec2 travel_ripple_at = vec2(0.0);
uniform float travel_ripple_time = 0.0;
uniform float travel_ripple_strength = 0.0;
uniform float season_rain = 0.0;
varying vec3 world_at;
#include "res://scripts/visual/shaders/creation_water_lamps.gdshaderinc"
#include "res://scripts/visual/shaders/creation_meadow_palette.gdshaderinc"
#include "res://scripts/visual/shaders/creation_shore_palette.gdshaderinc"
#include "res://scripts/visual/shaders/creation_meadow_contact.gdshaderinc"
#include "res://scripts/visual/shaders/creation_travel_ripple.gdshaderinc"
#include "res://scripts/visual/shaders/creation_surface_height.gdshaderinc"

void vertex() { world_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

void fragment() {
	vec2 at = world_at.xz;
	float shore_metres = shore_distance(at);
	float depth = max(0.0, -shore_metres);
	float bed_depth = depth;
	bool bed_sample = terrain_height_enabled && all(greaterThanEqual(at, terrain_height_rect.xy)) && all(lessThanEqual(at, terrain_height_rect.xy + terrain_height_rect.zw));
	if (bed_sample) { bed_depth = max(0.0, world_at.y - terrain_surface_height(at)); }
	float grain = meadow_noise(at * 2.1) * 0.07 + meadow_noise(at * 0.52) * 0.04;
	float water_cover = smoothstep(0.008, 0.14 + grain, depth);
	float wave_a = sin(at.x * 2.5 + at.y * 1.7 + TIME * 0.85);
	float wave_b = cos(at.x * 1.8 - at.y * 3.0 - TIME * 0.65);
	float wave_c = sin(at.x * 4.2 - at.y * 3.6 + TIME * 1.15) * 0.35;
	vec3 wave_normal = safe_normalize(vec3((wave_a + wave_b + wave_c) * 0.022 * water_cover, 1.0, (wave_a - wave_b - wave_c) * 0.022 * water_cover));
	NORMAL = safe_normalize((VIEW_MATRIX * vec4(wave_normal, 0.0)).xyz);

	vec3 ground = shore_ground(world_at, meadow_color(at, PROJECTION_MATRIX));
	float water_skin = bed_sample ? smoothstep(0.001, 0.065, bed_depth) : 1.0;
	float bank_damp = shore_damp(shore_metres, world_at.y);
	vec3 bank_color = ground;
	if (water_skin < 1.0) {
		bank_color = shore_bank_soil(meadow_contact_color(at, ground), shore_metres, world_at.y);
		vec3 bank_normal = safe_normalize(terrain_surface_normal(at) + meadow_normal(at) - vec3(0.0, 1.0, 0.0));
		NORMAL = safe_normalize((VIEW_MATRIX * vec4(mix(bank_normal, wave_normal, water_skin), 0.0)).xyz);
	}
	// Crystal-clear sunlit shallow bed transitioning smoothly into rich emerald-teal depth.
	float daylight = (1.0 - night) * (1.0 - evening * 0.80);
	float pebble_detail = 1.0 - smoothstep(0.04, 0.16, max(fwidth(at.x), fwidth(at.y)));
	vec3 bed = mix(bank_soil.rgb * 0.72, water_shallow.rgb, smoothstep(0.02, 0.28 + grain, bed_depth));
	float pebble = smoothstep(0.42, 0.78, meadow_noise(at * vec2(8.0, 11.0)));
	vec3 gravel = mix(bank_soil.rgb * vec3(0.86, 0.76, 0.67), bank_sand_tint.rgb * vec3(1.10, 1.00, 0.84), mix(0.45, pebble, pebble_detail));
	bed = mix(bed, gravel, daylight * 0.84);
	float c1 = sin(at.x * 6.2 + at.y * 1.8 + TIME * 0.72) * cos(at.y * 6.4 - at.x * 1.6 - TIME * 0.58);
	float c2 = sin(at.x * 4.1 - at.y * 5.2 - TIME * 0.48);
	float caustic = smoothstep(0.55, 0.94, c1 * 0.35 + c2 * 0.20 + 0.52);
	float shallows = smoothstep(0.025, 0.14, bed_depth) * (1.0 - smoothstep(0.24, 0.62, bed_depth));
	vec3 caustic_day = mix(vec3(0.036, 0.052, 0.044), vec3(0.062, 0.046, 0.018), season_gold * 0.85);
	bed += mix(caustic_day, vec3(0.055, 0.038, 0.018), evening) * caustic * shallows * (1.0 - night * 0.85);
	float absorption = bed_sample ? 1.0 - exp(-bed_depth * 4.2) : smoothstep(0.16, 0.82 + grain, depth);
	vec3 deep_tint = mix(water_deep.rgb, vec3(0.11, 0.46, 0.58), alpine_tint * 0.78);
	deep_tint = mix(deep_tint, vec3(0.19, 0.36, 0.36), season_gold * 0.55);
	// The native riverbed is only 0.18 m below the surface. Resolve that depth
	// range while keeping the distance-based fallback for the outer valley.
	float day_depth = bed_sample ? smoothstep(0.025, 0.18, bed_depth) : smoothstep(0.12, 1.0, depth);
	absorption = mix(absorption, day_depth * 0.96, daylight);
	vec3 day_tint = mix(vec3(0.10, 0.43, 0.34), vec3(0.035, 0.32, 0.41), smoothstep(0.28, 1.90, depth));
	deep_tint = mix(deep_tint, day_tint, daylight * 0.86);
	deep_tint = mix(deep_tint, mix(vec3(0.05, 0.12, 0.22), vec3(0.11, 0.12, 0.24), warm_night), night * 0.78);
	vec3 water = mix(bed, deep_tint, absorption);

	// Layered autumn shore & maple/ginkgo canopy reflections along the riverbanks
	if (season_gold > 0.01) {
		float bank_refl_band = smoothstep(0.04, 0.34, depth) * (1.0 - smoothstep(0.55, 2.8, depth));
		vec2 refl_uv = at * 0.34 + vec2(wave_a * 0.14, wave_b * 0.18);
		float canopy_patch = meadow_noise(refl_uv);
		float maple_patch = smoothstep(0.46, 0.78, meadow_noise(refl_uv * 1.45 + vec2(4.2, -2.7)));
		vec3 autumn_refl = mix(vec3(0.76, 0.57, 0.25), vec3(0.68, 0.31, 0.17), maple_patch);
		float refl_ripple = 0.62 + 0.38 * sin(at.y * 4.8 + at.x * 1.4 + TIME * 0.9);
		water = mix(water, autumn_refl, bank_refl_band * smoothstep(0.28, 0.72, canopy_patch) * refl_ripple * season_gold * (1.0 - night * 0.85) * 0.34);
	}

	float across_river = at.x - valley_river_x(at.y, water_world_rect.y + water_world_rect.w);
	float river_edge = abs(across_river) - 2.3;
	if (river_edge < 0.0 && river_edge > -0.9 && depth < 0.9) {
		float connected_bank = 1.0 - smoothstep(0.08, 0.24, abs(depth + river_edge));
		float deposit = smoothstep(0.32, 0.72, meadow_noise(at * vec2(0.42, 0.20)));
		float shelf = smoothstep(0.06, 0.17, depth) * (1.0 - smoothstep(0.16, 0.36 + 0.5 * deposit, depth));
		water = mix(water, water_shallow.rgb, connected_bank * shelf * deposit * 0.6);
	}
	float ripples = sin(at.y * 1.15 + TIME * 0.28) + sin(at.x * 1.83 - at.y * 0.34 - TIME * 0.19);
	water *= 1.0 + ripples * 0.022;
	// Advect broken strokes along the meandering +Z channel with the floating leaves.
	float downstream = at.y - TIME * 0.72;
	vec2 current_uv = vec2(across_river * 5.2 + 0.42 * sin(downstream * 0.94), downstream * 0.82);
	float streak = smoothstep(0.61, 0.88, meadow_noise(current_uv));
	float current = (1.0 - smoothstep(-0.82, -0.10, river_edge)) * daylight * smoothstep(0.13, 0.60, depth);
	water += vec3(0.022, 0.055, 0.045) * streak * current;
	vec2 rain_cell = floor(at * 2.0);
	vec2 rain_center = (rain_cell + vec2(meadow_hash(rain_cell), meadow_hash(rain_cell + 19.0))) / 2.0;
	float rain_age = fract(TIME * 1.4 + meadow_hash(rain_cell + 7.0));
	float rain_ring = (1.0 - smoothstep(0.012, 0.035, abs(distance(at, rain_center) - rain_age * 0.3))) * (1.0 - rain_age);
	water += vec3(0.08, 0.095, 0.085) * rain_ring * season_rain * smoothstep(0.08, 0.3, depth);

	// Intermittent delicate shoreline lap foam
	float shore_band = clamp(1.0 - depth / 0.26, 0.0, 1.0);
	float q = depth * 7.5 - TIME * 0.4 + grain * 2.4;
	float b = 1.4 * (shore_band - 0.28);
	float triangle = 2.0 * abs(fract(q) - 0.5);
	float coverage = clamp((triangle + b - 1.1) / max(fwidth(2.0 * q + b), 0.025), 0.0, 1.0);
	float foam = coverage * smoothstep(0.01, 0.05, depth) * (1.0 - smoothstep(0.08, 0.26, depth));
	vec3 foam_color = mix(vec3(0.88, 0.93, 0.87), vec3(0.94, 0.80, 0.64), evening * 0.6);
	float bank_exposure = smoothstep(0.38, 0.72, meadow_noise(at * 0.92));
	water = mix(water, foam_color, foam * bank_exposure * 0.24 * (1.0 - night * 0.65));

	// Expressive Fresnel sky tint & sunlit / moonlit wave-crest glints
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.6);
	vec3 day_sky_refl = mix(sky_reflection_day.rgb, vec3(0.66, 0.86, 0.97), alpine_tint * 0.65);
	day_sky_refl = mix(day_sky_refl, vec3(0.95, 0.79, 0.58), season_gold * 0.72);
	vec3 sky = mix(day_sky_refl, sky_reflection_evening.rgb, evening);
	vec3 night_sky_refl = mix(vec3(0.08, 0.16, 0.30), vec3(0.26, 0.24, 0.42), warm_night);
	sky = mix(sky, night_sky_refl, night);
	float sky_weight = mix(0.07, 0.025, daylight) + fresnel * (mix(0.36, 0.44, season_gold * (1.0 - night)) + 0.12 * daylight);
	water = mix(water, sky, sky_weight * smoothstep(0.04, 0.24, depth));
	float crest = sin(at.y * 3.4 + sin(at.x * 1.2 + TIME * 0.22) * 1.2 - TIME * 0.34);
	float light = smoothstep(0.945, 1.0, crest) * smoothstep(0.60, 0.84, meadow_noise(at * 0.57 + vec2(TIME * 0.014, 0.0)));
	vec3 day_crest = mix(vec3(0.036, 0.042, 0.038), vec3(0.078, 0.056, 0.024), season_gold * 0.85);
	vec3 night_crest = mix(vec3(0.042, 0.068, 0.110), vec3(0.120, 0.095, 0.058), warm_night);
	vec3 crest_tint = mix(mix(day_crest, vec3(0.088, 0.054, 0.024), evening), night_crest, night);
	water += crest_tint * light * smoothstep(0.18, 0.62, depth);
	water += vec3(0.21, 0.19, 0.13) * light * daylight * (0.3 + 0.7 * streak) * water_cover * pebble_detail;
	// Nocturnal moonbeam ripples: crisp cool silver in deep midnight, rich warm amber-gold in warm starlight.
	float moon_wave = sin(at.y * 6.4 - TIME * 1.15 + sin(at.x * 2.8 + TIME * 0.42) * 1.6);
	float moon_band = smoothstep(mix(0.84, 0.76, warm_night), 0.995, moon_wave) * smoothstep(0.48, 0.86, meadow_noise(at * 0.42 - vec2(0.0, TIME * 0.035)));
	vec3 moon_tone = mix(vec3(0.085, 0.150, 0.260), vec3(0.260, 0.200, 0.110), warm_night);
	vec3 moon_shimmer = moon_tone * moon_band * night * smoothstep(0.16, 0.52, depth);
	// Reflected starlight micro-sparkles across deep water in warm starlight night
	float star_sparkle = smoothstep(0.965, 0.998, meadow_noise(at * 3.8 + vec2(sin(TIME * 0.5), cos(TIME * 0.4)))) * (0.5 + 0.5 * sin(TIME * 2.6 + at.x * 7.0));
	moon_shimmer += vec3(0.24, 0.20, 0.12) * star_sparkle * warm_night * night * smoothstep(0.28, 0.75, depth);
	water += moon_shimmer;
	if (travel_ripple_strength > 0.0) {
		float travel_wave = travel_water_wave(at, travel_ripple_at, travel_ripple_at, travel_ripple_time);
		water += vec3(0.12, 0.15, 0.13) * travel_wave * travel_ripple_strength * smoothstep(0.10, 0.35, depth);
	}
	ALBEDO = mix(bank_color, mix(ground, water, water_cover), water_skin);
	float festival = festival_wave(distance(at, festival_origin)) * water_cover * water_skin;
	ALBEDO = mix(ALBEDO, vec3(0.96, 0.78, 0.36), festival * 0.56);
	float lamp_phase = max(night, evening * 0.55);
	float lamp_boost = mix(1.0, 1.48, warm_night * night);
	vec3 lamp_glint = waterfront_shimmer(at, depth, CAMERA_POSITION_WORLD) * lamp_phase * lamp_boost * water_cover * water_skin;
	ALBEDO += lamp_glint * 0.68;
	EMISSION = vec3(0.62, 0.36, 0.09) * festival + lamp_glint * mix(0.85, 1.02, warm_night * night) + moon_shimmer * mix(0.38, 0.72, warm_night) * water_cover * water_skin;
	// Glistening water surface instead of matte rubber, while dry bank stays matte.
	ROUGHNESS = mix(mix(1.0, 0.38, bank_damp), mix(0.85, mix(0.22, 0.16, daylight), smoothstep(0.10, 0.55, depth)), water_skin);
	SPECULAR = mix(0.38 * bank_damp, mix(0.08, 0.48, smoothstep(0.08, 0.45, depth)), water_skin);
}
