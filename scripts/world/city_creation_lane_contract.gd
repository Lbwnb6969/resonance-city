extends RefCounted
## Continuous facing residential walls, measured along real street segments.
## The 2.0–3.2m band is the first narrow-lane fixture, not a city-wide score.
const Frame=preload("res://scripts/world/city_creation_house_frame.gd")
const EntryObstacles=preload("res://scripts/world/city_creation_entry_obstacles.gd")
const EntryHeight=preload("res://scripts/world/city_creation_entry_height.gd")
const SpatialChunks=preload("res://scripts/world/city_creation_spatial_chunks.gd")
const PublicObstacles=preload("res://scripts/world/city_creation_public_space_obstacles.gd")
const Continuity=preload("res://scripts/world/city_creation_lane_continuity.gd")
const MIN_WIDTH:=2.0
const MAX_WIDTH:=3.2
const EPS:=.002
const MAX_APPROACH:=.82 # Same door-to-street bound as Network._build_graph.

static func _can_reuse_segment(cached:Dictionary,road:Dictionary,a:Vector2,b:Vector2,report:Dictionary,published:Array)->bool:
	if cached.is_empty():return false
	if cached.a!=a or cached.b!=b or float(cached.width)!=float(road.width):return false
	if bool(cached.network_ready)!=bool(report.network_ready) or cached.published!=published:return false
	for id:String in cached.member_state:
		if not report.houses.has(id):return false
		var m:Dictionary=report.houses[id]
		var state: Array = cached.member_state[id]
		if state[0]!=bool(m.connected) or state[1]!=str(m.component):return false
	return true

static func derive(city:RefCounted,report:Dictionary,water_distance:Callable,approaches:RefCounted=null,prev_segments:Dictionary={},out_segments:Dictionary={})->Array:
	var stages:Dictionary={"pieces_ms":0.,"rows_ms":0.,"segments_reused":0};var began:=Time.get_ticks_usec()
	var changes:Dictionary=city.get_meta("_spatial_changes",{})
	var can_cull:bool=not prev_segments.is_empty() and SpatialChunks.can_cull_local_only(changes)
	var dirty:Dictionary=SpatialChunks.build_dirty_region(changes,MAX_WIDTH+2.5) if can_cull else {}
	var published_map:Dictionary=city._region_network.get("road_components",{}) if report.network_ready else {}
	var work_items:Array=[]
	var ordered_slots:Array=[]
	for road:Dictionary in city.roads:
		var points:=_straight_runs(road.points)
		var pub:Array=published_map.get(road.id,[])
		for index in range(1,points.size()):
			var a:=points[index-1];var b:=points[index]
			if a.distance_to(b)<EPS:continue
			var seg_key:Array=[str(road.id),index]
			var street_bounds:=Rect2(a,Vector2.ZERO).expand(b).grow(MAX_WIDTH)
			if can_cull and prev_segments.has(seg_key) and not SpatialChunks.intersects_dirty(street_bounds,dirty):
				var ce:Dictionary=prev_segments[seg_key]
				if _can_reuse_segment(ce,road,a,b,report,pub):
					var reused_rows:Array=ce.rows.duplicate(true)
					ordered_slots.append({"reused":true,"rows":reused_rows})
					out_segments[seg_key]=ce
					stages.segments_reused+=1
					continue
			var slot:={"reused":false,"road":road,"index":index,"a":a,"b":b,"seg_key":seg_key,"street_bounds":street_bounds,"pub":pub,"rows":[]}
			ordered_slots.append(slot)
			work_items.append(slot)
	var walls:=EntryObstacles.new();var homes:Dictionary={}
	var walls_exact := EntryObstacles.new()
	var walls_shrunk := EntryObstacles.new()
	var work_houses:Array=city.houses
	if not work_items.is_empty() and can_cull:
		# A street and a crossing can span the town while touching few houses.
		# Only index their neighbors, retaining author order for equal wall hits.
		var nearby := {}
		for slot: Dictionary in work_items:
			for house: Dictionary in SpatialChunks.query_houses(city, slot.street_bounds.grow(2.5)):
				nearby[house.id] = true
		work_houses = city.houses.filter(func(house): return nearby.has(house.id))
	if not work_items.is_empty():
		for house:Dictionary in work_houses:
			for cell:Dictionary in house.cells:
				var box:Variant=Frame.footprint(house,cell)
				walls_exact.add({"shape":box})
				walls_shrunk.add({"shape":Frame.grow(box,-EPS)})
				if house.role!="residential" or int(cell.level)!=0 or cell.kind!="room":continue
				var polygon:=Frame.corners(box)
				var center:=Frame.box_center(box)
				for i in range(polygon.size()):
					var pa:=polygon[i];var pb:=polygon[(i+1)%polygon.size()]
					if pa.distance_to(pb)<EPS:continue
					var wall:={"house_id":house.id,"cell_id":cell.id,"a":pa,"b":pb,"center":center}
					walls.add({"shape":Rect2(pa,Vector2.ZERO).expand(pb),"wall":wall})
			if house.role=="residential" and report.network_ready:
				homes[house.id]={"house":house,"entries":city.house_entrances(house.id)}
	stages.inputs_ms=(Time.get_ticks_usec()-began)/1000.
	var corridor_obstacles:RefCounted=null
	if not work_items.is_empty():
		var seg_began:=Time.get_ticks_usec()
		# Stage A: find piece runs for each work segment (parallelized across segments)
		var seg_runs:Array=[];seg_runs.resize(work_items.size())
		var find_runs_fn:=func(wi:int)->void:
			var slot:Dictionary=work_items[wi]
			seg_runs[wi]=_find_runs(slot.a,slot.b,slot.street_bounds,walls,walls_shrunk,water_distance)
		if work_items.size()>=4:
			var gid1:=WorkerThreadPool.add_group_task(find_runs_fn,work_items.size(),1,true,"LanePieces")
			WorkerThreadPool.wait_for_group_task_completion(gid1)
		else:
			for wi in range(work_items.size()): find_runs_fn.call(wi)
		stages.pieces_ms=(Time.get_ticks_usec()-seg_began)/1000.
		# Stage B: flatten all (segment, run) jobs and evaluate entry proofs in parallel
		var run_jobs:Array=[]
		for wi in range(work_items.size()):
			var slot:Dictionary=work_items[wi]
			var direction:=(Vector2(slot.b)-Vector2(slot.a)).normalized()
			var normal:=Vector2(-direction.y,direction.x)
			for pieces:Array in seg_runs[wi]:
				run_jobs.append({"wi":wi,"slot":slot,"dir":direction,"normal":normal,"pieces":pieces,"row":{}})
		var rows_began:=Time.get_ticks_usec()
		if report.network_ready and not run_jobs.is_empty():
			corridor_obstacles=EntryObstacles.create(PublicObstacles.collect(city))
		var use_parallel:bool=run_jobs.size()>=12
		if use_parallel:
			var local_caches:Array=[];local_caches.resize(run_jobs.size())
			var row_fn:=func(ji:int)->void:
				var job:Dictionary=run_jobs[ji]
				var slot:Dictionary=job.slot
				var local_ap:RefCounted=approaches.fork_worker() if approaches!=null else null
				local_caches[ji]=local_ap
				job.row=_row(city,report,slot.road,int(slot.index),slot.a,job.dir,job.normal,job.pieces,homes,walls_exact,water_distance,corridor_obstacles,local_ap)
			var gid2:=WorkerThreadPool.add_group_task(row_fn,run_jobs.size(),4,true,"LaneRows")
			WorkerThreadPool.wait_for_group_task_completion(gid2)
			if approaches!=null:
				for lc:Variant in local_caches:
					if lc==null:continue
					approaches.hits+=int(lc.hits);approaches.misses+=int(lc.misses);approaches.fallback+=int(lc.fallback)
					approaches.seed.proofs.merge(lc.seed.proofs,true)
		else:
			for job:Dictionary in run_jobs:
				var slot:Dictionary=job.slot
				job.row=_row(city,report,slot.road,int(slot.index),slot.a,job.dir,job.normal,job.pieces,homes,walls_exact,water_distance,corridor_obstacles,approaches)
		for job:Dictionary in run_jobs:
			if not Dictionary(job.row).is_empty(): work_items[int(job.wi)].rows.append(job.row)
		stages.rows_ms=(Time.get_ticks_usec()-rows_began)/1000.
		for slot:Dictionary in work_items:
			var mstate:Dictionary={}
			for row:Dictionary in slot.rows:
				for mid:String in row.members:
					var m:Dictionary=report.houses[mid]
					mstate[mid]=[bool(m.connected),str(m.component)]
			out_segments[slot.seg_key]={"a":slot.a,"b":slot.b,"width":float(slot.road.width),"network_ready":bool(report.network_ready),"published":slot.pub.duplicate(),"member_state":mstate,"rows":slot.rows.duplicate(true)}
	var result:Array=[]
	for slot:Dictionary in ordered_slots:
		result.append_array(slot.rows)
	if approaches!=null:stages["entry_proofs"]={"hits":approaches.hits,"misses":approaches.misses,"fallback":approaches.fallback}
	city.set_meta("lane_contract_prepare_stats",stages)
	return Continuity.join(result,city,report,water_distance)

static func _find_runs(a:Vector2,b:Vector2,street_bounds:Rect2,walls:RefCounted,walls_shrunk:RefCounted,water_distance:Callable)->Array:
	var direction:=(b-a).normalized();var normal:=Vector2(-direction.y,direction.x);var length:=a.distance_to(b)
	var breaks:Array=[0.,length]
	for wall_index:int in walls.candidates(street_bounds):
		var wall:Dictionary=walls.rows[wall_index].wall
		breaks.append(clampf((Vector2(wall.a)-a).dot(direction),0.,length))
		breaks.append(clampf((Vector2(wall.b)-a).dot(direction),0.,length))
	breaks.sort();var runs:Array=[];var run:Array=[]
	for i in range(1,breaks.size()):
		var lo:float=breaks[i-1];var hi:float=breaks[i]
		if hi-lo<EPS:continue
		var piece:=_piece(a,direction,normal,lo,hi,walls,street_bounds,walls_shrunk,water_distance)
		if piece.is_empty():
			if not run.is_empty():runs.append(run);run=[]
		else:run.append(piece)
	if not run.is_empty():runs.append(run)
	return runs

static func _straight_runs(raw:Array)->Array[Vector2]:
	# Ignore extra samples on the exact same straight street; preserve bends,
	# reversals and road identity. This never edits the authored points.
	var points:Array[Vector2]=[]
	for value:Array in raw:
		var at:=Vector2(value[0],value[1])
		if not points.is_empty() and points[-1].distance_to(at)<EPS*.01:continue
		points.append(at)
		while points.size()>=3:
			var a:=points[-3];var b:=points[-2];var c:=points[-1]
			if b.distance_to(Geometry2D.get_closest_point_to_segment(b,a,c))>EPS*.01:break
			points.remove_at(points.size()-2)
	return points

static func _hit(at:Vector2,normal:Vector2,walls:RefCounted,street_bounds:Rect2)->Dictionary:
	var result:={};var nearest:=INF
	var end:=at+normal*MAX_WIDTH
	var indices:Array=walls.candidates(Rect2(at,Vector2.ZERO).expand(end).grow(.0001)).keys()
	indices.sort()
	for index:int in indices:
		if not street_bounds.intersects(walls.envelopes[index],true):continue
		var wall:Dictionary=walls.rows[index].wall
		var point:Variant=Geometry2D.segment_intersects_segment(at,end,wall.a,wall.b)
		if point==null or (at-Vector2(point)).dot(Vector2(point)-Vector2(wall.center))<=0.:continue
		var distance:float=at.distance_to(point)
		if distance<nearest:nearest=distance;result={"at":point,"wall":wall,"distance":distance}
	return result

static func _piece(a:Vector2,direction:Vector2,normal:Vector2,lo:float,hi:float,walls:RefCounted,street_bounds:Rect2,obstacles:RefCounted,water_distance:Callable)->Dictionary:
	var polygon:=PackedVector2Array();var sides:Array=[];var widths:Array=[]
	for offset:float in [lo+EPS*.1,hi-EPS*.1]:
		var at:=a+direction*offset;var left:=_hit(at,normal,walls,street_bounds);var right:=_hit(at,-normal,walls,street_bounds)
		if left.is_empty() or right.is_empty():return {}
		if left.wall.house_id==right.wall.house_id:return {}
		var width:float=left.distance+right.distance
		if width<MIN_WIDTH-EPS or width>MAX_WIDTH+EPS:return {}
		widths.append(width);polygon.append(left.at-normal*EPS);polygon.append(right.at+normal*EPS)
		if sides.is_empty():sides=[left.wall,right.wall]
	var last:=polygon[2];polygon[2]=polygon[3];polygon[3]=last
	var box:={"polygon":polygon}
	if obstacles.overlaps(box):return {}
	if float(water_distance.call(box))<.05:return {}
	return {"lo":lo,"hi":hi,"walls":sides,"polygon":polygon,"widths":widths}

static func _row(city:RefCounted,report:Dictionary,road:Dictionary,index:int,a:Vector2,direction:Vector2,normal:Vector2,pieces:Array,homes:Dictionary,obstacles:RefCounted,water_distance:Callable,corridor_obstacles:RefCounted,approaches:RefCounted)->Dictionary:
	var members:Array=[];var sources:Array=[road.id];var walls:Array=[];var widths:Array=[]
	var wall_owners: Dictionary = {}
	for piece:Dictionary in pieces:
		widths.append_array(piece.widths)
		for wall:Dictionary in piece.walls:
			if not members.has(wall.house_id):members.append(wall.house_id)
			if not sources.has(wall.cell_id):
				sources.append(wall.cell_id);walls.append(wall)
				wall_owners[wall.cell_id]=wall.house_id
	if members.size()<2:return {}
	members.sort();sources.append_array(members);sources.sort()
	var entries:Array=[];var rejected:Array=[];var served:Array=[];var components:Array=[]
	var lo:float=pieces[0].lo;var hi:float=pieces[-1].hi
	for id:String in members:
		var component:String=report.houses[id].component
		if not component.is_empty() and not components.has(component):components.append(component)
		if not report.network_ready:continue
		var house:Dictionary=homes[id].house
		for entry:Dictionary in homes[id].entries:
			if wall_owners.get(entry.cell_id)!=id:continue
			var offset:float=(entry.at-a).dot(direction)
			if offset<lo-EPS or offset>hi+EPS:continue
			var target:=a+direction*offset;var delta:Vector2=target-Vector2(entry.at)
			if delta.length()>=MAX_APPROACH or Frame.normal(entry).dot(target-Vector2(entry.wall_at))<=0.:continue
			if entry.active and entry.road_id!=road.id:continue
			var path:={"center":(target+Vector2(entry.at))*.5,"angle":-delta.angle(),"half":Vector2(maxf(delta.length()*.5,EPS),.35)}
			if obstacles.overlaps(path) or float(water_distance.call(path))<.05:continue
			var access:Dictionary=EntryHeight.assess(city,house,entry,target,road,corridor_obstacles) if approaches==null else approaches.assess(city,house,entry,target,road,corridor_obstacles)
			var record:={"house_id":id,"cell_id":entry.cell_id,"road_id":road.id,"at":entry.at,"street_at":target,"height_access":access}
			if not access.ok:rejected.append(record);continue
			entries.append(record)
			if not served.has(id):served.append(id)
	var connected:bool=report.network_ready and components.size()==1 and members.all(func(id):return report.houses[id].connected)
	var published:Array=city._region_network.get("road_components",{}).get(road.id,[]) if report.network_ready else []
	var eligible:bool=connected and components[0] in published and served.size()==members.size()
	return {"kind":"courtyard","stage":"district" if eligible else "cluster","members":members,"source_ids":sources,"component":components[0] if connected else "","connected":connected,"evidence":{"geometry":"narrow_lane","road_id":road.id,"segment":index-1,"from":a+direction*lo,"to":a+direction*hi,"wall_segments":walls,"width_min":widths.min(),"width_max":widths.max(),"public_entries":entries,"rejected_entries":rejected,"usable_strips":pieces.map(func(p):return p.polygon),"network":"ready" if report.network_ready else "waiting"},"eligibility":{"district":eligible,"warm":false,"reason":"qualified" if eligible else "network_waiting" if not report.network_ready else "height_access_missing" if rejected.any(func(e):return not served.has(e.house_id)) else "public_entry_missing" if served.size()!=members.size() else "street_disconnected"}}
