extends Node3D
## Dusk & Night Warm Ground Lantern Pools ("暮夜暖晕"):
## Casts soft amber candlelight radial wash decals on streets, doorsteps, and bridge ends
## beneath actual houses & cross-river bridges at dusk/night. Pure read-only visual atmosphere.
const SafeInstances = preload("res://scripts/visual/city_creation_safe_instances.gd")

const MAX_HALOS := 96

var demo: Node3D
var _mm: MultiMesh
var _mat: ShaderMaterial
var _spots: Array[Dictionary] = []
var _stamp: Array = []
var _intensity := 0.0

static func install(owner: Node3D) -> Node:
	var node = load("res://scripts/visual/city_creation_lantern_halos.gd").new()
	node.name = "NightLanternHalos"
	node.demo = owner
	owner.add_child(node)
	owner.set_meta("lantern_halos", node)
	return node

func _ready() -> void:
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add;
uniform float strength : hint_range(0.0, 1.5) = 0.0;
varying vec4 v_col;
void vertex() {
	v_col = COLOR;
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float falloff = pow(clamp(1.0 - r, 0.0, 1.0), 2.35);
	float pulse = 0.94 + 0.06 * sin(TIME * 2.6 + v_col.a * 12.0);
	float a = falloff * strength * pulse;
	if (a < 0.004) discard;
	ALBEDO = v_col.rgb * a;
	ALPHA = clamp(a, 0.0, 0.85);
}
"""
	_mat = ShaderMaterial.new()
	_mat.shader = shader
	_mat.render_priority = 1
	var plane := PlaneMesh.new()
	plane.size = Vector2(5.2, 5.2)
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.mesh = plane
	SafeInstances.initialize(_mm, MAX_HALOS)
	var mi := MultiMeshInstance3D.new()
	mi.name = "LanternHaloMesh"
	mi.multimesh = _mm
	mi.material_override = _mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 64.0
	add_child(mi)

func _rebuild(city: RefCounted) -> void:
	_spots.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([city.get_instance_id(), city.houses.size(), city.roads.size(), 5109])
	# Warm glow pools around houses (front-porch & garden side)
	for h: Dictionary in city.houses:
		if _spots.size() >= MAX_HALOS - 12:
			break
		var o: Array = h.origin
		var yaw: float = float(h.get("rotation", 0.0))
		var fwd := Vector2(sin(yaw), cos(yaw))
		var p2 := Vector2(float(o[0]), float(o[1])) + fwd * 1.45
		var gy: float = maxf(float(h.get("base_y", 0.0)), float(city.ground_height(p2)))
		var warm := Color(1.0, 0.72, 0.34, rng.randf()) if str(h.get("era", "pastoral")) != "modern_eco" else Color(1.0, 0.80, 0.48, rng.randf())
		_spots.append({"pos": Vector3(p2.x, gy + 0.045, p2.y), "scale": rng.randf_range(0.88, 1.18), "col": warm})
	# Warm pools at bridge ends & landmarks
	for r: Dictionary in city.roads:
		if not bool(r.get("bridge", false)) or r.points.size() < 2:
			continue
		for ep: Variant in [r.points[0], r.points[r.points.size() - 1]]:
			if _spots.size() >= MAX_HALOS:
				break
			var p2 := Vector2(float(ep[0]), float(ep[1]))
			var gy: float = maxf(0.0, float(city.ground_height(p2)))
			_spots.append({"pos": Vector3(p2.x, gy + 0.05, p2.y), "scale": 1.12, "col": Color(1.0, 0.76, 0.38, rng.randf())})
	for lm: Dictionary in city.placed_landmarks:
		if _spots.size() >= MAX_HALOS:
			break
		var lp: Array = lm.get("position", [0.0, 0.0])
		var p2 := Vector2(float(lp[0]), float(lp[1]))
		var gy: float = maxf(float(lm.get("base_y", 0.0)), float(city.ground_height(p2)))
		_spots.append({"pos": Vector3(p2.x, gy + 0.06, p2.y), "scale": 1.55, "col": Color(1.0, 0.82, 0.44, rng.randf())})
	for i in range(_spots.size()):
		var s: Dictionary = _spots[i]
		SafeInstances.safe_set_instance(_mm, i, Transform3D(Basis.IDENTITY.scaled(Vector3(float(s.scale), 1.0, float(s.scale))), s.pos))
		_mm.set_instance_color(i, s.col)
	SafeInstances.show_prefix(_mm, _spots.size())

func _process(delta: float) -> void:
	if demo == null or demo.state == null or _mm == null:
		return
	if demo.edit_pending() or demo._edit_ui_pending or (demo.gallery != null and demo.gallery.busy):
		return
	var city: RefCounted = demo.state
	var key := [city.get_instance_id(), city._wish_epoch, city.houses.size(), city.roads.size(), city.placed_landmarks.size()]
	if key != _stamp:
		_stamp = key
		_rebuild(city)
	var phase: int = int(demo.light_phase)
	var target := 0.0 if phase == 0 else (0.14 if phase == 1 else 0.34)
	_intensity = lerpf(_intensity, target, 1.0 - exp(-delta * 2.5))
	_mat.set_shader_parameter("strength", _intensity)
