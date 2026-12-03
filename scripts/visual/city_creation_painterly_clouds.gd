extends Node3D
## Painterly Sky Clouds & Starlit Moon ("天幕浮云与明月") for Perspective Views:
## - Layered watercolor cumulus clouds drifting gently above the valley ridge
## - Preset-tuned luminous high moon (cool silver in deep_midnight, golden halo in warm_starlight)
## Pure visual atmosphere; zero State writes; 2 lightweight render nodes.

const SafeInstances = preload("res://scripts/visual/city_creation_safe_instances.gd")
const CLOUD_PUFFS := 48

const CLOUD_SHADER_CODE := """
shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, fog_disabled;

uniform vec3 top_color : source_color = vec3(0.96, 0.97, 0.96);
uniform vec3 shade_color : source_color = vec3(0.76, 0.85, 0.92);
uniform vec3 rim_color : source_color = vec3(0.99, 0.98, 0.94);
uniform float opacity = 0.50;
uniform float lift = 1.38;
uniform vec2 orbit_center;

varying vec4 v_custom;

void vertex() {
	v_custom = INSTANCE_CUSTOM;
	// Orbital azimuth drift keeps clouds strictly on the distant sky dome (never passing through camera).
	vec4 local_c = MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0);
	float omega = 0.0017 * TIME;
	float cs = cos(omega);
	float sn = sin(omega);
	vec2 rel = local_c.xz - orbit_center;
	vec4 center = vec4(
		orbit_center.x + rel.x * cs - rel.y * sn,
		local_c.y + sin(TIME * 0.22 + v_custom.b * 6.28318) * 0.65,
		orbit_center.y + rel.x * sn + rel.y * cs,
		1.0
	);
	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);
	vec3 cam_right = INV_VIEW_MATRIX[0].xyz;
	vec3 cam_up = INV_VIEW_MATRIX[1].xyz;
	vec3 cam_fwd = INV_VIEW_MATRIX[2].xyz;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(cam_right * sx, 0.0), vec4(cam_up * sy, 0.0), vec4(cam_fwd * sx, 0.0), center);
}

float billow(vec2 p, vec2 center, vec2 radii) {
	return 1.0 - length((p - center) / radii);
}

void fragment() {
	vec2 p = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y * 2.0);
	vec2 seed = v_custom.gb * 6.28318;
	vec2 brush = p * vec2(9.0, 5.0) + seed;
	float wash = sin(brush.x + sin(brush.y)) * cos(brush.y);
	float fleck = sin(brush.x * 2.3 - brush.y) * cos(brush.y * 2.1 + seed.x);
	p.y += 0.057 * wash + 0.023 * fleck;
	float peak_x = mix(-0.34, 0.34, v_custom.r);
	float crown = billow(p, vec2(peak_x, 0.13), vec2(0.32 + 0.12 * v_custom.a, 0.42 + 0.27 * v_custom.g));
	float left = billow(p, vec2(-0.48, -0.17 + 0.21 * v_custom.b), vec2(0.31 + 0.08 * v_custom.g, 0.29 + 0.18 * v_custom.a));
	float right = billow(p, vec2(0.48, -0.14 + 0.15 * v_custom.a), vec2(0.33 + 0.08 * v_custom.b, 0.26 + 0.24 * v_custom.r));
	float base = billow(p, vec2(-0.08 * peak_x, -0.21), vec2(0.73, 0.27 + 0.15 * v_custom.b));
	float body = max(max(crown, base), max(left, right));
	float edge = smoothstep(-0.08, 0.17, body);
	if (edge < 0.01) discard;
	float shade_t = smoothstep(-0.40, 0.45, p.y - 0.12 * p.x + body * 0.22 + wash * 0.045);
	float rim = (1.0 - smoothstep(0.06, 0.34, body)) * shade_t;
	vec3 col = mix(mix(shade_color, top_color, shade_t), rim_color, rim * 0.80);
	ALBEDO = col * lift;
	ALPHA = clamp(edge * opacity * (0.68 + 0.32 * v_custom.a), 0.0, 0.72);
}
"""

const MOON_SHADER_CODE := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;

uniform float visibility = 0.0;
uniform vec3 disc_color : source_color = vec3(0.95, 0.96, 0.98);
uniform vec3 halo_color : source_color = vec3(0.52, 0.70, 0.96);
uniform float halo_strength = 1.0;

void vertex() {
	float sc = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		vec4(INV_VIEW_MATRIX[0].xyz * sc, 0.0),
		vec4(INV_VIEW_MATRIX[1].xyz * sc, 0.0),
		vec4(INV_VIEW_MATRIX[2].xyz * sc, 0.0),
		MODEL_MATRIX[3]
	);
}

void fragment() {
	vec2 d = UV * 2.0 - 1.0;
	float r = length(d);
	if (r > 1.0) discard;
	float disc = 1.0 - smoothstep(0.165, 0.195, r);
	float maria = 0.85 + 0.15 * sin(d.x * 23.0 + 1.3) * cos(d.y * 20.0 - 0.7) * (0.65 + 0.35 * sin((d.x + d.y) * 14.0));
	float limb = 0.86 + 0.14 * clamp(1.0 - (r / 0.195) * (r / 0.195), 0.0, 1.0);
	float inner_halo = exp(-r * r * 12.0) * 0.34 * halo_strength;
	float mid_corona = exp(-r * r * 4.2) * 0.14 * halo_strength;
	float outer_halo = exp(-r * r * 1.8) * 0.05 * halo_strength;
	vec3 col = disc_color * maria * limb * 1.35 * disc + halo_color * (inner_halo + mid_corona + outer_halo) * 1.15;
	ALBEDO = col;
	ALPHA = clamp((disc * 0.96 + inner_halo + mid_corona + outer_halo) * visibility, 0.0, 0.98);
}
"""

var demo: Node3D
var _clouds: MultiMeshInstance3D
var _cloud_mat: ShaderMaterial
var _moon: MeshInstance3D
var _moon_mat: ShaderMaterial
var _cur_top := Color("f2f4ef")
var _cur_shade := Color("bdd4e2")
var _cur_rim := Color("f8f5ec")
var _cur_opacity := 0.46
var _cur_lift := 1.38
var _moon_vis := 0.0
var _cur_moon_disc := Color("eef4ff")
var _cur_moon_halo := Color("587ec0")
var _cur_moon_halo_s := 0.85


static func install(owner: Node3D) -> Node3D:
	var node = load("res://scripts/visual/city_creation_painterly_clouds.gd").new()
	node.name = "PainterlySkyClouds"
	node.demo = owner
	owner.add_child(node)
	owner.set_meta("painterly_clouds", node)
	return node


func _ready() -> void:
	_build_clouds()
	_build_moon()


func _build_clouds() -> void:
	_clouds = MultiMeshInstance3D.new()
	_clouds.name = "WatercolorCloudLayer"
	_clouds.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var quad := QuadMesh.new()
	quad.size = Vector2(58.0, 28.0)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = quad
	SafeInstances.initialize(mm, CLOUD_PUFFS)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261122
	var group_az := 0.0
	var group_height := 0.0
	var next_group := 0
	for i in range(CLOUD_PUFFS):
		var anchor := i == next_group
		if anchor:
			group_az = TAU * i / CLOUD_PUFFS + rng.randf_range(-0.07, 0.07)
			group_height = rng.randf_range(35.0, 48.0)
			next_group += rng.randi_range(2, 4)
		var az := group_az + rng.randf_range(-0.15, 0.15)
		var radius := rng.randf_range(285.0, 395.0)
		var height := group_height if anchor else group_height + rng.randf_range(4.0, 52.0)
		var sx := rng.randf_range(0.69, 1.26)
		var sy := rng.randf_range(0.82, 1.43)
		SafeInstances.append(mm, Transform3D(Basis.IDENTITY.scaled(Vector3(sx, sy, sx)), Vector3(cos(az) * radius, height, sin(az) * radius)), Color.WHITE, Color(rng.randf(), rng.randf(), rng.randf(), rng.randf()))
	mm.custom_aabb = AABB(Vector3(-440.0, 8.0, -440.0), Vector3(880.0, 130.0, 880.0))
	_clouds.multimesh = mm
	var shader := Shader.new()
	shader.code = CLOUD_SHADER_CODE
	_cloud_mat = ShaderMaterial.new()
	_cloud_mat.shader = shader
	_cloud_mat.render_priority = -2
	_clouds.material_override = _cloud_mat
	_clouds.visible = false
	add_child(_clouds)


func _build_moon() -> void:
	_moon = MeshInstance3D.new()
	_moon.name = "StarlitValleyMoon"
	_moon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var quad := QuadMesh.new()
	quad.size = Vector2(34.0, 34.0)
	_moon.mesh = quad
	_moon.position = Vector3(-130.0, 44.0, -372.0)
	var shader := Shader.new()
	shader.code = MOON_SHADER_CODE
	_moon_mat = ShaderMaterial.new()
	_moon_mat.shader = shader
	_moon.material_override = _moon_mat
	_moon.visible = false
	add_child(_moon)


func _process(delta: float) -> void:
	if demo == null or demo.state == null or demo.camera == null:
		return
	var in_stroll_or_bench: bool = demo.camera_rig != null and (bool(demo.camera_rig.strolling) or not str(demo.camera_rig.bench_view.seat_id).is_empty())
	var is_persp: bool = demo.camera.projection == Camera3D.PROJECTION_PERSPECTIVE
	var low_fade := 1.0 if in_stroll_or_bench else (1.0 - smoothstep(0.30, 0.54, float(demo.pitch)))
	if not is_persp or low_fade <= 0.01:
		_clouds.visible = false
		_moon.visible = false
		return
	_clouds.visible = true
	_clouds.position = Vector3(demo.focus.x, 0.0, demo.focus.z)
	_cloud_mat.set_shader_parameter("orbit_center", Vector2(_clouds.global_position.x, _clouds.global_position.z))
	var phase := int(demo.light_phase)
	var weather := str(demo.state.microclimate)
	var preset_id := str(demo.get_meta("atmosphere_preset", ""))
	var t_top := Color("fffaf0"); var t_shade := Color("c2d4e8"); var t_rim := Color("ffefd2"); var t_op := 0.58; var t_lift := 1.24
	if preset_id == "alpine_swiss":
		t_top = Color("fffdf8"); t_shade = Color("c5dcf0"); t_rim = Color("fff6e0"); t_op = 0.62; t_lift = 1.30
	elif preset_id == "autumn_harvest":
		t_top = Color("fae8c8"); t_shade = Color("d8ae86"); t_rim = Color("ffe6bd"); t_op = 0.56; t_lift = 1.36
	elif preset_id == "deep_midnight":
		t_top = Color("243a59"); t_shade = Color("0c182b"); t_rim = Color("4f76ad"); t_op = 0.20; t_lift = 1.0
	elif preset_id == "warm_starlight":
		t_top = Color("645c8a"); t_shade = Color("282846"); t_rim = Color("ac9a93"); t_op = 0.24; t_lift = 1.0
	elif phase == 1:
		t_top = Color("fad6ab"); t_shade = Color("b57e96"); t_rim = Color("ffe3ba"); t_op = 0.58; t_lift = 1.24
	elif phase == 2:
		t_top = Color("44638a"); t_shade = Color("1a2b44"); t_rim = Color("7b9ec9"); t_op = 0.30; t_lift = 1.0
	if weather == "sun_shower":
		t_top = t_top.lerp(Color("cfd8dc"), 0.45); t_shade = t_shade.lerp(Color("8295a0"), 0.45); t_op = minf(0.64, t_op + 0.08)
	var k := clampf(delta * 3.5, 0.0, 1.0)
	_cur_top = _cur_top.lerp(t_top, k); _cur_shade = _cur_shade.lerp(t_shade, k); _cur_rim = _cur_rim.lerp(t_rim, k)
	_cur_opacity = lerpf(_cur_opacity, t_op * low_fade, k); _cur_lift = lerpf(_cur_lift, t_lift, k)
	_cloud_mat.set_shader_parameter("top_color", _cur_top)
	_cloud_mat.set_shader_parameter("shade_color", _cur_shade)
	_cloud_mat.set_shader_parameter("rim_color", _cur_rim)
	_cloud_mat.set_shader_parameter("opacity", _cur_opacity)
	_cloud_mat.set_shader_parameter("lift", _cur_lift)

	var target_moon := 0.0; var m_disc := Color("edf3ff"); var m_halo := Color("5a80c2"); var m_halo_s := 0.85
	if preset_id == "deep_midnight":
		target_moon = 0.92 * low_fade; m_disc = Color("dceaff"); m_halo = Color("4e78bd"); m_halo_s = 0.78
	elif preset_id == "warm_starlight":
		target_moon = 1.0 * low_fade; m_disc = Color("fff1cc"); m_halo = Color("e3ac64"); m_halo_s = 1.32
	elif phase == 2:
		target_moon = 0.92 * low_fade
	elif phase == 1:
		target_moon = 0.22 * low_fade; m_disc = Color("ffe9c7"); m_halo = Color("d4986a"); m_halo_s = 0.70
	var moon_rate := 16.0 if target_moon <= 0.01 else 6.0
	_moon_vis = lerpf(_moon_vis, target_moon, clampf(delta * moon_rate, 0.0, 1.0))
	if target_moon <= 0.01 and _moon_vis < 0.04:
		_moon_vis = 0.0
	_cur_moon_disc = _cur_moon_disc.lerp(m_disc, k); _cur_moon_halo = _cur_moon_halo.lerp(m_halo, k); _cur_moon_halo_s = lerpf(_cur_moon_halo_s, m_halo_s, k)
	_moon.visible = _moon_vis > 0.01
	if _moon.visible:
		_moon_mat.set_shader_parameter("visibility", _moon_vis)
		_moon_mat.set_shader_parameter("disc_color", _cur_moon_disc)
		_moon_mat.set_shader_parameter("halo_color", _cur_moon_halo)
		_moon_mat.set_shader_parameter("halo_strength", _cur_moon_halo_s)
		_moon.position = Vector3(demo.focus.x - 130.0, 44.0, demo.focus.z - 372.0)
