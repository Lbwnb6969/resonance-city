extends RefCounted
## Pooled lightweight live preview for road drawing and house strokes.
## Reuses ImmediateMesh & MultiMeshInstance3D nodes and queries only local 8m
## SpatialChunks so dragging updates stay < 1 ms without mutating State.
const SpatialChunks := preload("res://scripts/world/city_creation_spatial_chunks.gd")
const SafeInstances := preload("res://scripts/visual/city_creation_safe_instances.gd")

const POOL_META := "_light_preview_pool"

static func _ensure_pool(renderer: Node3D) -> Dictionary:
	var preview: Node3D = renderer.preview
	if preview == null: return {}
	var pool: Dictionary = preview.get_meta(POOL_META, {})
	if not pool.is_empty() and is_instance_valid(pool.get("root")):
		return pool
	var root := Node3D.new()
	root.name = "_LightPreviewPool"
	root.set_meta("_pooled_preview", true)
	preview.add_child(root)

	var ribbon_mesh := ImmediateMesh.new()
	var ribbon_node := MeshInstance3D.new()
	ribbon_node.name = "PooledRoadRibbon"
	ribbon_node.mesh = ribbon_mesh
	ribbon_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ribbon_node.visible = false
	root.add_child(ribbon_node)

	var extra_mesh := ImmediateMesh.new()
	var extra_node := MeshInstance3D.new()
	extra_node.name = "PooledRoadExtras"
	extra_node.mesh = extra_mesh
	extra_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	extra_node.visible = false
	root.add_child(extra_node)

	var unit_box := BoxMesh.new()
	unit_box.size = Vector3.ONE
	var rail_mm := MultiMesh.new()
	rail_mm.transform_format = MultiMesh.TRANSFORM_3D
	rail_mm.mesh = unit_box
	var rail_mat := StandardMaterial3D.new()
	rail_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rail_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rail_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var rail_node := MultiMeshInstance3D.new()
	rail_node.name = "BridgePreviewRails"
	rail_node.multimesh = rail_mm
	rail_node.material_override = rail_mat
	rail_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rail_node.visible = false
	root.add_child(rail_node)

	var roof_mesh := ImmediateMesh.new()
	var roof_mat := StandardMaterial3D.new()
	roof_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	roof_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	roof_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var roof_node := MeshInstance3D.new()
	roof_node.name = "PooledStrokeRoofs"
	roof_node.mesh = roof_mesh
	roof_node.material_override = roof_mat
	roof_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	roof_node.visible = false
	root.add_child(roof_node)

	pool = {
		"root": root,
		"ribbon_node": ribbon_node, "ribbon_mesh": ribbon_mesh,
		"extra_node": extra_node, "extra_mesh": extra_mesh,
		"rail_node": rail_node, "rail_mm": rail_mm, "rail_mat": rail_mat,
		"roof_node": roof_node, "roof_mesh": roof_mesh, "roof_mat": roof_mat,
	}
	preview.set_meta(POOL_META, pool)
	return pool

static func hide_pool(renderer: Node3D) -> void:
	if renderer.preview == null: return
	var pool: Dictionary = renderer.preview.get_meta(POOL_META, {})
	if pool.is_empty() or not is_instance_valid(pool.get("root")): return
	for key: String in ["ribbon_node", "extra_node", "rail_node", "roof_node"]:
		var n: Node3D = pool.get(key)
		if is_instance_valid(n): n.visible = false

static func clear_non_pooled(preview: Node3D) -> void:
	if preview == null: return
	for child: Node in preview.get_children():
		if bool(child.get_meta("_pooled_preview", false)): continue
		preview.remove_child(child)
		child.queue_free()

static func draw_road_ribbon(renderer: Node3D, samples: Array[Vector2], width: float, color: Color, lift: float,
		points: Array[Vector2], valid: bool, extras: Array) -> void:
	var pool := _ensure_pool(renderer)
	if pool.is_empty(): return
	var key: Array = preload("res://scripts/visual/city_creation_road_preview_height.gd").key(renderer)
	if key != renderer._preview_height_key:
		renderer._preview_heights.clear()
		renderer._preview_height_key = key
	var heights: Dictionary = {}
	for at: Vector2 in samples:
		heights[at] = renderer._preview_heights[at] if renderer._preview_heights.has(at) else renderer._preview_street_height(at)
	renderer._preview_heights = heights

	var offsets: Array[Vector2] = renderer._road_offsets(samples, width)
	var rmesh: ImmediateMesh = pool.ribbon_mesh
	rmesh.clear_surfaces()
	if samples.size() > 1:
		rmesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		rmesh.surface_set_normal(Vector3.UP)
		for index in range(samples.size() - 1):
			var p := samples[index]; var q := samples[index + 1]
			var y0 := float(heights[p]) + lift; var y1 := float(heights[q]) + lift
			var n0 := offsets[index]; var n1 := offsets[index + 1]
			var a := Vector3(p.x - n0.x, y0, p.y - n0.y)
			var b := Vector3(q.x - n1.x, y1, q.y - n1.y)
			var c := Vector3(q.x + n1.x, y1, q.y + n1.y)
			var d := Vector3(p.x + n0.x, y0, p.y + n0.y)
			rmesh.surface_add_vertex(a); rmesh.surface_add_vertex(c); rmesh.surface_add_vertex(b)
			rmesh.surface_add_vertex(a); rmesh.surface_add_vertex(d); rmesh.surface_add_vertex(c)
		# End discs directly in the same ImmediateMesh (no CylinderMesh nodes)
		var cap_r := width * 0.5
		for endpoint: Vector2 in [points[0], points[-1]]:
			var cy: float = renderer._preview_street_height(endpoint) + (0.013 if valid else lift + 0.001)
			var center := Vector3(endpoint.x, cy, endpoint.y)
			for seg in range(16):
				var a0 := TAU * float(seg) / 16.0
				var a1 := TAU * float(seg + 1) / 16.0
				var v0 := Vector3(endpoint.x + cos(a0) * cap_r, cy, endpoint.y + sin(a0) * cap_r)
				var v1 := Vector3(endpoint.x + cos(a1) * cap_r, cy, endpoint.y + sin(a1) * cap_r)
				rmesh.surface_add_vertex(center); rmesh.surface_add_vertex(v0); rmesh.surface_add_vertex(v1)
		rmesh.surface_end()
		var rnode: MeshInstance3D = pool.ribbon_node
		if lift == 0.0: rnode.material_override = renderer._shared_road_material()
		elif renderer.road_draft_field.material != null and lift < 0.02: rnode.material_override = renderer.road_draft_field.material
		else: rnode.material_override = renderer.MeshPool.double_sided_material(renderer, color)
		rnode.visible = true

	var emesh: ImmediateMesh = pool.extra_mesh
	emesh.clear_surfaces()
	var enode: MeshInstance3D = pool.extra_node
	if not extras.is_empty():
		var started := false
		for polygon: PackedVector2Array in extras:
			var indices := Geometry2D.triangulate_polygon(polygon)
			if indices.is_empty(): continue
			if not started:
				emesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
				emesh.surface_set_normal(Vector3.UP)
				started = true
			for i in range(0, indices.size(), 3):
				var p0 := polygon[indices[i]]; var p1 := polygon[indices[i + 2]]; var p2 := polygon[indices[i + 1]]
				emesh.surface_add_vertex(Vector3(p0.x, renderer._preview_street_height(p0) + 0.04, p0.y))
				emesh.surface_add_vertex(Vector3(p1.x, renderer._preview_street_height(p1) + 0.04, p1.y))
				emesh.surface_add_vertex(Vector3(p2.x, renderer._preview_street_height(p2) + 0.04, p2.y))
		if started:
			emesh.surface_end()
			enode.material_override = renderer.MeshPool.double_sided_material(renderer, color)
			enode.visible = true
		else: enode.visible = false
	else:
		enode.visible = false

static func draw_bridge_rails(renderer: Node3D, samples: Array[Vector2], width: float, color: Color) -> int:
	var pool := _ensure_pool(renderer)
	if pool.is_empty(): return 0
	var transforms: Array[Transform3D] = []
	var segments := 0
	var offset := width * 0.5 + 0.06
	for index in range(samples.size() - 1):
		var a := samples[index]; var b := samples[index + 1]
		var length := a.distance_to(b)
		if length < 0.03: continue
		var tangent := (b - a) / length
		var center := (a + b) * 0.5
		var y: float = (float(renderer._preview_street_height(a)) + float(renderer._preview_street_height(b))) * 0.5 + 0.16
		var seg_xf := Transform3D(Basis(Vector3.UP, atan2(tangent.x, tangent.y)), Vector3(center.x, y, center.y))
		for side_sign: float in [-1.0, 1.0]:
			var sx := side_sign * offset
			transforms.append(seg_xf * Transform3D(Basis.from_scale(Vector3(0.055, 0.28, length + 0.06)), Vector3(sx, 0.14, 0.0)))
			for post in range(3):
				var pz := -length * 0.5 + length * float(post) / 2.0
				transforms.append(seg_xf * Transform3D(Basis.from_scale(Vector3(0.07, 0.40, 0.07)), Vector3(sx, 0.20, pz)))
		segments += 1
	var rnode: MultiMeshInstance3D = pool.rail_node
	if transforms.is_empty():
		rnode.visible = false
		return 0
	var mm: MultiMesh = pool.rail_mm
	SafeInstances.initialize(mm, transforms.size())
	for xf: Transform3D in transforms:
		SafeInstances.append(mm, xf)
	var rmat: StandardMaterial3D = pool.rail_mat
	rmat.albedo_color = color.lightened(0.10)
	rnode.visible = true
	return segments

static func draw_stroke_roofs(renderer: Node3D, origin: Vector2, cells: Array, base_y: float, color: Color) -> int:
	var pool := _ensure_pool(renderer)
	if pool.is_empty(): return 0
	var unit: float = renderer.UNIT
	var floor_h: float = renderer.FLOOR
	var rooms: Dictionary = {}
	for cell: Dictionary in cells:
		if str(cell.get("kind", "room")) != "room": continue
		var key := "%d:%d" % [int(cell.get("level", 0)), int(cell.get("z", 0))]
		rooms.get_or_add(key, []).append(cell)
	var rmesh: ImmediateMesh = pool.roof_mesh
	rmesh.clear_surfaces()
	var roofs := 0
	if not rooms.is_empty():
		rmesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		for key: String in rooms:
			var row: Array = rooms[key]
			row.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.x) < int(b.x))
			var start := 0
			for index in range(row.size() + 1):
				var split := index == row.size() or (index > start and int(row[index].x) != int(row[index - 1].x) + 1)
				if not split: continue
				var first: Dictionary = row[start]; var last: Dictionary = row[index - 1]
				var level := int(first.get("level", 0))
				var low := origin.x + int(first.x) * unit - unit * 0.5 - 0.12
				var high := origin.x + int(last.x) * unit + unit * 0.5 + 0.12
				var center := (low + high) * 0.5
				var eave := base_y + (level + 1) * floor_h + 0.08
				var ridge := eave + 0.49 + float(index - start - 1) * 0.13
				var front := origin.y + int(first.z) * unit - unit * 0.5 - 0.12
				var back := origin.y + int(first.z) * unit + unit * 0.5 + 0.12
				var rf := Vector3(center, ridge, front); var rb := Vector3(center, ridge, back)
				var lf := Vector3(low, eave, front); var hf := Vector3(high, eave, front)
				var lb := Vector3(low, eave, back); var hb := Vector3(high, eave, back)
				rmesh.surface_add_vertex(lf); rmesh.surface_add_vertex(rb); rmesh.surface_add_vertex(rf)
				rmesh.surface_add_vertex(lf); rmesh.surface_add_vertex(lb); rmesh.surface_add_vertex(rb)
				rmesh.surface_add_vertex(rf); rmesh.surface_add_vertex(hb); rmesh.surface_add_vertex(hf)
				rmesh.surface_add_vertex(rf); rmesh.surface_add_vertex(rb); rmesh.surface_add_vertex(hb)
				roofs += 1
				start = index
		rmesh.surface_end()
	var rnode: MeshInstance3D = pool.roof_node
	if roofs > 0:
		var rmat: StandardMaterial3D = pool.roof_mat
		rmat.albedo_color = color
		rnode.visible = true
	else:
		rnode.visible = false
	return roofs

static func local_houses(city: RefCounted, bounds: Rect2) -> Array[Dictionary]:
	return SpatialChunks.query_houses(city, bounds)
