extends PanelContainer
## One nonmodal folio sheet docked cleanly on the left edge. Empty city space keeps normal input.
const UI = preload("res://scripts/ui/valley_ui_theme.gd")

var demo: Node3D
var pages: Dictionary = {}
var tabs: Dictionary = {}
var content: Control
var current := ""
var tween: Tween

static func obtain(owner: Node3D, parent: Control) -> PanelContainer:
	var existing := parent.get_node_or_null("RiverPaperScroll")
	if existing != null:
		return existing
	var book = load("res://scripts/ui/city_creation_paper_scroll.gd").new()
	book.setup(owner, parent)
	return book

func setup(owner: Node3D, parent: Control) -> void:
	demo = owner
	name = "RiverPaperScroll"
	parent.add_child(self)
	theme = UI.make_theme()
	add_theme_stylebox_override("panel", UI.folio_drawer(14.0))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	add_child(column)
	var heading := HBoxContainer.new()
	heading.add_theme_constant_override("separation", 6)
	column.add_child(heading)
	var tab_tray := PanelContainer.new()
	tab_tray.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var tray_style := StyleBoxFlat.new()
	tray_style.bg_color = UI.CARD
	tray_style.border_color = UI.BORDER_SOFT
	tray_style.set_border_width_all(1)
	tray_style.set_corner_radius_all(11)
	tray_style.content_margin_left = 3
	tray_style.content_margin_right = 3
	tray_style.content_margin_top = 3
	tray_style.content_margin_bottom = 3
	tab_tray.add_theme_stylebox_override("panel", tray_style)
	heading.add_child(tab_tray)
	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 3)
	tab_tray.add_child(tab_row)
	for id: String in ["journal", "landmarks", "ledger"]:
		var tab := Button.new()
		tab.text = {"journal": "手记", "landmarks": "名胜", "ledger": "账本"}[id]
		tab.custom_minimum_size = Vector2(64, 30)
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.toggle_mode = true
		tab.focus_mode = Control.FOCUS_NONE
		tab.add_theme_font_size_override("font_size", 13)
		tab.pressed.connect(show_page.bind(id))
		tab_row.add_child(tab)
		tabs[id] = tab
	_sync_tab_labels()
	_style_tabs()
	var close := Button.new()
	close.text = "×"
	close.tooltip_text = "合上手卷 · Esc"
	close.custom_minimum_size = Vector2(34, 34)
	close.focus_mode = Control.FOCUS_NONE
	UI.subtle(close)
	close.pressed.connect(close_all)
	heading.add_child(close)
	content = Control.new()
	content.name = "ScrollPages"
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(content)
	parent.resized.connect(fit)
	fit()
	hide()

func _drawer_width() -> float:
	var p := get_parent()
	var vp_w: float = float(p.size.x) if p is Control and p.size.x > 0.0 else float(get_viewport_rect().size.x)
	return 268.0 if vp_w < 900.0 else 310.0

func _sync_tab_labels() -> void:
	if tabs.has("ledger"):
		var is_free: bool = demo != null and demo.state != null and demo.state.CreationPolicy.is_free(demo.state)
		tabs["ledger"].text = "总谱" if is_free else "账本"
	var compact := _drawer_width() < 290.0
	for tab: Button in tabs.values():
		tab.custom_minimum_size = Vector2(52 if compact else 64, 30)

func _style_tabs() -> void:
	for key: String in tabs:
		var tab: Button = tabs[key]
		var selected := key == current
		for state: String in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
			tab.add_theme_stylebox_override(state, UI.segmented_tab(selected, state == "hover"))
		var text_color := UI.PAPER if selected else UI.INK
		for ckey: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
			tab.add_theme_color_override(ckey, text_color)

func attach(page: Control, id: String) -> void:
	content.add_child(page)
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pages[id] = page
	page.visibility_changed.connect(_page_visibility.bind(id))
	page.hide()

func fit() -> void:
	_sync_tab_labels()
	var w := _drawer_width()
	position = Vector2(0., 70.) if visible else Vector2(-w, 70.)
	size = Vector2(w, maxf(240., get_parent().size.y - 190.))

func show_page(id: String) -> void:
	if demo.has_meta("batch_edit"):
		demo.get_meta("batch_edit").close()
	if demo.get("spatial_popover") != null:
		demo.spatial_popover.close()
	current = id
	_sync_tab_labels()
	for key: String in pages:
		pages[key].visible = key == id
		tabs[key].button_pressed = key == id
	_style_tabs()
	if tween != null:
		tween.kill()
	var was_visible := visible
	var w := _drawer_width()
	show()
	size = Vector2(w, maxf(240., get_parent().size.y - 190.))
	if not was_visible:
		position = Vector2(-w, 70.)
	tween = create_tween()
	tween.tween_property(self, "position:x", 0., .22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	var presenter: RefCounted = demo.get({"journal": "journal", "landmarks": "signatures", "ledger": "ledger"}[id])
	presenter.refresh()
	if demo.get("toast") != null and get_parent() is Control:
		preload("res://scripts/ui/city_creation_manuscript_toast.gd").fit(demo, get_parent())

func close_page(id: String) -> void:
	if current == id:
		close_all()

func close_all() -> void:
	current = ""
	for page: Control in pages.values():
		page.hide()
	_style_tabs()
	if tween != null:
		tween.kill()
	hide()
	position.x = -_drawer_width()
	demo.preview_key = ""
	if demo.get("toast") != null and get_parent() is Control:
		preload("res://scripts/ui/city_creation_manuscript_toast.gd").fit(demo, get_parent())

func _page_visibility(id: String) -> void:
	if visible and current == id and not pages[id].visible:
		close_all()

func blocks_world(event: InputEvent) -> bool:
	if not visible:
		return false
	if event is InputEventMouse:
		return get_global_rect().has_point(event.position)
	return false

func _input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey and event.pressed and not event.echo):
		return
	if get_viewport().gui_get_focus_owner() is LineEdit:
		return
	if event.keycode == KEY_ESCAPE:
		close_all()
	elif event.keycode == KEY_J:
		demo.journal.open_panel()
	elif event.keycode == KEY_L:
		demo.ledger.open_panel()
	else:
		return
	get_viewport().set_input_as_handled()
