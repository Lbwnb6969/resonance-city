extends VBoxContainer
## Warm cozy-progression controls wrapped in a refined linen card with progress bar.
const Ledger = preload("res://scripts/world/city_creation_progression_ledger.gd")
const UI = preload("res://scripts/ui/valley_ui_theme.gd")
const CoreLoopCard = preload("res://scripts/ui/city_creation_core_loop_card.gd")

var demo: Node3D
var core_loop_card: PanelContainer
var progression_card: PanelContainer
var heading: Label
var summary: Label
var bar: ProgressBar
var action: Button
var feedback: Label
var locations: Button
var paths: Label
var working_path := ""
var last_result: Dictionary = {}
var context: Array = []
var _refresh_accum := 0.25
var _last_revision := -1
var _last_wish_epoch := -1

static func install(owner: Node3D, parent: Control) -> void:
	var page = load("res://scripts/ui/city_creation_progression_page.gd").new()
	page.demo = owner
	parent.add_child(page)
	owner.set_meta("progression_page", page)

func _ready() -> void:
	name = "ProgressionPage"
	add_theme_constant_override("separation", 8)
	preload("res://scripts/ui/city_creation_city_summary_card.gd").install(demo, self)
	core_loop_card = CoreLoopCard.install(demo, self)
	preload("res://scripts/ui/city_creation_spatial_codex.gd").install(demo, self)
	preload("res://scripts/ui/city_creation_city_chronicle.gd").install(demo, self)
	preload("res://scripts/ui/city_creation_creative_prompts_page.gd").install(demo, self)
	var card := PanelContainer.new()
	card.name = "ProgressionCard"
	card.add_theme_stylebox_override("panel", UI.card(10.0))
	add_child(card)
	progression_card = card
	var inner := VBoxContainer.new()
	inner.add_theme_constant_override("separation", 6)
	card.add_child(inner)
	heading = leaf("", 15, inner)
	heading.name = "CurrentProgression"
	UI.apply_title_font(heading, 15)
	bar = ProgressBar.new()
	bar.name = "ProgressionBar"
	bar.show_percentage = false
	bar.custom_minimum_size.y = 8
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(UI.GREEN, 0.14)
	bg.set_corner_radius_all(4)
	var fill := StyleBoxFlat.new()
	fill.bg_color = UI.GOLD
	fill.set_corner_radius_all(4)
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fill)
	inner.add_child(bar)
	summary = leaf("", 12, inner)
	summary.add_theme_color_override("font_color", UI.MUTED)
	action = demo._button("", change_policy)
	action.name = "ChangeProgression"
	action.add_theme_font_size_override("font_size", 13)
	inner.add_child(action)
	feedback = leaf("", 12, inner)
	feedback.add_theme_color_override("font_color", UI.GREEN)
	locations = demo._button("查看存档与备份位置", func() -> void: paths.visible = not paths.visible)
	locations.name = "ProgressionLocations"
	UI.subtle(locations)
	locations.add_theme_font_size_override("font_size", 12)
	inner.add_child(locations)
	paths = leaf("", 11, inner)
	paths.name = "ProgressionPaths"
	paths.add_theme_color_override("font_color", UI.MUTED)
	preload("res://scripts/ui/city_creation_scenery_foldout.gd").install(demo, self)
	preload("res://scripts/ui/city_creation_city_chronicle_page.gd").install(demo, self)
	refresh()

func _refresh_stage_card(_city: RefCounted) -> void:
	if core_loop_card != null:
		core_loop_card.refresh()

func leaf(text: String, size: int, target: Node = self) -> Label:
	var label: Label = demo._label(text, size)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	target.add_child(label)
	return label

func refresh() -> void:
	if demo == null or demo.state == null:
		return
	var city: RefCounted = demo.state
	var current := [city.get_instance_id(), city._wish_epoch]
	if context != current:
		context = current
		working_path = ""
		last_result.clear()
		feedback.text = ""
		paths.text = ""
		paths.hide()
	var is_free: bool = city.CreationPolicy.is_free(city)
	visible = is_free
	if not visible:
		return
	_refresh_stage_card(city)
	var has_cutoff: bool = city.harmony_journey.has("growth_cutoff")
	if progression_card != null:
		progression_card.visible = has_cutoff
	if not has_cutoff:
		return
	var account: Dictionary = city.cozy_progression
	if account.is_empty():
		heading.text = "轻量经营 · 可随时开关"
		bar.hide()
		summary.text = "开启后，街坊日常会慢慢累积营造点，解锁紫藤、桥灯与屋脊彩幡；随时可暂停，不影响自由造城。"
		summary.tooltip_text = "开启前会自动保存当前进度。"
		action.text = "开启轻量经营"
		UI.primary(action)
	else:
		var need: int = Ledger.threshold(int(account.level))
		heading.text = "河湾轻经营 · " + ("进行中" if account.enabled else "已暂停")
		bar.show()
		bar.max_value = float(need)
		bar.value = float(account.xp)
		summary.text = "等级%d · 营造点%d / %d" % [account.level, account.xp, need]
		summary.tooltip_text = ("含余量 %.2f" % float(account.xp_remainder)) if float(account.xp_remainder) > 0.005 else ""
		summary.text += "\n" + ("街坊日常与营造正慢慢累积雅兴，达到新等级可解锁街景风物。" if account.enabled else "已暂停积累；在途人员与货物保留，随时可恢复。")
		action.text = "暂停轻量经营" if account.enabled else "恢复轻量经营"
		if account.enabled:
			UI.subtle(action)
		else:
			UI.primary(action)
	action.tooltip_text = "开启或暂停前都会先自动备份当前城市；自由造城与基础音乐不受影响。"
	action.disabled = demo.edit_pending() or demo.gallery.busy
	locations.visible = last_result.get("ok", false) and last_result.has("backup")
	feedback.visible = not feedback.text.is_empty()

func change_policy() -> void:
	if demo.edit_pending() or demo.gallery.busy:
		return
	if demo.save_blocked:
		feedback.text = "原存档读取失败，已保留原文件；当前城镇可继续编辑，经营未更改。"
		feedback.show()
		return
	var city: RefCounted = demo.state
	if working_path.is_empty():
		working_path = default_path()
	last_result = city.begin_progression_epoch(working_path) if city.cozy_progression.is_empty() else city.CreationPolicy.set_progression_enabled(city, not city.cozy_progression.enabled, working_path)
	if last_result.ok:
		feedback.text = "已自动备份并更新河湾轻经营。"
		paths.text = "城市存档：\n" + ProjectSettings.globalize_path(working_path) + "\n原城备份：\n" + ProjectSettings.globalize_path(str(last_result.backup))
	else:
		feedback.text = "未更改经营 · " + str(last_result.message)
		paths.text = ""
		paths.hide()
	refresh()
	demo.journal.refresh(false)

func default_path() -> String:
	return preload("res://scripts/ui/city_creation_new_city.gd").path_for(demo, true)

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		_refresh_accum = 0.25
		return
	_refresh_accum += delta
	var rev := int(demo.state.revision) if demo != null and demo.state != null else -1
	var wish_ep := int(demo.state._wish_epoch) if demo != null and demo.state != null else -1
	if _refresh_accum < 0.25 and rev == _last_revision and wish_ep == _last_wish_epoch:
		return
	_refresh_accum = 0.0
	_last_revision = rev
	_last_wish_epoch = wish_ep
	refresh()
