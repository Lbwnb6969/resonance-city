extends RefCounted
## Handcrafted roof & facade micro-details for high-elegance, courtyard and workshop buildings:
## procedural roof-ridge weathervanes, timber eave corbels, and windowsill flower boxes.
## Purely visual (zero picking/collision edits, zero State mutation, deterministic by seed & era).
const Wall = preload("res://scripts/visual/city_creation_wall_material.gd")
const Styles = preload("res://scripts/visual/city_creation_house_styles.gd")
const DetailLod = preload("res://scripts/visual/city_creation_detail_lod.gd")
const Hinge = preload("res://scripts/world/city_creation_house_hinge.gd")
const SHOPS := ["workshop", "atelier", "bakery", "garden_cafe"]
const BLOOMS := [Color("d97a63"), Color("ecd17e"), Color("9ca8d6"), Color("d88ca2")]


static func collect_bay(r, job, frame, wall: Node3D, side: Vector2i, view: Dictionary, width: float) -> void:
	var house: Dictionary = job.house
	if house.has("signature") or str(house.get("style", "")) == "round_tower": return
	if not is_zero_approx(Hinge.angle(house)) or int(house.get("corner_bevel", 0)) != 0 or int(house.get("overhang", 0)) != 0 or int(house.get("balcony_arc", 0)) != 0: return
	if width < 1.79 or not frame.retreats.is_empty() or not frame.cuts.is_empty() or wall.has_meta("guild_shop_window"): return
	var pending: Dictionary = job.root.get_meta("artisan_rf_pending", {})
	if pending.is_empty():
		pending = {"era": job.era, "palette": job.palette, "bays": [], "court_bays": 0}
		job.root.set_meta("artisan_rf_pending", pending)
	if bool(view.court): pending.court_bays += 1
	var openings: Array = []
	if wall.has_meta("layered_window"):
		for h: Dictionary in wall.get_meta("layered_window").get("openings", []):
			openings.append({"x": float(h.x), "sill_y": float(h.bottom), "sill_z": 0.165, "w": clampf(float(h.radius) * 2.0 + 0.08, 0.34, 0.50)})
	elif not wall.has_meta("entrance") and job.era in ["pastoral", "renaissance", "clockwork"]:
		var facade_seed: int = int(house.get("seed", 0)) + int(frame.x) * 17 + int(frame.z) * 31 + int(frame.level) * 7
		if posmod(facade_seed, 3) != 0:
			for wx: float in [-0.46, 0.46]:
				openings.append({"x": wx, "sill_y": 0.68, "sill_z": 0.19, "w": 0.44})
	var above: Dictionary = r._neighbor_cell(house, frame.cell, Vector2i.ZERO, 1)
	var is_eave: bool = above.is_empty() and not job.tower_ids.has(str(frame.cell.id)) and not job.dome_cells.has(str(frame.cell.id))
	pending.bays.append({"wall": frame.node.transform * wall.transform, "cell_id": str(frame.cell.id),
		"level": int(frame.level), "eave": is_eave, "court": bool(view.court), "door": wall.has_meta("entrance"), "side": side, "openings": openings})


static func build(r, root: Node3D, house: Dictionary) -> void:
	if not root.has_meta("artisan_rf_pending"): return
	var pending: Dictionary = root.get_meta("artisan_rf_pending")
	root.remove_meta("artisan_rf_pending")
	var id := str(house.id)
	var era := str(pending.get("era", "pastoral"))
	var palette: Array = pending.get("palette", [Color("e6d8bd"), Color("b86f54"), Color("7f6148")])
	var role := str(house.get("role", "residential"))
	var tier: int = int(r.state.level_tier(id))
	var is_workshop: bool = role in SHOPS
	var cells: Array = house.get("cells", [])
	var has_terrace: bool = cells.any(func(c: Dictionary) -> bool: return str(c.get("kind", "")) == "terrace")
	var has_court: bool = int(pending.court_bays) > 0 or has_terrace
	var is_elegant: bool = tier >= 2 or int(r.state.improvement_level(id)) >= 1 or cells.size() >= 3
	if not (is_elegant or has_court or is_workshop): return

	var seed_val: int = posmod(hash([id, house.origin, "artisan_rf/v1"]), 2147483647)
	var batches: Dictionary = {}
	var stats := {"vane": false, "corbels": 0, "flowerboxes": 0}
	var ridge := _find_roof_ridge(root)
	if bool(ridge.ok):
		root.set_meta("artisan_roof_apex", ridge.at)

	# 1. Procedural Roof Ridge Weathervane (屋脊风向标) — sparse deterministic siting on true main roof ridge.
	var want_vane := false
	if tier < 5 and root.get_meta("dome_cells", {}).is_empty() and not root.has_node("Conservatory"):
		if is_workshop: want_vane = posmod(seed_val, 3) == 0
		elif is_elegant or has_court: want_vane = posmod(seed_val, 4) == 0
	if want_vane and bool(ridge.ok):
		_build_weathervane(r, batches, ridge.at, era, seed_val)
		stats.vane = true

	# 2. Timber Eave Corbels (挑檐木托架) — skip if GableTrim timber_verge already placed brackets.
	var trim_id := str(root.get_meta("gable_trim", {}).get("id", ""))
	if trim_id != "timber_verge" and (is_workshop or has_court or tier >= 2 or posmod(seed_val / 13, 2) == 0):
		var timber_col: Color = palette[2].lerp(Color("6d4f37"), 0.55) if era != "modern_eco" else palette[2].lerp(Color("876544"), 0.45)
		var timber := Wall.component(r, timber_col, Wall.Kind.TIMBER)
		var bays_used := 0
		for bay: Dictionary in pending.bays:
			if not bool(bay.eave) or bays_used >= 5: continue
			if era == "clockwork" and not is_workshop and not has_court: continue
			_build_corbels(r, batches, bay.wall, timber, era, r.FLOOR)
			bays_used += 1; stats.corbels += 3

	# 3. Handcrafted Windowsill Flower Boxes (窗台花箱细部) — deterministic, sparse, never overlaps doors.
	var max_boxes: int = 1 if int(r.state.improvement_level(id)) >= 2 else (2 if (has_court or is_workshop or tier >= 2) else 1)
	var wood_box := Wall.component(r, palette[2].lerp(Color("9a714c"), 0.45), Wall.Kind.TIMBER)
	var iron := Wall.component(r, Color("434d4a"), Wall.Kind.METAL)
	var soil: Material = r._material(Color("524234"))
	var leaf_a: Material = r._material(Color("5d8151"))
	var leaf_b: Material = r._material(Color("739562"))
	var bloom_mat: Material = r._material(BLOOMS[posmod(seed_val / 29, BLOOMS.size())])
	var bay_idx := 0
	for bay: Dictionary in pending.bays:
		bay_idx += 1
		if stats.flowerboxes >= max_boxes: break
		if bool(bay.door) or bay.openings.is_empty(): continue
		if not bool(bay.court) and int(bay.level) == 0 and not is_workshop: continue
		if not bool(bay.court) and posmod(seed_val + bay_idx * 19, 3) != 0: continue
		var opening: Dictionary = bay.openings[posmod(seed_val + bay_idx, bay.openings.size())]
		_build_flowerbox(r, batches, bay.wall, opening, wood_box, iron, soil, leaf_a, leaf_b, bloom_mat, seed_val + bay_idx * 7)
		stats.flowerboxes += 1

	for mat: Material in batches:
		var part := MeshInstance3D.new()
		part.name = "ArtisanRoofFacadeCraft"
		part.mesh = batches[mat].commit()
		part.material_override = mat
		DetailLod.bind(part, DetailLod.GALLERY)
		root.add_child(part)
	if stats.vane or stats.corbels > 0 or stats.flowerboxes > 0:
		root.set_meta("artisan_roof_facade_craft", stats)
		root.set_meta("artisan_rf_stats", stats)


static func _find_roof_ridge(root: Node3D) -> Dictionary:
	var inverse := root.global_transform.affine_inverse()
	var max_y := -INF
	var pts: Array[Vector3] = []
	for mesh: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var nm := String(mesh.name)
		var parent_nm := String(mesh.get_parent().name) if mesh.get_parent() != null else ""
		if nm.contains("Dormer") or nm.contains("Skylight") or parent_nm.contains("Dormer") or parent_nm.contains("Skylight") or parent_nm.contains("Chimney"):
			continue
		var is_roof := nm == "JoinedRoofSurface" or nm == "GreekContinuousTileRoof" or nm.begins_with("AncientLowTileRoof") or bool(mesh.get_meta("creation_tiled_roof", false))
		if not is_roof or not mesh.mesh is ArrayMesh: continue
		var xf := inverse * mesh.global_transform
		for p: Vector3 in mesh.mesh.get_faces():
			var lp := xf * p
			if lp.y > max_y + 0.025: max_y = lp.y; pts.clear(); pts.append(lp)
			elif lp.y >= max_y - 0.025: pts.append(lp)
	if pts.is_empty() or not is_finite(max_y): return {"ok": false}
	var sum := Vector3.ZERO
	for p: Vector3 in pts: sum += p
	var center := sum / float(pts.size())
	var best := pts[0]; var best_d := INF
	for p: Vector3 in pts:
		var d := Vector2(p.x - center.x, p.z - center.z).length_squared()
		if d < best_d: best_d = d; best = p
	for chimney: Vector3 in root.get_meta("chimneys", []):
		if Vector2(best.x - chimney.x, best.z - chimney.z).length() < 0.55: return {"ok": false}
	return {"ok": true, "at": Vector3(best.x, max_y - 0.04, best.z)}


static func _build_weathervane(r, batches: Dictionary, at: Vector3, era: String, seed_val: int) -> void:
	var iron := Wall.component(r, Color("343d3b"), Wall.Kind.METAL)
	var brass := Wall.component(r, Color("b98d44"), Wall.Kind.METAL)
	var base_xf := Transform3D(Basis.IDENTITY, at)
	_add_box(r, batches, base_xf, iron, Vector3(0.085, 0.055, 0.085), Vector3(0, 0.025, 0))
	_add_box(r, batches, base_xf, iron, Vector3(0.024, 0.56, 0.024), Vector3(0, 0.30, 0))
	_add_box(r, batches, base_xf, brass, Vector3(0.048, 0.044, 0.048), Vector3(0, 0.27, 0))
	_add_box(r, batches, base_xf, iron, Vector3(0.24, 0.015, 0.015), Vector3(0, 0.34, 0))
	_add_box(r, batches, base_xf, iron, Vector3(0.015, 0.015, 0.24), Vector3(0, 0.34, 0))
	for pt: Vector3 in [Vector3(0.125, 0.34, 0), Vector3(-0.125, 0.34, 0), Vector3(0, 0.34, 0.125), Vector3(0, 0.34, -0.125)]:
		_add_box(r, batches, base_xf, brass, Vector3(0.024, 0.028, 0.024), pt)
	var yaw := float(posmod(seed_val / 7, 12)) * TAU / 12.0
	var vane_xf := Transform3D(Basis(Vector3.UP, yaw), at + Vector3(0, 0.49, 0))
	_add_box(r, batches, vane_xf, brass, Vector3(0.42, 0.018, 0.018), Vector3.ZERO)
	_add_box(r, batches, vane_xf, brass, Vector3(0.095, 0.055, 0.014), Vector3(0.18, 0.0, 0), Basis(Vector3.FORWARD, 0.35))
	_add_box(r, batches, vane_xf, brass, Vector3(0.095, 0.055, 0.014), Vector3(0.18, 0.0, 0), Basis(Vector3.FORWARD, -0.35))
	if era == "renaissance":
		_add_box(r, batches, vane_xf, brass, Vector3(0.13, 0.09, 0.014), Vector3(-0.15, 0.02, 0))
		_add_box(r, batches, vane_xf, iron, Vector3(0.055, 0.14, 0.016), Vector3(-0.19, 0.03, 0))
	elif era == "clockwork":
		_add_box(r, batches, vane_xf, brass, Vector3(0.12, 0.12, 0.016), Vector3(-0.16, 0.01, 0), Basis(Vector3.FORWARD, PI * 0.25))
	elif era == "modern_eco":
		_add_box(r, batches, vane_xf, iron, Vector3(0.16, 0.06, 0.014), Vector3(-0.14, 0.025, 0), Basis(Vector3.FORWARD, -0.18))
	else:
		_add_box(r, batches, vane_xf, brass, Vector3(0.14, 0.085, 0.014), Vector3(-0.16, 0.03, 0), Basis(Vector3.FORWARD, 0.22))
		_add_box(r, batches, vane_xf, brass, Vector3(0.08, 0.065, 0.014), Vector3(-0.12, 0.085, 0))
	_add_box(r, batches, base_xf, brass, Vector3(0.036, 0.052, 0.036), Vector3(0, 0.59, 0))


static func _build_corbels(r, batches: Dictionary, wall: Transform3D, timber: Material, era: String, floor_h: float) -> void:
	var eave_y := floor_h - 0.115
	var xs := [-0.74, 0.0, 0.74] if era != "modern_eco" else [-0.68, 0.0, 0.68]
	for x: float in xs:
		_add_box(r, batches, wall, timber, Vector3(0.064, 0.22, 0.062), Vector3(x, eave_y - 0.105, 0.088))
		_add_box(r, batches, wall, timber, Vector3(0.072, 0.062, 0.165), Vector3(x, eave_y - 0.022, 0.138))
		_add_box(r, batches, wall, timber, Vector3(0.048, 0.175, 0.048), Vector3(x, eave_y - 0.102, 0.142), Basis(Vector3.RIGHT, 0.64))


static func _build_flowerbox(r, batches: Dictionary, wall: Transform3D, opening: Dictionary, wood: Material, iron: Material, soil: Material, leaf_a: Material, leaf_b: Material, bloom: Material, seed_val: int) -> void:
	var x := float(opening.x); var y := float(opening.sill_y) + 0.015; var z := float(opening.sill_z); var w := float(opening.w)
	_add_box(r, batches, wall, wood, Vector3(w, 0.105, 0.135), Vector3(x, y + 0.052, z))
	_add_box(r, batches, wall, wood, Vector3(w + 0.025, 0.022, 0.155), Vector3(x, y + 0.105, z))
	_add_box(r, batches, wall, soil, Vector3(w - 0.04, 0.02, 0.095), Vector3(x, y + 0.106, z))
	for side: float in [-1.0, 1.0]:
		var bx := x + side * (w * 0.36)
		_add_box(r, batches, wall, iron, Vector3(0.022, 0.022, maxf(0.10, z - 0.04)), Vector3(bx, y - 0.008, (z + 0.065) * 0.5))
		_add_box(r, batches, wall, iron, Vector3(0.022, 0.095, 0.022), Vector3(bx, y - 0.048, 0.072))
		_add_box(r, batches, wall, iron, Vector3(0.018, 0.115, 0.018), Vector3(bx, y - 0.045, (z + 0.068) * 0.5), Basis(Vector3.RIGHT, 0.68))
	for i in range(5):
		var lx := x + ((float(i) - 2.0) / 2.2) * (w * 0.40)
		var ly := y + 0.145 + sin(float(i * 2 + seed_val)) * 0.018
		var lz := z + cos(float(i * 3 + seed_val)) * 0.024
		_add_box(r, batches, wall, leaf_a if i % 2 == 0 else leaf_b, Vector3(0.095, 0.075, 0.095), Vector3(lx, ly, lz), Basis(Vector3.UP, float(i) * 0.65))
		if i % 2 == 0 or posmod(seed_val + i, 3) == 0:
			_add_box(r, batches, wall, bloom, Vector3(0.042, 0.042, 0.042), Vector3(lx, ly + 0.045, lz + 0.022), Basis(Vector3.UP, float(i) * 0.9))


static func _add_box(r, batches: Dictionary, frame: Transform3D, mat: Material, size: Vector3, at: Vector3, basis: Basis = Basis.IDENTITY) -> void:
	if not batches.has(mat):
		var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES); batches[mat] = st
	batches[mat].append_from(Styles.box_mesh(r, size), 0, frame * Transform3D(basis, at))
