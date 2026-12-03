extends Node3D
## Single-MultiMesh soft hearth chimney smoke wisps for cozy dusk & starry-night rooftops.
## Pure visual atmosphere; never mutates State or geometry.
const SafeInstances = preload("res://scripts/visual/city_creation_safe_instances.gd")

const MAX_CHIMNEYS := 16
const PUFFS_PER_CHIMNEY := 3
const MAX_INSTANCES := MAX_CHIMNEYS * PUFFS_PER_CHIMNEY

var demo: Node3D
var mm_node: MultiMeshInstance3D
var mat: ShaderMaterial
var _origins: Array[Vector3] = []
var _stamp: Array = []
var _time := 0.0

static func install(owner: Node3D) -> Node3D:
	var node = load("res://scripts/visual/city_creation_hearth_smoke.gd").new()
	node.name = "ValleyHearthSmoke"
	node.demo = owner
	owner.add_child(node)
	owner.set_meta("hearth_smoke", node)
	return node

func _ready() -> void:
	mm_node = MultiMeshInstance3D.new()
	mm_node.name = "HearthSmokePuffs"
	mm_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mesh := QuadMesh.new()
	mesh.size = Vector2(0.55, 0.55)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	SafeInstances.initialize(mm, MAX_INSTANCES)
	mm.custom_aabb = AABB(Vector3(-64, -4, -64), Vector3(128, 36, 128))
	mm_node.multimesh = mm
	var shader := Shader.new()
	shader.code = """shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;
uniform float opacity_scale = 0.0;
uniform vec3 smoke_tint = vec3(0.95, 0.91, 0.84);
varying float v_life;
void vertex() {
	v_life = INSTANCE_CUSTOM.r;
	// Billboard toward camera
	mat4 mv = VIEW_MATRIX * MODEL_MATRIX;
	mv[0] = vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0);
	mv[1] = vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0);
	mv[2] = vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0);
	MODELVIEW_MATRIX = mv;
}
void fragment() {
	vec2 d = UV - vec2(0.5);
	float radial = 1.0 - smoothstep(0.12, 0.48, length(d));
	float fade = sin(clamp(v_life, 0.0, 1.0) * 3.14159265);
	ALBEDO = smoke_tint;
	ALPHA = radial * radial * fade * opacity_scale;
}
"""
	mat = ShaderMaterial.new()
	mat.shader = shader
	mm_node.material_override = mat
	add_child(mm_node)

func _refresh_origins() -> void:
	_origins.clear()
	var city: RefCounted = demo.state
	if city == null:
		return
	for house: Dictionary in city.houses:
		if _origins.size() >= MAX_CHIMNEYS:
			break
		var role := str(house.get("role", "residential"))
		if role == "bakery":
			continue # bakeries already have dedicated oven smoke
		var has_chimney := not str(house.get("chimney", "")).is_empty()
		var era := str(house.get("era", "pastoral"))
		if not has_chimney and era not in ["pastoral", "renaissance"]:
			continue
		var top_level := 0
		var top_cell: Dictionary = house.cells[0]
		for cell: Dictionary in house.cells:
			if str(cell.kind) == "room" and int(cell.level) >= top_level:
				top_level = int(cell.level)
				top_cell = cell
		var at: Vector2 = preload("res://scripts/world/city_creation_house_frame.gd").center(house, top_cell)
		var base_y := float(house.get("base_y", 0.0))
		_origins.append(Vector3(at.x + 0.32, base_y + float(top_level + 1) * 1.7 + 0.92, at.y - 0.25))

func _process(delta: float) -> void:
	if demo == null or demo.state == null or mm_node == null:
		return
	var city: RefCounted = demo.state
	var key := [city.get_instance_id(), city._wish_epoch, city.houses.size()]
	if key != _stamp and not demo.edit_pending() and not demo._edit_ui_pending:
		_stamp = key
		_refresh_origins()
	# Cozy hearth smoke glows gently at golden dusk (phase 1) and starry night (phase 2); whisper-light by day.
	var target_op := 0.28 if demo.light_phase == 1 else (0.24 if demo.light_phase == 2 else 0.08)
	var tint := Vector3(0.98, 0.89, 0.78) if demo.light_phase == 1 else (Vector3(0.84, 0.88, 0.96) if demo.light_phase == 2 else Vector3(0.96, 0.95, 0.92))
	mat.set_shader_parameter("opacity_scale", target_op)
	mat.set_shader_parameter("smoke_tint", tint)
	var count := _origins.size() * PUFFS_PER_CHIMNEY
	mm_node.visible = count > 0
	if count == 0:
		return
	_time += delta
	var mm := mm_node.multimesh
	var idx := 0
	for c in range(_origins.size()):
		var origin := _origins[c]
		for p in range(PUFFS_PER_CHIMNEY):
			var phase := fposmod(_time * 0.22 + float(c) * 0.37 + float(p) / float(PUFFS_PER_CHIMNEY), 1.0)
			var drift := Vector3(sin(_time * 0.6 + float(c) + phase * 3.2) * 0.24 + phase * 0.52, phase * 2.15, cos(_time * 0.5 + float(c)) * 0.16)
			var sc := 0.55 + phase * 1.35
			var xform := Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * sc), origin + drift)
			SafeInstances.safe_set_instance(mm, idx, xform)
			mm.set_instance_custom_data(idx, Color(phase, 0.0, 0.0, 1.0))
			idx += 1
	SafeInstances.show_prefix(mm, count)
