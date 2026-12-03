extends RefCounted
## Read-only spatial membership. Never writes roles, author districts or receipts.
const Frame=preload("res://scripts/world/city_creation_house_frame.gd")
const Prototype=preload("res://scripts/world/city_creation_prototype_resonance.gd")
const Architecture=preload("res://scripts/world/city_creation_architecture_choice.gd")
const Arcade=preload("res://scripts/world/city_creation_arcade_plan.gd")
const Civic=preload("res://scripts/world/city_creation_neoclassical_civic_plan.gd")
const Ancient=preload("res://scripts/visual/city_creation_ancient_architecture.gd")
const NAMES:={"courtyard":"栖居庭院","waterfront":"水岸市集茶座","artisan":"百工钟楼匠造","civic":"卫城礼乐圣殿"}
const CRAFT:=["sawtooth_atrium","clock_turret","iron_conservatory","twin_gable"]
const CIVIC:=["ionic_stoa","roman_basilica","rotunda","guildhall"]
const ARCADE:=["venetian_loggia","peristyle"]
const GROUP_BIN_SIZE := 6.0
const GROUP_REACH := 3.6
const WATERFRONT_REACH := 5.2

static func waterfront_house(city: RefCounted, house: Dictionary) -> bool:
	if house.role=="garden_cafe": return true
	for cell: Dictionary in house.cells:
		if int(cell.level)==0 and cell.kind=="room" and _water_distance(city,Frame.footprint(house,cell))<=WATERFRONT_REACH: return true
	var arcades: Array = Arcade.for_house(city,house) if city.house_era(house)!="modern_eco" else []
	if not arcades.is_empty(): return true
	# An inferred peristyle requires a courtyard arcade. A selected loggia can
	# qualify through its prototype even before any bays have been recessed.
	return house.get("architecture","")=="venetian_loggia" and _prototype(city,house,arcades) in ARCADE

static func for_city(city:RefCounted)->Dictionary:
	var ready:bool=city._region_network_revision==city.revision
	var key:Array=[city.revision,city._region_network_revision]
	var cached:Dictionary=city.get_meta("functional_zones",{})
	if cached.get("key",[])==key:return cached.value
	var result:={"enabled":city.CreationPolicy.is_free(city),"network_ready":ready,"houses":{},"zones":[],"spaces":[],"space_contracts":{"courtyard":"closed_ring_single_half_and_lane","waterfront":"public_shore_face","artisan":"pending","civic":"pending"}}
	if not result.enabled:return result
	var components:Dictionary=city._region_network.get("house_components",{}) if ready else {}
	var footprints:Dictionary={}
	var footprint_bins:Dictionary={}
	var stages:Dictionary={};var began:=Time.get_ticks_usec()
	var tram_roads: Array[Dictionary] = []
	for road: Dictionary in city.roads:
		if road.get("style", "path") == "tram": tram_roads.append(road)
	var n_houses: int = city.houses.size()
	var h_out: Array = []; h_out.resize(n_houses)
	var h_boxes: Array = []; h_boxes.resize(n_houses)
	var h_fn := func(hi: int) -> void:
		var house: Dictionary = city.houses[hi]
		var id: String = house.id; var boxes: Array = []; var water := INF; var tram: Array = []
		for cell: Dictionary in house.cells:
			if int(cell.level) != 0 or cell.kind != "room": continue
			var box: Variant = Frame.footprint(house, cell); boxes.append(box)
			water = minf(water, _water_distance(city, box))
			for road: Dictionary in tram_roads:
				if city._water_stroke_distance(Frame.center(house, cell), road.points) <= float(road.width) * 0.5 + 2.7 and not tram.has(road.id): tram.append(road.id)
		h_boxes[hi] = boxes
		var landmarks: Array = []
		for landmark: Dictionary in city.placed_landmarks:
			var at := Vector2(landmark.position[0], landmark.position[1])
			if boxes.any(func(box): return Frame.distance(box, at) <= 6.0): landmarks.append(landmark.id)
		var arcades: Array = Arcade._plan(city, house) if city.house_era(house) != "modern_eco" else []
		var prototype: String = _prototype(city, house, arcades); var role: String = house.role
		var reasons: Dictionary = {}
		var arcade: bool = prototype in ARCADE or not arcades.is_empty()
		if role == "residential": reasons.courtyard = ["residential"]
		if water <= WATERFRONT_REACH or arcade or role == "garden_cafe": reasons.waterfront = ["water" if water <= WATERFRONT_REACH else "arcade" if arcade else "authored_cafe"]
		if prototype in CRAFT or role in ["workshop", "clockmaker"] or not tram.is_empty(): reasons.artisan = ["prototype" if prototype in CRAFT else "authored_role" if role in ["workshop", "clockmaker"] else "tram"]
		if prototype in CIVIC or role in ["atelier", "venue", "symphony_hall"] or float(house.get("base_y", 0.0)) >= 1.5 or not landmarks.is_empty(): reasons.civic = ["prototype" if prototype in CIVIC else "authored_role" if role in ["atelier", "venue", "symphony_hall"] else "plateau" if float(house.get("base_y", 0.0)) >= 1.5 else "landmark"]
		if reasons.is_empty(): reasons.courtyard = ["dwelling_form"]
		h_out[hi] = {"id": id, "prototype": prototype, "role": role, "kinds": reasons.keys().map(func(k): return str(k)), "reasons": reasons, "water_distance": water, "base_y": float(house.get("base_y", 0.0)), "tram_roads": tram, "landmarks": landmarks, "connected": components.has(id), "component": str(components.get(id, ""))}
	if n_houses >= 32:
		var hgid := WorkerThreadPool.add_group_task(h_fn, n_houses, 8, true, "FunctionalZoneHouses")
		WorkerThreadPool.wait_for_group_task_completion(hgid)
	else:
		for hi in range(n_houses): h_fn.call(hi)
	for hi in range(n_houses):
		var id := str(city.houses[hi].id)
		var boxes: Array = h_boxes[hi]
		footprints[id] = boxes
		for box: Variant in boxes:
			for tile: Vector2i in _group_tiles(Frame.bounds(box)):
				var bucket: Dictionary = footprint_bins.get_or_add(tile, {})
				bucket[id] = true
		result.houses[id] = h_out[hi]
	stages.houses_ms=(Time.get_ticks_usec()-began)/1000.;began=Time.get_ticks_usec()
	# Separate nearby physical clusters within each street component. Remote
	# houses on one long road don't become a single courtyard by sharing a tag.
	var ids:Array=result.houses.keys();ids.sort()
	var nearby:Dictionary={}
	for kind:String in NAMES:
		var seen:Dictionary={}
		for id:String in ids:
			if seen.has(id) or kind not in result.houses[id].kinds:continue
			var members:Array=[id];seen[id]=true;var cursor:=0
			while cursor<members.size():
				var current:String=members[cursor];cursor+=1
				if not nearby.has(current):
					nearby[current]=_group_candidates(footprints[current],footprint_bins)
				for candidate:String in nearby[current]:
					if seen.has(candidate) or kind not in result.houses[candidate].kinds:continue
					if result.houses[current].component!=result.houses[candidate].component:continue
					if not _adjacent(nearby[current][candidate],footprints[candidate]):continue
					seen[candidate]=true;members.append(candidate)
			members.sort()
			result.zones.append({"id":kind+":"+str(members[0]),"kind":kind,"members":members,"active":result.houses[id].connected,"component":result.houses[id].component})
	stages.groups_ms=(Time.get_ticks_usec()-began)/1000.;began=Time.get_ticks_usec()
	var water_clearance:=func(box):return _contract_water_clearance(city,box)
	# Prime shared read-only heightfield, waterfront plans, obstacles & spatial chunk indices before spawning parallel contracts.
	city.prepare_ground_height()
	preload("res://scripts/world/city_creation_tea_deck_plan.gd").all(city)
	preload("res://scripts/world/city_creation_boathouse_plan.gd").all(city)
	preload("res://scripts/world/city_creation_water_ghat.gd").all(city)
	preload("res://scripts/world/city_creation_public_space_obstacles.gd").collect(city)
	preload("res://scripts/world/city_creation_spatial_chunks.gd").house_index(city)
	preload("res://scripts/world/city_creation_spatial_chunks.gd").road_index(city)
	var waterfront_holder := {"rows": [], "ms": 0.0}
	var extra_holder := {"artisan": [], "civic": [], "landmark": [], "artisan_ms": 0.0, "civic_ms": 0.0, "landmark_ms": 0.0}
	var waterfront_task := WorkerThreadPool.add_task(_derive_waterfront_contract.bind(city, result, water_clearance, waterfront_holder), true, "WaterfrontContract")
	var extra_task := WorkerThreadPool.add_task(_derive_extra_contracts.bind(city, result, water_clearance, extra_holder), true, "ExtraContracts")
	result.spaces=preload("res://scripts/world/city_creation_courtyard_contract.gd").derive(city,result,water_clearance)
	stages["courtyard_contract_ms"]=(Time.get_ticks_usec()-began)/1000.;began=Time.get_ticks_usec()
	WorkerThreadPool.wait_for_task_completion(waterfront_task)
	result.spaces.append_array(waterfront_holder.rows)
	stages["waterfront_contract_ms"]=float(waterfront_holder.ms)
	WorkerThreadPool.wait_for_task_completion(extra_task)
	result.spaces.append_array(extra_holder.artisan)
	stages["artisan_contract_ms"]=float(extra_holder.artisan_ms)
	result.space_contracts.artisan="workshop_forecourt"
	result.spaces.append_array(extra_holder.civic)
	stages["civic_contract_ms"]=float(extra_holder.civic_ms)
	result.space_contracts.civic="cultural_forecourt"
	began=Time.get_ticks_usec()
	result.spaces.append_array(preload("res://scripts/world/city_creation_plaza_loops.gd").spaces(city))
	stages["plaza_loops_ms"]=(Time.get_ticks_usec()-began)/1000.
	result.spaces.append_array(extra_holder.landmark)
	stages["landmark_contract_ms"]=float(extra_holder.landmark_ms)
	result.space_contracts.placed_landmark="landmark_forecourt"
	city.set_meta("functional_zone_prepare_stats",stages)
	city.set_meta("functional_zones",{"key":key,"value":result});return result

static func _derive_waterfront_contract(city: RefCounted, report: Dictionary, water_clearance: Callable, holder: Dictionary) -> void:
	var started := Time.get_ticks_usec()
	holder["rows"] = preload("res://scripts/world/city_creation_waterfront_contract.gd").derive(city, report, water_clearance)
	holder["ms"] = float(Time.get_ticks_usec() - started) / 1000.0

static func _derive_extra_contracts(city: RefCounted, report: Dictionary, water_clearance: Callable, holder: Dictionary) -> void:
	var t0 := Time.get_ticks_usec()
	holder["artisan"] = preload("res://scripts/world/city_creation_artisan_contract.gd").derive(city, report, water_clearance)
	holder["artisan_ms"] = float(Time.get_ticks_usec() - t0) / 1000.0; t0 = Time.get_ticks_usec()
	holder["civic"] = preload("res://scripts/world/city_creation_civic_contract.gd").derive(city, report, water_clearance)
	holder["civic_ms"] = float(Time.get_ticks_usec() - t0) / 1000.0; t0 = Time.get_ticks_usec()
	holder["landmark"] = preload("res://scripts/world/city_creation_landmark_contract.gd").derive(city, report, water_clearance)
	holder["landmark_ms"] = float(Time.get_ticks_usec() - t0) / 1000.0

static func _group_tiles(rect:Rect2)->Array[Vector2i]:
	var result:Array[Vector2i]=[]
	var first:=Vector2i((rect.position/GROUP_BIN_SIZE).floor())
	var last:=Vector2i((rect.end/GROUP_BIN_SIZE).floor())
	for z in range(first.y,last.y+1):
		for x in range(first.x,last.x+1):
			result.append(Vector2i(x,z))
	return result

static func _group_candidates(boxes:Array,bins:Dictionary)->Dictionary:
	var candidates:Dictionary={}
	for box:Variant in boxes:
		var expanded:Variant=Frame.grow(box,GROUP_REACH)
		var found:Dictionary={}
		for tile:Vector2i in _group_tiles(Frame.bounds(expanded)):
			for id:String in bins.get(tile,{}):
				found[id]=true
		for id:String in found:
			var shapes:Array=candidates.get_or_add(id,[])
			shapes.append(expanded)
	# The traversal order is stable even for rotated/folded footprints, where
	# a directional extrusion can make one adjacency test differ from its reverse.
	var ids:Array=candidates.keys();ids.sort()
	var ordered:Dictionary={}
	for id:String in ids:
		ordered[id]=candidates[id]
	return ordered

static func _adjacent(a:Array,b:Array)->bool:
	for first:Variant in a:
		for second:Variant in b:
			if Frame.boxes_overlap(first,second):return true
	return false

static func _prototype(city:RefCounted,house:Dictionary,arcades:Array)->String:
	var selected:String=house.get("architecture","")
	if selected in Architecture.ANCIENT.IDS:return selected if Ancient.active(house,city.house_era(house)) and not Architecture.ANCIENT.massing(city,house).is_empty() else ""
	if selected=="peristyle":return selected if not Civic.terraces(house,arcades).is_empty() else ""
	if selected=="guildhall":return selected if not Civic.guild(city,house).is_empty() else ""
	if not selected.is_empty() and selected in Architecture.choices(city,house):return selected
	return Prototype.prototype(city,house)

static func _water_distance(city:RefCounted,box:Variant)->float:
	var best:=_river_distance(city,box)
	for water:Dictionary in city.waters:
		var distance:=INF;var points:Array=water.points
		for point:Array in points:distance=minf(distance,Frame.distance(box,Vector2(point[0],point[1])))
		for i in range(1,points.size()):
			var a:=Vector2(points[i-1][0],points[i-1][1]);var b:=Vector2(points[i][0],points[i][1])
			if Frame.segment(box,a,b):distance=0.;break
			for corner:Vector2 in Frame.corners(box):distance=minf(distance,corner.distance_to(Geometry2D.get_closest_point_to_segment(corner,a,b)))
		best=minf(best,distance-float(water.width)*.5)
	return best

static func _contract_water_clearance(city:RefCounted,box:Variant)->float:
	# Contracts only ask whether clearance is at least .05m. Outside the
	# analytic river's full x envelope, no edge extremum can fail that test.
	if city.waters.is_empty():
		var bounds:=Frame.bounds(box)
		var reach:float=.52+city.RIVER_HALF_WIDTH+.051
		if bounds.end.x<3.-reach or bounds.position.x>3.+reach:
			return INF
	return _water_distance(city,box)

static func _river_distance(city:RefCounted,box:Variant)->float:
	# Match State.river_x's analytic bank field, including edge-interior extrema.
	# Corner-only queries miss up to 6mm at a meander's turn on a single room.
	var polygon:=Frame.corners(box);var best:=INF
	for i in range(polygon.size()):
		var a:Vector2=polygon[i];var b:Vector2=polygon[(i+1)%polygon.size()];var times:Array=[0.,1.]
		var dz:float=float(b.y)-float(a.y)
		if absf(dz)>.000001:
			var slope:float=(float(b.x)-float(a.x))/dz
			if absf(slope)<=.52*.17:
				var theta:=acos(slope/(.52*.17));var low:=minf(a.y,b.y)*.17;var high:=maxf(a.y,b.y)*.17
				for sign_value:float in [-1.,1.]:
					for n in range(floori((low-sign_value*theta)/TAU),ceili((high-sign_value*theta)/TAU)+1):
						var t:float=((sign_value*theta+TAU*n)/.17-float(a.y))/dz
						if t>0. and t<1.:times.append(t)
		times.sort();var previous:float=a.x-city.river_x(a.y)
		for t:float in times:
			var at:=a.lerp(b,t);var value:float=at.x-city.river_x(at.y)
			if previous*value<=0.:return -city.RIVER_HALF_WIDTH
			best=minf(best,absf(value));previous=value
	return best-city.RIVER_HALF_WIDTH
