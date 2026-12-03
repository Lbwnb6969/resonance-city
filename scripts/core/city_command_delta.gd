extends RefCounted
## Structural diff and inverse-delta application helpers for CityCommandHistory.
## Keeps O(changed) diffing via is_same() COW checks and appearance-only fast undo.

const ChangeSet := preload("res://scripts/world/city_creation_change_set.gd")


static func diff_id_domain(old_rows: Array, new_rows: Array, is_frame: bool) -> Dictionary:
	if is_frame and old_rows.size() == new_rows.size():
		var all_same := true
		for i in range(old_rows.size()):
			if not is_same(old_rows[i], new_rows[i]):
				all_same = false
				break
		if all_same:
			return {}

	var old_map := {}
	var old_order: Array[String] = []
	for row: Dictionary in old_rows:
		var id := str(row.id)
		old_map[id] = row
		old_order.append(id)

	var new_map := {}
	var new_order: Array[String] = []
	for row: Dictionary in new_rows:
		var id := str(row.id)
		new_map[id] = row
		new_order.append(id)

	var before_records := {}
	var after_records := {}
	var changed_pairs: Array = []

	for id: String in old_order:
		var old_row: Dictionary = old_map[id]
		if not new_map.has(id):
			before_records[id] = old_row.duplicate(true)
			changed_pairs.append([old_row, {}])
		else:
			var new_row: Dictionary = new_map[id]
			if not (is_frame and is_same(old_row, new_row)) and old_row != new_row:
				before_records[id] = old_row.duplicate(true)
				after_records[id] = new_row.duplicate(true)
				changed_pairs.append([old_row, new_row])

	for id: String in new_order:
		if not old_map.has(id):
			var new_row: Dictionary = new_map[id]
			after_records[id] = new_row.duplicate(true)
			changed_pairs.append([{}, new_row])

	var order_changed := old_order != new_order
	if before_records.is_empty() and after_records.is_empty() and not order_changed:
		return {}

	return {
		"mode": "id",
		"before": before_records,
		"after": after_records,
		"order_before": old_order if order_changed else [],
		"order_after": new_order if order_changed else [],
		"changed_pairs": changed_pairs,
	}


static func apply_id_domain(city: RefCounted, prop: String, delta: Dictionary, forward: bool) -> void:
	var arr: Array = city.get(prop)
	var target_records: Dictionary = delta.after if forward else delta.before
	var other_records: Dictionary = delta.before if forward else delta.after
	var target_order: Array = delta.order_after if forward else delta.order_before
	if target_order.is_empty():
		# Both orders are omitted for in-place edits. Just one empty order
		# means undoing the first addition or redoing the last removal.
		if not delta.order_before.is_empty() or not delta.order_after.is_empty():
			arr.clear()
			return
		var next_arr: Array[Dictionary] = []
		for row: Dictionary in arr:
			var id := str(row.id)
			if target_records.has(id):
				next_arr.append(target_records[id].duplicate(true))
			else:
				next_arr.append(row)
		arr.assign(next_arr)
		return
	var current_map := {}
	for row: Dictionary in arr:
		current_map[str(row.id)] = row
	var rebuilt: Array[Dictionary] = []
	for id_val: Variant in target_order:
		var id := str(id_val)
		if target_records.has(id):
			rebuilt.append(target_records[id].duplicate(true))
		elif current_map.has(id):
			rebuilt.append(current_map[id])
		elif other_records.has(id):
			rebuilt.append(other_records[id].duplicate(true))
	arr.assign(rebuilt)


static func delta_appearance_ids(city: RefCounted, entry: Dictionary, forward: bool) -> Array[String]:
	var domains: Dictionary = entry.get("domains", {})
	if domains.size() != 1 or not domains.has("houses"):
		return []
	if not entry.get("meta_before", {}).is_empty() or not entry.get("meta_after", {}).is_empty():
		return []
	var side_meta: Dictionary = entry.after if forward else entry.before
	if not city.CreationPolicy.Save.appearance_compatible(city, side_meta):
		return []
	var delta: Dictionary = domains.houses
	if not delta.get("order_before", []).is_empty() or not delta.get("order_after", []).is_empty():
		return []
	var target_records: Dictionary = delta.after if forward else delta.before
	var changed: Array[String] = []
	for id: String in target_records:
		var idx: int = city._house_index(id)
		if idx < 0:
			return []
		var current: Dictionary = city.houses[idx].duplicate()
		var chosen: Dictionary = target_records[id].duplicate()
		var different: bool = (
			current.get("palette", 0) != chosen.get("palette", 0)
			or current.get("finish", "") != chosen.get("finish", "")
			or current.get("custom_colors", {}) != chosen.get("custom_colors", {})
		)
		for field: String in ["palette", "finish", "custom_colors"]:
			current.erase(field)
			chosen.erase(field)
		if current != chosen:
			return []
		if different:
			changed.append(id)
	return changed


static func apply_delta_appearance(city: RefCounted, entry: Dictionary, forward: bool, ids: Array[String]) -> void:
	var target_records: Dictionary = entry.domains.houses.after if forward else entry.domains.houses.before
	for id: String in ids:
		var idx: int = city._house_index(id)
		if idx < 0:
			continue
		var updated: Dictionary = city.houses[idx].duplicate(true)
		var target: Dictionary = target_records[id]
		updated.palette = target.get("palette", 0)
		if target.has("finish"):
			updated.finish = target.finish
		else:
			updated.erase("finish")
		if target.has("custom_colors"):
			updated.custom_colors = target.custom_colors.duplicate(true)
		else:
			updated.erase("custom_colors")
		city.houses[idx] = updated


static func apply_meta(city: RefCounted, meta: Dictionary, entry: Dictionary, forward: bool, paused_policy: Dictionary) -> void:
	if meta.has("guided_village_pace"):
		city.guided_village_pace = bool(meta.guided_village_pace)
	if meta.has("terrain_policy"):
		city.terrain_policy = int(meta.terrain_policy)
	if meta.has("biome_seed"):
		city.biome_seed = meta.biome_seed.duplicate()
		city._biome_revision = -1
		city._biome_bonuses = {}
	if meta.has("music_mode"):
		city.music_mode = str(meta.music_mode)
	if meta.has("era_modifiers"):
		city.era_modifiers.assign(meta.era_modifiers.duplicate())
	if meta.has("microclimate"):
		city.microclimate = str(meta.microclimate)
	if meta.has("automatic_neighborhoods"):
		city.automatic_neighborhoods = bool(meta.automatic_neighborhoods)
	var side_cozy: Dictionary = (entry.after if forward else entry.before).get("cozy_progression", {})
	if meta.has("creative_settings"):
		city.CreationPolicy.Save.apply(city, {"creative_settings": meta.creative_settings, "cozy_progression": side_cozy}, true, paused_policy)
	else:
		city.CreationPolicy.Save.Progression.apply(city, {"cozy_progression": side_cozy}, true, paused_policy)
	if meta.has("harmony_journey"):
		city.HarmonyJourney.apply(city, {"harmony_journey": meta.harmony_journey}, true)
	for counter: String in ["_next_house_id", "_next_cell_id", "_next_road_id", "_next_plant_id", "_next_water_id", "_next_district_id", "_next_landmark_id"]:
		if meta.has(counter):
			city.set(counter, int(meta[counter]))
	if meta.has("_landmark_high_watermark"):
		city._landmark_high_watermark = maxi(int(city._landmark_high_watermark), int(meta._landmark_high_watermark))
	if meta.has("_high_watermark"):
		var hw: Dictionary = meta._high_watermark
		for kind: String in hw:
			city._high_watermark[kind] = maxi(int(city._high_watermark.get(kind, 0)), int(hw[kind]))


static func list_same(old_rows: Array, new_rows: Array, is_frame: bool) -> bool:
	if old_rows.size() != new_rows.size():
		return false
	if is_frame:
		for i in range(old_rows.size()):
			if not is_same(old_rows[i], new_rows[i]):
				return old_rows == new_rows
		return true
	return old_rows == new_rows


static func read_before_meta(before: Dictionary, field: String, is_frame: bool) -> Variant:
	if is_frame:
		return before.get(field)
	match field:
		"_next_house_id": return int(before.get("next_house_id", 1))
		"_next_cell_id": return int(before.get("next_cell_id", 1))
		"_next_road_id": return int(before.get("next_road_id", 1))
		"_next_plant_id": return int(before.get("next_plant_id", 1))
		"_next_water_id": return int(before.get("next_water_id", 1))
		"_next_district_id": return int(before.get("next_district_id", 1))
		"_next_landmark_id": return int(before.get("next_landmark_id", 1))
		"_landmark_high_watermark": return int(before.get("landmark_high_watermark", 0))
		"_high_watermark": return before.get("high_watermark", {})
		"terrain_policy": return int(before.get("terrain_policy", 1))
		"music_mode": return str(before.get("music_mode", ""))
		"microclimate": return str(before.get("microclimate", ""))
		"automatic_neighborhoods": return bool(before.get("automatic_neighborhoods", false))
		"guided_village_pace": return bool(before.get("guided_village_pace", false))
		"era_modifiers": return before.get("era_modifiers", [])
		"biome_seed": return before.get("biome_seed", {})
		"creative_settings": return before.get("creative_settings", {})
		"harmony_journey": return before.get("harmony_journey", {})
		"cozy_progression": return before.get("cozy_progression", {})
	return before.get(field)


static func append_change_bounds(tag: String, changed_pairs: Array, bounds: Array[Dictionary], dirty_rects: Array[Rect2]) -> void:
	for pair: Array in changed_pairs:
		var old_rect: Rect2 = ChangeSet._bounds(tag, pair[0])
		var new_rect: Rect2 = ChangeSet._bounds(tag, pair[1])
		bounds.append({"domain": tag, "old": old_rect, "new": new_rect})
		if old_rect.has_area():
			dirty_rects.append(old_rect)
		if new_rect.has_area():
			dirty_rects.append(new_rect)
