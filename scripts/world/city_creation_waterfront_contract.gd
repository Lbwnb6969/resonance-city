extends RefCounted
## Read-only first waterfront contract: a real, unobstructed public shore face.
const Frame=preload("res://scripts/world/city_creation_house_frame.gd")
const Height=preload("res://scripts/world/city_creation_entry_height.gd")
const Terrain=preload("res://scripts/world/city_creation_terrain.gd")
const Economy=preload("res://scripts/world/city_creation_economy_pause.gd")
const EntryObstacles=preload("res://scripts/world/city_creation_entry_obstacles.gd")
const TeaDeck=preload("res://scripts/world/city_creation_tea_deck_public.gd")
const Approach=preload("res://scripts/world/city_creation_shore_approach.gd")
const SideAccess=preload("res://scripts/world/city_creation_side_shore_access.gd")
const Boundary=preload("res://scripts/world/city_creation_shore_boundary.gd")
const ARCADES := ["venetian_loggia","peristyle"]
const MAX_WATER:=5.2
const HALF_FACE:=.35 # Existing ordinary doorway/public approach width.
const Obstacles=preload("res://scripts/world/city_creation_public_space_obstacles.gd")
const SpatialChunks=preload("res://scripts/world/city_creation_spatial_chunks.gd")

static func capture(city:RefCounted)->Dictionary:
	var cached:Dictionary=city.get_meta("prepared_waterfront_rows",{})
	return cached.duplicate() if not cached.is_empty() else {}

static func history_seed(city:RefCounted)->Dictionary:
	var life=Economy.owner(city)
	return capture(life._network.state) if life!=null and life._network!=null and life._network.state!=null else {}

static func _can_reuse_row(cached_entry:Dictionary,house:Dictionary,member:Dictionary,report:Dictionary,published:Dictionary)->bool:
	if cached_entry.is_empty():return false
	if bool(cached_entry.network_ready)!=bool(report.network_ready):return false
	if bool(cached_entry.connected)!=bool(member.connected) or str(cached_entry.component)!=str(member.component):return false
	if float(cached_entry.water_distance)!=float(member.water_distance) or str(cached_entry.prototype)!=str(member.prototype):return false
	if str(cached_entry.role)!=str(house.get("role","")):return false
	for rid:String in cached_entry.road_comps:
		if published.get(rid,[])!=cached_entry.road_comps[rid]:return false
	return true

static func derive(city:RefCounted,report:Dictionary,water_distance:Callable)->Array:
	var result:Array=[];var geometry:Array=[];var entry_obstacles:RefCounted=null;var route_context:Dictionary={}
	var changes:Dictionary=city.get_meta("_spatial_changes",{})
	var prev_cache:Dictionary=city.get_meta("prepared_waterfront_rows",{})
	var can_cull:bool=not prev_cache.is_empty() and SpatialChunks.can_cull_local_only(changes)
	var dirty:Dictionary=SpatialChunks.build_dirty_region(changes,MAX_WATER+2.6) if can_cull else {}
	var h_bounds:Dictionary=SpatialChunks.house_index(city).bounds
	var published:Dictionary=city._region_network.get("road_components",{}) if report.network_ready else {}
	var next_cache:Dictionary={}
	for house:Dictionary in city.houses:
		var id:String=house.id
		var member:Dictionary=report.houses[id]
		var near_shore: bool = member.water_distance<=MAX_WATER or member.prototype in ARCADES
		if not house.has("tea_deck") and not near_shore:
			continue
		var hb: Rect2 = h_bounds[id]
		if can_cull and prev_cache.has(id) and not SpatialChunks.intersects_dirty(hb,dirty):
			var ce:Dictionary=prev_cache[id]
			if _can_reuse_row(ce,house,member,report,published):
				result.append(ce.row.duplicate(true))
				next_cache[id]=ce
				continue
		var deck:Dictionary=TeaDeck.derive(city,report,house) if house.get("architecture","")==TeaDeck.Deck.ID else {}
		if not deck.is_empty():
			result.append(deck)
			next_cache[id]={"row":deck.duplicate(true),"network_ready":report.network_ready,"connected":member.connected,"component":member.component,"water_distance":member.water_distance,"prototype":member.prototype,"role":str(house.get("role","")),"road_comps":{}}
			continue
		if not near_shore:continue
		if entry_obstacles==null:
			geometry=Obstacles.collect(city)
			entry_obstacles=EntryObstacles.create(geometry)
			route_context.entry_obstacles=entry_obstacles
		var faces:Array=[];var entries:Array=[];var rejected:Array=[];var sources:Array=[house.id]
		for cell:Dictionary in house.cells:
			if int(cell.level)==0 and cell.kind=="room":sources.append(cell.id)
		var local_roads: Array[Dictionary] = []
		var roads_queried := false
		for entry:Dictionary in city.house_entrances(house.id):
			if entry.get("passage",false):continue
			for shore:Dictionary in _shores(city,entry.wall_at):
				var delta:Vector2=shore.bank-Vector2(entry.wall_at);var distance:=delta.length()
				if distance>MAX_WATER or distance<.36 or delta.normalized().dot(Frame.normal(entry))<.72:continue
				var tangent:=Vector2(-delta.y,delta.x).normalized()*HALF_FACE
				var start:Vector2=entry.wall_at+delta.normalized()*.18;var end:Vector2=shore.bank-delta.normalized()*.18
				var box:={"polygon":PackedVector2Array([start-tangent,start+tangent,end+tangent,end-tangent])}
				if entry_obstacles.overlaps(box,house.id) or float(water_distance.call(box))<.05:continue
				if city.water_clearance(shore.wet)>=0. or city.ground_height(shore.wet)>Terrain.WATER_LEVEL+.005:continue
				var face:={"cell_id":entry.cell_id,"wall_at":entry.wall_at,"bank":shore.bank,"wet_at":shore.wet,"water_id":shore.water_id,"water_ids":shore.water_ids,"polygon":box.polygon}
				if not faces.has(face):faces.append(face)
				for wid:String in shore.water_ids:
					if not sources.has(wid):sources.append(wid)
				if not roads_queried:
					local_roads=SpatialChunks.query_roads(city,hb.grow(MAX_WATER+2.5))
					roads_queried=true
				for road:Dictionary in local_roads:
					if entry.active and entry.road_id!=road.id:continue
					for i in range(1,road.points.size()):
						var a:=Vector2(road.points[i-1][0],road.points[i-1][1]);var b:=Vector2(road.points[i][0],road.points[i][1])
						var at:=Geometry2D.get_closest_point_to_segment(entry.at,a,b)
						if at.distance_to(entry.at)>=.82 or not Frame.contains(box,at):continue
						# Clip the real oriented segment, including its endpoint, to this face.
						var patch:=_street_patch(a,b,float(road.width),box.polygon)
						if patch.is_empty() or entry_obstacles.overlaps(patch,house.id) or float(water_distance.call(patch))<.05:continue
						var access:=Height.assess(city,house,entry,at,road,entry_obstacles)
						var shore_access:=Approach.assess(city,at,shore.bank,road,entry_obstacles)
						var ground:bool=shore_access.ok
						var row:={"house_id":house.id,"cell_id":entry.cell_id,"road_id":road.id,"water_id":shore.water_id,"at":entry.at,"street_at":at,"height_access":access,"ground_access":ground,"shore_access":shore_access}
						if not access.ok or access.get("scope","")=="unchanged" or not ground:
							if not rejected.has(row):rejected.append(row)
							continue
						if not entries.has(row):entries.append(row)
						if not sources.has(road.id):sources.append(road.id)
		if entries.is_empty():
			var extra_faces:=SideAccess.faces(city,house,entry_obstacles,water_distance)
			for face:Dictionary in extra_faces:
				if not faces.has(face):faces.append(face)
				for wid:String in face.water_ids:
					if not sources.has(wid):sources.append(wid)
			if report.network_ready and member.connected and not faces.is_empty():
				var side_access:=SideAccess.derive(city,house,member,faces,geometry,water_distance,route_context)
				entries.append_array(side_access.entries);rejected.append_array(side_access.rejected)
				for sid:String in side_access.sources:
					if not sources.has(sid):sources.append(sid)
		var eligible:bool=member.connected and entries.any(func(e):return member.component in published.get(e.road_id,[]))
		var reason:="qualified" if eligible else "network_waiting" if not report.network_ready else "water_missing" if member.water_distance>MAX_WATER else "shore_face_missing" if faces.is_empty() else "entry_support_unverified" if entries.is_empty() and rejected.any(func(e):return e.height_access.get("scope","")=="unchanged") else "ground_access_missing" if entries.is_empty() and rejected.any(func(e):return not e.ground_access) else "height_access_missing" if entries.is_empty() and not rejected.is_empty() else "public_entry_missing"
		sources.sort()
		var out_row:={"kind":"waterfront","stage":"district" if eligible else "cluster" if not faces.is_empty() else "trait","members":[house.id],"source_ids":sources,"component":member.component,"connected":member.connected,"evidence":{"geometry":"public_shore_face","shore_faces":faces,"public_entries":entries,"rejected_entries":rejected,"network":"ready" if report.network_ready else "waiting"},"eligibility":{"district":eligible,"flowing":eligible,"reason":reason}}
		result.append(out_row)
		var rcomps:Dictionary={}
		for e:Dictionary in entries: rcomps[str(e.road_id)]=published.get(str(e.road_id),[]).duplicate()
		next_cache[id]={"row":out_row.duplicate(true),"network_ready":report.network_ready,"connected":member.connected,"component":member.component,"water_distance":member.water_distance,"prototype":member.prototype,"role":str(house.get("role","")),"road_comps":rcomps}
	city.set_meta("prepared_waterfront_rows",next_cache)
	return result

static func _street_patch(a:Vector2,b:Vector2,width:float,face:PackedVector2Array)->Dictionary:
	var length := a.distance_to(b)
	if length<.00001:return {}
	var road:={"center":(a+b)*.5,"half":Vector2(length*.5,width*.5),"angle":-(b-a).angle()}
	var polygons:=Geometry2D.intersect_polygons(Frame.corners(road),face)
	return {"polygon":polygons[0]} if not polygons.is_empty() else {}

static func _open_ground(city:RefCounted,street:Vector2,bank:Vector2,road:Dictionary)->bool:
	return Approach.assess(city,street,bank,road).ok

static func _shores(city:RefCounted,from:Vector2)->Array:
	return Boundary.candidates(city,from)
