uniform sampler2D junction_paving_segments : filter_nearest, repeat_disable;
uniform ivec4 junction_paving_grid = ivec4(0);
uniform vec2 junction_paving_scale = vec2(2.0, 0.42);

vec4 junction_paving_texel(int index, int stride) {
	return texelFetch(junction_paving_segments, ivec2(index % stride, index / stride), 0);
}

float junction_paving_keep(vec2 at) {
	if (junction_paving_grid.z == 0) { return 1.0; }
	ivec2 cell = ivec2(floor(at / junction_paving_scale.x)) - junction_paving_grid.xy;
	if (any(lessThan(cell, ivec2(0))) || any(greaterThanEqual(cell, junction_paving_grid.zw))) { return 1.0; }
	int stride = textureSize(junction_paving_segments, 0).x;
	vec2 header = junction_paving_texel(cell.y * junction_paving_grid.z + cell.x, stride).xy;
	float width = junction_paving_scale.y;
	float nearest = width * width;
	for (int i = 0; i < int(header.y); i++) {
		vec4 segment = junction_paving_texel(int(header.x) + i, stride);
		vec2 delta = segment.zw - segment.xy;
		vec2 offset = at - segment.xy;
		float t = clamp(dot(offset, delta) / max(dot(delta, delta), 0.000000000001), 0.0, 1.0);
		vec2 away = offset - delta * t;
		nearest = min(nearest, dot(away, away));
	}
	return smoothstep(0.0, width, sqrt(nearest));
}
