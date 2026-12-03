extends PanelContainer
## Compact warm-linen "河湾小志" city snapshot card at the top of J (Journal).
const UI = preload("res://scripts/ui/valley_ui_theme.gd")

var demo: Node3D
var mood_label: Label
var stats_label: Label
var eras_label: Label
var _stamp: Array = []

static func install(owner: Node3D, parent: Control) -> Node:
	var card = load("res://scripts/ui/city_creation_city_summary_card.gd").new()
	card.demo = owner
	parent.add_child(card)
	parent.move_child(card, 0)
	owner.set_meta("city_summary_card", card)
	return card

func _ready() -> void:
	name = "CitySummaryCard"
	add_theme_stylebox_override("panel", UI.card(10.0))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	add_child(col)
	mood_label = Label.new()
	mood_label.name = "CityMoodTitle"
	UI.apply_title_font(mood_label, 15)
	mood_label.add_theme_color_override("font_color", UI.GREEN)
	col.add_child(mood_label)
	stats_label = Label.new()
	stats_label.name = "CityStatsSummary"
	stats_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stats_label.add_theme_font_size_override("font_size", 12)
	stats_label.add_theme_color_override("font_color", UI.INK)
	col.add_child(stats_label)
	eras_label = Label.new()
	eras_label.name = "CityErasSummary"
	eras_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	eras_label.add_theme_font_size_override("font_size", 11)
	eras_label.add_theme_color_override("font_color", UI.MUTED)
	col.add_child(eras_label)
	var actions := HBoxContainer.new()
	actions.name = "CityLivingActions"
	actions.add_theme_constant_override("separation", 6)
	col.add_child(actions)
	var tour_btn: Button = demo._button("✦ 巡礼 · T", func() -> void:
		var t: Node = demo.get_meta("scenic_city_tour", null)
		if t != null: t.start())
	tour_btn.name = "StartCityTour"
	tour_btn.tooltip_text = "河湾巡礼 · 自动镜头漫游城镇亮点（快捷键 T）"
	tour_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tour_btn.add_theme_font_size_override("font_size", 11)
	UI.subtle(tour_btn)
	actions.add_child(tour_btn)
	var fest_btn: Button = demo._button("✦ 放灯 · G", func() -> void:
		if demo.journal != null and demo.journal.scrollbook.visible:
			demo.journal.scrollbook.close_all()
		var f: Node = demo.get_meta("festival_lanterns", null)
		if f != null: f.trigger())
	fest_btn.name = "StartFestivalLanterns"
	fest_btn.tooltip_text = "河湾放灯雅集 · 放飞天灯与河灯（快捷键 G）"
	fest_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fest_btn.add_theme_font_size_override("font_size", 11)
	UI.subtle(fest_btn)
	actions.add_child(fest_btn)
	var home_btn: Button = demo._button("⌂ 全景 · H", func() -> void:
		demo.focus = Vector3(float(demo.state.river_x(0.0)), 0.5, 0.0)
		demo.zoom = 26.0
		demo.pitch = 0.62
		demo._update_camera())
	home_btn.name = "ResetOverviewCamera"
	home_btn.tooltip_text = "一键回到河湾全景视角（快捷键 H）"
	home_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	home_btn.add_theme_font_size_override("font_size", 11)
	UI.subtle(home_btn)
	actions.add_child(home_btn)
	refresh()

func _mood_title(houses: int, bridges: int, landmarks: int, era_count: int, districts: int) -> String:
	if houses == 0:
		return "河湾小志 · 初萌草坡"
	if era_count >= 4 and houses >= 12:
		return "河湾小志 · 四时代共鸣之城"
	if districts >= 2:
		return "河湾小志 · 街巷成韵小城"
	if landmarks >= 2:
		return "河湾小志 · 名胜花苑河湾"
	if bridges >= 1 and houses >= 4:
		return "河湾小志 · 桥影水乡"
	if houses >= 6:
		return "河湾小志 · 烟火渐浓街坊"
	return "河湾小志 · 临水初居"

func refresh() -> void:
	if demo == null or demo.state == null:
		return
	var city: RefCounted = demo.state
	visible = city.CreationPolicy.is_free(city)
	if not visible:
		return
	var key := [city.get_instance_id(), city.revision, city._wish_epoch]
	if key == _stamp:
		return
	_stamp = key
	var h_count: int = city.houses.size()
	var r_count: int = city.roads.size()
	var b_count := 0
	for road: Dictionary in city.roads:
		if bool(road.get("bridge", false)):
			b_count += 1
	var p_count: int = city.plants.size()
	var w_count: int = city.waters.size()
	var lm_count: int = city.placed_landmarks.size()
	var era_names := {"pastoral": "古典", "renaissance": "文艺", "clockwork": "蒸汽", "modern_eco": "生态"}
	var era_set: Dictionary = {}
	for h: Dictionary in city.houses:
		var e := str(h.get("era", "pastoral"))
		if era_names.has(e):
			era_set[e] = true
	var districts := 0
	var clusters := 0
	if h_count > 0 or lm_count > 0:
		for sp: Dictionary in city.functional_zones().get("spaces", []):
			if sp.stage == "district":
				districts += 1
			elif sp.stage == "cluster":
				clusters += 1
	mood_label.text = _mood_title(h_count, b_count, lm_count, era_set.size(), districts)
	var lm_tail := " · %d 处名胜" % lm_count if lm_count > 0 else ""
	stats_label.text = "%d 座房屋 · %d 段路（%d 座桥）\n%d 株林木 · %d 处水岸%s" % [h_count, r_count, b_count, p_count, w_count, lm_tail]
	var tags: PackedStringArray = []
	for k: String in ["pastoral", "renaissance", "clockwork", "modern_eco"]:
		if era_set.has(k):
			tags.append(era_names[k])
	var era_line := ("风貌：" + " / ".join(tags)) if not tags.is_empty() else "风貌：静候第一座小屋"
	var space_line := " · 已成街区 %d / 渐成一景 %d" % [districts, clusters] if (districts + clusters) > 0 else ""
	eras_label.text = era_line + space_line

func _process(_delta: float) -> void:
	if is_visible_in_tree():
		refresh()
