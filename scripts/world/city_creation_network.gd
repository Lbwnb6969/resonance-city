extends RefCounted
const Frame=preload("res://scripts/world/city_creation_house_frame.gd")
## Exact street geometry and shortest paths on an isolated data snapshot.
## Thread preparation owns this instance and its State; no SceneTree/Node/RID.
const Frontage := preload("res://scripts/world/city_creation_frontage.gd")
const Passage := preload("res://scripts/world/city_creation_passage.gd")
const State := preload("res://scripts/world/city_creation_state.gd")
const Travel := preload("res://scripts/world/city_creation_travel.gd")
const CafeLayout=preload("res://scripts/world/city_creation_cafe_layout_context.gd")
const PausedHistory=preload("res://scripts/world/city_creation_paused_counter_history.gd")
var prepared_cafe_context:RefCounted=CafeLayout.new()
const NETWORK_BIN_SIZE := 2.0
const ROUTE_CACHE_LIMIT := 1024
const Exterior = preload("res://scripts/world/city_creation_network_exterior.gd")
const RouteSolver = preload("res://scripts/world/city_creation_route_solver.gd")
var state: RefCounted
var graph: Dictionary = {}
var positions: Dictionary = {}
# Exact source-road edges, excluding walk-across-width/door connectors. Rail
# consumers must not mistake the pedestrian graph's short links for tracks.
var road_edges:Dictionary={}
var connected_houses: Dictionary = {}
var selected_entrances: Dictionary = {}
var house_ports: Dictionary = {}
var house_entrances_connected: Dictionary = {}
var door_aprons: Array[Dictionary] = []
var component_of: Dictionary = {}
var _edge_bins: Dictionary = {}
var _wall_bins: Dictionary = {}
var _attachment_cache: Dictionary = {}
var attachment_stats := {"queries":0,"cache_hits":0,"edge_projections":0,"wall_tests":0}
var _route_cache: Dictionary = {}
var _service_routes: Dictionary = {}
var _service_lengths: Dictionary = {}
var _route_cache_entries := 0
var _route_solver := RouteSolver.new()
var prepared_positions: Dictionary = {}
var prepared_street_heights:Dictionary={}
var prepared_home_stops:Dictionary={}
var prepared_exterior: Dictionary = {}
var prepared_travel: RefCounted
var prepared_civic: Variant
var prepared_district_links: Array = []
var prepared_district_link_sig: Variant = null
var travel_prepare_ms := 0.0
var route_counting := false
var route_cache_stats := {"hits":0,"misses":0,"invalid":0}
var prepare_stats: Dictionary = {}
var _roundabout_markers: Array[Dictionary]=[]
var _upper_entries:Dictionary={}
var ghat_seats:Dictionary={}

func _cancelled(snapshot:Dictionary)->bool:
	var ticket:RefCounted=snapshot.get("preparation_ticket")
	if ticket==null or not ticket.cancelled():return false
	prepare_stats["cancelled"]=true
	return true

static func _collect_paused_history(sources: Array, holder: Dictionary) -> void:
	holder["counters"] = PausedHistory.collect(sources, {})


func prepare_from_compiled(compiled: RefCounted, life_input: Dictionary) -> RefCounted:
	var snapshot: Dictionary = life_input.snapshot
	snapshot["compiled_world"] = compiled
	var result := prepare(snapshot, life_input.prior, life_input.actors)
	if not prepare_stats.get("cancelled", false) and state != null:
		compiled.life_signature = preload("res://scripts/world/city_creation_life.gd").compute_signature_for(
			state,
			snapshot.get("cafe_layouts", {}),
			life_input.get("actor_routes", [])
		)
	return result


func prepare(snapshot: Dictionary, prior: Dictionary, actors: Array[Dictionary]) -> RefCounted:
	var started := Time.get_ticks_usec()
	var retained: Array = snapshot.get("paused_counter_sources",[])
	var current_rev := int(snapshot.get("revision", -2))
	var older_retained: Array = []
	var current_retained: Array = []
	for src: Dictionary in retained:
		if int(src.get("world", {}).get("revision", -1)) == current_rev:
			current_retained.append(src)
		else:
			older_retained.append(src)
	var history_task := -1
	var history_holder: Dictionary = {}
	if not older_retained.is_empty():
		# Retained snapshots own their old network identity. Their immutable
		# history may derive alongside the current graph on WorkerThreadPool.
		history_task = WorkerThreadPool.add_task(_collect_paused_history.bind(older_retained, history_holder), false, "PausedHistory")
	_prepare_current(snapshot,prior,actors)
	if history_task >= 0:
		var join_started:=Time.get_ticks_usec()
		WorkerThreadPool.wait_for_task_completion(history_task)
		var counters:Dictionary=history_holder.get("counters",{})
		var join_ms:=(Time.get_ticks_usec()-join_started)/1000.
		if not prepare_stats.get("cancelled",false):
			if not current_retained.is_empty():
				var reuse_started:=Time.get_ticks_usec()
				PausedHistory.merge(counters.counts, PausedHistory.Epoch.baseline(state))
				counters.last_id = retained.back().id
				counters.sources.append({"id":current_retained.back().id,"revision":current_rev,"ms":(Time.get_ticks_usec()-reuse_started)/1000.,"result":{"reused_current":true}})
			PausedHistory.publish(self,counters,join_ms)
	elif not prepare_stats.get("cancelled",false):
		if not older_retained.is_empty():
			var seed:=preload("res://scripts/visual/city_creation_prepared_frontages.gd").capture(state)
			var counters:Dictionary=PausedHistory.collect(older_retained,seed)
			if not current_retained.is_empty():
				var reuse_started:=Time.get_ticks_usec()
				PausedHistory.merge(counters.counts, PausedHistory.Epoch.baseline(state))
				counters.last_id = retained.back().id
				counters.sources.append({"id":current_retained.back().id,"revision":current_rev,"ms":(Time.get_ticks_usec()-reuse_started)/1000.,"result":{"reused_current":true}})
			PausedHistory.publish(self,counters,-1.)
		elif not current_retained.is_empty():
			var reuse_started:=Time.get_ticks_usec()
			var counts:Dictionary=PausedHistory.Epoch.baseline(state)
			var ms:=(Time.get_ticks_usec()-reuse_started)/1000.
			PausedHistory.publish(self,{"sources":[{"id":current_retained.back().id,"revision":current_rev,"ms":ms,"result":{"reused_current":true}}],"work_ms":ms,"last_id":retained.back().id,"counts":counts},0.0)
	prepare_stats["total_ms"]=float(Time.get_ticks_usec()-started)/1000.
	return self

func _prepare_current(snapshot:Dictionary,prior:Dictionary,actors:Array[Dictionary])->void:
	prepare_stats = {}
	if _cancelled(snapshot):return
	var compiled: RefCounted = snapshot.get("compiled_world")
	state = State.new()
	state.revision = int(snapshot.get("revision", 0))
	state.houses.assign(snapshot.houses)
	state.roads.assign(snapshot.roads)
	state.waters.assign(snapshot.waters)
	state.districts.assign(snapshot.get("districts",[]))
	state.musical_links.assign(snapshot.get("musical_links",[]))
	state.terrain_strokes.assign(snapshot.get("terrain_strokes",[]))
	state.placed_landmarks.assign(snapshot.get("placed_landmarks",[]));state.creative_settings=snapshot.get("creative_settings",{}).duplicate(true)
	state.biome_seed=snapshot.get("biome_seed",{}).duplicate()
	state.era_modifiers.assign(snapshot.get("era_modifiers",[]))
	state.plaza_loops.assign(snapshot.get("plaza_loops",[]));state.plants.assign(snapshot.get("plants",[]));state.cozy_progression=snapshot.get("cozy_progression",{}).duplicate(true)
	state.harmony_journey=snapshot.get("harmony_journey",{}).duplicate(true)
	state.terrain_policy=int(snapshot.get("terrain_policy",1))
	state.set_meta("prepared_lane_proofs",snapshot.get("lane_seed",{}))
	state.set_meta("prepared_waterfront_rows",snapshot.get("waterfront_seed",{}))
	if compiled != null:
		state.set_meta("_spatial_changes", compiled.change_set)
		compiled.bind_readonly_core_to(state)
		prepare_stats["shared_compiled_core"] = true
	else:
		if snapshot.has("courtyard_cache"):state._courtyards=snapshot.courtyard_cache
		if snapshot.has("ground_cache"):
			# The request owns this cache; it was copied before starting the thread.
			state._ground_terrain = snapshot.ground_cache
		if snapshot.has("protection_cache"):
			state._terrain_protection = snapshot.protection_cache
		if snapshot.has("road_height_cache"):state._road_heights=snapshot.road_height_cache
	prepared_cafe_context.restore_city(snapshot.get("cafe_context",{}),state)
	state.set_meta("prepared_cafe_context", prepared_cafe_context)
	if compiled == null:
		preload("res://scripts/world/city_creation_arcade_plan.gd").prepare_obstacles(state)
		preload("res://scripts/visual/city_creation_prepared_frontages.gd").prepare(state,snapshot.get("frontage_seed",{}))
	if _cancelled(snapshot):return
	connected_houses = prior
	var stage_started := Time.get_ticks_usec()
	_build_graph(compiled != null)
	preload("res://scripts/visual/city_creation_local_service_cache.gd").reuse_network(self,snapshot.get("network_reuse",{}))
	prepare_stats["graph_ms"] = float(Time.get_ticks_usec()-stage_started)/1000.0
	prepare_stats["terrain_changed_vertices"] = int(state._ground_terrain.stats.get("raw_changed_vertices",0))
	if snapshot.get("connectivity_only",false):return
	if _cancelled(snapshot):return
	stage_started=Time.get_ticks_usec()
	var cafe_entries: Dictionary={}
	for house: Dictionary in state.houses:
		if str(house.get("role",""))!="garden_cafe" or not connected_houses.has(house.id):continue
		# Cafe.sync publishes street entries only for legal furniture layouts.
		# Including a no-space cafe here would make that unchanged live set
		# appear different and repeat every seat route inside the commit.
		if prepared_cafe_context.layout(state,str(house.id)).is_empty():continue
		var at: Vector3=positions[connected_houses[house.id]]
		cafe_entries[str(house.id)]=Vector2(at.x,at.z)
	prepared_cafe_context.warm_seats(state,cafe_entries)
	prepare_stats["cafe_seats_ms"]=(Time.get_ticks_usec()-stage_started)/1000.
	if _cancelled(snapshot):return
	stage_started = Time.get_ticks_usec()
	# Warm only source queries needed by active in-transit actors (and fallback
	# doors only when native CityServiceRoutes trees are unavailable).
	var services: Dictionary = {}
	var service_ports: Dictionary = {}
	var door_order:Dictionary={}
	for id:String in connected_houses:door_order[id]=door_order.size()
	for house: Dictionary in state.houses:
		if str(house.get("role","residential")) == "residential": continue
		services[str(house.id)] = true
		if connected_houses.has(house.id): service_ports[str(connected_houses[house.id])] = true
	var tree_started := Time.get_ticks_usec()
	var native_services := _route_solver.prepare_services(service_ports, positions)
	prepare_stats["service_trees"] = _route_solver.service_index.size()
	prepare_stats["service_tree_ms"] = (Time.get_ticks_usec() - tree_started) / 1000.0
	var origins: Dictionary = {}
	var origin_points: Dictionary = {}
	var cafe_routes:=0
	for actor: Dictionary in actors:
		var point: Vector3 = actor.point
		var pkey := _key(Vector2(point.x,point.z))
		var on_graph_node := graph.has(pkey)
		if native_services and on_graph_node:
			# On-node actors targeting service ports or self resolve in O(1) via
			# CityServiceRoutes; only warm non-service targets if any.
			var extra_targets: Dictionary = {}
			for id: String in actor.targets:
				if door_order.has(id):
					var finish := str(connected_houses[id])
					if finish != pkey and _route_solver.tree_slot(pkey, finish) < 0:
						extra_targets[id] = true
			if extra_targets.is_empty():
				continue
			if not origins.has(pkey):
				origins[pkey] = {}
				origin_points[pkey] = point
			origins[pkey].merge(extra_targets)
			continue
		var targets := services.duplicate()
		for id: String in actor.targets: targets[id] = true
		if not origins.has(pkey):
			origins[pkey] = {}
			origin_points[pkey] = point
		origins[pkey].merge(targets)
	if not native_services:
		for id: String in connected_houses:
			var at := Vector3(positions[connected_houses[id]])+Vector3(0,0.10,0)
			var pkey := _key(Vector2(at.x,at.z))
			if not origins.has(pkey):
				origins[pkey] = {}
				origin_points[pkey] = at
			origins[pkey].merge(services)
			origins[pkey][id] = true
	var exterior_bins: Variant = null
	for pkey: String in origins:
		if _cancelled(snapshot):return
		var point: Vector3 = origin_points[pkey]
		var routes: Dictionary = {}
		var exterior: Dictionary = {}
		var exterior_local_cache: Dictionary = {}
		var target_ids:Array=origins[pkey].keys().filter(func(id):return door_order.has(id))
		target_ids.sort_custom(func(a:String,b:String)->bool:return int(door_order[a])<int(door_order[b]))
		for id:String in target_ids:
			var finish := str(connected_houses[id])
			var route := _route_from_position(point,finish)
			routes[finish] = route
			if route.is_empty():
				if _prepare_cafe_attachment(point,finish,snapshot.get("cafe_layouts",{})):cafe_routes+=1
				else:
					if exterior_bins==null: exterior_bins = Exterior.house_bins(state.houses,connected_houses)
					var candidates: Array = exterior_bins.get(Exterior.tile(Vector2(point.x,point.z)),[])
					exterior[finish] = _exterior_route_from_position(point,finish,candidates,exterior_local_cache)
		prepared_positions[pkey] = routes
		if not exterior.is_empty(): prepared_exterior[pkey] = exterior
	# Only actual service pairs support job selection and homecoming. Two
	# unrelated homes never need an all-pairs route table during an edit.
	prepare_stats["origins_ms"] = float(Time.get_ticks_usec()-stage_started)/1000.0
	prepare_stats["origins_warmed"] = origins.size()
	prepare_stats["cafe_attachments"]=cafe_routes
	stage_started = Time.get_ticks_usec()
	for start: String in ([] if native_services else connected_houses.values()):
		if _cancelled(snapshot):return
		for finish: String in connected_houses.values():
			if start != finish and not service_ports.has(start) and not service_ports.has(finish): continue
			var route:=_route(start,finish)
			if not _service_routes.has(start):_service_routes[start]={}
			_service_routes[start][finish]=route
			if not _service_lengths.has(start):_service_lengths[start]={}
			_service_lengths[start][finish]=_length(route)
	prepare_stats["pairs_ms"] = float(Time.get_ticks_usec()-stage_started)/1000.0
	stage_started=Time.get_ticks_usec()
	_prepare_home_stops(snapshot.get("resident_stops",{}))
	prepare_stats["home_stops_ms"]=float(Time.get_ticks_usec()-stage_started)/1000.
	var travel_started := Time.get_ticks_usec()
	prepared_travel=Travel.new()
	prepared_travel.sync(state)
	travel_prepare_ms=float(Time.get_ticks_usec()-travel_started)/1000.0
	prepare_stats["travel_ms"] = travel_prepare_ms
	if _cancelled(snapshot):return
	stage_started=Time.get_ticks_usec()
	if not actors.is_empty():
		# Actors are held at these exact planar points until publication. When
		# compiled_world is bound, ground height is already prepared and shared.
		if compiled == null:
			state.prepare_ground_height()
		for actor:Dictionary in actors:
			var point:Vector3=actor.point;var at:=Vector2(point.x,point.z)
			if not prepared_street_heights.has(at):prepared_street_heights[at]=state.street_height(at)
	prepare_stats["actor_heights_ms"]=float(Time.get_ticks_usec()-stage_started)/1000.
	if _cancelled(snapshot):return
	preload("res://scripts/world/city_creation_spatial_prepared.gd").prepare(self)
	if _cancelled(snapshot):return
	var dlink_rows: Array = []
	for district: Dictionary in state.districts:
		dlink_rows.append([district.id, district.points, district.width, district.style])
	prepared_district_link_sig = hash([dlink_rows, state.microclimate, preload("res://scripts/world/city_creation_spatial_voice.gd").authored_signature(state)])
	prepared_district_links = preload("res://scripts/world/city_creation_district_links.gd").new().derive(state, self)
	if not state.CreationPolicy.is_free(state):
		stage_started=Time.get_ticks_usec()
		prepared_civic=preload("res://scripts/world/city_creation_civic_supply.gd").derive(state,self,connected_houses)
		prepare_stats["civic_geometry_ms"]=(Time.get_ticks_usec()-stage_started)/1000.
	if _cancelled(snapshot):return
	if snapshot.get("expression_geometry_needed",false):state.set_meta("expression_geometry_prepared",preload("res://scripts/audio/city_creation_expression_geometry.gd").prepare(state))

func _prepare_home_stops(previous:Dictionary)->void:
	var shops:Array[String]=[];var venues:Array[String]=[];var homes:Array[String]=[]
	for house:Dictionary in state.houses:
		var id:=str(house.id);var role:=str(house.get("role","residential"))
		if role=="residential":homes.append(id)
		elif connected_houses.has(id):
			if role=="bakery":shops.append(id)
			elif role in ["venue","symphony_hall"]:venues.append(id)
	for serial in range(homes.size()):
		var home:=homes[serial];var stops:Array[String]=[home]
		if connected_houses.has(home):
			var previous_stops: Array = previous.get(home, [])
			append_reachable_stop(stops, home, shops, serial, previous_stops)
			append_reachable_stop(stops, home, venues, serial, previous_stops)
		prepared_home_stops[home]=stops

func selected_doors_connected(home: String, destination: String) -> bool:
	# All pedestrian edges are bidirectional. Compare the two selected ports,
	# since other doors on the same house may serve isolated streets.
	var start: String = connected_houses.get(home, "")
	var finish: String = connected_houses.get(destination, "")
	return component_of.has(start) and component_of[start] == component_of.get(finish)

func append_reachable_stop(stops: Array[String], home: String, candidates: Array[String], serial: int, previous_stops: Array) -> void:
	# Keep an existing legal visit even when deleting another home shifts serials.
	for candidate: String in previous_stops:
		if candidates.has(candidate) and selected_doors_connected(home, candidate):
			stops.append(candidate)
			return
	for offset in range(candidates.size()):
		var candidate := candidates[(serial + offset) % candidates.size()]
		if selected_doors_connected(home, candidate):
			stops.append(candidate)
			return

func _prepare_cafe_attachment(point:Vector3,finish:String,layouts:Dictionary)->bool:
	# Preserve Cafe.street_attachment's order and exact planar route. The
	# joined context is adopted before residents resume; live heights are
	# applied by the original cafe code after terrain publication.
	var planar:=Vector2(point.x,point.z)
	for id:String in layouts:
		if layouts[id].is_empty() or planar.distance_to(layouts[id].center)>2.4 or not connected_houses.has(id):continue
		var continuation:=_route(str(connected_houses[id]),finish)
		if continuation.is_empty():continue
		var door:Vector3=positions[connected_houses[id]]
		if not prepared_cafe_context.route(state,id,planar,Vector2(door.x,door.z)).is_empty():return true
	return false

func _key(p: Vector2) -> String:
	return "%d,%d" % [roundi(p.x*1000.0),roundi(p.y*1000.0)]

func _build_graph(shared_core: bool = false) -> void:
	_roundabout_markers=State.Roundabouts.all(state.roads)
	var ground_started := Time.get_ticks_usec()
	if not shared_core:
		# Navigation only needs the raw sculpt field and road profiles. The full
		# protected field is prepared and published by the owning State/render
		# pipeline; rebuilding it here duplicated 37k samples on every edit.
		state._prepare_raw_height()
		state._road_heights.prepare(state)
	_upper_entries.clear()
	for house:Dictionary in state.houses:
		if house.cells.size() <= 1 and absf(float(house.get("base_y", 0.0))) < 0.05:
			continue
		var upper := preload("res://scripts/world/city_creation_upper_stoop.gd").entries(state,house,true)
		if not upper.is_empty():
			_upper_entries[str(house.id)] = upper
	prepare_stats["road_profiles"]=state._road_heights.stats.duplicate()
	prepare_stats["ground_ms"] = 0.0 if shared_core else float(Time.get_ticks_usec()-ground_started)/1000.0
	var prior := connected_houses.duplicate()
	graph.clear()
	road_edges.clear()
	positions.clear()
	connected_houses.clear()
	selected_entrances.clear()
	house_ports.clear()
	house_entrances_connected.clear()
	door_aprons.clear()
	_route_cache.clear()
	_service_routes.clear()
	_service_lengths.clear()
	_route_cache_entries = 0
	prepared_positions.clear()
	prepared_street_heights.clear()
	prepared_home_stops.clear()
	prepared_exterior.clear()
	component_of.clear()
	_edge_bins.clear()
	_wall_bins.clear()
	_attachment_cache.clear()
	attachment_stats = {"queries":0,"cache_hits":0,"edge_projections":0,"wall_tests":0}
	var ports: Dictionary = {}
	var door_links: Array[Dictionary] = []
	var segments: Array[Dictionary] = []
	for road: Dictionary in State.Roundabouts.routing_roads(state.roads):
		for i in range(1, road.points.size()):
			var a := Vector2(road.points[i-1][0],road.points[i-1][1])
			var b := Vector2(road.points[i][0],road.points[i][1])
			if a.distance_to(b) < 0.001: continue
			segments.append({"a":a,"b":b,"splits":[a,b],"width":float(road.width),"road_id":str(road.id)})
	var connectors: Array[Dictionary] = []
	var bins: Dictionary = {}
	for i in range(segments.size()):
		var segment_bounds := Rect2(Vector2(segments[i].a),Vector2.ZERO).expand(segments[i].b).grow(float(segments[i].width)*0.5)
		var candidates: Dictionary = {}
		var first_bin := Vector2i(floori(segment_bounds.position.x/NETWORK_BIN_SIZE),floori(segment_bounds.position.y/NETWORK_BIN_SIZE))
		var last_bin := Vector2i(floori(segment_bounds.end.x/NETWORK_BIN_SIZE),floori(segment_bounds.end.y/NETWORK_BIN_SIZE))
		for x in range(first_bin.x,last_bin.x+1):
			for z in range(first_bin.y,last_bin.y+1):
				var bin := Vector2i(x,z)
				for index: int in bins.get(bin,[]): candidates[index]=true
				if not bins.has(bin): bins[bin]=[]
				bins[bin].append(i)
		# Only discard spatially impossible pairs. Keep the original i/j order,
		# exact centre intersections, endpoint-width tests and connector order.
		var ordered_candidates: Array = candidates.keys()
		ordered_candidates.sort()
		for j: int in ordered_candidates:
			var intersection: Variant = Geometry2D.segment_intersects_segment(segments[i].a,segments[i].b,segments[j].a,segments[j].b)
			if intersection != null:
				segments[i].splits.append(intersection)
				segments[j].splits.append(intersection)
			# A free stroke can start anywhere on the physical street strip.
			# Split collinear overlaps and connect nearby centres within the width.
			for pair: Array in [[i,j],[j,i]]:
				var first: Dictionary = segments[int(pair[0])]
				var second: Dictionary = segments[int(pair[1])]
				for endpoint: Vector2 in [first.a,first.b]:
					var nearest := Geometry2D.get_closest_point_to_segment(endpoint,second.a,second.b)
					if endpoint.distance_to(nearest) > minf(float(first.width),float(second.width))*0.5: continue
					if _crosses_island(endpoint,nearest): continue
					second.splits.append(nearest)
					connectors.append({"a":endpoint,"b":nearest,"splits":[endpoint,nearest]})
	var raw_segment_count := segments.size()
	segments.append_array(connectors)
	# Entrances use exactly the same segment list and original tie order, but
	# need not project onto thousands of distant or duplicate join segments.
	for index in range(raw_segment_count,segments.size()):
		var bounds := Rect2(Vector2(segments[index].a),Vector2.ZERO).expand(segments[index].b)
		for x in range(floori(bounds.position.x/NETWORK_BIN_SIZE),floori(bounds.end.x/NETWORK_BIN_SIZE)+1):
			for z in range(floori(bounds.position.y/NETWORK_BIN_SIZE),floori(bounds.end.y/NETWORK_BIN_SIZE)+1):
				var bin := Vector2i(x,z)
				if not bins.has(bin): bins[bin]=[]
				bins[bin].append(index)
	for house: Dictionary in state.houses:
		var candidates: Array[Dictionary] = []
		var upper: Array = _upper_entries.get(str(house.id), [])
		var entries:Array=state.house_entrances(str(house.id))+upper
		for entrance: Dictionary in entries:
			var best_distance := 0.82
			var best_segment := -1
			var best := Vector2.ZERO
			var used_apron := false
			var nearby: Dictionary = {}
			var at: Vector2 = entrance.at
			var wall_at: Vector2 = entrance.wall_at
			var normal: Vector2 = Frame.normal(entrance)
			var search_r := Frontage.APRON_REACH if not entrance.get("upper_stoop", false) else 0.82
			for x in range(floori((at.x-search_r)/NETWORK_BIN_SIZE),floori((at.x+search_r)/NETWORK_BIN_SIZE)+1):
				for z in range(floori((at.y-search_r)/NETWORK_BIN_SIZE),floori((at.y+search_r)/NETWORK_BIN_SIZE)+1):
					for index: int in bins.get(Vector2i(x,z),[]): nearby[index]=true
			var nearby_indices: Array = nearby.keys()
			nearby_indices.sort()
			for index: int in nearby_indices:
				if entrance.active and str(segments[index].get("road_id",""))!=str(entrance.road_id): continue
				var nearest := Geometry2D.get_closest_point_to_segment(entrance.at,segments[index].a,segments[index].b)
				var distance := nearest.distance_to(entrance.at)
				if distance < best_distance:
					best_distance=distance
					best_segment=index
					best=nearest
			# Flexible forward-facing door apron (0.82m .. 1.85m straight ahead, narrow lateral band)
			if best_segment < 0 and not entrance.get("upper_stoop", false):
				var apron_best_d := Frontage.APRON_REACH
				for index: int in nearby_indices:
					var seg: Dictionary = segments[index]
					var probe := wall_at + normal * 0.95
					var nearest := Geometry2D.get_closest_point_to_segment(probe, seg.a, seg.b)
					var delta := nearest - wall_at
					var outward := delta.dot(normal)
					var lateral := absf(delta.cross(normal))
					if outward < 0.35 or outward > Frontage.APRON_REACH or lateral > Frontage.APRON_LATERAL:
						continue
					if state.water_clearance(wall_at.lerp(nearest, 0.5)) <= 0.14:
						continue
					var sill_y := float(house.get("base_y", 0.0))
					if absf(_navigation_height(nearest) - sill_y) > 0.65:
						continue
					if outward < apron_best_d:
						apron_best_d = outward
						best_distance = nearest.distance_to(at)
						best_segment = index
						best = nearest
						used_apron = true
			if best_segment<0: continue
			if not entrance.get("upper_stoop",false) and upper.any(func(e):return e.road_id==segments[best_segment].get("road_id","")):continue
			segments[best_segment].splits.append(best)
			# A side porch has a real outside walking leg, never a house-internal
			# connector between otherwise disconnected roads.
			var target: Vector2 = entrance.at if (used_apron or entrance.get("authored", false) or (entrance.active and (entrance.side!=Vector2i(0,1) or Frame.transformed(house)))) else best
			if entrance.get("upper_stoop",false):target=entrance.wall_at+entrance.outward*.12
			if target.distance_to(best)>0.0005:
				var splits:Array=[best,target]
				if entrance.get("upper_stoop",false):
					for step in range(1,int(entrance.count)):splits.append(target.lerp(best,float(step)/int(entrance.count)))
				door_links.append({"a":best,"b":target,"splits":splits})
			if used_apron or wall_at.distance_to(best) >= 0.95:
				door_aprons.append({
					"house_id": str(house.id),
					"wall_at": wall_at,
					"road_at": best,
					"normal": normal,
					"road_id": str(segments[best_segment].get("road_id", "")),
					"distance": wall_at.distance_to(best),
				})
			candidates.append({"key":_key(target),"entrance":entrance,"distance":best_distance,"apron":used_apron})
		ports[str(house.id)]=candidates
	segments.append_array(door_links)
	var height_positions: Dictionary = {}
	for segment: Dictionary in segments:
		var unique: Dictionary = {}
		for point: Vector2 in segment.splits: unique[point]=true
		var splits: Array = unique.keys()
		splits.sort_custom(func(a: Vector2,b: Vector2) -> bool: return a.distance_squared_to(segment.a) < b.distance_squared_to(segment.a))
		for i in range(1,splits.size()):
			var a: Vector2 = splits[i-1]
			var b: Vector2 = splits[i]
			if a.distance_to(b) < 0.0005: continue
			var ka := _key(a)
			var kb := _key(b)
			if not height_positions.has(a): height_positions[a]=Vector3(a.x,_navigation_height(a),a.y)
			if not height_positions.has(b): height_positions[b]=Vector3(b.x,_navigation_height(b),b.y)
			positions[ka] = height_positions[a]
			positions[kb] = height_positions[b]
			if not graph.has(ka): graph[ka] = {}
			if not graph.has(kb): graph[kb] = {}
			graph[ka][kb] = a.distance_to(b)
			graph[kb][ka] = a.distance_to(b)
			if segment.has("road_id") and ka!=kb:
				for pair:Array in [[ka,kb],[kb,ka]]:
					if not road_edges.has(pair[0]):road_edges[pair[0]]={}
					if not road_edges[pair[0]].has(pair[1]):road_edges[pair[0]][pair[1]]=[]
					var owners:Array=road_edges[pair[0]][pair[1]]
					if str(segment.road_id) not in owners:owners.append(str(segment.road_id))

	var components: Dictionary = {}
	var component_sizes: Dictionary = {}
	var component_houses: Dictionary = {}
	for start: String in graph:
		if components.has(start): continue
		var queue: Array[String]=[start]
		var size := 0
		while not queue.is_empty():
			var current: String=queue.pop_back()
			if components.has(current): continue
			components[current]=start
			size+=1
			for neighbor: String in graph[current]:
				if not components.has(neighbor): queue.append(neighbor)
		component_sizes[start]=size
		component_houses[start]={}
	for house_id: String in ports:
		for port: Dictionary in ports[house_id]:
			if components.has(port.key): component_houses[components[port.key]][house_id]=true
	for house_id: String in ports:
		var best: Dictionary={}
		var best_score := -INF
		var valid_keys: Array[String] = []
		var valid_entries: Array[Dictionary] = []
		for port: Dictionary in ports[house_id]:
			if not components.has(port.key): continue
			if not (str(port.key) in valid_keys):
				valid_keys.append(str(port.key))
				valid_entries.append(port.entrance)
			var component: String=components[port.key]
			# Prefer a component serving the neighborhood. Keep the existing door
			# inside that component so an added secondary porch cannot teleport
			# a baker or reset a completed visit at the surviving old entrance.
			var score: float=component_houses[component].size()*100000+component_sizes[component]*100
			if bool(port.entrance.get("primary", false)): score += 75
			if str(prior.get(house_id,""))==str(port.key): score+=50
			if port.entrance.side==Vector2i(0,1): score+=10
			score-=float(port.distance)
			if score>best_score:
				best_score=score
				best=port
		if not best.is_empty():
			connected_houses[house_id]=best.key
			selected_entrances[house_id]=best.entrance
			house_ports[house_id]=valid_keys
			house_entrances_connected[house_id]=valid_entries
	component_of = components
	preload("res://scripts/world/city_creation_ghat_network.gd").attach(self)
	preload("res://scripts/world/city_creation_plaza_pergola_network.gd").attach(self)
	_build_attachment_index()

func _build_attachment_index() -> void:
	_route_solver.build(graph,positions)
	_route_cache.clear();_route_cache_entries=0;_service_routes.clear();_service_lengths.clear()
	# Preserve graph edge order so equal-distance attachment ties retain their
	# original route choice. Each segment is indexed across its full extent.
	_edge_bins.clear()
	_wall_bins.clear()
	_attachment_cache.clear()
	for start: String in graph:
		var a: Vector3 = positions[start]
		for end: String in graph[start]:
			if start > end: continue
			var b: Vector3 = positions[end]
			var pa := Vector2(a.x,a.z)
			var pb := Vector2(b.x,b.z)
			var bounds := Rect2(pa,Vector2.ZERO).expand(pb).grow(0.900001)
			var edge := {"start":start,"end":end,"a":pa,"b":pb,"component":str(component_of[start])}
			for x in range(floori(bounds.position.x/NETWORK_BIN_SIZE),floori(bounds.end.x/NETWORK_BIN_SIZE)+1):
				for z in range(floori(bounds.position.y/NETWORK_BIN_SIZE),floori(bounds.end.y/NETWORK_BIN_SIZE)+1):
					var bin := Vector2i(x,z)
					if not _edge_bins.has(bin): _edge_bins[bin]=[]
					_edge_bins[bin].append(edge)
	for house: Dictionary in state.houses:
		var passages: Array[Dictionary] = state.house_passages(str(house.id))
		for cell: Dictionary in house.cells:
			if int(cell.level)!=0: continue
			var bounds := Rect2(Passage.center(house,cell)-Vector2.ONE*0.89,Vector2.ONE*1.78)
			var wall := {"house":house,"cell":cell,"passages":passages}
			for x in range(floori(bounds.position.x/NETWORK_BIN_SIZE),floori(bounds.end.x/NETWORK_BIN_SIZE)+1):
				for z in range(floori(bounds.position.y/NETWORK_BIN_SIZE),floori(bounds.end.y/NETWORK_BIN_SIZE)+1):
					var bin := Vector2i(x,z)
					if not _wall_bins.has(bin): _wall_bins[bin]=[]
					_wall_bins[bin].append(wall)

func _route(start: String, finish: String) -> Array[Vector3]:
	var result: Array[Vector3] = []
	if not graph.has(start) or not graph.has(finish):
		if route_counting: route_cache_stats.invalid+=1
		return result
	if component_of.get(start,"") != component_of.get(finish,""):
		return result
	var slot := _route_solver.tree_slot(start, finish)
	if slot >= 0 or start == finish:
		if route_counting: route_cache_stats.hits += 1
		if start == finish:
			result.append(positions[start] + Vector3.UP * 0.1)
		else:
			for id in _route_solver.service_path(slot, start, finish):
				result.append(positions[_route_solver.keys[id]] + Vector3.UP * 0.1)
		return result
	# These exact home/service pairs were prepared for this graph. Keep them
	# independently of the bounded cache of transient street attachments: a
	# large town can need more than 1024 service pairs during publication.
	var prepared:Dictionary=_service_routes.get(start,{})
	if prepared.has(finish):
		if route_counting:route_cache_stats.hits+=1
		result.assign(prepared[finish])
		return result
	var destinations: Dictionary = _route_cache.get(start,{})
	if destinations.has(finish):
		if route_counting: route_cache_stats.hits+=1
		result.assign(destinations[finish])
		return result
	if route_counting: route_cache_stats.misses+=1
	# Native priority queue; edge costs still come from this exact graph.
	# Replanning can choose another equal-length legal street. Existing walking
	# routes and saved positions remain owned by Life's journey state machine.
	for id: int in _route_solver.get_id_path(_route_solver.ids[start],_route_solver.ids[finish]):
		result.append(positions[_route_solver.keys[id]]+Vector3(0,0.10,0))
	if _route_cache_entries >= ROUTE_CACHE_LIMIT:
		_route_cache.clear()
		_route_cache_entries = 0
		destinations = {}
	destinations[finish] = result.duplicate()
	_route_cache[start] = destinations
	_route_cache_entries += 1
	return result

func _length(route:Array[Vector3])->float:
	if route.is_empty():return INF
	var distance:=0.
	for i in range(1,route.size()):distance+=route[i-1].distance_to(route[i])
	return distance

func route_length(start:String,finish:String)->float:
	if not graph.has(start) or not graph.has(finish) or component_of.get(start,"")!=component_of.get(finish,""):return INF
	var slot := _route_solver.tree_slot(start, finish)
	if slot >= 0: return _route_solver.walking_length(slot, start, finish)
	if _service_routes.get(start,{}).has(finish):return float(_service_lengths[start][finish])
	return _length(_route(start,finish))

func route_between_houses(from_house_id: String, to_house_id: String) -> Array[Vector3]:
	var starts: Array = house_ports.get(from_house_id, [connected_houses.get(from_house_id, "")])
	return _route_to_house(starts, to_house_id)

func route_from_door(start: String, to_house_id: String) -> Array[Vector3]:
	return _route_to_house([start], to_house_id)

func _route_to_house(starts: Array, to_house_id: String) -> Array[Vector3]:
	var ends: Array = house_ports.get(to_house_id, [connected_houses.get(to_house_id, "")])
	if starts.size() == 1 and ends.size() == 1:
		return _route(starts[0], ends[0])
	var best_start := ""
	var best_end := ""
	var best_len := INF
	for start: String in starts:
		for finish: String in ends:
			var distance := route_length(start, finish)
			if distance < best_len:
				best_len = distance
				best_start = start
				best_end = finish
	return [] if best_start.is_empty() else _route(best_start, best_end)

func door_at(house_id: String, point: Vector3, selected_only := false) -> String:
	var selected: String = connected_houses.get(house_id, "")
	if not component_of.has(selected): return ""
	var ports: Array = [selected] if selected_only else house_ports.get(house_id, [selected])
	var nearest := ""
	var best := INF
	for port: String in ports:
		if component_of[port] != component_of[selected]: continue
		var at: Vector3 = positions[port] + Vector3.UP * 0.1
		var distance := point.distance_to(at)
		if distance <= 0.15 and distance < best:
			best = distance
			nearest = port
	return nearest

func route_length_between_houses(from_house_id: String, to_house_id: String) -> float:
	var route := route_between_houses(from_house_id, to_house_id)
	return _length(route)

func _attachments_for_planar(planar: Vector2) -> Dictionary:
	attachment_stats.queries += 1
	var pkey := _key(planar)
	if _attachment_cache.has(pkey):
		attachment_stats.cache_hits += 1
		return _attachment_cache[pkey]
	var bin := Vector2i(floori(planar.x/NETWORK_BIN_SIZE),floori(planar.y/NETWORK_BIN_SIZE))
	var by_component: Dictionary = {}
	var best_distances: Dictionary = {}
	for edge: Dictionary in _edge_bins.get(bin,[]):
		attachment_stats.edge_projections += 1
		var projected := Geometry2D.get_closest_point_to_segment(planar,edge.a,edge.b)
		var distance := planar.distance_squared_to(projected)
		var component: String = edge.component
		var best_distance: float = best_distances.get(component,INF)
		if distance > 0.81 or distance > best_distance + 0.000001: continue
		if _attachment_crosses_wall(planar,projected): continue
		if distance < best_distance - 0.000001:
			by_component[component] = []
		# Keep the original tolerance and scan order, including near-equal ties.
		best_distances[component] = distance
		if not by_component.has(component): by_component[component] = []
		by_component[component].append({"start":edge.start,"end":edge.end,
			"projection":Vector3(projected.x,_navigation_height(projected)+0.10,projected.y)})
	_attachment_cache[pkey] = by_component
	return by_component

func _route_from_position(point: Vector3, finish: String) -> Array[Vector3]:
	var best: Array[Vector3] = []
	if not graph.has(finish): return best
	var component := str(component_of.get(finish,""))
	if component.is_empty(): return best
	var planar := Vector2(point.x, point.z)
	var pkey := _key(planar)
	if graph.has(pkey) and str(component_of.get(pkey, "")) == component:
		var direct := _route(pkey, finish)
		if not direct.is_empty():
			direct.push_front(Vector3(positions[pkey]) + Vector3(0, 0.10, 0))
			return direct
	var by_component := _attachments_for_planar(planar)
	var best_length := INF
	var best_endpoint := ""
	var best_projection := Vector3.ZERO
	var use_fast_len := false
	for attachment: Dictionary in by_component.get(component,[]):
		var projection: Vector3 = attachment.projection
		for endpoint: String in [str(attachment.start),str(attachment.end)]:
			var slot := _route_solver.tree_slot(endpoint, finish)
			if slot >= 0 or endpoint == finish:
				var end_pos: Vector3 = Vector3(positions[endpoint]) + Vector3(0, 0.10, 0)
				var tail_len: float = 0.0 if endpoint == finish else _route_solver.walking_length(slot, endpoint, finish)
				if is_inf(tail_len):
					continue
				var length := projection.distance_to(end_pos) + tail_len
				if length < best_length:
					best_length = length
					best_endpoint = endpoint
					best_projection = projection
					use_fast_len = true
				continue
			var candidate := _route(endpoint,finish)
			if candidate.is_empty(): continue
			var length := projection.distance_to(candidate[0])
			for i in range(1,candidate.size()): length += candidate[i-1].distance_to(candidate[i])
			if length < best_length:
				best_length = length
				best = candidate
				best.push_front(projection)
				use_fast_len = false
	if use_fast_len and not best_endpoint.is_empty():
		best = _route(best_endpoint, finish)
		if not best.is_empty():
			best.push_front(best_projection)
	return best

func _exterior_route_from_position(point: Vector3, finish: String, candidates: Variant=null, local_cache: Dictionary={}) -> Array[Vector3]:
	var planar := Vector2(point.x,point.z)
	var best: Array[Vector3] = []
	var best_length := INF
	if component_of.has(finish):
		# This walking prefix stays outside one building. It does not add an
		# edge to the street graph or connect two house doors globally.
		for house: Dictionary in (state.houses if candidates==null else candidates):
			var house_id := str(house.id)
			var port: String = connected_houses.get(house_id, "")
			if component_of.get(port) != component_of[finish]: continue
			var target: Vector3=positions[port]
			var local_3d: Array[Vector3]
			if local_cache.has(house_id):
				local_3d = local_cache[house_id]
			else:
				var local: Array[Vector2]=Frontage.exterior_route(house,planar,Vector2(target.x,target.z),state)
				local_3d = []
				for at: Vector2 in local:
					local_3d.append(Vector3(at.x,_navigation_height(at)+0.10,at.y))
				local_cache[house_id] = local_3d
			if local_3d.is_empty(): continue
			var continuation := _route(port,finish)
			if continuation.is_empty(): continue
			var candidate: Array[Vector3]=local_3d.duplicate()
			candidate.append_array(continuation)
			var length := 0.0
			for index in range(1,candidate.size()): length+=candidate[index-1].distance_to(candidate[index])
			if length<best_length:
				best_length=length
				best=candidate
	return best

func _navigation_height(at: Vector2) -> float:
	var ghat_y:float=preload("res://scripts/world/city_creation_ghat_network.gd").height(self,at)
	if not is_nan(ghat_y):return ghat_y
	for house_id: String in _upper_entries:
		for entry: Dictionary in _upper_entries[house_id]:
			var y:=preload("res://scripts/world/city_creation_upper_stoop.gd").height(entry,at)
			if is_finite(y):return y
	if state.TerrainPolicy.enabled(state):return state.street_height(at)
	for marker: Dictionary in _roundabout_markers:
		if at.distance_to(marker.center)<=marker.radius: return state._ground_terrain.raw_height_at(marker.center)+.075
	var clearance: float = state.water_clearance(at)
	var legacy: float = 0.055+0.185*(1.0-smoothstep(-0.05,0.65,clearance))
	return state._road_heights.height_at(at,maxf(state._ground_terrain.raw_height_at(at)+0.075,legacy))

func _attachment_crosses_wall(a: Vector2,b: Vector2) -> bool:
	if state.PlacedLandmarks.stroke_conflicts(state,[[a.x,a.y],[b.x,b.y]],.14):return true
	if _crosses_island(a,b): return true
	var bounds := Rect2(a,Vector2.ZERO).expand(b)
	var seen: Dictionary = {}
	for x in range(floori(bounds.position.x/NETWORK_BIN_SIZE),floori(bounds.end.x/NETWORK_BIN_SIZE)+1):
		for z in range(floori(bounds.position.y/NETWORK_BIN_SIZE),floori(bounds.end.y/NETWORK_BIN_SIZE)+1):
			for wall: Dictionary in _wall_bins.get(Vector2i(x,z),[]):
				var id := str(wall.house.id)+"|"+str(wall.cell.id)
				if seen.has(id): continue
				seen[id] = true
				attachment_stats.wall_tests += 1
				if Passage.segment_blocked(wall.house,wall.cell,a,b,wall.passages): return true
	return false

func _crosses_island(a: Vector2,b: Vector2) -> bool:
	for marker: Dictionary in _roundabout_markers:
		if Geometry2D.get_closest_point_to_segment(marker.center,a,b).distance_to(marker.center)<State.Roundabouts.INNER_RADIUS+.04: return true
	return false
