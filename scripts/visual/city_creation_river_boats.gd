extends Node3D
## Living River Boats ("河湾扁舟"): handcrafted miniature wooden punts & paper-sail skiffs
## gliding peacefully along the real river centerline with warm dusk/night bow lanterns.
## Pure visual atmosphere; zero State writes.
const Terrain = preload("res://scripts/world/city_creation_terrain.gd")
const ArtisanTextures = preload("res://scripts/visual/city_creation_artisan_textures.gd")

const MAX_BOATS := 4
const Z_MIN := -30.0
const Z_MAX := 30.0

const WAKE_SHADER_CODE := """
shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled;

uniform vec3 foam_color : source_color = vec3(0.92, 0.96, 0.95);
uniform float night_dim = 0.0;

void fragment() {
	float v = clamp(1.0 - UV.y, 0.0, 1.0); // 0 near stern (+Z), 1 far tail (-Z)
	float u = abs(UV.x * 2.0 - 1.0); // 0 center, 1 outer edge
	// V-shaped chevron ridges expanding backward from stern
	float ridge_center = mix(0.24, 0.84, v);
	float v_arm = exp(-pow((u - ridge_center) / (0.14 + 0.12 * v), 2.0));
	float inner_ripple = exp(-pow((u - ridge_center * 0.48) / 0.16, 2.0)) * 0.45;
	float wave_pulse = 0.68 + 0.32 * sin(v * 18.0 - TIME * 4.4);
	float tail_fade = smoothstep(0.0, 0.12, v) * pow(1.0 - v, 1.35);
	float alpha = (v_arm + inner_ripple) * wave_pulse * tail_fade * mix(0.56, 0.30, night_dim);
	ALBEDO = mix(foam_color, vec3(0.68, 0.82, 0.88), night_dim);
	ALPHA = clamp(alpha, 0.0, 0.58);
}
"""

const BOW_GLOW_SHADER_CODE := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;

uniform float strength = 0.0;

void fragment() {
	vec2 d = UV * 2.0 - 1.0;
	float ripple = 0.85 + 0.15 * sin(d.y * 14.0 - TIME * 3.8 + d.x * 5.0);
	float r2 = dot(d * vec2(1.15, 0.78), d * vec2(1.15, 0.78));
	float glow = exp(-r2 * 4.2) * ripple;
	ALBEDO = vec3(1.0, 0.76, 0.36);
	ALPHA = clamp(glow * strength * 0.42, 0.0, 0.50);
}
"""

var demo: Node3D
var _boats: Array[Dictionary] = []
var _lamp_mats: Array[StandardMaterial3D] = []
var _wake_mat: ShaderMaterial
var _bow_glow_mat: ShaderMaterial
var _wake_dim := 0.0
var _bow_glow_s := 0.0
var _active_count := 1
var _stamp: Array = []
var _flash_boost := 0.0

func nearest_boat_point(pt: Vector2, max_dist: float = 1.25) -> Variant:
	var best_d := max_dist
	var best_p: Variant = null
	for i in range(mini(_active_count, _boats.size())):
		var bnode: Node3D = _boats[i].get("node", null)
		if is_instance_valid(bnode) and bnode.visible:
			var bp := Vector2(bnode.global_position.x, bnode.global_position.z)
			var d := bp.distance_to(pt)
			if d < best_d:
				best_d = d
				best_p = bp
	return best_p

func pulse_lanterns() -> void:
	_flash_boost = 1.0

static func install(owner: Node3D) -> Node3D:
	var node = load("res://scripts/visual/city_creation_river_boats.gd").new()
	node.name = "LivingRiverBoats"
	node.demo = owner
	owner.add_child(node)
	owner.set_meta("river_boats", node)
	return node

func _make_mat(col: Color, rough: float = 0.86, emission_col: Color = Color.BLACK) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	if emission_col != Color.BLACK:
		m.emission_enabled = true
		m.emission = emission_col
		m.emission_energy_multiplier = 0.0
	return m

func _build_boat_mesh(index: int) -> Node3D:
	var root := Node3D.new()
	root.name = "RiverBoat_%d" % index
	var hull_colors := [Color("8c5a37"), Color("7a5036"), Color("996843"), Color("6e4b34")]
	var trim_colors := [Color("593822"), Color("4a3222"), Color("634029"), Color("4a3324")]
	var sail_colors := [Color("f6eedb"), Color("efe2c6"), Color("dce7e4"), Color("f4dec2")]
	var hull_mat := _make_mat(hull_colors[index % hull_colors.size()], 0.86)
	var wood_tex: Texture2D = ArtisanTextures.get_texture("timber")
	if wood_tex != null:
		hull_mat.albedo_texture = wood_tex
		hull_mat.uv1_scale = Vector3(1.8, 1.8, 1.8)
	var trim_mat := _make_mat(trim_colors[index % trim_colors.size()], 0.88)
	var sail_mat := _make_mat(sail_colors[index % sail_colors.size()], 0.94)
	var linen_tex: Texture2D = ArtisanTextures.get_texture("linen")
	if linen_tex != null:
		sail_mat.albedo_texture = linen_tex
		sail_mat.uv1_scale = Vector3(2.4, 2.4, 2.4)
	sail_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var lamp_mat := _make_mat(Color("ffdf96"), 0.35, Color("ffb84d"))
	_lamp_mats.append(lamp_mat)

	# Tapered wooden hull (center body + pointed bow + tapered stern)
	var body := MeshInstance3D.new()
	var body_box := BoxMesh.new()
	body_box.size = Vector3(0.54, 0.22, 1.15)
	body.mesh = body_box
	body.material_override = hull_mat
	body.position = Vector3(0.0, 0.10, 0.0)
	root.add_child(body)

	var bow := MeshInstance3D.new()
	var bow_prism := PrismMesh.new()
	bow_prism.size = Vector3(0.50, 0.44, 0.22)
	bow.mesh = bow_prism
	bow.material_override = hull_mat
	bow.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	bow.position = Vector3(0.0, 0.11, 0.78)
	root.add_child(bow)

	var stern := MeshInstance3D.new()
	var stern_prism := PrismMesh.new()
	stern_prism.size = Vector3(0.46, 0.34, 0.20)
	stern.mesh = stern_prism
	stern.material_override = hull_mat
	stern.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
	stern.position = Vector3(0.0, 0.11, -0.72)
	root.add_child(stern)

	# Interior deck benches
	for bench_z: float in [-0.24, 0.24]:
		var bench := MeshInstance3D.new()
		var bench_box := BoxMesh.new()
		bench_box.size = Vector3(0.46, 0.05, 0.16)
		bench.mesh = bench_box
		bench.material_override = trim_mat
		bench.position = Vector3(0.0, 0.22, bench_z)
		root.add_child(bench)

	# Alternating low canopy punt vs slender linen-sail skiff (both low enough for stone bridges)
	if index % 2 == 0:
		var mast := MeshInstance3D.new()
		var mast_cyl := CylinderMesh.new()
		mast_cyl.top_radius = 0.018
		mast_cyl.bottom_radius = 0.025
		mast_cyl.height = 0.92
		mast_cyl.radial_segments = 6
		mast.mesh = mast_cyl
		mast.material_override = trim_mat
		mast.position = Vector3(0.0, 0.62, 0.08)
		root.add_child(mast)

		var sail := MeshInstance3D.new()
		var sail_mesh := PrismMesh.new()
		sail_mesh.left_to_right = 0.15
		sail_mesh.size = Vector3(0.56, 0.74, 0.025)
		sail.mesh = sail_mesh
		sail.material_override = sail_mat
		sail.rotation = Vector3(0.0, PI * 0.5 + 0.18, 0.0)
		sail.position = Vector3(0.04, 0.68, -0.14)
		root.add_child(sail)
	else:
		var canopy := MeshInstance3D.new()
		var canopy_cyl := CylinderMesh.new()
		canopy_cyl.top_radius = 0.28
		canopy_cyl.bottom_radius = 0.28
		canopy_cyl.height = 0.62
		canopy_cyl.radial_segments = 8
		canopy.mesh = canopy_cyl
		canopy.material_override = sail_mat
		canopy.rotation = Vector3(PI * 0.5, 0.0, 0.0)
		canopy.scale = Vector3(1.0, 1.0, 0.58)
		canopy.position = Vector3(0.0, 0.34, -0.06)
		root.add_child(canopy)
		# Delicate bamboo canopy ribs for miniature handcrafted punt silhouette
		for rib_z: float in [-0.30, -0.06, 0.18]:
			var rib := MeshInstance3D.new()
			var rib_cyl := CylinderMesh.new()
			rib_cyl.top_radius = 0.292
			rib_cyl.bottom_radius = 0.292
			rib_cyl.height = 0.035
			rib_cyl.radial_segments = 8
			rib.mesh = rib_cyl
			rib.material_override = trim_mat
			rib.rotation = Vector3(PI * 0.5, 0.0, 0.0)
			rib.scale = Vector3(1.0, 1.0, 0.59)
			rib.position = Vector3(0.0, 0.34, rib_z)
			root.add_child(rib)

	# Stern wooden rudder & tiller
	var rudder := MeshInstance3D.new()
	var rudder_box := BoxMesh.new()
	rudder_box.size = Vector3(0.035, 0.20, 0.24)
	rudder.mesh = rudder_box
	rudder.material_override = trim_mat
	rudder.position = Vector3(0.0, 0.16, -0.86)
	root.add_child(rudder)

	# Delicate brass-toned lantern pole & warm bow paper lantern with cap
	var lamp_rod := MeshInstance3D.new()
	var rod_cyl := CylinderMesh.new()
	rod_cyl.top_radius = 0.010
	rod_cyl.bottom_radius = 0.012
	rod_cyl.height = 0.24
	rod_cyl.radial_segments = 6
	lamp_rod.mesh = rod_cyl
	lamp_rod.material_override = trim_mat
	lamp_rod.position = Vector3(0.0, 0.26, 0.56)
	lamp_rod.rotation = Vector3(0.28, 0.0, 0.0)
	root.add_child(lamp_rod)

	var lamp := MeshInstance3D.new()
	var lamp_cyl := CylinderMesh.new()
	lamp_cyl.top_radius = 0.056
	lamp_cyl.bottom_radius = 0.044
	lamp_cyl.height = 0.115
	lamp_cyl.radial_segments = 8
	lamp.mesh = lamp_cyl
	lamp.material_override = lamp_mat
	lamp.position = Vector3(0.0, 0.31, 0.63)
	root.add_child(lamp)

	var lamp_cap := MeshInstance3D.new()
	var cap_cyl := CylinderMesh.new()
	cap_cyl.top_radius = 0.020
	cap_cyl.bottom_radius = 0.068
	cap_cyl.height = 0.032
	cap_cyl.radial_segments = 8
	lamp_cap.mesh = cap_cyl
	lamp_cap.material_override = trim_mat
	lamp_cap.position = Vector3(0.0, 0.38, 0.63)
	root.add_child(lamp_cap)

	# Trailing V-shaped surface water wake
	var wake := MeshInstance3D.new()
	wake.name = "BoatWake"
	var wake_plane := PlaneMesh.new()
	wake_plane.size = Vector2(1.55, 2.55)
	wake.mesh = wake_plane
	wake.material_override = _wake_mat
	wake.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	wake.position = Vector3(0.0, 0.016, -1.86)
	root.add_child(wake)

	# Dusk/night warm golden bow-lantern water reflection shimmer
	var bow_glow := MeshInstance3D.new()
	bow_glow.name = "BowWaterGlow"
	var glow_plane := PlaneMesh.new()
	glow_plane.size = Vector2(1.05, 1.35)
	bow_glow.mesh = glow_plane
	bow_glow.material_override = _bow_glow_mat
	bow_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bow_glow.position = Vector3(0.0, 0.018, 0.68)
	root.add_child(bow_glow)

	return root

func _ready() -> void:
	var wake_shader := Shader.new()
	wake_shader.code = WAKE_SHADER_CODE
	_wake_mat = ShaderMaterial.new()
	_wake_mat.shader = wake_shader
	var glow_shader := Shader.new()
	glow_shader.code = BOW_GLOW_SHADER_CODE
	_bow_glow_mat = ShaderMaterial.new()
	_bow_glow_mat.shader = glow_shader
	var starts := [-14.0, 4.0, -24.0, 16.0]
	var dirs := [1.0, -1.0, 1.0, -1.0]
	var lanes := [-0.55, 0.62, 0.22, -0.78]
	var speeds := [0.68, 0.56, 0.74, 0.60]
	for i in range(MAX_BOATS):
		var node := _build_boat_mesh(i)
		add_child(node)
		_boats.append({
			"node": node,
			"z": starts[i],
			"dir": dirs[i],
			"lane": lanes[i],
			"speed": speeds[i],
			"phase": float(i) * 1.85,
		})

func _refresh_count() -> void:
	if demo == null or demo.state == null:
		return
	var city: RefCounted = demo.state
	var key := [city.get_instance_id(), city._wish_epoch, city.houses.size(), city.roads.size()]
	if key == _stamp:
		return
	_stamp = key
	var score: int = city.houses.size()
	for road: Dictionary in city.roads:
		if bool(road.get("bridge", false)):
			score += 3
	score += int(city.waters.size()) * 2 + int(city.placed_landmarks.size()) * 2
	_active_count = clampi(1 + int(score / 4), 1, MAX_BOATS)

func _process(delta: float) -> void:
	if demo == null or demo.state == null:
		return
	if demo.edit_pending() or demo._edit_ui_pending or (demo.gallery != null and demo.gallery.busy):
		return
	_refresh_count()
	var city: RefCounted = demo.state
	var t := float(Time.get_ticks_msec()) * 0.001
	_flash_boost = maxf(0.0, _flash_boost - delta * 1.4)
	var target_glow := (2.4 if demo.light_phase == 2 else (1.35 if demo.light_phase == 1 else 0.05)) + _flash_boost * 1.8
	for m: StandardMaterial3D in _lamp_mats:
		m.emission_energy_multiplier = lerpf(m.emission_energy_multiplier, target_glow, clampf(delta * 5.0, 0.0, 1.0))
	if _wake_mat != null:
		var target_dim := 1.0 if demo.light_phase == 2 else (0.35 if demo.light_phase == 1 else 0.0)
		_wake_dim = lerpf(_wake_dim, target_dim, clampf(delta * 3.0, 0.0, 1.0))
		_wake_mat.set_shader_parameter("night_dim", _wake_dim)
	if _bow_glow_mat != null:
		var target_s := 1.0 if demo.light_phase == 2 else (0.55 if demo.light_phase == 1 else 0.0)
		_bow_glow_s = lerpf(_bow_glow_s, target_s, clampf(delta * 3.0, 0.0, 1.0))
		_bow_glow_mat.set_shader_parameter("strength", _bow_glow_s)
	for i in range(_boats.size()):
		var b: Dictionary = _boats[i]
		var node: Node3D = b.node
		var active := i < _active_count
		node.visible = active
		if not active:
			continue
		var z := float(b.z) + float(b.dir) * float(b.speed) * delta
		if z > Z_MAX:
			z = Z_MIN
		elif z < Z_MIN:
			z = Z_MAX
		b.z = z
		var look_z := z + float(b.dir) * 0.9
		var sway := sin(t * 0.55 + float(b.phase)) * 0.24
		var x := float(city.river_x(z)) + float(b.lane) + sway
		var next_x := float(city.river_x(look_z)) + float(b.lane) + sway
		var yaw := atan2(next_x - x, look_z - z)
		var bob := sin(t * 2.1 + float(b.phase)) * 0.022
		var roll := sin(t * 1.45 + float(b.phase) * 1.3) * 0.045
		var pitch := cos(t * 1.85 + float(b.phase)) * 0.028
		# Soft scale-in/out near distant valley edges so wrapping is invisible
		var edge_fade := clampf((Z_MAX - absf(z)) / 3.5, 0.0, 1.0)
		var sc := lerpf(0.01, 1.0, smoothstep(0.0, 1.0, edge_fade))
		node.position = Vector3(x, Terrain.WATER_LEVEL + 0.01 + bob, z)
		node.basis = (Basis(Vector3.UP, yaw) * Basis(Vector3.FORWARD, roll) * Basis(Vector3.RIGHT, pitch)).scaled(Vector3.ONE * sc)
