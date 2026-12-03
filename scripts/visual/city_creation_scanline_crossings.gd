extends RefCounted
## One spatial index for the contour intersections of a scanline union.
## Crossing events are sorted by the caller, so bin order is immaterial.
static func collect(groups: Array, levels: Array[float]) -> void:
	var bins: Dictionary = {}
	var edges: Array = []
	for group in range(groups.size()):
		for edge: Array in groups[group]:
			var a: Vector2 = edge[0]
			var b: Vector2 = edge[1]
			var bounds := Rect2(a,Vector2.ZERO).expand(b).grow(.00001)
			var low := Vector2i(bounds.position.floor())
			var high := Vector2i(bounds.end.floor())
			var serial := edges.size()
			edges.append([group,a,b,low,high,minf(a.x,b.x),maxf(a.x,b.x),edge[2],edge[3]])
			for z in range(low.y,high.y+1):
				for x in range(low.x,high.x+1):
					var ids: Array = bins.get_or_add(Vector2i(x,z),[])
					ids.append(serial)
	var visited := PackedInt32Array()
	visited.resize(edges.size())
	visited.fill(-1)
	for serial in range(edges.size()):
		var left: Array = edges[serial]
		var low: Vector2i = left[3]
		var high: Vector2i = left[4]
		for z in range(low.y,high.y+1):
			for x in range(low.x,high.x+1):
				for candidate: int in bins[Vector2i(x,z)]:
					if candidate<=serial or visited[candidate]==serial: continue
					visited[candidate]=serial
					var right: Array = edges[candidate]
					if left[0]==right[0] or left[6]<right[5] or right[6]<left[5] or left[8]<right[7] or right[8]<left[7]: continue
					var crossing: Variant = Geometry2D.segment_intersects_segment(left[1],left[2],right[1],right[2])
					if crossing is Vector2: levels.append(crossing.y)
