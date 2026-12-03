extends RefCounted
## Handcrafted Swiss Alpine architectural micro-details for chalets & mountain lodges:
## - Sculpted stepped-curve deep-eave timber corbels (深挑檐雕花弧形木托架)
## - Organic Alpine geranium window & balcony flower boxes with rounded blossom clusters & trailing vines (窗台天竺葵花箱)
## - Upper-floor carved timber chalet balconies (木质二层阳台护栏)
## - Grounded external tapered stone hearth chimneys (外置石砌壁炉烟囱)
## Purely visual geometry; all meshes use explicit materials & finite vertices.

const Wall = preload("res://scripts/visual/city_creation_wall_material.gd")
const GERANIUM_REDS := [Color("c93b39"), Color("df564e"), Color("b82f34"), Color("f0e6d9")]
static var _corbel_cache: Dictionary = {}
static var _tuft_cache: ArrayMesh
static var _blossom_cache: ArrayMesh
static var _vine_cache: ArrayMesh


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, out_hint: Vector3) -> void:
	if (c - a).cross(b - a).dot(out_hint) >= 0.0:
		st.add_vertex(a); st.add_vertex(b); st.add_vertex(c)
	else:
		st.add_vertex(a); st.add_vertex(c); st.add_vertex(b)


static func _corbel_mesh(reach: float, depth: float, thickness: float) -> ArrayMesh:
	var key := Vector3i(roundi(reach * 1000.0), roundi(depth * 1000.0), roundi(thickness * 1000.0))
	if _corbel_cache.has(key):
		return _corbel_cache[key]
	# Sculpted Swiss Alpine stepped-scroll ogee profile in local (z, y); z=-0.018 anchors cleanly into wall.
	var r := maxf(0.10, reach)
	var d := maxf(0.18, depth)
	var pts := PackedVector2Array([
		Vector2(-0.018, 0.0), Vector2(r, 0.0), Vector2(r, -0.048),
		Vector2(r * 0.87, -0.082), Vector2(r * 0.76, -0.064), Vector2(r * 0.62, -0.105),
		Vector2(r * 0.44, -0.132), Vector2(r * 0.28, -0.184), Vector2(r * 0.13, -0.236),
		Vector2(0.036, -d), Vector2(-0.018, -d),
	])
	var hw := thickness * 0.5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var indices := Geometry2D.triangulate_polygon(pts)
	for i in range(0, indices.size(), 3):
		var p0 := pts[indices[i]]; var p1 := pts[indices[i + 1]]; var p2 := pts[indices[i + 2]]
		_tri(st, Vector3(hw, p0.y, p0.x), Vector3(hw, p1.y, p1.x), Vector3(hw, p2.y, p2.x), Vector3.RIGHT)
		_tri(st, Vector3(-hw, p0.y, p0.x), Vector3(-hw, p1.y, p1.x), Vector3(-hw, p2.y, p2.x), Vector3.LEFT)
	var n := pts.size()
	for i in range(n):
		var p0 := pts[i]; var p1 := pts[(i + 1) % n]
		var edge := p1 - p0
		var out2 := Vector2(-edge.y, edge.x)
		var out3 := Vector3(0.0, out2.y, out2.x)
		var a := Vector3(-hw, p0.y, p0.x); var b := Vector3(hw, p0.y, p0.x)
		var c := Vector3(hw, p1.y, p1.x); var dd := Vector3(-hw, p1.y, p1.x)
		_tri(st, a, b, c, out3)
		_tri(st, a, c, dd, out3)
	st.generate_normals()
	st.index()
	var mesh := st.commit()
	_corbel_cache[key] = mesh
	return mesh


static func _dome_into(st: SurfaceTool, center: Vector3, radii: Vector3, sides: int, wobble: float = 0.0) -> void:
	var rings: Array[Vector2] = [
		Vector2(0.66, -0.70), Vector2(1.00, -0.10), Vector2(0.76, 0.62),
	]
	var ring_pts: Array = []
	for r_idx in range(rings.size()):
		var row: Array[Vector3] = []
		var rr: float = rings[r_idx].x
		var ry: float = rings[r_idx].y
		for s in range(sides):
			var ang := float(s) * TAU / float(sides) + float(r_idx) * 0.35
			var mod := 1.0 + sin(ang * 3.0 + float(r_idx)) * wobble
			row.append(center + Vector3(cos(ang) * radii.x * rr * mod, ry * radii.y, sin(ang) * radii.z * rr * mod))
		ring_pts.append(row)
	var top := center + Vector3(0.0, radii.y, 0.0)
	var bot := center + Vector3(0.0, -radii.y * 0.92, 0.0)
	for s in range(sides):
		var ns := (s + 1) % sides
		for r_idx in range(rings.size() - 1):
			var a: Vector3 = ring_pts[r_idx][s]; var b: Vector3 = ring_pts[r_idx][ns]
			var c: Vector3 = ring_pts[r_idx + 1][ns]; var d: Vector3 = ring_pts[r_idx + 1][s]
			var hint := ((a + b + c + d) * 0.25 - center).normalized()
			_tri(st, a, b, c, hint); _tri(st, a, c, d, hint)
		var u0: Vector3 = ring_pts[-1][s]; var u1: Vector3 = ring_pts[-1][ns]
		_tri(st, u0, u1, top, ((u0 + u1 + top) / 3.0 - center).normalized())
		var l0: Vector3 = ring_pts[0][s]; var l1: Vector3 = ring_pts[0][ns]
		_tri(st, l0, l1, bot, ((l0 + l1 + bot) / 3.0 - center).normalized())


static func _tuft_mesh() -> ArrayMesh:
	if _tuft_cache != null:
		return _tuft_cache
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_dome_into(st, Vector3.ZERO, Vector3(0.062, 0.046, 0.058), 6, 0.10)
	st.generate_normals()
	st.index()
	_tuft_cache = st.commit()
	return _tuft_cache


static func _blossom_mesh() -> ArrayMesh:
	if _blossom_cache != null:
		return _blossom_cache
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_dome_into(st, Vector3(0.0, 0.010, 0.0), Vector3(0.025, 0.021, 0.025), 5, 0.08)
	for k in range(3):
		var a := float(k) * TAU / 3.0 + 0.35
		_dome_into(st, Vector3(cos(a) * 0.018, -0.002, sin(a) * 0.018), Vector3(0.021, 0.018, 0.021), 5, 0.08)
	st.generate_normals()
	st.index()
	_blossom_cache = st.commit()
	return _blossom_cache


static func _vine_mesh() -> ArrayMesh:
	if _vine_cache != null:
		return _vine_cache
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Three staggered folded-leaf tufts hanging gracefully down from origin (planter rim)
	var leaves := [
		[Vector3(0.0, 0.0, 0.0), Vector3(0.0, -0.055, 0.030), 0.036, 0.0],
		[Vector3(-0.014, -0.032, 0.018), Vector3(-0.026, -0.095, 0.034), 0.030, -0.25],
		[Vector3(0.014, -0.044, 0.020), Vector3(0.020, -0.112, 0.028), 0.026, 0.22],
	]
	for lf: Array in leaves:
		var root_p: Vector3 = lf[0]; var tip: Vector3 = lf[1]; var w: float = lf[2]; var tilt: float = lf[3]
		var mid := root_p.lerp(tip, 0.45)
		var side := Vector3(cos(tilt), 0.0, sin(tilt)) * w
		var crease := Vector3(0.0, 0.006, 0.010)
		var l_pt := mid - side; var r_pt := mid + side; var ridge := mid + crease
		for flip: float in [1.0, -1.0]:
			var h := Vector3(0.0, 0.2, 1.0) * flip
			_tri(st, root_p, l_pt, ridge, h); _tri(st, l_pt, tip, ridge, h)
			_tri(st, root_p, ridge, r_pt, h); _tri(st, ridge, tip, r_pt, h)
	st.generate_normals()
	st.index()
	_vine_cache = st.commit()
	return _vine_cache


static func _mesh_node(parent: Node3D, mesh: Mesh, at: Vector3, mat: Material, node_name: String) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.name = node_name
	n.mesh = mesh
	n.material_override = mat
	n.position = at
	parent.add_child(n, true)
	return n


static func eave_corbels(r, parent: Node3D, cedar: Material, top_y: float, wall_z: float, xs: Array, reach: float = 0.24, facing: float = 1.0) -> void:
	var mesh := _corbel_mesh(reach, 0.28, 0.068)
	var yaw := 0.0 if facing >= 0.0 else PI
	for x: float in xs:
		var n := _mesh_node(parent, mesh, Vector3(x, top_y, wall_z), cedar, "SwissCorbelBracket")
		n.rotation.y = yaw


static func side_eave_corbels(r, parent: Node3D, cedar: Material, top_y: float, wall_x: float, zs: Array, reach: float = 0.22, facing: float = 1.0) -> void:
	var mesh := _corbel_mesh(reach, 0.26, 0.064)
	var yaw := PI * 0.5 if facing >= 0.0 else -PI * 0.5
	for z: float in zs:
		var n := _mesh_node(parent, mesh, Vector3(wall_x, top_y, z), cedar, "SwissSideCorbelBracket")
		n.rotation.y = yaw


static func geranium_box(r, parent: Node3D, cx: float, sill_y: float, z_front: float, width: float, cedar: Material, dark_cedar: Material, iron: Material, seed_val: int = 0) -> void:
	var box := Node3D.new()
	box.name = "AlpineGeraniumBox"
	parent.add_child(box)
	var w := clampf(width, 0.46, 1.12)
	var soil: Material = r._material(Color("4e3e30"))
	var leaf_a: Material = r._material(Color("3c663e"))
	var leaf_b: Material = r._material(Color("527f4e"))
	# Timber planter trough with beveled rim and slat ribs
	r._box(box, Vector3(w, 0.108, 0.148), Vector3(cx, sill_y + 0.054, z_front), cedar)
	r._box(box, Vector3(w + 0.028, 0.024, 0.168), Vector3(cx, sill_y + 0.110, z_front), dark_cedar)
	r._box(box, Vector3(w - 0.036, 0.020, 0.108), Vector3(cx, sill_y + 0.112, z_front), soil)
	for frac: float in [-0.30, 0.0, 0.30]:
		r._box(box, Vector3(0.026, 0.102, 0.016), Vector3(cx + frac * w, sill_y + 0.054, z_front + 0.075), dark_cedar)
	# Forged iron brackets firmly anchoring box to sill/rail (zero floating)
	for side: float in [-1.0, 1.0]:
		var bx := cx + side * (w * 0.36)
		r._box(box, Vector3(0.024, 0.020, 0.155), Vector3(bx, sill_y - 0.008, z_front - 0.018), iron)
		r._box(box, Vector3(0.024, 0.078, 0.024), Vector3(bx, sill_y - 0.044, z_front - 0.082), iron)
	# Organic rounded Alpine ivy mounds, graceful trailing vine tufts & multi-floret geranium umbels
	var tuft_m := _tuft_mesh()
	var blossom_m := _blossom_mesh()
	var vine_m := _vine_mesh()
	var count := clampi(int(round(w / 0.140)), 4, 7)
	for i in range(count):
		var t := (float(i) / maxf(1.0, float(count - 1))) - 0.5
		var lx := cx + t * (w - 0.12)
		var ly := sill_y + 0.138 + sin(float(i * 2 + seed_val)) * 0.012
		var lz := z_front + 0.006 + cos(float(i * 3 + seed_val)) * 0.018
		var leaf := _mesh_node(box, tuft_m, Vector3(lx, ly, lz), leaf_a if i % 2 == 0 else leaf_b, "AlpineFoliageTuft")
		leaf.rotation = Vector3(0.0, float(i) * 1.15 + float(seed_val) * 0.4, 0.0)
		leaf.scale = Vector3(1.08 + sin(float(i + seed_val)) * 0.14, 0.96, 1.04)
		if i % 2 == 1:
			var vine := _mesh_node(box, vine_m, Vector3(lx, sill_y + 0.114, z_front + 0.074), leaf_a, "AlpineTrailingVine")
			vine.rotation.y = sin(float(i * 3 + seed_val)) * 0.28
		var b_idx := posmod(seed_val + i * 3, 7)
		var bloom_col: Color = GERANIUM_REDS[3] if b_idx == 6 else GERANIUM_REDS[posmod(b_idx, 3)]
		var bloom_mat: Material = r._material(bloom_col)
		var bloom := _mesh_node(box, blossom_m, Vector3(lx, ly + 0.036, lz + 0.016), bloom_mat, "AlpineGeraniumUmbel")
		bloom.rotation = Vector3(0.18, float(i) * 1.3 + float(seed_val) * 0.7, 0.10)
		if i % 2 == 0:
			var side_b := _mesh_node(box, blossom_m, Vector3(lx + 0.026, ly + 0.016, z_front + 0.056), bloom_mat, "AlpineGeraniumSpray")
			side_b.scale = Vector3.ONE * 0.78
			side_b.rotation = Vector3(0.32, float(i) * 0.9, -0.18)


static func chalet_balcony(r, parent: Node3D, cedar: Material, dark_cedar: Material, iron: Material, width: float = 1.72, depth: float = 0.34, deck_y: float = 0.15, rail_h: float = 0.45, with_planter: bool = true, seed_val: int = 0) -> void:
	var bal := Node3D.new()
	bal.name = "ChaletTimberBalcony"
	parent.add_child(bal)
	var half_w := width * 0.5
	var rail_z := depth - 0.04
	var top_y := deck_y + rail_h
	# Cantilevered timber floor slab anchored into wall
	r._box(bal, Vector3(width, 0.082, depth + 0.08), Vector3(0.0, deck_y, depth * 0.5 - 0.04), cedar)
	r._box(bal, Vector3(width + 0.03, 0.034, 0.032), Vector3(0.0, deck_y - 0.010, depth + 0.008), dark_cedar)
	# Underside sculpted floor-joist corbels supporting the balcony deck
	var joist_m := _corbel_mesh(depth + 0.02, 0.18, 0.064)
	for jx: float in [-half_w + 0.14, 0.0, half_w - 0.14]:
		_mesh_node(bal, joist_m, Vector3(jx, deck_y - 0.04, 0.0), dark_cedar, "BalconyJoistCorbel")
	# Corner newel posts with pyramidal cap blocks & side return rails into wall
	for side: float in [-1.0, 1.0]:
		var px := side * (half_w - 0.06)
		r._box(bal, Vector3(0.072, rail_h + 0.05, 0.072), Vector3(px, deck_y + (rail_h + 0.05) * 0.5, rail_z), dark_cedar)
		r._box(bal, Vector3(0.090, 0.032, 0.090), Vector3(px, top_y + 0.048, rail_z), cedar)
		r._box(bal, Vector3(0.048, 0.048, depth), Vector3(px, top_y, depth * 0.5), cedar)
		r._box(bal, Vector3(0.038, 0.038, depth), Vector3(px, deck_y + 0.11, depth * 0.5), dark_cedar)
	# Molded top handrail, lower sill rail, and mid accent bar
	r._box(bal, Vector3(width + 0.02, 0.052, 0.084), Vector3(0.0, top_y, rail_z), cedar)
	r._box(bal, Vector3(width - 0.08, 0.042, 0.052), Vector3(0.0, deck_y + 0.105, rail_z), dark_cedar)
	# Traditional Swiss flat-sawn vertical timber plank balusters
	var slat_count := 9
	var slat_h := rail_h - 0.14
	var slat_cy := deck_y + 0.125 + slat_h * 0.5
	for i in range(slat_count):
		var sx := lerpf(-(half_w - 0.16), half_w - 0.16, float(i) / float(slat_count - 1))
		var slat_w := 0.078 if i % 2 == 0 else 0.056
		r._box(bal, Vector3(slat_w, slat_h, 0.024), Vector3(sx, slat_cy, rail_z), cedar if i % 2 == 0 else dark_cedar)
		if i % 2 == 0:
			var diamond: MeshInstance3D = r._box(bal, Vector3(0.044, 0.044, 0.032), Vector3(sx, slat_cy, rail_z + 0.004), dark_cedar)
			diamond.rotation.z = PI * 0.25
	if with_planter:
		geranium_box(r, bal, 0.0, top_y - 0.125, rail_z + 0.075, 0.78, cedar, dark_cedar, iron, seed_val)


static func maybe_add_stone_chimney(r, frame: Node3D, house: Dictionary, cell: Dictionary, front: Vector2i, roof_y: float, stone: Material, slate: Material, dark_stone: Material) -> void:
	# Build at most one grounded external stone hearth chimney per house on its primary top cell.
	var best_id := ""
	var best_rank := Vector3i(-1, 9999, 9999)
	for c: Dictionary in house.get("cells", []):
		if str(c.get("kind", "")) != "room":
			continue
		var lv := int(c.level); var cx := int(c.x); var cz := int(c.z)
		if lv > best_rank.x or (lv == best_rank.x and (cx < best_rank.y or (cx == best_rank.y and cz < best_rank.z))):
			best_rank = Vector3i(lv, cx, cz)
			best_id = str(c.id)
	if str(cell.id) != best_id:
		return
	var side_sign := 0.0
	for candidate: float in [1.0, -1.0]:
		var dir := Vector2i(front.y * int(candidate), -front.x * int(candidate))
		var occupied := false
		for other: Dictionary in house.get("cells", []):
			if int(other.x) == int(cell.x) + dir.x and int(other.z) == int(cell.z) + dir.y:
				occupied = true; break
		if not occupied:
			side_sign = candidate; break
	if is_zero_approx(side_sign):
		return
	var chim := Node3D.new()
	chim.name = "AlpineExternalStoneChimney"
	frame.add_child(chim)
	var flue_dark: Material = r._material(Color("2b2926"))
	var bx := side_sign * 0.99; var bz := -0.60; var foot_y := -0.52; var hearth_h := 1.15; var shaft_top := roof_y + 0.86
	var base_h := hearth_h - foot_y
	r._box(chim, Vector3(0.42, base_h, 0.50), Vector3(bx, foot_y + base_h * 0.5, bz), stone)
	r._box(chim, Vector3(0.37, 0.16, 0.44), Vector3(bx - side_sign * 0.02, hearth_h + 0.08, bz), dark_stone)
	var mid_bot := hearth_h + 0.16
	var mid_h := maxf(0.55, shaft_top - mid_bot)
	r._box(chim, Vector3(0.31, mid_h, 0.36), Vector3(bx - side_sign * 0.03, mid_bot + mid_h * 0.5, bz), stone)
	r._box(chim, Vector3(0.35, 0.085, 0.40), Vector3(bx - side_sign * 0.03, roof_y + 0.24, bz), dark_stone)
	r._box(chim, Vector3(0.39, 0.075, 0.44), Vector3(bx - side_sign * 0.03, shaft_top + 0.035, bz), dark_stone)
	r._box(chim, Vector3(0.20, 0.05, 0.24), Vector3(bx - side_sign * 0.03, shaft_top + 0.08, bz), flue_dark)
	for sx: float in [-0.125, 0.125]:
		for sz: float in [-0.145, 0.145]:
			r._box(chim, Vector3(0.058, 0.145, 0.058), Vector3(bx - side_sign * 0.03 + sx, shaft_top + 0.145, bz + sz), stone)
	r._box(chim, Vector3(0.45, 0.052, 0.50), Vector3(bx - side_sign * 0.03, shaft_top + 0.24, bz), slate)
	r._box(chim, Vector3(0.34, 0.032, 0.39), Vector3(bx - side_sign * 0.03, shaft_top + 0.278, bz), slate)
