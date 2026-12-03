extends RefCounted
## Living kinetic & atmospheric FX for placed grand landmarks:
## - Lighthouse: phase-gated sweeping volumetric golden beacon cone (dusk/night)
## - Garden Pavilion: arcing shimmering fountain water jets + concentric basin ripples
## - Amphitheatre: multi-axis counter-rotating celestial armillary rings
## Pure visual presentation; zero State writes or collision modifications.

const SafeInstances = preload("res://scripts/visual/city_creation_safe_instances.gd")

const BEAM_SHADER_CODE := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;

uniform vec3 beam_color : source_color = vec3(1.0, 0.85, 0.50);
uniform float strength = 0.0;

varying float v_t;

void vertex() {
	// CylinderMesh local Y runs from +4.6 (narrow beacon tip) to -4.6 (wide far end).
	v_t = clamp((4.6 - VERTEX.y) / 9.2, 0.0, 1.0);
}

void fragment() {
	float near_fade = smoothstep(0.0, 0.14, v_t);
	float far_fade = pow(clamp(1.0 - v_t, 0.0, 1.0), 2.15) * smoothstep(1.0, 0.72, v_t);
	float edge_soft = pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 1.65);
	float alpha = near_fade * far_fade * edge_soft * strength * 0.34;
	ALBEDO = beam_color * (1.25 + 0.45 * (1.0 - v_t));
	ALPHA = clamp(alpha, 0.0, 0.44);
}
"""

static var _beam_shader: Shader = null
static var _jet_mat: StandardMaterial3D = null
static var _ripple_mat: StandardMaterial3D = null

static func _get_beam_shader() -> Shader:
	if _beam_shader == null:
		_beam_shader = Shader.new()
		_beam_shader.code = BEAM_SHADER_CODE
	return _beam_shader

static func _get_jet_mat() -> StandardMaterial3D:
	if _jet_mat == null:
		_jet_mat = StandardMaterial3D.new()
		_jet_mat.albedo_color = Color(0.86, 0.96, 0.98, 0.72)
		_jet_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_jet_mat.roughness = 0.12
		_jet_mat.emission_enabled = true
		_jet_mat.emission = Color(0.68, 0.92, 0.95)
		_jet_mat.emission_energy_multiplier = 0.22
	return _jet_mat

static func _get_ripple_mat() -> StandardMaterial3D:
	if _ripple_mat == null:
		_ripple_mat = StandardMaterial3D.new()
		_ripple_mat.albedo_color = Color(0.88, 0.97, 0.98, 0.46)
		_ripple_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_ripple_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_ripple_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	return _ripple_mat

static func attach(root: Node3D, blueprint: String, light_phase: int = 0) -> void:
	match blueprint:
		"riverbank":
			_attach_lighthouse_beam(root, light_phase)
		"courtyard":
			_attach_fountain_jets(root)

static func _attach_lighthouse_beam(root: Node3D, light_phase: int) -> void:
	var pivot := Node3D.new()
	pivot.name = "LighthouseBeaconSweeper"
	pivot.position = Vector3(0.0, 4.24, 0.0)
	root.add_child(pivot)
	var mat := ShaderMaterial.new()
	mat.shader = _get_beam_shader()
	var s := 0.92 if light_phase == 2 else (0.38 if light_phase == 1 else 0.0)
	mat.set_shader_parameter("strength", s)
	pivot.set_meta("beam_material", mat)
	pivot.visible = light_phase >= 1
	for dir_sign: float in [-1.0, 1.0]:
		var arm := Node3D.new()
		arm.rotation = Vector3(0.0, 0.0 if dir_sign > 0.0 else PI, 0.0)
		pivot.add_child(arm)
		var cone := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.18
		cyl.bottom_radius = 2.35
		cyl.height = 9.2
		cyl.radial_segments = 18
		cyl.cap_top = false
		cyl.cap_bottom = false
		cone.mesh = cyl
		cone.material_override = mat
		cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# Point cone outward along +Z and angled gently downward toward the river
		cone.rotation = Vector3(-PI * 0.5 + 0.24, 0.0, 0.0)
		cone.position = Vector3(0.0, -1.12, 4.72)
		arm.add_child(cone)

static func _attach_fountain_jets(root: Node3D) -> void:
	var fx := Node3D.new()
	fx.name = "GardenFountainFX"
	root.add_child(fx)
	var mm_inst := MultiMeshInstance3D.new()
	mm_inst.name = "FountainDroplets"
	mm_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sphere := SphereMesh.new()
	sphere.radius = 0.026
	sphere.height = 0.052
	sphere.radial_segments = 6
	sphere.rings = 4
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = sphere
	SafeInstances.initialize(mm, 32)
	mm.custom_aabb = AABB(Vector3(-0.9, 0.4, -0.9), Vector3(1.8, 1.6, 1.8))
	mm_inst.multimesh = mm
	mm_inst.material_override = _get_jet_mat()
	fx.add_child(mm_inst)
	fx.set_meta("droplets", mm_inst)
	var ripples: Array[MeshInstance3D] = []
	for i in range(2):
		var ring := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = 0.48
		torus.outer_radius = 0.51
		torus.rings = 24
		torus.ring_segments = 6
		ring.mesh = torus
		ring.material_override = _get_ripple_mat()
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.position = Vector3(0.0, 0.625, 0.0)
		fx.add_child(ring)
		ripples.append(ring)
	fx.set_meta("ripples", ripples)

static func animate(root: Node3D, time: float, light_phase: int) -> void:
	var sweeper: Node3D = root.get_node_or_null("LighthouseBeaconSweeper")
	if sweeper != null:
		var target := 0.95 if light_phase == 2 else (0.36 if light_phase == 1 else 0.0)
		var mat: ShaderMaterial = sweeper.get_meta("beam_material", null)
		if mat != null:
			var cur := float(sweeper.get_meta("beam_strength", 0.0))
			var next_s := lerpf(cur, target, 0.14)
			sweeper.set_meta("beam_strength", next_s)
			mat.set_shader_parameter("strength", next_s)
			sweeper.visible = next_s > 0.01
		else:
			sweeper.visible = light_phase >= 1
		if sweeper.visible:
			sweeper.rotation.y = time * 0.34
	var orbit: Node3D = root.get_node_or_null("CelestialOrbit")
	if orbit != null:
		orbit.rotation.y = time * 0.14
		var idx := 0
		for child: Node in orbit.get_children():
			if child is Node3D and child.has_meta("ring_axis"):
				var axis: Vector3 = child.get_meta("ring_axis")
				var speed := float(child.get_meta("ring_speed", 0.2))
				var base_rot: Vector3 = child.get_meta("ring_base", Vector3.ZERO)
				child.rotation = base_rot + axis * (time * speed)
				idx += 1
	var fountain: Node3D = root.get_node_or_null("GardenFountainFX")
	if fountain != null:
		var mm_inst: MultiMeshInstance3D = fountain.get_meta("droplets", null)
		if mm_inst != null and mm_inst.multimesh != null:
			var mm := mm_inst.multimesh
			var streams := 8
			var per_stream := 4
			var slot := 0
			for s_idx in range(streams):
				var angle := float(s_idx) * TAU / float(streams) + sin(time * 0.6) * 0.04
				var dx := cos(angle)
				var dz := sin(angle)
				for p_idx in range(per_stream):
					var u := fposmod(time * 0.85 + float(p_idx) / float(per_stream) + float(s_idx) * 0.13, 1.0)
					var r := lerpf(0.04, 0.44, u)
					var y := 1.24 + 0.42 * sin(u * PI) - 0.62 * (u * u)
					var sc := sin(u * PI) * 1.15
					var xf := Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * maxf(0.18, sc)), Vector3(dx * r, maxf(0.62, y), dz * r))
					SafeInstances.safe_set_instance(mm, slot, xf)
					slot += 1
			mm.visible_instance_count = slot
		var ripples: Array = fountain.get_meta("ripples", [])
		for i in range(ripples.size()):
			var ring: MeshInstance3D = ripples[i]
			var u := fposmod(time * 0.45 + float(i) * 0.5, 1.0)
			var scale_xz := lerpf(0.35, 1.05, u)
			ring.scale = Vector3(scale_xz, 1.0, scale_xz)
			ring.visible = u < 0.92
