extends RefCounted
## Minimalist in-game reference & acoustic lexicon modal (F1 / button in Journal & Ledger).
const UI = preload("res://scripts/ui/valley_ui_theme.gd")
const Copy = preload("res://scripts/ui/city_creation_copy.gd")

var demo: Node3D
var panel: Control
var paper: PanelContainer
var tabs: TabBar
var body: RichTextLabel
var close_button: Button
var _current_tab: int = 0

func setup(owner: Node3D, parent: Control) -> void:
	demo = owner
	panel = Control.new()
	panel.name = "CreationGuide"
	panel.z_index = 190
	parent.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.theme = UI.make_theme()
	var shade := ColorRect.new()
	shade.color = Color(0.07, 0.14, 0.12, 0.64)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	paper = PanelContainer.new()
	paper.name = "GuidePaper"
	paper.add_theme_stylebox_override("panel", UI.panel(22))
	panel.add_child(paper)
	paper.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	paper.add_child(column)
	var heading := HBoxContainer.new()
	heading.add_theme_constant_override("separation", 14)
	heading.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(heading)
	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_box.add_theme_constant_override("separation", 2)
	heading.add_child(title_box)
	var title_label: Label = demo._label("营造与乐理手札", 24)
	UI.apply_title_font(title_label, 24)
	title_box.add_child(title_label)
	var subtitle: Label = demo._label("一砖一瓦皆有回响 · 建筑涌现、街坊烟火与四温区声场指南", 13)
	subtitle.add_theme_color_override("font_color", UI.MUTED)
	title_box.add_child(subtitle)
	close_button = demo._button("回到河湾 · Esc", close_panel)
	close_button.name = "CloseGuide"
	close_button.focus_mode = Control.FOCUS_ALL
	UI.subtle(close_button)
	heading.add_child(close_button)
	tabs = TabBar.new()
	tabs.name = "GuideTabs"
	for tab_title: String in Copy.GUIDE_TABS:
		tabs.add_tab(tab_title)
	tabs.current_tab = 0
	tabs.tab_changed.connect(_select_tab)
	column.add_child(tabs)
	# Framed handbook page for crisp reading legibility
	var page_card := PanelContainer.new()
	page_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page_card.add_theme_stylebox_override("panel", UI.card(14))
	column.add_child(page_card)
	var scroll := ScrollContainer.new()
	scroll.name = "GuideScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size.y = 220
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	page_card.add_child(scroll)
	body = RichTextLabel.new()
	body.name = "GuideBody"
	body.bbcode_enabled = false
	body.fit_content = true
	body.scroll_active = false
	body.selection_enabled = true
	body.custom_minimum_size.x = 320
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_font_size_override("normal_font_size", 14)
	body.add_theme_color_override("default_color", UI.INK)
	body.add_theme_constant_override("line_separation", 6)
	scroll.add_child(body)
	var controls_card := PanelContainer.new()
	controls_card.name = "GuideControlsCard"
	controls_card.add_theme_stylebox_override("panel", UI.inset(12, 8, false))
	column.add_child(controls_card)
	var controls_col := VBoxContainer.new()
	controls_col.add_theme_constant_override("separation", 6)
	controls_card.add_child(controls_col)
	preload("res://scripts/ui/city_creation_creation_options.gd").install(demo, controls_col)
	preload("res://scripts/ui/city_creation_music_preferences.gd").install(demo, controls_col)
	preload("res://scripts/ui/city_creation_atmosphere_options.gd").install(demo, controls_col)
	preload("res://scripts/ui/city_creation_city_letters.gd").install(demo, controls_col)
	var footer: Label = demo._label("提示：按 F1 可随时打开或收起本手札 · 按 J 查看河湾手记 · 按 L 查看生活账本", 12)
	footer.name = "GuideFooter"
	footer.add_theme_color_override("font_color", UI.MUTED)
	column.add_child(footer)
	panel.resized.connect(_fit)
	_select_tab(0)
	_fit()
	panel.hide()

func _fit() -> void:
	if paper == null or panel == null:
		return
	var dimensions := Vector2(minf(880.0, panel.size.x - 48.0), minf(700.0, panel.size.y - 56.0))
	paper.offset_left = -dimensions.x * 0.5
	paper.offset_right = dimensions.x * 0.5
	paper.offset_top = -dimensions.y * 0.5
	paper.offset_bottom = dimensions.y * 0.5

func _select_tab(index: int) -> void:
	_current_tab = clampi(index, 0, Copy.GUIDE_TABS.size() - 1)
	tabs.set_tab_title(1, "空间与共鸣" if demo.state.CreationPolicy.is_free(demo.state) else Copy.GUIDE_TABS[1])
	paper.find_child("GuideFooter", true, false).text = "F1 收起手札 · J 河湾手记 · L " + ("城市总谱" if demo.state.CreationPolicy.is_free(demo.state) else "生活账本")
	if body != null:
		body.text = preload("res://scripts/ui/city_creation_creation_options.gd").guide_text(demo, _current_tab, Copy.guide_tab_text(_current_tab))
		body.get_parent().scroll_vertical = 0

func open_panel(tab_index: int = -1) -> void:
	if demo.edit_pending() or (demo.gallery != null and demo.gallery.busy):
		return
	demo._cancel_draft()
	demo.orbiting = false
	demo.panning = false
	demo.town.clear_preview()
	if demo.journal != null and demo.journal.panel.visible:
		demo.journal.close_panel()
	if demo.ledger != null and demo.ledger.visible():
		demo.ledger.close_panel()
	if tab_index >= 0:
		tabs.current_tab = clampi(tab_index, 0, Copy.GUIDE_TABS.size() - 1)
	_select_tab(tabs.current_tab)
	demo.ui_layer.visible = true
	panel.show()
	_fit()
	close_button.grab_focus()

func close_panel() -> void:
	if panel != null:
		panel.hide()
	if close_button != null:
		close_button.release_focus()
	demo.preview_key = ""

func visible() -> bool:
	return panel != null and panel.visible
