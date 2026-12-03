extends RefCounted
## One lane derivation builds a new set of immutable approach proofs. Compare
## only the collision and support inputs actually touched by each approach.
const Corridor = preload("res://scripts/world/city_creation_entry_corridor.gd")
const Height = preload("res://scripts/world/city_creation_entry_height.gd")
const Boats = preload("res://scripts/world/city_creation_boathouse_plan.gd")
const Decks = preload("res://scripts/world/city_creation_tea_deck_plan.gd")

class Seed extends RefCounted:
	var waters: Array
	var terrain_policy: bool
	var proofs: Dictionary = {}

var seed := Seed.new()
var previous: Seed
var can_cache: bool
var hits := 0
var misses := 0
var fallback := 0

func _init(city: RefCounted = null, saved: Seed = null) -> void:
	if city == null:
		return
	# Structured street overrides read further geometry than a local door's
	# sampling window. Let the original solver handle those cities.
	can_cache = Boats.all(city).is_empty() and Decks.all(city).is_empty() and city.Roundabouts.all(city.roads).is_empty()
	if not can_cache:
		return
	seed.waters = city.waters.duplicate(true)
	seed.terrain_policy = city.TerrainPolicy.enabled(city)
	if saved != null and saved.waters == seed.waters and saved.terrain_policy == seed.terrain_policy:
		previous = saved

func fork_worker() -> RefCounted:
	var child: RefCounted = get_script().new(null, null)
	child.can_cache = can_cache
	child.previous = previous
	return child

func assess(city: RefCounted, house: Dictionary, entry: Dictionary, target: Vector2, road: Dictionary, obstacles: RefCounted) -> Dictionary:
	if not can_cache or entry.get("passage", false) or (not entry.active and city.house_era(house) == "modern_eco"):
		fallback += 1
		return Height.assess(city, house, entry, target, road, obstacles)
	var path := Corridor.path_for(entry, target, .18)
	var candidates: Array = obstacles.along(path, Corridor.HALF_WIDTH)
	var bounds := Rect2(path[0], Vector2.ZERO)
	for at: Vector2 in path:
		bounds = bounds.expand(at)
	bounds = bounds.grow(Corridor.HALF_WIDTH + .002)
	var id := [house.id, entry.cell_id, entry.side, road.id, target]
	var inputs := [entry, float(house.get("base_y", 0.0)), road, candidates,
		_ground_values(city._ground_terrain, bounds), _street_inputs(city._road_heights, bounds)]
	if entry.active:
		# EntryHeight consumes the porch's tread count and bottom height.
		# Both derive from this sample and base_y, including outside the corridor.
		inputs.append(city.street_height(city.Frontage.porch_probe(entry)))
	var old: Dictionary = seed.proofs.get(id, {})
	if old.is_empty() and previous != null:
		old = previous.proofs.get(id, {})
	if not old.is_empty() and old.inputs == inputs:
		hits += 1
		seed.proofs[id] = old
		return old.result.duplicate(true)
	misses += 1
	var result := Height.assess(city, house, entry, target, road, candidates)
	inputs[0] = entry.duplicate(true)
	inputs[2] = road.duplicate(true)
	seed.proofs[id] = {"inputs": inputs, "result": result.duplicate(true)}
	return result

static func _ground_values(ground: RefCounted, bounds: Rect2) -> PackedFloat32Array:
	# Terrain queries interpolate one triangle, reading the four surrounding
	# vertices. Include the extra row/column and the same clamped edge cells.
	var last := Vector2(ground.COLUMNS - 1, ground.ROWS - 1)
	var low := Vector2i(((bounds.position - ground.LAND_RECT.position) / ground.STEP).clamp(Vector2.ZERO, last).floor())
	var high := Vector2i(((bounds.end - ground.LAND_RECT.position) / ground.STEP).clamp(Vector2.ZERO, last).floor())
	low = low.min(Vector2i(last) - Vector2i.ONE)
	high = (high + Vector2i.ONE).min(Vector2i(last))
	var values := PackedFloat32Array()
	for z in range(low.y, high.y + 1):
		var base: int = z * ground.COLUMNS
		values.append_array(ground.vertices.slice(base + low.x, base + high.x + 1))
	return values

static func _street_inputs(heights: RefCounted, bounds: Rect2) -> Array:
	var low := Vector2i((bounds.position / heights.QUERY_BIN_SIZE).floor())
	var high := Vector2i((bounds.end / heights.QUERY_BIN_SIZE).floor())
	var tiles: Array = []
	var profiles: Dictionary = {}
	var flats: Dictionary = {}
	for z in range(low.y, high.y + 1):
		for x in range(low.x, high.x + 1):
			var key := Vector2i(x, z)
			var coarse := Vector2i((Vector2(key) * heights.QUERY_BIN_SIZE / heights.BIN_SIZE).floor())
			flats[coarse] = heights._flat_bins.get(coarse)
			var rows: Array = heights._query_bins.get(key, [])
			tiles.append([rows, heights._constant_bins.get(key)])
			for row: Dictionary in rows:
				var profile: Dictionary = heights.profiles[row.road]
				if not profiles.has(row.road):
					profiles[row.road] = {"samples": {}, "cuts": profile.stepping_cuts, "runs": profile.stepping_runs}
				# Both surface_at and height_at interpolate just these two samples.
				var samples: Dictionary = profiles[row.road].samples
				for index in range(int(row.index), int(row.index) + 2):
					var sample: Dictionary = profile.samples[index]
					samples[index] = [sample.distance, sample.y]
	return [tiles, flats, profiles]
