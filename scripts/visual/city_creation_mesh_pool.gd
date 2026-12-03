extends RefCounted
## Shared primitive mesh and double-sided material pooling for CreationRenderer.
## Keeps identical geometry, normals, winding, and material properties while
## avoiding thousands of throwaway PrimitiveMesh/StandardMaterial3D allocations.

static func double_sided_material(renderer, color: Color) -> StandardMaterial3D:
	var key := "ds/" + color.to_html()
	if renderer.materials.has(key):
		return renderer.materials[key]
	var mat := renderer._material(color).duplicate() as StandardMaterial3D
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	renderer.materials[key] = mat
	return mat

static func cylinder_mesh(renderer, bottom: float, top: float, height: float, sides: int) -> CylinderMesh:
	var cache: Variant = renderer.get_meta("assembly_cylinders") if renderer.has_meta("assembly_cylinders") else null
	if cache == null:
		cache = {}
		renderer.set_meta("assembly_cylinders", cache)
	var key := [bottom, top, height, sides]
	if cache.has(key):
		return cache[key]
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = bottom
	mesh.top_radius = top
	mesh.height = height
	mesh.radial_segments = sides
	if cache.size() < 512:
		mesh.set_meta("creation_immutable_prefab", true)
		cache[key] = mesh
	return mesh

static func sphere_mesh(renderer) -> SphereMesh:
	if renderer.has_meta("assembly_unit_sphere"):
		return renderer.get_meta("assembly_unit_sphere")
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	mesh.radial_segments = 10
	mesh.rings = 5
	mesh.set_meta("creation_immutable_prefab", true)
	renderer.set_meta("assembly_unit_sphere", mesh)
	return mesh

static func foundation_plane(renderer, unit: float) -> PlaneMesh:
	if renderer.has_meta("assembly_foundation_plane"):
		return renderer.get_meta("assembly_foundation_plane")
	var plane := PlaneMesh.new()
	plane.size = Vector2(unit + 0.7, unit + 0.7)
	plane.set_meta("creation_immutable_prefab", true)
	renderer.set_meta("assembly_foundation_plane", plane)
	return plane

static func triangles(renderer, parent: Node3D, vertices: Array, color: Color) -> MeshInstance3D:
	var count := vertices.size()
	var mesh: ArrayMesh
	if count > 0 and count <= 36:
		# Fast indexed flat-normal path for quads, gables, awnings, and pediment faces.
		# Winding is reversed (0, 2, 1) to match SurfaceTool's outward-normal convention.
		var verts := PackedVector3Array()
		var norms := PackedVector3Array()
		var idxs := PackedInt32Array()
		verts.resize(count)
		norms.resize(count)
		idxs.resize(count)
		var i := 0
		while i < count:
			var v0: Vector3 = vertices[i]
			var v1: Vector3 = vertices[i + 2]
			var v2: Vector3 = vertices[i + 1]
			var n := (v2 - v0).cross(v1 - v0)
			var nlen := n.length()
			if nlen > 0.0000001:
				n /= nlen
			else:
				n = Vector3.UP
			verts[i] = v0
			verts[i + 1] = v1
			verts[i + 2] = v2
			norms[i] = n
			norms[i + 1] = n
			norms[i + 2] = n
			idxs[i] = i
			idxs[i + 1] = i + 1
			idxs[i + 2] = i + 2
			i += 3
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = norms
		arrays[Mesh.ARRAY_INDEX] = idxs
		mesh = ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	else:
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		for index in range(0, count, 3):
			surface.add_vertex(vertices[index])
			surface.add_vertex(vertices[index + 2])
			surface.add_vertex(vertices[index + 1])
		surface.generate_normals()
		surface.index()
		mesh = surface.commit()
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = double_sided_material(renderer, color)
	parent.add_child(node)
	return node

static func road_water_signature(renderer, road: Dictionary) -> Array:
	var id := str(road.get("id", ""))
	var geom: Dictionary = renderer._road_geometry(road)
	var reach: Rect2 = geom.bounds.grow(float(road.get("width", 1.1)) * 0.5 + 3.8)
	var local_waters: Array = []
	for water: Dictionary in renderer._water_records():
		var pts: Array = water.points
		var wb := Rect2(Vector2(float(pts[0][0]), float(pts[0][1])), Vector2.ZERO)
		for pt: Array in pts: wb = wb.expand(Vector2(float(pt[0]), float(pt[1])))
		if wb.grow(float(water.width) * 0.5 + 1.0).intersects(reach, true):
			local_waters.append(water)
	var input := hash([road.points, road.get("width", 1.1), local_waters, renderer.state.road_profile(road).signature])
	var cached: Dictionary = renderer.road_water_signatures.get(id, {})
	if cached.get("input", -1) == input:
		return cached.signature
	var signature: Array = []
	var samples: Array[Vector2] = geom.samples
	var city: RefCounted = renderer.state
	var no_waters: bool = city.waters.is_empty()
	var ctx_key := [city.get_instance_id(), city.revision]
	var hctx: RefCounted
	if renderer.get_meta("_road_height_ctx_key", []) == ctx_key:
		hctx = renderer.get_meta("_road_height_ctx")
	else:
		hctx = preload("res://scripts/visual/city_creation_road_height_context.gd").new(city)
		renderer.set_meta("_road_height_ctx_key", ctx_key)
		renderer.set_meta("_road_height_ctx", hctx)
	var heights := PackedFloat32Array()
	heights.resize(samples.size())
	for i in range(samples.size()):
		heights[i] = float(hctx.height_at(samples[i]))
	for index in range(samples.size() - 1):
		var mid := (samples[index] + samples[index + 1]) * 0.5
		var wet: bool = (absf(mid.x - (3.0 + sin(mid.y * 0.17) * 0.52)) - 2.3 < -0.02) if no_waters else (renderer._water_clearance(mid) < -0.02)
		signature.append([heights[index], heights[index + 1], wet])
	for endpoint: Vector2 in [samples[0], samples[-1]]:
		var dry: bool = (absf(endpoint.x - (3.0 + sin(endpoint.y * 0.17) * 0.52)) - 2.3 > -0.02) if no_waters else (renderer._water_clearance(endpoint) > -0.02)
		signature.append(dry)
	renderer.road_water_signatures[id] = {"input": input, "signature": signature}
	return signature

static func install_box_batches(parent: Node3D, batches: Dictionary) -> void:
	for batch: Dictionary in batches.values():
		var surface: SurfaceTool = batch.surface
		var mesh := surface.commit()
		if mesh.get_surface_count() == 0:
			continue
		var node := MeshInstance3D.new()
		node.mesh = mesh
		node.material_override = batch.material
		parent.add_child(node)

static func prepare_background_tree_batches(terrain: RefCounted, base_h: float, background_trees: Array, foliage) -> Dictionary:
	var groups: Dictionary = {}
	var keys: Array = []
	for tree: Dictionary in background_trees:
		var p: Vector2 = tree.at
		var kind := "cypress" if bool(tree.cypress) else "olive"
		var seed_value := hash(p)
		var variant := posmod(seed_value, 3)
		var key := "%s:%d" % [kind, variant]
		if not groups.has(key):
			groups[key] = {"kind": kind, "variant": variant, "transforms": ([] as Array[Transform3D])}
			keys.append(key)
		var scale_value := float(tree.scale)
		var yaw := float(posmod(seed_value, 6283)) / 1000.0
		var xf := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * scale_value), Vector3(p.x, terrain.height_at(p) - base_h, p.y))
		(groups[key].transforms as Array[Transform3D]).append(xf)
	# Pre-generate CPU geometry arrays in parallel across WorkerThreadPool
	var raw_by_key: Array = []
	raw_by_key.resize(keys.size())
	var job := func(i: int) -> void:
		var g: Dictionary = groups[keys[i]]
		var temp_foliage = foliage.get_script().new()
		raw_by_key[i] = temp_foliage.prepare_cpu(g.kind, int(g.variant))
	if keys.size() > 1:
		var tid := WorkerThreadPool.add_group_task(job, keys.size(), 1, true, "BgFoliagePrep")
		WorkerThreadPool.wait_for_group_task_completion(tid)
	else:
		for i in range(keys.size()): job.call(i)
	for i in range(keys.size()):
		groups[keys[i]]["cpu_parts"] = raw_by_key[i]
	return groups

static func install_background_tree_batch(landscape: Node3D, key: String, batch: Dictionary, foliage) -> void:
	var transforms: Array = batch.transforms
	if transforms.is_empty(): return
	if batch.has("cpu_parts") and not foliage._cpu_parts.has(key):
		foliage._cpu_parts[key] = batch.cpu_parts
	var parts: Dictionary = foliage.parts(str(batch.kind), int(batch.variant))
	var safe := preload("res://scripts/visual/city_creation_safe_instances.gd")
	for part: String in parts:
		var src_mesh: Mesh = parts[part]
		if src_mesh == null or src_mesh.get_surface_count() == 0: continue
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = src_mesh
		safe.initialize(multi, transforms.size())
		for xf: Transform3D in transforms:
			safe.append(multi, xf)
		var node := MultiMeshInstance3D.new()
		node.name = "BgTrees_%s_%s" % [key.replace(":", "_"), part]
		node.multimesh = multi
		node.material_override = foliage.material(part)
		landscape.add_child(node)

static func build_background_trees(renderer, landscape: Node3D, background_trees: Array, foliage) -> void:
	var batches := prepare_background_tree_batches(renderer.state._ground_terrain, renderer.Terrain.BASE_HEIGHT, background_trees, foliage)
	for key: String in batches:
		install_background_tree_batch(landscape, key, batches[key], foliage)
