extends Node3D
## Painterly sky & air atmosphere layer:
## - Starlit night vault: gentle twinkling warm-ivory & pale-sapphire stars above the valley at night
## - Golden-hour / spring sunlit pollen & dust motes drifting softly over streets and meadows
## Pure visual atmosphere; zero State writes; 2 lightweight MultiMeshInstance3D nodes.

const AtmospherePresets = preload("res://scripts/visual/city_creation_atmosphere_presets.gd")
const SafeInstances = preload("res://scripts/visual/city_creation_safe_instances.gd")

const STAR_COUNT := 240
const MOTE_COUNT := 88

const STAR_SHADER_CODE := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;

uniform float visibility = 0.0;
uniform float warm_night = 0.0;

varying vec4 v_custom;

void vertex() {
	v_custom = INSTANCE_CUSTOM;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		vec4(INV_VIEW_MATRIX[0].xyz * length(MODEL_MATRIX[0].xyz), 0.0),
		vec4(INV_VIEW_MATRIX[1].xyz * length(MODEL_MATRIX[1].xyz), 0.0),
		vec4(INV_VIEW_MATRIX[2].xyz * length(MODEL_MATRIX[2].xyz), 0.0),
		MODEL_MATRIX[3]
	);
}

void fragment() {
	vec2 d = UV * 2.0 - 1.0;
	float r2 = dot(d, d);
	if (r2 > 1.0) discard;
	// Deep midnight keeps a hushed, sparser vault; warm starlight unveils dense golden stars.
	float density_gate = smoothstep(mix(0.42, 0.0, warm_night), mix(0.68, 0.14, warm_night), v_custom.r);
	if (density_gate < 0.01) discard;
	float core = exp(-r2 * mix(6.0, 4.6, warm_night));
	float cross_glint = exp(-abs(d.x) * 14.0 - abs(d.y) * 3.0) + exp(-abs(d.y) * 14.0 - abs(d.x) * 3.0);
	float sparkle = cross_glint * 0.24 * warm_night * smoothstep(0.68, 0.96, v_custom.r);
	float twinkle = 0.65 + 0.35 * sin(TIME * (1.1 + v_custom.r * 2.4) + v_custom.g * 6.28318);
	vec3 cool_col = mix(vec3(0.84, 0.91, 1.0), vec3(0.62, 0.78, 1.0), v_custom.b);
	vec3 warm_col = mix(vec3(1.0, 0.90, 0.66), vec3(0.96, 0.88, 0.98), v_custom.b * 0.65);
	vec3 col = mix(cool_col, warm_col, warm_night);
	ALBEDO = col * (mix(1.10, 1.38, warm_night) * twinkle);
	ALPHA = clamp((core + sparkle) * twinkle * visibility * density_gate, 0.0, 1.0);
}
"""

const MOTE_SHADER_CODE := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;

uniform float visibility = 0.0;
uniform vec3 tint_color : source_color = vec3(1.0, 0.88, 0.58);

varying vec4 v_custom;

void vertex() {
	v_custom = INSTANCE_CUSTOM;
	float phase = v_custom.g * 6.28318;
	float speed = 0.32 + v_custom.r * 0.38;
	vec3 drift = vec3(
		sin(TIME * speed + phase) * 0.85,
		sin(TIME * (speed * 0.72) + phase * 1.4) * 0.42,
		cos(TIME * (speed * 0.85) + phase * 0.8) * 0.85
	);
	vec4 world_center = MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0);
	world_center.xyz += drift;
	float sc = length(MODEL_MATRIX[0].xyz) * (0.7 + 0.35 * sin(TIME * 1.3 + phase));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		vec4(INV_VIEW_MATRIX[0].xyz * sc, 0.0),
		vec4(INV_VIEW_MATRIX[1].xyz * sc, 0.0),
		vec4(INV_VIEW_MATRIX[2].xyz * sc, 0.0),
		world_center
	);
}

void fragment() {
	vec2 d = UV * 2.0 - 1.0;
	float r2 = dot(d, d);
	if (r2 > 1.0) discard;
	float glow = smoothstep(1.0, 0.0, r2);
	glow *= glow;
	float pulse = 0.55 + 0.45 * sin(TIME * (0.9 + v_custom.r * 1.4) + v_custom.b * 6.28318);
	ALBEDO = tint_color * 1.15;
	ALPHA = clamp(glow * pulse * visibility * 0.55, 0.0, 0.65);
}
"""

var demo: Node3D
var _stars: MultiMeshInstance3D
var _star_mat: ShaderMaterial
var _motes: MultiMeshInstance3D
var _mote_mat: ShaderMaterial
var _star_vis := 0.0
var _mote_vis := 0.0
var _mote_center := Vector2.INF

static func install(owner: Node3D) -> Node3D:
	var node = load("res://scripts/visual/city_creation_sky_atmosphere.gd").new()
	node.name = "ValleySkyAtmosphere"
	node.demo = owner
	owner.add_child(node)
	owner.set_meta("sky_atmosphere", node)
	return node

func _ready() -> void:
	_build_stars()
	_build_motes()

func _build_stars() -> void:
	_stars = MultiMeshInstance3D.new()
	_stars.name = "NightStarVault"
	_stars.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var quad := QuadMesh.new()
	quad.size = Vector2(4.4, 4.4)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = quad
	SafeInstances.initialize(mm, STAR_COUNT)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261121
	for i in range(STAR_COUNT):
		var az := rng.randf() * TAU
		var elev := lerpf(0.06, 0.45, pow(rng.randf(), 1.15)) if i < 165 else lerpf(0.42, 1.32, rng.randf())
		var dist := rng.randf_range(405.0, 460.0)
		var pos := Vector3(cos(az) * cos(elev) * dist, sin(elev) * dist + 6.0, sin(az) * cos(elev) * dist)
		var sc := rng.randf_range(0.68, 1.55)
		SafeInstances.append(
			mm,
			Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * sc), pos),
			Color.WHITE,
			Color(rng.randf(), rng.randf(), rng.randf(), 1.0)
		)
	mm.custom_aabb = AABB(Vector3(-490.0, -10.0, -490.0), Vector3(980.0, 520.0, 980.0))
	_stars.multimesh = mm
	var shader := Shader.new()
	shader.code = STAR_SHADER_CODE
	_star_mat = ShaderMaterial.new()
	_star_mat.shader = shader
	_star_mat.set_shader_parameter("visibility", 0.0)
	_stars.material_override = _star_mat
	_stars.visible = false
	add_child(_stars)

func _build_motes() -> void:
	_motes = MultiMeshInstance3D.new()
	_motes.name = "GoldenAirMotes"
	_motes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var quad := QuadMesh.new()
	quad.size = Vector2(0.14, 0.14)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = quad
	SafeInstances.initialize(mm, MOTE_COUNT)
	_motes.multimesh = mm
	var shader := Shader.new()
	shader.code = MOTE_SHADER_CODE
	_mote_mat = ShaderMaterial.new()
	_mote_mat.shader = shader
	_mote_mat.set_shader_parameter("visibility", 0.0)
	_motes.material_override = _mote_mat
	_motes.visible = false
	add_child(_motes)

func _repopulate_motes(center: Vector2) -> void:
	var mm := _motes.multimesh
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([center.snapped(Vector2.ONE * 6.0), 7741])
	for i in range(MOTE_COUNT):
		var off := Vector2(rng.randf_range(-20.0, 20.0), rng.randf_range(-20.0, 20.0))
		var wp := center + off
		var gy := 0.0
		if demo != null and demo.state != null:
			gy = float(demo.state.ground_height(wp))
		var pos := Vector3(wp.x, gy + rng.randf_range(0.9, 5.4), wp.y)
		var sc := rng.randf_range(0.65, 1.35)
		SafeInstances.safe_set_instance(mm, i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * sc), pos))
		mm.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), rng.randf(), 1.0))
	mm.visible_instance_count = MOTE_COUNT
	mm.custom_aabb = AABB(Vector3(center.x - 24.0, -4.0, center.y - 24.0), Vector3(48.0, 24.0, 48.0))

func _process(delta: float) -> void:
	if demo == null or demo.state == null:
		return
	var phase := int(demo.light_phase)
	var preset_id := AtmospherePresets.active_id(demo)
	var cfg: Dictionary = AtmospherePresets.spec(preset_id)
	var focus_xz := Vector2(demo.focus.x, demo.focus.z)
	_stars.position = Vector3(focus_xz.x, 0.0, focus_xz.y)
	var target_stars := float(cfg.get("star_strength", 0.92 if phase == 2 else (0.14 if phase == 1 else 0.0)))
	_star_vis = lerpf(_star_vis, target_stars, clampf(delta * 2.5, 0.0, 1.0))
	_star_mat.set_shader_parameter("visibility", _star_vis)
	_star_mat.set_shader_parameter("warm_night", float(cfg.get("warm_night", 0.0)))
	_stars.visible = _star_vis > 0.01

	var weather := str(demo.state.microclimate)
	var default_motes := 0.85 if phase == 1 else (0.52 if phase == 2 else (0.34 if weather == "spring_breeze" else 0.16))
	var target_motes := float(cfg.get("mote_strength", default_motes))
	if weather == "sun_shower":
		target_motes *= 0.25
	_mote_vis = lerpf(_mote_vis, target_motes, clampf(delta * 2.2, 0.0, 1.0))
	var default_tint := Color(1.0, 0.84, 0.48) if phase == 1 else (Color(0.98, 0.92, 0.56) if phase == 2 else Color(1.0, 0.96, 0.82))
	var tint: Color = cfg.get("mote_tint", default_tint)
	_mote_mat.set_shader_parameter("visibility", _mote_vis)
	_mote_mat.set_shader_parameter("tint_color", Vector3(tint.r, tint.g, tint.b))
	_motes.visible = _mote_vis > 0.01
	if _motes.visible and (_mote_center == Vector2.INF or _mote_center.distance_squared_to(focus_xz) > 64.0):
		_mote_center = focus_xz.snapped(Vector2.ONE * 6.0)
		_repopulate_motes(_mote_center)
