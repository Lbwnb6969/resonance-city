extends Node3D
## Continuous 360-degree painterly distant scenery ("层峦远景 · 远林与海天"):
## - Mid-range rolling wooded foothills & alpine spurs (r = 128..235m)
## - Far jagged snow-capped / autumn / coastal mountain range (r = 228..365m)
## - Two single-surface tree batches: layered spruce and lobed deciduous woodland
## - Optional open horizon sea/lake sheet for archipelago, coastal & fjord maps
## Strictly outside +-52m; zero physics bodies; zero _process; static GPU mesh caching.

const SafeInstances = preload("res://scripts/visual/city_creation_safe_instances.gd")
const TREE_SIDES := 10

const FOREST_SHADER_CODE := """
shader_type spatial;
render_mode diffuse_burley, specular_disabled, fog_disabled;
uniform float season_gold = 0.0;
uniform float alpine_tint = 0.0;
uniform float night_tint = 0.0;
uniform float evening_tint = 0.0;
uniform vec3 valley_haze_color = vec3(0.66, 0.80, 0.88);
uniform vec3 sky_horizon_color = vec3(0.80, 0.90, 0.94);
varying vec3 v_world;
varying vec3 v_norm;
varying vec4 v_custom;
varying float crown_height;
void vertex() {
	v_custom = INSTANCE_CUSTOM;
	crown_height = smoothstep(0.85, 4.6, VERTEX.y);
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_norm = MODEL_NORMAL_MATRIX * NORMAL;
}
void fragment() {
	vec3 n = v_norm / max(length(v_norm), 0.0001);
	float sky = clamp(0.52 + 0.48 * n.y, 0.0, 1.0);
	float top = 0.52 * crown_height + 0.48 * sky;
	float sun = smoothstep(-0.30, 0.90, dot(n, vec3(-0.46, 0.73, 0.50)));
	vec3 spruce = mix(vec3(0.14, 0.29, 0.23), vec3(0.32, 0.51, 0.33), top);
	spruce *= mix(vec3(1.0), vec3(0.88, 1.0, 1.02), alpine_tint);
	vec3 linden = mix(vec3(0.24, 0.36, 0.20), vec3(0.51, 0.62, 0.32), top);
	vec3 amber = mix(vec3(0.64, 0.34, 0.12), vec3(0.90, 0.66, 0.24), top);
	vec3 maple = mix(vec3(0.48, 0.19, 0.14), vec3(0.82, 0.35, 0.17), top);
	vec3 deciduous = mix(linden, mix(amber, maple, smoothstep(0.31, 0.72, v_custom.b)), season_gold);
	vec3 leaf = mix(spruce, deciduous, v_custom.a);
	leaf *= mix(vec3(0.94, 0.99, 1.04), vec3(1.07, 1.01, 0.92), v_custom.r) * mix(0.91, 1.07, v_custom.g);
	leaf *= mix(vec3(0.76, 0.84, 0.92), vec3(1.06, 1.03, 0.95), top * 0.55 + sun * 0.45);
	// Broken patches of light follow each crown at a scale visible from the town.
	vec3 brush_at = v_world * vec3(3.7, 4.3, 3.4);
	float strokes = sin(brush_at.x + 0.7 * sin(brush_at.z)) * cos(brush_at.y + brush_at.z);
	float brush = smoothstep(-0.35, 0.65, strokes) - 0.5;
	float brush_filter = 1.0 - smoothstep(0.8, 2.8, length(fwidth(brush_at)));
	leaf *= 1.0 + brush * brush_filter * mix(0.10, 0.19, v_custom.a);
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	leaf += vec3(0.040, 0.026, 0.010) * rim * sun * sky;
	vec3 col = mix(leaf, vec3(0.32, 0.25, 0.19), UV.x);
	col *= mix(vec3(1.0), vec3(1.07, 0.90, 0.79), evening_tint * 0.55);
	col *= mix(vec3(1.0), vec3(0.55, 0.64, 0.79), night_tint);
	float dist = length(v_world.xz);
	float low_mist = exp(-max(v_world.y, 0.0) * 0.055) * smoothstep(95.0, 270.0, dist) * 0.44;
	float haze = smoothstep(95.0, 355.0, dist) * mix(0.62, 0.54, alpine_tint) + low_mist;
	vec3 air = mix(valley_haze_color, sky_horizon_color, 0.48);
	ALBEDO = mix(col, air * (1.0 - night_tint), haze);
	EMISSION = air * haze * night_tint;
	ROUGHNESS = 1.0;
}
"""

static var _range_cache: Dictionary = {}
static var _tree_mesh_cache: ArrayMesh
static var _broadleaf_mesh_cache: ArrayMesh
static var _sea_mesh_cache: ArrayMesh

var style_id := "alpine"
var forest_material: ShaderMaterial
var _mid_inst: MeshInstance3D
var _far_inst: MeshInstance3D
var _forest_inst: MultiMeshInstance3D
var _broadleaf_inst: MultiMeshInstance3D
var _ground_mesh: ArrayMesh
var _river_x: Callable
var _sea_inst: MeshInstance3D
var _valley_mat: ShaderMaterial
var _water_mat: ShaderMaterial


static func style_for_biome(biome_seed: String) -> String:
	match biome_seed:
		"autumn_gorge":
			return "autumn"
		"misty_archipelago", "coastal_bay":
			return "archipelago"
		"sylvan_sanctuary":
			return "sylvan"
		"starlight_nocturne":
			return "fjord"
		_:
			return "alpine"


static func snow_line_for_style(style: String) -> float:
	match style:
		"alpine":
			return 24.0
		"fjord":
			return 26.0
		"autumn":
			return 44.0
		"sylvan":
			return 52.0
		"archipelago":
			return 64.0
		_:
			return 28.0


func build(valley_mat: ShaderMaterial, water_mat: ShaderMaterial, biome_seed: String, ground_mesh: ArrayMesh, river_center: Callable) -> void:
	_ground_mesh = ground_mesh
	_river_x = river_center
	name = "VistaLayers"
	_valley_mat = valley_mat
	_water_mat = water_mat
	var shader := Shader.new()
	shader.code = FOREST_SHADER_CODE
	forest_material = ShaderMaterial.new()
	forest_material.shader = shader
	_mid_inst = _make_mesh_inst("VistaMidRange", _valley_mat)
	_far_inst = _make_mesh_inst("VistaFarPeaks", _valley_mat)
	_sea_inst = _make_mesh_inst("VistaDistantWater", _water_mat)
	_forest_inst = _make_forest_inst("VistaDistantForest")
	_broadleaf_inst = _make_forest_inst("VistaDistantBroadleaf")
	apply_biome(biome_seed)


func _make_forest_inst(label: String) -> MultiMeshInstance3D:
	var inst := MultiMeshInstance3D.new()
	inst.name = label
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	inst.material_override = forest_material
	add_child(inst)
	return inst


func apply_biome(biome_seed: String) -> void:
	style_id = style_for_biome(biome_seed)
	var pack := _ensure_pack(style_id)
	_mid_inst.mesh = pack.mid_mesh
	_far_inst.mesh = pack.far_mesh
	_forest_inst.multimesh = pack.forest_mm
	_broadleaf_inst.multimesh = pack.broadleaf_mm
	var has_sea: bool = style_id == "archipelago" or style_id == "fjord"
	_sea_inst.visible = has_sea
	if has_sea:
		if _sea_mesh_cache == null:
			_sea_mesh_cache = _build_sea_ring()
		_sea_inst.mesh = _sea_mesh_cache
	if _valley_mat != null:
		_valley_mat.set_shader_parameter("snow_line", snow_line_for_style(style_id))


func sync_atmosphere(haze: Color, sky_horizon: Color, season_gold: float, alpine_tint: float, light_phase: int) -> void:
	var night_t := 1.0 if light_phase == 2 else 0.0
	var eve_t := 1.0 if light_phase == 1 else 0.0
	if forest_material != null:
		forest_material.set_shader_parameter("valley_haze_color", Vector3(haze.r, haze.g, haze.b))
		forest_material.set_shader_parameter("sky_horizon_color", Vector3(sky_horizon.r, sky_horizon.g, sky_horizon.b))
		forest_material.set_shader_parameter("season_gold", season_gold)
		forest_material.set_shader_parameter("alpine_tint", alpine_tint)
		forest_material.set_shader_parameter("night_tint", night_t)
		forest_material.set_shader_parameter("evening_tint", eve_t)
	if _valley_mat != null:
		_valley_mat.set_shader_parameter("sky_horizon_color", Vector3(sky_horizon.r, sky_horizon.g, sky_horizon.b))
		_valley_mat.set_shader_parameter("night_tint", night_t)
		_valley_mat.set_shader_parameter("evening_tint", eve_t)
		_valley_mat.set_shader_parameter("snow_line", snow_line_for_style(style_id))


func _make_mesh_inst(label: String, mat: Material) -> MeshInstance3D:
	var inst := MeshInstance3D.new()
	inst.name = label
	inst.material_override = mat
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(inst)
	return inst


func _ensure_pack(style: String) -> Dictionary:
	if _range_cache.has(style):
		return _range_cache[style]
	var mid := _build_ridge_ring(style, false)
	var ground := _ground_mesh.generate_triangle_mesh()
	var foothills := mid.generate_triangle_mesh()
	var pack := {
		"mid_mesh": mid,
		"far_mesh": _build_ridge_ring(style, true),
		"forest_mm": _build_distant_forest(style, ground, foothills),
		"broadleaf_mm": _build_distant_broadleaf(style, ground, foothills),
	}
	_range_cache[style] = pack
	return pack


static func _build_ridge_ring(style: String, is_far: bool) -> ArrayMesh:
	var segs := 320 if is_far else 208
	var rings := 27 if is_far else 21
	var r_inner := 215.0 if is_far else 132.0
	var r_outer := 365.0 if is_far else 248.0
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var relief := PackedVector2Array()
	var indices := PackedInt32Array()
	var cols := segs + 1
	verts.resize(rings * cols)
	norms.resize(rings * cols)
	relief.resize(rings * cols)
	for ri in range(rings):
		var rt := float(ri) / float(rings - 1)
		var r := lerpf(r_inner, r_outer, rt)
		var radial_env := sin(rt * PI)
		radial_env = pow(maxf(0.0, radial_env), 0.68 if is_far else 0.84)
		for si in range(cols):
			var az := TAU * float(si % segs) / float(segs)
			var x := cos(az) * r
			var z := sin(az) * r
			var h := _ridge_height(style, az, x, z, is_far, radial_env, rt)
			verts[ri * cols + si] = Vector3(x, h, z)
			norms[ri * cols + si] = Vector3.UP
	for ri in range(rings):
		for si in range(cols):
			var s_prev := (si - 1 + segs) % segs
			var s_next := (si + 1) % segs
			var r_prev := maxi(ri - 1, 0)
			var r_next := mini(ri + 1, rings - 1)
			var da := verts[ri * cols + s_next] - verts[ri * cols + s_prev]
			var dr := verts[r_next * cols + si] - verts[r_prev * cols + si]
			var n := dr.cross(da)
			if n.y < 0.0:
				n = -n
			norms[ri * cols + si] = n.normalized() if n.length_squared() > 0.0001 else Vector3.UP
			if ri > 0 and ri < rings - 1:
				var y := verts[ri * cols + si].y
				var across := 2.0 * y - verts[ri * cols + s_prev].y - verts[ri * cols + s_next].y
				var along := 2.0 * y - verts[r_prev * cols + si].y - verts[r_next * cols + si].y
				# Signed local relief distinguishes convex crests from sheltered gullies in the shader.
				relief[ri * cols + si] = Vector2(clampf(across / maxf(da.length(), 0.01) + along / maxf(dr.length(), 0.01), -1.0, 1.0), 0.0)
	for ri in range(rings - 1):
		for si in range(segs):
			var a := ri * cols + si
			var b := a + 1
			var c := a + cols
			var d := c + 1
			indices.append_array(PackedInt32Array([a, c, b, b, c, d]))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV2] = relief
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func _ridge_height(style: String, az: float, x: float, z: float, is_far: bool, radial_env: float, rt: float) -> float:
	# Carve gentle sunlit river passes at north (-Z) and south (+Z)
	var pass_n := absf(wrapf(az + PI * 0.5, -PI, PI))
	var pass_s := absf(wrapf(az - PI * 0.5, -PI, PI))
	var pass_dip := smoothstep(0.06, 0.34, minf(pass_n, pass_s))
	var valley_open := lerpf(0.28 if is_far else 0.14, 1.0, pass_dip)
	# Articulated multi-peak Alpine skyline (distinct peaks, saddles & sharp crests)
	var seed_off := 11.4 if style == "autumn" else (27.3 if style == "sylvan" else (43.1 if style == "fjord" else 0.0))
	var p := Vector2(x, z) * (0.015 if is_far else 0.020) + Vector2(seed_off, seed_off * 0.6)
	var r1 := 1.0 - absf(_vnoise(p) * 2.0 - 1.0)
	var r2 := 1.0 - absf(_vnoise(p * 2.2 + Vector2(7.3, -4.1)) * 2.0 - 1.0)
	var r3 := 1.0 - absf(_vnoise(p * 4.5 + Vector2(-3.2, 9.7)) * 2.0 - 1.0)
	var ridged := pow(r1, 1.55) * 0.54 + pow(r2, 1.75) * 0.30 + pow(r3, 1.9) * 0.16
	# Angular peak cadence creates rhythmic storybook mountain peaks & passes around the 360° horizon
	var peak_wave := 0.54 + 0.28 * sin(az * (7.0 if is_far else 5.0) + 0.9 + seed_off * 0.2) + 0.18 * cos(az * (11.0 if is_far else 8.0) - 0.5)
	var amp := 68.0 if is_far else 26.0
	var base := 11.0 if is_far else 3.2
	if style == "archipelago":
		var north_weight := smoothstep(-0.30, 0.68, -sin(az))
		var island_lobe := smoothstep(0.55, 0.83, _vnoise(Vector2(cos(az), sin(az)) * 3.4 + Vector2(4.2, 1.9)))
		var mask := maxf(north_weight, island_lobe * (0.56 if is_far else 0.45))
		amp = (54.0 if is_far else 18.0) * mask
		base = (5.0 if is_far else 1.5) * mask
		if mask < 0.08:
			return -2.4
	elif style == "sylvan":
		amp = 50.0 if is_far else 24.0
		ridged = lerpf(_vnoise(p) * 0.62 + _vnoise(p * 2.3) * 0.38, ridged, 0.50)
	elif style == "autumn":
		amp = 60.0 if is_far else 25.0
	elif style == "fjord":
		amp = 76.0 if is_far else 32.0
		valley_open = lerpf(0.05, valley_open, smoothstep(0.04, 0.50, pass_n))
	# Oblique secondary spurs branch along the larger folds and taper into the passes.
	var fold := p * 3.1 + Vector2(r2 * 0.72, r1 * 0.48)
	var spur := 1.0 - absf(2.0 * _vnoise(fold) - 1.0)
	ridged += (spur * spur - 0.32) * (0.18 if is_far else 0.11)
	var h := (base + ridged * clampf(peak_wave, 0.28, 1.15) * amp) * radial_env * valley_open
	var skirt := -2.2 * (1.0 - smoothstep(0.0, 0.14, rt)) - 3.6 * smoothstep(0.86, 1.0, rt)
	return h + skirt


func _build_distant_forest(style: String, ground: TriangleMesh, foothills: TriangleMesh) -> MultiMesh:
	if _tree_mesh_cache == null:
		_tree_mesh_cache = _build_painterly_tree_mesh()
	var count := 480 if style == "sylvan" else (180 if style == "archipelago" else 360)
	return _plant_groves(style, ground, foothills, _tree_mesh_cache, count, false)


func _build_distant_broadleaf(style: String, ground: TriangleMesh, foothills: TriangleMesh) -> MultiMesh:
	if _broadleaf_mesh_cache == null:
		_broadleaf_mesh_cache = _build_broadleaf_mesh()
	var count := 420 if style in ["sylvan", "autumn"] else (140 if style == "archipelago" else 280)
	return _plant_groves(style, ground, foothills, _broadleaf_mesh_cache, count, true)


func _plant_groves(style: String, ground: TriangleMesh, foothills: TriangleMesh, mesh: ArrayMesh, count: int, broadleaf: bool) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	SafeInstances.initialize(mm, count)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(["vista_groves", style, broadleaf])
	# Jittered sectors keep the belt continuous. Each copse has its own extent and autumn hue.
	var sectors := 32 if style != "archipelago" else 22
	var centers := PackedVector2Array()
	var widths := PackedFloat32Array()
	var hues := PackedFloat32Array()
	for i in range(sectors):
		var az := TAU * (i + rng.randf()) / sectors
		var direction := Vector2.from_angle(az)
		if style == "archipelago" and direction.y > 0.28 and rng.randf() < 0.70:
			continue
		centers.append(direction * rng.randf_range(85.0, 140.0 if broadleaf else 163.0))
		widths.append(rng.randf_range(6.0, 14.0))
		hues.append(rng.randf())
	for attempt in range(count * 16):
		if mm.visible_instance_count >= count:
			break
		var i := rng.randi_range(0, centers.size() - 1)
		var offset := Vector2(rng.randfn(0.0, widths[i]), rng.randfn(0.0, widths[i] * 0.65))
		var at := centers[i] + offset.rotated(centers[i].angle() + 0.8)
		if maxf(absf(at.x), absf(at.y)) < 62.0 or at.length_squared() > 178.0 * 178.0:
			continue
		if absf(at.x - float(_river_x.call(at.y))) < 10.5:
			continue
		var cover := 0.68 * _vnoise(at * 0.042) + 0.32 * _vnoise(at * 0.13 + Vector2(4.1, 7.3))
		if rng.randf() > smoothstep(0.18, 0.71, cover):
			continue
		# Sample the actual triangles generated by Valley._height, including the bent river grid.
		var above := Vector3(at.x, 100.0, at.y)
		var hit := ground.intersect_ray(above, Vector3.DOWN)
		if hit.is_empty():
			continue
		var root: Vector3 = hit.position
		if at.length_squared() > 131.0 * 131.0:
			var spur := foothills.intersect_ray(above, Vector3.DOWN)
			if not spur.is_empty() and spur.position.y > root.y:
				root = spur.position
		var height := rng.randf_range(0.78, 1.30)
		var width := height * rng.randf_range(0.85, 1.13)
		var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(width, height, width))
		var custom := Color(rng.randf(), rng.randf(), clampf(hues[i] + rng.randf_range(-0.14, 0.14), 0.0, 1.0), float(broadleaf))
		SafeInstances.append(mm, Transform3D(basis, root - Vector3.UP * 0.08), Color.WHITE, custom)
	mm.custom_aabb = AABB(Vector3(-182, -5, -182), Vector3(364, 56, 364))
	return mm


# Profile rings share indexed vertices around the seam. Poles use one vertex and a fan.
class TreeSurface:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uv := PackedVector2Array()
	var indices := PackedInt32Array()
	var previous_count := 0
	var blend_lobes := false

	func ring(center: Vector3, radius: Vector2, normal_scale: Vector3, sides: int, bark: float, phase := 0.0, droop := 0.0) -> void:
		var start := vertices.size()
		var count := 1 if radius == Vector2.ZERO else sides
		for i in range(count):
			var angle := TAU * i / sides + phase
			var spoke := Vector2.from_angle(angle)
			var tip := 0.5 + 0.5 * cos(3.0 * angle + phase)
			var spread := radius * spoke * (1.0 + droop * tip * 0.36)
			vertices.append(center + Vector3(spread.x, -droop * tip, spread.y))
			var normal := (Vector3(spoke.x, 1.0, spoke.y) * normal_scale).normalized()
			if blend_lobes:
				# A little whole-crown curvature softens the joins between deciduous lobes.
				var outer := (vertices[-1] - Vector3.UP * 2.55).normalized()
				normal = normal.lerp(outer, 0.38).normalized()
			normals.append(normal)
			uv.append(Vector2(bark, 0.0))
		if previous_count > 0:
			for i in range(sides):
				var j := (i + 1) % sides
				var a := start - previous_count + i % previous_count
				var b := start - previous_count + j % previous_count
				var c := start + i % count
				var d := start + j % count
				if previous_count > 1:
					indices.append_array(PackedInt32Array([a, b, c]))
				if count > 1:
					indices.append_array(PackedInt32Array([b, d, c]))
		previous_count = count

	func trunk() -> void:
		ring(Vector3.ZERO, Vector2.ONE * 0.15, Vector3(1, 0.04, 1), 8, 1.0)
		ring(Vector3.UP * 2.5, Vector2.ONE * 0.09, Vector3(1, 0.04, 1), 8, 1.0)

	func mesh() -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TEX_UV] = uv
		arrays[Mesh.ARRAY_INDEX] = indices
		var result := ArrayMesh.new()
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return result


static func _build_painterly_tree_mesh() -> ArrayMesh:
	var tree := TreeSurface.new()
	tree.trunk()
	for tier in range(4):
		tree.previous_count = 0
		var center := Vector3.UP * (1.06 + 0.84 * tier)
		var width := 1.35 - tier * 0.23
		var turn := 0.51 * tier
		tree.ring(center + Vector3.UP * 0.18, Vector2.ZERO, Vector3.DOWN, TREE_SIDES, 0.0)
		tree.ring(center, Vector2.ONE * width, Vector3(1, 0.05, 1), TREE_SIDES, 0.0, turn, 0.22)
		tree.ring(center + Vector3.UP * 0.36, Vector2.ONE * width * 0.71, Vector3(1, 0.62, 1), TREE_SIDES, 0.0, turn, 0.10)
		tree.ring(center + Vector3.UP * 0.87, Vector2.ONE * width * 0.36, Vector3(1, 0.76, 1), TREE_SIDES, 0.0, turn)
		tree.ring(center + Vector3.UP * 1.52, Vector2.ZERO, Vector3.UP, TREE_SIDES, 0.0)
	return tree.mesh()


static func _build_broadleaf_mesh() -> ArrayMesh:
	var tree := TreeSurface.new()
	tree.trunk()
	tree.blend_lobes = true
	for lobe in range(6):
		tree.previous_count = 0
		var az := TAU * lobe / 5.0
		var center := Vector3(cos(az) * 0.94, 2.52 + 0.27 * sin(2.0 * az + 0.5), sin(az) * 0.81)
		var radii := Vector3(1.13, 1.26 + 0.20 * cos(az), 1.04)
		if lobe == 5:
			center = Vector3(0.10, 3.42, -0.08)
			radii = Vector3(1.38, 1.29, 1.28)
		for row in range(6):
			var lat := -PI * 0.5 + PI * row / 5.0
			var span := 0.0 if row == 0 or row == 5 else cos(lat)
			var normal := Vector3(span / radii.x, sin(lat) / radii.y + 0.12, span / radii.z)
			tree.ring(center + Vector3.UP * radii.y * sin(lat), Vector2(radii.x, radii.z) * span, normal, 8, 0.0, az)
	return tree.mesh()


static func _build_sea_ring() -> ArrayMesh:
	var segs := 64
	var r_in := 112.0
	var r_out := 365.0
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var indices := PackedInt32Array()
	for i in range(segs + 1):
		var az := TAU * float(i % segs) / float(segs)
		verts.append(Vector3(cos(az) * r_in, -0.17, sin(az) * r_in))
		norms.append(Vector3.UP)
		verts.append(Vector3(cos(az) * r_out, -0.17, sin(az) * r_out))
		norms.append(Vector3.UP)
	for i in range(segs):
		var a := i * 2
		indices.append_array(PackedInt32Array([a, a + 1, a + 3, a, a + 3, a + 2]))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func _vnoise(p: Vector2) -> float:
	var c := Vector2(floorf(p.x), floorf(p.y))
	var f := p - c
	f = f * f * (Vector2.ONE * 3.0 - f * 2.0)
	var a := _h2(c)
	var b := _h2(c + Vector2(1.0, 0.0))
	var d := _h2(c + Vector2(0.0, 1.0))
	var e := _h2(c + Vector2(1.0, 1.0))
	return lerpf(lerpf(a, b, f.x), lerpf(d, e, f.x), f.y)


static func _h2(p: Vector2) -> float:
	return fposmod(sin(p.dot(Vector2(127.1, 311.7))) * 43758.5453, 1.0)
