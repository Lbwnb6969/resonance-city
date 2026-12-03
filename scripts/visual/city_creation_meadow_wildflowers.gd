extends Node3D
## Cozy Storybook Meadow Wildflowers & Riverside Timber Mooring Posts ("草坡野花与河畔系船木桩"):
## - Seasonal wildflower clusters (daisies, lavender, marigolds, moon-blossoms) swaying softly in open glades
## - Weathered wooden riverside mooring bollards with rope wraps along quiet riverbank curves
## Automatically yields to roads, houses, water, and landmarks. Pure visual atmosphere; zero State writes.

const SafeInstances = preload("res://scripts/visual/city_creation_safe_instances.gd")
const Terrain = preload("res://scripts/world/city_creation_terrain.gd")
const ArtisanTextures = preload("res://scripts/visual/city_creation_artisan_textures.gd")

const MAX_CLUSTERS := 168
const MAX_POSTS := 24

const FLOWER_SHADER_CODE := """
shader_type spatial;
render_mode cull_disabled, diffuse_burley;

uniform float season_id = 0.0; // 0 spring, 1 rain, 2 autumn, 3 starlight
uniform float evening = 0.0;
uniform float night = 0.0;

varying float v_is_petal;
varying float v_seed;
varying vec3 v_tint;

void vertex() {
	v_is_petal = step(0.16, VERTEX.y);
	v_seed = INSTANCE_CUSTOM.r;
	v_tint = COLOR.rgb;
	float h = clamp(VERTEX.y / 0.28, 0.0, 1.0);
	float phase = INSTANCE_CUSTOM.g * 6.28318;
	float speed = 1.45 + INSTANCE_CUSTOM.b * 0.75;
	VERTEX.x += sin(TIME * speed + phase) * 0.045 * h * h;
	VERTEX.z += cos(TIME * (speed * 0.88) + phase) * 0.032 * h * h;
}

vec3 spring_col(float s) {
	if (s < 0.30) return vec3(0.98, 0.96, 0.88); // creamy daisy
	if (s < 0.56) return vec3(0.94, 0.76, 0.78); // blush rose
	if (s < 0.80) return vec3(0.76, 0.72, 0.92); // soft lavender
	return vec3(0.97, 0.86, 0.48); // warm buttercup
}

vec3 rain_col(float s) {
	if (s < 0.45) return vec3(0.70, 0.83, 0.95); // forget-me-not
	if (s < 0.78) return vec3(0.94, 0.96, 0.94); // dewy white clover
	return vec3(0.78, 0.74, 0.90);
}

vec3 autumn_col(float s) {
	if (s < 0.42) return vec3(0.94, 0.68, 0.28); // marigold
	if (s < 0.76) return vec3(0.86, 0.48, 0.30); // russet cosmos
	return vec3(0.96, 0.86, 0.58); // straw aster
}

vec3 star_col(float s) {
	if (s < 0.55) return vec3(0.92, 0.95, 0.88); // moon jasmine
	return vec3(0.78, 0.86, 0.98); // pale silver bell
}

void fragment() {
	vec3 stem = mix(vec3(0.24, 0.40, 0.22), vec3(0.46, 0.42, 0.22), smoothstep(1.5, 2.0, season_id) * (1.0 - smoothstep(2.5, 3.0, season_id)));
	vec3 p_col = spring_col(v_seed);
	if (season_id > 0.5 && season_id <= 1.5) p_col = mix(spring_col(v_seed), rain_col(v_seed), clamp(season_id, 0.0, 1.0));
	else if (season_id > 1.5 && season_id <= 2.5) p_col = mix(rain_col(v_seed), autumn_col(v_seed), clamp(season_id - 1.0, 0.0, 1.0));
	else if (season_id > 2.5) p_col = mix(autumn_col(v_seed), star_col(v_seed), clamp(season_id - 2.0, 0.0, 1.0));
	vec3 col = mix(stem, p_col * v_tint, v_is_petal);
	col = mix(col, col * vec3(1.08, 0.94, 0.82), evening * 0.35);
	col = mix(col, col * vec3(0.74, 0.84, 0.98), night * 0.36);
	ALBEDO = col;
	float moon_glow = v_is_petal * night * smoothstep(2.2, 3.0, season_id) * 0.42;
	EMISSION = p_col * moon_glow;
	ROUGHNESS = 0.84;
	SPECULAR = 0.16;
}
"""

var demo: Node3D
var _flowers: MultiMeshInstance3D
var _flower_mat: ShaderMaterial
var _posts: MultiMeshInstance3D
var _stamp: Array = []
var _flower_points: Array[Vector2] = []
var _season_blend := 0.0

func nearest_flower_point(pt: Vector2, max_dist: float = 1.35) -> Variant:
	var best_d := max_dist
	var best_p: Variant = null
	for fp: Vector2 in _flower_points:
		var d := fp.distance_to(pt)
		if d < best_d:
			best_d = d
			best_p = fp
	return best_p
var _evening := 0.0
var _night := 0.0


static func install(owner: Node3D) -> Node3D:
	var node = load("res://scripts/visual/city_creation_meadow_wildflowers.gd").new()
	node.name = "MeadowWildflowersAndPosts"
	node.demo = owner
	owner.add_child(node)
	owner.set_meta("meadow_wildflowers", node)
	return node


func _ready() -> void:
	_build_flower_mesh()
	_build_post_mesh()


func _build_flower_mesh() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stems := [
		{"off": Vector2(0.0, 0.0), "h": 0.25, "r": 0.068},
		{"off": Vector2(0.11, -0.07), "h": 0.21, "r": 0.056},
		{"off": Vector2(-0.09, 0.09), "h": 0.23, "r": 0.060},
		{"off": Vector2(-0.10, -0.08), "h": 0.18, "r": 0.052},
	]
	for s: Dictionary in stems:
		var o: Vector2 = s.off
		var h: float = float(s.h)
		var r: float = float(s.r)
		# Slender stem cross (2 thin triangles)
		var b := Vector3(o.x, 0.0, o.y)
		var top := Vector3(o.x, h, o.y)
		for ang in [0.0, PI * 0.5]:
			var side := Vector3(cos(ang), 0.0, sin(ang)) * 0.018
			for v: Vector3 in [b - side, b + side, top]:
				st.set_normal(Vector3(0.0, 1.0, 0.0))
				st.add_vertex(v)
		# Star-shaped blossom cap perched atop the stem
		var center := top + Vector3(0.0, 0.025, 0.0)
		for p in range(5):
			var a0 := float(p) * TAU / 5.0
			var a1 := a0 + TAU / 5.0
			var p0 := top + Vector3(cos(a0) * r, 0.012, sin(a0) * r)
			var p1 := top + Vector3(cos(a1) * r, 0.012, sin(a1) * r)
			for v: Vector3 in [center, p0, p1]:
				st.set_normal(Vector3(0.0, 1.0, 0.0))
				st.add_vertex(v)
	var mesh := st.commit()
	_flowers = MultiMeshInstance3D.new()
	_flowers.name = "MeadowWildflowers"
	_flowers.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = mesh
	SafeInstances.initialize(mm, MAX_CLUSTERS)
	_flowers.multimesh = mm
	var shader := Shader.new()
	shader.code = FLOWER_SHADER_CODE
	_flower_mat = ShaderMaterial.new()
	_flower_mat.shader = shader
	_flowers.material_override = _flower_mat
	add_child(_flowers)


func _build_post_mesh() -> void:
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.075
	cyl.bottom_radius = 0.095
	cyl.height = 0.62
	cyl.radial_segments = 8
	_posts = MultiMeshInstance3D.new()
	_posts.name = "RiversideMooringPosts"
	_posts.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = cyl
	SafeInstances.initialize(mm, MAX_POSTS)
	_posts.multimesh = mm
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.88
	var wood_tex: Texture2D = ArtisanTextures.get_texture("timber")
	if wood_tex != null:
		mat.albedo_texture = wood_tex
		mat.uv1_scale = Vector3(1.5, 1.5, 1.5)
	_posts.material_override = mat
	add_child(_posts)


func _is_clear(city: RefCounted, pt: Vector2, road_pad: float, house_pad: float) -> bool:
	for road: Dictionary in city.roads:
		var half_w := float(road.get("width", 2.0)) * 0.5 + road_pad
		var pts: Array = road.get("points", [])
		for i in range(1, pts.size()):
			var a := Vector2(float(pts[i - 1][0]), float(pts[i - 1][1]))
			var b := Vector2(float(pts[i][0]), float(pts[i][1]))
			if pt.distance_to(Geometry2D.get_closest_point_to_segment(pt, a, b)) < half_w:
				return false
	for h: Dictionary in city.houses:
		var o: Array = h.get("origin", [0.0, 0.0])
		if pt.distance_to(Vector2(float(o[0]), float(o[1]))) < house_pad:
			return false
	for lm: Dictionary in city.placed_landmarks:
		var p: Array = lm.get("position", [0.0, 0.0])
		if pt.distance_to(Vector2(float(p[0]), float(p[1]))) < 4.5:
			return false
	return true


func _rebuild(city: RefCounted) -> void:
	_flower_points.clear()
	var fmm := _flowers.multimesh
	var pmm := _posts.multimesh
	var cid: int = city.get_instance_id()
	var fi := 0
	# Independent per-patch deterministic seed: placing a house/road NEVER shifts any other patch!
	for patch_idx in range(48):
		if fi >= MAX_CLUSTERS:
			break
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([cid, 20261124, patch_idx])
		var center := Vector2(rng.randf_range(-25.0, 25.0), rng.randf_range(-25.0, 25.0))
		if float(city.water_clearance(center)) < 1.35:
			continue
		if not _is_clear(city, center, 1.25, 2.8):
			continue
		var seed_col := rng.randf()
		var count := rng.randi_range(3, 4)
		for _k in range(count):
			if fi >= MAX_CLUSTERS:
				break
			var pt := center + Vector2(rng.randf_range(-1.35, 1.35), rng.randf_range(-1.35, 1.35))
			if float(city.water_clearance(pt)) < 0.95 or not _is_clear(city, pt, 0.95, 2.5):
				continue
			var gy := float(city.ground_height(pt))
			var sc := Vector3(rng.randf_range(0.82, 1.32), rng.randf_range(0.80, 1.28), rng.randf_range(0.82, 1.32))
			var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(sc), Vector3(pt.x, gy - 0.02, pt.y))
			SafeInstances.safe_set_instance(fmm, fi, xf)
			fmm.set_instance_color(fi, Color(rng.randf_range(0.92, 1.06), rng.randf_range(0.92, 1.06), rng.randf_range(0.92, 1.06)))
			fmm.set_instance_custom_data(fi, Color(fmod(seed_col + rng.randf_range(-0.12, 0.12) + 1.0, 1.0), rng.randf(), rng.randf(), 1.0))
			_flower_points.append(pt)
			fi += 1
	fmm.visible_instance_count = fi
	fmm.custom_aabb = AABB(Vector3(-30.0, -3.0, -30.0), Vector3(60.0, 10.0, 60.0))
	_flowers.visible = fi > 0

	# Independent fixed-Z slot mooring posts so edits elsewhere never shift riverside posts
	var pi := 0
	var wood_tints := [Color("7e5c3e"), Color("705239"), Color("8a6747"), Color("654a34")]
	for slot_i in range(9):
		if pi + 1 >= MAX_POSTS:
			break
		var prng := RandomNumberGenerator.new()
		prng.seed = hash([cid, 202611240, slot_i])
		var z := -24.0 + float(slot_i) * 5.8 + prng.randf_range(-0.6, 0.6)
		var side := -1.0 if (slot_i % 2 == 0) else 1.0
		var rx := float(city.river_x(z))
		var base_pt := Vector2(rx + side * 2.18, z)
		if _is_clear(city, base_pt, 1.6, 3.4):
			var clearance := float(city.water_clearance(base_pt))
			if clearance >= -0.35 and clearance <= 0.55:
				for pair_idx in range(2):
					if pi >= MAX_POSTS:
						break
					var pt := base_pt + Vector2(prng.randf_range(-0.10, 0.10), float(pair_idx) * 0.72)
					var py := maxf(float(city.ground_height(pt)), Terrain.WATER_LEVEL - 0.12) + 0.18
					var tilt := Basis(Vector3.UP, prng.randf() * TAU) * Basis(Vector3.FORWARD, prng.randf_range(-0.07, 0.07))
					var h_sc := prng.randf_range(0.84, 1.16)
					var pxf := Transform3D(tilt.scaled(Vector3(1.0, h_sc, 1.0)), Vector3(pt.x, py, pt.y))
					SafeInstances.safe_set_instance(pmm, pi, pxf)
					pmm.set_instance_color(pi, wood_tints[slot_i % wood_tints.size()])
					pi += 1
	pmm.visible_instance_count = pi
	pmm.custom_aabb = AABB(Vector3(-32.0, -3.0, -32.0), Vector3(64.0, 10.0, 64.0))
	_posts.visible = pi > 0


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
	var target_s := 0.0
	match str(city.microclimate):
		"sun_shower": target_s = 1.0
		"autumn_gold": target_s = 2.0
		"starlight_fireflies": target_s = 3.0
	var k := clampf(delta * 2.5, 0.0, 1.0)
	_season_blend = lerpf(_season_blend, target_s, k)
	_evening = lerpf(_evening, 1.0 if int(demo.light_phase) == 1 else 0.0, k)
	_night = lerpf(_night, 1.0 if int(demo.light_phase) == 2 else 0.0, k)
	_flower_mat.set_shader_parameter("season_id", _season_blend)
	_flower_mat.set_shader_parameter("evening", _evening)
	_flower_mat.set_shader_parameter("night", _night)
