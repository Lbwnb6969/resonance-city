extends Node
## Pure Scenic Mode (U key): hides all HUD chrome so the player can admire & listen to their town cleanly.
const UI = preload("res://scripts/ui/valley_ui_theme.gd")

var demo: Node3D
var active := false
var _hint: Label
var _fade_timer := 0.0
var _hidden_nodes: Array[Control] = []

static func install(owner: Node3D, ui_root: Control) -> Node:
	var node = load("res://scripts/ui/city_creation_scenic_mode.gd").new()
	node.name = "ScenicModeController"
	node.demo = owner
	owner.add_child(node)
	node._setup_hint(ui_root)
	owner.set_meta("scenic_mode", node)
	return node

func _setup_hint(ui_root: Control) -> void:
	_hint = Label.new()
	_hint.name = "ScenicModeHint"
	_hint.text = "纯净赏景 · 按 U 或 Esc 恢复界面 · F12 留影明信片"
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.add_theme_font_size_override("font_size", 12)
	_hint.add_theme_color_override("font_color", UI.PAPER)
	_hint.add_theme_stylebox_override("normal", preload("res://scripts/ui/city_creation_tactile_ui_theme.gd").whisper_pill_style(true))
	ui_root.add_child(_hint)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_hint.offset_left = -210
	_hint.offset_right = 210
	_hint.offset_top = -48
	_hint.offset_bottom = -16
	_hint.hide()

func set_active(enabled: bool) -> void:
	if active == enabled:
		return
	active = enabled
	var ui_root: Control = demo.ui_layer.get_child(0)
	if active:
		demo._cancel_draft()
		demo.town.clear_preview()
		demo.spatial_popover.close()
		if demo.toast != null:
			demo.toast.hide()
		if demo.journal != null and demo.journal.scrollbook.visible:
			demo.journal.scrollbook.close_all()
		_hidden_nodes.clear()
		for node_name: String in ["ScoreRibbonHUD", "Actions", "Toolbar", "ToolBubbles", "WhisperKeycapBar", "IntuitiveGuidance"]:
			var ctrl := ui_root.get_node_or_null(node_name) as Control
			if ctrl != null and ctrl.visible:
				_hidden_nodes.append(ctrl)
				ctrl.hide()
		_fade_timer = 2.6
		_hint.modulate.a = 1.0
		_hint.show()
	else:
		for ctrl: Control in _hidden_nodes:
			if is_instance_valid(ctrl):
				ctrl.show()
		_hidden_nodes.clear()
		_hint.hide()
		if demo.tactile_dock != null:
			demo.tactile_dock.refresh()

func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if demo.get_viewport().gui_get_focus_owner() is LineEdit or demo.get_viewport().gui_get_focus_owner() is TextEdit:
		return
	if active and event.keycode in [KEY_U, KEY_ESCAPE]:
		set_active(false)
		get_viewport().set_input_as_handled()
		return
	if event.keycode == KEY_U and not event.ctrl_pressed and not event.alt_pressed and not event.shift_pressed:
		if demo.gallery.panel.visible or demo.guide.visible():
			return
		set_active(true)
		get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	if not active:
		return
	if demo.toast != null and demo.toast.visible:
		demo.toast.hide()
	if demo.town != null:
		demo.town.clear_preview()
		demo.preview_key = ""
	if _hint.visible:
		_fade_timer -= delta
		if _fade_timer <= 0.0:
			_hint.hide()
		elif _fade_timer < 0.7:
			_hint.modulate.a = clampf(_fade_timer / 0.7, 0.0, 1.0)
