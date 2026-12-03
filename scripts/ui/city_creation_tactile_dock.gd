extends RefCounted
## Main palette dock and frosted floating trays for tool controls.
const Seal = preload("res://scripts/ui/city_creation_seal_button.gd")
const Icons = preload("res://scripts/ui/city_creation_vector_icons.gd")
const UI = preload("res://scripts/ui/valley_ui_theme.gd")
const Layout = preload("res://scripts/ui/city_creation_dock_layout.gd")
const DIAMETER := 50.0
const GAP := 6

const OPTION_ICONS: Dictionary = {
	"RoadDecoration": ["road", "erase", "lamp", "garden_cafe", "vegetation", "garden_cafe"],
	"RoadMode": ["road", "straight", "road_curve"], "RoadSize": ["road", "brush_small", "brush_medium", "brush_large", "road"], "RoadStyle": ["road", "lamp", "vegetation", "rails", "road", "road", "road", "road"],
	"RemovalMode": ["erase", "house"], "Species": ["vegetation", "cypress", "shrub", "vegetation", "garden_cafe", "garden_cafe", "garden_cafe", "vegetation"], "PlantingMode": ["brush_small", "brush_large"],
	"BrushSize": ["brush_small", "brush_medium", "brush_large"], "WaterMode": ["pond", "water"],
	"WaterWidth": ["brush_small", "brush_medium", "brush_large"], "DistrictWidth": ["brush_small", "brush_medium", "brush_large"],
	"DistrictStyle": ["sundial_day", "water", "workshop", "bakery", "vegetation"],
	"DistrictEra": ["house", "terrace", "clockmaker", "vegetation"],
	"TerrainMode": ["raise", "lower", "undo", "plateau", "water"],
	"TerrainRadius": ["brush_small", "brush_medium", "brush_large"]
}

const TOOL_GROUPS: Dictionary = {
	2: [["RoadMode", "road", ["随手画", "直路", "曲路"]], ["RoadStyle", "road", ["小径", "石板", "林荫", "轨街", "卵石", "砖路", "扇石", "碎石"]], ["RoadSize", "road", ["原宽", "窄路", "标准", "宽路", "宽街"]], ["RoadDecoration", "lamp", ["原款", "留白", "路灯", "花箱", "树池", "长椅"]], ["RoadRoundabout", "district", ["环岛"]]],
	3: [["RemovalMode", "erase", ["单元", "整栋"]]],
	5: [["PlantingMode", "vegetation", ["单株", "成片"]], ["Species", "vegetation", ["橄榄", "柏树", "灌木", "金叶", "粉花", "白花", "黄花", "垂柳"]], ["BrushSize", "vegetation", ["小笔", "中笔", "大笔"]]],
	6: [["WaterMode", "water", ["池塘", "支渠"]], ["WaterWidth", "water", ["1.8m", "3.2m", "5m"]]],
	7: [["DistrictWidth", "district", ["小庭", "街坊", "宽园"]], ["DistrictStyle", "district", ["暖庭", "深流", "织机", "市集", "林间"]], ["DistrictEra", "district", ["古典", "中世", "工业", "现代"]], ["DistrictAdaptive", "district", ["随用途"]], ["DistrictReply", "audition", ["对答"]], ["DistrictLinkMode", "district", ["连街坊"]]],
	8: [["TerrainMode", "terrain", ["草丘", "洼地", "还原", "定高", "柔坡"]], ["TerrainRadius", "terrain", ["2m", "3.5m", "5m"]], ["NaturalContour", "vegetation", ["自然"]]]
}

var demo
var parent: Control
var popup: Control
var tray: PanelContainer
var bubble_rows: Control
var district_name_row: HBoxContainer
var bindings: Array[Dictionary] = []
var active_tool := -1
var house_options := false
var _house_palette_key: Variant = null
var nature_tray: PanelContainer
var nature_row: HBoxContainer
var road_palette
var target_options
var _layout_free: Variant = null
const PRIMARY := [0, 2, 4, 5, 8]
const CAPTIONS := ["筑屋", "修路", "烟火", "林水", "地形"]

func primary_tools() -> Array:
	return Layout.primary(demo.state)

func button_for(option_key: String, index: int = 0) -> Button:
	for binding: Dictionary in bindings:
		if str(binding.key) == option_key and int(binding.index) == index:
			return binding.button
	return null

static func setup(owner: Node3D, ui_parent: Control) -> RefCounted:
	var dock: RefCounted = load("res://scripts/ui/city_creation_tactile_dock.gd").new()
	dock._setup(owner, ui_parent)
	return dock

func _setup(owner: Node, parent_control: Control) -> void:
	demo = owner
	parent = parent_control
	var toolbar: PanelContainer = parent.get_node("Toolbar")
	var style := UI.floating_tray(10.0, 6.0, 24)
	toolbar.add_theme_stylebox_override("panel", style)
	toolbar.offset_left = -224
	toolbar.offset_right = 224
	toolbar.offset_top = -104
	toolbar.offset_bottom = -42
	for i in range(demo.tool_buttons.size()):
		var button: Button = demo.tool_buttons[i]
		button.set_script(Seal)
		button.configure(Icons.TOOL_KINDS[i], 46.)
		button.configure_primary()
		button.caption = CAPTIONS[PRIMARY.find(i)] if i in PRIMARY else demo.TOOL_NAMES[i]
		button.key_label = ""
		button.visible = i in PRIMARY
		button.tooltip_text = button.caption
		if i == 0:
			button.pressed.connect(func() -> void: house_options = not house_options; refresh())
	Layout.sync(self)
	# Subtle vertical separator before Undo / Redo
	var row_container: Control = demo.undo_button.get_parent()
	if row_container != null and row_container.get_node_or_null("DockHistoryDivider") == null:
		var sep := VSeparator.new()
		sep.name = "DockHistoryDivider"
		sep.custom_minimum_size = Vector2(1, 28)
		sep.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row_container.add_child(sep)
		row_container.move_child(sep, demo.undo_button.get_index())
	for button: Button in [demo.undo_button, demo.redo_button]:
		button.set_script(Seal)
		button.configure("undo" if button == demo.undo_button else "redo", 32.)
	popup = Control.new()
	popup.name = "ToolBubbles"
	popup.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	popup.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(popup)
	target_options = preload("res://scripts/ui/city_creation_terrain_target_options.gd").setup(self)
	nature_tray = PanelContainer.new()
	nature_tray.name = "NatureModeTray"
	nature_tray.add_theme_stylebox_override("panel", UI.floating_tray(10.0, 7.0, 16))
	popup.add_child(nature_tray)
	nature_row = HBoxContainer.new()
	nature_row.name = "NatureModes"
	nature_row.add_theme_constant_override("separation", GAP)
	for mode: int in range(3):
		var button := _seal(nature_row, ["vegetation", "pond", "water"][mode], ["林木", "池塘", "溪渠"][mode], "栽种林木" if mode == 0 else "挖掘睡莲池塘" if mode == 1 else "引水溪渠")
		button.pressed.connect(_nature_mode.bind(mode))
	nature_tray.add_child(nature_row)
	tray = PanelContainer.new()
	tray.name = "ToolBubbleTray"
	tray.add_theme_stylebox_override("panel", UI.floating_tray(12.0, 10.0, 18))
	popup.add_child(tray)
	bubble_rows = VBoxContainer.new()
	bubble_rows.name = "BubbleRows"
	bubble_rows.add_theme_constant_override("separation", 8)
	bubble_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tray.add_child(bubble_rows)
	district_name_row = HBoxContainer.new()
	district_name_row.name = "DistrictNameBubbles"
	district_name_row.add_theme_constant_override("separation", 8)
	var district_label := Label.new()
	district_label.text = "街坊名"
	district_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	district_label.add_theme_font_size_override("font_size", 12)
	district_label.add_theme_color_override("font_color", UI.INK)
	district_name_row.add_child(district_label)
	demo.district_name = LineEdit.new()
	demo.district_name.name = "DistrictName"
	demo.district_name.custom_minimum_size = Vector2(210, 40)
	demo.district_name.text_submitted.connect(func(value: String) -> void:
		demo._after_edit(demo.state.set_district_name(demo.selected_district, value), "terrace")
		demo.district_name.release_focus())
	district_name_row.add_child(demo.district_name)
	bubble_rows.add_child(district_name_row)
	district_name_row.hide()
	if demo.tool_options != null:
		demo.tool_options.option_changed.connect(func(_key: String, _value: Variant) -> void: _sync())
	parent.resized.connect(_position_popup)
	demo.journal.scrollbook.visibility_changed.connect(_position_popup)

func refresh() -> void:
	if demo == null or popup == null:
		return
	var tool: int = demo.tool
	Layout.sync(self)
	var scenic_on: bool = demo.has_meta("scenic_mode") and bool(demo.get_meta("scenic_mode").active)
	var toolbar: Control = parent.get_node_or_null("Toolbar")
	if toolbar != null:
		toolbar.visible = not demo.camera_rig.strolling and not scenic_on
	popup.visible = not scenic_on and tool != 7 and (bool(TOOL_GROUPS.has(tool)) or tool in [0, 1, 4]) and demo.ui_layer.visible and not demo.camera_rig.strolling and (tool != 0 or house_options)
	nature_tray.visible = not _layout_free and tool in [5, 6]
	nature_row.visible = nature_tray.visible
	district_name_row.hide()
	if not popup.visible:
		target_options.panel.hide()
		return
	if tool in [0, 1]:
		var key := [demo.state.get_instance_id(), demo.state.CreationPolicy.eras(demo.state)]
		if key != _house_palette_key:
			_house_palette_key = key
			active_tool = -1
	if active_tool != tool:
		active_tool = tool
		_rebuild(tool)
	_sync()
	_position_popup()

func _rebuild(tool: int) -> void:
	for child: Node in bubble_rows.get_children():
		if child != district_name_row:
			bubble_rows.remove_child(child)
			child.queue_free()
	bindings.clear()
	road_palette = null
	if tool == 2:
		road_palette = preload("res://scripts/ui/city_creation_compact_roads.gd").new()
		road_palette.setup(self, bubble_rows)
	var row: HBoxContainer
	var row_count := 0
	if tool in [0, 1]:
		preload("res://scripts/ui/city_creation_build_palette.gd").setup(self, bubble_rows)
	elif tool == 4:
		row = HBoxContainer.new()
		row.add_theme_constant_override("separation", GAP)
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		bubble_rows.add_child(row)
		var role_palette: Node = demo.get_meta("role_palette", null)
		var selected: String = role_palette.paint_role if role_palette != null else ""
		var button := _seal(row, "house" if selected.is_empty() else selected, "选用途" if selected.is_empty() else str(demo.spatial_popover.ROLE_LABELS[selected]), "打开共用用途选择器；连续点房安排用途")
		button.name = "BatchHousePurpose"
		button.pressed.connect(func() -> void: demo.get_meta("role_palette").show_for(false))
	var store = demo.tool_options
	for group: Array in ([] if tool == 2 else TOOL_GROUPS.get(tool, [])):
		var key := str(group[0])
		if store == null or not store.has_option(key):
			continue
		var kind: String = store.option_type(key)
		var count: int = store.item_count(key) if kind == "option" else 1
		if row == null or row_count + count > 8:
			row = HBoxContainer.new()
			row.add_theme_constant_override("separation", GAP)
			row.alignment = BoxContainer.ALIGNMENT_CENTER
			row.mouse_filter = Control.MOUSE_FILTER_IGNORE
			bubble_rows.add_child(row)
			row_count = 0
		row_count += count
		if kind == "option":
			for index: int in range(count):
				var label: String = str(group[2][index]) if index < group[2].size() else store.item_text(key, index)
				var glyph: String = str(OPTION_ICONS[key][index]) if OPTION_ICONS.has(key) else str(group[1])
				var button := _seal(row, glyph, label, store.item_text(key, index))
				var item_index := index
				var opt_key := key
				button.pressed.connect(func() -> void:
					store.select(opt_key, item_index)
					_sync())
				bindings.append({"button": button, "key": opt_key, "index": index, "type": "option"})
		elif kind == "toggle":
			var label: String = str(group[2][0])
			var button := _seal(row, str(group[1]), label, store.tooltip(key))
			var tog_key := key
			button.pressed.connect(func() -> void:
				store.toggle(tog_key)
				_sync())
			bindings.append({"button": button, "key": tog_key, "index": 0, "type": "toggle"})
	bubble_rows.move_child(district_name_row, 0)
	_position_popup.call_deferred()
	tray.pivot_offset = tray.size * 0.5
	tray.scale = Vector2.ONE * 0.90
	var spring := tray.create_tween()
	spring.tween_property(tray, "scale", Vector2.ONE, 0.20).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _seal(row: Control, kind: String, caption: String, tooltip: String) -> Button:
	var button := Button.new()
	button.set_script(Seal)
	button.configure(kind, DIAMETER)
	button.caption = caption
	button.tooltip_text = tooltip
	row.add_child(button)
	return button

func _sync() -> void:
	if road_palette != null:
		road_palette.sync()
	var store = demo.tool_options
	for binding: Dictionary in bindings:
		var button: Button = binding.button
		var key := str(binding.key)
		if binding.type == "option":
			button.active = store.selected_index(key) == int(binding.index)
			button.disabled = store.is_disabled(key, int(binding.index))
		else:
			button.active = store.is_pressed(key)
			button.disabled = store.is_disabled(key)
		button.modulate.a = 0.38 if button.disabled else 1.0
		if key == "RoadSize":
			var index: int = int(binding.index)
			var width: float = demo.State.RoadUpgrade.width_for(demo.road_style) if index == 0 else demo.State.RoadUpgrade.sizes_for(demo.road_style)[index - 1]
			button.caption = ("原 " if index == 0 else "") + str(width) + "m"
			button.tooltip_text = "道路宽度 · " + str(width) + "米"
		button.queue_redraw()
	_position_popup()

func _position_popup() -> void:
	if not is_instance_valid(popup) or not popup.visible or active_tool < 0:
		return
	var palette := bubble_rows.get_node_or_null("NewHousePalette")
	if palette != null and palette.has_method("_fit"):
		palette._fit()
	var source: Control = demo.tool_buttons[Layout.anchor(self)]
	var anchor := source.get_global_rect()
	var bounds := parent.get_viewport_rect().size
	var extent := tray.get_combined_minimum_size()
	var clamped_w := minf(extent.x, maxf(180.0, bounds.x - 28.0))
	tray.size = Vector2(clamped_w, extent.y)
	tray.pivot_offset = tray.size * 0.5
	var max_x := maxf(14.0, bounds.x - tray.size.x - 14.0)
	var left_min: float = (float(demo.journal.scrollbook.size.x) + 14.0) if demo.journal.scrollbook.visible else 14.0
	if left_min > max_x:
		left_min = 14.0
	var desired_x := anchor.get_center().x - tray.size.x * 0.5
	tray.position.x = clampf(maxf(left_min, desired_x), 14.0, max_x)
	tray.position.y = maxf(68., anchor.position.y - 16. - extent.y)
	if nature_tray.visible:
		var nature_size := nature_tray.get_combined_minimum_size()
		nature_tray.size = nature_size
		var nat_max_x := maxf(14.0, bounds.x - nature_size.x - 14.0)
		var nat_left: float = (float(demo.journal.scrollbook.size.x) + 14.0) if demo.journal.scrollbook.visible else 14.0
		if nat_left > nat_max_x:
			nat_left = 14.0
		nature_tray.position = Vector2(clampf(maxf(nat_left, anchor.get_center().x - nature_size.x * 0.5), 14.0, nat_max_x), maxf(68., tray.position.y - nature_size.y - 8.))
	target_options.refresh(self)

func _nature_mode(mode: int) -> void:
	if mode == 0:
		demo.select_tool(5)
	else:
		demo.select_tool(6)
		demo.tool_options.select("WaterMode", mode - 1)
	refresh()

func _life_role(role: String) -> void:
	if demo.selected_house.is_empty():
		demo._message("点一栋房屋，在屋顶卡片安排生活。")
		return
	demo._after_edit(demo.state.set_house_role(demo.selected_house, role), "room")
	demo.spatial_popover.open_for_house(demo.selected_house)
