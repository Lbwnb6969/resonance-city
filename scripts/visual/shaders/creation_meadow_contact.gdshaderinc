// Shared visual contact data. It never replaces authored clearance/collision.
#include "res://scripts/visual/shaders/creation_tiled_field.gdshaderinc"
#include "res://scripts/visual/shaders/creation_paint_color.gdshaderinc"
uniform sampler2DArray ground_contact_field : filter_linear, repeat_disable;
uniform bool ground_contact_enabled = false;
uniform vec4 ground_contact_world_rect = vec4(-48.0, -48.0, 96.0, 96.0);
uniform float ground_contact_range = 1.2;

vec3 meadow_contact_color(vec2 at, vec3 grass) {
	if (!ground_contact_enabled) { return grass; }
	vec2 uv = (at - ground_contact_world_rect.xy) / ground_contact_world_rect.zw;
	vec3 field = tiled_field_sample(ground_contact_field, uv).rgb * ground_contact_range;
	float wall = 1.0 - smoothstep(0.02, 0.78, field.r);
	float wall_tight = 1.0 - smoothstep(0.0, 0.24, field.r);
	float road = 1.0 - smoothstep(0.04, 0.84, field.g);
	float root = 1.0 - smoothstep(0.05, 0.85, field.b);
	// Warm walked-in earth along paths; cool mossy shadow collar at building foundations & tree roots.
	vec3 earth = mix(grass, creation_paint_color(vec3(0.29, 0.24, 0.16)), 0.46);
	vec3 moss = mix(grass, creation_paint_color(vec3(0.078, 0.145, 0.078)), 0.50);
	vec3 result = mix(grass, earth, road * 0.62);
	result = mix(result, moss, wall * 0.52);
	result *= 1.0 - wall_tight * 0.12;
	return mix(result, grass * vec3(0.75, 0.84, 0.73), root * 0.46);
}
