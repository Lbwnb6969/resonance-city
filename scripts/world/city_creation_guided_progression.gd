extends RefCounted
## Optional gentle village-to-metropolis guided pace ("村落起步模式").
## - Defaults to OFF (100% unrestricted free building) so sandbox freedom & legacy tests are untouched.
## - When toggled ON by the player, provides soft stage-based quotas (preventing chaotic early sprawl)
##   that naturally expand as the village matures into a town and city, plus one-click switch back to Free.

const Stages = preload("res://scripts/world/city_creation_city_stages.gd")
const Feedback = preload("res://scripts/audio/city_creation_musical_feedback.gd")

static func is_enabled(state: RefCounted) -> bool:
	return state != null and state.guided_village_pace

static func set_enabled(state: RefCounted, enabled: bool) -> void:
	if state == null or state.guided_village_pace == enabled:
		return
	var before: Dictionary = state.snapshot()
	state.guided_village_pace = enabled
	state._commit(before, "更改营造步调")

static func check_build_house(state: RefCounted, network: RefCounted = null) -> Dictionary:
	if not is_enabled(state):
		return {"ok": true}
	var social: Dictionary = state.get_meta("citizen_social_summary", {})
	var report := Stages.evaluate_city(state, network, social)
	var limit := int(report.max_houses_guided)
	if state.houses.size() >= limit:
		return {
			"ok": false,
			"message": "当前处于「%s」（营造步调上限 %d 屋）· %s，或在手记切回完全自由" % [str(report.title), limit, str(report.next_goal)],
			"report": report,
		}
	return {"ok": true, "report": report}

static func check_build_floor(state: RefCounted, target_level: int, network: RefCounted = null) -> Dictionary:
	if not is_enabled(state):
		return {"ok": true}
	var social: Dictionary = state.get_meta("citizen_social_summary", {})
	var report := Stages.evaluate_city(state, network, social)
	var max_floors := int(report.max_floors_guided)
	if target_level + 1 > max_floors:
		return {
			"ok": false,
			"message": "「%s」暂开放至 %d 层建筑 · 升级至下一阶段后解锁更高楼层，或切回完全自由" % [str(report.title), max_floors],
			"report": report,
		}
	return {"ok": true, "report": report}

static func opening_guidance_text(state: RefCounted, network: RefCounted = null) -> String:
	var social: Dictionary = state.get_meta("citizen_social_summary", {})
	var report := Stages.evaluate_city(state, network, social)
	if state.houses.is_empty():
		return "「%s」点地落下一座小屋（Q/E 可预选大门朝向）· F1 翻阅手札" % str(report.title)
	if state.roads.is_empty():
		return "「%s」切「修路」把家门连上小路，迎接第一位街坊" % str(report.title)
	if not str(report.burden_note).is_empty():
		return "「%s」%s" % [str(report.label), str(report.burden_note)]
	return "「%s」%s" % [str(report.label), str(report.next_goal)]

static func poll_stage_advance(demo: Node3D) -> Dictionary:
	if demo == null or demo.state == null:
		return {}
	var net: RefCounted = demo.life._network if demo.life != null else null
	var social: Dictionary = demo.state.get_meta("citizen_social_summary", {})
	var report := Stages.evaluate_city(demo.state, net, social)
	var cid: int = demo.state.get_instance_id()
	var prev_cid := int(demo.get_meta("_stage_city_id", -1))
	var prev_stage := int(demo.get_meta("_stage_last_level", 0))
	var cur_stage := int(report.stage)
	if prev_cid != cid:
		demo.set_meta("_stage_city_id", cid)
		demo.set_meta("_stage_last_level", cur_stage)
		return report
	if cur_stage > prev_stage:
		demo.set_meta("_stage_last_level", cur_stage)
		if demo.music != null:
			Feedback.play(demo.music, "stage_up", Vector2(demo.focus.x, demo.focus.z))
		if demo.has_method("_message") and demo.ui_layer != null and demo.ui_layer.visible:
			demo._message("✦ 城市跃迁至「%s」· %s" % [str(report.label), str(report.next_goal)])
		report["advanced"] = true
	return report
