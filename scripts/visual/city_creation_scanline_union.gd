extends RefCounted
## Pure X/Z contour operations shared by water and road preparation.

static func union(groups: Array, height: float, subtract: Array = [], clip_to: Array = []) -> Array[Vector3]:
	if preload("res://scripts/visual/city_creation_road_native_adapter.gd").available():
		return preload("res://scripts/visual/city_creation_road_native_adapter.gd").scanline_union(groups, height, subtract, clip_to)
	# Exact trapezoids between contour vertices, not a terrain grid. Each contour
	# group uses even/odd fill; union its intervals with all other stroke groups.
	# Holes, self-returning channels and water inside an island remain truthful.
	var edges_by_group: Array = []
	var starts_by_group: Array = []
	var active_by_group: Array = []
	var cursors: Array[int] = []
	var levels: Array[float] = []
	# Neighbour cuts can extend across the whole city, but no output exists
	# outside the source's vertical extent or its final clipping mask. Retain
	# exact event heights and ordering within that intersection.
	var low:=INF;var high:=-INF
	for group:Array in groups:
		for contour:PackedVector2Array in group:
			for point:Vector2 in contour:low=minf(low,point.y);high=maxf(high,point.y)
	if not clip_to.is_empty():
		var clip_low:=INF;var clip_high:=-INF
		for contour:PackedVector2Array in clip_to:
			for point:Vector2 in contour:clip_low=minf(clip_low,point.y);clip_high=maxf(clip_high,point.y)
		low=maxf(low,clip_low);high=minf(high,clip_high)
	if low <= high:
		levels.append(low); levels.append(high)
	var inputs:Array=groups+subtract
	if not clip_to.is_empty():inputs.append(clip_to)
	for group: Array in inputs:
		var edges: Array = []
		for contour: PackedVector2Array in group:
			var csize := contour.size()
			for index in range(csize):
				var a := contour[index]
				var b := contour[(index + 1) % csize]
				var ay := a.y; var by := b.y
				if ay >= low and ay <= high: levels.append(ay)
				var dy := by - ay
				if absf(dy) > 0.000001:
					var ey0 := minf(ay, by); var ey1 := maxf(ay, by)
					if ey1 >= low and ey0 <= high:
						edges.append([a, b, ey0, ey1, edges.size(), (b.x - a.x) / dy])
		edges_by_group.append(edges)
		var starts: Array = edges.duplicate()
		starts.sort_custom(func(a: Array,b: Array) -> bool: return float(a[2])<float(b[2]))
		starts_by_group.append(starts)
		active_by_group.append([])
		cursors.append(0)
	# Crossing edges from different groups are additional events. Splitting at
	# those heights makes the interval ordering exact across overlapping groups.
	if edges_by_group.size()>1:
		preload("res://scripts/visual/city_creation_scanline_crossings.gd").collect(edges_by_group,levels)
	levels.sort()
	var unique: Array[float] = []
	for level: float in levels:
		if unique.is_empty() or level - unique[-1] > 0.000001: unique.append(level)
	var vertices: Array[Vector3] = []
	for index in range(unique.size() - 1):
		var y0 := unique[index]
		var y1 := unique[index + 1]
		if y1<low or y0>high:continue
		var middle := (y0 + y1) * 0.5
		var intervals: Array = []
		var excluded: Array = []
		var clipping: Array = []
		for group_index in range(edges_by_group.size()):
			# Enter/leave edges once as the scanline advances. Original serial
			# order is retained for coincident crossings, so emitted trapezoids
			# remain identical to the exhaustive even/odd implementation.
			var starts: Array = starts_by_group[group_index]
			var edges: Array = active_by_group[group_index]
			var changed := false
			while cursors[group_index]<starts.size() and float(starts[cursors[group_index]][2])<middle:
				edges.append(starts[cursors[group_index]])
				cursors[group_index]+=1
				changed=true
			for edge_index in range(edges.size()-1,-1,-1):
				if float(edges[edge_index][3])<=middle:
					edges.remove_at(edge_index)
					changed=true
			if changed: edges.sort_custom(func(a: Array,b: Array) -> bool: return int(a[4])<int(b[4]))
			if edges.is_empty(): continue
			var crossings: Array = []
			for edge: Array in edges:
				crossings.append([_water_edge_x(edge, middle), _water_edge_x(edge, y0), _water_edge_x(edge, y1)])
			crossings.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
			for pair in range(0, crossings.size() - 1, 2):
				if group_index < groups.size(): intervals.append([crossings[pair], crossings[pair + 1]])
				elif not clip_to.is_empty() and group_index==inputs.size()-1:clipping.append([crossings[pair],crossings[pair+1]])
				else: excluded.append([crossings[pair], crossings[pair + 1]])
		if intervals.size()>1: intervals.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0][0]) < float(b[0][0]))
		var joined: Array = []
		for interval: Array in intervals:
			if joined.is_empty() or float(interval[0][0]) > float(joined[-1][1][0]) + 0.000001:
				joined.append(interval)
			elif float(interval[1][0]) > float(joined[-1][1][0]):
				joined[-1][1] = interval[1]
		for cut: Array in excluded:
			var remaining: Array = []
			for interval: Array in joined:
				if float(cut[1][0]) <= float(interval[0][0]) or float(cut[0][0]) >= float(interval[1][0]):
					remaining.append(interval)
					continue
				if float(cut[0][0]) > float(interval[0][0]): remaining.append([interval[0],cut[0]])
				if float(cut[1][0]) < float(interval[1][0]): remaining.append([cut[1],interval[1]])
			joined = remaining
		if not clip_to.is_empty():
			var clipped:Array=[]
			for interval:Array in joined:
				for mask:Array in clipping:
					var left:Array=interval[0] if float(interval[0][0])>float(mask[0][0]) else mask[0]
					var right:Array=interval[1] if float(interval[1][0])<float(mask[1][0]) else mask[1]
					if float(left[0])<float(right[0]):clipped.append([left,right])
			joined=clipped
		for interval: Array in joined:
			var a := Vector2(float(interval[0][1]), y0)
			var b := Vector2(float(interval[1][1]), y0)
			var c := Vector2(float(interval[1][2]), y1)
			var d := Vector2(float(interval[0][2]), y1)
			append_triangle(vertices, a, b, c, height)
			append_triangle(vertices, a, c, d, height)
	return vertices

static func _water_edge_x(edge: Array, height: float) -> float:
	var a: Vector2 = edge[0]
	return a.x + (height - a.y) * float(edge[5])

static func append_triangle(vertices: Array[Vector3], a: Vector2, b: Vector2, c: Vector2, height: float) -> void:
	var winding := (b-a).cross(c-a)
	if absf(winding) < .0000001: return
	var first := Vector3(a.x,height,a.y)
	var second := Vector3(b.x,height,b.y)
	var third := Vector3(c.x,height,c.y)
	vertices.append_array([first,third,second] if winding>0.0 else [first,second,third])

