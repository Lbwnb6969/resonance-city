extends Node3D
## Living Space Micro-Atmosphere ("院落落花与池畔微光"):
## Gently spawns drifting blossom petals inside real player-formed courtyards & around
## player-dug garden ponds, rewarding spatial emergence with quiet poetic visual life.
## Single MultiMeshInstance3D; pure read-only visual presentation; zero State writes.

const SafeInstances = preload("res://scripts/visual/city_creation_safe_instances.gd")

const MAX_PETALS := 96

const PETAL_SHADER_CODE := """
shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled;

uniform float night_soft = 0.0;

varying vec4 v_custom;
varying vec4 v_color;

void vertex() {
	v_custom = INSTANCE_CUSTOM;
	v_color = COLOR;
	float phase = v_custom.r * 6.28318;
	float speed = 0.45 + v_custom.g * 0.45;
	float orbit_r = 0.35 + v_custom.b * 0.85;
	float fall_u = fract(TIME * (0.09 + v_custom.g * 0.07) + v_custom.r);
	vec3 drift = vec3(
		cos(TIME * speed + phase) * orbit_r,
		(1.0 - fall_u) * 2.15 + sin(TIME * 1.4 + phase) * 0.14,
		sin(TIME * speed * 0.85 + phase) * orbit_r
	);
	vec3 world_pos = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz + drift;
	float flutter = TIME * (1.8 + v_custom.g * 2.2) + phase;
	float c = cos(flutter);
	float s = sin(flutter);
	vec3 local_v = vec3(VERTEX.x * c - VERTEX.y * s, VERTEX.x * s + VERTEX.y * c, VERTEX.z);
	float sc = length(MODEL_MATRIX[0].xyz) * smoothstep(0.0, 0.14, fall_u) * smoothstep(1.0, 0.80, fall_u);
	vec3 cam_r = INV_VIEW_MATRIX[0].xyz;
	vec3 cam_u = INV_VIEW_MATRIX[1].xyz;
	vec3 cam_f = INV_VIEW_MATRIX[2].xyz;
	vec3 final_w = world_pos + (cam_r * local_v.x + cam_u * local_v.y + cam_f * local_v.z) * sc;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(final_w, 1.0);
}

void fragment() {
	vec2 d = UV * 2.0 - 1.0;
	float oval = dot(d * vec2(1.0, 1.45), d * vec2(1.0, 1.45));
	if (oval > 1.0) discard;
	float soft = smoothstep(1.0, 0.25, oval);
	vec3 col = mix(v_color.rgb, v_color.rgb * 0.72 + vec3(0.24, 0.20, 0.08), night_soft);
	ALBEDO = col;
	ALPHA = clamp(soft * mix(0.84, 0.56, night_soft), 0.0, 0.90);
}
"""

var demo: Node3D
var _mm_inst: MultiMeshInstance3D
var _mat: ShaderMaterial
var _stamp: Array = []
var _night_val := 0.0

static func install(owner: Node3D) -> Node3D:
	var node = load("res://scripts/visual/city_creation_courtyard_petals.gd").new()
	node.name = "CourtyardBlossomPetals"
	node.demo = owner
	owner.add_child(node)
	owner.set_meta("courtyard_petals", node)
	return node

func _ready() -> void:
	_mm_inst = MultiMeshInstance3D.new()
	_mm_inst.name = "BlossomPetalField"
	_mm_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var quad := QuadMesh.new()
	quad.size = Vector2(0.095, 0.068)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = quad
	SafeInstances.initialize(mm, MAX_PETALS)
	_mm_inst.multimesh = mm
	var shader := Shader.new()
	shader.code = PETAL_SHADER_CODE
	_mat = ShaderMaterial.new()
	_mat.shader = shader
	_mm_inst.material_override = _mat
	_mm_inst.visible = false
	add_child(_mm_inst)

func _collect_anchors(city: RefCounted) -> Array[Vector3]:
	var anchors: Array[Vector3] = []
	for sp: Dictionary in city.functional_zones().get("spaces", []):
		var kind := str(sp.get("kind", ""))
		if kind in ["courtyard", "civic"] and sp.has("center"):
			var c: Variant = sp.center
			var p2: Vector2 = c if c is Vector2 else Vector2(float(c[0]), float(c[1]))
			anchors.append(Vector3(p2.x, float(city.ground_height(p2)) + 0.12, p2.y))
	for w: Dictionary in city.waters:
		var pts: Array = w.get("points", [])
		if pts.is_empty():
			continue
		var p: Variant = pts[0]
		var p2: Vector2 = p if p is Vector2 else Vector2(float(p[0]), float(p[1]))
		anchors.append(Vector3(p2.x, float(city.ground_height(p2)) + 0.18, p2.y))
	for lm: Dictionary in city.placed_landmarks:
		if str(lm.get("blueprint", "")) == "courtyard":
			var lp: Array = lm.get("position", [0.0, 0.0])
			var p2 := Vector2(float(lp[0]), float(lp[1]))
			anchors.append(Vector3(p2.x, float(lm.get("base_y", 0.0)) + 0.35, p2.y))
	return anchors

func _rebuild(city: RefCounted) -> void:
	var anchors := _collect_anchors(city)
	var mm := _mm_inst.multimesh
	if anchors.is_empty():
		SafeInstances.show_prefix(mm, 0)
		_mm_inst.visible = false
		return
	var palette := [Color("f4c4be"), Color("faebd0"), Color("f6d4a2"), Color("e8d2ea")]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([city.get_instance_id(), anchors.size(), 5109])
	var per_anchor := mini(12, maxi(4, int(MAX_PETALS / maxi(1, anchors.size()))))
	var slot := 0
	var lo := Vector3(INF, INF, INF)
	var hi := Vector3(-INF, -INF, -INF)
	for anchor: Vector3 in anchors:
		for _j in range(per_anchor):
			if slot >= MAX_PETALS:
				break
			var off := Vector3(rng.randf_range(-1.6, 1.6), rng.randf_range(0.0, 0.35), rng.randf_range(-1.6, 1.6))
			var pos := anchor + off
			lo = lo.min(pos - Vector3(2.0, 1.0, 2.0))
			hi = hi.max(pos + Vector3(2.0, 3.2, 2.0))
			var sc := rng.randf_range(0.75, 1.25)
			SafeInstances.safe_set_instance(mm, slot, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * sc), pos))
			mm.set_instance_color(slot, palette[slot % palette.size()])
			mm.set_instance_custom_data(slot, Color(rng.randf(), rng.randf(), rng.randf(), 1.0))
			slot += 1
	SafeInstances.show_prefix(mm, slot)
	mm.custom_aabb = AABB(lo, hi - lo)
	_mm_inst.visible = slot > 0

func _process(delta: float) -> void:
	if demo == null or demo.state == null:
		return
	if demo.edit_pending() or demo._edit_ui_pending or (demo.gallery != null and demo.gallery.busy):
		return
	var city: RefCounted = demo.state
	var key := [city.get_instance_id(), city._wish_epoch, city.houses.size()]
	if key != _stamp:
		_stamp = key
		_rebuild(city)
	var target_night := 1.0 if int(demo.light_phase) == 2 else (0.35 if int(demo.light_phase) == 1 else 0.0)
	_night_val = lerpf(_night_val, target_night, clampf(delta * 2.5, 0.0, 1.0))
	_mat.set_shader_parameter("night_soft", _night_val)
