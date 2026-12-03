extends RefCounted
## Handcrafted linen canvas awnings & grape-pergola fabric drapes with soft breeze flutter.
## Uses ArtisanTextures.get_texture("linen") and creation_market_cloth.gdshader.
## Purely visual: never modifies picking or solid collision shapes.
const ClothShader = preload("res://scripts/visual/shaders/creation_market_cloth.gdshader")
const ArtisanTextures = preload("res://scripts/visual/city_creation_artisan_textures.gd")
const BridgeCraft = preload("res://scripts/visual/city_creation_bridge_waterfront_craft.gd")
const DetailLod = preload("res://scripts/visual/city_creation_detail_lod.gd")
const Frame = preload("res://scripts/world/city_creation_house_frame.gd")

static var _cached_cloth_mat: ShaderMaterial = null


static func cloth_material() -> ShaderMaterial:
	if _cached_cloth_mat != null:
		return _cached_cloth_mat
	var mat := ShaderMaterial.new()
	mat.shader = ClothShader
	var linen: Texture2D = ArtisanTextures.get_texture("linen")
	if linen != null:
		mat.set_shader_parameter("linen_texture", linen)
		mat.set_shader_parameter("use_linen_texture", true)
		mat.set_shader_parameter("linen_scale", 1.45)
	_cached_cloth_mat = mat
	return mat


static func _catenary_strip(st: SurfaceTool, x0: float, x1: float, z0: float, z1: float, y_top: float, sag: float, color: Color, spans: int = 2, segs: int = 6) -> void:
	for s in range(spans):
		var za := lerpf(z0, z1, float(s) / float(spans))
		var zb := lerpf(z0, z1, float(s + 1) / float(spans))
		for i in range(segs):
			var t0 := float(i) / float(segs)
			var t1 := float(i + 1) / float(segs)
			var a_z := lerpf(za, zb, t0)
			var b_z := lerpf(za, zb, t1)
			var w0 := sin(t0 * PI)
			var w1 := sin(t1 * PI)
			var y0 := y_top - w0 * sag
			var y1 := y_top - w1 * sag
			var p0 := Vector3(x0, y0, a_z)
			var p1 := Vector3(x1, y0, a_z)
			var p2 := Vector3(x1, y1, b_z)
			var p3 := Vector3(x0, y1, b_z)
			var c0 := Color(color.r, color.g, color.b, w0 * 0.85)
			var c1 := Color(color.r, color.g, color.b, w1 * 0.85)
			for row: Array in [[p0, c0], [p2, c1], [p1, c0], [p0, c0], [p3, c1], [p2, c1]]:
				var p: Vector3 = row[0]
				st.set_color(row[1])
				st.set_uv(Vector2(p.x, p.z))
				st.add_vertex(p)


static func drape_plaza_pergola(root: Node3D) -> void:
	# Weave 3 softly sagging linen sun-shade sails across the 7 pergola top rafters (y ~ 2.74).
	# Pinned tightly over timber rafters; zero collision added to PergolaSolids.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bays := [
		[-1.16, -0.44, Color("efe2c4")],
		[-0.36, 0.36, Color("e6d3ad")],
		[0.44, 1.16, Color("efe2c4")],
	]
	for bay: Array in bays:
		_catenary_strip(st, float(bay[0]), float(bay[1]), -1.28, 1.28, 2.755, 0.095, bay[2], 3, 6)
	st.generate_normals()
	var mesh := MeshInstance3D.new()
	mesh.name = "PergolaLinenCanopy"
	mesh.mesh = st.commit()
	mesh.material_override = cloth_material()
	mesh.extra_cull_margin = 0.06
	DetailLod.bind(mesh, DetailLod.GALLERY)
	root.add_child(mesh)


static func drape_craft_pergolas(parent: Node3D, placements: Array) -> void:
	if placements.is_empty():
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for placement: Transform3D in placements:
		var local := SurfaceTool.new()
		local.begin(Mesh.PRIMITIVE_TRIANGLES)
		_catenary_strip(local, -0.56, -0.04, 0.09, 0.68, 1.575, 0.055, Color("efe0be"), 1, 6)
		_catenary_strip(local, 0.04, 0.56, 0.09, 0.68, 1.575, 0.055, Color("e3cfa6"), 1, 6)
		local.generate_normals()
		var sub := local.commit()
		st.append_from(sub, 0, placement)
	var mesh := MeshInstance3D.new()
	mesh.name = "CraftPergolaLinen"
	mesh.mesh = st.commit()
	mesh.material_override = cloth_material()
	mesh.extra_cull_margin = 0.05
	DetailLod.bind(mesh, DetailLod.GALLERY)
	parent.add_child(mesh)


static func install_courtyard_trellis(renderer, root: Node3D, plan: Dictionary) -> void:
	var tiles: Array = plan.get("tiles", [])
	if tiles.is_empty():
		return
	var fountain: Dictionary = plan.get("fountain", {})
	var planters: Array = plan.get("planters", [])
	var chosen := Vector2.ZERO
	var chosen_yaw := 0.0
	var found := false
	for tile: Variant in tiles:
		var center := Vector2.ZERO
		var yaw := 0.0
		var size := Vector2.ZERO
		if tile is Rect2:
			center = (tile as Rect2).get_center()
			size = (tile as Rect2).size
		elif tile is Dictionary:
			var r_box: Rect2 = Frame.rect(tile)
			center = Vector2(tile.center) + r_box.get_center().rotated(-float(tile.angle))
			yaw = float(tile.angle)
			size = r_box.size
		if minf(size.x, size.y) < 1.20:
			continue
		if not fountain.is_empty() and center.distance_to(Vector2(fountain.at)) < 1.65:
			continue
		var blocked := false
		for p: Dictionary in planters:
			if center.distance_to(Vector2(p.at)) < float(p.radius) + 0.58:
				blocked = true
				break
		if blocked:
			continue
		if not renderer.promenade.doors_clear(renderer.state, center, 1.05):
			continue
		if not renderer._clearance_at(center, "", 0.60):
			continue
		chosen = center
		chosen_yaw = yaw
		found = true
		break
	if not found:
		return

	var base_y := float(renderer.state.ground_height(chosen))
	var trellis := Node3D.new()
	trellis.name = "CourtyardGrapeTrellis"
	trellis.position = Vector3(chosen.x, base_y, chosen.y)
	trellis.rotation.y = chosen_yaw
	root.add_child(trellis)
	var wood: Material = BridgeCraft.timber_material(renderer, Color("9d7750"))
	var wood_dark: Material = BridgeCraft.timber_material(renderer, Color("7d5d3f"))
	var basis := Basis(Vector3.UP, chosen_yaw)
	# 4 slender corner posts grounded solidly into terrain (no floating on sloped courtyards).
	for px: float in [-0.54, 0.54]:
		for pz: float in [-0.38, 0.38]:
			var world_p := chosen + Vector2((basis * Vector3(px, 0, pz)).x, (basis * Vector3(px, 0, pz)).z)
			var foot_y := float(renderer.state.ground_height(world_p)) - base_y - 0.06
			var h := 2.22 - foot_y
			renderer._box(trellis, Vector3(0.078, h, 0.078), Vector3(px, foot_y + h * 0.5, pz), wood_dark)
	# Perimeter beams & 5 overhead grape-trellis rafters.
	for pz: float in [-0.38, 0.38]:
		renderer._box(trellis, Vector3(1.30, 0.088, 0.088), Vector3(0, 2.22, pz), wood_dark)
	for px: float in [-0.54, 0.54]:
		renderer._box(trellis, Vector3(0.082, 0.082, 0.96), Vector3(px, 2.22, 0), wood_dark)
	for i in range(5):
		var rx := lerpf(-0.50, 0.50, float(i) / 4.0)
		renderer._box(trellis, Vector3(0.050, 0.060, 1.00), Vector3(rx, 2.29, 0), wood)
	# Draped linen sun-sail cloth between rafters with breeze micro-flutter.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_catenary_strip(st, -0.48, -0.03, -0.38, 0.38, 2.305, 0.068, Color("f0e4c8"), 2, 6)
	_catenary_strip(st, 0.03, 0.48, -0.38, 0.38, 2.305, 0.068, Color("e5d4b0"), 2, 6)
	st.generate_normals()
	var cloth := MeshInstance3D.new()
	cloth.name = "CourtyardTrellisLinen"
	cloth.mesh = st.commit()
	cloth.material_override = cloth_material()
	cloth.extra_cull_margin = 0.05
	trellis.add_child(cloth)
	# Climbing grapevine leaf tufts along the trellis eaves & upper posts.
	for side: float in [-1.0, 1.0]:
		for i in range(3):
			var at := Vector3(side * (0.52 - float(i) * 0.18), 2.32 + sin(float(i) * 1.9) * 0.025, side * 0.38)
			renderer._crown(trellis, at, Vector3(0.14, 0.075, 0.12), Color("678958") if i % 2 == 0 else Color("7c9b64"))
		renderer._crown(trellis, Vector3(side * 0.54, 1.74, side * 0.38), Vector3(0.10, 0.20, 0.10), Color("5d7f50"))
	DetailLod.bind_tree(trellis, DetailLod.GALLERY)
