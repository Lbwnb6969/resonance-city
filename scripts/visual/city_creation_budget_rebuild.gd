extends RefCounted
const Frame=preload("res://scripts/world/city_creation_house_frame.gd")
## A single CPU worker and one replaceable latest request. GPU resources and
## nodes are created only by poll(), on the main thread, in a hidden staging
## hierarchy. A superseded job never writes a visible root or geometry cache.
const State = preload("res://scripts/world/city_creation_state.gd")
const CPURetirement = preload("res://scripts/visual/city_creation_cpu_retirement.gd")
const ChangeSet = preload("res://scripts/world/city_creation_change_set.gd")
const ROAD_FIELDS := ["road_join_signatures","road_geometry_cache","road_outline_fingerprints","road_segment_bins","road_outlines","road_water_signatures"]
const VEGETATION_FIELDS := ["vegetation_block_fingerprints","vegetation_id_blocks","vegetation_fingerprints","vegetation_data_fingerprints","vegetation_visibility"]
const MEADOW_FIELDS := ["block_counts","base_counts","base_records","base_candidates","base_accents","plant_candidates","plant_candidate_fingerprints","query_masks","query_fingerprints","sample_bins","sample_obstacles","entrance_cache","base_fingerprints","fingerprints","palace_flower_counts"]
const SHORE_FIELDS := ["fingerprints","counts","_layout_candidates","_water_candidates","_water_fingerprints","_entrance_cache","_query_masks","_query_fingerprints"]
var generation := 0
var committed_generation := 0
var _worker_task_id := -1
var _worker_holder: Dictionary = {}
var running: Node3D
var queued: Node3D
var staging: Node3D
var _compiled_pending := false
var tasks: Array = []
var task_index := 0
var stats: Dictionary = {}
var _request_ms := 0.0
var _max_step_ms := 0.0
var _main_ms := 0.0
var _published_snapshot: Dictionary = {}
var published_ground:RefCounted
var published_ground_owner:Array=[]
var _published_services: Dictionary = {}
var road_history_view := preload("res://scripts/visual/city_creation_road_history_view.gd").new()
var _cpu_retirement:=CPURetirement.new()
var retired_values:Array=[]
var retired_solvers:Array[RefCounted]=[]
var retired_contexts:Array[Node3D]=[]
var _task_peak_ms:Dictionary={}
var _task_max_units:Dictionary={}

func _task_units(task:Array)->int:
	if str(task[0])=="meadow":
		var count:=0
		for rows:Array in task[2].values():count+=rows.size()
		return count
	if str(task[0]) in ["shore","lilypads","vegetation"]:return task[2].size()
	return 1
var _work_frame:=-1
var _frame_work_ms:=0.
var _retirement_blocked_frame:=-1

func hold_retirement_this_frame()->void:_retirement_blocked_frame=Engine.get_process_frames()

func _account_work(ms:float)->void:
	var frame:=Engine.get_process_frames()
	if frame!=_work_frame:_work_frame=frame;_frame_work_ms=0.
	_frame_work_ms+=ms
	stats["max_frame_work_ms"]=maxf(float(stats.get("max_frame_work_ms",0.)),_frame_work_ms)

func retirement_pending()->bool:
	return _cpu_retirement.pending() or not retired_values.is_empty() or not retired_contexts.is_empty() or not retired_solvers.is_empty()

func retire_idle()->void:
	if not retirement_pending() or Engine.get_process_frames()==_retirement_blocked_frame:return
	var remaining:=3.5-(_frame_work_ms if _work_frame==Engine.get_process_frames() else 0.)
	if remaining<1.25:return
	var began:=Time.get_ticks_usec()
	var disposed:=false
	if not retired_contexts.is_empty() and remaining>=3.0:
		_dispose_context(retired_contexts.pop_back());disposed=true
	# These queues contain only obsolete immutable CPU records and solvers.
	# Node/GPU destruction above remains on the main thread; recursive value
	# destruction happens on the reclaimer's private bound array.
	_cpu_retirement.enqueue(retired_values);retired_values=[]
	_cpu_retirement.enqueue(retired_solvers);retired_solvers=[]
	_cpu_retirement.pump()
	var elapsed:=float(Time.get_ticks_usec()-began)/1000.
	stats.last_retirement={"frame":Engine.get_process_frames(),"ms":elapsed,"kind":"context" if disposed else "cpu_handoff"}
	_account_work(elapsed)
	_main_ms+=elapsed;stats["main_ms"]=_main_ms
	stats["retirement_total_ms"]=float(stats.get("retirement_total_ms",0.))+elapsed
	stats["retirement_max_ms"]=maxf(float(stats.get("retirement_max_ms",0.)),elapsed)
	stats["retirement_pending"]=retired_contexts.size()+_cpu_retirement.pending_count()
	stats["retirement_worker"]=_cpu_retirement.stats.duplicate()

func _merge_value_cache(target:Dictionary,incoming:Dictionary)->void:
	# The old block's records are no longer used by the published geometry.
	# Keep their final references until the CPU reclaimer owns them, rather
	# than freeing thousands of immutable records inside the atomic commit.
	for key:Variant in incoming:
		var previous:Variant=target.get(key)
		if (previous is Array or previous is Dictionary or (previous is RefCounted and not previous is Resource)) and not is_same(previous,incoming[key]):retired_values.append(previous)
	target.merge(incoming,true)

func record_published(state:RefCounted,owner:Node3D=null)->void:
	_published_snapshot=ChangeSet.snapshot(state)
	_record_published_ground(state)
	if owner!=null:_published_services=preload("res://scripts/visual/city_creation_local_service_cache.gd").capture(owner)

func _record_published_ground(state:RefCounted)->void:
	published_ground_owner=[state.get_instance_id(),state._wish_epoch]
	if published_ground!=null:retired_solvers.append(published_ground)
	published_ground=state._ground_terrain.get_script().new();published_ground.copy_cache_from(state._ground_terrain)

func _copy_fields(source: Object, target: Object, fields: Array) -> void:
	for field: String in fields:
		var value: Variant = source.get(field)
		target.set(field,value.duplicate(true) if value is Dictionary or value is Array else value)

func _context(owner: Node3D, snapshot:Dictionary) -> Node3D:
	# Constructors run on the main thread. No render resource is copied into
	# the worker context, and State's mutable frontage cache starts empty.
	var context: Node3D = owner.get_script().new()
	var city := State.new()
	# The change snapshot is already detached from the owner. Authored rows
	# remain read only throughout preparation, so capture them only once.
	city.houses.assign(snapshot.houses);city.roads.assign(snapshot.roads)
	city.plants.assign(snapshot.plants);city.waters.assign(snapshot.waters)
	city.terrain_strokes.assign(snapshot.terrain)
	city.terrain_policy=owner.state.terrain_policy
	_copy_fields(owner.state,city,["districts","musical_links","house_improvements","house_culture","house_clockwork","building_quality","era_unlocks","creative_settings","placed_landmarks","plaza_loops","era_modifiers","harmony_journey","biome_seed","music_mode","automatic_neighborhoods","revision"])
	context.state = city
	context.set_meta("render_frontage_seed",owner.get_meta("render_frontage_seed",{}))
	# Frontage records are immutable. A changed signature replaces its entry;
	# the worker owns the map and never writes the published city's records.
	city._frontage_cache = owner.state._frontage_cache.duplicate()
	city._ground_terrain.copy_cache_from(owner.state._ground_terrain)
	city._ground_revision = owner.state._ground_revision
	city._raw_ground_revision = owner.state._raw_ground_revision
	city._road_heights.copy_cache_from(owner.state._road_heights)
	city._terrain_protection.copy_cache_from(owner.state._terrain_protection)
	context.terrain_surface = owner.TerrainSurface.new()
	context.terrain_surface.state = city
	_copy_fields(owner.terrain_surface,context.terrain_surface,["fingerprints"])
	context.add_child(context.terrain_surface)
	city._junctions.copy_cache_from(owner.state._junctions)
	city._courtyards.copy_cache_from(owner.state._courtyards)
	context.courtyards.copy_cache_from(owner.courtyards)
	context.building_context.copy_cache_from(owner.building_context)
	context.house_geometry_cache=owner.house_geometry_cache.duplicate()
	context.craft.adopt_layouts(owner.craft,context)
	context.quality_visual.adopt_geometry(owner.quality_visual,context)
	context.path_pebbles.copy_cache_from(owner.path_pebbles)
	context.path_edge.planar_cache=owner.path_edge.planar_cache.duplicate()
	# Decoration records are immutable values. Retain them across revisions
	# until their measured road/ground/plant/district inputs actually change.
	for field:String in ["_cache","_cache_signatures"]:
		context.promenade.set(field,Dictionary(owner.promenade.get(field)).duplicate())
		context.era_streets.set(field,Dictionary(owner.era_streets.get(field)).duplicate())
	context.ground_contact_field.copy_cpu_from(owner.ground_contact_field)
	context.water_field.copy_cpu_from(owner.water_field,city)
	context.era_road_field.copy_cpu_from(owner.era_road_field)
	context.road_paving_seams = owner.road_paving_seams
	context.set_meta("water_component_keys",owner.water_components.keys())
	var pebble_sigs: Dictionary = {}
	for rid: String in owner.road_roots:
		var rnode: Node3D = owner.road_roots[rid]
		if rnode != null and rnode.has_meta("pebbles_signature"):
			pebble_sigs[rid] = rnode.get_meta("pebbles_signature")
	context.set_meta("_prev_pebble_sigs", pebble_sigs)
	context.set_meta("_prev_roundabouts_sig", hash(owner.Roundabouts.all(owner.state.roads)))
	context.water_edit_stats=owner.water_edit_stats.duplicate()
	_copy_fields(owner,context,["background_trees","background_height_signature","building_input_signature","_house_dependency_global"])
	context.record_only = true
	context.water_fingerprint = owner.water_fingerprint
	context.road_layout_signature = owner.road_layout_signature
	context.vegetation_obstacle_signature = owner.vegetation_obstacle_signature
	# These maps replace completed records; layout rebuilds clear only their
	# private top-level containers. Nested road geometry is immutable.
	for field:String in ROAD_FIELDS+VEGETATION_FIELDS+["house_fingerprints","road_fingerprints"]:
		context.set(field,Dictionary(owner.get(field)).duplicate())
	context.meadow = owner.Meadow.new()
	context.meadow.state = city
	context.meadow.record_only = true
	# GrassMask is immutable after setup and contains no city/node/resource.
	# Reuse published planar indices through private outer maps; a changed
	# obstacle signature creates a replacement mask rather than editing one.
	context.meadow.query_masks=owner.meadow.query_masks.duplicate()
	context.meadow.query_fingerprints=owner.meadow.query_fingerprints.duplicate()
	# Fingerprints preserve unchanged blocks. Only changed blocks regenerate
	# their deterministic records, avoiding a large main-thread cache copy.
	_copy_fields(owner.meadow,context.meadow,["fingerprints","palace_centers"])
	context.cafes.layout_api = context.cafes.Layout.create_context()
	_copy_fields(owner.cafes,context.cafes,["fingerprints","placement_inputs"])
	context.shore.state = city
	context.shore.record_only = true
	context.shore._geometry=owner.shore._geometry
	for field:String in SHORE_FIELDS:
		if field!="counts": context.shore.set(field,Dictionary(owner.shore.get(field)).duplicate())
	context.lilypads.state = city
	context.lilypads.record_only = true
	_copy_fields(owner.lilypads,context.lilypads,["fingerprints","_geometry"])
	return context

func _resolve_changes(state: RefCounted, current_snapshot: Dictionary) -> Dictionary:
	var cs: Dictionary = state.last_change_set
	if (
		not cs.is_empty()
		and not _published_snapshot.is_empty()
		and int(cs.get("revision", -1)) == int(current_snapshot.get("revision", -2))
		and int(cs.get("previous_revision", -2)) == int(_published_snapshot.get("revision", -1))
	):
		return cs
	return ChangeSet.diff(_published_snapshot, current_snapshot)


func prepare_compiler_input(owner: Node3D, target_generation: int) -> Dictionary:
	var start := Time.get_ticks_usec()
	var current_snapshot := ChangeSet.cow_snapshot(owner.state)
	var changes: Dictionary = _resolve_changes(owner.state, current_snapshot)
	road_history_view.preview(owner, _published_snapshot, current_snapshot)
	generation = target_generation
	_compiled_pending = true
	_discard_staging()
	if queued != null:
		_dispose_context(queued)
		queued = null
	var context := _context(owner, current_snapshot)
	context.set_meta("snapshot", current_snapshot)
	context.set_meta("generation", generation)
	context.set_meta("changes", changes)
	context.set_meta("local_service_seed", preload("res://scripts/visual/city_creation_local_service_cache.gd").seed(changes, _published_services))
	_request_ms = float(Time.get_ticks_usec() - start) / 1000.0
	_main_ms = _request_ms
	_max_step_ms = _request_ms
	stats = {"generation": generation, "request_ms": _request_ms, "max_step_task": "request", "discarded": 0, "change_labels": changes.labels.duplicate(), "change_counts": changes.counts.duplicate(), "change_bounds": changes.bounds.size()}
	_account_work(_request_ms)
	return {
		"context": context,
		"cow_snapshot": current_snapshot,
		"changes": changes,
		"budget_script": get_script(),
	}


func adopt_compiled_render(owner: Node3D, compiled: RefCounted) -> void:
	_compiled_pending = false
	if int(compiled.generation) != generation or compiled.cancelled:
		retire_superseded_context(compiled.render_context)
		stats.discarded = int(stats.get("discarded", 0)) + 1
		return
	running = compiled.render_context
	_begin_staging(owner, compiled.render_result)


func retire_superseded_context(context: Node3D) -> void:
	if context != null:
		_dispose_context(context)


func request(owner: Node3D) -> int:
	var start := Time.get_ticks_usec()
	var current_snapshot := ChangeSet.cow_snapshot(owner.state)
	var changes: Dictionary = _resolve_changes(owner.state, current_snapshot)
	road_history_view.preview(owner,_published_snapshot,current_snapshot)
	generation += 1
	_compiled_pending = false
	_discard_staging()
	if queued != null: _dispose_context(queued)
	queued = _context(owner,current_snapshot)
	queued.set_meta("snapshot",current_snapshot)
	queued.set_meta("generation",generation)
	queued.set_meta("changes",changes)
	queued.set_meta("local_service_seed",preload("res://scripts/visual/city_creation_local_service_cache.gd").seed(changes,_published_services))
	_request_ms = float(Time.get_ticks_usec()-start)/1000.0
	_main_ms = _request_ms
	_max_step_ms = _request_ms
	stats = {"generation":generation,"request_ms":_request_ms,"max_step_task":"request","discarded":0,"change_labels":changes.labels.duplicate(),"change_counts":changes.counts.duplicate(),"change_bounds":changes.bounds.size()}
	_account_work(_request_ms)
	_start_latest()
	return generation

func _start_latest() -> void:
	if _worker_task_id >= 0 or queued == null: return
	running = queued
	queued = null
	_worker_holder = {}
	_worker_task_id = WorkerThreadPool.add_task(_run_standalone_work.bind(running, _worker_holder), true, "BudgetRebuild")

func _run_standalone_work(context: Node3D, holder: Dictionary) -> void:
	holder["result"] = _work(context)

static func work_compiled(context: Node3D, compiled: RefCounted, ticket: RefCounted) -> Dictionary:
	return _work_impl(context, compiled, ticket)

func _work(context: Node3D) -> Dictionary:
	return _work_impl(context, null, null)

static func _work_impl(context: Node3D, compiled: RefCounted, ticket: RefCounted) -> Dictionary:
	var start := Time.get_ticks_usec()
	var changes: Dictionary = context.get_meta("changes",{})
	var labels: Array = changes.get("labels",[])
	var stages: Dictionary = {}
	var stage_start := Time.get_ticks_usec()
	if compiled != null:
		stages.frontage_reused = compiled.frontage_reused
		stages.frontages = float(compiled.core_stages.get("frontages_ms", 0.0))
		stages.ground_solver_runs = compiled.ground_solver_runs
	else:
		preload("res://scripts/world/city_creation_arcade_plan.gd").prepare_obstacles(context.state)
		preload("res://scripts/visual/city_creation_prepared_frontages.gd").prepare(context.state,context.get_meta("render_frontage_seed",{}))
		stages.frontage_reused=int(context.state.get_meta("frontage_reused",0))
		stages.frontages=float(Time.get_ticks_usec()-stage_start)/1000.
	stage_start=Time.get_ticks_usec()
	stages.local_services=preload("res://scripts/visual/city_creation_local_service_cache.gd").prime(context)
	stages.local_services.elapsed_ms=float(Time.get_ticks_usec()-stage_start)/1000.;stage_start=Time.get_ticks_usec()
	context.state.set_meta("prepared_cafe_context",context.cafes.layout_api)
	var era_field_task := WorkerThreadPool.add_task(context.era_road_field.prepare.bind(context.state), true, "EraRoadFieldPrep")
	context.water_field.prepare_update()
	WorkerThreadPool.wait_for_task_completion(era_field_task)
	var water := _prepare_water_static(context) if labels.has("waters") else {"changed":false,"fingerprint":context.water_fingerprint,"live":{},"changes":{},"contours":0,"prepare_ms":0.0}
	stages.water = float(Time.get_ticks_usec()-stage_start)/1000.0
	stage_start = Time.get_ticks_usec()
	if compiled != null:
		stages.ground_solver = float(compiled.core_stages.get("ground_solver_ms", 0.0))
	else:
		context.state.prepare_ground_height()
		stages.ground_solver=float(Time.get_ticks_usec()-stage_start)/1000.
	if ticket != null and ticket.cancelled():
		return {"cancelled": true}
	stage_start = Time.get_ticks_usec()
	var terrain_blocks: Array = context.terrain_surface.prepare_blocks()
	var terrain_jobs: Dictionary = context.terrain_surface.begin_meshes(terrain_blocks)
	stages.terrain = float(Time.get_ticks_usec()-stage_start)/1000.0
	# Prime junctions once before spawning aux_task so contact_field and road_layout never race on city._junctions.
	var junc_start := Time.get_ticks_usec()
	context.road_junctions()
	stages.junctions_prime = float(Time.get_ticks_usec() - junc_start) / 1000.0
	# Parallelize read-only services (cafes/courtyards), contact_field, lilypads, and background_trees with structures_and_roads.
	var aux_holder := {"cafes": {}, "courtyards": {}, "services_ms": 0.0, "contact_ms": 0.0, "lilypads_ms": 0.0}
	var aux_task := WorkerThreadPool.add_task(_prepare_aux_services.bind(context, aux_holder), true, "RenderAuxServices")
	var bg_holder := {"changed": false, "batches": {}, "sig": context.background_height_signature, "ms": 0.0}
	var bg_task := WorkerThreadPool.add_task(_prepare_background_trees.bind(context, bg_holder), false, "BackgroundTreesPrep")
	stage_start = Time.get_ticks_usec()
	var structure_start:=stage_start
	var building_signature: int = context.building_context.input_signature(context.state)
	if context.building_input_signature != building_signature:
		context.building_context.prepare(context.state.houses,context.state.roads,context.state)
		context.building_input_signature = building_signature
	stages.building_context=float(Time.get_ticks_usec()-structure_start)/1000.;structure_start=Time.get_ticks_usec()
	var music_holder := {"catalog": {}, "ms": 0.0}
	var music_task := WorkerThreadPool.add_task(_prepare_music_catalog.bind(context.state, context.building_context.tower_cells_by_house, music_holder), false, "MusicCatalogPrep")
	var signature: int = context._road_layout_key()
	if signature != context.road_layout_signature:
		context.road_layout_signature = signature
		stages.join_cache = preload("res://scripts/visual/city_creation_road_dirty_cache.gd").invalidate(context,changes)
		context._prepare_road_layout()
	stages.road_layout=float(Time.get_ticks_usec()-structure_start)/1000.
	var pebble_start:=Time.get_ticks_usec()
	context.path_pebbles.prepare(context.state)
	stages.pebble_layout=float(Time.get_ticks_usec()-pebble_start)/1000.
	var pebble_holder := {"pebbles": {}, "ms": 0.0}
	var pebble_task := WorkerThreadPool.add_task(_prepare_pebble_signatures.bind(context, pebble_holder), false, "PebbleSignatures")
	structure_start=Time.get_ticks_usec()
	context.promenade._prepare_clearance(context.state)
	stages.street_clearance=float(Time.get_ticks_usec()-structure_start)/1000.;structure_start=Time.get_ticks_usec()
	var roads: Array = []
	var road_catalog_start := Time.get_ticks_usec()
	context.era_streets.prime_revision(context.state)
	var spatial := preload("res://scripts/world/city_creation_spatial_chunks.gd")
	var cur_roundabouts_sig := hash(context.Roundabouts.all(context.state.roads))
	var can_cull_roads: bool = (
		not context.road_fingerprints.is_empty()
		and spatial.can_cull_local_only(changes)
		and int(context.get_meta("_prev_roundabouts_sig", -1)) == cur_roundabouts_sig
		and not labels.has("waters")
		and not labels.has("terrain")
	)
	var road_dirty: Dictionary = spatial.build_dirty_region(changes, 3.2) if can_cull_roads else {}
	var invalidated_set: Dictionary = {}
	for inv_id: String in stages.get("join_cache", {}).get("invalidated", []):
		invalidated_set[inv_id] = true
	var candidate_roads: Array = []
	for road: Dictionary in context.state.roads:
		var id := str(road.id)
		if can_cull_roads and context.road_fingerprints.has(id) and not invalidated_set.has(id):
			var rbounds: Rect2 = context._road_geometry(road).bounds.grow(float(road.width) * 0.5 + 2.5)
			if not spatial.intersects_dirty(rbounds, road_dirty):
				continue
		candidate_roads.append(road)
	if candidate_roads.size() >= 2:
		# Prime read-only layout caches before parallel road fingerprinting.
		var city_r: RefCounted = context.state
		var rev_key := [city_r.get_instance_id(), city_r.revision]
		if context.get_meta("road_cut_layout", {}).get("key") != rev_key:
			var idx_by_id := {}
			for idx in range(city_r.roads.size()): idx_by_id[str(city_r.roads[idx].id)] = idx
			context.set_meta("road_cut_layout", {"key": rev_key, "indices": idx_by_id, "roundabouts": context.Roundabouts.all(city_r.roads)})
		spatial.house_index(city_r)
		spatial.road_index(city_r)
		var fp_out: Array = []
		fp_out.resize(candidate_roads.size())
		var rfp_fn := func(ci: int) -> void:
			fp_out[ci] = context._road_fingerprint(candidate_roads[ci])
		var rfp_gid := WorkerThreadPool.add_group_task(rfp_fn, candidate_roads.size(), 1, true, "RoadFingerprintsMT")
		WorkerThreadPool.wait_for_group_task_completion(rfp_gid)
		for ci in range(candidate_roads.size()):
			var road: Dictionary = candidate_roads[ci]
			var id := str(road.id)
			var fingerprint: int = int(fp_out[ci])
			if context.road_fingerprints.get(id, -1) != fingerprint:
				roads.append(road)
				preload("res://scripts/visual/city_creation_road_prepared_inputs.gd").reserve(context, road)
			context.road_fingerprints[id] = fingerprint
	else:
		for road: Dictionary in candidate_roads:
			var id := str(road.id)
			var fingerprint: int = context._road_fingerprint(road)
			if context.road_fingerprints.get(id,-1) != fingerprint:
				roads.append(road)
				preload("res://scripts/visual/city_creation_road_prepared_inputs.gd").reserve(context,road)
			context.road_fingerprints[id]=fingerprint
	var road_catalog_usec := Time.get_ticks_usec()-road_catalog_start
	# Run house_fingerprints + house_plans in parallel with road_geometry on WorkerThreadPool.
	# Prime dependency tables before branching so neither thread mutates Object metadata concurrently.
	preload("res://scripts/visual/city_creation_house_dependencies.gd").prime(context)
	context._house_dependency_hits = 0
	var house_holder := {"houses": [], "plans": {}, "baked": {}, "clockwork": {}, "modern": {}, "fp_ms": 0.0, "plans_ms": 0.0, "bake_ms": 0.0, "cw_ms": 0.0, "mod_ms": 0.0}
	var house_task := WorkerThreadPool.add_task(_prepare_house_fingerprints.bind(context, house_holder), true, "HouseFingerprints")
	structure_start = Time.get_ticks_usec()
	var road_data := {}
	if roads.size() >= 2:
		# Prime shared read-only caches before parallel road data generation.
		var r_key := [context.state.get_instance_id(), context.state.revision]
		context.set_meta("_road_height_ctx_key", r_key)
		context.set_meta("_road_height_ctx", preload("res://scripts/visual/city_creation_road_height_context.gd").new(context.state))
		preload("res://scripts/visual/city_creation_earthworks_clearance.gd").for_renderer(context)
		spatial.house_index(context.state)
		var road_out: Array = []
		road_out.resize(roads.size())
		var road_fn := func(ri: int) -> void:
			var r: Dictionary = roads[ri]
			if str(r.get("style","path")) not in ["promenade","avenue","tram"]:
				var eh := preload("res://scripts/visual/city_creation_road_height_context.gd").new(context.state, true)
				context.path_edge.precompute_plan(context, r, context.state.road_profile(r).stepping_cuts, eh)
			road_out[ri] = context._prepare_road_data(r)
		var rgid := WorkerThreadPool.add_group_task(road_fn, roads.size(), 1, true, "RoadGeometryPrep")
		WorkerThreadPool.wait_for_group_task_completion(rgid)
		for ri in range(roads.size()):
			road_data[str(roads[ri].id)] = road_out[ri]
	else:
		var edge_heights: RefCounted = null
		for road: Dictionary in roads:
			if str(road.get("style","path")) not in ["promenade","avenue","tram"]:
				if edge_heights == null:
					edge_heights = preload("res://scripts/visual/city_creation_road_height_context.gd").new(context.state, true)
				context.path_edge.precompute_plan(context, road, context.state.road_profile(road).stepping_cuts, edge_heights)
			road_data[str(road.id)]=context._prepare_road_data(road)
	var road_build_usec := Time.get_ticks_usec() - structure_start
	WorkerThreadPool.wait_for_task_completion(house_task)
	context.rebuild_stats["house_dependency_hits"] = context._house_dependency_hits
	var houses: Array = house_holder.houses
	context.set_meta("house_assembly_plans", house_holder.plans)
	context.set_meta("house_baked_meshes", house_holder.baked)
	context.set_meta("clockwork_roofs", house_holder.clockwork)
	context.set_meta("modern_parts", house_holder.modern)
	stages.house_fingerprints = float(house_holder.fp_ms)
	stages.house_plans = float(house_holder.plans_ms)
	stages.house_bake = float(house_holder.bake_ms)
	stages.clockwork_roofs = float(house_holder.cw_ms)
	stages.modern_parts = float(house_holder.mod_ms)
	WorkerThreadPool.wait_for_task_completion(pebble_task)
	var pebbles: Dictionary = pebble_holder.pebbles
	stages.roads_prepared=roads.size()
	stages.roads_reused=context.state.roads.size()-roads.size()
	stages.pebble_records=float(pebble_holder.ms)
	stages.road_geometry=float(road_build_usec+road_catalog_usec)/1000.
	stages.road_details=context.rebuild_stats.duplicate(true)
	stages.structures_and_roads = float(Time.get_ticks_usec()-stage_start)/1000.0
	stage_start = Time.get_ticks_usec()
	context.terrain_surface.finish_meshes(terrain_blocks,terrain_jobs)
	stages.terrain+=float(Time.get_ticks_usec()-stage_start)/1000.
	stage_start = Time.get_ticks_usec()
	var masks := {}
	var visual_blocks := _changed_visual_blocks_static(context,terrain_blocks,houses,roads,context.state.waters if bool(water.get("changed",false)) else [],changes)
	context._rebuild_vegetation(masks,visual_blocks,true)
	stages.vegetation = float(Time.get_ticks_usec()-stage_start)/1000.0
	stages.meadow = {"elapsed_ms":context.meadow.elapsed_ms,"stages":context.meadow.stage_ms.duplicate()}
	stage_start = Time.get_ticks_usec()
	context.shore.rebuild(masks)
	stages.shore = context.shore.elapsed_ms
	WorkerThreadPool.wait_for_task_completion(aux_task)
	stages.lilypads = float(aux_holder.lilypads_ms)
	var cafes: Dictionary = aux_holder.cafes
	var courts: Dictionary = aux_holder.courtyards
	stages.services = float(aux_holder.services_ms)
	stages.contact_field = float(aux_holder.contact_ms)
	stage_start=Time.get_ticks_usec()
	if compiled == null:
		context.state.synergy_buffs()
	stages.planning_bonuses=float(Time.get_ticks_usec()-stage_start)/1000.
	stage_start = Time.get_ticks_usec()
	for house:Dictionary in context.state.houses:
		if str(house.get("role","")) in ["bakery","workshop","garden_cafe"]:context.state.site_blessing(str(house.id))
	stages.site_blessings=float(Time.get_ticks_usec()-stage_start)/1000.
	stage_start=Time.get_ticks_usec()
	context.state.growth_geometry_summary()
	stages.growth_geometry=float(Time.get_ticks_usec()-stage_start)/1000.
	WorkerThreadPool.wait_for_task_completion(music_task)
	var music_catalog: Dictionary = music_holder.catalog
	stages.music_catalog = float(music_holder.ms)
	WorkerThreadPool.wait_for_task_completion(bg_task)
	var background_changed: bool = bool(bg_holder.changed)
	var bg_batches: Dictionary = bg_holder.batches
	if background_changed:
		context.background_height_signature = int(bg_holder.sig)
	stages.background = float(bg_holder.ms)
	var total_ms := float(Time.get_ticks_usec()-start)/1000.0
	if compiled != null:
		total_ms += float(compiled.core_stages.get("core_total_ms", 0.0))
	return {"houses":houses,"roads":roads,"road_data":road_data,"pebbles":pebbles,"cafes":cafes,"courtyards":courts,"terrain_blocks":terrain_blocks,"water":water,"background_changed":background_changed,"bg_batches":bg_batches,"music_catalog":music_catalog,"worker_ms":total_ms,"worker_stages":stages}

static func _prepare_background_trees(context: Node3D, holder: Dictionary) -> void:
	var began := Time.get_ticks_usec()
	var background_heights: Array = []
	for tree: Dictionary in context.background_trees:
		background_heights.append(context.state._ground_terrain.height_at(tree.at))
	var bg_sig := hash(background_heights)
	holder["sig"] = bg_sig
	if bg_sig != context.background_height_signature:
		holder["changed"] = true
		holder["batches"] = context.MeshPool.prepare_background_tree_batches(context.state._ground_terrain, context.Terrain.BASE_HEIGHT, context.background_trees, context.foliage)
	holder["ms"] = float(Time.get_ticks_usec() - began) / 1000.0

static func _prepare_music_catalog(city: RefCounted, tower_cells: Dictionary, holder: Dictionary) -> void:
	var began := Time.get_ticks_usec()
	holder["catalog"] = preload("res://scripts/audio/city_creation_music_catalog.gd").prepare(city, tower_cells)
	holder["ms"] = float(Time.get_ticks_usec() - began) / 1000.0

static func _prepare_pebble_signatures(context: Node3D, holder: Dictionary) -> void:
	var began := Time.get_ticks_usec()
	var path_pebbles: RefCounted = context.path_pebbles
	var prev_sigs: Dictionary = context.get_meta("_prev_pebble_sigs", {})
	var changes: Dictionary = context.get_meta("changes", {})
	var spatial := preload("res://scripts/world/city_creation_spatial_chunks.gd")
	var can_cull: bool = not prev_sigs.is_empty() and spatial.can_cull_local_only(changes)
	var dirty: Dictionary = spatial.build_dirty_region(changes, 4.5) if can_cull else {}
	var pebbles := {}
	for road: Dictionary in context.state.roads:
		var rid := str(road.id)
		if can_cull and prev_sigs.has(rid):
			var rb: Rect2 = context._road_geometry(road).bounds.grow(float(road.width) * 0.5 + 2.0)
			if not spatial.intersects_dirty(rb, dirty):
				pebbles[rid] = prev_sigs[rid]
				continue
		pebbles[rid] = path_pebbles.signature(road)
	holder["pebbles"] = pebbles
	holder["ms"] = float(Time.get_ticks_usec() - began) / 1000.0

static func _prepare_house_fingerprints(context: Node3D, holder: Dictionary) -> void:
	var began := Time.get_ticks_usec()
	var houses: Array = []
	var changes: Dictionary = context.get_meta("changes", {})
	var spatial := preload("res://scripts/world/city_creation_spatial_chunks.gd")
	var deps := preload("res://scripts/visual/city_creation_house_dependencies.gd")
	var can_cull: bool = (
		not context.house_fingerprints.is_empty()
		and spatial.can_cull_local_only(changes)
		and context._house_dependency_global == deps.global_key(context.state)
		and context.state.houses.size() == context.house_fingerprints.size()
	)
	var dirty: Dictionary = spatial.build_dirty_region(changes, 10.5) if can_cull else {}
	var h_idx: Dictionary = spatial.house_index(context.state) if can_cull else {}
	var h_bounds: Dictionary = h_idx.get("bounds", {})
	var to_eval: Array = []
	for house: Dictionary in context.state.houses:
		var id := str(house.id)
		if can_cull and not house.has("signature") and context.house_fingerprints.has(id) and context.house_geometry_cache.has(id) and context.craft.layouts.has(id) and context.quality_visual.geometry_signatures.has(id):
			var hb: Rect2 = h_bounds.get(id, Rect2())
			if not spatial.intersects_dirty(hb, dirty):
				context._house_dependency_hits += 1
				context.craft.layout_inputs[id] = [context.state.get_instance_id(), context.state.revision, hash(house)]
				context.quality_visual.geometry_inputs[id] = [context.state.get_instance_id(), context.state.revision, hash(house)]
				continue
		to_eval.append(house)
	if to_eval.size() >= 120:
		context.state.prepare_ground_height()
		if context.state._street_marker_revision != context.state.revision:
			context.state._street_markers = context.state.Roundabouts.all(context.state.roads)
			context.state._street_marker_revision = context.state.revision
		preload("res://scripts/world/city_creation_boathouse_plan.gd").all(context.state)
		context.state.TeaDeck.all(context.state)
		context._prime_house_fingerprints()
		var eval_out: Array = []
		eval_out.resize(to_eval.size())
		var eval_fn := func(ei: int) -> void:
			eval_out[ei] = context._eval_house_fingerprint_mt(to_eval[ei])
		var egid := WorkerThreadPool.add_group_task(eval_fn, to_eval.size(), 4, true, "HouseFingerprintsMT")
		WorkerThreadPool.wait_for_group_task_completion(egid)
		for ei in range(to_eval.size()):
			var house: Dictionary = to_eval[ei]
			var res: Dictionary = eval_out[ei]
			var id: String = res.id
			if bool(res.hit):
				context._house_dependency_hits += 1
				context.craft.layout_inputs[id] = res.key
				context.quality_visual.geometry_inputs[id] = res.key
			else:
				context.quality_visual.geometry_inputs[id] = res.key
				context.quality_visual.geometry_signatures[id] = int(res.qv_sig)
				context.craft.facades[id] = res.craft_fac
				context.craft.layouts[id] = res.craft_lay
				context.craft.layout_inputs[id] = res.key
				context.house_geometry_cache[id] = {"dependency": int(res.dep), "fingerprint": int(res.gfp)}
			var fp: int = int(res.fp)
			if context.house_fingerprints.get(id, -1) != fp:
				houses.append(house)
			context.house_fingerprints[id] = fp
	else:
		for house: Dictionary in to_eval:
			var id := str(house.id)
			var fingerprint: int = context._house_fingerprint(house)
			if context.house_fingerprints.get(id, -1) != fingerprint:
				houses.append(house)
			context.house_fingerprints[id] = fingerprint
	holder["houses"] = houses
	holder["fp_ms"] = float(Time.get_ticks_usec() - began) / 1000.0
	began = Time.get_ticks_usec()
	var plans := {}
	if houses.size() >= 16:
		var p_out: Array = []
		p_out.resize(houses.size())
		var p_fn := func(pi: int) -> void:
			p_out[pi] = context._prepare_house_assembly(houses[pi])
		var pgid := WorkerThreadPool.add_group_task(p_fn, houses.size(), 8, true, "HousePlansMT")
		WorkerThreadPool.wait_for_group_task_completion(pgid)
		for pi in range(houses.size()):
			plans[str(houses[pi].id)] = p_out[pi]
	else:
		for house: Dictionary in houses:
			plans[str(house.id)] = context._prepare_house_assembly(house)
	holder["plans"] = plans
	holder["plans_ms"] = float(Time.get_ticks_usec() - began) / 1000.0
	began = Time.get_ticks_usec()
	var cw_houses: Array = []
	var mod_houses: Array = []
	for house: Dictionary in houses:
		var era_h: String = context.state.house_era(house)
		if era_h == "clockwork": cw_houses.append(house)
		elif era_h == "modern_eco": mod_houses.append(house)
	var cw := {}
	if not cw_houses.is_empty():
		context.Clockwork._clockwork_index(context.state)
		var cw_out: Array = []; cw_out.resize(cw_houses.size())
		var cw_fn := func(i: int) -> void: cw_out[i] = context.Clockwork.prepare(context.state, cw_houses[i])
		if cw_houses.size() >= 8:
			var gid := WorkerThreadPool.add_group_task(cw_fn, cw_houses.size(), 4, true, "ClockworkRoofs")
			WorkerThreadPool.wait_for_group_task_completion(gid)
		else:
			for i in range(cw_houses.size()): cw_fn.call(i)
		for i in range(cw_houses.size()): cw[str(cw_houses[i].id)] = cw_out[i]
	holder["clockwork"] = cw
	holder["cw_ms"] = float(Time.get_ticks_usec() - began) / 1000.0
	began = Time.get_ticks_usec()
	var mod := {}
	if not mod_houses.is_empty():
		var mod_out: Array = []; mod_out.resize(mod_houses.size())
		var mod_fn := func(i: int) -> void: mod_out[i] = context.Modern.prepare(context.state, mod_houses[i])
		if mod_houses.size() >= 8:
			var gid2 := WorkerThreadPool.add_group_task(mod_fn, mod_houses.size(), 4, true, "ModernParts")
			WorkerThreadPool.wait_for_group_task_completion(gid2)
		else:
			for i in range(mod_houses.size()): mod_fn.call(i)
		for i in range(mod_houses.size()): mod[str(mod_houses[i].id)] = mod_out[i]
	holder["modern"] = mod
	holder["mod_ms"] = float(Time.get_ticks_usec() - began) / 1000.0
	began = Time.get_ticks_usec()
	holder["baked"] = preload("res://scripts/visual/city_creation_house_recipe_worker.gd").bake_parallel(context, houses, plans, cw, mod)
	holder["bake_ms"] = float(Time.get_ticks_usec() - began) / 1000.0

static func _prepare_aux_services(context: Node3D, holder: Dictionary) -> void:
	var began := Time.get_ticks_usec()
	holder["cafes"] = context.cafes.prepare(context)
	holder["courtyards"] = context.courtyards.prepare(context)
	holder["services_ms"] = float(Time.get_ticks_usec() - began) / 1000.0
	began = Time.get_ticks_usec()
	context.ground_contact_field.prepare(context.state)
	holder["contact_ms"] = float(Time.get_ticks_usec() - began) / 1000.0
	context.lilypads.rebuild()
	holder["lilypads_ms"] = context.lilypads.elapsed_ms

static func road_fingerprint(renderer:Node3D,road:Dictionary)->int:
	var prepared:=preload("res://scripts/visual/city_creation_road_prepared_inputs.gd").fingerprint(renderer,road)
	var id:=str(road.id)
	var order:=int(id.substr(1))
	# The surface compiler clips against entire lower-ID contours. Even an
	# unchanged local overlap can feed a different scanline decomposition
	# when that neighbour gains another junction or a disconnected contour.
	var city:RefCounted=renderer.state
	var revision_key:=[city.get_instance_id(),city.revision]
	var layout:Dictionary=renderer.get_meta("road_cut_layout",{})
	if layout.get("key")!=revision_key:
		var index_by_id:Dictionary={}
		for index in range(city.roads.size()):
			index_by_id[str(city.roads[index].id)]=index
		layout={"key":revision_key,"indices":index_by_id,"roundabouts":renderer.Roundabouts.all(city.roads)}
		renderer.set_meta("road_cut_layout",layout)
	var radius:float=float(road.width)*.5+2.*renderer.Junctions.EXTRA+.08
	var bounds:Rect2=renderer._road_geometry(road).bounds.grow(radius)
	var size:float=renderer.ROAD_BIN_SIZE
	var first:=Vector2i((bounds.position/size).floor())
	var last:=Vector2i((bounds.end/size).floor())
	var candidates:Dictionary={}
	for z in range(first.y,last.y+1):
		for x in range(first.x,last.x+1):
			for segment:Dictionary in renderer.road_segment_bins.get(Vector2i(x,z),[]):
				candidates[str(segment.id)]=true
	var indices:Array=[]
	for other_id:String in candidates:
		if int(other_id.substr(1))<order:
			indices.append(layout.indices[other_id])
	indices.sort()
	var cuts:Array=[]
	for index:int in indices:
		var other:Dictionary=city.roads[index]
		var other_id:=str(other.id)
		if renderer._roads_touch(road,other):
			cuts.append(renderer.road_outlines.get(other_id,[]))
	return hash([prepared,renderer.road_outlines.get(id,[]),layout.roundabouts,cuts])

static func _changed_visual_blocks_static(context: Node3D, terrain_blocks: Array, houses: Array, roads: Array, waters: Array, changes: Dictionary = {}) -> Array[Vector2i]:
	var result: Dictionary = {}
	var add_bounds := func(bounds: Rect2) -> void:
		var low := Vector2i(floori(bounds.position.x / context.VEGETATION_BLOCK_SIZE), floori(bounds.position.y / context.VEGETATION_BLOCK_SIZE))
		var high := Vector2i(ceili(bounds.end.x / context.VEGETATION_BLOCK_SIZE)-1, ceili(bounds.end.y / context.VEGETATION_BLOCK_SIZE)-1)
		for x in range(low.x-1,high.x+2):
			for z in range(low.y-1,high.y+2):
				var block := Vector2i(x,z)
				if Rect2(Vector2(block)*context.VEGETATION_BLOCK_SIZE,Vector2.ONE*context.VEGETATION_BLOCK_SIZE).intersects(context.EDITABLE_WORLD_RECT): result[block]=true
	# Removed/moved obstacles have no current record: include their old extent.
	for row:Dictionary in changes.get("bounds",[]):
		if row.domain in ["landmarks","plazas"]:
			for key:String in ["old","new"]:
				if Rect2(row[key]).has_area():add_bounds.call(row[key])
		if row.domain in ["houses","roads","waters"] and Rect2(row.old).has_area():add_bounds.call(Rect2(row.old).grow(1.5))
	for change: Array in terrain_blocks:
		add_bounds.call(Rect2(change[1]).grow(1.0))
	for house: Dictionary in houses:
		for cell:Dictionary in house.cells:add_bounds.call(Frame.bounds(Frame.footprint(house,cell,1.5)))
	for road: Dictionary in roads:
		var points: Array = road.get("points",[])
		if points.is_empty(): continue
		var bounds := Rect2(Vector2(float(points[0][0]),float(points[0][1])),Vector2.ZERO)
		for point: Array in points: bounds=bounds.expand(Vector2(float(point[0]),float(point[1])))
		add_bounds.call(bounds.grow(float(road.get("width",1.25))*0.5+1.5))
	for water: Dictionary in waters:
		var points: Array = water.get("points",[])
		if points.is_empty(): continue
		var bounds := Rect2(Vector2(float(points[0][0]),float(points[0][1])),Vector2.ZERO)
		for point: Array in points: bounds=bounds.expand(Vector2(float(point[0]),float(point[1])))
		add_bounds.call(bounds.grow(float(water.get("width",2.0))*0.5+1.5))
	var rows: Array[Vector2i]=[]
	for block: Vector2i in result.keys(): rows.append(block)
	return rows

static func _prepare_water_static(context: Node3D) -> Dictionary:
	var began := Time.get_ticks_usec()
	var fingerprint := hash(context._water_records())
	var result := {"changed":fingerprint!=context.water_fingerprint,"fingerprint":fingerprint,"live":{},"changes":{},"contours":0}
	if not result.changed: return result
	var banks: Array = context._water_groups(0.0)
	var prior: Array = context.get_meta("water_component_keys")
	for component: Array in context._water_components(banks):
		var key := str(hash(component))
		result.live[key]=true
		if prior.has(key): continue
		var vertices: Array[Vector3] = []
		var simple := true
		for group: Array in component:
			if group.size()!=1: simple=false;break
		if simple:
			for group: Array in component:
				var polygon: PackedVector2Array = group[0]
				var indices := Geometry2D.triangulate_polygon(polygon)
				for index in range(0,indices.size(),3):
					context._append_water_triangle(vertices,polygon[indices[index]],polygon[indices[index+1]],polygon[indices[index+2]],context.Terrain.WATER_LEVEL)
		else: vertices=context._water_scanline_union(component,context.Terrain.WATER_LEVEL)
		if not vertices.is_empty(): result.changes[key]=vertices
	for group: Array in banks: result.contours+=group.size()
	context.water_fingerprint=fingerprint
	result["prepare_ms"]=float(Time.get_ticks_usec()-began)/1000.0
	return result

func _begin_staging(owner: Node3D, result: Dictionary) -> void:
	staging = running
	running = null
	staging.name = "BudgetEditStaging"
	staging.visible = false
	staging.record_only = false
	owner.add_child(staging)
	# A cold work creates its first texture arrays only after CPU preparation.
	# Each array belongs to the hidden new town; the previous work stays intact.
	if owner.water_field.texture==null:
		staging.water_field.upload()
		owner.water_field.texture=staging.water_field.texture
		owner.meadow.set_water_field(owner.water_field.texture)
		owner.ground_material.set_shader_parameter("water_field",owner.water_field.texture)
		owner._water_surface_material().set_shader_parameter("water_field",owner.water_field.texture)
	if owner.ground_contact_field.texture==null:
		staging.ground_contact_field.upload()
		owner.ground_contact_field.texture=staging.ground_contact_field.texture
	if owner.era_road_field.texture==null:
		staging.era_road_field.upload()
		owner.era_road_field.texture=staging.era_road_field.texture
	staging.materials = owner.materials
	# Primitive meshes are immutable during hidden assembly. Keep a bounded
	# table on the staging context, with no resources shared into its worker.
	staging.set_meta("assembly_boxes",{})
	staging.set_meta("assembly_cylinders",{})
	staging.set_meta("assembly_doric_shafts",{})
	staging.set_meta("assembly_ancient_windows",{})
	staging.set_meta("assembly_ancient_friezes",{})
	staging.set_meta("assembly_facades",{})
	staging.mesh_batcher = owner.mesh_batcher
	staging.bakery_smoke = owner.bakery_smoke
	staging.road_material = owner._shared_road_material()
	staging.promenade.materials = owner.promenade.materials
	staging.promenade.evening = owner.promenade.evening
	staging.promenade.concert = owner.promenade.concert
	staging.conservatory.glass_material = owner.conservatory.ensure_material()
	staging.conservatory.clockwork_glass_material = owner.conservatory.ensure_material(true)
	staging.conservatory.palace_glass_material = owner.conservatory.ensure_palace_material()
	staging.conservatory.roof_glass_material = owner.conservatory.ensure_roof_material()
	staging.conservatory.evening = owner.conservatory.evening
	staging.conservatory.response = owner.conservatory.response
	staging.light_phase = owner.light_phase
	staging.contact_material = owner.contact_material
	staging.terrain_surface.material = owner.terrain_surface.material
	staging.path_edge.material = owner.path_edge.material
	staging.water_field.texture = owner.water_field.texture
	staging.water_material=owner.water_material
	staging.ground_contact_field.texture = owner.ground_contact_field.texture
	staging.path_pebbles.meshes = owner.path_pebbles.meshes
	staging.path_pebbles.material = owner.path_pebbles.material
	staging.path_pebbles.detail = owner.path_pebbles.detail
	staging.foliage = owner.foliage
	staging.tree_meshes = owner.tree_meshes
	staging.resonance.arc_mesh = owner.resonance.arc_mesh
	staging.cafes.layer = Node3D.new()
	staging.add_child(staging.cafes.layer)
	staging.cafes.material = owner.cafes.material
	staging.cafes.meshes = owner.cafes.meshes
	staging.courtyards.source_parts=owner.courtyards.source_parts
	staging.courtyards.floor_material=owner.courtyards.floor_material
	staging.courtyards.stone_material=owner.courtyards.stone_material
	staging.courtyards.setup(staging)
	staging.buildings = Node3D.new()
	staging.landscape = Node3D.new()
	staging.roads_layer = Node3D.new()
	staging.water_layer = Node3D.new()
	staging.vegetation_layer = Node3D.new()
	staging.districts_layer = Node3D.new()
	staging.districts_fingerprint = owner.districts_fingerprint
	for layer: Node3D in [staging.buildings,staging.landscape,staging.roads_layer,staging.water_layer,staging.vegetation_layer,staging.meadow,staging.shore,staging.lilypads,staging.districts_layer]: staging.add_child(layer)
	staging.meadow.record_only = false
	staging.meadow.meshes = owner.meadow.meshes
	staging.meadow.materials = owner.meadow.materials
	staging.meadow.detail = owner.meadow.detail
	staging.meadow.water_field = owner.meadow.water_field
	staging.shore.record_only = false
	staging.shore.meshes = owner.shore.meshes
	staging.shore.materials = owner.shore.materials
	staging.shore.detail = owner.shore.detail
	staging.lilypads.record_only = false
	staging.lilypads.meshes = owner.lilypads.meshes
	staging.lilypads.materials = owner.lilypads.materials
	tasks.clear()
	task_index = 0
	staging.set_meta("result",result)
	for key: String in result.water.changes: tasks.append(["water_surface",key,result.water.changes[key]])
	if owner.districts_visible: tasks.append(["districts"])
	stats.worker_ms = result.worker_ms
	stats.worker_stages = result.worker_stages
	for change: Array in result.terrain_blocks: tasks.append(["terrain",change[0],change[1],change[2]])
	if bool(result.background_changed):
		var bg_batches: Dictionary = result.get("bg_batches", {})
		if bg_batches.is_empty():
			tasks.append(["background_trees"])
		else:
			for bg_key: String in bg_batches:
				tasks.append(["background_tree_batch", bg_key, bg_batches[bg_key]])
	var baked_houses: Dictionary = staging.get_meta("house_baked_meshes", {})
	for house: Dictionary in result.houses:
		if baked_houses.has(str(house.id)):
			tasks.append(["house_complete" if bool(owner.get_meta("hidden_load",false)) else "house_baked", house])
		elif bool(owner.get_meta("hidden_load",false)):tasks.append(["house_complete",house])
		else:
			tasks.append(["house",house])
			tasks.append(["house_merge",house])
			tasks.append(["house_colors",house])
			tasks.append(["house_resonance",house])
	for id: String in result.cafes.changes: tasks.append(["cafe",id,result.cafes.changes[id],result.cafes.live])
	for id: String in result.courtyards.changes: tasks.append(["courtyard",id,result.courtyards.changes[id],result.courtyards.live])
	for road: Dictionary in result.roads: tasks.append(["road",road,result.road_data[str(road.id)]])
	var rebuilt := {}
	for road: Dictionary in result.roads: rebuilt[str(road.id)] = true
	for road: Dictionary in staging.state.roads:
		if rebuilt.has(str(road.id)): continue
		if str(road.get("style","path"))=="promenade": continue
		var old: Node3D = owner.road_roots.get(str(road.id))
		if old != null and old.get_meta("pebbles_signature",[]) != result.pebbles[str(road.id)]: tasks.append(["pebbles",road])
	for block: Vector2i in staging.prepared_vegetation: tasks.append(["vegetation",block,staging.prepared_vegetation[block]])
	for block: Vector2i in staging.meadow.prepared_blocks: tasks.append(["meadow",block,staging.meadow.prepared_blocks[block]])
	for block: Vector2i in staging.shore.prepared_blocks: tasks.append(["shore",block,staging.shore.prepared_blocks[block]])
	for block: Vector2i in staging.lilypads.prepared_blocks: tasks.append(["lilypads",block,staging.lilypads.prepared_blocks[block]])

func _step(task: Array, slice_ms: float = 0.55) -> bool:
	var house_slice := clampf(slice_ms, 0.25, 10.0)
	match str(task[0]):
		"house_baked":
			preload("res://scripts/visual/city_creation_house_batch_commit.gd").commit(staging, task[1], staging.get_meta("house_baked_meshes")[str(task[1].id)], true)
			return true
		"house_complete":
			var baked_map: Dictionary = staging.get_meta("house_baked_meshes", {})
			if baked_map.has(str(task[1].id)):
				preload("res://scripts/visual/city_creation_house_batch_commit.gd").commit(staging, task[1], baked_map[str(task[1].id)], true)
				return true
			# Only the modal hidden load uses a larger per-house quantum. Resume
			# this same task when a complex house needs more than one quantum.
			return preload("res://scripts/visual/city_creation_hidden_house.gd").advance(staging,task[1])
		"water_surface":
			var node: MeshInstance3D = staging._triangles(staging.water_layer,task[2],Color.WHITE)
			node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.material_override=staging.water_material
			staging.water_components[str(task[1])]=node
		"districts": staging._rebuild_districts()
		"background_trees": staging._rebuild_background_trees()
		"background_tree_batch":
			staging.MeshPool.install_background_tree_batch(staging.landscape, str(task[1]), task[2], staging.foliage)
		"terrain":
			var block: Vector2i = task[1]
			var root: Node3D = staging.terrain_surface._build_block(task[2],block,task[3])
			# Invisible staging alone does not suppress physics picking.
			for body: StaticBody3D in root.find_children("*","StaticBody3D",true,false):
				body.collision_layer = 0
				body.collision_mask = 0
			staging.terrain_surface.add_child(root)
			staging.terrain_surface.blocks[block] = root
		"house":
			return staging._house_budgeted(task[1],house_slice)
		"house_merge":
			return staging.HouseAssembly.merge_prepared(staging,staging.house_roots[str(task[1].id)],task[1],house_slice)
		"house_colors":
			return staging.HouseAssembly.prepare_colors(staging,staging.house_roots[str(task[1].id)],task[1],house_slice)
		"house_resonance":
			var house: Dictionary = task[1]
			var root: Node3D = staging.house_roots[str(house.id)]
			staging.resonance.build(staging,house,root)
		"cafe":
			staging.cafes.install(staging,{"changes":{task[1]:task[2]},"live":task[3]})
		"courtyard":
			staging.courtyards.install(staging,{"changes":{task[1]:task[2]},"live":task[3]})
			for body: StaticBody3D in staging.courtyards.roots[task[1]].find_children("*","StaticBody3D",true,false):
				body.collision_layer=0
		"road":
			# Day/phrase state can change while CPU preparation runs. New shared
			# lamp materials inherit the live state at installation, not request time.
			staging.promenade.evening=staging.get_parent().promenade.evening
			staging.promenade.concert=staging.get_parent().promenade.concert
			var installer=preload("res://scripts/visual/city_creation_road_install.gd")
			var id:=str(task[1].id)
			if not staging.road_roots.has(id):staging.road_roots[id]=installer.begin(task[1],staging.roads_layer)
			return installer.advance(staging,task[1],task[2],staging.road_roots[id])
		"pebbles":
			var root := Node3D.new()
			root.name = "PebbleReplacement_"+str(task[1].id)
			staging.roads_layer.add_child(root)
			staging._update_road_pebbles(task[1],root)
			root.set_meta("replacement_id",str(task[1].id))
		"vegetation": staging._rebuild_vegetation_block(task[1],task[2])
		"meadow":
			var count := 0
			for records: Array in task[2].values(): count += records.size()
			if count == 0: return true
			var root := Node3D.new()
			var block: Vector2i = task[1]
			root.name = "Meadow_%d_%d" % [block.x,block.y]
			root.position = Vector3(block.x*8.0,0,block.y*8.0)
			root.set_meta("meadow_block",block)
			for part: String in task[2]: staging.meadow._make_batch(root,part,task[2][part])
			staging.meadow.add_child(root)
			staging.meadow.blocks[block] = root
		"shore":
			if task[2].is_empty(): return true
			var root := Node3D.new()
			var block: Vector2i = task[1]
			root.name = "Shore_%d_%d" % [block.x,block.y]
			root.position = Vector3(block.x*8.0,0,block.y*8.0)
			root.set_meta("candidates",task[2])
			for part: String in ["grass","reed","stone"]:
				var rows: Array = []
				for record: Dictionary in task[2]:
					if record.part == part: rows.append(record)
				staging.shore._make_batch(root,part,rows)
			staging.shore.add_child(root)
			staging.shore.blocks[block] = root

		"lilypads":
			if task[2].is_empty(): return true
			var root := Node3D.new()
			var block: Vector2i = task[1]
			root.name = "Pond_%d_%d" % [block.x,block.y]
			root.position = Vector3(block.x*8.0,0,block.y*8.0)
			root.set_meta("candidates",task[2])
			for part: String in ["leaf","flower"]:
				var rows: Array = []
				for record: Dictionary in task[2]:
					if record.part==part: rows.append(record)
				staging.lilypads._make_batch(root,part,rows)
			staging.lilypads.add_child(root)
			staging.lilypads.blocks[block] = root
	return true

func poll(owner: Node3D, budget_ms: float, allow_commit: bool) -> Dictionary:
	var start := Time.get_ticks_usec()
	if _worker_task_id >= 0 and WorkerThreadPool.is_task_completed(_worker_task_id):
		WorkerThreadPool.wait_for_task_completion(_worker_task_id)
		_worker_task_id = -1
		var result: Dictionary = _worker_holder.get("result", {})
		_worker_holder = {}
		if int(running.get_meta("generation")) != generation:
			_dispose_context(running)
			running = null
			stats.discarded = int(stats.get("discarded",0))+1
			_start_latest()
		else: _begin_staging(owner,result)
	var steps_done := 0
	var baked_map_ref: Dictionary = staging.get_meta("house_baked_meshes", {}) if staging != null else {}
	var is_hidden_load := bool(owner.get_meta("hidden_load", false))
	while staging != null and task_index < tasks.size() and float(Time.get_ticks_usec()-start)/1000.0 < budget_ms:
		var task_kind:=str(tasks[task_index][0])
		var remaining_ms := maxf(0.05, budget_ms - float(Time.get_ticks_usec()-start)/1000.0)
		if steps_done > 0:
			if is_hidden_load:
				if remaining_ms < 1.5 and task_kind in ["road", "house_complete", "cafe"]:
					break
			elif budget_ms >= 9.0:
				if task_kind == "road":
					var rnode: Node3D = staging.road_roots.get(str(tasks[task_index][1].id))
					var rphase: int = int(rnode.get_meta("road_install_phase", 0)) if rnode != null else 0
					if remaining_ms < (11.5 if rphase == 10 else 4.5):
						break
				elif task_kind == "cafe":
					break
				elif task_kind == "house_complete" and not baked_map_ref.has(str(tasks[task_index][1].id)):
					break
			elif remaining_ms < 2.2 and task_kind in ["road", "house_baked", "cafe"]:
				break
		var units:=_task_units(tasks[task_index])
		# Leaf tasks already split assembly/color/mesh work. Spend the actual
		# slice; a historical outlier must not serialize every cheap subdivision
		# into its own frame or prevent the first useful task from starting.
		var step_start := Time.get_ticks_usec()
		var task_complete := _step(tasks[task_index], remaining_ms)
		steps_done += 1
		var step_ms:=float(Time.get_ticks_usec()-step_start)/1000.
		var totals:Dictionary=stats.get_or_add("task_total_ms",{})
		totals[task_kind]=float(totals.get(task_kind,0.))+step_ms
		stats.last_step={"frame":Engine.get_process_frames(),"kind":task_kind,"ms":step_ms,"units":units}
		if units>0:
			_task_peak_ms[task_kind]=maxf(float(_task_peak_ms.get(task_kind,0.)),step_ms)
			_task_max_units[task_kind]=maxi(int(_task_max_units.get(task_kind,0)),units)
		if step_ms>_max_step_ms:stats.max_step_task=str(tasks[task_index][0])
		if task_complete: task_index += 1
		_max_step_ms = maxf(_max_step_ms,step_ms)
	var ready := staging != null and task_index == tasks.size()
	var committed := false
	stats["tasks_complete"] = task_index
	stats["tasks_total"] = tasks.size()
	var commit_limit: float = 1.0
	if ready and allow_commit and int(staging.get_meta("generation"))==generation and float(Time.get_ticks_usec()-start)/1000.0 < commit_limit:
		var step_start := Time.get_ticks_usec()
		_commit(owner)
		var step_ms:=float(Time.get_ticks_usec()-step_start)/1000.
		if step_ms>_max_step_ms:stats.max_step_task="commit"
		_max_step_ms = maxf(_max_step_ms,step_ms)
		committed = true
	var work_ms := float(Time.get_ticks_usec()-start)/1000.0
	stats.last_poll={"frame":Engine.get_process_frames(),"ms":work_ms}
	stats["max_poll_ms"]=maxf(float(stats.get("max_poll_ms",0.)),work_ms)
	_account_work(work_ms)
	_main_ms += work_ms
	stats["main_ms"] = _main_ms
	stats["max_step_ms"] = _max_step_ms
	return {"generation":generation,"committed_generation":committed_generation,"pending":_compiled_pending or _worker_task_id >= 0 or queued!=null or staging!=null,"ready":ready,"committed":committed,"work_ms":work_ms,"stats":stats.duplicate()}

func _replace(owner_roots: Dictionary, staged_roots: Dictionary, parent: Node3D, live: Dictionary) -> void:
	for key: Variant in owner_roots.keys():
		if not live.has(key) or staged_roots.has(key):
			var old: Node3D = owner_roots[key]
			old.get_parent().remove_child(old)
			old.queue_free()
			owner_roots.erase(key)
	for key: Variant in staged_roots:
		var root: Node3D = staged_roots[key]
		root.reparent(parent,false)
		owner_roots[key] = root

func _commit(owner: Node3D) -> void:
	hold_retirement_this_frame()
	var stages := {}
	var stage_start := Time.get_ticks_usec()
	var result: Dictionary = staging.get_meta("result")
	if int(staging.get_meta("generation"))!=generation: return
	# Publish this generation's height queries, visible triangles and picking
	# together. A discarded worker has never touched the live field or chunks.
	# The worker has joined and this staging context is retired below. Move
	# its complete derived solvers instead of cloning every road profile and
	# terrain history again inside the atomic publication frame.
	retired_solvers.append(owner.state._ground_terrain)
	retired_solvers.append(owner.state._terrain_protection)
	owner.state._ground_terrain=staging.state._ground_terrain
	owner.state._ground_revision = owner.state.revision
	owner.state._raw_ground_revision = owner.state.revision
	owner.state._road_heights=staging.state._road_heights
	owner.state._terrain_protection=staging.state._terrain_protection
	owner.state._terrain_protection.cafes.rebind_city(staging.state,owner.state)
	owner.state._courtyards=staging.state._courtyards
	owner.state._courtyard_plans_cache=staging.state._courtyard_plans_cache
	owner.state._courtyard_revision=owner.state.revision
	owner.state._site_blessings=staging.state._site_blessings
	owner.state._prosperity_revision=owner.state.revision
	preload("res://scripts/world/city_creation_street_wonder_plan.gd").adopt(owner.state,staging.state)
	if staging.state._synergy_revision == staging.state.revision:
		owner.state._synergy_buffs=staging.state._synergy_buffs
		owner.state._synergy_revision=owner.state.revision
	owner.state._growth_geometry_cache=staging.state._growth_geometry_cache
	owner.state._growth_geometry_revision=owner.state.revision
	staging.era_road_field.texture=owner.era_road_field.texture
	staging.era_road_field.upload()
	owner.era_road_field=staging.era_road_field
	owner.road_paving_seams = staging.road_paving_seams
	owner.path_edge.material = staging.path_edge.material
	owner._bind_era_road_field()
	var live_terrain := {}
	for block: Vector2i in owner.terrain_surface.blocks: live_terrain[block] = true
	for block: Vector2i in staging.terrain_surface.blocks: live_terrain[block] = true
	_replace(owner.terrain_surface.blocks,staging.terrain_surface.blocks,owner.terrain_surface,live_terrain)
	for root: Node3D in staging.terrain_surface.blocks.values():
		for body: StaticBody3D in root.find_children("*","StaticBody3D",true,false):
			body.collision_layer = 2
			body.collision_mask = 1
	owner.terrain_surface.fingerprints = staging.terrain_surface.fingerprints.duplicate()
	owner.terrain_surface.stats = staging.terrain_surface.stats.duplicate(true)
	owner.terrain_surface.stats.triangles = 0
	for root: Node3D in owner.terrain_surface.blocks.values():
		owner.terrain_surface.stats.triangles += int(root.get_meta("triangles"))
	staging.terrain_surface.blocks.clear()
	if bool(result.background_changed):
		owner._clear(owner.landscape)
		for child: Node in staging.landscape.get_children():
			child.reparent(owner.landscape,false)
		owner.background_height_signature = staging.background_height_signature
	stages.terrain_ms = float(Time.get_ticks_usec()-stage_start)/1000.0
	stage_start = Time.get_ticks_usec()
	if bool(result.water.changed):
		_replace(owner.water_components,staging.water_components,owner.water_layer,result.water.live)
		owner.water_fingerprint=int(result.water.fingerprint)
		var triangles := 0
		for surface: MeshInstance3D in owner.water_components.values():
			for index in range(surface.mesh.get_surface_count()): triangles+=surface.mesh.surface_get_array_index_len(index)/3
		owner.water_edit_stats={"changed":true,"elapsed_ms":float(result.water.get("prepare_ms",0.0)),"contours":result.water.contours,"triangles":triangles,"strokes":owner.state.waters.size(),"budgeted":true}
	else:
		owner.water_edit_stats=owner.water_edit_stats.duplicate()
		owner.water_edit_stats.changed=false
	staging.water_field.upload()
	staging.ground_contact_field.upload()
	owner.water_field=staging.water_field
	owner.water_field._state=owner.state
	owner.surface_height_field.publish(owner)
	# The retained texture arrays publish their dirty layers here, atomically
	# with geometry. Shared ground/grass/water bindings keep the same RID.
	stages.water_ms=float(Time.get_ticks_usec()-stage_start)/1000.0
	stage_start=Time.get_ticks_usec()
	var live_houses := {}
	var live_roads := {}
	for house: Dictionary in staging.state.houses: live_houses[str(house.id)] = true
	for road: Dictionary in staging.state.roads: live_roads[str(road.id)] = true
	var capture_road_history := road_history_view.before_publish(owner,_published_snapshot,staging.get_meta("snapshot"),staging,live_roads)
	for id: String in owner.house_roots:
		if not live_houses.has(id) or staging.house_roots.has(id): owner.resonance.forget(id)
	if owner.light_phase!=staging.light_phase:
		for root:Node3D in staging.house_roots.values():
			preload("res://scripts/visual/city_creation_phase_lamp.gd").apply(root,owner.light_phase)
	if owner.house_roots.is_empty() and owner.buildings.get_child_count() == 0 and not staging.house_roots.is_empty():
		var old_b: Node3D = owner.buildings
		var new_b: Node3D = staging.buildings
		new_b.reparent(owner, false)
		new_b.name = "Buildings"
		owner.buildings = new_b
		staging.buildings = old_b
		old_b.reparent(staging, false)
		for id: String in staging.house_roots:
			owner.house_roots[id] = staging.house_roots[id]
	else:
		_replace(owner.house_roots,staging.house_roots,owner.buildings,live_houses)
	_replace(owner.road_roots,staging.road_roots,owner.roads_layer,live_roads)
	for root: Node3D in staging.road_roots.values():
		var rbodies: Array = root.get_meta("_pick_bodies") if root.has_meta("_pick_bodies") else root.find_children("*","StaticBody3D",true,false)
		for body: StaticBody3D in rbodies:
			body.collision_layer=int(body.get_meta("pending_collision_layer",2))
	for id: String in staging.house_roots:
		owner.resonance.rigs[id] = staging.resonance.rigs[id]
		owner.resonance.build_count += 1
		var hroot: Node3D = staging.house_roots[id]
		var bodies: Array = hroot.get_meta("_pick_bodies") if hroot.has_meta("_pick_bodies") else hroot.find_children("*","StaticBody3D",true,false)
		for body: StaticBody3D in bodies:
			body.collision_layer = int(body.get_meta("pending_collision_layer",1))
			body.collision_mask = int(body.get_meta("pending_collision_mask",1))
	for root: Node3D in staging.roads_layer.get_children():
		if not root.has_meta("replacement_id"): continue
		var id := str(root.get_meta("replacement_id"))
		var old: Node3D = owner.road_roots[id].get_node_or_null("PathPebbles")
		if old != null:
			owner.road_roots[id].remove_child(old)
			old.queue_free()
		var pebbles := root.get_node("PathPebbles")
		pebbles.reparent(owner.road_roots[id],false)
		for field: String in ["pebbles","pebbles_signature"]: owner.road_roots[id].set_meta(field,root.get_meta(field))
	if capture_road_history: road_history_view.after_publish(owner,staging.get_meta("snapshot"),staging.ground_contact_field.tiled.images)
	stages.structures_ms = float(Time.get_ticks_usec()-stage_start)/1000.0
	stage_start = Time.get_ticks_usec()
	var live_blocks := {}
	for key: Variant in owner.vegetation_blocks: live_blocks[key] = true
	for key: Variant in staging.prepared_vegetation: live_blocks[key] = not staging.prepared_vegetation[key].is_empty()
	for key: Variant in live_blocks.keys():
		if not live_blocks[key]: live_blocks.erase(key)
	_replace(owner.vegetation_blocks,staging.vegetation_blocks,owner.vegetation_layer,live_blocks)
	live_blocks.clear()
	for key: Variant in owner.meadow.blocks: live_blocks[key] = true
	for key: Variant in staging.meadow.prepared_blocks:
		if staging.meadow.blocks.has(key): live_blocks[key] = true
		else:
			live_blocks.erase(key)
			owner.meadow.block_counts.erase(key)
			owner.meadow.base_counts.erase(key)
	_replace(owner.meadow.blocks,staging.meadow.blocks,owner.meadow,live_blocks)
	# The camera may have moved while the worker and staging batches ran.
	owner.meadow.apply_view_detail()
	live_blocks.clear()
	for key: Variant in owner.shore.blocks: live_blocks[key] = true
	for key: Variant in staging.shore.prepared_blocks:
		if staging.shore.blocks.has(key): live_blocks[key] = true
		else:
			live_blocks.erase(key)
			owner.shore.counts.erase(key)
	_replace(owner.shore.blocks,staging.shore.blocks,owner.shore,live_blocks)
	live_blocks.clear()
	for key: Variant in owner.lilypads.blocks: live_blocks[key] = true
	for key: Variant in staging.lilypads.prepared_blocks:
		if staging.lilypads.blocks.has(key): live_blocks[key] = true
		else: live_blocks.erase(key)
	_replace(owner.lilypads.blocks,staging.lilypads.blocks,owner.lilypads,live_blocks)
	owner.lilypads.fingerprints.merge(staging.lilypads.fingerprints,true)
	owner.lilypads._geometry = staging.lilypads._geometry
	owner.lilypads.last_changed = staging.lilypads.last_changed
	owner.lilypads.elapsed_ms = staging.lilypads.elapsed_ms

	owner.ground_contact_field = staging.ground_contact_field
	owner.building_context = staging.building_context
	owner.building_input_signature = staging.building_input_signature
	owner.state._junctions = staging.state._junctions
	owner._bind_ground_contact_field()
	stages.nature_ms = float(Time.get_ticks_usec()-stage_start)/1000.0
	stage_start = Time.get_ticks_usec()
	for id: String in staging.house_fingerprints.keys():
		if not live_houses.has(id): staging.house_fingerprints.erase(id)
	for id: String in staging.road_fingerprints.keys():
		if not live_roads.has(id):
			staging.road_fingerprints.erase(id)
			staging.road_water_signatures.erase(id)
			staging.path_edge.planar_cache.erase(id)
	owner.path_edge.planar_cache=staging.path_edge.planar_cache
	for field: String in ROAD_FIELDS+VEGETATION_FIELDS+["house_fingerprints","road_fingerprints","road_layout_signature","vegetation_obstacle_signature"]: owner.set(field,staging.get(field))
	owner.state._region_plant_visibility=owner.vegetation_visibility;owner.state._region_visibility_revision=owner.state.revision
	var live_plants := {}
	for plant: Dictionary in staging.state.plants: live_plants[str(plant.id)] = true
	for id: String in owner.meadow.plant_candidates.keys():
		if live_plants.has(id): continue
		owner.meadow._evict_plant_samples(owner.meadow.plant_candidates[id])
		owner.meadow.plant_candidates.erase(id)
		owner.meadow.plant_candidate_fingerprints.erase(id)
	for field: String in MEADOW_FIELDS:_merge_value_cache(owner.meadow.get(field),staging.meadow.get(field))
	owner.meadow.palace_centers=staging.meadow.palace_centers.duplicate()
	for field: String in SHORE_FIELDS:_merge_value_cache(owner.shore.get(field),staging.shore.get(field))
	for id: String in owner.meadow.entrance_cache.keys():
		if not live_houses.has(id): owner.meadow.entrance_cache.erase(id)
	for id: String in owner.shore._entrance_cache.keys():
		if not live_houses.has(id): owner.shore._entrance_cache.erase(id)
	owner.meadow.last_changed = staging.meadow.last_changed
	owner.meadow.elapsed_ms = staging.meadow.elapsed_ms
	owner.meadow.stage_ms = staging.meadow.stage_ms
	owner.shore.last_changed = staging.shore.last_changed
	owner.shore.elapsed_ms = staging.shore.elapsed_ms
	owner.shore._geometry = staging.shore._geometry
	for field:String in owner.path_pebbles.CACHE_FIELDS:
		var prior:Variant=owner.path_pebbles.get(field);var incoming:Variant=staging.path_pebbles.get(field)
		if not is_same(prior,incoming):retired_values.append(prior)
		owner.path_pebbles.set(field,incoming)
	owner.path_pebbles.batches.append_array(staging.path_pebbles.batches)
	owner.path_pebbles.apply_view_detail()
	owner.path_pebbles.city = owner.state
	owner.promenade.adopt_clearance(staging.promenade,owner.state)
	owner.era_streets._cache=staging.era_streets._cache
	owner.era_streets._cache_signatures=staging.era_streets._cache_signatures
	stages.caches_ms = float(Time.get_ticks_usec()-stage_start)/1000.0
	stage_start = Time.get_ticks_usec()
	# A newer held brush may already be on screen while this older committed
	# stroke is prepared. Publishing it must not erase the newer live draft.
	if not bool(owner.preview.get_meta("live_road_draft",false)): owner.clear_preview()
	if owner.districts_visible and staging.districts_fingerprint != owner.districts_fingerprint:
		owner._clear(owner.districts_layer)
		for child: Node in staging.districts_layer.get_children(): child.reparent(owner.districts_layer,false)
		owner.districts_fingerprint = staging.districts_fingerprint
	owner.quality_visual.adopt_geometry(staging.quality_visual,owner)
	owner.house_geometry_cache=staging.house_geometry_cache
	owner._house_dependency_global=staging._house_dependency_global
	owner.state._frontage_cache=staging.state._frontage_cache.duplicate()
	owner.set_meta("render_frontage_seed",preload("res://scripts/visual/city_creation_prepared_frontages.gd").render_seed(staging.state))
	owner._entrance_views=staging._entrance_views.duplicate()
	owner._passage_views=staging._passage_views.duplicate()
	owner._frontage_views=staging._frontage_views.duplicate()
	owner.music_catalog=result.music_catalog
	owner._entrance_view_key=[owner.state.get_instance_id(),owner.state.revision]
	owner.craft.adopt_layouts(staging.craft,owner)
	if not staging.house_roots.is_empty() or not owner.state.house_improvements.is_empty():
		owner.update_craft_progress()
	stages.craft_ms = float(Time.get_ticks_usec()-stage_start)/1000.0
	stage_start = Time.get_ticks_usec()
	_replace(owner.cafes.roots,staging.cafes.roots,owner.cafes.layer,result.cafes.live)
	for id: String in staging.cafes.fingerprints.keys():
		if not result.cafes.live.has(id): staging.cafes.fingerprints.erase(id)
	for id: String in staging.cafes.placement_inputs.keys():
		if not result.cafes.live.has(id): staging.cafes.placement_inputs.erase(id)
	owner.cafes.fingerprints = staging.cafes.fingerprints
	owner.cafes.placement_inputs = staging.cafes.placement_inputs
	owner.cafes.last_revision = int(owner.state.revision)
	owner.cafes.build_count += staging.cafes.build_count
	stages.cafe_ms = float(Time.get_ticks_usec()-stage_start)/1000.0
	stage_start = Time.get_ticks_usec()
	_replace(owner.courtyards.roots,staging.courtyards.roots,owner.courtyards.layer,result.courtyards.live)
	for root: Node3D in staging.courtyards.roots.values():
		for body: StaticBody3D in root.find_children("*","StaticBody3D",true,false): body.collision_layer=4
	owner.courtyards.fingerprints=staging.courtyards.fingerprints.duplicate()
	owner.courtyards.build_count+=staging.courtyards.build_count
	stages.courtyard_ms=float(Time.get_ticks_usec()-stage_start)/1000.0
	stage_start = Time.get_ticks_usec()
	owner.rebuild_stats = staging.rebuild_stats.duplicate()
	owner.rebuild_stats["architecture"] = owner.building_context.stats.duplicate()
	owner.rebuild_stats["contact_field"] = owner.ground_contact_field.stats.duplicate()
	owner.rebuild_stats["terrain"] = owner.terrain_surface.stats.duplicate(true)
	owner.rebuild_stats["water_field"] = owner.water_field.diagnostics()
	owner.rebuild_stats["water"] = owner.water_edit_stats.duplicate()
	owner.rebuild_stats.merge({"houses_changed":result.houses.size(),"roads_changed":result.roads.size(),"worker_ms":result.worker_ms,"budgeted":true},true)
	var committed_changes: Dictionary = staging.get_meta("changes",{})
	owner.rebuild_stats["change_labels"] = committed_changes.get("labels",[]).duplicate()
	owner.rebuild_stats["change_counts"] = committed_changes.get("counts",{}).duplicate()
	committed_generation = generation
	retired_values.append(_published_snapshot)
	_published_snapshot = staging.get_meta("snapshot")
	_record_published_ground(owner.state)
	_published_services=preload("res://scripts/visual/city_creation_local_service_cache.gd").capture(owner)
	stats.hidden_house_ms=staging.get_meta("hidden_house_timings",{})
	stats.road_install_stages=staging.rebuild_stats.get("road_install_stages",{}).duplicate(true)
	stats.assembly_box_recipes=Dictionary(staging.get_meta("assembly_boxes")).size()
	stats.assembly_doric_recipes=Dictionary(staging.get_meta("assembly_doric_shafts")).size()
	_discard_staging(true)
	stages.dispose_ms = float(Time.get_ticks_usec()-stage_start)/1000.0
	stats.commit_stages = stages

func _discard_staging(retire:bool=false) -> void:
	if staging == null: return
	if retire:
		staging.set_process(false);retired_contexts.append(staging)
	else:_dispose_context(staging)
	staging = null
	tasks.clear()
	task_index = 0

func _dispose_context(context: Node3D) -> void:
	if context == null: return
	# Keep the private snapshot alive past Node/GPU disposal. Its pure CPU
	# solvers otherwise recursively free inside the last component's destructor.
	if context.state!=null:retired_values.append(context.state)
	# Worker results and upload records are also value-only. The native meshes
	# already own their installed buffers; these are preparation-side copies.
	for key:String in ["snapshot","changes","result","clockwork_roofs","modern_parts","house_assembly_plans","house_baked_meshes"]:
		if context.has_meta(key):retired_values.append(context.get_meta(key))
	for component:Node3D in [context.meadow,context.shore,context.lilypads]:
		if component!=null:retired_values.append(component.prepared_blocks)
	if context.shore!=null:retired_values.append(context.shore._query_masks)
	retired_values.append(context.highland._plans);retired_values.append(context.highland._blockers)
	if context.meadow != null and context.meadow.get_parent() == null: context.meadow.free()
	if context.shore != null and context.shore.get_parent() == null: context.shore.free()
	if context.lilypads != null and context.lilypads.get_parent() == null: context.lilypads.free()
	if context.wildlife != null and context.wildlife.get_parent() == null: context.wildlife.free()
	if context.get_parent() != null: context.get_parent().remove_child(context)
	context.free()

func cancel() -> void:
	road_history_view.clear()
	generation += 1
	_compiled_pending = false
	_discard_staging()
	if queued != null:
		_dispose_context(queued)
		queued = null

func close() -> void:
	cancel()
	if _worker_task_id >= 0:
		WorkerThreadPool.wait_for_task_completion(_worker_task_id)
		_worker_task_id = -1
		_worker_holder = {}
		_dispose_context(running)
		running = null
	for context:Node3D in retired_contexts:_dispose_context(context)
	retired_contexts.clear()
	_cpu_retirement.enqueue(retired_values);retired_values=[]
	_cpu_retirement.enqueue(retired_solvers);retired_solvers=[]
	_cpu_retirement.close()
