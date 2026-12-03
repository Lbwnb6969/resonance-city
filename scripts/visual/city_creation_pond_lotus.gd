extends Node3D
## Living Pond & Cove Lotus + Floating Night Lanterns ("碧水莲灯"):
## Populates water-filled ponds and calm river-edge shallows with notched emerald lily pads,
## rose/ivory lotus blossoms, and warm golden floating lotus lanterns that glow at dusk & night.
## Pure read-only visual atmosphere; zero State writes or physics cost.
const Terrain = preload("res://scripts/world/city_creation_terrain.gd")
const SafeInstances = preload("res://scripts/visual/city_creation_safe_instances.gd")

const MAX_PADS := 54
const MAX_FLOWERS := 22

var demo: Node3D
var _pad_mm: MultiMesh
var _flower_mm: MultiMesh
var _lantern_mm: MultiMesh
var _lantern_mat: StandardMaterial3D
var _pads: Array[Dictionary] = []
var _flowers: Array[Dictionary] = []
var _stamp: Array = []
var _lantern_glow := 0.0

static func install(owner: Node3D) -> Node:
	var node = load("res://scripts/visual/city_creation_pond_lotus.gd").new()
	node.name = "LivingPondLotus"
	node.demo = owner
	owner.add_child(node)
	owner.set_meta("pond_lotus", node)
	return node

func _ready() -> void:
	_build_meshes()

func _build_meshes() -> void:
	# 1. Notched emerald lily pads via lightweight radial SDF shader
	var pad_shader := Shader.new()
	pad_shader.code = """
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
varying vec4 v_col;
void vertex() {
	v_col = COLOR;
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float ang = atan(p.y, p.x);
	float notch = smoothstep(0.14, 0.28, abs(ang - 0.55));
	float rim = smoothstep(0.96, 0.85, r);
	float mask = rim * notch;
	if (mask < 0.35) discard;
	float vein = 0.90 + 0.16 * cos(ang * 9.0) * smoothstep(0.15, 0.85, r);
	float rim_light = smoothstep(0.65, 0.92, r) * 0.14;
	ALBEDO = v_col.rgb * vein + vec3(rim_light * 0.55, rim_light, rim_light * 0.35);
	ROUGHNESS = 0.48;
}
"""
	var pad_mat := ShaderMaterial.new()
	pad_mat.shader = pad_shader
	var pad_plane := PlaneMesh.new()
	pad_plane.size = Vector2(0.68, 0.68)
	_pad_mm = MultiMesh.new()
	_pad_mm.transform_format = MultiMesh.TRANSFORM_3D
	_pad_mm.use_colors = true
	_pad_mm.mesh = pad_plane
	SafeInstances.initialize(_pad_mm, MAX_PADS)
	var pad_inst := MultiMeshInstance3D.new()
	pad_inst.name = "LilyPads"
	pad_inst.multimesh = _pad_mm
	pad_inst.material_override = pad_mat
	pad_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pad_inst.extra_cull_margin = 48.0
	add_child(pad_inst)

	# 2. Sculpted lotus blossoms (layered petal cup)
	var fl_mat := StandardMaterial3D.new()
	fl_mat.vertex_color_use_as_albedo = true
	fl_mat.roughness = 0.38
	fl_mat.emission_enabled = true
	fl_mat.emission = Color("f8d6de")
	fl_mat.emission_energy_multiplier = 0.16
	var fl_mesh := CylinderMesh.new()
	fl_mesh.top_radius = 0.19
	fl_mesh.bottom_radius = 0.06
	fl_mesh.height = 0.14
	fl_mesh.radial_segments = 7
	fl_mesh.rings = 1
	_flower_mm = MultiMesh.new()
	_flower_mm.transform_format = MultiMesh.TRANSFORM_3D
	_flower_mm.use_colors = true
	_flower_mm.mesh = fl_mesh
	SafeInstances.initialize(_flower_mm, MAX_FLOWERS)
	var fl_inst := MultiMeshInstance3D.new()
	fl_inst.name = "LotusBlossoms"
	fl_inst.multimesh = _flower_mm
	fl_inst.material_override = fl_mat
	fl_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fl_inst.extra_cull_margin = 48.0
	add_child(fl_inst)

	# 3. Warm golden lantern core inside each lotus (wakes softly at dusk & night)
	_lantern_mat = StandardMaterial3D.new()
	_lantern_mat.albedo_color = Color("fff3c4")
	_lantern_mat.emission_enabled = true
	_lantern_mat.emission = Color("ffbe4f")
	_lantern_mat.emission_energy_multiplier = 0.25
	_lantern_mat.roughness = 0.26
	var core_mesh := SphereMesh.new()
	core_mesh.radius = 0.085
	core_mesh.height = 0.13
	core_mesh.radial_segments = 6
	core_mesh.rings = 4
	_lantern_mm = MultiMesh.new()
	_lantern_mm.transform_format = MultiMesh.TRANSFORM_3D
	_lantern_mm.mesh = core_mesh
	SafeInstances.initialize(_lantern_mm, MAX_FLOWERS)
	var lan_inst := MultiMeshInstance3D.new()
	lan_inst.name = "LotusLanternCores"
	lan_inst.multimesh = _lantern_mm
	lan_inst.material_override = _lantern_mat
	lan_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lan_inst.extra_cull_margin = 48.0
	add_child(lan_inst)

func _is_wet_open_water(city: RefCounted, pos: Vector2) -> bool:
	if float(city.water_clearance(pos)) > -0.35:
		return false
	var limit: float = Terrain.WATER_LEVEL - 0.16
	if float(city.ground_height(pos)) > limit:
		return false
	for off: Vector2 in [Vector2(0.42, 0.0), Vector2(-0.42, 0.0), Vector2(0.0, 0.42), Vector2(0.0, -0.42)]:
		if float(city.ground_height(pos + off)) > Terrain.WATER_LEVEL - 0.10:
			return false
	return true

func _add_cluster(city: RefCounted, ctr: Vector2, rad: float, count: int, rng: RandomNumberGenerator, pad_colors: Array, fl_colors: Array) -> void:
	for i in range(count):
		if _pads.size() >= MAX_PADS:
			return
		var ang := float(i) * (TAU / float(maxi(1, count))) + rng.randf_range(-0.30, 0.30)
		var dist := rad * rng.randf_range(0.18, 0.90)
		var pos := ctr + Vector2(cos(ang), sin(ang)) * dist
		if not _is_wet_open_water(city, pos):
			continue
		var sc := rng.randf_range(0.84, 1.32)
		var pad_row := {"pos": pos, "yaw": rng.randf() * TAU, "scale": sc, "phase": rng.randf() * TAU, "color": pad_colors[_pads.size() % pad_colors.size()]}
		_pads.append(pad_row)
		if i % 3 == 0 and _flowers.size() < MAX_FLOWERS:
			_flowers.append({"pos": pos + Vector2(rng.randf_range(-0.07, 0.07), rng.randf_range(-0.07, 0.07)), "yaw": rng.randf() * TAU, "scale": rng.randf_range(0.92, 1.24), "phase": pad_row.phase, "color": fl_colors[_flowers.size() % fl_colors.size()]})

func _rebuild(city: RefCounted) -> void:
	_pads.clear()
	_flowers.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([city.get_instance_id(), city.waters.size(), 9103])
	var pad_colors := [Color("498249"), Color("3b7141"), Color("5d914f"), Color("427846")]
	var fl_colors := [Color("f9c8d6"), Color("fff6e8"), Color("f4a6be"), Color("fde0c8")]
	for w: Dictionary in city.waters:
		var pts: Array = w.get("points", [])
		if pts.is_empty():
			continue
		var width := float(w.get("width", w.get("radius", 2.4)))
		if str(w.get("kind", "pond")) != "pond" and width < 1.6:
			continue
		var ctr := Vector2.ZERO
		for pt: Variant in pts:
			ctr += pt if pt is Vector2 else Vector2(float(pt[0]), float(pt[1]))
		ctr /= float(pts.size())
		_add_cluster(city, ctr, clampf(width * 0.44, 0.7, 1.85), 11, rng, pad_colors, fl_colors)
	# Also nestle 3 delicate riverbank cove lotus clusters along quiet bends
	for z_bend: float in [-10.5, 1.8, 9.8]:
		var rx: float = float(city.river_x(z_bend))
		var side := -1.35 if z_bend < 0.0 else 1.35
		_add_cluster(city, Vector2(rx + side, z_bend), 0.95, 6, rng, pad_colors, fl_colors)
	for i in range(_pads.size()):
		_pad_mm.set_instance_color(i, _pads[i].color)
	for j in range(_flowers.size()):
		_flower_mm.set_instance_color(j, _flowers[j].color)
	SafeInstances.show_prefix(_pad_mm, _pads.size())
	SafeInstances.show_prefix(_flower_mm, _flowers.size())
	SafeInstances.show_prefix(_lantern_mm, _flowers.size())

func _process(delta: float) -> void:
	if demo == null or demo.state == null:
		return
	if demo.edit_pending() or demo._edit_ui_pending or (demo.gallery != null and demo.gallery.busy):
		return
	var city: RefCounted = demo.state
	var key := [city.get_instance_id(), city._wish_epoch, city.waters.size(), city.roads.size()]
	if key != _stamp:
		_stamp = key
		_rebuild(city)
	if _pads.is_empty():
		return
	var t := float(Time.get_ticks_msec()) * 0.001
	var wy: float = Terrain.WATER_LEVEL
	var target_glow := 0.22 if int(demo.light_phase) == 0 else (1.85 if int(demo.light_phase) == 1 else 3.10)
	_lantern_glow = lerpf(_lantern_glow, target_glow, 1.0 - exp(-delta * 2.5))
	_lantern_mat.emission_energy_multiplier = _lantern_glow * (0.88 + 0.12 * sin(t * 2.4))
	for i in range(_pads.size()):
		var p: Dictionary = _pads[i]
		var bob := sin(t * 1.6 + float(p.phase)) * 0.005
		var sc := float(p.scale)
		var xf := Transform3D(Basis.from_euler(Vector3(0.0, float(p.yaw) + sin(t * 0.5 + float(p.phase)) * 0.06, 0.0)).scaled(Vector3(sc, 1.0, sc)), Vector3(p.pos.x, wy + 0.020 + bob, p.pos.y))
		SafeInstances.safe_set_instance(_pad_mm, i, xf)
	for j in range(_flowers.size()):
		var fl: Dictionary = _flowers[j]
		var bob2 := sin(t * 1.6 + float(fl.phase)) * 0.006
		var sc2 := float(fl.scale)
		var b := Basis.from_euler(Vector3(0.0, float(fl.yaw), 0.0)).scaled(Vector3(sc2, sc2, sc2))
		SafeInstances.safe_set_instance(_flower_mm, j, Transform3D(b, Vector3(fl.pos.x, wy + 0.088 + bob2, fl.pos.y)))
		SafeInstances.safe_set_instance(_lantern_mm, j, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * sc2), Vector3(fl.pos.x, wy + 0.125 + bob2, fl.pos.y)))
