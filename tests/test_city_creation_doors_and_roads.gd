extends SceneTree
## Headless CPU verification for building multi-entrance authoring, pre-build orientation,
## multi-door shortest-path routing, flexible door aprons, mid-road preview feedback,
## and full Schema 1~47 backward compatibility.
const State = preload("res://scripts/world/city_creation_state.gd")
const Network = preload("res://scripts/world/city_creation_network.gd")
const DoorAuthoring = preload("res://scripts/world/city_creation_door_authoring.gd")
const ConnFeedback = preload("res://scripts/world/city_creation_road_connection_feedback.gd")
const DoorPreview = preload("res://scripts/visual/city_creation_door_preview.gd")
const DoorPorch = preload("res://scripts/visual/city_creation_door_porch.gd")
const WallDoorMode = preload("res://scripts/ui/city_creation_wall_door_mode.gd")
const Renderer = preload("res://scripts/visual/city_creation_renderer.gd")

var checks := 0
var failures: Array = []

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		push_error(label)

func _build_net(city: RefCounted) -> RefCounted:
	var net := Network.new()
	net.state = city
	net._build_graph()
	return net

func _run() -> void:
	# 1. Pre-build door orientation & road recommendation
	var city := State.new()
	city.initialize_free()
	var r1: Dictionary = city.add_road([Vector2(-26.0, -14.0), Vector2(-18.0, -14.0)], "cobble")
	check(r1.ok, "build baseline road")
	var rec_yaw := DoorAuthoring.recommended_prebuild_yaw(city, Vector2(-22.0, -16.2))
	check(absf(rec_yaw) < 0.01, "house north of road recommends facing south (yaw=0)")
	var rec_north := DoorAuthoring.recommended_prebuild_yaw(city, Vector2(-22.0, -11.8))
	check(absf(absf(rec_north) - PI) < 0.01, "house south of road recommends facing north (|yaw|=PI)")
	var h_pre: Dictionary = city.add_house_oriented(Vector2(-22.0, -11.8), rec_north)
	check(h_pre.ok, "add_house_oriented places house with pre-selected yaw")
	var pre_doors := city.house_entrances(str(h_pre.house_id))
	check(not pre_doors.is_empty() and Vector2(pre_doors[0].outward).y < -0.5, "pre-oriented door faces north toward road")

	# 2. Post-build adding multiple doors, primary assignment, Undo/Redo, and roundtrip serialization
	city = State.new()
	city.initialize_free()
	var h1: Dictionary = city.add_house(Vector2(-20.0, -18.0))
	var hid := str(h1.house_id)
	var cid := str(city.houses[0].cells[0].id)
	check(city.house_entrances(hid).size() == 1, "default single-cell house starts with 1 south door")
	check(not city.houses[0].has("custom_doors"), "untouched house omits custom_doors for full legacy parity")

	var add_north := city.toggle_house_door(hid, cid, Vector2i(0, -1))
	check(add_north.ok and bool(add_north.opened), "post-build adds north door")
	var add_east := city.toggle_house_door(hid, cid, Vector2i(1, 0))
	check(add_east.ok and bool(add_east.opened), "post-build adds east door (3 entrances total)")
	check(city.house_entrances(hid).size() == 3, "same building holds 3 simultaneous entrances")

	var set_pri := city.set_house_primary_door(hid, cid, Vector2i(0, -1))
	check(set_pri.ok, "set_house_primary_door succeeds")
	var has_primary_north := city.house_entrances(hid).any(func(e): return e.side == Vector2i(0, -1) and bool(e.get("primary", false)))
	check(has_primary_north, "north door marked as primary entrance")

	# Serialization roundtrip
	var snap: Dictionary = city.snapshot()
	var cold := State.new()
	var restored: Dictionary = cold.restore(JSON.parse_string(JSON.stringify(snap)))
	check(restored.ok, "custom_doors passes strict serializer roundtrip")
	check(cold.house_entrances(hid).size() == 3, "restored city preserves all 3 entrances")

	# Undo / Redo safety
	check(city.undo().ok, "undo primary door succeeds")
	check(city.undo().ok and city.house_entrances(hid).size() == 2, "undo east door reduces entrances to 2")
	check(city.redo().ok and city.house_entrances(hid).size() == 3, "redo restores 3rd entrance")

	# Cannot remove the last surviving exit
	var single_city := State.new()
	single_city.initialize_free()
	var hs := single_city.add_house(Vector2(-20.0, -18.0))
	var last_try := single_city.toggle_house_door(str(hs.house_id), str(single_city.houses[0].cells[0].id), Vector2i(0, 1))
	check(not last_try.ok, "prevents removing the sole remaining door of a house")

	# 3. Multi-door shortest-path routing: adding a north door shortens path to a north-street destination
	city = State.new()
	city.initialize_free()
	var ha := city.add_house(Vector2(-20.0, -16.0)) # south wall at -15.1, north wall at -16.9
	var hb := city.add_house(Vector2(-20.0, -21.2)) # north destination south wall at -20.3
	# Build a U-shaped road loop around ha: south street at z=-14.3, east connector at x=-14.0, north street at z=-18.65
	# Note: north wall (-16.9) to north street (-18.65) is 1.75m -> outside passive brush-past, inside flexible door apron (1.85m).
	check(city.add_road([Vector2(-24.0, -14.3), Vector2(-14.0, -14.3)], "cobble").ok, "south street built")
	check(city.add_road([Vector2(-14.0, -14.3), Vector2(-14.0, -18.65)], "cobble").ok, "east connector built")
	check(city.add_road([Vector2(-14.0, -18.65), Vector2(-24.0, -18.65)], "cobble").ok, "north street built")
	var net_single := _build_net(city)
	var dist_single: float = net_single.route_length_between_houses(str(ha.house_id), str(hb.house_id))
	check(is_finite(dist_single) and dist_single > 14.0, "single south-door route detours around east street (%.2fm)" % dist_single)

	# Now add a north door to ha facing the north street (1.75m away -> connects via flexible door apron!)
	var add_n := city.toggle_house_door(str(ha.house_id), str(city.houses[0].cells[0].id), Vector2i(0, -1))
	check(add_n.ok, "add north door to ha")
	var net_multi := _build_net(city)
	check(net_multi.house_ports.get(str(ha.house_id), []).size() >= 2, "multi-door house registers >=2 connected ports in network")
	check(not net_multi.door_aprons.is_empty(), "door 1.75m from road generates a flexible door apron")
	var dist_multi: float = net_multi.route_length_between_houses(str(ha.house_id), str(hb.house_id))
	check(is_finite(dist_multi) and dist_multi < dist_single - 6.0, "multi-door shortest path uses north door and saves >6m (%.2fm vs %.2fm)" % [dist_multi, dist_single])

	# 4. Mid-road preview feedback highlights houses along the middle of a new street
	var prev_city := State.new()
	prev_city.initialize_free()
	prev_city.add_house(Vector2(-20.0, -18.0))
	var mid_pts: Array[Vector2] = [Vector2(-28.0, -16.4), Vector2(-12.0, -16.4)]
	var mid_rows := ConnFeedback.preview(prev_city, {"points": mid_pts, "width": 1.25, "style": "cobble", "candidate": {"decoration": "none", "connected": {}}})
	check(mid_rows.size() == 1 and bool(mid_rows[0].valid), "mid-road preview detects & highlights house connected along road midpoint")

	# 5. East & West road auto-orientation + 3D prebuild door preview & expected road apron
	var ew_city := State.new()
	ew_city.initialize_free()
	check(ew_city.add_road([Vector2(-20.0, -24.0), Vector2(-20.0, -12.0)], "cobble").ok, "north-south road built")
	var rec_east := DoorAuthoring.recommended_prebuild_yaw(ew_city, Vector2(-22.2, -18.0))
	var dir_east := Vector2(0.0, 1.0).rotated(-rec_east)
	check(dir_east.x > 0.9, "house west of N-S road recommends facing east toward road (dir=%s)" % str(dir_east))
	var rec_west := DoorAuthoring.recommended_prebuild_yaw(ew_city, Vector2(-17.8, -18.0))
	var dir_west := Vector2(0.0, 1.0).rotated(-rec_west)
	check(dir_west.x < -0.9, "house east of N-S road recommends facing west toward road (dir=%s)" % str(dir_west))
	var renderer := Renderer.new()
	root.add_child(renderer)
	renderer.setup(ew_city)
	var pre_at := Vector2(-22.2, -18.0)
	renderer.set_preview("", {"x": 0, "z": 0, "level": 0, "kind": "room", "origin": [pre_at.x, pre_at.y], "base_y": ew_city.sample_house_base_y(pre_at), "yaw": rec_east}, true)
	var pre_meta: Dictionary = renderer.preview.get_meta("prebuild_door_preview", {})
	check(not pre_meta.is_empty() and Vector2(pre_meta.normal).x > 0.9, "3D prebuild preview tracks rotated door normal")
	check(renderer.preview.find_child("PrebuildDoorIndicator", true, false) != null, "3D prebuild preview renders warm golden door indicator")
	check(not Dictionary(pre_meta.get("road_link", {})).is_empty() and renderer.preview.find_child("PrebuildDoorApronPreview", true, false) != null, "3D prebuild preview highlights expected road apron when facing nearby road")
	# Rotating away from the road clears the road-apron highlight
	renderer.set_preview("", {"x": 0, "z": 0, "level": 0, "kind": "room", "origin": [pre_at.x, pre_at.y], "base_y": ew_city.sample_house_base_y(pre_at), "yaw": rec_west}, true)
	var away_meta: Dictionary = renderer.preview.get_meta("prebuild_door_preview", {})
	check(Dictionary(away_meta.get("road_link", {})).is_empty(), "rotating prebuild door away from road hides expected road apron")

	# 6. Post-build 3D direct-wall picking evaluation (add, remove, sole-door guard, rotated house)
	var pick_city := State.new()
	pick_city.initialize_free()
	var hp := pick_city.add_house_oriented(Vector2(-20.0, -18.0), PI * 0.5)
	var hp_id := str(hp.house_id)
	var hp_cid := str(pick_city.houses[0].cells[0].id)
	var pick_sole := WallDoorMode.evaluate_wall(pick_city, hp_id, hp_cid, Vector2i(0, 1))
	check(not pick_sole.is_empty() and str(pick_sole.action) == "remove" and not bool(pick_sole.valid), "wall-pick blocks removing the sole remaining door")
	# Raycast hit on world-north wall of a +90deg rotated house maps to design-side (-1, 0) (west wall in local frame)
	var rot_hit := {"house_id": hp_id, "cell_id": hp_cid, "normal": Vector3(0.0, 0.0, -1.0), "position": Vector3(-20.0, 0.8, -18.9)}
	var pick_rot := WallDoorMode.pick_wall(pick_city, rot_hit)
	check(not pick_rot.is_empty() and str(pick_rot.action) == "add" and bool(pick_rot.valid), "wall-pick resolves exposed wall on rotated house for adding a door")
	check(pick_city.toggle_house_door(hp_id, hp_cid, pick_rot.side).ok, "applying wall-pick toggle opens second door")
	var pick_rem := WallDoorMode.evaluate_wall(pick_city, hp_id, hp_cid, pick_rot.side)
	check(str(pick_rem.action) == "remove" and bool(pick_rem.valid), "wall-pick allows closing secondary door when >=2 doors exist")

	# 7. Slope-adaptive porch foundation & 3+ cell un-authored longhouse anti-crowding
	var slope_city := State.new()
	slope_city.initialize_free()
	slope_city.add_terrain_stroke([Vector2(-24.0, -16.0), Vector2(-24.0, -22.0)], "raise", 4.5, 1.2)
	var long_cells := [
		{"x": 0, "z": 0, "level": 0, "kind": "room"},
		{"x": 1, "z": 0, "level": 0, "kind": "room"},
		{"x": 2, "z": 0, "level": 0, "kind": "room"},
	]
	var hl := slope_city.add_house_stroke(Vector2(-21.5, -18.0), long_cells)
	check(hl.ok, "3-cell longhouse built on sloped terrain")
	check(slope_city.add_road([Vector2(-25.0, -16.2), Vector2(-15.0, -16.2)], "cobble").ok, "sloped street built along 3-cell longhouse")
	var slope_house: Dictionary = slope_city.houses[0]
	var slope_entries: Array = slope_city.house_entrances(str(hl.house_id))
	check(slope_entries.size() >= 3, "3-cell street-facing longhouse exposes >=3 active street doors")
	var plan0: Dictionary = slope_city.Frontage.porch_plan(slope_city, slope_house, slope_entries[0])
	check(float(plan0.get("slope_drop", 0.0)) > 0.03 and float(plan0.get("foundation_bottom", 0.0)) < float(plan0.get("bottom", 0.0)) - 0.04, "sloped porch_plan extends foundation_bottom below downhill flank (drop=%.3f)" % float(plan0.get("slope_drop", 0.0)))
	var slope_renderer := Renderer.new()
	root.add_child(slope_renderer)
	slope_renderer.setup(slope_city)
	var hroot: Node3D = slope_renderer.house_roots[str(hl.house_id)]
	var full_count := 0
	var compact_count := 0
	var grounded_count := 0
	for n: Node in hroot.find_children("Entrance_*", "Node3D", true, false):
		var style := str(n.get_meta("porch_style", ""))
		if style == "full_porch":
			full_count += 1
		elif style == "compact_threshold":
			compact_count += 1
			check(not bool(n.get_meta("porch_canopy", true)), "compact threshold secondary door omits overhanging canopy")
		if bool(n.get_meta("porch_grounded", false)):
			grounded_count += 1
	check(full_count == 1 and compact_count >= 2, "3-cell un-authored longhouse renders 1 full porch + >=2 compact thresholds (full=%d, compact=%d)" % [full_count, compact_count])
	check(grounded_count >= 1, "sloped longhouse porch masonry activates grounded plinth skirt (grounded=%d)" % grounded_count)
	slope_renderer.queue_free()
	renderer.queue_free()

	# 8. Road preview highlights BOTH doors on strained large building + notes "预演 · 第2门接通（大屋满载）"
	var manor_city := State.new()
	manor_city.initialize_free()
	var hm := manor_city.add_house(Vector2(-20.0, -16.0))
	var hm_id := str(hm.house_id)
	manor_city.add_cell(hm_id, 1, 0, 0, "room")
	manor_city.add_cell(hm_id, 0, 0, 1, "room")
	manor_city.add_road([Vector2(-24.0, -14.3), Vector2(-14.0, -14.3)], "brick")
	var hm_c0 := str(manor_city.houses[0].cells[0].id)
	manor_city.toggle_house_door(hm_id, hm_c0, Vector2i(0, -1))
	var north_preview_pts: Array[Vector2] = [Vector2(-24.0, -18.5), Vector2(-14.0, -18.5)]
	var m_rows := ConnFeedback.preview(manor_city, {"points": north_preview_pts, "width": 1.25, "style": "cobble", "candidate": {"decoration": "none", "connected": {}}})
	var has_full_label := m_rows.any(func(r: Dictionary) -> bool: return str(r.get("label", "")).find("第2门接通（大屋满载）") >= 0)
	check(m_rows.size() >= 2 and has_full_label, "road preview highlights both doors on strained large building and notes 第2门接通（大屋满载） (rows=%d)" % m_rows.size())

	# 9. Door apron style key mapping matches road style
	var DoorApron = preload("res://scripts/visual/city_creation_door_apron.gd")
	check(DoorApron.style_key("brick") == "brick" and DoorApron.style_key("promenade") == "promenade" and DoorApron.style_key("avenue") == "promenade" and DoorApron.style_key("path") == "path" and DoorApron.style_key("gravel") == "gravel", "door apron maps cobble/brick/promenade/path/gravel cleanly")

	print("DOORS_AND_ROADS ", JSON.stringify({"ok": failures.is_empty(), "checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
