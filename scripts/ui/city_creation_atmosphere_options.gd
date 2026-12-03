extends HBoxContainer
## Compact atmosphere density selector inside F1 Handbook ("生态氛围：丰富 / 轻盈 / 极简").
const UI = preload("res://scripts/ui/valley_ui_theme.gd")

var demo: Node3D
var mode_btn: Button
var detail_lbl: Label

static func install(owner: Node3D, parent: Control) -> void:
	var row = load("res://scripts/ui/city_creation_atmosphere_options.gd").new()
	row.demo = owner
	parent.add_child(row)
	owner.set_meta("atmosphere_options", row)

func _ready() -> void:
	name = "AtmosphereOptions"
	add_theme_constant_override("separation", 8)
	var title := Label.new()
	title.text = "生态氛围"
	add_child(title)
	mode_btn = Button.new()
	mode_btn.name = "AtmosphereTierToggle"
	mode_btn.custom_minimum_size.x = 114
	mode_btn.pressed.connect(_cycle)
	add_child(mode_btn)
	detail_lbl = Label.new()
	detail_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_lbl.clip_text = true
	detail_lbl.add_theme_font_size_override("font_size", 12)
	detail_lbl.add_theme_color_override("font_color", UI.MUTED)
	add_child(detail_lbl)
	refresh.call_deferred()

func _process(_delta: float) -> void:
	if demo != null and demo.guide != null and demo.guide.visible() and not visible and demo.has_meta("living_world"):
		refresh()

func _cycle() -> void:
	var lw: Node = demo.get_meta("living_world") if demo != null and demo.has_meta("living_world") else null
	if lw != null:
		lw.cycle_tier()
	refresh()

func refresh() -> void:
	var lw: Node = demo.get_meta("living_world") if demo != null and demo.has_meta("living_world") else null
	if lw == null:
		visible = false
		return
	visible = true
	var info: Dictionary = lw.report()
	mode_btn.text = str(info.label) + " ↻"
	mode_btn.tooltip_text = "点击轮换生态表现密度：丰富（全生态）/ 轻盈（均衡流畅）/ 极简（大城省电）"
	match str(info.tier):
		"rich":
			detail_lbl.text = "全部 %d 层河湾风物开启（花瓣、粉蝶、莲池、落叶、暖晕与河船）" % int(info.active_count)
		"balanced":
			detail_lbl.text = "开启 %d / %d 层核心与水岸生态（暂停高密度落叶与粉蝶以更省电）" % [int(info.active_count), int(info.total_count)]
		_:
			detail_lbl.text = "仅保留 %d 层核心夜景暖晕、河船、雅集与水波（适合超大城镇）" % int(info.active_count)
