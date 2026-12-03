extends RefCounted
## The visible paving boundaries use the same earlier-road priority as mesh cuts.
## Build a local segment lookup on the worker, then upload it at publication.
const Paving = preload("res://scripts/world/city_creation_road_paving.gd")
const Boundary = preload("res://scripts/visual/city_creation_path_boundary_queries.gd")
const WIDTH := 0.42
const CELL := 2.0
const WELD := 0.0002

var grid := Vector4i.ZERO
var image_size := Vector2i.ZERO
var pixels := PackedFloat32Array()
var texture: ImageTexture

func prepare(roads: Array, outlines: Dictionary) -> void:
	var ordered := roads.duplicate()
	ordered.sort_custom(func(a: Dictionary,b: Dictionary) -> bool:
		return int(str(a.id).substr(1)) < int(str(b.id).substr(1)))
	var groups: Array = []
	var kinds: Array[float] = []
	var distinct := {}
	var bounds: Array[Rect2] = []
	for road: Dictionary in ordered:
		var contours: Array = outlines.get(road.id,[])
		if contours.is_empty():
			continue
		var area := Rect2(contours[0][0],Vector2.ZERO)
		for contour: PackedVector2Array in contours:
			for point in contour:
				area = area.expand(point)
		var kind := -1.0 if str(road.get("style","path")) in ["promenade","avenue","tram"] else Paving.code(road)
		groups.append(contours)
		bounds.append(area)
		kinds.append(kind)
		if kind >= 0.0:
			distinct[kind] = true
	if distinct.size() < 2:
		return
	var keep := {}
	for i in range(groups.size()):
		if kinds[i] < 0.0: continue
		for j in range(groups.size()):
			if i == j or kinds[j] < 0.0 or kinds[j] == kinds[i]: continue
			if bounds[i].intersects(bounds[j].grow(WELD), true):
				keep[i] = true
				keep[j] = true
	if keep.is_empty():
		return
	var sub_groups: Array = []
	var sub_bounds: Array[Rect2] = []
	var sub_kinds: Array[float] = []
	for i in range(groups.size()):
		if keep.has(i):
			sub_groups.append(groups[i])
			sub_bounds.append(bounds[i])
			sub_kinds.append(kinds[i])
	var query := Boundary.new(sub_groups)
	var segments := _seams(query,sub_bounds,sub_kinds)
	if not segments.is_empty():
		_pack(segments)

func _seams(query: RefCounted,bounds: Array[Rect2],kinds: Array[float]) -> Array[Vector4]:
	var seams: Array[Vector4] = []
	var seen := {}
	for edge: Dictionary in query.edges:
		var group: int = edge.group
		if kinds[group] < 0.0:
			continue
		var area: Rect2 = edge.bounds.grow(WELD)
		var nearby: Array[int] = []
		var mixed := false
		for neighbor in range(bounds.size()):
			if bounds[neighbor].intersects(area,true):
				nearby.append(neighbor)
				mixed = mixed or (kinds[neighbor] >= 0.0 and kinds[neighbor] != kinds[group])
		if not mixed:
			continue
		var a: Vector2 = edge.a
		var b: Vector2 = edge.b
		var delta := b-a
		var length := delta.length()
		if length < WELD:
			continue
		var breaks: Array[float] = [0.0,1.0]
		for crossing: Dictionary in query.crossings(area,group,edge.contour):
			_append_breaks(breaks,a,b,delta,crossing.a,crossing.b)
		breaks.sort()
		var normal := Vector2(-delta.y,delta.x)*(.00005/length)
		for part in range(1,breaks.size()):
			var start := a+delta*breaks[part-1]
			var finish := a+delta*breaks[part]
			if (breaks[part]-breaks[part-1])*length < .000001:
				continue
			var midpoint := (start+finish)*0.5
			var left := _owner(query,nearby,midpoint+normal)
			var right := _owner(query,nearby,midpoint-normal)
			if mini(left,right) != group or left < 0 or right < 0 or kinds[left] < 0 or kinds[right] < 0 or kinds[left] == kinds[right]:
				continue
			var first := Vector2i((start/WELD).round())
			var last := Vector2i((finish/WELD).round())
			var key := Vector4i(first.x,first.y,last.x,last.y) if first < last else Vector4i(last.x,last.y,first.x,first.y)
			if not seen.has(key):
				seen[key] = true
				seams.append(Vector4(start.x,start.y,finish.x,finish.y))
	return seams

func _append_breaks(breaks: Array[float],a: Vector2,b: Vector2,delta: Vector2,c: Vector2,d: Vector2) -> void:
	var crossing: Variant = Geometry2D.segment_intersects_segment(a,b,c,d)
	var length_squared := delta.length_squared()
	if crossing is Vector2:
		breaks.append(clampf((Vector2(crossing)-a).dot(delta)/length_squared,0.0,1.0))
	elif is_zero_approx(delta.cross(d-c)):
		for point: Vector2 in [c,d]:
			if point.distance_squared_to(Geometry2D.get_closest_point_to_segment(point,a,b)) < WELD*WELD:
				breaks.append(clampf((point-a).dot(delta)/length_squared,0.0,1.0))

func _owner(query: RefCounted,nearby: Array[int],at: Vector2) -> int:
	for group in nearby:
		if query.inside(at,group):
			return group
	return -1

func _pack(segments: Array[Vector4]) -> void:
	var cells := {}
	for segment in segments:
		var a := Vector2(segment.x,segment.y)
		var b := Vector2(segment.z,segment.w)
		var area := Rect2(a,Vector2.ZERO).expand(b).grow(WIDTH)
		var low := Vector2i((area.position/CELL).floor())
		var high := Vector2i((area.end/CELL).floor())
		for y in range(low.y,high.y+1):
			for x in range(low.x,high.x+1):
				var cell := Vector2i(x,y)
				if not cells.has(cell):
					cells[cell] = []
				cells[cell].append(segment)
	var low: Vector2i = cells.keys()[0]
	var high := low
	for cell: Vector2i in cells:
		low = low.min(cell)
		high = high.max(cell)
	var size := high-low+Vector2i.ONE
	grid = Vector4i(low.x,low.y,size.x,size.y)
	var offset := size.x*size.y
	pixels.resize(offset*4)
	for cell: Vector2i in cells:
		var header := ((cell.y-low.y)*size.x+cell.x-low.x)*4
		pixels[header] = float(offset)
		pixels[header+1] = float(cells[cell].size())
		for segment: Vector4 in cells[cell]:
			pixels.append_array([segment.x,segment.y,segment.z,segment.w])
			offset += 1
	image_size = Vector2i(mini(512,offset),0)
	image_size.y = ceili(float(offset)/float(image_size.x))
	pixels.resize(image_size.x*image_size.y*4)

func bind(material: ShaderMaterial) -> void:
	if not pixels.is_empty() and texture == null:
		var image := Image.create_from_data(image_size.x,image_size.y,false,Image.FORMAT_RGBAF,pixels.to_byte_array())
		texture = ImageTexture.create_from_image(image)
	material.set_shader_parameter("junction_paving_segments",texture)
	material.set_shader_parameter("junction_paving_grid",grid)
	material.set_shader_parameter("junction_paving_scale",Vector2(CELL,WIDTH))
