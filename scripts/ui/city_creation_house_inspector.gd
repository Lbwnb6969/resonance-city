extends Node
## Refined house detail sheet with segmented tabs and clean card hierarchy.
const UI = preload("res://scripts/ui/valley_ui_theme.gd")

var pop: RefCounted
var panel: PanelContainer
var content_scroll: ScrollContainer
var appearance: VBoxContainer
var music: VBoxContainer
var mode := ""
var roles: Node
var _target := ""
var appearance_button: Button
var purpose_button: Button
var business_button: Button
var _business_at := 0
var _tab_buttons: Dictionary = {}

func setup(owner: RefCounted, ring: RefCounted) -> void:
	pop = owner
	pop.demo.add_child(self)
	roles = preload("res://scripts/ui/city_creation_role_palette.gd").new()
	roles.setup(pop)
	ring.roles.clear()
	panel = PanelContainer.new()
	panel.name = "HouseDetailSheet"
	panel.theme = UI.make_theme()
	panel.add_theme_stylebox_override("panel", UI.floating_tray(14.0, 12.0, 16))
	panel.custom_minimum_size = Vector2(288, 0)
	pop.overlay.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	panel.add_child(column)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	column.add_child(tabs)
	for id: String in ["appearance", "music"]:
		var tab := Button.new()
		tab.text = "外观" if id == "appearance" else "音乐"
		tab.name = "HouseDetail_" + id
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.custom_minimum_size.y = 32
		tab.focus_mode = Control.FOCUS_NONE
		tab.pressed.connect(show_page.bind(id))
		tabs.add_child(tab)
		_tab_buttons[id] = tab
	var close := Button.new()
	close.text = "×"
	close.tooltip_text = "收起此屋详情"
	close.custom_minimum_size = Vector2(32, 32)
	UI.subtle(close)
	close.pressed.connect(panel.hide)
	tabs.add_child(close)
	column.add_child(HSeparator.new())
	content_scroll = ScrollContainer.new()
	content_scroll.name = "HouseDetailScroll"
	content_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	content_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(content_scroll)
	var scroll_body := VBoxContainer.new()
	scroll_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll_body.add_theme_constant_override("separation", 6)
	content_scroll.add_child(scroll_body)
	appearance = VBoxContainer.new()
	appearance.name = "HouseAppearanceDetails"
	appearance.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	appearance.add_theme_constant_override("separation", 7)
	scroll_body.add_child(appearance)
	var pair := HBoxContainer.new()
	pair.add_theme_constant_override("separation", 5)
	appearance.add_child(pair)
	for button: Button in [pop.architecture_button, pop.style_button, pop.era_button]:
		button.reparent(pair)
	var palette := HBoxContainer.new()
	palette.add_theme_constant_override("separation", 6)
	appearance.add_child(palette)
	for button: Button in pop.swatches:
		button.reparent(palette)
	pop.expand_button.reparent(palette)
	var sample: Control = ring.left.find_child("SampleHouseAppearance", true, false)
	var quick_row := HBoxContainer.new()
	quick_row.name = "HouseQuickActions"
	quick_row.add_theme_constant_override("separation", 6)
	appearance.add_child(quick_row)
	sample.reparent(quick_row)
	if sample is Button:
		sample.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sample.custom_minimum_size.y = 32
		UI.subtle(sample)
		sample.add_theme_color_override("font_color", UI.INK)
	pop.color_panel.reparent(appearance)
	preload("res://scripts/ui/city_creation_artisan_swatches.gd").install(pop, pop.color_panel)
	preload("res://scripts/ui/city_creation_door_controls.gd").new().setup(pop, appearance)
	preload("res://scripts/ui/city_creation_window_details.gd").new().setup(pop, appearance)
	preload("res://scripts/ui/city_creation_dormer_choices.gd").new().setup(pop, appearance)
	preload("res://scripts/ui/city_creation_chimney_choices.gd").new().setup(pop, appearance)
	preload("res://scripts/ui/city_creation_gable_trim_choices.gd").new().setup(pop, appearance)
	preload("res://scripts/ui/city_creation_porch_choices.gd").new().setup(pop, appearance)
	preload("res://scripts/ui/city_creation_skybridge_choices.gd").new().setup(pop, appearance)
	preload("res://scripts/ui/city_creation_roof_pitch_control.gd").new().setup(pop, appearance)
	preload("res://scripts/ui/city_creation_compound_controls.gd").new().setup(pop, appearance)
	preload("res://scripts/ui/city_creation_detail_status.gd").new().setup(pop, appearance)
	music = VBoxContainer.new()
	music.name = "HouseMusicDetails"
	music.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	music.add_theme_constant_override("separation", 6)
	scroll_body.add_child(music)
	for button: Button in [pop.choir_button, pop.temperament_button, pop.concert_button, pop.parade_button]:
		button.reparent(music)
	ring.left.hide()
	ring.right.hide()
	ring.colors.hide()
	panel.hide()
	purpose_button = Button.new()
	purpose_button.name = "HousePurpose"
	purpose_button.text = "用途"
	purpose_button.custom_minimum_size = Vector2(64, 34)
	purpose_button.pressed.connect(func() -> void: panel.hide(); roles.show_for(true))
	ring.action_island.add_child(purpose_button)
	ring.action_island.move_child(purpose_button, 0)
	appearance_button = Button.new()
	appearance_button.name = "HouseAppearance"
	appearance_button.text = "外观"
	appearance_button.custom_minimum_size = Vector2(64, 34)
	UI.subtle(appearance_button)
	appearance_button.pressed.connect(func() -> void: roles.panel.hide(); show_page("appearance"))
	ring.action_island.add_child(appearance_button)
	ring.action_island.move_child(appearance_button, 1)
	ring.extra_controls = [panel, roles.panel]
	business_button = preload("res://scripts/ui/city_creation_business_step.gd").inspector(pop)
	preload("res://scripts/ui/city_creation_lean_inspector.gd").setup(self)

func _style_tabs() -> void:
	for key: String in _tab_buttons:
		var tab: Button = _tab_buttons[key]
		var selected := key == mode
		for state: String in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
			tab.add_theme_stylebox_override(state, UI.segmented_tab(selected, state == "hover"))
		var text_color := UI.PAPER if selected else UI.INK
		for ckey: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
			tab.add_theme_color_override(ckey, text_color)

func show_page(id: String) -> void:
	pop.demo.journal.scrollbook.close_all()
	id = preload("res://scripts/ui/city_creation_lean_inspector.gd").page(self, id)
	mode = id
	_target = pop.target_house_id
	appearance.visible = id == "appearance"
	music.visible = id == "music"
	_style_tabs()
	panel.show()
	fit()
	pop.refresh()
	panel.move_to_front()

func fit() -> void:
	var viewport: Vector2 = pop.overlay.get_viewport_rect().size
	var top_y := 64.0 if viewport.y < 640.0 else 84.0
	var max_scroll_h := maxf(160.0, viewport.y - top_y - 168.0)
	if content_scroll != null:
		var active_box: Control = appearance if appearance.visible else music
		var desired_h := active_box.get_combined_minimum_size().y + 8.0
		content_scroll.custom_minimum_size.y = minf(desired_h, max_scroll_h)
	panel.reset_size()
	var house: Rect2 = pop.ring.house_rect
	var px := 16.0 if house.get_center().x > viewport.x * 0.5 else viewport.x - panel.size.x - 16.0
	panel.position = Vector2(clampf(px, 8.0, maxf(8.0, viewport.x - panel.size.x - 8.0)), top_y)
	roles.fit()

func close() -> void:
	panel.hide()
	roles.panel.hide()
	mode = ""

func sync_business_step() -> void:
	if not pop.card.visible or pop.target_house_id.is_empty():
		return
	var step: Dictionary = preload("res://scripts/ui/city_creation_business_step.gd").describe(pop.demo, pop.target_house_id)
	business_button.visible = not step.action.is_empty()
	business_button.text = step.action
	business_button.tooltip_text = step.text
	if not step.text.is_empty():
		var clean_text := str(step.text).replace("\n", " · ")
		pop.status.text = clean_text
		pop.status.tooltip_text = step.text

func _process(_delta: float) -> void:
	if pop.card.visible and Time.get_ticks_msec() >= _business_at:
		_business_at = Time.get_ticks_msec() + 500
		sync_business_step()
	if (panel.visible or roles.panel.visible) and (pop.target_house_id.is_empty() and not roles.batch or not pop.demo.ui_layer.visible or pop.demo.tool not in [0, 4] or pop.demo.gallery.panel.visible):
		close()
	if panel.visible and _target != pop.target_house_id:
		close()

func _input(event: InputEvent) -> void:
	if panel.visible and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		close()
		get_viewport().set_input_as_handled()
