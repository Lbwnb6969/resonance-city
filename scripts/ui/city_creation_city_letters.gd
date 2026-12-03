extends VBoxContainer
## Compact horizontal action strip for letters, drafts & inspiration samples inside F1 Guide.
const Journey = preload("res://scripts/world/city_creation_harmony_journey.gd")
const Unified = preload("res://scripts/world/city_creation_unified_rewards.gd")
const Vignettes = preload("res://scripts/world/city_creation_vignettes.gd")
const UI = preload("res://scripts/ui/valley_ui_theme.gd")

var demo
var summary: Label
var claim: Button
var stamp: Array = []
var sample_cursor := 0

static func install(owner: Node3D, parent: Control) -> void:
	var node = load("res://scripts/ui/city_creation_city_letters.gd").new()
	node.demo = owner
	parent.add_child(node)
	owner.set_meta("city_letters", node)

func _ready() -> void:
	name = "CityLetters"
	add_theme_constant_override("separation", 6)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 6)
	add_child(top)
	summary = Label.new()
	summary.text = "城中来信"
	summary.add_theme_font_size_override("font_size", 12)
	summary.add_theme_color_override("font_color", UI.MUTED)
	summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(summary)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	add_child(row)
	var view := Button.new()
	view.name = "ReadCityLetters"
	view.text = "查看来信与心愿"
	view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	view.add_theme_font_size_override("font_size", 12)
	UI.subtle(view)
	view.pressed.connect(read_letters)
	row.add_child(view)
	claim = Button.new()
	claim.name = "OpenPendingDraft"
	claim.text = "翻开待选手札"
	claim.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	claim.add_theme_font_size_override("font_size", 12)
	UI.subtle(claim)
	claim.pressed.connect(open_draft)
	row.add_child(claim)
	var look := Button.new()
	look.text = "定位来信空地"
	look.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	look.add_theme_font_size_override("font_size", 12)
	UI.subtle(look)
	look.pressed.connect(locate)
	row.add_child(look)
	preload("res://scripts/ui/city_creation_inspiration_sample_controls.gd").install(self)

func wishes() -> Array:
	var pins: Node = demo.ui_layer.get_child(0).get_node_or_null("CitizenWishPins")
	return pins.offers() if pins != null else []

func read_letters() -> void:
	if demo.state.CreationPolicy.is_free(demo.state):
		demo.guide.close_panel()
		demo.journal.open_panel()
		demo.get_meta("historical_tasks").open_history()
		return
	var lines: PackedStringArray = ["城中来信与心愿", "\n手札可以稍后再选。"]
	var quest: Dictionary = demo.state.harmony_journey.get("active_vignette", {})
	if not quest.is_empty():
		var template := Vignettes.template(str(quest.id))
		lines.append("\n" + str(template.title) + "\n" + str(template.prompt))
	else:
		lines.append("\n当前没有待办来信，继续随意造城。")
	for row: Dictionary in wishes().slice(0, 6):
		lines.append("· " + str(row.house_id) + "：" + str(row.caption) + "，选中这栋建筑可查看与调整。")
	lines.append("\n指向道路长椅或可达阳台按B，可停下听城；Esc或V回到原视角。")
	lines.append("\n空间微景与手札记录\n" + preload("res://scripts/world/city_creation_inspiration_samples.gd").describe(demo.state))
	demo.guide.body.text = "\n".join(lines)

func open_draft() -> void:
	if not demo.has_meta("inspiration_draft"):
		return
	demo.guide.close_panel()
	var draft: Node = demo.get_meta("inspiration_draft")
	draft.postponed = false
	draft.refresh(true)

func locate() -> void:
	if not demo.has_meta("vignette_journey"):
		return
	demo.guide.close_panel()
	demo.get_meta("vignette_journey").look_at()

func _process(_delta: float) -> void:
	if not is_visible_in_tree():
		return
	var read_btn := find_child("ReadCityLetters", true, false) as Button
	if read_btn != null:
		read_btn.text = "历史来信 · 手记" if demo.state.CreationPolicy.is_free(demo.state) else "查看来信与心愿"
	var key: Array = [demo.state.get_instance_id(), demo.state.revision, demo.state.harmony_journey]
	if key == stamp:
		return
	stamp = key.duplicate(true)
	var credits: int = int(demo.state.harmony_journey.get("draft_credits", 0))
	var free: bool = demo.state.CreationPolicy.is_free(demo.state)
	var has_vignette: bool = not demo.state.harmony_journey.get("active_vignette", {}).is_empty()
	var show_letters: bool = (not free) or credits > 0 or has_vignette or not wishes().is_empty()
	summary.get_parent().visible = show_letters
	if read_btn != null:
		read_btn.get_parent().visible = show_letters
	summary.text = "城中来信 · 待选手札 %d" % credits
	claim.disabled = credits <= 0
