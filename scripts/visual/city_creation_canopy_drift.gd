extends Node3D
## Falling Seasonal Canopy Drift ("树冠落英"):
## Gentle cherry petals, golden autumn leaves, willow rain-leaves, and evening tree-crown
## fireflies detaching organically from actual player-planted trees. Pure read-only visual layer.
const SafeInstances = preload("res://scripts/visual/city_creation_safe_instances.gd")

const MAX_DRIFT := 56

var demo: Node3D
var _mm: MultiMesh
var _items: Array[Dictionary] = []
var _stamp: Array = []
var _last_climate := ""
var _last_phase := -1
var _time := 0.0

static func install(owner: Node3D) -> Node:
	var node = load("res://scripts/visual/city_creation_canopy_drift.gd").new()
	node.name = "CanopySeasonalDrift"
	node.demo = owner
	owner.add_child(node)
	owner.set_meta("canopy_drift", node)
	return node

func _ready() -> void:
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
varying vec4 v_col;
void vertex() {
	v_col = COLOR;
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float tip = 1.0 - abs(p.y);
	float hw = max(0.08, pow(max(0.0, tip), 0.72) * 0.88);
	float mask = smoothstep(hw + 0.16, hw - 0.10, abs(p.x)) * smoothstep(1.0, 0.74, abs(p.y));
	float alpha = mask * v_col.a;
	if (alpha < 0.04) discard;
	ALBEDO = v_col.rgb;
	ALPHA = alpha;
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = shader
	var plane := PlaneMesh.new()
	plane.size = Vector2(0.18, 0.24)
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.mesh = plane
	SafeInstances.initialize(_mm, MAX_DRIFT)
	var mi := MultiMeshInstance3D.new()
	mi.name = "CanopyDriftMesh"
	mi.multimesh = _mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 48.0
	add_child(mi)

func _rebuild(city: RefCounted) -> void:
	_items.clear()
	var trees: Array[Dictionary] = []
	for pl: Dictionary in city.plants:
		var kind := str(pl.get("kind", ""))
		if kind in ["olive", "cypress", "golden_tree", "weeping_willow"]:
			trees.append(pl)
	if trees.is_empty():
		SafeInstances.show_prefix(_mm, 0)
		return
	var total := mini(MAX_DRIFT, trees.size() * 6)
	for i in range(total):
		var tr: Dictionary = trees[i % trees.size()]
		var p: Array = tr.get("position", [0.0, 0.0])
		var p2 := Vector2(float(p[0]), float(p[1]))
		var gy: float = maxf(0.0, float(city.ground_height(p2)))
		var sc: float = float(tr.get("scale", 1.0))
		# Per-tree deterministic seed so planting a new tree never resets existing petals.
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([str(tr.get("id", "")), int(round(p2.x * 10.0)), int(round(p2.y * 10.0)), int(i / maxi(1, trees.size())), 7193])
		_items.append({
			"anchor": Vector3(p2.x, gy, p2.y),
			"crown_h": (2.25 + rng.randf_range(0.0, 0.85)) * sc,
			"rad": rng.randf_range(0.35, 1.35) * sc,
			"angle": rng.randf() * TAU,
			"progress": rng.randf(),
			"speed": rng.randf_range(0.16, 0.30),
			"swirl": rng.randf_range(0.9, 1.8),
			"phase": rng.randf() * TAU,
			"size": rng.randf_range(0.75, 1.25),
			"tint_idx": i % 4,
		})
	_last_climate = ""
	SafeInstances.show_prefix(_mm, _items.size())

func _palette(climate: String, phase: int) -> Array[Color]:
	var dim := 1.0 if phase == 0 else (0.90 if phase == 1 else 0.75)
	match climate:
		"autumn_gold":
			return [
				Color(0.94 * dim, 0.62 * dim, 0.18 * dim, 0.90),
				Color(0.86 * dim, 0.36 * dim, 0.18 * dim, 0.88),
				Color(0.98 * dim, 0.78 * dim, 0.24 * dim, 0.88),
				Color(0.82 * dim, 0.48 * dim, 0.16 * dim, 0.86),
			]
		"sun_shower":
			return [
				Color(0.54 * dim, 0.78 * dim, 0.44 * dim, 0.78),
				Color(0.68 * dim, 0.86 * dim, 0.56 * dim, 0.74),
				Color(0.78 * dim, 0.90 * dim, 0.80 * dim, 0.68),
				Color(0.46 * dim, 0.72 * dim, 0.42 * dim, 0.76),
			]
		"starlight_fireflies":
			var glow := 1.0 if phase >= 1 else 0.65
			return [
				Color(1.0 * glow, 0.92 * glow, 0.54 * glow, 0.84),
				Color(0.96 * glow, 0.86 * glow, 0.42 * glow, 0.78),
				Color(0.92 * glow, 0.96 * glow, 0.70 * glow, 0.74),
				Color(1.0 * glow, 0.84 * glow, 0.38 * glow, 0.80),
			]
		_:
			return [
				Color(0.98 * dim, 0.80 * dim, 0.86 * dim, 0.86),
				Color(0.99 * dim, 0.93 * dim, 0.90 * dim, 0.84),
				Color(0.94 * dim, 0.70 * dim, 0.78 * dim, 0.84),
				Color(0.98 * dim, 0.88 * dim, 0.76 * dim, 0.80),
			]

func _process(delta: float) -> void:
	if demo == null or demo.state == null or _mm == null:
		return
	if demo.edit_pending() or demo._edit_ui_pending or (demo.gallery != null and demo.gallery.busy):
		return
	var city: RefCounted = demo.state
	var last_plant_id := str(city.plants[-1].get("id", "")) if not city.plants.is_empty() else ""
	var key := [city.get_instance_id(), city.plants.size(), last_plant_id]
	if key != _stamp:
		_stamp = key
		_rebuild(city)
	if _items.is_empty():
		return
	_time += delta
	var climate := str(city.microclimate)
	var phase: int = int(demo.light_phase)
	var pal: Array[Color] = _palette(climate, phase)
	var recolor := climate != _last_climate or phase != _last_phase
	_last_climate = climate
	_last_phase = phase
	var is_firefly := climate == "starlight_fireflies"
	var wind_x := 1.15 if climate == "sun_shower" else 0.42
	for i in range(_items.size()):
		var it: Dictionary = _items[i]
		var prog := fposmod(float(it.progress) + delta * float(it.speed), 1.0)
		it.progress = prog
		var anc: Vector3 = it.anchor
		var ang := float(it.angle) + _time * float(it.swirl) * 0.5
		var pos: Vector3
		var fade := smoothstep(0.0, 0.14, prog) * smoothstep(1.0, 0.82, prog)
		if is_firefly:
			var hover_y := anc.y + 0.85 + sin(_time * 1.1 + float(it.phase)) * 0.55
			pos = Vector3(anc.x + cos(ang) * float(it.rad) * 1.1, hover_y, anc.z + sin(ang) * float(it.rad) * 1.1)
			fade = 0.45 + 0.55 * sin(_time * 2.2 + float(it.phase))
		else:
			var y := anc.y + lerpf(float(it.crown_h), 0.12, prog)
			var drift_r := float(it.rad) + prog * 0.85
			pos = Vector3(anc.x + cos(ang) * drift_r + prog * wind_x, y, anc.z + sin(ang) * drift_r + prog * 0.25)
		var sc := float(it.size) * (0.62 if is_firefly else (1.18 if climate == "autumn_gold" else 0.92)) * fade
		var rot := Vector3(sin(_time * 2.6 + float(it.phase)) * 0.7, ang, cos(_time * 2.1 + float(it.phase)) * 0.7)
		var xf := Transform3D(Basis.from_euler(rot).scaled(Vector3.ONE * sc), pos)
		SafeInstances.safe_set_instance(_mm, i, xf)
		if recolor or is_firefly:
			var c: Color = pal[int(it.tint_idx)]
			if is_firefly:
				c.a *= fade
			_mm.set_instance_color(i, c)
