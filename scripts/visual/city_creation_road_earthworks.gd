extends RefCounted
const Clearance = preload("res://scripts/visual/city_creation_earthworks_clearance.gd")
## CPU-only cut/fill geometry derived from the same road profile as walkers.
## No State mutation or GPU resources: usable in the budget rebuild worker.
const SafeInstances = preload("res://scripts/visual/city_creation_safe_instances.gd")
const Highland = preload("res://scripts/visual/city_creation_highland.gd")
const BankInterval = preload("res://scripts/visual/city_creation_bridge_bank_interval.gd")
const HeightContext = preload("res://scripts/visual/city_creation_road_height_context.gd")
const THRESHOLD := 0.35
const THICKNESS := 0.22

static func prepare(renderer, road: Dictionary, profile: Dictionary) -> Dictionary:
	var faces: Array[Vector3] = []
	var sections: Array = []
	var samples: Array = SafeInstances.clean_samples(profile.get("samples", []))
	var points: Array[Vector2] = []
	for sample: Dictionary in samples: points.append(sample.xz)
	if points.size()<2: return {"faces":faces,"sections":sections}
	var offsets: Array[Vector2] = renderer._road_offsets(points,float(road.width))
	var city: RefCounted = renderer.state
	var terrain: RefCounted = city._ground_terrain
	var ctx_key := [city.get_instance_id(), city.revision]
	var height_ctx: RefCounted
	if renderer.get_meta("_road_height_ctx_key", []) == ctx_key:
		height_ctx = renderer.get_meta("_road_height_ctx")
	else:
		height_ctx = HeightContext.new(city)
		renderer.set_meta("_road_height_ctx_key", ctx_key)
		renderer.set_meta("_road_height_ctx", height_ctx)
	var clearance: RefCounted
	var street_heights := {}
	var terrain_heights := {}
	var has_bridges: bool = not profile.get("bridge_runs", []).is_empty()
	for index in range(points.size()-1):
		var interval: Dictionary
		if has_bridges:
			interval = BankInterval.clip(profile,samples[index],samples[index+1])
			if interval.is_empty(): continue
		else:
			if bool(samples[index].get("bridge", false)) or bool(samples[index+1].get("bridge", false)): continue
			interval = {"low": 0.0, "high": 1.0, "bank": false, "low_normal": Vector2.ZERO, "high_normal": Vector2.ZERO}
		if bool(samples[index].get("stepping",false)) or bool(samples[index+1].get("stepping",false)): continue
		var p0:Vector2=points[index] if interval.low==0. else points[index].lerp(points[index+1],interval.low)
		var p1:Vector2=points[index+1] if interval.high==1. else points[index].lerp(points[index+1],interval.high)
		var offset0:Vector2=offsets[index] if interval.low==0. else offsets[index].lerp(offsets[index+1],interval.low)
		var offset1:Vector2=offsets[index+1] if interval.high==1. else offsets[index].lerp(offsets[index+1],interval.high)
		if interval.low_normal!=Vector2.ZERO:offset0=interval.low_normal*float(road.width)*.5
		if interval.high_normal!=Vector2.ZERO:offset1=interval.high_normal*float(road.width)*.5
		if not street_heights.has(p0): street_heights[p0]=height_ctx.height_at(p0)
		if not street_heights.has(p1): street_heights[p1]=height_ctx.height_at(p1)
		var y0: float=street_heights[p0]
		var y1: float=street_heights[p1]
		for side: int in [-1,1]:
			var outward0 := offset0.normalized()*float(side)
			var outward1 := offset1.normalized()*float(side)
			var edge0 := p0+offset0*float(side)
			var edge1 := p1+offset1*float(side)
			var shoulder0 := edge0+outward0*1.15
			var shoulder1 := edge1+outward1*1.15
			if not terrain_heights.has(shoulder0): terrain_heights[shoulder0]=terrain.raw_height_at(shoulder0)
			if not terrain_heights.has(shoulder1): terrain_heights[shoulder1]=terrain.raw_height_at(shoulder1)
			var terrain0: float=terrain_heights[shoulder0]
			var terrain1: float=terrain_heights[shoulder1]
			var delta := (terrain0+terrain1-y0-y1)*0.5
			if absf(delta)<=THRESHOLD: continue
			var cut := delta>0.0
			# Cut walls stand at the far edge of the excavated shoulder. Fill
			# walls carry the deck itself and descend into the natural slope.
			var a := edge0+outward0*(0.72 if cut else 0.10)
			var b := edge1+outward1*(0.72 if cut else 0.10)
			if clearance == null: clearance=Clearance.for_renderer(renderer)
			if not _clear(renderer,a,b,str(road.id),clearance,interval.bank): continue
			var outer0 := a+outward0*THICKNESS
			var outer1 := b+outward1*THICKNESS
			var low0: float=minf(terrain.height_at(a),terrain.raw_height_at(a))-0.12
			var low1: float=minf(terrain.height_at(b),terrain.raw_height_at(b))-0.12
			if interval.bank:
				low0=minf(low0,minf(terrain.height_at(outer0),terrain.raw_height_at(outer0))-.12)
				low1=minf(low1,minf(terrain.height_at(outer1),terrain.raw_height_at(outer1))-.12)
			# The cut shoulder has already been reshaped. Its retaining wall meets
			# that published surface, not the higher untouched hill 1.15m away.
			var top0 := maxf(y0+0.10,maxf(terrain.height_at(a),terrain.height_at(outer0))+0.08) if cut else y0+0.04
			var top1 := maxf(y1+0.10,maxf(terrain.height_at(b),terrain.height_at(outer1))+0.08) if cut else y1+0.04
			low0=minf(low0,y0-0.12);low1=minf(low1,y1-0.12)
			var v := [Vector3(a.x,low0,a.y),Vector3(b.x,low1,b.y),Vector3(b.x,top1,b.y),Vector3(a.x,top0,a.y),
				Vector3(outer0.x,low0,outer0.y),Vector3(outer1.x,low1,outer1.y),Vector3(outer1.x,top1,outer1.y),Vector3(outer0.x,top0,outer0.y)]
			var flip := Vector3(b.x-a.x,0,b.y-a.y).cross(Vector3(outward0.x,0,outward0.y)).y<0.0
			for quad: Array in [[0,1,2,3],[5,4,7,6],[3,2,6,7],[4,0,3,7],[1,5,6,2]]:
				if flip: quad.reverse()
				faces.append_array([v[quad[0]],v[quad[1]],v[quad[2]],v[quad[0]],v[quad[2]],v[quad[3]]])
			sections.append({"kind":"cut" if cut else "fill","a":a,"b":b,"top_a":top0,"top_b":top1,"bottom_a":low0,"bottom_b":low1,"road_y_a":y0,"road_y_b":y1})
	return {"faces":faces,"sections":sections}

static func _clear(renderer,a: Vector2,b: Vector2,road_id: String,clearance: RefCounted,bank:bool=false) -> bool:
	for at: Vector2 in [a,(a+b)*0.5,b]:
		if (not bank and renderer.state.water_clearance(at)<0.15) or renderer._inside_other_road(at,road_id): return false
		if clearance.blocks(at): return false
	return true

static func install(renderer,parent: Node3D,data: Dictionary,road: Dictionary) -> void:
	if data.faces.is_empty(): return
	var mesh: MeshInstance3D=renderer._triangles(parent,data.faces,Color("b9b49b"))
	mesh.name="RoadCutFillMasonry"
	mesh.material_override=Highland.masonry_material(renderer,Color("b9b49b"))
	mesh.set_meta("sections",data.sections)
	var body := StaticBody3D.new()
	body.name="EarthworksGroundPick"
	body.collision_layer=2
	body.set_meta("ground",true)
	body.set_meta("road_id",str(road.id))
	var shape := CollisionShape3D.new()
	shape.shape=mesh.mesh.create_trimesh_shape()
	body.add_child(shape)
	parent.add_child(body)
