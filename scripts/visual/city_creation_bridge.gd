extends RefCounted
## Two open arch barrels, separate voussoirs, piers and bridgehead obelisks.
## Prepared as plain vertices in the edit worker, installed in four batches.
const Plan=preload("res://scripts/world/city_creation_bridge_plan.gd")
const Frame=preload("res://scripts/world/city_creation_house_frame.gd")
const Truss=preload("res://scripts/visual/city_creation_truss_bridge.gd")
const Modern=preload("res://scripts/visual/city_creation_modern_bridge.gd")
const Pastoral=preload("res://scripts/visual/city_creation_pastoral_bridge.gd")
const BridgeCraft=preload("res://scripts/visual/city_creation_bridge_waterfront_craft.gd")
const WATER := -0.16
const SEGMENTS := 24

static func _nearby_house_boxes(run: Dictionary, half: float, city: RefCounted) -> Array:
	if city == null or city.houses.is_empty(): return []
	var samples: Array = run.get("samples", [])
	if samples.is_empty(): return []
	var bounds := Rect2(Vector2(samples[0].xz), Vector2.ZERO)
	for s: Dictionary in samples: bounds = bounds.expand(Vector2(s.xz))
	bounds = bounds.grow(half + 2.6)
	var boxes: Array = []
	var nearby: Array = preload("res://scripts/world/city_creation_spatial_chunks.gd").query_houses(city, bounds)
	for house: Dictionary in nearby:
		for cell: Dictionary in house.cells:
			if int(cell.level) != 0: continue
			var fp: Variant = Frame.grow(Frame.footprint(house, cell), 0.06)
			if Frame.bounds(fp).intersects(bounds, true):
				boxes.append(fp)
	return boxes

static func rail_clear(geometry: Dictionary, arc_a: float, arc_b: float, across_lo: float, across_hi: float) -> bool:
	var boxes: Array = geometry.get("house_boxes", [])
	if boxes.is_empty(): return true
	var mid_arc := (arc_a + arc_b) * 0.5
	var mid_acc := (across_lo + across_hi) * 0.5
	for pt_pair: Array in [[arc_a, across_lo], [arc_a, across_hi], [mid_arc, mid_acc], [arc_b, across_lo], [arc_b, across_hi]]:
		var v := _vertex(geometry, float(pt_pair[0]), float(pt_pair[1]), 0.0)
		var p2 := Vector2(v.x, v.z)
		for box: Variant in boxes:
			if Frame.contains(box, p2): return false
	return true

static func _arch_segment(faces: Array, run: Dictionary, a: float, b: float, low: float, high: float, bottom_a: float, bottom_b: float, top_a: float, top_b: float) -> void:
	# Emit only exterior barrel faces (soffit, top deck underside, and both spandrel sides).
	# Omitting internal cross-section caps eliminates coplanar shadow/z-fighting along the arch soffit.
	var v := [_vertex(run, a, low, bottom_a), _vertex(run, b, low, bottom_b), _vertex(run, b, high, bottom_b), _vertex(run, a, high, bottom_a),
		_vertex(run, a, low, top_a), _vertex(run, b, low, top_b), _vertex(run, b, high, top_b), _vertex(run, a, high, top_a)]
	for q: Array in [[0, 1, 2, 3], [4, 7, 6, 5], [0, 4, 5, 1], [3, 2, 6, 7]]:
		faces.append_array([v[q[0]], v[q[1]], v[q[2]], v[q[0]], v[q[2]], v[q[3]]])

static func prepare(profile: Dictionary, city: RefCounted = null) -> Dictionary:
	var data := {"faces":[],"stones":[],"caps":[],"lamps":[],"lamp_points":[],"runs":[],"trusses":[],"modern":[],"pastoral":[]}
	for run: Dictionary in profile.get("bridge_runs",[]):
		var fam := str(run.get("family",""))
		if fam=="clockwork_truss":data.trusses.append(Truss.prepare(run,_nearby_house_boxes(run,float(run.width)*.5+.20,city)))
		elif fam=="modern_single_arch":data.modern.append(Modern.prepare(run,_nearby_house_boxes(run,float(run.width)*.5+.20,city)))
		elif fam=="pastoral_timber":data.pastoral.append(Pastoral.prepare(run,_nearby_house_boxes(run,float(run.width)*.5+.14,city)))
		else:data.runs.append(run)
	for prun: Dictionary in Plan.pastoral_runs(profile):
		data.pastoral.append(Pastoral.prepare(prun,_nearby_house_boxes(prun,float(prun.width)*.5+.14,city)))
	for run: Dictionary in data.runs:
		var start: float=run.start
		var finish: float=run.end
		var middle := (start+finish)*.5
		var pier := minf(.28,(finish-start)*.1)
		var y: float=run.deck_y
		var half := float(run.width)*.5+.13
		var foot := WATER-.5
		var spring := WATER-.03
		var rise := maxf(.10,y-.18-spring)
		var geometry := {"samples":run.samples,"points":{},"house_boxes":_nearby_house_boxes(run, half, city)}
		for interval: Vector2 in [Vector2(start+.12,middle-pier*.5),Vector2(middle+pier*.5,finish-.12)]:
			for index in range(SEGMENTS):
				var t0 := float(index)/SEGMENTS
				var t1 := float(index+1)/SEGMENTS
				var a := lerpf(interval.x,interval.y,t0)
				var b := lerpf(interval.x,interval.y,t1)
				var inner0 := spring+rise*sin(PI*t0)
				var inner1 := spring+rise*sin(PI*t1)
				_arch_segment(data.faces,geometry,a,b,-half,half,inner0,inner1,y-.012,y-.012)
				# Radial voussoir ring sits cleanly proud on the outer spandrel without piercing the soffit.
				for side: int in [-1,1]:
					var outside := float(side)*(half+.030)
					var inside := float(side)*(half-.002)
					var gap := .005
					var low0 := spring+rise*sin(PI*(t0+gap))-.004
					var low1 := spring+rise*sin(PI*(t1-gap))-.004
					_prism(data.stones,geometry,lerpf(interval.x,interval.y,t0+gap),lerpf(interval.x,interval.y,t1-gap),minf(inside,outside),maxf(inside,outside),low0,low1,minf(y+.025,low0+.16),minf(y+.025,low1+.16))
		for pier_range: Vector2 in [Vector2(start-.12,start+.12),Vector2(middle-pier*.5,middle+pier*.5),Vector2(finish-.12,finish+.12)]:
			_prism(data.faces,geometry,pier_range.x,pier_range.y,-half,half,foot,foot,y-.012,y-.012)
		for side: int in [-1,1]:
			_cutwater(data,geometry,middle,pier,half,side,foot,spring,rise)
		# Thick coping and low colonnade parapets leave the full walkway clear and never clip into adjacent houses.
		var sections := maxi(2,ceili((finish-start)/.35))
		for index in range(sections):
			var a := lerpf(start,finish,float(index)/sections)
			var b := lerpf(start,finish,float(index+1)/sections)
			for side: int in [-1,1]:
				var outer := float(side)*(half+.025)
				var inner := float(side)*(half-.16)
				var lo := minf(inner,outer); var hi := maxf(inner,outer)
				if not rail_clear(geometry, a, b, lo - 0.025, hi + 0.025): continue
				_prism(data.faces,geometry,a,b,lo,hi,y,y,y+.12,y+.12)
				_prism(data.caps,geometry,a,b,lo-.025,hi+.025,y+.53,y+.53,y+.61,y+.61)
		var posts := maxi(2,ceili((finish-start)/.65))
		for index in range(posts+1):
			var arc := lerpf(start,finish,float(index)/posts)
			for side: int in [-1,1]:
				var across := float(side)*(half-.06)
				if absf(arc-middle)<.19: continue
				if not rail_clear(geometry, arc-.055, arc+.055, across-.055, across+.055): continue
				_prism(data.stones,geometry,arc-.055,arc+.055,across-.055,across+.055,y+.12,y+.12,y+.53,y+.53)
		for side: int in [-1,1]:
			var across := float(side)*(half-.06)
			if not rail_clear(geometry, middle-.18, middle+.18, across-.14, across+.14): continue
			_prism(data.stones,geometry,middle-.15,middle+.15,across-.11,across+.11,y,y,y+.63,y+.63)
			_prism(data.caps,geometry,middle-.18,middle+.18,across-.14,across+.14,y+.63,y+.63,y+.71,y+.71)
		for arc: float in [start,finish]:
			for side: int in [-1,1]:
				var across := float(side)*(half-.055)
				if not rail_clear(geometry, arc-.17, arc+.17, across-.17, across+.17): continue
				_prism(data.stones,geometry,arc-.13,arc+.13,across-.13,across+.13,y,y,y+.88,y+.88)
				_prism(data.caps,geometry,arc-.17,arc+.17,across-.17,across+.17,y+.78,y+.78,y+.88,y+.88)
				# Tapered pyramidal crown above a small amber bridge lantern.
				var point := _vertex(geometry,arc,across,y+1.22)
				var ring: Array[Vector3]=[]
				for corner: Vector2 in [Vector2(-.13,-.13),Vector2(.13,-.13),Vector2(.13,.13),Vector2(-.13,.13)]: ring.append(_vertex(geometry,arc+corner.x,across+corner.y,y+1.02))
				for index in range(4): data.caps.append_array([ring[index],point,ring[(index+1)%4]])
				_prism(data.lamps,geometry,arc-.075,arc+.075,across-.075,across+.075,y+.88,y+.88,y+1.02,y+1.02)
				data.lamp_points.append(_vertex(geometry,arc,across,y+.95))
		BridgeCraft.append_bridge_craft(data,geometry,run,half,spring,rise)
	if not data.faces.is_empty():
		var road_native := preload("res://scripts/visual/city_creation_road_native_adapter.gd")
		if road_native.available():
			var pre_arrays := {}
			var all_col := PackedVector3Array()
			for part: String in ["faces", "stones", "caps", "lamps"]:
				var pfaces: Array = data[part]
				if not pfaces.is_empty():
					var ppack := PackedVector3Array(pfaces)
					all_col.append_array(ppack)
					var built: Dictionary = road_native.prepare_triangle_mesh(pfaces, false)
					if not built.is_empty():
						pre_arrays[part] = built.arrays
			data["pre_arrays"] = pre_arrays
			data["all_collision"] = all_col
	return data

static func _cutwater(data: Dictionary,run: Dictionary,arc: float,pier: float,half: float,side: int,foot: float,spring: float,rise: float) -> void:
	var shoulder := spring+rise*.40
	var flank := pier*.72*side
	var bank := half*side
	var nose := (half+.42)*side
	var left := _vertex(run,arc-flank,bank,shoulder)
	var right := _vertex(run,arc+flank,bank,shoulder)
	var tip := _vertex(run,arc,nose,shoulder-.08)
	var base_left := _vertex(run,arc-flank,bank,foot)
	var base_right := _vertex(run,arc+flank,bank,foot)
	var base_tip := _vertex(run,arc,nose,foot)
	data.faces.append_array([left,base_tip,tip,left,base_left,base_tip,tip,base_right,right,tip,base_tip,base_right])
	data.caps.append_array([left,tip,right])

# Arc-space material data follows the same wet intervals as the walking
# profile, including simple pastoral bridges without an architectural run.
static func paving_spans(profile: Dictionary, architecture_only: bool = false) -> Array[Vector2]:
	var spans: Array[Vector2] = []
	if architecture_only:
		for run: Dictionary in profile.get("bridge_runs",[]):
			if str(run.get("family",""))=="pastoral_timber": continue
			spans.append(Vector2(run.start,run.end))
		return spans
	var start := -1.0
	var last := 0.0
	for sample: Dictionary in profile.get("samples", []):
		if bool(sample.bridge):
			if start < 0.0: start = float(sample.distance)
			last = float(sample.distance)
		elif start >= 0.0:
			spans.append(Vector2(start,last)); start = -1.0
	if start >= 0.0: spans.append(Vector2(start,last))
	return spans

static func paving_weight(arc: float, spans: Array[Vector2]) -> float:
	var weight := 0.0
	for span: Vector2 in spans:
		var gap := maxf(0.0,maxf(span.x-arc,arc-span.y))
		weight = maxf(weight,1.0-smoothstep(0.0,1.25,gap))
	return weight

static func _vertex(run: Dictionary,arc: float,across: float,y: float) -> Vector3:
	# One centerline evaluation per arc coordinate, shared by both faces,
	# levels and sides of the same span.
	var points: Dictionary = run.points
	if not points.has(arc): points[arc] = Plan._point(run.samples,arc)
	var point: Dictionary = points[arc]
	var at: Vector2=point.at+Vector2(-point.tangent.y,point.tangent.x)*across
	return Vector3(at.x,y,at.y)

static func _prism(faces: Array,run: Dictionary,a: float,b: float,low: float,high: float,bottom_a: float,bottom_b: float,top_a: float,top_b: float) -> void:
	var v := [_vertex(run,a,low,bottom_a),_vertex(run,b,low,bottom_b),_vertex(run,b,high,bottom_b),_vertex(run,a,high,bottom_a),_vertex(run,a,low,top_a),_vertex(run,b,low,top_b),_vertex(run,b,high,top_b),_vertex(run,a,high,top_a)]
	for q: Array in [[0,1,2,3],[4,7,6,5],[0,4,5,1],[3,2,6,7],[0,3,7,4],[1,5,6,2]]: faces.append_array([v[q[0]],v[q[1]],v[q[2]],v[q[0]],v[q[2]],v[q[3]]])

static func install(renderer,parent: Node3D,data: Dictionary,road: Dictionary) -> void:
	for pastoral:Dictionary in data.get("pastoral",[]):Pastoral.install(renderer,parent,pastoral,road)
	for modern:Dictionary in data.get("modern",[]):Modern.install(renderer,parent,modern,road)
	for truss: Dictionary in data.get("trusses",[]):Truss.install(renderer,parent,truss,road)
	if data.faces.is_empty(): return
	var root := Node3D.new()
	root.name="ClassicalDoubleArchBridge"
	parent.add_child(root)
	root.set_meta("runs",data.runs)
	var pre_arrays: Dictionary = data.get("pre_arrays", {})
	var all_faces_packed: PackedVector3Array = data.get("all_collision", PackedVector3Array())
	var colors := {"faces":Color("ada991"),"stones":Color("d7cdb1"),"caps":Color("e3d6b8"),"lamps":Color("ffd791")}
	var build_col := all_faces_packed.is_empty()
	for part: String in ["faces","stones","caps","lamps"]:
		var mesh: MeshInstance3D
		if pre_arrays.has(part) and not Array(pre_arrays[part]).is_empty():
			var am := ArrayMesh.new()
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, pre_arrays[part])
			mesh = MeshInstance3D.new()
			mesh.mesh = am
			mesh.material_override = renderer._material(colors[part])
			root.add_child(mesh)
		else:
			var faces: Array[Vector3]=[]
			faces.assign(data[part])
			if build_col: all_faces_packed.append_array(PackedVector3Array(faces))
			mesh = renderer._triangles(root,faces,colors[part])
		mesh.name=part
		if part=="lamps": mesh.material_override=renderer.promenade.lamp_material()
		else: preload("res://scripts/visual/city_creation_wet_stone.gd").bridge(renderer,mesh)
	BridgeCraft.install_bridge_hardware(renderer,root,data)
	var lamp_points: Array[Vector3]=[]
	for pt: Vector3 in data.get("lamp_points",[]): lamp_points.append(pt)
	if not lamp_points.is_empty(): renderer.promenade._glows(root,lamp_points,false)
	var body := StaticBody3D.new()
	body.name="BridgeGroundPick"
	body.collision_layer=2
	body.set_meta("ground",true)
	body.set_meta("road_id",str(road.id))
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision=true
	shape.set_faces(all_faces_packed)
	var collision := CollisionShape3D.new()
	collision.shape=shape
	body.add_child(collision)
	root.add_child(body)
