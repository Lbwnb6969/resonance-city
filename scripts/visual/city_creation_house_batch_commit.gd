extends RefCounted
## Main-thread committer for Worker-baked house geometry (CityHouseMeshBaker).
## Installs 1 multi-surface MeshInstance3D (sharing cached materials) +
## 1 aggregated StaticBody3D (preserving per-cell house_id/cell/normal picking) +
## pre-baked ResonanceVisualRig and instant HouseColors cache.
const Frame := preload("res://scripts/world/city_creation_house_frame.gd")
const WallMaterial := preload("res://scripts/visual/city_creation_wall_material.gd")
const PhaseLamp := preload("res://scripts/visual/city_creation_phase_lamp.gd")
const MeshPool := preload("res://scripts/visual/city_creation_mesh_pool.gd")
const Worker := preload("res://scripts/visual/city_creation_house_recipe_worker.gd")
const Bucket := Worker.Bucket

static func commit(town: Node3D, house: Dictionary, data: Dictionary, hidden: bool = true) -> Node3D:
	var id := str(house.id)
	var plan: Dictionary = data.plan
	var palette: Array = plan.palette
	var base_y: float = float(data.base_y)
	var root := Node3D.new()
	root.name = id
	town.buildings.add_child(root)
	town.house_roots[id] = root

	root.set_meta("palette_colors", palette.duplicate())
	root.set_meta("dome_cells", plan.dome_cells)
	root.set_meta("era_theme", plan.era)
	root.set_meta("house_style", plan.style)
	root.set_meta("arcade_faces", plan.arcade_faces)
	root.set_meta("arcades", data.get("arcades", []))
	root.set_meta("terrace_canopy", plan.canopy)
	root.set_meta("entrances", plan.entrances.duplicate(true))
	root.set_meta("passages", plan.passages.duplicate(true))
	root.set_meta("tower_cells", [])
	root.set_meta("structural_joined", plan.structural_joined)
	root.set_meta("joined_roof", plan.joined)
	root.set_meta("creation_wall_base_y", base_y)
	root.set_meta("creation_wall_story_height", town.FLOOR)
	root.set_meta("attic_windows", data.attic_windows)
	root.set_meta("roof_patches", data.roof_patches)
	root.set_meta("chimneys", data.chimneys)
	if plan.era == "clockwork":
		root.set_meta("clockwork_mansards", data.get("clockwork_mansards", []))
	elif plan.era == "modern_eco":
		root.set_meta("modern_roofs", data.get("modern_roofs", []))
		root.set_meta("skybridges", [])
	if int(data.color_fp) != 0:
		root.set_meta("color_geometry_fingerprint", int(data.color_fp))

	# 1. Single multi-surface MeshInstance3D reusing shared cached materials
	var baked: Dictionary = data.baked
	var buckets: Dictionary = baked.buckets
	var mesh := ArrayMesh.new()
	var surface_color_runs: Dictionary = {}
	var surf_idx := 0
	var total_tris := 0
	var glass_entry: Dictionary = {}
	for bkey: int in buckets:
		var entry: Dictionary = buckets[bkey]
		var arrays: Array = entry.arrays
		if arrays.is_empty(): continue
		if bkey == Bucket.MODERN_GLASS:
			glass_entry = entry
			total_tris += int(entry.triangles)
			continue
		var dynamic_col: bool = bkey not in [Bucket.JOINED_ROOF, Bucket.PHASE_LAMP, Bucket.CLOCKWORK_BRICK, Bucket.BRONZE, Bucket.GLASS_DARK, Bucket.COMP_SLATE_DS]
		var flags := Mesh.ARRAY_FLAG_USE_DYNAMIC_UPDATE if dynamic_col else 0
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, flags)
		mesh.surface_set_material(surf_idx, _bucket_material(town, bkey, base_y, palette, float(entry.min_y), float(entry.max_y)))
		if dynamic_col:
			surface_color_runs[surf_idx] = entry.color_runs
		total_tris += int(entry.triangles)
		surf_idx += 1

	var house_mesh := MeshInstance3D.new()
	house_mesh.name = "CreationMaterialBatch"
	house_mesh.mesh = mesh
	house_mesh.set_meta("_surface_color_runs", surface_color_runs)
	root.add_child(house_mesh)
	root.set_meta("_baked_meshes", [house_mesh])

	var glass_mesh: MeshInstance3D = null
	if not glass_entry.is_empty():
		var gm := ArrayMesh.new()
		gm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, glass_entry.arrays)
		glass_mesh = MeshInstance3D.new()
		glass_mesh.name = "ModernGlassBatch"
		glass_mesh.mesh = gm
		glass_mesh.material_override = town.conservatory.ensure_material(true)
		glass_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		glass_mesh.set_meta("creation_live_visual", true)
		root.add_child(glass_mesh)

	# Foundation contact plane (non-shadow-casting, shares PlaneMesh + contact_material)
	var contacts: Array = data.contact_positions
	if not contacts.is_empty():
		if town.contact_material == null:
			town.contact_material = ShaderMaterial.new()
			town.contact_material.shader = town.ContactShader
		var plane: Mesh = MeshPool.foundation_plane(town, town.UNIT)
		for pos: Vector3 in contacts:
			var contact := MeshInstance3D.new()
			contact.mesh = plane
			contact.material_override = town.contact_material
			contact.position = pos
			contact.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(contact)

	# 2. Single aggregated StaticBody3D with shape_cells map + cached BoxShape3D pool
	var body := StaticBody3D.new()
	body.name = "HousePickBody"
	body.set_meta("house_id", id)
	var colliders: Array = data.colliders
	if not colliders.is_empty():
		body.set_meta("cell_id", str(colliders[0].cell.id))
		body.set_meta("cell", colliders[0].cell.duplicate(true))
	var shape_cells: Array = []
	var shape_cache: Dictionary = town.get_meta("_shared_box_shapes", {})
	if not town.has_meta("_shared_box_shapes"):
		town.set_meta("_shared_box_shapes", shape_cache)
	for col: Dictionary in colliders:
		var sz: Vector3 = col.size
		var skey := Vector3i(roundi(sz.x * 1000.0), roundi(sz.y * 1000.0), roundi(sz.z * 1000.0))
		var box_shape: BoxShape3D = shape_cache.get(skey)
		if box_shape == null:
			box_shape = BoxShape3D.new()
			box_shape.size = sz
			if shape_cache.size() < 256:
				shape_cache[skey] = box_shape
		var cs := CollisionShape3D.new()
		cs.shape = box_shape
		cs.position = col.at
		body.add_child(cs)
		shape_cells.append(col.cell)
	if shape_cells.size() > 1:
		body.set_meta("shape_cells", shape_cells)
	var pick_bodies: Array[StaticBody3D] = [body]
	if hidden:
		town._hold_house_body(body)
	root.add_child(body)

	# Optional row-ridge & passage-arch pickers
	for rc: Dictionary in data.ridge_colliders:
		var rb := StaticBody3D.new()
		rb.name = ("ArchPick_" if bool(rc.get("arch", false)) else "RowRidgePick_") + str(rc.cell_id)
		rb.set_meta("house_id", id)
		rb.set_meta("cell_id", str(rc.cell_id))
		if not bool(rc.get("arch", false)):
			rb.set_meta("roof_surface", true)
		for c: Dictionary in house.cells:
			if str(c.id) == str(rc.cell_id):
				rb.set_meta("cell", c)
				break
		var rshape := ConcavePolygonShape3D.new()
		rshape.set_faces(rc.faces)
		rshape.backface_collision = true
		var rcs := CollisionShape3D.new()
		rcs.shape = rshape
		rb.add_child(rcs)
		if hidden:
			town._hold_house_body(rb)
		root.add_child(rb)
		pick_bodies.append(rb)
	root.set_meta("_pick_bodies", pick_bodies)

	# 3. Apply house rotation frame before resonance pivot world anchor
	Frame.apply(root, house)

	# 4. Install ResonanceVisualPivot + pre-baked ResonanceVisualRig + ResonanceArc
	_install_resonance(town, house, root, house_mesh, glass_mesh, data, baked)

	# 5. Populate color cache (fast path using Worker-computed color_runs)
	town.HouseColors.prepare(town, root, house, 0.0)
	root.set_meta("material_batching", {"source_instances": surf_idx, "output_batches": 1, "color_batches": surf_idx, "baked_native": true, "triangles": total_tris, "steps": 1})
	root.set_meta("house_assembly", {"units": 1, "cpu_ms": 0.0, "peak_ms": 0.0, "baked_native": true})
	return root

static func _install_resonance(town: Node3D, house: Dictionary, root: Node3D, house_mesh: MeshInstance3D, glass_mesh: MeshInstance3D, data: Dictionary, baked: Dictionary) -> void:
	var id := str(house.id)
	var res: RefCounted = town.resonance
	res.build_count += 1
	var pivot := Node3D.new()
	pivot.name = "ResonanceVisualPivot"
	var center: Vector3 = data.center
	pivot.position = center
	root.add_child(pivot)
	if not bool(root.get_meta("structural_joined", false)):
		house_mesh.reparent(pivot, true)
		if glass_mesh != null:
			glass_mesh.reparent(pivot, true)
	var rig := MeshInstance3D.new()
	rig.name = "ResonanceVisualRig"
	var raabb: AABB = baked.resonance_aabb
	rig.custom_aabb = raabb.grow(0.8) if raabb.size.length_squared() > 0.0 else AABB(center - Vector3.ONE, Vector3.ONE * 2.0)
	var idle_rmat: ShaderMaterial = res._idle_glow_material()
	rig.material_override = idle_rmat
	rig.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rig.visible = false
	pivot.add_child(rig)
	rig.position = -pivot.position
	rig.set_meta("windows", [])
	rig.set_meta("lanterns", int(data.lantern_count))
	rig.set_meta("arch_lanterns", [])
	rig.set_meta("garlands", 0)
	rig.set_meta("tower_bells", 0)

	var arc := MeshInstance3D.new()
	arc.name = "ResonanceArc"
	arc.mesh = res.arc_mesh if res.arc_mesh != null else res._ribbon()
	var idle_arc_mat: ShaderMaterial = res._idle_arc_material()
	arc.material_override = idle_arc_mat
	arc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arc.visible = false
	arc.custom_aabb = AABB(Vector3(-22, -1, -19), Vector3(44, 21, 38))
	root.add_child(arc)
	arc.set_as_top_level(true)
	arc.global_transform = Transform3D.IDENTITY

	var top_y: float = float(data.top_y)
	var row := {"root": root, "pivot": pivot, "mesh": rig, "material": idle_rmat, "arc": arc, "arc_material": idle_arc_mat,
		"_lazy_mat": true, "_lazy_arc": true, "_baked_resonance": baked.resonance, "salon_pulse": 0.0,
		"anchor": Frame.world3(house, Vector3(center.x, top_y + 0.10, center.z)),
		"base_y": center.y, "height": maxf(town.FLOOR, top_y - center.y), "weight": 0.0, "afterglow": 0.0,
		"level_tier": 1, "inhabited": true, "fixed_window_geometry": false}
	res.rigs[id] = row
	res._apply_pluck(id, row, res.last_pluck)
	rig.visible = float(row.get("pluck_strength", 0.0)) > 0.0

static func _bucket_material(town: Node3D, bkey: int, base_y: float, palette: Array, min_y: float, max_y: float) -> Material:
	var mats: Dictionary = town.materials
	match bkey:
		Bucket.SOLID:
			var k := "_baked/solid"
			if not mats.has(k):
				var m := StandardMaterial3D.new()
				m.albedo_color = Color.WHITE; m.roughness = 0.88
				m.vertex_color_use_as_albedo = true; m.vertex_color_is_srgb = true
				mats[k] = m
			return mats[k]
		Bucket.SOLID_DS:
			var k := "_baked/solid_ds"
			if not mats.has(k):
				var m := StandardMaterial3D.new()
				m.albedo_color = Color.WHITE; m.roughness = 0.88
				m.cull_mode = BaseMaterial3D.CULL_DISABLED
				m.vertex_color_use_as_albedo = true; m.vertex_color_is_srgb = true
				mats[k] = m
			return mats[k]
		Bucket.WALL_PLASTER:
			var qy := snappedf(base_y, 0.05)
			var k := "_baked/wall_plaster/" + str(qy)
			if not mats.has(k):
				var src := WallMaterial.source(Color.WHITE, null, "classic", WallMaterial.Kind.PLASTER)
				mats[k] = WallMaterial.merged(src, qy, town.FLOOR, WallMaterial.WallShader, Vector2(qy, qy + town.FLOOR))
			return mats[k]
		Bucket.COMP_STONE, Bucket.COMP_TIMBER, Bucket.COMP_TERRA:
			var kind := WallMaterial.Kind.STONE if bkey == Bucket.COMP_STONE else (WallMaterial.Kind.TIMBER if bkey == Bucket.COMP_TIMBER else WallMaterial.Kind.TERRACOTTA)
			var qlo := snappedf(min_y, 0.25); var qhi := snappedf(max_y, 0.25)
			var k := "_baked/comp/%d/%.2f/%.2f" % [kind, qlo, qhi]
			if not mats.has(k):
				var src := WallMaterial.source(Color.WHITE, null, "component", kind)
				mats[k] = WallMaterial.merged(src, snappedf(base_y, 0.05), town.FLOOR, WallMaterial.WallShader, Vector2(qlo, qhi))
			return mats[k]
		Bucket.JOINED_ROOF:
			var k := "joined_roof/" + str(palette[1])
			if not mats.has(k):
				var m := ShaderMaterial.new()
				m.shader = town.JoinedRoofShader
				m.set_shader_parameter("roof_color", palette[1])
				var glaze: Texture2D = preload("res://scripts/visual/city_creation_artisan_textures.gd").get_texture("terracotta")
				if glaze != null: m.set_shader_parameter("use_roof_glaze", true); m.set_shader_parameter("roof_glaze_tex", glaze)
				mats[k] = m
			return mats[k]
		Bucket.PHASE_LAMP:
			var k := "_baked/phase_lamp"
			if not mats.has(k):
				mats[k] = PhaseLamp.material(town, Color("e8c47b"), Color("e8b565"), 0.35)
			return mats[k]
		Bucket.CLOCKWORK_BRICK:
			return town.Clockwork.wall_material(town, palette[0])
		Bucket.COMP_SLATE_DS:
			var k := "_baked/comp_slate_ds"
			if not mats.has(k):
				var src := WallMaterial.source(Color.WHITE, null, "component", WallMaterial.Kind.SLATE)
				src.cull_mode = BaseMaterial3D.CULL_DISABLED
				src.vertex_color_use_as_albedo = true; src.vertex_color_is_srgb = true
				mats[k] = src
			return mats[k]
		Bucket.COMP_CANTILEVER:
			var qlo := snappedf(min_y, 0.25); var qhi := snappedf(max_y, 0.25)
			var k := "_baked/comp_cant/%.2f/%.2f" % [qlo, qhi]
			if not mats.has(k):
				var src := WallMaterial.source(Color.WHITE, null, "component", WallMaterial.Kind.CANTILEVER)
				mats[k] = WallMaterial.merged(src, snappedf(base_y, 0.05), town.FLOOR, WallMaterial.WallShader, Vector2(qlo, qhi))
			return mats[k]
		Bucket.BRONZE:
			var k := "_baked/bronze"
			if not mats.has(k):
				var m := StandardMaterial3D.new()
				m.albedo_color = Color.WHITE; m.roughness = 0.72
				m.vertex_color_use_as_albedo = true; m.vertex_color_is_srgb = true
				mats[k] = m
			return mats[k]
		Bucket.GLASS_DARK:
			var k := "_baked/glass_dark"
			if not mats.has(k):
				var m := StandardMaterial3D.new()
				m.albedo_color = Color.WHITE; m.roughness = 0.25
				m.vertex_color_use_as_albedo = true; m.vertex_color_is_srgb = true
				mats[k] = m
			return mats[k]
	return town._material(Color.WHITE)
