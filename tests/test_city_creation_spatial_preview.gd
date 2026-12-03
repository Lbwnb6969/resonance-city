extends SceneTree
const State = preload("res://scripts/world/city_creation_state.gd")
const Brush = preload("res://scripts/world/city_creation_build_brush.gd")
const Plans = preload("res://scripts/world/city_creation_chemistry_preview.gd")
const PlacedPlan = preload("res://scripts/world/city_creation_placed_landmarks.gd")
const Wildlife = preload("res://scripts/visual/city_creation_wildlife.gd")

var checks := 0
var failures: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		push_error(label)

func run() -> void:
	# 1. Free-mode waterfront house hover previews V7 waterfront space without mutating source
	var city := State.new()
	city.initialize_free()
	Brush.select(city, "pastoral", "portico")
	var snap_before := var_to_bytes(city.snapshot())
	var undo_before := city._undo.size()
	var river_x: float = city.river_x(0.0)
	var wf_rows: Array = Plans.building(city, {"valid": true, "new_house": Vector2(river_x - 3.6, 0.0)})
	check(wf_rows.any(func(r: Dictionary) -> bool: return str(r.kind) == "space_waterfront"), "hovering house near river previews V7 space_waterfront")
	check(wf_rows.all(func(r: Dictionary) -> bool: return r.at.is_finite() and not r.lines.is_empty()), "waterfront preview outlines are finite and non-empty")
	check(var_to_bytes(city.snapshot()) == snap_before and city._undo.size() == undo_before, "V7 building preview never mutates State or Undo")

	# 2. Free-mode artisan workshop hover previews V7 artisan forecourt
	Brush.select(city, "clockwork", "sawtooth_atrium")
	var art_rows: Array = Plans.building(city, {"valid": true, "new_house": Vector2(-18.0, 4.0)})
	check(art_rows.any(func(r: Dictionary) -> bool: return str(r.kind) == "space_artisan"), "hovering sawtooth_atrium previews V7 space_artisan forecourt")

	# 3. Road stroke connecting an existing riverside house's river-facing front door previews road-linked waterfront
	Brush.select(city, "pastoral", "townhouse")
	var placed_wf: Dictionary = city.add_house(Vector2(river_x - 4.6, 0.0))
	check(bool(placed_wf.get("ok", false)) and city.rotate_house(placed_wf.house_id, PI * 0.5).ok, "place and orient riverside house toward river")
	var before_road := var_to_bytes(city.snapshot())
	var road_rows: Array = Plans.road(city, [Vector2(river_x - 3.0, -3.5), Vector2(river_x - 3.0, 3.5)] as Array[Vector2], 1.25, "path", true)
	check(road_rows.any(func(r: Dictionary) -> bool: return str(r.kind) == "space_waterfront" and str(r.label).contains("接通亲水岸线")), "road stroke previews road-linked waterfront in player-friendly wording: " + str(road_rows.map(func(r): return [r.kind, r.label])))
	check(var_to_bytes(city.snapshot()) == before_road, "V7 road preview never mutates State")

	# 4. Legacy mode never emits V7 free-only space preview rows
	var legacy := State.new()
	legacy.initialize()
	var legacy_rows: Array = Plans.building(legacy, {"valid": true, "new_house": Vector2(legacy.river_x(6.0) - 3.6, 6.0)})
	check(not legacy_rows.any(func(r: Dictionary) -> bool: return str(r.kind).begins_with("space_")), "legacy city stays isolated from free V7 space previews")

	# 5. Wildlife expands perches & nectar habitats for placed independent landmarks
	var fauna := Wildlife.new()
	root.add_child(fauna)
	fauna.set_process(false)
	fauna.setup(city)
	var base_perches: int = fauna._perches.size()
	var base_nectars: int = fauna._nectars.size()
	check(PlacedPlan.place(city, "courtyard", Vector2(-14.0, -10.0), 0.0).ok, "place courtyard landmark for wildlife habitat check")
	fauna.refresh_habitats()
	check(fauna._perches.size() == base_perches + 1, "placed landmark adds rooftop bird perch")
	check(fauna._nectars.size() == base_nectars + 2, "hanging garden landmark adds two nectar habitats")
	fauna.queue_free()
	await process_frame

	print("SPATIAL_PREVIEW_AND_SIM ", JSON.stringify({"ok": failures.is_empty(), "checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
