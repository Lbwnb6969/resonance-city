extends RefCounted
const Frame=preload("res://scripts/world/city_creation_house_frame.gd")
## Immutable edit labels for staged simulation/render preparation.
## The producer records both old and new support bounds; consumers decide how
## far to propagate them. This mirrors CS2's explicit change tags without
## sharing live Nodes or GPU resources with worker threads.

const DOMAINS := ["houses", "roads", "waters", "terrain", "plants","landmarks","plazas"]
const PLANTING_GROUND_ROADS := 1

static func cow_snapshot(state: RefCounted) -> Dictionary:
	# Zero full-city deep copy: outer arrays are shallow-copied, and State COW
	# replaces modified rows rather than mutating committed row Dictionaries.
	var result := {
		"revision": int(state.revision),
		"terrain_policy": state.terrain_policy,
		"music_mode": state.music_mode,
		"houses": state.houses.duplicate(false),
		"roads": state.roads.duplicate(false),
		"waters": state.waters.duplicate(false),
		"terrain": state.terrain_strokes.duplicate(false),
		"plants": state.plants.duplicate(false),
		"landmarks": state.placed_landmarks.duplicate(false),
		"plazas": preload("res://scripts/world/city_creation_plaza_loops.gd").change_rows(state),
	}
	result.planting_ground = [
		result.houses,
		result.roads,
		result.waters,
		result.terrain,
		state.terrain_policy,
		state.biome_seed.duplicate(),
		state.districts.duplicate(false),
		result.landmarks,
		state.plaza_loops.duplicate(false),
		state.creative_settings.duplicate(true),
		state.era_modifiers.duplicate(),
		state.harmony_journey.get("traditions", []).duplicate(),
	]
	return result


static func snapshot(state: RefCounted) -> Dictionary:
	return cow_snapshot(state)

static func planting_ground(city:RefCounted)->Array:
	# Plant-only edits keep the visible ground. Every input that can move its
	# terrain, roads, door pads or structural platforms must match exactly.
	return [city.houses,city.roads,city.waters,city.terrain_strokes,city.terrain_policy,city.biome_seed,city.districts,city.placed_landmarks,city.plaza_loops,city.creative_settings,city.era_modifiers,city.harmony_journey.get("traditions",[])]

static func diff(previous: Dictionary, current: Dictionary) -> Dictionary:
	var labels: Array[String] = []
	var counts: Dictionary = {}
	var bounds: Array[Dictionary] = []
	if previous.get("terrain_policy",1)!=current.get("terrain_policy",1):labels.append("terrain");counts.terrain=1;bounds.append({"domain":"terrain","old":preload("res://scripts/world/city_creation_bounds.gd").LAND_RECT,"new":preload("res://scripts/world/city_creation_bounds.gd").LAND_RECT})
	for domain: String in DOMAINS:
		var old_rows: Array = previous.get(domain, [])
		var new_rows: Array = current.get(domain, [])
		var changed := _changed_rows(old_rows, new_rows)
		if changed.is_empty() and not previous.is_empty():
			continue
		labels.append(domain)
		counts[domain] = changed.size() if not previous.is_empty() else maxi(old_rows.size(), new_rows.size())
		if previous.is_empty():
			for row: Dictionary in new_rows:
				bounds.append({"domain": domain, "old": Rect2(), "new": _bounds(domain, row)})
		else:
			for pair: Array in changed:
				bounds.append({"domain": domain, "old": _bounds(domain, pair[0]), "new": _bounds(domain, pair[1])})
	return {
		"labels": labels,
		"counts": counts,
		"bounds": bounds,
		"previous_revision": int(previous.get("revision", -1)),
		"revision": int(current.get("revision", -1)),
	}

static func _changed_rows(old_rows: Array, new_rows: Array) -> Array:
	if old_rows.size() == new_rows.size():
		var identical := true
		for i in range(old_rows.size()):
			if not is_same(old_rows[i], new_rows[i]):
				identical = false
				break
		if identical:
			return []
	var old_map: Dictionary = {}
	var new_map: Dictionary = {}
	for row: Dictionary in old_rows: old_map[_row_key(row)] = row
	for row: Dictionary in new_rows: new_map[_row_key(row)] = row
	var changed: Array = []
	var keys: Array = old_map.keys()
	for key: Variant in new_map:
		if not old_map.has(key): keys.append(key)
	keys.sort()
	for key: Variant in keys:
		var old_val: Variant = old_map.get(key, null)
		var new_val: Variant = new_map.get(key, null)
		if is_same(old_val, new_val):
			continue
		if old_val != new_val:
			changed.append([old_map.get(key,{}),new_map.get(key,{})])
	return changed

static func _row_key(row: Dictionary) -> String:
	if row.has("id"): return str(row.id)
	return "index:" + str(hash(row))

static func _bounds(domain: String, row: Dictionary) -> Rect2:
	if domain=="landmarks" and not row.is_empty():return Frame.bounds(preload("res://scripts/world/city_creation_placed_landmarks.gd").footprint(row)).merge(Rect2(preload("res://scripts/world/city_creation_placed_landmarks.gd").entrance(row),Vector2.ZERO)).grow(2.)
	if row.is_empty(): return Rect2()
	var points: Array = row.get("points", [])
	if points.is_empty() and row.has("origin"):
		var origin: Variant = row.origin
		var at := Vector2(float(origin[0]), float(origin[1]))
		var footprint := Rect2(at-Vector2.ONE,Vector2.ONE*2.)
		for cell: Dictionary in row.get("cells",[]):
			if int(cell.level)!=0: continue
			var center := at+Vector2(float(cell.x),float(cell.z))*1.8
			footprint=footprint.merge(Frame.bounds(Frame.footprint(row,cell,.1)))
		return footprint.grow(preload("res://scripts/world/city_creation_boathouse_plan.gd").EXTENT+.6 if row.get("architecture","")=="creek_boathouse" else .5)
	if points.is_empty() and row.has("position"):
		var position: Variant = row.position
		var at := Vector2(float(position[0]), float(position[1]))
		return Rect2(at, Vector2.ZERO).grow(0.5)
	if points.is_empty(): return Rect2()
	var first: Array = points[0]
	var result := Rect2(Vector2(float(first[0]), float(first[1])), Vector2.ZERO)
	for point: Array in points:
		result = result.expand(Vector2(float(point[0]), float(point[1])))
	var radius := float(row.get("radius", 0.0))
	if domain in ["roads", "waters"]: radius += float(row.get("width", 0.0)) * 0.5
	return result.grow(radius)
