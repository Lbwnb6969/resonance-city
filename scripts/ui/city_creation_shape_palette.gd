extends PanelContainer
const Brush = preload("res://scripts/world/city_creation_build_brush.gd")
const UI = preload("res://scripts/ui/valley_ui_theme.gd")
const Seal = preload("res://scripts/ui/city_creation_seal_button.gd")
const Shape = preload("res://scripts/ui/city_creation_shape_button.gd")
const Book = preload("res://scripts/ui/city_creation_prototype_book.gd")
const Styles = preload("res://scripts/ui/city_creation_house_style_picker.gd")

var dock: RefCounted
var city: RefCounted
var eras: Dictionary = {}
var cards: Dictionary = {}
var strip: HBoxContainer
var scroll: ScrollContainer
var scroll_left: Button
var scroll_right: Button
var prototype: Button
var _build_btn: Button
var _erase_btn: Button
var _caption_lbl: Label
var _sep0: VSeparator
var _header_row: HBoxContainer
var _action_row: HBoxContainer
var _header_spacer: Control
var _action_group: HBoxContainer

func setup(owner: RefCounted, parent: Control) -> void:
	dock = owner
	city = dock.demo.state
	name = "NewHousePalette"
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	parent.add_child(self)
	if not city.has_meta("new_house_brush"):
		Brush.select(city, "pastoral")
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	add_child(column)
	_header_row = HBoxContainer.new()
	_header_row.add_theme_constant_override("separation", 6)
	_header_row.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(_header_row)
	var row := _header_row
	_caption_lbl = Label.new()
	_caption_lbl.text = "新屋形状"
	UI.apply_title_font(_caption_lbl, 14)
	_caption_lbl.add_theme_color_override("font_color", UI.INK)
	row.add_child(_caption_lbl)
	_sep0 = VSeparator.new()
	_sep0.custom_minimum_size = Vector2(1, 24)
	_sep0.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_sep0)
	_build_btn = Seal.new()
	_build_btn.configure("house", 46.)
	_build_btn.caption = "营造"
	_build_btn.tooltip_text = "空地筑屋、靠屋吸附加建；上层悬空自动露台"
	_build_btn.pressed.connect(func() -> void: dock.demo.select_tool(0); _sync())
	row.add_child(_build_btn)
	_erase_btn = Seal.new()
	_erase_btn.configure("erase", 46.)
	_erase_btn.caption = "拆除"
	_erase_btn.tooltip_text = "点击模块拆除；Shift整栋"
	_erase_btn.pressed.connect(func() -> void: dock.demo.select_tool(3); _sync())
	row.add_child(_erase_btn)
	var sep1 := VSeparator.new()
	sep1.custom_minimum_size = Vector2(1, 24)
	sep1.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(sep1)
	for i in range(city.Eras.IDS.size()):
		var id: String = city.Eras.IDS[i]
		var button := Seal.new()
		button.name = "NewHouseEra_" + id
		button.configure(["prototype/portico", "prototype/venetian_loggia", "clockmaker", "vegetation"][i], 46.)
		button.caption = ["古典", "文艺", "蒸汽", "生态"][i]
		button.disabled = not city.can_build_era(id)
		row.add_child(button)
		eras[id] = button
		button.tooltip_text = city.Eras.NAMES[i] + (" · 尚未解锁" if button.disabled else " · 用于接下来新造的房屋")
		button.pressed.connect(_era.bind(id))
	_header_spacer = Control.new()
	_header_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_header_spacer)
	_action_group = HBoxContainer.new()
	_action_group.add_theme_constant_override("separation", 6)
	_action_group.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(_action_group)
	var surprise := Button.new()
	surprise.name = "NewHouseSurprise"
	surprise.text = "✦ 换搭"
	surprise.tooltip_text = "随机搭配一套和谐的时代屋式与屋瓦配色，激发新灵感"
	UI.subtle(surprise)
	surprise.pressed.connect(_surprise_combo)
	_action_group.add_child(surprise)
	prototype = Button.new()
	prototype.name = "NewHousePrototype"
	prototype.text = "原型册"
	UI.subtle(prototype)
	prototype.pressed.connect(func(): Book.obtain(dock.demo).for_brush(_rebuild))
	_action_group.add_child(prototype)
	var landmarks := Button.new()
	landmarks.name = "NewHouseLandmarks"
	landmarks.text = "地标名胜"
	UI.subtle(landmarks)
	landmarks.pressed.connect(_landmarks)
	_action_group.add_child(landmarks)
	_action_row = HBoxContainer.new()
	_action_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_action_row.visible = false
	column.add_child(_action_row)
	var strip_row := HBoxContainer.new()
	strip_row.add_theme_constant_override("separation", 6)
	strip_row.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(strip_row)
	scroll_left = _arrow_button("‹", "向左浏览更多屋式", -196)
	scroll_left.name = "ShapeScrollLeft"
	strip_row.add_child(scroll_left)
	scroll = ScrollContainer.new()
	scroll.name = "NewHouseShapes"
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.y = 104
	scroll.gui_input.connect(_on_strip_wheel)
	strip_row.add_child(scroll)
	strip = HBoxContainer.new()
	strip.add_theme_constant_override("separation", 8)
	scroll.add_child(strip)
	scroll_right = _arrow_button("›", "向右浏览更多屋式", 196)
	scroll_right.name = "ShapeScrollRight"
	strip_row.add_child(scroll_right)
	get_viewport().size_changed.connect(_fit)
	_fit()
	_rebuild()

func _arrow_button(glyph: String, tip: String, step: int) -> Button:
	var btn := Button.new()
	btn.text = glyph
	btn.tooltip_text = tip
	btn.focus_mode = Control.FOCUS_NONE
	btn.custom_minimum_size = Vector2(28, 76)
	btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	btn.add_theme_font_size_override("font_size", 18)
	UI.subtle(btn)
	btn.pressed.connect(func() -> void: _scroll_by(step))
	return btn

func _scroll_by(delta_x: int) -> void:
	var max_scroll := maxi(0, int(strip.get_combined_minimum_size().x - scroll.size.x))
	scroll.scroll_horizontal = clampi(scroll.scroll_horizontal + delta_x, 0, max_scroll)
	_update_arrows()

func _on_strip_wheel(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_scroll_by(-112)
			scroll.accept_event()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_scroll_by(112)
			scroll.accept_event()

func _update_arrows() -> void:
	if scroll == null or strip == null or scroll_left == null or scroll_right == null:
		return
	var max_scroll := maxi(0, int(strip.get_combined_minimum_size().x - maxf(scroll.size.x, scroll.custom_minimum_size.x)))
	var needs_scroll := max_scroll > 4
	scroll_left.visible = needs_scroll
	scroll_right.visible = needs_scroll
	scroll_left.disabled = scroll.scroll_horizontal <= 2
	scroll_right.disabled = scroll.scroll_horizontal >= max_scroll - 2

func _fit() -> void:
	var vp_w := get_viewport_rect().size.x
	var scroll_open: bool = dock != null and dock.demo != null and dock.demo.journal != null and dock.demo.journal.scrollbook != null and bool(dock.demo.journal.scrollbook.visible)
	var reserved_left: float = (float(dock.demo.journal.scrollbook.size.x) + 28.0) if scroll_open else 28.0
	var avail_tray := maxf(280.0, vp_w - reserved_left - 24.0)
	var compact_header := avail_tray < 630.0
	if _caption_lbl != null:
		_caption_lbl.visible = avail_tray >= 500.0
	if _sep0 != null:
		_sep0.visible = avail_tray >= 500.0
	if _action_group != null and _action_row != null and _header_row != null:
		var target_parent: Control = _action_row if compact_header else _header_row
		if _action_group.get_parent() != target_parent:
			_action_group.reparent(target_parent)
		_action_row.visible = compact_header
		if _header_spacer != null:
			_header_spacer.visible = not compact_header
	var strip_w := clampf(avail_tray - 88.0, 220.0, 624.0)
	scroll.custom_minimum_size.x = strip_w
	_update_arrows.call_deferred()

func _landmarks() -> void:
	dock.house_options = false
	dock.refresh()
	dock.demo.signatures.open_panel()

func _era(id: String) -> void:
	Brush.select(city, id)
	dock.demo.house_module_mode = false
	scroll.scroll_horizontal = 0
	_rebuild()

func _surprise_combo() -> void:
	var unlocked: Array[String] = []
	for id: String in city.Eras.IDS:
		if city.can_build_era(id):
			unlocked.append(id)
	if unlocked.is_empty():
		return
	var cur := Brush.current(city)
	var cur_era := str(cur.get("era", "pastoral"))
	var era_pool: Array[String] = unlocked.filter(func(e: String) -> bool: return e != cur_era) if unlocked.size() > 1 else unlocked
	var next_era: String = era_pool[randi() % era_pool.size()]
	var protos: Array = Brush.prototypes(next_era)
	var next_proto := str(protos[randi() % protos.size()]) if not protos.is_empty() else ""
	Brush.select(city, next_era, next_proto)
	var curated_palettes := {
		"pastoral": [["f0e4d0", "b86b4b"], ["dfd0b3", "5c4536"], ["ede2ce", "8a6a4d"], ["e7e4d6", "5f7568"]],
		"renaissance": [["f2e3cc", "c2654a"], ["ebd7bc", "a65845"], ["e8e0cf", "5f7d84"]],
		"clockwork": [["e3dacb", "4e6472"], ["dcd4c6", "8e5a44"], ["e6dfd0", "556e61"]],
		"modern_eco": [["dfd0b3", "5c4536"], ["dcd7c8", "495b63"], ["edf0ea", "5c7868"], ["f1ede2", "7d6b57"]],
	}
	var pairs: Array = curated_palettes.get(next_era, [["f0e4d0", "b86b4b"]])
	var pair: Array = pairs[randi() % pairs.size()]
	var choice := Brush.current(city).duplicate(true)
	var app: Dictionary = choice.get("appearance", {}).duplicate(true)
	app.wall = str(pair[0])
	app.roof = str(pair[1])
	choice.appearance = app
	city.set_meta("new_house_brush", choice)
	dock.demo.select_tool(0)
	dock.demo.house_module_mode = false
	dock.demo.preview_key = ""
	scroll.scroll_horizontal = 0
	_rebuild()
	var era_idx: int = city.Eras.IDS.find(next_era)
	var era_name: String = str(city.Eras.NAMES[era_idx]) if era_idx >= 0 else next_era
	var proto_name: String = Brush.Architecture.label(next_proto) if not next_proto.is_empty() else "基础屋式"
	dock.demo._message("✦ 灵感换搭 · %s · %s" % [era_name, proto_name])

func _rebuild() -> void:
	for child: Node in strip.get_children():
		strip.remove_child(child)
		child.queue_free()
	cards.clear()
	for i in range(Styles.IDS.size()):
		_card("style/" + Styles.IDS[i], Styles.NAMES[i], "基础屋式 · " + Styles.NAMES[i] + "；只用于新屋")
	var choice := Brush.current(city)
	for id: String in Brush.prototypes(str(choice.era)):
		_card("prototype/" + id, Brush.Architecture.label(id), str(Book.NOTES.get(id, "时代建筑原型")))
	_sync()
	_update_arrows.call_deferred()

func _card(key: String, label: String, description: String) -> void:
	var button := Shape.new()
	button.name = "NewHouseShape_" + key.replace("/", "_")
	button.configure(key, label)
	button.toggle_mode = true
	button.tooltip_text = description
	strip.add_child(button)
	cards[key] = button
	button.pressed.connect(_choose.bind(key))

func _choose(key: String) -> void:
	var choice := Brush.current(city)
	if key.begins_with("prototype/"):
		Brush.select(city, str(choice.era), key.trim_prefix("prototype/"))
	else:
		Brush.select(city, str(choice.era))
		choice = Brush.current(city).duplicate(true)
		var appearance: Dictionary = choice.get("appearance", {}).duplicate(true)
		appearance.style = key.trim_prefix("style/")
		choice.appearance = appearance
		city.set_meta("new_house_brush", choice)
	dock.demo.house_module_mode = false
	dock.demo.preview_key = ""
	_sync()
	if get_global_rect().position.y <= get_viewport_rect().get_center().y:
		dock.house_options = false
		dock.refresh()

func _sync() -> void:
	var choice := Brush.current(city)
	var selected := "prototype/" + str(choice.prototype) if not str(choice.prototype).is_empty() else "style/" + str(choice.get("appearance", {}).get("style", "classic"))
	if _build_btn != null:
		_build_btn.active = dock.demo.tool == 0
	if _erase_btn != null:
		_erase_btn.active = dock.demo.tool == 3
	for id: String in eras:
		eras[id].active = id == choice.era
	for key: String in cards:
		cards[key].active = key == selected
	prototype.tooltip_text = "当前：" + Brush.Architecture.label(str(choice.prototype)) + " · 查看全部轮廓和适配说明"
	_update_arrows()
