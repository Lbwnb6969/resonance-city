extends Node3D
## Living Sky Birds ("檐下飞燕"): graceful flock of white river gulls / barn swallows
## soaring over the river bends & rooftops during Day and Golden Dusk.
## Single lightweight MultiMeshInstance3D with smooth vertex-shader wingbeats; zero State writes.
const SafeInstances = preload("res://scripts/visual/city_creation_safe_instances.gd")

const MAX_BIRDS := 10

var demo: Node3D
var mm_node: MultiMeshInstance3D
var mat: ShaderMaterial
var _birds: Array[Dictionary] = []
var _fade := 1.0
var _world_anchor_key: Array = []
var _world_anchor := Vector2(3.0, 0.0)

static func install(owner: Node3D) -> Node3D:
	var node = load("res://scripts/visual/city_creation_sky_birds.gd").new()
	node.name = "LivingSkyBirds"
	node.demo = owner
	owner.add_child(node)
	owner.set_meta("sky_birds", node)
	return node

func _build_wing_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Slender tapered gull silhouette: nose at +Z, tail at -Z, wings along +/-X
	var nose := Vector3(0.0, 0.0, 0.24)
	var tail := Vector3(0.0, -0.01, -0.22)
	var mid_l := Vector3(-0.22, 0.03, 0.04)
	var tip_l := Vector3(-0.46, 0.01, -0.08)
	var back_l := Vector3(-0.18, 0.01, -0.09)
	var mid_r := Vector3(0.22, 0.03, 0.04)
	var tip_r := Vector3(0.46, 0.01, -0.08)
	var back_r := Vector3(0.18, 0.01, -0.09)
	# Left inner & outer wing
	for tri: Array in [
		[nose, mid_l, back_l],
		[nose, back_l, tail],
		[mid_l, tip_l, back_l],
		[nose, back_r, mid_r],
		[nose, tail, back_r],
		[mid_r, back_r, tip_r],
	]:
		for v: Vector3 in tri:
			st.set_normal(Vector3.UP)
			st.add_vertex(v)
	return st.commit()

func _ready() -> void:
	mm_node = MultiMeshInstance3D.new()
	mm_node.name = "SoaringBirdFlock"
	mm_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = _build_wing_mesh()
	SafeInstances.initialize(mm, MAX_BIRDS)
	mm.custom_aabb = AABB(Vector3(-120, -10, -120), Vector3(240, 80, 240))
	mm_node.multimesh = mm
	var shader := Shader.new()
	shader.code = """shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix;
uniform float flock_alpha = 1.0;
uniform vec3 dusk_tint = vec3(1.0, 0.99, 0.96);
varying vec3 v_col;
void vertex() {
	float phase = INSTANCE_CUSTOM.r * 6.28318;
	float speed = INSTANCE_CUSTOM.g;
	float glide = smoothstep(-0.2, 0.45, sin(TIME * 0.55 + phase));
	float flap = sin(TIME * speed + phase) * mix(0.12, 0.46, glide);
	float span = abs(VERTEX.x);
	VERTEX.y += flap * span * 1.15 - 0.05 * span * span;
	v_col = COLOR.rgb;
}
void fragment() {
	ALBEDO = v_col * dusk_tint;
	ALPHA = clamp(flock_alpha, 0.0, 1.0);
}
"""
	mat = ShaderMaterial.new()
	mat.shader = shader
	mm_node.material_override = mat
	add_child(mm_node)
	var palette := [Color("f9f6ee"), Color("f3ece0"), Color("ebeef0"), Color("fdfaf3")]
	for i in range(MAX_BIRDS):
		var home_angle := float(i) * (TAU / float(MAX_BIRDS)) + 0.35
		var home_dist := 6.0 + float(i % 3) * 7.5
		_birds.append({
			"home_offset": Vector2(cos(home_angle) * home_dist, sin(home_angle) * home_dist),
			"radius_x": 10.5 + float(i % 4) * 4.2,
			"radius_z": 13.5 + float((i + 1) % 4) * 4.6,
			"height": 10.2 + float(i % 5) * 1.45,
			"speed": 0.22 + float(i % 4) * 0.042,
			"phase": float(i) * 0.68,
			"flap": 5.2 + float(i % 3) * 0.85,
			"scale": 0.78 + float(i % 3) * 0.14,
			"color": palette[i % palette.size()],
		})

func _resolve_world_anchor() -> Vector2:
	var city: RefCounted = demo.state
	var key := [city.get_instance_id(), city.houses.size()]
	if key == _world_anchor_key:
		return _world_anchor
	_world_anchor_key = key
	if city.houses.is_empty():
		_world_anchor = Vector2(3.0, 0.0)
	else:
		var sum := Vector2.ZERO
		for h: Dictionary in city.houses:
			sum += Vector2(float(h.origin[0]), float(h.origin[1]))
		var centroid := sum / float(city.houses.size())
		# Blend city centroid with the valley river bend in fixed world coordinates.
		_world_anchor = centroid.lerp(Vector2(3.0, 0.0), 0.30)
	return _world_anchor

func _process(delta: float) -> void:
	if demo == null or demo.state == null or mm_node == null:
		return
	var target_fade := 0.0 if demo.light_phase == 2 else (0.92 if demo.light_phase == 1 else 0.96)
	_fade = lerpf(_fade, target_fade, clampf(delta * 1.8, 0.0, 1.0))
	mm_node.visible = _fade > 0.02
	if not mm_node.visible:
		return
	var tint := Vector3(1.0, 0.86, 0.68) if demo.light_phase == 1 else Vector3(1.0, 0.99, 0.96)
	mat.set_shader_parameter("flock_alpha", _fade)
	mat.set_shader_parameter("dusk_tint", tint)
	var t := float(Time.get_ticks_msec()) * 0.001
	var world_center := _resolve_world_anchor()
	var mm := mm_node.multimesh
	for i in range(_birds.size()):
		var b: Dictionary = _birds[i]
		var a := t * float(b.speed) + float(b.phase)
		var rx: float = float(b.radius_x)
		var rz: float = float(b.radius_z)
		var home: Vector2 = world_center + Vector2(b.home_offset)
		var x := home.x + cos(a) * rx
		var z := home.y + sin(a * 0.85 + float(b.phase) * 0.3) * rz
		var dx := -sin(a) * rx * float(b.speed)
		var dz := cos(a * 0.85 + float(b.phase) * 0.3) * rz * float(b.speed) * 0.85
		var y := float(b.height) + sin(t * 0.7 + float(b.phase)) * 0.95
		var dy := cos(t * 0.7 + float(b.phase)) * 0.95 * 0.7
		var yaw := atan2(dx, dz)
		var horiz_speed := maxf(sqrt(dx * dx + dz * dz), 0.1)
		var pitch := clampf(-atan2(dy, horiz_speed) * 0.45, -0.22, 0.22)
		var bank := clampf(-cos(a) * 0.24, -0.32, 0.32)
		var basis := (Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch) * Basis(Vector3.FORWARD, bank)).scaled(Vector3.ONE * float(b.scale))
		SafeInstances.safe_set_instance(mm, i, Transform3D(basis, Vector3(x, y, z)))
		mm.set_instance_color(i, b.color)
		mm.set_instance_custom_data(i, Color(float(b.phase), float(b.flap), 0.0, 1.0))
	SafeInstances.show_prefix(mm, _birds.size())
