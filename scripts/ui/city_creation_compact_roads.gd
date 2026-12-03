extends RefCounted
## One row of current road values driven directly by ToolOptionsStore.
var dock_ref: WeakRef
var dock:
	get:
		return dock_ref.get_ref()
var demo
var menu: GridContainer
var row: HBoxContainer
var heads: Dictionary = {}
var opened := ""
const LABELS = {
	"RoadStyle": ["小径", "石板", "林荫", "轨街", "卵石", "砖路", "扇石", "碎石"],
	"RoadDecoration": ["原款", "留白", "路灯", "花箱", "树池", "长椅"],
	"RoadSize": ["原宽", "窄路", "标准", "宽路", "宽街"],
	"RoadMode": ["随手画", "直路", "曲路"]
}

func setup(owner, container: Control) -> void:
	dock_ref = weakref(owner)
	demo = owner.demo
	menu = GridContainer.new()
	menu.name = "RoadChoiceMenu"
	menu.columns = 4
	menu.add_theme_constant_override("h_separation", 6)
	menu.add_theme_constant_override("v_separation", 6)
	container.add_child(menu)
	menu.hide()
	row = HBoxContainer.new()
	row.name = "CompactRoadRow"
	row.add_theme_constant_override("separation", 6)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	container.add_child(row)
	for field: String in ["RoadStyle", "RoadDecoration", "RoadSize", "More"]:
		var button: Button = dock._seal(row, "lamp" if field == "RoadDecoration" else "road", "", "选择道路选项")
		button.custom_minimum_size = Vector2(92, 52)
		button.name = field + "Current"
		heads[field] = button
		button.pressed.connect(toggle.bind(field))
		heads[field].mouse_force_pass_scroll_events = field != "RoadSize"
		heads[field].gui_input.connect(_wheel.bind(field))
	sync()

func toggle(field: String) -> void:
	opened = "" if opened == field else field
	for child: Node in menu.get_children():
		menu.remove_child(child)
		child.queue_free()
	dock.bindings.clear()
	menu.visible = not opened.is_empty()
	if opened == "More":
		_choices("RoadMode")
		var store = demo.tool_options
		var button: Button = dock._seal(menu, "district", "环岛", store.tooltip("RoadRoundabout"))
		button.custom_minimum_size = Vector2(92, 52)
		button.pressed.connect(func() -> void: store.toggle("RoadRoundabout"); toggle("More"))
		dock.bindings.append({"key": "RoadRoundabout", "button": button, "index": 0, "type": "toggle"})
		demo.get_meta("shallow_stair_control").install(menu)
		demo.get_meta("roundabout_width_control").install(menu)
	elif not opened.is_empty():
		_choices(opened)
	sync()
	dock._position_popup.call_deferred()

func _choices(field: String) -> void:
	var store = demo.tool_options
	var count: int = store.item_count(field)
	for index: int in range(count):
		var glyph: String = str(dock.OPTION_ICONS[field][index])
		var button: Button = dock._seal(menu, glyph, str(LABELS[field][index]), store.item_text(field, index))
		button.custom_minimum_size = Vector2(92, 52)
		button.pressed.connect(choose.bind(field, index))
		dock.bindings.append({"key": field, "button": button, "index": index, "type": "option"})

func choose(field: String, index: int) -> void:
	demo.tool_options.select(field, index)
	if not opened.is_empty():
		toggle(opened)
	dock._sync()

func sync() -> void:
	var store = demo.tool_options
	for field: String in ["RoadStyle", "RoadDecoration", "RoadSize"]:
		var sel: int = store.selected_index(field)
		var label: String = str(LABELS[field][sel])
		if field == "RoadSize":
			var width: float = demo.State.RoadUpgrade.width_for(demo.road_style) if sel == 0 else demo._selected_road_width()
			label = ("原 " if sel == 0 else "") + str(width) + "m"
		heads[field].caption = label
		heads[field].active = opened == field
		heads[field].tooltip_text = store.item_text(field, sel) + (" · 悬停滚轮或 [ / ] 调宽" if field == "RoadSize" else " · 点击选择")
	var tool = demo.get_meta("road_tool")
	var mode: int = tool.effective if tool.active() else tool.mode
	heads.More.kind = dock.OPTION_ICONS.RoadMode[mode]
	heads.More.caption = "画法 · " + str(LABELS.RoadMode[mode])
	heads.More.active = opened == "More"
	heads.More.tooltip_text = "画法 / 环岛 · Tab切换活动草稿直曲 · 右键取消"

func _wheel(event: InputEvent, field: String) -> void:
	if event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		if field == "RoadSize" and event.pressed:
			step(1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1)
		if field == "RoadSize":
			heads[field].accept_event()

func step(direction: int) -> void:
	var store = demo.tool_options
	var index := clampi(store.selected_index("RoadSize") + direction, 0, store.item_count("RoadSize") - 1)
	store.select("RoadSize", index)
	dock._sync()

static func change_width(owner, index: int) -> void:
	owner.road_size = index - 1
	var tool = owner.get_meta("road_tool")
	tool.signature.clear()
	tool.update(true)
