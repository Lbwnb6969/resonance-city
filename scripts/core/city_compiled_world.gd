extends RefCounted
## Immutable derived artifact container produced once per compilation generation
## by CityWorldCompiler and consumed by both Renderer and Life without repeating
## ground_solver, frontages, arcade_plan, or courtyards.

var generation := 0
var revision := -1
var change_set: Dictionary = {}
var cancelled := false

# Single Stage-1 derived truth (read-only after Stage 1 completes).
var compiled_state: RefCounted
var ground_terrain: RefCounted
var road_heights: RefCounted
var terrain_protection: RefCounted
var courtyards: RefCounted
var courtyard_plans: Array = []
var frontage_cache: Dictionary = {}
var prepared_frontages: Dictionary = {}
var frontage_signature := 0
var frontage_reused := 0
var frontage_neighborhoods: Dictionary = {}
var prepared_arcade_obstacles: Variant = null
var prepared_arcade_faces: Dictionary = {}

# Stage-2 parallel outputs.
var render_context: Node3D
var render_result: Dictionary = {}
var network: RefCounted
var life_signature: Array = []
var life_input_snapshot: Dictionary = {}

# Telemetry.
var ground_solver_runs := 0
var core_stages: Dictionary = {}
var render_prep_ms := 0.0
var life_prep_ms := 0.0
var worker_total_ms := 0.0


func _init(gen: int = 0, rev: int = -1, changes: Dictionary = {}) -> void:
	generation = gen
	revision = rev
	change_set = changes


func capture_core(city: RefCounted, frontages_ms: float, ground_ms: float, core_total_ms: float) -> void:
	compiled_state = city
	ground_terrain = city._ground_terrain
	road_heights = city._road_heights
	terrain_protection = city._terrain_protection
	courtyards = city._courtyards
	courtyard_plans = city._courtyard_plans_cache
	frontage_cache = city._frontage_cache
	prepared_frontages = city.get_meta("prepared_frontages", {})
	frontage_signature = int(city.get_meta("prepared_frontage_signature", 0))
	frontage_reused = int(city.get_meta("frontage_reused", 0))
	frontage_neighborhoods = city.get_meta("frontage_neighborhoods", {})
	if city.has_meta("prepared_arcade_obstacles"):
		prepared_arcade_obstacles = city.get_meta("prepared_arcade_obstacles")
	if city.has_meta("prepared_arcade_faces"):
		prepared_arcade_faces = city.get_meta("prepared_arcade_faces")
	ground_solver_runs = 1
	core_stages = {
		"frontages_ms": frontages_ms,
		"ground_solver_ms": ground_ms,
		"core_total_ms": core_total_ms,
		"ground_solver_runs": 1,
	}


func bind_readonly_core_to(target_city: RefCounted) -> void:
	target_city._ground_terrain = ground_terrain
	target_city._road_heights = road_heights
	target_city._terrain_protection = terrain_protection
	target_city._courtyards = courtyards
	target_city._courtyard_plans_cache = courtyard_plans
	target_city._ground_revision = target_city.revision
	target_city._raw_ground_revision = target_city.revision
	target_city._courtyard_revision = target_city.revision
	target_city._frontage_cache = frontage_cache
	target_city.set_meta("prepared_frontages", prepared_frontages)
	target_city.set_meta("prepared_frontage_signature", frontage_signature)
	target_city.set_meta("frontage_reused", frontage_reused)
	target_city.set_meta("frontage_neighborhoods", frontage_neighborhoods)
	if prepared_arcade_obstacles != null:
		target_city.set_meta("prepared_arcade_obstacles", prepared_arcade_obstacles)
	# Each parallel consumer gets its own private arcade face cache dict so
	# RenderPrep and LifePrep never write the same Dictionary concurrently.
	target_city.set_meta("prepared_arcade_faces", {})
