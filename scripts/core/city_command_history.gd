extends RefCounted
## Bounded incremental Command / InverseDelta Undo-Redo history and ChangeSet producer.
## Avoids full-city deep copies and 20x schema scans on every edit while preserving
## exact Schema 1-47, paused-epoch high-water, and appearance-shortcut semantics.

const Delta := preload("res://scripts/core/city_command_delta.gd")
const ChangeSet := preload("res://scripts/world/city_creation_change_set.gd")
const PausedHistory := preload("res://scripts/world/city_creation_paused_counter_history.gd")
const Bounds := preload("res://scripts/world/city_creation_bounds.gd")

const MAX_STEPS := 128

const ID_DOMAINS := {
	"houses": "houses",
	"roads": "roads",
	"waters": "waters",
	"plants": "plants",
	"districts": "districts",
	"placed_landmarks": "landmarks",
}

const LIST_DOMAINS := {
	"terrain_strokes": "terrain",
	"musical_links": "districts",
	"plaza_loops": "plazas",
}

const META_FIELDS := [
	"terrain_policy", "music_mode", "microclimate", "automatic_neighborhoods",
	"guided_village_pace", "era_modifiers", "biome_seed", "creative_settings",
	"harmony_journey", "cozy_progression", "_next_house_id", "_next_cell_id",
	"_next_road_id", "_next_plant_id", "_next_water_id", "_next_district_id",
	"_next_landmark_id", "_landmark_high_watermark", "_high_watermark",
]


static func capture_before(city: RefCounted) -> Dictionary:
	var frame := {"_history_frame": true, "revision": int(city.revision)}
	for prop: String in ["houses", "roads", "waters", "plants", "terrain_strokes", "districts", "musical_links", "placed_landmarks", "plaza_loops"]:
		frame[prop] = city.get(prop).duplicate(false)
	for field: String in META_FIELDS:
		frame[field] = _clone_val(city.get(field))
	return frame


static func _invalidate_derived_caches(city: RefCounted) -> void:
	city._house_indices.clear()
	for field: String in [
		"_synergy_revision", "_quality_geometry_revision", "_signature_bonuses_revision",
		"_prosperity_revision", "_growth_geometry_revision", "_street_marker_revision",
		"_ground_revision", "_raw_ground_revision", "_courtyard_revision", "_biome_revision",
	]:
		city.set(field, -1)
	city._road_heights = city.RoadHeights.new()
	city._biome_bonuses = {}
	for meta_key: String in ["tea_deck_plans", "boathouse_plans", "functional_zones"]:
		city.remove_meta(meta_key)


static func commit(city: RefCounted, before: Dictionary, label: String) -> Dictionary:
	var prev_rev := int(before.get("revision", city.revision - 1))
	var after_cozy := _record_paused_after(city)
	var before_cozy: Dictionary = before.get("cozy_progression", {})
	var is_frame := bool(before.get("_history_frame", false))
	var domain_deltas := {}
	var dirty_domains: Array[String] = []
	var dirty_rects: Array[Rect2] = []
	var bounds: Array[Dictionary] = []
	var counts := {}

	for prop: String in ID_DOMAINS:
		var tag: String = ID_DOMAINS[prop]
		var delta := Delta.diff_id_domain(before.get(prop, []), city.get(prop), is_frame)
		if delta.is_empty():
			continue
		domain_deltas[prop] = delta
		if not dirty_domains.has(tag):
			dirty_domains.append(tag)
		var changed_pairs: Array = delta.changed_pairs
		counts[tag] = int(counts.get(tag, 0)) + changed_pairs.size()
		Delta.append_change_bounds(tag, changed_pairs, bounds, dirty_rects)
		delta.erase("changed_pairs")

	for prop: String in LIST_DOMAINS:
		var tag: String = LIST_DOMAINS[prop]
		var old_rows: Array = before.get(prop, [])
		var new_rows: Array = city.get(prop)
		if Delta.list_same(old_rows, new_rows, is_frame):
			continue
		domain_deltas[prop] = {"mode": "list", "before": old_rows.duplicate(true), "after": new_rows.duplicate(true)}
		if not dirty_domains.has(tag):
			dirty_domains.append(tag)
		var diff_rows: Array = ChangeSet._changed_rows(old_rows, new_rows)
		counts[tag] = int(counts.get(tag, 0)) + maxi(1, diff_rows.size())
		if tag in ["terrain", "plazas"]:
			Delta.append_change_bounds(tag, diff_rows, bounds, dirty_rects)

	var meta_before := {}
	var meta_after := {}
	for field: String in META_FIELDS:
		var old_val: Variant = Delta.read_before_meta(before, field, is_frame)
		var new_val: Variant = city.get(field)
		if old_val != new_val:
			meta_before[field] = _clone_val(old_val)
			meta_after[field] = _clone_val(new_val)
	if meta_before.has("terrain_policy"):
		if not dirty_domains.has("terrain"):
			dirty_domains.append("terrain")
		counts["terrain"] = int(counts.get("terrain", 0)) + 1
		bounds.append({"domain": "terrain", "old": Bounds.LAND_RECT, "new": Bounds.LAND_RECT})
		dirty_rects.append(Bounds.LAND_RECT)
	if not meta_before.is_empty() and dirty_domains.is_empty():
		dirty_domains.append("meta")

	var change_set := {
		"revision": int(city.revision),
		"previous_revision": prev_rev,
		"label": label,
		"dirty_domains": dirty_domains,
		"labels": dirty_domains.duplicate(),
		"dirty_rects": dirty_rects,
		"bounds": bounds,
		"counts": counts,
	}
	var entry := {
		"kind": "delta",
		"label": label,
		"before": {"cozy_progression": before_cozy.duplicate(true)} if not before_cozy.is_empty() else {},
		"after": {"cozy_progression": after_cozy.duplicate(true)} if not after_cozy.is_empty() else {},
		"domains": domain_deltas,
		"meta_before": meta_before,
		"meta_after": meta_after,
		"change_set": change_set,
	}
	city._undo.append(entry)
	while city._undo.size() > MAX_STEPS:
		city._undo.pop_front()
	city._redo.clear()
	city.last_change_set = change_set
	return change_set


static func undo(city: RefCounted, defer_paused_counts: bool = false) -> Dictionary:
	if city._undo.is_empty():
		return city._fail("没有可撤销的操作")
	var entry: Dictionary = city._undo.pop_back()
	var appearance := _apply_entry(city, entry, false, defer_paused_counts)
	city._redo.append(entry)
	city.revision += 1
	city.dirty = true
	city.last_change_set = _invert_change_set(entry.get("change_set", {}), city.revision)
	return {"ok": true, "message": "已撤销：" + str(entry.label), "appearance_house_ids": appearance}


static func redo(city: RefCounted, defer_paused_counts: bool = false) -> Dictionary:
	if city._redo.is_empty():
		return city._fail("没有可重做的操作")
	var entry: Dictionary = city._redo.pop_back()
	var appearance := _apply_entry(city, entry, true, defer_paused_counts)
	city._undo.append(entry)
	city.revision += 1
	city.dirty = true
	var cs: Dictionary = entry.get("change_set", {}).duplicate(true)
	cs["previous_revision"] = city.revision - 1
	cs["revision"] = city.revision
	city.last_change_set = cs
	return {"ok": true, "message": "已重做：" + str(entry.label), "appearance_house_ids": appearance}


static func _apply_entry(city: RefCounted, entry: Dictionary, forward: bool, defer_paused_counts: bool) -> Array[String]:
	if str(entry.get("kind", "full")) != "delta":
		var target: Dictionary = entry.after if forward else entry.before
		var appearance: Array[String] = city._appearance_delta(target)
		if appearance.is_empty():
			city._apply_snapshot(target, true, defer_paused_counts)
		else:
			city._apply_appearance(target, appearance)
		return appearance

	var appearance_ids := Delta.delta_appearance_ids(city, entry, forward)
	if not appearance_ids.is_empty():
		Delta.apply_delta_appearance(city, entry, forward, appearance_ids)
		return appearance_ids

	var paused_policy: Dictionary = PausedHistory.before_restore(city, true, defer_paused_counts)
	_invalidate_derived_caches(city)

	var domains: Dictionary = entry.get("domains", {})
	for prop: String in domains:
		var delta: Dictionary = domains[prop]
		if str(delta.get("mode", "id")) == "list":
			var target_list: Array = delta.after if forward else delta.before
			city.get(prop).assign(target_list.duplicate(true))
		else:
			Delta.apply_id_domain(city, prop, delta, forward)

	var meta_target: Dictionary = entry.meta_after if forward else entry.meta_before
	Delta.apply_meta(city, meta_target, entry, forward, paused_policy)

	for id: String in city.resonance_afterglow:
		city.resonance_afterglow[id] = minf(float(city.resonance_afterglow[id]), city.afterglow_limit(id))
	city._prune_missing_journeys()
	city._prune_afterglow()
	city._normalize_craft_transit()
	return []


static func _record_paused_after(city: RefCounted) -> Dictionary:
	if city.cozy_progression.is_empty():
		return {}
	if city.CreationPolicy.Save.Progression.paused(city):
		if preload("res://scripts/world/city_creation_economy_pause.gd").owner(city) != null:
			PausedHistory.history_snapshot(city, true)
			return city.cozy_progression.duplicate(true)
		var copied: Dictionary = city.cozy_progression.duplicate(true)
		city.CreationPolicy.Save.Progression.skip_counts(city, copied)
		return copied
	return city.cozy_progression.duplicate(true)


static func _clone_val(val: Variant) -> Variant:
	if val is Dictionary or val is Array:
		return val.duplicate(true)
	return val


static func _invert_change_set(cs: Dictionary, next_revision: int) -> Dictionary:
	var inverted_bounds: Array[Dictionary] = []
	for row: Dictionary in cs.get("bounds", []):
		inverted_bounds.append({"domain": row.domain, "old": row.new, "new": row.old})
	return {
		"revision": next_revision,
		"previous_revision": next_revision - 1,
		"label": "undo:" + str(cs.get("label", "")),
		"dirty_domains": cs.get("dirty_domains", []).duplicate(),
		"labels": cs.get("labels", []).duplicate(),
		"dirty_rects": cs.get("dirty_rects", []).duplicate(),
		"bounds": inverted_bounds,
		"counts": cs.get("counts", {}).duplicate(),
	}
