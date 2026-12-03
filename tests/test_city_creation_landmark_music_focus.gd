extends SceneTree
const State = preload("res://scripts/world/city_creation_state.gd")
const SourceFocus = preload("res://scripts/ui/city_creation_music_source_focus.gd")
const TrialCaption = preload("res://scripts/ui/city_creation_music_trial_caption.gd")
const Civic = preload("res://scripts/audio/city_creation_civic_response.gd")

var checks := 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		push_error(label)

func _initialize() -> void:
	var city := State.new()
	city.initialize_free()
	var at := Vector2(-20.0, -16.0)
	var placed: Dictionary = city.PlacedLandmarks.place(city, "courtyard", at, 0.0)
	check(bool(placed.get("ok", false)), "placed independent landmark on open dry ground")
	var lm_id: String = str(placed.get("landmark_id", ""))
	check(lm_id == "lm1", "first independent landmark id is lm1")

	# Add a road touching the landmark entrance so a usable forecourt exists
	var entrance: Vector2 = city.PlacedLandmarks.entrance(city.PlacedLandmarks.row(city, lm_id))
	var road_pts: Array[Vector2] = [entrance + Vector2(-4.0, 3.0), entrance + Vector2(0.0, 2.8), entrance + Vector2(4.0, 3.0)]
	var road_res: Dictionary = city.add_road(road_pts, "cobble")
	check(bool(road_res.get("ok", false)), "stone road connects landmark forecourt")

	# Caption renders a clickable link for the independent landmark
	var caption: String = TrialCaption.source_caption(city, [lm_id])
	var expected_title: String = str(city.PlacedLandmarks.Legacy.TITLES["courtyard"])
	var expected_url := "music_source/%d/%d/%s" % [city.get_instance_id(), city._wish_epoch, lm_id]
	check(caption.contains("[url=" + expected_url + "]" + expected_title + "[/url]"), "L source caption formats clickable link for placed landmark")

	# Resolution locates the real landmark position
	var anchor: Variant = SourceFocus.resolve(city, lm_id, Vector2.ZERO)
	check(anchor is Vector3 and Vector2(anchor.x, anchor.z).distance_to(at) < 0.01, "resolve returns real landmark coordinates")
	check(anchor.y >= city.ground_height(at) + 0.99, "resolve places focus above landmark ground")

	# Civic response records include lm1 when usable forecourt is present
	var civic_records: Array = Civic.collect(city.functional_zones())
	var has_lm_civic: bool = civic_records.any(func(row: Dictionary) -> bool: return str(row.id) == lm_id)
	check(has_lm_civic, "civic response collects placed landmark forecourt")

	# Demolishing the landmark invalidates resolution and removes caption
	var removed: Dictionary = city.PlacedLandmarks.remove(city, lm_id)
	check(bool(removed.get("ok", false)), "remove_landmark succeeds")
	check(SourceFocus.resolve(city, lm_id, Vector2.ZERO) == null, "removed landmark link resolves to null")
	check(TrialCaption.source_caption(city, [lm_id]).is_empty(), "removed landmark produces no caption link")

	# Placing a second landmark issues lm2; stale lm1 link must NOT jump to lm2
	var placed2: Dictionary = city.PlacedLandmarks.place(city, "courtyard", Vector2(-10.0, -16.0), 0.0)
	check(bool(placed2.get("ok", false)) and str(placed2.landmark_id) == "lm2", "replacement landmark issues fresh monotonic id lm2")
	check(SourceFocus.resolve(city, lm_id, Vector2.ZERO) == null, "stale lm1 link stays invalid after lm2 placed")
	check(SourceFocus.resolve(city, "lm2", Vector2.ZERO) != null, "fresh lm2 link resolves")

	# Undo removes lm2, then second Undo restores lm1 at original coordinates
	check(bool(city.undo().get("ok", false)), "undo removes lm2")
	check(bool(city.undo().get("ok", false)), "undo restores lm1")
	var restored: Variant = SourceFocus.resolve(city, lm_id, Vector2.ZERO)
	check(restored is Vector3 and Vector2(restored.x, restored.z).distance_to(at) < 0.01, "undo restores lm1 resolution to original coordinates")
	check(TrialCaption.source_caption(city, [lm_id]).contains(expected_title), "undo restores L caption link for lm1")

	# Cross-city link rejection: another city with its own lm1 has different instance id
	var other := State.new()
	other.initialize_free()
	other.PlacedLandmarks.place(other, "courtyard", Vector2(-20.0, -16.0), 0.0)
	var other_url := "music_source/%d/%d/%s" % [other.get_instance_id(), other._wish_epoch, "lm1"]
	check(other_url != expected_url, "distinct cities emit distinct music_source instance ids")

	print("LANDMARK_MUSIC_FOCUS_CPU ", JSON.stringify({"checks": checks, "failures": failures, "ok": failures.is_empty()}))
	quit(0 if failures.is_empty() else 1)
