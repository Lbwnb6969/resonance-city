extends Node3D
## Painterly Valley Atmospheric Phenomena:
## 1) Sun-Shower Watercolor Rainbow: delicate pastel rainbow arc spanning the distant sky during sun_shower
## 2) River Valley Mist Ribbons: soft translucent mist veils drifting lazily over the river at dusk/night/rain
## Pure visual atmosphere; zero State writes; 2 lightweight render objects.

const Terrain = preload("res://scripts/world/city_creation_terrain.gd")
const SafeInstances = preload("res://scripts/visual/city_creation_safe_instances.gd")

const MIST_COUNT := 16

const RAINBOW_SHADER_CODE := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;

uniform float strength = 0.0;

void fragment() {
	// UV.x runs 0..1 along the arch; UV.y runs 0..1 across radial band thickness (outer -> inner)
	float along = sin(clamp(UV.x, 0.0, 1.0) * 3.14159265);
	float arch_fade = pow(max(along, 0.0), 1.35);
	float band = clamp(UV.y, 0.0, 1.0);
	float band_env = smoothstep(0.02, 0.24, band) * smoothstep(0.98, 0.72, band);

	// Soft painterly watercolor spectrum (warm coral -> amber -> sage -> sky -> lavender)
	vec3 c0 = vec3(0.98, 0.62, 0.56);
	vec3 c1 = vec3(0.99, 0.84, 0.54);
	vec3 c2 = vec3(0.66, 0.90, 0.68);
	vec3 c3 = vec3(0.56, 0.80, 0.96);
	vec3 c4 = vec3(0.76, 0.66, 0.95);
	vec3 col = mix(c0, c1, smoothstep(0.08, 0.30, band));
	col = mix(col, c2, smoothstep(0.30, 0.52, band));
	col = mix(col, c3, smoothstep(0.52, 0.74, band));
	col = mix(col, c4, smoothstep(0.74, 0.92, band));

	ALBEDO = col * 1.08;
	ALPHA = clamp(arch_fade * band_env * strength * 0.26, 0.0, 0.30);
}
"""

const MIST_SHADER_CODE := """
shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled;

uniform float strength = 0.0;
uniform vec3 mist_color : source_color = vec3(0.92, 0.86, 0.78);

varying vec4 v_custom;

void vertex() {
	v_custom = INSTANCE_CUSTOM;
	float drift_z = sin(TIME * (0.14 + v_custom.r * 0.10) + v_custom.g * 6.28318) * 1.4;
	float drift_x = cos(TIME * (0.11 + v_custom.r * 0.08) + v_custom.b * 6.28318) * 0.35;
	VERTEX.x += drift_x;
	VERTEX.z += drift_z;
}

void fragment() {
	vec2 d = UV * 2.0 - 1.0;
	float r2 = dot(d * vec2(1.0, 0.85), d * vec2(1.0, 0.85));
	if (r2 > 1.0) discard;
	float wisp = 0.72 + 0.28 * sin(UV.x * 7.5 + TIME * 0.45 + v_custom.g * 6.28318) * cos(UV.y * 5.2 - TIME * 0.32);
	float soft = pow(max(1.0 - r2, 0.0), 2.15) * wisp;
	ALBEDO = mist_color;
	ALPHA = clamp(soft * strength * 0.18, 0.0, 0.22);
}
"""

var demo: Node3D
var _rainbow: MeshInstance3D
var _rainbow_mat: ShaderMaterial
var _rainbow_s := 0.0
var _mist: MultiMeshInstance3D
var _mist_mat: ShaderMaterial
var _mist_s := 0.0
var _mist_stamp: Array = []

static func install(owner: Node3D) -> Node3D:
	var node = load("res://scripts/visual/city_creation_valley_phenomena.gd").new()
	node.name = "ValleyPhenomena"
	node.demo = owner
	owner.add_child(node)
	owner.set_meta("valley_phenomena", node)
	return node

func _ready() -> void:
	_build_rainbow()
	_build_mist()

func _build_rainbow() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 36
	var r_outer := 30.0
	var r_inner := 25.2
	for i in range(segs):
		var u0 := float(i) / float(segs)
		var u1 := float(i + 1) / float(segs)
		var a0 := lerpf(0.08 * PI, 0.92 * PI, u0)
		var a1 := lerpf(0.08 * PI, 0.92 * PI, u1)
		var o0 := Vector3(cos(a0) * r_outer, sin(a0) * r_outer * 0.52, 0.0)
		var i0 := Vector3(cos(a0) * r_inner, sin(a0) * r_inner * 0.52, 0.0)
		var o1 := Vector3(cos(a1) * r_outer, sin(a1) * r_outer * 0.52, 0.0)
		var i1 := Vector3(cos(a1) * r_inner, sin(a1) * r_inner * 0.52, 0.0)
		for tri: Array in [[o0, Vector2(u0, 0.0)], [i0, Vector2(u0, 1.0)], [o1, Vector2(u1, 0.0)],
				[i0, Vector2(u0, 1.0)], [i1, Vector2(u1, 1.0)], [o1, Vector2(u1, 0.0)]]:
			st.set_uv(tri[1])
			st.add_vertex(tri[0])
	_rainbow = MeshInstance3D.new()
	_rainbow.name = "SunShowerRainbow"
	_rainbow.mesh = st.commit()
	_rainbow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var shader := Shader.new()
	shader.code = RAINBOW_SHADER_CODE
	_rainbow_mat = ShaderMaterial.new()
	_rainbow_mat.shader = shader
	_rainbow_mat.set_shader_parameter("strength", 0.0)
	_rainbow.material_override = _rainbow_mat
	_rainbow.visible = false
	add_child(_rainbow)

func _build_mist() -> void:
	_mist = MultiMeshInstance3D.new()
	_mist.name = "RiverMistRibbons"
	_mist.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var plane := PlaneMesh.new()
	plane.size = Vector2(3.8, 7.2)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = plane
	SafeInstances.initialize(mm, MIST_COUNT)
	_mist.multimesh = mm
	var shader := Shader.new()
	shader.code = MIST_SHADER_CODE
	_mist_mat = ShaderMaterial.new()
	_mist_mat.shader = shader
	_mist_mat.set_shader_parameter("strength", 0.0)
	_mist.material_override = _mist_mat
	_mist.visible = false
	add_child(_mist)

func _refresh_mist(city: RefCounted) -> void:
	var mm := _mist.multimesh
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([city.get_instance_id(), 9403])
	for i in range(MIST_COUNT):
		var z := lerpf(-28.0, 28.0, (float(i) + 0.5) / float(MIST_COUNT))
		var rx := float(city.river_x(z))
		var next_rx := float(city.river_x(z + 1.5))
		var yaw := atan2(next_rx - rx, 1.5)
		var pos := Vector3(rx + rng.randf_range(-0.65, 0.65), Terrain.WATER_LEVEL + rng.randf_range(0.14, 0.34), z)
		var sc := Vector3(rng.randf_range(0.85, 1.30), 1.0, rng.randf_range(0.85, 1.35))
		SafeInstances.safe_set_instance(mm, i, Transform3D(Basis(Vector3.UP, yaw).scaled(sc), pos))
		mm.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), rng.randf(), 1.0))
	mm.visible_instance_count = MIST_COUNT
	mm.custom_aabb = AABB(Vector3(-25.0, -2.0, -35.0), Vector3(50.0, 8.0, 70.0))

func _process(delta: float) -> void:
	if demo == null or demo.state == null:
		return
	var city: RefCounted = demo.state
	var weather := str(city.microclimate)
	var phase := int(demo.light_phase)

	# Sun-shower rainbow gently appears opposite the camera view across the distant valley sky
	var target_rb := 1.0 if weather == "sun_shower" and phase <= 1 else 0.0
	_rainbow_s = lerpf(_rainbow_s, target_rb, clampf(delta * 2.4, 0.0, 1.0))
	_rainbow_mat.set_shader_parameter("strength", _rainbow_s)
	_rainbow.visible = _rainbow_s > 0.01
	if _rainbow.visible and demo.camera != null:
		var fwd: Vector3 = -demo.camera.global_basis.z
		var horiz := Vector3(fwd.x, 0.0, fwd.z)
		if horiz.length_squared() < 0.001:
			horiz = Vector3(0.0, 0.0, -1.0)
		horiz = horiz.normalized()
		_rainbow.position = Vector3(demo.focus.x, -4.0, demo.focus.z) + horiz * 44.0
		_rainbow.rotation = Vector3(0.0, atan2(-horiz.x, -horiz.z), 0.0)

	# Soft river valley mist hugs the turquoise stream at dusk, starlit night & rain
	var stamp := [city.get_instance_id(), city.biome_seed]
	if stamp != _mist_stamp:
		_mist_stamp = stamp
		_refresh_mist(city)
	var target_mist := 0.92 if weather == "sun_shower" else (0.78 if phase == 1 else (0.68 if phase == 2 else 0.14))
	_mist_s = lerpf(_mist_s, target_mist, clampf(delta * 2.2, 0.0, 1.0))
	_mist_mat.set_shader_parameter("strength", _mist_s)
	var tint := Color("f7dcc4") if phase == 1 else (Color("6f90b4") if phase == 2 else Color("eaf4f0"))
	_mist_mat.set_shader_parameter("mist_color", Vector3(tint.r, tint.g, tint.b))
	_mist.visible = _mist_s > 0.01
