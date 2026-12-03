extends Node
## House Inspector sub-module: lets the player view all exposed ground walls of a selected
## house, add/remove multiple doors (left click) and assign the primary entrance (right click).
const UI = preload("res://scripts/ui/valley_ui_theme.gd")
const DoorAuthoring = preload("res://scripts/world/city_creation_door_authoring.gd")
const CityStages = preload("res://scripts/world/city_creation_city_stages.gd")

var pop: RefCounted
var box: VBoxContainer
var summary_label: Label
var scale_label: Label
var wall_pick_button: Button
var grid_scroll: ScrollContainer
var grid: GridContainer
var _last_key := ""
var _last_pick_active := false

func setup(owner: RefCounted, parent: VBoxContainer) -> void:
	pop = owner
	parent.add_child(self)
	box = VBoxContainer.new()
	box.name = "HouseDoorControls"
	box.add_theme_constant_override("separation", 4)
	parent.add_child(box)
	parent.move_child(box, 0)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	box.add_child(head)
	var title := Label.new()
	title.text = "出入口"
	UI.apply_title_font(title, 12)
	title.add_theme_color_override("font_color", UI.GREEN)
	head.add_child(title)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(spacer)
	wall_pick_button = Button.new()
	wall_pick_button.name = "WallDoorPickButton"
	wall_pick_button.text = "点墙设门"
	wall_pick_button.focus_mode = Control.FOCUS_NONE
	wall_pick_button.custom_minimum_size = Vector2(78, 24)
	wall_pick_button.add_theme_font_size_override("font_size", 11)
	wall_pick_button.tooltip_text = "开启后可在 3D 画面中直接悬停并左键一楼外墙增删门户"
	UI.subtle(wall_pick_button)
	wall_pick_button.pressed.connect(_on_toggle_wall_pick)
	head.add_child(wall_pick_button)
	summary_label = Label.new()
	summary_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	summary_label.add_theme_font_size_override("font_size", 11)
	summary_label.add_theme_color_override("font_color", UI.MUTED)
	box.add_child(summary_label)
	grid_scroll = ScrollContainer.new()
	grid_scroll.name = "DoorSlotScroll"
	grid_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	grid_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	grid_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(grid_scroll)
	grid = GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	grid_scroll.add_child(grid)
	scale_label = Label.new()
	scale_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	scale_label.add_theme_font_size_override("font_size", 11)
	scale_label.add_theme_color_override("font_color", UI.MUTED)
	box.add_child(scale_label)
	box.add_child(HSeparator.new())

func _process(_delta: float) -> void:
	if pop == null or pop.demo == null:
		return
	var pick_active := _wall_pick_active()
	if pick_active != _last_pick_active:
		_last_pick_active = pick_active
		_style_wall_pick_button(pick_active)
	if not box.is_visible_in_tree():
		return
	var hid := str(pop.target_house_id)
	if hid.is_empty():
		return
	var sig := "%s:%d" % [hid, int(pop.demo.state.revision)]
	if sig == _last_key:
		return
	_last_key = sig
	refresh(hid)

func _wall_pick_active() -> bool:
	return pop != null and pop.demo != null and pop.demo.has_meta("wall_door_mode") and bool(pop.demo.get_meta("wall_door_mode").is_active())

func _style_wall_pick_button(active: bool) -> void:
	if wall_pick_button == null:
		return
	wall_pick_button.text = "点墙中 · 退出" if active else "点墙设门"
	if active:
		UI.primary(wall_pick_button)
	else:
		UI.subtle(wall_pick_button)

func _on_toggle_wall_pick() -> void:
	if pop == null or pop.demo == null or not pop.demo.has_meta("wall_door_mode"):
		return
	var active: bool = pop.demo.get_meta("wall_door_mode").toggle()
	_last_pick_active = active
	_style_wall_pick_button(active)

func refresh(house_id: String) -> void:
	for c: Node in grid.get_children():
		grid.remove_child(c)
		c.queue_free()
	var net: RefCounted = pop.demo.life._network if pop.demo.life != null else null
	var slots := DoorAuthoring.available_slots(pop.demo.state, house_id, net)
	var open_count := 0
	var conn_count := 0
	for s: Dictionary in slots:
		if bool(s.open):
			open_count += 1
		if bool(s.connected):
			conn_count += 1
	summary_label.text = "%d 扇门 · %d 通街（左键开关/右键主门）" % [open_count, conn_count]
	if scale_label != null:
		var sc := CityStages.evaluate_building_scale(pop.demo.state, house_id, net)
		scale_label.text = "%s（人气 %d）· %s" % [str(sc.get("tier_label", "小屋")), int(sc.get("resident_weight", 2)), str(sc.get("hint", ""))]
		scale_label.add_theme_color_override("font_color", UI.GREEN if bool(sc.get("access_satisfied", true)) else UI.GOLD)
	var dir_totals: Dictionary = {}
	for s: Dictionary in slots:
		var lbl := str(s.label)
		dir_totals[lbl] = int(dir_totals.get(lbl, 0)) + 1
	var dir_seen: Dictionary = {}
	var rows := ceili(float(slots.size()) / 2.0)
	if grid_scroll != null:
		grid_scroll.custom_minimum_size.y = mini(rows, 4) * 30 + maxi(0, mini(rows, 4) - 1) * 4 if rows > 0 else 0
	for i in range(slots.size()):
		var slot: Dictionary = slots[i]
		var cid := str(slot.cell_id)
		var side: Vector2i = slot.side
		var base_lbl := str(slot.label)
		var seq := int(dir_seen.get(base_lbl, 0)) + 1
		dir_seen[base_lbl] = seq
		var wall_lbl := "%s%d" % [base_lbl, seq] if int(dir_totals.get(base_lbl, 1)) > 1 else base_lbl
		var tag := "★主门" if bool(slot.primary) else ("通街" if bool(slot.connected) else ("已开" if bool(slot.open) else "+增门"))
		var b := Button.new()
		b.text = "%s · %s" % [wall_lbl, tag]
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.y = 26
		b.add_theme_font_size_override("font_size", 11)
		b.disabled = not bool(slot.clear) and not bool(slot.open)
		b.tooltip_text = "%s · 左键增删门户 · 右键设为主门" % wall_lbl
		if bool(slot.open):
			UI.primary(b)
		else:
			UI.subtle(b)
		b.pressed.connect(func() -> void: _on_toggle(house_id, cid, side))
		b.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_RIGHT:
				_on_primary(house_id, cid, side)
				get_viewport().set_input_as_handled())
		grid.add_child(b)

func _on_toggle(house_id: String, cell_id: String, side: Vector2i) -> void:
	if pop.demo.edit_pending():
		return
	var res: Dictionary = pop.demo.state.toggle_house_door(house_id, cell_id, side)
	if bool(res.get("ok", false)):
		pop.demo._after_edit(res, "door", true, house_id)
		_last_key = ""
		refresh(house_id)
	else:
		pop.demo._message(str(res.get("message", "无法调整此墙门户")))

func _on_primary(house_id: String, cell_id: String, side: Vector2i) -> void:
	if pop.demo.edit_pending():
		return
	var res: Dictionary = pop.demo.state.set_house_primary_door(house_id, cell_id, side)
	if bool(res.get("ok", false)):
		pop.demo._after_edit(res, "door", true, house_id)
		_last_key = ""
		refresh(house_id)
	else:
		pop.demo._message(str(res.get("message", "无法设为主门")))
