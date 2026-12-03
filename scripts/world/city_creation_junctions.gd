extends RefCounted
const Frame=preload("res://scripts/world/city_creation_house_frame.gd")
## Derived, real extra street coverage; authored capsule cores stay untouched.
## The .38 * (1 - d / 1.4)^2 profile adapts the project design blueprint.
## Tiny Glade's restored paths shaders separate occupancy/exclusion from visual
## mask noise; they do NOT contain a recovered centreline/junction algorithm.
## No new graph component is introduced: candidates follow Network's exact
## crossing / endpoint-minimum-half-width connection rule, without its renderer
## tolerance. Geometry2D operates on CPU and no scene/GPU resources are created.
const REACH := 1.4
const EXTRA := 0.38
const BIN := 2.0
const STEP := 0.14
const MIN_SINE := 0.24
const EPS := 0.00001
const Roundabouts=preload("res://scripts/world/city_creation_roundabouts.gd")
class DraftCity:
	extends RefCounted
	const Frontage=preload("res://scripts/world/city_creation_frontage.gd")
	const Civic=preload("res://scripts/world/city_creation_neoclassical_civic_plan.gd")
	var WORLD_RECT: Rect2
	var houses: Array[Dictionary]=[]
	var waters: Array[Dictionary]=[]
	var roads: Array[Dictionary]=[]
	var source: RefCounted
	var draft: Dictionary
	var bounds: Rect2
	var base_frontages: Dictionary={}
	var house_index: Dictionary={}
	func water_clearance(point: Vector2) -> float:
		return float(source.water_clearance(point))
	func house_entrances(id: String) -> Array[Dictionary]:
		if house_index.has(id):
			var house:Dictionary=house_index[id]
			# A draft can alter entrances only where it approaches a ground cell.
			# The generous .56m terminal margin also covers CONTACT=.55; actual
			# passage/terminal decisions still use full original Frontage code.
			for cell: Dictionary in house.cells:
				if int(cell.level)!=0: continue
				var center:=Frontage.center(house,cell)
				var region:=Rect2(center-Vector2.ONE*0.9,Vector2.ONE*1.8).grow(float(draft.width)*0.5+0.56)
				if not bounds.intersects(region,true): continue
				for index in range(1,draft.points.size()):
					var a:=Vector2(float(draft.points[index-1][0]),float(draft.points[index-1][1]))
					var b:=Vector2(float(draft.points[index][0]),float(draft.points[index][1]))
					if Frontage.hits_rect(a,b,region): return Frontage.entrances(house,roads,houses,Civic.public_portal(source,house))
			return base_frontages[id] if base_frontages.has(id) else source.house_entrances(id)
		return []
var stats := {"pairs":0,"junctions":0,"regenerated":0,"cache_hits":0}
var _cache: Dictionary = {}
var _geometry_cache: Dictionary = {}
var _topology_cache: Dictionary = {}
var _extras: Dictionary = {}
var _signatures: Dictionary = {}
var _bins: Dictionary = {}
var _input: Array = []
var _input_hash: int = 0
var _ids: Array[String] = []
var _frontage_input: Array=[]
var _frontages: Dictionary={}
var _preview_frontage_input:Array=[]
var _preview_frontages:Dictionary={}

func planting_frontages(city:RefCounted,resolve_missing:bool=true)->Dictionary:
	# Full values cover restore and external edits which reuse a revision.
	# The transaction owns its copy; accepted plants never alter door geometry.
	if _frontage_input==_frontage_context(city):return _frontages.duplicate(true)
	var rows:Dictionary={}
	if resolve_missing:
		for house:Dictionary in city.houses:rows[str(house.id)]=city.house_entrances(str(house.id))
	return rows

func copy_cache_from(source: RefCounted) -> void:
	# Arrays are never modified after cache publication. Duplicate the dictionaries
	# so a background preparation cannot publish into the visible context.
	_cache = source._cache.duplicate()
	_geometry_cache = source._geometry_cache.duplicate()
	_topology_cache = source._topology_cache.duplicate()
	_input = source._input.duplicate()
	_input_hash = source._input_hash
	_extras = source._extras.duplicate()
	_signatures = source._signatures.duplicate()
	_bins = source._bins.duplicate()
	_frontage_input = source._frontage_input
	_frontages = source._frontages.duplicate()

func additions(road_id: String) -> Array[PackedVector2Array]:
	var result: Array[PackedVector2Array] = []
	result.assign(_extras.get(road_id,[]))
	return result

func signature(road_id: String) -> Variant:
	return _signatures.get(road_id,0)

func at(point: Vector2) -> String:
	var key := Vector2i(floori(point.x/BIN),floori(point.y/BIN))
	for entry: Dictionary in _bins.get(key,[]):
		if entry.bounds.has_point(point) and Geometry2D.is_point_in_polygon(point,entry.polygon): return entry.id
	return ""

func _frontage_context(city:RefCounted)->Array:
	var settings:Variant=city.get("creative_settings")
	return [city.houses,city.roads,city.get("districts"),settings is Dictionary and settings.get("creation_policy")=="free"]

func preview_frontages(city:RefCounted)->Dictionary:
	var input:=_frontage_context(city)
	if _frontage_input==input:return _frontages
	if _preview_frontage_input!=input:
		_preview_frontages=preload("res://scripts/world/city_creation_preview_frontages.gd").build(city,input,_frontage_input,_frontages)
		_preview_frontage_input=input.duplicate(true)
	return _preview_frontages

func preview_additions(city: RefCounted,points: Array[Vector2],width: float=1.25) -> Array[PackedVector2Array]:
	# Call on a dedicated preview context. Only the new road's optional patches
	# are built; old road geometry/connection components remain exact so preview
	# coverage equals a full prepare of the same draft, including foreign roads.
	var draft_city:=DraftCity.new()
	draft_city.source=city
	draft_city.WORLD_RECT=city.WORLD_RECT
	draft_city.houses=city.houses
	for house:Dictionary in city.houses:draft_city.house_index[str(house.id)]=house
	# Full values also detect restore or external API edits that reuse a revision.
	# Only published, unchanged frontages are reused; affected houses derive below.
	draft_city.base_frontages=preview_frontages(city)
	draft_city.waters=city.waters
	draft_city.roads.assign(city.roads)
	var encoded: Array=[]
	if not points.is_empty(): draft_city.bounds=Rect2(points[0],Vector2.ZERO)
	for point: Vector2 in points:
		encoded.append([point.x,point.y])
		draft_city.bounds=draft_city.bounds.expand(point)
	draft_city.draft={"id":"draft","points":encoded,"width":width}
	draft_city.roads.append(draft_city.draft)
	_prepare(draft_city,"draft")
	return additions("draft")

func prepare(city: RefCounted) -> void:
	_prepare(city,"")

func _prepare(city: RefCounted,only_id: String) -> void:
	var started:=Time.get_ticks_usec()
	stats = {"pairs":0,"junctions":0,"regenerated":0,"cache_hits":0}
	var input: Array = []
	var roads := {}
	_ids.clear()
	for road: Dictionary in city.roads:
		var id := str(road.id)
		_ids.append(id)
		roads[id] = road
	_ids.sort()
	for id: String in _ids: input.append([id,roads[id].points,roads[id].width])
	var roundabouts:=Roundabouts.all(city.roads)
	input.append(roundabouts)
	var topology_input: Array=[]
	for id: String in _ids:
		if id!=only_id: topology_input.append([id,roads[id].points,roads[id].width])
	var topology_key:=hash(topology_input)
	var houses: Array = []
	for house: Dictionary in city.houses:
		for cell: Dictionary in house.cells:
			if int(cell.level)!=0: continue
			var center := Vector2(float(house.origin[0]),float(house.origin[1]))+Vector2(float(cell.x),float(cell.z))*1.8
			houses.append(Frame.footprint(house,cell,.02))
	# Read existing real entrances; do not call State.road_at / road_junctions.
	# The entrance cache is independent of derived extra street coverage.
	var doors: Array = []
	var frontages: Dictionary={}
	var prepared_frontages: Dictionary = city.get_meta("prepared_frontages", {}) if city.has_meta("prepared_frontages") else {}
	var has_prepared := not prepared_frontages.is_empty()
	for house: Dictionary in city.houses:
		var hid := str(house.id)
		var entries: Array = prepared_frontages[hid] if (has_prepared and prepared_frontages.has(hid)) else city.house_entrances(hid)
		frontages[hid]=entries
		for entrance: Dictionary in entries:
			var target: Vector2=entrance.clearance_at
			doors.append(Rect2(target-Vector2.ONE*0.28,Vector2.ONE*0.56))
	houses.sort_custom(_rect_less)
	doors.sort_custom(_rect_less)
	var water_input: Array=[]
	var water_rows: Array=city.waters.duplicate()
	water_rows.sort_custom(func(a: Dictionary,b: Dictionary) -> bool: return str(a.id)<str(b.id))
	for water: Dictionary in water_rows: water_input.append([water.id,water.points,water.width])
	input.append(houses)
	input.append(doors)
	input.append(water_input)
	input.append(only_id)
	if only_id.is_empty():
		_frontage_input = _frontage_context(city) if has_prepared else _frontage_context(city).duplicate(true)
		_frontages=frontages
	var input_hash := hash(input)
	if input_hash == _input_hash and not _extras.is_empty(): return
	stats["doors_ms"]=float(Time.get_ticks_usec()-started)/1000.0
	var graph_started:=Time.get_ticks_usec()
	_input_hash = input_hash
	_input = [] if has_prepared else input.duplicate(true)
	_extras.clear()
	_signatures.clear()
	_bins.clear()
	var segments: Array[Dictionary] = []
	var segment_bins := {}
	var reuse_fixed: bool=not only_id.is_empty() and _topology_cache.get("key",-1)==topology_key
	if reuse_fixed:
		segments.assign(_topology_cache.segments)
		# Fixed topology is immutable. Draft segments query these bins but never
		# append into their shared arrays or compare against their own road.
		segment_bins=_topology_cache.bins
	var first_new:=segments.size()
	var cores := {}
	var canonical := {}
	for id: String in _ids:
		var geometry:=_geometry(roads[id])
		var points: Array[Vector2]=geometry.points
		canonical[id]=points
		var radius := float(roads[id].width)*0.5
		cores[id]=geometry.core
		if reuse_fixed and id!=only_id: continue
		for index in range(1,points.size()):
			var a := points[index-1]
			var b := points[index]
			var segment := {"id":id,"a":a,"b":b,"radius":radius,"bounds":Rect2(a,Vector2.ZERO).expand(b)}
			var bounds: Rect2 = segment.bounds.grow(radius)
			var candidates := {}
			for key: Vector2i in _keys(bounds):
				for previous: int in segment_bins.get(key,[]): candidates[previous]=true
				if not reuse_fixed:
					if not segment_bins.has(key): segment_bins[key]=[]
					segment_bins[key].append(segments.size())
			segment["candidates"]=candidates.keys()
			segments.append(segment)
	var joints := {}
	var links := {}
	if reuse_fixed:
		joints=_topology_cache.joints.duplicate(true)
		links=_topology_cache.links.duplicate(true)
	for id: String in _ids:
		if not links.has(id): links[id]={}
	for index in range(first_new,segments.size()):
		var first: Dictionary=segments[index]
		var order: Array=first.candidates
		order.sort()
		for other_index: int in order:
			var second: Dictionary=segments[other_index]
			if first.id==second.id: continue
			# Bucket overlap is deliberately conservative. Exact intersections
			# need overlapping bounds; endpoint connectors cannot span farther
			# than Network's smaller half width in either coordinate.
			if not first.bounds.grow(minf(float(first.radius),float(second.radius))).intersects(second.bounds,true): continue
			stats.pairs+=1
			var da: Vector2=(first.b-first.a).normalized()
			var db: Vector2=(second.b-second.a).normalized()
			var connections: Array[Vector2]=[]
			var intersection: Variant=Geometry2D.segment_intersects_segment(first.a,first.b,second.a,second.b)
			if intersection!=null: connections.append(intersection)
			else:
				for pair: Array in [[first,second],[second,first]]:
					for endpoint: Vector2 in [pair[0].a,pair[0].b]:
						var nearest:=Geometry2D.get_closest_point_to_segment(endpoint,pair[1].a,pair[1].b)
						if endpoint.distance_to(nearest)<=minf(float(first.radius),float(second.radius)):
							connections.append((endpoint+nearest)*0.5)
			if not connections.is_empty():
				links[str(first.id)][str(second.id)]=true
				links[str(second.id)][str(first.id)]=true
			if absf(da.cross(db))<MIN_SINE: continue
			for point: Vector2 in connections:
				for road_id: String in [str(first.id),str(second.id)]:
					if not joints.has(road_id): joints[road_id]={}
					var key:=Vector2i(roundi(point.x*10000.0),roundi(point.y*10000.0))
					joints[road_id][key]=Vector2(key)/10000.0
	var components:=_components(links)
	if only_id.is_empty():
		_topology_cache={"key":topology_key,"segments":segments,"bins":segment_bins,"joints":joints,"links":links}
	stats["fixed_topology_reused"]=reuse_fixed
	stats["graph_ms"]=float(Time.get_ticks_usec()-graph_started)/1000.0
	var build_started:=Time.get_ticks_usec()
	var h_bins := {}
	var h_bounds_arr: Array[Rect2] = []
	h_bounds_arr.resize(houses.size())
	for hi in range(houses.size()):
		var hb := Frame.bounds(houses[hi])
		h_bounds_arr[hi] = hb
		for bk: Vector2i in _keys(hb):
			var arr: Array = h_bins.get_or_add(bk, [])
			arr.append(hi)
	var d_bins := {}
	for di in range(doors.size()):
		for bk: Vector2i in _keys(doors[di]):
			var arr: Array = d_bins.get_or_add(bk, [])
			arr.append(di)
	var w_bounds_arr: Array[Rect2] = []
	var w_keys_arr: Array = []
	for water: Dictionary in water_rows:
		var wb := Rect2(Vector2(float(water.points[0][0]), float(water.points[0][1])), Vector2.ZERO)
		for raw: Array in water.points: wb = wb.expand(Vector2(float(raw[0]), float(raw[1])))
		w_bounds_arr.append(wb.grow(float(water.width) * 0.5))
		w_keys_arr.append([water.id, water.points, water.width])
	var build_jobs: Array = []
	var resolved: Dictionary = {}
	for id: String in _ids:
		if not only_id.is_empty() and id!=only_id: continue
		var points: Array[Vector2]=canonical[id]
		var junctions: Array=[]
		var keys: Array=joints.get(id,{}).keys()
		keys.sort_custom(func(a: Vector2i,b: Vector2i) -> bool: return a.x<b.x or (a.x==b.x and a.y<b.y))
		for key: Vector2i in keys:
			var joint: Vector2=joints[id][key]
			# Two terminal arms form a bend, not an intersection mouth. Widening
			# their separate caps leaves fins at every corner of a split loop.
			if not _terminal_bend(joint,segments,segment_bins,first_new if reuse_fixed else -1):junctions.append(joint)
		stats.junctions+=junctions.size()
		var local_houses: Array=[]
		var local_doors: Array=[]
		var local_waters: Array=[]
		var foreign: Array[Dictionary]=[]
		var regions: Array[Rect2]=[]
		var seen_h := {}
		var seen_d := {}
		var seen_w := {}
		for joint: Vector2 in junctions:
			var region:=Rect2(joint-Vector2.ONE*2.5,Vector2.ONE*5.0)
			regions.append(region)
			var h_cands: Array[int] = []
			var d_cands: Array[int] = []
			for bk: Vector2i in _keys(region):
				for hi: int in h_bins.get(bk, []):
					if not seen_h.has(hi) and region.intersects(h_bounds_arr[hi], true):
						seen_h[hi] = true
						h_cands.append(hi)
				for di: int in d_bins.get(bk, []):
					if not seen_d.has(di) and region.intersects(doors[di], true):
						seen_d[di] = true
						d_cands.append(di)
			h_cands.sort()
			d_cands.sort()
			for hi: int in h_cands: local_houses.append(houses[hi])
			for di: int in d_cands: local_doors.append(doors[di])
			for wi in range(w_bounds_arr.size()):
				if not seen_w.has(wi) and region.intersects(w_bounds_arr[wi], true):
					seen_w[wi] = true
					local_waters.append(w_keys_arr[wi])
		var region_bins:= {}
		for region: Rect2 in regions:
			for bin_key: Vector2i in _keys(region.grow(0.075)): region_bins[bin_key]=true
		var foreign_candidates:= {}
		for bin_key: Vector2i in region_bins:
			for segment_index: int in segment_bins.get(bin_key,[]): foreign_candidates[segment_index]=true
		var matches: Array[Vector2i]=[]
		for segment_index: int in foreign_candidates:
			var segment: Dictionary=segments[segment_index]
			if components[segment.id]==components[id]: continue
			var bounds: Rect2=segment.bounds.grow(float(segment.radius)+0.075)
			for region_index in range(regions.size()):
				if not regions[region_index].intersects(bounds,true): continue
				matches.append(Vector2i(region_index,segment_index))
				break
		matches.sort_custom(func(a: Vector2i,b: Vector2i) -> bool: return a.x<b.x or (a.x==b.x and a.y<b.y))
		for match: Vector2i in matches: foreign.append(segments[match.y])
		var foreign_key: Array=[]
		for segment: Dictionary in foreign: foreign_key.append([segment.id,segment.a,segment.b,segment.radius])
		var key:=hash([points,roads[id].width,junctions,local_houses,local_doors,local_waters,foreign_key])
		var cached: Dictionary=_cache.get(id,{})
		if cached.get("key",-1)==key:
			var polygons: Array[PackedVector2Array]=[]
			polygons.assign(cached.polygons)
			resolved[id]=polygons
			stats.cache_hits+=1
		else:
			build_jobs.append({"id":id,"key":key,"points":points,"radius":float(roads[id].width)*0.5,"junctions":junctions,"core":cores[id],"houses":local_houses,"doors":local_doors,"foreign":foreign})
			stats.regenerated+=1
	if not build_jobs.is_empty():
		if build_jobs.size() >= 2:
			var built: Array = []
			built.resize(build_jobs.size())
			var jfn := func(ji: int) -> void:
				var job: Dictionary = build_jobs[ji]
				built[ji] = _build(city, job.points, float(job.radius), job.junctions, job.core, job.houses, job.doors, job.foreign)
			var jgid := WorkerThreadPool.add_group_task(jfn, build_jobs.size(), 1, true, "RoadJunctionsBuild")
			WorkerThreadPool.wait_for_group_task_completion(jgid)
			for ji in range(build_jobs.size()):
				var job: Dictionary = build_jobs[ji]
				var polys: Array[PackedVector2Array] = built[ji]
				_cache[str(job.id)] = {"key": job.key, "polygons": polys}
				resolved[str(job.id)] = polys.duplicate()
		else:
			var job: Dictionary = build_jobs[0]
			var polys: Array[PackedVector2Array] = _build(city, job.points, float(job.radius), job.junctions, job.core, job.houses, job.doors, job.foreign)
			_cache[str(job.id)] = {"key": job.key, "polygons": polys}
			resolved[str(job.id)] = polys.duplicate()
	for id: String in _ids:
		if not only_id.is_empty() and id!=only_id: continue
		var polygons: Array[PackedVector2Array] = resolved[id]
		for marker: Dictionary in roundabouts:
			if marker.owner_id==id: polygons.append(Roundabouts.polygon(marker.center,marker.radius))
		_extras[id]=polygons
		_signatures[id]=hash([polygons,roundabouts])
		for polygon: PackedVector2Array in polygons:
			var bounds:=_bounds(polygon)
			var entry: Dictionary={"id":id,"bounds":bounds,"polygon":polygon}
			for bin_key: Vector2i in _keys(bounds):
				if not _bins.has(bin_key): _bins[bin_key]=[]
				_bins[bin_key].append(entry)
	for id: String in _cache.keys():
		if not roads.has(id): _cache.erase(id)
	for id: String in _geometry_cache.keys():
		if not roads.has(id): _geometry_cache.erase(id)
	stats["build_ms"]=float(Time.get_ticks_usec()-build_started)/1000.0

func _terminal_bend(at: Vector2,segments: Array[Dictionary],bins: Dictionary,additional_start: int=-1)->bool:
	var arms: Array[Vector2]=[]
	var radius: float=-1.0
	var candidates: Array=bins.get(Vector2i(floori(at.x/BIN),floori(at.y/BIN)),[]).duplicate()
	# Preview keeps the fixed topology's bins immutable; include its new draft.
	if additional_start>=0:
		for index in range(additional_start,segments.size()):
			if segments[index].bounds.grow(float(segments[index].radius)).has_point(at):candidates.append(index)
	for index: int in candidates:
		var segment: Dictionary=segments[index]
		var nearest:=Geometry2D.get_closest_point_to_segment(at,segment.a,segment.b)
		if nearest.distance_to(at)>.002:continue
		var a: Vector2=segment.a-at;var b: Vector2=segment.b-at
		if minf(a.length(),b.length())>.002:return false
		if radius>=0.0 and absf(radius-float(segment.radius))>.001:return false
		radius=float(segment.radius)
		var direction: Vector2=(a if a.length_squared()>b.length_squared() else b).normalized()
		var duplicate:=false
		for arm: Vector2 in arms:
			if arm.dot(direction)>.9999:duplicate=true;break
		if not duplicate:arms.append(direction)
		if arms.size()>2:return false
	return arms.size()==2

func _build(city: RefCounted,points: Array[Vector2],radius: float,junctions: Array,core: Array,houses: Array,doors: Array,foreign: Array[Dictionary]) -> Array[PackedVector2Array]:
	var result: Array[PackedVector2Array]=[]
	var shape_started:=Time.get_ticks_usec()
	var amount_usec:=0
	var clip_usec:=0
	# Never fill or shrink an authored loop island. Compound/self-overlap cores
	# retain their original contours; their fillet extension is deferred.
	if junctions.is_empty() or core.size()!=1: return result
	var blockers: Array[PackedVector2Array]=[]
	var blocker_bounds: Array[Rect2]=[]
	var all_rects: Array = houses + doors
	var rect_bounds: Array[Rect2] = []
	for rect:Variant in all_rects:
		var poly := Frame.corners(rect)
		blockers.append(poly)
		var rb := Frame.bounds(rect)
		blocker_bounds.append(rb)
		rect_bounds.append(rb)
	for segment: Dictionary in foreign:
		var line: Array[Vector2]=[segment.a,segment.b]
		# Offset arcs are inscribed with <1.6cm chord error. Reserve another 2cm
		# beyond the requested 5cm gap, including at disconnected rounded caps.
		for contour: PackedVector2Array in _stroke(line,float(segment.radius)+0.07):
			blockers.append(contour)
			blocker_bounds.append(_bounds(contour))
	var joint_bins:= {}
	for joint_index in range(junctions.size()):
		var joint: Vector2=junctions[joint_index]
		var key:=Vector2i(floori(joint.x/BIN),floori(joint.y/BIN))
		if not joint_bins.has(key): joint_bins[key]=[]
		joint_bins[key].append(joint_index)
	for index in range(1,points.size()):
		var a:=points[index-1]
		var b:=points[index]
		var direction: Vector2=(b-a).normalized()
		# The widened mouth is one continuous ribbon. Independent segment
		# normals left a triangular slot at every hand-drawn sample on a curve.
		var offset_a:=_corner_offset(points,index-1)
		var offset_b:=_corner_offset(points,index)
		var length:=a.distance_to(b)
		var ranges: Array[Vector2]=[]
		var nearby:= {}
		for key: Vector2i in _keys(Rect2(a,Vector2.ZERO).expand(b).grow(REACH)):
			for joint_index: int in joint_bins.get(key,[]): nearby[joint_index]=true
		var joint_order: Array=nearby.keys()
		joint_order.sort()
		var local_junctions: Array=[]
		for joint_index: int in joint_order:
			var joint: Vector2=junctions[joint_index]
			var nearest:=Geometry2D.get_closest_point_to_segment(joint,a,b)
			if nearest.distance_to(joint)>REACH: continue
			local_junctions.append(joint)
			var distance: float=(nearest-a).dot(direction)
			ranges.append(Vector2(maxf(0,distance-REACH),minf(length,distance+REACH)))
		if ranges.is_empty(): continue
		# Fixed longitudinal samples produce a smooth mouth without multiplying
		# junctions at every dense authored point. Shared samples are exact.
		var intervals: Array[float]=[]
		for interval: Vector2 in ranges:
			intervals.append(interval.x)
			intervals.append(interval.y)
			for sample in range(ceili(interval.x/STEP),floori(interval.y/STEP)+1): intervals.append(float(sample)*STEP)
		intervals.sort()
		var unique: Array[float]=[]
		for value: float in intervals:
			if unique.is_empty() or value-unique[-1]>EPS: unique.append(value)
		var seg_reach := Rect2(a, Vector2.ZERO).expand(b).grow(radius + EXTRA + 0.5)
		var seg_rects: Array = []
		for ri in range(all_rects.size()):
			if seg_reach.intersects(rect_bounds[ri], true): seg_rects.append(all_rects[ri])
		var seg_blockers: Array[PackedVector2Array] = []
		var seg_bbounds: Array[Rect2] = []
		for bi in range(blockers.size()):
			if seg_reach.intersects(blocker_bounds[bi], true):
				seg_blockers.append(blockers[bi])
				seg_bbounds.append(blocker_bounds[bi])
		for sample in range(1,unique.size()):
			var start:=a+direction*unique[sample-1]
			var finish:=a+direction*unique[sample]
			if start.distance_to(finish)>STEP*1.1: continue
			for side: float in [-1.0,1.0]:
				var n0:=offset_a.lerp(offset_b,unique[sample-1]/length)*side
				var n1:=offset_a.lerp(offset_b,unique[sample]/length)*side
				var amount_started:=Time.get_ticks_usec()
				var extra_a:=_amount_fast(city,start,n0.normalized(),radius*n0.length(),local_junctions,seg_rects,foreign)
				var extra_b:=_amount_fast(city,finish,n1.normalized(),radius*n1.length(),local_junctions,seg_rects,foreign)
				amount_usec+=Time.get_ticks_usec()-amount_started
				if maxf(extra_a,extra_b)<0.002: continue
				var clip_started:=Time.get_ticks_usec()
				# A miter can lie outside the round capsule at a tight bend.
				# Start the patch inside that capsule; clipping below removes the
				# overlap, leaving no grass slit between the core and the mouth.
				var base_a:=start+n0.normalized()*radius*.9
				var base_b:=finish+n1.normalized()*radius*.9
				var outer_a:=start+n0.normalized()*(radius+extra_a)
				var outer_b:=finish+n1.normalized()*(radius+extra_b)
				var polygon:=PackedVector2Array([base_a,base_b,outer_b,outer_a])
				if Geometry2D.is_polygon_clockwise(polygon): polygon.reverse()
				result.append_array(_clip_patch_fast(city,polygon,core,seg_blockers,seg_bbounds))
				clip_usec+=Time.get_ticks_usec()-clip_started
	var caps_started:=Time.get_ticks_usec()
	result.append_array(_corner_caps(city,points,radius,junctions,core,houses,doors,foreign,blockers))
	stats["corner_caps_ms"]=float(Time.get_ticks_usec()-caps_started)/1000.
	stats["amount_ms"]=float(amount_usec)/1000.0
	stats["clip_ms"]=float(clip_usec)/1000.0
	stats["pieces_before_merge"]=result.size()
	var merge_started:=Time.get_ticks_usec()
	var merged:=_merge_simple(result)
	stats["merge_ms"]=float(Time.get_ticks_usec()-merge_started)/1000.0
	stats["shape_ms"]=float(Time.get_ticks_usec()-shape_started)/1000.0
	return merged

func _clip_patch_fast(city:RefCounted,polygon:PackedVector2Array,core:Array,blockers:Array[PackedVector2Array],bbounds:Array[Rect2])->Array[PackedVector2Array]:
	var result:Array[PackedVector2Array]=[]
	var pieces: Array=[polygon]
	for outline: PackedVector2Array in core:
		if Geometry2D.is_polygon_clockwise(outline): continue
		var next: Array=[]
		for piece: PackedVector2Array in pieces: next.append_array(Geometry2D.clip_polygons(piece,outline))
		pieces=next
	for bi in range(blockers.size()):
		if pieces.is_empty(): break
		var bb: Rect2 = bbounds[bi]
		var next: Array=[]
		for piece: PackedVector2Array in pieces:
			if _bounds(piece).intersects(bb,true): next.append_array(Geometry2D.clip_polygons(piece,blockers[bi]))
			else: next.append(piece)
		pieces=next
	for piece: PackedVector2Array in pieces:
		if Geometry2D.is_polygon_clockwise(piece): continue
		var center:=Vector2.ZERO
		for point: Vector2 in piece: center+=point
		center/=float(piece.size())
		var bound:=0.0
		for point: Vector2 in piece: bound=maxf(bound,center.distance_to(point))
		if float(city.water_clearance(center))<bound*1.005+0.015: continue
		result.append(piece)
	return result

func _amount_fast(city: RefCounted,center: Vector2,normal: Vector2,radius: float,junctions: Array,all_rects: Array,foreign: Array[Dictionary]) -> float:
	var distance:=INF
	for joint: Vector2 in junctions: distance=minf(distance,center.distance_to(joint))
	var extra:=EXTRA*pow(clampf(1.0-distance/REACH,0,1),2.0)
	if extra<=0: return 0.0
	var base:=center+normal*radius
	for rect:Variant in all_rects:extra=minf(extra,Frame.distance(rect,base))
	for segment: Dictionary in foreign:
		var nearest:=Geometry2D.get_closest_point_to_segment(base,segment.a,segment.b)
		extra=minf(extra,maxf(0,base.distance_to(nearest)-float(segment.radius)-0.07))
	extra=minf(extra,maxf(0,float(city.water_clearance(base))-0.04))
	var world: Rect2=city.WORLD_RECT
	extra=minf(extra,maxf(0,minf(minf(base.x-world.position.x,world.end.x-base.x),minf(base.y-world.position.y,world.end.y-base.y))-0.02))
	return maxf(0,extra)

func _clip_patch(city:RefCounted,polygon:PackedVector2Array,core:Array,blockers:Array[PackedVector2Array])->Array[PackedVector2Array]:
	var result:Array[PackedVector2Array]=[]
	var pieces: Array=[polygon]
	# Keep only the added band outside the original core and away from the
	# existing obstacle set. Caps and side ribbons use the same clipping rules.
	for outline: PackedVector2Array in core:
		if Geometry2D.is_polygon_clockwise(outline): continue
		var next: Array=[]
		for piece: PackedVector2Array in pieces: next.append_array(Geometry2D.clip_polygons(piece,outline))
		pieces=next
	for blocker: PackedVector2Array in blockers:
		var next: Array=[]
		for piece: PackedVector2Array in pieces:
			if _bounds(piece).intersects(_bounds(blocker),true): next.append_array(Geometry2D.clip_polygons(piece,blocker))
			else: next.append(piece)
		pieces=next
	for piece: PackedVector2Array in pieces:
		if Geometry2D.is_polygon_clockwise(piece): continue
		# Conservative water rejection applies to the whole tiny convex
		# piece, not just its vertices; analytic river Lipschitz <=1.005.
		var center:=Vector2.ZERO
		for point: Vector2 in piece: center+=point
		center/=float(piece.size())
		var bound:=0.0
		for point: Vector2 in piece: bound=maxf(bound,center.distance_to(point))
		if float(city.water_clearance(center))<bound*1.005+0.015: continue
		result.append(piece)
	return result

func _corner_caps(city:RefCounted,points:Array[Vector2],radius:float,junctions:Array,core:Array,houses:Array,doors:Array,foreign:Array[Dictionary],blockers:Array[PackedVector2Array])->Array[PackedVector2Array]:
	var result:Array[PackedVector2Array]=[]
	for index in range(points.size()):
		if index>0 and index<points.size()-1:
			var incoming:Vector2=(points[index]-points[index-1]).normalized()
			var outgoing:Vector2=(points[index+1]-points[index]).normalized()
			if incoming.dot(outgoing)>cos(PI/12.):continue
		var at:=points[index];var normals:Array[Vector2]=[];var amounts:Array[float]=[]
		# Round the expanded mouth at a real cusp/terminal. The continuous
		# side ribbons alone form a hard tip where the authored brush reverses.
		for side in range(24):
			var normal:=Vector2.from_angle(TAU*float(side)/24.)
			normals.append(normal);amounts.append(_amount(city,at,normal,radius,junctions,houses,doors,foreign))
		for side in range(24):
			var next:=(side+1)%24
			if maxf(amounts[side],amounts[next])<.002:continue
			var a:=normals[side];var b:=normals[next]
			var polygon:=PackedVector2Array([at+a*radius*.9,at+b*radius*.9,at+b*(radius+amounts[next]),at+a*(radius+amounts[side])])
			if Geometry2D.is_polygon_clockwise(polygon):polygon.reverse()
			result.append_array(_clip_patch(city,polygon,core,blockers))
	return result

func _corner_offset(points:Array[Vector2],index:int)->Vector2:
	var incoming:Vector2=(points[index]-points[maxi(0,index-1)]).normalized()
	var outgoing:Vector2=(points[mini(points.size()-1,index+1)]-points[index]).normalized()
	if incoming==Vector2.ZERO:incoming=outgoing
	if outgoing==Vector2.ZERO:outgoing=incoming
	var normal:=Vector2(-outgoing.y,outgoing.x)
	var miter:=Vector2(-(incoming+outgoing).y,(incoming+outgoing).x).normalized()
	if miter==Vector2.ZERO:return normal
	return miter/maxf(.5,miter.dot(normal))

func _merge_simple(polygons: Array[PackedVector2Array]) -> Array[PackedVector2Array]:
	# Positive union only. If a pair creates an island boundary or disconnected
	# components, retain both original positive pieces rather than discarding a
	# hole contour / accidentally XORing the extra surface. Recheck earlier parts
	# after a successful merge so chains collapse independently of piece density.
	var result: Array[PackedVector2Array]=[]
	for polygon: PackedVector2Array in polygons:
		var candidate:=polygon
		var bounds:=_bounds(candidate)
		var index:=0
		while index<result.size():
			if not bounds.intersects(_bounds(result[index]),true):
				index+=1
				continue
			var merged:=Geometry2D.merge_polygons(candidate,result[index])
			if merged.size()!=1 or Geometry2D.is_polygon_clockwise(merged[0]):
				index+=1
				continue
			candidate=merged[0]
			bounds=_bounds(candidate)
			result.remove_at(index)
			index=0
		result.append(candidate)
	return result

func _geometry(road: Dictionary) -> Dictionary:
	var id:=str(road.id)
	var input:=hash([road.points,road.width])
	var cached: Dictionary=_geometry_cache.get(id,{})
	if cached.get("input",-1)==input: return cached
	var points:=_points(road.points)
	var core_key:=hash([points,road.width])
	var core: Array=cached.core if cached.get("core_key",-1)==core_key else _stroke(points,float(road.width)*0.5)
	var result: Dictionary={"input":input,"points":points,"core_key":core_key,"core":core}
	_geometry_cache[id]=result
	return result

func _amount(city: RefCounted,center: Vector2,normal: Vector2,radius: float,junctions: Array,houses: Array,doors: Array,foreign: Array[Dictionary]) -> float:
	var distance:=INF
	for joint: Vector2 in junctions: distance=minf(distance,center.distance_to(joint))
	var extra:=EXTRA*pow(clampf(1.0-distance/REACH,0,1),2.0)
	if extra<=0: return 0.0
	var base:=center+normal*radius
	# min distance is 1-Lipschitz; leaving a 2cm shell prevents an outward
	# band entering the real building or its door approach rectangle.
	for rect:Variant in houses+doors:extra=minf(extra,Frame.distance(rect,base))
	for segment: Dictionary in foreign:
		var nearest:=Geometry2D.get_closest_point_to_segment(base,segment.a,segment.b)
		extra=minf(extra,maxf(0,base.distance_to(nearest)-float(segment.radius)-0.07))
	extra=minf(extra,maxf(0,float(city.water_clearance(base))-0.04))
	var world: Rect2=city.WORLD_RECT
	extra=minf(extra,maxf(0,minf(minf(base.x-world.position.x,world.end.x-base.x),minf(base.y-world.position.y,world.end.y-base.y))-0.02))
	return maxf(0,extra)

func _components(links: Dictionary) -> Dictionary:
	var components:= {}
	for id: String in _ids:
		if components.has(id): continue
		var queue: Array[String]=[id]
		components[id]=id
		while not queue.is_empty():
			var current: String=queue.pop_back()
			for neighbor: String in links[current]:
				if components.has(neighbor): continue
				components[neighbor]=id
				queue.append(neighbor)
	return components

func _rect_distance(point: Vector2,rect: Rect2) -> float:
	return point.distance_to(point.clamp(rect.position,rect.end))

func _rect_less(a:Variant,b:Variant) -> bool:
	a=Frame.bounds(a);b=Frame.bounds(b)
	if a.position.x!=b.position.x: return a.position.x<b.position.x
	if a.position.y!=b.position.y: return a.position.y<b.position.y
	if a.size.x!=b.size.x: return a.size.x<b.size.x
	return a.size.y<b.size.y

func _points(raw: Array) -> Array[Vector2]:return geometry_points(raw)

static func geometry_points(raw: Array) -> Array[Vector2]:
	# One derived centreline for both core clipping and the displayed sweep.
	# Sub-2mm pointer jitter must not introduce a new normal or tiny reversal.
	# The original authored arrays and all graph/undo identities remain intact.
	var ordered:=raw
	if raw.size()>1:
		var first:Vector2=raw[0] if raw[0] is Vector2 else Vector2(raw[0][0],raw[0][1])
		var last:Vector2=raw[-1] if raw[-1] is Vector2 else Vector2(raw[-1][0],raw[-1][1])
		if first.x>last.x or (first.x==last.x and first.y>last.y):ordered=raw.duplicate();ordered.reverse()
	var result: Array[Vector2]=[]
	for value in ordered:
		var point:Vector2=value if value is Vector2 else Vector2(float(value[0]),float(value[1]))
		if not result.is_empty() and result[-1].distance_squared_to(point)<0.000004: continue
		while result.size()>1:
			var a:=result[-1]-result[-2]
			var b:=point-result[-1]
			if a.dot(b)<=0 or absf(a.cross(b))>0.000001*a.length()*b.length(): break
			result.pop_back()
		result.append(point)
	if result.size()>1 and (result[0].x>result[-1].x or (result[0].x==result[-1].x and result[0].y>result[-1].y)): result.reverse()
	return result

func _stroke(points: Array[Vector2],radius: float) -> Array:
	if points.size()<2: return []
	var scaled:=PackedVector2Array()
	for point: Vector2 in points: scaled.append(point*16.0)
	var contours: Array=Geometry2D.offset_polyline(scaled,radius*16.0,Geometry2D.JOIN_ROUND,Geometry2D.END_ROUND)
	for index in range(contours.size()):
		var contour: PackedVector2Array=contours[index]
		for vertex in range(contour.size()): contour[vertex]/=16.0
		contours[index]=contour
	return contours

func _bounds(points: PackedVector2Array) -> Rect2:
	var bounds:=Rect2(points[0],Vector2.ZERO)
	for point: Vector2 in points: bounds=bounds.expand(point)
	return bounds

func _keys(bounds: Rect2) -> Array[Vector2i]:
	var result: Array[Vector2i]=[]
	for z in range(floori(bounds.position.y/BIN),floori(bounds.end.y/BIN)+1):
		for x in range(floori(bounds.position.x/BIN),floori(bounds.end.x/BIN)+1): result.append(Vector2i(x,z))
	return result
