extends Node3D
## Handcrafted 3D Roof Weathervanes & Woven-Linen Street Awnings ("屋脊风向标与亚麻遮阳篷"):
## - Antique-bronze wind-turning weathervanes mounted cleanly on roof peaks of select taller/civic houses
## - Sloped woven-linen sun awnings over exposed ground-floor street facades (bakeries, cafes, cottages)
## Pure read-only 3D craft layer; zero State writes; zero collision/picking interference.

const SafeInstances = preload("res://scripts/visual/city_creation_safe_instances.gd")
const HouseFrame = preload("res://scripts/world/city_creation_house_frame.gd")
const ArtisanTextures = preload("res://scripts/visual/city_creation_artisan_textures.gd")

const MAX_VANES := 28
const MAX_AWNINGS := 44

var demo: Node3D
var _posts: MultiMeshInstance3D
var _vanes: MultiMeshInstance3D
var _awnings: MultiMeshInstance3D
var _vane_anchors: Array[Dictionary] = []
var _stamp: Array = []
var _time := 0.0


static func install(owner: Node3D) -> Node3D:
	var node = load("res://scripts/visual/city_creation_roof_craft.gd").new()
	node.name = "ArchitecturalRoofCraft"
	node.demo = owner
	owner.add_child(node)
	owner.set_meta("roof_craft", node)
	return node


func _ready() -> void:
	_build_weathervane_meshes()
	_build_awning_mesh()


func _build_weathervane_meshes() -> void:
	var bronze_mat := StandardMaterial3D.new()
	bronze_mat.albedo_color = Color("b99556")
	bronze_mat.metallic = 0.62
	bronze_mat.roughness = 0.36
	var bronze_tex: Texture2D = ArtisanTextures.get_texture("bronze")
	if bronze_tex != null:
		bronze_mat.albedo_texture = bronze_tex
		bronze_mat.uv1_triplanar = true

	# Static vertical iron/bronze spire + cardinal crossbar
	var st_post := SurfaceTool.new()
	st_post.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_box(st_post, Vector3(0.036, 0.56, 0.036), Vector3(0.0, 0.28, 0.0))
	_add_box(st_post, Vector3(0.095, 0.055, 0.095), Vector3(0.0, 0.04, 0.0))
	_add_box(st_post, Vector3(0.075, 0.075, 0.075), Vector3(0.0, 0.20, 0.0))
	_add_box(st_post, Vector3(0.28, 0.020, 0.020), Vector3(0.0, 0.34, 0.0))
	_add_box(st_post, Vector3(0.020, 0.020, 0.28), Vector3(0.0, 0.34, 0.0))
	var post_mesh := st_post.commit()

	_posts = MultiMeshInstance3D.new()
	_posts.name = "WeathervaneSpires"
	_posts.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var pmm := MultiMesh.new()
	pmm.transform_format = MultiMesh.TRANSFORM_3D
	pmm.mesh = post_mesh
	SafeInstances.initialize(pmm, MAX_VANES)
	_posts.multimesh = pmm
	_posts.material_override = bronze_mat
	add_child(_posts)

	# Rotating directional arrow + swallowtail pennant
	var st_vane := SurfaceTool.new()
	st_vane.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_box(st_vane, Vector3(0.48, 0.024, 0.022), Vector3(0.0, 0.0, 0.0))
	# Arrowhead at +X
	_add_tri_prism(st_vane, Vector3(0.24, 0.0, 0.0), Vector3(0.36, 0.0, 0.0), 0.068, 0.018)
	# Tail pennant at -X
	_add_box(st_vane, Vector3(0.15, 0.11, 0.016), Vector3(-0.20, 0.025, 0.0))
	var vane_mesh := st_vane.commit()

	_vanes = MultiMeshInstance3D.new()
	_vanes.name = "WeathervaneArrows"
	_vanes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var vmm := MultiMesh.new()
	vmm.transform_format = MultiMesh.TRANSFORM_3D
	vmm.mesh = vane_mesh
	SafeInstances.initialize(vmm, MAX_VANES)
	_vanes.multimesh = vmm
	_vanes.material_override = bronze_mat
	add_child(_vanes)


func _build_awning_mesh() -> void:
	# Sloped woven-linen awning canopy (width 1.12m, projection 0.48m, gentle drop + front valance)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw := 0.56
	var proj := 0.46
	var top_y := 0.24
	var front_y := 0.04
	var val_y := -0.09
	var n_top := Vector3(0.0, 0.90, 0.44).normalized()
	# Top sloped canopy
	_quad(st, Vector3(-hw, top_y, 0.0), Vector3(hw, top_y, 0.0), Vector3(hw, front_y, proj), Vector3(-hw, front_y, proj), n_top)
	# Front valance skirt
	_quad(st, Vector3(-hw, front_y, proj), Vector3(hw, front_y, proj), Vector3(hw, val_y, proj), Vector3(-hw, val_y, proj), Vector3(0.0, 0.0, 1.0))
	# Triangular side gussets
	_tri(st, Vector3(-hw, top_y, 0.0), Vector3(-hw, front_y, proj), Vector3(-hw, front_y, 0.0), Vector3(-1.0, 0.0, 0.0))
	_tri(st, Vector3(hw, top_y, 0.0), Vector3(hw, front_y, 0.0), Vector3(hw, front_y, proj), Vector3(1.0, 0.0, 0.0))
	var mesh := st.commit()

	_awnings = MultiMeshInstance3D.new()
	_awnings.name = "WovenLinenAwnings"
	_awnings.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var amm := MultiMesh.new()
	amm.transform_format = MultiMesh.TRANSFORM_3D
	amm.use_colors = true
	amm.mesh = mesh
	SafeInstances.initialize(amm, MAX_AWNINGS)
	_awnings.multimesh = amm
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.92
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var linen_tex: Texture2D = ArtisanTextures.get_texture("linen")
	if linen_tex != null:
		mat.albedo_texture = linen_tex
		mat.uv1_triplanar = true
		mat.uv1_scale = Vector3(1.6, 1.6, 1.6)
	_awnings.material_override = mat
	add_child(_awnings)


func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3) -> void:
	for v: Vector3 in [a, b, c, a, c, d]:
		st.set_normal(n)
		st.add_vertex(v)


func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3) -> void:
	for v: Vector3 in [a, b, c]:
		st.set_normal(n)
		st.add_vertex(v)


func _add_box(st: SurfaceTool, sz: Vector3, ctr: Vector3) -> void:
	var h := sz * 0.5
	var p := [
		ctr + Vector3(-h.x, -h.y, h.z), ctr + Vector3(h.x, -h.y, h.z),
		ctr + Vector3(h.x, h.y, h.z), ctr + Vector3(-h.x, h.y, h.z),
		ctr + Vector3(-h.x, -h.y, -h.z), ctr + Vector3(h.x, -h.y, -h.z),
		ctr + Vector3(h.x, h.y, -h.z), ctr + Vector3(-h.x, h.y, -h.z),
	]
	_quad(st, p[0], p[1], p[2], p[3], Vector3.BACK)
	_quad(st, p[5], p[4], p[7], p[6], Vector3.FORWARD)
	_quad(st, p[4], p[0], p[3], p[7], Vector3.LEFT)
	_quad(st, p[1], p[5], p[6], p[2], Vector3.RIGHT)
	_quad(st, p[3], p[2], p[6], p[7], Vector3.UP)
	_quad(st, p[4], p[5], p[1], p[0], Vector3.DOWN)


func _add_tri_prism(st: SurfaceTool, base_c: Vector3, tip: Vector3, half_h: float, half_t: float) -> void:
	var u := Vector3(0.0, half_h, 0.0)
	var zf := Vector3(0.0, 0.0, half_t)
	_tri(st, base_c - u + zf, tip + zf, base_c + u + zf, Vector3.BACK)
	_tri(st, base_c + u - zf, tip - zf, base_c - u - zf, Vector3.FORWARD)


func _roof_apex_for_house(house: Dictionary) -> Variant:
	var hid := str(house.get("id", ""))
	if demo != null and demo.town != null and demo.town.house_roots.has(hid):
		var hnode: Node3D = demo.town.house_roots[hid]
		if is_instance_valid(hnode):
			if hnode.has_meta("artisan_roof_apex"):
				var local_apex: Vector3 = hnode.get_meta("artisan_roof_apex")
				return hnode.global_transform * local_apex
			var best_y := -1e9
			var best_p := Vector3.ZERO
			for child: Node in hnode.find_children("*", "MeshInstance3D", true, false):
				var mi := child as MeshInstance3D
				if mi == null or mi.mesh == null or not mi.visible:
					continue
				if not ("Roof" in mi.name or "roof" in mi.name or mi.has_meta("creation_tiled_roof")):
					continue
				var aabb: AABB = mi.get_aabb()
				var top_local := Vector3(aabb.get_center().x, aabb.end.y, aabb.get_center().z)
				var top_world: Vector3 = mi.global_transform * top_local
				if top_world.y > best_y:
					best_y = top_world.y
					best_p = top_world
			if best_y > -1e8:
				return best_p
	return null


func _build_ground_grid(city: RefCounted) -> Dictionary:
	var grid: Dictionary = {}
	for h: Dictionary in city.houses:
		var hid := str(h.get("id", ""))
		for c: Dictionary in h.get("cells", []):
			if int(c.get("level", 0)) != 0:
				continue
			var p: Vector2 = HouseFrame.center(h, c)
			var k := Vector2i(roundi(p.x / 1.8), roundi(p.y / 1.8))
			if not grid.has(k):
				grid[k] = []
			grid[k].append({"id": hid, "p": p})
	return grid


func _cell_blocked_by_other_house(grid: Dictionary, owner_id: String, probe: Vector2) -> bool:
	var ck := Vector2i(roundi(probe.x / 1.8), roundi(probe.y / 1.8))
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var bucket: Variant = grid.get(ck + Vector2i(dx, dz), null)
			if bucket == null:
				continue
			for row: Dictionary in bucket:
				if str(row.id) != owner_id and Vector2(row.p).distance_squared_to(probe) < 1.82:
					return true
	return false


func _rebuild(city: RefCounted) -> void:
	_vane_anchors.clear()
	var pmm := _posts.multimesh
	var amm := _awnings.multimesh
	var aw_colors := [Color("c96f53"), Color("5a7d6a"), Color("d9b26f"), Color("5b7382"), Color("b86d67"), Color("e8dcc4")]
	var ground_grid := _build_ground_grid(city)
	var vi := 0
	var ai := 0

	for house: Dictionary in city.houses:
		var seed_v := int(house.get("seed", 0))
		var role := str(house.get("role", "residential"))
		var cells: Array = house.get("cells", [])
		if cells.is_empty():
			continue

		# 1. Weathervane on tall/civic/bakery/workshop or periodic houses
		var max_lv := 0
		for c: Dictionary in cells:
			if str(c.get("kind", "")) == "room":
				max_lv = maxi(max_lv, int(c.get("level", 0)))
		var wants_vane := role in ["bakery", "workshop", "cafe"] or max_lv >= 1 or posmod(seed_v, 3) == 0
		var hid_v := str(house.get("id", ""))
		if wants_vane and demo != null and demo.town != null and demo.town.house_roots.has(hid_v):
			var hn: Node3D = demo.town.house_roots[hid_v]
			if is_instance_valid(hn) and bool(hn.get_meta("artisan_rf_stats", {}).get("vane", false)):
				wants_vane = false
		if vi < MAX_VANES and wants_vane:
			var apex: Variant = _roof_apex_for_house(house)
			if apex is Vector3:
				var pos: Vector3 = apex + Vector3(0.0, -0.02, 0.0)
				SafeInstances.safe_set_instance(pmm, vi, Transform3D(Basis.IDENTITY, pos))
				_vane_anchors.append({"pos": pos + Vector3(0.0, 0.50, 0.0), "phase": float(posmod(seed_v * 17, 100)) * 0.0628})
				vi += 1

		# 2. Woven-linen street awning on exposed ground-floor street facade (skip if MarketAwning already owns this house)
		var has_market_awning: bool = demo != null and demo.town != null and demo.town.cafes != null and bool(demo.town.cafes.roots.has(hid_v))
		var wants_awning: bool = (not has_market_awning) and (role in ["bakery", "cafe", "workshop"] or posmod(seed_v, 2) == 0)
		if ai < MAX_AWNINGS and wants_awning:
			var occupied: Dictionary = {}
			for c: Dictionary in cells:
				if int(c.get("level", 0)) == 0:
					occupied[Vector2i(int(c.get("x", 0)), int(c.get("z", 0)))] = true
			var base_y := float(house.get("base_y", 0.0))
			var hid := str(house.get("id", ""))
			for c: Dictionary in cells:
				if int(c.get("level", 0)) != 0 or str(c.get("kind", "")) != "room":
					continue
				var gx := int(c.get("x", 0))
				var gz := int(c.get("z", 0))
				if occupied.has(Vector2i(gx, gz + 1)):
					continue
				var ctr2: Vector2 = HouseFrame.center(house, c)
				var fwd: Vector2 = HouseFrame.direction(house, Vector2(0.0, 1.0), c).normalized()
				var wall_pt := ctr2 + fwd * 0.89
				if _cell_blocked_by_other_house(ground_grid, hid, wall_pt + fwd * 0.45):
					continue
				var cell_yaw := HouseFrame.yaw(house) + HouseFrame.Hinge.cell_angle(house, c)
				var pos3 := Vector3(wall_pt.x, base_y + 1.14, wall_pt.y)
				var xf := Transform3D(Basis(Vector3.UP, cell_yaw), pos3)
				SafeInstances.safe_set_instance(amm, ai, xf)
				amm.set_instance_color(ai, aw_colors[posmod(seed_v + gx * 3 + gz * 5, aw_colors.size())])
				ai += 1
				break

	pmm.visible_instance_count = vi
	pmm.custom_aabb = AABB(Vector3(-40.0, -2.0, -40.0), Vector3(80.0, 32.0, 80.0))
	_vanes.multimesh.visible_instance_count = vi
	_vanes.multimesh.custom_aabb = pmm.custom_aabb
	_posts.visible = vi > 0
	_vanes.visible = vi > 0

	amm.visible_instance_count = ai
	amm.custom_aabb = AABB(Vector3(-40.0, -2.0, -40.0), Vector3(80.0, 24.0, 80.0))
	_awnings.visible = ai > 0


func _process(delta: float) -> void:
	if demo == null or demo.state == null:
		return
	if demo.edit_pending() or demo._edit_ui_pending or (demo.gallery != null and demo.gallery.busy):
		return
	var city: RefCounted = demo.state
	var root_count: int = demo.town.house_roots.size() if demo.town != null else 0
	var key := [city.get_instance_id(), city._wish_epoch, city.houses.size(), root_count]
	if key != _stamp:
		_stamp = key
		_rebuild(city)
	if _vane_anchors.is_empty():
		return
	_time += delta
	var vmm := _vanes.multimesh
	var wind_base := 0.45 + sin(_time * 0.28) * 0.35
	for i in range(_vane_anchors.size()):
		var row: Dictionary = _vane_anchors[i]
		var ang := wind_base + sin(_time * 0.95 + float(row.phase)) * 0.28 + cos(_time * 0.42 + float(row.phase) * 1.7) * 0.16
		SafeInstances.safe_set_instance(vmm, i, Transform3D(Basis(Vector3.UP, ang), Vector3(row.pos)))
