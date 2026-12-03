extends RefCounted
## Unified background compilation pipeline (WorldCompiler) using WorkerThreadPool.
## Stage 1 derives Terrain/RoadHeights/Frontages/Courtyards ONCE per generation.
## Stage 2 fans out RenderPrep and LifePrep in parallel on WorkerThreadPool.

const CompiledWorld := preload("res://scripts/core/city_compiled_world.gd")
const Ticket := preload("res://scripts/world/city_creation_preparation_ticket.gd")
const ArcadePlan := preload("res://scripts/world/city_creation_arcade_plan.gd")
const PreparedFrontages := preload("res://scripts/visual/city_creation_prepared_frontages.gd")
const Network := preload("res://scripts/world/city_creation_network.gd")

var generation := 0
var _mutex := Mutex.new()
var _running_job: Dictionary = {}
var _queued_owner_town: Node3D
var _queued_owner_life: Node3D
var _queued_input: Dictionary = {}
var _active_ticket: RefCounted
var last_submit_stats: Dictionary = {}


func submit(town: Node3D, life: Node3D) -> int:
	if town == null or life == null or town.state == null:
		return generation
	var t0 := Time.get_ticks_usec()
	if _active_ticket != null:
		_active_ticket.cancel()
	generation += 1
	var ticket := Ticket.new()
	_active_ticket = ticket

	var t1 := Time.get_ticks_usec()
	var render_input: Dictionary = town.prepare_compiler_input(generation)
	var t2 := Time.get_ticks_usec()
	var life_input: Dictionary = life.prepare_compiler_input(generation, render_input.cow_snapshot, ticket)
	var t3 := Time.get_ticks_usec()
	var request := {
		"generation": generation,
		"revision": int(town.state.revision),
		"ticket": ticket,
		"render_input": render_input,
		"life_input": life_input,
		"render_handed_off": false,
		"render_done": false,
		"life_done": false,
		"compiled": CompiledWorld.new(generation, int(town.state.revision), render_input.changes),
	}
	request.compiled.render_context = render_input.context
	request.compiled.life_input_snapshot = render_input.cow_snapshot

	if _running_job.is_empty():
		_start_job(request)
	else:
		_dispose_queued(town)
		_queued_owner_town = town
		_queued_owner_life = life
		_queued_input = request
	var t4 := Time.get_ticks_usec()
	last_submit_stats = {
		"render_input_ms": float(t2 - t1) / 1000.0,
		"life_input_ms": float(t3 - t2) / 1000.0,
		"start_ms": float(t4 - t3) / 1000.0,
		"total_ms": float(t4 - t0) / 1000.0,
	}
	return generation


func poll(town: Node3D, life: Node3D) -> void:
	if _running_job.is_empty():
		if not _queued_input.is_empty():
			var next_job := _queued_input
			_queued_input = {}
			_queued_owner_town = null
			_queued_owner_life = null
			_start_job(next_job)
		return

	var job := _running_job
	var is_current := int(job.generation) == generation
	var render_ready := false
	_mutex.lock()
	render_ready = bool(job.render_done) and not bool(job.render_handed_off)
	_mutex.unlock()

	if render_ready and is_current and not bool(job.compiled.cancelled):
		job.render_handed_off = true
		if town != null and town.budget_rebuild != null:
			town.budget_rebuild.adopt_compiled_render(town, job.compiled)

	var task_id: int = int(job.task_id)
	if not WorkerThreadPool.is_task_completed(task_id):
		return
	WorkerThreadPool.wait_for_task_completion(task_id)
	_running_job = {}

	var compiled: RefCounted = job.compiled
	if int(job.generation) != generation or compiled.cancelled:
		if not bool(job.render_handed_off) and town != null and town.budget_rebuild != null:
			town.budget_rebuild.retire_superseded_context(compiled.render_context)
		if life != null and compiled.network != null and compiled.network.prepare_stats.get("cancelled", false):
			life.budget_cancelled_jobs += 1
		if not _queued_input.is_empty():
			var next_job := _queued_input
			_queued_input = {}
			_queued_owner_town = null
			_queued_owner_life = null
			_start_job(next_job)
		return

	if not bool(job.render_handed_off) and town != null and town.budget_rebuild != null:
		job.render_handed_off = true
		town.budget_rebuild.adopt_compiled_render(town, compiled)
	if life != null:
		life.adopt_compiled_network(compiled)


func pending() -> bool:
	return not _running_job.is_empty() or not _queued_input.is_empty()


func cancel(town: Node3D = null) -> void:
	if _active_ticket != null:
		_active_ticket.cancel()
		_active_ticket = null
	generation += 1
	_dispose_queued(town)


func close(town: Node3D = null) -> void:
	cancel(town)
	if not _running_job.is_empty():
		var job := _running_job
		_running_job = {}
		WorkerThreadPool.wait_for_task_completion(int(job.task_id))
		if not bool(job.render_handed_off) and town != null and town.budget_rebuild != null:
			town.budget_rebuild.retire_superseded_context(job.compiled.render_context)


func _dispose_queued(town: Node3D) -> void:
	if _queued_input.is_empty():
		return
	var target_town := town if town != null else _queued_owner_town
	if target_town != null and target_town.budget_rebuild != null:
		target_town.budget_rebuild.retire_superseded_context(_queued_input.compiled.render_context)
	_queued_input = {}
	_queued_owner_town = null
	_queued_owner_life = null


func _start_job(job: Dictionary) -> void:
	_running_job = job
	job["task_id"] = WorkerThreadPool.add_task(_run_pipeline.bind(job), true, "CityWorldCompiler")


func _run_pipeline(job: Dictionary) -> void:
	var began := Time.get_ticks_usec()
	var compiled: RefCounted = job.compiled
	var ticket: RefCounted = job.ticket
	var context: Node3D = compiled.render_context
	var city: RefCounted = context.state

	if ticket.cancelled():
		compiled.cancelled = true
		return

	# Stage 1: Single authoritative derivation shared by Renderer and Life.
	var core_began := Time.get_ticks_usec()
	var stage_began := core_began
	ArcadePlan.prepare_obstacles(city)
	PreparedFrontages.prepare(city, context.get_meta("render_frontage_seed", {}))
	var frontages_ms := float(Time.get_ticks_usec() - stage_began) / 1000.0
	if ticket.cancelled():
		compiled.cancelled = true
		return

	stage_began = Time.get_ticks_usec()
	city.prepare_ground_height()
	city.courtyard_plans()
	var ground_ms := float(Time.get_ticks_usec() - stage_began) / 1000.0
	var core_total_ms := float(Time.get_ticks_usec() - core_began) / 1000.0
	compiled.capture_core(city, frontages_ms, ground_ms, core_total_ms)
	if ticket.cancelled():
		compiled.cancelled = true
		return

	# Stage 2: Parallel fan-out of LifePrep and RenderPrep on WorkerThreadPool.
	var life_input: Dictionary = job.life_input
	var life_holder := {"network": null, "ms": 0.0}
	var life_task_id := WorkerThreadPool.add_task(
		_run_life_stage.bind(compiled, life_input, life_holder),
		true,
		"CityWorldCompiler:Life"
	)

	var render_began := Time.get_ticks_usec()
	var budget_script: GDScript = job.render_input.budget_script
	var render_result: Dictionary = budget_script.work_compiled(context, compiled, ticket)
	compiled.render_prep_ms = float(Time.get_ticks_usec() - render_began) / 1000.0
	compiled.render_result = render_result

	_mutex.lock()
	job.render_done = not ticket.cancelled()
	_mutex.unlock()

	WorkerThreadPool.wait_for_task_completion(life_task_id)
	compiled.network = life_holder.network
	compiled.life_prep_ms = float(life_holder.ms)
	if ticket.cancelled():
		compiled.cancelled = true

	_mutex.lock()
	job.life_done = true
	_mutex.unlock()
	compiled.worker_total_ms = float(Time.get_ticks_usec() - began) / 1000.0


func _run_life_stage(compiled: RefCounted, life_input: Dictionary, holder: Dictionary) -> void:
	var began := Time.get_ticks_usec()
	var network := Network.new()
	network.prepare_from_compiled(compiled, life_input)
	holder.network = network
	holder.ms = float(Time.get_ticks_usec() - began) / 1000.0
