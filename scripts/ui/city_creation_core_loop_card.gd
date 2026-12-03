extends PanelContainer
## Clear, player-language core-loop dashboard card mounted inside Journal (J):
## - 5-stage city evolution strip & progress bar
## - Large-building portal health & quick jump to any narrow-door large house
## - Neighborhood social pulse, companion & ensemble vitality hotspots (zero jargon)
const UI = preload("res://scripts/ui/valley_ui_theme.gd")
const CityStages = preload("res://scripts/world/city_creation_city_stages.gd")
const GuidedPace = preload("res://scripts/world/city_creation_guided_progression.gd")

var demo: Node3D
var heading_label: Label
var fold_button: Button
var stage_pills: Array[PanelContainer] = []
var stage_pill_labels: Array[Label] = []
var stage_bar: ProgressBar
var checklist_box: HFlowContainer
var next_goal_label: Label
var details_box: VBoxContainer
var large_health_label: Label
var strained_box: VBoxContainer
var social_pulse_label: Label
var hotspot_label: Label
var hotspot_jump_btn: Button
var pace_button: Button
var _expanded := true
var _last_hotspot_point := Vector2.ZERO
var _has_hotspot_point := false
var _last_strained_sig := ""
var _last_checklist_sig := ""
var _last_pill_stage := -1
var _last_refresh_ms := -1000
var _last_revision := -1

static func install(owner: Node3D, parent: Control) -> PanelContainer:
	var card = load("res://scripts/ui/city_creation_core_loop_card.gd").new()
	card.demo = owner
	parent.add_child(card)
	owner.set_meta("core_loop_card", card)
	return card

static func _mood_word(avg_mood: float, avg_insp: float) -> String:
	if avg_insp >= 0.56 or avg_mood >= 0.72:
		return "兴致高昂"
	if avg_mood >= 0.60 or avg_insp >= 0.42:
		return "舒心愉悦"
	return "恬静安然"

static func _nearest_place_name(city: RefCounted, pt: Vector2) -> String:
	var best_name := "河湾街角"
	var best_d := 14.0
	if city == null:
		return best_name
	for h: Dictionary in city.houses:
		var orig: Array = h.origin
		var d := pt.distance_to(Vector2(float(orig[0]), float(orig[1])))
		if d < best_d:
			best_d = d
			best_name = str(h.get("name", "河湾小屋")) + "附近"
	return best_name

static func build_snapshot(city: RefCounted, network: RefCounted = null, social_summary: Dictionary = {}, social_obj: RefCounted = null, now: float = -1.0) -> Dictionary:
	var rep := CityStages.evaluate_city(city, network, social_summary)
	var cur_stage := int(rep.stage)
	var progress := 1.0
	if cur_stage < 5:
		var cur_spec: Dictionary = CityStages.STAGE_SPECS[cur_stage - 1]
		var next_spec: Dictionary = CityStages.STAGE_SPECS[cur_stage]
		var h_span := maxf(1.0, float(int(next_spec.min_houses) - int(cur_spec.min_houses)))
		var c_span := maxf(1.0, float(int(next_spec.min_connected) - int(cur_spec.min_connected)))
		var h_ratio := clampf(float(int(rep.houses) - int(cur_spec.min_houses)) / h_span, 0.0, 1.0)
		var c_ratio := clampf(float(int(rep.connected_houses) - int(cur_spec.min_connected)) / c_span, 0.0, 1.0)
		progress = clampf(h_ratio * 0.5 + c_ratio * 0.5, 0.0, 0.99)

	var milestones: Array[Dictionary] = []
	for spec: Dictionary in CityStages.STAGE_SPECS:
		var st := int(spec.stage)
		milestones.append({
			"stage": st,
			"roman": str(spec.roman),
			"title": str(spec.title),
			"reached": st < cur_stage,
			"current": st == cur_stage,
		})

	var strained: Array[Dictionary] = []
	var large_total := 0
	var large_healthy := 0
	if city != null:
		for h: Dictionary in city.houses:
			var hid := str(h.id)
			var sc := CityStages.evaluate_building_scale(city, hid, network)
			if str(sc.get("tier", "cottage")) == "cottage":
				continue
			large_total += 1
			if bool(sc.get("access_satisfied", true)):
				large_healthy += 1
			else:
				var orig: Array = h.origin
				strained.append({
					"id": hid,
					"name": str(h.get("name", "大屋")),
					"tier_label": str(sc.get("tier_label", "大屋")),
					"origin": Vector2(float(orig[0]), float(orig[1])),
					"hint": str(sc.get("hint", "")),
				})

	var large_text := ""
	if large_total == 0:
		large_text = "大屋承载：暂无大宅或大工坊（扩建至 3 间或 2 层后，双门或宽街可提效 +12%）"
	elif strained.is_empty():
		large_text = "大屋承载：全部顺畅（%d 座大屋满载运行 · 门路分流良好）" % large_total
	else:
		large_text = "大屋承载：%d / %d 座顺畅 · %d 座门户略窄（添一扇侧门或接宽街即可满载）" % [large_healthy, large_total, strained.size()]

	var conv := int(social_summary.get("conversations", 0))
	var comp := int(social_summary.get("companions_formed", 0))
	var ens := int(social_summary.get("ensembles", 0))
	var zones := int(social_summary.get("active_vitality_zones", 0))
	var mood_word := _mood_word(float(social_summary.get("avg_mood", 0.56)), float(social_summary.get("avg_inspiration", 0.34)))
	var social_line := "街坊心境：%s · 街角攀谈 %d · 结伴 %d 对 · 合鸣 %d 场" % [mood_word, conv, comp, ens]

	var checklist: Array[Dictionary] = []
	var h_cnt := int(rep.houses)
	var c_cnt := int(rep.connected_houses)
	var svc_cnt := int(rep.service_houses)
	var lg_cnt := int(rep.large_houses)
	var md_cnt := int(rep.multi_door_houses)
	var has_br := bool(rep.has_bridge)
	if cur_stage == 1:
		checklist.append({"done": h_cnt >= 4, "label": "房屋 %d/4" % mini(h_cnt, 4)})
		checklist.append({"done": c_cnt >= 3, "label": "通街 %d/3" % mini(c_cnt, 3)})
	elif cur_stage == 2:
		checklist.append({"done": h_cnt >= 12, "label": "房屋 %d/12" % mini(h_cnt, 12)})
		checklist.append({"done": c_cnt >= 8, "label": "通街 %d/8" % mini(c_cnt, 8)})
		checklist.append({"done": lg_cnt >= 1 or md_cnt >= 1 or svc_cnt >= 2 or conv >= 1, "label": "大宅/商坊或街角攀谈"})
	elif cur_stage == 3:
		checklist.append({"done": h_cnt >= 26, "label": "房屋 %d/26" % mini(h_cnt, 26)})
		checklist.append({"done": c_cnt >= 18, "label": "通街 %d/18" % mini(c_cnt, 18)})
		checklist.append({"done": has_br or svc_cnt >= 4, "label": "跨河建桥" if not has_br and svc_cnt < 4 else ("已建河桥" if has_br else "4 处商坊")})
	elif cur_stage == 4:
		checklist.append({"done": h_cnt >= 48, "label": "房屋 %d/48" % mini(h_cnt, 48)})
		checklist.append({"done": c_cnt >= 36, "label": "通街 %d/36" % mini(c_cnt, 36)})
		checklist.append({"done": ens >= 1 or lg_cnt >= 4, "label": "街头合鸣或大府 %d/4" % mini(lg_cnt, 4)})
	else:
		checklist.append({"done": true, "label": "房屋 %d" % h_cnt})
		checklist.append({"done": true, "label": "通街 %d" % c_cnt})
		checklist.append({"done": true, "label": "共鸣之都已成"})

	var hotspot_text := "静待相逢：用小路串起家门、面包坊与茶座，街坊便会在街角攀谈、结伴品茶。"
	var hotspot_pt := Vector2.ZERO
	var has_hotspot := false
	if social_obj != null:
		if not social_obj.vitality_zones.is_empty():
			var z: Dictionary = social_obj.vitality_zones[-1]
			hotspot_pt = Vector2(z.center)
			has_hotspot = true
			var place := _nearest_place_name(city, hotspot_pt)
			hotspot_text = "✦ 活力共鸣中：%s（%d 处正为周边工坊、面包坊与茶座提效 +18%%）" % [place, maxi(1, zones)]
		else:
			var spots: Array[Dictionary] = social_obj.recent_hotspots(now)
			if not spots.is_empty():
				hotspot_pt = Vector2(spots[0].center)
				has_hotspot = true
				var place := _nearest_place_name(city, hotspot_pt)
				var tag := "合鸣热点" if str(spots[0].get("kind", "")) == "ensemble" else "热闹街角"
				hotspot_text = "%s：%s（近期街坊常在此驻足交流）" % [tag, place]
	elif zones > 0:
		hotspot_text = "✦ 活力共鸣中：%d 处街角正为周边工坊、面包坊与茶座提效 +18%%" % zones

	return {
		"report": rep,
		"stage_progress": progress,
		"milestones": milestones,
		"stage_checklist": checklist,
		"large_total": large_total,
		"large_healthy": large_healthy,
		"large_strained": strained.size(),
		"large_health_text": large_text,
		"strained_houses": strained,
		"mood_word": mood_word,
		"social_line": social_line,
		"hotspot_text": hotspot_text,
		"hotspot_point": hotspot_pt,
		"has_hotspot": has_hotspot,
	}

func _ready() -> void:
	name = "CityStageCard"
	add_theme_stylebox_override("panel", UI.card(10.0))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	add_child(col)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	col.add_child(head)
	heading_label = _leaf("", 14, head)
	heading_label.name = "CityStageHeading"
	UI.apply_title_font(heading_label, 14)
	heading_label.add_theme_color_override("font_color", UI.GREEN)
	fold_button = demo._button("收起", _toggle_fold)
	fold_button.name = "ToggleCoreLoopFold"
	fold_button.add_theme_font_size_override("font_size", 11)
	UI.subtle(fold_button)
	head.add_child(fold_button)

	# 5-stage visual milestone strip
	var strip := HBoxContainer.new()
	strip.name = "CityStageStrip"
	strip.add_theme_constant_override("separation", 4)
	col.add_child(strip)
	for spec: Dictionary in CityStages.STAGE_SPECS:
		var pill := PanelContainer.new()
		pill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pill.tooltip_text = "%s · %s" % [str(spec.roman), str(spec.title)]
		var lbl := Label.new()
		lbl.text = str(spec.roman)
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.add_theme_font_size_override("font_size", 11)
		pill.add_child(lbl)
		strip.add_child(pill)
		stage_pills.append(pill)
		stage_pill_labels.append(lbl)

	stage_bar = ProgressBar.new()
	stage_bar.name = "CityStageProgressBar"
	stage_bar.show_percentage = false
	stage_bar.max_value = 100.0
	stage_bar.custom_minimum_size.y = 7
	stage_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(UI.GREEN, 0.14)
	bg.set_corner_radius_all(4)
	var fill := StyleBoxFlat.new()
	fill.bg_color = UI.GOLD
	fill.set_corner_radius_all(4)
	stage_bar.add_theme_stylebox_override("background", bg)
	stage_bar.add_theme_stylebox_override("fill", fill)
	col.add_child(stage_bar)

	checklist_box = HFlowContainer.new()
	checklist_box.name = "CityStageChecklist"
	checklist_box.add_theme_constant_override("h_separation", 4)
	checklist_box.add_theme_constant_override("v_separation", 4)
	col.add_child(checklist_box)

	next_goal_label = _leaf("", 12, col)
	next_goal_label.name = "CityStageNextGoal"
	next_goal_label.add_theme_color_override("font_color", UI.INK)

	details_box = VBoxContainer.new()
	details_box.name = "CoreLoopDetails"
	details_box.add_theme_constant_override("separation", 5)
	col.add_child(details_box)
	details_box.add_child(HSeparator.new())

	large_health_label = _leaf("", 11, details_box)
	large_health_label.name = "LargeHouseHealth"
	strained_box = VBoxContainer.new()
	strained_box.name = "StrainedHousesList"
	strained_box.add_theme_constant_override("separation", 4)
	details_box.add_child(strained_box)

	social_pulse_label = _leaf("", 11, details_box)
	social_pulse_label.name = "SocialPulseSummary"
	social_pulse_label.add_theme_color_override("font_color", UI.INK)
	hotspot_label = _leaf("", 11, details_box)
	hotspot_label.name = "SocialHotspotSummary"
	hotspot_label.add_theme_color_override("font_color", UI.MUTED)

	hotspot_jump_btn = demo._button("前往热闹街角看看", _focus_hotspot)
	hotspot_jump_btn.name = "JumpToSocialHotspot"
	hotspot_jump_btn.add_theme_font_size_override("font_size", 11)
	UI.subtle(hotspot_jump_btn)
	details_box.add_child(hotspot_jump_btn)

	pace_button = demo._button("", _toggle_guided_pace)
	pace_button.name = "ToggleGuidedPace"
	pace_button.add_theme_font_size_override("font_size", 12)
	details_box.add_child(pace_button)

func _leaf(text: String, size: int, target: Node) -> Label:
	var lbl: Label = demo._label(text, size)
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	target.add_child(lbl)
	return lbl

func _toggle_fold() -> void:
	_expanded = not _expanded
	details_box.visible = _expanded
	fold_button.text = "收起" if _expanded else "展开"

func _pill_style(reached: bool, current: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 4
	sb.content_margin_right = 4
	sb.content_margin_top = 2
	sb.content_margin_bottom = 2
	if current:
		sb.bg_color = UI.GREEN
		sb.border_color = UI.GOLD
		sb.set_border_width_all(1)
	elif reached:
		sb.bg_color = UI.SAGE_TINT
		sb.border_color = UI.SAGE_BORDER
		sb.set_border_width_all(1)
	else:
		sb.bg_color = Color(UI.BORDER_SOFT, 0.45)
	return sb

func refresh(force: bool = false) -> void:
	if demo == null or demo.state == null or heading_label == null:
		return
	var now_ms := Time.get_ticks_msec()
	var rev := int(demo.state.revision)
	if not force and rev == _last_revision and now_ms - _last_refresh_ms < 250:
		return
	_last_refresh_ms = now_ms
	_last_revision = rev
	var city: RefCounted = demo.state
	var net: RefCounted = demo.life._network if demo.life != null else null
	var social_obj: RefCounted = demo.life.social if demo.life != null else city.get_meta("citizen_social", null)
	var social_sum: Dictionary = social_obj.summary() if social_obj != null else city.get_meta("citizen_social_summary", {})
	var now := float(demo.life.time) if demo.life != null else -1.0
	var snap := build_snapshot(city, net, social_sum, social_obj, now)
	var rep: Dictionary = snap.report

	heading_label.text = "城市成长 · %s" % str(rep.label)
	var cur_stage := int(rep.stage)
	if cur_stage != _last_pill_stage:
		_last_pill_stage = cur_stage
		var milestones: Array = snap.milestones
		for i in range(mini(milestones.size(), stage_pills.size())):
			var m: Dictionary = milestones[i]
			var reached := bool(m.reached)
			var current := bool(m.current)
			stage_pills[i].add_theme_stylebox_override("panel", _pill_style(reached, current))
			stage_pill_labels[i].text = ("✓ " + str(m.roman)) if reached else (str(m.roman) + "·今" if current else str(m.roman))
			stage_pill_labels[i].add_theme_color_override("font_color", UI.PAPER if current else (UI.GREEN if reached else UI.MUTED))
	stage_bar.value = float(snap.stage_progress) * 100.0
	if checklist_box != null:
		var checks: Array = snap.get("stage_checklist", [])
		var csig := ""
		for item: Dictionary in checks:
			csig += ("1:" if bool(item.done) else "0:") + str(item.label) + "|"
		if csig != _last_checklist_sig:
			_last_checklist_sig = csig
			for c: Node in checklist_box.get_children():
				checklist_box.remove_child(c)
				c.queue_free()
			for item: Dictionary in checks:
				var done := bool(item.done)
				var chip := PanelContainer.new()
				var sb := StyleBoxFlat.new()
				sb.set_corner_radius_all(6)
				sb.content_margin_left = 6
				sb.content_margin_right = 6
				sb.content_margin_top = 2
				sb.content_margin_bottom = 2
				if done:
					sb.bg_color = UI.SAGE_TINT
					sb.border_color = UI.SAGE_BORDER
					sb.set_border_width_all(1)
				else:
					sb.bg_color = Color(UI.BORDER_SOFT, 0.35)
				chip.add_theme_stylebox_override("panel", sb)
				var lbl := Label.new()
				lbl.text = ("%s %s" % ["✓" if done else "○", str(item.label)])
				lbl.add_theme_font_size_override("font_size", 11)
				lbl.add_theme_color_override("font_color", UI.GREEN if done else UI.MUTED)
				chip.add_child(lbl)
				checklist_box.add_child(chip)
	next_goal_label.text = "通街 %d/%d · 人气 %d · %s" % [int(rep.connected_houses), int(rep.houses), int(rep.effective_population), str(rep.next_goal)]

	large_health_label.text = str(snap.large_health_text)
	large_health_label.add_theme_color_override("font_color", UI.WARM_WARN if int(snap.large_strained) > 0 else (UI.GREEN if int(snap.large_total) > 0 else UI.MUTED))

	var strained: Array = snap.strained_houses
	var sig := ""
	for s: Dictionary in strained:
		sig += str(s.id) + ":" + str(s.name) + "|"
	if sig != _last_strained_sig:
		_last_strained_sig = sig
		for c: Node in strained_box.get_children():
			strained_box.remove_child(c)
			c.queue_free()
		for i in range(mini(2, strained.size())):
			var s: Dictionary = strained[i]
			var origin: Vector2 = s.origin
			var hid := str(s.id)
			var btn: Button = demo._button("查看「%s」· 添侧门或接宽街" % str(s.name), func() -> void: _focus_house(hid, origin))
			btn.add_theme_font_size_override("font_size", 11)
			UI.subtle(btn)
			strained_box.add_child(btn)
	strained_box.visible = not strained.is_empty()

	social_pulse_label.text = str(snap.social_line)
	hotspot_label.text = str(snap.hotspot_text)
	hotspot_label.add_theme_color_override("font_color", UI.GREEN if str(snap.hotspot_text).begins_with("✦") else UI.MUTED)
	_has_hotspot_point = bool(snap.has_hotspot)
	_last_hotspot_point = Vector2(snap.hotspot_point)
	hotspot_jump_btn.visible = _has_hotspot_point

	var guided := GuidedPace.is_enabled(city)
	pace_button.text = "当前：村落渐进步调（点此切完全自由）" if guided else "切换为「村落渐进步调」体验"
	if guided:
		UI.primary(pace_button)
	else:
		UI.subtle(pace_button)

func _focus_house(house_id: String, origin: Vector2) -> void:
	if demo == null:
		return
	if demo.journal != null and demo.journal.panel.visible:
		demo.journal.close_panel()
	demo.focus = Vector3(origin.x, float(demo.state.street_height(origin)) + 0.5, origin.y)
	demo.zoom = minf(float(demo.zoom), 16.0)
	demo._update_camera()
	demo.selected_house = house_id
	demo._message("已定位大屋 · 可点「点墙设门」添设侧门，或将门前小路升级为宽街")

func _focus_hotspot() -> void:
	if demo == null or not _has_hotspot_point:
		return
	if demo.journal != null and demo.journal.panel.visible:
		demo.journal.close_panel()
	demo.focus = Vector3(_last_hotspot_point.x, float(demo.state.street_height(_last_hotspot_point)) + 0.5, _last_hotspot_point.y)
	demo.zoom = minf(float(demo.zoom), 16.0)
	demo._update_camera()
	demo._message("已前往街坊交流热点")

func _toggle_guided_pace() -> void:
	if demo == null or demo.state == null:
		return
	var next := not GuidedPace.is_enabled(demo.state)
	GuidedPace.set_enabled(demo.state, next)
	demo.save_delay = 3.0
	demo._refresh_ui()
	demo._message("已开启村落渐进步调（随阶段解锁体量与层高）" if next else "已切回完全自由创作（零建造限制）")
	refresh(true)
