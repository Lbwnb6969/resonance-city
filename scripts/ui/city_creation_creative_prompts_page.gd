extends VBoxContainer
## Warm linen inspiration card with a clean 2-column prompt grid.
const Prompts = preload("res://scripts/world/city_creation_creative_prompts.gd")
const UI = preload("res://scripts/ui/valley_ui_theme.gd")

var demo: Node3D
var toggle_btn: Button
var content: VBoxContainer
var previews: Array[Button] = []
var preview_index := 0
var detail: Label
var active: Label
var take: Button
var leave: Button
var feedback: Label
var context: Array = []
var last_backup: Dictionary = {}
var choosing := false

static func install(owner: Node3D, parent: Control) -> void:
	var page = load("res://scripts/ui/city_creation_creative_prompts_page.gd").new()
	page.demo = owner
	parent.add_child(page)
	owner.set_meta("creative_prompts_page", page)

func leaf(text: String, size: int = 12, target: Node = self) -> Label:
	var label: Label = demo._label(text, size)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	target.add_child(label)
	return label

func _ready() -> void:
	name = "CreativePrompts"
	add_theme_constant_override("separation", 6)
	var card := PanelContainer.new()
	card.name = "CreativePromptsCard"
	card.add_theme_stylebox_override("panel", UI.card(10.0))
	add_child(card)
	var inner := VBoxContainer.new()
	inner.add_theme_constant_override("separation", 6)
	card.add_child(inner)
	toggle_btn = demo._button("今日灵感 · 随心选一题 ▸", func() -> void: content.visible = not content.visible; refresh())
	toggle_btn.name = "CreativePromptsToggle"
	toggle_btn.add_theme_font_size_override("font_size", 12)
	UI.subtle(toggle_btn)
	inner.add_child(toggle_btn)
	content = VBoxContainer.new()
	content.name = "CreativePromptsContent"
	content.add_theme_constant_override("separation", 6)
	content.hide()
	inner.add_child(content)
	active = leaf("", 12, content)
	active.add_theme_color_override("font_color", UI.GREEN)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 5)
	content.add_child(grid)
	for i in range(Prompts.IDS.size()):
		var title := str(Prompts.CARDS[Prompts.IDS[i]].title)
		var button: Button = demo._button(title, func() -> void: preview_index = i; preview(); refresh())
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.add_theme_font_size_override("font_size", 12)
		UI.subtle(button)
		grid.add_child(button)
		previews.append(button)
	detail = leaf("", 12, content)
	detail.add_theme_color_override("font_color", UI.INK)
	var action_row := HBoxContainer.new()
	action_row.add_theme_constant_override("separation", 6)
	content.add_child(action_row)
	take = demo._button("选作本城题签", choose)
	take.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	take.add_theme_font_size_override("font_size", 12)
	UI.primary(take)
	action_row.add_child(take)
	leave = demo._button("放下题签", clear_choice)
	leave.add_theme_font_size_override("font_size", 12)
	UI.subtle(leave)
	action_row.add_child(leave)
	var note := leaf("随心取一念作引，不设时限，随时可换或放下。", 11, content)
	note.add_theme_color_override("font_color", UI.MUTED)
	feedback = leaf("", 11, content)
	feedback.add_theme_color_override("font_color", UI.GREEN)
	refresh()

func preview() -> void:
	detail.text = Prompts.CARDS[Prompts.IDS[preview_index]].text

func refresh() -> void:
	var city: RefCounted = demo.state
	var current := [city.get_instance_id(), city._wish_epoch]
	if current != context:
		context = current
		last_backup = {}
		feedback.text = ""
		var index: int = Prompts.IDS.find(Prompts.selected(city))
		preview_index = maxi(0, index)
		preview()
	visible = city.CreationPolicy.is_free(city)
	var id := Prompts.selected(city)
	if toggle_btn != null:
		var arrow := "▾" if content.visible else "▸"
		toggle_btn.text = ("今日灵感 · ✦ %s %s" % [str(Prompts.CARDS[id].title), arrow]) if not id.is_empty() else ("今日灵感 · 随心选一题 " + arrow)
	active.text = "本城题签 · " + str(Prompts.CARDS[id].title) if not id.is_empty() else "随心造城，点下方卡片可阅灵感"
	var busy: bool = choosing or demo.edit_pending() or demo.gallery.busy
	for i in range(previews.size()):
		var btn: Button = previews[i]
		btn.disabled = busy
		if i == preview_index:
			UI.primary(btn)
		else:
			UI.subtle(btn)
	take.disabled = busy or id == Prompts.IDS[preview_index]
	leave.disabled = busy or id.is_empty()
	leave.visible = not id.is_empty()
	feedback.visible = not feedback.text.is_empty()

func choose() -> void:
	if choosing or demo.edit_pending() or demo.gallery.busy:
		return
	if demo.save_blocked:
		feedback.text = "原存档读取失败，题签未更改。"
		feedback.show()
		return
	var city: RefCounted = demo.state
	var revision: int = city.revision
	var epoch: int = city._wish_epoch
	var id: String = Prompts.IDS[preview_index]
	choosing = true
	refresh()
	if int(city.creative_settings.version) == 1:
		demo.gallery._set_busy(true)
		last_backup = await demo.gallery._capture("选用题签前的城市", "before_creative_prompt")
		demo.gallery._set_busy(false)
		if not last_backup.ok:
			choosing = false
			feedback.text = "原城未能收藏，题签未更改。"
			refresh()
			return
		if demo.state != city or city.revision != revision or city._wish_epoch != epoch:
			choosing = false
			refresh()
			return
	var result := Prompts.choose(city, id)
	choosing = false
	if result.ok and not result.get("no_op", false):
		demo._after_edit(result, "history")
	feedback.text = result.get("message", "")
	refresh()

func clear_choice() -> void:
	if choosing or demo.edit_pending() or demo.gallery.busy:
		return
	var result := Prompts.choose(demo.state, "")
	if result.ok and not result.get("no_op", false):
		demo._after_edit(result, "history")
	feedback.text = result.get("message", "")
	refresh()

func _process(_delta: float) -> void:
	if get_parent().is_visible_in_tree():
		refresh()
