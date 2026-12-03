extends RefCounted
## Partition already clipped bridge paving or soft edges in X/Z before sampling heights.
## A cell diagonal is under 0.6 m, the existing bridge triangle edge limit.
## Flat dry spans far from water, bridges, slopes or stepping stones remain
## exact coplanar triangles without redundant 0.4 m micro-subdivision.
const CELL := 0.40625

static func active_regions(profile: Dictionary, road_width: float) -> Array[Rect2]:
	var samples: Array = profile.get("samples", [])
	if samples.size() < 2:
		return []
	var margin := road_width * 0.5 + 2.6
	var regions: Array[Rect2] = []
	var active_box := Rect2()
	var has_active := false
	for i in range(samples.size()):
		var s: Dictionary = samples[i]
		var y: float = float(s.y)
		var active := bool(s.get("bridge", false)) or bool(s.get("stepping", false))
		if not active and i > 0 and absf(y - float(samples[i - 1].y)) > 0.0005:
			active = true
		if not active and i + 1 < samples.size() and absf(y - float(samples[i + 1].y)) > 0.0005:
			active = true
		if active:
			var xz: Vector2 = s.xz
			var box := Rect2(xz - Vector2.ONE * margin, Vector2.ONE * (margin * 2.0))
			if not has_active:
				active_box = box
				has_active = true
			elif active_box.intersects(box, true):
				active_box = active_box.merge(box)
			else:
				regions.append(active_box)
				active_box = box
	if has_active:
		regions.append(active_box)
	for run: Dictionary in profile.get("bridge_runs", []):
		var r_samples: Array = run.get("samples", samples)
		var start_d := float(run.start) - 2.5
		var end_d := float(run.end) + 2.5
		var box := Rect2()
		var ok := false
		for s: Dictionary in r_samples:
			var d := float(s.distance)
			if d >= start_d and d <= end_d:
				var p: Vector2 = s.xz
				box = Rect2(p, Vector2.ZERO) if not ok else box.expand(p)
				ok = true
		if ok:
			regions.append(box.grow(margin))
	for run: Dictionary in profile.get("stepping_runs", []):
		if run.has("bounds"):
			regions.append(Rect2(run.bounds).grow(margin))
	for tread: Dictionary in profile.get("treads", []):
		var tb := Rect2(Vector2(tread.a), Vector2.ZERO).expand(Vector2(tread.b)).grow(margin)
		regions.append(tb)
	return regions

static func tessellate(vertices: Array[Vector3], regions: Array[Rect2] = [], use_regions: bool = false) -> Array[Vector3]:
	if preload("res://scripts/visual/city_creation_road_native_adapter.gd").available():
		return preload("res://scripts/visual/city_creation_road_native_adapter.gd").tessellate_cells(vertices, regions, use_regions, CELL)
	var output: Array[Vector3] = []
	var snapped: Array[Rect2] = []
	if use_regions:
		if regions.is_empty():
			for v: Vector3 in vertices:
				output.append(Vector3(v.x, 0.0, v.z))
			return output
		for r: Rect2 in regions:
			var x0 := floorf(r.position.x / CELL) * CELL
			var y0 := floorf(r.position.y / CELL) * CELL
			var x1 := ceilf(r.end.x / CELL) * CELL
			var y1 := ceilf(r.end.y / CELL) * CELL
			snapped.append(Rect2(x0, y0, x1 - x0, y1 - y0))
	for index in range(0,vertices.size(),3):
		var v0 := vertices[index]
		var v1 := vertices[index+1]
		var v2 := vertices[index+2]
		var points := PackedVector2Array([Vector2(v0.x, v0.z), Vector2(v1.x, v1.z), Vector2(v2.x, v2.z)])
		if not use_regions:
			_tessellate_convex(points, output)
			continue
		var min_x := minf(v0.x, minf(v1.x, v2.x))
		var max_x := maxf(v0.x, maxf(v1.x, v2.x))
		var min_z := minf(v0.z, minf(v1.z, v2.z))
		var max_z := maxf(v0.z, maxf(v1.z, v2.z))
		var hits := false
		for r: Rect2 in snapped:
			if max_x > r.position.x and min_x < r.end.x and max_z > r.position.y and min_z < r.end.y:
				hits = true
				break
		if not hits:
			output.append(Vector3(v0.x, 0.0, v0.z))
			output.append(Vector3(v1.x, 0.0, v1.z))
			output.append(Vector3(v2.x, 0.0, v2.z))
			continue
		var outside: Array[PackedVector2Array] = [points]
		var inside: Array[PackedVector2Array] = []
		for r: Rect2 in snapped:
			var next_outside: Array[PackedVector2Array] = []
			for poly: PackedVector2Array in outside:
				var p_left := _clip(poly, 0, r.position.x, -1.0)
				if p_left.size() >= 3: next_outside.append(p_left)
				var rem := _clip(poly, 0, r.position.x, 1.0)
				if rem.size() < 3: continue
				var p_right := _clip(rem, 0, r.end.x, 1.0)
				if p_right.size() >= 3: next_outside.append(p_right)
				rem = _clip(rem, 0, r.end.x, -1.0)
				if rem.size() < 3: continue
				var p_top := _clip(rem, 1, r.position.y, -1.0)
				if p_top.size() >= 3: next_outside.append(p_top)
				rem = _clip(rem, 1, r.position.y, 1.0)
				if rem.size() < 3: continue
				var p_bot := _clip(rem, 1, r.end.y, 1.0)
				if p_bot.size() >= 3: next_outside.append(p_bot)
				var p_in := _clip(rem, 1, r.end.y, -1.0)
				if p_in.size() >= 3: inside.append(p_in)
			outside = next_outside
		for poly: PackedVector2Array in outside:
			_emit_fan(poly, output)
		for poly: PackedVector2Array in inside:
			_tessellate_convex(poly, output)
	return output

static func _emit_fan(part: PackedVector2Array, output: Array[Vector3]) -> void:
	for i in range(1, part.size() - 1):
		var a := part[0]
		var b := part[i]
		var c := part[i + 1]
		if absf((b - a).cross(c - a)) > 0.000001:
			output.append(Vector3(a.x, 0.0, a.y))
			output.append(Vector3(b.x, 0.0, b.y))
			output.append(Vector3(c.x, 0.0, c.y))

static func _tessellate_convex(points: PackedVector2Array, output: Array[Vector3]) -> void:
	var rows := _cell_range(points, 1)
	for row in range(rows.x, rows.y + 1):
		var strip := points if rows.x == rows.y else _clip_cell(points, 1, row)
		if strip.size() < 3: continue
		var columns := _cell_range(strip, 0)
		for column in range(columns.x, columns.y + 1):
			var part := strip if columns.x == columns.y else _clip_cell(strip, 0, column)
			_emit_fan(part, output)

static func _cell_range(points: PackedVector2Array, axis: int) -> Vector2i:
	var low := INF
	var high := -INF
	for point: Vector2 in points:
		low = minf(low,point[axis])
		high = maxf(high,point[axis])
	return Vector2i(floori(low/CELL),ceili(high/CELL)-1)

static func _clip_cell(points: PackedVector2Array, axis: int, index: int) -> PackedVector2Array:
	return _clip(_clip(points,axis,index*CELL,1.0),axis,(index+1)*CELL,-1.0)

static func _clip(points: PackedVector2Array, axis: int, border: float, side: float) -> PackedVector2Array:
	if points.is_empty(): return points
	var output := PackedVector2Array()
	var previous := points[-1]
	var previous_delta := (float(previous[axis])-border)*side
	for current in points:
		var delta := (float(current[axis])-border)*side
		if (previous_delta<0.0 and delta>0.0) or (previous_delta>0.0 and delta<0.0):
			# Interpolate in the same direction from both sides of a shared edge.
			var start := previous
			var end := current
			if previous[axis]>current[axis]:
				start = current
				end = previous
			var crossing := start.lerp(end,(border-start[axis])/(end[axis]-start[axis]))
			crossing[axis] = border
			output.append(crossing)
		if delta>=0.0: output.append(current)
		previous = current
		previous_delta = delta
	return output
