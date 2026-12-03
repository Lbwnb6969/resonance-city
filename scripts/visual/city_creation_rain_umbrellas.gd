extends Node3D
## Cozy Sun-Shower Storybook Umbrellas ("太阳雨暖色纸伞"):
## When microclimate == "sun_shower", visible walking citizens unfurl pastel oil-paper / woven-linen
## umbrellas that bob gently with their stride, and fold smoothly away when the rain clears.
## Pure read-only visual layer; zero State writes; 1 lightweight MultiMeshInstance3D.

const SafeInstances = preload("res://scripts/visual/city_creation_safe_instances.gd")
const ArtisanTextures = preload("res://scripts/visual/city_creation_artisan_textures.gd")

const MAX_UMBRELLAS := 64
const PALETTE := [
	Color("d87d56"), # warm terracotta
	Color("5d8c78"), # celadon sage
	Color("e4c36d"), # honey ochre
	Color("d99a98"), # blush rose
	Color("f2ead7"), # warm ivory
	Color("6e8599"), # rain slate-blue
]

var demo: Node3D
var _mm_node: MultiMeshInstance3D
var _open := 0.0
var _time := 0.0


static func install(owner: Node3D) -> Node3D:
	var node = load("res://scripts/visual/city_creation_rain_umbrellas.gd").new()
	node.name = "SunShowerUmbrellas"
	node.demo = owner
	owner.add_child(node)
	owner.set_meta("rain_umbrellas", node)
	return node


func _ready() -> void:
	_build_umbrella_mesh()


func _build_umbrella_mesh() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 10
	var r_outer := 0.30
	var r_mid := 0.17
	var y_top := 0.14
	var y_mid := 0.095
	var y_rim := 0.0
	# Domed 10-panel storybook canopy
	var apex := Vector3(0.0, y_top, 0.0)
	for i in range(segs):
		var a0 := float(i) * TAU / float(segs)
		var a1 := float(i + 1) * TAU / float(segs)
		var m0 := Vector3(cos(a0) * r_mid, y_mid, sin(a0) * r_mid)
		var m1 := Vector3(cos(a1) * r_mid, y_mid, sin(a1) * r_mid)
		var o0 := Vector3(cos(a0) * r_outer, y_rim, sin(a0) * r_outer)
		var o1 := Vector3(cos(a1) * r_outer, y_rim, sin(a1) * r_outer)
		var n_up := Vector3(cos((a0 + a1) * 0.5) * 0.35, 0.94, sin((a0 + a1) * 0.5) * 0.35).normalized()
		var n_out := Vector3(cos((a0 + a1) * 0.5) * 0.65, 0.76, sin((a0 + a1) * 0.5) * 0.65).normalized()
		for v: Vector3 in [apex, m1, m0]:
			st.set_normal(n_up)
			st.add_vertex(v)
		for v: Vector3 in [m0, m1, o1, m0, o1, o0]:
			st.set_normal(n_out)
			st.add_vertex(v)
	# Slender bamboo handle + top finial
	var hs := 0.012
	var h_bot := -0.34
	var h_top := 0.18
	for ang in [0.0, PI * 0.5]:
		var side := Vector3(cos(ang) * hs, 0.0, sin(ang) * hs)
		var n := Vector3(-sin(ang), 0.0, cos(ang))
		for v: Vector3 in [
			Vector3(0, h_bot, 0) - side, Vector3(0, h_bot, 0) + side, Vector3(0, h_top, 0) + side,
			Vector3(0, h_bot, 0) - side, Vector3(0, h_top, 0) + side, Vector3(0, h_top, 0) - side
		]:
			st.set_normal(n)
			st.add_vertex(v)
	var mesh := st.commit()

	_mm_node = MultiMeshInstance3D.new()
	_mm_node.name = "PastelRainUmbrellas"
	_mm_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	SafeInstances.initialize(mm, MAX_UMBRELLAS)
	mm.custom_aabb = AABB(Vector3(-42.0, -4.0, -42.0), Vector3(84.0, 28.0, 84.0))
	_mm_node.multimesh = mm

	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.78
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var linen_tex: Texture2D = ArtisanTextures.get_texture("linen")
	if linen_tex != null:
		mat.albedo_texture = linen_tex
		mat.uv1_triplanar = true
		mat.uv1_scale = Vector3(2.2, 2.2, 2.2)
	_mm_node.material_override = mat
	_mm_node.visible = false
	add_child(_mm_node)


func _collect_actors() -> Array[Dictionary]:
	var actors: Array[Dictionary] = []
	if demo == null or demo.life == null:
		return actors
	var life: Node3D = demo.life
	for r: Dictionary in life.residents:
		actors.append(r)
	if life.bakery != null and life.bakery.get("workers") is Array:
		for w: Dictionary in life.bakery.workers:
			actors.append(w)
	if life.workshop != null and life.workshop.get("workers") is Array:
		for w: Dictionary in life.workshop.workers:
			actors.append(w)
	return actors


func _process(delta: float) -> void:
	if demo == null or demo.state == null or _mm_node == null:
		return
	var rainy := str(demo.state.microclimate) == "sun_shower"
	_open = lerpf(_open, 1.0 if rainy else 0.0, clampf(delta * 4.5, 0.0, 1.0))
	if _open < 0.02:
		_mm_node.visible = false
		return
	_time += delta
	var actors := _collect_actors()
	var mm := _mm_node.multimesh
	var count := 0
	var sc_xz := lerpf(0.22, 1.0, _open)
	var sc_y := lerpf(0.60, 1.0, _open)
	for i in range(actors.size()):
		if count >= MAX_UMBRELLAS:
			break
		var a: Dictionary = actors[i]
		var anode: Variant = a.get("node", null)
		if not (anode is Node3D) or not is_instance_valid(anode) or not anode.visible:
			continue
		var pos: Vector3 = (anode as Node3D).global_position
		var phase := float(a.get("phase", float(i) * 1.3))
		var bob := sin(_time * 8.5 + phase) * 0.022
		var sway_x := sin(_time * 2.1 + phase) * 0.08
		var sway_z := cos(_time * 1.9 + phase * 1.3) * 0.08
		var basis := Basis(Vector3.UP, phase * 2.0) * Basis(Vector3.RIGHT, sway_x) * Basis(Vector3.FORWARD, sway_z)
		basis = basis.scaled(Vector3(sc_xz, sc_y, sc_xz))
		var xf := Transform3D(basis, pos + Vector3(0.0, 0.68 + bob, 0.0))
		SafeInstances.safe_set_instance(mm, count, xf)
		var col_idx := posmod(hash(str(a.get("home_id", i))) + i, PALETTE.size())
		mm.set_instance_color(count, PALETTE[col_idx])
		count += 1
	mm.visible_instance_count = count
	_mm_node.visible = count > 0
