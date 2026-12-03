uniform vec4 road_low : source_color = vec4(0.49, 0.41, 0.31, 1.0);
uniform vec4 road_high : source_color = vec4(0.76, 0.68, 0.53, 1.0);
float path_hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float path_noise(vec2 p) {
	vec2 f = fract(p); vec2 at = floor(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(path_hash(at), path_hash(at + vec2(1.0, 0.0)), f.x), mix(path_hash(at + vec2(0.0, 1.0)), path_hash(at + vec2(1.0)), f.x), f.y);
}
vec3 path_color(vec2 at) {
	float worn = path_noise(at * 0.38 + vec2(2.7, 8.1));
	float grain = 0.55 * path_noise(at * 1.45) + 0.45 * path_noise(at * 5.2);
	vec3 earth = mix(road_low.rgb, road_high.rgb, clamp(0.16 + 0.64 * grain + (worn - 0.5) * 0.24, 0.0, 1.0));
	vec2 lattice = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * at * 8.0;
	vec2 cell = floor(lattice);
	float seed = path_hash(cell);
	vec2 offset = (vec2(seed, path_hash(cell + 19.7)) - 0.5) * 0.42;
	vec2 local = (fract(lattice) - 0.5 - offset) * vec2(0.80, 1.24);
	float size = mix(0.085, 0.18, seed);
	float footprint = max(length(dFdx(lattice)), length(dFdy(lattice)));
	float aa = clamp(footprint * 0.5, 0.018, 0.18);
	float chip = (1.0 - smoothstep(size - aa, size + aa, length(local))) * (1.0 - smoothstep(0.10, 0.45, footprint));
	return earth * (1.0 + chip * mix(-0.18, 0.22, seed));
}
