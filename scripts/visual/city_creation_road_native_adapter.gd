extends RefCounted
## Adapter bridging GDScript road/edge/earthworks pipelines to C++ CityRoadGeometryKernel.
## Falls back cleanly to GDScript when the native GDExtension is absent.
const Junctions := preload("res://scripts/world/city_creation_junctions.gd")
const HeightContext := preload("res://scripts/visual/city_creation_road_height_context.gd")

static func available() -> bool:
	return ClassDB.class_exists("CityRoadGeometryKernel")

static func _kernel() -> RefCounted:
	return ClassDB.instantiate("CityRoadGeometryKernel")

static func exposed_boundary(groups: Array, weld: float) -> Dictionary:
	if not available(): return {}
	var raw: Dictionary = _kernel().exposed_boundary(groups, weld)
	var packed: PackedVector2Array = raw.segments
	var segments: Array = []
	for i in range(0, packed.size(), 2):
		segments.append([packed[i], packed[i + 1]])
	return {"segments": segments, "packed_segments": packed, "contours": raw.contours}

static func scanline_union(groups: Array, height: float, subtract: Array = [], clip_to: Array = []) -> Array[Vector3]:
	if not available():
		return []
	var packed: PackedVector3Array = _kernel().scanline_union(groups, height, subtract, clip_to)
	var out: Array[Vector3] = []
	out.assign(packed)
	return out

static func tessellate_cells(vertices: Array[Vector3], regions: Array[Rect2], use_regions: bool, cell_size: float) -> Array[Vector3]:
	if not available():
		return []
	var reg_arr: Array = []
	for r: Rect2 in regions: reg_arr.append(r)
	var packed: PackedVector3Array = _kernel().tessellate_cells(PackedVector3Array(vertices), reg_arr, use_regions, cell_size)
	var out: Array[Vector3] = []
	out.assign(packed)
	return out

static func bake_road_surface(renderer: Node3D, samples: Array[Vector2], vertices: Array[Vector3],
		width: float, bridge_spans: Array[Vector2], stone_spans: Array[Vector2], material_code: float) -> Array:
	if not available() or vertices.is_empty():
		return []
	var began := Time.get_ticks_usec()
	var k := _kernel()
	var p_verts := PackedVector3Array(vertices)
	var p_samples := PackedVector2Array(samples)
	var p_bspans := PackedVector2Array(bridge_spans)
	var p_sspans := PackedVector2Array(stone_spans)
	var proj: Dictionary = k.project_vertices_to_road(p_verts, p_samples, width, p_bspans, p_sspans, PackedVector2Array(), 0.0, width * 0.5 + Junctions.EXTRA + 0.002)
	var ctx_key := [renderer.state.get_instance_id(), renderer.state.revision]
	var ctx: RefCounted
	if renderer.get_meta("_road_height_ctx_key", []) == ctx_key:
		ctx = renderer.get_meta("_road_height_ctx")
	else:
		ctx = HeightContext.new(renderer.state)
		renderer.set_meta("_road_height_ctx_key", ctx_key)
		renderer.set_meta("_road_height_ctx", ctx)
	var uq: PackedVector2Array = proj.unique_queries
	var qh := PackedFloat32Array()
	qh.resize(uq.size())
	for i in range(uq.size()):
		qh[i] = float(ctx.height_at(uq[i]))
	if renderer.has_method("_add_stat"):
		renderer._add_stat("road_heights_ms", float(Time.get_ticks_usec() - began) / 1000.0)
		renderer._add_stat("road_height_vertices", float(proj.unique_query_idx.size()))
		renderer._add_stat("road_height_queries", float(uq.size()))
	else:
		renderer.rebuild_stats.road_heights_ms = float(renderer.rebuild_stats.get("road_heights_ms", 0.0)) + float(Time.get_ticks_usec() - began) / 1000.0
		renderer.rebuild_stats.road_height_vertices = int(renderer.rebuild_stats.get("road_height_vertices", 0)) + proj.unique_query_idx.size()
		renderer.rebuild_stats.road_height_queries = int(renderer.rebuild_stats.get("road_height_queries", 0)) + uq.size()
	return k.build_road_surface_arrays(p_verts, proj.vertex_unique_idx, proj.unique_query_idx, qh, proj.unique_paving, proj.unique_uv, material_code)

static func bake_soft_edge(planar: Dictionary, samples: Array[Vector2], width: float,
		spans: Array[Vector2], height_at: Callable, edge_search: float) -> Dictionary:
	if not available():
		return {}
	var verts: Array[Vector3] = planar.vertices
	if verts.is_empty():
		return {"arrays": [], "stats": {"triangles": 0, "vertices": 0}}
	var packed_segs: PackedVector2Array
	if planar.has("packed_segments"):
		packed_segs = planar.packed_segments
	else:
		var segs: Array = planar.segments
		packed_segs.resize(segs.size() * 2)
		for i in range(segs.size()):
			packed_segs[i * 2] = segs[i][0]
			packed_segs[i * 2 + 1] = segs[i][1]
	var k := _kernel()
	var p_verts := PackedVector3Array(verts)
	var proj: Dictionary = k.project_vertices_to_road(
		p_verts, PackedVector2Array(samples), width, PackedVector2Array(spans), PackedVector2Array(),
		packed_segs, edge_search, width * 0.5 + edge_search + 0.01)
	var uq: PackedVector2Array = proj.unique_queries
	var qh := PackedFloat32Array()
	qh.resize(uq.size())
	for i in range(uq.size()):
		qh[i] = float(height_at.call(uq[i]))
	return k.build_soft_edge_arrays(p_verts, proj.vertex_unique_idx, proj.unique_query_idx, qh, proj.unique_paving, proj.unique_edge_col, proj.tri_mid_edge_col)

static func prepare_shore_bed(renderer: Node3D, road: Dictionary, arrays: Array) -> Dictionary:
	if not available() or arrays.is_empty():
		return {}
	var city: RefCounted = renderer.state
	var road_w := float(road.width)
	var near := false
	for i in range(1, road.points.size()):
		var a := Vector2(road.points[i - 1][0], road.points[i - 1][1])
		var b := Vector2(road.points[i][0], road.points[i][1])
		var count := maxi(1, ceili(a.distance_to(b) / 0.35))
		for j in range(count + 1):
			if city.water_clearance(a.lerp(b, float(j) / count)) < road_w * 0.5 + 1.1:
				near = true
				break
		if near: break
	if not near:
		return {"bed": {"faces": [], "pieces": [], "triangles": 0}, "mesh": {"arrays": [], "collision": PackedVector3Array()}}
	var wsegs := PackedFloat64Array()
	for water: Dictionary in city.waters:
		var pts: Array = water.points
		var hw := float(water.width) * 0.5
		for i in range(1, pts.size()):
			wsegs.append(float(pts[i - 1][0])); wsegs.append(float(pts[i - 1][1]))
			wsegs.append(float(pts[i][0])); wsegs.append(float(pts[i][1]))
			wsegs.append(hw)
	var t = renderer.Terrain
	var raw: Dictionary = _kernel().build_shore_road_bed(
		arrays[Mesh.ARRAY_VERTEX], arrays[Mesh.ARRAY_INDEX], road_w,
		city._ground_terrain.vertices, float(t.LAND_RECT.position.x), float(t.LAND_RECT.position.y),
		float(t.STEP), int(t.COLUMNS), int(t.ROWS), wsegs)
	var faces_arr: Array[Vector3] = []
	faces_arr.assign(raw.faces)
	return {
		"bed": {"faces": faces_arr, "pieces": [], "triangles": int(raw.triangles)},
		"mesh": {"arrays": raw.arrays, "collision": raw.collision},
	}

static func prepare_triangle_mesh(faces: Array, build_collision: bool = true) -> Dictionary:
	if not available() or faces.is_empty():
		return {}
	return _kernel().build_triangle_mesh(PackedVector3Array(faces), build_collision)
