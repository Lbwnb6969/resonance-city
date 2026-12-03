extends Node3D
## Read-only visual layer that builds natural stone/cobble door aprons connecting
## building entrances to nearby street edges (0.50m .. 1.85m) so doorways meet roads seamlessly.
const ArtisanTextures = preload("res://scripts/visual/city_creation_artisan_textures.gd")

const STYLE_SPECS := {
	"cobble": {"tex": "cobble", "color": Color(0.84, 0.80, 0.72), "roughness": 0.90, "uv": Vector3(1.2, 1.2, 1.0)},
	"fanstone": {"tex": "cobble", "color": Color(0.82, 0.80, 0.76), "roughness": 0.88, "uv": Vector3(1.4, 1.4, 1.0)},
	"brick": {"tex": "terracotta", "color": Color(0.76, 0.56, 0.46), "roughness": 0.88, "uv": Vector3(1.6, 1.6, 1.0)},
	"promenade": {"tex": "stone", "color": Color(0.88, 0.85, 0.78), "roughness": 0.84, "uv": Vector3(1.1, 1.1, 1.0)},
	"path": {"tex": "parchment", "color": Color(0.78, 0.72, 0.60), "roughness": 0.95, "uv": Vector3(1.3, 1.3, 1.0)},
	"gravel": {"tex": "slate", "color": Color(0.74, 0.73, 0.69), "roughness": 0.96, "uv": Vector3(1.8, 1.8, 1.0)},
}

var demo: Node3D
var _mesh_node: MeshInstance3D
var _mats: Dictionary = {}
var _last_sig := ""

static func style_key(raw_style: String) -> String:
	if raw_style in ["promenade", "avenue", "tram"]:
		return "promenade"
	return raw_style if STYLE_SPECS.has(raw_style) else "cobble"

static func install(owner: Node3D) -> Node3D:
	var node = load("res://scripts/visual/city_creation_door_apron.gd").new()
	node.name = "DoorApronLayer"
	node.demo = owner
	owner.add_child(node)
	owner.set_meta("door_apron_layer", node)
	return node

func _ready() -> void:
	_mesh_node = MeshInstance3D.new()
	_mesh_node.name = "DoorApronsMesh"
	_mesh_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mesh_node)

func _material_for_style(raw_style: String) -> StandardMaterial3D:
	var key := style_key(raw_style)
	if _mats.has(key):
		return _mats[key] as StandardMaterial3D
	var spec: Dictionary = STYLE_SPECS.get(key, STYLE_SPECS["cobble"])
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(spec.color)
	mat.roughness = float(spec.roughness)
	mat.uv1_scale = Vector3(spec.uv)
	var tex := ArtisanTextures.get_texture(str(spec.tex))
	if tex != null:
		mat.albedo_texture = tex
	_mats[key] = mat
	return mat

func _process(_delta: float) -> void:
	if demo == null or demo.state == null or demo.life == null or demo.life._network == null:
		return
	if demo.edit_pending() or demo._edit_ui_pending:
		return
	var aprons: Array = demo.life._network.door_aprons
	var sig := "%d:%d:%d" % [demo.state.get_instance_id(), demo.state.revision, aprons.size()]
	if sig == _last_sig:
		return
	_last_sig = sig
	_rebuild(aprons)

func _rebuild(aprons: Array) -> void:
	if aprons.is_empty():
		_mesh_node.mesh = null
		return
	var road_styles: Dictionary = {}
	for road: Dictionary in demo.state.roads:
		road_styles[str(road.get("id", ""))] = str(road.get("style", "path"))
	var by_style: Dictionary = {}
	for apron: Dictionary in aprons:
		var rid := str(apron.get("road_id", ""))
		var key := style_key(str(road_styles.get(rid, "cobble")))
		if not by_style.has(key):
			by_style[key] = []
		by_style[key].append(apron)
	var combined := ArrayMesh.new()
	var surface_count := 0
	var style_keys: Array = by_style.keys()
	style_keys.sort()
	for key: String in style_keys:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var count := 0
		for apron: Dictionary in by_style[key]:
			var wall_at: Vector2 = apron.wall_at
			var road_at: Vector2 = apron.road_at
			var normal: Vector2 = apron.normal
			var start_p := wall_at + normal * 0.34
			var span := start_p.distance_to(road_at)
			if span < 0.25 or span > 2.2:
				continue
			var dir := (road_at - start_p).normalized()
			var perp := Vector2(-dir.y, dir.x)
			var half_w := 0.44
			var steps := clampi(ceili(span / 0.45), 2, 6)
			for s in range(steps):
				var t0 := float(s) / float(steps)
				var t1 := float(s + 1) / float(steps)
				var p0 := start_p.lerp(road_at, t0)
				var p1 := start_p.lerp(road_at, t1)
				var w0 := half_w * lerpf(1.0, 1.18, t0)
				var w1 := half_w * lerpf(1.0, 1.18, t1)
				var a := p0 - perp * w0
				var b := p0 + perp * w0
				var c := p1 + perp * w1
				var d := p1 - perp * w1
				var ya := float(demo.state.street_height(a)) + 0.028
				var yb := float(demo.state.street_height(b)) + 0.028
				var yc := float(demo.state.street_height(c)) + 0.028
				var yd := float(demo.state.street_height(d)) + 0.028
				var va := Vector3(a.x, ya, a.y)
				var vb := Vector3(b.x, yb, b.y)
				var vc := Vector3(c.x, yc, c.y)
				var vd := Vector3(d.x, yd, d.y)
				st.set_normal(Vector3.UP); st.set_uv(Vector2(0.0, t0 * span)); st.add_vertex(va)
				st.set_normal(Vector3.UP); st.set_uv(Vector2(1.0, t0 * span)); st.add_vertex(vb)
				st.set_normal(Vector3.UP); st.set_uv(Vector2(1.0, t1 * span)); st.add_vertex(vc)
				st.set_normal(Vector3.UP); st.set_uv(Vector2(0.0, t0 * span)); st.add_vertex(va)
				st.set_normal(Vector3.UP); st.set_uv(Vector2(1.0, t1 * span)); st.add_vertex(vc)
				st.set_normal(Vector3.UP); st.set_uv(Vector2(0.0, t1 * span)); st.add_vertex(vd)
			count += 1
		if count > 0:
			st.commit(combined)
			combined.surface_set_material(surface_count, _material_for_style(key))
			surface_count += 1
	_mesh_node.mesh = combined if surface_count > 0 else null
