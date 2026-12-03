extends Node3D
## Living City Event: "河湾雅集" (G key / J button) — glowing warm paper sky lanterns rising gently
## from real city plazas, bridges, landmarks, and courtyards. Pure visual atmosphere; zero State writes.
const SafeInstances = preload("res://scripts/visual/city_creation_safe_instances.gd")
const Terrain = preload("res://scripts/world/city_creation_terrain.gd")

const MAX_LANTERNS := 32
const MAX_WATER_LANTERNS := 16
const DURATION := 22.0

var demo: Node3D
var mm_node: MultiMeshInstance3D
var water_mm_node: MultiMeshInstance3D
var mat: ShaderMaterial
var active := false
var elapsed := 0.0
var _city_id := 0
var _lanterns: Array[Dictionary] = []
var _water_lanterns: Array[Dictionary] = []

static func install(owner: Node3D) -> Node3D:
	var node = load("res://scripts/visual/city_creation_festival_lanterns.gd").new()
	node.name = "RiverFestivalLanterns"
	node.demo = owner
	owner.add_child(node)
	owner.set_meta("festival_lanterns", node)
	return node

func _ready() -> void:
	mm_node = MultiMeshInstance3D.new()
	mm_node.name = "SkyLanternSwarm"
	mm_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.22
	mesh.bottom_radius = 0.15
	mesh.height = 0.44
	mesh.radial_segments = 10
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = mesh
	SafeInstances.initialize(mm, MAX_LANTERNS)
	mm.custom_aabb = AABB(Vector3(-80, -4, -80), Vector3(160, 56, 160))
	mm_node.multimesh = mm
	var shader := Shader.new()
	shader.code = """shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix;
uniform float glow_boost = 1.65;
varying float v_fade;
varying float v_flicker;
varying vec3 v_col;
void vertex() {
	v_fade = INSTANCE_CUSTOM.r;
	v_flicker = 0.86 + 0.14 * sin(TIME * 4.8 + INSTANCE_CUSTOM.g * 9.0);
	v_col = COLOR.rgb;
}
void fragment() {
	float vertical = smoothstep(0.0, 0.35, UV.y) * (1.0 - smoothstep(0.75, 1.0, UV.y) * 0.35);
	vec3 warm = mix(vec3(1.0, 0.58, 0.18), v_col, vertical);
	ALBEDO = warm * v_flicker * glow_boost;
	ALPHA = clamp(v_fade * 0.92, 0.0, 1.0);
}
"""
	mat = ShaderMaterial.new()
	mat.shader = shader
	mm_node.material_override = mat
	mm_node.visible = false
	add_child(mm_node)
	water_mm_node = MultiMeshInstance3D.new()
	water_mm_node.name = "WaterLanternFleet"
	water_mm_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var lotus := CylinderMesh.new()
	lotus.top_radius = 0.28
	lotus.bottom_radius = 0.14
	lotus.height = 0.16
	lotus.radial_segments = 8
	var wmm := MultiMesh.new()
	wmm.transform_format = MultiMesh.TRANSFORM_3D
	wmm.use_colors = true
	wmm.use_custom_data = true
	wmm.mesh = lotus
	SafeInstances.initialize(wmm, MAX_WATER_LANTERNS)
	wmm.custom_aabb = AABB(Vector3(-80, -4, -80), Vector3(160, 12, 160))
	water_mm_node.multimesh = wmm
	water_mm_node.material_override = mat
	water_mm_node.visible = false
	add_child(water_mm_node)

func _collect_launch_sites() -> Array[Vector3]:
	var sites: Array[Vector3] = []
	var city: RefCounted = demo.state
	if city == null:
		return sites
	var cam_flat := Vector2(demo.focus.x, demo.focus.z)
	for lm: Dictionary in city.placed_landmarks:
		var p: Array = lm.get("position", [0.0, 0.0])
		var by := float(lm.get("base_y", 0.0))
		sites.append(Vector3(float(p[0]), by + 1.8, float(p[1])))
	for road: Dictionary in city.roads:
		if bool(road.get("bridge", false)) and not road.points.is_empty():
			var mid: Array = road.points[road.points.size() / 2]
			sites.append(Vector3(float(mid[0]), 1.6, float(mid[1])))
	for house: Dictionary in city.houses:
		var o: Array = house.get("origin", [0.0, 0.0])
		var by := float(house.get("base_y", 0.0))
		sites.append(Vector3(float(o[0]), by + 2.3, float(o[1])))
	# Sort by proximity to camera focus so lanterns always fill the player's current view first!
	sites.sort_custom(func(a: Vector3, b: Vector3) -> bool:
		return Vector2(a.x, a.z).distance_squared_to(cam_flat) < Vector2(b.x, b.z).distance_squared_to(cam_flat))
	# Always weave 6 graceful local plaza/riverbank launch points right around camera focus
	var near_sites: Array[Vector3] = []
	for i in range(6):
		var ang := float(i) * TAU / 6.0 + 0.35
		var pt := cam_flat + Vector2(cos(ang), sin(ang)) * (3.2 + float(i % 2) * 2.6)
		near_sites.append(Vector3(pt.x, maxf(0.4, city.ground_height(pt)) + 1.1, pt.y))
	return near_sites + sites.slice(0, 12)

func trigger() -> bool:
	if demo == null or demo.state == null:
		return false
	var sites := _collect_launch_sites()
	if sites.is_empty():
		return false
	_lanterns.clear()
	var palette := [Color("ffcf70"), Color("ffb35c"), Color("ffe29c"), Color("ff9f5a")]
	var total := mini(MAX_LANTERNS, maxi(12, sites.size() * 2))
	for i in range(total):
		var base := sites[i % sites.size()]
		var jitter := Vector3(sin(float(i) * 2.7) * 2.1, 0.0, cos(float(i) * 3.3) * 2.1)
		_lanterns.append({
			"origin": base + jitter,
			"delay": float(i % 7) * 0.55 + float(i) * 0.08,
			"speed": 0.62 + float(i % 5) * 0.11,
			"sway": 0.45 + float(i % 4) * 0.18,
			"phase": float(i) * 1.9,
			"scale": 0.85 + float(i % 4) * 0.12,
			"color": palette[i % palette.size()],
		})
	_water_lanterns.clear()
	var water_palette := [Color("ffe7b0"), Color("ffd082"), Color("ffcab8"), Color("fff0c8")]
	var city: RefCounted = demo.state
	var base_z := clampf(demo.focus.z, -24.0, 24.0)
	for i in range(MAX_WATER_LANTERNS):
		var start_z := base_z - 12.0 + float(i) * 1.55
		var lateral := sin(float(i) * 2.1) * 1.25
		_water_lanterns.append({
			"start_z": start_z,
			"lateral": lateral,
			"drift": 0.42 + float(i % 4) * 0.08,
			"delay": float(i % 5) * 0.4,
			"phase": float(i) * 1.65,
			"scale": 0.85 + float(i % 3) * 0.14,
			"color": water_palette[i % water_palette.size()],
		})
	active = true
	elapsed = 0.0
	_city_id = city.get_instance_id()
	mm_node.visible = true
	if water_mm_node != null:
		water_mm_node.visible = true
	if demo.town != null and demo.town.water_material != null:
		var rx: float = city.river_x(base_z)
		demo.town.water_material.set_shader_parameter("travel_ripple_at", Vector2(rx, base_z))
		demo.town.water_material.set_shader_parameter("travel_ripple_time", 0.0)
	if demo.music != null:
		preload("res://scripts/audio/city_creation_musical_feedback.gd").play(demo.music, "festival_lanterns", Vector2(demo.focus.x, demo.focus.z))
		demo.town.water_material.set_shader_parameter("travel_ripple_strength", 0.95)
	if demo.score_ribbon != null and demo.score_ribbon.has_method("receive_juice"):
		demo.score_ribbon.receive_juice("festival")
	var mood_note := "盏盏天灯缓缓升空，河面水灯顺流轻漂" if demo.light_phase >= 1 else "天灯与河湾水灯次第亮起（切黄昏或星夜更佳）"
	demo._message("✦ 河湾雅集启幕 · " + mood_note)
	return true

func stop() -> void:
	active = false
	elapsed = 0.0
	if mm_node != null:
		mm_node.visible = false
	if water_mm_node != null:
		water_mm_node.visible = false

func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.keycode != KEY_G or event.ctrl_pressed or event.alt_pressed or event.shift_pressed:
		return
	if demo.get_viewport().gui_get_focus_owner() is LineEdit or demo.get_viewport().gui_get_focus_owner() is TextEdit:
		return
	if demo.gallery.panel.visible or demo.guide.visible():
		return
	trigger()
	get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	if not active or mm_node == null:
		return
	if demo == null or demo.state == null or demo.state.get_instance_id() != _city_id:
		stop()
		return
	elapsed += delta
	if elapsed >= DURATION:
		stop()
		return
	var glow := 2.1 if demo.light_phase == 2 else (1.75 if demo.light_phase == 1 else 1.25)
	mat.set_shader_parameter("glow_boost", glow)
	var mm := mm_node.multimesh
	var visible_count := 0
	for i in range(_lanterns.size()):
		var row: Dictionary = _lanterns[i]
		var age: float = elapsed - float(row.delay)
		if age <= 0.0:
			continue
		var life_span := maxf(4.0, DURATION - float(row.delay))
		var t := clampf(age / life_span, 0.0, 1.0)
		var fade := smoothstep(0.0, 0.14, t) * (1.0 - smoothstep(0.76, 1.0, t))
		var origin: Vector3 = row.origin
		var sway_x := sin(age * 0.95 + float(row.phase)) * float(row.sway) + age * 0.14
		var sway_z := cos(age * 0.78 + float(row.phase)) * float(row.sway) * 0.75
		var pos := origin + Vector3(sway_x, age * float(row.speed), sway_z)
		var tilt := Basis(Vector3.FORWARD, sin(age * 1.1 + float(row.phase)) * 0.08) * Basis(Vector3.UP, age * 0.25 + float(row.phase))
		var sc: float = float(row.scale) * (0.7 + 0.3 * smoothstep(0.0, 0.2, t))
		SafeInstances.safe_set_instance(mm, visible_count, Transform3D(tilt.scaled(Vector3.ONE * sc), pos))
		mm.set_instance_color(visible_count, row.color)
		mm.set_instance_custom_data(visible_count, Color(fade, float(row.phase), 0.0, 1.0))
		visible_count += 1
	SafeInstances.show_prefix(mm, visible_count)
	if water_mm_node != null and demo.state != null:
		var wmm := water_mm_node.multimesh
		var w_count := 0
		var city: RefCounted = demo.state
		for i in range(_water_lanterns.size()):
			var wrow: Dictionary = _water_lanterns[i]
			var age: float = elapsed - float(wrow.delay)
			if age <= 0.0:
				continue
			var life_span := maxf(4.0, DURATION - float(wrow.delay))
			var wt := clampf(age / life_span, 0.0, 1.0)
			var wfade := smoothstep(0.0, 0.12, wt) * (1.0 - smoothstep(0.80, 1.0, wt))
			var z_pos := float(wrow.start_z) + age * float(wrow.drift)
			var x_pos := float(city.river_x(z_pos)) + float(wrow.lateral) + sin(age * 0.7 + float(wrow.phase)) * 0.28
			var bob := sin(age * 2.1 + float(wrow.phase)) * 0.022
			var wpos := Vector3(x_pos, Terrain.WATER_LEVEL + 0.08 + bob, z_pos)
			var wbasis := Basis(Vector3.UP, age * 0.35 + float(wrow.phase)).scaled(Vector3.ONE * float(wrow.scale))
			SafeInstances.safe_set_instance(wmm, w_count, Transform3D(wbasis, wpos))
			wmm.set_instance_color(w_count, wrow.color)
			wmm.set_instance_custom_data(w_count, Color(wfade, float(wrow.phase), 0.0, 1.0))
			w_count += 1
		SafeInstances.show_prefix(wmm, w_count)
