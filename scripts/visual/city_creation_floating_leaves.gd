extends Node3D
## Drifting seasonal petals, willow leaves, autumn maple leaves, and starlight water glints
## floating smoothly downstream along the real river channel. Read-only visual layer.
const Terrain = preload("res://scripts/world/city_creation_terrain.gd")
const SafeInstances = preload("res://scripts/visual/city_creation_safe_instances.gd")

const LEAF_COUNT := 64
const Z_MIN := -36.0
const Z_MAX := 36.0

var demo: Node3D
var _mm_node: MultiMeshInstance3D
var _mm: MultiMesh
var _mat: ShaderMaterial
var _items: Array[Dictionary] = []
var _time := 0.0
var _appearance: Array[Color] = []
var _last_climate := ""
var _last_phase := -1
var _last_preset := ""

static func install(owner: Node3D) -> Node:
	var node = load("res://scripts/visual/city_creation_floating_leaves.gd").new()
	node.name = "RiverFloatingLeaves"
	node.demo = owner
	owner.add_child(node)
	owner.set_meta("river_floating_leaves", node)
	return node

func _ready() -> void:
	_build_multimesh()
	_seed_items()

func _build_multimesh() -> void:
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform bool light_motes = false;
varying vec4 v_col;
void vertex() {
	v_col = COLOR;
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float spine = p.x - (0.20 * p.y * p.y + 0.10 * p.y - 0.08);
	float half_w = (1.0 - p.y * p.y) * (0.63 + 0.20 * p.y);
	float d = half_w - abs(spine);
	float aa = clamp(fwidth(d), 0.05, 0.32);
	float edge = smoothstep(-aa, aa, d) * (1.0 - smoothstep(0.88, 1.0, abs(p.y)));
	float fold = smoothstep(-0.40, 0.34, spine);
	float midrib = 1.0 - smoothstep(0.02, 0.10, abs(spine));
	vec3 color = v_col.rgb * (0.73 + 0.20 * fold + 0.07 * midrib);
	if (light_motes) {
		float radius = length(p * vec2(1.0, 1.40));
		edge = (1.0 - smoothstep(0.10, 0.95, radius)) * exp(-2.4 * radius * radius);
		color = v_col.rgb;
	}
	ALBEDO = color;
	ALPHA = edge * v_col.a;
}
"""
	_mat = ShaderMaterial.new()
	_mat.shader = shader
	var plane := PlaneMesh.new()
	plane.size = Vector2(0.15, 0.21)
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.mesh = plane
	SafeInstances.initialize(_mm, LEAF_COUNT)
	_mm_node = MultiMeshInstance3D.new()
	_mm_node.name = "RiverFloatingLeavesMesh"
	_mm_node.multimesh = _mm
	_mm_node.material_override = _mat
	_mm_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mm_node.extra_cull_margin = 48.0
	add_child(_mm_node)

func _seed_items() -> void:
	_items.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261121
	for i in range(LEAF_COUNT):
		_items.append({
			"z": rng.randf_range(Z_MIN, Z_MAX),
			"lat": rng.randf_range(-0.36, 0.36),
			"speed": rng.randf_range(0.55, 1.05),
			"spin": rng.randf_range(-0.9, 0.9),
			"phase": rng.randf_range(0.0, TAU),
			"size": rng.randf_range(0.75, 1.32),
			"tint_idx": i % 4,
		})

func _palette_for(climate: String, phase: int, preset: String) -> Array[Color]:
	var dim := 1.0 if phase == 0 else (0.88 if phase == 1 else 0.72)
	if preset == "deep_midnight":
		dim = 0.22
	elif preset == "warm_starlight":
		dim = 0.34
	match climate:
		"autumn_gold":
			return [
				Color(0.92 * dim, 0.56 * dim, 0.18 * dim, 0.90),
				Color(0.84 * dim, 0.34 * dim, 0.18 * dim, 0.88),
				Color(0.95 * dim, 0.72 * dim, 0.24 * dim, 0.88),
				Color(0.76 * dim, 0.42 * dim, 0.16 * dim, 0.86),
			]
		"sun_shower":
			return [
				Color(0.56 * dim, 0.78 * dim, 0.46 * dim, 0.82),
				Color(0.74 * dim, 0.88 * dim, 0.62 * dim, 0.78),
				Color(0.84 * dim, 0.93 * dim, 0.88 * dim, 0.68),
				Color(0.48 * dim, 0.72 * dim, 0.44 * dim, 0.80),
			]
		"starlight_fireflies":
			var glow := 0.95 if phase >= 1 else 0.72
			return [
				Color(1.0 * glow, 0.92 * glow, 0.62 * glow, 0.78),
				Color(0.96 * glow, 0.86 * glow, 0.52 * glow, 0.72),
				Color(0.98 * glow, 0.78 * glow, 0.42 * glow, 0.62),
				Color(1.0 * glow, 0.84 * glow, 0.46 * glow, 0.74),
			]
		_:
			return [
				Color(0.98 * dim, 0.82 * dim, 0.86 * dim, 0.86),
				Color(0.99 * dim, 0.93 * dim, 0.90 * dim, 0.84),
				Color(0.94 * dim, 0.72 * dim, 0.78 * dim, 0.84),
				Color(0.98 * dim, 0.88 * dim, 0.76 * dim, 0.80),
			]

func _process(delta: float) -> void:
	if demo == null or demo.state == null or _mm == null:
		return
	var city: RefCounted = demo.state
	var climate := str(city.microclimate)
	var phase: int = int(demo.light_phase)
	var preset := str(demo.get_meta("atmosphere_preset", ""))
	_time += delta
	var motes := climate == "starlight_fireflies"
	var scale_mult := 1.08 if climate == "autumn_gold" else (0.45 if motes else 0.92)
	var y_surface: float = Terrain.WATER_LEVEL + 0.018
	var span := Z_MAX - Z_MIN
	var recolor := climate != _last_climate or phase != _last_phase or preset != _last_preset
	if recolor:
		_last_climate = climate
		_last_phase = phase
		_last_preset = preset
		_appearance = _palette_for(climate, phase, preset)
		_mat.set_shader_parameter("light_motes", motes)
	for i in range(_items.size()):
		var it: Dictionary = _items[i]
		var z := float(it.z) + delta * float(it.speed)
		if z > Z_MAX:
			z -= span
		it.z = z
		var rx: float = float(city.river_x(z))
		var meander := sin(_time * 0.7 + float(it.phase)) * 0.22
		var x := rx + float(it.lat) * 3.8 + meander
		var edge_fade := clampf(minf((z - Z_MIN) / 4.5, (Z_MAX - z) / 4.5), 0.0, 1.0)
		var sc := float(it.size) * scale_mult * edge_fade
		var yaw := float(it.phase) + _time * float(it.spin)
		var xf := Transform3D(Basis.from_euler(Vector3(0.0, yaw, 0.0)).scaled(Vector3(sc, 1.0, sc)), Vector3(x, y_surface, z))
		SafeInstances.safe_set_instance(_mm, i, xf)
		if recolor or motes:
			var c: Color = _appearance[int(it.tint_idx)]
			if motes:
				c.a *= 0.55 + 0.45 * sin(_time * 1.9 + float(it.phase))
			_mm.set_instance_color(i, c)
	SafeInstances.show_prefix(_mm, _items.size())
