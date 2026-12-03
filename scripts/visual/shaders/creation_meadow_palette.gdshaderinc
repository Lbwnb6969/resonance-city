#include "res://scripts/visual/shaders/creation_safe_math.gdshaderinc"
// One painterly meadow base for ground, blades, road fringes and shallow shore blends.
uniform vec4 grass_low : source_color = vec4(0.238, 0.365, 0.236, 1.0);
uniform vec4 grass_mid : source_color = vec4(0.398, 0.520, 0.288, 1.0);
uniform vec4 grass_high : source_color = vec4(0.588, 0.654, 0.340, 1.0);
uniform float season_gold = 0.0;
uniform float alpine_tint = 0.0;

float meadow_hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

float meadow_lattice_hash(ivec2 cell) {
	uvec2 bits = uvec2(cell);
	uint value = (bits.x * 0x8da6b343u) ^ (bits.y * 0xd8163841u);
	value ^= value >> 16u; value *= 0x7feb352du;
	value ^= value >> 15u; value *= 0x846ca68bu; value ^= value >> 16u;
	return float(value & 0x00ffffffu) / 16777216.0;
}

uniform sampler2D grass2_world_tint : source_color, filter_linear_mipmap, repeat_enable;
uniform bool grass2_world_tint_enabled = false;

vec3 meadow_srgb_to_linear(vec3 value) {
	return mix(value / 12.92, pow((value + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), value));
}

vec3 meadow_linear_to_srgb(vec3 value) {
	return mix(value * 12.92, 1.055 * pow(value, vec3(1.0 / 2.4)) - 0.055, step(vec3(0.0031308), value));
}

vec3 meadow_world_tint_linear(vec2 at, vec3 local_linear) {
	if (!grass2_world_tint_enabled) { return local_linear; }
	vec2 uv = at / 128.0 + 0.5;
	vec2 mirrored = mix(fract(uv), 1.0 - fract(uv), mod(floor(uv), 2.0));
	vec3 tint = texture(grass2_world_tint, mirrored).rgb;
	if (OUTPUT_IS_SRGB) {
		tint = meadow_srgb_to_linear(tint);
	}
	vec3 mean_tint = vec3(0.3385393622, 0.3378297793, 0.3377306064);
	vec3 relative = tint / mean_tint;
	float level = max(dot(relative, vec3(0.2126, 0.7152, 0.0722)), 0.001);
	vec3 chroma = clamp(relative / level, vec3(0.88), vec3(1.12));
	float lightness = 1.0 + clamp(log2(level), -1.0, 1.0) * 0.14;
	return local_linear * mix(vec3(1.0), chroma, 0.30) * lightness;
}

float meadow_noise(vec2 p) {
	ivec2 cell = ivec2(floor(p)); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(meadow_lattice_hash(cell), meadow_lattice_hash(cell + ivec2(1, 0)), f.x), mix(meadow_lattice_hash(cell + ivec2(0, 1)), meadow_lattice_hash(cell + ivec2(1)), f.x), f.y);
}

vec3 meadow_color(vec2 at, mat4 projection) {
	vec3 low = grass_low.rgb, high = grass_high.rgb;
	// Domain-warped multi-scale painterly sweeps: broad sunlit glades + organic turf brushstrokes.
	vec2 warp = vec2(meadow_noise(at * 0.028 + vec2(4.1, 9.2)), meadow_noise(at * 0.028 + vec2(17.3, 2.7))) - 0.5;
	vec2 p = at + warp * 8.5;
	float broad = meadow_noise(p * 0.042) * 0.68 + meadow_noise(p * 0.115 + 7.3) * 0.32;
	float tuft = meadow_noise(at * 0.36 + vec2(11.4, 3.8));
	float field = broad * 0.80 + tuft * 0.20;
	float overview = projection[3][3] * smoothstep(28.0, 68.0, 2.0 / abs(projection[1][1]));
	field = 0.5 + (field - 0.5) * mix(1.08, 0.62, overview);
	float blend = smoothstep(0.14, 0.88, field);
	vec3 middle = grass_mid.rgb;
	if (OUTPUT_IS_SRGB) {
		low = meadow_srgb_to_linear(low); middle = meadow_srgb_to_linear(middle); high = meadow_srgb_to_linear(high);
	}
	vec3 grass = mix(mix(low, middle, clamp(blend * 2.0, 0.0, 1.0)), high, clamp(blend * 2.0 - 1.0, 0.0, 1.0));
	// Gentle cool-warm meadow dapple and fine painterly grain without sparkle.
	float dapple = meadow_noise(p * 0.075 + vec2(21.0, 13.0)) - 0.5;
	grass *= mix(vec3(0.95, 0.99, 1.02), vec3(1.05, 1.02, 0.94), clamp(dapple + 0.5, 0.0, 1.0));
	float grain = (meadow_noise(at * 1.45 + 5.1) - 0.5) * 0.65 + (meadow_noise(at * 3.6 + 1.7) - 0.5) * 0.35;
	grass = meadow_world_tint_linear(at, grass * (1.0 + grain * 0.055));
	// Alpine Swiss crisp emerald-cool highland meadow vs layered ochre/amber autumn turf.
	grass = mix(grass, grass * vec3(0.82, 0.96, 0.90), alpine_tint * 0.62);
	float autumn_patch = smoothstep(0.22, 0.82, meadow_noise(p * 0.055 + vec2(3.4, 15.2)));
	vec3 autumn_mul = mix(vec3(1.24, 0.96, 0.62), vec3(1.36, 0.84, 0.50), autumn_patch);
	grass = mix(grass, grass * autumn_mul, season_gold * 0.72);
	return OUTPUT_IS_SRGB ? meadow_linear_to_srgb(grass) : grass;
}

float meadow_relief(vec2 at) {
	return meadow_noise(at * 0.285 + vec2(3.7, 11.2)) * 0.052
		+ meadow_noise(at * 1.35 + vec2(8.1, 2.4)) * 0.011;
}

vec3 meadow_normal(vec2 at) {
	float center = meadow_relief(at);
	float x = meadow_relief(at + vec2(0.10, 0.0));
	float z = meadow_relief(at + vec2(0.0, 0.10));
	return safe_normalize(vec3((center - x) * 10.0, 1.0, (center - z) * 10.0));
}
