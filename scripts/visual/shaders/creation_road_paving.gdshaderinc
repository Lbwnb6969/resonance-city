#include "res://scripts/visual/shaders/creation_surface_relief.gdshaderinc"
// World-metric continuous paving with warm weathered stone/brick/fan-stone variation.
vec4 paving_sample(vec2 at, float pattern, vec3 fallback) {
	int kind = int(round(pattern * 4.0));
	if (kind == 0) { return vec4(fallback, 0.0); }
	float footprint = max(length(dFdx(at)), length(dFdy(at)));
	float detail = 1.0 - smoothstep(0.025, 0.11, footprint);
	if (kind == 4) {
		float fine = path_noise(at * 58.0);
		vec3 gravel = mix(vec3(0.57, 0.54, 0.45), vec3(0.76, 0.72, 0.60), path_noise(at * 7.5));
		return vec4(gravel * (1.0 + (fine - 0.5) * 0.22 * detail), fine * 0.0018 * detail);
	}
	vec2 scale = kind == 2 ? vec2(0.34, 0.16) : vec2(0.26, 0.21);
	float row = floor(at.y / scale.y);
	vec2 grid = vec2(at.x / scale.x + mod(row, 2.0) * 0.5, at.y / scale.y);
	vec2 cell = fract(grid); vec2 edge = min(cell, 1.0 - cell) * scale;
	float joint = min(edge.x, edge.y);
	vec2 id = floor(grid);
	if (kind == 1) {
		vec2 p = at / vec2(0.26, 0.23), base = floor(p), f = fract(p);
		float first = 100.0, second = 100.0;
		for (int y = -1; y <= 1; y++) {
			for (int x = -1; x <= 1; x++) {
				vec2 offset = vec2(float(x), float(y));
				vec2 seed = base + offset;
				vec2 center = 0.2 + 0.6 * vec2(path_hash(seed + 17.0), path_hash(seed + 41.0));
				float distance = length(offset + center - f);
				if (distance < first) { second = first; first = distance; id = seed; }
				else { second = min(second, distance); }
			}
		}
		joint = min((second - first) * 0.10, (0.66 - first) * 0.15);
	} else if (kind == 3) {
		float band = floor(at.y / 0.72);
		vec2 fan = vec2((fract(at.x / 1.2 + mod(band, 2.0) * 0.5) - 0.5) * 1.2, mod(at.y, 0.72) + 0.24);
		float radial = length(fan) / 0.15;
		float angle = atan(fan.x, fan.y);
		float segment = angle * (4.0 + floor(radial)) * 1.9;
		joint = min(min(fract(radial), 1.0 - fract(radial)) * 0.15, min(fract(segment), 1.0 - fract(segment)) * 0.18);
		id = vec2(floor(radial) + band * 11.0, floor(segment));
	}
	float aa = max(fwidth(joint), 0.0008);
	float face = smoothstep(0.003 - aa, 0.011 + aa, joint);
	float seed = path_hash(id);
	float warm = path_noise(at * 0.48 + vec2(4.2, 9.7));
	vec3 low = kind == 2 ? vec3(0.55, 0.28, 0.18) : kind == 3 ? vec3(0.45, 0.50, 0.48) : vec3(0.50, 0.48, 0.41);
	vec3 high = kind == 2 ? vec3(0.78, 0.49, 0.32) : kind == 3 ? vec3(0.72, 0.74, 0.66) : vec3(0.75, 0.71, 0.59);
	vec3 stone = mix(low, high, seed) * mix(vec3(0.95, 0.97, 0.98), vec3(1.05, 1.02, 0.95), warm);
	// Soft mossy-warm mortar joints
	vec3 mortar = kind == 2 ? vec3(0.40, 0.36, 0.28) : vec3(0.32, 0.36, 0.30);
	return vec4(mix(mix(low, high, 0.5) * 0.94, mix(mortar, stone, face), detail), face * 0.0045 * detail);
}
