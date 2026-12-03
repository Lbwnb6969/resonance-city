extends RefCounted
## Era decorations are compiled from the same road arc, height and district map.
const BridgePlan=preload("res://scripts/world/city_creation_bridge_plan.gd")
const WaterShader=preload("res://scripts/visual/shaders/creation_palace_water.gdshader")
const SHRUB_RADIUS:=.48
const STONE_RADIUS:=.25
const SHRUB_SCALE:=Vector3(.65,.70,.65)
var _owner:WeakRef
var _revision:=-1
var _cache:Dictionary={}
var _cache_signatures:Dictionary={}
var water_material:ShaderMaterial
var _rev_key:Array=[]
var _rev_districts_sig:int=0
var _rev_plants_sig:int=0
var _rev_has_era:bool=false
var _rev_roundabouts:Array=[]
var _rev_district_bounds:Array=[]
var _cache_mutex:=Mutex.new()

func prime_revision(city:RefCounted)->void:
	var key:=[city.get_instance_id(),city.revision]
	if _rev_key==key:return
	_rev_key=key
	_rev_districts_sig=hash(city.districts)
	_rev_plants_sig=hash(city.plants)
	_rev_has_era=false
	_rev_district_bounds=[]
	for district:Dictionary in city.districts:
		var theme:=str(district.get("era_theme","pastoral"))
		if theme!="pastoral":_rev_has_era=true
		var entry: Dictionary = {"theme": theme, "auto": district.has("auto_members")}
		if entry.auto:
			var centers: Array[Vector2] = []
			var b := Rect2()
			var has_b := false
			for mid: String in district.auto_members:
				var hi: int = city._house_index(mid)
				if hi < 0: continue
				var c := Vector2(float(city.houses[hi].origin[0]), float(city.houses[hi].origin[1]))
				centers.append(c)
				var cr := Rect2(c - Vector2.ONE * 1.25, Vector2.ONE * 2.5)
				b = cr if not has_b else b.merge(cr)
				has_b = true
			entry["centers"] = centers
			entry["bounds"] = b
			entry["valid"] = has_b
		else:
			var pts: Array = district.get("points", [])
			if pts.is_empty():
				entry["valid"] = false
			else:
				var b := Rect2(Vector2(float(pts[0][0]), float(pts[0][1])), Vector2.ZERO)
				for pt: Array in pts: b = b.expand(Vector2(float(pt[0]), float(pt[1])))
				entry["bounds"] = b.grow(float(district.get("width", 4.0)) * 0.5 + 0.05)
				entry["points"] = pts
				entry["half_w"] = float(district.get("width", 4.0)) * 0.5
				entry["valid"] = true
		_rev_district_bounds.append(entry)
	_rev_roundabouts=city.Roundabouts.all(city.roads)
func _local_clearance_sig(city: RefCounted, road: Dictionary) -> int:
	var pts: Array = road.points
	var bounds := Rect2(Vector2(float(pts[0][0]), float(pts[0][1])), Vector2.ZERO)
	for pt: Array in pts: bounds = bounds.expand(Vector2(float(pt[0]), float(pt[1])))
	var reach := bounds.grow(float(road.width) * 0.5 + 3.5)
	var spatial := preload("res://scripts/world/city_creation_spatial_chunks.gd")
	var rows: Array = []
	for other: Dictionary in spatial.query_roads(city, reach.grow(2.5)):
		if other.id == road.id: continue
		var ob := Rect2(Vector2(float(other.points[0][0]), float(other.points[0][1])), Vector2.ZERO)
		for pt: Array in other.points: ob = ob.expand(Vector2(float(pt[0]), float(pt[1])))
		if ob.grow(float(other.width) * 0.5 + 2.0).intersects(reach, true):
			rows.append([other.id, other.points, other.width, other.get("roundabouts", [])])
	for water: Dictionary in city.waters:
		var wb := Rect2(Vector2(float(water.points[0][0]), float(water.points[0][1])), Vector2.ZERO)
		for pt: Array in water.points: wb = wb.expand(Vector2(float(pt[0]), float(pt[1])))
		if wb.grow(float(water.width) * 0.5 + 1.5).intersects(reach, true):
			rows.append([water.id, water.points, water.width])
	var house_reach := reach.grow(4.5)
	for house: Dictionary in spatial.query_houses(city, house_reach):
		var o := Vector2(float(house.origin[0]), float(house.origin[1]))
		if house_reach.has_point(o):
			rows.append([house.id, house.origin, house.cells])
	return hash(rows)

func prepare(renderer,road:Dictionary)->Dictionary:
	if str(road.get("decoration","legacy"))!="legacy":return {"notes":[],"water":[],"gateways":[],"gardens":[]}
	var city:RefCounted=renderer.state
	prime_revision(city)
	var rid:=str(road.id)
	if not _rev_has_era:
		var empty_data:Dictionary={"notes":[],"water":[],"gateways":[],"gardens":[]}
		_cache_mutex.lock()
		_cache[rid]=empty_data
		_cache_mutex.unlock()
		return empty_data
	var profile:Dictionary=city.road_profile(road);var samples:Array=profile.samples
	renderer.promenade._prepare_clearance(city)
	var junctions:RefCounted=renderer.road_junctions()
	var inputs:Array=[road,profile.signature,_rev_districts_sig,_rev_plants_sig,_local_clearance_sig(city,road),renderer.promenade.height_signature(city,road),junctions.signature(rid)]
	var input:int=hash(inputs)
	_cache_mutex.lock()
	var hit:bool=_cache_signatures.get(rid)==input and _cache.has(rid)
	var hit_val:Dictionary=_cache[rid] if hit else {}
	_cache_mutex.unlock()
	if hit:return hit_val
	var data:Dictionary={"notes":[],"water":[],"gateways":[],"gardens":[]}
	var all_roundabouts: Array = _rev_roundabouts
	var prev_era: String = _era(city, samples[0].xz) if not samples.is_empty() else "pastoral"
	for i in range(1,samples.size()):
		var from:String=prev_era;var to:String=_era(city,samples[i].xz);prev_era=to
		if from==to:continue
		var low:float=samples[i-1].distance;var high:float=samples[i].distance
		for step in range(12):
			var middle:float=(low+high)*.5
			if _era(city,BridgePlan._point(samples,middle).at)==from:low=middle
			else:high=middle
		var arc:float=(low+high)*.5;var point:=BridgePlan._point(samples,arc)
		var normal:=Vector2(-point.tangent.y,point.tangent.x);var bridge:=false
		for run:Dictionary in profile.get("bridge_runs",[]):
			if arc>=float(run.start) and arc<=float(run.end):bridge=true;break
		var clear:=true
		for side:float in [-1.,1.]:
			if not bridge and not renderer.promenade._clear(city,road,point.at+normal*side*(float(road.width)*.5+.35),.20):clear=false
		if not clear:continue
		var busy:=false
		for marker:Dictionary in all_roundabouts:
			if point.at.distance_to(marker.center)<float(marker.radius)+1.:busy=true
		for other:Dictionary in city.roads:
			if other.id==road.id:continue
			for j in range(1,other.points.size()):
				if Geometry2D.get_closest_point_to_segment(point.at,Vector2(other.points[j-1][0],other.points[j-1][1]),Vector2(other.points[j][0],other.points[j][1])).distance_to(point.at)<2.:busy=true
		data.gateways.append({"at":point.at,"normal":normal,"tangent":point.tangent,"y":city.street_height(point.at)+(.55 if bridge else 0.),"from":from,"to":to,"width":road.width,"arc":arc,"kind":"bridge_lamps" if bridge else "welcome_lamps" if busy else "arch"})
	if str(road.get("style","path")) in ["promenade","avenue","tram"]:
		var length:float=samples[-1].distance;var arc:=1.6;var serial:=0
		while arc<length-1.:
			var point:=BridgePlan._point(samples,arc);var at:Vector2=point.at;var skip:bool=_era(city,at)!="modern_eco" or city.water_clearance(at)<=float(road.width)*.5+.6
			for marker:Dictionary in all_roundabouts:
				if at.distance_to(marker.center)<float(marker.radius)+.7:skip=true
			for tread:Dictionary in profile.treads:
				if arc>=float(tread.s0)-.5 and arc<=float(tread.s1)+.5:skip=true
			if not skip:
				var normal:=Vector2(-point.tangent.y,point.tangent.x)
				for side:float in [-1.,1.]:
					var note:Vector2=at+normal*side*(float(road.width)*.5-.20)
					data.notes.append({"at":note,"y":city.street_height(note)+.025,"yaw":atan2(point.tangent.x,point.tangent.y),"arc":arc})
					if serial%2==0:
						var basin:Vector2=at+normal*side*(float(road.width)*.5+.29);var clear:=true
						for offset:float in [-.75,0.,.75]:
							if not renderer.promenade._clear(city,road,basin+point.tangent*offset,.16):clear=false
						if clear:data.water.append({"at":basin,"y":city.ground_height(basin)+.02,"yaw":atan2(point.tangent.x,point.tangent.y),"arc":arc})
			arc+=3.2;serial+=1
	var furniture:Array=renderer.promenade.prepare(renderer,road) if not data.gateways.is_empty() else []
	for gateway:Dictionary in data.gateways:
		if gateway.kind=="bridge_lamps":continue
		for side:float in [-1.,1.]:
			var garden:=_boundary_garden(renderer,road,gateway,side,data,furniture,junctions)
			if not garden.is_empty():data.gardens.append(garden)
	_cache_mutex.lock()
	_cache_signatures[rid]=input
	_cache[rid]=data
	_cache_mutex.unlock()
	return data
func _boundary_garden(renderer,road:Dictionary,gateway:Dictionary,side:float,data:Dictionary,furniture:Array,junctions:RefCounted)->Dictionary:
	var city:RefCounted=renderer.state;var stones:Array=[]
	# Pick each footprint independently: existing avenue trees/flower boxes
	# often occupy opposite longitudinal positions on the two verges.
	for outward:float in [.55,.85]:
		for along:float in [-.4,.4,-1.,1.]:
			var at:Vector2=gateway.at+gateway.normal*side*(float(road.width)*.5+outward)+gateway.tangent*along*side
			if not _boundary_clear(renderer,road,at,STONE_RADIUS,data,furniture,junctions):continue
			var floor:=_seat(city,at,STONE_RADIUS)
			if floor.y-floor.x<=.14:stones.append({"at":at,"y":floor.x-.025})
	for outward:float in [1.,1.5]:
		for along:float in [.8,-.8,.35,-.35]:
			var shrub:Vector2=gateway.at+gateway.normal*side*(float(road.width)*.5+outward)+gateway.tangent*along*side
			if not _boundary_clear(renderer,road,shrub,SHRUB_RADIUS,data,furniture,junctions):continue
			var floor:=_seat(city,shrub,SHRUB_RADIUS)
			if floor.y-floor.x>.12:continue
			for stone:Dictionary in stones:
				if shrub.distance_to(stone.at)<SHRUB_RADIUS+STONE_RADIUS+.05:continue
				return {"shrub":shrub,"shrub_y":floor.x-.015,"stone":stone.at,"stone_y":stone.y,"side":side,
					"yaw":atan2(gateway.tangent.x,gateway.tangent.y),"arc":gateway.arc,"from":gateway.from,"to":gateway.to,
					"variant":posmod(hash([gateway.from,gateway.to,side]),3)}
	return {}

func _boundary_clear(renderer,road:Dictionary,at:Vector2,radius:float,data:Dictionary,furniture:Array,junctions:RefCounted)->bool:
	var city:RefCounted=renderer.state
	if not renderer.promenade._clear(city,road,at,radius):return false
	# The promenade helper excludes its own road. A curved street's other
	# limb still owns its full lane, and authored shrubs keep their footprint.
	for i in range(1,road.points.size()):
		var a:=Vector2(road.points[i-1][0],road.points[i-1][1]);var b:=Vector2(road.points[i][0],road.points[i][1])
		if at.distance_to(Geometry2D.get_closest_point_to_segment(at,a,b))<float(road.width)*.5+radius+.03:return false
	if not junctions.at(at).is_empty():return false
	for plant:Dictionary in city.plants:
		if str(plant.kind)=="shrub" and at.distance_to(Vector2(plant.position[0],plant.position[1]))<radius+.65*float(plant.scale)+.04:return false
	for row:Dictionary in furniture:
		if str(row.kind)=="rail":continue
		var reach:float=.38 if row.kind=="flower" else .22 if row.kind=="tree" else .18
		if at.distance_to(row.at)<radius+reach+.04:return false
	for row:Dictionary in data.water:
		var tangent:=Vector2(sin(float(row.yaw)),cos(float(row.yaw)))
		if at.distance_to(Geometry2D.get_closest_point_to_segment(at,row.at-tangent*.825,row.at+tangent*.825))<radius+.16+.03:return false
	for row:Dictionary in data.gardens:
		if at.distance_to(row.shrub)<radius+SHRUB_RADIUS+.05 or at.distance_to(row.stone)<radius+STONE_RADIUS+.05:return false
	return true

static func _seat(city:RefCounted,at:Vector2,radius:float)->Vector2:
	var low:float=city.ground_height(at);var high:=low
	for offset:Vector2 in [Vector2(radius,0),Vector2(-radius,0),Vector2(0,radius),Vector2(0,-radius)]:
		var height:float=city.ground_height(at+offset);low=minf(low,height);high=maxf(high,height)
	return Vector2(low,high)

func _era(city:RefCounted,at:Vector2)->String:
	if not _rev_has_era or _rev_district_bounds.is_empty():
		return "pastoral"
	for idx in range(_rev_district_bounds.size() - 1, -1, -1):
		var d: Dictionary = _rev_district_bounds[idx]
		if not bool(d.valid): continue
		if not Rect2(d.bounds).has_point(at): continue
		if bool(d.auto):
			for c: Vector2 in d.centers:
				if at.distance_squared_to(c) < 1.44:
					return str(d.theme)
		else:
			if city._water_stroke_distance(at, d.points) <= float(d.half_w):
				return str(d.theme)
	return "pastoral"
func install(renderer,parent:Node3D,data:Dictionary)->void:
	if data.notes.is_empty() and data.water.is_empty() and data.gateways.is_empty():return
	var root:=Node3D.new();root.name="EraStreetDetails";root.set_meta("records",data);parent.add_child(root)
	var batches:Dictionary={};var white:Material=renderer._material(Color("dadfd1"));var iron:Material=renderer._material(Color("547365"));var brass:Material=renderer._material(Color("b49b65"));var glow:Material=renderer.promenade.lamp_material()
	for row:Dictionary in data.notes:
		var at:=Vector3(row.at.x,row.y,row.at.y);var basis:=Basis(Vector3.UP,float(row.yaw))
		_box(renderer,batches,at,basis,Vector3(.10,.017,.075),Vector3(-.025,0,-.075),glow)
		_box(renderer,batches,at,basis,Vector3(.018,.017,.22),Vector3(.02,0,.005),glow)
		_box(renderer,batches,at,basis,Vector3(.11,.017,.018),Vector3(.065,0,.105),glow)
		_box(renderer,batches,at,basis,Vector3(.15,.01,.29),Vector3(.02,-.012,.015),iron)
	if water_material==null:water_material=ShaderMaterial.new();water_material.shader=WaterShader
	for row:Dictionary in data.water:
		var at:=Vector3(row.at.x,row.y,row.at.y);var basis:=Basis(Vector3.UP,float(row.yaw))
		_box(renderer,batches,at,basis,Vector3(.28,.10,1.65),Vector3(0,.05,0),white)
		_box(renderer,batches,at,basis,Vector3(.17,.012,1.50),Vector3(0,.104,0),water_material)
		for z:float in [-.77,.77]:_box(renderer,batches,at,basis,Vector3(.25,.05,.035),Vector3(0,.13,z),brass)
	for row:Dictionary in data.gateways:
		var at:=Vector3(row.at.x,row.y,row.at.y);var basis:=Basis(Vector3.UP,atan2(row.tangent.x,row.tangent.y))
		var side:=float(row.width)*.5+(.09 if row.kind=="bridge_lamps" else .35)
		for sign:float in [-1.,1.]:
			_box(renderer,batches,at,basis,Vector3(.24,.14,.26),Vector3(sign*side,.07,0),white)
			_box(renderer,batches,at,basis,Vector3(.08,1.72,.09),Vector3(sign*side,.96,0),iron)
			_box(renderer,batches,at,basis,Vector3(.16,.24,.16),Vector3(sign*side,1.94,0),glow)
			_box(renderer,batches,at,basis,Vector3(.24,.055,.24),Vector3(sign*side,2.10,0),brass)
		if row.kind=="arch":
			for i in range(20):
				var t:=float(i)*PI/20.;var u:=float(i+1)*PI/20.
				var a:=at+basis*Vector3(cos(t)*side,2.10+sin(t)*.62,0);var b:=at+basis*Vector3(cos(u)*side,2.10+sin(u)*.62,0)
				var delta:Vector3=b-a;var along:=delta.normalized();var right:=Vector3.FORWARD.cross(along).normalized();var frame:=Basis(right,along,right.cross(along))
				renderer._append_road_box(batches,Vector3(.11,delta.length()+.009,.16),(a+b)*.5,white,frame.get_euler())
	for row:Dictionary in data.get("gardens",[]):
		var at:=Vector3(row.stone.x,row.stone_y,row.stone.y);var basis:=Basis(Vector3.UP,float(row.yaw))
		var stone:Material=renderer.Highland.masonry_material(renderer,Color("c7b896"))
		_box(renderer,batches,at,basis,Vector3(.34,.25,.28),Vector3(0,.125,0),stone)
		_box(renderer,batches,at,basis,Vector3(.38,.055,.32),Vector3(0,.2675,0),renderer._material(Color("e1d3b2")))
		_box(renderer,batches,at,basis,Vector3(.012,.07,.16),Vector3(float(row.side)*.176,.16,0),glow)
		var leaves:Mesh=renderer.foliage.parts("shrub",int(row.variant)).canopy
		var material:Material=renderer.foliage.material("canopy");var key:=material.get_instance_id()
		if not batches.has(key):
			var surface:=SurfaceTool.new();surface.begin(Mesh.PRIMITIVE_TRIANGLES)
			batches[key]={"surface":surface,"material":material}
		batches[key].surface.append_from(leaves,0,Transform3D(basis.scaled(SHRUB_SCALE),Vector3(row.shrub.x,row.shrub_y,row.shrub.y)))
	for batch:Dictionary in batches.values():
		var mesh:=MeshInstance3D.new();mesh.mesh=batch.surface.commit();mesh.material_override=batch.material;root.add_child(mesh)
func _box(renderer,batches:Dictionary,at:Vector3,basis:Basis,size:Vector3,offset:Vector3,material:Material)->void:
	renderer._append_road_box(batches,size,at+basis*offset,material,basis.get_euler())
