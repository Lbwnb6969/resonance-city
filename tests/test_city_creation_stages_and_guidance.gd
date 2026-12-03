extends SceneTree
## Headless CPU verification for core game loop design:
## 1) Building scale reward vs structural burden (large house -> higher resident weight & service radius,
##    requires >=2 connected doors or wide road to lift efficiency from 0.84x to 1.12x)
## 2) 5-stage city evolution requiring structural connectivity & diversity (not raw house spam)
## 3) Optional gentle guided village pace (soft quotas expanding across stages, instant toggle to Free)
const State = preload("res://scripts/world/city_creation_state.gd")
const Life = preload("res://scripts/world/city_creation_life.gd")
const Network = preload("res://scripts/world/city_creation_network.gd")
const CityStages = preload("res://scripts/world/city_creation_city_stages.gd")
const GuidedPace = preload("res://scripts/world/city_creation_guided_progression.gd")
const CoreLoopCard = preload("res://scripts/ui/city_creation_core_loop_card.gd")

var checks := 0
var failures: Array = []

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		push_error(label)

func _net(city: RefCounted) -> RefCounted:
	var n := Network.new()
	n.state = city
	n._build_graph()
	return n

func _run() -> void:
	# 1. Building scale rewards & multi-door burden
	var city := State.new()
	city.initialize_free()
	var h := city.add_house(Vector2(-20.0, -16.0))
	var hid := str(h.house_id)
	# South street + north street loop around h
	city.add_road([Vector2(-24.0, -14.3), Vector2(-14.0, -14.3)], "cobble")
	city.add_road([Vector2(-14.0, -14.3), Vector2(-14.0, -18.65)], "cobble")
	city.add_road([Vector2(-14.0, -18.65), Vector2(-24.0, -18.65)], "cobble")

	var net1 := _net(city)
	var sc_small := CityStages.evaluate_building_scale(city, hid, net1)
	check(sc_small.tier == "cottage" and int(sc_small.resident_weight) == 2 and bool(sc_small.access_satisfied), "1-cell cottage has weight 2 and 1 door suffices")

	# Expand into a 3-cell manor (still only 1 south door connected on narrow road)
	check(city.add_cell(hid, 1, 0, 0, "room").ok, "expand cell 2")
	check(city.add_cell(hid, 0, 0, 1, "room").ok, "raise floor 2 (3 rooms total -> manor)")
	var net2 := _net(city)
	var sc_manor_narrow := CityStages.evaluate_building_scale(city, hid, net2)
	check(sc_manor_narrow.tier == "manor" and int(sc_manor_narrow.resident_weight) == 3, "3-room manor increases resident weight to 3")
	check(float(sc_manor_narrow.service_radius_mult) > 1.15, "manor grants wider service/acoustic reach")
	check(not bool(sc_manor_narrow.access_satisfied) and float(sc_manor_narrow.efficiency) < 0.9, "manor with 1 narrow door experiences gentle access burden (0.84x)")

	# Add a second door facing north street -> connects via door apron -> full 1.12x efficiency!
	var cid0 := str(city.houses[0].cells[0].id)
	check(city.toggle_house_door(hid, cid0, Vector2i(0, -1)).ok, "add north door to manor")
	var net3 := _net(city)
	var sc_manor_multi := CityStages.evaluate_building_scale(city, hid, net3)
	check(bool(sc_manor_multi.access_satisfied) and float(sc_manor_multi.efficiency) >= 1.10, "2nd connected door lifts manor to full 1.12x efficiency")

	# 2. City stages require real connectivity, not disconnected house spam
	var vcity := State.new()
	vcity.initialize_free()
	for i in range(5):
		vcity.add_house(Vector2(-26.0 + float(i) * 4.0, -18.0))
	var rep_disconnected := CityStages.evaluate_city(vcity, _net(vcity))
	check(int(rep_disconnected.stage) == 1, "5 disconnected houses remain Stage I (prevents roadless spam)")

	# Connect them with a village street -> advances to Stage II 邻里小村
	vcity.add_road([Vector2(-28.0, -16.4), Vector2(-6.0, -16.4)], "cobble")
	var net_v := _net(vcity)
	var rep_village := CityStages.evaluate_city(vcity, net_v)
	check(int(rep_village.stage) == 2 and str(rep_village.title) == "邻里小村", "5 connected houses advance cleanly to Stage II 邻里小村")

	# 3. Guided village pace soft restrictions & stage expansion & instant free toggle
	var gcity := State.new()
	gcity.initialize_free()
	check(not GuidedPace.is_enabled(gcity), "guided pace defaults OFF so sandbox freedom is untouched")
	GuidedPace.set_enabled(gcity, true)
	var restored := State.new()
	var saved: Dictionary = JSON.parse_string(JSON.stringify(gcity.snapshot()))
	check(restored.restore(saved).ok and GuidedPace.is_enabled(restored), "guided pace survives JSON restore")
	check(gcity.undo().ok and not GuidedPace.is_enabled(gcity), "undo returns to free pace")
	check(gcity.redo().ok and GuidedPace.is_enabled(gcity), "redo restores guided pace")
	saved.guided_village_pace = "true"
	check(not restored.restore(saved).ok and GuidedPace.is_enabled(restored), "invalid pace fails atomically")
	check(GuidedPace.check_build_floor(gcity, 1).ok, "Stage I allows 2-floor cottage")
	check(not GuidedPace.check_build_floor(gcity, 2).ok, "Stage I softly defers 3-floor tower until village matures")
	# Place 8 disconnected houses -> hits Stage I quota (8 houses)
	for i in range(8):
		gcity.add_house(Vector2(-28.0 + float(i % 4) * 4.0, -22.0 + float(i / 4) * 5.0))
	var blocked := GuidedPace.check_build_house(gcity, _net(gcity))
	check(not bool(blocked.ok), "Stage I guided pace caps chaotic unlinked sprawl at 8 houses")
	# Connect 4 houses -> upgrades to Stage II (quota expands to 20 houses & 3 floors!)
	gcity.add_road([Vector2(-30.0, -20.4), Vector2(-12.0, -20.4)], "cobble")
	var gnet := _net(gcity)
	check(GuidedPace.check_build_house(gcity, gnet).ok, "advancing to Stage II expands house quota to 20")
	check(GuidedPace.check_build_floor(gcity, 2, gnet).ok, "advancing to Stage II unlocks 3-floor buildings")
	# Instant switch back to completely free building
	GuidedPace.set_enabled(gcity, false)
	check(GuidedPace.check_build_floor(gcity, 5, gnet).ok, "toggling back to Free removes all pace restrictions immediately")

	# 4. Full positive loop: Workshop & Cafe scale efficiency (0.84x vs 1.12x) + Vitality Zone (+18%) + Core Loop Dashboard
	var lcity := State.new()
	lcity.initialize_free()
	var lh_res := lcity.add_house(Vector2(-24.0, -16.0))
	var lh_ws := lcity.add_house(Vector2(-18.0, -16.0))
	var lh_cafe := lcity.add_house(Vector2(-12.0, -16.0))
	var ws_id := str(lh_ws.house_id)
	var cafe_id := str(lh_cafe.house_id)
	lcity.set_house_role(ws_id, "workshop")
	lcity.set_house_role(cafe_id, "garden_cafe")
	# Expand both workshop and cafe into 3-room manors on narrow street loop
	lcity.add_cell(ws_id, 1, 0, 0, "room")
	lcity.add_cell(ws_id, 0, 0, 1, "room")
	lcity.add_cell(cafe_id, 1, 0, 0, "room")
	lcity.add_cell(cafe_id, 0, 0, 1, "room")
	lcity.add_road([Vector2(-26.0, -14.3), Vector2(-5.0, -14.3)], "cobble")
	lcity.add_road([Vector2(-5.0, -14.3), Vector2(-5.0, -18.65)], "cobble")
	lcity.add_road([Vector2(-5.0, -18.65), Vector2(-26.0, -18.65)], "cobble")
	var llife := Life.new()
	root.add_child(llife)
	llife.set_process(false)
	llife.setup(lcity)

	var ws_narrow: Dictionary = llife.workshop.scale_and_vitality(ws_id)
	var cafe_narrow: Dictionary = llife.cafe.scale_and_vitality(cafe_id)
	check(absf(float(ws_narrow.scale_efficiency) - 0.84) < 0.01, "single-narrow-door large workshop runs at 0.84x scale efficiency")
	check(absf(float(cafe_narrow.scale_efficiency) - 0.84) < 0.01, "single-narrow-door large cafe runs at 0.84x scale efficiency")
	var snap_narrow := CoreLoopCard.build_snapshot(lcity, llife._network, llife.social.summary(), llife.social, llife.time)
	check(int(snap_narrow.large_strained) == 2 and str(snap_narrow.large_health_text).find("门户略窄") >= 0, "core loop dashboard flags strained narrow-door large buildings in player language")

	# Add north doors to both workshop & cafe -> both lift to 1.12x!
	var ws_c0 := str(lcity.houses[lcity._house_index(ws_id)].cells[0].id)
	var cafe_c0 := str(lcity.houses[lcity._house_index(cafe_id)].cells[0].id)
	lcity.toggle_house_door(ws_id, ws_c0, Vector2i(0, -1))
	lcity.toggle_house_door(cafe_id, cafe_c0, Vector2i(0, -1))
	llife._sync()
	var ws_multi: Dictionary = llife.workshop.scale_and_vitality(ws_id)
	var cafe_multi: Dictionary = llife.cafe.scale_and_vitality(cafe_id)
	check(absf(float(ws_multi.scale_efficiency) - 1.12) < 0.01, "multi-door large workshop lifts to 1.12x full efficiency")
	check(absf(float(cafe_multi.scale_efficiency) - 1.12) < 0.01, "multi-door large cafe lifts to 1.12x full efficiency")

	# Inject a nearby social vitality zone -> both workshop & cafe stack +18% vitality boost!
	llife.time = 20.0
	llife.social.vitality_zones.append({"center": Vector2(-15.0, -15.0), "until": 50.0, "strength": 0.18})
	var ws_vit: Dictionary = llife.workshop.scale_and_vitality(ws_id)
	var cafe_vit: Dictionary = llife.cafe.scale_and_vitality(cafe_id)
	check(float(ws_vit.vitality_multiplier) > 1.15 and float(ws_vit.combined) > 1.30, "vitality zone stacks +18%% onto multi-door workshop (%.2fx)" % float(ws_vit.combined))
	check(float(cafe_vit.vitality_multiplier) > 1.15 and float(cafe_vit.combined) > 1.30, "vitality zone stacks +18%% onto multi-door cafe (%.2fx)" % float(cafe_vit.combined))
	check(float(llife.cafe.status(cafe_id).duration) < 5.0, "multi-door + vitality cafe accelerates real tea session duration (%.2fs)" % float(llife.cafe.status(cafe_id).duration))

	var snap_healthy := CoreLoopCard.build_snapshot(lcity, llife._network, llife.social.summary(), llife.social, llife.time)
	check(int(snap_healthy.large_strained) == 0 and str(snap_healthy.large_health_text).find("全部顺畅") >= 0, "dashboard confirms all large buildings healthy after adding side doors")
	check(bool(snap_healthy.has_hotspot) and str(snap_healthy.hotspot_text).find("+18%") >= 0, "dashboard highlights active neighborhood vitality hotspot in player language")
	check(snap_healthy.get("stage_checklist", []).size() >= 2, "dashboard includes crisp per-stage checklist chips")
	check(int(llife.workshop.status(ws_id).get("scale_batch_bonus", 0)) >= 1 and int(llife.workshop.status(ws_id).get("scale_capacity_bonus", 0)) >= 4, "multi-door manor workshop reflects scale batch & capacity bonus")
	check(int(llife.cafe.status(cafe_id).get("scale_capacity_bonus", 0)) >= 1, "multi-door manor cafe reflects scale capacity bonus")
	var FreeGuide = preload("res://scripts/ui/city_creation_free_spatial_guidance.gd")
	GuidedPace.set_enabled(lcity, true)
	var g_hint: Dictionary = FreeGuide.hint(lcity, llife._network)
	check(str(g_hint.get("text", "")).find("河湾初舍") >= 0 or str(g_hint.get("text", "")).find("邻里小村") >= 0, "free spatial guidance wires GuidedProgression.opening_guidance_text when guided_village_pace is active")
	var combined_copy := str(snap_healthy.large_health_text) + str(snap_healthy.social_line) + str(snap_healthy.hotspot_text)
	check(combined_copy.find("账期") < 0 and combined_copy.find("Schema") < 0 and combined_copy.find("LOD") < 0, "dashboard contains zero engineering jargon")
	llife.free()

	print("STAGES_AND_GUIDANCE ", JSON.stringify({"ok": failures.is_empty(), "checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
