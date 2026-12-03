extends RefCounted
## Thread-safe Worker recipe collector for standard Pastoral/Renaissance houses.
## Feeds flat primitives into C++ CityHouseMeshBaker so the main thread commits
## 1 multi-surface MeshInstance3D + 1 aggregated StaticBody3D per house.
const UNIT := 1.8
const FLOOR := 1.7
const Frame := preload("res://scripts/world/city_creation_house_frame.gd")
const Frontage := preload("res://scripts/world/city_creation_frontage.gd")
const Highland := preload("res://scripts/visual/city_creation_highland.gd")
const Styles := preload("res://scripts/visual/city_creation_house_styles.gd")
const Neo := preload("res://scripts/visual/city_creation_neoclassical.gd")
const StreetRhythm := preload("res://scripts/visual/city_creation_street_rhythm.gd")
const Gables := preload("res://scripts/visual/city_creation_gables.gd")
const RowRidge := preload("res://scripts/visual/city_creation_row_ridge.gd")
const DoorPorch := preload("res://scripts/visual/city_creation_door_porch.gd")
const Variants := preload("res://scripts/world/city_creation_architecture_variants.gd")
const EraRecipes := preload("res://scripts/visual/city_creation_house_era_recipes.gd")
const AlpinePlan := preload("res://scripts/world/city_creation_alpine_plan.gd")
const Bucket := EraRecipes.Bucket
const DIRECTIONS := [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]

static func is_eligible(context: Node3D, house: Dictionary, plan: Dictionary, cw_roofs: Dictionary = {}, mod_parts: Dictionary = {}) -> bool:
	if not ClassDB.class_exists("CityHouseMeshBaker"): return false
	if bool(plan.get("round", false)): return false
	var era := str(plan.get("era", ""))
	if era not in ["pastoral", "renaissance", "clockwork", "modern_eco"]: return false
	if str(plan.get("style", "classic")) != "classic": return false
	if str(house.get("role", "residential")) != "residential": return false
	if house.has("signature") or not str(house.get("architecture", "")).is_empty(): return false
	if house.has("roof_pitch") and not Dictionary(house.get("roof_pitch", {})).is_empty(): return false
	if int(house.get("corner_bevel", 0)) != 0 or int(house.get("overhang", 0)) != 0 or int(house.get("balcony_arc", 0)) != 0: return false
	if absf(float(house.get("hinge_angle", 0.0))) > 0.0001 or house.has("hinge") or house.has("tea_deck"): return false
	if float(house.get("base_y", 0.0)) > 0.05: return false
	if not Array(plan.get("domes", [])).is_empty() or not Dictionary(plan.get("flower_plan", {})).is_empty(): return false
	for af: Dictionary in Array(plan.get("arcade_faces", [])):
		var af_cell_lv := 0
		for c: Dictionary in house.get("cells", []):
			if str(c.id) == str(af.cell_id): af_cell_lv = int(c.level); break
		if af_cell_lv > 0: return false
	for p_item: Dictionary in Array(plan.get("passages", [])):
		if str(p_item.get("profile", "")) == "wide_lintel": return false
	if not Dictionary(plan.get("tower_ids", {})).is_empty() or not Dictionary(plan.get("canopy", {})).is_empty(): return false
	var cells: Array = house.get("cells", [])
	if cells.is_empty() or cells.size() >= 3: return false
	for cell: Dictionary in cells:
		if str(cell.get("kind", "room")) != "room": return false
	var state: RefCounted = context.state
	if int(state.level_tier(str(house.id))) >= 2 or int(state.improvement_level(str(house.id))) >= 1: return false
	if Variants.chimney_active(state, house) or not Variants.porch(house).is_empty() or not Variants.selected(house).is_empty(): return false
	if state.Grillhouse.active_house(house): return false
	if era == "clockwork":
		var recs: Array = cw_roofs.get(str(house.id), [])
		for r: Dictionary in recs:
			if r.get("authored_clockwork", false) or r.has("prototype"): return false
	elif era == "modern_eco":
		if AlpinePlan.kind_for(house) not in [AlpinePlan.Kind.SPLIT_GABLE_CHALET, AlpinePlan.Kind.MONO_PITCH_PAVILION]: return false
		var mp: Dictionary = mod_parts.get(str(house.id), {})
		if not Array(mp.get("bridges", [])).is_empty(): return false
	return true

static func bake_parallel(context: Node3D, houses: Array, plans: Dictionary, cw_roofs: Dictionary = {}, mod_parts: Dictionary = {}) -> Dictionary:
	if not ClassDB.class_exists("CityHouseMeshBaker") or houses.is_empty(): return {}
	var eligible: Array = []
	for house: Dictionary in houses:
		var id := str(house.id)
		var plan: Dictionary = plans.get(id, {})
		if is_eligible(context, house, plan, cw_roofs, mod_parts): eligible.append(house)
	if eligible.is_empty(): return {}
	var outputs: Array = []
	outputs.resize(eligible.size())
	var job := func(index: int) -> void:
		var house: Dictionary = eligible[index]
		var id := str(house.id)
		outputs[index] = bake_house(context, house, plans[id], cw_roofs.get(id, []), mod_parts.get(id, {}))
	if eligible.size() >= 8:
		var task := WorkerThreadPool.add_group_task(job, eligible.size(), 4, true, "HouseMeshBaker")
		WorkerThreadPool.wait_for_group_task_completion(task)
	else:
		for i in range(eligible.size()): job.call(i)
	var result: Dictionary = {}
	for i in range(eligible.size()):
		if outputs[i] != null: result[str(eligible[i].id)] = outputs[i]
	return result

static func _cell_pos(house: Dictionary, cell: Dictionary) -> Vector3:
	var origin: Array = house["origin"]
	return Vector3(float(origin[0]) + int(cell["x"]) * UNIT, float(house.get("base_y", 0.0)), float(origin[1]) + int(cell["z"]) * UNIT)

static func _neighbor_cell(house: Dictionary, cell: Dictionary, side: Vector2i, loff: int = 0) -> Dictionary:
	var tx := int(cell["x"]) + side.x; var tz := int(cell["z"]) + side.y; var tl := int(cell["level"]) + loff
	for row: Dictionary in house["cells"]:
		if int(row["x"]) == tx and int(row["z"]) == tz and int(row["level"]) == tl: return row
	return {}

static func bake_house(context: Node3D, house: Dictionary, plan: Dictionary, cw_records: Array = [], mod_part: Dictionary = {}) -> Dictionary:
	var baker: RefCounted = ClassDB.instantiate("CityHouseMeshBaker")
	var id := str(house.id)
	var state: RefCounted = context.state
	var palette: Array = plan.palette
	var era: String = plan.era
	var doors: Dictionary = plan.doors
	var primary: Dictionary = plan.primary
	var joined: bool = bool(plan.joined)
	var cells: Array = house.cells
	var colliders: Array = []
	var contact_positions: Array[Vector3] = []
	var chimneys: Array[Vector3] = []
	var attic_windows: Array = []
	var roof_patches: Array = []
	var neo_panes: Array = []
	var ridge_colliders: Array = []
	var cw_metas: Array = []
	var modern_metas: Array = []
	var neo_ok := era in ["pastoral", "renaissance"] and Neo.eligible(house, era, "classic")
	var modern_kind := AlpinePlan.kind_for(house) if era == "modern_eco" else -1
	var modern_front := AlpinePlan.front(state, house) if era == "modern_eco" else Vector2i.DOWN
	var center := Vector3.ZERO
	var top_y := 0.0
	var has_lamp := false
	var win_count := 0; var lantern_count := 0

	var passages: Array = plan.get("passages", [])
	var arcade_faces: Array = plan.get("arcade_faces", [])
	var arcades_meta: Array = []
	for cell: Dictionary in cells:
		var p := _cell_pos(house, cell)
		center += p
		var level := int(cell["level"])
		var y := level * FLOOR
		var x := int(cell["x"]); var z := int(cell["z"])
		top_y = maxf(top_y, p.y + (level + 1) * FLOOR + 0.65)
		var footing_bottom := Highland.footing(context, house, cell) if level == 0 else y
		var retreats: Dictionary = {}
		var core := Rect2(-UNIT * 0.5, -UNIT * 0.5, UNIT, UNIT)
		for af: Dictionary in arcade_faces:
			if str(af.cell_id) != str(cell.id): continue
			var s_dir: Vector2i = af.side
			var amt := float(af.retreat)
			retreats[s_dir] = amt
			if s_dir.x < 0: core.position.x += amt; core.size.x -= amt
			if s_dir.x > 0: core.size.x -= amt
			if s_dir.y < 0: core.position.y += amt; core.size.y -= amt
			if s_dir.y > 0: core.size.y -= amt
		var cuts: Array = []
		if level == 0:
			for pas: Dictionary in passages:
				if str(pas.cell_id) == str(cell.id): cuts.append(pas)
		if level == 0 and cuts.is_empty(): contact_positions.append(p + Vector3(0.0, 0.006, 0.0))
		var top := y + FLOOR
		var slab_bucket := Bucket.CLOCKWORK_BRICK if era == "clockwork" else (Bucket.COMP_CANTILEVER if era == "modern_eco" else Bucket.WALL_PLASTER)
		if cuts.is_empty():
			colliders.append({"size": Vector3(core.size.x, top - footing_bottom, core.size.y), "at": p + Vector3(core.get_center().x, (top + footing_bottom) * 0.5, core.get_center().y), "cell": cell})
			baker.add_box(Bucket.SOLID, Transform3D(Basis.IDENTITY, p + Vector3(0.0, (y + 0.15 + footing_bottom) * 0.5, 0.0)), Vector3(UNIT, y + 0.15 - footing_bottom, UNIT), Color("c7b995"))
			if not retreats.is_empty():
				colliders.append({"size": Vector3(UNIT, y + 0.15 - footing_bottom, UNIT), "at": p + Vector3(0.0, (y + 0.15 + footing_bottom) * 0.5, 0.0), "cell": cell})
				baker.add_box(slab_bucket, Transform3D(Basis.IDENTITY, p + Vector3(0.0, FLOOR - 0.05, 0.0)), Vector3(UNIT, 0.10, UNIT), Color.WHITE if era == "clockwork" else palette[0])
				colliders.append({"size": Vector3(UNIT, 0.10, UNIT), "at": p + Vector3(0.0, FLOOR - 0.05, 0.0), "cell": cell})
		else:
			const Arch := preload("res://scripts/visual/city_creation_architecture.gd")
			for piece: Rect2 in Arch.floor_pieces(cuts):
				var psz := Vector3(piece.size.x, 0.15 - footing_bottom, piece.size.y)
				var pat := p + Vector3(piece.get_center().x, (0.15 + footing_bottom) * 0.5, piece.get_center().y)
				baker.add_box(Bucket.SOLID, Transform3D(Basis.IDENTITY, pat), psz, Color("c7b995"))
				colliders.append({"size": psz, "at": pat, "cell": cell})
			baker.add_box(slab_bucket, Transform3D(Basis.IDENTITY, p + Vector3(0.0, FLOOR - 0.05, 0.0)), Vector3(UNIT, 0.10, UNIT), Color.WHITE if era == "clockwork" else palette[0])
			colliders.append({"size": Vector3(UNIT, 0.10, UNIT), "at": p + Vector3(0.0, FLOOR - 0.05, 0.0), "cell": cell})
		var total_floors := Neo.floors(house, cell) if neo_ok else 1

		for dir: Vector2i in DIRECTIONS:
			var nb := _neighbor_cell(house, cell, dir)
			if not nb.is_empty() and str(nb["kind"]) == "room": continue
			var wall_xf := Transform3D(Basis(Vector3.UP, atan2(float(dir.x), float(dir.y))), p + Vector3(dir.x * UNIT * 0.5, y, dir.y * UNIT * 0.5))
			if retreats.has(dir):
				arcades_meta.append(EraRecipes.emit_arcade_outer(baker, wall_xf, palette, str(cell.id), dir, ridge_colliders))
				wall_xf.origin -= Vector3(float(dir.x), 0.0, float(dir.y)) * float(retreats[dir])
			var wall_w := UNIT
			var wall_c := Vector3.ZERO
			if not retreats.is_empty():
				wall_w = core.size.y if dir.x != 0 else core.size.x
				var tang := Vector3(0.0, 0.0, core.get_center().y) if dir.x != 0 else Vector3(core.get_center().x, 0.0, 0.0)
				wall_c = wall_xf.basis.inverse() * tang
			if not cuts.is_empty():
				const Arch := preload("res://scripts/visual/city_creation_architecture.gd")
				var opening: Dictionary = Arch.wall_opening(cuts, dir)
				if not opening.is_empty():
					var w_bucket := Bucket.CLOCKWORK_BRICK if era == "clockwork" else (Bucket.COMP_CANTILEVER if era == "modern_eco" else Bucket.WALL_PLASTER)
					EraRecipes.emit_passage_wall(baker, wall_xf, opening, w_bucket, Color.WHITE if era == "clockwork" else palette[0], str(cell.id), ridge_colliders)
					continue
			if era != "modern_eco":
				var wall_bucket := Bucket.CLOCKWORK_BRICK if era == "clockwork" else Bucket.WALL_PLASTER
				baker.add_box(wall_bucket, wall_xf * Transform3D(Basis.IDENTITY, wall_c + Vector3(0, FLOOR * 0.5, 0)), Vector3(wall_w, FLOOR, 0.13), Color.WHITE if era == "clockwork" else palette[0])
			if not cuts.is_empty() or not retreats.is_empty():
				colliders.append({"size": Vector3(wall_w, FLOOR, 0.13), "at": wall_xf * (wall_c + Vector3(0.0, FLOOR * 0.5, 0.0)), "cell": cell})
			baker.add_box(Bucket.SOLID, wall_xf * Transform3D(Basis.IDENTITY, wall_c + Vector3(0, 0.12, 0.02)), Vector3(wall_w + 0.04, 0.12, 0.20), Color("c7b797"))
			baker.add_box(Bucket.SOLID, wall_xf * Transform3D(Basis.IDENTITY, wall_c + Vector3(0, FLOOR - 0.06, 0.02)), Vector3(wall_w + 0.07, 0.11, 0.20), Color("f1e5cc"))

			var entrance: Dictionary = doors.get([str(cell.id), dir], {})
			var is_door := not entrance.is_empty()
			var active := is_door and bool(entrance.active)
			var principal: bool = is_door and not primary.is_empty() and primary.cell_id == str(cell.id) and primary.side == dir
			if era == "modern_eco":
				EraRecipes.emit_modern_facade(baker, wall_xf, modern_kind, is_door, palette, dir, neo_panes)
				if is_door:
					var res_frame := Transform3D(Basis(Vector3.UP, atan2(float(dir.x), float(dir.y))), p + Vector3(0, y, 0))
					baker.add_resonance_panel(res_frame, Vector3(0.56, 1.02, 1.175), Vector2(0.095, 0.145), 1, 0.0)
					lantern_count += 1
				else:
					win_count += 1
			elif is_door:
				_emit_door_facade(baker, wall_xf, palette, active)
				var res_frame := Transform3D(Basis(Vector3.UP, atan2(float(dir.x), float(dir.y))), p + Vector3(0, y, 0))
				baker.add_resonance_panel(res_frame, Vector3(0.56, 1.02, 1.175), Vector2(0.095, 0.145), 1, 0.0)
				lantern_count += 1
			elif neo_ok:
				_emit_neo_windows(baker, wall_xf, level, palette, neo_panes, str(cell.id), dir)
				win_count += 2
			else:
				_emit_window_facade(baker, wall_xf, palette, int(house.get("seed", 0)) + x * 17 + z * 31 + level * 7)
				win_count += 2

			if neo_ok:
				_emit_neo_facade(baker, wall_xf, level, total_floors, is_door, palette)
			elif era == "clockwork":
				EraRecipes.emit_clockwork_facade(baker, wall_xf, level, is_door, palette)
			var view: Dictionary = StreetRhythm.profile(context.building_context, house, cell, dir)
			_emit_rhythm(baker, wall_xf, view, era, palette)
			if cells.size() > 1:
				var above := _neighbor_cell(house, cell, Vector2i.ZERO, 1)
				if above.get("kind") == "room" and _neighbor_cell(house, above, dir).is_empty():
					baker.add_box(Bucket.COMP_STONE, wall_xf * Transform3D(Basis.IDENTITY, Vector3(0, FLOOR - 0.016, 0.065)), Vector3(1.8, 0.068, 0.182), palette[0].lerp(Color("d9c7a2"), 0.55))
			if active and not bool(entrance.get("upper_stoop", false)):
				var porch_plan := Frontage.porch_plan(state, house, entrance)
				if DoorPorch.is_crowded_secondary(house, doors, entrance, principal):
					_emit_compact_threshold(baker, wall_xf, porch_plan)
				else:
					if principal: _emit_entry_gable(baker, wall_xf, palette)
					_emit_full_porch(baker, wall_xf, principal, porch_plan)
					has_lamp = true

		# Cell roof
		if not _neighbor_cell(house, cell, Vector2i.ZERO, 1).is_empty():
			baker.add_box(Bucket.SOLID, Transform3D(Basis.IDENTITY, p + Vector3(0, y + FLOOR, 0)), Vector3(UNIT + 0.06, 0.1, UNIT + 0.06), Color("f1e5cc"))
		elif era not in ["clockwork", "modern_eco"] and not joined:
			var left := _neighbor_cell(house, cell, Vector2i.LEFT)
			if left.is_empty() or str(left["kind"]) != "room" or not _neighbor_cell(house, left, Vector2i.ZERO, 1).is_empty():
				var span := 1
				while true:
					var nxt := _neighbor_cell(house, cell, Vector2i(span, 0))
					if nxt.is_empty() or str(nxt["kind"]) != "room" or not _neighbor_cell(house, nxt, Vector2i.ZERO, 1).is_empty(): break
					span += 1
				var roof_xf := Transform3D(Basis.IDENTITY, p + Vector3(float(span - 1) * UNIT * 0.5, 0.0, 0.0))
				var f_open := false; var b_open := false
				for col in range(span):
					var fc := _neighbor_cell(house, cell, Vector2i(col, -1))
					var bc := _neighbor_cell(house, cell, Vector2i(col, 1))
					f_open = f_open or fc.is_empty() or str(fc.get("kind", "")) != "room" or not _neighbor_cell(house, fc, Vector2i.ZERO, 1).is_empty()
					b_open = b_open or bc.is_empty() or str(bc.get("kind", "")) != "room" or not _neighbor_cell(house, bc, Vector2i.ZERO, 1).is_empty()
				var has_ch := _emit_single_roof(baker, roof_xf, y + FLOOR, palette[1], int(house.get("seed", 0)) + x * 13 + z * 19, span, f_open, b_open)
				if has_ch: chimneys.append(roof_xf.origin + Vector3(0.4, y + FLOOR + 0.99, -0.45))

	if era == "clockwork":
		cw_metas = EraRecipes.emit_clockwork_roofs(context, baker, house, cw_records, colliders)
	elif era == "modern_eco":
		var m_roofs: Array = mod_part.get("roofs", [])
		for rcell: Dictionary in m_roofs:
			modern_metas.append(EraRecipes.emit_modern_roof(context, baker, house, rcell, _cell_pos(house, rcell), modern_kind, modern_front, palette, colliders))
	elif joined:
		_emit_joined_roofs(context, baker, house, palette, attic_windows, roof_patches, chimneys, ridge_colliders)

	center /= float(cells.size())
	_emit_resonance_extras(baker, center, top_y, chimneys, attic_windows, neo_panes)
	var baked: Dictionary = baker.bake()
	var cached_geom: Dictionary = context.house_geometry_cache.get(id, {})
	return {"baked": baked, "plan": plan, "colliders": colliders, "ridge_colliders": ridge_colliders,
		"contact_positions": contact_positions, "chimneys": chimneys, "attic_windows": attic_windows,
		"roof_patches": roof_patches, "clockwork_mansards": cw_metas, "modern_roofs": modern_metas,
		"arcades": arcades_meta, "center": center, "top_y": top_y, "has_lamp": has_lamp,
		"win_count": win_count, "lantern_count": lantern_count, "base_y": float(house.get("base_y", 0.0)),
		"color_fp": int(cached_geom.get("fingerprint", 0)), "neo_panes_count": neo_panes.size()}

static func _emit_door_facade(baker: RefCounted, xf: Transform3D, p: Array, active: bool) -> void:
	baker.add_box(Bucket.SOLID, xf * Transform3D(Basis.IDENTITY, Vector3(0, 0.675, 0.105)), Vector3(0.61, 1.13, 0.10), Color("f6ead0"))
	baker.add_box(Bucket.SOLID, xf * Transform3D(Basis.IDENTITY, Vector3(0, 0.63, 0.167)), Vector3(0.46, 1.02, 0.075), p[2])
	baker.add_box(Bucket.SOLID, xf * Transform3D(Basis.IDENTITY, Vector3(0, 1.24, 0.20)), Vector3(0.34, 0.13, 0.04), Color("425b59"))
	for x: float in [-0.11, 0.0, 0.11]:
		baker.add_box(Bucket.SOLID, xf * Transform3D(Basis.IDENTITY, Vector3(x, 0.62, 0.21)), Vector3(0.018, 0.8, 0.018), Color("7d8870"))
	baker.add_cylinder(Bucket.SOLID, xf * Transform3D(Basis.IDENTITY, Vector3(0.16, 0.61, 0.22)), 0.025, 0.025, 0.035, 8, Color("d6bb74"))
	if not active:
		baker.add_box(Bucket.SOLID, xf * Transform3D(Basis.IDENTITY, Vector3(0, 0.055, 0.30)), Vector3(0.96, 0.10, 0.54), Color("d7c8a5"))
		baker.add_box(Bucket.SOLID, xf * Transform3D(Basis.IDENTITY, Vector3(0, 0.022, 0.55)), Vector3(1.04, 0.045, 0.68), Color("bdb797"))

static func _emit_window_facade(baker: RefCounted, xf: Transform3D, p: Array, seed_val: int) -> void:
	var slat_col: Color = p[2].lightened(0.13)
	var has_box := posmod(seed_val, 3) == 0
	for x: float in [-0.46, 0.46]:
		baker.add_box(Bucket.SOLID, xf * Transform3D(Basis.IDENTITY, Vector3(x, 1.0, 0.092)), Vector3(0.47, 0.70, 0.075), Color("f6ead0"))
		baker.add_box(Bucket.SOLID, xf * Transform3D(Basis.IDENTITY, Vector3(x, 1.0, 0.14)), Vector3(0.35, 0.56, 0.04), Color("425b59"))
		baker.add_box(Bucket.SOLID, xf * Transform3D(Basis.IDENTITY, Vector3(x, 1.0, 0.17)), Vector3(0.028, 0.57, 0.026), Color("f6ead0"))
		baker.add_box(Bucket.SOLID, xf * Transform3D(Basis.IDENTITY, Vector3(x, 1.0, 0.17)), Vector3(0.36, 0.024, 0.026), Color("f6ead0"))
		for s: int in [-1, 1]:
			baker.add_box(Bucket.SOLID, xf * Transform3D(Basis.IDENTITY, Vector3(x + s * 0.25, 1.0, 0.145)), Vector3(0.14, 0.58, 0.04), p[2])
			for sl in range(5):
				baker.add_box(Bucket.SOLID, xf * Transform3D(Basis.IDENTITY, Vector3(x + s * 0.25, 0.79 + sl * 0.105, 0.174)), Vector3(0.13, 0.018, 0.013), slat_col)
		baker.add_box(Bucket.SOLID, xf * Transform3D(Basis.IDENTITY, Vector3(x, 0.64, 0.18)), Vector3(0.53, 0.08, 0.21), Color("d5c5a4"))
		if has_box:
			baker.add_box(Bucket.SOLID, xf * Transform3D(Basis.IDENTITY, Vector3(x, 0.65, 0.25)), Vector3(0.43, 0.13, 0.13), Color("ae7256"))
			baker.add_cylinder(Bucket.SOLID, xf * Transform3D(Basis.IDENTITY, Vector3(x, 0.75, 0.25)), 0.20, 0.16, 0.12, 8, Color("78936a"))

static func _emit_neo_windows(baker: RefCounted, xf: Transform3D, level: int, p: Array, neo_panes: Array, cell_id: String, dir: Vector2i) -> void:
	var stone: Color = p[0].lerp(Color("ecdfc5"), 0.7)
	var h := 0.88 if level > 0 else 0.64
	for x: float in [-0.44, 0.44]:
		baker.add_box(Bucket.COMP_STONE, xf * Transform3D(Basis.IDENTITY, Vector3(x, 0.96, 0.11)), Vector3(0.44, h + 0.12, 0.12), stone)
		baker.add_box(Bucket.SOLID, xf * Transform3D(Basis.IDENTITY, Vector3(x, 0.96, 0.19)), Vector3(0.32, h, 0.055), Color("425b59"))
		baker.add_box(Bucket.COMP_STONE, xf * Transform3D(Basis.IDENTITY, Vector3(x, 0.96, 0.23)), Vector3(0.025, h, 0.04), stone)
		baker.add_box(Bucket.COMP_STONE, xf * Transform3D(Basis.IDENTITY, Vector3(x, 0.96, 0.23)), Vector3(0.35, 0.028, 0.04), stone)
		baker.add_box(Bucket.COMP_STONE, xf * Transform3D(Basis.IDENTITY, Vector3(x, 0.91 - h * 0.5, 0.19)), Vector3(0.52, 0.075, 0.25), stone)
		neo_panes.append({"xf": xf, "at": Vector3(x, 0.96, 0.2205), "size": Vector2(0.32, h), "cell_id": cell_id, "side": dir})

static func _emit_neo_facade(baker: RefCounted, xf: Transform3D, level: int, total: int, door: bool, p: Array) -> void:
	var stone: Color = p[0].lerp(Color("e8ddbd"), 0.65)
	var base: Color = p[0].lerp(Color("b7ac96"), 0.6)
	if total == 1:
		baker.add_box(Bucket.COMP_STONE, xf * Transform3D(Basis.IDENTITY, Vector3(0, 1.54, 0.06)), Vector3(1.80, 0.085, 0.30), stone)
		if door and level == 0:
			for x: float in [-0.56, 0.56]:
				baker.add_box(Bucket.COMP_STONE, xf * Transform3D(Basis.IDENTITY, Vector3(x, 0.19, 0.29)), Vector3(0.24, 0.11, 0.36), stone)
				baker.add_cylinder(Bucket.COMP_STONE, xf * Transform3D(Basis.IDENTITY, Vector3(x, 0.259, 0.29)), 0.103, 0.090, 0.037, 12, stone)
				baker.add_cylinder(Bucket.COMP_STONE, xf * Transform3D(Basis.IDENTITY, Vector3(x, 0.75, 0.29)), 0.082, 0.064, 1.02, 12, stone)
				baker.add_cylinder(Bucket.COMP_STONE, xf * Transform3D(Basis.IDENTITY, Vector3(x, 1.226, 0.29)), 0.079, 0.087, 0.034, 12, stone)
				baker.add_box(Bucket.COMP_STONE, xf * Transform3D(Basis.IDENTITY, Vector3(x, 1.30, 0.29)), Vector3(0.26, 0.09, 0.36), stone)
				for off: float in [-0.08, 0.08]:
					baker.add_cylinder(Bucket.COMP_STONE, xf * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(x + off, 1.27, 0.33)), 0.045, 0.045, 0.18, 10, stone)
			var a := Vector3(-0.80, 1.39, 0.12); var b := Vector3(0.80, 1.39, 0.12); var c := Vector3(0, 1.67, 0.12)
			var d := a + Vector3(0, 0, 0.49); var e := b + Vector3(0, 0, 0.49); var f := c + Vector3(0, 0, 0.49)
			var ped := PackedVector3Array([d, e, f, a, c, b, a, e, d, a, b, e, a, f, c, a, d, f, b, f, e, b, c, f])
			baker.add_triangles(Bucket.COMP_STONE, xf, ped, PackedVector2Array(), stone, true)
			baker.add_box(Bucket.COMP_STONE, xf * Transform3D(Basis.IDENTITY, Vector3(0, 1.37, 0.36)), Vector3(1.68, 0.08, 0.58), stone)
			var mold: Color = stone.lightened(0.12)
			for s: float in [-1.0, 1.0]:
				var fr := Vector2(s * 0.77, 1.416); var to := Vector2(0, 1.671); var dl := to - fr; var md := (fr + to) * 0.5
				baker.add_box(Bucket.COMP_STONE, xf * Transform3D(Basis(Vector3.BACK, dl.angle()), Vector3(md.x, md.y, 0.614)), Vector3(dl.length(), 0.038, 0.054), mold)
		# Classic portico cornice bead & dentils (HouseStyles.build_details lines 100-104)
		var cornice: Color = p[0].lerp(Color("dbccac"), 0.72)
		baker.add_box(Bucket.COMP_STONE, xf * Transform3D(Basis.IDENTITY, Vector3(0, 1.487, 0.092)), Vector3(1.78, 0.027, 0.16), cornice)
		for dx: float in [-0.77, -0.58, -0.39, 0.39, 0.58, 0.77]:
			baker.add_box(Bucket.COMP_STONE, xf * Transform3D(Basis.IDENTITY, Vector3(dx, 1.454, 0.100)), Vector3(0.064, 0.055, 0.18), cornice)
	elif level == 0:
		for x: float in [-0.76, 0.76]:
			for band in range(4):
				baker.add_box(Bucket.COMP_STONE, xf * Transform3D(Basis.IDENTITY, Vector3(x, 0.30 + band * 0.32, 0.12)), Vector3(0.25, 0.27, 0.12), base)
		baker.add_box(Bucket.COMP_STONE, xf * Transform3D(Basis.IDENTITY, Vector3(0, 1.57, 0.05)), Vector3(1.80, 0.13, 0.26), stone)
	else:
		for x: float in ([-0.76, 0.76] if door else [-0.76, 0.0, 0.76]):
			baker.add_box(Bucket.COMP_STONE, xf * Transform3D(Basis.IDENTITY, Vector3(x, 0.86, 0.09)), Vector3(0.07, 1.24, 0.08), stone)
		if level == total - 1:
			for i in range(9):
				baker.add_box(Bucket.COMP_STONE, xf * Transform3D(Basis.IDENTITY, Vector3(-0.80 + i * 0.20, 1.43, 0.13)), Vector3(0.07, 0.12, 0.18), stone)
			baker.add_box(Bucket.COMP_STONE, xf * Transform3D(Basis.IDENTITY, Vector3(0, 1.58, 0.08)), Vector3(1.90, 0.13, 0.34), stone)
		else:
			baker.add_box(Bucket.COMP_STONE, xf * Transform3D(Basis.IDENTITY, Vector3(0, 1.55, 0.04)), Vector3(1.80, 0.07, 0.20), stone)

static func _emit_rhythm(baker: RefCounted, xf: Transform3D, view: Dictionary, era: String, p: Array) -> void:
	var col: Color = p[0].lerp(Color("d9c7a2"), 0.55)
	var bands := 4 if era == "renaissance" else 3
	for idx in range(2):
		if bool(view.left) if idx == 0 else bool(view.right): continue
		var x := -0.83 if idx == 0 else 0.83
		for b in range(bands):
			baker.add_box(Bucket.COMP_STONE, xf * Transform3D(Basis.IDENTITY, Vector3(x, 0.35 + b * 0.32, 0.13)), Vector3(0.12, 0.22, 0.085), col)
	if bool(view.top) and str(view.kind) in ["gable_end", "row_end"]:
		baker.add_box(Bucket.COMP_STONE, xf * Transform3D(Basis.IDENTITY, Vector3(0, 1.49, 0.17)), Vector3(UNIT - 0.12, 0.065, 0.12), col)

static func _emit_entry_gable(baker: RefCounted, xf: Transform3D, p: Array) -> void:
	for s: float in [-1.0, 1.0]:
		var pitch := -s * atan2(0.26, 0.62)
		baker.add_box(Bucket.SOLID, xf * Transform3D(Basis(Vector3.BACK, pitch), Vector3(s * 0.31, 1.51, 0.41)), Vector3(0.682, 0.065, 0.74), p[1])
		baker.add_box(Bucket.SOLID, xf * Transform3D(Basis(Vector3.BACK, pitch), Vector3(s * 0.31, 1.49, 0.777)), Vector3(0.682, 0.072, 0.055), Color("decba8"))
		baker.add_box(Bucket.SOLID, xf * Transform3D(Basis(Vector3.RIGHT, -0.34), Vector3(s * 0.46, 1.30, 0.33)), Vector3(0.068, 0.07, 0.54), p[2])
	baker.add_box(Bucket.SOLID, xf * Transform3D(Basis.IDENTITY, Vector3(0, 1.39, 0.72)), Vector3(1.10, 0.065, 0.065), p[2])

static func _emit_full_porch(baker: RefCounted, xf: Transform3D, covered: bool, plan: Dictionary) -> void:
	var count := int(plan.get("count", 3))
	var bottom := float(plan.get("bottom", 0.0))
	var fb := minf(bottom, float(plan.get("foundation_bottom", bottom)))
	var grounded := float(plan.get("slope_drop", 0.0)) > 0.025 or absf(float(plan.get("cross_slope", 0.0))) > 0.035 or fb < bottom - 0.035
	var rise := 0.15 - bottom
	for step in range(count):
		var top := 0.15 - float(step) * rise / float(count)
		var sb := fb if grounded else bottom
		var h := maxf(0.03, top - sb)
		baker.add_box(Bucket.SOLID, xf * Transform3D(Basis.IDENTITY, Vector3(0.0, sb + h * 0.5, 0.18 + float(step) * 0.23)), Vector3(0.94 + float(step) * 0.09, h, 0.29), Color("d7c8a5"))
	if grounded:
		var max_w := 0.94 + float(maxi(0, count - 1)) * 0.09 + 0.08
		var depth := 0.18 + float(maxi(0, count - 1)) * 0.23 + 0.13
		var ph := maxf(0.05, minf(0.11, bottom + 0.035) - fb)
		baker.add_box(Bucket.SOLID, xf * Transform3D(Basis.IDENTITY, Vector3(0.0, fb + ph * 0.5, 0.03 + depth * 0.5)), Vector3(max_w, ph, depth), Color("beb08f"))
		for s: float in [-1.0, 1.0]:
			var ch := maxf(0.06, 0.165 - fb)
			baker.add_box(Bucket.SOLID, xf * Transform3D(Basis.IDENTITY, Vector3(s * (max_w * 0.5 - 0.035), fb + ch * 0.5, 0.04 + depth * 0.43)), Vector3(0.075, ch, depth * 0.86), Color("beb08f"))
	if not covered:
		baker.add_quad(Bucket.SOLID_DS, xf, Vector3(-0.60, 1.59, 0.05), Vector3(0.60, 1.59, 0.05), Vector3(0.60, 1.43, 0.76), Vector3(-0.60, 1.43, 0.76), Color("ad8660"))
		baker.add_box(Bucket.SOLID, xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 1.42, 0.74)), Vector3(1.24, 0.09, 0.07), Color("8e7052"))
		for x: float in [-0.50, 0.50]:
			baker.add_box(Bucket.SOLID, xf * Transform3D(Basis.IDENTITY, Vector3(x, 1.40, 0.24)), Vector3(0.045, 0.19, 0.38), Color("8e7052"))
	baker.add_box(Bucket.PHASE_LAMP, xf * Transform3D(Basis.IDENTITY, Vector3(0.56, 1.01, 0.20)), Vector3(0.13, 0.19, 0.13), Color("e8c47b"))
	baker.add_box(Bucket.SOLID, xf * Transform3D(Basis.IDENTITY, Vector3(0.56, 0.90, 0.20)), Vector3(0.16, 0.035, 0.16), Color("657267"))
	baker.add_box(Bucket.SOLID, xf * Transform3D(Basis.IDENTITY, Vector3(0.56, 1.13, 0.20)), Vector3(0.16, 0.045, 0.16), Color("657267"))

static func _emit_compact_threshold(baker: RefCounted, xf: Transform3D, plan: Dictionary) -> void:
	var bottom := float(plan.get("bottom", 0.0))
	var fb := minf(bottom, float(plan.get("foundation_bottom", bottom)))
	var grounded := float(plan.get("slope_drop", 0.0)) > 0.025 or absf(float(plan.get("cross_slope", 0.0))) > 0.035 or fb < bottom - 0.035
	var sb := fb if grounded else minf(0.0, bottom)
	var sh := maxf(0.06, 0.115 - sb)
	var ah := maxf(0.04, clampf(bottom + 0.055, sb + 0.035, 0.055) - sb)
	baker.add_box(Bucket.SOLID, xf * Transform3D(Basis.IDENTITY, Vector3(0, sb + sh * 0.5, 0.23)), Vector3(0.94, sh, 0.42), Color("d7c8a5"))
	baker.add_box(Bucket.SOLID, xf * Transform3D(Basis.IDENTITY, Vector3(0, sb + ah * 0.5, 0.34)), Vector3(1.04, ah, 0.62), Color("beb08f"))

static func _emit_single_roof(baker: RefCounted, xf: Transform3D, y: float, roof_col: Color, seed_val: int, span: int, f_open: bool, b_open: bool) -> bool:
	var half := UNIT * span * 0.5 + 0.12; var half_z := UNIT * 0.5 + 0.12
	var eave := y + 0.03; var ridge := y + 0.49 + float(span - 1) * 0.13
	var a := Vector3(-half, eave, -half_z); var b := Vector3(half, eave, -half_z)
	var c := Vector3(half, eave, half_z); var d := Vector3(-half, eave, half_z)
	var r0 := Vector3(0, ridge, -half_z); var r1 := Vector3(0, ridge, half_z)
	baker.add_quad(Bucket.SOLID_DS, xf, a, d, r1, r0, roof_col.darkened(0.04))
	baker.add_quad(Bucket.SOLID_DS, xf, r0, r1, c, b, roof_col.lightened(0.09))
	if f_open: baker.add_triangles(Bucket.SOLID_DS, xf, PackedVector3Array([a, r0, b]), PackedVector2Array(), Color("e9d9b7"), true)
	if b_open: baker.add_triangles(Bucket.SOLID_DS, xf, PackedVector3Array([d, c, r1]), PackedVector2Array(), Color("e9d9b7"), true)
	for x: float in [-half, half]:
		baker.add_box(Bucket.SOLID, xf * Transform3D(Basis.IDENTITY, Vector3(x, eave - 0.035, 0)), Vector3(0.09, 0.08, half_z * 2.03), roof_col.darkened(0.20))
	baker.add_box(Bucket.SOLID, xf * Transform3D(Basis.IDENTITY, Vector3(0, ridge + 0.015, 0)), Vector3(0.13, 0.08, half_z * 2.06), roof_col.lightened(0.17))
	for s: int in [-1, 1]:
		var rot := Basis(Vector3.BACK, float(s) * atan2(ridge - eave, half))
		for course in range(1, 5):
			var t := float(course) / 5.0
			baker.add_box(Bucket.SOLID, xf * Transform3D(rot, Vector3(s * half * t, ridge + (eave - ridge) * t + 0.012, 0)), Vector3(0.024, 0.024, half_z * 2.01), roof_col.lightened(0.10))
	if posmod(seed_val, 4) == 0:
		baker.add_box(Bucket.SOLID, xf * Transform3D(Basis.IDENTITY, Vector3(0.4, y + 0.57, -0.45)), Vector3(0.24, 0.57, 0.26), Color("e0cbaa"))
		baker.add_box(Bucket.SOLID, xf * Transform3D(Basis.IDENTITY, Vector3(0.4, y + 0.89, -0.45)), Vector3(0.31, 0.09, 0.33), Color("b67d61"))
		baker.add_box(Bucket.SOLID, xf * Transform3D(Basis.IDENTITY, Vector3(0.4, y + 0.942, -0.45)), Vector3(0.18, 0.025, 0.18), Color("4f5951"))
		return true
	return false

static func _emit_joined_roofs(context: Node3D, baker: RefCounted, house: Dictionary, p: Array, attic_windows: Array, roof_patches: Array, chimneys: Array[Vector3], ridge_colliders: Array) -> void:
	var patches: Array = context.building_context.roof_patches(str(house.id))
	var roofs := PackedVector3Array(); var roof_uv := PackedVector2Array(); var ridge_caps := PackedVector3Array()
	var fascia := PackedVector3Array(); var gables := PackedVector3Array()
	var rims := PackedVector3Array(); var panes := PackedVector3Array(); var timber := PackedVector3Array()
	for patch: Dictionary in patches:
		if patch.surface == "roof":
			var rail: Dictionary = patch.get("ridge_guide", {})
			if not rail.is_empty():
				var rf := RowRidge.faces(rail)
				if not rf.is_empty():
					var pvf := PackedVector3Array(rf)
					ridge_caps.append_array(pvf)
					ridge_colliders.append({"cell_id": str(patch.cell_id), "faces": pvf})
			roofs.append_array(PackedVector3Array(patch.vertices))
			roof_uv.append_array(patch.coordinates)
			roof_patches.append({"cell_id": patch.cell_id, "group_id": patch.group_id, "bounds": patch.bounds})
		elif patch.surface == "gable":
			gables.append_array(PackedVector3Array(patch.vertices))
			var det: Dictionary = Gables.details(patch)
			rims.append_array(PackedVector3Array(det.rim)); panes.append_array(PackedVector3Array(det.pane))
			timber.append_array(PackedVector3Array(det.timber)); attic_windows.append(det.window)
		else:
			fascia.append_array(PackedVector3Array(patch.vertices))
	if not roofs.is_empty(): baker.add_triangles(Bucket.JOINED_ROOF, Transform3D.IDENTITY, roofs, roof_uv, Color.WHITE, true)
	if not ridge_caps.is_empty(): baker.add_triangles(Bucket.COMP_TERRA, Transform3D.IDENTITY, ridge_caps, PackedVector2Array(), p[1].lerp(Color("c38969"), 0.16).darkened(0.15), true)
	if not fascia.is_empty(): baker.add_triangles(Bucket.SOLID_DS, Transform3D.IDENTITY, fascia, PackedVector2Array(), p[1].darkened(0.20), true)
	if not gables.is_empty():
		baker.add_triangles(Bucket.SOLID_DS, Transform3D.IDENTITY, gables, PackedVector2Array(), p[0], true)
		baker.add_triangles(Bucket.SOLID_DS, Transform3D.IDENTITY, rims, PackedVector2Array(), Color("f6ead0"), true)
		baker.add_triangles(Bucket.SOLID_DS, Transform3D.IDENTITY, panes, PackedVector2Array(), Color("425b59"), true)
		baker.add_triangles(Bucket.SOLID_DS, Transform3D.IDENTITY, timber, PackedVector2Array(), p[2], true)
	for cell: Dictionary in house.cells:
		if not _neighbor_cell(house, cell, Vector2i.ZERO, 1).is_empty(): continue
		if posmod(int(house.get("seed", 0)) + int(cell.x) * 13 + int(cell.z) * 19, 4) != 0: continue
		var at := _cell_pos(house, cell) + Vector3(0.4, 0, -0.45)
		at.y = context._joined_roof_height(patches, str(cell.id), Vector2(at.x, at.z)) + 0.20
		baker.add_box(Bucket.SOLID, Transform3D(Basis.IDENTITY, at), Vector3(0.24, 0.57, 0.26), Color("e0cbaa"))
		baker.add_box(Bucket.SOLID, Transform3D(Basis.IDENTITY, at + Vector3(0, 0.33, 0)), Vector3(0.31, 0.09, 0.33), Color("b67d61"))
		baker.add_box(Bucket.SOLID, Transform3D(Basis.IDENTITY, at + Vector3(0, 0.382, 0)), Vector3(0.18, 0.025, 0.18), Color("4f5951"))
		chimneys.append(at + Vector3(0, 0.43, 0))
		break

static func _emit_resonance_extras(baker: RefCounted, center: Vector3, top_y: float, chimneys: Array[Vector3], attic_windows: Array, neo_panes: Array) -> void:
	var rf := Transform3D(Basis.IDENTITY, Vector3(center.x, top_y - 0.40, center.z))
	baker.add_resonance_tri(rf * Vector3(-0.63, 0.02, 0.34), rf * Vector3(-0.22, -0.12, 0.34), rf * Vector3(-0.63, -0.34, 0.34), 2, Vector2(0, 0), Vector2(1, 0.5), Vector2(0, 1), 0.0)
	var nf := Transform3D(Basis.IDENTITY, Vector3(center.x, top_y + 0.24, center.z))
	baker.add_resonance_diamond(nf, Vector3(-0.055, 0.02, 0), Vector2(0.11, 0.073), 5, 0.0)
	baker.add_resonance_panel(nf, Vector3(0.034, 0.19, 0), Vector2(0.037, 0.34), 5, 0.0)
	baker.add_resonance_tri(nf * Vector3(0.02, 0.36, 0), nf * Vector3(0.23, 0.27, 0), nf * Vector3(0.02, 0.24, 0), 5, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, 0.0)
	for ch: Vector3 in chimneys:
		for puff in range(3):
			baker.add_resonance_panel(Transform3D.IDENTITY, ch + Vector3(0, puff * 0.12, 0), Vector2(0.19, 0.22), 6, float(puff) / 3.0)
	for w: Dictionary in attic_windows:
		baker.add_resonance_attic_pane(w.at, w.side, float(w.radius))
	for pane: Dictionary in neo_panes:
		baker.add_resonance_panel(pane.xf, pane.at, pane.size, 0, 0.0)
