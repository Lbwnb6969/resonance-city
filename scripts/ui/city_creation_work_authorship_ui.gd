extends RefCounted
const UI = preload("res://scripts/ui/valley_ui_theme.gd")
const Metadata = preload("res://scripts/world/city_creation_work_metadata.gd")
var owner
var note: LineEdit
var seal: CheckBox
var source: Label
var _choices_row: HBoxContainer

func setup(authorship) -> void:
	owner = authorship
	var panel = owner.gallery.panel
	var row: Control = panel.title_input.get_parent()
	note = LineEdit.new()
	note.name = "WorkAuthorNote"
	note.placeholder_text = "存档备注（可选）"
	note.tooltip_text = "最多48字，保存时随存档一起记下。"
	note.max_length = 48
	note.clear_button_enabled = true
	note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	note.custom_minimum_size.y = 38
	note.add_theme_stylebox_override("normal", UI.inset(12, 6, false))
	note.add_theme_stylebox_override("focus", UI.inset(12, 6, true))
	row.add_child(note)
	row.move_child(note, 1)
	note.text_submitted.connect(func(_text): panel._request_save())
	var body: Control = row.get_parent()
	_choices_row = HBoxContainer.new()
	_choices_row.name = "WorkAuthorshipChoices"
	_choices_row.add_theme_constant_override("separation", 10)
	body.add_child(_choices_row)
	body.move_child(_choices_row, row.get_index() + 1)
	seal = CheckBox.new()
	seal.name = "WorkGildedSeal"
	seal.add_theme_font_size_override("font_size", 12)
	UI.subtle(seal)
	_choices_row.add_child(seal)
	source = Label.new()
	source.name = "CurrentWorkSource"
	source.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	source.add_theme_font_size_override("font_size", 12)
	source.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	source.add_theme_color_override("font_color", UI.MUTED)
	_choices_row.add_child(source)
	panel.set_meta("authorship_ui", self)
	refresh()

func load_current(text: String, gilded: bool) -> void:
	note.text = text
	seal.set_pressed_no_signal(gilded)
	refresh()

func refresh() -> void:
	var gallery = owner.gallery
	var earned: bool = Metadata.can_seal({"creative_settings": gallery.demo.state.creative_settings, "cozy_progression": gallery.demo.state.cozy_progression})
	note.editable = not gallery.busy
	seal.visible = earned
	seal.disabled = not earned or gallery.busy
	seal.text = "★ 设为星标存档"
	seal.tooltip_text = "为重要存档添加星标金框，方便在存档列表中一眼找到。"
	if not earned:
		seal.set_pressed_no_signal(false)
	source.visible = not owner.parent_id.is_empty()
	source.text = "当前接续自存档：" + owner.source_title
	source.tooltip_text = "下次保存会独立存为新档，并保留「" + owner.source_title + "」。"
	if _choices_row != null:
		_choices_row.visible = seal.visible or source.visible
	for button: Button in gallery.panel.get_meta("work_branch_buttons", {}).values():
		button.disabled = gallery.busy or not button.get_meta("valid", false)

func closed() -> void:
	note.release_focus()
	seal.release_focus()

static func reset_cards(panel) -> void:
	panel.set_meta("work_branch_buttons", {})

static func card(panel, item: Dictionary, root: PanelContainer, column: VBoxContainer) -> void:
	var parent := str(item.get("parent_work_id", ""))
	if not parent.is_empty():
		var title := "先前的存档"
		for other: Dictionary in panel._items:
			if other.id == parent:
				title = str(other.title)
				break
		var label: Label = panel._label("接续自：" + title, 11)
		label.name = "WorkParent"
		label.set_meta("parent_work_id", parent)
		label.tooltip_text = "从存档「" + title + "」继续建造。"
		label.max_lines_visible = 1
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.add_theme_color_override("font_color", UI.MUTED)
		column.add_child(label)
	var note := str(item.get("author_note", ""))
	if not note.is_empty():
		var label: Label = panel._label("备注：" + note, 12)
		label.name = "SavedAuthorNote"
		label.max_lines_visible = 2
		label.tooltip_text = note
		column.add_child(label)
	if item.get("gilded_seal", false) and item.get("valid", false):
		var style := UI.card(12)
		style.border_color = UI.GOLD
		style.set_border_width_all(2)
		root.add_theme_stylebox_override("panel", style)
		root.set_meta("gilded_seal", true)
		var label: Label = panel._label("★ 星标存档", 12)
		label.name = "SavedGildedSeal"
		label.add_theme_color_override("font_color", UI.GOLD)
		column.add_child(label)
	var count: int = item.get("chronicle", []).size()
	if count > 0:
		var label: Label = panel._label("城镇记录 · %d则" % count, 11)
		label.name = "SavedChronicleCount"
		label.add_theme_color_override("font_color", UI.MUTED)
		label.tooltip_text = "\n".join(item.chronicle.map(func(row): return row.caption))
		column.add_child(label)
	var button: Button = panel._button("读档并另存")
	button.name = "BranchWork"
	button.custom_minimum_size.y = 32
	button.add_theme_font_size_override("font_size", 12)
	button.tooltip_text = "读取此存档，并在下次保存时另存为新档"
	UI.subtle(button)
	button.set_meta("valid", bool(item.get("valid", false)))
	button.disabled = panel._busy or not item.get("valid", false)
	button.pressed.connect(func():
		if not panel._busy:
			panel.branch_requested.emit(str(item.id)))
	column.add_child(button)
	var buttons: Dictionary = panel.get_meta("work_branch_buttons", {})
	buttons[str(item.id)] = button
	panel.set_meta("work_branch_buttons", buttons)
