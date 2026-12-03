extends Node3D
## Lush Riverbank Reeds, Cattails & Mossy Shore Stones ("河岸芦苇与青苔岸石"):
## Softly frames the natural river edges with wind-swaying reed clusters and
## rounded mossy stones, automatically yielding to bridges, roads, houses, and landmarks.
## Pure visual atmosphere; zero State writes; 2 lightweight MultiMeshInstance3D nodes.

const SafeInstances = preload("res://scripts/visual/city_creation_safe_instances.gd")
const Terrain = preload("res://scripts/world/city_creation_terrain.gd")

const MAX_REEDS := 156
const MAX_STONES := 64

const REED_SHADER_CODE := """
shader_type spatial;
render_mode cull_disabled, diffuse_burley;

uniform float season_gold = 0.0;
uniform float evening = 0.0;
uniform float night = 0.0;

varying float v_height;
varying vec3 v_col;

void vertex() {
	v_height = clamp(VERTEX.y / 0.85, 0.0, 1.0);
	v_col = COLOR.rgb;
	float phase = INSTANCE_CUSTOM.r * 6.28318;
	float speed = 1.15 + INSTANCE_CUSTOM.g * 0.75;
	float sway = sin(TIME * speed + phase) * 0.11 + sin(TIME * (speed * 1.9) + phase * 1.6) * 0.03;
	VERTEX.x += sway * v_height * v_height;
	VERTEX.z += cos(TIME * (speed * 0.85) + phase) * 0.05 * v_height * v_height;
}

void fragment() {
	vec3 lush_base = mix(vec3(0.20, 0.34, 0.19), vec3(0.42, 0.56, 0.28), v_height) * v_col;
	vec3 gold_base = mix(vec3(0.46, 0.38, 0.19), vec3(0.84, 0.68, 0.34), v_height) * v_col;
	vec3 col = mix(lush_base, gold_base, season_gold);
	// Warm cattail tip accent near top of taller reeds
	float tip = smoothstep(0.80, 0.96, v_height);
	col = mix(col, mix(vec3(0.56, 0.44, 0.25), vec3(0.76, 0.56, 0.30), season_gold), tip * 0.45);
	col = mix(col, col * vec3(1.08, 0.94, 0.80), evening * 0.35);
	col = mix(col, col * vec3(0.72, 0.82, 0.95), night * 0.30);
	ALBEDO = col;
	ROUGHNESS = 0.86;
	SPECULAR = 0.18;
}
"""

var demo: Node3D
var _reeds: MultiMeshInstance3D
var _reed_mat: ShaderMaterial
var _stones: MultiMeshInstance3D
var _stamp: Array = []
var _gold := 0.0
var _evening := 0.0
var _night := 0.0


static func install(owner: Node3D) -> Node3D:
	var node = load("res://scripts/visual/city_creation_waterfront_reeds.gd").new()
	node.name = "WaterfrontReedsAndStones"
	node.demo = owner
	owner.add_child(node)
	owner.set_meta("waterfront_reeds", node)
	return node


func _ready() -> void:
	_build_reed_mesh()
	_build_stone_mesh()


func _build_reed_mesh() -> void:
	# Crossed slender 5-blade reed tuft mesh (~20 triangles per tuft)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var blades := [
		{"ang": 0.1, "h": 0.82, "w": 0.055, "lean": 0.08, "off": Vector2(0.0, 0.0)},
		{"ang": 1.35, "h": 0.72, "w": 0.050, "lean": 0.11, "off": Vector2(0.06, -0.04)},
		{"ang": 2.55, "h": 0.64, "w": 0.048, "lean": 0.09, "off": Vector2(-0.06, 0.05)},
		{"ang": 3.80, "h": 0.78, "w": 0.052, "lean": 0.12, "off": Vector2(-0.05, -0.06)},
		{"ang": 5.05, "h": 0.56, "w": 0.045, "lean": 0.10, "off": Vector2(0.07, 0.06)},
	]
	for b: Dictionary in blades:
		var ang := float(b.ang)
		var h := float(b.h)
		var w := float(b.w)
		var lean := float(b.lean)
		var off: Vector2 = b.off
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		var side := Vector3(-sin(ang), 0.0, cos(ang)) * w
		var base := Vector3(off.x, 0.0, off.y)
		var mid := base + Vector3(0.0, h * 0.54, 0.0) + dir * (lean * 0.45)
		var tip := base + Vector3(0.0, h, 0.0) + dir * lean
		var b0 := base - side
		var b1 := base + side
		var m0 := mid - side * 0.62
		var m1 := mid + side * 0.62
		var n := Vector3(dir.x, 0.4, dir.z).normalized()
		for v: Vector3 in [b0, b1, m1, b0, m1, m0, m0, m1, tip]:
			st.set_normal(n)
			st.add_vertex(v)
	var mesh := st.commit()
	_reeds = MultiMeshInstance3D.new()
	_reeds.name = "RiverbankReeds"
	_reeds.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = mesh
	SafeInstances.initialize(mm, MAX_REEDS)
	_reeds.multimesh = mm
	var shader := Shader.new()
	shader.code = REED_SHADER_CODE
	_reed_mat = ShaderMaterial.new()
	_reed_mat.shader = shader
	_reeds.material_override = _reed_mat
	add_child(_reeds)


func _build_stone_mesh() -> void:
	_stones = MultiMeshInstance3D.new()
	_stones.name = "RiverbankMossStones"
	_stones.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sphere := SphereMesh.new()
	sphere.radius = 0.24
	sphere.height = 0.26
	sphere.radial_segments = 8
	sphere.rings = 5
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = sphere
	SafeInstances.initialize(mm, MAX_STONES)
	_stones.multimesh = mm
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.88
	mat.metallic_specular = 0.22
	_stones.material_override = mat
	add_child(_stones)


func _is_clear(city: RefCounted, pt: Vector2) -> bool:
	for road: Dictionary in city.roads:
		var half_w := float(road.get("width", 2.0)) * 0.5 + 1.15
		var pts: Array = road.get("points", [])
		for i in range(1, pts.size()):
			var a := Vector2(float(pts[i - 1][0]), float(pts[i - 1][1]))
			var b := Vector2(float(pts[i][0]), float(pts[i][1]))
			if pt.distance_to(Geometry2D.get_closest_point_to_segment(pt, a, b)) < half_w:
				return false
	for h: Dictionary in city.houses:
		var o: Array = h.get("origin", [0.0, 0.0])
		if pt.distance_to(Vector2(float(o[0]), float(o[1]))) < 3.0:
			return false
	for lm: Dictionary in city.placed_landmarks:
		var p: Array = lm.get("position", [0.0, 0.0])
		if pt.distance_to(Vector2(float(p[0]), float(p[1]))) < 4.5:
			return false
	return true


func _rebuild(city: RefCounted) -> void:
	var rmm := _reeds.multimesh
	var smm := _stones.multimesh
	var cid: int = city.get_instance_id()
	var reed_i := 0
	var stone_i := 0
	var stone_colors := [Color("8d9184"), Color("7f8878"), Color("9b9888"), Color("737e72")]
	# Independent per-slot deterministic seeding so editing one spot never shifts reeds elsewhere
	for zi in range(-19, 20):
		if reed_i >= MAX_REEDS:
			break
		var z := float(zi) * 1.5
		var rx := float(city.river_x(z))
		for side_idx in range(2):
			var side := -1.0 if side_idx == 0 else 1.0
			var rng := RandomNumberGenerator.new()
			rng.seed = hash([cid, 20261122, zi, side_idx])
			if rng.randf() > 0.68:
				continue
			var bank_x := rx + side * rng.randf_range(2.22, 2.78)
			var anchor := Vector2(bank_x, z + rng.randf_range(-0.45, 0.45))
			if not _is_clear(city, anchor):
				continue
			var clearance := float(city.water_clearance(anchor))
			if clearance < -0.25 or clearance > 0.95:
				continue
			var tufts := rng.randi_range(2, 3)
			for _k in range(tufts):
				if reed_i >= MAX_REEDS:
					break
				var pt := anchor + Vector2(rng.randf_range(-0.38, 0.38), rng.randf_range(-0.42, 0.42))
				var y := maxf(float(city.ground_height(pt)) - 0.03, Terrain.WATER_LEVEL - 0.05)
				var sc := Vector3(rng.randf_range(0.75, 1.25), rng.randf_range(0.72, 1.32), rng.randf_range(0.75, 1.25))
				var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(sc), Vector3(pt.x, y, pt.y))
				var tint := Color(rng.randf_range(0.88, 1.08), rng.randf_range(0.92, 1.08), rng.randf_range(0.85, 1.05))
				SafeInstances.safe_set_instance(rmm, reed_i, xf)
				rmm.set_instance_color(reed_i, tint)
				rmm.set_instance_custom_data(reed_i, Color(rng.randf(), rng.randf(), 0.0, 1.0))
				reed_i += 1
			if stone_i < MAX_STONES and rng.randf() < 0.48:
				var spt := anchor + Vector2(-side * rng.randf_range(0.15, 0.42), rng.randf_range(-0.35, 0.35))
				var sy := maxf(float(city.ground_height(spt)) - 0.05, Terrain.WATER_LEVEL - 0.04)
				var ssc := Vector3(rng.randf_range(0.72, 1.45), rng.randf_range(0.55, 0.95), rng.randf_range(0.68, 1.35))
				var sxf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(ssc), Vector3(spt.x, sy, spt.y))
				SafeInstances.safe_set_instance(smm, stone_i, sxf)
				smm.set_instance_color(stone_i, stone_colors[posmod(zi + side_idx, stone_colors.size())])
				stone_i += 1
	rmm.visible_instance_count = reed_i
	rmm.custom_aabb = AABB(Vector3(-34.0, -3.0, -34.0), Vector3(68.0, 10.0, 68.0))
	smm.visible_instance_count = stone_i
	smm.custom_aabb = AABB(Vector3(-34.0, -3.0, -34.0), Vector3(68.0, 10.0, 68.0))
	_reeds.visible = reed_i > 0
	_stones.visible = stone_i > 0


func _process(delta: float) -> void:
	if demo == null or demo.state == null:
		return
	if demo.edit_pending() or demo._edit_ui_pending or (demo.gallery != null and demo.gallery.busy):
		return
	var city: RefCounted = demo.state
	var key := [city.get_instance_id(), city._wish_epoch, city.houses.size(), city.roads.size(), city.waters.size(), city.placed_landmarks.size()]
	if key != _stamp:
		_stamp = key
		_rebuild(city)
	var k := clampf(delta * 2.5, 0.0, 1.0)
	_gold = lerpf(_gold, 1.0 if str(city.microclimate) == "autumn_gold" else 0.0, k)
	_evening = lerpf(_evening, 1.0 if int(demo.light_phase) == 1 else 0.0, k)
	_night = lerpf(_night, 1.0 if int(demo.light_phase) == 2 else 0.0, k)
	_reed_mat.set_shader_parameter("season_gold", _gold)
	_reed_mat.set_shader_parameter("evening", _evening)
	_reed_mat.set_shader_parameter("night", _night)
