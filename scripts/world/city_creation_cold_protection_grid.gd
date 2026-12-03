extends RefCounted
## The first unsculpted protection field starts as the raw grid. Only bins
## containing authored protection can change a vertex or its zero offset.
const WaterDistance = preload("res://scripts/world/city_creation_water_distance.gd")

static func prepare(terrain: RefCounted, water_clearance: Callable, _influence: Callable, waters: Array = []) -> Array:
	var origin: Vector2 = terrain.LAND_RECT.position
	var span: float = terrain.BIN_SIZE
	var step: float = terrain.STEP
	var cols: int = terrain.COLUMNS
	var rows: int = terrain.ROWS
	var base_y: float = terrain.BASE_HEIGHT
	var raw_v: PackedFloat32Array = terrain.raw_vertices
	var raw_o: PackedFloat32Array = terrain.raw_offsets
	var is_state_water := water_clearance.get_method() == &"water_clearance"
	var vertices: PackedFloat32Array
	var offsets: PackedFloat32Array
	var fallback_keys: Array[Vector2i] = []

	if is_state_water and ClassDB.class_exists("CityTerrainProtection"):
		var bin_coords := PackedInt32Array()
		var bin_ranges := PackedInt32Array()
		var act_all := PackedFloat64Array()
		var core_all := PackedFloat64Array()
		var leg_all := PackedFloat64Array()
		var nat_all := PackedFloat64Array()
		for key: Vector2i in terrain._protection_queries:
			var query: RefCounted = terrain._protection_queries[key]
			if query.has_polygons():
				fallback_keys.append(key)
				continue
			bin_coords.append(key.x)
			bin_coords.append(key.y)
			bin_ranges.append(act_all.size()); bin_ranges.append(query.act_f.size()); act_all.append_array(query.act_f)
			bin_ranges.append(core_all.size()); bin_ranges.append(query.core_f.size()); core_all.append_array(query.core_f)
			bin_ranges.append(leg_all.size()); bin_ranges.append(query.leg_f.size()); leg_all.append_array(query.leg_f)
			bin_ranges.append(nat_all.size()); bin_ranges.append(query.nat_f.size()); nat_all.append_array(query.nat_f)
		var water_segs := PackedFloat64Array()
		for w: Dictionary in waters:
			var pts: Array = w.points
			var hw := float(w.width) * 0.5
			if pts.size() == 1:
				var px := float(pts[0][0]); var py := float(pts[0][1])
				water_segs.append_array(PackedFloat64Array([px, py, px, py, hw]))
			else:
				for i in range(1, pts.size()):
					water_segs.append_array(PackedFloat64Array([float(pts[i - 1][0]), float(pts[i - 1][1]), float(pts[i][0]), float(pts[i][1]), hw]))
		var kernel: RefCounted = ClassDB.instantiate("CityTerrainProtection")
		var native_res: Array = kernel.call("apply_bins", raw_v, raw_o, origin.x, origin.y, step, cols, rows, span, base_y, bin_coords, bin_ranges, act_all, core_all, leg_all, nat_all, water_segs)
		vertices = native_res[0]
		offsets = native_res[1]
		if fallback_keys.is_empty():
			return [vertices, offsets]
	else:
		vertices = raw_v.duplicate()
		offsets = raw_o.duplicate()
		for key: Vector2i in terrain._protection_queries:
			fallback_keys.append(key)

	var wd: RefCounted = null
	if is_state_water and not waters.is_empty():
		wd = WaterDistance.new()
		wd.prepare(waters)

	for key: Vector2i in fallback_keys:
		var query: RefCounted = terrain._protection_queries[key]
		var cx := float(key.x) * span
		var cz := float(key.y) * span
		var x0 := maxi(0, ceili((cx - origin.x) / step))
		var z0 := maxi(0, ceili((cz - origin.y) / step))
		var x1 := mini(cols, ceili((cx + span - origin.x) / step))
		var z1 := mini(rows, ceili((cz + span - origin.y) / step))
		for z in range(z0, z1):
			var az := origin.y + float(z) * step
			var rx := 3.0 + sin(az * 0.17) * 0.52
			var row_off := z * cols
			for x in range(x0, x1):
				var index := row_off + x
				var ax := origin.x + float(x) * step
				var raw: float = raw_v[index]
				var height: float = query.height_fast(ax, az, raw, base_y)
				if height != raw:
					if height > raw:
						var clearance: float
						if is_state_water:
							var river := absf(ax - rx) - 2.3
							clearance = river if wd == null else float(wd.distance(Vector2(ax, az), river))
						else:
							clearance = float(water_clearance.call(Vector2(ax, az)))
						height = lerpf(raw, height, smoothstep(-0.05, 0.35, clearance))
					vertices[index] = height
					offsets[index] = raw_o[index] + vertices[index] - raw
	return [vertices, offsets]
