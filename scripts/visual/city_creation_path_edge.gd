extends RefCounted
## A narrow ring inside the real street footprint. Exact neighbour cuts remove
## internal junction edges; the original single road surface stays authoritative.
const SafeInstances = preload("res://scripts/visual/city_creation_safe_instances.gd")
const Bridges = preload("res://scripts/visual/city_creation_bridge.gd")
const WIDTH := 0.16
const WORKERS := 3
const WELD := .0002 # Subpixel seams between independently clipped outlines.
const EDGE_SEARCH := WIDTH*2.5+.001
const EdgeShader = preload("res://scripts/visual/shaders/creation_road_edge.gdshader")
const ShorePalette = preload("res://scripts/visual/city_creation_shore_palette.gd")
const BridgeEdgeCells = preload("res://scripts/visual/city_creation_path_edge_cells.gd")
var material: ShaderMaterial
var planar_cache: Dictionary = {}
var _in_flight: Dictionary = {}
var _queued: Array[Array] = []

class EdgeJob extends RefCounted:
	var plan: Dictionary
	var output: Dictionary
	var bake_ms: float
	func run(compile: Callable, bake: Callable, key: Array, samples: Array[Vector2], width: float, spans: Array[Vector2], heights: RefCounted) -> void:
		if plan.is_empty(): plan = compile.call(key)
		var started := Time.get_ticks_usec()
		output = bake.call(plan,samples,width,spans,heights.height_at)
		bake_ms = (Time.get_ticks_usec()-started)/1000.

func _plan_key(renderer: Node3D, road: Dictionary, extra_cuts: Array) -> Array:
	var outlines: Array = renderer.road_outlines[road.id]
	var neighbors:Array=[outlines]
	for other: Dictionary in renderer.state.roads:
		if other.id != road.id and renderer._roads_touch(road,other):
			neighbors.append(renderer.road_outlines[other.id])
	var active: Array[Rect2] = BridgeEdgeCells.active_regions(renderer.state.road_profile(road), float(road.width)) if bool(road.get("bridge", false)) else ([] as Array[Rect2])
	return [neighbors,extra_cuts,bool(road.get("bridge",false)),active]

func precompute_plan(renderer: Node3D, road: Dictionary, extra_cuts: Array, height_reader: RefCounted=null) -> void:
	if height_reader==null or _in_flight.has(road.id): return
	var key := _plan_key(renderer,road,extra_cuts)
	var cached: Dictionary = planar_cache.get(road.id,{})
	var job := EdgeJob.new()
	var reused: bool = cached.get("key")==key
	if reused: job.plan=cached
	var samples: Array[Vector2] = renderer._road_geometry(road).samples
	var spans := _spans(renderer,road)
	_queued.append([road.id,job.run.bind(_planar_edge,_bake,key,samples,float(road.width),spans,height_reader),job,reused])
	_schedule_edge_jobs()

func _schedule_edge_jobs() -> void:
	while _in_flight.size() < WORKERS and not _queued.is_empty():
		var row: Array = _queued.pop_front()
		var task := WorkerThreadPool.add_task(row[1],false,"Road soft edge")
		_in_flight[row[0]] = [task,row[2],row[3]]

func _spans(renderer: Node3D,road: Dictionary) -> Array[Vector2]:
	return preload("res://scripts/visual/city_creation_bridge.gd").paving_spans(renderer.state.road_profile(road))

func _record_plan(renderer: Node3D, id: String, plan: Dictionary, reused: bool) -> void:
	if reused:
		if renderer.has_method("_add_stat"): renderer._add_stat("road_edge_plan_hits", 1.0)
		else: renderer.rebuild_stats["road_edge_plan_hits"] = int(renderer.rebuild_stats.get("road_edge_plan_hits",0))+1
	else:
		planar_cache[id]=plan
		for name: String in plan.times:
			if renderer.has_method("_add_stat"): renderer._add_stat(name, float(plan.times[name]))
			else: renderer.rebuild_stats[name]=float(renderer.rebuild_stats.get(name,0.))+float(plan.times[name])

var _edge_mutex := Mutex.new()

func prepare(renderer: Node3D, road: Dictionary, extra_cuts: Array = []) -> Dictionary:
	var id: String = road.id
	_edge_mutex.lock()
	var has_flight := _in_flight.has(id)
	var pending: Array = _in_flight[id] if has_flight else []
	if has_flight: _in_flight.erase(id)
	_edge_mutex.unlock()
	if has_flight:
		WorkerThreadPool.wait_for_task_completion(pending[0])
		_edge_mutex.lock()
		_schedule_edge_jobs()
		var job: EdgeJob = pending[1]
		_record_plan(renderer,id,job.plan,pending[2])
		_edge_mutex.unlock()
		if renderer.has_method("_add_stat"): renderer._add_stat("road_edge_bake_ms", job.bake_ms)
		else: renderer.rebuild_stats["road_edge_bake_ms"]=float(renderer.rebuild_stats.get("road_edge_bake_ms",0.))+job.bake_ms
		return job.output
	var key := _plan_key(renderer,road,extra_cuts)
	_edge_mutex.lock()
	var planar: Dictionary = planar_cache.get(id,{})
	_edge_mutex.unlock()
	var reused: bool = planar.get("key")==key
	if not reused: planar=_planar_edge(key)
	_edge_mutex.lock()
	_record_plan(renderer,id,planar,reused)
	_edge_mutex.unlock()
	var started := Time.get_ticks_usec()
	var result := _bake(planar,renderer._road_geometry(road).samples,float(road.width),_spans(renderer,road),renderer._street_height)
	var bake_ms := float(Time.get_ticks_usec()-started)/1000.0
	if renderer.has_method("_add_stat"): renderer._add_stat("road_edge_bake_ms", bake_ms)
	else: renderer.rebuild_stats["road_edge_bake_ms"] = float(renderer.rebuild_stats.get("road_edge_bake_ms",0.0)) + bake_ms
	return result

func _bake(planar: Dictionary, samples: Array[Vector2], width: float, spans: Array[Vector2], height_at: Callable) -> Dictionary:
	var native_adapter := preload("res://scripts/visual/city_creation_road_native_adapter.gd")
	if native_adapter.available():
		return native_adapter.bake_soft_edge(planar, samples, width, spans, height_at, EDGE_SEARCH)
	var vertices: Array[Vector3] = planar.vertices
	var edge_segments: Array = planar.segments
	if vertices.is_empty(): return {"arrays":[],"stats":{"triangles":0,"vertices":0}}
	var packed_edges: Array = []
	for seg: Array in edge_segments:
		var sa: Vector2 = seg[0]; var sb: Vector2 = seg[1]
		var ab := sb - sa
		packed_edges.append([sa, sb, ab, ab.length_squared(), Color(sa.x, sa.y, sb.x, sb.y)])
	var center_segments: Array = []
	var arc:=0.
	for index in range(samples.size()-1):
		var ca: Vector2 = samples[index]; var cb: Vector2 = samples[index+1]
		var cab := cb - ca
		var clen2 := cab.length_squared()
		center_segments.append([ca, cb, arc, cab, clen2])
		arc += sqrt(clen2)
	var edge_bins := _bins(packed_edges,EDGE_SEARCH)
	var center_bins := _bins(center_segments,width*0.5+WIDTH*2.5+0.01)
	var values := {}
	var sampled_heights := {}
	var has_spans := not spans.is_empty()
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_custom_format(0,SurfaceTool.CUSTOM_RGBA_FLOAT)
	surface.set_custom_format(1,SurfaceTool.CUSTOM_RGBA_FLOAT)
	surface.set_normal(Vector3.UP)
	surface.set_custom_format(2,SurfaceTool.CUSTOM_RGBA_FLOAT)
	for triangle in range(0,vertices.size(),3):
		var r0: Array; var r1: Array; var r2: Array
		for vertex:int in range(3):
			var point:Vector3=vertices[triangle+vertex]
			var px := point.x; var pz := point.z
			var at:=Vector2(px,pz)
			var rec: Variant = values.get(at)
			if rec == null:
				var bin:=Vector2i(floori(px),floori(pz))
				var edge := _segment_color_fast(px,pz,edge_bins.get(bin,packed_edges),Color.BLACK)
				var nearest:=samples[0];var near_distance:=INF;var along:=0.
				for segment:Array in center_bins.get(bin,center_segments):
					var sa: Vector2 = segment[0]
					var ab: Vector2 = segment[3]
					var len2: float = segment[4]
					var cx: float; var cz: float
					if len2 <= 0.0:
						cx = sa.x; cz = sa.y
					else:
						var t := clampf(((px - sa.x) * ab.x + (pz - sa.y) * ab.y) / len2, 0.0, 1.0)
						cx = sa.x + ab.x * t; cz = sa.y + ab.y * t
					var dx := px - cx; var dz := pz - cz
					var gap := dx * dx + dz * dz
					if gap<near_distance:
						near_distance=gap;nearest=Vector2(cx,cz)
						if has_spans:along=float(segment[2])+sa.distance_to(nearest)
				var h: Variant = sampled_heights.get(nearest)
				if h == null:
					h = float(height_at.call(nearest))+0.001
					sampled_heights[nearest] = h
				point.y = float(h)
				var w := Bridges.paving_weight(along,spans) if has_spans else 0.0
				rec = [point,edge,Color(w,0,0,1)]
				values[at] = rec
			if vertex == 0: r0 = rec
			elif vertex == 1: r1 = rec
			else: r2 = rec
		# Attributes stay constant across the original emitted vertex order.
		var first:Color=r0[1]
		surface.set_uv(Vector2(first.r,first.g));surface.set_uv2(Vector2(first.b,first.a))
		surface.set_custom(0,r1[1]);surface.set_custom(1,r2[1])
		var p0: Vector3 = r0[0]; var p1: Vector3 = r1[0]; var p2: Vector3 = r2[0]
		var mx := (p0.x + p1.x + p2.x) * (1.0 / 3.0)
		var mz := (p0.z + p1.z + p2.z) * (1.0 / 3.0)
		surface.set_custom(2,_segment_color_fast(mx,mz,edge_bins.get(Vector2i(floori(mx),floori(mz)),packed_edges),first))
		surface.set_color(r0[2]);surface.add_vertex(p0)
		surface.set_color(r2[2]);surface.add_vertex(p2)
		surface.set_color(r1[2]);surface.add_vertex(p1)
	surface.index()
	var arrays := surface.commit_to_arrays()
	return {"arrays":arrays,"stats":{"triangles":vertices.size()/3,"vertices":values.size()}}

func _segment_color_fast(px: float, pz: float, segments: Array, fallback: Color) -> Color:
	var gap := INF
	var result := fallback
	for segment: Array in segments:
		var sa: Vector2 = segment[0]
		var ab: Vector2 = segment[2]
		var len2: float = segment[3]
		var dx := px - sa.x
		var dy := pz - sa.y
		if len2 > 0.0:
			var t := (dx * ab.x + dy * ab.y) / len2
			if t > 0.0:
				if t >= 1.0:
					dx -= ab.x; dy -= ab.y
				else:
					dx -= ab.x * t; dy -= ab.y * t
		var d2 := dx * dx + dy * dy
		if d2 < gap:
			gap = d2
			result = segment[4]
	return result

func _segment_color(at: Vector2, segments: Array, fallback: Color) -> Color:
	var gap := INF
	var closest: Array = []
	for segment: Array in segments:
		var distance := at.distance_squared_to(Geometry2D.get_closest_point_to_segment(at,segment[0],segment[1]))
		if distance<gap: gap=distance;closest=segment
	return fallback if closest.is_empty() else Color(closest[0].x,closest[0].y,closest[1].x,closest[1].y)

func _planar_edge(key: Array) -> Dictionary:
	var started := Time.get_ticks_usec()
	var neighbors: Array = key[0]
	var native_adapter := preload("res://scripts/visual/city_creation_road_native_adapter.gd")
	var segments: Array
	var packed_segments: PackedVector2Array = PackedVector2Array()
	var contours: Array
	if native_adapter.available():
		var nb := native_adapter.exposed_boundary(neighbors, WELD)
		segments = nb.segments
		packed_segments = nb.packed_segments
		contours = nb.contours
	else:
		segments = _exposed_segments(neighbors)
		contours = _boundary_contours(segments)
	var rings: Array = []
	# Offset the connected exposed boundary rather than each stroke's cap.
	for contour: PackedVector2Array in contours:
		var hole := Geometry2D.is_polygon_clockwise(contour)
		var positive := contour.duplicate()
		if hole: positive.reverse()
		var inset := Geometry2D.offset_polygon(positive,WIDTH if hole else -WIDTH,Geometry2D.JOIN_ROUND)
		rings.append([contour]+inset)
	var clip_start := Time.get_ticks_usec()
	var exclusions: Array = key[1]+neighbors.slice(1)
	var vertices := preload("res://scripts/visual/city_creation_scanline_union.gd").union(rings,0,exclusions,neighbors[0])
	if key[2]: vertices = BridgeEdgeCells.tessellate(vertices, key[3] if key.size() > 3 else ([] as Array[Rect2]), key.size() > 3)
	var result := {"key":key,"segments":segments,"vertices":vertices,"times":{
		"road_edge_boundary_ms":float(clip_start-started)/1000.,"road_edge_clip_ms":float(Time.get_ticks_usec()-clip_start)/1000.}}
	if not packed_segments.is_empty(): result["packed_segments"] = packed_segments
	return result

func _record_time(renderer: Node3D, name: String, started: int) -> void:
	renderer.rebuild_stats[name]=float(renderer.rebuild_stats.get(name,0.))+(Time.get_ticks_usec()-started)/1000.

func install(renderer: Node3D, data: Dictionary, parent: Node3D) -> Dictionary:
	if data.arrays.is_empty(): return data.stats
	var mesh := ArrayMesh.new()
	var flags:int=(Mesh.ARRAY_CUSTOM_RGBA_FLOAT<<Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)|(Mesh.ARRAY_CUSTOM_RGBA_FLOAT<<Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)|(Mesh.ARRAY_CUSTOM_RGBA_FLOAT<<Mesh.ARRAY_FORMAT_CUSTOM2_SHIFT)
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data.arrays,[],{},flags)
	var node := MeshInstance3D.new()
	node.name = "SoftRoadEdge"
	node.mesh = mesh
	if material==null:
		material=ShaderMaterial.new()
		material.shader=EdgeShader
		ShorePalette.configure(material)
	material.set_shader_parameter("water_field",renderer.water_field.texture)
	node.material_override=material
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.set_meta("edge_width",WIDTH)
	parent.add_child(node)
	return data.stats

func build(renderer: Node3D, road: Dictionary, parent: Node3D) -> Dictionary:
	return install(renderer,prepare(renderer,road),parent)

func _inside(point:Vector2,contours:Array)->bool:
	var covered:=false
	for contour:PackedVector2Array in contours:
		# Boundary probes need strict parity. Geometry2D's approximate boundary
		# hit tolerance grows at world coordinates and marks both sides inside.
		for index:int in range(contour.size()):
			var a:Vector2=contour[index];var b:Vector2=contour[(index+1)%contour.size()]
			if (a.y>point.y)==(b.y>point.y):continue
			var cross_x:float=float(a.x)+(float(point.y)-float(a.y))*(float(b.x)-float(a.x))/(float(b.y)-float(a.y))
			if float(point.x)<cross_x:covered=not covered
	return covered

func _exposed_segments(groups:Array)->Array:
	# Measure feathering against the complete local road union, never an
	# internal stroke cap. Split contour edges exactly at neighboring borders.
	var result:Array=[]
	var seen:Dictionary={}
	var queries:=preload("res://scripts/visual/city_creation_path_boundary_queries.gd").new(groups)
	for own in range(groups.size()):
		for contour_index in range(groups[own].size()):
			var contour: PackedVector2Array = groups[own][contour_index]
			for i in range(contour.size()):
				var a:=contour[i];var b:=contour[(i+1)%contour.size()]
				var delta:=b-a;var length2:=delta.length_squared()
				if length2<.00000001:continue
				var bounds:=Rect2(a,Vector2.ZERO).expand(b).grow(WELD)
				var breaks:Array[float]=[0.,1.]
				for edge:Dictionary in queries.crossings(bounds,own,contour_index):
					var c:Vector2=edge.a;var d:Vector2=edge.b
					var cross:Variant=Geometry2D.segment_intersects_segment(a,b,c,d)
					if cross is Vector2:breaks.append(clampf((Vector2(cross)-a).dot(delta)/length2,0.,1.))
					elif is_zero_approx(delta.cross(d-c)):
						# Collinear overlaps have no unique intersection point.
						for point:Vector2 in [c,d]:
							if point.distance_squared_to(Geometry2D.get_closest_point_to_segment(point,a,b))<WELD*WELD:breaks.append(clampf((point-a).dot(delta)/length2,0.,1.))
				breaks.sort()
				for part in range(1,breaks.size()):
					if (breaks[part]-breaks[part-1])*sqrt(length2)<.000001:continue
					var middle:=a+delta*(breaks[part]+breaks[part-1])*.5
					var normal:=Vector2(-delta.y,delta.x).normalized()*.00005
					var left:=false;var right:=false
					for group:int in range(groups.size()):
						left=left or queries.inside(middle+normal,group)
						right=right or queries.inside(middle-normal,group)
					if left==right:continue
					var start:Vector2=a+delta*breaks[part-1];var finish:Vector2=a+delta*breaks[part]
					if not left:
						var swap:=start;start=finish;finish=swap
					var key:Array=[_key(start),_key(finish)]
					if not seen.has(key):result.append([start,finish]);seen[key]=true
	return result

func _boundary_contours(segments:Array)->Array:
	var starts:Dictionary={};var used:Dictionary={};var result:Array=[]
	var points:Dictionary={}
	var exact:Dictionary={}
	# Intersection calculations arrive from opposite segment directions and
	# differ by float32 rounding. Weld only endpoints within 0.2mm.
	for segment:Array in segments:
		for end:int in range(2):
			var at:Vector2=segment[end]
			if exact.has(at): continue
			var bin:=Vector2i(floori(at.x/WELD),floori(at.y/WELD))
			var found:=false
			for x:int in range(-1,2):
				for y:int in range(-1,2):
					for candidate:Vector2 in points.get(bin+Vector2i(x,y),[]):
						if at.distance_squared_to(candidate)<WELD*WELD:segment[end]=candidate;found=true;break
					if found:break
				if found:break
			if not found:
				exact[at]=true
				if not points.has(bin):points[bin]=[]
				points[bin].append(at)
	for i:int in range(segments.size()):
		var key:Vector2i=_key(segments[i][0])
		if not starts.has(key):starts[key]=[]
		starts[key].append(i)
	for first:int in range(segments.size()):
		if used.has(first):continue
		var contour:=PackedVector2Array();var current:int=first
		var initial:Vector2i=_key(segments[first][0]);var closed:=false
		while not used.has(current):
			used[current]=true;contour.append(segments[current][0])
			var finish:Vector2i=_key(segments[current][1])
			if finish==initial:closed=true;break
			var next:=-1
			for candidate:int in starts.get(finish,[]):
				if not used.has(candidate):next=candidate;break
			if next<0:break
			current=next
		if closed:
			var clean:=SafeInstances.clean_contour(contour)
			if clean.size()>=3:result.append(clean)
	return result

func _key(at:Vector2)->Vector2i:return Vector2i(roundi(at.x*10000.),roundi(at.y*10000.))

func _bins(segments: Array, margin: float) -> Dictionary:
	var bins := {}
	for segment: Array in segments:
		var bounds := Rect2(segment[0],Vector2.ZERO).expand(segment[1]).grow(margin)
		for z in range(floori(bounds.position.y),floori(bounds.end.y)+1):
			for x in range(floori(bounds.position.x),floori(bounds.end.x)+1):
				var key := Vector2i(x,z)
				if not bins.has(key): bins[key]=[]
				bins[key].append(segment)
	return bins
