extends Control
## Presentation only: the owner handles every save/open request and disk write.
## Streamlined 2-row header gives cover cards visual center stage.
const UI = preload("res://scripts/ui/valley_ui_theme.gd")
const Biomes = preload("res://scripts/world/city_creation_biome_seeds.gd")
const MapPreviews = preload("res://scripts/ui/city_creation_map_previews.gd")
const Seal = preload("res://scripts/ui/city_creation_seal_button.gd")

signal save_requested(title: String)
signal open_requested(id: String)
signal branch_requested(id: String)
signal example_requested(id: String)
signal biome_requested(id: String)
signal preview_requested(id: String)
signal stop_requested
signal mode_requested(mode: String)
signal chord_tour_requested(id: String)
signal close_requested

var title_input: LineEdit
var save_button: Button
var close_button: Button
var cards: Dictionary = {}
var open_buttons: Dictionary = {}
var preview_buttons: Dictionary = {}
var mode_buttons: Dictionary = {}
var playback_row: HBoxContainer
var playback_title: Label
var playback_progress: ProgressBar
var stop_button: Button
var _archive_data: Dictionary = {"chords": [], "landmarks": [], "performances": [], "awards": []}
var _archive_rewards: Array = []
var _music_mode := ""
var _archive_free := false
var _playing_id := ""
var _playing_title := ""
var _playing_mode := ""
var panel: PanelContainer
var scroll: ScrollContainer
var grid: GridContainer
var status_label: Label
var empty_label: Label
var source_filter: HBoxContainer
var source_selection := 0
var source_buttons: Array[Button] = []
var tabs: TabBar
var footer: Label
var _items: Array = []
var _examples: Array = []
var _examples_selected := false
var _biomes_selected := false
var biome_button: Button
var biome_buttons: Dictionary = {}
var _busy := false
var _status := ""
var _covers: Dictionary = {}
var _fit_queued := false

func _ready() -> void:
	name = "CreationGalleryPanel"
	theme = UI.make_theme()
	z_index = 180
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.name = "GalleryShade"
	shade.color = Color(0.07, 0.14, 0.12, 0.68)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	panel = PanelContainer.new()
	panel.name = "GalleryPaper"
	panel.add_theme_stylebox_override("panel", UI.panel(22))
	add_child(panel)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 10)
	panel.add_child(body)
	# Compact Header: Clean ordinary Save/Load title on left, New Town + Close on right
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	header.alignment = BoxContainer.ALIGNMENT_CENTER
	body.add_child(header)
	var heading := VBoxContainer.new()
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_theme_constant_override("separation", 2)
	header.add_child(heading)
	var main_title := _label("游戏存档", 24, false)
	UI.apply_title_font(main_title, 24)
	heading.add_child(main_title)
	var subtitle := _label("保存或读取当前城镇进度 · 也可进入示范城镇或开启新地图", 13, false)
	subtitle.add_theme_color_override("font_color", UI.MUTED)
	heading.add_child(subtitle)
	biome_button = _button("+ 世界地图")
	biome_button.name = "ChooseAcousticBiome"
	biome_button.custom_minimum_size = Vector2(108, 36)
	biome_button.tooltip_text = "自动保存当前城镇后，从 9 种风貌各异的河湾地图中开启新世界"
	biome_button.pressed.connect(func() -> void:
		select_biomes())
	header.add_child(biome_button)
	close_button = _button("返回 · Esc")
	close_button.name = "CloseGallery"
	close_button.custom_minimum_size.y = 36
	UI.subtle(close_button)
	close_button.pressed.connect(func() -> void: close_requested.emit())
	header.add_child(close_button)
	# Elevated Quick-Save Card
	var save_card := PanelContainer.new()
	save_card.name = "QuickSaveCard"
	save_card.add_theme_stylebox_override("panel", UI.card(12))
	body.add_child(save_card)
	var save_col := VBoxContainer.new()
	save_col.add_theme_constant_override("separation", 6)
	save_card.add_child(save_col)
	var save_row := HBoxContainer.new()
	save_row.add_theme_constant_override("separation", 8)
	save_col.add_child(save_row)
	title_input = LineEdit.new()
	title_input.name = "GalleryTitle"
	title_input.placeholder_text = "输入存档名称（例如：河湾小镇）"
	title_input.tooltip_text = "输入存档名称并按 Enter 或点击右侧「保存存档」"
	title_input.max_length = 64
	title_input.clear_button_enabled = true
	title_input.custom_minimum_size.y = 38
	title_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_input.add_theme_color_override("font_color", UI.INK)
	title_input.add_theme_color_override("font_placeholder_color", UI.MUTED)
	title_input.add_theme_stylebox_override("normal", UI.inset(12, 6, false))
	title_input.add_theme_stylebox_override("focus", UI.inset(12, 6, true))
	title_input.text_submitted.connect(func(_text: String) -> void: _request_save())
	save_row.add_child(title_input)
	save_button = _button("保存存档")
	save_button.name = "SaveGalleryVersion"
	save_button.custom_minimum_size = Vector2(112, 38)
	save_button.tooltip_text = "将当前城镇的建筑、道路、地形与视角保存为一个新存档"
	UI.primary(save_button)
	save_button.pressed.connect(_request_save)
	save_row.add_child(save_button)
	status_label = _label(_status, 12)
	status_label.add_theme_color_override("font_color", UI.MUTED)
	status_label.visible = not _status.is_empty()
	save_col.add_child(status_label)
	# Unified Nav Row: Primary Tabs on left, Compact Source Filter on right
	var nav_row := HBoxContainer.new()
	nav_row.name = "GalleryNavRow"
	nav_row.add_theme_constant_override("separation", 12)
	nav_row.alignment = BoxContainer.ALIGNMENT_CENTER
	body.add_child(nav_row)
	tabs = TabBar.new()
	tabs.name = "GalleryTabs"
	tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tabs.add_theme_stylebox_override("tab_selected", UI.segmented_tab(true))
	tabs.add_theme_stylebox_override("tab_unselected", UI.segmented_tab(false))
	tabs.add_theme_stylebox_override("tab_hovered", UI.segmented_tab(false, true))
	tabs.add_theme_stylebox_override("tab_disabled", UI.button("disabled"))
	tabs.add_theme_color_override("font_selected_color", UI.PAPER)
	tabs.add_theme_color_override("font_unselected_color", UI.INK)
	tabs.add_theme_color_override("font_hovered_color", UI.INK)
	tabs.add_tab("我的存档")
	tabs.add_tab("示范城镇")
	tabs.add_tab("声音与图鉴")
	tabs.add_tab("世界地图 (%d)" % Biomes.IDS.size())
	tabs.current_tab = 3 if _biomes_selected else (1 if _examples_selected else 0)
	tabs.tab_changed.connect(func(index: int) -> void:
		_biomes_selected = index == 3
		_examples_selected = index == 1
		scroll.scroll_vertical = 0
		_render_items())
	nav_row.add_child(tabs)
	source_filter = HBoxContainer.new()
	source_filter.name = "WorkSourceFilter"
	source_filter.add_theme_constant_override("separation", 4)
	nav_row.add_child(source_filter)
	for title: String in ["全部", "手动存档", "自动存档"]:
		var button := _button(title)
		button.toggle_mode = true
		button.custom_minimum_size = Vector2(72, 32)
		button.add_theme_font_size_override("font_size", 12)
		source_filter.add_child(button)
		source_buttons.append(button)
		button.pressed.connect(_filter_source.bind(source_buttons.size() - 1))
	source_buttons[0].set_pressed_no_signal(true)
	_style_source_buttons()
	playback_row = HBoxContainer.new()
	playback_row.add_theme_constant_override("separation", 12)
	body.add_child(playback_row)
	var record: Control = preload("res://scripts/ui/city_creation_phonograph_badge.gd").new()
	playback_row.add_child(record)
	var playing := VBoxContainer.new()
	playing.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	playback_row.add_child(playing)
	playback_title = _label("", 14)
	playing.add_child(playback_title)
	playback_progress = ProgressBar.new()
	playback_progress.max_value = 24.
	playback_progress.show_percentage = false
	playback_progress.custom_minimum_size.y = 8
	playing.add_child(playback_progress)
	stop_button = _button("停下唱针")
	stop_button.name = "StopPhonograph"
	stop_button.custom_minimum_size.y = 34
	UI.subtle(stop_button)
	stop_button.pressed.connect(func() -> void: stop_requested.emit())
	playback_row.add_child(stop_button)
	playback_row.hide()
	scroll = ScrollContainer.new()
	scroll.name = "GalleryScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size.y = 220
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.follow_focus = true
	body.add_child(scroll)
	var collection := VBoxContainer.new()
	collection.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(collection)
	empty_label = _label("还没有存档。\n在上方输入城镇名称并点击「保存存档」，随时保留当前进度。", 15, false)
	empty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	empty_label.custom_minimum_size.y = 140
	empty_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	empty_label.add_theme_color_override("font_color", UI.MUTED)
	collection.add_child(empty_label)
	grid = GridContainer.new()
	grid.name = "GalleryCards"
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	collection.add_child(grid)
	footer = _label("", 12)
	footer.add_theme_color_override("font_color", UI.MUTED)
	body.add_child(footer)
	resized.connect(_queue_fit)
	panel.minimum_size_changed.connect(_queue_fit)
	_render_items()
	set_busy(_busy)
	_fit()
	hide()

func _style_source_buttons() -> void:
	for i in range(source_buttons.size()):
		var b: Button = source_buttons[i]
		var selected := i == source_selection
		for state: String in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
			b.add_theme_stylebox_override(state, UI.segmented_tab(selected, state == "hover"))
		var text_color := UI.PAPER if selected else UI.INK
		for ckey: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
			b.add_theme_color_override(ckey, text_color)

func refresh(items: Array) -> void:
	_items = items.duplicate(true)
	if is_node_ready():
		_render_items()

func refresh_examples(items: Array) -> void:
	_examples = items.duplicate(true)
	if is_node_ready() and _examples_selected:
		_render_items()

func select_examples() -> void:
	if _busy:
		return
	_biomes_selected = false
	_examples_selected = true
	if is_node_ready():
		tabs.current_tab = 1

func select_biomes() -> void:
	if _busy:
		return
	_biomes_selected = true
	_examples_selected = false
	if is_node_ready():
		if tabs.current_tab != 3:
			tabs.current_tab = 3
		else:
			scroll.scroll_vertical = 0
			_render_items()

func set_status(text: String) -> void:
	_status = text
	if status_label != null:
		status_label.text = text
		status_label.visible = not text.is_empty()
		_queue_fit()

func set_busy(value: bool) -> void:
	_busy = value
	if save_button == null:
		return
	save_button.disabled = value
	close_button.disabled = value
	for button: Button in source_buttons:
		button.disabled = value
	biome_button.disabled = value
	for seed_button: Button in biome_buttons.values():
		seed_button.disabled = value
	for b: Button in preview_buttons.values():
		b.disabled = value or not bool(b.get_meta("valid", false))
	for id: String in mode_buttons:
		mode_buttons[id].disabled = value or (id != "" and not preload("res://scripts/world/city_creation_archive_rewards.gd").mode_available(id, _archive_rewards, _archive_free))
	title_input.editable = not value
	if has_meta("authorship_ui"):
		get_meta("authorship_ui").refresh()
	for index in range(tabs.tab_count):
		tabs.set_tab_disabled(index, value)
	for id: String in open_buttons:
		var button: Button = open_buttons[id]
		button.disabled = value or not bool(button.get_meta("valid", false))

func _filter_source(index: int) -> void:
	if _busy:
		return
	source_selection = index
	for i in range(source_buttons.size()):
		source_buttons[i].set_pressed_no_signal(i == index)
	_style_source_buttons()
	scroll.scroll_vertical = 0
	_render_items()

func _request_save() -> void:
	if not _busy:
		save_requested.emit(title_input.text.strip_edges())

func _input(event: InputEvent) -> void:
	if is_visible_in_tree() and event is InputEventKey and event.is_pressed() and not event.is_echo() and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		if not _busy:
			close_requested.emit()

func _queue_fit() -> void:
	if _fit_queued:
		return
	_fit_queued = true
	_fit.call_deferred()

func _fit() -> void:
	_fit_queued = false
	if panel == null:
		return
	var available := size
	var target := Vector2(minf(1180.0, available.x - 56.0), minf(790.0, available.y - 56.0))
	grid.columns = clampi(floori((target.x - 44.0 - 20.0 + 14.0) / 318.0), 1, 3)
	panel.size = target
	panel.position = (available - panel.size) * 0.5

func _render_items() -> void:
	for child: Node in grid.get_children():
		grid.remove_child(child)
		child.queue_free()
	cards.clear()
	open_buttons.clear()
	biome_buttons.clear()
	preview_buttons.clear()
	mode_buttons.clear()
	preload("res://scripts/ui/city_creation_work_authorship_ui.gd").reset_cards(self)
	source_filter.visible = not _biomes_selected and tabs.current_tab == 0
	tabs.set_tab_title(0, "我的存档 (%d)" % _items.size() if not _items.is_empty() else "我的存档")
	tabs.set_tab_title(1, "示范城镇 (%d)" % _examples.size() if not _examples.is_empty() else "示范城镇")
	if _biomes_selected:
		_render_biomes()
		return
	if tabs.current_tab == 2:
		_render_archive()
		return
	var visible_items: Array = _examples if _examples_selected else _items.filter(func(item): return source_selection == 0 or (str(item.get("reason", "")) == "manual" if source_selection == 1 else str(item.get("reason", "")) != "manual"))
	empty_label.text = "示范城镇正在准备。" if _examples_selected else "还没有存档。\n在上方输入城镇名称并点击「保存存档」，随时保留当前进度。"
	if not _examples_selected and source_selection > 0:
		empty_label.text = "还没有手动存档。" if source_selection == 1 else "还没有自动存档。"
	empty_label.visible = visible_items.is_empty()
	footer.text = "可从示范城镇开始游玩，按自己的想法继续建造并随时保存。" if _examples_selected else "读取其他存档前会自动保存当前进度 · 每次保存都会独立留存，不会覆盖旧存档。"
	for item: Dictionary in visible_items:
		var id := str(item.id)
		var valid := bool(item.get("valid", false))
		var is_manual := str(item.get("reason", "manual")) == "manual"
		var card := PanelContainer.new()
		card.name = ("Example_" if _examples_selected else "Work_") + id
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if _examples_selected:
			card.custom_minimum_size.y = 304
		card.add_theme_stylebox_override("panel", UI.card(12))
		grid.add_child(card)
		cards[id] = card
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", 7)
		card.add_child(column)
		var cover_frame := PanelContainer.new()
		var cover_box := StyleBoxFlat.new()
		cover_box.bg_color = Color("cfd8cb")
		cover_box.border_color = Color(UI.GOLD, 0.35)
		cover_box.set_border_width_all(1)
		cover_box.set_corner_radius_all(8)
		cover_frame.add_theme_stylebox_override("panel", cover_box)
		cover_frame.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
		cover_frame.custom_minimum_size.y = 158
		cover_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.add_child(cover_frame)
		var picture := TextureRect.new()
		picture.name = "Cover"
		picture.texture = _cover(str(item.get("cover_path", "")))
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		picture.mouse_filter = Control.MOUSE_FILTER_PASS if valid else Control.MOUSE_FILTER_IGNORE
		if valid:
			picture.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			picture.tooltip_text = "点击直接进入该城镇" if _examples_selected else "点击直接读取该存档"
			var cap_example := _examples_selected
			picture.gui_input.connect(func(ev: InputEvent) -> void:
				if not _busy and ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
					if cap_example:
						example_requested.emit(id)
					else:
						open_requested.emit(id))
		picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		cover_frame.add_child(picture)
		var title_row := HBoxContainer.new()
		title_row.add_theme_constant_override("separation", 6)
		title_row.alignment = BoxContainer.ALIGNMENT_CENTER
		column.add_child(title_row)
		var title := _label(str(item.get("title", "未命名河湾")), 17)
		UI.apply_title_font(title, 17)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title.max_lines_visible = 1
		title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		title_row.add_child(title)
		if not _examples_selected:
			var badge := Label.new()
			badge.text = "手动存档" if is_manual else "自动存档"
			badge.add_theme_font_size_override("font_size", 10)
			badge.add_theme_color_override("font_color", UI.PAPER if is_manual else UI.INK)
			var bstyle := StyleBoxFlat.new()
			bstyle.bg_color = UI.GREEN if is_manual else Color(0.84, 0.80, 0.72, 0.90)
			bstyle.set_corner_radius_all(9)
			bstyle.content_margin_left = 7
			bstyle.content_margin_right = 7
			bstyle.content_margin_top = 2
			bstyle.content_margin_bottom = 2
			badge.add_theme_stylebox_override("normal", bstyle)
			title_row.add_child(badge)
		if _examples_selected:
			var summary := _label(str(item.get("summary", "")), 13)
			summary.name = "ExampleSummary"
			summary.custom_minimum_size.y = 42
			summary.size_flags_vertical = Control.SIZE_EXPAND_FILL
			summary.max_lines_visible = 3
			summary.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			summary.add_theme_color_override("font_color", UI.MUTED)
			summary.tooltip_text = summary.text
			column.add_child(summary)
		else:
			var date := _label(_date(int(item.get("saved_at", 0))), 11, false)
			date.add_theme_color_override("font_color", UI.MUTED)
			column.add_child(date)
			var stats: Dictionary = item.get("stats", {})
			var stat_label := _label("%d 座房屋 · %d 个房间 · %d 场演出" % [int(stats.get("houses", 0)), int(stats.get("rooms", 0)), int(stats.get("concerts", 0))], 12)
			stat_label.add_theme_color_override("font_color", UI.INK)
			column.add_child(stat_label)
		if not valid:
			var fallback := "这座示范城镇暂时无法读取。" if _examples_selected else "存档文件损坏，当前无法读取。"
			var message := str(item.get("message", fallback))
			var warning := _label(message if not message.is_empty() else fallback, 12)
			warning.add_theme_color_override("font_color", UI.WARM_WARN)
			column.add_child(warning)
		if not _examples_selected:
			var push_down := Control.new()
			push_down.size_flags_vertical = Control.SIZE_EXPAND_FILL
			push_down.mouse_filter = Control.MOUSE_FILTER_IGNORE
			column.add_child(push_down)
			preload("res://scripts/ui/city_creation_work_authorship_ui.gd").card(self, item, card, column)
		var is_example := _examples_selected
		var action_row := HBoxContainer.new()
		action_row.add_theme_constant_override("separation", 6)
		column.add_child(action_row)
		var open_button := _button("进入城镇" if is_example else "读取存档")
		open_button.name = "PlayExample" if is_example else "OpenWork"
		open_button.custom_minimum_size.y = 34
		open_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		open_button.set_meta("valid", valid)
		open_button.disabled = _busy or not valid
		UI.primary(open_button)
		open_button.pressed.connect(func() -> void:
			if _busy:
				return
			if is_example:
				example_requested.emit(id)
			else:
				open_requested.emit(id))
		action_row.add_child(open_button)
		open_buttons[id] = open_button
		if not is_example:
			var listen := _button("♫ 试听" if id != _playing_id else "♫ 播放中")
			listen.name = "ListenWork"
			listen.custom_minimum_size.y = 34
			listen.set_meta("valid", valid)
			listen.disabled = _busy or not valid
			UI.subtle(listen)
			listen.pressed.connect(func() -> void:
				if not _busy:
					preview_requested.emit(id))
			action_row.add_child(listen)
			preview_buttons[id] = listen
	_queue_fit()

func _render_biomes() -> void:
	empty_label.hide()
	footer.text = "共 %d 张风格迥异的河湾地图，每张均配备专属地貌、远景山海与天色氛围。切换前会自动保留当前城镇存档。" % Biomes.IDS.size()
	if preload("res://scripts/world/city_creation_archive_rewards.gd").heritage_available(_archive_rewards):
		footer.text += "\n旧城留下的灵感相伴 · 新河湾任选一页传世手札。"
	for i in range(Biomes.IDS.size()):
		var id: String = Biomes.IDS[i]
		var card := Button.new()
		card.name = "Biome_" + id
		card.custom_minimum_size = Vector2(270, 266)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("normal", UI.card(10))
		card.add_theme_stylebox_override("hover", UI.button("hover"))
		card.disabled = _busy
		card.tooltip_text = Biomes.DESCRIPTIONS[i]
		var column := VBoxContainer.new()
		column.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.add_theme_constant_override("separation", 6)
		column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		column.offset_left = 10
		column.offset_right = -10
		column.offset_top = 10
		column.offset_bottom = -10
		card.add_child(column)
		# Illustrated watercolor landscape preview banner
		var banner := TextureRect.new()
		banner.name = "Preview_" + id
		banner.texture = MapPreviews.texture_for(id)
		banner.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		banner.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		banner.custom_minimum_size = Vector2(0, 110)
		banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.add_child(banner)
		var heading := HBoxContainer.new()
		heading.add_theme_constant_override("separation", 8)
		heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.add_child(heading)
		var btitle := _label(Biomes.NAMES[i], 18, false)
		btitle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		UI.apply_title_font(btitle, 18)
		heading.add_child(btitle)
		var badge := _label(Biomes.badge(id), 11, false)
		badge.add_theme_color_override("font_color", UI.GREEN)
		heading.add_child(badge)
		var desc := _label(Biomes.DESCRIPTIONS[i], 13)
		desc.size_flags_vertical = Control.SIZE_EXPAND_FILL
		column.add_child(desc)
		var meta_row := HBoxContainer.new()
		meta_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.add_child(meta_row)
		var music_label := _label("♪ " + Biomes.music_name(Biomes.descriptor(id)), 11, false)
		music_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		music_label.add_theme_color_override("font_color", UI.MUTED)
		meta_row.add_child(music_label)
		if id == "daily_resonance":
			var day_lbl := _label(Time.get_date_string_from_system(), 11, false)
			day_lbl.add_theme_color_override("font_color", UI.MUTED)
			meta_row.add_child(day_lbl)
		card.pressed.connect(func() -> void:
			if not _busy:
				biome_requested.emit(id))
		grid.add_child(card)
		biome_buttons[id] = card
	_queue_fit()

func _cover(path: String) -> Texture2D:
	if path.is_empty():
		return null
	if not _covers.has(path):
		if path.begins_with("res://") and ResourceLoader.exists(path):
			_covers[path] = load(path)
		elif FileAccess.file_exists(path):
			var image := Image.load_from_file(path)
			if image != null and not image.is_empty():
				_covers[path] = ImageTexture.create_from_image(image)
	return _covers.get(path)

func _date(saved_at: int) -> String:
	if saved_at <= 0:
		return "保存时间未知"
	var saved_seconds := floori(float(saved_at) / 1000.0)
	var local_bias: int = Time.get_time_zone_from_system().get("bias", 0)
	return Time.get_datetime_string_from_unix_time(saved_seconds + local_bias * 60).replace("T", " ")

func _label(text: String, font_size: int, wrap: bool = true) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wrap else TextServer.AUTOWRAP_OFF
	if wrap:
		label.custom_minimum_size.x = 180
	label.add_theme_font_size_override("font_size", font_size)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label

func _button(text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = 36
	return button

func refresh_archive(data: Dictionary, rewards: Array, mode: String, free: bool = false) -> void:
	_archive_data = data.duplicate(true)
	_archive_rewards = rewards.duplicate()
	_music_mode = mode
	_archive_free = free
	if is_node_ready() and tabs.current_tab == 2 and not _biomes_selected:
		_render_items()

func set_playing(id: String, title: String, mode: String) -> void:
	_playing_id = id
	_playing_title = title
	_playing_mode = mode
	playback_row.visible = not id.is_empty()
	playback_title.text = "留声机 · " + title + " · " + mode
	for key: String in preview_buttons:
		preview_buttons[key].text = "♫ 播放中" if key == id else "♫ 试听"
	_queue_fit()

func _archive_card(title: String, text: String) -> VBoxContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UI.card(14))
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(card)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	card.add_child(column)
	var t := _label(title, 17)
	UI.apply_title_font(t, 17)
	column.add_child(t)
	var copy := _label(text, 13)
	copy.add_theme_color_override("font_color", UI.MUTED)
	column.add_child(copy)
	return column

func _render_archive() -> void:
	empty_label.hide()
	footer.text = "图鉴与调式记录跨存档保留。在「我的存档」中点击「试听」可回放当时乐声；关闭面板即可继续建造。"
	preload("res://scripts/ui/city_creation_archive_collection.gd").render(self)
	var rewards = preload("res://scripts/world/city_creation_archive_rewards.gd")
	for id: String in rewards.IDS:
		var earned: bool = id in _archive_rewards
		var text: String = ("历次河湾收录声学和弦 %d / 5。" % _archive_data.get("chords", []).size()) if id == "five_chords" else "完成一次至少100屋、四时代参与的24秒地标盛典。"
		text += ("自由创作已可选择对应饰色与调式；图鉴保留真实记录。" if _archive_free else "解锁青瓷与黛瓦、C宫五声。" if id == "five_chords" else "解锁月石与鸢尾、F大七调式。")
		_archive_card(("✓ " if earned else "○ ") + str(rewards.NAMES[id]), text)
	var modes := _archive_card("为当前河湾选择调式", "按下一枚唱片，新的建造、日常合奏与地标乐章一起换调。")
	for id: String in ["", "gong_pentatonic", "impressionist_major7"]:
		var b := _button(("✓ " if id == _music_mode else "") + str(rewards.MODE_NAMES.get(id, "地貌原声")))
		b.name = "Mode_" + ("automatic" if id.is_empty() else id)
		b.disabled = _busy or (not id.is_empty() and not rewards.mode_available(id, _archive_rewards, _archive_free))
		b.tooltip_text = "用于当前河湾" if not b.disabled else "达成对应图鉴成就后解锁"
		b.pressed.connect(func() -> void:
			if not _busy:
				mode_requested.emit(id))
		modes.add_child(b)
		mode_buttons[id] = b
	var signatures = preload("res://scripts/world/city_creation_signatures.gd")
	for id: String in signatures.IDS:
		var built: bool = id in _archive_data.get("landmarks", [])
		var heard: bool = id in _archive_data.get("performances", [])
		_archive_card(("♫ " if heard else "✓ " if built else "○ ") + str(signatures.NAMES[id]), ("传世乐章已聆听。" if heard else "已建成；奏响一次完整乐章留下唱片印记。" if built else "尚未在自己的河湾中发现。") + "\n" + str(signatures.LOCAL_EFFECTS[id]))
	_queue_fit()
